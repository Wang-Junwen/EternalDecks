# 核心逻辑单测：其余 8 位永恒者能力卡规则契约与挂起态测试 (Task #95)
class_name TestRemainingAbilitiesCore
extends TestCase

const TestCase = preload("res://tests/framework/test_case.gd")
const MummyDrawStepCommand = preload("res://scripts/core/commands/MummyDrawStepCommand.gd")
const EndGhostDiscussionCommand = preload("res://scripts/core/commands/EndGhostDiscussionCommand.gd")

func _init() -> void:
	super._init("其余 8 位永恒者能力卡核心规则与挂起态测试 (Task #95)")

func run_tests() -> void:
	test_mummy_progressive_three_draws_and_self_deck()
	test_mummy_less_than_three_total_decks_boundary()
	test_mummy_zero_total_decks_no_suspend()
	test_mummy_rejects_empty_deck_and_other_commands()
	test_ghost_solo_golems_all_draw_and_empty_boundary()
	test_ghost_multiplayer_reveal_discussion_no_draw()
	test_skeleton_restore_heart_emits_resources_changed_and_full_boundary()
	test_group_a_four_cards_stage_a_guard_and_star_6()
	test_vampire_metadata_and_double_r_deck_spec()
	test_presentation_sync_with_mummy_and_ghost_suspends()
	test_serialize_deserialize_mummy_and_ghost_states()

# 辅助函数：创建指定永恒者的专属能力卡并加入指定席位手牌
func _create_ability_card(
	state: GameState,
	seat_id: int,
	card_id: StringName,
	ability_id: StringName,
	group: StringName
) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = card_id
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = ability_id
	def.eternal_group = group
	def.rarity = CardDefinition.Rarity.SPECIAL
	def.primary_color = CardDefinition.CardColor.NONE
	def.number_value = 0

	var inst := state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

