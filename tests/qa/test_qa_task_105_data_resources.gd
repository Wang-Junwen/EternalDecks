# tests/qa/test_qa_task_105_data_resources.gd
# #105 数据驱动 Resource 迁移（Core + UI 整单最终验收）独立 QA 黑盒验收套件
# 依据：《官方规则母本》与 PRD_105_Data_Driven_Resources.md 独立编写
class_name TestQATask105DataResources
extends TestCase

const UIGeometryAuditor = preload("res://tests/framework/ui_geometry_auditor.gd")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_TERRAIN_SLOT := preload("res://scenes/components/TerrainCardSlot.tscn")
const PREFAB_STAGE_SELECT := preload("res://scenes/stages/StageSelectScreen.tscn")
const PREFAB_STAGE_BRIEFING := preload("res://scenes/ui/StageBriefingDialog.tscn")
const PREFAB_STAGE_DETAILS := preload("res://scenes/ui/StageDetailsPanel.tscn")

func _init() -> void:
	super("【QA 独立验收 #105】数据驱动 Resource (.tres) Core+UI 整单验收与架构/几何审计")

func run_tests() -> void:
	await _test_01_tres_assets_direct_loading_and_completeness()
	await _test_02_rulebook_12_eternals_deck_and_curse_equivalence()
	await _test_03_eternal_database_and_engine_api_equivalence()
	await _test_04_terrains_10_rules_and_alias_equivalence()
	await _test_05_stages_6_chain_and_compat_facades()
	await _test_06_recipes_8_and_tooltip_equivalence()
	await _test_07_negative_boundaries_isolation_and_reload()
	await _test_08_core_zero_ui_dependency_and_no_shadow_preload()
	await _test_09_ui_hardcoding_cleanup_audit()
	await _test_10_ui_terrain_card_slot_10_tres_and_hover_flow()
	await _test_11_ui_stages_6_tres_blackbox_click_flow_and_geometry()
	await _test_12_ui_board_terrain_presenter_10_terrains_and_geometry()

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
		assert_equal(et_state.exclusive_deck.size(), 8, "对局永恒者初始牌池应有 8 张卡: %s" % et_id)
		for idx in range(8):
			var inst: CardInstance = st.get_card_instance(et_state.exclusive_deck[idx])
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

# ==============================================================================
# 9. UI 侧冗余硬编码清理源码审计（Static Guard）
# ==============================================================================
func _test_09_ui_hardcoding_cleanup_audit() -> void:
	print("  >>> [QA-105-09] UI 侧 6 个目标文件冗余硬编码清理与统一数据源接入审计")

	var target_files: Dictionary = {
		"res://scenes/board/BoardView.gd": ["TerrainDatabase."],
		"res://scenes/board/presenters/BoardTerrainPresenter.gd": ["TerrainDatabase."],
		"res://scenes/components/TerrainCardSlot.gd": ["TerrainDatabase."],
		"res://scenes/stages/StageSelectScreen.gd": ["StageDatabase.", "CampaignProgress.get_"],
		"res://scenes/ui/StageDetailsPanel.gd": ["CampaignProgress.get_stage_metadata"],
		"res://scenes/ui/StageBriefingDialog.gd": ["StageDatabase.get_stage"]
	}

	var forbidden_symbols: Array[String] = [
		"TERRAIN_DISPLAY_CONFIG",
		"TERRAIN_VISUALS",
		"_get_stage_difficulty_stars",
		"_get_stage_master_info",
		"CampaignProgress.STAGE_METADATA"
	]

	for path in target_files.keys():
		var f := FileAccess.open(path, FileAccess.READ)
		assert_not_null(f, "目标 UI 脚本必须可读: %s" % path)
		if f == null:
			continue
		var content := f.get_as_text()
		f.close()

		# 剥离纯注释行再检查，防止历史注释误报
		var code_lines: Array[String] = []
		for raw_line in content.split("\n"):
			var stripped := raw_line.strip_edges()
			if stripped == "" or stripped.begins_with("#"):
				continue
			code_lines.append(stripped.split("#")[0])
		var code_only := "\n".join(code_lines)

		for sym in forbidden_symbols:
			assert_false(
				code_only.contains(sym),
				"%s 不得残留旧硬编码或已废弃常量访问: %s" % [path, sym]
			)

		var required_tokens: Array = target_files[path]
		for req in required_tokens:
			assert_true(
				code_only.contains(req),
				"%s 必须接入统一数据接口: %s" % [path, req]
			)

