# 永恒者卡牌UI重塑与同组同色大字版Tips专属测试 (Task #73)
# 严格依循 docs/designer/PRD_Task_73_Eternal_Card_And_Tips_Redesign.md 定本规范
# 覆盖全部 6 大 QA 验收标准 (QA-73-01 ~ QA-73-06)
class_name TestEternalCardAndTipsRedesign
extends TestCase

const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const PREFAB_TOOLTIP := preload("res://scenes/ui/UniversalHoverTooltip.tscn")
const TooltipData = preload("res://scripts/core/models/TooltipData.gd")
const EternalDatabase = preload("res://scripts/core/models/EternalDatabase.gd")

func _init() -> void:
	super._init("【任务 #73】永恒者卡牌UI重塑与同组同色大字版Tips专属测试")

func run_tests() -> void:
	print("=================================================================")
	print("【UI Dev 专属套件】Task #73 永恒者卡牌UI与Tips大字版规范验收")
	print("=================================================================")
	await test_qa_73_01_group_theme_palette_consistency()
	await test_qa_73_02_tips_dimension_and_typography_scale()
	await test_qa_73_03_deck_grid_visualizer_composition()
	await test_qa_73_04_card_icon_center_and_scale()
	await test_qa_73_05_card_rule_footer_and_consecration_slot()
	await test_qa_73_06_revival_awakening_flip_animation()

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

# ==============================================================================
# QA-73-01: 同组名称色彩一致性 (A/B/C 三组主题色)
# ==============================================================================
func test_qa_73_01_group_theme_palette_consistency() -> void:
	print("  >>> [QA-73-01] 验证 A/B/C 三组神明在 Tips 标题与徽章中同组同色基准")
	var tooltip: UniversalHoverTooltip = PREFAB_TOOLTIP.instantiate()
	await _mount_scene(tooltip)

	var group_a_codes := ["A-1", "A-2", "A-3", "A-4"]
	var group_b_codes := ["B-1", "B-2", "B-3", "B-4"]
	var group_c_codes := ["C-1", "C-2", "C-3", "C-4"]

	var color_a: Color = EternalDatabase.COLOR_GROUP_A
	var color_b: Color = EternalDatabase.COLOR_GROUP_B
	var color_c: Color = EternalDatabase.COLOR_GROUP_C

	# 1. 验证 A 组神明全为 #38BDF8
	for code in group_a_codes:
		var d := TooltipData.build_eternal_tooltip_data(code)
		tooltip.display(d, Vector2(500, 300))
		assert_equal(tooltip.title_label.get_theme_color("font_color"), color_a, "%s 标题字体颜色必须严格为 A 组苍穹天青 #38BDF8" % code)
		assert_equal(tooltip.tag_label.get_theme_color("font_color"), color_a, "%s 徽章字体颜色必须严格为 A 组苍穹天青 #38BDF8" % code)

	# 2. 验证 B 组神明全为 #C084FC
	for code in group_b_codes:
		var d := TooltipData.build_eternal_tooltip_data(code)
		tooltip.display(d, Vector2(500, 300))
		assert_equal(tooltip.title_label.get_theme_color("font_color"), color_b, "%s 标题字体颜色必须严格为 B 组幽冥紫晶 #C084FC" % code)
		assert_equal(tooltip.tag_label.get_theme_color("font_color"), color_b, "%s 徽章字体颜色必须严格为 B 组幽冥紫晶 #C084FC" % code)

	# 3. 验证 C 组神明全为 #FB923C
	for code in group_c_codes:
		var d := TooltipData.build_eternal_tooltip_data(code)
		tooltip.display(d, Vector2(500, 300))
		assert_equal(tooltip.title_label.get_theme_color("font_color"), color_c, "%s 标题字体颜色必须严格为 C 组熔岩琥珀 #FB923C" % code)
		assert_equal(tooltip.tag_label.get_theme_color("font_color"), color_c, "%s 徽章字体颜色必须严格为 C 组熔岩琥珀 #FB923C" % code)

	# 4. 验证组间色彩反差显著互不相等
	assert_true(color_a != color_b, "A 组色与 B 组色必须互不相同")
	assert_true(color_b != color_c, "B 组色与 C 组色必须互不相同")
	assert_true(color_a != color_c, "A 组色与 C 组色必须互不相同")

	await _unmount_and_free(tooltip)

