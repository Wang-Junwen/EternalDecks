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
	var state = engine.initialize_stage_a(12345)
	
	# 确保凤凰苏醒且诅咒激活
	var phoenix = state.get_eternal(&"ET_PHOENIX")
	phoenix.awaken()
	assert_true(phoenix.is_curse_active(), "凤凰诅咒初始应处于激活状态")
	
	# 魔像 0 合成宝石，不指定 target_curse（传空 StringName）
	var player0 = state.get_player(0)
	var ing1 = player0.hand_cards[0]
	var ing2 = player0.hand_cards[1]
	
	var cmd = CraftJewelCommand.new(0, RuleEngine.RECIPE_BASIC_2, [ing1, ing2], &"")
	var res = engine.turn_manager.execute_action(cmd)
	
	assert_true(res.is_valid, "未指定供奉目标时合成宝石应自动通过校验并执行")
	assert_false(phoenix.is_curse_active(), "凤凰的诅咒应被自动消歧机制供奉并解咒")
	assert_equal(phoenix.status, EternalState.Status.PURIFIED, "凤凰状态应变为 PURIFIED")

func test_recipe_1_5_9_star_reward() -> void:
	print("  >>> 子测试: 配方8 (1・5・9 奇迹合成) 直接获得黄金星星")
	
	var engine = GameEngine.new()
	var state = engine.initialize_stage_a(12345)
	
	var initial_stars = state.resources.star_count
	
	# 构造 1/5/9 合成命令
	var player0 = state.get_player(0)
	var ing = [player0.hand_cards[0], player0.hand_cards[1]]
	var cmd = CraftJewelCommand.new(0, &"RECIPE_1_5_9", ing, &"")
	
	var event_queue = EventQueue.new()
	var ok = JewelResolver.resolve(state, cmd, event_queue)
	assert_true(ok, "JewelResolver 应当成功解析 RECIPE_1_5_9")
	assert_equal(state.resources.star_count, initial_stars + 1, "执行 1/5/9 合成后必须额外奖励 1 颗黄金星星")

func test_stage_a_victory_at_four_stars() -> void:
	print("  >>> 子测试: 集齐任意 4 颗黄金星星立即判定胜利")
	
	var engine = GameEngine.new()
	var state = engine.initialize_stage_a(12345)
	
	state.resources.star_count = 3
	assert_false(ObjectiveTracker.check_victory(state), "3 颗星时不应触发胜利")
	assert_false(state.is_victory, "is_victory 此时应为 false")
	
	state.resources.gain_star(1)
	assert_equal(state.resources.star_count, 4, "星星数量达到 4")
	assert_true(ObjectiveTracker.check_victory(state), "达成 4 颗星时必须立即判定胜利")
	assert_true(state.is_victory, "is_victory 此时必须为 true")
	assert_true(state.is_game_over, "is_game_over 此时必须为 true")
