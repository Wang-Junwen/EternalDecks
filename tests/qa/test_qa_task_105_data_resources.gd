# tests/qa/test_qa_task_105_data_resources.gd
# #105 数据驱动 Resource 迁移（Core 阶段）独立 QA 黑盒验收套件
# 依据：《官方规则母本》与 PRD_105_Data_Driven_Resources.md 独立编写
class_name TestQATask105DataResources
extends TestCase

func _init() -> void:
	super("【QA 独立验收 #105-Core】数据驱动 Resource (.tres) 迁移与等价性/架构边界审计")

func run_tests() -> void:
	await _test_01_tres_assets_direct_loading_and_completeness()
	await _test_02_rulebook_12_eternals_deck_and_curse_equivalence()
	await _test_03_eternal_database_and_engine_api_equivalence()
	await _test_04_terrains_10_rules_and_alias_equivalence()
	await _test_05_stages_6_chain_and_compat_facades()
	await _test_06_recipes_8_and_tooltip_equivalence()
	await _test_07_negative_boundaries_isolation_and_reload()
	await _test_08_core_zero_ui_dependency_and_no_shadow_preload()

# ==============================================================================
# 1. 直接文件枚举与 ResourceLoader / ResourceCatalogLoader 加载完整性
# ==============================================================================
func _test_01_tres_assets_direct_loading_and_completeness() -> void:
	print("  >>> [QA-105-01] 36 个 .tres 资源直接加载与字段非空完整性校验")

	var expected_terrains: Array[String] = [
		"camp", "mountain", "cave", "forest", "lake",
		"grassland", "riverside", "valley", "desert", "swamp"
	]
	var expected_stages: Array[String] = [
		"stage_a", "stage_b", "stage_c", "stage_d", "stage_e", "stage_f"
	]
	var expected_eternals: Array[String] = [
		"et_phoenix", "et_mermaid", "et_king", "et_fairy",
		"et_ghost", "et_skeleton", "et_witch", "et_vampire",
		"et_medusa", "et_minotaur", "et_kraken", "et_mummy"
	]
	var expected_recipes: Array[String] = [
		"recipe_1", "recipe_2", "recipe_3", "recipe_4",
		"recipe_5", "recipe_6", "recipe_7", "recipe_8"
	]

	for t_slug in expected_terrains:
		var path := "res://data/terrains/%s.tres" % t_slug
		assert_true(ResourceLoader.exists(path), "地形资源必须存在: %s" % path)
		var res := ResourceLoader.load(path)
		assert_true(res is TerrainDefinition, "%s 加载结果必须为 TerrainDefinition" % path)
		if res is TerrainDefinition:
			var t := res as TerrainDefinition
			assert_not_equal(t.terrain_id, &"", "%s terrain_id 不得为空" % path)
			assert_true(t.display_name.strip_edges() != "", "%s display_name 不得为空" % path)
			assert_true(t.en_name.strip_edges() != "", "%s en_name 不得为空" % path)
			assert_true(t.title_badge.strip_edges() != "", "%s title_badge 不得为空" % path)
			assert_true(t.symbol_text.strip_edges() != "", "%s symbol_text 不得为空" % path)
			assert_true(t.tooltip_symbol.strip_edges() != "", "%s tooltip_symbol 不得为空" % path)
			assert_true(t.rule_short.strip_edges() != "", "%s rule_short 不得为空" % path)
			assert_true(t.rule_detail.strip_edges() != "", "%s rule_detail 不得为空" % path)
			assert_true(t.tooltip_rule_bbcode.strip_edges() != "", "%s tooltip_rule_bbcode 不得为空" % path)
			assert_true(t.tooltip_example.strip_edges() != "", "%s tooltip_example 不得为空" % path)
			assert_true(t.difficulty_level >= 1 and t.difficulty_level <= 5, "%s difficulty_level 必须在 1..5" % path)

	for s_slug in expected_stages:
		var path := "res://data/stages/%s.tres" % s_slug
		assert_true(ResourceLoader.exists(path), "关卡资源必须存在: %s" % path)
		var res := ResourceLoader.load(path)
		assert_true(res is StageDefinition, "%s 加载结果必须为 StageDefinition" % path)
		if res is StageDefinition:
			var s := res as StageDefinition
			assert_not_equal(s.stage_id, &"", "%s stage_id 不得为空" % path)
			assert_not_equal(s.run_stage_id, &"", "%s run_stage_id 不得为空" % path)
			assert_true(s.code.strip_edges() != "", "%s code 不得为空" % path)
			assert_true(s.title.strip_edges() != "", "%s title 不得为空" % path)
			assert_true(s.subtitle.strip_edges() != "", "%s subtitle 不得为空" % path)
			assert_true(s.description.strip_edges() != "", "%s description 不得为空" % path)
			assert_true(s.lore.strip_edges() != "", "%s lore 不得为空" % path)
			assert_true(s.objective_desc.strip_edges() != "", "%s objective_desc 不得为空" % path)
			assert_true(s.eternals_briefing.strip_edges() != "", "%s eternals_briefing 不得为空" % path)
			assert_true(s.mechanics_briefing.strip_edges() != "", "%s mechanics_briefing 不得为空" % path)
			assert_equal(s.row_default_terrains.size(), 3, "%s 必须包含 3 行默认地形" % path)
			assert_equal(s.eternal_groups.size(), 3, "%s 必须包含 3 行永恒者组别" % path)

	for e_slug in expected_eternals:
		var path := "res://data/eternals/%s.tres" % e_slug
		assert_true(ResourceLoader.exists(path), "永恒者资源必须存在: %s" % path)
		var res := ResourceLoader.load(path)
		assert_true(res is EternalDefinition, "%s 加载结果必须为 EternalDefinition" % path)
		if res is EternalDefinition:
			var e := res as EternalDefinition
			assert_not_equal(e.eternal_id, &"", "%s eternal_id 不得为空" % path)
			assert_true(e.code.strip_edges() != "", "%s code 不得为空" % path)
			assert_true(e.display_name.strip_edges() != "", "%s display_name 不得为空" % path)
			assert_true(e.en_name.strip_edges() != "", "%s en_name 不得为空" % path)
			assert_true(e.title.strip_edges() != "", "%s title 不得为空" % path)
			assert_true(e.curse_rule.strip_edges() != "", "%s curse_rule 不得为空" % path)
			assert_true(e.curse_icon.strip_edges() != "", "%s curse_icon 不得为空" % path)
			assert_true(e.jewel_need.strip_edges() != "", "%s jewel_need 不得为空" % path)
			assert_true(e.tooltip_curse_rule.strip_edges() != "", "%s tooltip_curse_rule 不得为空" % path)
			assert_true(e.tooltip_curse_lift.strip_edges() != "", "%s tooltip_curse_lift 不得为空" % path)
			assert_equal(e.deck_cards.size(), 8, "%s 必须严格包含 8 张专属 CardDefinition" % path)

	for r_slug in expected_recipes:
		var path := "res://data/recipes/%s.tres" % r_slug
		assert_true(ResourceLoader.exists(path), "配方资源必须存在: %s" % path)
		var res := ResourceLoader.load(path)
		assert_true(res is RecipeDefinition, "%s 加载结果必须为 RecipeDefinition" % path)
		if res is RecipeDefinition:
			var r := res as RecipeDefinition
			assert_true(r.recipe_id >= 1 and r.recipe_id <= 8, "%s recipe_id 必须在 1..8" % path)
			assert_true(r.recipe_name.strip_edges() != "", "%s recipe_name 不得为空" % path)
			assert_true(r.requirement_text.strip_edges() != "", "%s requirement_text 不得为空" % path)
			assert_true(r.reward_text.strip_edges() != "", "%s reward_text 不得为空" % path)
			assert_true(r.rule_desc.strip_edges() != "", "%s rule_desc 不得为空" % path)

	# 校验 ResourceCatalogLoader 目录加载数量严格匹配 10 / 6 / 12 / 8
	assert_equal(ResourceCatalogLoader.load_resources_from_dir("res://data/terrains", TerrainDefinition).size(), 10, "Terrain 目录应加载 10 份资源")
	assert_equal(ResourceCatalogLoader.load_resources_from_dir("res://data/stages", StageDefinition).size(), 6, "Stage 目录应加载 6 份资源")
	assert_equal(ResourceCatalogLoader.load_resources_from_dir("res://data/eternals", EternalDefinition).size(), 12, "Eternal 目录应加载 12 份资源")
	assert_equal(ResourceCatalogLoader.load_resources_from_dir("res://data/recipes", RecipeDefinition).size(), 8, "Recipe 目录应加载 8 份资源")

