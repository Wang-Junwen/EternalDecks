# QA 独立异源验收测试：Task #95 【其余永恒者能力卡（幽灵/骷髅/木乃伊/A组4卡/吸血鬼）交互流转与说明书逐一核验】
# 脱离开发实现，独立依据《官方桌游规则母本》与 PRD #95 逐条黑盒验收：
# 1. 8 位永恒者母本字典与诅咒/牌库/文案完整性审计；
# 2. C-4 木乃伊逐张选库挂起态（AWAITING_MUMMY_DRAW）、序列化/读档恢复、空库/不足 3 张边界与逆向指令打压；
# 3. B-1 幽灵单人全魔像各抽 1 张 / 多人明牌讨论挂起态（AWAITING_GHOST_DISCUSSION）双模式分流与序列化恢复；
# 4. B-2 骷髅回心事件与满心边界、A 组 4 卡关卡 A 防白嫖漩涡守卫 & 消极打入河流、B-4 吸血鬼双 R 牌与禁紫诅咒；
# 5. 挂载真实 BoardView.tscn @ 1920x1080 端到端黑盒点击流（含多人/单人木乃伊、幽灵弹窗防误关、骷髅预警、A 组收集槽）；
# 6. 1920x1080 下 UIGeometryAuditor 对 GhostRevealDialog、StageAbilitySlot 与木乃伊选库高亮席位进行几何与遮挡审计。
extends "res://tests/framework/test_case.gd"

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const UIGeometryAuditor := preload("res://tests/framework/ui_geometry_auditor.gd")
const MummyDrawStepCommand := preload("res://scripts/core/commands/MummyDrawStepCommand.gd")
const EndGhostDiscussionCommand := preload("res://scripts/core/commands/EndGhostDiscussionCommand.gd")

func _init() -> void:
	super("【QA-95】其余 8 张永恒者能力卡（木乃伊/幽灵/骷髅/A组4卡/吸血鬼）全链路独立黑盒验收套件")

func run_tests() -> void:
	test_qa_95_1_master_data_audit()
	test_qa_95_2_mummy_core_state_machine_and_serialization()
	test_qa_95_3_ghost_dual_mode_and_serialization()
	test_qa_95_4_skeleton_group_a_vampire_rules()
	await test_qa_95_5_e2e_ui_blackbox_flows()
	await test_qa_95_6_ui_geometry_audit_1920x1080()

# ==============================================================================
# 辅助构建工具（独立测试造卡与场景挂载辅助）
# ==============================================================================
func _inject_ability_card(state: GameState, seat_id: int, card_id_name: StringName, ability_id: StringName, group_id: StringName) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = card_id_name
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = ability_id
	def.eternal_group = group_id
	var inst := state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

func _inject_number_card(state: GameState, seat_id: int, color: CardDefinition.CardColor, num: int, zone: CardInstance.Zone = CardInstance.Zone.PLAYER_HAND) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("QA_NUM_%d_%d" % [color, num])
	def.card_type = CardDefinition.CardType.NUMBER
	def.primary_color = color
	def.number_value = num
	var inst := state.create_card_instance(def, seat_id)
	var extra := {"seat_id": seat_id} if (zone == CardInstance.Zone.PLAYER_HAND or zone == CardInstance.Zone.PLAYER_DECK) else {}
	CardZones.move_card(state, inst.instance_id, zone, extra)
	return inst

func _clear_player_deck(state: GameState, seat_id: int) -> void:
	var p := state.get_player(seat_id)
	if p == null:
		return
	var copy := p.draw_pile.duplicate()
	for cid in copy:
		CardZones.move_card(state, cid, CardInstance.Zone.VORTEX)

func _mount_board_1080p(engine: GameEngine) -> BoardView:
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.size = Vector2i(1920, 1080)
		tree.root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.setup(engine)
	board.refresh_all()
	if tree != null:
		await tree.process_frame
		await tree.process_frame
	return board

