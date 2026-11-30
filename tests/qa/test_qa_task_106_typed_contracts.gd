# QA 独立黑盒验收套件：Task #106 跨模块强类型数据契约改造
# 严格遵循独立盲审原则：基于 PRD_106_Typed_Data_Contracts.md 与官方母本，
# 独立验证 4 大强类型契约类 (SlotRef / ZoneMoveArgs / SeatConfig / StateChangeContext)、
# 空值/越界/非法类型拦截、BoardView.tscn (1920x1080) 黑盒点击流、
# UIGeometryAuditor 几何审计与高频状态切换逆向打压。
class_name TestQATask106TypedContracts
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const UIGeometryAuditor = preload("res://tests/framework/ui_geometry_auditor.gd")

func _init() -> void:
	super._init("QA-独立验收套件: Task #106 跨模块 Typed 契约改造")

func run_tests() -> void:
	print("=================================================================")
	print("【QA 独立验收套件】Task #106 跨模块强类型数据契约独立质量验收")
	print("=================================================================")
	test_qa_01_contract_defaults_isolation_and_defensive_parsing()
	test_qa_02_card_zones_boundary_and_invalid_args_protection()
	test_qa_03_seat_config_and_multi_mode_engine_invariants()
	await test_qa_04_board_view_e2e_signals_null_guards_and_geometry()
	await test_qa_05_stress_rapid_mode_switching_and_input_lock()

# ------------------------------------------------------------------------------
# 辅助设施：真实 1080p BoardView 挂载与清理
# ------------------------------------------------------------------------------
func _mount_board_1080p(engine: GameEngine) -> BoardView:
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.size = Vector2i(1920, 1080)
		tree.root.add_child(board)
		board.setup(engine)
		await tree.process_frame
		await tree.process_frame
	else:
		board.setup(engine)
	return board

func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func _wait_frames(count: int = 2) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for _i in range(count):
		await tree.process_frame