# ==============================================================================
# 2. 对照《官方规则母本》附录 A 与第八节，独立逐张校验 12 位永恒者牌库与诅咒
# ==============================================================================
func _test_02_rulebook_12_eternals_deck_and_curse_equivalence() -> void:
	print("  >>> [QA-105-02] 官方规则母本 12 位永恒者 96 张牌库与诅咒禁令黄金真值核对")

	const C_RED := CardDefinition.CardColor.RED
	const C_BLUE := CardDefinition.CardColor.BLUE
	const C_GREEN := CardDefinition.CardColor.GREEN
	const C_YELLOW := CardDefinition.CardColor.YELLOW
	const C_PURPLE := CardDefinition.CardColor.PURPLE
	const T_NUM := CardDefinition.CardType.NUMBER
	const T_RARE := CardDefinition.CardType.RARE
	const T_AB := CardDefinition.CardType.ABILITY

	# 母本附录 A + 第八节独立黄金期待字典
	var expected_eternals: Dictionary = {
		&"ET_PHOENIX": {
			"code": "A-1", "name": "凤凰", "group": &"A", "row_index": 0,
			"forbidden_numbers": [1], "forbidden_colors": [], "forbid_rare": false, "forbid_rg": false, "forbid_by": false,
			"ability_id": &"ABILITY_PHOENIX",
			"deck": [
				[T_NUM, C_GREEN, 3], [T_NUM, C_RED, 6], [T_NUM, C_YELLOW, 6], [T_NUM, C_RED, 7],
				[T_NUM, C_RED, 8], [T_NUM, C_RED, 8], [T_NUM, C_PURPLE, 9], [T_AB, &"ABILITY_PHOENIX", 0]
			]
		},
		&"ET_MERMAID": {
			"code": "A-2", "name": "美人鱼", "group": &"A", "row_index": 0,
			"forbidden_numbers": [4], "forbidden_colors": [], "forbid_rare": false, "forbid_rg": false, "forbid_by": false,
			"ability_id": &"ABILITY_MERMAID",
			"deck": [
				[T_NUM, C_BLUE, 1], [T_NUM, C_GREEN, 2], [T_NUM, C_RED, 5], [T_NUM, C_RED, 5],
				[T_NUM, C_BLUE, 6], [T_NUM, C_BLUE, 7], [T_NUM, C_BLUE, 7], [T_AB, &"ABILITY_MERMAID", 0]
			]
		},
		&"ET_KING": {
			"code": "A-3", "name": "国王", "group": &"A", "row_index": 0,
			"forbidden_numbers": [6], "forbidden_colors": [], "forbid_rare": false, "forbid_rg": false, "forbid_by": false,
			"ability_id": &"ABILITY_KING",
			"deck": [
				[T_NUM, C_YELLOW, 1], [T_NUM, C_RED, 3], [T_NUM, C_GREEN, 4], [T_NUM, C_YELLOW, 5],
				[T_NUM, C_YELLOW, 8], [T_NUM, C_YELLOW, 9], [T_NUM, C_YELLOW, 9], [T_AB, &"ABILITY_KING", 0]
			]
		},
		&"ET_FAIRY": {
			"code": "A-4", "name": "妖精", "group": &"A", "row_index": 0,
			"forbidden_numbers": [9], "forbidden_colors": [], "forbid_rare": false, "forbid_rg": false, "forbid_by": false,
			"ability_id": &"ABILITY_FAIRY",
			"deck": [
				[T_NUM, C_BLUE, 1], [T_NUM, C_BLUE, 1], [T_NUM, C_GREEN, 2], [T_NUM, C_RED, 3],
				[T_NUM, C_GREEN, 6], [T_NUM, C_BLUE, 7], [T_NUM, C_YELLOW, 8], [T_AB, &"ABILITY_FAIRY", 0]
			]
		},
		&"ET_GHOST": {
			"code": "B-1", "name": "幽灵", "group": &"B", "row_index": 1,
			"forbidden_numbers": [5, 7], "forbidden_colors": [], "forbid_rare": false, "forbid_rg": false, "forbid_by": false,
			"ability_id": &"ABILITY_GHOST",
			"deck": [
				[T_NUM, C_GREEN, 2], [T_NUM, C_PURPLE, 2], [T_NUM, C_PURPLE, 3], [T_NUM, C_GREEN, 6],
				[T_NUM, C_GREEN, 8], [T_NUM, C_PURPLE, 9], [T_RARE, 0, 0], [T_AB, &"ABILITY_GHOST", 0]
			]
		},
		&"ET_SKELETON": {
			"code": "B-2", "name": "骷髅", "group": &"B", "row_index": 1,
			"forbidden_numbers": [2, 8], "forbidden_colors": [], "forbid_rare": false, "forbid_rg": false, "forbid_by": false,
			"ability_id": &"ABILITY_SKELETON",
			"deck": [
				[T_NUM, C_PURPLE, 1], [T_NUM, C_YELLOW, 3], [T_NUM, C_YELLOW, 4], [T_NUM, C_PURPLE, 4],
				[T_NUM, C_PURPLE, 7], [T_NUM, C_YELLOW, 9], [T_RARE, 0, 0], [T_AB, &"ABILITY_SKELETON", 0]
			]
		},
		&"ET_WITCH": {
			"code": "B-3", "name": "女巫", "group": &"B", "row_index": 1,
			"forbidden_numbers": [], "forbidden_colors": [], "forbid_rare": true, "forbid_rg": false, "forbid_by": false,
			"ability_id": &"ABILITY_WITCH",
			"deck": [
				[T_NUM, C_BLUE, 2], [T_NUM, C_PURPLE, 3], [T_NUM, C_YELLOW, 4], [T_NUM, C_PURPLE, 5],
				[T_NUM, C_PURPLE, 6], [T_NUM, C_BLUE, 7], [T_NUM, C_PURPLE, 8], [T_AB, &"ABILITY_WITCH", 0]
			]
		},
		&"ET_VAMPIRE": {
			"code": "B-4", "name": "吸血鬼", "group": &"B", "row_index": 1,
			"forbidden_numbers": [], "forbidden_colors": [C_PURPLE], "forbid_rare": false, "forbid_rg": false, "forbid_by": false,
			"ability_id": &"",
			"deck": [
				[T_NUM, C_BLUE, 1], [T_NUM, C_BLUE, 3], [T_NUM, C_RED, 3], [T_NUM, C_RED, 3],
				[T_NUM, C_GREEN, 5], [T_NUM, C_YELLOW, 8], [T_RARE, 0, 0], [T_RARE, 0, 0]
			]
		},
		&"ET_MEDUSA": {
			"code": "C-1", "name": "美杜莎", "group": &"C", "row_index": 2,
			"forbidden_numbers": [], "forbidden_colors": [C_RED], "forbid_rare": false, "forbid_rg": true, "forbid_by": false,
			"ability_id": &"ABILITY_MEDUSA",
			"deck": [
				[T_NUM, C_YELLOW, 1], [T_NUM, C_GREEN, 2], [T_NUM, C_YELLOW, 3], [T_NUM, C_YELLOW, 4],
				[T_NUM, C_BLUE, 6], [T_NUM, C_YELLOW, 8], [T_NUM, C_YELLOW, 8], [T_AB, &"ABILITY_MEDUSA", 0]
			]
		},
		&"ET_MINOTAUR": {
			"code": "C-2", "name": "米诺陶", "group": &"C", "row_index": 2,
			"forbidden_numbers": [], "forbidden_colors": [C_BLUE], "forbid_rare": false, "forbid_rg": false, "forbid_by": true,
			"ability_id": &"ABILITY_MINOTAUR",
			"deck": [
				[T_NUM, C_RED, 1], [T_NUM, C_GREEN, 2], [T_NUM, C_RED, 4], [T_NUM, C_RED, 4],
				[T_NUM, C_RED, 5], [T_NUM, C_RED, 9], [T_NUM, C_RED, 9], [T_AB, &"ABILITY_MINOTAUR", 0]
			]
		},
		&"ET_KRAKEN": {
			"code": "C-3", "name": "克拉肯", "group": &"C", "row_index": 2,
			"forbidden_numbers": [], "forbidden_colors": [C_GREEN], "forbid_rare": false, "forbid_rg": true, "forbid_by": false,
			"ability_id": &"ABILITY_KRAKEN",
			"deck": [
				[T_NUM, C_YELLOW, 2], [T_NUM, C_BLUE, 4], [T_NUM, C_YELLOW, 5], [T_NUM, C_YELLOW, 5],
				[T_NUM, C_YELLOW, 7], [T_NUM, C_YELLOW, 7], [T_NUM, C_YELLOW, 9], [T_AB, &"ABILITY_KRAKEN", 0]
			]
		},
		&"ET_MUMMY": {
			"code": "C-4", "name": "木乃伊", "group": &"C", "row_index": 2,
			"forbidden_numbers": [], "forbidden_colors": [C_YELLOW], "forbid_rare": false, "forbid_rg": false, "forbid_by": true,
			"ability_id": &"ABILITY_MUMMY",
			"deck": [
				[T_NUM, C_BLUE, 1], [T_NUM, C_RED, 1], [T_NUM, C_GREEN, 3], [T_NUM, C_RED, 5],
				[T_NUM, C_BLUE, 6], [T_NUM, C_BLUE, 7], [T_NUM, C_YELLOW, 8], [T_AB, &"ABILITY_MUMMY", 0]
			]
		}
	}

	for et_id in expected_eternals.keys():
		var exp: Dictionary = expected_eternals[et_id]
		var def := EternalDatabase.get_eternal_def(et_id)
		assert_not_null(def, "EternalDatabase 必须查到 %s" % et_id)
		if def == null:
			continue

		assert_equal(def.code, exp["code"], "%s code 必须匹配母本" % et_id)
		assert_equal(def.display_name, exp["name"], "%s display_name 必须匹配母本" % et_id)
		assert_equal(def.group, exp["group"], "%s group 必须匹配母本" % et_id)
		assert_equal(def.row_index, exp["row_index"], "%s row_index 必须匹配母本" % et_id)
		assert_equal(def.forbidden_numbers, exp["forbidden_numbers"], "%s forbidden_numbers 必须匹配母本" % et_id)
		assert_equal(def.forbidden_colors, exp["forbidden_colors"], "%s forbidden_colors 必须匹配母本" % et_id)
		assert_equal(def.forbid_rare_cards, exp["forbid_rare"], "%s forbid_rare_cards 必须匹配母本" % et_id)
		assert_equal(def.forbid_red_green_dual, exp["forbid_rg"], "%s forbid_red_green_dual 必须匹配母本" % et_id)
		assert_equal(def.forbid_blue_yellow_dual, exp["forbid_by"], "%s forbid_blue_yellow_dual 必须匹配母本" % et_id)
		assert_equal(def.ability_id, exp["ability_id"], "%s ability_id 必须匹配母本" % et_id)
		assert_equal(def.deck_cards.size(), 8, "%s 牌库必须有 8 张卡" % et_id)

		var exp_deck: Array = exp["deck"]
		for idx in range(8):
			var c_def: CardDefinition = def.deck_cards[idx]
			var row: Array = exp_deck[idx]
			assert_not_null(c_def, "%s 第 %d 张卡不得为 null" % [et_id, idx])
			assert_equal(int(c_def.card_type), int(row[0]), "%s 第 %d 张卡类型必须一致" % [et_id, idx])
			if row[0] == T_NUM:
				assert_equal(int(c_def.primary_color), int(row[1]), "%s 第 %d 张数字牌颜色必须一致" % [et_id, idx])
				assert_equal(c_def.number_value, int(row[2]), "%s 第 %d 张数字牌数值必须一致" % [et_id, idx])
			elif row[0] == T_AB:
				assert_equal(c_def.ability_id, row[1], "%s 第 %d 张能力卡 ability_id 必须一致" % [et_id, idx])
			elif row[0] == T_RARE:
				assert_true(c_def.is_rare(), "%s 第 %d 张必须为稀有 R 牌" % [et_id, idx])

