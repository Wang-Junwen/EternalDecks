# BUG-012 至 BUG-024 核心规则与官方母本合规专项回归测试套件
extends "res://tests/framework/test_case.gd"

func _init() -> void:
	super("BUG-012~024 官方母本合规与核心规则专项回归测试")

func run_tests() -> void:
	test_bug_012_mountain_fourth_lap_seals_and_replaces_cave_with_camp()
	test_bug_013_shrine_slot_purification_and_skip_slot_no_star()
	test_bug_014_dual_color_180_rotation_and_edge_color_matching()
	test_bug_015_river_rare_wild_deer_cards_in_deck()
	test_bug_016_workshop_recipe_8_with_multiple_rare_wild_cards()
	test_bug_018_row_fourth_lap_cards_physically_retained_not_discarded()
	test_bug_019_valley_desert_swamp_terrain_rules()
	test_bug_020_eternal_deck_specs_and_ability_cards()
	test_bug_021_d4_random_selection_and_mummy_vampire_curses()
	test_bug_022_expert_mode_river_purple_star_cards()
	test_bug_023_secondary_golem_cross_turn_use_insight()
	test_bug_024_mountain_9_and_cave_1_extreme_value_bypass_with_r_card()

# 辅助方法：创建隔离测试环境
func _create_test_env() -> GameEngine:
	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 42)
	return engine

func _create_card(state: GameState, seat_id: int, num: int, col: CardDefinition.CardColor) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("TEST_CARD_%d_%d_%d" % [seat_id, num, int(col)])
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	def.card_type = CardDefinition.CardType.NUMBER
	var inst := state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

# -----------------------------------------------------------------------------
# 【BUG-012】验证山脉第 4 回封门奖励生成营地奖励卡实体并挂起状态机 (Task #81 官方母本定本)
# -----------------------------------------------------------------------------
func test_bug_012_mountain_fourth_lap_seals_and_replaces_cave_with_camp() -> void:
	var engine := _create_test_env()
	var state := engine.get_state()

	assert_equal(state.field.get_row_terrain(FieldState.ROW_CAVE), FieldState.TERRAIN_CAVE, "中层行初始应为洞穴")
	var deck_before_size: int = state.players[0].draw_pile.size()

	# 模拟山脉行达成第 4 回封印
	state.field.row_laps[FieldState.ROW_MOUNTAIN] = 3
	state.field.complete_and_seal_row(FieldState.ROW_MOUNTAIN)
	ActionResolver._handle_row_completed(state, FieldState.ROW_MOUNTAIN, 0, null)

	# 验证 Task #81 官方定本：生成待放置营地奖励卡实体并挂起状态机，不机械永久替换洞穴地形
	assert_true(state.pending_camp_reward_card_id > 0, "BUG-012 / Task #81: 山脉第 4 回封印必须生成营地奖励卡实体")
	assert_equal(state.phase, GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "状态机必须挂起进入 AWAITING_CAMP_REWARD_TARGET")
	assert_equal(state.pending_camp_reward_seat, 0, "营地卡获得席位必须为触发席位 0")
	# 验证绝无塞入伪造的黄色 5 号牌
	assert_equal(state.players[0].draw_pile.size(), deck_before_size, "BUG-012: 牌库中绝不可塞入伪造的黄色 5 号普通牌")

# -----------------------------------------------------------------------------
# 【BUG-013】验证神座物理槽位 0~2 连续供奉才得星 1，跳位不给星 1
# -----------------------------------------------------------------------------
func test_bug_013_shrine_slot_purification_and_skip_slot_no_star() -> void:
	var engine := _create_test_env()
	var state := engine.get_state()

	state.revival_shrine = [&"ET_PHOENIX", &"ET_SKELETON", &"ET_MEDUSA", &"ET_MINOTAUR"]
	var et0 = state.get_eternal(&"ET_PHOENIX")
	var et1 = state.get_eternal(&"ET_SKELETON")
	var et2 = state.get_eternal(&"ET_MEDUSA")
	var et3 = state.get_eternal(&"ET_MINOTAUR")

	# 仅供奉槽位 0, 1, 3 (跳过 2)，净化总数虽然为 3，但前排 0~2 未全净化
	et0.status = EternalState.Status.PURIFIED
	et1.status = EternalState.Status.PURIFIED
	et3.status = EternalState.Status.PURIFIED
	ObjectiveTracker.evaluate_stars(state, null)
	assert_false(state.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_1), "BUG-013: 跳位供奉槽位 0,1,3 时严禁激活星 1")

	# 供奉槽位 2
	et2.status = EternalState.Status.PURIFIED
	ObjectiveTracker.evaluate_stars(state, null)
	assert_true(state.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_1), "BUG-013: 槽位 0,1,2 全部净化时正确激活星 1")