# ------------------------------------------------------------------------------
# QA-01: 4 大契约类默认构造、数组引用隔离、空/缺省字典兜底与等值性质
# ------------------------------------------------------------------------------
func test_qa_01_contract_defaults_isolation_and_defensive_parsing() -> void:
	print("  >>> [QA-01] 4 大契约类默认值、引用隔离、缺省反序列化与等值性校验")

	# 1. SlotRef 默认构造与边界
	var sr_default := SlotRef.new()
	assert_equal(sr_default.row, -1, "SlotRef 默认 row 应为 -1")
	assert_equal(sr_default.slot, -1, "SlotRef 默认 slot 应为 -1")
	assert_false(sr_default.is_river, "SlotRef 默认 is_river 应为 false")
	assert_false(sr_default.is_stage_zone, "SlotRef 默认 is_stage_zone 应为 false")
	assert_false(sr_default.is_vortex, "SlotRef 默认 is_vortex 应为 false")
	assert_true(sr_default.is_field(), "SlotRef 默认全 false 时 is_field() 为 true")
	assert_equal(sr_default.get_target_kind(), SlotRef.TargetKind.FIELD, "SlotRef 默认 TargetKind 为 FIELD")

	# SlotRef 空字典反序列化兜底与 equals 自反/对称/null 防护
	var sr_empty_dict := SlotRef.from_dict({})
	assert_true(sr_default.equals(sr_empty_dict), "SlotRef.from_dict({}) 应与 SlotRef.new() 等值")
	assert_true(sr_empty_dict.equals(sr_default), "SlotRef.equals 应满足对称性")
	assert_false(sr_default.equals(null), "SlotRef.equals(null) 必须安全返回 false")

	var sr_field := SlotRef.field(2, 5)
	var sr_river := SlotRef.river(4)
	var sr_stage := SlotRef.stage_zone(2)
	var sr_vortex := SlotRef.vortex(0)
	assert_false(sr_field.equals(sr_river), "FIELD 与 RIVER 不得等值")
	assert_false(sr_stage.equals(sr_vortex), "STAGE_ZONE 与 VORTEX 不得等值")
	assert_true(sr_river.equals(SlotRef.from_dict(sr_river.to_dict())), "RIVER SlotRef 往返等值")
	assert_true(sr_stage.equals(SlotRef.from_dict(sr_stage.to_dict())), "STAGE_ZONE SlotRef 往返等值")
	assert_true(sr_vortex.equals(SlotRef.from_dict(sr_vortex.to_dict())), "VORTEX SlotRef 往返等值")

	# 2. ZoneMoveArgs 默认值与空字典兜底
	var zma_empty := ZoneMoveArgs.empty()
	assert_equal(zma_empty.seat_id, -1, "ZoneMoveArgs.empty() seat_id 应为 -1")
	assert_false(zma_empty.at_bottom, "ZoneMoveArgs.empty() at_bottom 应为 false")
	assert_false(zma_empty.is_face_down, "ZoneMoveArgs.empty() is_face_down 应为 false")
	assert_equal(zma_empty.row, -1, "ZoneMoveArgs.empty() row 应为 -1")
	assert_equal(zma_empty.slot, -1, "ZoneMoveArgs.empty() slot 应为 -1")
	assert_equal(zma_empty.eternal_id, &"", "ZoneMoveArgs.empty() eternal_id 应为空 StringName")
	assert_false(zma_empty.is_rare_deck, "ZoneMoveArgs.empty() is_rare_deck 应为 false")

	var zma_from_empty := ZoneMoveArgs.from_dict({})
	assert_equal(zma_from_empty.seat_id, -1, "ZoneMoveArgs.from_dict({}) seat_id 应兜底为 -1")
	assert_equal(zma_from_empty.eternal_id, &"", "ZoneMoveArgs.from_dict({}) eternal_id 应兜底为空")

	# 3. SeatConfig 默认值、克隆独立性、to_dict 键省略规范及旧键兼容性
	var sc_default := SeatConfig.new()
	assert_equal(sc_default.seat_id, 0, "SeatConfig 默认 seat_id 应为 0")
	assert_equal(sc_default.seat_name, "", "SeatConfig 默认 seat_name 应为空字符串")
	assert_equal(sc_default.hand_limit, 3, "SeatConfig 默认 hand_limit 应为 3")
	assert_equal(sc_default.insight_tokens, 0, "SeatConfig 默认 insight_tokens 应为 0")
	assert_equal(sc_default.primary_color, CardDefinition.CardColor.NONE, "SeatConfig 默认 primary_color 应为 NONE")
	assert_equal(sc_default.secondary_color, CardDefinition.CardColor.NONE, "SeatConfig 默认 secondary_color 应为 NONE")

	var sc_orig := SeatConfig.create(1, "Alpha", 3, 2, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.NONE)
	var sc_dict_no_sec := sc_orig.to_dict()
	assert_false(sc_dict_no_sec.has("secondary_color"), "secondary_color 为 NONE 时 to_dict() 不应冗余写入 secondary_color")

	var sc_copy := sc_orig.duplicate_config()
	sc_copy.seat_name = "Mutated"
	sc_copy.hand_limit = 9
	assert_equal(sc_orig.seat_name, "Alpha", "修改 duplicate_config 副本不应污染原 SeatConfig")
	assert_equal(sc_orig.hand_limit, 3, "修改 duplicate_config 副本手牌上限不应污染原对象")

	var sc_alt_keys := SeatConfig.from_dict({
		"seat_id": 3,
		"seat_name": "AltKeySeat",
		"hand_limit": 2,
		"insight_tokens": 1,
		"primary_color": CardDefinition.CardColor.YELLOW,
		"secondary_color": CardDefinition.CardColor.RED
	})
	assert_equal(sc_alt_keys.seat_name, "AltKeySeat", "SeatConfig.from_dict 应兼容 seat_name 键")
	assert_equal(sc_alt_keys.primary_color, CardDefinition.CardColor.YELLOW, "SeatConfig.from_dict 应兼容 primary_color 键")
	assert_equal(sc_alt_keys.secondary_color, CardDefinition.CardColor.RED, "SeatConfig.from_dict 应还原 secondary_color")
	assert_true(sc_alt_keys.to_dict().has("secondary_color"), "secondary_color 非 NONE 时 to_dict() 必须输出该键")

	# 4. StateChangeContext 默认值与数组引用隔离（防外部数组变异污染上下文）
	var ctx_empty := StateChangeContext.empty()
	assert_equal(ctx_empty.selected_card_id, -1, "StateChangeContext.empty() selected_card_id 应为 -1")
	assert_equal(ctx_empty.craft_stage, 1, "StateChangeContext.empty() craft_stage 应为 1")
	assert_false(ctx_empty.is_locked, "StateChangeContext.empty() is_locked 应为 false")

	var ext_cards: Array[int] = [10, 20]
	var ext_slots: Array[SlotRef] = [SlotRef.field(0, 0)]
	var ext_ets: Array[StringName] = [&"PHOENIX"]
	var ctx_play := StateChangeContext.for_play(10, ext_cards, ext_slots)
	var ctx_craft := StateChangeContext.for_craft(ext_cards, RuleEngine.RECIPE_1, &"", 0, &"PHOENIX", 2, true, ext_ets)
	var ctx_ab := StateChangeContext.for_ability(&"ABILITY_KRAKEN", &"", &"", 1, 2, ext_cards)

	ext_cards.append(999)
	ext_slots.append(SlotRef.vortex())
	ext_ets.append(&"MEDUSA")

	assert_equal(ctx_play.selected_cards.size(), 2, "for_play 必须拷贝 selected_cards 避免外部数组修改污染")
	assert_equal(ctx_play.legal_slots.size(), 1, "for_play 必须拷贝 legal_slots 避免外部数组修改污染")
	assert_equal(ctx_craft.selected_cards.size(), 2, "for_craft 必须拷贝 selected_cards")
	assert_equal(ctx_craft.available_eternals.size(), 1, "for_craft 必须拷贝 available_eternals")
	assert_equal(ctx_ab.ability_selected_cards.size(), 2, "for_ability 必须拷贝 ability_selected_cards")

