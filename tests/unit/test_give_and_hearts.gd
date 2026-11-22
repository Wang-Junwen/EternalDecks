# 心心资源与传牌测试套件 (覆盖 R-019 ~ R-020，对齐官方说明书母本心心双面代币与标准传牌规约)
extends "res://tests/framework/test_case.gd"

func _init() -> void:
	super("Task 3.4 心心资源与传牌测试")

func run_tests() -> void:
	test_give_card_basic_transfer_and_heart_cost()
	test_give_card_heart_exhaustion_interception()
	test_give_card_invalid_seat_and_hand_errors()
	test_continuous_gives_until_exhaustion()
	test_heart_refresh_mechanics_and_cap()
	test_restore_all_hearts_from_cave_seal()

func _setup_engine(seed_val: int = 98765) -> GameEngine:
	var engine = GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, seed_val)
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

	# 验证心心扣除与已消耗增加 (双面代币翻面)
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

	# 消耗完全部可用心心 (官方初始 3 颗全部翻面)
	state.resources.spend_heart(state.resources.available_hearts)
	assert_equal(state.resources.available_hearts, 0, "前置: 可用心心已归零")
	assert_equal(state.resources.spent_hearts, 3, "前置: 已消耗心心应为 3")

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

# 连续传牌直到心心耗尽的完整生命周期测试
func test_continuous_gives_until_exhaustion() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var p0 = state.get_player(0)

	# 官方初始 3 颗心心，连续执行 3 次合法传牌
	assert_equal(state.resources.available_hearts, 3, "初始心心为 3")

	for i in range(3):
		var cur_seat = state.current_seat_id
		var p_cur = state.get_player(cur_seat)
		var target_seat = (cur_seat + 1) % 3
		var card = p_cur.hand[0]
		var cmd = GiveCardCommand.new(cur_seat, target_seat, card)
		var res = engine.execute_command(cmd)
		assert_true(res.is_valid, "第 %d 次传牌应成功通过: %s" % [(i + 1), res.error_message])
		assert_equal(state.resources.available_hearts, 3 - (i + 1), "可用心心扣减正确")
		assert_equal(state.resources.spent_hearts, i + 1, "已消耗心心累加正确")

	# 第 4 次传牌必须被严格拦截 (心心已耗尽)
	var cur_seat_4 = state.current_seat_id
	var p_cur_4 = state.get_player(cur_seat_4)
	var card_4 = p_cur_4.hand[0]
	var target_seat_4 = (cur_seat_4 + 1) % 3
	var cmd_fail = GiveCardCommand.new(cur_seat_4, target_seat_4, card_4)
	var res_fail = engine.execute_command(cmd_fail)
	assert_false(res_fail.is_valid, "心心耗尽后第 4 次传牌必须被拦截")
	assert_equal(res_fail.error_code, &"ERR_NO_HEART_AVAILABLE", "错误码应为 ERR_NO_HEART_AVAILABLE")

# R-020: 心心资源恢复机制与上限约束
func test_heart_refresh_mechanics_and_cap() -> void:
	var res = GameResources.new(3, 8, 0)
	assert_equal(res.available_hearts, 3, "初始可用心心为 3")
	assert_equal(res.spent_hearts, 0, "初始已消耗心心为 0")

	# 消耗 2 颗心心
	res.spend_heart(2)
	assert_equal(res.available_hearts, 1, "消耗后可用心心为 1")
	assert_equal(res.spent_hearts, 2, "消耗后已消耗心心为 2")

	# 恢复 1 颗心心
	var refreshed = res.refresh_heart(1)
	assert_equal(refreshed, 1, "成功恢复 1 颗心心")
	assert_equal(res.available_hearts, 2, "当前可用心心应为 2")
	assert_equal(res.spent_hearts, 1, "当前已消耗心心应为 1")

	# 恢复 2 颗心心 (但仅有 1 颗已消耗，应只恢复 1 颗)
	refreshed = res.refresh_heart(2)
	assert_equal(refreshed, 1, "只能恢复实际已消耗的心心数 (1 颗)")
	assert_equal(res.available_hearts, 3, "当前可用心心应为 3 (达到上限)")
	assert_equal(res.spent_hearts, 0, "已消耗心心应归 0")

	# 无已消耗心心时尝试恢复 -> 恢复 0 颗
	refreshed = res.refresh_heart(1)
	assert_equal(refreshed, 0, "无消耗心心时恢复量应为 0")
	assert_equal(res.available_hearts, 3, "可用心心不应超过未消耗状态")

# 官方说明书洞穴第 4 圈封印全量恢复心心 (restore_all_hearts)
func test_restore_all_hearts_from_cave_seal() -> void:
	var res = GameResources.new(3, 8, 0)
	res.spend_heart(3)
	assert_equal(res.available_hearts, 0, "全部消耗完毕")
	assert_equal(res.spent_hearts, 3, "已消耗 3 颗")

	var restored = res.restore_all_hearts()
	assert_equal(restored, 3, "全量恢复应恢复 3 颗心心")
	assert_equal(res.available_hearts, 3, "可用心心恢复至满额 3 颗")
	assert_equal(res.spent_hearts, 0, "已消耗心心完全清空")
