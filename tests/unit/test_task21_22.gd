# Task 2.1 & Task 2.2 基础模型与流转自动化测试套件
class_name TestTask2122
extends TestCase

func _init() -> void:
	super._init("Task 2.1 & Task 2.2 基础模型与流转")

func run_tests() -> void:
	var state = GameState.new()
	state.set_seed(12345)
	
	# 测试资源 (官方心心 3 颗，宝石 8 颗)
	var res = state.resources
	assert_equal(res.available_hearts, 3, "官方初始心心应为 3")
	assert_equal(res.jewel_count, 8, "官方初始宝石应为 8")
	assert_true(res.spend_heart(1), "应能成功消耗 1 心心")
	assert_true(res.available_hearts == 2 and res.spent_hearts == 1, "心心消耗计算正确")
	assert_equal(res.refresh_heart(1), 1, "应能成功恢复 1 心心")
	assert_true(res.available_hearts == 3 and res.spent_hearts == 0, "心心恢复计算正确")
	
	# 测试魔像
	var p0 = PlayerState.new(0, "Golem A", 3, 2)
	state.players.append(p0)
	assert_equal(p0.insight_tokens, 2, "魔像初始应有 2 枚沟通圆片")
	
	# 测试卡牌创建与流转
	var card_def = CardDefinition.new()
	card_def.card_id = &"CARD_TEST_01"
	card_def.number_value = 3
	card_def.primary_color = CardDefinition.CardColor.RED
	
	var c1 = state.create_card_instance(card_def, 0)
	assert_equal(c1.instance_id, 1, "第一个实例 ID 应为 1")
	
	# 初始移动到手牌
	var ok = CardZones.move_card(state, c1.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})
	assert_true(ok, "移动到手牌应成功")
	assert_true(p0.hand.has(1), "手牌中应包含 card 1")
	assert_equal(c1.current_zone, CardInstance.Zone.PLAYER_HAND, "卡牌区域应为 PLAYER_HAND")
	
	# 移动到场域 (0, 0)
	ok = CardZones.move_card(state, c1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	assert_true(ok, "移动到场域应成功")
	assert_true(!p0.hand.has(1), "旧手牌中应已移除 card 1")
	assert_equal(state.field.get_card_at(0, 0), 1, "场域 (0, 0) 应为 card 1")
	assert_equal(c1.slot_coord, Vector2i(0, 0), "slot_coord 应更新")
	
	# 移动到河流
	ok = CardZones.move_card(state, c1.instance_id, CardInstance.Zone.RIVER)
	assert_true(ok, "移动到河流应成功")
	assert_equal(state.field.get_card_at(0, 0), -1, "场域 (0, 0) 应被清空")
	assert_true(state.river_cards.has(1), "河流中应包含 card 1")
	
	# 移动到关卡板块区 (STAGE_ZONE)
	ok = CardZones.move_card(state, c1.instance_id, CardInstance.Zone.STAGE_ZONE)
	assert_true(ok, "移动到关卡区应成功")
	assert_true(!state.river_cards.has(1), "河流应已移除 card 1")
	assert_true(state.stage_a_abilities_played.has(1), "关卡区应包含 card 1")
	
	# 状态不变量检查
	var check = state.verify_state_invariants()
	assert_true(check["is_valid"], "不变量自检应通过: %s" % str(check))
	
	# --- 契约兼容性前置保护测试 (CF-01 ~ CF-04) ---
	# CF-01: rare_river_deck 与 river_rare_deck 互通及未类型化赋值
	state.rare_river_deck = [101, 102]
	assert_true(state.river_rare_deck.size() == 2 and state.river_rare_deck[0] == 101, "CF-01: rare_river_deck 写入必须同步至 river_rare_deck")
	assert_equal(state.rare_river_deck.size(), 2, "CF-01: rare_river_deck 读取必须等价")

	# CF-02: EternalState curse_name 与 curse 别名与默认映射保护
	var et_test_3args = EternalState.new(&"ET_PHOENIX", "Phoenix", 0)
	assert_true(et_test_3args.curse_name != "" and et_test_3args.curse == et_test_3args.curse_name, "CF-02: 3参数构造与 curse 属性互通")
	var et_empty = EternalState.new(&"ET_CUSTOM")
	assert_true(et_empty.curse_name.contains("ET_CUSTOM"), "CF-02: 默认映射兜底非空")

	# CF-03: GameEngine gain_star 门面接口保护
	var engine = GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 42)
	var initial_stars = engine.get_state().resources.star_count
	engine.gain_star(1)
	assert_equal(engine.get_state().resources.star_count, initial_stars + 1, "CF-03: engine.gain_star 必须正确增加星星")

	# CF-04: PlayerState hand 与 hand_cards 互通及未类型化赋值
	p0.hand_cards = [201, 202]
	assert_true(p0.hand.size() == 2 and p0.hand[0] == 201, "CF-04: hand_cards 写入必须同步至 hand")
	assert_equal(p0.hand_cards.size(), 2, "CF-04: hand_cards 读取必须等价")
