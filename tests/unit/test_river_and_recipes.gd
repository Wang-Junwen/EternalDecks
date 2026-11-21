# 宝石配方与河流满溢测试套件 (覆盖 R-014, R-016 ~ R-018)
extends "res://tests/framework/test_case.gd"

func _init() -> void:
	super("Task 3.3 宝石配方与河流满溢测试")

func run_tests() -> void:
	test_craft_jewel_recipe_basic_2()
	test_craft_jewel_recipe_color_3_and_heart_refresh()
	test_craft_jewel_validation_errors()
	test_jewel_cap_constraint()
	test_play_card_to_river()
	test_river_bonus_trigger_and_sweep()

func _setup_engine(seed_val: int = 54321) -> GameEngine:
	var engine = GameEngine.new()
	engine.initialize_stage_a(seed_val)
	return engine

func _create_card(state: GameState, seat_id: int, card_id: StringName, num: int, col: CardDefinition.CardColor) -> CardInstance:
	var def = CardDefinition.new()
	def.card_id = card_id
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	def.card_type = CardDefinition.CardType.NUMBER
	var inst = state.create_card_instance(def, seat_id)
	if seat_id >= 0:
		CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

# R-014: 配方 1 (基础 2 张牌制宝)
func test_craft_jewel_recipe_basic_2() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id
	var player = state.get_player(active_seat)

	var c1 = player.hand[0]
	var c2 = player.hand[1]
	var jewels_before = state.resources.jewel_count

	var cmd = CraftJewelCommand.new(active_seat, RuleEngine.RECIPE_BASIC_2, [c1, c2])
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "R-014: 执行基础配方 1 应成功: %s" % res.error_message)

	# 验证宝石数量 +1
	assert_equal(state.resources.jewel_count, jewels_before + 1, "R-014: 宝石数量应增加 1")

	# 验证材料牌原子移入河流
	assert_true(state.river_cards.has(c1), "R-014: 材料卡牌 1 应进入河流")
	assert_true(state.river_cards.has(c2), "R-014: 材料卡牌 2 应进入河流")
	assert_false(player.hand.has(c1), "R-014: 材料卡牌 1 已离开原魔像手牌")

	# 状态不变量自检
	var inv = state.verify_state_invariants()
	assert_true(inv.is_valid, "制宝后状态不变量必须保持完整")

# R-014: 配方 2 (3 张不同颜色手牌制宝并恢复心心)
func test_craft_jewel_recipe_color_3_and_heart_refresh() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id
	var player = state.get_player(active_seat)

	# 先消耗 1 颗心心，以便测试恢复
	state.resources.spend_heart(1)
	assert_equal(state.resources.available_hearts, 1, "前置: 可用心心应为 1")
	assert_equal(state.resources.spent_hearts, 1, "前置: 已消耗心心应为 1")

	# 将原有手牌移至弃牌区以保持不变量
	var old_hand = player.hand.duplicate()
	for h_id in old_hand:
		CardZones.move_card(state, h_id, CardInstance.Zone.PLAYER_DISCARD, {"seat_id": active_seat})

	# 加入 3 张确认为不同颜色的牌 (红, 蓝, 绿)
	var c_red = _create_card(state, active_seat, &"C_REC2_RED", 1, CardDefinition.CardColor.RED)
	var c_blue = _create_card(state, active_seat, &"C_REC2_BLUE", 2, CardDefinition.CardColor.BLUE)
	var c_green = _create_card(state, active_seat, &"C_REC2_GREEN", 3, CardDefinition.CardColor.GREEN)

	var cmd = CraftJewelCommand.new(
		active_seat,
		RuleEngine.RECIPE_COLOR_3,
		[c_red.instance_id, c_blue.instance_id, c_green.instance_id]
	)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "R-014: 执行三色配方 2 应成功: %s" % res.error_message)

	# 验证宝石 +1
	assert_equal(state.resources.jewel_count, 1, "R-014: 宝石数量应增加 1")

	# 验证恢复 1 颗心心
	assert_equal(state.resources.available_hearts, 2, "R-014: 配方 2 应恢复 1 颗可用心心")
	assert_equal(state.resources.spent_hearts, 0, "R-014: 已消耗心心计数应减少至 0")

	# 验证 3 张材料全进入河流
	assert_true(state.river_cards.has(c_red.instance_id), "R-014: 材料红牌已入河")
	assert_true(state.river_cards.has(c_blue.instance_id), "R-014: 材料蓝牌已入河")
	assert_true(state.river_cards.has(c_green.instance_id), "R-014: 材料绿牌已入河")

