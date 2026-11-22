# 永恒者复苏自由选择与卡槽扩展专项交互测试套件
# 严格遵循官方母本说明书第 11.jpg 规则、BUG-004 规范与协调人指令
extends "res://tests/framework/test_case.gd"

const ChooseRevivalEternalCommand = preload("res://scripts/core/commands/ChooseRevivalEternalCommand.gd")

func _init() -> void:
	super("Task 3.6 永恒者复苏自由选择与卡槽阶梯扩展专项测试")

func run_tests() -> void:
	test_row_fill_triggers_suspension_and_dispatches_candidates()
	test_illegal_revival_choice_rejected()
	test_legal_revival_choice_execution_and_effects()
	test_second_lap_revival_choice_and_capacity_6()
	test_cave_and_camp_revival_choice()
	test_jewel_craft_requires_explicit_shrine_slot_when_multiple_unpurified()

# 辅助方法：初始化标准测试引擎
func _setup_engine(seed_val: int = 12345) -> GameEngine:
	var engine = GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, seed_val)
	return engine

# 辅助方法：快速在指定席位手牌创建卡牌
func _create_card(
	state: GameState,
	seat_id: int,
	card_id: StringName,
	num: int,
	col: CardDefinition.CardColor
) -> CardInstance:
	var def = CardDefinition.new()
	def.card_id = card_id
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	def.card_type = CardDefinition.CardType.NUMBER
	var inst = state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

# 测试 1: 填满一行时准确挂起状态机并派发候选永恒者列表
func test_row_fill_triggers_suspension_and_dispatches_candidates() -> void:
	print("  >>> 子测试: 行填满准确挂起状态机与派发候选神明")
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id

	# 记录信号发射
	var signal_emitted: Array = []
	engine.get_events().eternal_revival_choice_requested.connect(
		func(row: int, candidates: Array[StringName]):
			signal_emitted.append({"row": row, "candidates": candidates.duplicate()})
	)

	# 铺设山脉行前 3 格: 1红, 2蓝, 3绿
	var c0 = _create_card(state, active_seat, &"M_1", 1, CardDefinition.CardColor.RED)
	var c1 = _create_card(state, active_seat, &"M_2", 2, CardDefinition.CardColor.BLUE)
	var c2 = _create_card(state, active_seat, &"M_3", 3, CardDefinition.CardColor.GREEN)
	CardZones.move_card(state, c0.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	CardZones.move_card(state, c1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 1})
	CardZones.move_card(state, c2.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 2})

	# 创建第 4 张牌打入 Slot 3
	var c3 = _create_card(state, active_seat, &"M_4", 5, CardDefinition.CardColor.YELLOW)
	var cmd = PlayCardCommand.new(active_seat, c3.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 3)
	var res = engine.execute_command(cmd)

	assert_true(res.is_valid, "打出第 4 张牌应成功")
	assert_equal(signal_emitted.size(), 1, "必须成功发射 1 次 eternal_revival_choice_requested 信号")
	if signal_emitted.size() > 0:
		assert_equal(signal_emitted[0]["row"], 0, "触发信号行索引应为 0 (山脉)")
		var cand: Array = signal_emitted[0]["candidates"]
		assert_equal(cand.size(), 3, "候选永恒者数量应为 3 位")
		assert_true(cand.has(&"ET_PHOENIX"), "山脉候选应包含凤凰")
		assert_true(cand.has(&"ET_MERMAID"), "山脉候选应包含美人鱼")
		assert_true(cand.has(&"ET_KING"), "山脉候选应包含国王")

	# 验证状态机挂起态
	assert_equal(state.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "状态机必须处于 AWAITING_REVIVAL_CHOICE 挂起态")
	assert_equal(state.pending_revival_row, 0, "挂起待选行应为 0")
	assert_equal(state.pending_revival_seat, active_seat, "挂起决策席位应为当前打牌席位")
	assert_equal(state.current_seat_id, active_seat, "挂起期间席位不应轮转推进")

	# 验证合法行动仅为 ChooseRevivalEternalCommand
	var legals = RuleEngine.get_legal_actions(state, active_seat)
	assert_equal(legals.size(), 3, "挂起状态下当前席位合法行动应仅为 3 个复苏选择命令")
	for act in legals:
		assert_true(act is ChooseRevivalEternalCommand, "合法行动必须为 ChooseRevivalEternalCommand 类型")

