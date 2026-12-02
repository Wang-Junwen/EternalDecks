# 【QA 独立验收与极端边界打压套件】Task #81 营地奖励卡全链路核心逻辑与状态机
# 依据 docs/designer/PRD_Task_81_Camp_Reward_Card.md 全面对齐 AC-01 ~ AC-07 与 EDGE-01 ~ EDGE-05
class_name TestQABug81CampRewardAcceptance
extends TestCase

const TestCase = preload("res://tests/framework/test_case.gd")
const PlayCampRewardCommand = preload("res://scripts/core/commands/PlayCampRewardCommand.gd")
const ChooseRevivalEternalCommand = preload("res://scripts/core/commands/ChooseRevivalEternalCommand.gd")
const CardFactory = preload("res://scripts/core/models/CardFactory.gd")

func _init() -> void:
	super._init("【QA-81】营地奖励卡规则突变、生命周期与边界打压独立验收套件")

func run_tests() -> void:
	test_qa_81_01_suspended_choice_and_unauthorized_input_defense()
	test_qa_81_02_placement_legality_and_edge_cases_defense()
	test_qa_81_03_temporary_rule_mutation_and_neighbor_constraints()
	test_qa_81_04_end_slot_immediate_revival_and_seal_chain()
	test_qa_81_05_discard_destruction_and_terrain_full_restoration()
	test_qa_81_06_minotaur_swap_immunity_defense()

# 辅助函数：快速创建手牌
func _create_hand_card(
	state: GameState,
	seat_id: int,
	num: int,
	col: CardDefinition.CardColor
) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("QA_CARD_%d_%d_%d_%d" % [seat_id, num, int(col), state.next_instance_id])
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
	def.card_id = StringName("QA_FIELD_CARD_%d_%d_%d_%d" % [row, slot, num, int(col)])
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	def.card_type = CardDefinition.CardType.NUMBER

	var inst := state.create_card_instance(def, -1)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.FIELD, {"row": row, "slot": slot})
	return inst

