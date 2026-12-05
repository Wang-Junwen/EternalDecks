# 牌桌回合阻塞级动画 (Class A) 统一调度器
# 协调串行序列 (play_sequence)、并发屏障 (play_parallel)、单步阻塞 (play_blocking) 与命令前预锁定 (play_locked_action)，
# 统一对接 PresentationSyncController 票据/预提交锁、SettingsService 倍率/减弱动效，以及 Headless 快路径与取消清理。
class_name BoardAnimationScheduler
extends Node

enum PlaybackMode {
	NORMAL,       ## 常规实时播放（受 SettingsService.animation_speed_scale 与 reduce_motion 调节）
	FAST_FORWARD, ## 高倍速快进（默认 20x，用于 UI 验证/QA 加速回放，仍经过 Tween 帧推进与真实信号流）
	INSTANT       ## 零等待瞬时完成（立即触发语义回调并释放票据）
}

signal task_started(task_id: int, tag: StringName)
signal task_finished(task_id: int, tag: StringName, cancelled: bool)
signal all_blocking_finished()

## 关联的同步控制器（允许为 null，此时退化为纯表现调度而不申请屏障票据）
var sync_controller: PresentationSyncController = null
## 内部管理的全部动画与 FX 生命周期组
var _tween_group: TweenGroup = TweenGroup.new()
## 当前播放模式
var playback_mode: PlaybackMode = PlaybackMode.NORMAL
## 快进模式下的倍速因子
@export var fast_forward_scale: float = 20.0
## 无绑定具体宿主节点时的默认宿主（通常为 BoardView）
var _default_host: Node = null

var _next_task_id: int = 0
var _active_tasks: Dictionary = {} # task_id -> Dictionary
var _connected_settings: Node = null

func _exit_tree() -> void:
	_disconnect_settings_service()
	cancel_all()
	_default_host = null
	sync_controller = null

## 装配同步控制器与默认宿主，并安全连接 /root/SettingsService.settings_changed
func setup(p_sync_controller: PresentationSyncController, p_default_host: Node) -> void:
	sync_controller = p_sync_controller
	_default_host = p_default_host
	if sync_controller != null and is_instance_valid(sync_controller):
		if sync_controller.has_method("set_animation_scheduler"):
			sync_controller.set_animation_scheduler(self)
	_connect_settings_service()
	_sync_group_overrides()

## 解绑当前 sync_controller 上的调度回调（供 BoardView 卸载/重绑使用）
func unbind_sync_signals(on_dispatched: Callable, on_skipped: Callable) -> void:
	if sync_controller == null or not is_instance_valid(sync_controller):
		return
	if on_dispatched.is_valid() and sync_controller.sync_batch_dispatched.is_connected(on_dispatched):
		sync_controller.sync_batch_dispatched.disconnect(on_dispatched)
	if on_skipped.is_valid() and sync_controller.sync_batch_skipped.is_connected(on_skipped):
		sync_controller.sync_batch_skipped.disconnect(on_skipped)

## 绑定新同步控制器并自动从引擎直连事件切换为 sync_batch_dispatched，消除连接顺序竞态
func bind_sync_controller(
	controller: PresentationSyncController,
	p_engine: GameEngine,
	on_dispatched: Callable,
	on_skipped: Callable,
	legacy_ev_cb: Callable = Callable()
) -> void:
	unbind_sync_signals(on_dispatched, on_skipped)
	setup(controller if is_instance_valid(controller) else null, _default_host)
	if sync_controller != null and is_instance_valid(sync_controller):
		if p_engine != null and p_engine.get_events() != null and legacy_ev_cb.is_valid():
			var ev := p_engine.get_events()
			if ev.presentation_sync_requested.is_connected(legacy_ev_cb):
				ev.presentation_sync_requested.disconnect(legacy_ev_cb)
		if on_dispatched.is_valid() and not sync_controller.sync_batch_dispatched.is_connected(on_dispatched):
			sync_controller.sync_batch_dispatched.connect(on_dispatched)
		if on_skipped.is_valid() and not sync_controller.sync_batch_skipped.is_connected(on_skipped):
			sync_controller.sync_batch_skipped.connect(on_skipped)

## 设置播放模式（测试可通过此接口切换 FAST_FORWARD / INSTANT）
func set_playback_mode(mode: PlaybackMode) -> void:
	playback_mode = mode
	_sync_group_overrides()

