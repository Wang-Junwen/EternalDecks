extends SceneTree

func _init() -> void:
	print("--- 开始测试 Task 2.3 组合规则校验器 ---")
	
	var state = GameState.new()
	state.set_seed(42)
	
	var p0 = PlayerState.new(0, "Golem A")
	var p1 = PlayerState.new(1, "Golem B")
	var p2 = PlayerState.new(2, "Golem C")
	state.players.append_array([p0, p1, p2])
	
	# 初始化永恒者
	var et_phoenix = EternalState.new(&"ET_PHOENIX", "Phoenix", 0)
	et_phoenix.curse_id = &"CURSE_PHOENIX_EVEN"
	state.eternals[&"ET_PHOENIX"] = et_phoenix
	
	var et_skeleton = EternalState.new(&"ET_SKELETON", "Skeleton", 1)
	et_skeleton.curse_id = &"CURSE_SKELETON_GIVE_TAX"
	state.eternals[&"ET_SKELETON"] = et_skeleton
	
	var et_medusa = EternalState.new(&"ET_MEDUSA", "Medusa", 2)
	et_medusa.curse_id = &"CURSE_MEDUSA_GREEN"
	state.eternals[&"ET_MEDUSA"] = et_medusa
	
	# 创建卡牌定义
	var def_red1 = CardDefinition.new()
	def_red1.card_id = &"CARD_RED_1"
	def_red1.number_value = 1
	def_red1.primary_color = CardDefinition.CardColor.RED
	
	var def_blue2 = CardDefinition.new()
	def_blue2.card_id = &"CARD_BLUE_2"
	def_blue2.number_value = 2
	def_blue2.primary_color = CardDefinition.CardColor.BLUE
	
	var def_green3 = CardDefinition.new()
	def_green3.card_id = &"CARD_GREEN_3"
	def_green3.number_value = 3
	def_green3.primary_color = CardDefinition.CardColor.GREEN

	var def_red3 = CardDefinition.new()
	def_red3.card_id = &"CARD_RED_3"
	def_red3.number_value = 3
	def_red3.primary_color = CardDefinition.CardColor.RED
	
	var c_red1 = state.create_card_instance(def_red1, 0)
	var c_blue2 = state.create_card_instance(def_blue2, 0)
	var c_green3 = state.create_card_instance(def_green3, 0)
	var c_red3 = state.create_card_instance(def_red3, 0)
	
	# 将牌放入 p0 手牌
	CardZones.move_card(state, c_red1.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})
	CardZones.move_card(state, c_blue2.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})
	CardZones.move_card(state, c_green3.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})
	
	# 1. 测试最左空槽：向 Mountain (0, 0) 放置 red1 应合法
	var v_res = RuleEngine.validate_play_field(state, 0, c_red1.instance_id, 0, 0)
	assert(v_res.is_valid, "首槽放置 red1 应该合法")
	
	# 模拟放置 red1 进 (0, 0)
	CardZones.move_card(state, c_red1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	
	# 2. 测试跳格检查：向 (0, 2) 放置应失败 (ERR_NOT_LEFTMOST)
	v_res = RuleEngine.validate_play_field(state, 0, c_blue2.instance_id, 0, 2)
	assert(!v_res.is_valid and v_res.error_code == &"ERR_NOT_LEFTMOST", "跳格放置应该报错 ERR_NOT_LEFTMOST")
	
	# 3. 测试山脉递增规则：(0, 0) 为 1，放置 blue 2 应合法
	v_res = RuleEngine.validate_play_field(state, 0, c_blue2.instance_id, 0, 1)
	assert(v_res.is_valid, "山脉放置 2 大于 1 应该合法")
	
	# 4. 测试激活凤凰诅咒 (禁偶数)
	et_phoenix.awaken()
	assert(state.is_curse_active(&"CURSE_PHOENIX_EVEN"), "凤凰诅咒应激活")
	v_res = RuleEngine.validate_play_field(state, 0, c_blue2.instance_id, 0, 1)
	assert(!v_res.is_valid and v_res.error_code == &"ERR_CURSE_PHOENIX_EVEN", "凤凰诅咒应禁止出偶数牌")
	
	# 5. 测试美杜莎诅咒 (禁绿色)
	et_medusa.awaken()
	v_res = RuleEngine.validate_play_field(state, 0, c_green3.instance_id, 0, 1)
	assert(!v_res.is_valid and v_res.error_code == &"ERR_CURSE_MEDUSA_GREEN", "美杜莎诅咒应禁止出绿色牌")
	
	# 6. 测试安抚诅咒 (净化凤凰)
	state.resources.jewel_count = 1
	et_phoenix.purify()
	assert(!state.is_curse_active(&"CURSE_PHOENIX_EVEN"), "凤凰诅咒已净化")
	v_res = RuleEngine.validate_play_field(state, 0, c_blue2.instance_id, 0, 1)
	assert(v_res.is_valid, "净化后偶数牌应能合法打出")
	
	# 7. 测试合法行动生成
	var legals = RuleEngine.get_legal_actions(state, 0)
	assert(!legals.is_empty(), "当前应有合法行动生成")
	print("生成的合法行动数量: ", legals.size())
	
	print("--- Task 2.3 组合规则校验器测试完全通过! ---")
	quit(0)
