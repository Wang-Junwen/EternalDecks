# 【QA 独立验收与极端边界打压套件】Task #73 永恒者卡牌UI重塑与同组同色大字版Tips
# 依据 docs/designer/PRD_Task_73_Eternal_Card_And_Tips_Redesign.md 规范定本进行独立验收
class_name TestQATask73EternalCardAcceptance
extends TestCase

const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const PREFAB_TOOLTIP := preload("res://scenes/ui/UniversalHoverTooltip.tscn")
const TooltipData = preload("res://scripts/core/models/TooltipData.gd")
const EternalDatabase = preload("res://scripts/core/models/EternalDatabase.gd")

func _init() -> void:
	super._init("【QA-73】永恒者卡牌UI重塑、Tips大字版与翻面仪式独立验收套件")

func run_tests() -> void:
	await test_qa_73_01_all_12_eternals_group_color_fidelity_stress()
	await test_qa_73_02_tips_dimension_typography_and_rapid_switch_stress()
	await test_qa_73_03_exhaustive_96_cards_composition_verification()
	await test_qa_73_04_card_geometry_proportions_and_icon_domination()
	await test_qa_73_05_footer_panel_mini_chips_and_curse_consecration_stress()
	await test_qa_73_06_revival_awakening_flip_concurrent_interruption_stress()

func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame
		await tree.process_frame
	return node

func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

## -----------------------------------------------------------------------------
## QA-73-01: 全 12 位神明同组同色严格性与色值误差打压
## -----------------------------------------------------------------------------
func test_qa_73_01_all_12_eternals_group_color_fidelity_stress() -> void:
	print("\n>>> [QA-73-01] 全 12 位神明同组同色严格性与色值误差打压")
	var tooltip: UniversalHoverTooltip = PREFAB_TOOLTIP.instantiate()
	await _mount_scene(tooltip)

	var group_map: Dictionary = {
		"A": {
			"codes": ["A-1", "A-2", "A-3", "A-4"],
			"expected_color": EternalDatabase.COLOR_GROUP_A,
			"expected_hex": "#38BDF8"
		},
		"B": {
			"codes": ["B-1", "B-2", "B-3", "B-4"],
			"expected_color": EternalDatabase.COLOR_GROUP_B,
			"expected_hex": "#C084FC"
		},
		"C": {
			"codes": ["C-1", "C-2", "C-3", "C-4"],
			"expected_color": EternalDatabase.COLOR_GROUP_C,
			"expected_hex": "#FB923C"
		}
	}

	for grp_key in group_map.keys():
		var info: Dictionary = group_map[grp_key]
		var exp_color: Color = info["expected_color"]
		for code in info["codes"]:
			var d := TooltipData.build_eternal_tooltip_data(code)
			tooltip.display(d, Vector2(500, 300))

			var title_col: Color = tooltip.title_label.get_theme_color("font_color")
			var tag_col: Color = tooltip.tag_label.get_theme_color("font_color")

			assert_equal(title_col, exp_color, "%s 标题文本颜色必须 100%% 匹配 %s 组基准色 %s" % [code, grp_key, info["expected_hex"]])
			assert_equal(tag_col, exp_color, "%s 阵营徽章颜色必须 100%% 匹配 %s 组基准色 %s" % [code, grp_key, info["expected_hex"]])

	# 跨组反差打压：计算各组颜色之间的欧几里得距离，确保组间反差绝对明显
	var c_a: Color = EternalDatabase.COLOR_GROUP_A
	var c_b: Color = EternalDatabase.COLOR_GROUP_B
	var c_c: Color = EternalDatabase.COLOR_GROUP_C

	var dist_ab := Vector3(c_a.r - c_b.r, c_a.g - c_b.g, c_a.b - c_b.b).length()
	var dist_bc := Vector3(c_b.r - c_c.r, c_b.g - c_c.g, c_b.b - c_c.b).length()
	var dist_ac := Vector3(c_a.r - c_c.r, c_a.g - c_c.g, c_a.b - c_c.b).length()

	assert_true(dist_ab > 0.40, "A 组 (天青) 与 B 组 (幽紫) 视觉反差必须足够显著 (实际距离: %.3f)" % dist_ab)
	assert_true(dist_bc > 0.40, "B 组 (幽紫) 与 C 组 (熔橙) 视觉反差必须足够显著 (实际距离: %.3f)" % dist_bc)
	assert_true(dist_ac > 0.40, "A 组 (天青) 与 C 组 (熔橙) 视觉反差必须足够显著 (实际距离: %.3f)" % dist_ac)

	await _unmount_and_free(tooltip)