## 便捷测试接口：开启或关闭确定性快进模式
func set_deterministic_fast_forward(enabled: bool, scale: float = 20.0) -> void:
	fast_forward_scale = maxf(1.0, scale)
	set_playback_mode(PlaybackMode.FAST_FORWARD if enabled else PlaybackMode.NORMAL)

## 1. 调度单个回合阻塞动画（Class A）
## runner 支持签名：
## - func(ctx: Dictionary) -> Tween（或 void，返回 null 时立即完成）
## - func(done: Callable, ctx: Dictionary) -> void
## - func(group: TweenGroup, host: Node, done: Callable) -> void
## - func() -> void
func play_blocking(
	tag: StringName,
	runner: Callable,
	base_timeout_sec: float = 3.0,
	on_complete: Callable = Callable()
) -> int:
	if not runner.is_valid():
		return play_sequence(tag, [], base_timeout_sec, on_complete)
	var step := func(step_done: Callable, ctx: Dictionary) -> void:
		_invoke_runner(runner, step_done, ctx)
	return play_sequence(tag, [step], base_timeout_sec, on_complete)

## 2. 串行序列编排：前一步完成后再执行下一步，全程持有单一总同步票据，彻底杜绝交接竞态
## steps 中每个 Callable 支持 (step_done, task_ctx) 或与 _invoke_runner 兼容的签名
func play_sequence(
	tag: StringName,
	steps: Array,
	base_timeout_sec: float = 4.0,
	on_complete: Callable = Callable()
) -> int:
	var task := _create_task(tag, base_timeout_sec, on_complete, false)
	var task_id: int = int(task["id"])
	_active_tasks[task_id] = task
	task_started.emit(task_id, tag)

	if steps.is_empty():
		_settle_task(task, false)
		return task_id

	_run_sequence_step(task, steps, 0)
	return task_id

## 3. 并行屏障编排：同时启动多个分支动画，全部完成后统一释放总同步票据与触发 on_complete
func play_parallel(
	tag: StringName,
	branches: Array,
	base_timeout_sec: float = 4.0,
	on_complete: Callable = Callable()
) -> int:
	var task := _create_task(tag, base_timeout_sec, on_complete, false)
	var task_id: int = int(task["id"])
	_active_tasks[task_id] = task
	task_started.emit(task_id, tag)

	if branches.is_empty():
		_settle_task(task, false)
		return task_id

	var remaining := [branches.size()]
	var ctx := _build_task_ctx(task)
	for i in range(branches.size()):
		if bool(task["cancelled"]) or bool(task["settled"]):
			return task_id
		var branch: Variant = branches[i]
		var branch_done_called := [false]
		var branch_done := func() -> void:
			if branch_done_called[0] or bool(task["cancelled"]) or bool(task["settled"]):
				return
			branch_done_called[0] = true
			remaining[0] -= 1
			if remaining[0] <= 0:
				_settle_task(task, false)
		if branch is Callable and (branch as Callable).is_valid():
			_invoke_runner(branch as Callable, branch_done, ctx)
		else:
			branch_done.call()

	return task_id

## 4. 命令提交前锁定动画（如永恒者复苏起飞）：
## - 在命令尚未提交至 GameEngine 前先申请 pre_command_lock 锁定 InputStateMachine；
## - runner 播完后执行 submit_action_cb（提交命令）；
## - 随后自动释放 pre_command_lock（若命令触发了 AWAITING_PRESENTATION，同步器接管锁定无缝延续）。
func play_locked_action(
	tag: StringName,
	runner: Callable,
	submit_action_cb: Callable,
	base_timeout_sec: float = 2.0
) -> int:
	var task := _create_task(tag, base_timeout_sec, submit_action_cb, true)
	var task_id: int = int(task["id"])
	_active_tasks[task_id] = task
	task_started.emit(task_id, tag)

	var ctx := _build_task_ctx(task)
	var done_called := [false]
	var step_done := func() -> void:
		if done_called[0] or bool(task["cancelled"]) or bool(task["settled"]):
			return
		done_called[0] = true
		_settle_task(task, false)

	if runner.is_valid():
		_invoke_runner(runner, step_done, ctx)
	else:
		step_done.call()

	return task_id

