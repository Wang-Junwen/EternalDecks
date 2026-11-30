# 数据驱动 Resource(.tres) 资产完整性、跨表引用与向后兼容门面校验套件 (Task #105)
class_name TestDataResourcesValidation
extends TestCase

func _init() -> void:
	super._init("数据驱动 Resource(.tres) 资产与向后兼容校验 (Task #105)")

func run_tests() -> void:
	test_resource_catalog_loading_integrity()
	test_ids_and_codes_uniqueness()
	test_terrain_definitions_fields_and_aliases()
	test_stage_definitions_fields_and_sort_order()
	test_eternal_definitions_and_8_card_decks()
	test_recipe_definitions_fields()
	test_cross_table_references()
	test_backward_compatible_facades_and_engine()

# ==============================================================================
# 1. 加载完整性校验 (10 地形 / 6 关卡 / 12 永恒者 / 8 配方)
# ==============================================================================
func test_resource_catalog_loading_integrity() -> void:
	print("  >>> [1] 校验四类静态 .tres 资产目录加载数量与强类型完整性")

	var terrains := TerrainDatabase.get_all_terrains()
	assert_equal(terrains.size(), 10, "TerrainDatabase 必须加载全部 10 个官方地形 .tres")
	for t in terrains:
		assert_true(t is TerrainDefinition, "加载对象必须为 TerrainDefinition 类型")

	var stages := StageDatabase.get_all_stages()
	assert_equal(stages.size(), 6, "StageDatabase 必须加载全部 6 个官方关卡 .tres")
	for s in stages:
		assert_true(s is StageDefinition, "加载对象必须为 StageDefinition 类型")

	var eternals := EternalDatabase.get_all_eternal_defs()
	assert_equal(eternals.size(), 12, "EternalDatabase 必须加载全部 12 位永恒者 .tres")
	for e in eternals:
		assert_true(e is EternalDefinition, "加载对象必须为 EternalDefinition 类型")

	var recipes := RecipeDatabase.get_all_recipes()
	assert_equal(recipes.size(), 8, "RecipeDatabase 必须加载全部 8 个宝石配方 .tres")
	for r in recipes:
		assert_true(r is RecipeDefinition, "加载对象必须为 RecipeDefinition 类型")

# ==============================================================================
# 2. ID 与代号全局唯一性校验
# ==============================================================================
func test_ids_and_codes_uniqueness() -> void:
	print("  >>> [2] 校验所有静态资产主键 ID 与编号全局唯一性")

	var terrain_ids: Dictionary = {}
	for t in TerrainDatabase.get_all_terrains():
		assert_true(t.terrain_id != &"", "terrain_id 不可为空")
		assert_false(terrain_ids.has(t.terrain_id), "terrain_id 必须全局唯一: %s" % String(t.terrain_id))
		terrain_ids[t.terrain_id] = true

	var stage_ids: Dictionary = {}
	var stage_run_ids: Dictionary = {}
	var stage_codes: Dictionary = {}
	for s in StageDatabase.get_all_stages():
		assert_true(s.stage_id != &"", "stage_id 不可为空")
		assert_false(stage_ids.has(s.stage_id), "stage_id 必须唯一: %s" % String(s.stage_id))
		assert_false(stage_run_ids.has(s.run_stage_id), "run_stage_id 必须唯一: %s" % String(s.run_stage_id))
		assert_false(stage_codes.has(s.code), "stage code 必须唯一: %s" % s.code)
		stage_ids[s.stage_id] = true
		stage_run_ids[s.run_stage_id] = true
		stage_codes[s.code] = true

	var eternal_ids: Dictionary = {}
	var eternal_codes: Dictionary = {}
	for e in EternalDatabase.get_all_eternal_defs():
		assert_true(e.eternal_id != &"", "eternal_id 不可为空")
		assert_false(eternal_ids.has(e.eternal_id), "eternal_id 必须唯一: %s" % String(e.eternal_id))
		assert_false(eternal_codes.has(e.code), "eternal code 必须唯一: %s" % e.code)
		eternal_ids[e.eternal_id] = true
		eternal_codes[e.code] = true

	var recipe_ids: Dictionary = {}
	for r in RecipeDatabase.get_all_recipes():
		assert_true(r.recipe_id >= 1 and r.recipe_id <= 8, "recipe_id 必须在 1..8 之间")
		assert_false(recipe_ids.has(r.recipe_id), "recipe_id 必须唯一: %d" % r.recipe_id)
		recipe_ids[r.recipe_id] = true
	assert_equal(recipe_ids.size(), 8, "recipe_id 必须严密覆盖 1..8")

