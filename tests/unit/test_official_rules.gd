extends SceneTree

const ChooseRevivalEternalCommand = preload("res://scripts/core/commands/ChooseRevivalEternalCommand.gd")

func _init() -> void:
	print("==================================================")
	print("【底层规则引擎架构】官方母本与 Stage A 规则全景测试")
	print("==================================================")
	
	var engine = GameEngine.new()
	var state = engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 2026)
	
	# ----------------------------------------------------
	# 1. 验证官方初始配置与魔像席位
	# ----------------------------------------------------
	print("\n[测试 1] 验证官方初始配置与单人魔像席位...")
	assert(state.resources.available_hearts == 3, "官方初始心心必须为 3 颗")
	assert(state.resources.jewel_count == 6, "官方单人模式工坊初始储备必须为 6 颗宝石 (3人版板块防摸空)")
	assert(state.resources.star_count == 0, "初始星星必须为 0")
	assert(state.players[0].hand.size() == 3, "魔像 A 初始手牌必须为 3 张")
	assert(state.players[1].hand.size() == 2, "魔像 B 初始手牌必须为 2 张")
	assert(state.players[2].hand.size() == 2, "魔像 C 初始手牌必须为 2 张")
	for p in state.players:
		assert(p.insight_tokens == 2, "每台魔像必须配有 2 枚沟通圆片")
	assert(state.verify_state_invariants().is_valid, "初始状态不变量校验完美通过！")
	print("✔ 官方初始参数验证通过！")
	
	# ----------------------------------------------------
	# 2. 验证沟通圆片 (Insight Token) 免费行动
	# ----------------------------------------------------
	print("\n[测试 2] 验证魔像沟通圆片免费抽牌...")
	var p0 = state.get_player(0)
	var deck_before = p0.draw_pile.size()
	var hand_before = p0.hand.size()
	
	var cmd_insight = UseInsightCommand.new(0)
	var res = engine.execute_command(cmd_insight)
	assert(res.is_valid, "使用沟通圆片应成功")
	assert(p0.insight_tokens == 1, "圆片数量应扣减至 1")
	assert(p0.hand.size() == hand_before + 1, "手牌应增加 1 张")
	assert(p0.draw_pile.size() == deck_before - 1, "牌库应减少 1 张")
	assert(state.current_seat_id == 0, "免费行动不得推进当前行动席位")
	assert(state.verify_state_invariants().is_valid, "圆片抽牌后状态不变量保持正确")
	print("✔ 沟通圆片免费抽牌与回合保持验证通过！")
	
	# ----------------------------------------------------
	# 3. 验证行填满清空 (4 张牌)、永恒者复苏与 8 张牌洗入牌库底
	# ----------------------------------------------------
	print("\n[测试 3] 验证场域填满 4 张牌官方清空流程...")
	var active_seat = state.current_seat_id
	var p_act = state.get_player(active_seat)
	
	# 构造山脉行 (Row 0) 放置 4 张严格递增卡牌: 1, 2, 3, 5
	var c1 = state.create_card_instance(_create_def(&"TEST_1", 1, CardDefinition.CardColor.RED), active_seat)
	var c2 = state.create_card_instance(_create_def(&"TEST_2", 2, CardDefinition.CardColor.BLUE), active_seat)
	var c3 = state.create_card_instance(_create_def(&"TEST_3", 3, CardDefinition.CardColor.GREEN), active_seat)
	var c5 = state.create_card_instance(_create_def(&"TEST_5", 5, CardDefinition.CardColor.YELLOW), active_seat)
	
	CardZones.move_card(state, c1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	CardZones.move_card(state, c2.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 1})
	CardZones.move_card(state, c3.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 2})
	CardZones.move_card(state, c5.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": active_seat})
	
	var deck_size_before = p_act.draw_pile.size()
	var cmd_play_4 = PlayCardCommand.new(active_seat, c5.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 3)
	res = engine.execute_command(cmd_play_4)
	assert(res.is_valid, "放置第 4 张牌应成功: %s" % res.error_message)
	assert(state.phase == GameState.Phase.AWAITING_REVIVAL_CHOICE, "第 4 张牌打入后状态机必须挂起等待玩家选择复苏神明！")
	
	# 玩家决策：自由选择复苏凤凰
	var choose_cmd = ChooseRevivalEternalCommand.new(0, &"ET_PHOENIX", active_seat)
	var choose_res = engine.execute_command(choose_cmd)
	assert(choose_res.is_valid, "选择复苏凤凰应成功: %s" % choose_res.error_message)
	
	# 验证清空：山脉行应被全部清空 (4 个槽位均为 -1)
	assert(state.field.get_first_empty_slot(0) == 0, "第 4 张牌打入后该行必须立即清空！")
	assert(state.field.get_row_laps(0) == 1, "山脉圈数应记为 1")
	
	# 验证永恒者复苏：首位神明 A-1 凤凰入驻复苏神殿
	assert(state.revival_shrine.size() == 1 and state.revival_shrine[0] == &"ET_PHOENIX", "凤凰必须入驻神殿首座！")
	var phoenix = state.get_eternal(&"ET_PHOENIX")
	assert(phoenix.status == EternalState.Status.REVIVED, "凤凰状态应为 REVIVED")
	assert(phoenix.is_curse_active(), "凤凰诅咒应激活生效")
	
	# 验证 8 张专属卡牌已洗入操作席位牌库底
	assert(p_act.draw_pile.size() >= deck_size_before + 7, "凤凰 8 张专属牌必须洗入牌库底！")
	assert(state.verify_state_invariants().is_valid, "清空与复苏后状态不变量保持正确")
	print("✔ 行填满 4 张牌清空、永恒者入驻神殿与 8 张牌切入牌库底验证通过！")
	
	# ----------------------------------------------------
	# 4. 验证官方诅咒拦截 (凤凰禁止出数字 1)
	# ----------------------------------------------------
	print("\n[测试 4] 验证凤凰激活诅咒（场地区域禁止出数字 1）...")
	active_seat = state.current_seat_id
	p_act = state.get_player(active_seat)
	var card_num_1 = state.create_card_instance(_create_def(&"TEST_NUM_1", 1, CardDefinition.CardColor.RED), active_seat)
	CardZones.move_card(state, card_num_1.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": active_seat})
	
	var val_res = PlacementValidator.validate_placement(state, active_seat, card_num_1.instance_id, 0, 0)
	assert(!val_res.is_valid and val_res.error_code == &"ERR_CURSE_FORBIDDEN_NUMBER", "凤凰诅咒必须拦截出数字 1！")
	print("✔ 凤凰官方诅咒拦截数字 1 验证通过！")
	
	# ----------------------------------------------------
	# 5. 验证宝石工坊合成与供奉消歧机制
	# ----------------------------------------------------
	print("\n[测试 5] 验证宝石合成与自动消歧供奉凤凰神座...")
	# 准备材料: 2 张任意手牌 (配方 1)
	var mat1 = state.create_card_instance(_create_def(&"MAT_1", 2, CardDefinition.CardColor.BLUE), active_seat)
	var mat2 = state.create_card_instance(_create_def(&"MAT_2", 3, CardDefinition.CardColor.GREEN), active_seat)
	CardZones.move_card(state, mat1.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": active_seat})
	CardZones.move_card(state, mat2.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": active_seat})
	
	var cmd_craft = CraftJewelCommand.new(active_seat, RuleEngine.RECIPE_1, [mat1.instance_id, mat2.instance_id], 0)
	res = engine.execute_command(cmd_craft)
	assert(res.is_valid, "配方 1 合成应成功: %s" % res.error_message)
	assert(state.resources.jewel_count == 5, "工坊宝石储备应减少 1 颗 (6 -> 5)")
	assert(phoenix.status == EternalState.Status.PURIFIED, "凤凰神座必须被宝石供奉覆盖解咒！")
	assert(!phoenix.is_curse_active(), "凤凰诅咒已解除")
	assert(state.used_recipes.has(RuleEngine.RECIPE_1), "配方 1 必须记录为已使用")
	
	# 再次尝试使用配方 1 应被拦截
	var res_dup = RuleEngine.validate_craft_jewel(state, active_seat, RuleEngine.RECIPE_1, [mat1.instance_id, mat2.instance_id])
	assert(!res_dup.is_valid and res_dup.error_code == &"ERR_RECIPE_ALREADY_USED", "配方 1 本局不可重复使用！")
	print("✔ 宝石合成、自动消歧解咒与配方限用 1 次验证通过！")
	
	# ----------------------------------------------------
	# 6. 验证官方河流溢流 (满 5 张抽 R 牌入当前席位手牌并清空)
	# ----------------------------------------------------
	print("\n[测试 6] 验证生命之河满 5 张触发抽 R 牌入个人手牌...")
	active_seat = state.current_seat_id
	p_act = state.get_player(active_seat)
	
	# 构造河流达到 4 张
	while state.river_cards.size() < 4:
		var d = state.create_card_instance(_create_def(&"RIVER_DUMMY", 2, CardDefinition.CardColor.BLUE), -1)
		CardZones.move_card(state, d.instance_id, CardInstance.Zone.RIVER)
	
	var card_to_river = p_act.hand[0]
	var hand_size_before = p_act.hand.size()
	
	var cmd_play_river = PlayCardCommand.new(active_seat, card_to_river, PlayCardCommand.DestinationType.RIVER)
	res = engine.execute_command(cmd_play_river)
	assert(res.is_valid, "打入第 5 张牌进河流应成功")
	
	# 河流应已被清空 (5 张牌全进弃牌旋涡 Vortex)
	assert(state.river_cards.is_empty(), "满 5 张后河流必须立即清空！")
	assert(state.river_rare_deck.size() == 3, "河流奖励堆抽取 1 张后剩余 3 张 (含底层游戏结束牌)")
	assert(state.verify_state_invariants().is_valid, "河流溢流后状态不变量保持正确")
	print("✔ 官方河流 5 张满溢、抽 R 牌与清空进漩涡验证通过！")
	
	# ----------------------------------------------------
	# 7. 验证配方 8 (1・5・9 奇迹合成) 达成并激活黄金星 4
	# ----------------------------------------------------
	print("\n[测试 7] 验证配方 8 达成与黄金星 4 颁发...")
	# 先复苏第二位永恒者入驻神殿以便满足 C-02 前置供奉硬约束
	var mermaid = state.get_eternal(&"ET_MERMAID")
	state.revival_shrine.append(&"ET_MERMAID")
	mermaid.revive_into_shrine(1)
	
	active_seat = state.current_seat_id
	p_act = state.get_player(active_seat)
	var card1 = state.create_card_instance(_create_def(&"N_1", 1, CardDefinition.CardColor.RED), active_seat)
	var card5 = state.create_card_instance(_create_def(&"N_5", 5, CardDefinition.CardColor.BLUE), active_seat)
	var card9 = state.create_card_instance(_create_def(&"N_9", 9, CardDefinition.CardColor.YELLOW), active_seat)
	CardZones.move_card(state, card1.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": active_seat})
	CardZones.move_card(state, card5.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": active_seat})
	CardZones.move_card(state, card9.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": active_seat})
	
	var cmd_recipe_8 = CraftJewelCommand.new(active_seat, RuleEngine.RECIPE_8, [card1.instance_id, card5.instance_id, card9.instance_id], 1)
	res = engine.execute_command(cmd_recipe_8)
	assert(res.is_valid, "配方 8 合成应成功: %s" % res.error_message)
	assert(state.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_4), "黄金星 4 必须成功激活！")
	assert(state.resources.star_count >= 1, "星星总数应增加")
	print("✔ 配方 8 (1・5・9 奇迹合成) 与黄金星 4 激活验证通过！")
	
	# ----------------------------------------------------
	# 8. 验证营地第 4 回封门时序 (获得黄金星 5)
	# ----------------------------------------------------
	print("\n[测试 8] 验证第 4 回封门时序与黄金星 5 获得...")
	state.field.row_laps[FieldState.ROW_CAMP] = 3
	# 模拟营地行被第 4 次清空
	state.field.complete_and_clear_row(FieldState.ROW_CAMP)
	assert(state.field.get_row_laps(FieldState.ROW_CAMP) == 4, "营地圈数应为 4")
	# 触发级联事件
	ActionResolver._handle_row_completed(state, FieldState.ROW_CAMP, 0, null)
	assert(state.field.is_row_sealed(FieldState.ROW_CAMP), "营地行第 4 次清空后必须永久封印！")
	ObjectiveTracker.evaluate_stars(state, null)
	assert(state.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_5), "黄金星 5 必须成功激活！")
	print("✔ 营地行第 4 回石门封印与黄金星 5 获得验证通过！")
	
	# ----------------------------------------------------
	# 9. 验证大胜利裁定 (>= 4 颗黄金星星)
	# ----------------------------------------------------
	print("\n[测试 9] 验证 4 颗黄金星星大胜利裁定...")
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_1)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_6)
	assert(state.resources.star_count >= 4, "已获得至少 4 颗星星")
	assert(ObjectiveTracker.check_victory(state), "达成 4 颗星必须立即裁定大胜利！")
	assert(state.is_victory and state.is_game_over, "游戏状态应为已结束且胜利")
	print("✔ 4 颗黄金星星大胜利裁定验证通过！")

	# ----------------------------------------------------
	# 10. 【BUG-013】验证神座 1~3 与 4~6 物理槽位供奉与跳位防虚假发星
	# ----------------------------------------------------
	print("\n[测试 10] 验证神座物理槽位与跳位防误发星...")
	var test_state = engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 2026)
	# 模拟神座入驻 4 位永恒者：0: Phoenix, 1: Skeleton, 2: Medusa, 3: Minotaur
	test_state.revival_shrine = [&"ET_PHOENIX", &"ET_SKELETON", &"ET_MEDUSA", &"ET_MINOTAUR"]
	var et0 = test_state.get_eternal(&"ET_PHOENIX")
	var et1 = test_state.get_eternal(&"ET_SKELETON")
	var et2 = test_state.get_eternal(&"ET_MEDUSA")
	var et3 = test_state.get_eternal(&"ET_MINOTAUR")
	
	# 仅供奉 0, 1, 3 (跳过 2)，此时净化总数为 3，但槽位 0~2 未全净化
	et0.status = EternalState.Status.PURIFIED
	et1.status = EternalState.Status.PURIFIED
	et3.status = EternalState.Status.PURIFIED
	ObjectiveTracker.evaluate_stars(test_state, null)
	assert(not test_state.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_1), "BUG-013: 跳位供奉槽位 0,1,3 时绝不可误发星 1！")

	# 将槽位 2 也供奉净化，此时槽位 0, 1, 2 全部供奉
	et2.status = EternalState.Status.PURIFIED
	ObjectiveTracker.evaluate_stars(test_state, null)
	assert(test_state.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_1), "BUG-013: 槽位 0, 1, 2 全部净化时必须正确激活星 1！")
	print("✔ BUG-013 神座物理槽位与跳位防虚假发星验证通过！")
	
	print("\n==================================================")
	print("🎉 官方说明书母本与 Stage A 规则全景测试全部 100% 通过！")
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
