# 心心资源与传牌测试套件 (覆盖 R-019 ~ R-020)
extends "res://tests/framework/test_case.gd"

func _init() -> void:
	super("Task 3.4 心心资源与传牌测试")

func run_tests() -> void:
	test_give_card_basic_transfer_and_heart_cost()
	test_give_card_heart_exhaustion_interception()
	test_give_card_invalid_seat_and_hand_errors()
	test_skeleton_curse_extra_discard_tax()
	test_heart_refresh_mechanics_and_cap()

func _setup_engine(seed_val: int = 98765) -> GameEngine:
	var engine = GameEngine.new()
	engine.initialize_stage_a(seed_val)
	return engine

# R-019: 基础传牌行动、心心消耗与手牌所有权转移
func test_give_card_basic_transfer_and_heart_cost() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var from_seat = state.current_seat_id
	var to_seat = (from_seat + 1) % 3

	var p_from = state.get_player(from_seat)
	var p_to = state.get_player(to_seat)

	var card_to_give = p_from.hand[0]
	var hearts_avail_before = state.resources.available_hearts
	var hearts_spent_before = state.resources.spent_hearts
	var to_hand_size_before = p_to.hand.size()

	var cmd = GiveCardCommand.new(from_seat, to_seat, card_to_give)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "R-019: 基础传牌行动应成功执行: %s" % res.error_message)

	# 验证心心扣除与已消耗增加
	assert_equal(state.resources.available_hearts, hearts_avail_before - 1, "R-019: 可用心心应减少 1")
	assert_equal(state.resources.spent_hearts, hearts_spent_before + 1, "R-019: 已消耗心心应增加 1")

	# 验证卡牌移出与移入
	assert_false(p_from.hand.has(card_to_give), "R-019: 卡牌应从原魔像手牌中移除")
	assert_true(p_to.hand.has(card_to_give), "R-019: 卡牌应成功转移至目标魔像手牌中")
	assert_equal(p_to.hand.size(), to_hand_size_before + 1, "R-019: 目标魔像手牌数量应增加 1")

	# 验证所有权更新
	var card_inst = state.get_card(card_to_give)
	assert_equal(card_inst.owner_seat_id, to_seat, "R-019: 卡牌所有权 (owner_seat_id) 应更新为目标魔像席位")

	# 状态不变量验证
	var inv = state.verify_state_invariants()
	assert_true(inv.is_valid, "传牌后状态不变量保持完整")

# R-019: 心心耗尽时拦截传牌
func test_give_card_heart_exhaustion_interception() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var from_seat = state.current_seat_id
	var to_seat = (from_seat + 1) % 3
	var p_from = state.get_player(from_seat)
	var card_to_give = p_from.hand[0]

	# 消耗完全部可用心心
	state.resources.spend_heart(state.resources.available_hearts)
	assert_equal(state.resources.available_hearts, 0, "前置: 可用心心已归零")

	var res = RuleEngine.validate_give_card(state, from_seat, to_seat, card_to_give)
	assert_false(res.is_valid, "R-019: 可用心心为 0 时执行传牌必须被拦截")
	assert_equal(res.error_code, &"ERR_NO_HEART_AVAILABLE", "R-019: 错误码必须为 ERR_NO_HEART_AVAILABLE")

# 席位与手牌非法校验
func test_give_card_invalid_seat_and_hand_errors() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var from_seat = state.current_seat_id
	var p_from = state.get_player(from_seat)
	var card_to_give = p_from.hand[0]

	# 1. 传给自身 -> ERR_INVALID_TARGET_SEAT
	var res_self = RuleEngine.validate_give_card(state, from_seat, from_seat, card_to_give)
	assert_false(res_self.is_valid, "传牌给自身席位应被拦截")
	assert_equal(res_self.error_code, &"ERR_INVALID_TARGET_SEAT", "错误码应为 ERR_INVALID_TARGET_SEAT")

	# 2. 传给越界席位 -> ERR_INVALID_TARGET_SEAT
	var res_oob = RuleEngine.validate_give_card(state, from_seat, 99, card_to_give)
	assert_false(res_oob.is_valid, "传牌给不存在的席位应被拦截")
	assert_equal(res_oob.error_code, &"ERR_INVALID_TARGET_SEAT", "错误码应为 ERR_INVALID_TARGET_SEAT")

	# 3. 传不在手牌中的卡牌 -> ERR_CARD_NOT_IN_HAND
	var p_other = state.get_player((from_seat + 1) % 3)
	var other_card = p_other.hand[0]
	var res_not_hand = RuleEngine.validate_give_card(state, from_seat, (from_seat + 1) % 3, other_card)
	assert_false(res_not_hand.is_valid, "传非自身手牌的卡牌应被拦截")
	assert_equal(res_not_hand.error_code, &"ERR_CARD_NOT_IN_HAND", "错误码应为 ERR_CARD_NOT_IN_HAND")