# ==============================================================================
# 3. 地形字段完备性与别名反查校验
# ==============================================================================
func test_terrain_definitions_fields_and_aliases() -> void:
	print("  >>> [3] 校验 10 个 TerrainDefinition 字段完备性与别名索引")

	for t in TerrainDatabase.get_all_terrains():
		var tid := String(t.terrain_id)
		assert_true(not t.display_name.is_empty(), "%s display_name 非空" % tid)
		assert_true(not t.en_name.is_empty(), "%s en_name 非空" % tid)
		assert_true(not t.title_badge.is_empty(), "%s title_badge 非空" % tid)
		assert_true(not t.rule_short.is_empty(), "%s rule_short 非空" % tid)
		assert_true(not t.tooltip_rule_bbcode.is_empty(), "%s tooltip_rule_bbcode 非空" % tid)
		assert_true(not t.tooltip_example.is_empty(), "%s tooltip_example 非空" % tid)
		assert_true(t.difficulty_level >= 1 and t.difficulty_level <= 5, "%s difficulty_level 在 1..5" % tid)
		assert_equal(t.difficulty_stars.length(), t.difficulty_level, "%s 星级字符数与 difficulty_level 一致" % tid)
		assert_true(t.aliases.size() >= 1, "%s aliases 至少包含 1 个别名" % tid)

		var resolved := TerrainDatabase.get_terrain(t.display_name)
		assert_equal(resolved, t, "%s 中文名反查必须命中自身" % tid)

	# 专项校验洞穴/洞窟双别名
	assert_equal(TerrainDatabase.get_terrain("洞穴").terrain_id, &"cave", "别名 '洞穴' 必须映射到 &'cave'")
	assert_equal(TerrainDatabase.get_terrain("洞窟").terrain_id, &"cave", "别名 '洞窟' 必须映射到 &'cave'")

# ==============================================================================
# 4. 关卡字段完备性与排序校验
# ==============================================================================
func test_stage_definitions_fields_and_sort_order() -> void:
	print("  >>> [4] 校验 6 个 StageDefinition 字段与 sort_order 严密覆盖 0..5")

	var stages := StageDatabase.get_all_stages()
	for i in range(stages.size()):
		var s := stages[i]
		assert_equal(s.sort_order, i, "第 %d 个关卡 sort_order 必须等于 %d" % [i, i])
		assert_true(s.target_stars > 0, "%s target_stars > 0" % String(s.stage_id))
		assert_true(s.difficulty_stars >= 1 and s.difficulty_stars <= 5, "%s difficulty_stars 在 1..5" % String(s.stage_id))
		assert_equal(s.row_default_terrains.size(), 3, "%s row_default_terrains 必须恰好 3 行" % String(s.stage_id))
		assert_equal(s.eternal_groups.size(), 3, "%s eternal_groups 必须恰好 3 组" % String(s.stage_id))
		assert_true(not s.title.is_empty(), "%s title 非空" % String(s.stage_id))
		assert_true(not s.lore.is_empty(), "%s lore 非空" % String(s.stage_id))
		assert_true(not s.objective_desc.is_empty(), "%s objective_desc 非空" % String(s.stage_id))

	assert_equal(
		StageDatabase.get_stage_order(),
		["STAGE_A", "STAGE_B", "STAGE_C", "STAGE_D", "STAGE_E", "STAGE_F"],
		"StageDatabase 顺序必须严格对齐 STAGE_A ~ STAGE_F"
	)