func _unmount_and_free(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func _make_left_click(pos: Vector2 = Vector2(10, 10)) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	return ev

func _make_right_click(pos: Vector2 = Vector2(10, 10)) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	return ev

func _make_esc_key() -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	return ev

# ==============================================================================
# 模块 1：8 位永恒者母本字典、牌库构成与文案完整性盲审
# ==============================================================================
func test_qa_95_1_master_data_audit() -> void:
	print("  >>> [QA-95-1] 8 位永恒者母本字典、牌库与官方文案准确性核验")

	# 1. A 组 4 位：凤凰/美人鱼/国王/妖精
	var expected_a := {
		&"ET_PHOENIX": {"num": 1, "ab": &"ABILITY_PHOENIX", "name": "凤凰"},
		&"ET_MERMAID": {"num": 4, "ab": &"ABILITY_MERMAID", "name": "美人鱼"},
		&"ET_KING": {"num": 6, "ab": &"ABILITY_KING", "name": "国王"},
		&"ET_FAIRY": {"num": 9, "ab": &"ABILITY_FAIRY", "name": "妖精"},
	}
	for et_id in expected_a:
		var data := EternalDatabase.get_eternal(et_id)
		assert_false(data.is_empty(), "%s 元数据必须存在" % String(et_id))
		assert_equal(data.get("group", &""), &"A", "%s 必须属于 A 组" % String(et_id))
		assert_equal(data.get("name", ""), expected_a[et_id]["name"], "%s 中文名称匹配母本" % String(et_id))
		assert_equal(data.get("ability_id", &""), expected_a[et_id]["ab"], "%s ability_id 匹配" % String(et_id))
		assert_true(Array(data.get("forbidden_numbers", [])).has(expected_a[et_id]["num"]), "%s 诅咒必须禁用数字 %d" % [String(et_id), expected_a[et_id]["num"]])
		assert_equal(Array(data.get("cards", [])).size(), 8, "%s 专属牌库必须严格为 8 张" % String(et_id))

	# 2. B-1 幽灵：修正“次要魔像”错写，应覆盖“每个魔像”
	var ghost_data := EternalDatabase.get_eternal(&"ET_GHOST")
	assert_equal(ghost_data.get("ability_id", &""), &"ABILITY_GHOST", "幽灵 ability_id 正确")
	assert_equal(Array(ghost_data.get("forbidden_numbers", [])), [5, 7], "幽灵诅咒禁用 [5, 7]")
	var ghost_desc: String = str(ghost_data.get("ability_desc", ""))
	assert_true(ghost_desc.contains("每个魔像"), "幽灵能力描述必须对齐单人模式母本“每个魔像”: %s" % ghost_desc)
	assert_false(ghost_desc.contains("次要魔像"), "幽灵能力描述严禁残留“次要魔像”错误文案: %s" % ghost_desc)

	# 3. B-2 骷髅
	var skel_data := EternalDatabase.get_eternal(&"ET_SKELETON")
	assert_equal(skel_data.get("ability_id", &""), &"ABILITY_SKELETON", "骷髅 ability_id 正确")
	assert_equal(Array(skel_data.get("forbidden_numbers", [])), [2, 8], "骷髅诅咒禁用 [2, 8]")

	# 4. B-4 吸血鬼：无能力卡、6 数字卡 + 2 R 牌、禁紫、revival_reward 不得误标“★ 1 星”
	var vamp_data := EternalDatabase.get_eternal(&"ET_VAMPIRE")
	assert_equal(vamp_data.get("ability_id", &""), &"", "吸血鬼无专属能力卡")
	assert_true(Array(vamp_data.get("forbidden_colors", [])).has(CardDefinition.CardColor.PURPLE), "吸血鬼诅咒禁用紫色卡牌")
	var vamp_reward: String = str(vamp_data.get("revival_reward", ""))
	assert_false(vamp_reward.contains("1 星") or vamp_reward.contains("★"), "吸血鬼 revival_reward 严禁误导为 ★ 1 星 (当前: %s)" % vamp_reward)
	assert_equal(vamp_reward, "💎 双R牌库", "吸血鬼 revival_reward 应准确标为 💎 双R牌库")
	var vamp_cards: Array = vamp_data.get("cards", [])
	assert_equal(vamp_cards.size(), 8, "吸血鬼专属牌库必须为 8 张")
	var rare_cnt: int = 0
	var ab_cnt: int = 0
	for c in vamp_cards:
		if c.get("type", CardDefinition.CardType.NUMBER) == CardDefinition.CardType.RARE:
			rare_cnt += 1
		elif c.get("type", CardDefinition.CardType.NUMBER) == CardDefinition.CardType.ABILITY:
			ab_cnt += 1
	assert_equal(rare_cnt, 2, "吸血鬼专属牌库必须包含 2 张万能 R 牌")
	assert_equal(ab_cnt, 0, "吸血鬼专属牌库绝不能包含能力卡")

	# 核对 GameEngine.ETERNAL_DECK_SPECS 中吸血鬼牌库构成
	var engine_vamp_spec: Array = GameEngine.ETERNAL_DECK_SPECS.get(&"ET_VAMPIRE", [])
	assert_equal(engine_vamp_spec.size(), 8, "引擎字典吸血鬼牌库共 8 张")
	var eng_r_cnt: int = 0
	for item in engine_vamp_spec:
		if item is Dictionary and item.get("type", -1) == CardDefinition.CardType.RARE:
			eng_r_cnt += 1
	assert_equal(eng_r_cnt, 2, "引擎字典吸血鬼牌库严格含 2 张 R 牌")

	# 5. C-4 木乃伊
	var mummy_data := EternalDatabase.get_eternal(&"ET_MUMMY")
	assert_equal(mummy_data.get("ability_id", &""), &"ABILITY_MUMMY", "木乃伊 ability_id 正确")
	assert_true(Array(mummy_data.get("forbidden_colors", [])).has(CardDefinition.CardColor.YELLOW), "木乃伊诅咒禁用黄色")
	assert_true(bool(mummy_data.get("forbid_blue_yellow_dual", false)), "木乃伊诅咒禁用蓝黄双色")

# ==============================================================================
# 模块 2：C-4 木乃伊 Core 渐进式状态机、序列化恢复与逆向边界打压
# ==============================================================================
func test_qa_95_2_mummy_core_state_machine_and_serialization() -> void:
	print("  >>> [QA-95-2] C-4 木乃伊渐进抽牌状态机、序列化读档恢复与边界打压")

	# 场景 A：3P 多人局 3 步抽取 + 中途序列化读档继续执行 + 可抽自身
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_multiplayer(3, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD)
	engine.initialize_stage_a(cfg, 9502)
	var state := engine.get_state()
	var caster: int = state.current_seat_id
	var s1: int = (caster + 1) % 3
	var s2: int = (caster + 2) % 3

	var mummy_card := _inject_ability_card(state, caster, &"QA_MUMMY_CORE", &"ABILITY_MUMMY", &"C")
	var hand_before: int = state.get_player(caster).hand.size()
	var top_self: int = state.get_player(caster).draw_pile[0]
	var top_s1: int = state.get_player(s1).draw_pile[0]
	var top_s2: int = state.get_player(s2).draw_pile[0]

	var started_events: Array = []
	var drawn_events: Array = []
	engine.get_events().mummy_draw_started.connect(func(sid, tot): started_events.append([sid, tot]))
	engine.get_events().mummy_card_drawn.connect(func(sid, tid, cid, rem): drawn_events.append([sid, tid, cid, rem]))

	# 打入漩涡（未传 ability_target_seat_ids）
	var cmd_play := PlayCardCommand.new(caster, mummy_card.instance_id, PlayCardCommand.DestinationType.VORTEX)
	var res_play := engine.execute_command(cmd_play)
	assert_true(res_play.is_valid, "木乃伊打入漩涡必须成功")
	assert_equal(state.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "进入 AWAITING_MUMMY_DRAW 挂起态")
	assert_equal(state.pending_mummy_seat, caster, "pending_mummy_seat 为施放者")
	assert_equal(state.pending_mummy_draws_left, 3, "剩余抽牌次数应为 3")
	assert_equal(state.current_seat_id, caster, "挂起期不得提前切换行动席位")
	assert_equal(started_events.size(), 1, "发射 1 次 mummy_draw_started")
	assert_equal(started_events[0], [caster, 3], "mummy_draw_started 参数正确")

	# 逆向打压：挂起期间禁止常规操作 / 错误席位操作
	var other_card_id: int = state.get_player(caster).hand[0]
	var res_bad_play := engine.execute_command(PlayCardCommand.new(caster, other_card_id, PlayCardCommand.DestinationType.RIVER))
	assert_false(res_bad_play.is_valid, "AWAITING_MUMMY_DRAW 期间严禁继续出牌")
	var res_bad_give := engine.execute_command(GiveCardCommand.new(caster, s1, other_card_id))
	assert_false(res_bad_give.is_valid, "AWAITING_MUMMY_DRAW 期间严禁传牌")
	var res_bad_end_ghost := engine.execute_command(EndGhostDiscussionCommand.new(caster))
	assert_false(res_bad_end_ghost.is_valid, "AWAITING_MUMMY_DRAW 期间严禁执行 EndGhostDiscussionCommand")
	var res_wrong_seat := engine.execute_command(MummyDrawStepCommand.new(s1, caster))
	assert_false(res_wrong_seat.is_valid, "非 pending_mummy_seat 不得提交抽牌步骤")
	assert_equal(res_wrong_seat.error_code, &"ERR_WRONG_SEAT", "错误席位应返回 ERR_WRONG_SEAT")

	# 验证 get_legal_actions 仅返回 MummyDrawStepCommand
	var legal_actions := RuleEngine.get_legal_actions(state, caster)
	assert_equal(legal_actions.size(), 3, "3 个席位均有牌库时，合法行动数为 3")
	assert_true(legal_actions[0] is MummyDrawStepCommand, "合法行动必须为 MummyDrawStepCommand")

	# 第 1 步：抽自身牌库 (AC-MUM-02)
	var res_step1 := engine.execute_command(MummyDrawStepCommand.new(caster, caster))
	assert_true(res_step1.is_valid, "第 1 步抽取自身牌库必须合法")
	assert_true(state.get_player(caster).has_card_in_hand(top_self), "抽得自身牌库顶牌已立刻加入手牌")
	assert_equal(state.pending_mummy_draws_left, 2, "抽 1 张后剩余次数为 2")
	assert_equal(state.pending_mummy_drawn_cards, [top_self], "pending_mummy_drawn_cards 精确记录已抽牌 ID")
	assert_equal(state.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "第 1 步后仍停留在挂起态")

	# 序列化与反序列化读档恢复测试（关键：挂起中途存档读档接着抽，及 AWAITING_PRESENTATION 安全回退）
	var saved_dict := state.serialize()
	var loaded_state := GameState.new()
	loaded_state.deserialize(saved_dict)
	assert_equal(loaded_state.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "读档后必须保留 AWAITING_MUMMY_DRAW 状态")
	assert_equal(loaded_state.pending_mummy_seat, caster, "读档后必须保留 pending_mummy_seat")
	assert_equal(loaded_state.pending_mummy_draws_left, 2, "读档后必须保留 pending_mummy_draws_left == 2")
	assert_equal(loaded_state.pending_mummy_drawn_cards, [top_self], "读档后必须保留已抽卡牌记录")
	assert_true(loaded_state.verify_state_invariants().is_valid, "读档恢复后状态不变量完好")

	var pres_dict := saved_dict.duplicate(true)
	pres_dict["phase"] = GameState.Phase.AWAITING_PRESENTATION
	var pres_loaded := GameState.new()
	pres_loaded.deserialize(pres_dict)
	assert_equal(pres_loaded.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "AWAITING_PRESENTATION 读档必须安全回退为 AWAITING_MUMMY_DRAW")

	# 在原引擎继续第 2 步抽 s1、第 3 步抽 s2
	var res_step2 := engine.execute_command(MummyDrawStepCommand.new(caster, s1))
	assert_true(res_step2.is_valid, "第 2 步抽席位 s1 必须合法")
	assert_true(state.get_player(caster).has_card_in_hand(top_s1), "第 2 张牌立刻加入手牌")
	assert_equal(state.pending_mummy_draws_left, 1, "剩余次数为 1")

	var res_step3 := engine.execute_command(MummyDrawStepCommand.new(caster, s2))
	assert_true(res_step3.is_valid, "第 3 步抽席位 s2 必须合法")
	assert_true(state.get_player(caster).has_card_in_hand(top_s2), "第 3 张牌立刻加入手牌")
	assert_equal(state.phase, GameState.Phase.NORMAL, "抽满 3 张后必须自动恢复 NORMAL")
	assert_equal(state.pending_mummy_seat, -1, "pending_mummy_seat 必须清空")
	assert_equal(state.pending_mummy_draws_left, 0, "pending_mummy_draws_left 必须归零")
	assert_true(state.pending_mummy_drawn_cards.is_empty(), "pending_mummy_drawn_cards 必须清空")
	assert_equal(state.get_player(caster).hand.size(), hand_before - 1 + 3, "手牌净增加 2 张，超上限不弃牌不额外补牌")
	assert_equal(state.current_seat_id, s1, "抽满后必须正常轮转至下一席位")
	assert_equal(drawn_events.size(), 3, "共发射 3 次 mummy_card_drawn")
	assert_true(state.verify_state_invariants().is_valid, "木乃伊 3 步完成后状态不变量完好")

	# 场景 B：AC-MUM-03 全场牌库总余牌 < 3（仅 2 张）+ AC-MUM-06 拒绝空牌库
	var eng_low := GameEngine.new()
	eng_low.initialize_stage_a(StageRunConfig.create_multiplayer(3, &"STAGE_A_NATURE_STAR"), 9503)
	var st_low := eng_low.get_state()
	for p in st_low.players:
		_clear_player_deck(st_low, p.seat_id)
	var low_c0 := _inject_number_card(st_low, 0, CardDefinition.CardColor.RED, 2, CardInstance.Zone.PLAYER_DECK)
	var low_c1 := _inject_number_card(st_low, 1, CardDefinition.CardColor.BLUE, 4, CardInstance.Zone.PLAYER_DECK)
	var mum_low := _inject_ability_card(st_low, 0, &"QA_MUMMY_LOW", &"ABILITY_MUMMY", &"C")
	assert_true(eng_low.execute_command(PlayCardCommand.new(0, mum_low.instance_id, PlayCardCommand.DestinationType.VORTEX)).is_valid, "总余牌 2 张时打入木乃伊成功")
	assert_equal(st_low.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "进入挂起态")
	assert_equal(st_low.pending_mummy_draws_left, 2, "总余牌 2 张时抽牌次数应钳位为 2")

	# 尝试抽空牌库席位 2 (AC-MUM-06)
	var res_empty_target := eng_low.execute_command(MummyDrawStepCommand.new(0, 2))
	assert_false(res_empty_target.is_valid, "点击空牌库席位 2 必须被拒绝")
	assert_equal(res_empty_target.error_code, &"ERR_TARGET_DECK_EMPTY", "空牌库错误码为 ERR_TARGET_DECK_EMPTY")

	# 抽走 0 和 1 仅剩的 2 张
	assert_true(eng_low.execute_command(MummyDrawStepCommand.new(0, 0)).is_valid, "抽走 seat 0 仅剩 1 张")
	assert_false(eng_low.execute_command(MummyDrawStepCommand.new(0, 0)).is_valid, "seat 0 被抽空后再次抽 seat 0 必须被拒")
	assert_true(eng_low.execute_command(MummyDrawStepCommand.new(0, 1)).is_valid, "抽走 seat 1 仅剩 1 张")
	assert_equal(st_low.phase, GameState.Phase.NORMAL, "抽完仅剩 2 张后立即结束挂起态")
	assert_true(st_low.get_player(0).has_card_in_hand(low_c0.instance_id) and st_low.get_player(0).has_card_in_hand(low_c1.instance_id), "两张剩余牌均入手")
	assert_equal(st_low.current_seat_id, 1, "轮转至席位 1")
	assert_true(st_low.verify_state_invariants().is_valid, "不足 3 张边界完成后状态不变量完好")

	# 场景 C：AC-MUM-04 全场总余牌为 0
	var eng_zero := GameEngine.new()
	eng_zero.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR"), 9504)
	var st_zero := eng_zero.get_state()
	for p in st_zero.players:
		_clear_player_deck(st_zero, p.seat_id)
	var mum_zero := _inject_ability_card(st_zero, 0, &"QA_MUMMY_ZERO", &"ABILITY_MUMMY", &"C")
	assert_true(eng_zero.execute_command(PlayCardCommand.new(0, mum_zero.instance_id, PlayCardCommand.DestinationType.VORTEX)).is_valid, "全场牌库为 0 时仍可打入漩涡")
	assert_equal(st_zero.phase, GameState.Phase.NORMAL, "全场牌库为 0 时绝不进入挂起态")
	assert_equal(st_zero.current_seat_id, 1, "抽 0 张直接结束回合轮转")
	assert_true(st_zero.verify_state_invariants().is_valid, "0 余牌边界状态不变量完好")

# ==============================================================================
# 模块 3：B-1 幽灵双模式分流、序列化与多人讨论闭环
# ==============================================================================
func test_qa_95_3_ghost_dual_mode_and_serialization() -> void:
	print("  >>> [QA-95-3] B-1 幽灵单人全魔像抽牌 / 多人明牌讨论挂起态与序列化核验")

	# 场景 A：AC-GHO-01 单人模式全魔像各抽 1 张
	var eng_solo := GameEngine.new()
	eng_solo.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR"), 9505)
	var st_solo := eng_solo.get_state()
	var solo_signals: Array = []
	var multi_signals: Array = []
	eng_solo.get_events().ghost_solo_draw_resolved.connect(func(sid, mp): solo_signals.append([sid, mp]))
	eng_solo.get_events().ghost_hands_revealed.connect(func(sid): multi_signals.append(sid))

	var g_solo_card := _inject_ability_card(st_solo, 0, &"QA_GHOST_SOLO", &"ABILITY_GHOST", &"B")
	var top_cards: Array[int] = [st_solo.get_player(0).draw_pile[0], st_solo.get_player(1).draw_pile[0], st_solo.get_player(2).draw_pile[0]]
	var p1_hand_before := st_solo.get_player(1).hand.size()
	var p2_hand_before := st_solo.get_player(2).hand.size()

	assert_true(eng_solo.execute_command(PlayCardCommand.new(0, g_solo_card.instance_id, PlayCardCommand.DestinationType.VORTEX)).is_valid, "单人幽灵打入漩涡成功")
	assert_equal(st_solo.phase, GameState.Phase.NORMAL, "单人模式绝不进入 AWAITING_GHOST_DISCUSSION")
	assert_equal(multi_signals.size(), 0, "单人模式绝不发射 ghost_hands_revealed")
	assert_equal(solo_signals.size(), 1, "单人模式发射 1 次 ghost_solo_draw_resolved")
	assert_true(st_solo.get_player(0).has_card_in_hand(top_cards[0]), "魔像 0 抽得自身牌库顶牌")
	assert_true(st_solo.get_player(1).has_card_in_hand(top_cards[1]), "魔像 1 抽得自身牌库顶牌")
	assert_true(st_solo.get_player(2).has_card_in_hand(top_cards[2]), "魔像 2 抽得自身牌库顶牌")
	assert_equal(st_solo.get_player(1).hand.size(), p1_hand_before + 1, "魔像 1 手牌 +1")
	assert_equal(st_solo.get_player(2).hand.size(), p2_hand_before + 1, "魔像 2 手牌 +1")
	assert_equal(st_solo.current_seat_id, 1, "单人模式即时完成并轮转至下一魔像")
	assert_true(st_solo.verify_state_invariants().is_valid, "单人幽灵状态不变量完好")

	# 场景 B：AC-GHO-02 单人模式部分/全部牌库为空
	var eng_solo_empty := GameEngine.new()
	eng_solo_empty.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR"), 9506)
	var st_se := eng_solo_empty.get_state()
	for p in st_se.players:
		_clear_player_deck(st_se, p.seat_id)
	var solo_empty_map: Dictionary = {}
	eng_solo_empty.get_events().ghost_solo_draw_resolved.connect(func(_sid, mp): solo_empty_map.merge(mp, true))
	var g_se_card := _inject_ability_card(st_se, 0, &"QA_GHOST_SE", &"ABILITY_GHOST", &"B")
	assert_true(eng_solo_empty.execute_command(PlayCardCommand.new(0, g_se_card.instance_id, PlayCardCommand.DestinationType.VORTEX)).is_valid, "全魔像牌库为空时单人幽灵仍正常结算")
	assert_equal(int(solo_empty_map.get(0, 999)), -1, "空牌库魔像 0 记录为 -1")
	assert_equal(int(solo_empty_map.get(1, 999)), -1, "空牌库魔像 1 记录为 -1")
	assert_equal(int(solo_empty_map.get(2, 999)), -1, "空牌库魔像 2 记录为 -1")
	assert_true(st_se.verify_state_invariants().is_valid, "全空边界状态不变量完好")

	# 场景 C：AC-GHO-03 & AC-GHO-04 多人模式明牌讨论（绝不抽牌）+ 序列化恢复 + 结束讨论补牌轮转
	var eng_mp := GameEngine.new()
	eng_mp.initialize_stage_a(StageRunConfig.create_multiplayer(3, &"STAGE_A_NATURE_STAR"), 9507)
	var st_mp := eng_mp.get_state()
	var mp_reveal_events: Array = []
	var mp_solo_events: Array = []
	eng_mp.get_events().ghost_hands_revealed.connect(func(sid): mp_reveal_events.append(sid))
	eng_mp.get_events().ghost_solo_draw_resolved.connect(func(sid, mp): mp_solo_events.append([sid, mp]))

	var g_mp_card := _inject_ability_card(st_mp, 0, &"QA_GHOST_MP", &"ABILITY_GHOST", &"B")
	var mp_h0_before := st_mp.get_player(0).hand.size()
	var mp_d0_before := st_mp.get_player(0).draw_pile.size()
	var mp_d1_before := st_mp.get_player(1).draw_pile.size()
	var mp_d2_before := st_mp.get_player(2).draw_pile.size()

	assert_true(eng_mp.execute_command(PlayCardCommand.new(0, g_mp_card.instance_id, PlayCardCommand.DestinationType.VORTEX)).is_valid, "多人模式幽灵打入漩涡成功")
	assert_equal(st_mp.phase, GameState.Phase.AWAITING_GHOST_DISCUSSION, "多人幽灵必须进入 AWAITING_GHOST_DISCUSSION")
	assert_equal(st_mp.pending_ghost_seat, 0, "pending_ghost_seat 为 0")
	assert_equal(st_mp.current_seat_id, 0, "讨论挂起期不得轮转回合")
	assert_equal(mp_reveal_events, [0], "多人模式发射 ghost_hands_revealed")
	assert_equal(mp_solo_events.size(), 0, "多人模式绝不发射单人抽牌事件")
	# 绝不给任何人抽牌也不提前补牌！
	assert_equal(st_mp.get_player(0).hand.size(), mp_h0_before - 1, "打出者手牌仅消耗幽灵卡，未抽牌也未提前补牌")
	assert_equal(st_mp.get_player(0).draw_pile.size(), mp_d0_before, "Seat 0 牌库余数不得变化")
	assert_equal(st_mp.get_player(1).draw_pile.size(), mp_d1_before, "Seat 1 牌库余数不得变化")
	assert_equal(st_mp.get_player(2).draw_pile.size(), mp_d2_before, "Seat 2 牌库余数不得变化")

	# 序列化/读档验证
	var ghost_saved := st_mp.serialize()
	var ghost_loaded := GameState.new()
	ghost_loaded.deserialize(ghost_saved)
	assert_equal(ghost_loaded.phase, GameState.Phase.AWAITING_GHOST_DISCUSSION, "读档后必须保持 AWAITING_GHOST_DISCUSSION")
	assert_equal(ghost_loaded.pending_ghost_seat, 0, "读档后必须保留 pending_ghost_seat == 0")
	assert_true(ghost_loaded.verify_state_invariants().is_valid, "多人幽灵挂起态序列化读档后不变量完好")

	var ghost_pres_dict := ghost_saved.duplicate(true)
	ghost_pres_dict["phase"] = GameState.Phase.AWAITING_PRESENTATION
	var ghost_pres_loaded := GameState.new()
	ghost_pres_loaded.deserialize(ghost_pres_dict)
	assert_equal(ghost_pres_loaded.phase, GameState.Phase.AWAITING_GHOST_DISCUSSION, "AWAITING_PRESENTATION 读档必须安全回退为 AWAITING_GHOST_DISCUSSION")

	# 逆向打压：讨论期间拒斥其他命令与错误席位 EndGhostDiscussionCommand
	var bad_cid: int = st_mp.get_player(0).hand[0]
	assert_false(eng_mp.execute_command(PlayCardCommand.new(0, bad_cid, PlayCardCommand.DestinationType.RIVER)).is_valid, "讨论期间严禁出牌")
	assert_false(eng_mp.execute_command(MummyDrawStepCommand.new(0, 1)).is_valid, "讨论期间严禁执行木乃伊抽牌")
	var bad_end := eng_mp.execute_command(EndGhostDiscussionCommand.new(1))
	assert_false(bad_end.is_valid, "非 pending_ghost_seat 严禁结束讨论")
	assert_equal(bad_end.error_code, &"ERR_WRONG_SEAT", "错误席位应返回 ERR_WRONG_SEAT")
	assert_equal(RuleEngine.get_legal_actions(st_mp, 0).size(), 1, "讨论期间唯一合法行动为 EndGhostDiscussionCommand")

	# 提交结束讨论
	var ok_end := eng_mp.execute_command(EndGhostDiscussionCommand.new(0))
	assert_true(ok_end.is_valid, "正确席位结束讨论必须成功")
	assert_equal(st_mp.phase, GameState.Phase.NORMAL, "讨论结束后恢复 NORMAL")
	assert_equal(st_mp.pending_ghost_seat, -1, "pending_ghost_seat 必须清空")
	assert_equal(st_mp.get_player(0).hand.size(), 3, "讨论结束后打出者手牌补至 3 张")
	assert_equal(st_mp.current_seat_id, 1, "讨论结束后正常轮转至席位 1")
	assert_true(st_mp.verify_state_invariants().is_valid, "多人幽灵闭环完成后状态不变量完好")

# ==============================================================================
# 模块 4：B-2 骷髅、A 组 4 卡与 B-4 吸血鬼核心规则校验
# ==============================================================================
func test_qa_95_4_skeleton_group_a_vampire_rules() -> void:
	print("  >>> [QA-95-4] B-2 骷髅、A 组 4 卡 (凤凰/美人鱼/国王/妖精) 与 B-4 吸血鬼规则校验")

	# 1. B-2 骷髅：耗心后恢复 + resources_changed 广播 + 满心不溢出（含专家 2 心上限）
	var eng_sk := GameEngine.new()
	eng_sk.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.EXPERT), 9508)
	var st_sk := eng_sk.get_state()
	var res_events: Array = []
	eng_sk.get_events().resources_changed.connect(func(ah, sh, jw, stc): res_events.append([ah, sh, jw, stc]))

	assert_equal(st_sk.resources.max_hearts, 2, "专家难度初始最大心心为 2")
	# 满心空放
	var sk_full := _inject_ability_card(st_sk, 0, &"QA_SKEL_FULL", &"ABILITY_SKELETON", &"B")
	assert_true(eng_sk.execute_command(PlayCardCommand.new(0, sk_full.instance_id, PlayCardCommand.DestinationType.VORTEX)).is_valid, "满心空放骷髅合法")
	assert_equal(st_sk.resources.available_hearts, 2, "满心空放绝不溢出超过 max_hearts")
	assert_equal(st_sk.resources.spent_hearts, 0, "满心空放 spent_hearts 保持 0")

	# 消耗 1 颗心再打出骷髅
	assert_true(st_sk.resources.spend_heart(1), "前置消耗 1 心")
	assert_equal(st_sk.resources.available_hearts, 1, "可用心减为 1")
	res_events.clear()
	var cur_s := st_sk.current_seat_id
	var sk_heal := _inject_ability_card(st_sk, cur_s, &"QA_SKEL_HEAL", &"ABILITY_SKELETON", &"B")
	assert_true(eng_sk.execute_command(PlayCardCommand.new(cur_s, sk_heal.instance_id, PlayCardCommand.DestinationType.VORTEX)).is_valid, "耗心后打入骷髅成功")
	assert_equal(st_sk.resources.available_hearts, 2, "可用心心恢复为 2")
	assert_equal(st_sk.resources.spent_hearts, 0, "已花费心心归 0")
	assert_true(res_events.size() >= 1, "骷髅恢复心心后必须触发 resources_changed 事件")
	assert_true(st_sk.verify_state_invariants().is_valid, "骷髅状态不变量完好")

	# 2. A 组 4 卡（凤凰/美人鱼/国王/妖精）关卡 A 防白嫖与集星 + 消极进河流 + 非关卡 A 切换
	var eng_a := GameEngine.new()
	eng_a.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR"), 9509)
	var st_a := eng_a.get_state()
	var a_abilities := [
		[&"QA_PHX", &"ABILITY_PHOENIX"],
		[&"QA_MER", &"ABILITY_MERMAID"],
		[&"QA_KNG", &"ABILITY_KING"],
		[&"QA_FRY", &"ABILITY_FAIRY"]
	]

	# AC-GRA-02：关卡 A 下 4 张 A 组卡全部严禁打入 VORTEX
	for pair in a_abilities:
		var seat_cur := st_a.current_seat_id
		var c_vortex := _inject_ability_card(st_a, seat_cur, StringName(String(pair[0]) + "_V"), pair[1], &"A")
		var res_vortex := eng_a.execute_command(PlayCardCommand.new(seat_cur, c_vortex.instance_id, PlayCardCommand.DestinationType.VORTEX))
		assert_false(res_vortex.is_valid, "关卡 A 下 %s 严禁打入漩涡白嫖星星" % String(pair[1]))
		assert_equal(res_vortex.error_code, &"ERR_STAGE_A_MUST_USE_STAGE_ZONE", "%s 进漩涡应返回 ERR_STAGE_A_MUST_USE_STAGE_ZONE" % String(pair[1]))
		CardZones.move_card(st_a, c_vortex.instance_id, CardInstance.Zone.VORTEX)

	# AC-GRA-03：消极打入河流均合法，不计入 stage_a_abilities_played 也不得星 6
	var stars_before_river := st_a.resources.star_count
	var c_river := _inject_ability_card(st_a, st_a.current_seat_id, &"QA_FAIRY_RIVER", &"ABILITY_FAIRY", &"A")
	assert_true(eng_a.execute_command(PlayCardCommand.new(st_a.current_seat_id, c_river.instance_id, PlayCardCommand.DestinationType.RIVER)).is_valid, "A 组妖精允许消极打入生命之河")
	assert_equal(st_a.stage_a_abilities_played.size(), 0, "消极进河流不得计入 stage_a_abilities_played")
	assert_equal(st_a.resources.star_count, stars_before_river, "消极进河流不得触发星 6")

	# AC-GRA-01：依次打入 凤凰/美人鱼/妖精 至 STAGE_ZONE 集齐 3 张获星 6，第 4 张国王幂等
	for idx in range(4):
		var pair: Array = a_abilities[idx]
		var s_now := st_a.current_seat_id
		var c_sz := _inject_ability_card(st_a, s_now, StringName(String(pair[0]) + "_SZ"), pair[1], &"A")
		var res_sz := eng_a.execute_command(PlayCardCommand.new(s_now, c_sz.instance_id, PlayCardCommand.DestinationType.STAGE_ZONE))
		assert_true(res_sz.is_valid, "关卡 A 第 %d 张 A 组卡 (%s) 打入 STAGE_ZONE 必须成功" % [idx + 1, String(pair[1])])
		if idx < 2:
			assert_equal(st_a.resources.star_count, stars_before_river, "第 %d 张打入时尚未凑齐 3 张，不提前获星 6" % (idx + 1))
			assert_false(st_a.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_6), "星 6 尚未达成")
		elif idx == 2:
			assert_equal(st_a.resources.star_count, stars_before_river + 1, "打入第 3 张必须立即获星 6！")
			assert_true(st_a.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_6), "星 6 必须已激活")
		else:
			assert_equal(st_a.resources.star_count, stars_before_river + 1, "第 4 张打入幂等，绝不重复颁发星 6")

	# 非关卡 A 守卫验证：非关卡 A 打入 STAGE_ZONE 被拒（含妖精提示），打入 VORTEX 获星
	var eng_b := GameEngine.new()
	eng_b.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_B_SHADOW"), 9510)
	var st_b := eng_b.get_state()
	st_b.stage_id = &"STAGE_B_SHADOW"
	var fairy_b := _inject_ability_card(st_b, 0, &"QA_FAIRY_B", &"ABILITY_FAIRY", &"A")
	var res_b_sz := eng_b.execute_command(PlayCardCommand.new(0, fairy_b.instance_id, PlayCardCommand.DestinationType.STAGE_ZONE))
	assert_false(res_b_sz.is_valid, "非关卡 A 严禁打入 STAGE_ZONE")
	assert_equal(res_b_sz.error_code, &"ERR_STAGE_ZONE_ONLY_STAGE_A", "非关卡 A 返回 ERR_STAGE_ZONE_ONLY_STAGE_A")
	var stars_b0 := st_b.resources.star_count
	assert_true(eng_b.execute_command(PlayCardCommand.new(0, fairy_b.instance_id, PlayCardCommand.DestinationType.VORTEX)).is_valid, "非关卡 A A 组妖精打入漩涡合法")
	assert_equal(st_b.resources.star_count, stars_b0 + 1, "非关卡 A 打入漩涡立即奖励 1 星")

	# 验证非 A 组卡在 STAGE_ZONE 的提示含“妖精”
	var ghost_sz := _inject_ability_card(st_a, st_a.current_seat_id, &"QA_GHOST_SZ", &"ABILITY_GHOST", &"B")
	var res_non_a := RuleEngine.validate_command(st_a, PlayCardCommand.new(st_a.current_seat_id, ghost_sz.instance_id, PlayCardCommand.DestinationType.STAGE_ZONE))
	assert_false(res_non_a.is_valid, "B 组卡严禁打入 STAGE_ZONE")
	assert_true(res_non_a.hint_message.contains("妖精"), "关卡区类型拦截提示 hint_message 必须包含“妖精”: %s" % res_non_a.hint_message)

	# 3. B-4 吸血鬼：复苏后禁紫诅咒生效 + 2 张 R 牌入牌库且可无视地形打出
	var eng_v := GameEngine.new()
	eng_v.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR"), 9511)
	var st_v := eng_v.get_state()
	# 确保吸血鬼在神殿并复苏
	if st_v.get_eternal(&"ET_VAMPIRE") == null:
		var new_vamp := EternalState.new(&"ET_VAMPIRE", "吸血鬼", &"B", 1)
		new_vamp.sync_from_database()
		st_v.eternals[&"ET_VAMPIRE"] = new_vamp
	var vamp_et := st_v.get_eternal(&"ET_VAMPIRE")
	vamp_et.status = EternalState.Status.REVIVED
	var purple_card := _inject_number_card(st_v, 0, CardDefinition.CardColor.PURPLE, 5)
	var res_purp := eng_v.execute_command(PlayCardCommand.new(0, purple_card.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 0))
	assert_false(res_purp.is_valid, "吸血鬼复苏诅咒激活时，紫色数字牌严禁打入场地")
	# 构造一张万能 R 牌应可无视诅咒与地形打出
	var r_def := CardDefinition.new()
	r_def.card_id = &"QA_VAMP_R"
	r_def.card_type = CardDefinition.CardType.RARE
	r_def.rarity = CardDefinition.Rarity.RARE
	var r_inst := st_v.create_card_instance(r_def, 0)
	CardZones.move_card(st_v, r_inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})
	assert_true(eng_v.execute_command(PlayCardCommand.new(0, r_inst.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 0)).is_valid, "吸血鬼R牌无视禁紫诅咒成功落场")

