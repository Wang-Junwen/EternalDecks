# QA 独立异源验收测试：Task #94（表现层动画阻塞同步）与 Task #98（宝石净化飞向诅咒消散及全局 💎 图标统一）
# 严格遵循黑盒原则，直接依据 PRD_94 与 PRD_98 验收标准及官方规则母本编写，不复用开发测试脚本。
extends "res://tests/framework/test_case.gd"

const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_REVIVAL_AREA := preload("res://scenes/board/RevivalAreaView.tscn")
const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const PREFAB_RESOURCE_TOKEN := preload("res://scenes/components/ResourceToken.tscn")
const UIGeometryAuditorScript := preload("res://tests/framework/ui_geometry_auditor.gd")

func _init() -> void:
	super("【QA-94 & #98】表现层阻塞同步架构与宝石飞向诅咒消散及全局💎图标统一独立验收套件")

func run_tests() -> void:
	await test_qa_94_1_gamestate_awaiting_presentation_serialize_and_safe_fallback()
	await test_qa_94_2_sync_controller_fast_path_pre_ticket_multi_ticket_idempotency_and_watchdog()
	await test_qa_94_3_input_lock_blocks_all_interactions_and_core_reentry()
	await test_qa_94_98_4_main_e2e_pass_and_play_craft_handover_and_victory_defeat_barrier()
	await test_qa_98_5_witch_purify_global_diamond_icons_eternal_cleanup_and_boundary_safety()
	await test_qa_98_6_ui_geometry_audit_1920x1080()

# ==============================================================================
# 辅助挂载与清理工具
# ==============================================================================
func _mount_in_1080p_stage(node: Control) -> Control:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	tree.root.size = Vector2i(1920, 1080)
	var stage := Control.new()
	stage.name = "QA1080pStage"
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

func _make_number_def(p_id: StringName, p_num: int, p_color: CardDefinition.CardColor) -> CardDefinition:
	var def := CardDefinition.new()
	def.card_id = p_id
	def.card_type = CardDefinition.CardType.NUMBER
	def.number_value = p_num
	def.primary_color = p_color
	return def

func _make_ability_def(p_id: StringName, p_ability_id: StringName, p_group: StringName, p_desc: String = "") -> CardDefinition:
	var def := CardDefinition.new()
	def.card_id = p_id
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = p_ability_id
	def.eternal_group = p_group
	def.description = p_desc
	return def

func _find_first_legal_field_play(engine: GameEngine) -> PlayCardCommand:
	var st := engine.get_state()
	var seat_id := st.current_seat_id
	var player := st.get_player(seat_id)
	if player == null:
		return null
	for cid in player.hand:
		var card := st.get_card(cid)
		if card == null or card.definition == null or card.definition.card_type != CardDefinition.CardType.NUMBER:
			continue
		for r in range(FieldState.ROWS_COUNT):
			var empty_slot := st.field.get_first_empty_slot(r)
			if empty_slot < 0:
				continue
			var res := PlacementValidator.validate_placement(st, seat_id, cid, r, empty_slot)
			if res.is_valid:
				return PlayCardCommand.new(seat_id, cid, PlayCardCommand.DestinationType.FIELD, r, empty_slot)
	return null

