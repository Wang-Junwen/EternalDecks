# tests/ui/test_task_111_animation_scheduler.gd
# Task #111 ([重构] 动画/Tween 统一调度与同步握手专项自动化测试)
class_name TestTask111AnimationScheduler
extends TestCase

const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")
const PREFAB_BOARD := preload("res://scenes/board/BoardView.tscn")
const PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")
const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const PREFAB_NUMBER_CARD := preload("res://scenes/cards/NumberCardView.tscn")

func get_suite_name() -> String:
	return "【任务 #111】动画/Tween 统一调度与同步握手专项测试"

func _mount_node(node: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == null:
		tree.root.add_child(node)
		await tree.process_frame

func _free_node(node: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if node != null and is_instance_valid(node):
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.queue_free()
	if tree != null:
		await tree.process_frame
		await tree.process_frame

func _get_settings_service() -> Node:
	return TweenGroup.query_settings_service()

func run() -> void:
	await test_1_tween_group_lifecycle_and_fx_cleanup()
	await test_2_scheduler_sequence_parallel_and_cancel_safety()
	await test_3_sync_handshake_jewel_star_sequence_and_revival_prelock()
	await test_4_settings_speed_scale_and_reduce_motion()
	await test_5_watchdog_cleanup_sealed_guard_and_restart_no_leak()

## 1. TweenGroup 生命周期、Tag 替换、FX 托管与节点销毁清理
func test_1_tween_group_lifecycle_and_fx_cleanup() -> void:
	print("  >>> 子测试 1: TweenGroup 生命周期、Tag 替换、FX 托管与节点 _exit_tree 零泄漏")
	var tree := Engine.get_main_loop() as SceneTree
	var group := TweenGroup.new()

	# 未入树节点安全返回 null
	var detached := Control.new()
	assert_true(group.create_tween(detached, &"test") == null, "未入树宿主 create_tween 必须安全返回 null")
	detached.free()

	var host := Control.new()
	await _mount_node(host)

	var tw1 := group.create_tween(host, &"hover")
	assert_not_null(tw1, "入树宿主 create_tween 必须返回有效 Tween")
	tw1.tween_property(host, "modulate:a", 0.5, 1.0)
	assert_equal(group.get_active_count(), 1, "创建 1 个活跃 Tween 后数量应为 1")

	# 同名 Tag 自动替换旧 Tween
	var tw2 := group.create_tween(host, &"hover", true)
	assert_not_null(tw2, "替换创建同名 Tween 应成功")
	tw2.tween_property(host, "modulate:a", 0.8, 1.0)
	assert_false(tw1.is_running(), "同名替换后旧 Tween 必须被立即 kill 停止运行")
	assert_equal(group.get_active_count(), 1, "同名替换后活跃 Tween 总数仍应为 1")

	# 临时 FX 节点跟踪与 kill_all()
	var fx := Label.new()
	fx.name = "TestTempFX"
	host.add_child(fx)
	group.track_fx_node(fx)
	assert_equal(group.get_tracked_fx_count(), 1, "tracked_fx_count 应为 1")

	group.kill_all()
	assert_false(tw2.is_running(), "kill_all 后活跃 Tween 必须立即停止运行")
	assert_equal(group.get_active_count(), 0, "kill_all 后活跃 Tween 数必须归零")
	assert_equal(group.get_tracked_fx_count(), 0, "kill_all 后托管 FX 数必须归零")
	assert_true(host.get_node_or_null("TestTempFX") == null, "kill_all 必须将临时 FX 节点从父节点移除")

	# 验证卡牌与槽位节点 _exit_tree 自动清理内部 _tween_group
	var ncard: NumberCardView = PREFAB_NUMBER_CARD.instantiate()
	await _mount_node(ncard)
	ncard._on_mouse_entered()
	var ncard_group := ncard._tween_group
	assert_true(ncard_group.get_active_count() >= 1, "NumberCardView 悬停应创建受控 Tween")
	await _free_node(ncard)
	assert_equal(ncard_group.get_active_count(), 0, "NumberCardView 销毁后 _tween_group 必须归零")

	await _free_node(host)
	await tree.process_frame

## 2. BoardAnimationScheduler 序列/并发/快进与中途 cancel_all() 防悬空回调
func test_2_scheduler_sequence_parallel_and_cancel_safety() -> void:
	print("  >>> 子测试 2: BoardAnimationScheduler 串行/并发/确定性快进与 cancel_all 跳过业务回调")
	var tree := Engine.get_main_loop() as SceneTree
	var host := Control.new()
	await _mount_node(host)

	var sched := BoardAnimationScheduler.new()
	host.add_child(sched)
	sched.setup(null, host)
	sched.set_deterministic_fast_forward(true, 20.0)

	# 2A. 串行序列严格按序执行
	var order: Array[int] = []
	var seq_done := [false]
	var s1 := func(done: Callable, ctx: Dictionary) -> void:
		order.append(1)
		var tw := (ctx["group"] as TweenGroup).create_tween(host, &"s1")
		tw.tween_property(host, "modulate:a", 0.7, 0.2)
		tw.finished.connect(done, CONNECT_ONE_SHOT)
	var s2 := func(done: Callable, ctx: Dictionary) -> void:
		order.append(2)
		var tw := (ctx["group"] as TweenGroup).create_tween(host, &"s2")
		tw.tween_property(host, "modulate:a", 1.0, 0.2)
		tw.finished.connect(done, CONNECT_ONE_SHOT)

	sched.play_sequence(&"test_seq", [s1, s2], 2.0, func():
		order.append(3)
		seq_done[0] = true
	)
	assert_true(sched.is_busy(), "序列播放期间 scheduler.is_busy() 必须为 true")
	if sched.is_busy():
		await sched.all_blocking_finished
	assert_true(seq_done[0], "快进模式下序列必须快速完成并触发 on_complete")
	assert_equal(order, [1, 2, 3], "play_sequence 必须严格按步骤 1 -> 2 -> on_complete 顺序执行")
	assert_false(sched.is_busy(), "完成后 scheduler.is_busy() 必须恢复 false")

	# 2B. 并发屏障全部分支完成后才触发 on_complete
	var par_state := {"b1": false, "b2": false, "done": false}
	var b1 := func(done: Callable, ctx: Dictionary) -> void:
		var tw := (ctx["group"] as TweenGroup).create_tween(host, &"b1")
		tw.tween_property(host, "scale:x", 1.1, 0.2)
		tw.finished.connect(func():
			par_state["b1"] = true
			done.call()
		, CONNECT_ONE_SHOT)
	var b2 := func(done: Callable, ctx: Dictionary) -> void:
		var tw := (ctx["group"] as TweenGroup).create_tween(host, &"b2")
		tw.tween_property(host, "scale:y", 1.1, 0.4)
		tw.finished.connect(func():
			par_state["b2"] = true
			done.call()
		, CONNECT_ONE_SHOT)

	sched.play_parallel(&"test_par", [b1, b2], 2.0, func():
		assert_true(par_state["b1"] and par_state["b2"], "并发 on_complete 触发时全部分支必须已完成")
		par_state["done"] = true
	)
	if sched.is_busy():
		await sched.all_blocking_finished
	assert_true(par_state["done"], "play_parallel 必须成功完成")

	# 2C. 中途 cancel_all()：立即清理 Tween 与 FX 节点，且跳过业务 on_complete
	sched.set_deterministic_fast_forward(false)
	var cancel_state := {"completed": false, "finished_cancelled": false}
	var on_fin := func(_tid: int, _tag: StringName, cancelled: bool):
		cancel_state["finished_cancelled"] = cancelled
	sched.task_finished.connect(on_fin, CONNECT_ONE_SHOT)

	sched.play_blocking(&"long_task", func(done: Callable, ctx: Dictionary) -> void:
		var fx := Label.new()
		fx.name = "CancelFX"
		host.add_child(fx)
		(ctx["group"] as TweenGroup).track_fx_node(fx)
		var tw := (ctx["group"] as TweenGroup).create_tween(host, &"long")
		tw.tween_property(host, "modulate:a", 0.2, 2.0)
		tw.finished.connect(done, CONNECT_ONE_SHOT)
	, 4.0, func():
		cancel_state["completed"] = true
	)
	assert_true(sched.is_busy(), "长任务运行期间应处于繁忙态")
	assert_equal(sched.get_tracked_fx_count(), 1, "取消前应追踪 1 个 FX 节点")

	sched.cancel_all()
	await tree.process_frame
	assert_false(sched.is_busy(), "cancel_all 后必须立即空闲")
	assert_equal(sched.get_active_tween_count(), 0, "cancel_all 后活跃 Tween 数必须归零")
	assert_equal(sched.get_tracked_fx_count(), 0, "cancel_all 后托管 FX 节点必须归零")
	assert_true(cancel_state["finished_cancelled"], "task_finished 必须标记 cancelled = true")
	assert_false(cancel_state["completed"], "cancel_all 绝不可执行业务 on_complete 悬空回调")

	await _free_node(host)

## 3. AC-2：宝石净化+第4星胜利串联锁 & 复苏飞行预提交输入锁 & 信号顺序独立性
func test_3_sync_handshake_jewel_star_sequence_and_revival_prelock() -> void:
	print("  >>> 子测试 3: 同步握手闭环（宝石净化+4星防抢弹序列 & 复苏飞行预提交锁）")
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = PREFAB_MAIN.instantiate() as Main
	await _mount_node(main)

	main.router.current_mode = SceneRouter.GameMode.PASS_AND_PLAY
	main.current_run_config = StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR")
	main.start_gameplay("STAGE_A_NATURE_STAR", 303)
	await tree.process_frame
	await tree.process_frame

	var sync := main.presentation_sync
	var bv := main.board_view
	var st := main.engine.get_state()
	assert_not_null(bv.anim_scheduler, "BoardView 必须自动创建 BoardAnimationScheduler")
	assert_true(sync.scheduler == bv.anim_scheduler, "PresentationSyncController 必须与 BoardAnimationScheduler 双向绑定")

	# 关闭 Headless 自动跳过以真实测阻塞，同时用快进模式保证测试迅速确定完成
	sync.auto_skip_in_headless = false
	bv.anim_scheduler.set_deterministic_fast_forward(true, 10.0)
	main.handover_overlay.hide()

	# 验证信号去耦合：BoardView 不再直接连 engine.presentation_sync_requested
	var ev := main.engine.get_events()
	assert_false(ev.presentation_sync_requested.is_connected(bv._on_presentation_sync_requested), "注入 sync_controller 后 BoardView 必须断开直连信号消除顺序竞态")
	assert_true(sync.sync_batch_dispatched.is_connected(bv._on_sync_batch_dispatched), "BoardView 必须监听 sync_controller.sync_batch_dispatched")

	# 3A. 准备第 4 颗星胜利的宝石净化序列 (CraftJewelCommand + 4星胜利)
	var phoenix := st.get_eternal(&"ET_PHOENIX")
	phoenix.revive_into_shrine(0)
	st.revival_shrine = [&"ET_PHOENIX"]
	st.resources.star_count = 3
	var p0 := st.get_player(0)
	var def1 := CardDefinition.new(); def1.card_id = &"t1"; def1.card_type = CardDefinition.CardType.NUMBER; def1.number_value = 1; def1.primary_color = CardDefinition.CardColor.RED
	var def5 := CardDefinition.new(); def5.card_id = &"t5"; def5.card_type = CardDefinition.CardType.NUMBER; def5.number_value = 5; def5.primary_color = CardDefinition.CardColor.BLUE
	var def9 := CardDefinition.new(); def9.card_id = &"t9"; def9.card_type = CardDefinition.CardType.NUMBER; def9.number_value = 9; def9.primary_color = CardDefinition.CardColor.GREEN
	var c1 := st.create_card_instance(def1, 0)
	var c5 := st.create_card_instance(def5, 0)
	var c9 := st.create_card_instance(def9, 0)
	for ci in [c1, c5, c9]:
		CardZones.move_card(st, ci.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})
	bv.refresh_all()
	await tree.process_frame

	var dispatch_lock_ok := [false]
	sync.sync_batch_dispatched.connect(func(_sid: int, _ctx: Dictionary):
		dispatch_lock_ok[0] = bv.state_machine.is_input_locked
	, CONNECT_ONE_SHOT)

	var ingredients: Array[int] = [c1.instance_id, c5.instance_id, c9.instance_id]
	var cmd := CraftJewelCommand.new(0, RuleEngine.RECIPE_8, ingredients, 0)
	var res := main.engine.execute_command(cmd)
	assert_true(res.is_valid, "RECIPE_8 合成应合法执行 (%s: %s)" % [res.error_code, res.error_message])

	assert_true(dispatch_lock_ok[0], "sync_batch_dispatched 触发瞬间 InputStateMachine.is_input_locked 必须已为 true")
	assert_true(main.engine.is_awaiting_presentation(), "宝石净化+星标序列尚未播完前引擎必须挂起")
	assert_true(bv.anim_scheduler.is_busy(), "序列播放期间 anim_scheduler 必须处于繁忙态")
	assert_false(main.game_over_dialog.visible, "序列结束前 GameOverDialog 严禁抢弹")

	if bv.anim_scheduler.is_busy():
		await bv.anim_scheduler.all_blocking_finished
	await tree.process_frame

	assert_false(main.engine.is_awaiting_presentation(), "序列完成后引擎必须推进")
	assert_false(bv.state_machine.is_input_locked, "序列完成后输入锁必须解除")
	assert_true(st.is_victory, "第 4 颗星达成后必须判定胜利")
	assert_true(main.game_over_dialog.visible, "序列全部释放后 GameOverDialog 必须正确弹出")

	# 3B. BoardRevivalCoordinator 命令提交前预提交锁闭环验证
	main.start_gameplay("STAGE_A_NATURE_STAR", 304)
	await tree.process_frame
	await tree.process_frame
	sync = main.presentation_sync
	bv = main.board_view
	st = main.engine.get_state()
	sync.auto_skip_in_headless = false
	bv.anim_scheduler.set_playback_mode(BoardAnimationScheduler.PlaybackMode.NORMAL)
	main.handover_overlay.hide()

	var row0_eternals: Array = st.row_eternal_stacks[0]
	assert_true(row0_eternals.size() >= 2, "Row 0 开局应至少有 2 位候选永恒者")
	var cand_ids: Array[StringName] = [row0_eternals[0], row0_eternals[1]]
	st.phase = GameState.Phase.AWAITING_REVIVAL_CHOICE
	st.pending_revival_row = 0
	st.pending_revival_candidates = cand_ids.duplicate()
	bv.revival_coordinator.on_eternal_revival_choice_requested(0, cand_ids)
	await tree.process_frame

	var view0: EternalCardView = bv.revival_coordinator.row_eternal_nodes[0][0]
	var view1: EternalCardView = bv.revival_coordinator.row_eternal_nodes[0][1]
	bv.revival_coordinator.on_eternal_card_clicked(0, view0)

	assert_true(bv.state_machine.is_input_locked, "复苏飞行期间（命令尚未提交）InputStateMachine 必须立即锁定")
	assert_true(sync.get_active_pre_lock_count() == 1, "复苏飞行期间必须持有 1 个 pre_command_lock")
	assert_true(bv.anim_scheduler.is_busy(), "复苏飞行期间 scheduler 必须处于繁忙态")

	# 飞行期间重复点击第 2 位候选 -> 必须被拦截，不得触发双飞
	bv.revival_coordinator.on_eternal_card_clicked(0, view1)
	assert_equal(bv.anim_scheduler.get_active_blocking_count(), 1, "飞行期间二次点击候选不得产生第二个并发任务")
	assert_equal(st.revival_shrine.size(), 0, "飞行结束提交命令前 revival_shrine 不得提前写入")

	# 切快进并等待飞行及提交结束
	bv.anim_scheduler.set_deterministic_fast_forward(true, 20.0)
	if bv.anim_scheduler.is_busy() or sync.is_busy():
		var guard_frames := 0
		while (bv.anim_scheduler.is_busy() or sync.is_busy()) and guard_frames < 120:
			await tree.process_frame
			guard_frames += 1

	assert_false(bv.state_machine.is_input_locked, "复苏飞行提交并同步结束后输入锁必须恢复 false")
	assert_equal(sync.get_active_pre_lock_count(), 0, "pre_command_lock 必须已释放")
	assert_true(st.revival_shrine.has(cand_ids[0]), "第 1 位候选永恒者必须成功入驻复苏神殿")
	assert_false(st.revival_shrine.has(cand_ids[1]), "被拦截的第 2 位候选绝不可入驻")

	await _free_node(main)

## 4. AC-3：SettingsService 倍速、慢放 Watchdog 自适应延长与 reduce_motion 联动
func test_4_settings_speed_scale_and_reduce_motion() -> void:
	print("  >>> 子测试 4: SettingsService 倍速、慢放超时缩放与 reduce_motion 行为验证")
	var tree := Engine.get_main_loop() as SceneTree
	var settings := _get_settings_service()
	var prev_speed: float = 1.0
	var prev_reduce: bool = false
	if settings != null:
		prev_speed = float(settings.get("animation_speed_scale"))
		prev_reduce = bool(settings.get("reduce_motion"))

	# 4A. 0.5x 慢放时 PresentationSyncController 动态翻倍超时窗口
	if settings != null:
		settings.call("set_animation_speed_scale", 0.5, false)
	assert_equal(TweenGroup.query_global_speed_scale(), 0.5, "SettingsService 设 0.5 时查询倍率应为 0.5")

	var sync := PresentationSyncController.new()
	sync.auto_skip_in_headless = false
	sync.max_batch_timeout_sec = 0.20
	await _mount_node(sync)
	var eng := GameEngine.new()
	eng.set_presentation_sync_enabled(true)
	eng.initialize_stage_a(StageRunConfig.create_multiplayer(2), 401)
	var sm := InputStateMachine.new(eng)
	sync.setup(eng, sm)

	var st := eng.get_state()
	var held_tid := [-1]
	eng.get_events().presentation_sync_requested.connect(func(_sid: int, _ctx: Dictionary):
		held_tid[0] = sync.acquire_ticket("slow_anim", 0.20)
	, CONNECT_ONE_SHOT)
	eng.execute_command(PlayCardCommand.new(0, st.get_player(0).hand[0], PlayCardCommand.DestinationType.RIVER))
	await tree.process_frame
	# 模拟推进 0.25s（大于基础 0.20s，但小于 0.5x 慢放延长后的 0.40s）
	sync._process(0.25)
	assert_true(sync.is_busy(), "0.5x 慢放时 0.25s 不得误触发 0.20s 基础 Watchdog 超时")
	sync.release_ticket(held_tid[0])
	await _free_node(sync)

	# 4B. reduce_motion = true 时循环脉冲关闭，且 CardAnimator 语义回调 100% 触发并清理 FX
	if settings != null:
		settings.call("set_animation_speed_scale", 2.0, false)
		settings.call("set_reduce_motion", true, false)
	assert_true(TweenGroup.query_global_reduce_motion(), "reduce_motion 应为 true")

	var slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
	await _mount_node(slot)
	slot.set_legal(true)
	assert_true(slot.pulse_tween == null or not slot.pulse_tween.is_valid(), "reduce_motion 下 CardSlot 不得启动循环 pulse_tween")
	await _free_node(slot)

	var et_card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	et_card.display_context = EternalCardView.DisplayContext.REVIVAL_SHRINE
	var et_st := EternalState.new(&"ET_PHOENIX", "凤凰", &"A", 0)
	et_st.revive_into_shrine(0)
	await _mount_node(et_card)
	et_card.setup_from_state(et_st)
	assert_true(et_card.curse_glow_tween == null or not et_card.curse_glow_tween.is_valid(), "reduce_motion 下 EternalCardView 不得启动循环 curse_glow_tween")
	await _free_node(et_card)

	var fx_host := Control.new()
	var target_ctrl := Control.new()
	fx_host.add_child(target_ctrl)
	await _mount_node(fx_host)

	var jewel_cb := {"impact": false, "finished": false}
	var fx_group := TweenGroup.new()
	CardAnimator.animate_jewel_fly_and_purify(
		Vector2(10, 10),
		target_ctrl,
		fx_host,
		tree,
		0.48,
		func(): jewel_cb["finished"] = true,
		Vector2(100, 100),
		func(): jewel_cb["impact"] = true,
		fx_group
	)
	var wait_f := 0
	while not jewel_cb["finished"] and wait_f < 60:
		await tree.process_frame
		wait_f += 1
	assert_true(jewel_cb["impact"], "reduce_motion 下 animate_jewel_fly_and_purify 必须触发 on_impact")
	assert_true(jewel_cb["finished"], "reduce_motion 下 animate_jewel_fly_and_purify 必须触发 on_finished")
	assert_true(fx_host.find_child("FlyingJewelPurifyFX", true, false) == null, "reduce_motion 下 FlyingJewelPurifyFX 必须被彻底清理")

	var flip_cb := {"half": false, "fin": false}
	CardAnimator.animate_terrain_card_flip(target_ctrl, tree, func(): flip_cb["half"] = true, func(): flip_cb["fin"] = true, fx_group)
	wait_f = 0
	while not flip_cb["fin"] and wait_f < 40:
		await tree.process_frame
		wait_f += 1
	assert_true(flip_cb["half"] and flip_cb["fin"], "reduce_motion 下 animate_terrain_card_flip 必须完整触发 on_halfway 与 on_finished")
	await _free_node(fx_host)

	# 恢复 SettingsService 原值
	if settings != null:
		settings.call("set_animation_speed_scale", prev_speed, false)
		settings.call("set_reduce_motion", prev_reduce, false)

## 5. AC-4 & AC-1：Watchdog 联动清理、#115 is_sealed 守卫与 Main 连开 5 次零泄漏
func test_5_watchdog_cleanup_sealed_guard_and_restart_no_leak() -> void:
	print("  >>> 子测试 5: Watchdog 同步清理调度器、is_sealed 守卫与连续重开零泄漏")
	var tree := Engine.get_main_loop() as SceneTree

	# 5A. Watchdog 超时同步清理 BoardAnimationScheduler 卡死任务与 Tween
	var host := Control.new()
	await _mount_node(host)
	var eng := GameEngine.new()
	eng.set_presentation_sync_enabled(true)
	eng.initialize_stage_a(StageRunConfig.create_multiplayer(2), 501)
	var sm := InputStateMachine.new(eng)
	var sync := PresentationSyncController.new()
	sync.auto_skip_in_headless = false
	sync.max_batch_timeout_sec = 0.10
	host.add_child(sync)
	sync.setup(eng, sm)

	var sched := BoardAnimationScheduler.new()
	host.add_child(sched)
	sched.setup(sync, host)

	eng.get_events().presentation_sync_requested.connect(func(_sid: int, _ctx: Dictionary):
		# 启动一个永不调 step_done 的卡死阻塞任务
		sched.play_blocking(&"stuck_step", func(_done: Callable, ctx: Dictionary) -> void:
			var tw := (ctx["group"] as TweenGroup).create_tween(host, &"stuck")
			tw.tween_property(host, "modulate:a", 0.5, 5.0)
		, 5.0)
	, CONNECT_ONE_SHOT)

	var st := eng.get_state()
	eng.execute_command(PlayCardCommand.new(0, st.get_player(0).hand[0], PlayCardCommand.DestinationType.RIVER))
	await tree.process_frame
	assert_true(sched.is_busy() and sync.is_busy(), "超时前调度器与同步器应均处于繁忙态")

	sync._process(0.15)
	await tree.process_frame
	assert_false(sync.is_busy(), "Watchdog 超时后 sync 必须退出繁忙态")
	assert_false(sched.is_busy(), "Watchdog 超时后 scheduler 必须同步清理卡死任务")
	assert_equal(sched.get_active_tween_count(), 0, "Watchdog 超时后卡死 Tween 必须被中止归零")
	assert_false(sm.is_input_locked, "Watchdog 超时后输入锁必须解除")
	assert_false(eng.is_awaiting_presentation(), "Watchdog 超时后引擎必须推进脱离阻塞")
	await _free_node(host)

	# 5B. CardSlot.is_sealed 守卫兼容验证 (#115)
	var sealed_slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
	await _mount_node(sealed_slot)
	sealed_slot.set_sealed(true)
	sealed_slot.set_camp_highlight(true)
	assert_true(sealed_slot.is_sealed, "set_camp_highlight 绝不可破坏 CardSlot.is_sealed")
	assert_false(sealed_slot.is_camp_highlight, "已封印槽位不可开启营地高亮")
	assert_true(sealed_slot.pulse_tween == null or not sealed_slot.pulse_tween.is_valid(), "已封印槽位不可启动 pulse_tween")
	await _free_node(sealed_slot)

	# 5C. Main 连续重开 5 次零残留验证
	var main: Main = PREFAB_MAIN.instantiate() as Main
	await _mount_node(main)
	for i in range(5):
		main.start_gameplay("STAGE_A_NATURE_STAR", 600 + i)
		await tree.process_frame
		if main.board_view != null and main.board_view.anim_scheduler != null:
			assert_equal(main.board_view.anim_scheduler.get_active_tween_count(), 0, "重开第 %d 次开局时动画残留 Tween 必须为 0" % (i + 1))
			assert_equal(main.board_view.anim_scheduler.get_tracked_fx_count(), 0, "重开第 %d 次开局时残留 FX 节点必须为 0" % (i + 1))
	main.show_stage_select_screen()
	await tree.process_frame
	assert_true(main.presentation_sync == null, "切回选关界面后 presentation_sync 必须已清空")
	await _free_node(main)