# ==============================================================================
# 10. 全 10 种地形 TerrainCardSlot 渲染对齐 .tres、别名/封印与 Tooltip 黑盒交互
# ==============================================================================
func _test_10_ui_terrain_card_slot_10_tres_and_hover_flow() -> void:
	print("  >>> [QA-105-10] 全 10 种官方地形 TerrainCardSlot 渲染对齐 .tres、封印与悬停流")

	var terrain_slugs: Array[String] = [
		"camp", "mountain", "cave", "forest", "lake",
		"grassland", "riverside", "valley", "desert", "swamp"
	]

	var slot: TerrainCardSlot = PREFAB_TERRAIN_SLOT.instantiate()
	await _mount_1080p(slot, false)

	var inspected_data: Array[TooltipData] = []
	var cancel_count: Array[int] = [0]
	slot.inspect_requested.connect(func(d: TooltipData): inspected_data.append(d))
	slot.inspect_canceled.connect(func(): cancel_count[0] += 1)

	for i in range(terrain_slugs.size()):
		var slug: String = terrain_slugs[i]
		var tres_def := ResourceLoader.load("res://data/terrains/%s.tres" % slug) as TerrainDefinition
		assert_not_null(tres_def, "%s.tres 必须成功加载" % slug)
		if tres_def == null:
			continue

		# 1) 动态牌堆有余量态
		slot.setup(i % 3, tres_def.terrain_id, 3, false, true)
		assert_equal(slot.terrain_title.text, tres_def.display_name, "[%s] terrain_title 必须对齐 .tres display_name" % slug)
		assert_equal(slot.difficulty_stars.text, tres_def.difficulty_stars, "[%s] difficulty_stars 必须对齐 .tres" % slug)
		assert_equal(slot.rune_icon.text, tres_def.symbol_text, "[%s] rune_icon 必须对齐 .tres symbol_text" % slug)
		assert_equal(slot.rule_short_label.text, tres_def.rule_short, "[%s] rule_short_label 必须对齐 .tres" % slug)
		assert_true(slot.text.contains(tres_def.title_badge), "[%s] 兼容 Label.text 必须含 title_badge" % slug)
		assert_true(slot.deck_badge.visible and slot.deck_badge.text.contains("3张"), "[%s] 有余量时 DeckBadge 必须显示 3张" % slug)

		var sb := slot.card_base.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(sb, "[%s] card_base 必须存在 StyleBoxFlat" % slug)
		if sb != null:
			assert_true(sb.bg_color.is_equal_approx(tres_def.card_bg_color), "[%s] 卡面底色必须对齐 .tres card_bg_color" % slug)
			assert_true(sb.border_color.is_equal_approx(tres_def.card_accent_color), "[%s] 边框高亮色必须对齐 .tres card_accent_color" % slug)

		# 2) 黑盒悬停触发 inspect_requested / inspect_canceled 信号流
		var prev_count := inspected_data.size()
		slot.hover_hit_area.mouse_entered.emit()
		assert_equal(inspected_data.size(), prev_count + 1, "[%s] 悬停进入必须发射 inspect_requested" % slug)
		if inspected_data.size() > prev_count:
			var tip: TooltipData = inspected_data[inspected_data.size() - 1]
			assert_true(tip.title.contains(tres_def.display_name), "[%s] Tooltip 标题必须包含地形名" % slug)
			assert_equal(tip.source_node, slot, "[%s] Tooltip source_node 必须指向 TerrainCardSlot" % slug)
		var prev_cancel := cancel_count[0]
		slot.hover_hit_area.mouse_exited.emit()
		assert_equal(cancel_count[0], prev_cancel + 1, "[%s] 悬停离开必须发射 inspect_canceled" % slug)

		# 3) 静态无动态牌堆态
		slot.setup(i % 3, tres_def.terrain_id, 0, false, false)
		assert_false(slot.deck_badge.visible, "[%s] 无动态牌堆时 DeckBadge 必须隐藏" % slug)
		assert_true(slot.text.contains(tres_def.rule_detail), "[%s] 静态行兼容文本必须包含 rule_detail" % slug)

		# 4) 第 4 回石门封印遮罩态
		slot.setup(i % 3, tres_def.terrain_id, 0, true, true)
		assert_true(slot.seal_overlay.visible, "[%s] 封印态必须显示玄武岩石门遮罩" % slug)
		assert_true(slot.deck_badge.visible and slot.deck_badge.text.contains("已封印"), "[%s] 封印态 DeckBadge 必须显示已封印" % slug)
		assert_true(slot.text.contains("封印"), "[%s] 封印态兼容文本必须含封印" % slug)

	# 别名、前缀与非法 ID 逆向边界
	var cave_tres := ResourceLoader.load("res://data/terrains/cave.tres") as TerrainDefinition
	slot.setup(1, &"terrain_cave", 1, false, true)
	assert_equal(slot.terrain_title.text, cave_tres.display_name, "terrain_cave 前缀必须正确渲染洞窟")
	slot.setup(1, &"洞穴", 1, false, true)
	assert_equal(slot.terrain_title.text, cave_tres.display_name, "中文别名 '洞穴' 必须正确渲染洞窟")

	var camp_tres := ResourceLoader.load("res://data/terrains/camp.tres") as TerrainDefinition
	slot.setup(2, &"INVALID_TERRAIN_404", 0, false, false)
	assert_equal(slot.terrain_title.text, camp_tres.display_name, "非法地形 ID 必须安全回退至营地且不崩溃")

	await _unmount_and_free(slot)

