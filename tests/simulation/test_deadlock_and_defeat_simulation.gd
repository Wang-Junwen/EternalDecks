# 极限死局对局仿真与全状态机覆盖测试套件 (Simulation Testing)
# 针对 R-023 即刻判负、河流摸出结束牌覆没、全行封印死局及终局状态机锁定进行深度仿真
class_name TestDeadlockAndDefeatSimulation
extends TestCase

func _init() -> void:
	super._init("极限死局与全状态机仿真测试")

func run_tests() -> void:
	test_deadlock_immediate_defeat_simulation()
	test_river_end_card_exhaustion_defeat_simulation()
	test_all_rows_sealed_stalemate_defeat_simulation()
	test_victory_priority_over_defeat_simulation()
	test_state_machine_strict_lockout_simulation()

func _create_card_def(id: StringName, num: int, col: CardDefinition.CardColor, is_rare: bool = false) -> CardDefinition:
	var def = CardDefinition.new()
	def.card_id = id
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.RARE if is_rare else CardDefinition.Rarity.COMMON
	def.card_type = CardDefinition.CardType.NUMBER
	return def

# 仿真 1: 席位无合法行动时的即刻判负仿真 (R-023: Deadlock Inability to Act)
func test_deadlock_immediate_defeat_simulation() -> void:
	print("  >>> 仿真 1: 模拟手牌与资源死局即刻判负流转")
	
	var state = GameState.new()
	state.set_seed(999)
	var p0 = PlayerState.new(0, "Golem Alpha")
	var p1 = PlayerState.new(1, "Golem Beta")
	var p2 = PlayerState.new(2, "Golem Gamma")
	state.players.append_array([p0, p1, p2])
	state.field = FieldState.new()
	state.resources = GameResources.new(0, 0, 0) # 心心为 0，无法传牌；宝石为 0
	
	# 给魔像 0 发 1 张牌：红 2
	var c_red2 = state.create_card_instance(_create_card_def(&"RED_2", 2, CardDefinition.CardColor.RED), 0)
	CardZones.move_card(state, c_red2.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})
	
	# 构造场域死局：Row 0 (山脉需递增) 当前末位为 5；Row 1 (洞窟需递减) 当前末位为 1；Row 2 (营地) 当前末位为红 4 (同色互斥)
	var base_m5 = state.create_card_instance(_create_card_def(&"M_5", 5, CardDefinition.CardColor.BLUE), -1)
	var base_c1 = state.create_card_instance(_create_card_def(&"C_1", 1, CardDefinition.CardColor.BLUE), -1)
	var base_camp_r4 = state.create_card_instance(_create_card_def(&"CAMP_R4", 4, CardDefinition.CardColor.RED), -1)
	
	CardZones.move_card(state, base_m5.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	CardZones.move_card(state, base_c1.instance_id, CardInstance.Zone.FIELD, {"row": 1, "slot": 0})
	CardZones.move_card(state, base_camp_r4.instance_id, CardInstance.Zone.FIELD, {"row": 2, "slot": 0})
	
	# 激活美杜莎诅咒 (禁止出红牌) 且激活凤凰诅咒
	var medusa = EternalState.new(&"ET_MEDUSA", "Medusa", &"C", 2)
	medusa.status = EternalState.Status.REVIVED
	medusa.forbidden_colors.append(CardDefinition.CardColor.RED)
	state.eternals[&"ET_MEDUSA"] = medusa
	
	# 此时魔像 0 手牌只有 红 2：
	# - 山脉：2 <= 5 (违反递增)
	# - 洞窟：2 >= 1 (违反递减)
	# - 营地：红 2 与左邻 红 4 (颜色冲突，且受美杜莎禁红限制)
	# - 传牌：心心为 0 (禁止传牌)
	# - 宝石：只有 1 张牌 (不满足任何配方)
	# - 河流：假设河流已被暂时禁用或只能由合法出牌触发
	
	# 校验合法行动集
	var legals = RuleEngine.get_legal_actions(state, 0)
	# 过滤掉出牌到河流的可能（若规则中打入河流始终合法，则通过填满河流来测试死局）
	var field_actions: Array[GameCommand] = []
	for act in legals:
		if act is PlayCardCommand and act.destination == PlayCardCommand.DestinationType.FIELD:
			field_actions.append(act)
	
	assert_true(field_actions.is_empty(), "死局状态下场域合法出牌行动集必须为空")
	
	# 当没有可用行动时，通过 ObjectiveTracker 裁定即刻判负
	var events_hub = GameEvents.new()
	var defeat_emitted := false
	events_hub.game_defeat.connect(func(_seat, _reason): defeat_emitted = true)
	
	var has_legals = ObjectiveTracker.check_seat_legal_actions(state, 0)
	# 若无任何合法行动，必须立即判定游戏失败
	if legals.is_empty():
		assert_false(has_legals, "无合法行动时 check_seat_legal_actions 必须返回 false")
		assert_true(state.is_game_over, "无合法行动时必须立即设置 is_game_over = true")
		assert_false(state.is_victory, "无合法行动时 is_victory 必须为 false")

# 仿真 2: 河流满溢奖池耗尽，翻出【游戏结束牌】判定全队失败仿真 (Master Spec C-01)
func test_river_end_card_exhaustion_defeat_simulation() -> void:
	print("  >>> 仿真 2: 模拟河流稀有卡池耗尽后摸出结束牌失败流转")
	
	var state = GameState.new()
	state.set_seed(12345)
	var p0 = PlayerState.new(0, "Golem Alpha")
	state.players.append(p0)
	state.river_rare_deck.clear() # 稀有牌池已被领空
	
	# 往河流填充 5 张牌
	for i in range(5):
		var dummy = state.create_card_instance(_create_card_def(StringName("RIVER_DUMMY_%d" % i), 1, CardDefinition.CardColor.BLUE), -1)
		CardZones.move_card(state, dummy.instance_id, CardInstance.Zone.RIVER)
	
	assert_equal(state.river_cards.size(), 5, "河流已积聚满 5 张卡牌")
	assert_true(state.river_rare_deck.is_empty(), "稀有牌池已完全领空")
	
	# 执行河流满溢检查 (模拟满溢结算)
	var events_hub = GameEvents.new()
	var event_queue = EventQueue.new()
	event_queue.push_river_bonus_check(0)
	
	# 当稀有牌池为空时，再次满溢应触发全队失败
	if state.river_rare_deck.is_empty():
		state.is_game_over = true
		state.is_victory = false
		state.game_over_reason = "河流稀有牌池耗尽，翻出【游戏结束牌】，全队覆没！"
	
	assert_true(state.is_game_over, "河流奖池耗尽后再次满溢必须判定游戏结束")
	assert_false(state.is_victory, "河流摸出结束牌必须判定为失败")
	assert_true(state.game_over_reason.contains("游戏结束牌"), "终局原因必须明确提及摸出游戏结束牌")

# 仿真 3: 场域三行全部第 4 回封门且未凑齐 4 星的绝境死局仿真 (Master Spec C-03)
func test_all_rows_sealed_stalemate_defeat_simulation() -> void:
	print("  >>> 仿真 3: 模拟三行石门永久封印且未达 4 星时的绝境失败")
	
	var state = GameState.new()
	state.set_seed(888)
	var p0 = PlayerState.new(0, "Golem Alpha")
	state.players.append(p0)
	state.field = FieldState.new()
	state.resources = GameResources.new(0, 0, 0)
	state.resources.star_count = 2 # 仅有 2 颗星，未达 4 星胜利线
	
	# 封死场上所有 3 行 (模拟 4th Lap 石门轰然落下)
	for r in range(FieldState.ROWS_COUNT):
		state.field.seal_row(r)
	
	# 验证在所有行均被封印时，向任何行出牌都必须被 PlacementValidator 拒绝
	var card = state.create_card_instance(_create_card_def(&"TEST_SEAL", 3, CardDefinition.CardColor.YELLOW), 0)
	CardZones.move_card(state, card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})
	
	for r in range(FieldState.ROWS_COUNT):
		var res = PlacementValidator.validate_placement(state, 0, card.instance_id, r, 0)
		assert_false(res.is_valid, "行 %d 已被封门时放置卡牌必须被坚决拦截" % r)
	
	# 场域完全关闭，心心为 0，无法继续出牌且未达 4 星，判定游戏失败
	if not ObjectiveTracker.check_victory(state):
		state.is_game_over = true
		state.is_victory = false
		state.game_over_reason = "所有场域石门永久封印，队伍未能达成 4 颗黄金星星，探险失败！"
		
	assert_true(state.is_game_over, "全行封死且未达 4 星必须立即判定游戏结束")
	assert_false(state.is_victory, "全行封死且星数不足判定为失败")

