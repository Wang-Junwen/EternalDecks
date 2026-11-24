# 核心逻辑单测：营地奖励卡规则与全生命周期专项测试 (Task #81)
class_name TestCampRewardCardFlow
extends TestCase

const TestCase = preload("res://tests/framework/test_case.gd")
const PlayCampRewardCommand = preload("res://scripts/core/commands/PlayCampRewardCommand.gd")
const ChooseRevivalEternalCommand = preload("res://scripts/core/commands/ChooseRevivalEternalCommand.gd")
const CardFactory = preload("res://scripts/core/models/CardFactory.gd")

func _init() -> void:
	super._init("营地奖励卡规则与全生命周期测试 (Task #81)")

func run_tests() -> void:
	test_mountain_fourth_lap_triggers_camp_reward_and_suspends()
	test_camp_reward_placement_validation()
	test_camp_reward_normal_placement_and_slot_occupancy()
	test_camp_reward_temporary_rule_mutation()
	test_camp_reward_immediate_revival_on_end_slot()
	test_camp_reward_discard_and_terrain_restoration_on_clear()
	test_minotaur_swap_camp_reward_immunity()
	test_legal_actions_enumeration_under_suspended_camp_reward()

# 辅助函数：快速创建手牌
func _create_hand_card(
	state: GameState,
	seat_id: int,
	num: int,
	col: CardDefinition.CardColor
) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("TEST_CARD_%d_%d_%d_%d" % [seat_id, num, int(col), state.next_instance_id])
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	def.card_type = CardDefinition.CardType.NUMBER

	var inst := state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

# 辅助函数：快速向场域插槽放置卡牌
func _place_card_on_field(
	state: GameState,
	row: int,
	slot: int,
	num: int,
	col: CardDefinition.CardColor
) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("FIELD_CARD_%d_%d_%d_%d" % [row, slot, num, int(col)])
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	def.card_type = CardDefinition.CardType.NUMBER

	var inst := state.create_card_instance(def, -1)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.FIELD, {"row": row, "slot": slot})
	return inst

# -----------------------------------------------------------------------------
# 1. 触发与挂起验证 (AC-01, AC-02)
# 山脉完成第4回封印瞬间，生成营地卡实体，不进手牌，挂起进入 AWAITING_CAMP_REWARD_TARGET，不推进下一玩家
# -----------------------------------------------------------------------------
func test_mountain_fourth_lap_triggers_camp_reward_and_suspends() -> void:
	print("  >>> 子测试: 山脉第4回封印触发营地奖励卡与状态机挂起")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1001)
	var state := engine.get_state()
	var events := engine.get_events()

	var evt_box := {
		"triggered": false,
		"seat": -1,
		"camp_id": -1
	}
	events.camp_reward_triggered.connect(func(s: int, cid: int):
		evt_box["triggered"] = true
		evt_box["seat"] = s
		evt_box["camp_id"] = cid
	)

	var initial_hand_count: int = state.players[0].hand.size()

	# 模拟山脉行已完成 3 轮，本次完成第 4 轮并封门
	state.field.row_laps[FieldState.ROW_MOUNTAIN] = 3
	state.field.complete_and_seal_row(FieldState.ROW_MOUNTAIN)
	ActionResolver._handle_row_completed(state, FieldState.ROW_MOUNTAIN, 0, events)

	# 断言 1: 山脉第 4 回封门触发 camp_reward_triggered 信号
	assert_true(evt_box["triggered"], "必须触发 camp_reward_triggered 信号")
	assert_equal(evt_box["seat"], 0, "触发席位必须为席位 0")
	assert_true(evt_box["camp_id"] > 0, "营地卡实例 ID 必须有效")

	# 断言 2: 状态机挂起，不轮转玩家
	assert_equal(state.phase, GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "状态机必须挂起进入 AWAITING_CAMP_REWARD_TARGET")
	assert_equal(state.pending_camp_reward_card_id, evt_box["camp_id"], "pending_camp_reward_card_id 必须与生成的卡牌一致")
	assert_equal(state.pending_camp_reward_seat, 0, "pending_camp_reward_seat 必须为 0")

	# 断言 3: 营地卡绝不进入手牌持久持有
	assert_equal(state.players[0].hand.size(), initial_hand_count, "玩家手牌数量绝对不可增加")
	assert_false(state.players[0].hand.has(evt_box["camp_id"]), "营地卡绝不可存在于手牌列表中")

	# 断言 4: 卡牌实例属性验证
	var camp_inst := state.get_card(evt_box["camp_id"])
	assert_not_null(camp_inst, "营地卡实例必须存在于注册表")
	assert_true(camp_inst.is_camp_reward(), "camp_inst.is_camp_reward() 必须为 true")
	assert_equal(camp_inst.get_effective_number(), 0, "营地卡数值必须为 0")
	assert_equal(camp_inst.get_left_color(), CardDefinition.CardColor.NONE, "营地卡无色相")