# ------------------------------------------------------------------------------
# QA-02: CardZones 越界保护与各类非法 target_args 注入拦截
# ------------------------------------------------------------------------------
func test_qa_02_card_zones_boundary_and_invalid_args_protection() -> void:
	print("  >>> [QA-02] CardZones 非法 target_args 类型拦截与越界坐标/席位保护")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR")
	var st := engine.initialize_stage_a(cfg, 10611)

	var p0 := st.get_player(0)
	var cid: int = p0.hand[0]

	# 1. 非法 target_args 类型必须早退返回 false，且不改变原区域与不变量
	var invalid_payloads: Array = [true, 3.14, [1, 2], &"bad_string_name", RefCounted.new()]
	for bad_arg in invalid_payloads:
		var ok := CardZones.move_card(st, cid, CardInstance.Zone.PLAYER_HAND, bad_arg)
		assert_false(ok, "非法 target_args (%s) 必须被拦截返回 false" % type_string(typeof(bad_arg)))
		assert_equal(st.get_card(cid).current_zone, CardInstance.Zone.PLAYER_HAND, "非法入参早退后卡牌必须仍在原手牌区")
		assert_true(p0.hand.has(cid), "非法入参早退后手牌列表不得丢失卡牌")

	var ok_batch := CardZones.move_cards(st, [cid], CardInstance.Zone.VORTEX, 99.5)
	assert_false(ok_batch, "move_cards 传入 float 非法类型必须返回 false")
	assert_true(p0.hand.has(cid), "move_cards 拦截后手牌列表必须完好")

	# 2. 不存在的卡牌实例 ID
	assert_false(CardZones.move_card(st, -999, CardInstance.Zone.RIVER), "不存在的 instance_id 必须安全返回 false")

	# 3. 越界坐标 / 不存在席位保护（不崩溃并返回 false，随后还原至合法区域校验容器不变量）
	assert_false(
		CardZones.move_card(st, cid, CardInstance.Zone.FIELD, ZoneMoveArgs.for_field(-1, 0)),
		"FIELD row=-1 越界必须返回 false"
	)
	assert_false(
		CardZones.move_card(st, cid, CardInstance.Zone.FIELD, ZoneMoveArgs.for_field(FieldState.ROWS_COUNT, 0)),
		"FIELD row 超上限越界必须返回 false"
	)
	assert_false(
		CardZones.move_card(st, cid, CardInstance.Zone.FIELD, ZoneMoveArgs.for_field(0, FieldState.MAX_SLOTS_PER_ROW)),
		"FIELD slot 超上限越界必须返回 false"
	)
	assert_false(
		CardZones.move_card(st, cid, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_hand(99)),
		"不存在的 target_seat=99 移入手牌必须返回 false"
	)
	assert_false(
		CardZones.move_card(st, cid, CardInstance.Zone.PLAYER_DECK, ZoneMoveArgs.for_deck(99)),
		"不存在的 target_seat=99 移入牌库必须返回 false"
	)
	assert_false(
		CardZones.move_card(st, cid, CardInstance.Zone.PLAYER_DISCARD, ZoneMoveArgs.for_discard(99)),
		"不存在的 target_seat=99 移入弃牌堆必须返回 false"
	)

	# 归位该测试卡并验证状态不变量
	assert_true(CardZones.move_card(st, cid, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_hand(0)), "归位测试卡牌应成功")
	assert_true(st.verify_state_invariants().is_valid, "经历越界与归位测试后状态不变量必须成立")

	# 4. target_args == null 移入 PLAYER_HAND / PLAYER_DECK / PLAYER_DISCARD 时沿用 inst.owner_seat_id
	var ok_null_discard := CardZones.move_card(st, cid, CardInstance.Zone.PLAYER_DISCARD)
	assert_true(ok_null_discard, "target_args=null 移入 PLAYER_DISCARD 应沿用 owner_seat_id=0 成功")
	assert_true(p0.discard_pile.has(cid), "卡牌应进入席位 0 弃牌堆")
	assert_true(st.verify_state_invariants().is_valid, "沿用 owner_seat_id 移动后不变量必须成立")