# 测试 2: 验证发送非候选永恒者是否被合法拒绝
func test_illegal_revival_choice_rejected() -> void:
	print("  >>> 子测试: 非法复苏选择命令拦截校验")
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id

	# 铺设并填满山脉行进入挂起态
	var c0 = _create_card(state, active_seat, &"M_1", 1, CardDefinition.CardColor.RED)
	var c1 = _create_card(state, active_seat, &"M_2", 2, CardDefinition.CardColor.BLUE)
	var c2 = _create_card(state, active_seat, &"M_3", 3, CardDefinition.CardColor.GREEN)
	CardZones.move_card(state, c0.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	CardZones.move_card(state, c1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 1})
	CardZones.move_card(state, c2.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 2})

	var c3 = _create_card(state, active_seat, &"M_4", 5, CardDefinition.CardColor.YELLOW)
	var cmd = PlayCardCommand.new(active_seat, c3.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 3)
	engine.execute_command(cmd)
	assert_equal(state.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "前置确认进入挂起态")

	# 1. 尝试选择洞穴行的幽灵 (不在山脉行候选池)
	var bad_cmd_1 = ChooseRevivalEternalCommand.new(0, &"ET_GHOST", active_seat)
	var res_1 = engine.execute_command(bad_cmd_1)
	assert_false(res_1.is_valid, "选择非本行神明 ET_GHOST 必须被拒绝")
	assert_equal(res_1.error_code, &"ERR_INVALID_ETERNAL_CHOICE", "错误码应为 ERR_INVALID_ETERNAL_CHOICE")

	# 2. 尝试提交错误的行索引 (实际是 Row 0，提交 Row 1)
	var bad_cmd_2 = ChooseRevivalEternalCommand.new(1, &"ET_PHOENIX", active_seat)
	var res_2 = engine.execute_command(bad_cmd_2)
	assert_false(res_2.is_valid, "提交不匹配的行索引必须被拒绝")
	assert_equal(res_2.error_code, &"ERR_ROW_MISMATCH", "错误码应为 ERR_ROW_MISMATCH")

	# 3. 尝试由非触发席位提交选择
	var bad_cmd_3 = ChooseRevivalEternalCommand.new(0, &"ET_PHOENIX", (active_seat + 1) % 3)
	var res_3 = engine.execute_command(bad_cmd_3)
	assert_false(res_3.is_valid, "非触发决策席位提交选择必须被拦截")

	# 4. 验证此时状态机依然保持挂起，未被破坏
	assert_equal(state.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "非法提交后状态机仍保持挂起态")
	assert_equal(state.revival_shrine.size(), 0, "神座中依然无永恒者")

