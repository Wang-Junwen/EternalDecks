# TooltipData 全景悬浮检视数据模型与字典工厂自动化回归测试套件
extends "res://tests/framework/test_case.gd"

const TooltipData = preload("res://scripts/core/models/TooltipData.gd")

func _init() -> void:
	super("TooltipData 全景悬浮检视数据模型与工厂测试")

func run_tests() -> void:
	test_tooltip_data_basic_contract()
	test_eternal_tooltip_all_12_eternals()
	test_eternal_tooltip_with_dynamic_state_and_purified()
	test_terrain_tooltip_all_10_terrains()
	test_terrain_tooltip_sealed_and_dynamic_deck()
	test_recipe_tooltip_all_8_recipes_and_matching()
	test_river_tooltip_wave_and_rare_deck_warning()
	test_heart_tooltip_spec()
	test_star_tooltip_spec()
	test_tier4_reward_tooltip_spec()

# -----------------------------------------------------------------------------
# 1. 基础数据契约测试
# -----------------------------------------------------------------------------
func test_tooltip_data_basic_contract() -> void:
	print("  >>> 子测试: TooltipData 基础数据契约与链式方法")
	var data := TooltipData.new()
	assert_equal(data.title, "", "初始 title 应为空")
	assert_equal(data.sections.size(), 0, "初始 sections 列表应为空")
	
	data.set_header("测试标题", "测试副标题", Color.RED)
	data.set_tag("测试标签", Color.GREEN)
	data.add_section("分块1", "正文内容", Color.BLUE)
	data.set_footer("底部说明")
	
	assert_equal(data.title, "测试标题", "title 链式赋值正确")
	assert_equal(data.subtitle, "测试副标题", "subtitle 链式赋值正确")
	assert_equal(data.header_color, Color.RED, "header_color 链式赋值正确")
	assert_equal(data.tag_text, "测试标签", "tag_text 链式赋值正确")
	assert_equal(data.tag_color, Color.GREEN, "tag_color 链式赋值正确")
	assert_equal(data.sections.size(), 1, "sections 大小应为 1")
	assert_equal(data.sections[0]["title"], "分块1", "section title 正确")
	assert_equal(data.footer_hint, "底部说明", "footer_hint 正确")

# -----------------------------------------------------------------------------
# 2. 全 12 位永恒者检视数据测试
# -----------------------------------------------------------------------------
func test_eternal_tooltip_all_12_eternals() -> void:
	print("  >>> 子测试: 全 12 位永恒者母本字典完整性覆查")
	var et_keys: Array[String] = [
		"A-1", "A-2", "A-3", "A-4",
		"B-1", "B-2", "B-3", "B-4",
		"C-1", "C-2", "C-3", "C-4"
	]
	
	for key in et_keys:
		var data := TooltipData.build_eternal_tooltip_data(key)
		assert_true(data.title.contains(key), "永恒者 %s 的标题必须包含其编号" % key)
		assert_true(data.sections.size() >= 3, "永恒者 %s 必须包含至少 3 个核心 Section (牌库/诅咒/能力)" % key)
		assert_true(data.icon_badge.contains("供奉:"), "永恒者 %s 必须标注供奉宝石需求" % key)
		
		# 验证 A 组共鸣星特性
		if key.begins_with("A-"):
			assert_true(data.tag_text.contains("A 组"), "%s 必须属于 A 组" % key)
			assert_true(data.sections[2]["bbcode"].contains("Stage A 远古共鸣星组件"), "%s 必须标明远古共鸣星组件" % key)
		elif key == "B-4":
			assert_true(data.sections[2]["bbcode"].contains("纯高阶狂暴牌库"), "吸血鬼必须标明纯高阶狂暴牌库无能力卡")
		elif key.begins_with("B-"):
			assert_true(data.tag_text.contains("B 组"), "%s 必须属于 B 组" % key)
		elif key.begins_with("C-"):
			assert_true(data.tag_text.contains("C 组"), "%s 必须属于 C 组" % key)

