extends SceneTree

func _init() -> void:
	print("--- 开始测试 Task 2.1 & Task 2.2 ---")
	
	var state = GameState.new()
	state.set_seed(12345)
	
	# 测试资源
	var res = state.resources
	assert(res.available_hearts == 2, "初始心心应为 2")
	assert(res.spend_heart(1), "应能成功消耗 1 心心")
	assert(res.available_hearts == 1 and res.spent_hearts == 1, "心心消耗计算正确")
	assert(res.refresh_heart(1) == 1, "应能成功恢复 1 心心")
	assert(res.available_hearts == 2 and res.spent_hearts == 0, "心心恢复计算正确")
	
	# 测试魔像
	var p0 = PlayerState.new(0, "Golem A")
	state.players.append(p0)
	
	# 测试卡牌创建与流转
	var card_def = CardDefinition.new()
	card_def.card_id = &"CARD_TEST_01"
	card_def.number_value = 3
	card_def.primary_color = CardDefinition.CardColor.RED
	
	var c1 = state.create_card_instance(card_def, 0)
	assert(c1.instance_id == 1, "第一个实例 ID 应为 1")
	
	# 初始移动到手牌
	var ok = CardZones.move_card(state, c1.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})
	assert(ok, "移动到手牌应成功")
	assert(p0.hand.has(1), "手牌中应包含 card 1")
	assert(c1.current_zone == CardInstance.Zone.PLAYER_HAND, "卡牌区域应为 PLAYER_HAND")
	
	# 移动到场域 (0, 0)
	ok = CardZones.move_card(state, c1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	assert(ok, "移动到场域应成功")
	assert(!p0.hand.has(1), "旧手牌中应已移除 card 1")
	assert(state.field.get_card_at(0, 0) == 1, "场域 (0, 0) 应为 card 1")
	assert(c1.slot_coord == Vector2i(0, 0), "slot_coord 应更新")
	
	# 移动到河流
	ok = CardZones.move_card(state, c1.instance_id, CardInstance.Zone.RIVER)
	assert(ok, "移动到河流应成功")
	assert(state.field.get_card_at(0, 0) == -1, "场域 (0, 0) 应被清空")
	assert(state.river_cards.has(1), "河流中应包含 card 1")
	
	# 状态不变量检查
	var check = state.verify_state_invariants()
	assert(check["is_valid"], "不变量自检应通过: %s" % str(check))
	
	# 序列化与反序列化测试
	var snap = state.serialize()
	var state2 = GameState.new()
	# 将 card_instances 复制过去以模拟加载
	state2.card_instances[c1.instance_id] = CardInstance.new(c1.instance_id, card_def, 0)
	state2.deserialize(snap)
	assert(state2.river_cards.has(1), "反序列化后河流应有 card 1")
	assert(state2.resources.available_hearts == 2, "反序列化后资源应正确")
	
	print("--- Task 2.1 & Task 2.2 测试完全通过! ---")
	quit(0)
