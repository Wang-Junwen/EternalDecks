# 悬浮检视器 (UniversalHoverTooltip) 与实体场地卡 (TerrainCardSlot) 系统全景自动化回归测试套件
# 严格依循 docs/designer/Board_Hover_Tips_And_Terrain_System_PRD.md 定本规范
extends "res://tests/framework/test_case.gd"

const TooltipData = preload("res://scripts/core/models/TooltipData.gd")
const UniversalHoverTooltip = preload("res://scenes/ui/UniversalHoverTooltip.gd")
const TerrainCardSlot = preload("res://scenes/components/TerrainCardSlot.gd")

func _init() -> void:
	super("悬浮检视器与实体场地卡全景系统测试")

func run_tests() -> void:
	await test_tooltip_data_eternals_full_matrix()
	await test_tooltip_data_terrains_and_resources_matrix()
	test_universal_hover_tooltip_edge_clamping_math()
	test_universal_hover_tooltip_lifecycle_and_mouse_filter()
	test_terrain_card_slot_lifecycle_and_deck_thickness()
	test_board_view_integration_and_mouse_transparency()

# ==============================================================================
# 1. 验证 TooltipData 工厂方法：全 12 位永恒者全景数据字典与动态状态
# ==============================================================================
func test_tooltip_data_eternals_full_matrix() -> void:
	print("  >>> 子测试: TooltipData 全 12 位永恒者母本数据与动态状态完整性")

	# 12 位永恒者映射字典 (代号 -> [中文名, 供奉宝石, 诅咒禁令符号, 能力卡名称])
	var eternal_expectations: Dictionary = {
		"A-1": ["凤凰", "红宝石", "[ 1 ✖ ]", "涅槃"],
		"A-2": ["美人鱼", "蓝宝石", "[ 4 ✖ ]", "潮汐"],
		"A-3": ["国王", "黄宝石", "[ 6 ✖ ]", "统御"],
		"A-4": ["妖精", "绿宝石", "[ 9 ✖ ]", "奇迹"],
		"B-1": ["幽灵", "紫宝石", "[ 5, 7 ✖ ]", "全知低语"],
		"B-2": ["骷髅", "灰白宝石", "[ 2, 8 ✖ ]", "亡者苏生"],
		"B-3": ["女巫", "橙宝石", "[ R ✖ ]", "秘术炼成"],
		"B-4": ["吸血鬼", "暗红宝石", "[ 紫 ✖ ]", "永夜降临"],
		"C-1": ["美杜莎", "翠绿宝石", "[ 红/红绿 ✖ ]", "石化逆转"],
		"C-2": ["米诺陶", "深蓝宝石", "[ 蓝/蓝黄 ✖ ]", "迷宫置换"],
		"C-3": ["克拉肯", "青绿宝石", "[ 绿/红绿 ✖ ]", "深渊触手"],
		"C-4": ["木乃伊", "苍黄宝石", "[ 黄/蓝黄 ✖ ]", "古墓秘藏"],
	}

	for et_id in eternal_expectations.keys():
		var exp_arr: Array = eternal_expectations[et_id]
		var exp_name: String = exp_arr[0]
		var exp_gem: String = exp_arr[1]
		var exp_curse: String = exp_arr[2]
		var exp_ability: String = exp_arr[3]

		var data := TooltipData.build_eternal_tooltip_data(et_id)
		assert_not_null(data, "永恒者 %s 的 TooltipData 不应为 null" % et_id)
		assert_true(data.title.contains(et_id), "%s 标题必须包含代号" % et_id)
		assert_true(data.title.contains(exp_name), "%s 标题必须包含中文名 %s" % [et_id, exp_name])
		assert_true(data.icon_badge.contains(exp_gem), "%s 徽章必须包含供奉宝石需求 %s" % [et_id, exp_gem])
		assert_true(data.sections.size() >= 3, "%s 必须包含 3 个核心 Section" % et_id)

		# 验证 Section 0: 牌库分布
		var sec_deck: Dictionary = data.sections[0]
		assert_true(sec_deck["title"].contains("专属 8 张牌库分布"), "%s Section 0 必须为牌库分布" % et_id)
		assert_true(sec_deck["bbcode"].length() > 0, "%s 牌库分布描述不能为空" % et_id)

		# 验证 Section 1: 场地诅咒
		var sec_curse: Dictionary = data.sections[1]
		assert_true(sec_curse["title"].contains("场地诅咒"), "%s Section 1 必须为场地诅咒" % et_id)
		assert_true(sec_curse["bbcode"].contains(exp_curse), "%s 诅咒禁令必须包含符号 %s" % [et_id, exp_curse])

		# 验证 Section 2: 专属能力卡 / 专属特性
		var sec_ability: Dictionary = data.sections[2]
		assert_true(
			sec_ability["title"].contains("专属能力卡") or sec_ability["title"].contains("专属牌库特性"),
			"%s Section 2 必须为能力卡/特性" % et_id
		)
		var ability_matched: bool = (
			sec_ability["title"].contains(exp_ability) or
			sec_ability["bbcode"].contains(exp_ability)
		)
		assert_true(ability_matched, "%s 能力/特性必须包含名称 %s" % [et_id, exp_ability])

		# 验证 A 组献祭特性提示
		if et_id.begins_with("A-"):
			assert_true(sec_ability["bbcode"].contains("Stage A 远古共鸣星组件"), "%s 必须明确标注 Stage A 远古共鸣星组件" % et_id)
			assert_true(sec_ability["bbcode"].contains("第 3 张 A 组能力卡立即夺得 1 颗黄金星星"), "%s 必须说明打出第 3 张奖 1 星" % et_id)

	# 验证动态 GameState 关联追踪
	var engine := GameEngine.new()
	var state: GameState = engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 42)
	assert_not_null(state, "GameState 初始化成功")

	var data_with_state := TooltipData.build_eternal_tooltip_data("A-1", state)
	assert_true(data_with_state.sections[0]["bbcode"].contains("牌库剩余"), "传入 GameState 时牌库分布必须包含动态统计")

	# 模拟神殿复苏与供奉解咒
	var phoenix: EternalState = state.get_eternal(&"ET_PHOENIX")
	if phoenix:
		phoenix.revive_into_shrine(0)
		state.revival_shrine.append(&"ET_PHOENIX")
		var data_revived := TooltipData.build_eternal_tooltip_data("A-1", state)
		assert_true(data_revived.sections[1]["title"].contains("生效中"), "复苏后诅咒必须为生效中")

		phoenix.purify()
		var data_purified := TooltipData.build_eternal_tooltip_data("A-1", state)
		assert_true(data_purified.sections[1]["title"].contains("已供奉解咒"), "解咒后诅咒标题必须包含已供奉解咒")
		assert_true(data_purified.sections[1]["bbcode"].contains("彻底破除"), "解咒后正文必须说明彻底破除")