# 1. C-4 木乃伊：渐进式 3 步选库抽牌（允许抽自己与重复抽同一席位），抽满后自动结束回合
func test_mummy_progressive_three_draws_and_self_deck() -> void:
	print("  >>> 子测试: 木乃伊渐进式 3 步选库抽牌（含抽自身牌库与重复席位）")
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 9501)
	var state := engine.get_state()
	var seat0 := 0
	var p0 := state.get_player(0)
	var p1 := state.get_player(1)

	var started_info := {"seat": -1, "total": 0}
	var drawn_events: Array[Dictionary] = []
	engine.get_events().mummy_draw_started.connect(func(s: int, t: int):
		started_info["seat"] = s
		started_info["total"] = t
	)
	engine.get_events().mummy_card_drawn.connect(func(s: int, ts: int, cid: int, rem: int):
		drawn_events.append({"seat": s, "target": ts, "card": cid, "rem": rem})
	)

	var mummy_card := _create_ability_card(state, seat0, &"MUMMY_95_1", &"ABILITY_MUMMY", &"C")
	var hand_before := p0.get_hand_size()
	var top_p0_1: int = p0.draw_pile[0]
	var top_p1_1: int = p1.draw_pile[0]
	var top_p1_2: int = p1.draw_pile[1]

	# 打出木乃伊至漩涡（不传 ability_target_seat_ids -> 进入挂起态）
	var res := engine.execute_command(PlayCardCommand.new(seat0, mummy_card.instance_id, PlayCardCommand.DestinationType.VORTEX))
	assert_true(res.is_valid, "木乃伊能力卡打入漩涡应成功")
	assert_true(state.vortex_cards.has(mummy_card.instance_id), "木乃伊卡已不可逆进入弃牌区")
	assert_equal(state.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "必须进入 AWAITING_MUMMY_DRAW 挂起态")
	assert_equal(state.pending_mummy_seat, seat0, "pending_mummy_seat 应为 0")
	assert_equal(state.pending_mummy_draws_left, 3, "pending_mummy_draws_left 应为 3")
	assert_equal(state.current_seat_id, seat0, "抽牌完成前不得推进回合")
	assert_equal(started_info["total"], 3, "mummy_draw_started 应播报 total_draws = 3")

	# 合法行动集应仅包含 MummyDrawStepCommand，且包含自己 (Seat 0)
	var legals := engine.get_legal_actions()
	assert_equal(legals.size(), 3, "3 位魔像均有余牌时合法行动应为 3 个选库命令")
	var has_self := false
	for act in legals:
		assert_true(act is MummyDrawStepCommand, "挂起态合法行动必须全为 MummyDrawStepCommand")
		if act is MummyDrawStepCommand and act.target_seat_id == seat0:
			has_self = true
	assert_true(has_self, "木乃伊必须允许抽取自身牌库")

	# 第 1 步：抽自己 (Seat 0)
	var r1 := engine.execute_command(MummyDrawStepCommand.new(seat0, 0))
	assert_true(r1.is_valid, "第 1 步抽自己牌库应成功")
	assert_true(p0.has_card_in_hand(top_p0_1), "抽到的第 1 张牌应立即在手牌可见")
	assert_equal(state.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "抽完 1 张后仍应保持挂起态")
	assert_equal(state.pending_mummy_draws_left, 2, "剩余抽牌数应为 2")

	# 第 2 步：抽 Seat 1
	var r2 := engine.execute_command(MummyDrawStepCommand.new(seat0, 1))
	assert_true(r2.is_valid, "第 2 步抽 Seat 1 牌库应成功")
	assert_true(p0.has_card_in_hand(top_p1_1), "抽到的第 2 张牌应立即在手牌可见")
	assert_equal(state.pending_mummy_draws_left, 1, "剩余抽牌数应为 1")

	# 第 3 步：重复抽 Seat 1
	var r3 := engine.execute_command(MummyDrawStepCommand.new(seat0, 1))
	assert_true(r3.is_valid, "第 3 步重复抽 Seat 1 牌库应成功")
	assert_true(p0.has_card_in_hand(top_p1_2), "抽到的第 3 张牌应立即在手牌可见")

	# 抽满 3 张后自动恢复 NORMAL 并轮转至 Seat 1，手牌超上限不弃牌
	assert_equal(state.phase, GameState.Phase.NORMAL, "抽满 3 张后必须恢复 Phase.NORMAL")
	assert_equal(state.pending_mummy_seat, -1, "pending_mummy_seat 应清空为 -1")
	assert_equal(state.current_seat_id, 1, "抽满 3 张后应自动轮转至 Seat 1")
	assert_equal(p0.get_hand_size(), hand_before + 2, "打 1 摸 3 手牌净增 2 张且超上限不弃牌")
	assert_equal(drawn_events.size(), 3, "应发射 3 次 mummy_card_drawn 事件")
	assert_equal(drawn_events[2]["rem"], 0, "末次事件 remaining_draws 应为 0")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量必须恒成立")

# 2. C-4 木乃伊边界：全场总余牌不足 3 张（例如 2 张），抽光即自动结束回合
func test_mummy_less_than_three_total_decks_boundary() -> void:
	print("  >>> 子测试: 木乃伊全场总余牌不足 3 张边界（仅剩 2 张）")
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 9502)
	var state := engine.get_state()

	# 清空 Seat 0 和 Seat 2 牌库，仅在 Seat 1 保留 2 张牌
	for sid in [0, 2]:
		var p := state.get_player(sid)
		while not p.draw_pile.is_empty():
			CardZones.move_card(state, p.draw_pile[0], CardInstance.Zone.VORTEX)
	var p1 := state.get_player(1)
	while p1.draw_pile.size() > 2:
		CardZones.move_card(state, p1.draw_pile[0], CardInstance.Zone.VORTEX)
	assert_equal(p1.draw_pile.size(), 2, "前置：全场总余牌应恰好为 2 张")

	var mummy_card := _create_ability_card(state, 0, &"MUMMY_95_2", &"ABILITY_MUMMY", &"C")
	var res := engine.execute_command(PlayCardCommand.new(0, mummy_card.instance_id, PlayCardCommand.DestinationType.VORTEX))
	assert_true(res.is_valid, "木乃伊打出应成功")
	assert_equal(state.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "总余牌为 2 时应进入挂起态")
	assert_equal(state.pending_mummy_draws_left, 2, "pending_mummy_draws_left 必须钳位为 mini(3, 2) = 2")

	assert_true(engine.execute_command(MummyDrawStepCommand.new(0, 1)).is_valid, "第 1 抽应成功")
	assert_equal(state.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "还剩 1 张应保持挂起态")
	assert_true(engine.execute_command(MummyDrawStepCommand.new(0, 1)).is_valid, "第 2 抽应成功")
	assert_equal(state.phase, GameState.Phase.NORMAL, "抽光全部 2 张后应自动结束挂起态")
	assert_equal(state.current_seat_id, 1, "应自动推进至 Seat 1，无死锁")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完好")