# 确保当前席位持有可用于 RECIPE_1 (任意 2 张) 的手牌并可执行合成
func _ensure_two_number_cards_in_hand(st: GameState, seat_id: int) -> Array[int]:
	var p := st.get_player(seat_id)
	var picked: Array[int] = []
	for cid in p.hand:
		var c := st.get_card(cid)
		if c != null and c.definition != null and c.definition.card_type == CardDefinition.CardType.NUMBER:
			picked.append(cid)
			if picked.size() >= 2:
				return picked
	while picked.size() < 2:
		var def := _make_number_def(StringName("qa_num_%d" % picked.size()), 3, CardDefinition.CardColor.RED)
		var inst := st.create_card_instance(def, seat_id)
		CardZones.move_card(st, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
		picked.append(inst.instance_id)
	return picked

# ==============================================================================
# 用例 1：GameState.Phase.AWAITING_PRESENTATION 序列化与读档安全回退 (#94)
# ==============================================================================
func test_qa_94_1_gamestate_awaiting_presentation_serialize_and_safe_fallback() -> void:
	print("\n  >>> [QA-94-01] 验证 GameState.Phase.AWAITING_PRESENTATION 序列化与读档安全回退")
	var eng := GameEngine.new()
	var st := eng.initialize_stage_a(StageRunConfig.create_solo_golems(), 11)

	# 1. 无挂起业务上下文时，AWAITING_PRESENTATION 读档必须安全回退至 NORMAL
	st.phase = GameState.Phase.AWAITING_PRESENTATION
	var snap_normal := st.serialize()
	assert_equal(int(snap_normal.get("phase", -1)), int(GameState.Phase.AWAITING_PRESENTATION), "serialize 必须正确写入 AWAITING_PRESENTATION 枚举值")

	var restored_normal := GameState.new()
	restored_normal.deserialize(snap_normal)
	assert_equal(restored_normal.phase, GameState.Phase.NORMAL, "无业务挂起上下文时，AWAITING_PRESENTATION 读档必须安全回退至 NORMAL")

	# 2. 存在复苏选择挂起上下文 -> 回退至 AWAITING_REVIVAL_CHOICE
	var snap_revival := snap_normal.duplicate(true)
	snap_revival["pending_revival_row"] = 0
	snap_revival["pending_revival_candidates"] = ["ET_PHOENIX", "ET_MERMAID"]
	var restored_revival := GameState.new()
	restored_revival.deserialize(snap_revival)
	assert_equal(restored_revival.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "存在复苏挂起上下文时读档必须回退至 AWAITING_REVIVAL_CHOICE")

	# 3. 存在营地奖励挂起上下文 -> 回退至 AWAITING_CAMP_REWARD_TARGET
	var snap_camp := snap_normal.duplicate(true)
	snap_camp["pending_camp_reward_card_id"] = 77
	var restored_camp := GameState.new()
	restored_camp.deserialize(snap_camp)
	assert_equal(restored_camp.phase, GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "存在营地奖励挂起上下文时读档必须回退至 AWAITING_CAMP_REWARD_TARGET")

	# 4. 存在木乃伊抽牌挂起上下文 -> 回退至 AWAITING_MUMMY_DRAW
	var snap_mummy := snap_normal.duplicate(true)
	snap_mummy["pending_mummy_seat"] = 0
	snap_mummy["pending_mummy_draws_left"] = 2
	var restored_mummy := GameState.new()
	restored_mummy.deserialize(snap_mummy)
	assert_equal(restored_mummy.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "存在木乃伊抽牌挂起上下文时读档必须回退至 AWAITING_MUMMY_DRAW")

	# 5. 存在幽灵讨论挂起上下文 -> 回退至 AWAITING_GHOST_DISCUSSION
	var snap_ghost := snap_normal.duplicate(true)
	snap_ghost["pending_ghost_seat"] = 1
	var restored_ghost := GameState.new()
	restored_ghost.deserialize(snap_ghost)
	assert_equal(restored_ghost.phase, GameState.Phase.AWAITING_GHOST_DISCUSSION, "存在幽灵讨论挂起上下文时读档必须回退至 AWAITING_GHOST_DISCUSSION")

# ==============================================================================
# 用例 2：PresentationSyncController 票据机制、快路径、预登记、幂等与 Watchdog (#94)
# ==============================================================================
func test_qa_94_2_sync_controller_fast_path_pre_ticket_multi_ticket_idempotency_and_watchdog() -> void:
	print("\n  >>> [QA-94-02] 验证 PresentationSyncController 核心契约（默认值/快路径/预登记/多票据/幂等/Watchdog/force_flush）")
	var tree := Engine.get_main_loop() as SceneTree
	var sync := PresentationSyncController.new()
	assert_true(sync.auto_skip_in_headless, "Headless 自动跳过开关默认必须为 true")
	assert_equal(sync.max_batch_timeout_sec, 5.0, "Watchdog 默认超时必须为 5.0 秒")

	tree.root.add_child(sync)
	await tree.process_frame

	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	var st := engine.initialize_stage_a(StageRunConfig.create_multiplayer(3), 22)
	var sm := InputStateMachine.new(engine)
	sync.setup(engine, sm)

	# 2A. 验证 Headless 默认自动跳过快路径
	var cmd_skip := _find_first_legal_field_play(engine)
	assert_not_null(cmd_skip, "开局必须存在合法出牌行动")
	var res_skip := engine.execute_command(cmd_skip)
	assert_true(res_skip.is_valid, "开启同步且 auto_skip_in_headless=true 时出牌应成功")
	assert_false(engine.is_awaiting_presentation(), "Headless 自动跳过模式下不应停留在挂起态")
	assert_equal(st.current_seat_id, 1, "Headless 自动跳过后席位应直接推进至 Seat 1")

	# 关闭 headless 自动跳过以实测阻塞与放行契约
	sync.auto_skip_in_headless = false

	var tracker := {
		"sync_req_count": 0,
		"sync_done_count": 0,
		"last_sync_id": -1,
		"last_timed_out": false,
		"multi_t1": -1,
		"multi_t2": -1,
		"stuck_tid": -1,
		"turn_started": []
	}

	engine.get_events().presentation_sync_requested.connect(func(sid: int, _ctx: Dictionary):
		tracker["sync_req_count"] += 1
		tracker["last_sync_id"] = sid
	)
	engine.get_events().presentation_sync_completed.connect(func(_sid: int):
		tracker["sync_done_count"] += 1
	)
	engine.get_events().turn_started.connect(func(seat_id: int, _t: int = 0):
		tracker["turn_started"].append(seat_id)
	)
	sync.sync_batch_finished.connect(func(_sid: int, timed_out: bool):
		tracker["last_timed_out"] = timed_out
	)

	# 2B. 帧末零动画快路径
	var prev_done: int = tracker["sync_done_count"]
	var cmd_zero := _find_first_legal_field_play(engine)
	if cmd_zero == null:
		cmd_zero = PlayCardCommand.new(st.current_seat_id, st.get_current_player().hand[0], PlayCardCommand.DestinationType.RIVER)
	assert_not_null(cmd_zero, "Seat 1 必须存在合法出牌行动")
	var res_zero := engine.execute_command(cmd_zero)
	assert_true(res_zero.is_valid, "执行无动画命令必须成功")
	assert_true(engine.is_awaiting_presentation(), "同步发出瞬间必须处于 AWAITING_PRESENTATION")
	assert_true(sync.is_busy(), "帧末收集窗口关闭前同步器应处于忙碌态")
	assert_true(sm.is_input_locked, "同步期间 InputStateMachine 输入锁必须开启")
	assert_equal(st.current_seat_id, 1, "放行前席位不得提前推进")

	await tree.process_frame
	await tree.process_frame
	assert_false(engine.is_awaiting_presentation(), "零动画快路径在帧末收集窗口关闭后必须自动放行")
	assert_false(sync.is_busy(), "零动画快路径放行后同步器应空闲")
	assert_false(sm.is_input_locked, "放行后必须解除输入锁")
	assert_equal(int(tracker["sync_done_count"]), prev_done + 1, "必须发射 presentation_sync_completed 信号")
	assert_equal(st.current_seat_id, 2, "放行后席位应推进至 Seat 2")

	# 2C. 同行动事务预登记自动归入批次
	var pre_tid := sync.acquire_ticket("pre_registered_anim", 2.0)
	assert_true(pre_tid > 0, "事务期间预登记票据必须返回有效正数 ID")
	var cmd_pre := _find_first_legal_field_play(engine)
	if cmd_pre == null:
		cmd_pre = PlayCardCommand.new(st.current_seat_id, st.get_current_player().hand[0], PlayCardCommand.DestinationType.RIVER)
	assert_not_null(cmd_pre, "Seat 2 必须存在合法出牌行动")
	var res_pre := engine.execute_command(cmd_pre)
	assert_true(res_pre.is_valid, "带预登记票据的命令执行应成功")
	await tree.process_frame
	await tree.process_frame
	assert_true(sync.is_busy(), "预登记票据自动归入批次后，帧末严禁误放行")
	assert_equal(sync.get_active_ticket_count(), 1, "预登记票据应计入当前活跃票据")
	assert_true(engine.is_awaiting_presentation(), "预登记票据未释放前必须保持挂起阻塞")
	sync.release_ticket(pre_tid)
	assert_false(sync.is_busy(), "释放预登记票据后必须立即完成批次放行")
	assert_false(engine.is_awaiting_presentation(), "释放后引擎必须恢复非等待态")
	assert_equal(st.current_seat_id, 0, "释放后席位推进至 Seat 0")

	# 2D. 多票据并行阻塞 + 过期/重复 sync_id 幂等忽略
	var on_req_multi := func(_sid: int, _ctx: Dictionary):
		tracker["multi_t1"] = sync.acquire_ticket("multi_1", 3.0)
		tracker["multi_t2"] = sync.acquire_ticket("multi_2", 3.0)
	engine.get_events().presentation_sync_requested.connect(on_req_multi, CONNECT_ONE_SHOT)

	var cmd_multi := _find_first_legal_field_play(engine)
	if cmd_multi == null:
		cmd_multi = PlayCardCommand.new(st.current_seat_id, st.get_current_player().hand[0], PlayCardCommand.DestinationType.RIVER)
	assert_not_null(cmd_multi, "Seat 0 必须存在合法出牌行动")
	engine.execute_command(cmd_multi)
	await tree.process_frame
	await tree.process_frame
	assert_equal(sync.get_active_ticket_count(), 2, "应同时持有 2 个活跃票据")

	# 尝试用错误 sync_id 强行回执 -> 必须返回 false 且不放行
	assert_false(engine.complete_presentation_sync(int(tracker["last_sync_id"]) + 999), "不匹配的 sync_id 必须被幂等拒斥返回 false")
	assert_true(engine.is_awaiting_presentation(), "错误 sync_id 不得解除阻塞")

	# 仅释放 t1 -> 仍需阻塞等待 t2
	sync.release_ticket(int(tracker["multi_t1"]))
	assert_true(sync.is_busy(), "仅释放第 1 个票据时必须保持阻塞等待第 2 个票据")
	assert_true(engine.is_awaiting_presentation(), "仍有活跃票据时不得提前放行引擎")

	# 释放 t2 -> 立即完成放行
	var used_sync_id: int = int(tracker["last_sync_id"])
	sync.release_ticket(int(tracker["multi_t2"]))
	assert_false(sync.is_busy(), "全部票据释放后必须完成同步")
	assert_false(engine.is_awaiting_presentation(), "全部票据释放后引擎应脱离挂起态")
	assert_false(engine.complete_presentation_sync(used_sync_id), "重复回执同一 sync_id 必须幂等返回 false")

	# 2E. Watchdog 超时防死锁兜底
	sync.max_batch_timeout_sec = 0.25
	tracker["last_timed_out"] = false
	var on_req_wd := func(_sid: int, _ctx: Dictionary):
		tracker["stuck_tid"] = sync.acquire_ticket("never_released", 10.0)
	engine.get_events().presentation_sync_requested.connect(on_req_wd, CONNECT_ONE_SHOT)

	var cmd_wd := _find_first_legal_field_play(engine)
	if cmd_wd == null:
		cmd_wd = PlayCardCommand.new(st.current_seat_id, st.get_current_player().hand[0], PlayCardCommand.DestinationType.RIVER)
	assert_not_null(cmd_wd, "Watchdog 测试前必须存在合法出牌行动")
	var res_wd := engine.execute_command(cmd_wd)
	assert_true(res_wd.is_valid, "Watchdog 触发行动必须成功")
	await tree.create_timer(0.08).timeout
	assert_true(sync.is_busy(), "Watchdog 超时前应维持阻塞")
	assert_true(int(tracker["stuck_tid"]) > 0, "卡死票据应已成功登记")

	await tree.create_timer(0.28).timeout
	assert_false(sync.is_busy(), "超过 max_batch_timeout_sec 后 Watchdog 必须强制放行")
	assert_false(engine.is_awaiting_presentation(), "Watchdog 放行后引擎绝不可死锁")
	assert_false(sm.is_input_locked, "Watchdog 放行后必须解除输入锁")
	assert_true(bool(tracker["last_timed_out"]), "Watchdog 强制放行必须将 timed_out 标记为 true")

	# 2F. force_flush() 强制清理
	sync.max_batch_timeout_sec = 5.0
	var on_req_flush := func(_sid: int, _ctx: Dictionary):
		sync.acquire_ticket("to_flush", 5.0)
	engine.get_events().presentation_sync_requested.connect(on_req_flush, CONNECT_ONE_SHOT)
	var cmd_flush := _find_first_legal_field_play(engine)
	if cmd_flush == null:
		cmd_flush = PlayCardCommand.new(st.current_seat_id, st.get_current_player().hand[0], PlayCardCommand.DestinationType.RIVER)
	engine.execute_command(cmd_flush)
	await tree.process_frame
	assert_true(sync.is_busy(), "force_flush 前同步器应处于阻塞态")
	sync.force_flush()
	assert_false(sync.is_busy(), "force_flush 后同步器必须立即空闲")
	assert_equal(sync.get_active_ticket_count(), 0, "force_flush 后残留票据必须清空")
	assert_false(sm.is_input_locked, "force_flush 后必须解除输入锁")
	assert_false(engine.is_awaiting_presentation(), "force_flush 后引擎必须脱离等待态")

	sync.setup(null, null)
	tree.root.remove_child(sync)
	sync.queue_free()
	await tree.process_frame

# ==============================================================================
# 用例 3：InputStateMachine 输入锁静默拦截全部入口 & Core 重入拒斥 (#94)
# ==============================================================================
func test_qa_94_3_input_lock_blocks_all_interactions_and_core_reentry() -> void:
	print("\n  >>> [QA-94-03] 验证动画阻塞期间 InputStateMachine 全入口拦截与 Core ERR_AWAITING_PRESENTATION 重入拒斥")
	var tree := Engine.get_main_loop() as SceneTree
	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	var st := engine.initialize_stage_a(StageRunConfig.create_multiplayer(3), 33)
	st.eternals[&"ET_PHOENIX"].revive_into_shrine(0)
	st.revival_shrine = [&"ET_PHOENIX"]

	var sync := PresentationSyncController.new()
	sync.auto_skip_in_headless = false
	tree.root.add_child(sync)
	var sm := InputStateMachine.new(engine)
	sync.setup(engine, sm)

	# 预置选中手牌并持有阻塞票据
	var lock_state := {"held_ticket": -1}
	engine.get_events().presentation_sync_requested.connect(func(_sid: int, _ctx: Dictionary):
		lock_state["held_ticket"] = sync.acquire_ticket("lock_guard_test", 4.0)
	, CONNECT_ONE_SHOT)

	var cmd := _find_first_legal_field_play(engine)
	assert_not_null(cmd, "必须存在合法出牌行动")
	engine.execute_command(cmd)
	await tree.process_frame
	await tree.process_frame

	assert_true(engine.is_awaiting_presentation(), "引擎必须处于 AWAITING_PRESENTATION")
	assert_true(sm.is_input_locked, "状态机输入锁必须为 true")

	var cur_p := st.get_current_player()
	var hand_before := cur_p.hand.duplicate()
	var seat_before := st.current_seat_id
	var state_before := sm.current_state

	# 连续尝试调用状态机所有对外交互入口，均须被静默拦截
	sm.on_hand_card_clicked(cur_p.hand[0])
	sm.on_slot_clicked(0, 0, false)
	sm.play_card_to_stage_zone(cur_p.hand[0])
	sm.play_card_to_vortex(cur_p.hand[0])
	sm.start_craft_mode(RuleEngine.RECIPE_1)
	sm.start_give_mode()
	sm.confirm_action()
	sm.cancel_action()
	sm.select_craft_target_eternal(0, &"ET_PHOENIX")
	sm.select_witch_recipe(RuleEngine.RECIPE_1)
	sm.select_witch_target_eternal(0, &"ET_PHOENIX")
	sm.select_medusa_vortex_card(cur_p.hand[0])
	sm.set_give_target_seat(1)
	sm.confirm_give_card()
	sm.request_appease_curse(&"ET_PHOENIX")

	assert_equal(sm.current_state, state_before, "输入锁期间所有状态机交互入口不得改变 current_state")
	assert_equal(cur_p.hand, hand_before, "输入锁期间严禁发生手牌流失或命令穿透")
	assert_equal(st.current_seat_id, seat_before, "输入锁期间严禁推进席位")

	# Core 层直接重入命令也必须被坚决拒斥
	var reentry_cmd := _find_first_legal_field_play(engine)
	if reentry_cmd == null:
		reentry_cmd = PlayCardCommand.new(st.current_seat_id, cur_p.hand[0], PlayCardCommand.DestinationType.RIVER)
	var reentry_res := engine.execute_command(reentry_cmd)
	assert_false(reentry_res.is_valid, "AWAITING_PRESENTATION 态下直接向 Core 提交命令必须被拒斥")
	assert_equal(reentry_res.error_code, &"ERR_AWAITING_PRESENTATION", "重入错误码必须为 ERR_AWAITING_PRESENTATION")

	sync.release_ticket(int(lock_state["held_ticket"]))
	assert_false(sm.is_input_locked, "票据释放后输入锁必须解除")

	sync.setup(null, null)
	tree.root.remove_child(sync)
	sync.queue_free()
	await tree.process_frame

# ==============================================================================
# 用例 4：Main.tscn 真实黑盒端到端（交接屏防抢弹、胜利/失败防抢弹、切屏清理）(#94 + #98)
# ==============================================================================
func test_qa_94_98_4_main_e2e_pass_and_play_craft_handover_and_victory_defeat_barrier() -> void:
	print("\n  >>> [QA-94 & #98-04] Main.tscn 真实场景黑盒流：宝石飞向诅咒消散 + 多人交接屏/终局结算防抢弹")
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = PREFAB_MAIN.instantiate()
	var stage := await _mount_in_1080p_stage(main)

	main.router.set_mode(SceneRouter.GameMode.PASS_AND_PLAY)
	main.current_run_config = StageRunConfig.create_multiplayer(3)
	main.start_gameplay("STAGE_A_NATURE_STAR", 101)
	await tree.process_frame
	await tree.process_frame

	assert_not_null(main.presentation_sync, "Main.start_gameplay 必须创建并挂载 PresentationSyncController")
	assert_true(main.presentation_sync.is_inside_tree(), "PresentationSyncController 必须挂载到场景树")
	assert_true(main.engine.lifecycle.require_presentation_sync, "Main 启动对局必须开启 engine.lifecycle.require_presentation_sync")
	assert_true(main.presentation_sync.auto_skip_in_headless, "Headless 下默认应开启 auto_skip_in_headless")

	# 显式关闭 Headless 自动跳过以真实黑盒观测 ~0.95s 净化动效与同步屏障
	main.presentation_sync.auto_skip_in_headless = false
	main.handover_overlay.hide()

	var st := main.engine.get_state()
	var bv := main.board_view
	var ra := bv.revival_area

	# 唤醒 1 位永恒者入驻神座 0
	var phoenix := st.get_eternal(&"ET_PHOENIX")
	phoenix.revive_into_shrine(0)
	st.revival_shrine = [&"ET_PHOENIX"]
	bv.refresh_all()
	await tree.process_frame

	# 验证净化前诅咒锚点与无遮挡基准
	var curse_area := ra.get_curse_area_node(0)
	assert_not_null(curse_area, "RevivalAreaView.get_curse_area_node(0) 必须返回有效控件")
	var curse_anchor := ra.get_curse_anchor_global_pos(0)
	var slot0_panel := ra.slot_panels[0]
	var portrait_center := slot0_panel.find_child("PortraitCenter", true, false) as Control
	var portrait_center_y := portrait_center.global_position.y + portrait_center.size.y * 0.5
	assert_true(curse_anchor.y > portrait_center_y, "诅咒锚点 Y(%.1f) 必须严格位于立绘中心 Y(%.1f) 下方" % [curse_anchor.y, portrait_center_y])

	# 4A. 黑盒点击流执行配方 1 合成宝石净化
	var ingredients := _ensure_two_number_cards_in_hand(st, 0)
	bv._on_recipe_button_pressed(RuleEngine.RECIPE_1)
	bv.state_machine.on_hand_card_clicked(ingredients[0])
	bv.state_machine.on_hand_card_clicked(ingredients[1])
	bv.btn_confirm_craft.pressed.emit()
	await tree.process_frame

	# 动效播放期间（远小于 0.95s）的同步屏障断言
	assert_true(main.engine.is_awaiting_presentation(), "合成宝石动效期间，引擎必须处于 AWAITING_PRESENTATION 阻塞态")
	assert_true(bv.state_machine.is_input_locked, "动效期间 InputStateMachine 必须锁定输入")
	assert_equal(st.current_seat_id, 0, "动效播完前席位必须保持为 Seat 0，严禁提前切人")
	assert_false(main.handover_overlay.visible, "【关键 AC】动效尚未播完，TurnHandoverOverlay 严禁抢先弹出！")

	var flying_fx := main.find_child("FlyingJewelPurifyFX", true, false) as Label
	assert_not_null(flying_fx, "合成宝石必须创建 FlyingJewelPurifyFX 飞行 💎 特效节点")
	if flying_fx != null:
		assert_equal(flying_fx.text, "💎", "飞行特效文本必须为 '💎'")

	# 配方 1 内嵌 JewelToken 应已转为已消耗暗态，而神座 0 暂缓未提前跳变
	var recipe1_btn: Button = bv.recipe_buttons[RuleEngine.RECIPE_1]
	var r1_tok := recipe1_btn.get_node_or_null("JewelToken") as ResourceToken
	assert_not_null(r1_tok, "配方 1 按钮内必须存在 JewelToken")
	assert_false(r1_tok.is_active, "消耗后配方 1 JewelToken 必须转为已消耗态")
	var s0_name_lbl := slot0_panel.find_child("EternalName", true, false) as Label
	assert_false(s0_name_lbl.text == "✦ 已净化 ✦", "宝石飞抵诅咒锚点前，神座 0 视觉不得提前跳变为已净化态")

	# 等待 ~0.95s 动效完整播完（留足余量至 1.15s）
	await tree.create_timer(1.15).timeout
	await tree.process_frame

	assert_false(main.engine.is_awaiting_presentation(), "动效播完后引擎必须脱离阻塞态")
	assert_false(bv.state_machine.is_input_locked, "动效播完后必须解除输入锁")
	assert_equal(st.current_seat_id, 1, "动效播完后必须推进席位至 Seat 1")
	assert_true(main.handover_overlay.visible, "【关键 AC】动效播完释放票据后，TurnHandoverOverlay 必须立即弹出")
	assert_true(main.find_child("FlyingJewelPurifyFX", true, false) == null, "动效结束后 FlyingJewelPurifyFX 必须被彻底销毁无残留")

	# 验证神座 0 净化后无宝石覆盖且文案合规
	var s0_jewel_badge := slot0_panel.find_child("JewelBadge", true, false) as Label
	var s0_curse_lbl := slot0_panel.find_child("CurseLabel", true, false) as Label
	assert_false(s0_jewel_badge.visible, "【关键 AC #98】净化后 JewelBadge 必须保持隐藏，严禁覆盖永恒者立绘！")
	assert_equal(s0_name_lbl.text, "✦ 已净化 ✦", "净化后神座标题区必须显示 '✦ 已净化 ✦'")
	assert_equal(s0_curse_lbl.text, "✔ 诅咒已解除", "净化后神座诅咒区必须显示 '✔ 诅咒已解除' 且不残留 💎")

	# 4B. 终局胜利弹窗 (GameOverDialog) 防抢弹验证
	main.handover_overlay.hide()
	var mermaid := st.get_eternal(&"ET_MERMAID")
	mermaid.revive_into_shrine(1)
	st.revival_shrine.append(&"ET_MERMAID")
	st.resources.star_count = 3 # 再拿第 4 颗星即胜
	# 给当前 Seat 1 注入 1、5、9 三张数字牌以执行 RECIPE_8 直接激活星 4 达成 4 星胜利
	var p1 := st.get_player(1)
	for old_cid in p1.hand.duplicate():
		CardZones.move_card(st, old_cid, CardInstance.Zone.VORTEX)
	var c1 := st.create_card_instance(_make_number_def(&"qa_1", 1, CardDefinition.CardColor.RED), 1)
	var c5 := st.create_card_instance(_make_number_def(&"qa_5", 5, CardDefinition.CardColor.BLUE), 1)
	var c9 := st.create_card_instance(_make_number_def(&"qa_9", 9, CardDefinition.CardColor.GREEN), 1)
	for c_inst in [c1, c5, c9]:
		CardZones.move_card(st, c_inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 1})
	bv.refresh_all()
	await tree.process_frame

	bv._on_recipe_button_pressed(RuleEngine.RECIPE_8)
	bv.state_machine.on_hand_card_clicked(c1.instance_id)
	bv.state_machine.on_hand_card_clicked(c5.instance_id)
	bv.state_machine.on_hand_card_clicked(c9.instance_id)
	bv.btn_confirm_craft.pressed.emit()
	if bv.state_machine.is_consecration_locked:
		bv.revival_area.shrine_slot_selected.emit(1, &"ET_MERMAID")
	await tree.process_frame

	assert_true(main.engine.is_awaiting_presentation(), "达成胜利的合成动效期间引擎必须阻塞")
	assert_false(main.game_over_dialog.visible, "【关键 AC】动效尚未播完，胜利结算 GameOverDialog 严禁抢弹！")

	var waited_4b := 0
	while main.engine.is_awaiting_presentation() and waited_4b < 180:
		await tree.create_timer(0.05).timeout
		waited_4b += 1
	await tree.process_frame
	assert_false(main.engine.is_awaiting_presentation(), "胜利动效播完后必须释放阻塞")
	assert_true(st.is_victory, "达成 4 星后必须判定胜利")
	assert_true(main.game_over_dialog.visible, "【关键 AC】动效播完后 GameOverDialog 必须弹出显示胜利结算")

	# 4C. 河流满溢抽到游戏结束牌失败弹窗防抢弹 + 切屏清理 force_flush 验证
	main.start_gameplay("STAGE_A_NATURE_STAR", 202)
	await tree.process_frame
	await tree.process_frame
	main.presentation_sync.auto_skip_in_headless = false
	main.handover_overlay.hide()

	var st2 := main.engine.get_state()
	var bv2 := main.board_view
	# 构造河流已有 4 张牌，且 R 牌池仅剩 1 张游戏结束牌
	for i in range(4):
		var rc := st2.create_card_instance(_make_number_def(StringName("qa_rv_%d" % i), 2, CardDefinition.CardColor.YELLOW), -1)
		CardZones.move_card(st2, rc.instance_id, CardInstance.Zone.RIVER)
	# 清空原 R 牌池除游戏结束牌外的普通 R 牌（通过 CardZones 安全转移至漩涡以维持状态不变量）
	var has_go_card := false
	for rid in st2.river_rare_deck.duplicate():
		var rcard := st2.get_card(rid)
		if rcard != null and rcard.is_game_over_card():
			has_go_card = true
		else:
			CardZones.move_card(st2, rid, CardInstance.Zone.VORTEX)
	if not has_go_card:
		var go_def := CardDefinition.new()
		go_def.card_id = &"GAME_OVER"
		go_def.card_type = CardDefinition.CardType.GAME_OVER_CARD
		var go_inst := st2.create_card_instance(go_def, -1)
		CardZones.move_card(st2, go_inst.instance_id, CardInstance.Zone.ETERNAL_POOL, ZoneMoveArgs.for_rare_deck())
	bv2.refresh_all()
	await tree.process_frame

	var p0_2 := st2.get_player(0)
	var play_riv_cid: int = p0_2.hand[0]
	bv2.state_machine.on_hand_card_clicked(play_riv_cid)
	bv2.state_machine.on_slot_clicked(-1, 4, true)

	assert_true(main.engine.is_awaiting_presentation(), "河流满溢清空动画期间引擎必须阻塞")
	assert_false(main.game_over_dialog.visible, "【关键 AC】河流清空动效播完前，失败 GameOverDialog 严禁抢弹！")

	await tree.process_frame
	await tree.create_timer(0.55).timeout
	await tree.process_frame
	assert_false(main.engine.is_awaiting_presentation(), "河流清空动效播完后必须释放阻塞")
	assert_true(st2.is_game_over and not st2.is_victory, "摸到游戏结束牌必须判定失败")
	assert_true(main.game_over_dialog.visible, "【关键 AC】动效播完后 GameOverDialog 必须弹出显示失败结算")

	# 切屏清理验证
	main.show_stage_select_screen()
	await tree.process_frame
	assert_true(main.presentation_sync == null, "切屏至选关界面后旧局 presentation_sync 必须已清理释放")

	await _unmount_stage(stage)

