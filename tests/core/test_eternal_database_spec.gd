# 核心逻辑单测：全 12 位永恒者元数据库与色彩规范专项测试 (Task #73)
class_name TestEternalDatabaseSpec
extends TestCase

const TestCase = preload("res://tests/framework/test_case.gd")

func _init() -> void:
	super._init("全 12 位永恒者权威数据字典与色彩规范测试 (Task #73)")

func run_tests() -> void:
	test_twelve_eternals_integrity_and_codes()
	test_group_theme_colors_and_naming()
	test_deck_spec_eight_cards_strict_constitution()
	test_curse_restrictions_and_forbidden_rules()
	test_query_api_dual_indexing_and_chips()
	test_eternal_state_model_synchronization()

# -----------------------------------------------------------------------------
# 1. 验证 12 位永恒者数据完整性与编号矩阵 (A-1 ~ C-4)
# -----------------------------------------------------------------------------
func test_twelve_eternals_integrity_and_codes() -> void:
	print("  >>> 子测试: 12 位永恒者完整性与编号矩阵")
	var all_eternals: Array[Dictionary] = EternalDatabase.get_all_eternals()
	assert_equal(all_eternals.size(), 12, "必须完整包含 12 位永恒者元数据")

	var all_ids: Array[StringName] = EternalDatabase.get_all_ids()
	assert_equal(all_ids.size(), 12, "ID 列表数量必须为 12")

	var expected_codes := [
		"A-1", "A-2", "A-3", "A-4",
		"B-1", "B-2", "B-3", "B-4",
		"C-1", "C-2", "C-3", "C-4"
	]
	var actual_codes: Array[String] = EternalDatabase.get_all_codes()
	assert_equal(actual_codes.size(), 12, "编号代码总数必须为 12")
	for c in expected_codes:
		assert_true(actual_codes.has(c), "必须包含编号: %s" % c)

	# 验证各组刚好 4 位神明
	var group_a := EternalDatabase.get_eternals_by_group(EternalDatabase.GROUP_A)
	var group_b := EternalDatabase.get_eternals_by_group(EternalDatabase.GROUP_B)
	var group_c := EternalDatabase.get_eternals_by_group(EternalDatabase.GROUP_C)
	assert_equal(group_a.size(), 4, "A 组必须刚好 4 位永恒者")
	assert_equal(group_b.size(), 4, "B 组必须刚好 4 位永恒者")
	assert_equal(group_c.size(), 4, "C 组必须刚好 4 位永恒者")

# -----------------------------------------------------------------------------
# 2. 验证同组统一主题色与阵营色彩体系 (PRD 第二节 / Admin 痛点 P-01)
# -----------------------------------------------------------------------------
func test_group_theme_colors_and_naming() -> void:
	print("  >>> 子测试: 同组永恒者统一色彩体系与阵营名称")

	# A 组：苍穹天青 (#38BDF8)
	var col_a := EternalDatabase.get_group_color(EternalDatabase.GROUP_A)
	assert_equal(col_a.to_html(false).to_upper(), "38BDF8", "A 组基准主题色必须为 #38BDF8")
	assert_equal(EternalDatabase.get_group_name(EternalDatabase.GROUP_A), "天界与自然", "A 组中文名称正确")

	# B 组：幽冥紫晶 (#C084FC)
	var col_b := EternalDatabase.get_group_color(EternalDatabase.GROUP_B)
	assert_equal(col_b.to_html(false).to_upper(), "C084FC", "B 组基准主题色必须为 #C084FC")
	assert_equal(EternalDatabase.get_group_name(EternalDatabase.GROUP_B), "幽冥与死灵", "B 组中文名称正确")

	# C 组：熔岩琥珀 (#FB923C)
	var col_c := EternalDatabase.get_group_color(EternalDatabase.GROUP_C)
	assert_equal(col_c.to_html(false).to_upper(), "FB923C", "C 组基准主题色必须为 #FB923C")
	assert_equal(EternalDatabase.get_group_name(EternalDatabase.GROUP_C), "深渊与巨兽", "C 组中文名称正确")

	# 遍历 12 位神明，验证同组神明 theme_color 100% 相同
	for et in EternalDatabase.get_all_eternals():
		var grp: StringName = et["group"]
		var expected_col: Color = EternalDatabase.get_group_color(grp)
		var actual_col: Color = et["theme_color"]
		assert_equal(actual_col.to_html(false).to_upper(), expected_col.to_html(false).to_upper(),
			"神明 %s (%s) 主题色必须与所属阵营一致" % [et["name"], et["code"]])