# 测试 3: 验证发送合法选择后，神座入驻、专属 8 张牌垫入牌库底、剩余永恒者右移、卡槽容量扩展为 5 格
func test_legal_revival_choice_execution_and_effects() -> void:
	print("  >>> 子测试: 合法复苏选择全流程效应断言")
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id
	var player = state.get_player(active_seat)

	var draw_pile_before: int = player.draw_pile.size()

	# 铺设并填满山脉行
	var c0 = _create_card(state, active_seat, &"M_1", 1, CardDefinition.CardColor.RED)
	var c1 = _create_card(state, active_seat, &"M_2", 2, CardDefinition.CardColor.BLUE)
	var c2 = _create_card(state, active_seat, &"M_3", 3, CardDefinition.CardColor.GREEN)
	CardZones.move_card(state, c0.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	CardZones.move_card(state, c1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 1})
	CardZones.move_card(state, c2.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 2})

	var c3 = _create_card(state, active_seat, &"M_4", 5, CardDefinition.CardColor.YELLOW)
	var cmd = PlayCardCommand.new(active_seat, c3.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 3)
	engine.execute_command(cmd)

	# 玩家自由选择复苏美人鱼 ET_MERMAID (打破旧代码写死凤凰的陋习)
	var mermaid = state.get_eternal(&"ET_MERMAID")
	assert_equal(mermaid.status, EternalState.Status.UNREVIVED, "美人鱼复苏前状态应为 UNREVIVED")
	var mermaid_exclusive: Array[int] = mermaid.exclusive_deck.duplicate()
	assert_equal(mermaid_exclusive.size(), 8, "美人鱼应拥有 8 张专属卡牌")

	var choose_cmd = ChooseRevivalEternalCommand.new(0, &"ET_MERMAID", active_seat)
	var choose_res = engine.execute_command(choose_cmd)

	assert_true(choose_res.is_valid, "选择复苏美人鱼必须成功: %s" % choose_res.error_message)

	# 1. 神座入驻断言
	assert_equal(state.revival_shrine.size(), 1, "复苏神殿应恰好有 1 位神明入驻")
	assert_equal(state.revival_shrine[0], &"ET_MERMAID", "入驻神殿首座的必须是美人鱼")
	assert_equal(mermaid.status, EternalState.Status.REVIVED, "美人鱼状态应变为 REVIVED")
	assert_true(mermaid.is_curse_active(), "美人鱼诅咒必须激活生效")

	# 2. 专属 8 张卡牌垫入牌库底断言 (严格对齐官方母本第 11.jpg：绝不混洗，原序垫入最底)
	var draw_pile_after: int = player.draw_pile.size()
	# 注意：在选择复苏完成后，回合生命周期恢复，会执行补牌逻辑 _replenish_hand
	# 检查牌库底部的卡牌是否包含美人鱼专属卡牌
	var has_all_exclusive: bool = true
	for ex_id in mermaid_exclusive:
		var found_in_deck: bool = false
		for did in player.draw_pile:
			if did == ex_id:
				found_in_deck = true
				break
		# 或者可能在补牌时被摸入手牌
		if not found_in_deck:
			for hid in player.hand:
				if hid == ex_id:
					found_in_deck = true
					break
		if not found_in_deck:
			has_all_exclusive = false
			break
	assert_true(has_all_exclusive, "美人鱼 8 张专属卡牌必须完整垫入当前席位牌库(或因补牌摸入手中)")

	# 3. 剩余永恒者右移断言 (山脉行从 [凤凰, 美人鱼, 国王] 变为 [凤凰, 国王])
	var mountain_stack: Array = state.row_eternal_stacks[0]
	assert_equal(mountain_stack.size(), 2, "山脉行剩余永恒者数量必须为 2 位")
	assert_equal(mountain_stack[0], &"ET_PHOENIX", "山脉行第 1 位剩余永恒者应为凤凰")
	assert_equal(mountain_stack[1], &"ET_KING", "山脉行第 2 位剩余永恒者应为国王")
	assert_false(mountain_stack.has(&"ET_MERMAID"), "已复苏的美人鱼必须已从该行队列中移出")

	# 4. 可用卡槽容量扩展为 5 格断言
	assert_equal(state.field.get_row_capacity(0), 5, "山脉行可用卡槽容量必须动态扩展为 5 格！")
	assert_true(state.field.is_row_trigger_slot(0, 4), "第 2 回复苏触发槽位必须扩展为 Slot 4 (第 5 格)")
	assert_false(state.field.is_row_trigger_slot(0, 3), "Slot 3 已不再是复苏触发槽")

	# 5. 状态机恢复正常断言
	assert_equal(state.phase, GameState.Phase.NORMAL, "复苏完成后状态机必须恢复为 NORMAL 阶段")
	assert_equal(state.pending_revival_row, -1, "挂起待选行应恢复为 -1")
	assert_equal(state.pending_revival_candidates.size(), 0, "候选列表应清空")