# ==============================================================================
# 用例 5：女巫能力卡免费净化、全局 💎 图标统一、EternalCardView 清理与边界降级 (#98)
# ==============================================================================
func test_qa_98_5_witch_purify_global_diamond_icons_eternal_cleanup_and_boundary_safety() -> void:
	print("\n  >>> [QA-98-05] 验证工坊全局 💎 图标、女巫能力卡净化动效、EternalCardView 徽标清理与异常降级")
	var tree := Engine.get_main_loop() as SceneTree

	# 5A. EternalCardView 净化态徽标清理为 ✦✔
	var et_card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	var et_stage := await _mount_in_1080p_stage(et_card)
	var et_state := EternalState.new(&"ET_PHOENIX", "凤凰", &"A", 0)
	et_state.curse_name = "灰烬禁制"
	et_state.curse_description = "禁止出偶数"
	et_state.revive_into_shrine(0)
	et_state.purify()
	et_card.setup_from_state(et_state)
	await tree.process_frame
	assert_true(et_card.purged_view.visible, "EternalCardView 净化态 purged_view 必须可见")
	assert_false(et_card.curse_view.visible, "EternalCardView 净化态 curse_view 必须隐藏")
	assert_equal(et_card.purged_icon_label.text, "✦✔", "EternalCardView 净化态徽标必须清理为 '✦✔'")
	await _unmount_stage(et_stage)

	# 5B. BoardView 工坊 8 个配方按钮全量 💎 统一 & 女巫能力卡免费净化动效
	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	var st := engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 55)
	st.eternals[&"ET_MEDUSA"].revive_into_shrine(0)
	st.revival_shrine = [&"ET_MEDUSA"]

	var bv: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var sync := PresentationSyncController.new()
	sync.auto_skip_in_headless = false
	bv.setup(engine)
	var bv_stage := await _mount_in_1080p_stage(bv)
	bv.add_child(sync)
	sync.setup(engine, bv.state_machine)
	bv.set_presentation_sync_controller(sync)
	bv.refresh_all()
	await tree.process_frame

	# 验证制作按钮 tooltip 含 💎
	assert_true(bv.btn_mode_craft.tooltip_text.contains("💎"), "btn_mode_craft.tooltip_text 必须包含 '💎'")

	# 验证全部 8 个配方按钮内嵌 JewelToken 统一为 💎
	for i in range(RuleEngine.ALL_RECIPES.size()):
		var r_id: StringName = RuleEngine.ALL_RECIPES[i]
		var btn: Button = bv.recipe_buttons.get(r_id, null)
		assert_not_null(btn, "配方按钮 %s 必须存在" % String(r_id))
		var j_tok := btn.get_node_or_null("JewelToken") as ResourceToken
		assert_not_null(j_tok, "配方 %s 必须存在 JewelToken" % String(r_id))
		assert_equal(j_tok.token_type, ResourceToken.TokenType.JEWEL, "JewelToken 类型必须为 JEWEL")
		assert_equal(j_tok.get_jewel_icon_text(), "💎", "get_jewel_icon_text() 必须返回 '💎'")
		assert_true(j_tok.tooltip_text.contains("💎"), "JEWEL Tooltip 必须包含 '💎'")
		var emoji_lbl := j_tok.get_node_or_null("EmojiLabel") as Label
		assert_not_null(emoji_lbl, "JewelToken 必须挂载居中 EmojiLabel")
		assert_equal(emoji_lbl.text, "💎", "EmojiLabel.text 必须为 '💎'")
		assert_true(emoji_lbl.visible, "EmojiLabel 必须可见")
		assert_equal(emoji_lbl.modulate, Color.WHITE, "可用态 EmojiLabel 必须清晰明亮白色")

	# 注入女巫能力卡触发免费净化
	var witch_def := _make_ability_def(&"ABILITY_WITCH", &"ABILITY_WITCH", &"B", "免费合成宝石并解咒")
	var witch_card := st.create_card_instance(witch_def, 0)
	CardZones.move_card(st, witch_card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})
	bv.refresh_all()
	await tree.process_frame

	bv.state_machine.on_hand_card_clicked(witch_card.instance_id)
	bv.state_machine.play_card_to_vortex(witch_card.instance_id)
	bv.state_machine.select_witch_recipe(RuleEngine.RECIPE_2)
	bv.state_machine.select_witch_target_eternal(0, &"ET_MEDUSA")
	await tree.process_frame

	assert_true(engine.is_awaiting_presentation(), "女巫能力卡净化期间引擎必须挂起阻塞")
	assert_true(sync.is_busy(), "女巫能力卡净化期间同步器必须处于忙碌态")
	var witch_fx := bv.find_child("FlyingJewelPurifyFX", true, false) as Label
	assert_not_null(witch_fx, "女巫能力卡免费净化必须触发 FlyingJewelPurifyFX 飞行 💎")

	var r2_emoji := (bv.recipe_buttons[RuleEngine.RECIPE_2].get_node("JewelToken").get_node("EmojiLabel")) as Label
	assert_true(r2_emoji.modulate.a < 0.5, "被女巫消耗的配方 2 宝石图标必须立刻转为暗灰半透明态")

	await tree.create_timer(1.15).timeout
	await tree.process_frame
	assert_false(engine.is_awaiting_presentation(), "女巫净化动效播完后引擎必须释放推进")
	assert_equal(st.get_eternal(&"ET_MEDUSA").status, EternalState.Status.PURIFIED, "美杜莎必须成功进入 PURIFIED 净化态")
	assert_true(bv.find_child("FlyingJewelPurifyFX", true, false) == null, "女巫净化结束后飞行特效节点必须已清理")
	var medusa_badge := bv.revival_area.slot_panels[0].find_child("JewelBadge", true, false) as Label
	assert_false(medusa_badge.visible, "女巫净化后美杜莎神座 JewelBadge 必须保持隐藏无遮挡")

	# 5C. RevivalAreaView.defer_purify_visual / clear_deferred_purify_visual 防跳变独立验证
	var et_king := st.get_eternal(&"ET_KING")
	et_king.revive_into_shrine(1)
	st.revival_shrine.append(&"ET_KING")
	et_king.purify()
	bv.revival_area.defer_purify_visual(&"ET_KING")
	bv.revival_area.refresh_view()
	var king_name := bv.revival_area.slot_panels[1].find_child("EternalName", true, false) as Label
	assert_false(king_name.text == "✦ 已净化 ✦", "defer_purify_visual 生效期间神座 1 不得提前切换为已净化文案")
	bv.revival_area.clear_deferred_purify_visual(&"ET_KING")
	bv.revival_area.refresh_view()
	assert_equal(king_name.text, "✦ 已净化 ✦", "clear_deferred_purify_visual 后神座 1 必须立即切换为已净化文案")

	# 5D. CardAnimator.animate_jewel_fly_and_purify 异常边界安全降级验证（未入树节点直接安全回执）
	var cb_state := {"impact": false, "finished": false}
	var detached := Control.new()
	CardAnimator.animate_jewel_fly_and_purify(
		Vector2.ZERO,
		null,
		detached,
		tree,
		0.48,
		func(): cb_state["finished"] = true,
		Vector2.INF,
		func(): cb_state["impact"] = true
	)
	assert_true(bool(cb_state["impact"]), "容器未入树时 animate_jewel_fly_and_purify 必须安全降级并触发 on_impact")
	assert_true(bool(cb_state["finished"]), "容器未入树时 animate_jewel_fly_and_purify 必须安全降级并触发 on_finished")
	detached.free()

	sync.setup(null, null)
	await _unmount_stage(bv_stage)