# 骷髅诅咒 (CURSE_SKELETON_GIVE_TAX): 传牌必须额外指定 1 张牌弃入河流
func test_skeleton_curse_extra_discard_tax() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var from_seat = state.current_seat_id
	var to_seat = (from_seat + 1) % 3
	var p_from = state.get_player(from_seat)

	# 激活骷髅诅咒
	var skeleton = state.get_eternal(&"ET_SKELETON")
	skeleton.awaken()
	assert_true(state.is_curse_active(&"CURSE_SKELETON_GIVE_TAX"), "前置: 骷髅诅咒已激活")

	var card_to_give = p_from.hand[0]
	var card_tax = p_from.hand[1]

	# 1. 骷髅诅咒下未指定额外弃牌 (-1) -> ERR_CURSE_SKELETON_TAX_MISSING
	var res_missing = RuleEngine.validate_give_card(state, from_seat, to_seat, card_to_give, -1)
	assert_false(res_missing.is_valid, "骷髅诅咒下未提供额外弃牌应被拦截")
	assert_equal(res_missing.error_code, &"ERR_CURSE_SKELETON_TAX_MISSING", "错误码应为 ERR_CURSE_SKELETON_TAX_MISSING")

	# 2. 额外弃牌就是被传递卡牌自身 -> ERR_CURSE_SKELETON_TAX_INVALID
	var res_same_card = RuleEngine.validate_give_card(state, from_seat, to_seat, card_to_give, card_to_give)
	assert_false(res_same_card.is_valid, "额外弃牌与传递卡牌相同应被拦截")
	assert_equal(res_same_card.error_code, &"ERR_CURSE_SKELETON_TAX_INVALID", "错误码应为 ERR_CURSE_SKELETON_TAX_INVALID")

	# 3. 额外弃牌不在手牌中 -> ERR_CARD_NOT_IN_HAND
	var res_tax_not_in_hand = RuleEngine.validate_give_card(state, from_seat, to_seat, card_to_give, 9999)
	assert_false(res_tax_not_in_hand.is_valid, "额外弃牌不在手牌中应被拦截")
	assert_equal(res_tax_not_in_hand.error_code, &"ERR_CARD_NOT_IN_HAND", "错误码应为 ERR_CARD_NOT_IN_HAND")

	# 4. 合法指定额外弃牌，执行传牌
	var cmd = GiveCardCommand.new(from_seat, to_seat, card_to_give, card_tax)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "骷髅诅咒下合法提供额外弃牌应成功通过: %s" % res.error_message)

	# 验证卡牌传递到目标席位手牌
	assert_true(state.get_player(to_seat).hand.has(card_to_give), "传递卡牌已进入目标席位手牌")
	# 验证额外弃牌进入河流
	assert_true(state.river_cards.has(card_tax), "额外弃牌已进入生命之河")
	assert_false(p_from.hand.has(card_tax), "额外弃牌已离开源席位手牌")

	# 验证状态不变量
	var inv = state.verify_state_invariants()
	assert_true(inv.is_valid, "骷髅税传牌后状态不变量保持完整")

# R-020: 心心资源恢复机制与上限约束
func test_heart_refresh_mechanics_and_cap() -> void:
	var res = GameResources.new(2, 0, 0)
	assert_equal(res.available_hearts, 2, "初始可用心心为 2")
	assert_equal(res.spent_hearts, 0, "初始已消耗心心为 0")

	# 消耗 2 颗心心
	res.spend_heart(2)
	assert_equal(res.available_hearts, 0, "消耗后可用心心为 0")
	assert_equal(res.spent_hearts, 2, "消耗后已消耗心心为 2")

	# 恢复 1 颗心心
	var refreshed = res.refresh_heart(1)
	assert_equal(refreshed, 1, "成功恢复 1 颗心心")
	assert_equal(res.available_hearts, 1, "当前可用心心应为 1")
	assert_equal(res.spent_hearts, 1, "当前已消耗心心应为 1")

	# 恢复 2 颗心心 (但仅有 1 颗已消耗，应只恢复 1 颗)
	refreshed = res.refresh_heart(2)
	assert_equal(refreshed, 1, "只能恢复实际已消耗的心心数 (1 颗)")
	assert_equal(res.available_hearts, 2, "当前可用心心应为 2")
	assert_equal(res.spent_hearts, 0, "已消耗心心应归 0")

	# 无已消耗心心时尝试恢复 -> 恢复 0 颗
	refreshed = res.refresh_heart(1)
	assert_equal(refreshed, 0, "无消耗心心时恢复量应为 0")
	assert_equal(res.available_hearts, 2, "可用心心不应超过未消耗状态")
