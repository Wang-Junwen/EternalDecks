class_name TestDifficultyTerrainCycling
extends TestCase

## 标准模式进阶地形堆叠、动态轮替与规则拦截专项测试

const StageRunConfig = preload("res://scripts/core/models/StageRunConfig.gd")
const GameEngine = preload("res://scripts/core/engine/GameEngine.gd")
const GameState = preload("res://scripts/core/models/GameState.gd")
const FieldState = preload("res://scripts/core/models/FieldState.gd")
const CardDefinition = preload("res://scripts/core/models/CardDefinition.gd")
const CardInstance = preload("res://scripts/core/models/CardInstance.gd")
const CardZones = preload("res://scripts/core/zones/CardZones.gd")
const PlacementValidator = preload("res://scripts/core/rules/PlacementValidator.gd")
const TerrainRule = preload("res://scripts/core/rules/TerrainRule.gd")
const ValidationResult = preload("res://scripts/core/rules/ValidationResult.gd")
const ActionResolver = preload("res://scripts/core/engine/ActionResolver.gd")

func _init() -> void:
	super._init("标准模式动态地形堆叠与规则拦截专项测试")

func run_tests() -> void:
	test_standard_mode_terrain_deck_initialization()
	test_novice_mode_static_camp()
	test_terrain_cycling_and_signal_emission()
	test_grassland_rule_interception()
	test_riverside_rule_interception()
	test_forest_and_lake_rules()
	test_field_terrain_serialization()

func test_standard_mode_terrain_deck_initialization() -> void:
	print("  >>> 子测试: 标准模式下层行 4 张地形混洗牌堆初始化")

	var engine: GameEngine = GameEngine.new()
	var cfg: StageRunConfig = StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD)
	assert_true(cfg.dynamic_terrain_bottom, "标准模式 dynamic_terrain_bottom 必须为 true")

	var state: GameState = engine.initialize_stage_a(cfg, 12345)
	assert_not_null(state, "初始化对局状态不应为空")

	# 下层行当前生效地形与剩余牌堆检测
	var current_terrain: StringName = state.field.get_row_terrain(FieldState.ROW_CAMP)
	var expected_all: Array[StringName] = [
		FieldState.TERRAIN_FOREST,
		FieldState.TERRAIN_LAKE,
		FieldState.TERRAIN_GRASSLAND,
		FieldState.TERRAIN_RIVERSIDE
	]
	assert_true(expected_all.has(current_terrain), "下层行当前地形应为 4 大进阶地形之一 (当前: %s)" % String(current_terrain))

	var remaining_count: int = state.field.get_remaining_terrain_count(FieldState.ROW_CAMP)
	assert_equal(remaining_count, 3, "开局取出 1 张后牌堆中应剩余 3 张地形卡")
	assert_true(state.field.has_next_terrain(FieldState.ROW_CAMP), "开局应有备选地形可供轮换")

	# 验证当前生效地形 + 牌堆中 3 张，合计 4 张恰好完整覆盖 4 种进阶地形且无重复
	var full_deck: Array[StringName] = [current_terrain]
	for t in state.field.terrain_decks[FieldState.ROW_CAMP]:
		full_deck.append(t)
	full_deck.sort()
	var expected_sorted: Array[StringName] = expected_all.duplicate()
	expected_sorted.sort()
	assert_equal(full_deck.size(), 4, "标准模式下层地形卡总数应严格为 4 张")
	assert_equal(full_deck, expected_sorted, "下层地形卡集合必须完整包含且仅包含 [forest, lake, grassland, riverside]")

	# 验证未使用的上中层仍为静态地形
	assert_equal(state.field.get_row_terrain(FieldState.ROW_MOUNTAIN), FieldState.TERRAIN_MOUNTAIN, "上层行必须为固定山脉")
	assert_equal(state.field.get_row_terrain(FieldState.ROW_CAVE), FieldState.TERRAIN_CAVE, "中层行必须为固定洞穴")
	assert_equal(state.field.get_remaining_terrain_count(FieldState.ROW_MOUNTAIN), 0, "上层行牌堆为空")
	assert_equal(state.field.get_remaining_terrain_count(FieldState.ROW_CAVE), 0, "中层行牌堆为空")

func test_novice_mode_static_camp() -> void:
	print("  >>> 子测试: 新手模式下层行应保持固定营地且无牌堆")

	var engine: GameEngine = GameEngine.new()
	var cfg: StageRunConfig = StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	assert_false(cfg.dynamic_terrain_bottom, "新手模式 dynamic_terrain_bottom 必须为 false")

	var state: GameState = engine.initialize_stage_a(cfg, 54321)
	assert_equal(state.field.get_row_terrain(FieldState.ROW_CAMP), FieldState.TERRAIN_CAMP, "新手模式下层行必须为固定 camp")
	assert_equal(state.field.get_remaining_terrain_count(FieldState.ROW_CAMP), 0, "新手模式下层行地形牌堆应为空")
	assert_false(state.field.has_next_terrain(FieldState.ROW_CAMP), "新手模式下层行不应有备选地形")

func test_terrain_cycling_and_signal_emission() -> void:
	print("  >>> 子测试: 地形清行轮换生命周期与 terrain_changed 信号派发")

	var engine: GameEngine = GameEngine.new()
	var cfg: StageRunConfig = StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD)
	var state: GameState = engine.initialize_stage_a(cfg, 54321)
	var events: GameEvents = engine.get_events()

	var emitted_signals: Array[Dictionary] = []
	events.terrain_changed.connect(func(row: int, new_t: StringName, old_t: StringName, remaining: int):
		emitted_signals.append({
			"row": row,
			"new_terrain": new_t,
			"old_terrain": old_t,
			"remaining_count": remaining
		})
	)

	# 模拟 Lap 1 复苏清行触发轮替
	var t0: StringName = state.field.get_row_terrain(FieldState.ROW_CAMP)
	var et_id_1: StringName = state.row_eternal_stacks[FieldState.ROW_CAMP][0]
	var ok: bool = ActionResolver.perform_eternal_revival(state, FieldState.ROW_CAMP, et_id_1, 0, events)
	assert_true(ok, "Lap 1 永恒者复苏应成功")

	assert_equal(emitted_signals.size(), 1, "应派发 1 次 terrain_changed 信号")
	var sig1: Dictionary = emitted_signals[0]
	assert_equal(sig1.row, FieldState.ROW_CAMP, "信号行号应为下层行 2")
	assert_equal(sig1.old_terrain, t0, "旧地形应与 t0 匹配")
	assert_equal(sig1.remaining_count, 2, "轮换后牌堆剩余卡数应为 2")
	assert_equal(state.field.get_row_terrain(FieldState.ROW_CAMP), sig1.new_terrain, "当前激活地形已更新为 new_terrain")

	# 模拟 Lap 2 复苏清行触发轮替
	var t1: StringName = state.field.get_row_terrain(FieldState.ROW_CAMP)
	var et_id_2: StringName = state.row_eternal_stacks[FieldState.ROW_CAMP][0]
	ActionResolver.perform_eternal_revival(state, FieldState.ROW_CAMP, et_id_2, 0, events)
	assert_equal(emitted_signals.size(), 2, "应派发第 2 次 terrain_changed 信号")
	var sig2: Dictionary = emitted_signals[1]
	assert_equal(sig2.old_terrain, t1, "第 2 次旧地形应与 t1 匹配")
	assert_equal(sig2.remaining_count, 1, "第 2 次轮换后牌堆剩余卡数应为 1")

	# 模拟 Lap 3 复苏清行触发轮替
	var t2: StringName = state.field.get_row_terrain(FieldState.ROW_CAMP)
	var et_id_3: StringName = state.row_eternal_stacks[FieldState.ROW_CAMP][0]
	ActionResolver.perform_eternal_revival(state, FieldState.ROW_CAMP, et_id_3, 0, events)
	assert_equal(emitted_signals.size(), 3, "应派发第 3 次 terrain_changed 信号")
	var sig3: Dictionary = emitted_signals[2]
	assert_equal(sig3.old_terrain, t2, "第 3 次旧地形应与 t2 匹配")
	assert_equal(sig3.remaining_count, 0, "第 3 次轮换后牌堆剩余卡数应为 0")
	assert_false(state.field.has_next_terrain(FieldState.ROW_CAMP), "牌堆已耗尽，不再有后续地形")

	# 验证在牌堆耗尽后再次尝试轮换，不会有新卡弹出且保持原状
	var cycle_empty_res: Dictionary = state.field.cycle_row_terrain(FieldState.ROW_CAMP)
	assert_false(cycle_empty_res.get("cycled", true), "牌堆耗尽后 cycle_row_terrain 应返回 cycled=false")
	assert_equal(cycle_empty_res.get("new_terrain"), sig3.new_terrain, "牌堆耗尽后地形保持不变")
	assert_equal(emitted_signals.size(), 3, "牌堆耗尽后不应再派发 terrain_changed 信号")

func test_grassland_rule_interception() -> void:
	print("  >>> 子测试: 草原地形规则拦截 (严禁打出 5/6/7)")

	var engine: GameEngine = GameEngine.new()
	var state: GameState = engine.initialize_stage_a(null, 111)

	# 明确设置下层行为草原
	state.field.set_row_terrain(FieldState.ROW_CAMP, FieldState.TERRAIN_GRASSLAND)

	# 创建测试卡牌: 1, 2, 3, 4, 5, 6, 7, 8, 9
	var card_5: CardInstance = _create_test_card(state, 5, CardDefinition.CardColor.RED, 0)
	var card_6: CardInstance = _create_test_card(state, 6, CardDefinition.CardColor.BLUE, 0)
	var card_7: CardInstance = _create_test_card(state, 7, CardDefinition.CardColor.GREEN, 0)
	var card_1: CardInstance = _create_test_card(state, 1, CardDefinition.CardColor.YELLOW, 0)
	var card_2: CardInstance = _create_test_card(state, 2, CardDefinition.CardColor.RED, 0)
	var card_3: CardInstance = _create_test_card(state, 3, CardDefinition.CardColor.BLUE, 0)
	var card_4: CardInstance = _create_test_card(state, 4, CardDefinition.CardColor.GREEN, 0)
	var card_8: CardInstance = _create_test_card(state, 8, CardDefinition.CardColor.RED, 0)
	var card_9: CardInstance = _create_test_card(state, 9, CardDefinition.CardColor.YELLOW, 0)

	# 首槽 (Slot 0) 测试: 5, 6, 7 必须被拦截
	var res_5: ValidationResult = PlacementValidator.validate_placement(state, 0, card_5.instance_id, FieldState.ROW_CAMP, 0)
	assert_false(res_5.is_valid, "草原首槽打出 5 必须被拦截")
	assert_equal(res_5.error_code, &"ERR_GRASSLAND_FORBIDDEN_NUM", "错误码应为 ERR_GRASSLAND_FORBIDDEN_NUM")
	assert_true(res_5.error_message.contains("严禁打出 5/6/7"), "错误提示必须包含'严禁打出 5/6/7'")
	assert_true(res_5.hint_message.contains("1/2/3/4/8/9"), "错误详情必须包含合法数字范围说明")

	var res_6: ValidationResult = PlacementValidator.validate_placement(state, 0, card_6.instance_id, FieldState.ROW_CAMP, 0)
	assert_false(res_6.is_valid, "草原首槽打出 6 必须被拦截")
	assert_equal(res_6.error_code, &"ERR_GRASSLAND_FORBIDDEN_NUM", "错误码应为 ERR_GRASSLAND_FORBIDDEN_NUM")

	var res_7: ValidationResult = PlacementValidator.validate_placement(state, 0, card_7.instance_id, FieldState.ROW_CAMP, 0)
	assert_false(res_7.is_valid, "草原首槽打出 7 必须被拦截")
	assert_equal(res_7.error_code, &"ERR_GRASSLAND_FORBIDDEN_NUM", "错误码应为 ERR_GRASSLAND_FORBIDDEN_NUM")

	# 首槽打出 1, 2, 3, 4, 8, 9 均允许
	for c in [card_1, card_2, card_3, card_4, card_8, card_9]:
		var res: ValidationResult = PlacementValidator.validate_placement(state, 0, c.instance_id, FieldState.ROW_CAMP, 0)
		assert_true(res.is_valid, "草原首槽打出 %d 应合法通过" % c.get_effective_number())

	# 放入首槽 1，测试第 1 槽位
	CardZones.move_card(state, card_1.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_CAMP, "slot": 0})

	# 第 1 槽放 8 允许
	var res_8: ValidationResult = PlacementValidator.validate_placement(state, 0, card_8.instance_id, FieldState.ROW_CAMP, 1)
	assert_true(res_8.is_valid, "草原后续槽打出 8 应合法")

	# 第 1 槽放 5/6/7 依然被坚决拦截
	var res_5_slot1: ValidationResult = PlacementValidator.validate_placement(state, 0, card_5.instance_id, FieldState.ROW_CAMP, 1)
	assert_false(res_5_slot1.is_valid, "草原后续槽打出 5 必须被拦截")
	assert_equal(res_5_slot1.error_code, &"ERR_GRASSLAND_FORBIDDEN_NUM", "错误码必须为 ERR_GRASSLAND_FORBIDDEN_NUM")

func test_riverside_rule_interception() -> void:
	print("  >>> 子测试: 河畔地形规则拦截 (仅限奇数 1/3/5/7/9)")

	var engine: GameEngine = GameEngine.new()
	var state: GameState = engine.initialize_stage_a(null, 222)

	# 明确设置下层行为河畔
	state.field.set_row_terrain(FieldState.ROW_CAMP, FieldState.TERRAIN_RIVERSIDE)

	# 创建测试卡牌
	var card_2: CardInstance = _create_test_card(state, 2, CardDefinition.CardColor.RED, 0)
	var card_4: CardInstance = _create_test_card(state, 4, CardDefinition.CardColor.BLUE, 0)
	var card_6: CardInstance = _create_test_card(state, 6, CardDefinition.CardColor.GREEN, 0)
	var card_8: CardInstance = _create_test_card(state, 8, CardDefinition.CardColor.YELLOW, 0)
	var card_1: CardInstance = _create_test_card(state, 1, CardDefinition.CardColor.GREEN, 0)
	var card_3: CardInstance = _create_test_card(state, 3, CardDefinition.CardColor.RED, 0)
	var card_5: CardInstance = _create_test_card(state, 5, CardDefinition.CardColor.YELLOW, 0)
	var card_7: CardInstance = _create_test_card(state, 7, CardDefinition.CardColor.BLUE, 0)
	var card_9: CardInstance = _create_test_card(state, 9, CardDefinition.CardColor.RED, 0)

	# 首槽测试偶数拦截: 2, 4, 6, 8 全部拦截
	var res_2: ValidationResult = PlacementValidator.validate_placement(state, 0, card_2.instance_id, FieldState.ROW_CAMP, 0)
	assert_false(res_2.is_valid, "河畔首槽打出 2 必须被拦截")
	assert_equal(res_2.error_code, &"ERR_RIVERSIDE_NOT_ODD", "错误码应为 ERR_RIVERSIDE_NOT_ODD")
	assert_true(res_2.error_message.contains("仅限奇数"), "错误提示必须包含'仅限奇数'")
	assert_true(res_2.hint_message.contains("1/3/5/7/9"), "错误详情必须包含奇数卡牌说明")

	var res_4: ValidationResult = PlacementValidator.validate_placement(state, 0, card_4.instance_id, FieldState.ROW_CAMP, 0)
	assert_false(res_4.is_valid, "河畔首槽打出 4 必须被拦截")
	assert_equal(res_4.error_code, &"ERR_RIVERSIDE_NOT_ODD", "错误码应为 ERR_RIVERSIDE_NOT_ODD")

	var res_6: ValidationResult = PlacementValidator.validate_placement(state, 0, card_6.instance_id, FieldState.ROW_CAMP, 0)
	assert_false(res_6.is_valid, "河畔首槽打出 6 必须被拦截")
	assert_equal(res_6.error_code, &"ERR_RIVERSIDE_NOT_ODD", "错误码应为 ERR_RIVERSIDE_NOT_ODD")

	var res_8: ValidationResult = PlacementValidator.validate_placement(state, 0, card_8.instance_id, FieldState.ROW_CAMP, 0)
	assert_false(res_8.is_valid, "河畔首槽打出 8 必须被拦截")
	assert_equal(res_8.error_code, &"ERR_RIVERSIDE_NOT_ODD", "错误码应为 ERR_RIVERSIDE_NOT_ODD")

	# 首槽打出奇数 1, 3, 5, 7, 9 均允许
	for c in [card_1, card_3, card_5, card_7, card_9]:
		var res: ValidationResult = PlacementValidator.validate_placement(state, 0, c.instance_id, FieldState.ROW_CAMP, 0)
		assert_true(res.is_valid, "河畔首槽打出奇数 %d 应合法" % c.get_effective_number())

	# 放置入首槽
	CardZones.move_card(state, card_3.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_CAMP, "slot": 0})

	# 后续槽打出奇数 7 允许
	var res_7: ValidationResult = PlacementValidator.validate_placement(state, 0, card_7.instance_id, FieldState.ROW_CAMP, 1)
	assert_true(res_7.is_valid, "河畔后续槽打出奇数 7 应合法")

	# 后续槽打出偶数 4 被拦截
	var res_4_slot1: ValidationResult = PlacementValidator.validate_placement(state, 0, card_4.instance_id, FieldState.ROW_CAMP, 1)
	assert_false(res_4_slot1.is_valid, "河畔后续槽打出偶数 4 必须被拦截")
	assert_equal(res_4_slot1.error_code, &"ERR_RIVERSIDE_NOT_ODD", "错误码应为 ERR_RIVERSIDE_NOT_ODD")

func test_forest_and_lake_rules() -> void:
	print("  >>> 子测试: 森林 (差值!=1) 与湖泊 (顺时针颜色轮转) 校验")

	var engine: GameEngine = GameEngine.new()
	var state: GameState = engine.initialize_stage_a(null, 333)

	# 1. 森林测试
	state.field.set_row_terrain(FieldState.ROW_CAMP, FieldState.TERRAIN_FOREST)
	var f_card_4: CardInstance = _create_test_card(state, 4, CardDefinition.CardColor.RED, 0)
	var f_card_5: CardInstance = _create_test_card(state, 5, CardDefinition.CardColor.BLUE, 0)
	var f_card_2: CardInstance = _create_test_card(state, 2, CardDefinition.CardColor.GREEN, 0)

	# 首槽放 4
	var res_f_0: ValidationResult = PlacementValidator.validate_placement(state, 0, f_card_4.instance_id, FieldState.ROW_CAMP, 0)
	assert_true(res_f_0.is_valid, "森林首槽打牌不受连续差值限制")
	CardZones.move_card(state, f_card_4.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_CAMP, "slot": 0})

	# Slot 1 打 5: |5 - 4| == 1，必须被拦截
	var res_f_consec: ValidationResult = PlacementValidator.validate_placement(state, 0, f_card_5.instance_id, FieldState.ROW_CAMP, 1)
	assert_false(res_f_consec.is_valid, "森林相邻卡牌数值差为 1 必须被拦截")
	assert_equal(res_f_consec.error_code, &"ERR_FOREST_CONSECUTIVE_NUM", "错误码应为 ERR_FOREST_CONSECUTIVE_NUM")
	assert_true(res_f_consec.error_message.contains("不得打出连续数字"), "错误提示必须包含'不得打出连续数字'")

	# Slot 1 打 2: |2 - 4| == 2 >= 2，合法通过
	var res_f_valid: ValidationResult = PlacementValidator.validate_placement(state, 0, f_card_2.instance_id, FieldState.ROW_CAMP, 1)
	assert_true(res_f_valid.is_valid, "森林相邻数值差 >= 2 应合法通过")

	# 2. 湖泊测试: RED -> BLUE -> GREEN -> YELLOW -> RED
	state.field.reset()
	state.field.set_row_terrain(FieldState.ROW_CAMP, FieldState.TERRAIN_LAKE)

	var l_red: CardInstance = _create_test_card(state, 3, CardDefinition.CardColor.RED, 0)
	var l_blue: CardInstance = _create_test_card(state, 6, CardDefinition.CardColor.BLUE, 0)
	var l_yellow: CardInstance = _create_test_card(state, 8, CardDefinition.CardColor.YELLOW, 0)
	var l_green: CardInstance = _create_test_card(state, 2, CardDefinition.CardColor.GREEN, 0)

	# 首槽打 RED
	var res_l_0: ValidationResult = PlacementValidator.validate_placement(state, 0, l_red.instance_id, FieldState.ROW_CAMP, 0)
	assert_true(res_l_0.is_valid, "湖泊首槽可打出 RED")
	CardZones.move_card(state, l_red.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_CAMP, "slot": 0})

	# RED 之后必须接 BLUE，如果打 YELLOW 必须被拦截
	var res_l_bad: ValidationResult = PlacementValidator.validate_placement(state, 0, l_yellow.instance_id, FieldState.ROW_CAMP, 1)
	assert_false(res_l_bad.is_valid, "湖泊 RED 之后打 YELLOW 必须被拦截")
	assert_equal(res_l_bad.error_code, &"ERR_LAKE_COLOR_MISMATCH", "错误码应为 ERR_LAKE_COLOR_MISMATCH")
	assert_true(res_l_bad.error_message.contains("顺时针"), "错误提示必须包含'顺时针'")

	# 打 BLUE 合法通过
	var res_l_good: ValidationResult = PlacementValidator.validate_placement(state, 0, l_blue.instance_id, FieldState.ROW_CAMP, 1)
	assert_true(res_l_good.is_valid, "湖泊 RED 之后接 BLUE 应合法通过")
	CardZones.move_card(state, l_blue.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_CAMP, "slot": 1})

	# 湖泊通配测试: 紫色卡与 R 牌可通配放入 Slot 2 (即使本该接 GREEN)
	var purple_card: CardInstance = _create_test_card(state, 1, CardDefinition.CardColor.PURPLE, 0)
	var res_purple: ValidationResult = PlacementValidator.validate_placement(state, 0, purple_card.instance_id, FieldState.ROW_CAMP, 2)
	assert_true(res_purple.is_valid, "湖泊中紫色卡牌应作为万能通配牌合法放置")

	var rare_card_def := CardDefinition.new()
	rare_card_def.card_id = &"TEST_RARE_WILD"
	rare_card_def.card_type = CardDefinition.CardType.RARE
	rare_card_def.rarity = CardDefinition.Rarity.RARE
	rare_card_def.number_value = 5
	rare_card_def.primary_color = CardDefinition.CardColor.NONE
	var rare_card: CardInstance = state.create_card_instance(rare_card_def, 0)
	CardZones.move_card(state, rare_card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})
	var res_rare: ValidationResult = PlacementValidator.validate_placement(state, 0, rare_card.instance_id, FieldState.ROW_CAMP, 2)
	assert_true(res_rare.is_valid, "湖泊中 R 牌稀有卡应作为万能通配牌合法放置")

	# BLUE 之后常规接 GREEN
	var res_l_green: ValidationResult = PlacementValidator.validate_placement(state, 0, l_green.instance_id, FieldState.ROW_CAMP, 2)
	assert_true(res_l_green.is_valid, "湖泊 BLUE 之后接 GREEN 应合法通过")

