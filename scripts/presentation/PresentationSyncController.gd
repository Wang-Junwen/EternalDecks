# 表现层动画与核心状态机阻塞同步控制器 (Task #94)
# 负责通过票据锁 (acquire_ticket / release_ticket) 阻塞核心状态机的后置推进，
# 确保宝石净化、河流清空、地形翻牌、星标弹出等关键动效播完后再触发回合交接或胜负结算。
class_name PresentationSyncController
extends Node

signal sync_batch_started(sync_id: int)
signal sync_batch_dispatched(sync_id: int, context: Dictionary)
signal sync_batch_skipped(sync_id: int, context: Dictionary)
signal sync_batch_finished(sync_id: int, timed_out: bool)
signal input_lock_changed(is_locked: bool)

## 单批次最大等待超时（秒），超时强制放行防止死锁
@export var max_batch_timeout_sec: float = 5.0
## Headless 环境下是否自动跳过动画等待（默认 true，保证 UI 测试秒过；专项测试可置 false）
@export var auto_skip_in_headless: bool = true

var engine: GameEngine = null
var state_machine: InputStateMachine = null
## 关联的牌桌动画调度器（采用弱类型 Node 规避双向 class_name 循环编译依赖）
var scheduler: Node = null

var _current_sync_id: int = -1
var _is_collecting: bool = false
var _next_ticket_id: int = 0
var _active_tickets: Dictionary = {} # ticket_id -> {tag, elapsed, timeout, sync_id}
var _next_pre_lock_id: int = 0
var _active_pre_locks: Dictionary = {} # lock_id -> tag
var _batch_elapsed_sec: float = 0.0
var _input_locked: bool = false
var _is_flushing: bool = false

func _exit_tree() -> void:
	_disconnect_engine_signals()
	scheduler = null

## 绑定关联动画调度器
func set_animation_scheduler(p_scheduler: Node) -> void:
	scheduler = p_scheduler

## 绑定当前对局引擎与交互状态机
func setup(p_engine: GameEngine, p_state_machine: InputStateMachine = null) -> void:
	_disconnect_engine_signals()
	force_flush()
	engine = p_engine
	state_machine = p_state_machine
	if engine != null and engine.get_events() != null:
		var ev := engine.get_events()
		if not ev.presentation_sync_requested.is_connected(_on_presentation_sync_requested):
			ev.presentation_sync_requested.connect(_on_presentation_sync_requested)

func _disconnect_engine_signals() -> void:
	if engine != null and engine.get_events() != null:
		var ev := engine.get_events()
		if ev.presentation_sync_requested.is_connected(_on_presentation_sync_requested):
			ev.presentation_sync_requested.disconnect(_on_presentation_sync_requested)

## 判断当前是否应走 Headless 自动跳过快路径
func should_auto_skip() -> bool:
	return auto_skip_in_headless and DisplayServer.get_name() == "headless"

## 查询当前是否正在等待表现层动画批次完成或预提交锁定
func is_busy() -> bool:
	return _current_sync_id > 0 or not _active_pre_locks.is_empty()

## 查询当前活跃票据数量（供调试与测试断言）
func get_active_ticket_count() -> int:
	return _active_tickets.size()

## 查询当前活跃预提交锁数量
func get_active_pre_lock_count() -> int:
	return _active_pre_locks.size()

## 在提交引擎命令前播放前置动画（如复苏入座飞行）时锁定输入
func acquire_pre_command_lock(tag: String) -> int:
	if should_auto_skip():
		return -1
	_next_pre_lock_id += 1
	var lid: int = _next_pre_lock_id
	_active_pre_locks[lid] = tag
	_update_input_lock()
	return lid

## 释放预提交输入锁（若引擎已进入同步批次则锁保持为 true 直到批次完成）
func release_pre_command_lock(lock_id: int) -> void:
	if _is_flushing or lock_id <= 0 or not _active_pre_locks.has(lock_id):
		return
	_active_pre_locks.erase(lock_id)
	_update_input_lock()

## 动态倍率感知超时乘数（慢放如 0.5x 时自动延长超时窗口，加速时维持安全下限）
func _get_timeout_multiplier() -> float:
	var scale := TweenGroup.query_global_speed_scale()
	if scale < 1.0:
		return clampf(1.0 / maxf(scale, 0.25), 1.0, 4.0)
	return 1.0

## 申请一个动画票据
## 支持在当前同步批次活跃期间调用，以及在同一行动事务期间预登记（将在 presentation_sync_requested 到达时自动并入批次）
## 返回全局唯一 ticket_id (> 0)；若当前不需要阻塞同步则返回 -1
func acquire_ticket(tag: String, custom_timeout_sec: float = 3.0) -> int:
	if should_auto_skip():
		return -1
	if engine == null or engine.lifecycle == null or not engine.lifecycle.require_presentation_sync:
		return -1

	_next_ticket_id += 1
	var tid: int = _next_ticket_id
	var bound_sync_id: int = _current_sync_id if _current_sync_id > 0 else 0
	var scaled_timeout: float = maxf(0.1, custom_timeout_sec) * _get_timeout_multiplier()
	_active_tickets[tid] = {
		"tag": tag,
		"elapsed": 0.0,
		"timeout": scaled_timeout,
		"sync_id": bound_sync_id
	}

	# 若在事务中预登记（尚未收到 presentation_sync_requested），帧末做孤儿清理兜底
	if bound_sync_id == 0:
		call_deferred("_cleanup_orphan_pre_tickets")

	return tid

