# 永恒者唤醒与诅咒安抚测试套件 (覆盖 R-010 ~ R-013, R-015)
extends "res://tests/framework/test_case.gd"

func _init() -> void:
	super("Task 3.2 永恒者唤醒与诅咒安抚测试")

func run_tests() -> void:
	test_row_fill_awakens_eternal_and_grants_cards()
	test_phoenix_curse_blocks_even_numbers()
	test_medusa_curse_blocks_green_cards()
	test_appease_curse_with_jewel_clears_restriction()
	test_bug_001_all_curses_purified_grants_fourth_star_and_victory()
	test_bug_001_craft_command_appease_triggers_victory()

func _setup_engine(seed_val: int = 12345) -> GameEngine:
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
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

# R-010, R-011, R-012: 测试行填满唤醒永恒者、获得 8 张专属卡牌、星星 +1 与诅咒激活
func test_row_fill_awakens_eternal_and_grants_cards() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id
	var player = state.get_player(active_seat)

	var draw_pile_before = player.draw_pile.size()
	var stars_before = state.resources.star_count

	# 验证初始凤凰状态为 SLEEPING
	var phoenix = state.get_eternal(&"ET_PHOENIX")
	assert_not_null(phoenix, "R-010: 状态中必须存在 ET_PHOENIX")
	assert_equal(phoenix.status, EternalState.Status.SLEEPING, "R-010: 凤凰初始状态应为 SLEEPING")
	assert_equal(phoenix.exclusive_deck.size(), 8, "R-011: 凤凰专属牌库初始应有 8 张牌")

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
	assert_true(res.is_valid, "R-010: 放置第 4 张牌完成山脉行应成功: %s" % res.error_message)

	# 验证凤凰永恒者被唤醒
	assert_equal(phoenix.status, EternalState.Status.AWAKENED, "R-010: 填满行后凤凰状态应变为 AWAKENED")
	assert_true(state.is_curse_active(&"CURSE_PHOENIX_EVEN"), "R-012: 凤凰诅咒 CURSE_PHOENIX_EVEN 应已激活生效")
	assert_equal(state.resources.star_count, stars_before + 1, "R-010: 唤醒永恒者应获得 1 颗星星")

	# 验证专属牌库已从永恒者移入触发席位牌库
	assert_equal(phoenix.exclusive_deck.size(), 0, "R-011: 永恒者专属牌池中的牌应被提取完毕")
	assert_true(player.draw_pile.size() >= draw_pile_before + 7, "R-011: 触发席位牌库应新增洗入的 8 张专属卡牌 (扣除行动后可能的补牌)")

	# 校验状态不变量
	var inv = state.verify_state_invariants()
	assert_true(inv.is_valid, "唤醒及牌库洗入后状态不变量必须保持完整")

# R-013: 凤凰诅咒 (禁偶数)
func test_phoenix_curse_blocks_even_numbers() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id

	# 手动激活凤凰诅咒
	var phoenix = state.get_eternal(&"ET_PHOENIX")
	phoenix.awaken()
	assert_true(state.is_curse_active(&"CURSE_PHOENIX_EVEN"), "R-013: 前置确认凤凰诅咒已激活")

	# 准备手牌：一张偶数牌 (蓝 2) 和 一张奇数牌 (蓝 3)
	var even_card = _create_card(state, active_seat, &"EVEN_2", 2, CardDefinition.CardColor.BLUE)
	var odd_card = _create_card(state, active_seat, &"ODD_3", 3, CardDefinition.CardColor.BLUE)

	# 1. 尝试向场域放置偶数牌 -> 被拦截，错误码 ERR_CURSE_PHOENIX_EVEN
	var res_even_field = RuleEngine.validate_play_field(state, active_seat, even_card.instance_id, 2, 0)
	assert_false(res_even_field.is_valid, "R-013: 凤凰诅咒下向场域出偶数牌应被拦截")
	assert_equal(res_even_field.error_code, &"ERR_CURSE_PHOENIX_EVEN", "R-013: 错误码应为 ERR_CURSE_PHOENIX_EVEN")

	# 2. 尝试向场域放置奇数牌 -> 合法通过
	var res_odd_field = RuleEngine.validate_play_field(state, active_seat, odd_card.instance_id, 2, 0)
	assert_true(res_odd_field.is_valid, "R-013: 凤凰诅咒下向场域出奇数牌应合法通过")

	# 3. 尝试将偶数牌打入河流 -> 不受场域诅咒限制，合法通过
	var res_even_river = RuleEngine.validate_play_river(state, active_seat, even_card.instance_id)
	assert_true(res_even_river.is_valid, "R-013: 凤凰诅咒仅限制场域，打入河流应不受阻碍")

# 美杜莎诅咒 (禁绿色)
func test_medusa_curse_blocks_green_cards() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id

	# 手动激活美杜莎诅咒
	var medusa = state.get_eternal(&"ET_MEDUSA")
	medusa.awaken()
	assert_true(state.is_curse_active(&"CURSE_MEDUSA_GREEN"), "前置确认美杜莎诅咒已激活")

	# 准备手牌：绿色卡牌 (绿 3) 和 红色卡牌 (红 3)
	var green_card = _create_card(state, active_seat, &"GREEN_CARD", 3, CardDefinition.CardColor.GREEN)
	var red_card = _create_card(state, active_seat, &"RED_CARD", 3, CardDefinition.CardColor.RED)

	# 1. 尝试向场域放置绿色牌 -> 被拦截，错误码 ERR_CURSE_MEDUSA_GREEN
	var res_green = RuleEngine.validate_play_field(state, active_seat, green_card.instance_id, 2, 0)
	assert_false(res_green.is_valid, "美杜莎诅咒下向场域放置绿色卡牌应被拦截")
	assert_equal(res_green.error_code, &"ERR_CURSE_MEDUSA_GREEN", "错误码应为 ERR_CURSE_MEDUSA_GREEN")

	# 2. 尝试向场域放置红色牌 -> 合法通过
	var res_red = RuleEngine.validate_play_field(state, active_seat, red_card.instance_id, 2, 0)
	assert_true(res_red.is_valid, "美杜莎诅咒下向场域放置非绿色卡牌应合法通过")

	# 3. 绿色牌打入河流 -> 合法通过
	var res_green_river = RuleEngine.validate_play_river(state, active_seat, green_card.instance_id)
	assert_true(res_green_river.is_valid, "美杜莎诅咒仅限制场域，绿色牌打入河流应合法通过")

# R-015: 消耗宝石供奉诅咒后，诅咒变为 PURIFIED，禁令立刻解除
func test_appease_curse_with_jewel_clears_restriction() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id

	# 激活凤凰诅咒，并拥有 1 颗宝石
	var phoenix = state.get_eternal(&"ET_PHOENIX")
	phoenix.awaken()
	state.resources.jewel_count = 1

	var even_card = _create_card(state, active_seat, &"EVEN_APP_2", 2, CardDefinition.CardColor.BLUE)

	# 供奉前：偶数牌被拒
	var res_before = RuleEngine.validate_play_field(state, active_seat, even_card.instance_id, 2, 0)
	assert_false(res_before.is_valid, "R-015: 供奉前偶数牌应被拦截")

	# 执行供奉（净化永恒者）
	phoenix.purify()
	state.resources.spend_jewel(1)

	assert_equal(phoenix.status, EternalState.Status.PURIFIED, "R-015: 供奉后永恒者状态应为 PURIFIED")
	assert_false(state.is_curse_active(&"CURSE_PHOENIX_EVEN"), "R-015: 供奉后诅咒应从激活集合中移除")
	assert_equal(state.resources.jewel_count, 0, "R-015: 供奉应消耗 1 颗宝石")

	# 供奉后：偶数牌立即可以合法打入场域
	var res_after = RuleEngine.validate_play_field(state, active_seat, even_card.instance_id, 2, 0)
	assert_true(res_after.is_valid, "R-015: 诅咒净化后偶数牌应能立即合法打出")

# BUG-001 回归测试：通过 engine.appease_curse 逐个净化 3 个永恒者，最后 1 个净化触发第 4 颗星与胜利
func test_bug_001_all_curses_purified_grants_fourth_star_and_victory() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()

	var phoenix = state.get_eternal(&"ET_PHOENIX")
	var skeleton = state.get_eternal(&"ET_SKELETON")
	var medusa = state.get_eternal(&"ET_MEDUSA")

	# 模拟 3 位永恒者全部唤醒且获得 3 颗星
	phoenix.awaken()
	skeleton.awaken()
	medusa.awaken()
	state.resources.star_count = 3
	state.resources.jewel_count = 3

	assert_equal(state.resources.star_count, 3, "BUG-001: 前置星星数应为 3")
	assert_false(state.is_victory, "BUG-001: 3 颗星时不应判定胜利")
	assert_false(state.is_game_over, "BUG-001: 3 颗星时游戏不应结束")

	# 1. 净化第 1 位 (Phoenix)
	var ok1 = engine.appease_curse(&"ET_PHOENIX")
	assert_true(ok1, "BUG-001: 净化凤凰应成功")
	assert_equal(phoenix.status, EternalState.Status.PURIFIED, "BUG-001: 凤凰状态应为 PURIFIED")
	assert_equal(state.resources.jewel_count, 2, "BUG-001: 消耗 1 颗宝石剩余 2 颗")
	assert_equal(state.resources.star_count, 3, "BUG-001: 净化第 1 位永恒者后星星数仍为 3")
	assert_false(state.is_victory, "BUG-001: 未全净化时不应判定胜利")

	# 2. 净化第 2 位 (Skeleton)
	var ok2 = engine.appease_curse(&"ET_SKELETON")
	assert_true(ok2, "BUG-001: 净化骷髅应成功")
	assert_equal(skeleton.status, EternalState.Status.PURIFIED, "BUG-001: 骷髅状态应为 PURIFIED")
	assert_equal(state.resources.jewel_count, 1, "BUG-001: 消耗 1 颗宝石剩余 1 颗")
	assert_equal(state.resources.star_count, 3, "BUG-001: 净化第 2 位永恒者后星星数仍为 3")
	assert_false(state.is_victory, "BUG-001: 未全净化时不应判定胜利")

	# 3. 净化第 3 位 (Medusa) - 触发全净化里程碑
	var ok3 = engine.appease_curse(&"ET_MEDUSA")
	assert_true(ok3, "BUG-001: 净化美杜莎应成功")
	assert_equal(medusa.status, EternalState.Status.PURIFIED, "BUG-001: 美杜莎状态应为 PURIFIED")
	assert_equal(state.resources.jewel_count, 0, "BUG-001: 消耗 1 颗宝石剩余 0 颗")
	assert_equal(state.resources.star_count, 4, "BUG-001: 3 位永恒者全部净化必须派发第 4 颗星！")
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

	# 模拟 3 位永恒者已唤醒，前两位已净化
	phoenix.awaken()
	phoenix.purify()
	skeleton.awaken()
	skeleton.purify()
	medusa.awaken() # 美杜莎仍为唤醒状态 (诅咒生效)

	state.resources.star_count = 3
	state.resources.jewel_count = 0 # 宝石池为 0

	# 准备两张手牌用于合成
	var c1 = player.hand[0]
	var c2 = player.hand[1]

	# 提交制作宝石命令并直接供奉美杜莎诅咒
	var cmd = CraftJewelCommand.new(
		active_seat,
		RuleEngine.RECIPE_BASIC_2,
		[c1, c2],
		&"CURSE_MEDUSA_GREEN"
	)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "BUG-001: 制作宝石附带供奉最后一个诅咒应成功: %s" % res.error_message)

	# 验证美杜莎已净化、星星变为 4、判定胜利
	assert_equal(medusa.status, EternalState.Status.PURIFIED, "BUG-001: 美杜莎应已被净化")
	assert_equal(state.resources.star_count, 4, "BUG-001: 制作宝石并供奉最后诅咒后应获得第 4 颗星")
	assert_true(state.is_victory, "BUG-001: 达成 4 星必须立即胜利")
	assert_true(state.is_game_over, "BUG-001: 游戏应已结束")
