# 回合轮转与胜败仲裁测试套件 (覆盖 R-021 ~ R-025)
extends "res://tests/framework/test_case.gd"

func _init() -> void:
	super("Task 3.5 回合轮转与胜败仲裁测试")

func run_tests() -> void:
	test_turn_rotation_and_hand_replenish()
	test_draw_pile_exhaustion_does_not_immediately_defeat()
	test_immediate_defeat_when_no_legal_actions()
	test_victory_condition_4_stars()
	test_game_over_command_lockout()

func _setup_engine(seed_val: int = 112233) -> GameEngine:
	var engine = GameEngine.new()
	engine.initialize_stage_a(seed_val)
	return engine

# R-021 & R-022: 回合补牌至 3 张与席位顺序轮转 (0 -> 1 -> 2 -> 0)
func test_turn_rotation_and_hand_replenish() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()

	# 初始 Seat 0 行动
	assert_equal(state.current_seat_id, 0, "R-022: 初始行动席位应为 Seat 0")
	var p0 = state.get_player(0)
	assert_equal(p0.hand.size(), 3, "初始 Seat 0 手牌应为 3 张")
	assert_equal(p0.draw_pile.size(), 2, "初始 Seat 0 牌库应为 2 张")

	# Seat 0 执行出牌打入河流
	var card_to_play = p0.hand[0]
	var cmd = PlayCardCommand.new(0, card_to_play, PlayCardCommand.DestinationType.RIVER)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "Seat 0 行动应成功通过: %s" % res.error_message)

	# R-021: 验证 Seat 0 自动从牌库摸牌补足至 3 张
	assert_equal(p0.hand.size(), 3, "R-021: 行动后 Seat 0 手牌应补足至 3 张")
	assert_equal(p0.draw_pile.size(), 1, "R-021: Seat 0 牌库应扣除 1 张")

	# R-022: 验证行动权推进至 Seat 1
	assert_equal(state.current_seat_id, 1, "R-022: 行动权应顺移至 Seat 1")

	# Seat 1 执行打牌入河
	var p1 = state.get_player(1)
	var cmd1 = PlayCardCommand.new(1, p1.hand[0], PlayCardCommand.DestinationType.RIVER)
	res = engine.execute_command(cmd1)
	assert_true(res.is_valid, "Seat 1 行动应成功通过")
	assert_equal(state.current_seat_id, 2, "R-022: 行动权应顺移至 Seat 2")

	# Seat 2 执行打牌入河
	var p2 = state.get_player(2)
	var cmd2 = PlayCardCommand.new(2, p2.hand[0], PlayCardCommand.DestinationType.RIVER)
	res = engine.execute_command(cmd2)
	assert_true(res.is_valid, "Seat 2 行动应成功通过")

	# R-022: 完整一轮后轮转回到 Seat 0
	assert_equal(state.current_seat_id, 0, "R-022: 3 个席位完成一轮后应轮转回 Seat 0")

# 边界：牌库摸空时，手牌不足 3 张不直接判负
func test_draw_pile_exhaustion_does_not_immediately_defeat() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var p0 = state.get_player(0)

	# 摸空牌库 (将剩余 2 张牌移到弃牌区)
	var to_discard = p0.draw_pile.duplicate()
	for cid in to_discard:
		CardZones.move_card(state, cid, CardInstance.Zone.PLAYER_DISCARD, {"seat_id": 0})
	assert_equal(p0.draw_pile.size(), 0, "前置: Seat 0 牌库已清空")

	# Seat 0 执行出牌入河 (消耗 1 张手牌)
	var cmd = PlayCardCommand.new(0, p0.hand[0], PlayCardCommand.DestinationType.RIVER)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "Seat 0 在牌库为空时出牌仍应成功")

	# 手牌变为 2 张，并未因为不足 3 张而判负
	assert_equal(p0.hand.size(), 2, "牌库耗尽后手牌为当前剩余数量 (2 张)")
	assert_false(state.is_game_over, "牌库耗尽只要有牌可出就不应直接判负")

# R-023: 轮到席位行动时若完全无合法行动，即刻判负
func test_immediate_defeat_when_no_legal_actions() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()

	# 模拟当前席位 Seat 0 手牌全部清空 (将手牌全部移入弃牌区)
	var p0 = state.get_player(0)
	var hand_cards = p0.hand.duplicate()
	for cid in hand_cards:
		CardZones.move_card(state, cid, CardInstance.Zone.PLAYER_DISCARD, {"seat_id": 0})

	# 可用心心也耗尽
	state.resources.spend_heart(state.resources.available_hearts)

	# 此时 Seat 0 无任何合法行动
	var legals = RuleEngine.get_legal_actions(state, 0)
	assert_true(legals.is_empty(), "前置: Seat 0 当前合法行动集应为空")

	# 启动回合时检测合法行动
	var turn_ok = engine.lifecycle.start_turn()
	assert_false(turn_ok, "R-023: 无合法行动时 start_turn 应返回 false")
	assert_true(state.is_game_over, "R-023: 席位无合法行动应触发游戏结束")
	assert_false(state.is_victory, "R-023: 胜负状态应判定为失败 (is_victory = false)")

# R-024: 收集 4 颗星星胜利
func test_victory_condition_4_stars() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()

	state.resources.award_star(ObjectiveTracker.STAR_INDEX_1)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_2)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_3)
	assert_false(ObjectiveTracker.check_victory(state), "3 颗星时尚未达成胜利")
	assert_false(state.is_victory, "3 颗星时不应判定胜利")

	# 获得第 4 颗星
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_4)
	assert_equal(state.resources.star_count, 4, "R-024: 星星数量已达 4 颗")
	var is_vic = ObjectiveTracker.check_victory(state)
	assert_true(is_vic, "R-024: 达成 4 颗星必须立即判定胜利")
	assert_true(state.is_victory, "R-024: is_victory 标志位必须为 true")
	assert_true(state.is_game_over, "R-024: is_game_over 标志位必须为 true")

# R-025: 终局状态锁定 (对局结束后拒绝任何新命令)
func test_game_over_command_lockout() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()

	# 强制设定游戏已结束
	state.is_game_over = true
	state.game_over_reason = "测试终局锁定"

	var active_seat = state.current_seat_id
	var p = state.get_player(active_seat)
	var cmd = PlayCardCommand.new(active_seat, p.hand[0], PlayCardCommand.DestinationType.RIVER)

	var res = engine.execute_command(cmd)
	assert_false(res.is_valid, "R-025: 游戏结束后提交命令必须被拦截")
	assert_equal(res.error_code, &"ERR_GAME_OVER", "R-025: 错误码必须为 ERR_GAME_OVER")