# ------------------------------------------------------------------------------
# QA-03: SeatConfig + StageRunConfig + GameEngine 全模式装配与序列化容错
# ------------------------------------------------------------------------------
func test_qa_03_seat_config_and_multi_mode_engine_invariants() -> void:
	print("  >>> [QA-03] SeatConfig 与全模式对局装配、2人局垫底及反序列化容错校验")

	# 1. 单人魔像 + 多人 2/3/4 人配置经 to_dict -> from_dict 往返后直接喂给 GameEngine
	var configs: Array[StageRunConfig] = [
		StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE),
		StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD),
		StageRunConfig.create_multiplayer(3, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.VETERAN),
		StageRunConfig.create_multiplayer(4, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.EXPERT)
	]

	for idx in range(configs.size()):
		var orig := configs[idx]
		var restored := StageRunConfig.from_dict(orig.to_dict())
		var engine := GameEngine.new()
		var st := engine.initialize_stage_a(restored, 10620 + idx)

		assert_equal(st.players.size(), orig.seat_configs.size(), "模式索引 %d 初始化席位数必须与 SeatConfig 数量一致" % idx)
		for s_i in range(st.players.size()):
			var ps := st.players[s_i]
			var sc: SeatConfig = restored.seat_configs[s_i]
			assert_equal(ps.seat_id, sc.seat_id, "PlayerState.seat_id 必须匹配 SeatConfig")
			assert_equal(ps.seat_name, sc.seat_name, "PlayerState.seat_name 必须匹配 SeatConfig")
			assert_equal(ps.hand_size_limit, sc.hand_limit, "PlayerState.hand_size_limit 必须匹配 SeatConfig")
			assert_equal(ps.insight_tokens, sc.insight_tokens, "PlayerState.insight_tokens 必须匹配 SeatConfig")
			assert_equal(ps.hand.size(), sc.hand_limit, "开局初始手牌数必须等于 SeatConfig.hand_limit")

		# 2 人局额外校验垫底牌库总深度（起始 7 张 - 3 张手牌 = 4 张牌库）
		if orig.game_mode == StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY and orig.player_count == 2:
			assert_equal(st.players[0].draw_pile.size(), 4, "2 人局席位 0 抽完 3 张手牌后剩余牌库应为 4 张")
			assert_equal(st.players[1].draw_pile.size(), 4, "2 人局席位 1 抽完 3 张手牌后剩余牌库应为 4 张")

		assert_true(st.verify_state_invariants().is_valid, "模式索引 %d 初始化后 GameState 不变量必须 100%% 成立" % idx)

	# 2. 空字典反序列化与混合格式安全兜底
	var empty_cfg := StageRunConfig.from_dict({})
	assert_equal(empty_cfg.seat_configs.size(), 0, "空字典反序列化 seat_configs 应安全为空 Array[SeatConfig]")
	var legacy_cfg := StageRunConfig.from_dict({
		"game_mode": StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY,
		"player_count": 2,
		"seat_configs": [
			{"seat_id": 0, "name": "", "hand_limit": 3, "insight_tokens": 0, "color": CardDefinition.CardColor.RED},
			SeatConfig.create(1, "DirectObj", 3, 0, CardDefinition.CardColor.BLUE),
			"invalid_entry_ignored"
		]
	})
	assert_equal(legacy_cfg.seat_configs.size(), 2, "混合数组反序列化应忽略非法项并保留有效 SeatConfig")
	var eng_fallback := GameEngine.new()
	var st_fallback := eng_fallback.initialize_stage_a(legacy_cfg, 10629)
	assert_equal(st_fallback.players[0].seat_name, "Seat 0", "SeatConfig.seat_name 为空时 GameEngine 应兜底命名 Seat 0")