# 3. C-4 木乃伊边界：全场牌库总余牌为 0 时，不进入挂起态直接结束回合
func test_mummy_zero_total_decks_no_suspend() -> void:
	print("  >>> 子测试: 木乃伊全场牌库为 0 边界（不挂起直接结束回合）")
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 9503)
	var state := engine.get_state()

	for p in state.players:
		while not p.draw_pile.is_empty():
			CardZones.move_card(state, p.draw_pile[0], CardInstance.Zone.VORTEX)

	var mummy_card := _create_ability_card(state, 0, &"MUMMY_95_0", &"ABILITY_MUMMY", &"C")
	var res := engine.execute_command(PlayCardCommand.new(0, mummy_card.instance_id, PlayCardCommand.DestinationType.VORTEX))
	assert_true(res.is_valid, "全场牌库为空时木乃伊仍可合法打出")
	assert_equal(state.phase, GameState.Phase.NORMAL, "全场牌库为空时不得进入挂起态")
	assert_equal(state.current_seat_id, 1, "应直接结束回合推进至 Seat 1")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完好")

# 4. C-4 木乃伊防呆：拒绝空牌库点击与挂起期间提交其他命令
func test_mummy_rejects_empty_deck_and_other_commands() -> void:
	print("  >>> 子测试: 木乃伊挂起态拒绝空牌库与常规命令")
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 9504)
	var state := engine.get_state()

	# 清空 Seat 2 牌库
	var p2 := state.get_player(2)
	while not p2.draw_pile.is_empty():
		CardZones.move_card(state, p2.draw_pile[0], CardInstance.Zone.VORTEX)

	var mummy_card := _create_ability_card(state, 0, &"MUMMY_95_ERR", &"ABILITY_MUMMY", &"C")
	assert_true(engine.execute_command(PlayCardCommand.new(0, mummy_card.instance_id, PlayCardCommand.DestinationType.VORTEX)).is_valid, "进入木乃伊挂起态")

	# 尝试抽空牌库 Seat 2 -> ERR_TARGET_DECK_EMPTY
	var res_empty := engine.execute_command(MummyDrawStepCommand.new(0, 2))
	assert_false(res_empty.is_valid, "抽空牌库必须被拒绝")
	assert_equal(res_empty.error_code, &"ERR_TARGET_DECK_EMPTY", "错误码必须为 ERR_TARGET_DECK_EMPTY")

	# 尝试在挂起态提交普通出牌 -> ERR_AWAITING_MUMMY_DRAW
	var p0 := state.get_player(0)
	var res_other := engine.execute_command(PlayCardCommand.new(0, p0.hand[0], PlayCardCommand.DestinationType.RIVER))
	assert_false(res_other.is_valid, "挂起态提交普通出牌必须被拦截")
	assert_equal(res_other.error_code, &"ERR_AWAITING_MUMMY_DRAW", "错误码必须为 ERR_AWAITING_MUMMY_DRAW")
	assert_true(state.verify_state_invariants().is_valid, "拒斥后状态不变量完好")