# -----------------------------------------------------------------------------
# 2. 目标行合法性校验 (AC-03, EDGE-02, EDGE-03)
# -----------------------------------------------------------------------------
func test_camp_reward_placement_validation() -> void:
	print("  >>> 子测试: 营地奖励卡目标行合法性校验与极限兜底")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1002)
	var state := engine.get_state()

	# 无待放置营地卡时提交命令被拦截
	var res_no_pending := PlacementValidator.validate_camp_reward_placement(state, 0, FieldState.ROW_CAVE)
	assert_false(res_no_pending.is_valid, "无待放置营地卡必须拦截")
	assert_equal(res_no_pending.error_code, &"ERR_NO_PENDING_CAMP", "错误码应为 ERR_NO_PENDING_CAMP")

	# 设立待放置营地卡
	var camp_def := CardFactory.get_camp_reward_definition()
	var camp_inst := state.create_card_instance(camp_def)
	state.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
	state.pending_camp_reward_card_id = camp_inst.instance_id
	state.pending_camp_reward_seat = 0

	# 错误席位操作拦截
	var res_wrong_seat := PlacementValidator.validate_camp_reward_placement(state, 1, FieldState.ROW_CAVE)
	assert_false(res_wrong_seat.is_valid, "非获得者操作必须拦截")
	assert_equal(res_wrong_seat.error_code, &"ERR_NOT_ACTIVE_SEAT", "错误码应为 ERR_NOT_ACTIVE_SEAT")

	# 试图打入山脉行自身拦截
	var res_mountain := PlacementValidator.validate_camp_reward_placement(state, 0, FieldState.ROW_MOUNTAIN)
	assert_false(res_mountain.is_valid, "打入山脉行必须拦截")
	assert_equal(res_mountain.error_code, &"ERR_CANNOT_PLACE_MOUNTAIN", "错误码应为 ERR_CANNOT_PLACE_MOUNTAIN")

	# 目标行已封印拦截
	state.field.seal_row(FieldState.ROW_CAMP)
	var res_sealed := PlacementValidator.validate_camp_reward_placement(state, 0, FieldState.ROW_CAMP)
	assert_false(res_sealed.is_valid, "打入已封印行必须拦截")
	assert_equal(res_sealed.error_code, &"ERR_ROW_SEALED", "错误码应为 ERR_ROW_SEALED")

	# 目标行已满拦截 (EDGE-02)
	for s in range(state.field.get_row_capacity(FieldState.ROW_CAVE)):
		state.field.set_card_at(FieldState.ROW_CAVE, s, 999)
	var res_full := PlacementValidator.validate_camp_reward_placement(state, 0, FieldState.ROW_CAVE)
	assert_false(res_full.is_valid, "打入已满行必须拦截")
	assert_equal(res_full.error_code, &"ERR_ROW_FULL", "错误码应为 ERR_ROW_FULL")

	# EDGE-03 极限兜底：若洞穴和营地均已封印或全满，触发封门时营地卡直接入弃牌漩涡销毁
	state.field.seal_row(FieldState.ROW_CAVE)
	state.field.seal_row(FieldState.ROW_CAMP)
	state.phase = GameState.Phase.NORMAL
	state.pending_camp_reward_card_id = -1
	state.field.row_laps[FieldState.ROW_MOUNTAIN] = 3
	state.field.complete_and_seal_row(FieldState.ROW_MOUNTAIN)
	ActionResolver._handle_row_completed(state, FieldState.ROW_MOUNTAIN, 0, null)
	assert_equal(state.phase, GameState.Phase.NORMAL, "无可落位行时状态机不挂起")
	assert_equal(state.pending_camp_reward_card_id, -1, "pending_camp_reward_card_id 维持 -1")
	assert_true(state.vortex_cards.size() > 0, "营地卡直接移入弃牌漩涡销毁")