func test_field_terrain_serialization() -> void:
	print("  >>> 子测试: FieldState 动态地形与牌堆序列化/反序列化")

	var original := FieldState.new()
	original.row_terrains = [FieldState.TERRAIN_MOUNTAIN, FieldState.TERRAIN_CAVE, FieldState.TERRAIN_GRASSLAND]
	original.terrain_decks = [[], [], [FieldState.TERRAIN_RIVERSIDE, FieldState.TERRAIN_FOREST]]
	original.lake_states[FieldState.ROW_CAMP] = {"pending": false, "last_color": int(CardDefinition.CardColor.BLUE)}

	var data: Dictionary = original.serialize()
	assert_true(data.has("row_terrains"), "序列化数据应包含 row_terrains")
	assert_true(data.has("terrain_decks"), "序列化数据应包含 terrain_decks")
	assert_true(data.has("lake_states"), "序列化数据应包含 lake_states")

	var restored := FieldState.new()
	restored.deserialize(data)

	assert_equal(restored.get_row_terrain(FieldState.ROW_CAMP), FieldState.TERRAIN_GRASSLAND, "反序列化后下层地形应恢复为 grassland")
	assert_equal(restored.get_remaining_terrain_count(FieldState.ROW_CAMP), 2, "反序列化后牌堆卡数应恢复为 2")
	assert_equal(restored.terrain_decks[FieldState.ROW_CAMP][0], FieldState.TERRAIN_RIVERSIDE, "牌堆顶卡牌应恢复为 riverside")
	assert_equal(restored.terrain_decks[FieldState.ROW_CAMP][1], FieldState.TERRAIN_FOREST, "牌堆第二张应恢复为 forest")
	assert_equal(restored.lake_states[FieldState.ROW_CAMP].get("last_color"), int(CardDefinition.CardColor.BLUE), "湖泊颜色状态机应准确还原")

func _create_test_card(state: GameState, num: int, color: CardDefinition.CardColor, seat: int) -> CardInstance:
	var def: CardDefinition = CardDefinition.new()
	def.card_id = StringName("TEST_CARD_%d_%d" % [num, int(color)])
	def.card_type = CardDefinition.CardType.NUMBER
	def.number_value = num
	def.primary_color = color
	def.rarity = CardDefinition.Rarity.COMMON

	var inst: CardInstance = state.create_card_instance(def, seat)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat})
	return inst