## 注册临时 FX 节点到当前调度器托管池（随 cancel_all 或 _exit_tree 自动释放）
func track_fx_node(node: Node) -> void:
	_tween_group.track_fx_node(node)

## 立即中止全部运行中动画、销毁托管 FX 节点并幂等清理任务状态（供 force_flush / 切屏 / 销毁调用）
func cancel_all() -> void:
	var tasks_snapshot := _active_tasks.values()
	_active_tasks.clear()

	var cancelled_records: Array[Dictionary] = []
	for item in tasks_snapshot:
		var task := item as Dictionary
		if bool(task["settled"]):
			continue
		task["cancelled"] = true
		task["settled"] = true
		var t_group := task["group"] as TweenGroup
		if t_group != null:
			t_group.kill_all()
		cancelled_records.append(task)

	_tween_group.kill_all()

	for task in cancelled_records:
		_release_task_locks(task)
		task_finished.emit(int(task["id"]), task["tag"] as StringName, true)

	if not cancelled_records.is_empty() and _active_tasks.is_empty():
		all_blocking_finished.emit()

## 查询是否存在指定 tag 的活跃阻塞任务
func has_active_task(tag: StringName) -> bool:
	for tid in _active_tasks:
		var task: Dictionary = _active_tasks[tid]
		if (task["tag"] as StringName) == tag and not bool(task["settled"]) and not bool(task["cancelled"]):
			return true
	return false

## 查询接口（供单元测试/QA 断言）
func is_busy() -> bool:
	return not _active_tasks.is_empty()

func get_active_blocking_count() -> int:
	return _active_tasks.size()

func get_active_tween_count() -> int:
	var count := _tween_group.get_active_count()
	for tid in _active_tasks:
		var t_group := (_active_tasks[tid] as Dictionary).get("group", null) as TweenGroup
		if t_group != null:
			count += t_group.get_active_count()
	return count

func get_tracked_fx_count() -> int:
	var count := _tween_group.get_tracked_fx_count()
	for tid in _active_tasks:
		var t_group := (_active_tasks[tid] as Dictionary).get("group", null) as TweenGroup
		if t_group != null:
			count += t_group.get_tracked_fx_count()
	return count

func get_effective_speed_scale() -> float:
	if playback_mode == PlaybackMode.FAST_FORWARD:
		return maxf(1.0, fast_forward_scale)
	if playback_mode == PlaybackMode.INSTANT:
		return 1.0
	return TweenGroup.query_global_speed_scale()

func is_reduce_motion() -> bool:
	return TweenGroup.query_global_reduce_motion()

func _should_run_instant() -> bool:
	if playback_mode == PlaybackMode.INSTANT:
		return true
	if sync_controller != null and is_instance_valid(sync_controller):
		return sync_controller.should_auto_skip()
	return false

func _compute_scaled_timeout(base_timeout_sec: float) -> float:
	var eff := get_effective_speed_scale()
	var mult := 1.0
	if eff < 1.0:
		mult = clampf(1.0 / maxf(eff, 0.25), 1.0, 4.0)
	return maxf(0.1, base_timeout_sec) * mult

func _create_task(
	tag: StringName,
	base_timeout_sec: float,
	on_complete: Callable,
	use_pre_lock: bool
) -> Dictionary:
	_next_task_id += 1
	var task_id: int = _next_task_id
	var instant := _should_run_instant()

	var task_group := TweenGroup.new()
	_apply_overrides_to_group(task_group)

	var ticket_id: int = -1
	var pre_lock_id: int = -1
	if not instant and sync_controller != null and is_instance_valid(sync_controller):
		if use_pre_lock:
			pre_lock_id = sync_controller.acquire_pre_command_lock(String(tag))
		else:
			ticket_id = sync_controller.acquire_ticket(String(tag), _compute_scaled_timeout(base_timeout_sec))

	return {
		"id": task_id,
		"tag": tag,
		"group": task_group,
		"instant": instant,
		"ticket_id": ticket_id,
		"pre_lock_id": pre_lock_id,
		"on_complete": on_complete,
		"cancelled": false,
		"settled": false,
	}

func _build_task_ctx(task: Dictionary) -> Dictionary:
	return {
		"task_id": int(task["id"]),
		"tag": task["tag"],
		"group": task["group"],
		"host": _default_host,
		"instant": bool(task["instant"]),
		"reduce_motion": is_reduce_motion(),
		"speed_scale": get_effective_speed_scale(),
	}