# ==============================================================================
# 模块 5：端到端 UI 黑盒点击流与逆向破坏打压（BoardView.tscn @ 1920x1080）
# ==============================================================================
func test_qa_95_5_e2e_ui_blackbox_flows() -> void:
	print("  >>> [QA-95-5] 真实 BoardView.tscn 端到端 UI 黑盒点击流与逆向打压")

	# ------------------------------------------------------------------
	# 5.1 多人模式木乃伊端到端点击流（含抽自身、席位高亮、锁定防撤销）
	# ------------------------------------------------------------------
	var eng_mp := GameEngine.new()
	eng_mp.initialize_stage_a(StageRunConfig.create_multiplayer(3, &"STAGE_A_NATURE_STAR"), 9512)
	var st_mp := eng_mp.get_state()
	var board_mp := await _mount_board_1080p(eng_mp)

	var mum_mp := _inject_ability_card(st_mp, 0, &"QA_UI_MUM_MP", &"ABILITY_MUMMY", &"C")
	board_mp.refresh_all()
	await board_mp.get_tree().process_frame

	# 1) 黑盒点击木乃伊手牌进入 PLAY_MODE
	var mum_card_view: Control = board_mp.hand_card_nodes.get(mum_mp.instance_id)
	assert_true(mum_card_view != null, "木乃伊手牌视图必须存在于 hand_card_nodes")
	mum_card_view.gui_input.emit(_make_left_click())
	await board_mp.get_tree().process_frame
	assert_equal(board_mp.state_machine.current_state, InputStateMachine.State.PLAY_MODE, "点击木乃伊卡后进入 PLAY_MODE")
	assert_true(board_mp.vortex_slot.is_legal, "选中木乃伊卡后漩涡必须亮起")
	assert_true(board_mp.rule_explanation_label.text.contains("法老亡魂引渡"), "选中提示含木乃伊引导")

	# 2) 点击 VortexSlot 打入漩涡
	board_mp.vortex_slot.gui_input.emit(_make_left_click())
	await board_mp.get_tree().process_frame
	assert_equal(st_mp.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "打入漩涡后进入 AWAITING_MUMMY_DRAW")

	# 验证 3 个 PlayerSeatPanel（含 is_active_turn == true 的席位 0！）均亮起且展示抽牌提示
	var sp0: PlayerSeatPanel = board_mp.seat_panel_nodes[0]
	var sp1: PlayerSeatPanel = board_mp.seat_panel_nodes[1]
	var sp2: PlayerSeatPanel = board_mp.seat_panel_nodes[2]
	assert_true(sp0.is_active_turn and sp0.is_targetable, "当前行动席位 0 必须同时高亮为可选木乃伊目标")
	assert_true(sp0.target_pointer_arrow.visible and sp0.arrow_label.text.contains("抽"), "席位 0 必须展示含“抽”字的指针提示")
	assert_true(sp1.is_targetable and sp2.is_targetable, "其余有余牌席位 1/2 同样高亮")

	# 3) 逆向打压：ESC / 右键 / 取消按钮 / 常规输入全部被阻断
	board_mp._unhandled_input(_make_esc_key())
	board_mp._unhandled_input(_make_right_click())
	board_mp.btn_cancel_action.pressed.emit()
	await board_mp.get_tree().process_frame
	assert_equal(st_mp.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "ESC/右键/取消绝不能退出 AWAITING_MUMMY_DRAW")
	assert_true(board_mp.rule_explanation_label.text.contains("木乃伊抽牌锁定") and board_mp.rule_explanation_label.text.contains("不可撤销"), "取消/ESC 必须提示木乃伊抽牌锁定不可撤销")
	board_mp.btn_mode_give.pressed.emit()
	await board_mp.get_tree().process_frame
	assert_true(board_mp.state_machine.current_state != InputStateMachine.State.GIVE_MODE, "AWAITING_MUMMY_DRAW 期间严禁切换为 GIVE_MODE")
	assert_true(board_mp.rule_explanation_label.text.contains("能力卡结算尚未完成"), "切模式被拦截时反馈正确警示")
	board_mp.btn_mode_craft.pressed.emit()
	await board_mp.get_tree().process_frame
	assert_true(board_mp.state_machine.current_state != InputStateMachine.State.CRAFT_MODE, "AWAITING_MUMMY_DRAW 期间严禁切换为 CRAFT_MODE")

	# 4) 黑盒点击自身席位 0 面板 -> 抽第 1 张
	var h0_before := st_mp.get_player(0).hand.size()
	sp0.gui_input.emit(_make_left_click())
	await board_mp.get_tree().process_frame
	assert_equal(st_mp.get_player(0).hand.size(), h0_before + 1, "点击自身席位后手牌实时 +1")
	assert_equal(st_mp.pending_mummy_draws_left, 2, "还剩 2 次抽取")

	# 5) 点击席位 1、席位 2 完成剩余 2 次抽取
	sp1.gui_input.emit(_make_left_click())
	await board_mp.get_tree().process_frame
	assert_equal(st_mp.pending_mummy_draws_left, 1, "还剩 1 次抽取")
	sp2.gui_input.emit(_make_left_click())
	await board_mp.get_tree().process_frame

	assert_equal(st_mp.phase, GameState.Phase.NORMAL, "3 次抽牌后自动恢复 NORMAL")
	assert_false(sp0.is_targetable or sp1.is_targetable or sp2.is_targetable, "抽完后所有席位高亮必须熄灭")
	assert_equal(st_mp.current_seat_id, 1, "回合推进到席位 1")
	await _unmount_and_free(board_mp)

	# ------------------------------------------------------------------
	# 5.2 单人模式木乃伊魔像面板高亮、空库置灰点击过滤与微弹反馈
	# ------------------------------------------------------------------
	var eng_solo_m := GameEngine.new()
	eng_solo_m.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR"), 9513)
	var st_sm := eng_solo_m.get_state()
	for p in st_sm.players:
		_clear_player_deck(st_sm, p.seat_id)
	_inject_number_card(st_sm, 0, CardDefinition.CardColor.GREEN, 3, CardInstance.Zone.PLAYER_DECK)
	_inject_number_card(st_sm, 1, CardDefinition.CardColor.BLUE, 4, CardInstance.Zone.PLAYER_DECK)
	_inject_number_card(st_sm, 1, CardDefinition.CardColor.RED, 6, CardInstance.Zone.PLAYER_DECK)
	# Seat 2 留空，测试空牌库置灰与点击忽略
	var mum_solo := _inject_ability_card(st_sm, 0, &"QA_UI_MUM_SOLO", &"ABILITY_MUMMY", &"C")
	var board_sm := await _mount_board_1080p(eng_solo_m)

	board_sm.hand_card_nodes[mum_solo.instance_id].gui_input.emit(_make_left_click())
	board_sm.vortex_slot.gui_input.emit(_make_left_click())
	await board_sm.get_tree().process_frame
	assert_equal(st_sm.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "单人木乃伊进入 AWAITING_MUMMY_DRAW")

	var gp0: PanelContainer = board_sm.hand_presenter.golem_panel_nodes[0]
	var gp1: PanelContainer = board_sm.hand_presenter.golem_panel_nodes[1]
	var gp2: PanelContainer = board_sm.hand_presenter.golem_panel_nodes[2]
	var b0: Label = gp0.get_node("Margin/VBox/MummyBanner")
	var b1: Label = gp1.get_node("Margin/VBox/MummyBanner")
	var b2: Label = gp2.get_node("Margin/VBox/MummyBanner")
	assert_true(bool(gp0.get_meta("mummy_targetable", false)) and b0.visible, "魔像 0 有余牌必须高亮并展示 MummyBanner")
	assert_true(bool(gp1.get_meta("mummy_targetable", false)) and b1.visible, "魔像 1 有余牌必须高亮并展示 MummyBanner")
	assert_false(bool(gp2.get_meta("mummy_targetable", false)), "魔像 2 空牌库不得设为 mummy_targetable")
	assert_true(b2.visible and b2.text.contains("已空"), "魔像 2 应显示 (牌库已空) 提示")

	# 点击空牌库魔像 2 不得消耗抽取次数
	gp2.gui_input.emit(_make_left_click())
	await board_sm.get_tree().process_frame
	assert_equal(st_sm.pending_mummy_draws_left, 3, "点击空牌库魔像 2 不消耗次数")

	# 点击魔像 0 抽空其最后 1 张，验证实时置灰为已空
	gp0.gui_input.emit(_make_left_click())
	await board_sm.get_tree().process_frame
	assert_false(bool(gp0.get_meta("mummy_targetable", false)), "魔像 0 被抽空后必须实时熄灭高亮")
	assert_true(b0.text.contains("已空"), "魔像 0 抽空后条幅更新为已空")
	assert_equal(st_sm.pending_mummy_draws_left, 2, "剩余 2 次")

	# 点击魔像 1 两次抽完
	gp1.gui_input.emit(_make_left_click())
	await board_sm.get_tree().process_frame
	gp1.gui_input.emit(_make_left_click())
	await board_sm.get_tree().process_frame
	assert_equal(st_sm.phase, GameState.Phase.NORMAL, "单人木乃伊抽完 3 张恢复 NORMAL")
	assert_false(b0.visible or b1.visible or b2.visible, "结束后所有魔像 MummyBanner 隐藏")
	await _unmount_and_free(board_sm)

	# ------------------------------------------------------------------
	# 5.3 多人模式幽灵弹窗 GhostRevealDialog（含空手牌、防误关、结束按钮闭环）
	# ------------------------------------------------------------------
	var eng_gh := GameEngine.new()
	eng_gh.initialize_stage_a(StageRunConfig.create_multiplayer(3, &"STAGE_A_NATURE_STAR"), 9514)
	var st_gh := eng_gh.get_state()
	# 清空 Seat 2 手牌测试空手牌展示边界
	for cid in st_gh.get_player(2).hand.duplicate():
		CardZones.move_card(st_gh, cid, CardInstance.Zone.VORTEX)
	var gh_card := _inject_ability_card(st_gh, 0, &"QA_UI_GHOST_MP", &"ABILITY_GHOST", &"B")
	var board_gh := await _mount_board_1080p(eng_gh)

	board_gh.hand_card_nodes[gh_card.instance_id].gui_input.emit(_make_left_click())
	await board_gh.get_tree().process_frame
	assert_true(board_gh.rule_explanation_label.text.contains("公开展示全员手牌"), "多人选中幽灵卡提示公开讨论")
	board_gh.vortex_slot.gui_input.emit(_make_left_click())
	await board_gh.get_tree().process_frame

	assert_equal(st_gh.phase, GameState.Phase.AWAITING_GHOST_DISCUSSION, "打入漩涡进入 AWAITING_GHOST_DISCUSSION")
	assert_true(board_gh.ghost_reveal_dialog != null and board_gh.ghost_reveal_dialog.visible, "GhostRevealDialog 必须自动弹出")
	assert_equal(board_gh.ghost_reveal_dialog.seats_container.get_child_count(), 3, "弹窗必须按席位展示 3 个玩家手牌区块")
	var seat2_sec := board_gh.ghost_reveal_dialog.seats_container.get_node_or_null("SeatSection_2")
	assert_true(seat2_sec != null, "空手牌席位 2 区块必须存在")
	var empty_lbl := seat2_sec.find_child("EmptyHandLabel", true, false) as Label
	assert_true(empty_lbl != null and empty_lbl.text.contains("无手牌"), "空手牌席位应友好展示“（当前无手牌）”")

	# 逆向防误关打压：ESC / 遮罩点击 / 右键均不可关闭弹窗
	board_gh._unhandled_input(_make_esc_key())
	board_gh.ghost_reveal_dialog._unhandled_input(_make_esc_key())
	board_gh.ghost_reveal_dialog.backdrop.gui_input.emit(_make_left_click())
	board_gh.btn_cancel_action.pressed.emit()
	await board_gh.get_tree().process_frame
	assert_true(board_gh.ghost_reveal_dialog.visible, "ESC 和遮罩点击严禁误关幽灵讨论弹窗")
	assert_equal(st_gh.phase, GameState.Phase.AWAITING_GHOST_DISCUSSION, "阶段仍保持 AWAITING_GHOST_DISCUSSION")

	# 点击底部主按钮结束讨论
	board_gh.ghost_reveal_dialog.finish_btn.pressed.emit()
	await board_gh.get_tree().process_frame
	assert_false(board_gh.ghost_reveal_dialog.visible, "点击结束按钮后弹窗关闭")
	assert_equal(st_gh.phase, GameState.Phase.NORMAL, "讨论结束后恢复 NORMAL")
	assert_equal(st_gh.get_player(0).hand.size(), 3, "打出者手牌补至 3 张")
	assert_equal(st_gh.current_seat_id, 1, "回合轮转至下一席位")
	await _unmount_and_free(board_gh)

	# ------------------------------------------------------------------
	# 5.4 单人模式幽灵、骷髅满心/回心、A 组 4 卡收集槽黑盒流
	# ------------------------------------------------------------------
	var eng_mix := GameEngine.new()
	eng_mix.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR"), 9515)
	var st_mix := eng_mix.get_state()
	var gh_s_card := _inject_ability_card(st_mix, 0, &"QA_UI_GHOST_SOLO", &"ABILITY_GHOST", &"B")
	var sk_card := _inject_ability_card(st_mix, 1, &"QA_UI_SKEL", &"ABILITY_SKELETON", &"B")
	var board_mix := await _mount_board_1080p(eng_mix)

	# (1) 单人幽灵：不弹窗且播报各魔像抽牌
	board_mix.hand_card_nodes[gh_s_card.instance_id].gui_input.emit(_make_left_click())
	board_mix.vortex_slot.gui_input.emit(_make_left_click())
	await board_mix.get_tree().process_frame
	assert_true(board_mix.ghost_reveal_dialog == null or not board_mix.ghost_reveal_dialog.visible, "单人模式幽灵绝不弹多人讨论窗")
	assert_true(board_mix.rule_explanation_label.text.contains("各魔像"), "单人幽灵播报含各魔像抽牌反馈")

	# (2) 骷髅：先满心选中预警，再通过真实传牌消耗 1 心，随后在下一回合打出骷髅回心
	board_mix.hand_card_nodes[sk_card.instance_id].gui_input.emit(_make_left_click())
	await board_mix.get_tree().process_frame
	assert_true(board_mix.rule_explanation_label.text.contains("满心提示"), "满心选中骷髅必须提示【满心提示】预警")
	board_mix.state_machine.cancel_to_idle()
	# 真实通过传牌模式消耗 1 颗心心（Seat 1 传 1 张普通卡给 Seat 2，回合推进到 Seat 2）
	var give_cid: int = st_mix.get_player(1).hand[0]
	assert_true(eng_mix.execute_command(GiveCardCommand.new(1, 2, give_cid)).is_valid, "真实传牌消耗 1 颗心心")
	assert_equal(st_mix.resources.available_hearts, 2, "传牌后可用心心为 2")
	# 在当前行动席位 Seat 2 注入骷髅卡，并等待刷新后点击打入漩涡
	var sk_card_2 := _inject_ability_card(st_mix, 2, &"QA_UI_SKEL_2", &"ABILITY_SKELETON", &"B")
	board_mix.refresh_all()
	await board_mix.get_tree().process_frame
	board_mix.hand_card_nodes[sk_card_2.instance_id].gui_input.emit(_make_left_click())
	await board_mix.get_tree().process_frame
	assert_true(board_mix.rule_explanation_label.text.contains("恢复 1 颗已消耗的心心"), "未满心选中骷髅应提示可恢复 1 颗心心")
	board_mix.vortex_slot.gui_input.emit(_make_left_click())
	await board_mix.get_tree().process_frame
	assert_equal(st_mix.resources.available_hearts, 3, "骷髅点击打入后 UI 同步回心至 3")
	assert_true(board_mix.rule_explanation_label.text.contains("恢复 1 颗心心") or board_mix.rule_explanation_label.text.contains("心心恢复成功"), "UI 播报骷髅回心成功")

	# (3) A 组卡在关卡 A：此时回合已推进至 Seat 0，先将 phx_card / mer_card / fry_card 顺次归位当前行动席位
	var phx_s0 := _inject_ability_card(st_mix, st_mix.current_seat_id, &"QA_UI_PHX_S0", &"ABILITY_PHOENIX", &"A")
	board_mix.refresh_all()
	await board_mix.get_tree().process_frame
	board_mix.hand_card_nodes[phx_s0.instance_id].gui_input.emit(_make_left_click())
	await board_mix.get_tree().process_frame
	assert_true(board_mix.stage_ability_slot.is_legal, "A 组卡在关卡 A 必须高亮金色收集槽")
	assert_false(board_mix.vortex_slot.is_legal, "A 组卡在关卡 A 严禁高亮漩涡槽")
	assert_true(board_mix.rule_explanation_label.text.contains("能力牌收集"), "提示文案指引点击金色能力牌收集槽")
	board_mix.stage_ability_slot.gui_input.emit(_make_left_click())
	await board_mix.get_tree().process_frame
	assert_true(board_mix.stage_ability_slot.collected_names_label.text.contains("凤凰"), "收集槽显示已集结名牌: 凤凰")

	var mer_cur := _inject_ability_card(st_mix, st_mix.current_seat_id, &"QA_UI_MER_CUR", &"ABILITY_MERMAID", &"A")
	board_mix.refresh_all()
	await board_mix.get_tree().process_frame
	board_mix.hand_card_nodes[mer_cur.instance_id].gui_input.emit(_make_left_click())
	board_mix.stage_ability_slot.gui_input.emit(_make_left_click())
	await board_mix.get_tree().process_frame
	assert_true(board_mix.stage_ability_slot.collected_names_label.text.contains("美人鱼"), "收集槽追加显示: 美人鱼")

	var stars_pre_3 := st_mix.resources.star_count
	var fry_cur := _inject_ability_card(st_mix, st_mix.current_seat_id, &"QA_UI_FRY_CUR", &"ABILITY_FAIRY", &"A")
	board_mix.refresh_all()
	await board_mix.get_tree().process_frame
	board_mix.hand_card_nodes[fry_cur.instance_id].gui_input.emit(_make_left_click())
	board_mix.stage_ability_slot.gui_input.emit(_make_left_click())
	await board_mix.get_tree().process_frame
	assert_equal(st_mix.resources.star_count, stars_pre_3 + 1, "第 3 张妖精打入收集槽后立即颁发黄金星 6")
	assert_true(board_mix.stage_ability_slot.collected_names_label.text.contains("妖精"), "收集槽展示全部 3 位永恒者名牌")
	assert_equal(board_mix.stage_ability_slot.progress_bar.value, 100.0, "收集进度条必须达到 100%")

	await _unmount_and_free(board_mix)