# -----------------------------------------------------------------------------
# 3. 永恒者动态流向与净化状态测试
# -----------------------------------------------------------------------------
func test_eternal_tooltip_with_dynamic_state_and_purified() -> void:
	print("  >>> 子测试: 永恒者动态卡牌分布追踪与供奉净化状态")
	var engine := GameEngine.new()
	var state: GameState = engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 123)
	
	# 测试未复苏态
	var data_sleeping := TooltipData.build_eternal_tooltip_data("A-1", state)
	assert_true(data_sleeping.sections[1]["title"].contains("沉睡中") or data_sleeping.sections[1]["title"].contains("待激活"), "初始永恒者应显示未激活或沉睡中")
	
	# 手动复苏凤凰至神殿
	var phoenix: EternalState = state.get_eternal(&"ET_PHOENIX")
	if phoenix:
		phoenix.revive_into_shrine(0)
		state.revival_shrine.append(&"ET_PHOENIX")
		
		var data_revived := TooltipData.build_eternal_tooltip_data("A-1", state)
		assert_true(data_revived.sections[1]["title"].contains("生效中"), "复苏入驻神殿后诅咒标题必须为生效中")
		
		# 供奉宝石净化解咒
		phoenix.purify()
		var data_purified := TooltipData.build_eternal_tooltip_data("A-1", state)
		assert_true(data_purified.sections[1]["title"].contains("已供奉解咒"), "供奉后诅咒标题必须变为已供奉解咒")
		assert_true(data_purified.sections[1]["bbcode"].contains("彻底破除"), "解咒后内容必须包含彻底破除说明")

# -----------------------------------------------------------------------------
# 4. 全 10 大地形检视数据测试
# -----------------------------------------------------------------------------
func test_terrain_tooltip_all_10_terrains() -> void:
	print("  >>> 子测试: 全 10 大地形卡牌母本规则与正例覆盖")
	var terrain_ids: Array[String] = [
		"camp", "grassland", "mountain", "riverside", "cave",
		"valley", "forest", "desert", "lake", "swamp"
	]
	
	for tid in terrain_ids:
		var data := TooltipData.build_terrain_tooltip_data(tid)
		assert_true(data.title.length() > 0, "地形 %s 必须有标题" % tid)
		assert_true(data.sections.size() >= 2, "地形 %s 必须包含放置规则与正例说明" % tid)
		assert_true(data.icon_badge.length() > 0, "地形 %s 必须有核心图腾标识" % tid)

# -----------------------------------------------------------------------------
# 5. 地形封印与备选动态卡堆测试
# -----------------------------------------------------------------------------
func test_terrain_tooltip_sealed_and_dynamic_deck() -> void:
	print("  >>> 子测试: 地形石门封印与备选动态卡堆")
	var data_sealed := TooltipData.build_terrain_tooltip_data("mountain", 0, true)
	assert_true(data_sealed.tag_text.contains("已封印"), "已封印地形必须带有已封印标签")
	assert_true(data_sealed.sections[0]["bbcode"].contains("严禁向该行打出任何卡牌"), "已封印地形规则应附带严禁出牌警示")
	
	var data_deck := TooltipData.build_terrain_tooltip_data("mountain", 3, false)
	assert_true(data_deck.sections.size() >= 3, "带备选卡堆的地形必须有动态卡堆说明 Section")
	assert_true(data_deck.sections[2]["bbcode"].contains("3 张"), "必须正确显示剩余卡牌张数 3 张")

