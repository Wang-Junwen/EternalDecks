# tests/ui/test_presentation_sync_ui.gd
# Task #94 (Phase 2 - UI/Presentation 层表现层动画阻塞同步专项测试)
class_name TestPresentationSyncUI
extends TestCase

func get_suite_name() -> String:
	return "【任务 #94】表现层动画与状态机阻塞同步 UI 专项测试"

func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame
	return node

func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func run() -> void:
	await test_blocking_sync_delays_handover_and_locks_input()
	await test_zero_animation_fast_path()
	await test_watchdog_timeout_fallback()
	await test_headless_auto_skip_and_force_flush()

## 1. 验证开启同步且关闭 headless 自动跳过时：动画未播完前 Handover 不弹出、输入被锁定，票据释放后立刻弹出交接屏
func test_blocking_sync_delays_handover_and_locks_input() -> void:
	print("  >>> 子测试 1: 验证阻塞期间 Handover 不弹出、输入被锁定，票据释放后立刻弹出交接屏")
	var main_scene: PackedScene = load("res://scenes/main/Main.tscn")
	assert_not_null(main_scene, "Main.tscn 必须能够成功加载")
	var main: Main = main_scene.instantiate() as Main
	await _mount_scene(main)

	main.router.current_mode = SceneRouter.GameMode.PASS_AND_PLAY
	main.current_run_config = StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR")
	main.start_gameplay("STAGE_A_NATURE_STAR", 42)
	await main.get_tree().process_frame

	assert_not_null(main.presentation_sync, "Main 必须创建 PresentationSyncController")
	assert_not_null(main.handover_overlay, "Main 必须创建 TurnHandoverOverlay")
	assert_not_null(main.board_view, "Main 必须创建 BoardView")

	# 关闭 headless 自动跳过，验证真实阻塞与放行时序
	main.presentation_sync.auto_skip_in_headless = false
	main.handover_overlay.visible = false

	# 在神殿放入一位未净化的永恒者以便执行 CraftJewelCommand
	var st: GameState = main.engine.get_state()
	var et_id: StringName = st.eternals.keys()[0]
	if not st.revival_shrine.has(et_id):
		st.revival_shrine.append(et_id)
	var et: EternalState = st.get_eternal(et_id)
	if et != null:
		et.status = EternalState.Status.REVIVED
		et.shrine_slot = 0
	main.board_view.refresh_all()

	var p0: PlayerState = st.get_player(0)
	assert_true(p0.hand.size() >= 2, "玩家 0 手牌应至少有 2 张用于配方 1")
	var materials: Array[int] = [p0.hand[0], p0.hand[1]]

	# 手动额外申请一个持久票据，精确观测阻塞态（不受动画短耗时抖动影响）
	var manual_ticket := [0]
	var on_batch_started := func(_sid: int):
		manual_ticket[0] = main.presentation_sync.acquire_ticket("test_hold", 3.0)
	main.presentation_sync.sync_batch_started.connect(on_batch_started, CONNECT_ONE_SHOT)

	var cmd := CraftJewelCommand.new(0, RuleEngine.RECIPE_1, materials, 0)
	var res := main.engine.execute_command(cmd)
	assert_true(res.is_valid, "CraftJewelCommand 应合法执行")
	await main.get_tree().process_frame

	# 阻塞期断言
	assert_true(main.engine.is_awaiting_presentation(), "动画未结束前引擎必须处于 AWAITING_PRESENTATION 挂起态")
	assert_equal(st.phase, GameState.Phase.AWAITING_PRESENTATION, "GameState.phase 必须为 AWAITING_PRESENTATION")
	assert_equal(st.current_seat_id, 0, "阻塞期间席位不得提前轮转")
	assert_false(main.handover_overlay.visible, "阻塞期间 TurnHandoverOverlay 严禁提前弹出遮挡动画")
	assert_true(main.board_view.state_machine.is_input_locked, "阻塞期间 InputStateMachine 必须锁定输入")

	# 验证输入锁生效：尝试点击手牌或进入传牌模式被静默拦截
	var prev_state := main.board_view.state_machine.current_state
	main.board_view.state_machine.start_give_mode()
	assert_equal(main.board_view.state_machine.current_state, prev_state, "输入锁激活期间 start_give_mode 必须被拦截")

	# 等待宝石飞行动画本身完成，此时因为 manual_ticket 未释放，仍保持阻塞
	assert_true(manual_ticket[0] > 0, "测试手动票据应申请成功")

	# 释放手动票据并等待飞行动画结束（或 force_flush 模拟全票据归零）
	# 为避免测试耗时过长，先等动画自然结束或直接释放后检查
	main.presentation_sync.release_ticket(manual_ticket[0])
	# 等待宝石飞行 0.95s 动画播完释放 jewel_purify 票据
	var waited_frames := 0
	while main.presentation_sync.is_busy() and waited_frames < 180:
		await main.get_tree().process_frame
		waited_frames += 1

	assert_false(main.presentation_sync.is_busy(), "全部动画票据释放后同步器必须退出繁忙态")
	assert_false(main.engine.is_awaiting_presentation(), "票据释放后引擎必须退出 AWAITING_PRESENTATION")
	assert_equal(st.phase, GameState.Phase.NORMAL, "状态机应恢复 NORMAL")
	assert_equal(st.current_seat_id, 1, "票据释放后席位应推进至玩家 2 (Seat 1)")
	assert_false(main.board_view.state_machine.is_input_locked, "票据释放后必须解除输入锁")
	assert_true(main.handover_overlay.visible, "票据释放后 TurnHandoverOverlay 必须立刻弹出")

	await _unmount_and_free(main)