# ==============================================================================
# 模块 6：1920x1080 UIGeometryAuditor 几何与遮挡审计
# ==============================================================================
func test_qa_95_6_ui_geometry_audit_1920x1080() -> void:
	print("  >>> [QA-95-6] 1920x1080 UIGeometryAuditor 审计新增弹窗、收集槽与选库高亮面板")

	# 1. 多人幽灵 GhostRevealDialog + 多人木乃伊 PlayerSeatPanel 几何审计
	var eng_mp := GameEngine.new()
	eng_mp.initialize_stage_a(StageRunConfig.create_multiplayer(4, &"STAGE_A_NATURE_STAR"), 9516)
	var st_mp := eng_mp.get_state()
	# 清空席位 3 手牌测混排
	for cid in st_mp.get_player(3).hand.duplicate():
		CardZones.move_card(st_mp, cid, CardInstance.Zone.VORTEX)
	var gh := _inject_ability_card(st_mp, 0, &"QA_GEO_GHOST", &"ABILITY_GHOST", &"B")
	var board_mp := await _mount_board_1080p(eng_mp)

	# 触发幽灵弹窗
	board_mp.hand_card_nodes[gh.instance_id].gui_input.emit(_make_left_click())
	board_mp.vortex_slot.gui_input.emit(_make_left_click())
	await board_mp.get_tree().process_frame
	await board_mp.get_tree().process_frame
	var audit_ghost := UIGeometryAuditor.audit_tree(board_mp.ghost_reveal_dialog, true)
	assert_true(audit_ghost.passed, "GhostRevealDialog 4P 展开态在 1920x1080 下必须通过几何审计 (问题: %s)" % str(audit_ghost.issues))
	board_mp.ghost_reveal_dialog.finish_btn.pressed.emit()
	await board_mp.get_tree().process_frame

	# 触发木乃伊多人席位高亮并审计全盘
	var mum := _inject_ability_card(st_mp, st_mp.current_seat_id, &"QA_GEO_MUM_MP", &"ABILITY_MUMMY", &"C")
	board_mp.refresh_all()
	await board_mp.get_tree().process_frame
	board_mp.hand_card_nodes[mum.instance_id].gui_input.emit(_make_left_click())
	board_mp.vortex_slot.gui_input.emit(_make_left_click())
	await board_mp.get_tree().process_frame
	var audit_mp_board := UIGeometryAuditor.audit_tree(board_mp, true)
	assert_true(audit_mp_board.passed, "多人木乃伊选库高亮态 BoardView 1920x1080 必须通过几何审计 (问题: %s)" % str(audit_mp_board.issues))
	await _unmount_and_free(board_mp)

	# 2. 单人木乃伊魔像面板 + A 组 3 卡收集槽 StageAbilitySlot 几何审计
	var eng_solo := GameEngine.new()
	eng_solo.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR"), 9517)
	var st_solo := eng_solo.get_state()
	var mum_s := _inject_ability_card(st_solo, 0, &"QA_GEO_MUM_SOLO", &"ABILITY_MUMMY", &"C")
	var p1 := _inject_ability_card(st_solo, 1, &"QA_GEO_A1", &"ABILITY_PHOENIX", &"A")
	var p2 := _inject_ability_card(st_solo, 2, &"QA_GEO_A2", &"ABILITY_MERMAID", &"A")
	var p3 := _inject_ability_card(st_solo, 0, &"QA_GEO_A3", &"ABILITY_KING", &"A")
	CardZones.move_card(st_solo, p1.instance_id, CardInstance.Zone.STAGE_ZONE)
	CardZones.move_card(st_solo, p2.instance_id, CardInstance.Zone.STAGE_ZONE)
	CardZones.move_card(st_solo, p3.instance_id, CardInstance.Zone.STAGE_ZONE)

	var board_solo := await _mount_board_1080p(eng_solo)
	board_solo.hand_card_nodes[mum_s.instance_id].gui_input.emit(_make_left_click())
	board_solo.vortex_slot.gui_input.emit(_make_left_click())
	await board_solo.get_tree().process_frame

	var audit_solo_board := UIGeometryAuditor.audit_tree(board_solo, true)
	assert_true(audit_solo_board.passed, "单人木乃伊高亮+A组3卡名牌收集槽在 1920x1080 下必须通过几何审计 (问题: %s)" % str(audit_solo_board.issues))
	await _unmount_and_free(board_solo)