# -----------------------------------------------------------------------------
# 3. 物理占位与二选一放置 (AC-03)
# -----------------------------------------------------------------------------
func test_camp_reward_normal_placement_and_slot_occupancy() -> void:
	print("  >>> 子测试: 营地奖励卡二选一放置与物理占位")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1003)
	var state := engine.get_state()
	var events := engine.get_events()

	var placed_box := {
		"signaled": false,
		"slot": -1
	}
	events.camp_reward_placed.connect(func(seat: int, row: int, slot: int, cid: int):
		placed_box["signaled"] = true
		placed_box["slot"] = slot
	)

	# 洞穴行 Slot 0 已有卡牌 [9]
	_place_card_on_field(state, FieldState.ROW_CAVE, 0, 9, CardDefinition.CardColor.RED)

	# 模拟挂起态
	var camp_def := CardFactory.get_camp_reward_definition()
	var camp_inst := state.create_card_instance(camp_def)
	state.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
	state.pending_camp_reward_card_id = camp_inst.instance_id
	state.pending_camp_reward_seat = 0

	# 提交命令打入洞穴行 (Row 1)
	var cmd := PlayCampRewardCommand.new(0, FieldState.ROW_CAVE)
	var res := ActionResolver.execute_command_transactional(state, cmd, events)
	assert_true(res.is_valid, "放置营地卡命令必须执行成功: %s" % res.error_message)

	# 断言 1: 物理占位
	assert_equal(state.field.get_card_at(FieldState.ROW_CAVE, 1), camp_inst.instance_id, "营地卡必须落在洞穴行 Slot 1")
	assert_equal(state.field.get_row_camp_slot(FieldState.ROW_CAVE), 1, "row_camp_slots[ROW_CAVE] 必须记录为 1")
	assert_true(state.field.is_slot_under_camp_rule(FieldState.ROW_CAVE, 1), "Slot 1 处于营地法则下")
	assert_true(state.field.is_slot_under_camp_rule(FieldState.ROW_CAVE, 2), "后续 Slot 2 处于营地法则下")
	assert_false(state.field.is_slot_under_camp_rule(FieldState.ROW_CAVE, 0), "前面的 Slot 0 不受影响")

	# 断言 2: 挂起解除与信号
	assert_equal(state.phase, GameState.Phase.NORMAL, "放置后未满行，状态机恢复 NORMAL")
	assert_equal(state.pending_camp_reward_card_id, -1, "待放置卡牌 ID 重置为 -1")
	assert_true(placed_box["signaled"], "必须发射 camp_reward_placed 信号")
	assert_equal(placed_box["slot"], 1, "落位槽位必须为 1")