func _run_sequence_step(task: Dictionary, steps: Array, index: int) -> void:
	if bool(task["cancelled"]) or bool(task["settled"]):
		return
	if index >= steps.size():
		_settle_task(task, false)
		return

	var step: Variant = steps[index]
	var step_done_called := [false]
	var step_done := func() -> void:
		if step_done_called[0] or bool(task["cancelled"]) or bool(task["settled"]):
			return
		step_done_called[0] = true
		_run_sequence_step(task, steps, index + 1)

	if step is Callable and (step as Callable).is_valid():
		_invoke_runner(step as Callable, step_done, _build_task_ctx(task))
	else:
		step_done.call()

func _invoke_runner(runner: Callable, step_done: Callable, ctx: Dictionary) -> void:
	var arg_cnt := runner.get_argument_count()
	if arg_cnt == 1:
		var ret: Variant = runner.call(ctx)
		if ret is Tween:
			var tw := ret as Tween
			if tw.is_valid():
				var grp := ctx.get("group", null) as TweenGroup
				if grp != null:
					grp.track_tween(tw)
				tw.finished.connect(step_done, CONNECT_ONE_SHOT)
				return
		step_done.call()
	elif arg_cnt == 2:
		runner.call(step_done, ctx)
	elif arg_cnt == 3:
		runner.call(ctx.get("group", null), ctx.get("host", null), step_done)
	else:
		runner.call()
		step_done.call()

func _settle_task(task: Dictionary, cancelled: bool) -> void:
	if bool(task["settled"]):
		return
	task["settled"] = true
	var task_id: int = int(task["id"])
	_active_tasks.erase(task_id)

	var cb: Callable = task.get("on_complete", Callable())
	if not cancelled and cb.is_valid():
		cb.call()

	_release_task_locks(task)
	task_finished.emit(task_id, task["tag"] as StringName, cancelled)
	if _active_tasks.is_empty():
		all_blocking_finished.emit()

func _release_task_locks(task: Dictionary) -> void:
	if sync_controller == null or not is_instance_valid(sync_controller):
		task["ticket_id"] = -1
		task["pre_lock_id"] = -1
		return
	var tid: int = int(task.get("ticket_id", -1))
	if tid > 0:
		task["ticket_id"] = -1
		sync_controller.release_ticket(tid)
	var lid: int = int(task.get("pre_lock_id", -1))
	if lid > 0:
		task["pre_lock_id"] = -1
		sync_controller.release_pre_command_lock(lid)

func _connect_settings_service() -> void:
	var settings := TweenGroup.query_settings_service()
	if settings == _connected_settings:
		return
	_disconnect_settings_service()
	_connected_settings = settings
	if _connected_settings != null and _connected_settings.has_signal("settings_changed"):
		if not _connected_settings.is_connected("settings_changed", _on_settings_changed):
			_connected_settings.connect("settings_changed", _on_settings_changed)

func _disconnect_settings_service() -> void:
	if _connected_settings != null and is_instance_valid(_connected_settings):
		if _connected_settings.has_signal("settings_changed") and _connected_settings.is_connected("settings_changed", _on_settings_changed):
			_connected_settings.disconnect("settings_changed", _on_settings_changed)
	_connected_settings = null

func _on_settings_changed(key: StringName, _value: Variant) -> void:
	if key == &"animation_speed_scale" or key == &"reduce_motion":
		_sync_group_overrides()

func _sync_group_overrides() -> void:
	_apply_overrides_to_group(_tween_group)
	_tween_group.refresh_running_speed_scales()
	for tid in _active_tasks:
		var t_group := (_active_tasks[tid] as Dictionary).get("group", null) as TweenGroup
		if t_group != null:
			_apply_overrides_to_group(t_group)
			t_group.refresh_running_speed_scales()

func get_tween_group() -> TweenGroup:
	return _tween_group

func _apply_overrides_to_group(group: TweenGroup) -> void:
	if group == null:
		return
	if playback_mode == PlaybackMode.FAST_FORWARD:
		group.set_overrides(maxf(1.0, fast_forward_scale), null)
	else:
		group.set_overrides(-1.0, null)
