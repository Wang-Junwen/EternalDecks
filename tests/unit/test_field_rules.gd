# 场域放置与地形规则测试套件 (覆盖 R-004 ~ R-009)
extends "res://tests/framework/test_case.gd"

func _init() -> void:
	super("Task 3.1 场域放置与地形测试")

func run_tests() -> void:
	test_row_and_slot_bounds()
	test_leftmost_slot_constraint()
	test_adjacent_number_and_color_mutex()
	test_mountain_strictly_ascending()
	test_cave_strictly_descending()
	test_camp_terrain_rules()
	test_card_not_in_hand_rejection()

# 辅助方法：创建状态与测试用卡牌
func _create_test_env() -> Dictionary:
	var state = GameState.new()
	state.set_seed(42)
	var p0 = PlayerState.new(0, "Golem A")
	var p1 = PlayerState.new(1, "Golem B")
	var p2 = PlayerState.new(2, "Golem C")
	state.players.append_array([p0, p1, p2])
	state.field = FieldState.new()
	state.resources = GameResources.new(2, 0, 0)
	return {"state": state, "player": p0}

func _add_card_to_hand(state: GameState, seat_id: int, card_id: StringName, num: int, col: CardDefinition.CardColor) -> CardInstance:
	var def = CardDefinition.new()
	def.card_id = card_id
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	def.card_type = CardDefinition.CardType.NUMBER
	var inst = state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

# R-004: 行与槽位边界校验
func test_row_and_slot_bounds() -> void:
	var env = _create_test_env()
	var state: GameState = env["state"]
	var card = _add_card_to_hand(state, 0, &"TEST_B_1", 1, CardDefinition.CardColor.RED)

	# 无效行
	var res_inv_row_neg = RuleEngine.validate_play_field(state, 0, card.instance_id, -1, 0)
	assert_false(res_inv_row_neg.is_valid, "R-004: 负数行号应被拦截")
	assert_equal(res_inv_row_neg.error_code, &"ERR_INVALID_ROW", "R-004: 错误码应为 ERR_INVALID_ROW")

	var res_inv_row_over = RuleEngine.validate_play_field(state, 0, card.instance_id, 3, 0)
	assert_false(res_inv_row_over.is_valid, "R-004: 行号超出 [0, 2] 应被拦截")
	assert_equal(res_inv_row_over.error_code, &"ERR_INVALID_ROW", "R-004: 错误码应为 ERR_INVALID_ROW")

	# 无效槽位
	var res_inv_slot_neg = RuleEngine.validate_play_field(state, 0, card.instance_id, 0, -1)
	assert_false(res_inv_slot_neg.is_valid, "R-004: 负数槽位应被拦截")
	assert_equal(res_inv_slot_neg.error_code, &"ERR_INVALID_SLOT", "R-004: 错误码应为 ERR_INVALID_SLOT")

	var res_inv_slot_over = RuleEngine.validate_play_field(state, 0, card.instance_id, 0, 4)
	assert_false(res_inv_slot_over.is_valid, "R-004: 槽位超出 [0, 3] 应被拦截")
	assert_equal(res_inv_slot_over.error_code, &"ERR_INVALID_SLOT", "R-004: 错误码应为 ERR_INVALID_SLOT")

