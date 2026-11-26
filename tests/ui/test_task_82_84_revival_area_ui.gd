# tests/ui/test_task_82_84_revival_area_ui.gd
# Task #82 (复苏区UI重构·永恒者卡牌化与沉睡/复苏/净化状态区分)
# Task #84 (复苏区物理星星指示器展示优化)
class_name TestTask8284RevivalAreaUI
extends TestCase

func get_suite_name() -> String:
	return "【任务 #82 & #84】复苏神殿UI重构卡牌化与物理星星指示器专项测试"

func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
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

func run() -> void:
	print("  >>> 子测试 1: 验证 RevivalAreaView 槽位卡牌化比例与 9 个槽位完整性")
	var revival_scene: PackedScene = load("res://scenes/board/RevivalAreaView.tscn")
	assert_not_null(revival_scene, "RevivalAreaView.tscn 必须能够成功加载")
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var st: GameState = engine.get_state()
	
	var view: RevivalAreaView = revival_scene.instantiate()
	await _mount_scene(view)
	view.setup(engine)
	
	assert_equal(view.slot_panels.size(), 9, "必须严格包含 9 个神座槽位")
	for i in range(9):
		var p: PanelContainer = view.slot_panels[i]
		assert_true(p.custom_minimum_size.x >= 105.0, "槽位宽度必须达到竖向卡牌标准 (>=105px)")
		assert_true(p.custom_minimum_size.y >= 140.0, "槽位高度必须达到竖向卡牌标准 (>=140px)")
		assert_true(p.custom_minimum_size.y > p.custom_minimum_size.x, "槽位必须呈现竖向卡牌比例")
		var totem_lbl: Label = p.find_child("TotemIcon", true, false) as Label
		assert_not_null(totem_lbl, "槽位必须包含图腾符号节点 TotemIcon")
		var title_lbl: Label = p.find_child("SlotTitle", true, false) as Label
		assert_not_null(title_lbl, "槽位必须包含神座标题 SlotTitle")

	print("  >>> 子测试 2: 验证物理星星指示器节点排布 (Task #84)")
	assert_equal(view.physical_star_nodes.size(), 3, "必须严格具备 3 个物理星星节点")
	
	var s1: Control = view.physical_star_nodes[0]
	var s2: Control = view.physical_star_nodes[1]
	var s3: Control = view.physical_star_nodes[2]
	assert_not_null(s1, "星1 节点必须存在")
	assert_not_null(s2, "星2 节点必须存在")
	assert_not_null(s3, "星3 节点必须存在")

	assert_equal(s1.name, "PhysicalStar_1", "星1 节点名称符合规范")
	assert_equal(s2.name, "PhysicalStar_2", "星2 节点名称符合规范")
	assert_equal(s3.name, "PhysicalStar_3", "星3 节点名称符合规范")

	print("  >>> 子测试 3: 验证永恒者入驻与供奉净化状态下的视觉与图腾渲染 (Task #82)")
	# 入驻米诺陶 (C-2)
	st.revival_shrine.append(&"ET_MINOTAUR")
	var et_m := EternalState.new()
	et_m.eternal_id = &"ET_MINOTAUR"
	et_m.eternal_name = "米诺陶"
	et_m.curse_name = "迷宫禁令"
	et_m.curse_description = "禁止打出蓝色卡牌"
	et_m.status = EternalState.Status.AWAKENED
	st.eternals[&"ET_MINOTAUR"] = et_m
	
	view.refresh_view()
	
	var slot0: PanelContainer = view.slot_panels[0]
	var totem0: Label = slot0.find_child("TotemIcon", true, false) as Label
	assert_equal(totem0.text, "🐂", "米诺陶入驻后图腾必须呈现牛角 🐂")
	var embedded0: EternalCardView = view.get_shrine_eternal_card(0)
	assert_not_null(embedded0, "米诺陶入驻后神座必须内嵌 EternalCardView")
	assert_equal(embedded0.mini_chips_grid.get_child_count(), 8, "复苏区神座必须展示 8 枚专属牌库微缩点阵")
	assert_equal(embedded0.get_curse_target_text(), "蓝", "米诺陶诅咒徽章目标必须为 '蓝'")
	assert_equal(embedded0.get_curse_target_color(), Color("#38BDF8"), "米诺陶禁蓝文字颜色必须为天蔚亮蓝 #38BDF8")
	assert_equal(embedded0.curse_ban_label.text, "✖", "诅咒徽章必须包含禁制符号 ✖")
	assert_true(embedded0.is_curse_glow_active(), "觉醒态诅咒徽章必须处于生效发光脉动状态")
	assert_false(embedded0.is_portrait_grayscale(), "复苏区已入驻图腾必须恢复全彩渲染")

	# 净化米诺陶
	et_m.status = EternalState.Status.PURIFIED
	view.refresh_view()
	assert_false(embedded0.is_curse_glow_active(), "净化态必须停止诅咒生效发光脉动")
	assert_true(embedded0.purged_view.visible, "净化态必须显示柔和已破除标记")
	assert_true(embedded0.curse_badge_panel.modulate.a < 0.6, "净化态诅咒徽章必须置灰退隐")

	print("  >>> 子测试 4: 验证夺星达成时物理星星高光点亮 (Task #84)")
	st.resources.stars_achieved[ObjectiveTracker.STAR_INDEX_1] = true
	view.refresh_view()
	
	var s1_stat: Label = s1.get_node_or_null("StarStatus") as Label
	assert_equal(s1_stat.text, "已达成", "星1达成后物理星星状态必须显示为'已达成'")
	var s1_icon: Label = s1.get_node_or_null("StarIcon") as Label
	var s1_color: Color = s1_icon.get_theme_color("font_color")
	assert_equal(s1_color, ThemeStyles.COLOR_GOLD_ACCENT, "达成后星1图标颜色必须为金色")

	await _unmount_and_free(view)