## 释放一个已完成的动画票据；当活跃票据归零且收集窗口已关闭时，自动完成同步并回调引擎
func release_ticket(ticket_id: int) -> void:
	if _is_flushing or ticket_id <= 0 or not _active_tickets.has(ticket_id):
		return
	_active_tickets.erase(ticket_id)

	if _current_sync_id > 0 and not _is_collecting and _active_tickets.is_empty():
		_finish_current_batch(false)

## 强制释放所有票据与预提交锁并立即推进（用于重置对局/返回选关/异常清理）
func force_flush() -> void:
	var had_batch := (_current_sync_id > 0)
	var flush_sync_id := _current_sync_id
	_is_flushing = true
	if scheduler != null and is_instance_valid(scheduler) and scheduler.has_method("cancel_all"):
		scheduler.call("cancel_all")
	_active_tickets.clear()
	_active_pre_locks.clear()
	_is_collecting = false
	_batch_elapsed_sec = 0.0
	_current_sync_id = -1
	_is_flushing = false
	_update_input_lock()

	if had_batch:
		if engine != null:
			engine.complete_presentation_sync(flush_sync_id)
		sync_batch_finished.emit(flush_sync_id, true)

func _is_scheduler_instant() -> bool:
	if scheduler == null or not is_instance_valid(scheduler):
		return false
	var mode: Variant = scheduler.get("playback_mode")
	# BoardAnimationScheduler.PlaybackMode.INSTANT == 2
	return mode != null and int(mode) == 2

func _on_presentation_sync_requested(sync_id: int, context: Dictionary) -> void:
	if should_auto_skip() or _is_scheduler_instant():
		_active_tickets.clear()
		sync_batch_skipped.emit(sync_id, context)
		if engine != null:
			engine.complete_presentation_sync(sync_id)
		return

	# 将同一行动事务内预登记的票据并入当前批次
	for tid in _active_tickets.keys():
		var info: Dictionary = _active_tickets[tid]
		if int(info.get("sync_id", 0)) == 0:
			info["sync_id"] = sync_id
			_active_tickets[tid] = info

	_current_sync_id = sync_id
	_is_collecting = true
	_batch_elapsed_sec = 0.0
	# 先锁输入、再发信号，彻底杜绝连接顺序竞态
	_update_input_lock()
	sync_batch_started.emit(sync_id)
	sync_batch_dispatched.emit(sync_id, context)

	# 帧末关闭收集窗口：确保同帧内所有 Presenter 与 action_executed 均有机会申请票据
	call_deferred("_finalize_collection_window", sync_id)

func _finalize_collection_window(sync_id: int) -> void:
	if _current_sync_id != sync_id:
		return
	_is_collecting = false
	if _active_tickets.is_empty():
		_finish_current_batch(false)

func _cleanup_orphan_pre_tickets() -> void:
	if _current_sync_id > 0:
		return
	var orphans: Array = []
	for tid in _active_tickets.keys():
		if int(_active_tickets[tid].get("sync_id", 0)) == 0:
			orphans.append(tid)
	for tid in orphans:
		_active_tickets.erase(tid)

func _process(delta: float) -> void:
	if _current_sync_id <= 0:
		return

	_batch_elapsed_sec += delta

	# 检查单票据超时
	var expired_tickets: Array = []
	for tid in _active_tickets.keys():
		var info: Dictionary = _active_tickets[tid]
		info["elapsed"] = float(info.get("elapsed", 0.0)) + delta
		_active_tickets[tid] = info
		if float(info["elapsed"]) >= float(info.get("timeout", 3.0)):
			expired_tickets.append(tid)

	for tid in expired_tickets:
		var tag_name := String(_active_tickets[tid].get("tag", "unknown"))
		push_warning("[PresentationSyncController] 动画票据超时强制释放: ticket=%d tag=%s sync_id=%d" % [tid, tag_name, _current_sync_id])
		_active_tickets.erase(tid)

	# 检查整批次总超时（Watchdog 防死锁兜底，支持慢放动态倍率）
	var effective_batch_timeout: float = max_batch_timeout_sec * _get_timeout_multiplier()
	if _batch_elapsed_sec >= effective_batch_timeout:
		push_warning("[PresentationSyncController] 表现层同步批次超时 (%.2fs >= %.2fs)，Watchdog 强制放行 sync_id=%d" % [_batch_elapsed_sec, effective_batch_timeout, _current_sync_id])
		_finish_current_batch(true)
		return

	if not _is_collecting and _active_tickets.is_empty():
		_finish_current_batch(not expired_tickets.is_empty())

func _finish_current_batch(timed_out: bool) -> void:
	if _current_sync_id <= 0:
		return
	var finished_sync_id := _current_sync_id
	_current_sync_id = -1
	_is_collecting = false
	_batch_elapsed_sec = 0.0
	_active_tickets.clear()

	if timed_out and not _is_flushing and scheduler != null and is_instance_valid(scheduler) and scheduler.has_method("cancel_all"):
		_is_flushing = true
		scheduler.call("cancel_all")
		_is_flushing = false

	_update_input_lock()

	if engine != null:
		engine.complete_presentation_sync(finished_sync_id)
	sync_batch_finished.emit(finished_sync_id, timed_out)

func _update_input_lock() -> void:
	var should_lock: bool = (_current_sync_id > 0) or (not _active_pre_locks.is_empty())
	_set_input_locked(should_lock)

func _set_input_locked(locked: bool) -> void:
	if _input_locked == locked and (state_machine == null or state_machine.is_input_locked == locked):
		return
	_input_locked = locked
	if state_machine != null:
		state_machine.set_input_locked(locked)
	input_lock_changed.emit(locked)