## QA-81-01: 即得即打挂起状态与越权输入防御打压 (AC-01, AC-02, EDGE-05)
func test_qa_81_01_suspended_choice_and_unauthorized_input_defense() -> void:
	print("\n>>> [QA-81-01] 即得即打挂起状态与越权输入防御打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var state := engine.get_state()
	var events := engine.get_events()

	var p0 := state.get_current_player()
	var initial_hand_count := p0.hand.size()

	# 模拟山脉行完成第 4 轮封门触发营地卡
	state.field.row_laps[FieldState.ROW_MOUNTAIN] = 3
	state.field.complete_and_seal_row(FieldState.ROW_MOUNTAIN)
	ActionResolver._handle_row_completed(state, FieldState.ROW_MOUNTAIN, 0, events)

	# 1. 验证状态机挂起与席位锁定
	assert_equal(state.phase, GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "山脉第 4 回封门必须将状态机挂起为 AWAITING_CAMP_REWARD_TARGET")
	assert_equal(state.pending_camp_reward_seat, 0, "必须锁定触发席位 0 操作")
	assert_true(state.pending_camp_reward_card_id > 0, "必须持有待打出的营地卡 ID")
	assert_equal(p0.hand.size(), initial_hand_count, "营地卡绝不进入常规手牌，手牌总数保持守恒")
	assert_false(p0.has_card_in_hand(state.pending_camp_reward_card_id), "营地卡绝不可存在于常规手牌集合中")

	# 2. 合法行动集校验：此时仅包含合法的 PlayCampRewardCommand，严禁暴露常规出牌、制宝、传牌行动
	var legal_actions := RuleEngine.get_legal_actions(state, 0)
	assert_false(legal_actions.is_empty(), "必须存在合法的营地卡放置行动")
	for act in legal_actions:
		assert_true(act is PlayCampRewardCommand, "挂起状态下合法行动必须且仅能为 PlayCampRewardCommand！")
		assert_false(act is PlayCardCommand, "挂起状态下严禁生成常规出牌行动")
		assert_false(act is CraftJewelCommand, "挂起状态下严禁生成制作宝石行动")
		assert_false(act is GiveCardCommand, "挂起状态下严禁生成传牌行动")

	# 3. 非当前获得者（席位 1）合法行动集必须严格为空
	var illegal_seat_actions := RuleEngine.get_legal_actions(state, 1)
	assert_true(illegal_seat_actions.is_empty(), "非当前营地卡获得者席位的合法行动集必须为空！")

## QA-81-02: 物理占槽、合法性检验与极限二选一拦截打压 (AC-03, EDGE-02, EDGE-03)
func test_qa_81_02_placement_legality_and_edge_cases_defense() -> void:
	print("\n>>> [QA-81-02] 物理占槽、合法性检验与极限二选一拦截打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var state := engine.get_state()
	var events := engine.get_events()

	# 触发营地卡挂起
	state.field.row_laps[FieldState.ROW_MOUNTAIN] = 3
	state.field.complete_and_seal_row(FieldState.ROW_MOUNTAIN)
	ActionResolver._handle_row_completed(state, FieldState.ROW_MOUNTAIN, 0, events)

	# 1. 尝试打入山脉行 (Row 0) -> 拒斥
	var res_m := PlacementValidator.validate_camp_reward_placement(state, 0, FieldState.ROW_MOUNTAIN)
	assert_false(res_m.is_valid, "严禁打入已封印的山脉行自身")
	assert_equal(res_m.error_code, &"ERR_CANNOT_PLACE_MOUNTAIN", "错误码必须为 ERR_CANNOT_PLACE_MOUNTAIN")

	# 2. 尝试由非当前获得者 (Seat 1) 打出 -> 拒斥
	var res_seat := PlacementValidator.validate_camp_reward_placement(state, 1, FieldState.ROW_CAVE)
	assert_false(res_seat.is_valid, "非当前营地卡获得者严禁操作")
	assert_equal(res_seat.error_code, &"ERR_NOT_ACTIVE_SEAT", "错误码必须为 ERR_NOT_ACTIVE_SEAT")

	# 3. 尝试打入已封印的行 -> 拒斥
	state.field.row_sealed[FieldState.ROW_CAVE] = true # 模拟已封印
	var res_sealed := PlacementValidator.validate_camp_reward_placement(state, 0, FieldState.ROW_CAVE)
	assert_false(res_sealed.is_valid, "严禁打入已封印的洞穴行")
	assert_equal(res_sealed.error_code, &"ERR_ROW_SEALED", "错误码必须为 ERR_ROW_SEALED")
	state.field.row_sealed[FieldState.ROW_CAVE] = false # 恢复

	# 4. EDGE-02: 洞穴行已满，只能打入平原行
	for s in range(FieldState.MIN_SLOTS_PER_ROW):
		_place_card_on_field(state, FieldState.ROW_CAVE, s, 9 - s, CardDefinition.CardColor.RED)
	assert_true(state.field.is_row_full(FieldState.ROW_CAVE), "洞穴行已被填满")

	var res_full := PlacementValidator.validate_camp_reward_placement(state, 0, FieldState.ROW_CAVE)
	assert_false(res_full.is_valid, "已填满的行严禁打入营地卡")
	assert_equal(res_full.error_code, &"ERR_ROW_FULL", "错误码必须为 ERR_ROW_FULL")

	var res_camp := PlacementValidator.validate_camp_reward_placement(state, 0, FieldState.ROW_CAMP)
	assert_true(res_camp.is_valid, "未填满的平原行必须合法允许打入")

	# 5. EDGE-03 极限兜底：当其余两行均已满/已封印时，自动销毁退场解除挂起
	for s in range(FieldState.MIN_SLOTS_PER_ROW):
		_place_card_on_field(state, FieldState.ROW_CAMP, s, s + 1, CardDefinition.CardColor.BLUE)
	assert_true(state.field.is_row_full(FieldState.ROW_CAMP), "平原行也已被填满")

	# 重新触发一次清行发放，测试无合法行时的兜底（先模拟从正常态触发山脉第4回清行）
	state.phase = GameState.Phase.NORMAL
	state.pending_camp_reward_card_id = -1
	state.pending_camp_reward_seat = -1
	ActionResolver._handle_row_completed(state, FieldState.ROW_MOUNTAIN, 0, events)
	assert_not_equal(state.phase, GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "两行皆满时必须安全解除挂起，避免死锁！")

## QA-81-03: 规则突变验证与相邻异色异数边界打压 (AC-04)
func test_qa_81_03_temporary_rule_mutation_and_neighbor_constraints() -> void:
	print("\n>>> [QA-81-03] 规则突变验证与相邻异色异数边界打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var state := engine.get_state()
	var events := engine.get_events()

	# 1. 洞穴行 Slot 0 放置一张 [红9]
	var c0 := _place_card_on_field(state, FieldState.ROW_CAVE, 0, 9, CardDefinition.CardColor.RED)

	# 2. 触发营地卡并打入洞穴行 Slot 1
	state.field.row_laps[FieldState.ROW_MOUNTAIN] = 3
	state.field.complete_and_seal_row(FieldState.ROW_MOUNTAIN)
	ActionResolver._handle_row_completed(state, FieldState.ROW_MOUNTAIN, 0, events)

	var cmd := PlayCampRewardCommand.new(0, FieldState.ROW_CAVE)
	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "营地卡成功打入洞穴行")

	# 验证物理落位与插槽标记
	assert_equal(state.field.get_row_camp_slot(FieldState.ROW_CAVE), 1, "洞穴行营地槽位必须记录为 1")
	var camp_inst := state.get_card(state.field.get_card_at(FieldState.ROW_CAVE, 1))
	assert_true(camp_inst.is_camp_reward(), "Slot 1 必须为营地奖励卡实体")

	# 3. 验证规则突变：洞穴行原为降序（9 必须接 <= 8），紧邻营地卡右侧的 Slot 2 打入比前面更大的 [蓝9]
	# 洞穴原规则会拒绝升序，但在营地法则下，左邻是营地卡无色无数，且豁免降序，必须成功放行！
	var c2_large := _create_hand_card(state, 0, 9, CardDefinition.CardColor.BLUE)
	var v_large := PlacementValidator.validate_placement(state, 0, c2_large.instance_id, FieldState.ROW_CAVE, 2)
	assert_true(v_large.is_valid, "营地卡右侧首张牌彻底豁免降序约束，放行打入 [蓝9]")

	# 模拟将 [蓝9] 落入 Slot 2
	CardZones.move_card(state, c2_large.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_CAVE, "slot": 2})

	# 4. 验证后续 Slot 3 严格遵循营地规则（相邻异色且异数）：
	# (a) 同色冲突打压：打入 [蓝5] -> 冲突拒斥
	var c3_same_col := _create_hand_card(state, 0, 5, CardDefinition.CardColor.BLUE)
	var v_same_col := PlacementValidator.validate_placement(state, 0, c3_same_col.instance_id, FieldState.ROW_CAVE, 3)
	assert_false(v_same_col.is_valid, "营地法则下相邻同色必须被拦截拒斥！")
	assert_equal(v_same_col.error_code, &"ERR_SAME_COLOR_ADJACENT", "错误码必须为 ERR_SAME_COLOR_ADJACENT")

	# (b) 同数冲突打压：打入 [绿9] -> 冲突拒斥
	var c3_same_num := _create_hand_card(state, 0, 9, CardDefinition.CardColor.GREEN)
	var v_same_num := PlacementValidator.validate_placement(state, 0, c3_same_num.instance_id, FieldState.ROW_CAVE, 3)
	assert_false(v_same_num.is_valid, "营地法则下相邻同数必须被拦截拒斥！")
	assert_equal(v_same_num.error_code, &"ERR_SAME_NUMBER_ADJACENT", "错误码必须为 ERR_SAME_NUMBER_ADJACENT")

	# (c) 异色异数合法打压：打入 [绿5] -> 判定合法放行！
	var c3_legal := _create_hand_card(state, 0, 5, CardDefinition.CardColor.GREEN)
	var v_legal := PlacementValidator.validate_placement(state, 0, c3_legal.instance_id, FieldState.ROW_CAVE, 3)
	assert_true(v_legal.is_valid, "营地法则下相邻异色异数必须成功放行！")

## QA-81-04: 末格即时触发永恒者复苏与第 4 回封门连环结算 (AC-05, EDGE-01)
func test_qa_81_04_end_slot_immediate_revival_and_seal_chain() -> void:
	print("\n>>> [QA-81-04] 末格即时触发永恒者复苏与第 4 回封门连环结算")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var state := engine.get_state()
	var events := engine.get_events()

	# 1. 洞穴行预置 3 张卡牌 (差最后 1 张满行)
	_place_card_on_field(state, FieldState.ROW_CAVE, 0, 9, CardDefinition.CardColor.RED)
	_place_card_on_field(state, FieldState.ROW_CAVE, 1, 8, CardDefinition.CardColor.BLUE)
	_place_card_on_field(state, FieldState.ROW_CAVE, 2, 7, CardDefinition.CardColor.GREEN)
	assert_equal(state.field.get_first_empty_slot(FieldState.ROW_CAVE), 3, "空槽索引必须为末位 3")

	# 2. 模拟洞穴行 3 位神明已全部复苏，当前为第 4 轮 (打入本末位牌将达成第 4 回封门)
	state.row_eternal_stacks[FieldState.ROW_CAVE].clear()
	state.field.row_laps[FieldState.ROW_CAVE] = 3
	state.resources.spend_heart(2) # 消耗 2 颗心心，便于验证第 4 回封门恢复全队心心
	assert_equal(state.resources.available_hearts, 1, "前置确认可用心心被消耗至 1")

	# 3. 触发营地卡并打入洞穴行末位槽
	state.field.row_laps[FieldState.ROW_MOUNTAIN] = 3
	state.field.complete_and_seal_row(FieldState.ROW_MOUNTAIN)
	ActionResolver._handle_row_completed(state, FieldState.ROW_MOUNTAIN, 0, events)

	var cmd := PlayCampRewardCommand.new(0, FieldState.ROW_CAVE)
	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "营地卡成功打入末格")

	# 4. 验证末格连环结算：同一时序触发洞穴第 4 回封门奖励
	assert_true(state.field.is_row_sealed(FieldState.ROW_CAVE), "末格营地卡填满洞穴行后，必须立即触发洞穴封门！")
	assert_equal(state.resources.available_hearts, state.resources.max_hearts, "洞穴第 4 回封门必须恢复全队心心至满额！")