# -----------------------------------------------------------------------------
# 【BUG-014】验证双色卡 180° 旋转朝向与边缘接触比对
# -----------------------------------------------------------------------------
func test_bug_014_dual_color_180_rotation_and_edge_color_matching() -> void:
	var engine := _create_test_env()
	var state := engine.get_state()

	# 场域槽位 0 放一张纯黄色卡牌
	var card_yellow := _create_card(state, 0, 2, CardDefinition.CardColor.YELLOW)
	CardZones.move_card(state, card_yellow.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})

	# 创建一张红-黄双色卡牌 (未旋转时：左红、右黄)
	var dual_def := CardDefinition.new()
	dual_def.card_id = &"DUAL_RED_YELLOW"
	dual_def.card_type = CardDefinition.CardType.DUAL_COLOR
	dual_def.number_value = 5
	dual_def.primary_color = CardDefinition.CardColor.RED
	dual_def.secondary_color = CardDefinition.CardColor.YELLOW
	var dual_card := state.create_card_instance(dual_def, 0)
	CardZones.move_card(state, dual_card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})

	# 尝试直接打出未旋转的红黄双色卡到槽位 1：左邻右边缘为 YELLOW，双色卡左边缘为 RED，两者不冲突！
	var res_normal = PlacementValidator.validate_placement(state, 0, dual_card.instance_id, 0, 1)
	assert_true(res_normal.is_valid, "BUG-014: 未旋转时左边缘为红，与左邻黄牌边缘不冲突，应合法")

	# 旋转 180°：左边缘变成 YELLOW，与左邻黄牌产生接触面同色冲突！
	dual_card.is_rotated = true
	var res_rotated = PlacementValidator.validate_placement(state, 0, dual_card.instance_id, 0, 1)
	assert_false(res_rotated.is_valid, "BUG-014: 旋转 180° 后左边缘为黄，与左邻黄牌冲突，应被拒绝")
	assert_equal(res_rotated.error_code, &"ERR_SAME_COLOR_ADJACENT", "错误码应为 ERR_SAME_COLOR_ADJACENT")

# -----------------------------------------------------------------------------
# 【BUG-015】验证河流奖池还原为万能神鹿 R 牌
# -----------------------------------------------------------------------------
func test_bug_015_river_rare_wild_deer_cards_in_deck() -> void:
	var engine := _create_test_env()
	var state := engine.get_state()

	assert_equal(state.river_rare_deck.size(), 4, "河流稀有牌堆总数应为 4 张 (3 R 牌 + 1 结束牌)")
	for i in range(3):
		var card_id: int = state.river_rare_deck[i]
		var card := state.get_card(card_id)
		assert_true(card.is_rare_wild(), "BUG-015: 前 3 张卡牌必须具备 is_rare_wild 万能通配属性")
		assert_equal(card.definition.card_type, CardDefinition.CardType.RARE, "卡牌类型应为 RARE")

# -----------------------------------------------------------------------------
# 【BUG-016】验证使用 1 张至 3 张万能 R 牌合成配方 8 (1・5・9)
# -----------------------------------------------------------------------------
func test_bug_016_workshop_recipe_8_with_multiple_rare_wild_cards() -> void:
	var engine := _create_test_env()
	var state := engine.get_state()

	# 确保神殿有未解咒神明
	state.revival_shrine = [&"ET_PHOENIX"]
	var phoenix := state.get_eternal(&"ET_PHOENIX")
	phoenix.status = EternalState.Status.REVIVED

	# 材料 1: 真实数字 5
	var card_5 := _create_card(state, 0, 5, CardDefinition.CardColor.BLUE)

	# 材料 2 & 3: 两张万能 R 牌 (通配替代 1 和 9)
	var r1_def := CardDefinition.new()
	r1_def.card_id = &"TEST_R1"
	r1_def.card_type = CardDefinition.CardType.RARE
	r1_def.rarity = CardDefinition.Rarity.RARE
	var r1 := state.create_card_instance(r1_def, 0)
	CardZones.move_card(state, r1.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})

	var r2_def := CardDefinition.new()
	r2_def.card_id = &"TEST_R2"
	r2_def.card_type = CardDefinition.CardType.RARE
	r2_def.rarity = CardDefinition.Rarity.RARE
	var r2 := state.create_card_instance(r2_def, 0)
	CardZones.move_card(state, r2.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})

	var ings: Array[int] = [card_5.instance_id, r1.instance_id, r2.instance_id]
	var res = RuleEngine.validate_craft_jewel(state, 0, RuleEngine.RECIPE_8, ings, 0)
	assert_true(res.is_valid, "BUG-016: 允许使用 2 张万能 R 牌替代 1 和 9 合成配方 8")