# -----------------------------------------------------------------------------
# 3. 验证 8 张牌库清单构成 (PRD 附录 A / P-03)
# -----------------------------------------------------------------------------
func test_deck_spec_eight_cards_strict_constitution() -> void:
	print("  >>> 子测试: 12 位永恒者专属 8 张牌库清单构成")

	for et in EternalDatabase.get_all_eternals():
		var deck: Array[Dictionary] = et["deck_spec"]
		assert_equal(deck.size(), 8, "神明 %s 专属牌库数量必须严格为 8 张" % et["name"])

	# 抽检 A-1 凤凰
	var phoenix_deck := EternalDatabase.get_deck_spec(&"ET_PHOENIX")
	assert_equal(phoenix_deck.size(), 8, "凤凰牌库必须为 8 张")
	assert_equal(phoenix_deck[0]["color"], CardDefinition.CardColor.GREEN, "凤凰第 1 张为绿牌")
	assert_equal(phoenix_deck[0]["num"], 3, "凤凰第 1 张为 3")
	assert_equal(phoenix_deck[1]["num"], 6, "凤凰第 2 张为 6")
	assert_equal(phoenix_deck[2]["color"], CardDefinition.CardColor.YELLOW, "凤凰第 3 张为黄/棕色")
	assert_equal(phoenix_deck[2]["num"], 6, "凤凰第 3 张为 6")
	assert_equal(phoenix_deck[6]["color"], CardDefinition.CardColor.RED, "凤凰第 7 张为红牌")
	assert_equal(phoenix_deck[6]["num"], 9, "凤凰第 7 张为 9")
	assert_true(phoenix_deck[7]["is_ability"], "凤凰第 8 张必须为专属能力卡")
	assert_equal(phoenix_deck[7]["ability_id"], &"ABILITY_PHOENIX", "能力卡 ID 必须为 ABILITY_PHOENIX")

	# 抽检 A-4 妖精 (按基础规则12.jpg 核对)
	var fairy_deck := EternalDatabase.get_deck_spec(&"ET_FAIRY")
	assert_equal(fairy_deck[0]["color"], CardDefinition.CardColor.GREEN, "妖精第 1 张为绿牌")
	assert_equal(fairy_deck[2]["color"], CardDefinition.CardColor.BLUE, "妖精第 3 张为蓝牌")
	assert_equal(fairy_deck[3]["color"], CardDefinition.CardColor.YELLOW, "妖精第 4 张为黄牌")

	# 抽检 C-1 美杜莎 (黄蓝双色) & C-4 木乃伊 (红绿双色)
	var medusa_deck := EternalDatabase.get_deck_spec(&"ET_MEDUSA")
	assert_true(medusa_deck[0]["is_dual"], "美杜莎第 1 张必须为双色卡")
	assert_equal(medusa_deck[0]["color"], CardDefinition.CardColor.YELLOW, "美杜莎第 1 张主色为黄")
	assert_equal(medusa_deck[0]["secondary_color"], CardDefinition.CardColor.BLUE, "美杜莎第 1 张副色为蓝")
	var mummy_deck := EternalDatabase.get_deck_spec(&"ET_MUMMY")
	assert_true(mummy_deck[0]["is_dual"], "木乃伊第 1 张必须为双色卡")
	assert_equal(mummy_deck[0]["color"], CardDefinition.CardColor.RED, "木乃伊第 1 张主色为红")
	assert_equal(mummy_deck[0]["secondary_color"], CardDefinition.CardColor.GREEN, "木乃伊第 1 张副色为绿")

	# 抽检 B-1 幽灵 (含 1 张 R 牌与 1 张能力牌)
	var ghost_deck := EternalDatabase.get_deck_spec(&"ET_GHOST")
	assert_true(ghost_deck[6]["is_rare"], "幽灵第 7 张必须为万能神鹿 R 牌")
	assert_true(ghost_deck[7]["is_ability"], "幽灵第 8 张必须为能力卡")
	assert_equal(ghost_deck[7]["ability_id"], &"ABILITY_GHOST", "能力卡 ID 必须为 ABILITY_GHOST")

	# 抽检 B-4 吸血鬼 (含 2 张 R 牌，无能力牌)
	var vampire_deck := EternalDatabase.get_deck_spec(&"ET_VAMPIRE")
	assert_true(vampire_deck[6]["is_rare"], "吸血鬼第 7 张必须为万能神鹿 R 牌")
	assert_true(vampire_deck[7]["is_rare"], "吸血鬼第 8 张必须为万能神鹿 R 牌")
	assert_false(vampire_deck[7]["is_ability"], "吸血鬼第 8 张绝非能力卡")

	# 抽检 C-2 米诺陶 (米诺陶能力卡)
	var minotaur_deck := EternalDatabase.get_deck_spec(&"ET_MINOTAUR")
	assert_true(minotaur_deck[7]["is_ability"], "米诺陶第 8 张为专属能力卡")
	assert_equal(minotaur_deck[7]["ability_id"], &"ABILITY_MINOTAUR", "能力卡 ID 必须为 ABILITY_MINOTAUR")