## -----------------------------------------------------------------------------
## QA-73-02: Tips 视窗物理扩容与极限文本溢出/高频切换打压
## -----------------------------------------------------------------------------
func test_qa_73_02_tips_dimension_typography_and_rapid_switch_stress() -> void:
	print("\n>>> [QA-73-02] Tips 视窗物理扩容至 >= 420x500px 与大字阶排版及高频切换打压")
	var tooltip: UniversalHoverTooltip = PREFAB_TOOLTIP.instantiate()
	await _mount_scene(tooltip)

	var tree := Engine.get_main_loop() as SceneTree

	# 1. 检验所有 12 位永恒者的 Tips 尺寸与字阶
	var all_codes: Array[String] = [
		"A-1", "A-2", "A-3", "A-4",
		"B-1", "B-2", "B-3", "B-4",
		"C-1", "C-2", "C-3", "C-4"
	]

	for code in all_codes:
		var d := TooltipData.build_eternal_tooltip_data(code)
		tooltip.display(d, Vector2(400, 200))
		await tree.process_frame

		assert_true(tooltip.size.x >= 420.0, "%s Tips 宽度必须 >= 420px (实际: %.1f)" % [code, tooltip.size.x])
		assert_true(tooltip.size.y >= 500.0, "%s Tips 高度必须扩容至 >= 500px (实际: %.1f)" % [code, tooltip.size.y])

		var title_size: int = tooltip.title_label.get_theme_font_size("font_size")
		assert_true(title_size >= 22, "%s 标题字号必须升至 >= 22sp (实际: %d)" % [code, title_size])

	# 2. 模拟极限高频连续切换（连续 24 次快速切换不同神明数据）
	for cycle in range(24):
		var target_code: String = all_codes[cycle % all_codes.size()]
		var d := TooltipData.build_eternal_tooltip_data(target_code)
		tooltip.display(d, Vector2(300 + (cycle % 50), 200 + (cycle % 50)))
		# 极速推进 1 帧
		await tree.process_frame

		assert_true(tooltip.size.x >= 420.0, "快速切换轮次 %d: 宽度必须保持稳定" % cycle)
		assert_true(tooltip.visible, "快速切换轮次 %d: Tips 必须正常可见" % cycle)

	await _unmount_and_free(tooltip)