## QA-81-05: 清行销毁、地形规则彻底恢复与防残留打压 (AC-06)
func test_qa_81_05_discard_destruction_and_terrain_full_restoration() -> void:
	print("\n>>> [QA-81-05] 清行销毁、地形规则彻底恢复与防残留打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var state := engine.get_state()
	var events := engine.get_events()

	# 1. 洞穴行 Slot 0 放置一张卡牌，打入营地卡至 Slot 1
	_place_card_on_field(state, FieldState.ROW_CAVE, 0, 9, CardDefinition.CardColor.RED)

	state.field.row_laps[FieldState.ROW_MOUNTAIN] = 3
	state.field.complete_and_seal_row(FieldState.ROW_MOUNTAIN)
	ActionResolver._handle_row_completed(state, FieldState.ROW_MOUNTAIN, 0, events)

	var camp_id := state.pending_camp_reward_card_id
	var cmd := PlayCampRewardCommand.new(0, FieldState.ROW_CAVE)
	engine.execute_command(cmd)

	# 2. 填满剩余 Slot 2 和 Slot 3，完成清行
	_place_card_on_field(state, FieldState.ROW_CAVE, 2, 5, CardDefinition.CardColor.BLUE)
	_place_card_on_field(state, FieldState.ROW_CAVE, 3, 2, CardDefinition.CardColor.YELLOW)

	# 触发洞穴行清行并回收至弃牌漩涡
	var cleared_cards := state.field.complete_and_clear_row(FieldState.ROW_CAVE)
	CardZones.move_cards(state, cleared_cards, CardInstance.Zone.VORTEX)

	# 3. 断言营地卡生命周期终结与地形彻底恢复
	var camp_inst := state.get_card(camp_id)
	assert_equal(camp_inst.current_zone, CardInstance.Zone.VORTEX, "清行后营地卡必须移入弃牌漩涡 (VORTEX) 彻底销毁！")
	assert_equal(state.field.get_row_camp_slot(FieldState.ROW_CAVE), -1, "清行后洞穴行营地槽位标记必须重置为 -1")
	assert_false(state.field.is_slot_under_camp_rule(FieldState.ROW_CAVE, 1), "清行后营地法则必须彻底注销失效")

	# 4. 验证新一轮圈数中，洞穴行严格恢复 9↘1 递减规则：
	# 先在 Slot 0 放置 [红5]，尝试在 Slot 1 放置升序牌 [蓝8] -> 必须被原洞穴地形规则拒斥！
	_place_card_on_field(state, FieldState.ROW_CAVE, 0, 5, CardDefinition.CardColor.RED)
	var ascending_card := _create_hand_card(state, 0, 8, CardDefinition.CardColor.BLUE)
	var v_asc := PlacementValidator.validate_placement(state, 0, ascending_card.instance_id, FieldState.ROW_CAVE, 1)
	assert_false(v_asc.is_valid, "营地卡退场后洞穴行必须严格恢复严格递减法则，升序牌必须被拒绝！")
	assert_equal(v_asc.error_code, &"ERR_CAVE_NOT_DESC", "错误码必须为 ERR_CAVE_NOT_DESC")

## QA-81-06: 米诺陶（C-2）置换免疫防护打压 (AC-07, EDGE-04)
func test_qa_81_06_minotaur_swap_immunity_defense() -> void:
	print("\n>>> [QA-81-06] 米诺陶（C-2）置换免疫防护打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var state := engine.get_state()
	var events := engine.get_events()

	# 1. 触发营地卡并打入洞穴行 Slot 0
	state.field.row_laps[FieldState.ROW_MOUNTAIN] = 3
	state.field.complete_and_seal_row(FieldState.ROW_MOUNTAIN)
	ActionResolver._handle_row_completed(state, FieldState.ROW_MOUNTAIN, 0, events)

	var cmd := PlayCampRewardCommand.new(0, FieldState.ROW_CAVE)
	engine.execute_command(cmd)

	# 2. 为玩家生成米诺陶专属能力卡
	var minotaur_def := CardDefinition.new()
	minotaur_def.card_id = &"ABILITY_MINOTAUR"
	minotaur_def.ability_id = &"ABILITY_MINOTAUR"
	minotaur_def.card_type = CardDefinition.CardType.ABILITY
	var minotaur_card := state.create_card_instance(minotaur_def, 0)
	CardZones.move_card(state, minotaur_card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})

	# 3. 试图使用米诺陶置换场上的营地卡
	var swap_res := PlacementValidator.validate_minotaur_swap(state, 0, minotaur_card.instance_id, FieldState.ROW_CAVE, 0)
	assert_false(swap_res.is_valid, "米诺陶置换技能坚决禁止与神圣避难所营地卡置换！")
	assert_equal(swap_res.error_code, &"ERR_MINOTAUR_CANNOT_SWAP_CAMP", "错误码必须为 ERR_MINOTAUR_CANNOT_SWAP_CAMP")
	assert_true(swap_res.error_message.contains("营地奖励卡"), "错误提示中必须明确提及营地奖励卡")