# -----------------------------------------------------------------------------
# 4. 规则临时突变生效验证 (AC-04)
# -----------------------------------------------------------------------------
func test_camp_reward_temporary_rule_mutation() -> void:
	print("  >>> 子测试: 规则临时突变（洞穴打破降序限制，启用营地规则）")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1004)
	var state := engine.get_state()

	# 洞穴行 Slot 0: [9 红色]
	_place_card_on_field(state, FieldState.ROW_CAVE, 0, 9, CardDefinition.CardColor.RED)

	# 洞穴行 Slot 1: [⛺ 营地奖励卡]
	var camp_def := CardFactory.get_camp_reward_definition()
	var camp_inst := state.create_card_instance(camp_def)
	CardZones.move_card(state, camp_inst.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_CAVE, "slot": 1})
	state.field.set_row_camp_slot(FieldState.ROW_CAVE, 1)

	# 玩家准备打入 Slot 2: [8 蓝色] (正常若无营地卡，9->8是降序合法的，但测试重点是打破降序打入 [9] 或更大牌)
	# 测试 A: 打入 [9 蓝色] —— 原洞穴严格要求单调递减 (9->9 非递减原本会被 ERR_CAVE_NOT_DESC 拦截)！
	var card_9_blue := _create_hand_card(state, 0, 9, CardDefinition.CardColor.BLUE)
	var val_res := PlacementValidator.validate_placement(state, 0, card_9_blue.instance_id, FieldState.ROW_CAVE, 2)
	assert_true(val_res.is_valid, "营地卡右侧打入数值 9 必须成功放行 (打破严格降序！): %s" % val_res.error_message)

	# 执行放置 Slot 2
	var play_cmd := PlayCardCommand.new(0, card_9_blue.instance_id, PlayCardCommand.DestinationType.FIELD, FieldState.ROW_CAVE, 2)
	var res_play := ActionResolver.execute_command_transactional(state, play_cmd, null)
	assert_true(res_play.is_valid, "Slot 2 放置 [9 蓝色] 必须成功")

	# 测试 B: 在 Slot 3 放置卡牌，必须满足营地法则【相邻异色且异数】
	# 此时左邻卡牌是 [9 蓝色]：
	# B1: 打入同数 [9 绿色] -> 违背相邻异数，必须被 ERR_SAME_NUMBER_ADJACENT 拦截
	var card_9_green := _create_hand_card(state, 0, 9, CardDefinition.CardColor.GREEN)
	var val_same_num := PlacementValidator.validate_placement(state, 0, card_9_green.instance_id, FieldState.ROW_CAVE, 3)
	assert_false(val_same_num.is_valid, "相邻同数字必须被拦截")
	assert_equal(val_same_num.error_code, &"ERR_SAME_NUMBER_ADJACENT", "错误码应为 ERR_SAME_NUMBER_ADJACENT")

	# B2: 打入同色 [5 蓝色] -> 违背相邻异色，必须被 ERR_SAME_COLOR_ADJACENT 拦截
	var card_5_blue := _create_hand_card(state, 0, 5, CardDefinition.CardColor.BLUE)
	var val_same_color := PlacementValidator.validate_placement(state, 0, card_5_blue.instance_id, FieldState.ROW_CAVE, 3)
	assert_false(val_same_color.is_valid, "相邻同花色必须被拦截")
	assert_equal(val_same_color.error_code, &"ERR_SAME_COLOR_ADJACENT", "错误码应为 ERR_SAME_COLOR_ADJACENT")

	# B3: 打入异色异数 [5 绿色] -> 完全合法，成功通过！
	var card_5_green := _create_hand_card(state, 0, 5, CardDefinition.CardColor.GREEN)
	var val_valid := PlacementValidator.validate_placement(state, 0, card_5_green.instance_id, FieldState.ROW_CAVE, 3)
	assert_true(val_valid.is_valid, "异色异数卡牌必须成功通过营地法则校验")