# R-005: 最左空位约束
func test_leftmost_slot_constraint() -> void:
	var env = _create_test_env()
	var state: GameState = env["state"]
	var c1 = _add_card_to_hand(state, 0, &"TEST_L_1", 1, CardDefinition.CardColor.RED)
	var c2 = _add_card_to_hand(state, 0, &"TEST_L_2", 2, CardDefinition.CardColor.BLUE)

	# 1. 首槽未放时，放置 Slot 1 应当报错 ERR_NOT_LEFTMOST
	var res_skip0 = RuleEngine.validate_play_field(state, 0, c1.instance_id, 0, 1)
	assert_false(res_skip0.is_valid, "R-005: Slot 0 为空时放入 Slot 1 应被拦截")
	assert_equal(res_skip0.error_code, &"ERR_NOT_LEFTMOST", "R-005: 错误码应为 ERR_NOT_LEFTMOST")

	# 2. 合法放置到 Slot 0
	var res_slot0 = RuleEngine.validate_play_field(state, 0, c1.instance_id, 0, 0)
	assert_true(res_slot0.is_valid, "R-005: 放置最左空位 Slot 0 应合法通过")
	CardZones.move_card(state, c1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})

	# 3. 此时最左空位为 Slot 1，跳格放置到 Slot 2 应被拦截
	var res_skip1 = RuleEngine.validate_play_field(state, 0, c2.instance_id, 0, 2)
	assert_false(res_skip1.is_valid, "R-005: 最左空位为 1 时跳格放入 2 应被拦截")
	assert_equal(res_skip1.error_code, &"ERR_NOT_LEFTMOST", "R-005: 错误码应为 ERR_NOT_LEFTMOST")

	# 4. 模拟填满整行后，再次尝试放置应报错 ERR_ROW_FULL
	var c3 = _add_card_to_hand(state, 0, &"TEST_L_3", 3, CardDefinition.CardColor.GREEN)
	var c4 = _add_card_to_hand(state, 0, &"TEST_L_4", 4, CardDefinition.CardColor.YELLOW)
	var c5 = _add_card_to_hand(state, 0, &"TEST_L_5", 5, CardDefinition.CardColor.PURPLE)
	CardZones.move_card(state, c2.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 1})
	CardZones.move_card(state, c3.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 2})
	CardZones.move_card(state, c4.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 3})

	var res_full = RuleEngine.validate_play_field(state, 0, c5.instance_id, 0, 0)
	assert_false(res_full.is_valid, "R-005: 整行已满时继续放置应被拦截")
	assert_equal(res_full.error_code, &"ERR_ROW_FULL", "R-005: 错误码应为 ERR_ROW_FULL")

# R-006: 相邻同色与同数互斥
func test_adjacent_number_and_color_mutex() -> void:
	var env = _create_test_env()
	var state: GameState = env["state"]

	# Slot 0 放入 红 3
	var base_red3 = _add_card_to_hand(state, 0, &"BASE_RED_3", 3, CardDefinition.CardColor.RED)
	CardZones.move_card(state, base_red3.instance_id, CardInstance.Zone.FIELD, {"row": 2, "slot": 0})

	# 测试 1: 同数异色（蓝 3）在 Slot 1 尝试放置 -> 触发 ERR_SAME_NUMBER_ADJACENT
	var blue3 = _add_card_to_hand(state, 0, &"BLUE_3", 3, CardDefinition.CardColor.BLUE)
	var res_same_num = RuleEngine.validate_play_field(state, 0, blue3.instance_id, 2, 1)
	assert_false(res_same_num.is_valid, "R-006: 相邻卡牌数值相同应被拦截")
	assert_equal(res_same_num.error_code, &"ERR_SAME_NUMBER_ADJACENT", "R-006: 错误码应为 ERR_SAME_NUMBER_ADJACENT")

	# 测试 2: 异数同色（红 4）在 Slot 1 尝试放置 -> 触发 ERR_SAME_COLOR_ADJACENT
	var red4 = _add_card_to_hand(state, 0, &"RED_4", 4, CardDefinition.CardColor.RED)
	var res_same_col = RuleEngine.validate_play_field(state, 0, red4.instance_id, 2, 1)
	assert_false(res_same_col.is_valid, "R-006: 相邻卡牌颜色相同应被拦截")
	assert_equal(res_same_col.error_code, &"ERR_SAME_COLOR_ADJACENT", "R-006: 错误码应为 ERR_SAME_COLOR_ADJACENT")

	# 测试 3: 异数异色（蓝 4）在 Slot 1 放置 -> 合法通过
	var blue4 = _add_card_to_hand(state, 0, &"BLUE_4", 4, CardDefinition.CardColor.BLUE)
	var res_ok = RuleEngine.validate_play_field(state, 0, blue4.instance_id, 2, 1)
	assert_true(res_ok.is_valid, "R-006: 相邻数值不同且颜色不同应合法放置")