# ==============================================================================
# 3. EternalDatabase / GameEngine 旧静态字典接口与 .tres 等价性验证
# ==============================================================================
func _test_03_eternal_database_and_engine_api_equivalence() -> void:
	print("  >>> [QA-105-03] EternalDatabase 与 GameEngine 查询接口及对局初始化等价性验证")

	var all_defs := EternalDatabase.get_all_eternal_defs()
	var all_dicts := EternalDatabase.get_all_eternals()
	assert_equal(all_defs.size(), 12, "get_all_eternal_defs 应返回 12 位")
	assert_equal(all_dicts.size(), 12, "get_all_eternals 应返回 12 位")

	# 校验按 code 排序一致性 (A-1 ~ C-4)
	var codes := EternalDatabase.get_all_codes()
	assert_equal(codes, ["A-1", "A-2", "A-3", "A-4", "B-1", "B-2", "B-3", "B-4", "C-1", "C-2", "C-3", "C-4"], "get_all_codes 必须严格排序")

	# 校验分组数量与顺序
	for grp in [&"A", &"B", &"C"]:
		var grp_defs := EternalDatabase.get_eternal_defs_by_group(grp)
		var grp_dicts := EternalDatabase.get_eternals_by_group(grp)
		assert_equal(grp_defs.size(), 4, "%s 组应有 4 位永恒者" % grp)
		assert_equal(grp_dicts.size(), 4, "%s 组旧字典接口应有 4 位永恒者" % grp)

	# 校验 GameEngine.ETERNAL_DECK_SPECS 与 .tres 逐张等价
	var engine_specs: Dictionary = GameEngine.ETERNAL_DECK_SPECS
	assert_equal(engine_specs.size(), 12, "GameEngine.ETERNAL_DECK_SPECS 必须涵盖全部 12 位永恒者")

	for def in all_defs:
		var by_id: Dictionary = EternalDatabase.get_eternal(def.eternal_id)
		var by_code: Dictionary = EternalDatabase.get_eternal(def.code)
		assert_false(by_id.is_empty(), "get_eternal(StringName) 不得为空: %s" % def.eternal_id)
		assert_equal(by_id.get("id"), def.eternal_id, "字典 id 必须匹配 Resource")
		assert_equal(by_code.get("id"), def.eternal_id, "通过 code 查询的字典 id 必须匹配")
		assert_equal(by_id.get("name"), def.display_name, "字典 name 必须匹配 Resource")
		assert_equal(by_id.get("ability_id"), def.ability_id, "字典 ability_id 必须匹配 Resource")

		var spec_arr: Array = engine_specs.get(def.eternal_id, [])
		assert_equal(spec_arr.size(), 8, "ETERNAL_DECK_SPECS[%s] 必须有 8 张牌" % def.eternal_id)

		var deck_spec := EternalDatabase.get_deck_spec(def.eternal_id)
		var chips := EternalDatabase.get_deck_chips_data(def.code)
		assert_equal(deck_spec.size(), 8, "get_deck_spec 应返回 8 项")
		assert_equal(chips.size(), 8, "get_deck_chips_data 应返回 8 项")

		for i in range(8):
			var c_def: CardDefinition = def.deck_cards[i]
			var ds: Dictionary = deck_spec[i]
			var sp: Dictionary = spec_arr[i]
			assert_equal(int(ds.get("card_type", -1)), int(c_def.card_type), "%s 牌 %d 类型等价" % [def.code, i])
			assert_equal(int(ds.get("num", -1)), c_def.number_value, "%s 牌 %d 数值等价" % [def.code, i])
			assert_equal(int(ds.get("color", -1)), int(c_def.primary_color), "%s 牌 %d 颜色等价" % [def.code, i])
			if c_def.card_type == CardDefinition.CardType.NUMBER:
				assert_equal(sp.get("num", -1), c_def.number_value, "ETERNAL_DECK_SPECS[%s][%d] 数值等价" % [def.code, i])
				assert_equal(int(sp.get("color", -1)), int(c_def.primary_color), "ETERNAL_DECK_SPECS[%s][%d] 颜色等价" % [def.code, i])
			elif c_def.card_type == CardDefinition.CardType.ABILITY:
				assert_equal(sp.get("ability", &""), c_def.ability_id, "ETERNAL_DECK_SPECS[%s][%d] 能力 ID 等价" % [def.code, i])
			elif c_def.card_type == CardDefinition.CardType.RARE:
				assert_true(bool(sp.get("wild", false)), "ETERNAL_DECK_SPECS[%s][%d] 稀有标识等价" % [def.code, i])

	# 实际启动 GameEngine，核对 9 位永恒者及其牌库实例均来自 .tres
	var engine := GameEngine.new()
	engine.initialize_stage_a(2026)
	var st := engine.get_state()
	assert_equal(st.eternals.size(), 9, "Stage A 默认应部署 9 位永恒者")
	# 默认非随机模式下应固定剔除第 4 位（FAIRY/VAMPIRE/MUMMY）
	assert_false(st.eternals.has(&"ET_FAIRY"), "非随机模式默认剔除 A-4 妖精")
	assert_false(st.eternals.has(&"ET_VAMPIRE"), "非随机模式默认剔除 B-4 吸血鬼")
	assert_false(st.eternals.has(&"ET_MUMMY"), "非随机模式默认剔除 C-4 木乃伊")

	for et_id in st.eternals.keys():
		var et_state: EternalState = st.eternals[et_id]
		var et_def := EternalDatabase.get_eternal_def(et_id)
		assert_equal(et_state.eternal_name, et_def.display_name, "对局永恒者名称与 .tres 一致")
		assert_equal(et_state.pool_cards.size(), 8, "对局永恒者初始牌池应有 8 张卡: %s" % et_id)
		for idx in range(8):
			var inst: CardInstance = st.get_card_instance(et_state.pool_cards[idx])
			var expected_cd: CardDefinition = et_def.deck_cards[idx]
			assert_equal(int(inst.definition.card_type), int(expected_cd.card_type), "%s 实例卡 %d 类型与 .tres 一致" % [et_id, idx])
			assert_equal(inst.definition.number_value, expected_cd.number_value, "%s 实例卡 %d 数值与 .tres 一致" % [et_id, idx])
			assert_equal(int(inst.definition.primary_color), int(expected_cd.primary_color), "%s 实例卡 %d 颜色与 .tres 一致" % [et_id, idx])