# -----------------------------------------------------------------------------
# 5. 末格连锁清行与永恒者复苏 (AC-05, EDGE-01)
# -----------------------------------------------------------------------------
func test_camp_reward_immediate_revival_on_end_slot() -> void:
	print("  >>> 子测试: 营地卡恰好打入末位槽立即连环触发复苏与清行")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1005)
	var state := engine.get_state()
	var events := engine.get_events()

	var revival_box := {
		"requested": false,
		"row": -1
	}
	events.eternal_revival_choice_requested.connect(func(r: int, cands: Array[StringName]):
		revival_box["requested"] = true
		revival_box["row"] = r
	)

	# 洞穴行容量为 4 格，先填满前 3 格 (Slot 0, 1, 2)
	_place_card_on_field(state, FieldState.ROW_CAVE, 0, 9, CardDefinition.CardColor.RED)
	_place_card_on_field(state, FieldState.ROW_CAVE, 1, 7, CardDefinition.CardColor.BLUE)
	_place_card_on_field(state, FieldState.ROW_CAVE, 2, 5, CardDefinition.CardColor.GREEN)

	# 待放置营地卡
	var camp_def := CardFactory.get_camp_reward_definition()
	var camp_inst := state.create_card_instance(camp_def)
	state.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
	state.pending_camp_reward_card_id = camp_inst.instance_id
	state.pending_camp_reward_seat = 0

	# 营地卡打入洞穴行 (将占用末位 Slot 3)
	var cmd := PlayCampRewardCommand.new(0, FieldState.ROW_CAVE)
	var res := ActionResolver.execute_command_transactional(state, cmd, events)
	assert_true(res.is_valid, "放置营地卡必须成功")

	# 断言 1: 立即连环触发复苏选择
	assert_true(revival_box["requested"], "末格落位必须立即触发 eternal_revival_choice_requested")
	assert_equal(revival_box["row"], FieldState.ROW_CAVE, "请求复苏行号必须为洞穴行")
	assert_equal(state.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "状态机必须切换至 AWAITING_REVIVAL_CHOICE")
	assert_equal(state.pending_revival_row, FieldState.ROW_CAVE, "pending_revival_row 必须为 1")

	# 提交复苏神明命令，完成清行
	var et_to_revive: StringName = state.pending_revival_candidates[0]
	var choose_cmd := ChooseRevivalEternalCommand.new(FieldState.ROW_CAVE, et_to_revive, 0)
	var res_revive := ActionResolver.execute_command_transactional(state, choose_cmd, events)
	assert_true(res_revive.is_valid, "选择复苏神明必须执行成功")

	# 断言 2: 营地卡随全行移入弃牌漩涡 (Vortex)，营地规则彻底注销
	assert_equal(camp_inst.current_zone, CardInstance.Zone.VORTEX, "营地卡必须移入弃牌漩涡 (Vortex)")
	assert_true(state.vortex_cards.has(camp_inst.instance_id), "弃牌漩涡必须包含营地卡 ID")
	assert_equal(state.field.get_row_camp_slot(FieldState.ROW_CAVE), -1, "row_camp_slots 必须彻底重置为 -1")
	assert_false(state.field.is_slot_under_camp_rule(FieldState.ROW_CAVE, 0), "该行已不在营地法则影响下")

# -----------------------------------------------------------------------------
# 6. 清行销毁与地形恢复验证 (AC-06)
# -----------------------------------------------------------------------------
func test_camp_reward_discard_and_terrain_restoration_on_clear() -> void:
	print("  >>> 子测试: 清行后营地卡销毁退场与原地形（洞穴严格降序）彻底恢复")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1006)
	var state := engine.get_state()

	# 洞穴行放置营地卡在 Slot 0
	var camp_def := CardFactory.get_camp_reward_definition()
	var camp_inst := state.create_card_instance(camp_def)
	CardZones.move_card(state, camp_inst.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_CAVE, "slot": 0})
	state.field.set_row_camp_slot(FieldState.ROW_CAVE, 0)

	# 填满后续槽位
	_place_card_on_field(state, FieldState.ROW_CAVE, 1, 9, CardDefinition.CardColor.RED)
	_place_card_on_field(state, FieldState.ROW_CAVE, 2, 8, CardDefinition.CardColor.BLUE)
	_place_card_on_field(state, FieldState.ROW_CAVE, 3, 7, CardDefinition.CardColor.GREEN)

	# 触发官方清行流程
	var cleared_cards := state.field.complete_and_clear_row(FieldState.ROW_CAVE)
	CardZones.move_cards(state, cleared_cards, CardInstance.Zone.VORTEX)

	# 断言 1: 营地卡退场进弃牌区，营地槽标记重置
	assert_equal(camp_inst.current_zone, CardInstance.Zone.VORTEX, "营地卡已进入弃牌区")
	assert_equal(state.field.get_row_camp_slot(FieldState.ROW_CAVE), -1, "营地槽必须恢复为 -1")
	assert_equal(state.field.get_row_terrain(FieldState.ROW_CAVE), FieldState.TERRAIN_CAVE, "地形必须依然为洞穴")

	# 断言 2: 下一圈该行必须 100% 恢复洞穴单调递减法则！
	# Slot 0 放 [3 红色]
	var c0 := _create_hand_card(state, 0, 3, CardDefinition.CardColor.RED)
	var p0 := PlayCardCommand.new(0, c0.instance_id, PlayCardCommand.DestinationType.FIELD, FieldState.ROW_CAVE, 0)
	var res0 := ActionResolver.execute_command_transactional(state, p0, null)
	assert_true(res0.is_valid, "首槽放置 [3] 必须成功")

	# Slot 1 试图放置 [5 蓝色] (递增违规)
	var c1 := _create_hand_card(state, 0, 5, CardDefinition.CardColor.BLUE)
	var val1 := PlacementValidator.validate_placement(state, 0, c1.instance_id, FieldState.ROW_CAVE, 1)
	assert_false(val1.is_valid, "洞穴行恢复后，打出升序牌必须被坚决拦截！")
	assert_equal(val1.error_code, &"ERR_CAVE_NOT_DESC", "错误码必须为 ERR_CAVE_NOT_DESC")