## 2. 验证零动画快路径：不申请任何票据时帧末自动放行
func test_zero_animation_fast_path() -> void:
	print("  >>> 子测试 2: 验证零动画快路径（帧末收集窗口关闭自动放行）")
	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	engine.initialize_stage_a(StageRunConfig.create_multiplayer(2), 100)

	var ism := InputStateMachine.new(engine)
	var sync := PresentationSyncController.new()
	sync.auto_skip_in_headless = false
	await _mount_scene(sync)
	sync.setup(engine, ism)

	var st := engine.get_state()
	var p0 := st.get_player(0)
	var card_id: int = p0.hand[0]
	var cmd := PlayCardCommand.new(0, card_id, PlayCardCommand.DestinationType.RIVER)
	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "打入河流应成功")
	assert_true(engine.is_awaiting_presentation(), "帧内收集窗口尚未关闭时应短暂挂起")

	# 推进 2 帧，帧末 _finalize_collection_window 发现零票据，自动放行
	await sync.get_tree().process_frame
	await sync.get_tree().process_frame

	assert_false(sync.is_busy(), "零动画快路径应在帧末自动放行")
	assert_false(engine.is_awaiting_presentation(), "引擎应已完成推进")
	assert_equal(st.current_seat_id, 1, "席位应顺利推进至 Seat 1")
	assert_false(ism.is_input_locked, "输入锁应已解除")

	await _unmount_and_free(sync)

## 3. 验证 Watchdog 超时防死锁兜底机制
func test_watchdog_timeout_fallback() -> void:
	print("  >>> 子测试 3: 验证 Watchdog 超时兜底防死锁机制")
	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	engine.initialize_stage_a(StageRunConfig.create_multiplayer(2), 101)

	var ism := InputStateMachine.new(engine)
	var sync := PresentationSyncController.new()
	sync.auto_skip_in_headless = false
	sync.max_batch_timeout_sec = 0.12
	await _mount_scene(sync)
	sync.setup(engine, ism)

	var timed_out_flag := [false]
	sync.sync_batch_finished.connect(func(_sid: int, timed_out: bool):
		timed_out_flag[0] = timed_out
	)
	sync.sync_batch_started.connect(func(_sid: int):
		# 申请一个永不释放的票据模拟动画节点异常销毁
		sync.acquire_ticket("leaked_anim", 5.0)
	, CONNECT_ONE_SHOT)

	var st := engine.get_state()
	var cmd := PlayCardCommand.new(0, st.get_player(0).hand[0], PlayCardCommand.DestinationType.RIVER)
	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "命令应执行成功")

	await sync.get_tree().process_frame
	assert_true(sync.is_busy(), "超时前应处于等待态")
	assert_true(ism.is_input_locked, "超时前输入应处于锁定态")

	# 模拟时间流逝超过 max_batch_timeout_sec (0.12s)
	sync._process(0.15)

	assert_false(sync.is_busy(), "Watchdog 超时后必须强制退出等待态")
	assert_true(timed_out_flag[0], "sync_batch_finished 必须标记 timed_out = true")
	assert_false(engine.is_awaiting_presentation(), "Watchdog 必须放行核心状态机")
	assert_equal(st.current_seat_id, 1, "Watchdog 放行后回合应正常推进")
	assert_false(ism.is_input_locked, "Watchdog 放行后必须解除输入锁")

	await _unmount_and_free(sync)

## 4. 验证 Headless 默认自动放行与 force_flush() 切场景清理
func test_headless_auto_skip_and_force_flush() -> void:
	print("  >>> 子测试 4: 验证 Headless 默认 auto_skip_in_headless 瞬时放行与 force_flush 清理")
	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	engine.initialize_stage_a(StageRunConfig.create_multiplayer(2), 102)

	var ism := InputStateMachine.new(engine)
	var sync := PresentationSyncController.new()
	assert_true(sync.auto_skip_in_headless, "默认 auto_skip_in_headless 必须为 true")
	await _mount_scene(sync)
	sync.setup(engine, ism)

	var st := engine.get_state()
	var cmd := PlayCardCommand.new(0, st.get_player(0).hand[0], PlayCardCommand.DestinationType.RIVER)
	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "命令应执行成功")
	# Headless 默认自动跳过：同步瞬间完成推进，无需等待帧
	assert_false(engine.is_awaiting_presentation(), "Headless 默认自动跳过模式应立即放行")
	assert_equal(st.current_seat_id, 1, "席位应同步推进至 Seat 1")

	# 测试 force_flush 强制清理
	sync.auto_skip_in_headless = false
	sync.sync_batch_started.connect(func(_sid: int):
		sync.acquire_ticket("flush_test", 5.0)
	, CONNECT_ONE_SHOT)
	var cmd2 := PlayCardCommand.new(1, st.get_player(1).hand[0], PlayCardCommand.DestinationType.RIVER)
	var res2 := engine.execute_command(cmd2)
	assert_true(res2.is_valid, "第 2 步命令应执行成功")
	assert_true(sync.is_busy(), "force_flush 前应处于繁忙态")

	sync.force_flush()
	assert_false(sync.is_busy(), "force_flush 后必须立即清空繁忙态")
	assert_false(ism.is_input_locked, "force_flush 后必须解除输入锁")
	assert_false(engine.is_awaiting_presentation(), "force_flush 后引擎应退出挂起态")

	await _unmount_and_free(sync)