# ==============================================================================
# 2. 验证 TooltipData 工厂方法：全 10 大地形与所有对局资源
# ==============================================================================
func test_tooltip_data_terrains_and_resources_matrix() -> void:
	print("  >>> 子测试: TooltipData 全 10 大地形与所有资源数据工厂完整性")

	var terrain_specs: Dictionary = {
		"camp": ["营地", "✦", "✦ ≠ ✦", "相邻卡牌不得同颜色"],
		"grassland": ["草原", "✦✦", "1-4, 8-9", "严禁打出 5、6、7 号卡牌"],
		"mountain": ["山脉", "✦✦✦", "1 ↗ 9", "严格升序打出"],
		"riverside": ["河畔", "✦✦✦", "1, 3, 5, 7, 9", "仅限奇数"],
		"cave": ["洞穴", "✦✦✦", "9 ↘ 1", "严格降序打出"],
		"valley": ["山谷", "✦✦✦✦", "2, 4, 6, 8", "仅限偶数"],
		"forest": ["森林", "✦✦", "|A - B| ≥ 2", "禁止连续数字"],
		"desert": ["沙漠", "✦✦✦✦✦", "|A - B| = 1", "严格连续数字"],
		"lake": ["湖泊", "✦✦", "红➔蓝➔绿➔黄", "严格顺时针五色环"],
		"swamp": ["沼泽", "✦✦✦✦✦", "环 + (≤5)", "1、2、3、4、5 号小牌"],
	}

	for tid in terrain_specs.keys():
		var spec: Array = terrain_specs[tid]
		var exp_name: String = spec[0]
		var exp_stars: String = spec[1]
		var exp_symbol: String = spec[2]
		var exp_rule: String = spec[3]

		var data := TooltipData.build_terrain_tooltip_data(tid, 2, false)
		assert_true(data.title.contains(exp_name), "%s 标题必须包含 %s" % [tid, exp_name])
		assert_true(
			data.subtitle.contains(exp_stars) or data.tag_text.contains(exp_stars),
			"%s 必须标明星级 %s" % [tid, exp_stars]
		)
		assert_true(data.subtitle.contains(exp_symbol), "%s 副标题必须包含图腾 %s" % [tid, exp_symbol])
		assert_true(data.sections[0]["bbcode"].contains(exp_rule), "%s 规则必须包含 %s" % [tid, exp_rule])
		assert_true(data.sections[1]["title"].contains("正例"), "%s 必须包含正例说明" % tid)
		assert_true(data.sections[2]["bbcode"].contains("2 张"), "%s 动态卡组说明必须包含 2 张" % tid)

	# 验证 8 大配方生成与状态透视
	for r in range(1, 9):
		var r_data := TooltipData.build_recipe_tooltip_data(r, [], false)
		assert_true(r_data.title.contains("配方 %d" % r), "配方 %d 标题正确" % r)
		assert_equal(r_data.tag_text, "[素材不足]", "空手牌时必须为素材不足")

		var r_used := TooltipData.build_recipe_tooltip_data(r, [], true)
		assert_true(r_used.tag_text.contains("已使用"), "已使用配方必须标注已使用")

	# 配方 8 奖励星 4 检查
	var r8_data := TooltipData.build_recipe_tooltip_data(8)
	assert_true(r8_data.subtitle.contains("黄金星星") or r8_data.subtitle.contains("星 4"), "配方 8 必须显式展示黄金星 4 奖赏")

	# 生命之河数据测试
	var river_data := TooltipData.build_river_tooltip_data(4, 1)
	assert_true(river_data.title.contains("生命之河"), "生命之河标题正确")
	assert_true(river_data.tag_text.contains("4 / 5"), "波浪槽张数正确")
	assert_true(river_data.sections[1]["bbcode"].contains("1 / 3"), "神鹿牌剩余张数正确")
	assert_true(river_data.sections[2]["bbcode"].contains("游戏结束牌"), "游戏结束牌警示正确")

	# 公共心心与星星
	var heart_data := TooltipData.build_heart_tooltip_data(1, 3)
	assert_true(heart_data.tag_text.contains("1 / 3"), "心心数量正确")
	var star_data := TooltipData.build_star_tooltip_data(2, 4, [0, 2])
	assert_true(star_data.tag_text.contains("2 / 4"), "星星数量正确")