# -----------------------------------------------------------------------------
# 4. 验证诅咒条款与禁止规则
# -----------------------------------------------------------------------------
func test_curse_restrictions_and_forbidden_rules() -> void:
	print("  >>> 子测试: 官方诅咒条款与禁止项合规")

	# A 组禁数字: 凤凰禁1, 美人鱼禁4, 国王禁6, 妖精禁9
	var et_phoenix := EternalDatabase.get_eternal(&"ET_PHOENIX")
	assert_equal(et_phoenix["forbidden_numbers"], [1], "凤凰禁打出 1")
	var et_mermaid := EternalDatabase.get_eternal(&"ET_MERMAID")
	assert_equal(et_mermaid["forbidden_numbers"], [4], "美人鱼禁打出 4")
	var et_king := EternalDatabase.get_eternal(&"ET_KING")
	assert_equal(et_king["forbidden_numbers"], [6], "国王禁打出 6")
	var et_fairy := EternalDatabase.get_eternal(&"ET_FAIRY")
	assert_equal(et_fairy["forbidden_numbers"], [9], "妖精禁打出 9")

	# B 组: 幽灵禁5,7; 骷髅禁2,8; 女巫禁R牌; 吸血鬼禁紫牌
	var et_ghost := EternalDatabase.get_eternal(&"ET_GHOST")
	assert_equal(et_ghost["forbidden_numbers"], [5, 7], "幽灵禁打出 5 和 7")
	var et_skeleton := EternalDatabase.get_eternal(&"ET_SKELETON")
	assert_equal(et_skeleton["forbidden_numbers"], [2, 8], "骷髅禁打出 2 和 8")
	var et_witch := EternalDatabase.get_eternal(&"ET_WITCH")
	assert_true(et_witch["forbid_rare_cards"], "女巫严禁打出 R 牌")
	var et_vampire := EternalDatabase.get_eternal(&"ET_VAMPIRE")
	assert_true(CardDefinition.CardColor.PURPLE in et_vampire["forbidden_colors"], "吸血鬼严禁打出紫色牌")

	# C 组: 美杜莎禁红与红绿, 米诺陶禁蓝与蓝黄, 克拉肯禁绿与红绿, 木乃伊禁黄与蓝黄
	var et_medusa := EternalDatabase.get_eternal(&"ET_MEDUSA")
	assert_true(et_medusa["forbid_red_green_dual"], "美杜莎禁红绿双色")
	var et_minotaur := EternalDatabase.get_eternal(&"ET_MINOTAUR")
	assert_true(et_minotaur["forbid_blue_yellow_dual"], "米诺陶禁蓝黄双色")
	var et_kraken := EternalDatabase.get_eternal(&"ET_KRAKEN")
	assert_true(et_kraken["forbid_red_green_dual"], "克拉肯禁红绿双色")
	var et_mummy := EternalDatabase.get_eternal(&"ET_MUMMY")
	assert_true(et_mummy["forbid_blue_yellow_dual"], "木乃伊禁蓝黄双色")

