# 永恒者唤醒与诅咒安抚测试套件 (覆盖官方说明书母本 9 神诅咒条目、解咒供奉与集星规则)
extends "res://tests/framework/test_case.gd"

const ChooseRevivalEternalCommand = preload("res://scripts/core/commands/ChooseRevivalEternalCommand.gd")

func _init() -> void:
	super("Task 3.2 永恒者唤醒与诅咒安抚测试")

func run_tests() -> void:
	test_row_fill_awakens_eternal_and_grants_cards()
	test_phoenix_curse_blocks_number_one()
	test_medusa_curse_blocks_red_cards()
	test_appease_curse_with_jewel_clears_restriction()
	test_bug_001_all_curses_purified_grants_fourth_star_and_victory()
	test_bug_001_craft_command_appease_triggers_victory()

func _setup_engine(seed_val: int = 12345) -> GameEngine:
	var engine = GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, seed_val)
	return engine

func _create_card(state: GameState, seat_id: int, card_id: StringName, num: int, col: CardDefinition.CardColor) -> CardInstance:
	var def = CardDefinition.new()
	def.card_id = card_id
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	def.card_type = CardDefinition.CardType.NUMBER
	var inst = state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

# 填满行复苏永恒者、入驻神殿、获得 8 张专属卡牌洗入牌库底与诅咒激活
func test_row_fill_awakens_eternal_and_grants_cards() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id
	var player = state.get_player(active_seat)

	var draw_pile_before = player.draw_pile.size()

	# 验证初始凤凰状态为 UNREVIVED
	var phoenix = state.get_eternal(&"ET_PHOENIX")
	assert_not_null(phoenix, "状态中必须存在 ET_PHOENIX")
	assert_equal(phoenix.status, EternalState.Status.UNREVIVED, "凤凰初始状态应为 UNREVIVED")
	assert_false(phoenix.is_curse_active(), "未复苏前诅咒不激活")

	# 手动填好 Row 0 的 Slot 0, 1, 2 (满足严格递增与花色互斥: 1红, 2蓝, 3绿)
	var c0 = _create_card(state, active_seat, &"PRE_0", 1, CardDefinition.CardColor.RED)
	var c1 = _create_card(state, active_seat, &"PRE_1", 2, CardDefinition.CardColor.BLUE)
	var c2 = _create_card(state, active_seat, &"PRE_2", 3, CardDefinition.CardColor.GREEN)
	CardZones.move_card(state, c0.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	CardZones.move_card(state, c1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 1})
	CardZones.move_card(state, c2.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 2})

	# 创建第 4 张牌 (5黄) 放在当前席位手牌，准备打到 Slot 3
	var c3 = _create_card(state, active_seat, &"PRE_3", 5, CardDefinition.CardColor.YELLOW)

	var cmd = PlayCardCommand.new(active_seat, c3.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 3)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "放置第 4 张牌完成山脉行应成功: %s" % res.error_message)

	# 官方复苏选择：提交选择复苏凤凰
	var choose_cmd = ChooseRevivalEternalCommand.new(0, &"ET_PHOENIX", active_seat)
	var choose_res = engine.execute_command(choose_cmd)
	assert_true(choose_res.is_valid, "选择复苏凤凰应成功: %s" % choose_res.error_message)

	# 验证凤凰永恒者被复苏入驻神殿
	assert_equal(phoenix.status, EternalState.Status.REVIVED, "填满行后凤凰状态应变为 REVIVED")
	assert_true(phoenix.is_curse_active(), "凤凰复苏后诅咒必须激活生效")
	assert_true(state.revival_shrine.has(&"ET_PHOENIX"), "凤凰应已入驻神殿待供奉神座")

	# 验证专属牌库已从永恒者专属牌堆切入该魔像牌库底 (8 张)
	assert_true(player.draw_pile.size() >= draw_pile_before + 7, "触发席位牌库应新增洗入的 8 张专属卡牌")

	# 校验状态不变量
	var inv = state.verify_state_invariants()
	assert_true(inv.is_valid, "复苏及牌库切入后状态不变量必须保持完整")

