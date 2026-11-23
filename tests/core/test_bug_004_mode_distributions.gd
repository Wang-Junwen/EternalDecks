# BUG-004 与 CF-01~04 差异化分发与兼容性回归测试套件
class_name TestBug004ModeDistributions
extends TestCase

const StageRunConfig = preload("res://scripts/core/models/StageRunConfig.gd")
const GameEngine = preload("res://scripts/core/engine/GameEngine.gd")
const GameState = preload("res://scripts/core/models/GameState.gd")
const CardInstance = preload("res://scripts/core/models/CardInstance.gd")
const CardDefinition = preload("res://scripts/core/models/CardDefinition.gd")
const EternalState = preload("res://scripts/core/models/EternalState.gd")
const UseInsightCommand = preload("res://scripts/core/commands/UseInsightCommand.gd")

func _init() -> void:
	super._init("BUG-004 模式分发与兼容性回归测试")

func run_tests() -> void:
	test_solo_golems_distribution()
	test_multiplayer_2p_seven_cards_distribution()
	test_multiplayer_3p_six_jewels_distribution()
	test_multiplayer_4p_standard_distribution()
	test_backward_compatibility_cf01_to_cf04()
	test_initialize_stage_a_legacy_overloads()

func test_solo_golems_distribution() -> void:
	print("  >>> 子测试: 单人魔像模式初始分发 (SOLO_GOLEMS)")
	var engine = GameEngine.new()
	var config = StageRunConfig.create_solo_golems("STAGE_A")
	engine.initialize_stage_a(config, 42)
	var state = engine.game_state

	assert_equal(state.player_count, 3, "单人魔像模式席位应为 3 (α, β, γ)")
	assert_equal(state.resources.jewel_count, 6, "单人魔像模式必须使用 3人版宝石板块 (6 颗宝石)")
	
	# 主魔像 (Seat 0): 起手 3 张，牌库 2 张，总计 5 张
	var p0 = state.get_player(0)
	assert_equal(p0.get_hand_size(), 3, "魔像 α 起手手牌数应为 3")
	assert_equal(p0.draw_pile.size(), 2, "魔像 α 牌库剩余张数应为 2")
	assert_equal(p0.insight_tokens, 2, "魔像 α 初始沟通圆片应为 2")

	# 次要魔像 (Seat 1, Seat 2): 起手各 2 张，牌库各 3 张，总计 5 张
	var p1 = state.get_player(1)
	assert_equal(p1.get_hand_size(), 2, "魔像 β 起手手牌数应为 2")
	assert_equal(p1.draw_pile.size(), 3, "魔像 β 牌库剩余张数应为 3")
	assert_equal(p1.insight_tokens, 2, "魔像 β 初始沟通圆片应为 2")

	var p2 = state.get_player(2)
	assert_equal(p2.get_hand_size(), 2, "魔像 γ 起手手牌数应为 2")
	assert_equal(p2.draw_pile.size(), 3, "魔像 γ 牌库剩余张数应为 3")
	assert_equal(p2.insight_tokens, 2, "魔像 γ 初始沟通圆片应为 2")

	# 验证圆片抓牌逻辑
	var cmd = UseInsightCommand.new(0)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "魔像 α 沟通圆片免费抓牌应成功")
	assert_equal(p0.insight_tokens, 1, "魔像 α 沟通圆片应消耗为 1")
	assert_equal(p0.get_hand_size(), 4, "魔像 α 抓牌后手牌数应为 4")
	assert_equal(p0.draw_pile.size(), 1, "魔像 α 抓牌后牌库剩余应为 1")

	# 验证状态不变量
	assert_true(state.verify_state_invariants().is_valid, "单人魔像模式必须满足卡牌唯一容器状态不变量")

func test_multiplayer_2p_seven_cards_distribution() -> void:
	print("  >>> 子测试: 2人局 7张牌库特殊分发与状态不变量 (2P)")
	var engine = GameEngine.new()
	var config = StageRunConfig.create_multiplayer(2, "STAGE_A")
	engine.initialize_stage_a(config, 100)
	var state = engine.game_state

	assert_equal(state.player_count, 2, "2人局玩家数应为 2")
	assert_equal(state.resources.jewel_count, 8, "2人局使用标准版宝石板块 (8 颗宝石)")

	for i in range(2):
		var p = state.get_player(i)
		assert_equal(p.get_hand_size(), 3, "2人局玩家 %d 起手手牌数应为 3" % i)
		assert_equal(p.draw_pile.size(), 4, "2人局玩家 %d 牌库剩余张数应为 4 (总牌库 7 张 - 起手 3 张)" % i)
		assert_equal(p.discard_pile.size(), 0, "2人局玩家 %d 弃牌堆初始应为 0" % i)
		# 验证未被选中的 3 张多余卡牌没有被错误实例化或悬空
		var total_player_cards = p.hand.size() + p.draw_pile.size()
		assert_equal(total_player_cards, 7, "2人局玩家 %d 名下活跃卡牌总数必须严格等于 7" % i)

	assert_true(state.verify_state_invariants().is_valid, "2人局必须满足卡牌唯一容器状态不变量")