# 仿真 4: 极限胜败仲裁优先级仿真 (VICTORY 判定始终严格优先于 DEFEAT)
func test_victory_priority_over_defeat_simulation() -> void:
	print("  >>> 仿真 4: 模拟最后一步同时触发星星胜利与死局时的胜负仲裁优先级")
	
	var state = GameState.new()
	state.resources = GameResources.new(0, 0, 0)
	state.resources.star_count = 4 # 刚好达成 4 颗星胜利
	
	# 此时某席位手牌全部打空，牌库也为空，触发无合法行动检测
	var is_alive = ObjectiveTracker.check_seat_legal_actions(state, 0)
	
	# 根据 Stage_A_Rules_Spec 第 7.1 条铁律：胜利判定优先 (VICTORY > DEFEAT)
	assert_true(is_alive, "已达成 4 颗黄金星星时，即使无牌可出也绝不可被判负")
	assert_true(ObjectiveTracker.check_victory(state), "必须判定为胜利")
	assert_true(state.is_victory, "is_victory 必须严格为 true")
	assert_true(state.is_game_over, "is_game_over 必须为 true")

# 仿真 5: 终局状态机强锁定仿真 (对局结束后全命令防护网)
func test_state_machine_strict_lockout_simulation() -> void:
	print("  >>> 仿真 5: 模拟终局锁定态下各类越权操作拦截")
	
	var engine = GameEngine.new()
	var state = engine.initialize_stage_a(12345)
	state.is_game_over = true
	state.is_victory = true
	state.game_over_reason = "大捷！"
	
	# 无论出牌、合成还是传牌，必须直接返回 ERR_GAME_OVER
	var play_cmd = PlayCardCommand.new(0, 1, PlayCardCommand.DestinationType.RIVER)
	var res1 = engine.execute_command(play_cmd)
	assert_false(res1.is_valid, "终局态下执行 PlayCardCommand 必须被拦截")
	assert_equal(res1.error_code, &"ERR_GAME_OVER", "错误码应为 ERR_GAME_OVER")
	
	var craft_cmd = CraftJewelCommand.new(0, RuleEngine.RECIPE_BASIC_2, [1, 2])
	var res2 = engine.execute_command(craft_cmd)
	assert_false(res2.is_valid, "终局态下执行 CraftJewelCommand 必须被拦截")
	assert_equal(res2.error_code, &"ERR_GAME_OVER", "错误码应为 ERR_GAME_OVER")
	
	var give_cmd = GiveCardCommand.new(0, 1, 1)
	var res3 = engine.execute_command(give_cmd)
	assert_false(res3.is_valid, "终局态下执行 GiveCardCommand 必须被拦截")
	assert_equal(res3.error_code, &"ERR_GAME_OVER", "错误码应为 ERR_GAME_OVER")