# ==============================================================================
# 11. 全 6 关 StageSelectScreen / StageBriefingDialog / StageDetailsPanel 对齐 .tres 与 1080p 审计
# ==============================================================================
func _test_11_ui_stages_6_tres_blackbox_click_flow_and_geometry() -> void:
	print("  >>> [QA-105-11] 全 6 关选关/战备指挥台/详情面板对齐 .tres、黑盒点击流与 1920x1080 审计")

	var stage_slugs: Array[String] = ["stage_a", "stage_b", "stage_c", "stage_d", "stage_e", "stage_f"]
	var stage_tres_list: Array[StageDefinition] = []
	for slug in stage_slugs:
		var sd := ResourceLoader.load("res://data/stages/%s.tres" % slug) as StageDefinition
		assert_not_null(sd, "%s.tres 必须成功加载" % slug)
		if sd != null:
			stage_tres_list.append(sd)

	# A) StageSelectScreen 卡片构建、顺序、星级与黑盒点击弹出 Briefing 流
	# 在隔离临时路径重置 SaveService 默认战役进度（不污染正式玩家存档），以独立校验 .tres 的 unlocked_by_default
	var tree := Engine.get_main_loop() as SceneTree
	var save_svc: Node = tree.root.get_node_or_null("SaveService") if (tree != null and tree.root != null) else null
	var prev_save_path: String = ""
	var isolated_save_path := "user://qa_105_isolated_campaign.json"
	if FileAccess.file_exists(isolated_save_path):
		DirAccess.remove_absolute(isolated_save_path)
	if save_svc != null and save_svc.has_method("get_save_path") and save_svc.has_method("set_save_path_for_test"):
		prev_save_path = String(save_svc.call("get_save_path"))
		save_svc.call("set_save_path_for_test", isolated_save_path)
		if save_svc.has_method("reset_campaign"):
			save_svc.call("reset_campaign", isolated_save_path)

	var stage_select: StageSelectScreen = PREFAB_STAGE_SELECT.instantiate()
	await _mount_1080p(stage_select, true)
	# 兼容无 SaveService 时回退的本地 router 进度重置
	if stage_select.router != null:
		stage_select.router.campaign_progress = CampaignProgress.create_default()
		stage_select.router.save_data = {
			"unlocked_stages": stage_select.router.campaign_progress.unlocked_stages.duplicate(),
			"stage_stars": {},
			"best_turns": {}
		}
		stage_select._build_stage_cards()
		await stage_select.get_tree().process_frame

	assert_equal(stage_select.card_nodes.size(), 6, "StageSelectScreen 必须渲染全部 6 张关卡卡片")
	for sd in stage_tres_list:
		var sid := String(sd.stage_id)
		var card: StageCard = stage_select.card_nodes.get(sid, null)
		assert_not_null(card, "StageSelectScreen 必须包含卡片 %s" % sid)
		if card != null:
			assert_equal(card.stage_title, sd.title, "[%s] StageCard.stage_title 必须对齐 .tres" % sid)
			assert_equal(card.stage_subtitle, sd.subtitle, "[%s] StageCard.stage_subtitle 必须对齐 .tres" % sid)
			assert_equal(card.difficulty, sd.difficulty_stars, "[%s] StageCard.difficulty 必须对齐 .tres difficulty_stars" % sid)
			assert_equal(card.target_stars, sd.target_stars, "[%s] StageCard.target_stars 必须对齐 .tres" % sid)
			assert_equal(card.prerequisite_stage, String(sd.prerequisite_stage), "[%s] StageCard.prerequisite_stage 必须对齐 .tres" % sid)
			assert_equal(card.is_unlocked, sd.unlocked_by_default, "[%s] 初始解锁态必须对齐 .tres unlocked_by_default" % sid)

	var geo_topbar := UIGeometryAuditor.audit_tree(stage_select.get_node("TopBar"), true)
	assert_true(geo_topbar.passed, "StageSelectScreen.TopBar 在 1920x1080 下必须通过 UIGeometryAuditor (问题: %s)" % str(geo_topbar.issues))
	var geo_carousel := UIGeometryAuditor.audit_tree(stage_select.stage_carousel, true)
	assert_true(geo_carousel.passed, "StageSelectScreen.StageCarousel 在 1920x1080 下必须通过 UIGeometryAuditor (问题: %s)" % str(geo_carousel.issues))

	# 黑盒点击流：通过 Stage A 卡片按钮触发 pressed 弹出 StageBriefingDialog
	var card_a: StageCard = stage_select.card_nodes.get("STAGE_A", null)
	assert_not_null(card_a, "STAGE_A 卡片必须存在")
	if card_a != null and card_a.action_button != null:
		card_a.action_button.pressed.emit()
		await stage_select.get_tree().create_timer(0.24).timeout
		assert_true(stage_select.stage_briefing_dialog.visible, "点击 Stage A 卡片后必须弹出 StageBriefingDialog")
		assert_true(
			stage_select.stage_briefing_dialog.stage_title_label.text.contains(stage_tres_list[0].title),
			"弹出 StageBriefingDialog 标题必须匹配 stage_a.tres"
		)
		var geo_popup := UIGeometryAuditor.audit_tree(stage_select.stage_briefing_dialog, true)
		assert_true(geo_popup.passed, "弹出态 StageBriefingDialog 必须通过 1920x1080 UIGeometryAuditor (问题: %s)" % str(geo_popup.issues))

	await _unmount_and_free(stage_select)
	if save_svc != null and prev_save_path != "" and save_svc.has_method("set_save_path_for_test"):
		save_svc.call("set_save_path_for_test", prev_save_path)
	if FileAccess.file_exists(isolated_save_path):
		DirAccess.remove_absolute(isolated_save_path)

	# B) StageBriefingDialog 全 6 关逐关文本对齐 .tres 与 1080p 审计
	var briefing: StageBriefingDialog = PREFAB_STAGE_BRIEFING.instantiate()
	await _mount_1080p(briefing, true)

	for sd in stage_tres_list:
		var sid := String(sd.stage_id)
		briefing.open_for_stage(sid)
		await briefing.get_tree().create_timer(0.22).timeout
		assert_true(briefing.stage_title_label.text.contains(sd.title), "[%s] Briefing 标题必须包含 .tres title" % sid)
		assert_true(briefing.bg_lore_label.text.contains(sd.lore), "[%s] Briefing 背景必须包含 .tres lore" % sid)
		assert_true(briefing.objective_label.text.contains(sd.objective_desc), "[%s] Briefing 目标必须包含 .tres objective_desc" % sid)
		assert_true(briefing.eternals_label.text.contains(sd.eternals_briefing), "[%s] Briefing 永恒者必须包含 .tres eternals_briefing" % sid)
		assert_true(briefing.mechanics_label.text.contains(sd.mechanics_briefing), "[%s] Briefing 机制必须包含 .tres mechanics_briefing" % sid)
		assert_equal(briefing.ways_to_star_panel.visible, sid == "STAGE_A", "[%s] ways_to_star_panel 仅 Stage A 可见" % sid)

	var geo_briefing := UIGeometryAuditor.audit_tree(briefing, true)
	assert_true(geo_briefing.passed, "StageBriefingDialog 在 1920x1080 下必须通过 UIGeometryAuditor (问题: %s)" % str(geo_briefing.issues))

	# 非法关卡 ID 逆向防御
	briefing.open_for_stage("STAGE_INVALID_999")
	await briefing.get_tree().process_frame
	assert_true(briefing.stage_title_label.text.contains("STAGE_INVALID_999"), "非法关卡 ID 打开 Briefing 应安全回退")

	await _unmount_and_free(briefing)

	# C) StageDetailsPanel 全 6 关逐关对齐 .tres 与 1080p 审计
	var details: StageDetailsPanel = PREFAB_STAGE_DETAILS.instantiate()
	await _mount_1080p(details, true)

	for sd in stage_tres_list:
		var sid := String(sd.stage_id)
		details.open_for_stage(sid)
		await details.get_tree().create_timer(0.20).timeout
		assert_true(details.title_label.text.contains(sd.title), "[%s] StageDetailsPanel 标题必须包含 .tres title" % sid)
		if sid != "STAGE_A":
			assert_true(details.objective_label.text.contains(sd.description), "[%s] StageDetailsPanel 目标必须包含 .tres description" % sid)
			assert_true(details.objective_label.text.contains("收集 4 把钥匙"), "[%s] StageDetailsPanel 必须展示收集 4 把钥匙" % sid)

	var geo_details := UIGeometryAuditor.audit_tree(details, true)
	assert_true(geo_details.passed, "StageDetailsPanel 在 1920x1080 下必须通过 UIGeometryAuditor (问题: %s)" % str(geo_details.issues))

	details.open_for_stage("STAGE_UNKNOWN_404")
	await details.get_tree().process_frame
	assert_true(details.title_label.text.contains("STAGE_UNKNOWN_404"), "非法关卡 ID 打开 StageDetailsPanel 应安全回退")

	await _unmount_and_free(details)