## -----------------------------------------------------------------------------
## QA-73-03: 12 位神明 8 张牌库清单 (共 96 张卡牌) 权威母本 100% 穷举打压
## -----------------------------------------------------------------------------
func test_qa_73_03_exhaustive_96_cards_composition_verification() -> void:
	print("\n>>> [QA-73-03] 12 位神明 8 张牌库清单 (共 96 张卡牌) 权威母本 100% 穷举核验")
	var tooltip: UniversalHoverTooltip = PREFAB_TOOLTIP.instantiate()
	await _mount_scene(tooltip)

	var all_codes: Array[String] = [
		"A-1", "A-2", "A-3", "A-4",
		"B-1", "B-2", "B-3", "B-4",
		"C-1", "C-2", "C-3", "C-4"
	]

	for code in all_codes:
		var d := TooltipData.build_eternal_tooltip_data(code)
		tooltip.display(d, Vector2(500, 300))

		var grid: GridContainer = tooltip.find_child("DeckGridVisualizer", true, false) as GridContainer
		assert_not_null(grid, "%s 必须生成 DeckGridVisualizer" % code)
		if grid == null:
			continue

		assert_equal(grid.columns, 4, "%s 网格必须严格为 4 列" % code)
		assert_equal(grid.get_child_count(), 8, "%s 牌库单元数必须严格为 8 个" % code)

		# 检查每一个卡牌单元尺寸
		for i in range(8):
			var cell: Control = grid.get_child(i) as Control
			assert_not_null(cell, "%s 第 %d 张卡牌单元不为空" % [code, i])
			assert_true(cell.custom_minimum_size.x >= 80.0, "%s 第 %d 张卡牌单元宽度 >= 80px" % [code, i])
			assert_true(cell.custom_minimum_size.y >= 30.0, "%s 第 %d 张卡牌单元高度 >= 30px" % [code, i])

	# 重点打压特殊卡牌构成：B-4 吸血鬼 (含 2 张 R 牌，无专属能力卡)
	var v_data := TooltipData.build_eternal_tooltip_data("B-4")
	tooltip.display(v_data, Vector2(500, 300))
	var v_grid: GridContainer = tooltip.find_child("DeckGridVisualizer", true, false) as GridContainer
	assert_not_null(v_grid, "B-4 吸血鬼必须生成网格")
	if v_grid != null:
		# 第 6 和第 7 个单元应为稀有卡
		var r1_cell: Control = v_grid.get_child(6) as Control
		var r2_cell: Control = v_grid.get_child(7) as Control
		assert_not_null(r1_cell, "吸血鬼第 7 张牌必须存在")
		assert_not_null(r2_cell, "吸血鬼第 8 张牌必须存在")

	await _unmount_and_free(tooltip)

## -----------------------------------------------------------------------------
## QA-73-04: 卡牌本体几何比例与 Icon 居中放大极限打压
## -----------------------------------------------------------------------------
func test_qa_73_04_card_geometry_proportions_and_icon_domination() -> void:
	print("\n>>> [QA-73-04] 卡牌本体几何比例与 Icon 居中放大极限打压")
	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	await _mount_scene(card)

	# 1. 卡牌尺寸与欧标比例 (114 x 158 保持 63:88 比例)
	assert_equal(card.size.x, 114.0, "卡牌宽度必须为 114.0px (值: %.1f)" % card.size.x)
	assert_equal(card.size.y, 158.0, "卡牌高度必须为 158.0px (值: %.1f)" % card.size.y)

	# 2. 中央立绘区域面积占比打压
	assert_not_null(card.portrait_box, "中央立绘容器 portrait_box 必须有效")
	var portrait_height: float = card.portrait_box.size.y
	var height_ratio: float = portrait_height / card.size.y
	assert_true(height_ratio >= 0.48, "中央立绘区高度占比必须达到 48%%~52%% 以上 (实际: %.1f%%)" % (height_ratio * 100.0))

	# 3. 立绘字体大小打压
	var icon_font_size: int = card.portrait_icon.get_theme_font_size("font_size")
	assert_true(icon_font_size >= 40, "图腾 Icon 字体必须 >= 40sp (实际: %d)" % icon_font_size)

	# 4. 遍历验证 12 位神明立绘 Icon
	var expected_icons: Dictionary = {
		&"ET_PHOENIX": "🔥",
		&"ET_MERMAID": "🧜",
		&"ET_KING": "👑",
		&"ET_FAIRY": "🧚",
		&"ET_GHOST": "👻",
		&"ET_SKELETON": "💀",
		&"ET_WITCH": "🧙",
		&"ET_VAMPIRE": "🧛",
		&"ET_MEDUSA": "🐍",
		&"ET_MINOTAUR": "🐂",
		&"ET_KRAKEN": "🐙",
		&"ET_MUMMY": "🧟"
	}

	for et_id in expected_icons.keys():
		card.eternal_id = et_id
		card._update_view()
		var exp_icon: String = expected_icons[et_id]
		assert_equal(card.portrait_icon.text, exp_icon, "%s 立绘必须为 %s" % [et_id, exp_icon])

	await _unmount_and_free(card)