# 5. B-1 幽灵（单人模式）：所有非空魔像各抽 1 张，空牌库跳过不报错
func test_ghost_solo_golems_all_draw_and_empty_boundary() -> void:
	print("  >>> 子测试: 幽灵单人模式全魔像各抽 1 张（含部分空牌库边界）")
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 9505)
	var state := engine.get_state()

	# 清空魔像 2 的牌库，验证空牌库边界
	var p2 := state.get_player(2)
	while not p2.draw_pile.is_empty():
		CardZones.move_card(state, p2.draw_pile[0], CardInstance.Zone.VORTEX)

	var solo_event := {"seat": -1, "map": {}}
	var reveal_count := [0]
	engine.get_events().ghost_solo_draw_resolved.connect(func(s: int, m: Dictionary):
		solo_event["seat"] = s
		solo_event["map"] = m
	)
	engine.get_events().ghost_hands_revealed.connect(func(_s: int): reveal_count[0] += 1)

	var ghost_card := _create_ability_card(state, 0, &"GHOST_SOLO_95", &"ABILITY_GHOST", &"B")
	var p0_h := state.players[0].get_hand_size()
	var p1_h := state.players[1].get_hand_size()
	var p2_h := state.players[2].get_hand_size()

	var res := engine.execute_command(PlayCardCommand.new(0, ghost_card.instance_id, PlayCardCommand.DestinationType.VORTEX))
	assert_true(res.is_valid, "单人模式幽灵打出应成功")
	assert_equal(state.phase, GameState.Phase.NORMAL, "单人模式幽灵不应进入讨论挂起态")
	assert_equal(reveal_count[0], 0, "单人模式不应发射 ghost_hands_revealed")
	assert_equal(solo_event["seat"], 0, "应发射 ghost_solo_draw_resolved")
	assert_true(int(solo_event["map"].get(0, -1)) > 0, "魔像 0 应抽到牌")
	assert_true(int(solo_event["map"].get(1, -1)) > 0, "魔像 1 应抽到牌")
	assert_equal(int(solo_event["map"].get(2, 0)), -1, "空牌库魔像 2 应记录 -1")
	assert_equal(state.players[0].get_hand_size(), p0_h, "魔像 0 打 1 摸 1 净变化 0")
	assert_equal(state.players[1].get_hand_size(), p1_h + 1, "魔像 1 手牌 +1")
	assert_equal(state.players[2].get_hand_size(), p2_h, "空牌库魔像 2 手牌不变")
	assert_equal(state.current_seat_id, 1, "单人模式幽灵应正常推进至下一席位")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完好")