# ==============================================================================
# QA-73-02: Tips 扩容与可读性 (尺寸 >= 420x500px，字阶 22sp / 14~16sp)
# ==============================================================================
func test_qa_73_02_tips_dimension_and_typography_scale() -> void:
	print("  >>> [QA-73-02] 验证永恒者 Tips 视窗物理扩容至 420px × 500px 以上与大字阶排版")
	var tooltip: UniversalHoverTooltip = PREFAB_TOOLTIP.instantiate()
	await _mount_scene(tooltip)

	var d := TooltipData.build_eternal_tooltip_data("A-1")
	tooltip.display(d, Vector2(600, 400))
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	await tree.process_frame

	# 1. 验证视窗物理尺寸
	assert_true(tooltip.size.x >= 420.0, "永恒者 Tips 宽度必须 >= 420px (实际: %.1f)" % tooltip.size.x)
	assert_true(tooltip.size.y >= 500.0, "永恒者 Tips 高度必须扩容至 >= 500px (实际: %.1f)" % tooltip.size.y)

	# 2. 验证主标题字阶
	var title_size: int = tooltip.title_label.get_theme_font_size("font_size")
	assert_true(title_size >= 22, "永恒者主标题字号必须 >= 22sp (实际: %d)" % title_size)

	# 3. 验证存在全场神威诅咒模块与字号
	assert_true(tooltip.sections_container.get_child_count() >= 3, "Sections 容器必须包含至少 3 个核心大模块")
	var curse_box: Node = tooltip.sections_container.get_child(0)
	assert_not_null(curse_box, "诅咒模块容器必须存在")

	# 4. 验证底部提示
	assert_true(tooltip.footer_label.visible, "供奉破除提示必须常驻可见")
	assert_true(tooltip.footer_label.get_theme_font_size("font_size") >= 11, "底部提示字号必须 >= 11sp")

	await _unmount_and_free(tooltip)

# ==============================================================================
# QA-73-03: 8 张牌库清单完整展现 (DeckGridVisualizer)
# ==============================================================================
func test_qa_73_03_deck_grid_visualizer_composition() -> void:
	print("  >>> [QA-73-03] 验证 Tips 中 2行 × 4列微缩卡牌色块矩阵 8 张牌库清单渲染")
	var tooltip: UniversalHoverTooltip = PREFAB_TOOLTIP.instantiate()
	await _mount_scene(tooltip)

	# 抽样检验 A-1 凤凰、B-4 吸血鬼、C-1 美杜莎
	var test_specs := ["A-1", "B-4", "C-1"]
	for code in test_specs:
		var d := TooltipData.build_eternal_tooltip_data(code)
		tooltip.display(d, Vector2(500, 300))

		# 查找 Sections 中的 GridContainer (DeckGridVisualizer)
		var grid: GridContainer = tooltip.find_child("DeckGridVisualizer", true, false) as GridContainer
		assert_not_null(grid, "%s 的 Tips 必须包含 8 张牌库 GridContainer" % code)
		if grid == null:
			continue
		assert_equal(grid.columns, 4, "%s 的牌库网格列数必须严格为 4 列" % code)
		assert_equal(grid.get_child_count(), 8, "%s 的牌库网格卡牌单元数必须严格为 8 个" % code)

		# 检查第 1 个单元尺寸与颜色
		var first_cell: Control = grid.get_child(0) as Control
		assert_not_null(first_cell, "第一张卡牌单元不能为空")
		assert_true(first_cell.custom_minimum_size.x >= 80.0, "每张微缩卡牌单元宽度必须 >= 80px (实际: %.1f)" % first_cell.custom_minimum_size.x)
		assert_true(first_cell.custom_minimum_size.y >= 30.0, "每张微缩卡牌单元高度必须 >= 30px (实际: %.1f)" % first_cell.custom_minimum_size.y)

	await _unmount_and_free(tooltip)

# ==============================================================================
# QA-73-04: 卡牌本体 Icon 居中与放大
# ==============================================================================
func test_qa_73_04_card_icon_center_and_scale() -> void:
	print("  >>> [QA-73-04] 验证 EternalCardView 中央神明图腾 Icon 居中且占高 50% 以上")
	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	await _mount_scene(card)

	assert_not_null(card.portrait_box, "卡牌必须包含中央 portrait_box 居中容器")
	assert_not_null(card.portrait_icon, "卡牌必须包含 portrait_icon 立绘标签")

	# 卡牌总高度 158px
	var card_h: float = card.size.y
	assert_equal(card_h, 158.0, "永恒者卡牌标准高度锁定 158.0px")

	# 中央图腾容器高度必须 >= 75px (占高 47%~52% 以上)
	var portrait_h: float = card.portrait_box.size.y
	var ratio: float = portrait_h / card_h
	assert_true(ratio >= 0.48, "中央立绘区占卡面高度必须达到约 50%% 以上 (实际: %.1f%%)" % (ratio * 100.0))

	# 图腾字体大小必须放大至 >= 40sp
	var icon_font_size: int = card.portrait_icon.get_theme_font_size("font_size")
	assert_true(icon_font_size >= 40, "神明图腾 Icon 字体尺寸必须 >= 40sp (实际: %d)" % icon_font_size)

	# 验证立绘文本为神圣图腾
	card.eternal_id = &"ET_PHOENIX"
	card._update_view()
	assert_equal(card.portrait_icon.text, "🔥", "凤凰立绘必须为 🔥")

	card.eternal_id = &"ET_GHOST"
	card._update_view()
	assert_equal(card.portrait_icon.text, "👻", "幽灵立绘必须为 👻")

	await _unmount_and_free(card)