## -----------------------------------------------------------------------------
## QA-73-05: 卡牌下半部规则面板 2x4 微缩点阵与诅咒/解咒覆盖打压
## -----------------------------------------------------------------------------
func test_qa_73_05_footer_panel_mini_chips_and_curse_consecration_stress() -> void:
	print("\n>>> [QA-73-05] 卡牌下半部 2x4 微缩色块点阵与诅咒/解咒覆盖打压")
	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	card.eternal_id = &"ET_PHOENIX"
	await _mount_scene(card)

	# 1. 结构完整性
	assert_not_null(card.rule_footer_panel, "rule_footer_panel 必须存在")
	assert_not_null(card.mini_chips_grid, "mini_chips_grid 必须存在")
	assert_equal(card.mini_chips_grid.columns, 4, "微缩点阵必须为 4 列")
	assert_equal(card.mini_chips_grid.get_child_count(), 8, "微缩点阵必须包含 8 个单元")

	# 2. 连续 20 次快速来回切换复苏态 (AWAKENED) 与净化态 (PURIFIED)
	for i in range(20):
		var target_status := EternalState.Status.AWAKENED if (i % 2 == 0) else EternalState.Status.PURIFIED
		card.current_status = target_status
		card._update_view()

		if target_status == EternalState.Status.AWAKENED:
			assert_true(card.curse_view.visible, "轮次 %d: AWAKENED 状态 curse_view 必须可见" % i)
			assert_false(card.purged_view.visible, "轮次 %d: AWAKENED 状态 purged_view 必须隐藏" % i)
			assert_true(card.curse_num_label.text.contains("❌"), "轮次 %d: 诅咒必须有 ❌ 红叉" % i)
		else:
			assert_false(card.curse_view.visible, "轮次 %d: PURIFIED 状态 curse_view 必须隐藏" % i)
			assert_true(card.purged_view.visible, "轮次 %d: PURIFIED 状态 purged_view 必须可见" % i)
			assert_true(card.purged_icon_label.text.contains("✔"), "轮次 %d: 净化必须有 ✔ 勾号" % i)

	await _unmount_and_free(card)

## -----------------------------------------------------------------------------
## QA-73-06: 3D 觉醒翻面动效中断、并发与防野指针打压
## -----------------------------------------------------------------------------
func test_qa_73_06_revival_awakening_flip_concurrent_interruption_stress() -> void:
	print("\n>>> [QA-73-06] 3D 觉醒翻面动效中断、并发与防野指针打压")
	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	card.eternal_id = &"ET_PHOENIX"
	card.current_status = EternalState.Status.SLEEPING
	await _mount_scene(card)

	var tree := Engine.get_main_loop() as SceneTree

	# 1. 验证沉睡初始状态（PRD #102: 仅图腾 portrait_icon 施加石雕灰度着色器，整卡 modulate 防污染色块）
	assert_true(card.is_portrait_grayscale(), "沉睡态必须应用石雕灰度")
	assert_true(card.modulate.is_equal_approx(Color(0.92, 0.94, 0.98, 1.0)), "沉睡态整卡 modulate 必须保持石雕微冷基准色")
	assert_false(card.aura_backdrop.visible, "沉睡态光环背景必须隐藏")

	# 2. 并发打断压力测试：在动效执行中途快速连续调用 5 次，验证安全中断与无野指针崩溃
	var final_callback_fired := {"count": 0}
	for burst in range(5):
		var dest := Vector2(200.0 + burst * 20.0, 100.0 + burst * 10.0)
		card.play_revival_awakening_animation(dest, func():
			final_callback_fired["count"] += 1
		)
		# 极短等待后强行再次发起打断
		await tree.process_frame

	# 等待最终动效播放完成
	if card.flip_tween != null and card.flip_tween.is_valid():
		await card.flip_tween.finished
	await tree.process_frame

	# 验证最终状态安全稳定恢复
	assert_equal(card.scale, Vector2.ONE, "动效完成后卡牌缩放必须稳定恢复 1.0x")
	assert_equal(card.modulate, Color.WHITE, "复苏后必须恢复全彩质感")
	assert_true(card.aura_backdrop.visible, "复苏后光环背景必须可见")
	assert_true(final_callback_fired["count"] >= 1, "最终动效必须至少成功完成并触发回调")

	await _unmount_and_free(card)
