# tests/qa/test_qa_task_111_animation_scheduler.gd
# Task #111 【重构】动画/Tween 统一调度与同步握手 独立异源 QA 验收套件
# 严格依据 docs/designer/PRD_111_Animation_Tween_Scheduler.md AC-1 ~ AC-5 独立编写黑盒端到端、
# 慢放/减弱动效联动、Watchdog 防死锁、Class B 释放零悬空报错、几何审计与静态守卫。
class_name TestQATask111AnimationScheduler
extends "res://tests/framework/test_case.gd"

const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_NUMBER_CARD := preload("res://scenes/cards/NumberCardView.tscn")
const PREFAB_ABILITY_CARD := preload("res://scenes/cards/AbilityCardView.tscn")
const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")
const PREFAB_SEAT_PANEL := preload("res://scenes/components/PlayerSeatPanel.tscn")
const PREFAB_TOKEN := preload("res://scenes/components/ResourceToken.tscn")
const PREFAB_TERRAIN_SLOT := preload("res://scenes/components/TerrainCardSlot.tscn")
const PREFAB_STAGE_CARD := preload("res://scenes/stages/StageCard.tscn")
const PREFAB_HANDOVER := preload("res://scenes/ui/TurnHandoverOverlay.tscn")
const PREFAB_TOOLTIP := preload("res://scenes/ui/UniversalHoverTooltip.tscn")
const PREFAB_DIFFICULTY_DLG := preload("res://scenes/ui/DifficultyDialog.tscn")
const PREFAB_GAME_OVER_DLG := preload("res://scenes/ui/GameOverDialog.tscn")
const PREFAB_PAUSE_DLG := preload("res://scenes/ui/PauseDialog.tscn")
const PREFAB_PLAYER_MODAL := preload("res://scenes/ui/PlayerCountModal.tscn")
const PREFAB_BRIEFING_DLG := preload("res://scenes/ui/StageBriefingDialog.tscn")
const PREFAB_DETAILS_PANEL := preload("res://scenes/ui/StageDetailsPanel.tscn")
const StageAbilitySlotScript := preload("res://scenes/components/StageAbilitySlot.gd")
const VortexSlotScript := preload("res://scenes/components/VortexSlot.gd")
const GhostRevealDialogScript := preload("res://scenes/ui/GhostRevealDialog.gd")
const VortexInspectDialogScript := preload("res://scenes/ui/VortexInspectDialog.gd")
const UIGeometryAuditorScript := preload("res://tests/framework/ui_geometry_auditor.gd")
const TooltipDataScript := preload("res://scripts/core/models/TooltipData.gd")

const QA_SETTINGS_TEST_PATH := "user://qa_111_settings_isolated.cfg"
const QA_SAVE_TEST_PATH := "user://qa_111_campaign_save_isolated.json"

func _init() -> void:
	super._init("【QA-111】动画/Tween 统一调度器与同步握手闭环独立异源验收套件")

func run_tests() -> void:
	await test_qa_111_1_tween_group_and_scheduler_modes_and_fallback()
	await test_qa_111_2_jewel_purify_4th_star_victory_sync_barrier()
	await test_qa_111_3_revival_flight_pre_command_lock_anti_spam()
	await test_qa_111_4_settings_speed_scale_slowmo_and_reduce_motion()
	await test_qa_111_5_watchdog_deadlock_force_flush_and_restart_churn()
	await test_qa_111_6_class_b_cleanup_geometry_audit_and_static_guards()

# ==============================================================================
# 通用舞台搭建、清理与造牌辅助
# ==============================================================================
func _mount_in_1080p_stage(node: Control) -> Control:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	tree.root.size = Vector2i(1920, 1080)
	var stage := Control.new()
	stage.name = "QA111Stage"
	stage.custom_minimum_size = Vector2(1920, 1080)
	stage.size = Vector2(1920, 1080)
	tree.root.add_child(stage)
	stage.add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await tree.process_frame
	await tree.process_frame
	return stage