# 配方校验异常分支拦截
func test_craft_jewel_validation_errors() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id
	var player = state.get_player(active_seat)

	var c1 = player.hand[0]
	var c2 = player.hand[1]

	# 1. 配方 1 选 1 张牌 -> ERR_RECIPE_MISMATCH
	var res_cnt1 = RuleEngine.validate_craft_jewel(state, active_seat, RuleEngine.RECIPE_BASIC_2, [c1])
	assert_false(res_cnt1.is_valid, "配方 1 仅选 1 张牌应被拦截")
	assert_equal(res_cnt1.error_code, &"ERR_RECIPE_MISMATCH", "错误码应为 ERR_RECIPE_MISMATCH")

	# 2. 配方材料包含重复卡牌 -> ERR_DUPLICATE_INGREDIENT
	var res_dup = RuleEngine.validate_craft_jewel(state, active_seat, RuleEngine.RECIPE_BASIC_2, [c1, c1])
	assert_false(res_dup.is_valid, "配方材料传入重复卡牌应被拦截")
	assert_equal(res_dup.error_code, &"ERR_DUPLICATE_INGREDIENT", "错误码应为 ERR_DUPLICATE_INGREDIENT")

	# 3. 材料不在手牌中 -> ERR_CARDS_NOT_IN_HAND
	var out_card = _create_card(state, (active_seat + 1) % 3, &"OUT_CARD", 1, CardDefinition.CardColor.RED)
	var res_not_hand = RuleEngine.validate_craft_jewel(state, active_seat, RuleEngine.RECIPE_BASIC_2, [c1, out_card.instance_id])
	assert_false(res_not_hand.is_valid, "包含非手牌材料应被拦截")
	assert_equal(res_not_hand.error_code, &"ERR_CARDS_NOT_IN_HAND", "错误码应为 ERR_CARDS_NOT_IN_HAND")

	# 4. 配方 2 颜色有重复 (红, 红, 蓝) -> ERR_RECIPE_MISMATCH
	var old_hand = player.hand.duplicate()
	for h_id in old_hand:
		CardZones.move_card(state, h_id, CardInstance.Zone.PLAYER_DISCARD, {"seat_id": active_seat})

	var cr1 = _create_card(state, active_seat, &"CR1", 1, CardDefinition.CardColor.RED)
	var cr2 = _create_card(state, active_seat, &"CR2", 2, CardDefinition.CardColor.RED)
	var cb = _create_card(state, active_seat, &"CB", 3, CardDefinition.CardColor.BLUE)
	var res_same_color = RuleEngine.validate_craft_jewel(
		state, active_seat, RuleEngine.RECIPE_COLOR_3,
		[cr1.instance_id, cr2.instance_id, cb.instance_id]
	)
	assert_false(res_same_color.is_valid, "配方 2 颜色有重复应被拦截")
	assert_equal(res_same_color.error_code, &"ERR_RECIPE_MISMATCH", "错误码应为 ERR_RECIPE_MISMATCH")

# 宝石池上限测试 (上限 3 颗)
func test_jewel_cap_constraint() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id
	var player = state.get_player(active_seat)

	# 设为已拥有 3 颗宝石 (满池)
	state.resources.jewel_count = 3
	var c1 = player.hand[0]
	var c2 = player.hand[1]

	# 尝试直接合成，未指定供奉 -> 拦截 ERR_JEWEL_CAP_REACHED
	var res_cap = RuleEngine.validate_craft_jewel(state, active_seat, RuleEngine.RECIPE_BASIC_2, [c1, c2])
	assert_false(res_cap.is_valid, "宝石池已满且未指定供奉时合成应被拦截")
	assert_equal(res_cap.error_code, &"ERR_JEWEL_CAP_REACHED", "错误码应为 ERR_JEWEL_CAP_REACHED")

	# 若激活了凤凰诅咒，并指定立即供奉该诅咒 -> 允许合成并立即消耗
	var phoenix = state.get_eternal(&"ET_PHOENIX")
	phoenix.awaken()
	var res_appease = RuleEngine.validate_craft_jewel(
		state, active_seat, RuleEngine.RECIPE_BASIC_2, [c1, c2], &"CURSE_PHOENIX_EVEN"
	)
	assert_true(res_appease.is_valid, "满宝石但指定供奉当前激活诅咒时合成应合法通过")

# R-016: 主动出牌到河流
func test_play_card_to_river() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id
	var player = state.get_player(active_seat)
	var card_to_river = player.hand[0]

	var cmd = PlayCardCommand.new(active_seat, card_to_river, PlayCardCommand.DestinationType.RIVER)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "R-016: 打牌入河应成功通过: %s" % res.error_message)
	assert_true(state.river_cards.has(card_to_river), "R-016: 卡牌已进入河流")

# R-017, R-018: 河流满溢与 River Bonus (>= 6 张)
func test_river_bonus_trigger_and_sweep() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id
	var player = state.get_player(active_seat)

	# 预先往河流填充 5 张牌
	for i in range(5):
		var dummy = _create_card(state, -1, StringName("DUMMY_RIVER_%d" % i), 1, CardDefinition.CardColor.RED)
		CardZones.move_card(state, dummy.instance_id, CardInstance.Zone.RIVER)

	assert_equal(state.river_cards.size(), 5, "前置: 河流中现有 5 张牌")
	assert_false(state.rare_river_deck.is_empty(), "前置: 稀有牌池必须有牌可发")

	var rare_card_expected = state.rare_river_deck[0]
	var trigger_card = player.hand[0]

	# 执行第 6 张打入河流
	var cmd = PlayCardCommand.new(active_seat, trigger_card, PlayCardCommand.DestinationType.RIVER)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "R-017: 打出第 6 张入河应成功: %s" % res.error_message)

	# R-018: 验证河流卡牌被清空并移入 Vortex
	assert_equal(state.river_cards.size(), 0, "R-018: River Bonus 触发后河流卡牌数必须清零")
	assert_true(state.vortex_cards.has(trigger_card), "R-018: 打出的卡牌已移入弃牌漩涡 (Vortex)")
	assert_equal(state.vortex_cards.size(), 6, "R-018: 漩涡中应包含清空的全部 6 张卡牌")

	# R-018: 验证操作席位获得了稀有牌
	assert_true(player.hand.has(rare_card_expected), "R-018: 操作魔像手牌中应已获得稀有牌")

	# 状态不变量验证
	var inv = state.verify_state_invariants()
	assert_true(inv.is_valid, "River Bonus 触发后状态不变量保持完整")