# -----------------------------------------------------------------------------
# 6. 智能宝石工坊 8 大配方与手牌匹配测试
# -----------------------------------------------------------------------------
func test_recipe_tooltip_all_8_recipes_and_matching() -> void:
	print("  >>> 子测试: 智能宝石工坊 8 大配方与手牌透视测试")
	for r in range(1, 9):
		var data := TooltipData.build_recipe_tooltip_data(r)
		assert_true(data.title.contains("配方 %d" % r), "配方 %d 标题必须包含对应配方编号" % r)
		assert_true(data.sections.size() >= 3, "配方必须包含规约、透视与消耗警示 3 个 Section")
		if r == 8:
			assert_true(data.subtitle.contains("黄金星星") or data.subtitle.contains("星 4"), "配方 8 必须显式展示黄金星 4 奖赏")
	
	# 测试配方 8 手牌匹配分析
	var hand_missing_9: Array = [
		{"num": 1, "color": 1, "wild": false, "label": "红1"},
		{"num": 5, "color": 2, "wild": false, "label": "蓝5"},
		{"num": 3, "color": 3, "wild": false, "label": "绿3"}
	]
	var data_miss := TooltipData.build_recipe_tooltip_data(8, hand_missing_9, false)
	assert_equal(data_miss.tag_text, "[素材不足]", "缺少数字 9 时应标为素材不足")
	assert_true(data_miss.sections[1]["bbcode"].contains("缺少 数字 9"), "透视说明中必须指出缺少数字 9")
	
	# 测试配方 8 满足条件
	var hand_complete: Array = [
		{"num": 1, "color": 1, "wild": false, "label": "红1"},
		{"num": 5, "color": 2, "wild": false, "label": "蓝5"},
		{"num": 9, "color": 4, "wild": false, "label": "黄9"}
	]
	var data_ok := TooltipData.build_recipe_tooltip_data(8, hand_complete, false)
	assert_equal(data_ok.tag_text, "[可合成]", "素材齐全时必须标为可合成")
	assert_true(data_ok.sections[1]["bbcode"].contains("奇迹素材齐全"), "透视说明应显示奇迹素材齐全")

# -----------------------------------------------------------------------------
# 7. 生命之河与长角神鹿 R 牌提示测试
# -----------------------------------------------------------------------------
func test_river_tooltip_wave_and_rare_deck_warning() -> void:
	print("  >>> 子测试: 生命之河 5 格波浪与致命游戏结束牌警告")
	var data := TooltipData.build_river_tooltip_data(3, 2)
	assert_true(data.title.contains("生命之河"), "生命之河标题正确")
	assert_true(data.tag_text.contains("3 / 5"), "波浪槽蓄水正确")
	assert_true(data.sections[0]["bbcode"].contains("3 / 5"), "正文蓄水数量匹配")
	assert_true(data.sections[1]["bbcode"].contains("2 / 3"), "神鹿 R 牌剩余数量匹配")
	assert_true(data.sections[2]["bbcode"].contains("游戏结束牌") and data.sections[2]["bbcode"].contains("溃败"), "必须包含游戏结束牌致命警示")

# -----------------------------------------------------------------------------
# 8. 心心与星星进度提示测试
# -----------------------------------------------------------------------------
func test_heart_tooltip_spec() -> void:
	print("  >>> 子测试: 公共生命心心提示")
	var data := TooltipData.build_heart_tooltip_data(2, 3)
	assert_true(data.title.contains("心心"), "标题包含心心")
	assert_true(data.tag_text.contains("2 / 3"), "心心数量正确")
	assert_true(data.sections[0]["bbcode"].contains("向队友传牌"), "必须解释消耗途径向队友传牌")
	assert_true(data.sections[1]["bbcode"].contains("亡者苏生"), "必须提及骷髅亡者苏生回心")

func test_star_tooltip_spec() -> void:
	print("  >>> 子测试: 关卡黄金星星进度提示")
	var data := TooltipData.build_star_tooltip_data(3, 4, [0, 1, 3])
	assert_true(data.title.contains("黄金星星"), "标题包含黄金星星")
	assert_true(data.tag_text.contains("3 / 4"), "星数正确")
	assert_true(data.sections[0]["bbcode"].contains("星 1") and data.sections[0]["bbcode"].contains("星 6"), "必须列出全 6 条夺星途径")

# -----------------------------------------------------------------------------
# 9. 第 4 回封印专属奖励测试
# -----------------------------------------------------------------------------
func test_tier4_reward_tooltip_spec() -> void:
	print("  >>> 子测试: 第 4 回封印专属奖励 (Row 0~2)")
	var data_row0 := TooltipData.build_tier4_reward_tooltip_data(0)
	assert_true(data_row0.sections[0]["bbcode"].contains("营地"), "Row 0 封印奖励必须为营地场地卡")
	
	var data_row1 := TooltipData.build_tier4_reward_tooltip_data(1)
	assert_true(data_row1.sections[0]["bbcode"].contains("全满心心"), "Row 1 封印奖励必须为全满心心")
	
	var data_row2 := TooltipData.build_tier4_reward_tooltip_data(2)
	assert_true(data_row2.sections[0]["bbcode"].contains("星 5"), "Row 2 封印奖励必须为星 5")