func test_multiplayer_3p_six_jewels_distribution() -> void:
	print("  >>> 子测试: 3人局 6颗宝石板块与分发 (3P)")
	var engine = GameEngine.new()
	var config = StageRunConfig.create_multiplayer(3, "STAGE_A")
	engine.initialize_stage_a(config, 200)
	var state = engine.game_state

	assert_equal(state.player_count, 3, "3人局玩家数应为 3")
	assert_equal(state.resources.jewel_count, 6, "3人局必须使用 3人版宝石板块 (6 颗宝石防摸空)")

	for i in range(3):
		var p = state.get_player(i)
		assert_equal(p.get_hand_size(), 3, "3人局玩家 %d 起手手牌数应为 3" % i)
		assert_equal(p.draw_pile.size(), 2, "3人局玩家 %d 牌库剩余张数应为 2 (总牌库 5 张 - 起手 3 张)" % i)
		var total_player_cards = p.hand.size() + p.draw_pile.size()
		assert_equal(total_player_cards, 5, "3人局玩家 %d 名下活跃卡牌总数必须严格等于 5" % i)

	assert_true(state.verify_state_invariants().is_valid, "3人局必须满足卡牌唯一容器状态不变量")

func test_multiplayer_4p_standard_distribution() -> void:
	print("  >>> 子测试: 4人局标准分发 (4P)")
	var engine = GameEngine.new()
	var config = StageRunConfig.create_multiplayer(4, "STAGE_A")
	engine.initialize_stage_a(config, 300)
	var state = engine.game_state

	assert_equal(state.player_count, 4, "4人局玩家数应为 4")
	assert_equal(state.resources.jewel_count, 8, "4人局使用标准版宝石板块 (8 颗宝石)")

	for i in range(4):
		var p = state.get_player(i)
		assert_equal(p.get_hand_size(), 3, "4人局玩家 %d 起手手牌数应为 3" % i)
		assert_equal(p.draw_pile.size(), 2, "4人局玩家 %d 牌库剩余张数应为 2 (总牌库 5 张 - 起手 3 张)" % i)
		var total_player_cards = p.hand.size() + p.draw_pile.size()
		assert_equal(total_player_cards, 5, "4人局玩家 %d 名下活跃卡牌总数必须严格等于 5" % i)

	assert_true(state.verify_state_invariants().is_valid, "4人局必须满足卡牌唯一容器状态不变量")

func test_backward_compatibility_cf01_to_cf04() -> void:
	print("  >>> 子测试: CF-01 ~ CF-04 兼容性代理验证")
	var engine = GameEngine.new()
	engine.initialize_stage_a(null, 400)
	var state = engine.game_state

	# CF-01: river_rare_deck 与 rare_river_deck 双向代理
	assert_true(state.river_rare_deck != null, "CF-01: river_rare_deck 必须有效且非空")
	assert_equal(state.river_rare_deck, state.rare_river_deck, "CF-01: river_rare_deck 与 rare_river_deck 必须引用同一 CardZone 实例")

	# CF-02: curse_name 与 curse 相关兼容
	var test_et = EternalState.new(&"ET_PHOENIX", "Phoenix", 0)
	assert_true(test_et.curse_name != "" and test_et.curse == test_et.curse_name, "CF-02: 构造与 curse 别名互通")
	assert_true(state.get_active_curses() is Array, "CF-02: get_active_curses() 应返回 Array")

	# CF-03: gain_star
	var initial_stars = state.resources.star_count
	state.resources.gain_star(1)
	assert_equal(state.resources.star_count, initial_stars + 1, "CF-03: resources.gain_star(1) 必须成功自增")

	# CF-04: player.hand_cards 与 player.hand
	var p = state.get_player(0)
	assert_equal(p.hand_cards, p.hand, "CF-04: player.hand_cards 必须代理 player.hand")
	var initial_size = p.hand.size()
	var dummy_id = 9999
	p.hand_cards.append(dummy_id)
	assert_equal(p.hand.size(), initial_size + 1, "CF-04: 向 hand_cards 追加应同步反映在 hand 中")
	p.hand_cards.erase(dummy_id)

func test_initialize_stage_a_legacy_overloads() -> void:
	print("  >>> 子测试: initialize_stage_a 旧签名与多重重载支持")
	var engine = GameEngine.new()

	# 1. 默认无参
	var s1 = engine.initialize_stage_a()
	assert_true(s1 != null, "无参调用 initialize_stage_a() 必须成功初始化")
	assert_equal(s1.player_count, 3, "默认应为单人 3 席位")

	# 2. 传枚举 GameState.GameMode
	var s2 = engine.initialize_stage_a(GameState.GameMode.PASS_AND_PLAY, 500)
	assert_true(s2 != null, "传 GameMode 枚举调用必须成功")
	assert_equal(s2.player_count, 3, "旧 GameMode.PASS_AND_PLAY 默认应为 3 人局")

	# 3. 传纯 seed 整数 (旧测试常见模式)
	var s3 = engine.initialize_stage_a(999)
	assert_true(s3 != null, "单传整型 seed 必须兼容初始化")