# 6. B-1 幽灵（多人模式）：绝不抽牌，进入 AWAITING_GHOST_DISCUSSION，提交 EndGhostDiscussionCommand 后补牌轮转
func test_ghost_multiplayer_reveal_discussion_no_draw() -> void:
	print("  >>> 子测试: 幽灵多人模式公开讨论（绝不抽牌 + 挂起态闭环）")
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_multiplayer(3), 9506)
	var state := engine.get_state()

	var revealed_seat := [-1]
	var solo_count := [0]
	engine.get_events().ghost_hands_revealed.connect(func(s: int): revealed_seat[0] = s)
	engine.get_events().ghost_solo_draw_resolved.connect(func(_s: int, _m: Dictionary): solo_count[0] += 1)

	var ghost_card := _create_ability_card(state, 0, &"GHOST_MP_95", &"ABILITY_GHOST", &"B")
	# 初始手牌 3 + 幽灵卡 = 4；丢掉 1 张普通牌使打出幽灵后手牌为 2（便于验证讨论结束后才补牌至 3）
	var extra_c: int = state.players[0].hand[0]
	CardZones.move_card(state, extra_c, CardInstance.Zone.VORTEX)
	assert_equal(state.players[0].get_hand_size(), 3, "前置：Seat 0 持 3 张手牌（含幽灵卡）")

	var p1_deck_before := state.players[1].draw_pile.size()
	var p2_deck_before := state.players[2].draw_pile.size()
	var p0_deck_before := state.players[0].draw_pile.size()

	var res := engine.execute_command(PlayCardCommand.new(0, ghost_card.instance_id, PlayCardCommand.DestinationType.VORTEX))
	assert_true(res.is_valid, "多人模式幽灵打出应成功")
	assert_equal(state.phase, GameState.Phase.AWAITING_GHOST_DISCUSSION, "必须进入 AWAITING_GHOST_DISCUSSION 挂起态")
	assert_equal(state.pending_ghost_seat, 0, "pending_ghost_seat 必须为 0")
	assert_equal(revealed_seat[0], 0, "必须发射 ghost_hands_revealed(0)")
	assert_equal(solo_count[0], 0, "多人模式严禁发射 ghost_solo_draw_resolved")

	# 核心断言：绝不给任何玩家抽牌！
	assert_equal(state.players[0].draw_pile.size(), p0_deck_before, "多人模式幽灵严禁让 Seat 0 提前抽牌")
	assert_equal(state.players[1].draw_pile.size(), p1_deck_before, "多人模式幽灵严禁让 Seat 1 抽牌")
	assert_equal(state.players[2].draw_pile.size(), p2_deck_before, "多人模式幽灵严禁让 Seat 2 抽牌")
	assert_equal(state.players[0].get_hand_size(), 2, "讨论期间打出者展示剩余真实手牌 (2 张)")
	assert_equal(state.current_seat_id, 0, "讨论期间不得提前切换席位")

	# 合法行动应仅有 EndGhostDiscussionCommand(0)
	var legals := engine.get_legal_actions()
	assert_equal(legals.size(), 1, "讨论期间唯一合法行动数为 1")
	assert_true(legals[0] is EndGhostDiscussionCommand, "唯一合法行动必须为 EndGhostDiscussionCommand")

	# 讨论期间提交其他命令被拦截
	var res_bad := engine.execute_command(PlayCardCommand.new(0, state.players[0].hand[0], PlayCardCommand.DestinationType.RIVER))
	assert_false(res_bad.is_valid, "讨论期间提交其他命令必须被拦截")
	assert_equal(res_bad.error_code, &"ERR_AWAITING_GHOST_DISCUSSION", "错误码必须为 ERR_AWAITING_GHOST_DISCUSSION")

	# 提交 EndGhostDiscussionCommand 闭环
	var res_end := engine.execute_command(EndGhostDiscussionCommand.new(0))
	assert_true(res_end.is_valid, "结束幽灵讨论命令应成功")
	assert_equal(state.phase, GameState.Phase.NORMAL, "结束后应恢复 Phase.NORMAL")
	assert_equal(state.pending_ghost_seat, -1, "pending_ghost_seat 应清空为 -1")
	assert_equal(state.players[0].get_hand_size(), 3, "讨论结束后打出者应自动补牌至 3 张")
	assert_equal(state.current_seat_id, 1, "讨论结束后席位应轮转至 Seat 1")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完好")

# 7. B-2 骷髅：回心触发 resources_changed 事件 + 满心空放边界
func test_skeleton_restore_heart_emits_resources_changed_and_full_boundary() -> void:
	print("  >>> 子测试: 骷髅能力卡回心事件推送与满心空放边界")
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 9507)
	var state := engine.get_state()

	var res_events: Array[Dictionary] = []
	engine.get_events().resources_changed.connect(func(avail: int, spent: int, j: int, s: int):
		res_events.append({"avail": avail, "spent": spent, "jewels": j, "stars": s})
	)

	# 情况 A：消耗 1 心后打出骷髅 -> 恢复 1 心并发射 resources_changed
	state.resources.spend_heart(1)
	var skel1 := _create_ability_card(state, 0, &"SKEL_95_1", &"ABILITY_SKELETON", &"B")
	var r1 := engine.execute_command(PlayCardCommand.new(0, skel1.instance_id, PlayCardCommand.DestinationType.VORTEX))
	assert_true(r1.is_valid, "消耗心心后打出骷髅应成功")
	assert_equal(state.resources.spent_hearts, 0, "已消耗心心应恢复为 0")
	assert_equal(res_events.size(), 1, "回心后必须发射 1 次 resources_changed 事件")
	assert_equal(res_events[0]["avail"], state.resources.max_hearts, "事件中可用心心应已满")

	# 情况 B：满心空放骷髅 -> 合法执行，心心不溢出，不额外发射 resources_changed
	var cur_seat := state.current_seat_id
	var skel2 := _create_ability_card(state, cur_seat, &"SKEL_95_2", &"ABILITY_SKELETON", &"B")
	var r2 := engine.execute_command(PlayCardCommand.new(cur_seat, skel2.instance_id, PlayCardCommand.DestinationType.VORTEX))
	assert_true(r2.is_valid, "满心时骷髅仍允许合法空放至弃牌区")
	assert_equal(state.resources.available_hearts, state.resources.max_hearts, "满心空放心心不得溢出")
	assert_equal(res_events.size(), 1, "满心空放未产生实际恢复，不重复发射 resources_changed")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完好")