# ==============================================================================
# 5. 永恒者 8 张专属牌库构成与组别分布校验
# ==============================================================================
func test_eternal_definitions_and_8_card_decks() -> void:
	print("  >>> [5] 校验 12 位永恒者分组分布及 8 张专属 CardDefinition 牌库合规")

	var group_counts := {&"A": 0, &"B": 0, &"C": 0}
	for e in EternalDatabase.get_all_eternal_defs():
		var eid := String(e.eternal_id)
		assert_true(e.group in [&"A", &"B", &"C"], "%s group 必须为 A/B/C" % eid)
		group_counts[e.group] = int(group_counts[e.group]) + 1

		assert_equal(e.deck_cards.size(), 8, "%s 专属牌库必须严格为 8 张 CardDefinition" % eid)
		var ability_cnt := 0
		var rare_cnt := 0
		var card_ids := {}

		for c in e.deck_cards:
			assert_not_null(c, "%s 牌库中不可包含 null CardDefinition" % eid)
			assert_true(c.card_id != &"", "%s 子卡牌 card_id 不可为空" % eid)
			assert_false(card_ids.has(c.card_id), "%s 子卡牌 card_id 不可重复: %s" % [eid, String(c.card_id)])
			card_ids[c.card_id] = true

			if c.card_type == CardDefinition.CardType.ABILITY:
				ability_cnt += 1
				assert_equal(c.ability_id, e.ability_id, "%s 能力卡 ability_id 必须匹配永恒者自身" % eid)
			elif c.card_type == CardDefinition.CardType.RARE:
				rare_cnt += 1
			else:
				assert_true(c.number_value >= 1 and c.number_value <= 9, "%s 数字牌数值必须在 1..9" % eid)
				assert_not_equal(c.primary_color, CardDefinition.CardColor.NONE, "%s 数字牌主色不可为 NONE" % eid)

		if e.eternal_id == &"ET_VAMPIRE":
			assert_equal(e.ability_id, &"", "吸血鬼 ability_id 必须为空")
			assert_equal(ability_cnt, 0, "吸血鬼牌库严禁包含能力卡")
			assert_equal(rare_cnt, 2, "吸血鬼牌库必须包含 2 张稀有 R 牌")
		else:
			assert_true(e.ability_id != &"", "%s ability_id 不可为空" % eid)
			assert_equal(ability_cnt, 1, "%s 牌库必须恰好包含 1 张能力卡" % eid)

	assert_equal(group_counts[&"A"], 4, "A 组必须恰好 4 位永恒者")
	assert_equal(group_counts[&"B"], 4, "B 组必须恰好 4 位永恒者")
	assert_equal(group_counts[&"C"], 4, "C 组必须恰好 4 位永恒者")

# ==============================================================================
# 6. 配方字段完备性校验
# ==============================================================================
func test_recipe_definitions_fields() -> void:
	print("  >>> [6] 校验 8 个 RecipeDefinition 资产字段与配方 8 星奖标识")

	for r in RecipeDatabase.get_all_recipes():
		assert_true(not r.recipe_name.is_empty(), "配方 %d recipe_name 非空" % r.recipe_id)
		assert_true(not r.requirement_text.is_empty(), "配方 %d requirement_text 非空" % r.recipe_id)
		assert_true(not r.reward_text.is_empty(), "配方 %d reward_text 非空" % r.recipe_id)
		assert_true(not r.rule_desc.is_empty(), "配方 %d rule_desc 非空" % r.recipe_id)
		assert_true(r.cards_count >= 1 and r.cards_count <= 3, "配方 %d cards_count 在 1..3" % r.recipe_id)
		assert_equal(r.is_star_recipe, r.recipe_id == 8, "仅配方 8 is_star_recipe 为 true")

# ==============================================================================
# 7. 跨表引用存在性校验
# ==============================================================================
func test_cross_table_references() -> void:
	print("  >>> [7] 校验 Stage -> Terrain 与 Stage -> EternalGroup 跨表引用有效性")

	for s in StageDatabase.get_all_stages():
		var sid := String(s.stage_id)
		if s.prerequisite_stage != &"":
			assert_not_equal(s.prerequisite_stage, s.stage_id, "%s 前置关卡不可自引用" % sid)
			assert_true(StageDatabase.has_stage(s.prerequisite_stage), "%s 前置关卡 %s 必须存在于 StageDatabase" % [sid, String(s.prerequisite_stage)])
		else:
			assert_true(s.unlocked_by_default, "%s 无前置关卡时应默认解锁" % sid)

		for t_id in s.row_default_terrains:
			assert_true(TerrainDatabase.has_terrain(t_id), "%s 默认地形 %s 必须存在于 TerrainDatabase" % [sid, String(t_id)])

		for grp in s.eternal_groups:
			var candidates := EternalDatabase.get_eternal_defs_by_group(grp)
			assert_true(candidates.size() >= s.eternals_per_row, "%s 组别 %s 候选永恒者数量(%d)必须 >= %d" % [sid, String(grp), candidates.size(), s.eternals_per_row])

# ==============================================================================
# 8. 向后兼容门面与引擎集成一致性校验
# ==============================================================================
func test_backward_compatible_facades_and_engine() -> void:
	print("  >>> [8] 校验 Database / CampaignProgress / SceneRouter / TooltipData / GameEngine 向后兼容门面")

	# EternalDatabase 兼容 API
	assert_equal(EternalDatabase.get_all_eternals().size(), 12, "EternalDatabase.get_all_eternals() 返回 12 项")
	assert_equal(EternalDatabase.get_all_ids().size(), 12, "EternalDatabase.get_all_ids() 返回 12 项")
	assert_equal(EternalDatabase.get_all_codes().size(), 12, "EternalDatabase.get_all_codes() 返回 12 项")
	for code in EternalDatabase.get_all_codes():
		var dict := EternalDatabase.get_eternal(code)
		assert_false(dict.is_empty(), "get_eternal('%s') 非空" % code)
		assert_equal(EternalDatabase.get_deck_spec(code).size(), 8, "%s get_deck_spec() 严格 8 项" % code)
		assert_equal(EternalDatabase.get_deck_chips_data(code).size(), 8, "%s get_deck_chips_data() 严格 8 项" % code)

	# TerrainDatabase 兼容 API
	for t in TerrainDatabase.get_all_terrains():
		var tid := t.terrain_id
		assert_true(TerrainDatabase.get_display_config(tid).has("title"), "%s get_display_config 含 title" % String(tid))
		assert_true(TerrainDatabase.get_visual_config(tid).has("bg_color"), "%s get_visual_config 含 bg_color" % String(tid))
		assert_true(TerrainDatabase.get_tooltip_spec(tid).has("rule"), "%s get_tooltip_spec 含 rule" % String(tid))

	# CampaignProgress & SceneRouter 兼容 API
	assert_equal(CampaignProgress.STAGE_ORDER.size(), 6, "CampaignProgress.STAGE_ORDER 含 6 关")
	assert_equal(CampaignProgress.STAGE_METADATA.size(), 6, "CampaignProgress.STAGE_METADATA 含 6 关")
	assert_equal(CampaignProgress.get_all_stage_metadata().size(), 6, "CampaignProgress.get_all_stage_metadata() 含 6 关")
	assert_equal(SceneRouter.ALL_STAGE_CONFIGS.size(), 6, "SceneRouter.ALL_STAGE_CONFIGS 含 6 关")
	assert_equal(SceneRouter.STAGE_CONFIGS.size(), 6, "SceneRouter.STAGE_CONFIGS 含 6 关")

	# TooltipData 兼容字典与工厂输出
	assert_equal(TooltipData.ETERNAL_MASTER_SPECS.size(), 12, "TooltipData.ETERNAL_MASTER_SPECS 含 12 项")
	assert_equal(TooltipData.TERRAIN_MASTER_SPECS.size(), 10, "TooltipData.TERRAIN_MASTER_SPECS 含 10 项")
	assert_equal(TooltipData.RECIPE_MASTER_SPECS.size(), 8, "TooltipData.RECIPE_MASTER_SPECS 含 8 项")

	for code in EternalDatabase.get_all_codes():
		var td := TooltipData.build_eternal_tooltip_data(code)
		assert_true(td.title.contains(code), "TooltipData 永恒者 %s 标题正确" % code)
		assert_equal(td.sections.size(), 3, "TooltipData 永恒者 %s 包含 3 个信息段" % code)

	for t in TerrainDatabase.get_all_terrains():
		var td_t := TooltipData.build_terrain_tooltip_data(String(t.terrain_id), 2, false)
		assert_true(td_t.title.contains(t.display_name), "TooltipData 地形 %s 标题包含 %s" % [String(t.terrain_id), t.display_name])
		assert_equal(td_t.sections.size(), 3, "TooltipData 地形 %s 带动态卡堆时含 3 个信息段" % String(t.terrain_id))

	for rid in range(1, 9):
		var td_r := TooltipData.build_recipe_tooltip_data(rid, [], false)
		assert_true(td_r.title.contains("配方 %d" % rid), "TooltipData 配方 %d 标题正确" % rid)
		assert_equal(td_r.sections.size(), 3, "TooltipData 配方 %d 含 3 个信息段" % rid)

	# GameEngine 集成验证
	assert_equal(GameEngine.ETERNAL_DECK_SPECS.size(), 12, "GameEngine.ETERNAL_DECK_SPECS 兼容门面含 12 位永恒者")
	var engine := GameEngine.new()
	var state := engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 105)
	assert_equal(state.eternals.size(), 9, "GameEngine 初始化 Stage A 必须装载 9 位永恒者")
	for et_id in state.eternals.keys():
		var et: EternalState = state.eternals[et_id]
		assert_equal(et.exclusive_deck.size(), 8, "引擎初始化后 %s 专属牌库必须为 8 张" % String(et_id))