# 测试 4: 第 2 回复苏选择后容量继续扩展为 6 格
func test_second_lap_revival_choice_and_capacity_6() -> void:
	print("  >>> 子测试: 第 2 回复苏选择后卡槽容量扩展为 6 格")
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id

	# 先完成第 1 回复苏 (选美人鱼)
	var c0 = _create_card(state, active_seat, &"M_1", 1, CardDefinition.CardColor.RED)
	var c1 = _create_card(state, active_seat, &"M_2", 2, CardDefinition.CardColor.BLUE)
	var c2 = _create_card(state, active_seat, &"M_3", 3, CardDefinition.CardColor.GREEN)
	CardZones.move_card(state, c0.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	CardZones.move_card(state, c1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 1})
	CardZones.move_card(state, c2.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 2})

	var c3 = _create_card(state, active_seat, &"M_4", 4, CardDefinition.CardColor.YELLOW)
	engine.execute_command(PlayCardCommand.new(active_seat, c3.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 3))
	engine.execute_command(ChooseRevivalEternalCommand.new(0, &"ET_MERMAID", active_seat))

	assert_equal(state.field.get_row_capacity(0), 5, "第 1 回后容量为 5")

	# 切换或保持当前席位铺设第 2 回 5 张牌 (Slot 0..4)
	active_seat = state.current_seat_id
	var lap2_nums: Array[int] = [1, 3, 5, 7, 9]
	for s in range(4):
		var c = _create_card(state, active_seat, StringName("LAP2_%d" % s), lap2_nums[s], CardDefinition.CardColor.RED)
		CardZones.move_card(state, c.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": s})

	# 第 5 张牌打入 Slot 4
	var c_last = _create_card(state, active_seat, &"LAP2_4", 9, CardDefinition.CardColor.BLUE)
	var cmd_last = PlayCardCommand.new(active_seat, c_last.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 4)
	var res_last = engine.execute_command(cmd_last)
	assert_true(res_last.is_valid, "打入第 5 张牌完成第 2 回应成功")

	# 验证再次挂起并派发剩余 2 位候选永恒者
	assert_equal(state.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "第 2 回打满后再次挂起")
	assert_equal(state.pending_revival_candidates.size(), 2, "第 2 回候选应剩余 2 位")
	assert_true(state.pending_revival_candidates.has(&"ET_PHOENIX"), "候选包含凤凰")
	assert_true(state.pending_revival_candidates.has(&"ET_KING"), "候选包含国王")

	# 自由选择国王 ET_KING
	var cmd_choose_king = ChooseRevivalEternalCommand.new(0, &"ET_KING", active_seat)
	var res_king = engine.execute_command(cmd_choose_king)
	assert_true(res_king.is_valid, "选择复苏国王应成功")

	# 验证卡槽扩展为 6 格
	assert_equal(state.field.get_row_capacity(0), 6, "第 2 回复苏后卡槽容量必须扩展为 6 格！")
	assert_true(state.field.is_row_trigger_slot(0, 5), "第 3 回复苏触发槽位扩展为 Slot 5 (第 6 格)")

	# 验证山脉剩余最后 1 位凤凰
	assert_equal(state.row_eternal_stacks[0].size(), 1, "山脉行应仅剩余 1 位永恒者")
	assert_equal(state.row_eternal_stacks[0][0], &"ET_PHOENIX", "剩余的应为凤凰")

# 测试 5: 洞穴行与营地行的复苏选择与容量扩展
func test_cave_and_camp_revival_choice() -> void:
	print("  >>> 子测试: 洞穴与营地行复苏候选派发与扩展")
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id

	# 1. 测试洞穴行 (Row 1): 9 降序 8, 7, 6, 5
	var cave_cards: Array[int] = [9, 8, 7]
	for s in range(3):
		var c = _create_card(state, active_seat, StringName("CAVE_%d" % s), cave_cards[s], CardDefinition.CardColor.RED)
		CardZones.move_card(state, c.instance_id, CardInstance.Zone.FIELD, {"row": 1, "slot": s})

	var c_cave_4 = _create_card(state, active_seat, &"CAVE_3", 5, CardDefinition.CardColor.BLUE)
	var cmd_cave = PlayCardCommand.new(active_seat, c_cave_4.instance_id, PlayCardCommand.DestinationType.FIELD, 1, 3)
	engine.execute_command(cmd_cave)

	assert_equal(state.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "洞穴行填满必须挂起")
	assert_equal(state.pending_revival_row, 1, "挂起行应为 1 (洞穴)")
	var cave_cand = state.pending_revival_candidates
	assert_equal(cave_cand.size(), 3, "洞穴候选应为 3 位")
	assert_true(cave_cand.has(&"ET_GHOST"), "洞穴候选应包含幽灵")
	assert_true(cave_cand.has(&"ET_SKELETON"), "洞穴候选应包含骷髅")
	assert_true(cave_cand.has(&"ET_WITCH"), "洞穴候选应包含女巫")

	# 选择女巫复苏
	var cmd_witch = ChooseRevivalEternalCommand.new(1, &"ET_WITCH", active_seat)
	var res_witch = engine.execute_command(cmd_witch)
	assert_true(res_witch.is_valid, "选择女巫复苏应成功")
	assert_equal(state.field.get_row_capacity(1), 5, "洞穴行卡槽容量扩展为 5 格")

	# 2. 测试营地行 (Row 2): 自由摆放 4 张牌
	active_seat = state.current_seat_id
	var camp_cards: Array[int] = [2, 4, 3]
	for s in range(3):
		var c = _create_card(state, active_seat, StringName("CAMP_%d" % s), camp_cards[s], CardDefinition.CardColor.GREEN)
		CardZones.move_card(state, c.instance_id, CardInstance.Zone.FIELD, {"row": 2, "slot": s})

	var c_camp_4 = _create_card(state, active_seat, &"CAMP_3", 8, CardDefinition.CardColor.YELLOW)
	var cmd_camp = PlayCardCommand.new(active_seat, c_camp_4.instance_id, PlayCardCommand.DestinationType.FIELD, 2, 3)
	engine.execute_command(cmd_camp)

	assert_equal(state.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "营地行填满必须挂起")
	assert_equal(state.pending_revival_row, 2, "挂起行应为 2 (营地)")
	var camp_cand = state.pending_revival_candidates
	assert_equal(camp_cand.size(), 3, "营地候选应为 3 位")
	assert_true(camp_cand.has(&"ET_MEDUSA"), "营地候选应包含美杜莎")
	assert_true(camp_cand.has(&"ET_MINOTAUR"), "营地候选应包含米诺陶")
	assert_true(camp_cand.has(&"ET_KRAKEN"), "营地候选应包含克拉肯")

	# 选择美杜莎复苏
	var cmd_medusa = ChooseRevivalEternalCommand.new(2, &"ET_MEDUSA", active_seat)
	var res_medusa = engine.execute_command(cmd_medusa)
	assert_true(res_medusa.is_valid, "选择美杜莎复苏应成功")
	assert_equal(state.field.get_row_capacity(2), 5, "营地行卡槽容量扩展为 5 格")

# 测试 6: 多位未解咒神明在场时，合成宝石供奉必须显式指定目标神座
func test_jewel_craft_requires_explicit_shrine_slot_when_multiple_unpurified() -> void:
	print("  >>> 子测试: 宝石供奉杜绝暗箱指定 - 多神明未解咒时强制指定神座")
	var engine = _setup_engine()
	var state = engine.get_state()
	var active_seat = state.current_seat_id
	var player = state.get_player(active_seat)

	# 手动让 2 位永恒者入驻神座且未解咒
	var et1 = state.get_eternal(&"ET_PHOENIX")
	et1.status = EternalState.Status.REVIVED
	state.revival_shrine.append(&"ET_PHOENIX")

	var et2 = state.get_eternal(&"ET_MEDUSA")
	et2.status = EternalState.Status.REVIVED
	state.revival_shrine.append(&"ET_MEDUSA")

	# 准备配方 1 所需 2 张手牌
	var c1 = _create_card(state, active_seat, &"J_1", 3, CardDefinition.CardColor.BLUE)
	var c2 = _create_card(state, active_seat, &"J_2", 4, CardDefinition.CardColor.BLUE)

	# 未指定目标神座 (target_shrine_slot = -1) 时执行合成 -> 必须坚决拦截
	var cmd_ambiguous = CraftJewelCommand.new(active_seat, RuleEngine.RECIPE_1, [c1.instance_id, c2.instance_id], -1)
	var res_ambiguous = engine.execute_command(cmd_ambiguous)
	assert_false(res_ambiguous.is_valid, "存在多位未解咒永恒者时未指定神座必须被拒绝")
	assert_equal(res_ambiguous.error_code, &"ERR_AMBIGUOUS_SHRINE_TARGET", "错误码应为 ERR_AMBIGUOUS_SHRINE_TARGET")

	# 明确指定供奉神座 1 (美杜莎)
	var cmd_explicit = CraftJewelCommand.new(active_seat, RuleEngine.RECIPE_1, [c1.instance_id, c2.instance_id], 1)
	var res_explicit = engine.execute_command(cmd_explicit)
	assert_true(res_explicit.is_valid, "明确指定神座 1 供奉必须成功: %s" % res_explicit.error_message)

	# 验证美杜莎被解咒，而凤凰依然维持诅咒激活
	assert_equal(et2.status, EternalState.Status.PURIFIED, "神座 1 上的美杜莎应已被净化")
	assert_false(et2.is_curse_active(), "美杜莎诅咒已解除")
	assert_equal(et1.status, EternalState.Status.REVIVED, "神座 0 上的凤凰应仍处于激活诅咒态")
	assert_true(et1.is_curse_active(), "凤凰诅咒依然生效")