# 8. A 组 4 卡（凤凰/美人鱼/国王/妖精）：关卡 A 禁进漩涡、非关卡 A 禁进关卡区、集齐 3 张获星 6
func test_group_a_four_cards_stage_a_guard_and_star_6() -> void:
	print("  >>> 子测试: A 组 4 卡（含妖精）关卡 A 防呆守卫与集齐 3 张获星 6")
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 9508)
	var state := engine.get_state()

	# 1) 关卡 A 期间尝试把 4 张 A 组卡打入 VORTEX 全部必须被拒斥
	var group_a_abilities := [
		&"ABILITY_PHOENIX",
		&"ABILITY_MERMAID",
		&"ABILITY_KING",
		&"ABILITY_FAIRY"
	]
	var created_cards: Array[CardInstance] = []
	for ab_id in group_a_abilities:
		var c := _create_ability_card(state, 0, StringName("TEST_%s" % String(ab_id)), ab_id, &"A")
		created_cards.append(c)
		var res_vortex := engine.execute_command(PlayCardCommand.new(0, c.instance_id, PlayCardCommand.DestinationType.VORTEX))
		assert_false(res_vortex.is_valid, "关卡 A 期间 %s 严禁打入 VORTEX" % String(ab_id))
		assert_equal(res_vortex.error_code, &"ERR_STAGE_A_MUST_USE_STAGE_ZONE", "错误码必须为 ERR_STAGE_A_MUST_USE_STAGE_ZONE")

	# 2) 验证非 A 组卡打入 STAGE_ZONE 报错文案包含“妖精”
	var ghost_c := _create_ability_card(state, 0, &"NON_A_GHOST", &"ABILITY_GHOST", &"B")
	var res_non_a := RuleEngine.validate_play_stage_zone(state, 0, ghost_c.instance_id)
	assert_false(res_non_a.is_valid, "非 A 组卡打入关卡区必须被拒")
	assert_true(res_non_a.hint_message.contains("妖精"), "报错提示文案必须包含妖精")

	# 3) 验证非关卡 A 提交 STAGE_ZONE 返回 ERR_STAGE_ZONE_ONLY_STAGE_A
	state.stage_id = &"STAGE_B_GHOST_TOWN"
	var res_wrong_stage := RuleEngine.validate_play_stage_zone(state, 0, created_cards[0].instance_id)
	assert_false(res_wrong_stage.is_valid, "非关卡 A 不允许打入 STAGE_ZONE")
	assert_equal(res_wrong_stage.error_code, &"ERR_STAGE_ZONE_ONLY_STAGE_A", "错误码必须为 ERR_STAGE_ZONE_ONLY_STAGE_A")
	state.stage_id = &"STAGE_A_NATURE_STAR"

	# 4) 在关卡 A 依次打出凤凰、美人鱼、妖精至关卡区 -> 第 3 张触发星 6
	var stars_before := state.resources.star_count
	# 把第 2 张和第 3 张分别转移给 Seat 1 和 Seat 2 以顺着回合打出
	CardZones.move_card(state, created_cards[1].instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 1})
	CardZones.move_card(state, created_cards[3].instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 2})

	assert_true(engine.execute_command(PlayCardCommand.new(0, created_cards[0].instance_id, PlayCardCommand.DestinationType.STAGE_ZONE)).is_valid, "第 1 张凤凰入关卡区应成功")
	assert_equal(state.stage_a_abilities_played.size(), 1, "关卡区应计 1 张")
	assert_true(engine.execute_command(PlayCardCommand.new(1, created_cards[1].instance_id, PlayCardCommand.DestinationType.STAGE_ZONE)).is_valid, "第 2 张美人鱼入关卡区应成功")
	assert_equal(state.stage_a_abilities_played.size(), 2, "关卡区应计 2 张")
	assert_true(engine.execute_command(PlayCardCommand.new(2, created_cards[3].instance_id, PlayCardCommand.DestinationType.STAGE_ZONE)).is_valid, "第 3 张妖精入关卡区应成功")
	assert_equal(state.stage_a_abilities_played.size(), 3, "关卡区应计 3 张")
	assert_equal(state.resources.star_count, stars_before + 1, "集齐 3 张 A 组能力卡必须立即颁发黄金星 6")

	# 5) 消极打入河流：国王能力卡打入河流不计入关卡区
	var king_c := created_cards[2]
	assert_true(engine.execute_command(PlayCardCommand.new(0, king_c.instance_id, PlayCardCommand.DestinationType.RIVER)).is_valid, "A 组能力卡允许消极打入河流")
	assert_equal(state.stage_a_abilities_played.size(), 3, "打入河流不得计入关卡区")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完好")