func _unmount_stage(stage: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if stage != null and is_instance_valid(stage):
		if stage.get_parent() != null:
			stage.get_parent().remove_child(stage)
		stage.queue_free()
	if tree != null:
		await tree.process_frame
		await tree.process_frame

func _make_number_def(tag: String, num: int, col: CardDefinition.CardColor) -> CardDefinition:
	var def := CardDefinition.new()
	def.card_id = StringName("QA111_%s_%d_%d" % [tag, num, int(col)])
	def.card_type = CardDefinition.CardType.NUMBER
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	return def

func _inject_hand_number(st: GameState, seat_id: int, tag: String, num: int, col: CardDefinition.CardColor) -> CardInstance:
	var inst := st.create_card_instance(_make_number_def(tag, num, col), seat_id)
	CardZones.move_card(st, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

func _get_settings_service() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("SettingsService")
	return null

func _setup_isolated_settings() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var save_svc := tree.root.get_node_or_null("SaveService")
		if save_svc != null and save_svc.has_method("set_save_path_for_test"):
			save_svc.call("set_save_path_for_test", QA_SAVE_TEST_PATH)
	var settings := _get_settings_service()
	if settings != null:
		settings.call("set_settings_path_for_test", QA_SETTINGS_TEST_PATH)
		settings.call("reset_to_defaults")
	return settings

func _restore_settings(settings: Node) -> void:
	if settings != null and is_instance_valid(settings):
		settings.call("set_animation_speed_scale", 1.0, false)
		settings.call("set_reduce_motion", false, false)
		settings.call("set_settings_path_for_test", "")
	if FileAccess.file_exists(QA_SETTINGS_TEST_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(QA_SETTINGS_TEST_PATH))
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var save_svc := tree.root.get_node_or_null("SaveService")
		if save_svc != null and save_svc.has_method("set_save_path_for_test"):
			save_svc.call("set_save_path_for_test", "")
	if FileAccess.file_exists(QA_SAVE_TEST_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(QA_SAVE_TEST_PATH))

func _count_named_nodes(root: Node, target_name: String) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	var count: int = 0
	if root.name == target_name and not root.is_queued_for_deletion():
		count += 1
	for child in root.get_children():
		count += _count_named_nodes(child, target_name)
	return count

# ==============================================================================
# 用例 1：TweenGroup 生命周期管理 + BoardAnimationScheduler 三种模式与无 Autoload 安全回退
# ==============================================================================
func test_qa_111_1_tween_group_and_scheduler_modes_and_fallback() -> void:
	print("\n  >>> [QA-111-01] TweenGroup 追踪/替换/销毁 + Scheduler 三模式(NORMAL/FAST_FORWARD/INSTANT)与 cancel_all")
	var tree := Engine.get_main_loop() as SceneTree
	var settings := _setup_isolated_settings()

	var host := Control.new()
	host.name = "QA111Host"
	tree.root.add_child(host)
	await tree.process_frame

	# 1. TweenGroup 标签替换、FX 托管、kill_all() 零泄漏
	var group := TweenGroup.new()
	var tw1 := group.create_tween(host, &"hover_tag")
	assert_not_null(tw1, "有效已入树宿主应创建受控 Tween")
	tw1.tween_property(host, "modulate:a", 0.5, 1.0)

	var tw2 := group.create_tween(host, &"hover_tag", true)
	assert_not_null(tw2, "同名标签 replace_existing=true 应创建新 Tween")
	tw2.tween_property(host, "modulate:a", 0.2, 1.0)
	assert_false(tw1.is_running(), "同名标签覆盖后旧 Tween 必须立即停止运行 (kill)")
	assert_true(tw2.is_valid(), "新 Tween 必须保持有效")
	assert_equal(group.get_active_count(), 1, "同 tag 替换后活跃 Tween 数必须仍为 1")
	await tree.process_frame
	assert_false(tw1.is_valid(), "跨帧后被 kill 的旧 Tween is_valid() 必须为 false")

	var fx := Label.new()
	fx.name = "TempFX"
	host.add_child(fx)
	group.track_fx_node(fx)
	assert_equal(group.get_tracked_fx_count(), 1, "track_fx_node 后托管 FX 数量应为 1")

	group.kill_all()
	assert_equal(group.get_active_count(), 0, "kill_all() 后活跃 Tween 必须归零")
	assert_equal(group.get_tracked_fx_count(), 0, "kill_all() 后托管 FX 节点必须立即清理")

	# 未入树宿主安全返回 null
	var unmounted := Control.new()
	assert_true(group.create_tween(unmounted, &"bad") == null, "未入树宿主调用 create_tween 必须安全返回 null")
	unmounted.free()

	# 验证无覆盖且无设置修改时回退默认参数；以及真实缺失 /root/SettingsService 时的零报错回退
	var resolved_default := TweenGroup.resolve_params(null, -1.0, null)
	assert_true(is_equal_approx(float(resolved_default["speed_scale"]), 1.0), "默认 speed_scale 应为 1.0")
	assert_false(bool(resolved_default["reduce_motion"]), "默认 reduce_motion 应为 false")

	var orig_settings := _get_settings_service()
	if orig_settings != null:
		orig_settings.set("animation_speed_scale", 2.5)
		orig_settings.set("reduce_motion", true)
		orig_settings.name = &"_QA111HiddenSettings"
		var no_al_group := TweenGroup.new()
		var no_al_sched := BoardAnimationScheduler.new()
		var no_al_sync := PresentationSyncController.new()
		assert_true(is_equal_approx(no_al_group.get_effective_speed_scale(), 1.0), "缺失 SettingsService Autoload 时 TweenGroup 必须安全回退 speed_scale=1.0")
		assert_false(no_al_group.is_reduce_motion(), "缺失 SettingsService Autoload 时 TweenGroup 必须安全回退 reduce_motion=false")
		assert_true(is_equal_approx(no_al_sched.get_effective_speed_scale(), 1.0), "缺失 SettingsService Autoload 时 Scheduler 必须安全回退 speed_scale=1.0")
		assert_false(no_al_sched.is_reduce_motion(), "缺失 SettingsService Autoload 时 Scheduler 必须安全回退 reduce_motion=false")
		assert_true(is_equal_approx(no_al_sync._get_timeout_multiplier(), 1.0), "缺失 SettingsService Autoload 时 SyncController 超时乘数必须回退 1.0")
		no_al_sched.free()
		no_al_sync.free()
		orig_settings.name = &"SettingsService"
		orig_settings.set("animation_speed_scale", 1.0)
		orig_settings.set("reduce_motion", false)

	# 2. BoardAnimationScheduler 三模式与信号流
	var sched := BoardAnimationScheduler.new()
	host.add_child(sched)
	sched.setup(null, host)

	# 2a. INSTANT 模式：零等待瞬时完成 + 必须执行语义回调
	sched.set_playback_mode(BoardAnimationScheduler.PlaybackMode.INSTANT)
	var seq_log: Array[String] = []
	var seq_done_flag := [false]
	sched.play_sequence(&"qa_seq_instant", [
		func(step_done: Callable, ctx: Dictionary):
			assert_true(bool(ctx["instant"]), "INSTANT 模式下 task_ctx.instant 必须为 true")
			seq_log.append("s1")
			step_done.call(),
		func(step_done: Callable, _ctx: Dictionary):
			seq_log.append("s2")
			step_done.call()
	], 2.0, func(): seq_done_flag[0] = true)
	assert_equal(seq_log, ["s1", "s2"], "INSTANT 模式序列步骤必须严格按序同步触发")
	assert_true(seq_done_flag[0], "INSTANT 模式序列完成后必须同步触发 on_complete")
	assert_false(sched.is_busy(), "INSTANT 序列结束后 scheduler 不得处于忙碌态")

	# 2b. FAST_FORWARD 模式：经过真实 Tween 帧推进 + 并发屏障 play_parallel
	sched.set_deterministic_fast_forward(true, 20.0)
	var finished_signals: Array = []
	sched.task_finished.connect(func(tid: int, tag: StringName, cancelled: bool):
		finished_signals.append({"id": tid, "tag": tag, "cancelled": cancelled})
	)
	var parallel_done := [false]
	var branch_order: Array[String] = []
	sched.play_parallel(&"qa_parallel_ff", [
		func(step_done: Callable, ctx: Dictionary):
			var g: TweenGroup = ctx["group"]
			var tw := g.create_tween(host, &"b1")
			tw.tween_property(host, "scale:x", 1.1, 0.2)
			tw.finished.connect(func():
				branch_order.append("fast")
				step_done.call()
			, CONNECT_ONE_SHOT),
		func(step_done: Callable, ctx: Dictionary):
			var g: TweenGroup = ctx["group"]
			var tw := g.create_tween(host, &"b2")
			tw.tween_property(host, "scale:y", 1.1, 0.4)
			tw.finished.connect(func():
				branch_order.append("slow")
				step_done.call()
			, CONNECT_ONE_SHOT)
	], 2.0, func(): parallel_done[0] = true)
	assert_true(sched.is_busy(), "FAST_FORWARD 并发动画启动当帧应处于忙碌态")

	var ff_frames := 0
	while sched.is_busy() and ff_frames < 120:
		await tree.process_frame
		ff_frames += 1
	assert_false(sched.is_busy(), "20x FAST_FORWARD 并发动画必须在极短帧数内完成")
	assert_true(parallel_done[0], "所有并发分支完成后必须触发 on_complete")
	assert_equal(branch_order, ["fast", "slow"], "并发屏障必须等最慢分支完成才收尾")
	assert_equal(sched.get_active_tween_count(), 0, "并发完成后 scheduler 活跃 Tween 必须归零")

	# 2c. cancel_all() 取消不触发业务 on_complete 且零泄漏
	sched.set_playback_mode(BoardAnimationScheduler.PlaybackMode.NORMAL)
	var cancelled_cb_triggered := [false]
	var leak_fx := Label.new()
	leak_fx.name = "CancelledFX"
	host.add_child(leak_fx)
	sched.track_fx_node(leak_fx)
	sched.play_blocking(&"qa_cancel_me", func(_done: Callable, ctx: Dictionary):
		var g: TweenGroup = ctx["group"]
		var tw := g.create_tween(host, &"long_tw")
		tw.tween_property(host, "position:x", 50.0, 5.0)
	, 5.0, func(): cancelled_cb_triggered[0] = true)
	assert_true(sched.is_busy(), "NORMAL 阻塞任务运行中 is_busy() 必须为 true")
	sched.cancel_all()
	await tree.process_frame
	assert_false(sched.is_busy(), "cancel_all() 后 scheduler 必须立刻空闲")
	assert_equal(sched.get_active_tween_count(), 0, "cancel_all() 后活跃 Tween 必须归零")
	assert_equal(sched.get_tracked_fx_count(), 0, "cancel_all() 后托管 FX 必须清空")
	assert_false(cancelled_cb_triggered[0], "被 cancel_all() 中止的任务严禁执行业务 on_complete")
	assert_true(finished_signals.size() >= 2 and bool(finished_signals[-1]["cancelled"]), "cancel_all() 必须发射 cancelled=true 的 task_finished 信号")

	host.queue_free()
	await tree.process_frame
	_restore_settings(settings)

# ==============================================================================
# 用例 2：宝石净化 + 第4颗星胜利序列锁（防 GameOverDialog 抢弹与连接顺序竞态消除）
# ==============================================================================
func test_qa_111_2_jewel_purify_4th_star_victory_sync_barrier() -> void:
	print("\n  >>> [QA-111-02] Main.tscn 端到端：宝石净化 + 第4颗星胜利序列锁防 GameOverDialog 抢弹")
	var tree := Engine.get_main_loop() as SceneTree
	var settings := _setup_isolated_settings()

	var main: Main = PREFAB_MAIN.instantiate()
	var stage := await _mount_in_1080p_stage(main)
	main.router.set_mode(SceneRouter.GameMode.SOLO_GOLEM)
	main.current_run_config = StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR")
	main.start_gameplay("STAGE_A_NATURE_STAR", 11102)
	await tree.process_frame
	await tree.process_frame

	var engine := main.engine
	var bv := main.board_view
	var sync := main.presentation_sync
	var sched := bv.anim_scheduler

	assert_not_null(sync, "Main 必须挂载 PresentationSyncController")
	assert_not_null(sched, "BoardView 必须挂载 BoardAnimationScheduler")
	assert_false(
		engine.get_events().presentation_sync_requested.is_connected(bv._on_presentation_sync_requested),
		"注入 sync_controller 后 BoardView 必须断开引擎直连，消除连接顺序竞态"
	)
	assert_true(
		sync.sync_batch_dispatched.is_connected(bv._on_sync_batch_dispatched),
		"BoardView 必须连接 sync_controller.sync_batch_dispatched"
	)

	# 开启真实同步阻塞（非自动跳过），并使用适度倍速以稳定捕获飞行中段与星标串联段
	sync.auto_skip_in_headless = false
	sched.set_deterministic_fast_forward(true, 4.0)

	var st := engine.get_state()
	# 预置神殿前 2 位已净化、第 3 位已复苏待净化；同时点亮星 3、星 5，使当前已有 2 星 + 触发星 1 = 3 星？
	# 改为点亮星 3、星 5、星 6 共 3 颗星，此时通过制宝 RECIPE_1 净化第 3 位直接凑齐前 3 位点亮第 4 颗星 (STAR_INDEX_1) 触发胜利！
	var et_keys := st.eternals.keys()
	st.revival_shrine.clear()
	for i in range(3):
		var eid: StringName = et_keys[i]
		var et := st.get_eternal(eid)
		et.revive_into_shrine(i)
		if i < 2:
			et.purify()
		st.revival_shrine.append(eid)
	var target_et_id: StringName = et_keys[2]

	st.resources.award_star(ObjectiveTracker.STAR_INDEX_3)
	st.resources.award_star(ObjectiveTracker.STAR_INDEX_5)
	st.resources.award_star(ObjectiveTracker.STAR_INDEX_6)
	assert_equal(st.resources.star_count, 3, "制宝前必须已累计 3 颗黄金星")

	var seat_id := st.current_seat_id
	var c1 := _inject_hand_number(st, seat_id, "MAT1", 2, CardDefinition.CardColor.RED)
	var c2 := _inject_hand_number(st, seat_id, "MAT2", 7, CardDefinition.CardColor.BLUE)
	bv.refresh_all()
	await tree.process_frame

	# 监听 sync_batch_dispatched 发射瞬间的输入锁状态
	var dispatch_spy := {"count": 0, "locked_at_emit": false}
	sync.sync_batch_dispatched.connect(func(_sid: int, _ctx: Dictionary):
		dispatch_spy["count"] += 1
		dispatch_spy["locked_at_emit"] = bv.state_machine.is_input_locked
	)

	# 通过黑盒交互流点击制宝 -> 选2张素材 -> 确认 -> 点第 3 个神座
	bv.btn_mode_craft.pressed.emit()
	await tree.process_frame
	var cv1: Control = bv.hand_card_nodes.get(c1.instance_id, null)
	var cv2: Control = bv.hand_card_nodes.get(c2.instance_id, null)
	assert_not_null(cv1, "素材卡 1 视图必须存在")
	assert_not_null(cv2, "素材卡 2 视图必须存在")
	cv1.card_clicked.emit(cv1)
	await tree.process_frame
	cv2.card_clicked.emit(cv2)
	await tree.process_frame
	bv.btn_confirm_craft.pressed.emit()
	await tree.process_frame

	bv._on_shrine_slot_selected(2, target_et_id)

	# 刚提交瞬间：验证同步派发、输入锁定、序列激活，且 GameOverDialog 绝未抢弹！
	assert_equal(dispatch_spy["count"], 1, "应恰好派发 1 次 sync_batch_dispatched")
	assert_true(dispatch_spy["locked_at_emit"], "sync_batch_dispatched 发射瞬间 InputStateMachine 必须已锁定")
	assert_true(engine.is_awaiting_presentation(), "动画期间引擎必须处于 AWAITING_PRESENTATION")
	assert_true(sched.has_active_task(&"jewel_purify_sequence"), "必须激活 jewel_purify_sequence 串联任务")
	assert_true(
		main.game_over_dialog == null or not main.game_over_dialog.visible,
		"宝石净化飞行与星标串联未完成前严禁 GameOverDialog 抢弹"
	)
	assert_true(_count_named_nodes(main, "FlyingJewelPurifyFX") >= 1, "飞行期间必须存在 FlyingJewelPurifyFX")

	# 推进部分帧（动画进行中）继续断言无抢弹
	await tree.process_frame
	await tree.process_frame
	if sched.is_busy():
		assert_true(bv.state_machine.is_input_locked, "串联序列播放途中输入锁必须保持锁定")
		assert_true(
			main.game_over_dialog == null or not main.game_over_dialog.visible,
			"序列播放途中严禁 GameOverDialog 抢弹"
		)

	# 等待调度器全序列收尾 + 帧推进完成胜利信号派发
	var guard_frames := 0
	while (sched.is_busy() or sync.is_busy()) and guard_frames < 240:
		await tree.process_frame
		guard_frames += 1
	await tree.process_frame
	await tree.process_frame

	assert_false(engine.is_awaiting_presentation(), "序列完成后引擎必须结束 AWAITING_PRESENTATION")
	assert_false(bv.state_machine.is_input_locked, "序列完成后 InputStateMachine 输入锁必须恢复 false")
	assert_equal(st.resources.star_count, 4, "制宝净化第 3 位永恒者后星数必须为 4")
	assert_true(st.is_victory, "游戏状态必须已裁定胜利")
	assert_not_null(main.game_over_dialog, "动画全部完成后必须创建 GameOverDialog")
	assert_true(main.game_over_dialog.visible, "动画全部完成后 GameOverDialog 必须正式弹出")
	assert_equal(_count_named_nodes(main, "FlyingJewelPurifyFX"), 0, "动画结束后 FlyingJewelPurifyFX 必须彻底销毁无残留")
	assert_equal(sched.get_active_tween_count(), 0, "动画结束后 scheduler 活跃 Tween 必须归零")

	await _unmount_stage(stage)
	_restore_settings(settings)

# ==============================================================================
# 用例 3：BoardRevivalCoordinator 复苏飞行预提交锁阻断连点双飞
# ==============================================================================
func test_qa_111_3_revival_flight_pre_command_lock_anti_spam() -> void:
	print("\n  >>> [QA-111-03] BoardRevivalCoordinator 复苏飞行预提交锁 (acquire_pre_command_lock) 阻断飞行期间连点")
	var tree := Engine.get_main_loop() as SceneTree
	var settings := _setup_isolated_settings()

	var main: Main = PREFAB_MAIN.instantiate()
	var stage := await _mount_in_1080p_stage(main)
	main.router.set_mode(SceneRouter.GameMode.SOLO_GOLEM)
	main.current_run_config = StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR")
	main.start_gameplay("STAGE_A_NATURE_STAR", 11103)
	await tree.process_frame
	await tree.process_frame

	var engine := main.engine
	var st := engine.get_state()
	var bv := main.board_view
	var sync := main.presentation_sync
	var sched := bv.anim_scheduler

	sync.auto_skip_in_headless = false
	# 2x 倍速让 0.42s 飞行约 ~0.21s，足够在飞行途中连点打压
	sched.set_deterministic_fast_forward(true, 2.0)

	# 构造山脉行第 1 轮前 3 槽已填，打入第 4 槽触发永恒者复苏二选一
	st.field.row_laps[FieldState.ROW_MOUNTAIN] = 0
	st.field.row_capacities[FieldState.ROW_MOUNTAIN] = FieldState.MIN_SLOTS_PER_ROW
	var colors := [CardDefinition.CardColor.RED, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.GREEN]
	for s in range(3):
		var c := st.create_card_instance(_make_number_def("REV_%d" % s, s + 1, colors[s]), -1)
		CardZones.move_card(st, c.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_MOUNTAIN, "slot": s})
	var fill_card := _inject_hand_number(st, st.current_seat_id, "REV_FILL", 4, CardDefinition.CardColor.YELLOW)
	bv.refresh_all()
	await tree.process_frame

	var fill_cv: Control = bv.hand_card_nodes.get(fill_card.instance_id, null)
	assert_not_null(fill_cv, "填满山脉第 4 槽的手牌视图必须存在")
	fill_cv.card_clicked.emit(fill_cv)
	await tree.process_frame
	bv.field_slot_nodes[FieldState.ROW_MOUNTAIN][3].slot_clicked.emit(FieldState.ROW_MOUNTAIN, 3, false)

	# 等待第一段同步完成进入 AWAITING_REVIVAL_CHOICE
	var wait_f := 0
	while (sched.is_busy() or sync.is_busy()) and wait_f < 180:
		await tree.process_frame
		wait_f += 1
	await tree.process_frame

	assert_equal(st.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "填满行后必须进入 AWAITING_REVIVAL_CHOICE")
	var shrine_before := st.revival_shrine.size()
	var row0_views: Array = bv.row_eternal_nodes[FieldState.ROW_MOUNTAIN]
	assert_true(row0_views.size() >= 2, "山脉行应至少有 2 位候选永恒者")
	var ev1: EternalCardView = row0_views[0]
	var ev2: EternalCardView = row0_views[1]
	var id1 := ev1.eternal_id
	var id2 := ev2.eternal_id

	# 点击第一位候选永恒者，触发复苏飞行预提交锁
	ev1.eternal_clicked.emit(ev1)
	assert_true(bv.state_machine.is_input_locked, "点击候选永恒者启动飞行瞬间，InputStateMachine.is_input_locked 必须为 true")
	assert_true(sync.is_busy(), "飞行预提交锁期间 PresentationSyncController.is_busy() 必须为 true")
	assert_equal(sync.get_active_pre_lock_count(), 1, "必须持有一个活跃 pre_command_lock")
	assert_true(sched.has_active_task(&"revival_flight"), "调度器必须激活 revival_flight 任务")

	# 飞行中途逆向连点第二位候选永恒者 5 次，并尝试点击模式按钮
	await tree.process_frame
	for _spam in range(5):
		ev2.eternal_clicked.emit(ev2)
	bv.btn_mode_give.pressed.emit()
	assert_equal(st.revival_shrine.size(), shrine_before, "飞行期间严禁提前提交 ChooseRevivalEternalCommand")
	assert_equal(sync.get_active_pre_lock_count(), 1, "连点第二候选不得产生第二个 pre_command_lock 或双飞")

	# 等待飞行与后续同步全部完成
	var fly_f := 0
	while (sched.is_busy() or sync.is_busy()) and fly_f < 180:
		await tree.process_frame
		fly_f += 1
	await tree.process_frame
	await tree.process_frame

	assert_false(bv.state_machine.is_input_locked, "复苏命令提交并同步完成后输入锁必须恢复 false")
	assert_false(sync.is_busy(), "同步器必须回到空闲状态")
	assert_equal(sync.get_active_pre_lock_count(), 0, "pre_command_lock 必须已彻底释放")
	assert_equal(st.revival_shrine.size(), shrine_before + 1, "神殿必须只增加 1 位复苏永恒者（杜绝双飞）")
	assert_true(st.revival_shrine.has(id1) and not st.revival_shrine.has(id2), "神殿入驻的必须是首次点击的 %s" % id1)

	await _unmount_stage(stage)
	_restore_settings(settings)

# ==============================================================================
# 用例 4：SettingsService 倍速 (2.0x / 0.5x 慢放超时倍率缩放) 与 reduce_motion 联动
# ==============================================================================
func test_qa_111_4_settings_speed_scale_slowmo_and_reduce_motion() -> void:
	print("\n  >>> [QA-111-04] SettingsService 2.0x/0.5x 慢放超时缩放与 reduce_motion 联动验证")
	var tree := Engine.get_main_loop() as SceneTree
	var settings := _setup_isolated_settings()
	assert_not_null(settings, "运行环境下必须存在 /root/SettingsService")

	# 1. 验证 0.5x 慢放下 PresentationSyncController 动态超时乘数与抗误超时
	var stage_ctrl := Control.new()
	stage_ctrl.name = "QA111SettingsStage"
	tree.root.add_child(stage_ctrl)

	var eng := GameEngine.new()
	eng.set_presentation_sync_enabled(true)
	eng.initialize_stage_a(StageRunConfig.create_solo_golems(), 11104)
	var sm := InputStateMachine.new(eng)

	var sync := PresentationSyncController.new()
	sync.auto_skip_in_headless = false
	sync.max_batch_timeout_sec = 0.4 # 基础批次超时 0.4s，0.5x 慢放下应放大到 0.8s
	stage_ctrl.add_child(sync)
	sync.setup(eng, sm)

	var sched := BoardAnimationScheduler.new()
	stage_ctrl.add_child(sched)
	sched.setup(sync, stage_ctrl)

	settings.call("set_animation_speed_scale", 0.5, false)
	await tree.process_frame
	assert_true(is_equal_approx(sched.get_effective_speed_scale(), 0.5), "0.5x 下调度器有效速率应为 0.5")

	var slow_timed_out := [false]
	sync.sync_batch_finished.connect(func(_sid: int, timed_out: bool):
		slow_timed_out[0] = timed_out
	)

	# 通过内部调度一个 0.25s 基准动画（在 0.5x 下实跑约 0.50s，超过基础 max_batch_timeout_sec=0.4s，但小于放大后的 0.8s）
	var ticket := sync.acquire_ticket("slowmo_test", 0.35) # 0.35 * 2 = 0.70s
	sync._on_presentation_sync_requested(1, {})
	# 模拟动画在 0.48s 时才完成（若没有 2x 超时缩放必触发 0.4s Watchdog 超时！）
	await tree.create_timer(0.48).timeout
	assert_true(sync.is_busy(), "0.5x 慢放下 0.48s 时不应触发 0.4s 原超时误杀，同步器仍须保持忙碌")
	sync.release_ticket(ticket)
	await tree.process_frame
	assert_false(slow_timed_out[0], "0.5x 慢放动画在放大后的超时窗口内正常结束时 timed_out 必须为 false")
	assert_false(sync.is_busy(), "慢放票据释放后同步器必须正常空闲")

	# 2. 验证 2.0x 倍速对比（0.3s 基准动画在 2.0x 下应显著快于 0.22s 完成）
	settings.call("set_animation_speed_scale", 2.0, false)
	await tree.process_frame
	assert_true(is_equal_approx(sched.get_effective_speed_scale(), 2.0), "2.0x 下调度器有效速率应为 2.0")
	var t_start_msec := Time.get_ticks_msec()
	var fast_done := [false]
	sched.play_blocking(&"speed_2x", func(ctx: Dictionary) -> Tween:
		var tw: Tween = (ctx["group"] as TweenGroup).create_tween(stage_ctrl, &"spd")
		tw.tween_property(stage_ctrl, "modulate:a", 0.8, 0.3)
		return tw
	, 2.0, func(): fast_done[0] = true)
	var f2 := 0
	while not fast_done[0] and f2 < 120:
		await tree.process_frame
		f2 += 1
	var elapsed_2x_sec := float(Time.get_ticks_msec() - t_start_msec) / 1000.0
	assert_true(fast_done[0] and elapsed_2x_sec < 0.25, "2.0x 倍速下 0.3s 动画实测耗时 (%.3fs) 应显著低于 0.25s" % elapsed_2x_sec)

	# 3. 验证 reduce_motion = true：屏蔽无限循环脉冲 + CardAnimator 回调 100% 触发且清理 FX
	settings.call("set_reduce_motion", true, false)
	await tree.process_frame
	assert_true(sched.is_reduce_motion(), "开启 reduce_motion 后调度器必须同步感知")

	var slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
	stage_ctrl.add_child(slot)
	slot.setup(0, 0, false)
	slot.set_legal(true)
	await tree.process_frame
	assert_true(slot.pulse_tween == null or not slot.pulse_tween.is_valid(), "reduce_motion=true 时 CardSlot.set_legal 不得启动无限循环 pulse_tween")
	assert_equal(slot._tween_group.get_active_count(), 0, "reduce_motion=true 时 CardSlot 活跃脉冲 Tween 数必须为 0")

	var test_group := TweenGroup.new()
	var card_node := Control.new()
	card_node.size = Vector2(114, 158)
	stage_ctrl.add_child(card_node)

	var spin_log: Array[String] = []
	CardAnimator.animate_card_spin_180(
		card_node, tree,
		func(): spin_log.append("halfway"),
		func(): spin_log.append("finished"),
		test_group
	)
	var flip_log: Array[String] = []
	CardAnimator.animate_terrain_card_flip(
		card_node, tree,
		func(): flip_log.append("halfway"),
		func(): flip_log.append("finished"),
		test_group
	)
	var jewel_log: Array[String] = []
	CardAnimator.animate_jewel_fly_and_purify(
		Vector2(50, 50), card_node, stage_ctrl, tree, 0.48,
		func(): jewel_log.append("finished"),
		Vector2(300, 120),
		func(): jewel_log.append("impact"),
		test_group
	)

	var rm_frames := 0
	while (spin_log.size() < 2 or flip_log.size() < 2 or jewel_log.size() < 2) and rm_frames < 120:
		await tree.process_frame
		rm_frames += 1
	await tree.process_frame

	assert_equal(spin_log, ["halfway", "finished"], "reduce_motion=true 下 animate_card_spin_180 仍须 100% 触发 halfway 与 finished")
	assert_equal(flip_log, ["halfway", "finished"], "reduce_motion=true 下 animate_terrain_card_flip 仍须 100% 触发 halfway 与 finished")
	assert_equal(jewel_log, ["impact", "finished"], "reduce_motion=true 下 animate_jewel_fly_and_purify 仍须 100% 触发 impact 与 finished")
	assert_equal(_count_named_nodes(stage_ctrl, "FlyingJewelPurifyFX"), 0, "reduce_motion=true 下 FlyingJewelPurifyFX 必须正常销毁无残留")

	stage_ctrl.queue_free()
	await tree.process_frame
	_restore_settings(settings)

# ==============================================================================
# 用例 5：Watchdog 死锁自动恢复 + force_flush() 幂等性 + Main 连续重开 5 次零泄漏
# ==============================================================================
func test_qa_111_5_watchdog_deadlock_force_flush_and_restart_churn() -> void:
	print("\n  >>> [QA-111-05] Watchdog 防死锁兜底 + force_flush 幂等性 + Main 连续重开 5 次零泄漏")
	var tree := Engine.get_main_loop() as SceneTree
	var settings := _setup_isolated_settings()

	var main: Main = PREFAB_MAIN.instantiate()
	var stage := await _mount_in_1080p_stage(main)
	main.router.set_mode(SceneRouter.GameMode.SOLO_GOLEM)
	main.current_run_config = StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR")
	main.start_gameplay("STAGE_A_NATURE_STAR", 11105)
	await tree.process_frame
	await tree.process_frame

	var engine := main.engine
	var bv := main.board_view
	var sync := main.presentation_sync
	var sched := bv.anim_scheduler

	# 1. Watchdog 死锁恢复验证：注入永不回调 step_done 的卡死步骤
	sync.auto_skip_in_headless = false
	sync.max_batch_timeout_sec = 0.25
	var timeout_events := []
	sync.sync_batch_finished.connect(func(sid: int, timed_out: bool):
		timeout_events.append({"sid": sid, "timed_out": timed_out})
	)

	var stuck_complete := [false]
	sync._on_presentation_sync_requested(99, {})
	# 假装引擎等待同步（直接用真实合法行动更稳，先测试 sync+sched 联动；再执行真实回合）
	sync.force_flush()

	# 构造真实同步挂起：打一张合法牌并在 sync_batch_dispatched 中启动一个永不回调的卡死步骤
	var st := engine.get_state()
	var legal_card := _inject_hand_number(st, st.current_seat_id, "WD_PLAY", 1, CardDefinition.CardColor.RED)
	bv.refresh_all()
	await tree.process_frame

	var inject_stuck := [true]
	sync.sync_batch_dispatched.connect(func(_sid: int, _ctx: Dictionary):
		if inject_stuck[0]:
			inject_stuck[0] = false
			sched.play_blocking(&"qa_stuck_task", func(_done: Callable, ctx: Dictionary):
				var tw: Tween = (ctx["group"] as TweenGroup).create_tween(bv, &"stuck_forever")
				tw.tween_property(bv, "modulate:a", 0.99, 10.0)
			, 0.2, func(): stuck_complete[0] = true)
	)

	var l_cv: Control = bv.hand_card_nodes.get(legal_card.instance_id, null)
	l_cv.card_clicked.emit(l_cv)
	await tree.process_frame
	var empty_slot := st.field.get_first_empty_slot(FieldState.ROW_MOUNTAIN)
	assert_true(empty_slot >= 0, "山脉行应有空位出牌")
	bv.field_slot_nodes[FieldState.ROW_MOUNTAIN][empty_slot].slot_clicked.emit(FieldState.ROW_MOUNTAIN, empty_slot, false)

	assert_true(engine.is_awaiting_presentation(), "Watchdog 超时前引擎应处于等待态")
	assert_true(sched.is_busy(), "Watchdog 超时前调度器应卡死忙碌")

	await tree.create_timer(0.36).timeout
	await tree.process_frame

	assert_false(sync.is_busy(), "Watchdog 超时后 sync_controller 必须强制放行")
	assert_false(sched.is_busy(), "Watchdog 超时后必须联动调用 scheduler.cancel_all() 清理卡死任务")
	assert_equal(sched.get_active_tween_count(), 0, "Watchdog 放行后卡死 Tween 必须被中止归零")
	assert_false(stuck_complete[0], "Watchdog 强杀的卡死任务不得触发业务 on_complete")
	assert_false(bv.state_machine.is_input_locked, "Watchdog 放行后输入锁必须解除")
	assert_false(engine.is_awaiting_presentation(), "Watchdog 放行后引擎必须推进脱离等待态")
	assert_true(timeout_events.size() >= 1 and bool(timeout_events[-1]["timed_out"]), "Watchdog 放行必须发射 timed_out=true")

	# 幂等性验证：连续多次 force_flush() + 重复 release_ticket 不报错不推进回合
	var seat_after_watchdog := st.current_seat_id
	sync.force_flush()
	sync.force_flush()
	sync.release_ticket(999999)
	assert_equal(st.current_seat_id, seat_after_watchdog, "重复 force_flush() 必须幂等，不得误推进回合")

	# 2. Main 连续重开 5 次（每次都在动画播放中途重开）
	for round_idx in range(5):
		main.start_gameplay("STAGE_A_NATURE_STAR", 11110 + round_idx)
		await tree.process_frame
		main.presentation_sync.auto_skip_in_headless = false
		var cur_bv := main.board_view
		var cur_st := main.engine.get_state()
		var cur_sched := cur_bv.anim_scheduler
		# 触发一个阻塞动画与槽位脉冲后立即在半途切入下一局重开
		cur_sched.play_blocking(&"mid_flight", func(_d: Callable, ctx: Dictionary):
			var fx_node := Label.new()
			fx_node.name = "FlyingJewelPurifyFX"
			cur_bv.add_child(fx_node)
			(ctx["group"] as TweenGroup).track_fx_node(fx_node)
			var tw := (ctx["group"] as TweenGroup).create_tween(cur_bv, &"churn")
			tw.tween_property(cur_bv, "modulate:a", 0.9, 2.0)
		, 3.0)
		if cur_bv.field_slot_nodes.size() > 0 and cur_bv.field_slot_nodes[0].size() > 0:
			cur_bv.field_slot_nodes[0][0].set_legal(true)
		assert_true(cur_sched.is_busy(), "第 %d 次重开前阻塞动画应正在运行" % round_idx)
		assert_equal(cur_st.turn_count, 1, "每局重开初始回合数应复位为 1")

	main._clear_screens()
	await tree.process_frame
	await tree.process_frame
	assert_equal(_count_named_nodes(main, "FlyingJewelPurifyFX"), 0, "连续重开 5 次并 _clear_screens 后零残留 FlyingJewelPurifyFX")

	await _unmount_stage(stage)
	_restore_settings(settings)

# ==============================================================================
# 用例 6：Class B 全组件 _exit_tree() 清理零报错 + 1920x1080 几何审计 + 静态架构守卫
# ==============================================================================
func test_qa_111_6_class_b_cleanup_geometry_audit_and_static_guards() -> void:
	print("\n  >>> [QA-111-06] Class B 全组件 _exit_tree() 清理 + 1920x1080 几何审计 + 静态守卫")
	var tree := Engine.get_main_loop() as SceneTree
	var settings := _setup_isolated_settings()

	var sandbox := Control.new()
	sandbox.name = "QA111ClassBSandbox"
	sandbox.size = Vector2(1920, 1080)
	tree.root.add_child(sandbox)
	await tree.process_frame

	var test_engine := GameEngine.new()
	var st := test_engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 11106)
	var num_card := _inject_hand_number(st, 0, "CB_NUM", 5, CardDefinition.CardColor.GREEN)

	var ab_def := CardDefinition.new()
	ab_def.card_id = &"QA111_AB"
	ab_def.card_type = CardDefinition.CardType.ABILITY
	ab_def.ability_id = &"ABILITY_PHOENIX"
	ab_def.eternal_group = &"ET_PHOENIX"
	var ab_card := st.create_card_instance(ab_def, 0)

	# 实例化并激活动画后，逐一移除并销毁，检查 TweenGroup 活跃计数全部归零
	var groups_to_check: Array[TweenGroup] = []

	var ncv: NumberCardView = PREFAB_NUMBER_CARD.instantiate()
	sandbox.add_child(ncv)
	ncv.setup_from_instance(num_card)
	ncv.set_selected(true)
	ncv._on_mouse_entered()
	groups_to_check.append(ncv._tween_group)

	var acv: AbilityCardView = PREFAB_ABILITY_CARD.instantiate()
	sandbox.add_child(acv)
	acv.setup_from_instance(ab_card)
	acv._on_mouse_entered()
	groups_to_check.append(acv._tween_group)

	var ecv: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	sandbox.add_child(ecv)
	ecv.display_context = EternalCardView.DisplayContext.REVIVAL_SHRINE
	ecv.setup_from_state(st.get_eternal(&"ET_PHOENIX"))
	ecv.set_revival_candidate(true)
	groups_to_check.append(ecv._tween_group)

	var cslot: CardSlot = PREFAB_CARD_SLOT.instantiate()
	sandbox.add_child(cslot)
	cslot.setup(0, 0, false)
	cslot.set_legal(true)
	groups_to_check.append(cslot._tween_group)

	var seat_panel: PlayerSeatPanel = PREFAB_SEAT_PANEL.instantiate()
	sandbox.add_child(seat_panel)
	seat_panel.set_targetable(true)
	groups_to_check.append(seat_panel._tween_group)

	var tok: ResourceToken = PREFAB_TOKEN.instantiate()
	sandbox.add_child(tok)
	tok.set_token(ResourceToken.TokenType.STAR, false)
	tok.flip_to(true, true)
	groups_to_check.append(tok._tween_group)

	var s_ab_slot := StageAbilitySlotScript.new()
	sandbox.add_child(s_ab_slot)
	s_ab_slot.set_legal(true)
	groups_to_check.append(s_ab_slot._tween_group)

	var t_slot: TerrainCardSlot = PREFAB_TERRAIN_SLOT.instantiate()
	sandbox.add_child(t_slot)
	t_slot.setup(0, &"TERRAIN_NONE", 2, false, true)
	t_slot.update_terrain(&"TERRAIN_HIGHLAND", 1, true)
	groups_to_check.append(t_slot._tween_group)

	var v_slot := VortexSlotScript.new()
	sandbox.add_child(v_slot)
	v_slot.set_legal(true)
	groups_to_check.append(v_slot._tween_group)

	var sc: StageCard = PREFAB_STAGE_CARD.instantiate()
	sandbox.add_child(sc)
	sc._on_mouse_entered()
	groups_to_check.append(sc._tween_group)

	var ho: TurnHandoverOverlay = PREFAB_HANDOVER.instantiate()
	sandbox.add_child(ho)
	ho.display_handover(1, "Golem B")
	groups_to_check.append(ho._tween_group)

	var tip: UniversalHoverTooltip = PREFAB_TOOLTIP.instantiate()
	sandbox.add_child(tip)
	var td := TooltipDataScript.new()
	td.title = "QA Tip"
	td.subtitle = "QA Subtitle"
	td.footer_hint = "QA Footer"
	tip.display(td, Vector2(400, 400))
	groups_to_check.append(tip._tween_group)

	var diff_dlg: DifficultyDialog = PREFAB_DIFFICULTY_DLG.instantiate()
	sandbox.add_child(diff_dlg)
	diff_dlg.open_for_stage("STAGE_A_NATURE_STAR")
	groups_to_check.append(diff_dlg._tween_group)

	var go_dlg: GameOverDialog = PREFAB_GAME_OVER_DLG.instantiate()
	sandbox.add_child(go_dlg)
	go_dlg.show_victory(3, 4)
	groups_to_check.append(go_dlg._tween_group)

	var p_dlg: PauseDialog = PREFAB_PAUSE_DLG.instantiate()
	sandbox.add_child(p_dlg)
	p_dlg.open_dialog()
	groups_to_check.append(p_dlg._tween_group)

	var pm_dlg: PlayerCountModal = PREFAB_PLAYER_MODAL.instantiate()
	sandbox.add_child(pm_dlg)
	pm_dlg.open_dialog()
	groups_to_check.append(pm_dlg._tween_group)

	var sb_dlg: StageBriefingDialog = PREFAB_BRIEFING_DLG.instantiate()
	sandbox.add_child(sb_dlg)
	sb_dlg.open_for_stage("STAGE_A_NATURE_STAR")
	groups_to_check.append(sb_dlg._tween_group)

	var sd_panel: StageDetailsPanel = PREFAB_DETAILS_PANEL.instantiate()
	sandbox.add_child(sd_panel)
	sd_panel.open_for_stage("STAGE_A_NATURE_STAR")
	groups_to_check.append(sd_panel._tween_group)

	var gr_dlg := GhostRevealDialogScript.new()
	sandbox.add_child(gr_dlg)
	gr_dlg.open_dialog(test_engine)
	groups_to_check.append(gr_dlg._tween_group)

	var vi_dlg := VortexInspectDialogScript.new()
	sandbox.add_child(vi_dlg)
	vi_dlg.open_dialog(test_engine, false, false)
	groups_to_check.append(vi_dlg._tween_group)

	await tree.process_frame

	# 在全部动画运行途中一次性拆除并释放全部 Class B 节点
	sandbox.get_parent().remove_child(sandbox)
	sandbox.queue_free()
	await tree.process_frame
	await tree.process_frame

	var leaked_groups := 0
	for grp in groups_to_check:
		if grp.get_active_count() != 0 or grp.get_tracked_fx_count() != 0:
			leaked_groups += 1
	assert_equal(leaked_groups, 0, "20 个 Class B 组件节点在动画中途销毁后全部 TweenGroup 活跃数与 FX 数必须归零")

	# 2. 1920x1080 Main 正常对局 + GameOverDialog 几何审计
	var main: Main = PREFAB_MAIN.instantiate()
	var stage := await _mount_in_1080p_stage(main)
	main.router.set_mode(SceneRouter.GameMode.SOLO_GOLEM)
	main.current_run_config = StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR")
	main.start_gameplay("STAGE_A_NATURE_STAR", 11107)
	await tree.process_frame
	await tree.process_frame

	var audit_board := UIGeometryAuditorScript.audit_tree(main.board_view, true)
	if not audit_board.passed:
		for issue in audit_board.issues:
			print("  [几何审计异常-Board] %s" % issue)
	assert_true(audit_board.passed, "1920x1080 牌桌对局态 UIGeometryAuditor 几何审计必须 100% 通过")

	main.game_over_dialog.show_victory(3, 4)
	await tree.create_timer(0.32).timeout
	await tree.process_frame
	var audit_gameover := UIGeometryAuditorScript.audit_tree(main.game_over_dialog, true)
	if not audit_gameover.passed:
		for issue in audit_gameover.issues:
			print("  [几何审计异常-GameOver] %s" % issue)
	assert_true(audit_gameover.passed, "1920x1080 结算弹窗态 UIGeometryAuditor 几何审计必须 100% 通过")

	await _unmount_stage(stage)

	# 3. 静态架构门禁：BoardView.gd 行数 <= 400 + scripts/core/** 零逆向依赖 + #115 is_sealed 守卫
	var bv_file := FileAccess.open("res://scenes/board/BoardView.gd", FileAccess.READ)
	assert_not_null(bv_file, "BoardView.gd 必须可读")
	var bv_text := bv_file.get_as_text()
	bv_file.close()
	var bv_line_count := bv_text.split("\n", true).size()
	if bv_text.ends_with("\n"):
		bv_line_count -= 1
	assert_true(bv_line_count <= 400, "BoardView.gd 物理行数 (%d) 必须 <= 400" % bv_line_count)

	var core_violations := _scan_core_for_forbidden_refs("res://scripts/core/")
	assert_equal(core_violations.size(), 0, "scripts/core/** 必须对 Node/Tween/SettingsService/BoardAnimationScheduler/TweenGroup 保持 0 引用 (发现: %s)" % str(core_violations))

	var slot_file := FileAccess.open("res://scenes/components/CardSlot.gd", FileAccess.READ)
	var slot_text := slot_file.get_as_text()
	slot_file.close()
	assert_true(slot_text.contains("is_sealed") and slot_text.contains("set_sealed"), "CardSlot.gd 必须保留 #115 is_sealed/set_sealed 守卫")

	_restore_settings(settings)

func _scan_core_for_forbidden_refs(dir_path: String) -> Array[String]:
	var violations: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return violations
	var regex := RegEx.new()
	regex.compile("\\b(Node|Control|SceneTree|Tween|TweenGroup|BoardAnimationScheduler|SettingsService|create_tween)\\b")
	dir.list_dir_begin()
	var fn := dir.get_next()
	while fn != "":
		if dir.current_is_dir():
			if not fn.begins_with("."):
				violations.append_array(_scan_core_for_forbidden_refs(dir_path + fn + "/"))
		elif fn.ends_with(".gd"):
			var fp := dir_path + fn
			var f := FileAccess.open(fp, FileAccess.READ)
			if f != null:
				var line_no := 0
				while not f.eof_reached():
					line_no += 1
					var line := f.get_line().strip_edges()
					if line.begins_with("#"):
						continue
					if regex.search(line) != null:
						violations.append("%s:%d -> %s" % [fp, line_no, line])
				f.close()
		fn = dir.get_next()
	dir.list_dir_end()
	return violations