# ==============================================================================
# 4. 10 大地形母本星级、别名解析与兼容字典等价性校验
# ==============================================================================
func _test_04_terrains_10_rules_and_alias_equivalence() -> void:
	print("  >>> [QA-105-04] 10 大官方地形难度星级、别名解析与兼容接口等价性验证")

	var expected_terrains: Dictionary = {
		&"camp": {"name": "营地", "stars": 1, "aliases": ["营地", "CAMP", " camp "]},
		&"grassland": {"name": "草原", "stars": 2, "aliases": ["草原", "GRASSLAND"]},
		&"forest": {"name": "森林", "stars": 2, "aliases": ["森林", "FOREST"]},
		&"lake": {"name": "湖泊", "stars": 2, "aliases": ["湖泊", "LAKE"]},
		&"mountain": {"name": "山脉", "stars": 3, "aliases": ["山脉", "MOUNTAIN"]},
		&"riverside": {"name": "河畔", "stars": 3, "aliases": ["河畔", "RIVERSIDE"]},
		&"cave": {"name": "洞窟", "stars": 3, "aliases": ["洞穴", "洞窟", "CAVE"]},
		&"valley": {"name": "山谷", "stars": 4, "aliases": ["山谷", "VALLEY"]},
		&"desert": {"name": "沙漠", "stars": 5, "aliases": ["沙漠", "DESERT"]},
		&"swamp": {"name": "沼泽", "stars": 5, "aliases": ["沼泽", "SWAMP"]}
	}

	assert_equal(TerrainDatabase.get_all_terrains().size(), 10, "TerrainDatabase 必须返回 10 个地形")
	var tt_specs: Dictionary = TooltipData.TERRAIN_MASTER_SPECS
	assert_equal(tt_specs.size(), 10, "TooltipData.TERRAIN_MASTER_SPECS 必须含 10 个地形")

	for tid in expected_terrains.keys():
		var exp: Dictionary = expected_terrains[tid]
		var def := TerrainDatabase.get_terrain(tid)
		assert_not_null(def, "必须存在地形: %s" % tid)
		if def == null:
			continue

		assert_equal(def.difficulty_level, exp["stars"], "%s 星级必须匹配母本" % tid)

		for al in exp["aliases"]:
			var found := TerrainDatabase.get_terrain(al)
			assert_not_null(found, "别名 '%s' 必须命中地形 %s" % [al, tid])
			if found != null:
				assert_equal(found.terrain_id, tid, "别名 '%s' 解析 ID 必须为 %s" % [al, tid])

		var disp := TerrainDatabase.get_display_config(tid)
		var vis := TerrainDatabase.get_visual_config(tid)
		var spec := TerrainDatabase.get_tooltip_spec(tid)
		assert_equal(disp.get("title"), def.title_badge, "%s display_config title 等价" % tid)
		assert_equal(disp.get("desc"), def.rule_short, "%s display_config desc 等价" % tid)
		assert_equal(vis.get("name"), def.display_name, "%s visual_config name 等价" % tid)
		assert_equal(vis.get("stars"), def.difficulty_stars, "%s visual_config stars 等价" % tid)
		assert_equal(spec.get("id"), String(tid), "%s tooltip_spec id 等价" % tid)
		assert_equal(tt_specs.get(String(tid), {}), spec, "%s TooltipData.TERRAIN_MASTER_SPECS 等价" % tid)

		var tip := TooltipData.build_terrain_tooltip_data(String(tid), 4)
		assert_true(tip.title != "" and not tip.sections.is_empty(), "%s build_terrain_tooltip_data 产出非空" % tid)