# ==============================================================================
# 3. 验证 UniversalHoverTooltip：屏幕边缘翻转防越界算法的数学边界
# ==============================================================================
func test_universal_hover_tooltip_edge_clamping_math() -> void:
	print("  >>> 子测试: UniversalHoverTooltip 屏幕边缘翻转防越界算法数学边界")

	var vp_standard := Vector2(1920, 1080)
	var tip_size := Vector2(400, 300)

	# 场景 1: 普通屏幕居中位置，无需翻转无需抬升
	var pos1 := UniversalHoverTooltip.calculate_clamped_position(Vector2(500, 400), tip_size, vp_standard)
	assert_equal(pos1.x, 500.0 + UniversalHoverTooltip.MOUSE_OFFSET_X, "居中时 X 轴应位于鼠标右侧偏移")
	assert_equal(pos1.y, 400.0 + UniversalHoverTooltip.MOUSE_OFFSET_Y, "居中时 Y 轴应位于鼠标下方偏移")

	# 场景 2: 右侧边缘翻转 (Edge Flip)
	# 鼠标在 (1700, 300)，1700 + 400 + 15 = 2115 > 1920，必须翻转至鼠标左侧
	var pos2 := UniversalHoverTooltip.calculate_clamped_position(Vector2(1700, 300), tip_size, vp_standard)
	var expected_x2: float = 1700.0 - 400.0 - UniversalHoverTooltip.MOUSE_OFFSET_X
	assert_equal(pos2.x, expected_x2, "右侧越界必须自动翻转至鼠标左侧 (值: %s)" % str(pos2.x))
	assert_true(pos2.x + tip_size.x <= vp_standard.x, "翻转后右边缘严禁超出 1920px")

	# 场景 3: 底部边缘抬升 (Bottom Elevation)
	# 鼠标在 (600, 950)，950 + 300 + 10 = 1260 > 1080，必须向上抬升
	var pos3 := UniversalHoverTooltip.calculate_clamped_position(Vector2(600, 950), tip_size, vp_standard)
	var expected_y3: float = 950.0 - 300.0 - UniversalHoverTooltip.MOUSE_OFFSET_Y
	assert_equal(pos3.y, expected_y3, "底部越界必须自动向上抬升 (值: %s)" % str(pos3.y))
	assert_true(pos3.y + tip_size.y <= vp_standard.y, "抬升后底边缘严禁超出 1080px")

	# 场景 4: 右下角双重翻转与抬升 (Corner Double Clamping)
	var pos4 := UniversalHoverTooltip.calculate_clamped_position(Vector2(1850, 1020), tip_size, vp_standard)
	assert_true(pos4.x < 1850.0, "右下角鼠标 X 轴必须翻至左侧")
	assert_true(pos4.y < 1020.0, "右下角鼠标 Y 轴必须向上抬升")
	assert_true(pos4.x + tip_size.x <= vp_standard.x, "右边缘不越界")
	assert_true(pos4.y + tip_size.y <= vp_standard.y, "底边缘不越界")

	# 场景 5: 顶部安全防溢出兜底
	var pos5 := UniversalHoverTooltip.calculate_clamped_position(Vector2(600, -50), tip_size, vp_standard)
	assert_true(pos5.y >= UniversalHoverTooltip.SCREEN_MARGIN, "顶部越界必须强制兜底 >= 10px (实际: %s)" % str(pos5.y))

	# 场景 6: 左侧安全防溢出兜底
	var pos6 := UniversalHoverTooltip.calculate_clamped_position(Vector2(-100, 400), tip_size, vp_standard)
	assert_true(pos6.x >= UniversalHoverTooltip.SCREEN_MARGIN, "左侧越界必须强制兜底 >= 10px (实际: %s)" % str(pos6.x))

	# 场景 7: 自定义非标视口 (例如 1280x720 视口)
	var vp_720p := Vector2(1280, 720)
	var pos7 := UniversalHoverTooltip.calculate_clamped_position(Vector2(1200, 650), tip_size, vp_720p)
	assert_true(pos7.x + tip_size.x <= 1280.0, "720p 视口右边缘不越界")
	assert_true(pos7.y + tip_size.y <= 720.0, "720p 视口底边缘不越界")