# -----------------------------------------------------------------------------
# 5. 验证双向检索 API 与 2x4 色块点阵数据
# -----------------------------------------------------------------------------
func test_query_api_dual_indexing_and_chips() -> void:
	print("  >>> 子测试: 双向索引检索与 2x4 色块轻量点阵")

	# ID 与 Code 双向索引一致性
	var et_by_id := EternalDatabase.get_eternal(&"ET_PHOENIX")
	var et_by_code := EternalDatabase.get_eternal("A-1")
	assert_equal(et_by_id["id"], et_by_code["id"], "通过 ID 与通过 Code 检索结果必须完全一致")
	assert_equal(et_by_id["code"], "A-1", "Code 必须为 A-1")

	# 2x4 色块矩阵轻量数据生成
	var chips: Array[Dictionary] = EternalDatabase.get_deck_chips_data("A-1")
	assert_equal(chips.size(), 8, "色块矩阵数据必须刚好 8 个")
	assert_equal(chips[0]["label"], "3", "首个色块标签应为 3")
	assert_equal(chips[7]["label"], "专属", "第 8 个色块标签应为 专属")
	assert_true(chips[7]["is_ability"], "第 8 个色块为能力卡")

	var vampire_chips: Array[Dictionary] = EternalDatabase.get_deck_chips_data("B-4")
	assert_equal(vampire_chips[6]["label"], "R", "吸血鬼第 7 个色块为 R")
	assert_equal(vampire_chips[7]["label"], "R", "吸血鬼第 8 个色块为 R")
	assert_true(vampire_chips[7]["is_rare"], "吸血鬼第 8 个色块为 R 牌")

# -----------------------------------------------------------------------------
# 6. 验证 EternalState 业务实体与数据库同步机制
# -----------------------------------------------------------------------------
func test_eternal_state_model_synchronization() -> void:
	print("  >>> 子测试: EternalState 业务实体自动同步与持久化")

	# 实例化 EternalState，验证自动从 EternalDatabase 同步元数据
	var et := EternalState.new(&"ET_PHOENIX", "凤凰", &"A", 0)
	assert_equal(et.code, "A-1", "自动填充 code 为 A-1")
	assert_equal(et.title, "烈焰涅槃之神", "自动填充称号")
	assert_equal(et.en_name, "Phoenix", "自动填充英文名")
	assert_equal(et.theme_color.to_html(false).to_upper(), "38BDF8", "自动填充 A 组青金色")
	assert_equal(et.curse_icon, "[ 1 ❌ ]", "自动填充诅咒简标")
	assert_equal(et.revival_reward, "★ 1 星", "自动填充复苏奖励说明")

	# 序列化与反序列化验证
	var serialized := et.serialize()
	assert_equal(serialized["code"], "A-1", "序列化包含 code")
	assert_equal(serialized["title"], "烈焰涅槃之神", "序列化包含 title")

	var restored := EternalState.new()
	restored.deserialize(serialized)
	assert_equal(restored.code, "A-1", "反序列化恢复 code")
	assert_equal(restored.title, "烈焰涅槃之神", "反序列化恢复 title")
	assert_equal(restored.theme_color.to_html(false).to_upper(), "38BDF8", "反序列化同步主题色")
