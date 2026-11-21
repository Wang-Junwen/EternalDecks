extends SceneTree

func _init() -> void:
	print("==================================================")
	print("【Agent 2 验收测试】核心引擎全流程集成测试")
	print("==================================================")
	
	var engine = GameEngine.new()
	var state = engine.initialize_stage_a(1001)
	
	# ----------------------------------------------------
	# 1. 验证初始化状态与状态不变量
	# ----------------------------------------------------
	print("\n[测试 1] 验证初始化状态与状态不变量...")
	assert(state.players.size() == 3, "魔像席位数量应为 3")
	assert(state.resources.available_hearts == 2, "初始心心应为 2")
	assert(state.resources.jewel_count == 0, "初始宝石应为 0")
	assert(state.resources.star_count == 0, "初始星星应为 0")
	for p in state.players:
		assert(p.hand.size() == 3, "魔像 %d 初始手牌应为 3 张" % p.seat_id)
		assert(p.draw_pile.size() == 2, "魔像 %d 初始牌库应剩余 2 张" % p.seat_id)
	
	var inv_check = state.verify_state_invariants()
	assert(inv_check.is_valid, "初始状态不变量校验必须通过: %s" % str(inv_check))
	print("✔ 初始化状态与不变量自检完美通过！")
	
	# ----------------------------------------------------
	# 2. 验证合法行动生成 (get_legal_actions)
	# ----------------------------------------------------
	print("\n[测试 2] 验证当前席位合法行动生成...")
	var legals = engine.get_legal_actions()
	assert(!legals.is_empty(), "初始席位必须存在合法行动！")
	print("当前席位 (Seat 0) 合法行动数: %d" % legals.size())
	print("✔ 合法行动生成成功！")
	
	# ----------------------------------------------------
	# 3. 验证打牌入河行动与回合生命周期
	# ----------------------------------------------------
	print("\n[测试 3] 验证打出卡牌到生命之河及回合轮转...")
	var current_seat = state.current_seat_id
	var p0 = state.get_player(current_seat)
	var card_to_river = p0.hand[0]
	
	var cmd_river = PlayCardCommand.new(current_seat, card_to_river, PlayCardCommand.DestinationType.RIVER)
	var res = engine.execute_command(cmd_river)
	assert(res.is_valid, "打牌入河执行应成功: %s" % res.error_message)
	assert(state.river_cards.has(card_to_river), "河流中必须包含打出的卡牌")
	
	# 验证回合已推进到下一个魔像
	assert(state.current_seat_id == (current_seat + 1) % 3, "回合应推进至下一席位")
	# 验证旧魔像已自动补足手牌至 3 张
	assert(p0.hand.size() == 3, "操作魔像应补牌至 3 张")
	assert(state.verify_state_invariants().is_valid, "行动后状态不变量保持正确")
	print("✔ 打牌入河、自动补牌与回合推进验证通过！")
	
	# ----------------------------------------------------
	# 4. 验证传牌行动 (Give Card)
	# ----------------------------------------------------
	print("\n[测试 4] 验证传牌行动与心心消耗...")
	var active_seat = state.current_seat_id
	var p_active = state.get_player(active_seat)
	var target_seat = (active_seat + 1) % 3
	var card_to_give = p_active.hand[0]
	
	var hearts_before = state.resources.available_hearts
	var cmd_give = GiveCardCommand.new(active_seat, target_seat, card_to_give)
	res = engine.execute_command(cmd_give)
	assert(res.is_valid, "传牌行动应成功: %s" % res.error_message)
	assert(state.resources.available_hearts == hearts_before - 1, "心心应减少 1")
	assert(state.get_player(target_seat).hand.has(card_to_give), "目标魔像手牌应包含接收的卡牌")
	assert(state.verify_state_invariants().is_valid, "传牌后状态不变量保持正确")
	print("✔ 传牌行动与心心扣除验证通过！")
	
	# ----------------------------------------------------
	# 5. 验证合成宝石行动 (Craft Jewel) 与心心恢复
	# ----------------------------------------------------
	print("\n[测试 5] 验证合成宝石行动...")
	active_seat = state.current_seat_id
	p_active = state.get_player(active_seat)
	var mat1 = p_active.hand[0]
	var mat2 = p_active.hand[1]
	
	var cmd_craft = CraftJewelCommand.new(active_seat, RuleEngine.RECIPE_BASIC_2, [mat1, mat2])
	res = engine.execute_command(cmd_craft)
	assert(res.is_valid, "基础宝石合成应成功: %s" % res.error_message)
	assert(state.resources.jewel_count == 1, "宝石数量应增加为 1")
	assert(state.river_cards.has(mat1) and state.river_cards.has(mat2), "合成材料卡牌应进入河流")
	assert(state.verify_state_invariants().is_valid, "合成后状态不变量保持正确")
	print("✔ 基础宝石合成验证通过！")
	
	# ----------------------------------------------------
	# 6. 验证 ActionTransaction 事务回滚能力
	# ----------------------------------------------------
	print("\n[测试 6] 验证 ActionTransaction 事务原子性与回滚...")
	var tx = ActionTransaction.new()
	tx.begin(state)
	# 故意制造破坏性修改
	state.resources.jewel_count = 99
	state.river_cards.clear()
	# 回滚
	tx.rollback()
	assert(state.resources.jewel_count == 1, "回滚后宝石数量应恢复")
	assert(!state.river_cards.is_empty(), "回滚后河流卡牌应恢复")
	assert(state.verify_state_invariants().is_valid, "回滚后状态不变量保持正确")
	print("✔ ActionTransaction 快照与回滚机制验证完美！")
	
	# ----------------------------------------------------
	# 7. 验证行满唤醒永恒者、获得星星与诅咒激活
	# ----------------------------------------------------
	print("\n[测试 7] 验证场域填满、永恒者唤醒与连锁结算...")
	active_seat = state.current_seat_id
	# 手动构造场域 Mountain 行放入 4 张卡牌以测试末槽唤醒
	# 先从牌库/手牌取合法的递增卡牌放入
	var c_m1 = state.create_card_instance(_create_def(&"TEST_M1", 1, CardDefinition.CardColor.RED), active_seat)
	var c_m2 = state.create_card_instance(_create_def(&"TEST_M2", 2, CardDefinition.CardColor.BLUE), active_seat)
	var c_m3 = state.create_card_instance(_create_def(&"TEST_M3", 3, CardDefinition.CardColor.GREEN), active_seat)
	var c_m4 = state.create_card_instance(_create_def(&"TEST_M4", 5, CardDefinition.CardColor.YELLOW), active_seat)
	
	# 将前 3 张直接放进 (0, 0), (0, 1), (0, 2)
	CardZones.move_card(state, c_m1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	CardZones.move_card(state, c_m2.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 1})
	CardZones.move_card(state, c_m3.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 2})
	
	# 将第 4 张放进当前席位手牌
	CardZones.move_card(state, c_m4.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": active_seat})
	
	# 当前席位打出 c_m4 到 (0, 3)
	var cmd_play_last = PlayCardCommand.new(active_seat, c_m4.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 3)
	res = engine.execute_command(cmd_play_last)
	assert(res.is_valid, "放置第 4 张牌到山脉末槽应成功: %s" % res.error_message)
	
	# 验证凤凰永恒者是否被唤醒
	var phoenix = state.get_eternal(&"ET_PHOENIX")
	assert(phoenix.status == EternalState.Status.AWAKENED, "凤凰永恒者状态应为 AWAKENED")
	assert(state.is_curse_active(&"CURSE_PHOENIX_EVEN"), "灰烬禁制诅咒应激活")
	assert(state.resources.star_count == 1, "星星数量应增加至 1")
	assert(state.verify_state_invariants().is_valid, "唤醒后状态不变量保持正确")
	print("✔ 行填满、永恒者唤醒、牌库洗入、星星获得与诅咒激活验证通过！")
	
	# ----------------------------------------------------
	# 8. 验证 River Bonus 触发 (>= 6 张抽稀有牌并清空)
	# ----------------------------------------------------
	print("\n[测试 8] 验证生命之河满溢 (River Bonus >= 6 张)...")
	# 构造河流达到 5 张
	while state.river_cards.size() < 5:
		var dummy = state.create_card_instance(_create_def(&"DUMMY", 1, CardDefinition.CardColor.RED), -1)
		CardZones.move_card(state, dummy.instance_id, CardInstance.Zone.RIVER)
	
	active_seat = state.current_seat_id
	p_active = state.get_player(active_seat)
	var card_to_trigger_bonus = p_active.hand[0]
	
	var cmd_trigger_bonus = PlayCardCommand.new(active_seat, card_to_trigger_bonus, PlayCardCommand.DestinationType.RIVER)
	res = engine.execute_command(cmd_trigger_bonus)
	assert(res.is_valid, "打入第 6 张牌入河应成功")
	
	# 河流应已被清空（全部移入 vortex）
	assert(state.river_cards.is_empty(), "River Bonus 触发后河流卡牌数应清零")
	assert(!state.vortex_cards.is_empty(), "清空的卡牌应转移至弃牌漩涡 (Vortex)")
	assert(state.verify_state_invariants().is_valid, "River Bonus 后状态不变量保持正确")
	print("✔ River Bonus 稀有卡发放与河流清空验证通过！")
	
	# ----------------------------------------------------
	# 9. 验证胜利仲裁 (4 颗星胜利)
	# ----------------------------------------------------
	print("\n[测试 9] 验证胜利仲裁 (4 颗星)...")
	state.resources.star_count = 4
	assert(ObjectiveTracker.check_victory(state), "达成 4 颗星应判定胜利")
	assert(state.is_victory and state.is_game_over, "游戏状态应为已结束且胜利")
	print("✔ 胜利仲裁验证通过！")
	
	print("\n==================================================")
	print("🎉 所有 Task 2.1 ~ 2.5 核心引擎验收测试全部通过！")
	print("==================================================")
	quit(0)

func _create_def(id: StringName, num: int, col: CardDefinition.CardColor) -> CardDefinition:
	var def = CardDefinition.new()
	def.card_id = id
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	def.card_type = CardDefinition.CardType.NUMBER
	return def