# ------------------------------------------------------------------------------
# QA-04: BoardView.tscn (1920x1080) 黑盒点击流、信号适配器空值防护与几何审计
# ------------------------------------------------------------------------------
func test_qa_04_board_view_e2e_signals_null_guards_and_geometry() -> void:
	print("  >>> [QA-04] BoardView.tscn 1920x1080 黑盒点击流、强类型信号与 UIGeometryAuditor 审计")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR")
	var st := engine.initialize_stage_a(cfg, 10630)

	# 准备 2 位已复苏未净化神明 + 1 张 A 组能力牌 + 1 张女巫能力牌在席位 0 手牌中，便于完整走通全高亮种类
	var et_keys: Array = st.eternals.keys()
	var et0: StringName = et_keys[0]
	var et1: StringName = et_keys[1]
	st.get_eternal(et0).status = EternalState.Status.REVIVED
	st.get_eternal(et1).status = EternalState.Status.REVIVED
	st.revival_shrine = [et0, et1]

	var p0 := st.get_current_player()
	var num_cid: int = p0.hand[0]

	var def_stage_ab := CardDefinition.new()
	def_stage_ab.card_id = &"QA_STAGE_AB_KING"
	def_stage_ab.card_type = CardDefinition.CardType.ABILITY
	def_stage_ab.ability_id = &"ABILITY_KING"
	def_stage_ab.eternal_group = &"A"
	def_stage_ab.rarity = CardDefinition.Rarity.SPECIAL
	var stage_ab_inst := st.create_card_instance(def_stage_ab, 0)
	CardZones.move_card(st, stage_ab_inst.instance_id, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_hand(0))

	var def_witch := CardDefinition.new()
	def_witch.card_id = &"QA_WITCH_AB"
	def_witch.card_type = CardDefinition.CardType.ABILITY
	def_witch.ability_id = &"ABILITY_WITCH"
	def_witch.rarity = CardDefinition.Rarity.SPECIAL
	var witch_inst := st.create_card_instance(def_witch, 0)
	CardZones.move_card(st, witch_inst.instance_id, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_hand(0))

	var board := await _mount_board_1080p(engine)
	var sm: InputStateMachine = board.state_machine
	assert_not_null(sm, "BoardView 必须初始化 InputStateMachine")

	# 1. 点击普通数字牌 -> 验证 PLAY_MODE 场域/河流 SlotRef 高亮同步 & 手牌选中视觉 & 取消按钮显隐
	assert_false(board.btn_cancel_action.visible, "IDLE 态取消按钮应隐藏")
	sm.on_hand_card_clicked(num_cid)
	await _wait_frames(2)
	assert_equal(sm.current_state, InputStateMachine.State.PLAY_MODE, "点击数字手牌应进入 PLAY_MODE")
	assert_true(board.btn_cancel_action.visible, "PLAY_MODE 下取消按钮必须可见")
	assert_true(board.field_slot_nodes[0][0].is_legal, "空场第一行第 0 槽位应被 SlotRef.field(0,0) 高亮")
	assert_true(board.river_slot_nodes[0].is_legal, "空河流第 0 槽位应被 SlotRef.river(0) 高亮")
	assert_false(board.stage_ability_slot.is_legal, "选中普通数字牌时关卡收集槽不可高亮")
	assert_false(board.vortex_slot.is_legal, "选中普通数字牌时漩涡槽不可高亮")

	# 2. 点击 A 组能力牌 -> 验证 SlotRef.stage_zone 高亮同步
	sm.on_hand_card_clicked(stage_ab_inst.instance_id)
	await _wait_frames(2)
	assert_true(board.stage_ability_slot.is_legal, "选中 A 组能力牌时 stage_ability_slot 必须高亮")
	assert_false(board.field_slot_nodes[0][0].is_legal, "选中 A 组能力牌时普通场域槽高亮必须清空")

	# 3. 点击女巫能力牌 -> 验证 SlotRef.vortex 高亮同步
	sm.on_hand_card_clicked(witch_inst.instance_id)
	await _wait_frames(2)
	assert_true(board.vortex_slot.is_legal, "选中女巫能力牌时 vortex_slot 必须高亮")
	assert_false(board.stage_ability_slot.is_legal, "选中女巫能力牌时 stage_ability_slot 高亮必须关闭")

	# 4. 点击真实取消按钮 -> 验证全部高亮归零与 IDLE 回归
	board.btn_cancel_action.pressed.emit()
	await _wait_frames(2)
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "点击取消按钮应回到 IDLE")
	assert_false(board.btn_cancel_action.visible, "回到 IDLE 后取消按钮必须重新隐藏")
	assert_false(board.vortex_slot.is_legal, "取消后漩涡槽高亮必须熄灭")
	assert_false(board.river_slot_nodes[0].is_legal, "取消后河流槽高亮必须熄灭")
	assert_false(board.field_slot_nodes[0][0].is_legal, "取消后场域槽高亮必须熄灭")

	# 5. 点击传牌按钮 -> GIVE_MODE 席位高亮与目标标签更新
	board.btn_mode_give.pressed.emit()
	await _wait_frames(2)
	assert_equal(sm.current_state, InputStateMachine.State.GIVE_MODE, "点击传牌按钮应进入 GIVE_MODE")
	assert_true(board.give_sub_panel.visible, "GIVE_MODE 下 give_sub_panel 必须可见")
	assert_false(board.seat_panel_nodes[0].is_targetable, "GIVE_MODE 下当前席位 0 不可作为传牌目标")
	assert_true(board.seat_panel_nodes[1].is_targetable, "GIVE_MODE 下席位 1 必须为可传牌目标")
	sm.set_give_target_seat(1)
	await _wait_frames(2)
	assert_true(board.give_target_label.text.contains("Golem B"), "选择席位 1 后 give_target_label 必须更新显示接收席位名称")

	# 6. 点击工坊按钮进入 CRAFT_MODE 并执行 1920x1080 几何审计
	board.btn_cancel_action.pressed.emit()
	await _wait_frames(2)
	var audit_idle: UIGeometryAuditor.AuditResult = UIGeometryAuditor.audit_tree(board, true)
	assert_true(audit_idle.passed, "1920x1080 BoardView IDLE 态几何与遮挡审计必须全绿: %s" % str(audit_idle.issues))

	board.btn_mode_craft.pressed.emit()
	await _wait_frames(2)
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "点击制宝按钮应进入 CRAFT_MODE")
	assert_true(board.btn_confirm_craft.visible, "CRAFT_MODE 下确认合成按钮必须可见")

	# 7. 直接向 BoardView 强类型信号槽注入 null 上下文与边界 SlotRef（null 元素 / 越界坐标），验证绝对不崩溃
	var boundary_slots: Array[SlotRef] = [
		null,
		SlotRef.field(99, 99),
		SlotRef.field(-5, 0),
		SlotRef.river(99),
		SlotRef.river(-1),
		SlotRef.stage_zone(0),
		SlotRef.vortex(0)
	]
	board._on_highlight_slots_requested(boundary_slots)
	board._on_state_changed(InputStateMachine.State.IDLE, null)
	assert_true(board.stage_ability_slot.is_legal, "边界合法 SlotRef.stage_zone 仍应正常高亮")
	assert_true(board.vortex_slot.is_legal, "边界合法 SlotRef.vortex 仍应正常高亮")

	var empty_typed: Array[SlotRef] = []
	board._on_highlight_slots_requested(empty_typed)
	assert_false(board.stage_ability_slot.is_legal, "空 Array[SlotRef] 应清空关卡槽高亮")
	assert_false(board.vortex_slot.is_legal, "空 Array[SlotRef] 应清空漩涡槽高亮")

	# 8. 营地奖励阶段防冲刷守卫校验：AWAITING_CAMP_REWARD_TARGET 时发射空高亮不得抹除营地高亮
	var camp_def := CardDefinition.new()
	camp_def.card_id = &"QA_CAMP_REWARD"
	camp_def.card_type = CardDefinition.CardType.CAMP_REWARD
	var camp_inst := st.create_card_instance(camp_def, 0)
	st.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
	st.pending_camp_reward_seat = 0
	st.pending_camp_reward_card_id = camp_inst.instance_id
	sm.cancel_to_idle()
	await _wait_frames(1)
	assert_true(board.field_slot_nodes[1][0].is_camp_highlight, "营地奖励阶段 cancel_to_idle 不得冲刷中层空槽营地高亮")
	st.phase = GameState.Phase.NORMAL
	st.pending_camp_reward_card_id = -1
	sm.cancel_to_idle()

	await _unmount_and_free(board)