# -----------------------------------------------------------------------------
# 7. 米诺陶置换免疫防护 (AC-07, EDGE-04)
# -----------------------------------------------------------------------------
func test_minotaur_swap_camp_reward_immunity() -> void:
	print("  >>> 子测试: 米诺陶能力卡严禁与营地奖励卡进行置换")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1007)
	var state := engine.get_state()

	# 洞穴行 Slot 1 放置营地卡
	var camp_def := CardFactory.get_camp_reward_definition()
	var camp_inst := state.create_card_instance(camp_def)
	CardZones.move_card(state, camp_inst.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_CAVE, "slot": 1})
	state.field.set_row_camp_slot(FieldState.ROW_CAVE, 1)

	# 席位 0 持有米诺陶能力卡
	var mino_def := CardDefinition.new()
	mino_def.card_id = &"ET_MINOTAUR_CARD_08"
	mino_def.card_type = CardDefinition.CardType.ABILITY
	mino_def.ability_id = &"ABILITY_MINOTAUR"
	var mino_inst := state.create_card_instance(mino_def, 0)
	CardZones.move_card(state, mino_inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})

	# 试图与场上的营地卡进行置换
	var val_swap := PlacementValidator.validate_minotaur_swap(state, 0, mino_inst.instance_id, FieldState.ROW_CAVE, 1)
	assert_false(val_swap.is_valid, "米诺陶置换营地卡必须被坚决拦截！")
	assert_equal(val_swap.error_code, &"ERR_MINOTAUR_CANNOT_SWAP_CAMP", "错误码应为 ERR_MINOTAUR_CANNOT_SWAP_CAMP")

# -----------------------------------------------------------------------------
# 8. 挂起态下规则引擎合法行动枚举 (PRD 六、EDGE-05)
# -----------------------------------------------------------------------------
func test_legal_actions_enumeration_under_suspended_camp_reward() -> void:
	print("  >>> 子测试: 挂起态下合法行动集严格收敛为营地卡二选一")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1008)
	var state := engine.get_state()

	# 封印山脉行
	state.field.seal_row(FieldState.ROW_MOUNTAIN)

	# 挂起营地卡
	var camp_def := CardFactory.get_camp_reward_definition()
	var camp_inst := state.create_card_instance(camp_def)
	state.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
	state.pending_camp_reward_card_id = camp_inst.instance_id
	state.pending_camp_reward_seat = 0

	var legal_actions := RuleEngine.get_legal_actions(state, 0)
	assert_equal(legal_actions.size(), 2, "合法行动数量必须刚好为 2 (洞穴行与营地行二选一)")

	for act in legal_actions:
		assert_true(act is PlayCampRewardCommand, "行动必须全部为 PlayCampRewardCommand")
		var c_cmd := act as PlayCampRewardCommand
		assert_true(c_cmd.target_row in [FieldState.ROW_CAVE, FieldState.ROW_CAMP], "目标行只能是洞穴或平原")