# ==============================================================================
# 5. 6 大战役关卡链条与 CampaignProgress / SceneRouter 兼容门面校验
# ==============================================================================
func _test_05_stages_6_chain_and_compat_facades() -> void:
	print("  >>> [QA-105-05] 6 大关卡顺序、锁链、跨表外键与旧门面等价性验证")

	var expected_order: Array[String] = ["STAGE_A", "STAGE_B", "STAGE_C", "STAGE_D", "STAGE_E", "STAGE_F"]
	assert_equal(StageDatabase.get_stage_order(), expected_order, "StageDatabase 排序必须严格为 A~F")
	assert_equal(CampaignProgress.STAGE_ORDER, expected_order, "CampaignProgress.STAGE_ORDER 门面必须等价")
	assert_equal(CampaignProgress.get_stage_order(), expected_order, "CampaignProgress.get_stage_order() 必须等价")

	var stages := StageDatabase.get_all_stages()
	assert_equal(stages.size(), 6, "StageDatabase 必须包含 6 个关卡")

	var cp_meta: Dictionary = CampaignProgress.STAGE_METADATA
	var sr_all: Dictionary = SceneRouter.ALL_STAGE_CONFIGS
	var sr_cfg: Dictionary = SceneRouter.STAGE_CONFIGS
	assert_equal(cp_meta.size(), 6, "CampaignProgress.STAGE_METADATA 必须有 6 关")
	assert_equal(sr_all, cp_meta, "SceneRouter.ALL_STAGE_CONFIGS 必须与 STAGE_METADATA 完全等价")
	assert_equal(sr_cfg.size(), 6, "SceneRouter.STAGE_CONFIGS 必须涵盖 6 关")

	for i in range(6):
		var s: StageDefinition = stages[i]
		assert_equal(s.sort_order, i, "%s sort_order 必须等于 %d" % [s.stage_id, i])
		assert_equal(s.target_stars, 4, "%s target_stars 应为 4" % s.stage_id)
		assert_equal(s.unlocked_by_default, i == 0, "%s unlocked_by_default 仅 Stage A 为 true" % s.stage_id)
		if i == 0:
			assert_equal(s.prerequisite_stage, &"", "STAGE_A 无前置关卡")
		else:
			assert_equal(s.prerequisite_stage, StringName(expected_order[i - 1]), "%s 前置关卡应为 %s" % [s.stage_id, expected_order[i - 1]])

		# 验证 run_stage_id 与代号查询等价
		assert_equal(StageDatabase.get_stage(s.run_stage_id), s, "run_stage_id 查询必须命中 %s" % s.stage_id)
		assert_equal(StageDatabase.get_stage(s.code), s, "code '%s' 查询必须命中 %s" % [s.code, s.stage_id])
		assert_equal(CampaignProgress.get_stage_metadata(s.stage_id), s.to_metadata_dict(), "get_stage_metadata 与 to_metadata_dict 完全等价")

		# 跨表外键验证：地形与永恒者组别
		for tid in s.row_default_terrains:
			assert_true(TerrainDatabase.has_terrain(tid), "%s 默认地形 %s 必须存在于 TerrainDatabase" % [s.stage_id, tid])
		for grp in s.eternal_groups:
			var grp_defs := EternalDatabase.get_eternal_defs_by_group(grp)
			assert_true(grp_defs.size() >= s.eternals_per_row, "%s 组 %s 永恒者数量必须 >= %d" % [s.stage_id, grp, s.eternals_per_row])

# ==============================================================================
# 6. 8 大宝石配方与 TooltipData 等价性校验
# ==============================================================================
func _test_06_recipes_8_and_tooltip_equivalence() -> void:
	print("  >>> [QA-105-06] 8 大宝石工坊配方与 TooltipData 门面等价性验证")

	var expected_counts: Array[int] = [2, 3, 3, 3, 1, 2, 3, 3]
	var recipes := RecipeDatabase.get_all_recipes()
	assert_equal(recipes.size(), 8, "RecipeDatabase 必须加载 8 个配方")
	assert_equal(TooltipData.RECIPE_MASTER_SPECS.size(), 8, "TooltipData.RECIPE_MASTER_SPECS 必须含 8 个配方")

	for i in range(8):
		var rid := i + 1
		var r: RecipeDefinition = recipes[i]
		assert_equal(r.recipe_id, rid, "配方序号必须为 %d" % rid)
		assert_equal(r.cards_count, expected_counts[i], "配方 %d cards_count 必须为 %d" % [rid, expected_counts[i]])
		assert_equal(r.is_star_recipe, rid == 8, "仅配方 8 is_star_recipe 为 true")

		assert_equal(RecipeDatabase.get_recipe(rid), r, "整数 %d 查配方应命中" % rid)
		assert_equal(RecipeDatabase.get_recipe(str(rid)), r, "字符串 '%d' 查配方应命中" % rid)
		assert_equal(RecipeDatabase.get_recipe("RECIPE_%d" % rid), r, "'RECIPE_%d' 查配方应命中" % rid)
		assert_equal(TooltipData.RECIPE_MASTER_SPECS.get(rid, {}), r.to_spec_dict(), "配方 %d 兼容字典必须等价" % rid)

		var tip := TooltipData.build_recipe_tooltip_data(rid, [], false)
		assert_true(tip.title.contains(r.recipe_name), "配方 %d Tooltip 标题应包含 recipe_name" % rid)
		if rid == 8:
			assert_true(tip.subtitle.contains("黄金星"), "配方 8 Tooltip 副标题应包含黄金星奖励提示")

# ==============================================================================
# 7. 逆向边界打压、返回值隔离与 reload() 幂等性
# ==============================================================================
func _test_07_negative_boundaries_isolation_and_reload() -> void:
	print("  >>> [QA-105-07] 逆向非法输入防御、返回值污染隔离与 reload() 幂等性测试")

	# 非法输入与缺失目录防御
	assert_equal(ResourceCatalogLoader.load_resources_from_dir("res://data/non_existent_dir_xyz").size(), 0, "不存在目录应安全返回空数组")
	assert_equal(ResourceCatalogLoader.load_resources_from_dir("res://data/terrains", StageDefinition).size(), 0, "错误预期脚本类型过滤应返回空数组")

	assert_true(TerrainDatabase.get_terrain("") == null, "空地形查询应返回 null")
	assert_true(TerrainDatabase.get_terrain("INVALID_TERRAIN_XYZ") == null, "非法地形查询应返回 null")
	assert_equal(TerrainDatabase.get_display_config("INVALID_XYZ"), {}, "非法地形 display_config 应返回空字典")

	assert_true(StageDatabase.get_stage("") == null, "空关卡查询应返回 null")
	assert_true(StageDatabase.get_stage("STAGE_Z_UNKNOWN") == null, "非法关卡查询应返回 null")

	assert_true(EternalDatabase.get_eternal_def("") == null, "空永恒者查询应返回 null")
	assert_true(EternalDatabase.get_eternal_def("ET_NON_EXISTENT") == null, "非法永恒者查询应返回 null")
	assert_equal(EternalDatabase.get_eternal("ET_NON_EXISTENT"), {}, "非法永恒者旧字典查询应返回空字典")

	assert_true(RecipeDatabase.get_recipe(0) == null, "配方 0 越界查询应返回 null")
	assert_true(RecipeDatabase.get_recipe(-99) == null, "配方 -99 越界查询应返回 null")
	assert_true(RecipeDatabase.get_recipe(999) == null, "配方 999 越界查询应返回 null")
	assert_true(RecipeDatabase.get_recipe("RECIPE_ABC") == null, "非法配方字符串应返回 null")

	# 污染隔离测试：篡改返回数组不应破坏 Database 内部缓存
	var t_list := TerrainDatabase.get_all_terrains()
	t_list.clear()
	assert_equal(TerrainDatabase.get_all_terrains().size(), 10, "清空返回数组绝不得影响 TerrainDatabase 缓存")

	var s_list := StageDatabase.get_all_stages()
	s_list.clear()
	assert_equal(StageDatabase.get_all_stages().size(), 6, "清空返回数组绝不得影响 StageDatabase 缓存")

	var e_list := EternalDatabase.get_all_eternal_defs()
	e_list.clear()
	assert_equal(EternalDatabase.get_all_eternal_defs().size(), 12, "清空返回数组绝不得影响 EternalDatabase 缓存")

	var r_list := RecipeDatabase.get_all_recipes()
	r_list.clear()
	assert_equal(RecipeDatabase.get_all_recipes().size(), 8, "清空返回数组绝不得影响 RecipeDatabase 缓存")

	# Tooltip 容错回退：传入非法 ID 时回退兜底且不崩溃
	var fb_et := TooltipData.build_eternal_tooltip_data("INVALID_ETERNAL_999")
	assert_true(fb_et != null and fb_et.title != "", "非法永恒者 ID 构建 Tooltip 应安全回退")
	var fb_tr := TooltipData.build_terrain_tooltip_data("INVALID_TERRAIN_999")
	assert_true(fb_tr != null and fb_tr.title != "", "非法地形 ID 构建 Tooltip 应安全回退")
	var fb_rc := TooltipData.build_recipe_tooltip_data(999)
	assert_true(fb_rc != null and fb_rc.title != "", "非法配方 ID 构建 Tooltip 应安全回退")

	# reload() 幂等性验证
	TerrainDatabase.reload()
	StageDatabase.reload()
	EternalDatabase.reload()
	RecipeDatabase.reload()
	assert_equal(TerrainDatabase.get_all_terrains().size(), 10, "TerrainDatabase.reload() 后仍为 10 个")
	assert_equal(StageDatabase.get_all_stages().size(), 6, "StageDatabase.reload() 后仍为 6 个")
	assert_equal(EternalDatabase.get_all_eternal_defs().size(), 12, "EternalDatabase.reload() 后仍为 12 个")
	assert_equal(RecipeDatabase.get_all_recipes().size(), 8, "RecipeDatabase.reload() 后仍为 8 个")

# ==============================================================================
# 8. scripts/core/ 零 UI 依赖与无同脚本 preload 遮蔽审计
# ==============================================================================
func _test_08_core_zero_ui_dependency_and_no_shadow_preload() -> void:
	print("  >>> [QA-105-08] scripts/core/ 零 UI 依赖与 P2-4 无同名 preload 遮蔽架构审计")

	var gd_files: Array[String] = []
	_collect_gd_files("res://scripts/core", gd_files)
	assert_true(gd_files.size() >= 20, "res://scripts/core 下应扫描到核心脚本文件 (实际: %d)" % gd_files.size())

	var forbidden_tokens := ["Control", "Node2D", "CanvasItem"]
	var regex_word := RegEx.new()

	var ui_violations: Array[String] = []
	var scene_violations: Array[String] = []
	var shadow_violations: Array[String] = []

	for path in gd_files:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		var content := f.get_as_text()
		f.close()

		var lines := content.split("\n")
		var declared_class := ""
		for line in lines:
			var stripped := line.strip_edges()
			if stripped.begins_with("class_name "):
				declared_class = stripped.substr("class_name ".length()).strip_edges().split(" ")[0]
				break

		for i in range(lines.size()):
			var raw := lines[i]
			var stripped := raw.strip_edges()
			if stripped == "" or stripped.begins_with("#"):
				continue
			# 剥离行尾注释再检查
			var code_part := stripped.split("#")[0]

			for tok in forbidden_tokens:
				regex_word.compile("\\b%s\\b" % tok)
				if regex_word.search(code_part) != null:
					ui_violations.append("%s:%d -> %s" % [path, i + 1, tok])

			if code_part.contains("scenes/"):
				scene_violations.append("%s:%d -> scenes/" % [path, i + 1])

			if declared_class != "" and code_part.contains("preload("):
				if code_part.contains("const %s " % declared_class) or code_part.contains("/%s.gd" % declared_class):
					shadow_violations.append("%s:%d -> preload shadow %s" % [path, i + 1, declared_class])

	assert_equal(ui_violations.size(), 0, "scripts/core/ 必须 0 Control/Node2D/CanvasItem 引用 (发现: %s)" % str(ui_violations))
	assert_equal(scene_violations.size(), 0, "scripts/core/ 必须 0 scenes/ 引用 (发现: %s)" % str(scene_violations))
	assert_equal(shadow_violations.size(), 0, "scripts/core/ 不得存在自遮蔽 preload (发现: %s)" % str(shadow_violations))

func _collect_gd_files(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not name.begins_with("."):
			var full := dir_path + "/" + name
			if dir.current_is_dir():
				_collect_gd_files(full, out)
			elif name.ends_with(".gd"):
				out.append(full)
		name = dir.get_next()
	dir.list_dir_end()