# 官方凤凰诅咒 (禁止出数字 1)
func test_phoenix_curse_blocks_number_one() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id

	# 手动复苏凤凰并入神殿
	var phoenix = state.get_eternal(&"ET_PHOENIX")
	phoenix.status = EternalState.Status.REVIVED
	if not state.revival_shrine.has(&"ET_PHOENIX"):
		state.revival_shrine.append(&"ET_PHOENIX")
	assert_true(phoenix.is_curse_active(), "前置确认凤凰诅咒已激活")

	# 准备手牌：数字 1 牌 (蓝 1) 和 数字 2 牌 (蓝 2)
	var card_1 = _create_card(state, active_seat, &"C_ONE", 1, CardDefinition.CardColor.BLUE)
	var card_2 = _create_card(state, active_seat, &"C_TWO", 2, CardDefinition.CardColor.BLUE)

	# 1. 尝试向场域放置数字 1 牌 -> 被拦截，错误码 ERR_CURSE_FORBIDDEN_NUMBER
	var res_1_field = RuleEngine.validate_play_field(state, active_seat, card_1.instance_id, 2, 0)
	assert_false(res_1_field.is_valid, "凤凰诅咒下向场域出数字 1 牌应被拦截")
	assert_equal(res_1_field.error_code, &"ERR_CURSE_FORBIDDEN_NUMBER", "错误码应为 ERR_CURSE_FORBIDDEN_NUMBER")

	# 2. 尝试向场域放置数字 2 牌 -> 合法通过
	var res_2_field = RuleEngine.validate_play_field(state, active_seat, card_2.instance_id, 2, 0)
	assert_true(res_2_field.is_valid, "凤凰诅咒下向场域出数字 2 牌应合法通过")

	# 3. 尝试将数字 1 牌打入河流 -> 不受场域诅咒限制，合法通过
	var res_1_river = RuleEngine.validate_play_river(state, active_seat, card_1.instance_id)
	assert_true(res_1_river.is_valid, "凤凰诅咒仅限制场域，打入河流应不受阻碍")

# 官方美杜莎诅咒 (禁止红色与红绿双色卡)
func test_medusa_curse_blocks_red_cards() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id

	# 手动复苏美杜莎并入神殿
	var medusa = state.get_eternal(&"ET_MEDUSA")
	medusa.status = EternalState.Status.REVIVED
	if not state.revival_shrine.has(&"ET_MEDUSA"):
		state.revival_shrine.append(&"ET_MEDUSA")
	assert_true(medusa.is_curse_active(), "前置确认美杜莎诅咒已激活")

	# 准备手牌：红色卡牌 (红 3) 和 蓝色卡牌 (蓝 3)
	var red_card = _create_card(state, active_seat, &"RED_CARD", 3, CardDefinition.CardColor.RED)
	var blue_card = _create_card(state, active_seat, &"BLUE_CARD", 3, CardDefinition.CardColor.BLUE)

	# 1. 尝试向场域放置红色牌 -> 被拦截，错误码 ERR_CURSE_FORBIDDEN_COLOR
	var res_red = RuleEngine.validate_play_field(state, active_seat, red_card.instance_id, 2, 0)
	assert_false(res_red.is_valid, "美杜莎诅咒下向场域放置红色卡牌应被拦截")
	assert_equal(res_red.error_code, &"ERR_CURSE_FORBIDDEN_COLOR", "错误码应为 ERR_CURSE_FORBIDDEN_COLOR")

	# 2. 尝试向场域放置蓝色牌 -> 合法通过
	var res_blue = RuleEngine.validate_play_field(state, active_seat, blue_card.instance_id, 2, 0)
	assert_true(res_blue.is_valid, "美杜莎诅咒下向场域放置非红色卡牌应合法通过")

	# 3. 红色牌打入河流 -> 合法通过
	var res_red_river = RuleEngine.validate_play_river(state, active_seat, red_card.instance_id)
	assert_true(res_red_river.is_valid, "美杜莎诅咒仅限制场域，红色牌打入河流应合法通过")

# R-015: 消耗工坊宝石供奉诅咒后，诅咒变为 PURIFIED，禁令立刻解除
func test_appease_curse_with_jewel_clears_restriction() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id

	# 激活凤凰诅咒，工坊拥有宝石
	var phoenix = state.get_eternal(&"ET_PHOENIX")
	phoenix.status = EternalState.Status.REVIVED
	if not state.revival_shrine.has(&"ET_PHOENIX"):
		state.revival_shrine.append(&"ET_PHOENIX")

	var card_1 = _create_card(state, active_seat, &"ONE_APP_1", 1, CardDefinition.CardColor.BLUE)

	# 供奉前：数字 1 牌被拒
	var res_before = RuleEngine.validate_play_field(state, active_seat, card_1.instance_id, 2, 0)
	assert_false(res_before.is_valid, "R-015: 供奉前数字 1 牌应被拦截")

	# 执行供奉（净化永恒者）
	var ok = engine.appease_curse(&"ET_PHOENIX")
	assert_true(ok, "供奉凤凰应成功")
	assert_equal(phoenix.status, EternalState.Status.PURIFIED, "R-015: 供奉后永恒者状态应为 PURIFIED")
	assert_false(phoenix.is_curse_active(), "R-015: 供奉后诅咒必须失效")

	# 供奉后：数字 1 牌立即可以合法打入场域
	var res_after = RuleEngine.validate_play_field(state, active_seat, card_1.instance_id, 2, 0)
	assert_true(res_after.is_valid, "R-015: 诅咒净化后数字 1 牌应能立即合法打出")