# ==============================================================================
# 4. 验证 UniversalHoverTooltip：生命周期与 mouse_filter 严格为 IGNORE
# ==============================================================================
func test_universal_hover_tooltip_lifecycle_and_mouse_filter() -> void:
	print("  >>> 子测试: UniversalHoverTooltip 节点生命周期与 mouse_filter IGNORE 绝对红线")

	var tooltip_scene = load("res://scenes/ui/UniversalHoverTooltip.tscn")
	assert_not_null(tooltip_scene, "UniversalHoverTooltip.tscn 必须成功加载")

	var tooltip = tooltip_scene.instantiate()
	assert_not_null(tooltip, "Tooltip 实例创建成功")

	# 触发完整 UI 构建
	var root := Control.new()
	root.add_child(tooltip)
	tooltip._ready()

	# 【绝对红线断言】：根节点及全子树控件 mouse_filter 必须为 MOUSE_FILTER_IGNORE (0)
	assert_equal(tooltip.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Tooltip 根节点 mouse_filter 必须为 IGNORE")

	var nodes_to_check: Array[Node] = [tooltip]
	var inspected_control_count: int = 0
	while not nodes_to_check.is_empty():
		var cur: Node = nodes_to_check.pop_back()
		if cur is Control:
			inspected_control_count += 1
			assert_equal(
				cur.mouse_filter,
				Control.MOUSE_FILTER_IGNORE,
				"Tooltip 子控件 [%s (%s)] mouse_filter 必须严格为 MOUSE_FILTER_IGNORE" % [cur.name, cur.get_class()]
			)
		for child in cur.get_children():
			nodes_to_check.append(child)

	assert_true(inspected_control_count >= 5, "必须递归检查了至少 5 个 UI 控件节点 (实际: %d)" % inspected_control_count)

	# 验证展示与填充逻辑
	var test_data := TooltipData.new()
	test_data.set_header("测试检视标题", "测试检视副标题")
	test_data.set_tag("测试品质标签", Color.YELLOW)
	test_data.add_section("核心区块", "[b]加粗测试说明[/b]")
	test_data.set_footer("底部斜体测试提示")

	tooltip.display(test_data, Vector2(200, 200))
	assert_true(tooltip.visible, "display 后 Tooltip 必须为可见态")
	assert_equal(tooltip.title_label.text, "测试检视标题", "标题文本填充正确")
	assert_equal(tooltip.subtitle_label.text, "测试检视副标题", "副标题文本填充正确")
	assert_equal(tooltip.tag_label.text, "测试品质标签", "标签文本填充正确")
	assert_equal(tooltip.footer_label.text, "底部斜体测试提示", "底部提示填充正确")

	# 验证防抖机制
	tooltip.cancel_tooltip()
	assert_false(tooltip.hover_timer.is_stopped() == false and tooltip.pending_data != null, "cancel_tooltip 必须清除待定数据")

	root.free()

# ==============================================================================
# 5. 验证 TerrainCardSlot：生命周期、动态卡堆与第 4 回封门样式
# ==============================================================================
func test_terrain_card_slot_lifecycle_and_deck_thickness() -> void:
	print("  >>> 子测试: TerrainCardSlot 实体插槽生命周期、卡堆厚度与第 4 回封门样式")

	var slot_scene = load("res://scenes/components/TerrainCardSlot.tscn")
	assert_not_null(slot_scene, "TerrainCardSlot.tscn 必须成功加载")

	var slot = slot_scene.instantiate()
	assert_not_null(slot, "TerrainCardSlot 实例创建成功")

	var root := Control.new()
	root.add_child(slot)
	slot._ready()

	# 1. 验证 Label 继承兼容性
	assert_true(slot is Label, "TerrainCardSlot 必须继承 Label 保持向下兼容")
	assert_true(slot is TerrainCardSlot, "必须是 TerrainCardSlot 实例")
	assert_equal(slot.custom_minimum_size, Vector2(100, 140), "尺寸规格必须为 100x140")

	# 2. 验证 10 种地貌配置初始化
	var test_terrains: Array[StringName] = [&"mountain", &"camp", &"swamp", &"desert", &"lake"]
	for tid in test_terrains:
		slot.setup(0, tid, 3, false, true)
		assert_equal(slot.terrain_id, tid, "地形 ID 设置正确: %s" % tid)
		assert_true(slot.terrain_title.text.length() > 0, "地形标题必须存在内容")
		assert_true(slot.difficulty_stars.text.length() > 0, "难度星级必须存在")
		assert_true(slot.rule_short_label.text.length() > 0, "规则速记必须存在")

	# 3. 验证卡堆厚度渲染逻辑 (3张 -> 2张 -> 1张 -> 0张)
	slot.set_deck_count(3)
	assert_equal(slot.remaining_deck_count, 3, "牌堆剩余应为 3")
	assert_true(slot.deck_badge.text.contains("3张"), "徽章应显示 3张 (实际: %s)" % slot.deck_badge.text)

	slot.set_deck_count(2)
	assert_equal(slot.remaining_deck_count, 2, "牌堆剩余应为 2")
	assert_true(slot.deck_badge.text.contains("2张"), "徽章应显示 2张")

	slot.set_deck_count(1)
	assert_equal(slot.remaining_deck_count, 1, "牌堆剩余应为 1")
	assert_true(slot.deck_badge.text.contains("1张"), "徽章应显示 1张")

	slot.set_deck_count(0)
	assert_equal(slot.remaining_deck_count, 0, "牌堆剩余应为 0")
	assert_true(
		slot.deck_badge.text.contains("最终回") or slot.deck_badge.text.contains("0张") or not slot.deck_badge.visible,
		"0 张时显示最终回或隐藏"
	)

	# 4. 验证第 4 回封门样式切换
	slot.set_sealed(true, false)
	assert_true(slot.is_sealed, "is_sealed 必须为 true")
	assert_true(slot.seal_overlay.visible, "seal_overlay 封印遮罩必须显示")
	assert_true(
		slot.seal_label.text.contains("玄武岩石门") and slot.seal_label.text.contains("已封死"),
		"封门文本必须包含玄武岩石门与已封死"
	)

	slot.set_sealed(false, false)
	assert_false(slot.is_sealed, "解除封印后 is_sealed 为 false")
	assert_false(slot.seal_overlay.visible, "解除封印后 seal_overlay 应隐藏")

	# 5. 验证悬停请求信号发射
	var signal_received: Array = []
	slot.inspect_requested.connect(func(d): signal_received.append(d))
	slot._on_mouse_entered()
	assert_equal(signal_received.size(), 1, "悬停移入必须发射 inspect_requested 信号")
	var emitted_data: TooltipData = signal_received[0]
	assert_not_null(emitted_data, "发射的 TooltipData 不得为 null")
	assert_true(emitted_data.title.length() > 0, "发射的数据必须有标题")

	root.free()

# ==============================================================================
# 6. 验证 BoardView 全景集成与鼠标穿透透明度
# ==============================================================================
func test_board_view_integration_and_mouse_transparency() -> void:
	print("  >>> 子测试: BoardView 全景挂载与实体场地卡集成断言")

	var board_scene = load("res://scenes/board/BoardView.tscn")
	assert_not_null(board_scene, "BoardView.tscn 必须成功加载")

	var board = board_scene.instantiate()
	assert_not_null(board, "BoardView 实例创建成功")

	var root := Control.new()
	root.add_child(board)

	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 42)
	board.setup(engine)

	# 验证 UniversalHoverTooltip 挂载在 BoardView
	var tooltip_instance = board.get_node_or_null("UniversalHoverTooltip")
	assert_not_null(tooltip_instance, "BoardView 内部必须挂载 UniversalHoverTooltip 实例")
	if tooltip_instance:
		assert_equal(tooltip_instance.mouse_filter, Control.MOUSE_FILTER_IGNORE, "挂载的 Tooltip mouse_filter 必须为 IGNORE")

	# 验证原有三行已被 TerrainCardSlot 实体替代
	var top_slot = board.get_row_terrain_card(0)
	assert_not_null(top_slot, "上层行场地插槽应存在")
	assert_true(top_slot is TerrainCardSlot, "上层行场地插槽必须是 TerrainCardSlot 实例")

	var mid_slot = board.get_row_terrain_card(1)
	assert_not_null(mid_slot, "中层行场地插槽应存在")
	assert_true(mid_slot is TerrainCardSlot, "中层行场地插槽必须是 TerrainCardSlot 实例")

	var bot_slot = board.get_row_terrain_card(2)
	assert_not_null(bot_slot, "下层行场地插槽应存在")
	assert_true(bot_slot is TerrainCardSlot, "下层行场地插槽必须是 TerrainCardSlot 实例")

	# 验证三行 slot 的 row_index 分别为 0, 1, 2
	assert_equal(top_slot.row_index, 0, "上层行 slot row_index 应为 0")
	assert_equal(mid_slot.row_index, 1, "中层行 slot row_index 应为 1")
	assert_equal(bot_slot.row_index, 2, "下层行 slot row_index 应为 2")

	root.free()