# ==============================================================================
# 12. BoardView + BoardTerrainPresenter 渲染对齐 .tres 与 1920x1080 几何审计
# ==============================================================================
func _test_12_ui_board_terrain_presenter_10_terrains_and_geometry() -> void:
	print("  >>> [QA-105-12] BoardView + BoardTerrainPresenter 全 10 地形渲染对齐 .tres 与 1080p 几何审计")

	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_1080p(board, true)

	var engine := GameEngine.new()
	var state: GameState = engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 2026)
	board.setup(engine)
	await board.get_tree().process_frame
	await board.get_tree().process_frame

	var tp: BoardTerrainPresenter = board.terrain_presenter as BoardTerrainPresenter
	assert_not_null(tp, "BoardView.terrain_presenter 必须为 BoardTerrainPresenter 实例")

	# 1) 验证开局三行均由 TerrainDatabase 对齐 .tres
	for r in range(FieldState.ROWS_COUNT):
		var tid: StringName = state.field.get_row_terrain(r)
		var tres_def := ResourceLoader.load("res://data/terrains/%s.tres" % String(tid)) as TerrainDefinition
		assert_not_null(tres_def, "开局行 %d 地形 .tres 必须存在: %s" % [r, tid])
		if tres_def != null:
			assert_equal(board.get_row_terrain_name(r), tres_def.title_badge, "BoardView.get_row_terrain_name(%d) 必须对齐 .tres" % r)
			assert_equal(tp.get_row_terrain_name(r), tres_def.title_badge, "Presenter.get_row_terrain_name(%d) 必须对齐 .tres" % r)

	# 2) 验证全 10 种地形（含新增 valley / desert / swamp）动态切换与渲染对齐 .tres
	var all_slugs: Array[String] = [
		"camp", "mountain", "cave", "forest", "lake",
		"grassland", "riverside", "valley", "desert", "swamp"
	]
	for slug in all_slugs:
		var tres_def := ResourceLoader.load("res://data/terrains/%s.tres" % slug) as TerrainDefinition
		assert_not_null(tres_def, "%s.tres 必须加载成功" % slug)
		if tres_def == null:
			continue

		tp.on_terrain_changed(2, tres_def.terrain_id, &"camp", 2)
		assert_true(
			tp.rule_explanation_label.text.contains(tres_def.title_badge),
			"[%s] 更迭播报必须包含 .tres title_badge" % slug
		)
		assert_true(
			tp.rule_explanation_label.text.contains(tres_def.rule_short),
			"[%s] 更迭播报必须包含 .tres rule_short" % slug
		)
		var tag_node: Label = tp.get_terrain_tag_node(2)
		if tag_node is TerrainCardSlot:
			var slot := tag_node as TerrainCardSlot
			assert_equal(slot.terrain_title.text, tres_def.display_name, "[%s] 行 2 TerrainCardSlot 标题必须同步更新" % slug)
			assert_equal(slot.rule_short_label.text, tres_def.rule_short, "[%s] 行 2 TerrainCardSlot 规则必须同步更新" % slug)

	# 3) 逆向防御：普通 Label 降级路径 + 非法地形 ID
	var fallback_lbl := Label.new()
	board.add_child(fallback_lbl)
	var presenter := BoardTerrainPresenter.new()
	presenter.setup(board, [fallback_lbl], board.rule_explanation_label)
	presenter.update_terrain_tag_display(0, &"valley", 1, false, true)
	var valley_tres := ResourceLoader.load("res://data/terrains/valley.tres") as TerrainDefinition
	assert_true(fallback_lbl.text.contains(valley_tres.title_badge), "普通 Label 降级路径必须正确渲染 valley.tres")
	presenter.update_terrain_tag_display(0, &"UNKNOWN_TERRAIN_XYZ", 0, false, false)
	assert_true(fallback_lbl.text.contains("UNKNOWN_TERRAIN_XYZ"), "非法地形在普通 Label 降级路径应安全回退")
	presenter.dispose()
	fallback_lbl.queue_free()

	# 等待翻牌 Tween 与票据完全收束后做 1920x1080 几何审计
	await board.get_tree().create_timer(0.50).timeout
	var geo_board := UIGeometryAuditor.audit_tree(board, true)
	assert_true(geo_board.passed, "BoardView (含全 10 地形切换后) 必须通过 1920x1080 UIGeometryAuditor (问题: %s)" % str(geo_board.issues))

	await _unmount_and_free(board)

func _mount_1080p(node: Node, set_full_size: bool = true) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.size = Vector2i(1920, 1080)
		tree.root.add_child(node)
		if set_full_size and node is Control:
			(node as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await tree.process_frame
		await tree.process_frame

func _unmount_and_free(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame
