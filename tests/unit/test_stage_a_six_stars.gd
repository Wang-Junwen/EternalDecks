# Stage A 6 颗黄金星星与宝石消歧专项测试套件
class_name TestStageASixStars
extends TestCase

func _init() -> void:
	super._init("Stage A 6 颗星星与消歧测试")

func run_tests() -> void:
	test_gem_auto_disambiguation_purify()
	test_recipe_1_5_9_star_reward()
	test_stage_a_victory_at_four_stars()

func test_gem_auto_disambiguation_purify() -> void:
	print("  >>> 子测试: 宝石供奉目标自动消歧 (默认覆盖首个未解咒永恒者)")
	
	var engine = GameEngine.new()
	var state = engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 12345)
	
	# 确保凤凰苏醒且入驻神殿，诅咒激活
	var phoenix = state.get_eternal(&"ET_PHOENIX")
	phoenix.status = EternalState.Status.REVIVED
	if not state.revival_shrine.has(&"ET_PHOENIX"):
		state.revival_shrine.append(&"ET_PHOENIX")
	assert_true(phoenix.is_curse_active(), "凤凰诅咒初始应处于激活状态")
	
	# 魔像 0 合成宝石，不指定 target_shrine_slot (默认 -1 自动消歧)
	var player0 = state.get_player(0)
	var ing1 = player0.hand[0]
	var ing2 = player0.hand[1]
	
	var cmd = CraftJewelCommand.new(0, RuleEngine.RECIPE_BASIC_2, [ing1, ing2], -1)
	var res = engine.turn_manager.execute_action(cmd)
	
	assert_true(res.is_valid, "未指定供奉目标时合成宝石应自动通过校验并执行")
	assert_false(phoenix.is_curse_active(), "凤凰的诅咒应被自动消歧机制供奉并解咒")
	assert_equal(phoenix.status, EternalState.Status.PURIFIED, "凤凰状态应变为 PURIFIED")

func test_recipe_1_5_9_star_reward() -> void:
	print("  >>> 子测试: 配方8 (1・5・9 奇迹合成) 直接获得黄金星星")
	
	var engine = GameEngine.new()
	var state = engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 12345)
	
	# 前置硬约束: 神殿中必须有待供奉神明
	var phoenix = state.get_eternal(&"ET_PHOENIX")
	phoenix.status = EternalState.Status.REVIVED
	state.revival_shrine.append(&"ET_PHOENIX")

	var initial_stars = state.resources.star_count
	var player0 = state.get_player(0)

	# 清空手牌并加入 1, 5, 9 三张牌
	for cid in player0.hand.duplicate():
		CardZones.move_card(state, cid, CardInstance.Zone.PLAYER_DISCARD, {"seat_id": 0})

	var def1 = CardDefinition.new()
	def1.card_id = &"CARD_TEST_1"
	def1.number_value = 1
	def1.primary_color = CardDefinition.CardColor.RED
	var c1 = state.create_card_instance(def1, 0)
	CardZones.move_card(state, c1.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})

	var def5 = CardDefinition.new()
	def5.card_id = &"CARD_TEST_5"
	def5.number_value = 5
	def5.primary_color = CardDefinition.CardColor.BLUE
	var c5 = state.create_card_instance(def5, 0)
	CardZones.move_card(state, c5.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})

	var def9 = CardDefinition.new()
	def9.card_id = &"CARD_TEST_9"
	def9.number_value = 9
	def9.primary_color = CardDefinition.CardColor.GREEN
	var c9 = state.create_card_instance(def9, 0)
	CardZones.move_card(state, c9.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})

	var cmd = CraftJewelCommand.new(0, RuleEngine.RECIPE_8, [c1.instance_id, c5.instance_id, c9.instance_id], -1)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "配方 8 执行命令应成功通过: %s" % res.error_message)
	assert_equal(state.resources.star_count, initial_stars + 1, "执行 1/5/9 合成后必须额外奖励 1 颗黄金星星")
	assert_true(state.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_4), "黄金星 4 应已标记为达成")

func test_stage_a_victory_at_four_stars() -> void:
	print("  >>> 子测试: 集齐任意 4 颗黄金星星立即判定胜利")
	
	var engine = GameEngine.new()
	var state = engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 12345)
	
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_1)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_2)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_3)
	assert_equal(state.resources.star_count, 3, "前置应为 3 颗星")
	assert_false(ObjectiveTracker.check_victory(state), "3 颗星时不应触发胜利")
	assert_false(state.is_victory, "is_victory 此时应为 false")
	
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_4)
	assert_equal(state.resources.star_count, 4, "星星数量达到 4")
	assert_true(ObjectiveTracker.check_victory(state), "达成 4 颗星时必须立即判定胜利")
	assert_true(state.is_victory, "is_victory 此时必须为 true")
	assert_true(state.is_game_over, "is_game_over 此时必须为 true")