# 9. B-4 吸血鬼与 B-1 幽灵元数据修正核验
func test_vampire_metadata_and_double_r_deck_spec() -> void:
	print("  >>> 子测试: 吸血鬼元数据修正与双 R 牌库核验 + 幽灵文案修正")
	var vamp := EternalDatabase.get_eternal(&"ET_VAMPIRE")
	assert_equal(vamp.get("revival_reward", ""), "💎 双R牌库", "吸血鬼 revival_reward 必须为 💎 双R牌库")
	assert_equal(vamp.get("ability_id", &"X"), &"", "吸血鬼必须无专属能力卡")

	var vamp_deck := EternalDatabase.get_deck_spec(&"ET_VAMPIRE")
	assert_equal(vamp_deck.size(), 8, "吸血鬼专属牌库应为 8 张")
	var rare_cnt := 0
	var ab_cnt := 0
	for c in vamp_deck:
		if c.get("is_rare", false):
			rare_cnt += 1
		if c.get("is_ability", false):
			ab_cnt += 1
	assert_equal(rare_cnt, 2, "吸血鬼牌库必须恰好含 2 张万能 R 牌")
	assert_equal(ab_cnt, 0, "吸血鬼牌库严禁包含能力卡")

	var ghost := EternalDatabase.get_eternal(&"ET_GHOST")
	var g_desc: String = ghost.get("ability_desc", "")
	assert_false(g_desc.contains("次要"), "幽灵描述不得再误写为“次要魔像”")
	assert_true(g_desc.contains("每个魔像"), "幽灵描述应明确为“每个魔像”")