# ------------------------------------------------------------------------------
# QA-05: 逆向打压（30 次高频状态切换 + 输入锁防穿透 + 真实指令链路不变量）
# ------------------------------------------------------------------------------
func test_qa_05_stress_rapid_mode_switching_and_input_lock() -> void:
	print("  >>> [QA-05] 逆向破坏打压：30 次高频状态切换、输入锁拦截与端到端指令链路")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR")
	var st := engine.initialize_stage_a(cfg, 10640)

	var et0: StringName = st.eternals.keys()[0]
	st.get_eternal(et0).status = EternalState.Status.REVIVED
	st.revival_shrine = [et0]

	var board := await _mount_board_1080p(engine)
	var sm: InputStateMachine = board.state_machine

	var signal_errors := [0]
	sm.state_changed.connect(func(_s: InputStateMachine.State, ctx: StateChangeContext):
		if ctx == null:
			signal_errors[0] += 1
	)
	sm.highlight_slots_requested.connect(func(slots: Array[SlotRef]):
		for sr in slots:
			if sr == null:
				signal_errors[0] += 1
	)

	var p0 := st.get_current_player()
	var cid0: int = p0.hand[0]

	# 1. 连续 30 轮高频切换 PLAY -> CRAFT -> GIVE -> CANCEL
	for _round in range(30):
		sm.on_hand_card_clicked(cid0)
		board.btn_mode_craft.pressed.emit()
		board.btn_mode_give.pressed.emit()
		board.btn_cancel_action.pressed.emit()

	assert_equal(signal_errors[0], 0, "30 轮高频模式切换不得发射任何 null StateChangeContext 或 null SlotRef")
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "高频打压结束取消后状态必须回归 IDLE")
	assert_false(board.field_slot_nodes[0][0].is_legal, "高频打压取消后场地高亮必须清零")

	# 2. 输入锁开启期间点击拦截
	sm.set_input_locked(true)
	sm.on_hand_card_clicked(cid0)
	board.btn_mode_give.pressed.emit()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "is_input_locked=true 期间点击手牌与模式按钮必须被拦截")
	sm.set_input_locked(false)

	# 3. 端到端真实出牌与传牌并验证不变量
	var cmd_play := PlayCardCommand.new(p0.seat_id, p0.hand[0], PlayCardCommand.DestinationType.RIVER)
	assert_true(engine.execute_command(cmd_play).is_valid, "真实出牌入河必须成功")
	var p1 := st.get_current_player()
	var cmd_give := GiveCardCommand.new(p1.seat_id, 2, p1.hand[0])
	assert_true(engine.execute_command(cmd_give).is_valid, "真实传牌给席位 2 必须成功")
	assert_true(st.verify_state_invariants().is_valid, "真实指令链执行完毕后状态不变量必须 100% 成立")

	await _unmount_and_free(board)