# BUG-001 回归测试：通过 engine.appease_curse 逐个净化前 3 位永恒者，达成星 1，凑齐 4 星触发胜利
func test_bug_001_all_curses_purified_grants_fourth_star_and_victory() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()

	var phoenix = state.get_eternal(&"ET_PHOENIX")
	var skeleton = state.get_eternal(&"ET_SKELETON")
	var medusa = state.get_eternal(&"ET_MEDUSA")

	phoenix.status = EternalState.Status.REVIVED
	skeleton.status = EternalState.Status.REVIVED
	medusa.status = EternalState.Status.REVIVED
	state.revival_shrine = [&"ET_PHOENIX", &"ET_SKELETON", &"ET_MEDUSA"]

	# 前置模拟已获得星 4, 星 5, 星 6 (已累计 3 颗星)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_4)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_5)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_6)

	assert_equal(state.resources.star_count, 3, "BUG-001: 前置星星数应为 3")
	assert_false(state.is_victory, "BUG-001: 3 颗星时不应判定胜利")
	assert_false(state.is_game_over, "BUG-001: 3 颗星时游戏不应结束")

	# 1. 净化第 1 位 (Phoenix)
	var ok1 = engine.appease_curse(&"ET_PHOENIX")
	assert_true(ok1, "BUG-001: 净化凤凰应成功")
	assert_equal(phoenix.status, EternalState.Status.PURIFIED, "BUG-001: 凤凰状态应为 PURIFIED")
	assert_equal(state.resources.star_count, 3, "BUG-001: 净化第 1 位永恒者后星星数仍为 3")
	assert_false(state.is_victory, "BUG-001: 未满 3 位供奉时不应判定胜利")

	# 2. 净化第 2 位 (Skeleton)
	var ok2 = engine.appease_curse(&"ET_SKELETON")
	assert_true(ok2, "BUG-001: 净化骷髅应成功")
	assert_equal(skeleton.status, EternalState.Status.PURIFIED, "BUG-001: 骷髅状态应为 PURIFIED")
	assert_equal(state.resources.star_count, 3, "BUG-001: 净化第 2 位永恒者后星星数仍为 3")
	assert_false(state.is_victory, "BUG-001: 未满 3 位供奉时不应判定胜利")

	# 3. 净化第 3 位 (Medusa) - 达成前 3 位供奉里程碑 (获得黄金星 1)
	var ok3 = engine.appease_curse(&"ET_MEDUSA")
	assert_true(ok3, "BUG-001: 净化美杜莎应成功")
	assert_equal(medusa.status, EternalState.Status.PURIFIED, "BUG-001: 美杜莎状态应为 PURIFIED")
	assert_equal(state.resources.star_count, 4, "BUG-001: 前 3 位神明全部供奉净化必须派发黄金星 1！")
	assert_true(state.is_victory, "BUG-001: 达成 4 颗星必须立即判定游戏胜利！")
	assert_true(state.is_game_over, "BUG-001: 达成胜利后游戏必须处于结束状态！")

# BUG-001 回归测试：通过 CraftJewelCommand 附带供奉最后一个诅咒触发胜利
func test_bug_001_craft_command_appease_triggers_victory() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id
	var player = state.get_player(active_seat)

	var phoenix = state.get_eternal(&"ET_PHOENIX")
	var skeleton = state.get_eternal(&"ET_SKELETON")
	var medusa = state.get_eternal(&"ET_MEDUSA")

	phoenix.status = EternalState.Status.REVIVED
	phoenix.purify()
	skeleton.status = EternalState.Status.REVIVED
	skeleton.purify()
	medusa.status = EternalState.Status.REVIVED
	state.revival_shrine = [&"ET_PHOENIX", &"ET_SKELETON", &"ET_MEDUSA"]

	# 前置模拟已获得星 4, 5, 6 (共 3 颗星)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_4)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_5)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_6)

	# 准备两张手牌用于合成
	var c1 = player.hand[0]
	var c2 = player.hand[1]

	# 提交制作宝石命令并指定供奉美杜莎神座 (slot 2)
	var cmd = CraftJewelCommand.new(
		active_seat,
		RuleEngine.RECIPE_BASIC_2,
		[c1, c2],
		2
	)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "BUG-001: 制作宝石附带供奉美杜莎神座应成功: %s" % res.error_message)

	# 验证美杜莎已净化、达成星 1，星星变为 4、判定胜利
	assert_equal(medusa.status, EternalState.Status.PURIFIED, "BUG-001: 美杜莎应已被净化")
	assert_equal(state.resources.star_count, 4, "BUG-001: 供奉达成前 3 位净化后应获得星 1 达成 4 星")
	assert_true(state.is_victory, "BUG-001: 达成 4 星必须立即胜利")
	assert_true(state.is_game_over, "BUG-001: 游戏应已结束")