# 10. 与 #94 表现层同步屏障联动：木乃伊与幽灵挂起态衔接无死锁
func test_presentation_sync_with_mummy_and_ghost_suspends() -> void:
	print("  >>> 子测试: #94 同步屏障与 #95 木乃伊/幽灵挂起态联合衔接无死锁")
	# --- 1) 多人模式幽灵 + 表现层同步屏障 ---
	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	engine.initialize_stage_a(StageRunConfig.create_multiplayer(2), 9510)
	var state := engine.get_state()

	var captured := {"id": -1, "ctx": {}}
	engine.get_events().presentation_sync_requested.connect(func(sid: int, ctx: Dictionary):
		captured["id"] = sid
		captured["ctx"] = ctx
	)

	var ghost_c := _create_ability_card(state, 0, &"GHOST_SYNC_95", &"ABILITY_GHOST", &"B")
	assert_true(engine.execute_command(PlayCardCommand.new(0, ghost_c.instance_id, PlayCardCommand.DestinationType.VORTEX)).is_valid, "开启同步屏障时打出幽灵应成功")
	assert_equal(state.phase, GameState.Phase.AWAITING_PRESENTATION, "先进入 AWAITING_PRESENTATION")
	assert_equal(captured["ctx"].get("next_phase", -1), int(GameState.Phase.AWAITING_GHOST_DISCUSSION), "next_phase 应为 AWAITING_GHOST_DISCUSSION")
	assert_true(engine.complete_presentation_sync(captured["id"]), "放行动画屏障应成功")
	assert_equal(state.phase, GameState.Phase.AWAITING_GHOST_DISCUSSION, "放行后必须准确恢复至 AWAITING_GHOST_DISCUSSION")

	assert_true(engine.execute_command(EndGhostDiscussionCommand.new(0)).is_valid, "提交结束讨论命令应成功")
	assert_equal(state.phase, GameState.Phase.AWAITING_PRESENTATION, "结束讨论后先走同步屏障")
	assert_true(engine.complete_presentation_sync(captured["id"]), "放行结束讨论屏障应成功")
	assert_equal(state.phase, GameState.Phase.NORMAL, "最终恢复 NORMAL")
	assert_equal(state.current_seat_id, 1, "轮转至 Seat 1")

	# --- 2) 木乃伊 + 表现层同步屏障 ---
	var mummy_c := _create_ability_card(state, 1, &"MUMMY_SYNC_95", &"ABILITY_MUMMY", &"C")
	assert_true(engine.execute_command(PlayCardCommand.new(1, mummy_c.instance_id, PlayCardCommand.DestinationType.VORTEX)).is_valid, "Seat 1 打出木乃伊应成功")
	assert_true(engine.complete_presentation_sync(captured["id"]), "放行木乃伊打出屏障")
	assert_equal(state.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "放行后应准确恢复至 AWAITING_MUMMY_DRAW")

	for _step in range(3):
		assert_true(engine.execute_command(MummyDrawStepCommand.new(1, 0)).is_valid, "木乃伊单步抽牌应成功")
		assert_true(engine.complete_presentation_sync(captured["id"]), "放行单步抽牌屏障")
	assert_equal(state.phase, GameState.Phase.NORMAL, "3 步抽完放行后恢复 NORMAL")
	assert_equal(state.current_seat_id, 0, "轮转回 Seat 0")
	assert_true(state.verify_state_invariants().is_valid, "联合流程结束后状态不变量完好")

# 11. 序列化/反序列化与 ActionTransaction 兼容性（含 AWAITING_PRESENTATION 读档安全回退）
func test_serialize_deserialize_mummy_and_ghost_states() -> void:
	print("  >>> 子测试: 木乃伊/幽灵挂起态序列化、反序列化与读档安全回退")
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_multiplayer(2), 9511)
	var state := engine.get_state()

	# 木乃伊挂起态序列化还原
	state.phase = GameState.Phase.AWAITING_MUMMY_DRAW
	state.pending_mummy_seat = 1
	state.pending_mummy_draws_left = 2
	state.pending_mummy_drawn_cards = [101]
	var snap_m := state.serialize()
	var rest_m := GameState.new()
	rest_m.deserialize(snap_m)
	assert_equal(rest_m.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "应还原 AWAITING_MUMMY_DRAW")
	assert_equal(rest_m.pending_mummy_seat, 1, "应还原 pending_mummy_seat")
	assert_equal(rest_m.pending_mummy_draws_left, 2, "应还原 pending_mummy_draws_left")
	assert_equal(rest_m.pending_mummy_drawn_cards.size(), 1, "应还原 pending_mummy_drawn_cards")

	# 木乃伊期间处于 AWAITING_PRESENTATION 读档回退
	state.phase = GameState.Phase.AWAITING_PRESENTATION
	var snap_mp := state.serialize()
	var rest_mp := GameState.new()
	rest_mp.deserialize(snap_mp)
	assert_equal(rest_mp.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "木乃伊期间读档应从 AWAITING_PRESENTATION 安全回退为 AWAITING_MUMMY_DRAW")

	# 幽灵期间处于 AWAITING_PRESENTATION 读档回退
	state.pending_mummy_seat = -1
	state.pending_mummy_draws_left = 0
	state.pending_ghost_seat = 0
	state.phase = GameState.Phase.AWAITING_PRESENTATION
	var snap_gp := state.serialize()
	var rest_gp := GameState.new()
	rest_gp.deserialize(snap_gp)
	assert_equal(rest_gp.phase, GameState.Phase.AWAITING_GHOST_DISCUSSION, "幽灵期间读档应从 AWAITING_PRESENTATION 安全回退为 AWAITING_GHOST_DISCUSSION")