# -----------------------------------------------------------------------------
# 【BUG-018】验证第 4 回封门后场上卡牌物理留存不移入漩涡
# -----------------------------------------------------------------------------
func test_bug_018_row_fourth_lap_cards_physically_retained_not_discarded() -> void:
	var engine := _create_test_env()
	var state := engine.get_state()

	var vortex_before_count: int = state.vortex_cards.size()
	# 模拟山脉行已满 3 圈 (即将进入第 4 回封印)
	state.field.row_laps[FieldState.ROW_MOUNTAIN] = 3
	state.field.row_capacities[FieldState.ROW_MOUNTAIN] = 4
	state.row_eternal_stacks[FieldState.ROW_MOUNTAIN].clear() # 3 位永恒者已复苏入驻神座

	# 预先放置槽位 0, 1, 2 卡牌 (严格递增且颜色互斥)
	var c0 = _create_card(state, 0, 1, CardDefinition.CardColor.RED)
	CardZones.move_card(state, c0.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_MOUNTAIN, "slot": 0})
	var c1 = _create_card(state, 0, 2, CardDefinition.CardColor.BLUE)
	CardZones.move_card(state, c1.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_MOUNTAIN, "slot": 1})
	var c2 = _create_card(state, 0, 3, CardDefinition.CardColor.RED)
	CardZones.move_card(state, c2.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_MOUNTAIN, "slot": 2})

	# 在末槽 3 打入第 4 回末张牌
	var last_card := _create_card(state, 0, 9, CardDefinition.CardColor.YELLOW)
	var cmd := PlayCardCommand.new(0, last_card.instance_id, PlayCardCommand.DestinationType.FIELD, FieldState.ROW_MOUNTAIN, 3)
	var exec_res = engine.execute_command(cmd)
	assert_true(exec_res.is_valid, "打入第 4 回末槽牌应成功")

	# 验证该行已封印且卡牌物理留存在插槽中
	assert_true(state.field.is_row_sealed(FieldState.ROW_MOUNTAIN), "第 4 回完成后山脉行必须永久封门")
	assert_equal(state.field.get_card_at(FieldState.ROW_MOUNTAIN, 3), last_card.instance_id, "BUG-018: 末槽卡牌必须物理留存在插槽内")
	assert_equal(state.vortex_cards.size(), vortex_before_count, "BUG-018: 封印行卡牌绝不可被清除移入漩涡弃牌堆")

# -----------------------------------------------------------------------------
# 【BUG-019】验证进阶三大地形 (山谷/沙漠/沼泽) 规则
# -----------------------------------------------------------------------------
func test_bug_019_valley_desert_swamp_terrain_rules() -> void:
	var engine := _create_test_env()
	var state := engine.get_state()

	# 1. 山谷 (Valley)：仅限偶数 2/4/6/8
	state.field.set_row_terrain(0, FieldState.TERRAIN_VALLEY)
	var card_odd := _create_card(state, 0, 3, CardDefinition.CardColor.RED)
	var res_valley_odd = PlacementValidator.validate_placement(state, 0, card_odd.instance_id, 0, 0)
	assert_false(res_valley_odd.is_valid, "BUG-019: 山谷中打出奇数 3 必须被拦截")
	assert_equal(res_valley_odd.error_code, &"ERR_VALLEY_NOT_EVEN", "错误码应为 ERR_VALLEY_NOT_EVEN")

	var card_even := _create_card(state, 0, 4, CardDefinition.CardColor.RED)
	var res_valley_even = PlacementValidator.validate_placement(state, 0, card_even.instance_id, 0, 0)
	assert_true(res_valley_even.is_valid, "BUG-019: 山谷中打出偶数 4 应合法")

	# 2. 沙漠 (Desert)：相邻数值差必须严格为 1
	state.field.set_row_terrain(1, FieldState.TERRAIN_DESERT)
	var c1_4 := _create_card(state, 0, 4, CardDefinition.CardColor.RED)
	CardZones.move_card(state, c1_4.instance_id, CardInstance.Zone.FIELD, {"row": 1, "slot": 0})

	var c1_6 := _create_card(state, 0, 6, CardDefinition.CardColor.BLUE) # 差为 2
	var res_desert_diff2 = PlacementValidator.validate_placement(state, 0, c1_6.instance_id, 1, 1)
	assert_false(res_desert_diff2.is_valid, "BUG-019: 沙漠中相邻差为 2 必须被拦截")
	assert_equal(res_desert_diff2.error_code, &"ERR_DESERT_NOT_CONSECUTIVE", "错误码应为 ERR_DESERT_NOT_CONSECUTIVE")

	var c1_5 := _create_card(state, 0, 5, CardDefinition.CardColor.BLUE) # 差为 1
	var res_desert_diff1 = PlacementValidator.validate_placement(state, 0, c1_5.instance_id, 1, 1)
	assert_true(res_desert_diff1.is_valid, "BUG-019: 沙漠中相邻差为 1 应合法通过")

	# 3. 沼泽 (Swamp)：仅限 <= 5
	state.field.set_row_terrain(2, FieldState.TERRAIN_SWAMP)
	var c2_7 := _create_card(state, 0, 7, CardDefinition.CardColor.RED)
	var res_swamp_7 = PlacementValidator.validate_placement(state, 0, c2_7.instance_id, 2, 0)
	assert_false(res_swamp_7.is_valid, "BUG-019: 沼泽中打出数值 7 必须被拦截")
	assert_equal(res_swamp_7.error_code, &"ERR_SWAMP_EXCEED_FIVE", "错误码应为 ERR_SWAMP_EXCEED_FIVE")

	var c2_3 := _create_card(state, 0, 3, CardDefinition.CardColor.RED)
	var res_swamp_3 = PlacementValidator.validate_placement(state, 0, c2_3.instance_id, 2, 0)
	assert_true(res_swamp_3.is_valid, "BUG-019: 沼泽中打出数值 3 应合法通过")

# -----------------------------------------------------------------------------
# 【BUG-023】验证单人魔像模式下次要魔像跨回合使用沟通圆片
# -----------------------------------------------------------------------------
func test_bug_023_secondary_golem_cross_turn_use_insight() -> void:
	var engine := _create_test_env()
	var state := engine.get_state()

	# 当前行动席位为魔像 0 (主要魔像)
	assert_equal(state.current_seat_id, 0, "当前席位应为 0")
	var g1 := state.get_player(1) # 次要魔像 1
	assert_equal(g1.insight_tokens, 2, "魔像 1 初始应有 2 枚圆片")

	# 魔像 1 跨回合使用沟通圆片免费抽牌
	var cmd := UseInsightCommand.new(1)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "BUG-023: 单人模式下次要魔像跨回合使用沟通圆片应被允许")
	assert_equal(g1.insight_tokens, 1, "魔像 1 圆片数应扣减为 1")
	assert_equal(state.current_seat_id, 0, "使用圆片不推进回合，当前席位依然为 0")

# -----------------------------------------------------------------------------
# 【BUG-024】验证山脉 9 与洞穴 1 右侧出 R 牌极值破限
# -----------------------------------------------------------------------------
func test_bug_024_mountain_9_and_cave_1_extreme_value_bypass_with_r_card() -> void:
	var engine := _create_test_env()
	var state := engine.get_state()

	# 1. 山脉 9 右侧出 R 牌
	var card_m9 := _create_card(state, 0, 9, CardDefinition.CardColor.RED)
	CardZones.move_card(state, card_m9.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_MOUNTAIN, "slot": 0})

	var r_card_def := CardDefinition.new()
	r_card_def.card_id = &"WILD_DEER_BYPASS_1"
	r_card_def.card_type = CardDefinition.CardType.RARE
	r_card_def.rarity = CardDefinition.Rarity.RARE
	var r_card := state.create_card_instance(r_card_def, 0)
	CardZones.move_card(state, r_card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})

	var res_m = PlacementValidator.validate_placement(state, 0, r_card.instance_id, FieldState.ROW_MOUNTAIN, 1)
	assert_true(res_m.is_valid, "BUG-024: 山脉行 9 的右侧打出万能 R 牌极值破限应合法通过")

	# 2. 洞穴 1 右侧出 R 牌
	var card_c1 := _create_card(state, 0, 1, CardDefinition.CardColor.BLUE)
	CardZones.move_card(state, card_c1.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_CAVE, "slot": 0})

	var res_c = PlacementValidator.validate_placement(state, 0, r_card.instance_id, FieldState.ROW_CAVE, 1)
	assert_true(res_c.is_valid, "BUG-024: 洞穴行 1 的右侧打出万能 R 牌极值破限应合法通过")

# -----------------------------------------------------------------------------
# 【BUG-020】验证永恒者专属 8 张牌库真实清单与能力卡牌配置
# -----------------------------------------------------------------------------
func test_bug_020_eternal_deck_specs_and_ability_cards() -> void:
	var engine := _create_test_env()
	var state := engine.get_state()

	# 1. 验证凤凰 (ET_PHOENIX) 8 张专属卡牌构成
	var phoenix_pool: Array[int] = state.eternal_card_pools.get(&"ET_PHOENIX", [])
	assert_equal(phoenix_pool.size(), 8, "BUG-020: 凤凰初始专属牌库必须严格为 8 张")

	var phoenix_cards: Array[CardInstance] = []
	var has_phoenix_ability: bool = false
	var nums_found: Array[int] = []
	for cid in phoenix_pool:
		var inst: CardInstance = state.get_card(cid)
		phoenix_cards.append(inst)
		if inst.definition.card_type == CardDefinition.CardType.ABILITY:
			has_phoenix_ability = true
			assert_equal(inst.definition.ability_id, &"ABILITY_PHOENIX", "能力卡 ID 应为 ABILITY_PHOENIX")
		else:
			nums_found.append(inst.definition.number_value)

	assert_true(has_phoenix_ability, "BUG-020: 凤凰专属牌中必须包含专属能力卡")
	# 附录 A: 3, 6, 6, 7, 8, 8, 9
	nums_found.sort()
	assert_equal(nums_found, [3, 6, 6, 7, 8, 8, 9], "BUG-020: 凤凰专属卡牌数字列表应与官方附录 A 严格一致")

	# 2. 验证幽灵 (ET_GHOST) 8 张专属卡牌包含 R 牌与专属能力卡
	var ghost_pool: Array[int] = state.eternal_card_pools.get(&"ET_GHOST", [])
	assert_equal(ghost_pool.size(), 8, "BUG-020: 幽灵初始专属牌库必须严格为 8 张")
	var has_ghost_r: bool = false
	var has_ghost_ability: bool = false
	for cid in ghost_pool:
		var inst: CardInstance = state.get_card(cid)
		if inst.is_rare():
			has_ghost_r = true
		if inst.definition.card_type == CardDefinition.CardType.ABILITY:
			has_ghost_ability = true
	assert_true(has_ghost_r, "BUG-020: 幽灵专属牌库中应包含万能神鹿 R 牌")
	assert_true(has_ghost_ability, "BUG-020: 幽灵专属牌库中应包含专属能力牌")

	# 3. 验证美杜莎 (ET_MEDUSA) 8 张专属卡牌包含专属能力卡
	var medusa_pool: Array[int] = state.eternal_card_pools.get(&"ET_MEDUSA", [])
	assert_equal(medusa_pool.size(), 8, "BUG-020: 美杜莎初始专属牌库必须严格为 8 张")
	var has_medusa_ability: bool = false
	for cid in medusa_pool:
		var inst: CardInstance = state.get_card(cid)
		if inst.definition.card_type == CardDefinition.CardType.ABILITY:
			has_medusa_ability = true
	assert_true(has_medusa_ability, "BUG-020: 美杜莎专属牌库中应包含专属能力牌")

# -----------------------------------------------------------------------------
# 【BUG-021】验证 4 面骰剔除机制与木乃伊/吸血鬼诅咒限制
# -----------------------------------------------------------------------------
func test_bug_021_d4_random_selection_and_mummy_vampire_curses() -> void:
	var engine := _create_test_env()
	var state := engine.get_state()

	# 1. 验证木乃伊 (ET_MUMMY) 诅咒：禁黄色与蓝黄双色卡
	var mummy := EternalState.new(&"ET_MUMMY", "木乃伊", &"C", 2)
	mummy.status = EternalState.Status.REVIVED
	mummy.curse_description = "禁止打出黄色与蓝黄双色卡"
	state.eternals[&"ET_MUMMY"] = mummy

	var yellow_card := _create_card(state, 0, 5, CardDefinition.CardColor.YELLOW)
	var res_mummy_y = CurseFilter.validate_field_card(state, yellow_card)
	assert_false(res_mummy_y.is_valid, "BUG-021: 木乃伊诅咒下打出黄色卡牌必须被拦截")

	var by_dual_def := CardDefinition.new()
	by_dual_def.card_id = &"BLUE_YELLOW_TEST_CARD"
	by_dual_def.card_type = CardDefinition.CardType.DUAL_COLOR
	by_dual_def.primary_color = CardDefinition.CardColor.BLUE
	by_dual_def.secondary_color = CardDefinition.CardColor.YELLOW
	var by_card := state.create_card_instance(by_dual_def, 0)
	var res_mummy_by = CurseFilter.validate_field_card(state, by_card)
	assert_false(res_mummy_by.is_valid, "BUG-021: 木乃伊诅咒下打出蓝黄双色卡牌必须被拦截")

	var red_card := _create_card(state, 0, 5, CardDefinition.CardColor.RED)
	var res_mummy_red = CurseFilter.validate_field_card(state, red_card)
	assert_true(res_mummy_red.is_valid, "BUG-021: 木乃伊诅咒下打出红色卡牌应放行")

	# 2. 验证吸血鬼 (ET_VAMPIRE) 诅咒：禁紫色卡牌
	var vampire := EternalState.new(&"ET_VAMPIRE", "吸血鬼", &"B", 1)
	vampire.status = EternalState.Status.REVIVED
	vampire.curse_description = "禁止打出紫色卡牌"
	state.eternals[&"ET_VAMPIRE"] = vampire

	var purple_card := _create_card(state, 0, 3, CardDefinition.CardColor.PURPLE)
	var res_vampire_p = CurseFilter.validate_field_card(state, purple_card)
	assert_false(res_vampire_p.is_valid, "BUG-021: 吸血鬼诅咒下打出紫色卡牌必须被拦截")

	var blue_card := _create_card(state, 0, 3, CardDefinition.CardColor.BLUE)
	var res_vampire_b = CurseFilter.validate_field_card(state, blue_card)
	assert_true(res_vampire_b.is_valid, "BUG-021: 吸血鬼诅咒下打出蓝色卡牌应放行")

	# 3. 验证 4 面骰剔除机制 (randomize_eternals = true)
	var cfg := StageRunConfig.create_solo_golems()
	cfg.randomize_eternals = true
	var engine_d4 := GameEngine.new()
	var state_d4 := engine_d4.initialize_stage_a(cfg, 42)
	assert_equal(state_d4.eternals.size(), 9, "BUG-021: 4 面骰每组 4 选 3 之后，全场必须严格为 9 位永恒者")
	assert_equal(state_d4.row_eternal_stacks[0].size(), 3, "第 0 行必须有 3 位永恒者")
	assert_equal(state_d4.row_eternal_stacks[1].size(), 3, "第 1 行必须有 3 位永恒者")
	assert_equal(state_d4.row_eternal_stacks[2].size(), 3, "第 2 行必须有 3 位永恒者")

# -----------------------------------------------------------------------------
# 【BUG-022】验证专业模式河流奖励区替换为紫色 1/5/9 星星卡牌
# -----------------------------------------------------------------------------
func test_bug_022_expert_mode_river_purple_star_cards() -> void:
	var cfg := StageRunConfig.create_solo_golems()
	cfg.apply_difficulty(StageRunConfig.Difficulty.EXPERT)

	var engine := GameEngine.new()
	var state := engine.initialize_stage_a(cfg, 2026)

	# 河流奖励区牌堆深度应为 4 (3 张奖励卡 + 底层 1 张游戏结束牌)
	assert_equal(state.river_rare_deck.size(), 4, "BUG-022: 专业模式河流奖励区总牌数应为 4 张")

	# 校验前 3 张卡牌全部为紫色 1/5/9 星星牌
	var star_nums: Array[int] = []
	for i in range(3):
		var cid: int = state.river_rare_deck[i]
		var inst: CardInstance = state.get_card(cid)
		assert_equal(inst.definition.primary_color, CardDefinition.CardColor.PURPLE, "BUG-022: 专业模式河流奖励牌必须为紫色")
		star_nums.append(inst.definition.number_value)

	assert_equal(star_nums, [1, 5, 9], "BUG-022: 专业模式河流奖励牌数值必须为 1、5、9")

	# 校验底层为游戏结束牌
	var go_cid: int = state.river_rare_deck[3]
	var go_inst: CardInstance = state.get_card(go_cid)
	assert_equal(go_inst.definition.card_type, CardDefinition.CardType.GAME_OVER_CARD, "BUG-022: 河流奖励堆底层必须为游戏结束牌")