# ==============================================================================
# 用例 6：1920x1080 视口下 UIGeometryAuditor 全场景几何与遮挡审计 (#94 + #98)
# ==============================================================================
func test_qa_98_6_ui_geometry_audit_1920x1080() -> void:
	print("\n  >>> [QA-98-06] 1920x1080 视口下使用 UIGeometryAuditor 审计 RevivalAreaView 与 BoardView 净化前后布局")
	var tree := Engine.get_main_loop() as SceneTree

	# 1. RevivalAreaView 独立几何审计（含沉睡、觉醒、已净化三种状态）
	var rev_view: RevivalAreaView = PREFAB_REVIVAL_AREA.instantiate()
	var eng1 := GameEngine.new()
	var st1 := eng1.initialize_stage_a(StageRunConfig.create_solo_golems(), 66)
	st1.eternals[&"ET_PHOENIX"].revive_into_shrine(0)
	st1.eternals[&"ET_MERMAID"].revive_into_shrine(1)
	st1.eternals[&"ET_MERMAID"].purify()
	st1.revival_shrine = [&"ET_PHOENIX", &"ET_MERMAID"]

	var rev_stage := await _mount_in_1080p_stage(rev_view)
	rev_view.setup(eng1)
	await tree.process_frame
	await tree.process_frame

	var geo_rev := UIGeometryAuditorScript.audit_tree(rev_view, true)
	if not geo_rev.passed:
		for iss in geo_rev.issues:
			print("    ⚠️ RevivalAreaView 几何问题: ", iss)
	assert_true(geo_rev.passed, "RevivalAreaView 必须 100% 通过 1920x1080 UIGeometryAuditor 审计")
	await _unmount_stage(rev_stage)

	# 2. BoardView 完整牌桌 1920x1080 几何审计（含宝石工坊 💎 图标与神座净化态）
	var bv: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var eng2 := GameEngine.new()
	var st2 := eng2.initialize_stage_a(StageRunConfig.create_multiplayer(3), 77)
	st2.eternals[&"ET_PHOENIX"].revive_into_shrine(0)
	st2.eternals[&"ET_PHOENIX"].purify()
	st2.revival_shrine = [&"ET_PHOENIX"]

	var bv_stage := await _mount_in_1080p_stage(bv)
	bv.setup(eng2)
	await tree.process_frame
	await tree.process_frame

	var geo_bv := UIGeometryAuditorScript.audit_tree(bv, true)
	if not geo_bv.passed:
		for iss in geo_bv.issues:
			print("    ⚠️ BoardView 几何问题: ", iss)
	assert_true(geo_bv.passed, "BoardView (含 #98 工坊 💎 图标与神座净化态) 必须 100% 通过 1920x1080 UIGeometryAuditor 审计")
	await _unmount_stage(bv_stage)