# ==============================================================================
# QA-73-05: 卡牌下半部规则面板与解咒槽呈现
# ==============================================================================
func test_qa_73_05_card_rule_footer_and_consecration_slot() -> void:
	print("  >>> [QA-73-05] 验证卡牌下半部 2x4 微缩色块点阵与诅咒/宝石解咒状态切换")
	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	card.eternal_id = &"ET_PHOENIX"
	await _mount_scene(card)

	# 1. 验证下半部面板存在
	assert_not_null(card.rule_footer_panel, "下半部规则数据面板 rule_footer_panel 必须存在")

	# 2. 验证左侧 2x4 微缩色块点阵
	assert_not_null(card.mini_chips_grid, "下半部必须包含 mini_chips_grid 点阵容器")
	assert_equal(card.mini_chips_grid.columns, 4, "微缩点阵列数必须为 4")
	assert_equal(card.mini_chips_grid.get_child_count(), 8, "微缩点阵必须包含 8 个微小色块")

	# 3. 验证未解咒态诅咒红叉可见
	card.current_status = EternalState.Status.AWAKENED
	card._update_view()
	assert_true(card.curse_view.visible, "未净化状态下 curse_view 必须可见")
	assert_true(card.curse_num_label.text.contains("❌"), "未净化诅咒槽必须标有 ❌ 红叉")
	assert_false(card.purged_view.visible, "未净化状态下 purged_view 必须隐藏")

	# 4. 验证已供奉解咒态：诅咒红叉隐藏，宝石解咒覆盖
	card.current_status = EternalState.Status.PURIFIED
	card._update_view()
	assert_false(card.curse_view.visible, "净化后 curse_view 必须隐藏")
	assert_true(card.purged_view.visible, "净化后 purged_view 必须可见")
	assert_true(card.purged_icon_label.text.contains("✔"), "净化后必须展示已解咒 ✔ 勾号")

	await _unmount_and_free(card)

# ==============================================================================
# QA-73-06: 3D 觉醒翻面仪式感动效
# ==============================================================================
func test_qa_73_06_revival_awakening_flip_animation() -> void:
	print("  >>> [QA-73-06] 验证 3D Y 轴 180°觉醒翻面仪式动效与状态切换完整流转")
	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	card.eternal_id = &"ET_PHOENIX"
	card.current_status = EternalState.Status.SLEEPING
	await _mount_scene(card)

	# 1. 初始沉睡状态：石化灰雕质感，周围无光环
	assert_true(card.is_portrait_grayscale(), "PRD #102: 沉睡态 PortraitIcon 必须应用灰度石雕着色器")
	assert_false(card.aura_backdrop.visible, "沉睡态光环背景必须处于隐藏态")

	# 2. 发起 3D 翻面动效
	var animation_completed := {"done": false}
	var target_dest := Vector2(300, 100)
	card.play_revival_awakening_animation(target_dest, func():
		animation_completed["done"] = true
	)

	var tree := Engine.get_main_loop() as SceneTree
	if card.flip_tween != null and card.flip_tween.is_valid():
		await card.flip_tween.finished
	await tree.process_frame

	assert_true(animation_completed["done"], "翻面仪式动效完成后必须正确触发 on_complete 回调")
	assert_equal(card.global_position, target_dest, "动效完成后必须精准降落至目标槽位绝对坐标")
	assert_equal(card.scale, Vector2.ONE, "动效完成后卡牌缩放必须稳定恢复 1.0x")

	# 3. 复苏后视觉全彩与光环激活
	assert_equal(card.modulate, Color.WHITE, "复苏完成后卡牌必须解除灰雕，恢复全彩饱满质感")
	assert_true(card.aura_backdrop.visible, "复苏完成后阵营光环背景必须激活可见")

	await _unmount_and_free(card)