# R-007: 山脉 (Row 0) 严格递增
func test_mountain_strictly_ascending() -> void:
	var env = _create_test_env()
	var state: GameState = env["state"]

	# Slot 0 放置 蓝 3
	var base_blue3 = _add_card_to_hand(state, 0, &"M_BASE", 3, CardDefinition.CardColor.BLUE)
	CardZones.move_card(state, base_blue3.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})

	# 测试小于（绿 2）放入山脉 Slot 1 -> 触发 ERR_MOUNTAIN_NOT_ASC
	var green2 = _add_card_to_hand(state, 0, &"M_LESS", 2, CardDefinition.CardColor.GREEN)
	var res_less = RuleEngine.validate_play_field(state, 0, green2.instance_id, 0, 1)
	assert_false(res_less.is_valid, "R-007: 山脉放置更小数值应被拦截")
	assert_equal(res_less.error_code, &"ERR_MOUNTAIN_NOT_ASC", "R-007: 错误码应为 ERR_MOUNTAIN_NOT_ASC")

	# 测试严格大于（绿 4）放入山脉 Slot 1 -> 合法通过
	var green4 = _add_card_to_hand(state, 0, &"M_GREATER", 4, CardDefinition.CardColor.GREEN)
	var res_greater = RuleEngine.validate_play_field(state, 0, green4.instance_id, 0, 1)
	assert_true(res_greater.is_valid, "R-007: 山脉放置更大数值应合法通过")

# R-008: 洞窟 (Row 1) 严格递减
func test_cave_strictly_descending() -> void:
	var env = _create_test_env()
	var state: GameState = env["state"]

	# Slot 0 放置 红 4
	var base_red4 = _add_card_to_hand(state, 0, &"C_BASE", 4, CardDefinition.CardColor.RED)
	CardZones.move_card(state, base_red4.instance_id, CardInstance.Zone.FIELD, {"row": 1, "slot": 0})

	# 测试大于（绿 5）放入洞窟 Slot 1 -> 触发 ERR_CAVE_NOT_DESC
	var green5 = _add_card_to_hand(state, 0, &"C_GREATER", 5, CardDefinition.CardColor.GREEN)
	var res_greater = RuleEngine.validate_play_field(state, 0, green5.instance_id, 1, 1)
	assert_false(res_greater.is_valid, "R-008: 洞窟放置更大数值应被拦截")
	assert_equal(res_greater.error_code, &"ERR_CAVE_NOT_DESC", "R-008: 错误码应为 ERR_CAVE_NOT_DESC")

	# 测试严格小于（绿 2）放入洞窟 Slot 1 -> 合法通过
	var green2 = _add_card_to_hand(state, 0, &"C_LESS", 2, CardDefinition.CardColor.GREEN)
	var res_less = RuleEngine.validate_play_field(state, 0, green2.instance_id, 1, 1)
	assert_true(res_less.is_valid, "R-008: 洞窟放置更小数值应合法通过")

# R-009: 营地 (Row 2) 无单调性要求
func test_camp_terrain_rules() -> void:
	var env = _create_test_env()
	var state: GameState = env["state"]

	# Slot 0 放置 黄 3
	var base_yellow3 = _add_card_to_hand(state, 0, &"CAMP_BASE", 3, CardDefinition.CardColor.YELLOW)
	CardZones.move_card(state, base_yellow3.instance_id, CardInstance.Zone.FIELD, {"row": 2, "slot": 0})

	# 放入更小值（红 1） -> 通过
	var red1 = _add_card_to_hand(state, 0, &"CAMP_LESS", 1, CardDefinition.CardColor.RED)
	var res_less = RuleEngine.validate_play_field(state, 0, red1.instance_id, 2, 1)
	assert_true(res_less.is_valid, "R-009: 营地允许放置更小数值卡牌")

	# 放入更大值（蓝 5） -> 通过
	var blue5 = _add_card_to_hand(state, 0, &"CAMP_GREATER", 5, CardDefinition.CardColor.BLUE)
	var res_greater = RuleEngine.validate_play_field(state, 0, blue5.instance_id, 2, 1)
	assert_true(res_greater.is_valid, "R-009: 营地允许放置更大数值卡牌")

# 边界：卡牌不在手牌拦截
func test_card_not_in_hand_rejection() -> void:
	var env = _create_test_env()
	var state: GameState = env["state"]
	var card = _add_card_to_hand(state, 0, &"TEST_NOT_HAND", 1, CardDefinition.CardColor.RED)

	# 移至牌库
	CardZones.move_card(state, card.instance_id, CardInstance.Zone.PLAYER_DECK, {"seat_id": 0})
	var res = RuleEngine.validate_play_field(state, 0, card.instance_id, 0, 0)
	assert_false(res.is_valid, "非手牌中的卡牌尝试放置场域应被拦截")
	assert_equal(res.error_code, &"ERR_CARD_NOT_IN_HAND", "错误码应为 ERR_CARD_NOT_IN_HAND")
