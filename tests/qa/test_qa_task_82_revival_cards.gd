# tests/qa/test_qa_task_82_revival_cards.gd
# Task #82 独立 QA 黑盒与几何审计验收：复苏区 9 卡槽竖向卡牌、灰背翻彩面立绘与几何不变量
class_name TestQATask82RevivalCards
extends TestCase

const UIGeometryAuditor = preload("res://tests/framework/ui_geometry_auditor.gd")

func get_suite_name() -> String:
	return "【QA 独立验收 #82】复苏区 9 卡槽竖向卡牌立绘与翻面状态黑盒审计"

func _mount_scene_1080p(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var stage := Control.new()
		stage.custom_minimum_size = Vector2(1920, 1080)
		stage.size = Vector2(1920, 1080)
		tree.root.add_child(stage)
		stage.add_child(node)
		await tree.process_frame
		await tree.process_frame
	return node

func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	var stage := node.get_parent()
	var tree := Engine.get_main_loop() as SceneTree
	if stage != null and tree != null and stage.get_parent() == tree.root:
		tree.root.remove_child(stage)
		stage.free()
	else:
		node.free()
	if tree != null:
		await tree.process_frame

func run() -> void:
	print("  >>> [QA-82-01] 挂载 RevivalAreaView 并验证 9 个竖向卡牌槽位与灰色卡背")
	var revival_scene: PackedScene = load("res://scenes/board/RevivalAreaView.tscn")
	var view: RevivalAreaView = revival_scene.instantiate()
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var st := engine.get_state()

	await _mount_scene_1080p(view)
	view.setup(engine)
	await view.get_tree().process_frame

	assert_equal(view.slot_panels.size(), 9, "必须具备 9 个神座卡槽")
	for i in range(9):
		var card := view.slot_panels[i]
		assert_true(card.size.y > card.size.x, "卡槽 %d 必须呈竖向卡牌比例 (实际 %s)" % [i + 1, str(card.size)])
		var aura := card.find_child("AuraBackdrop", true, false) as Panel
		var totem := card.find_child("TotemIcon", true, false) as Label
		var jewel := card.find_child("JewelBadge", true, false) as Label
		assert_not_null(aura, "卡槽 %d 必须具备立绘光环容器 AuraBackdrop" % (i + 1))
		assert_not_null(totem, "卡槽 %d 必须具备立绘图标 TotemIcon" % (i + 1))
		assert_not_null(jewel, "卡槽 %d 必须具备净化宝石印记 JewelBadge" % (i + 1))
		assert_false(jewel.visible, "沉睡卡背不可显示净化宝石")
		assert_equal(totem.text, "🗿", "沉睡态必须呈现灰色石雕卡背立绘")

	print("  >>> [QA-82-02] 触发复苏入驻与供奉净化，验证彩面立绘与宝石覆盖")
	st.revival_shrine.append(&"ET_PHOENIX")
	st.eternals[&"ET_PHOENIX"].status = EternalState.Status.AWAKENED
	st.revival_shrine.append(&"ET_MINOTAUR")
	st.eternals[&"ET_MINOTAUR"].status = EternalState.Status.PURIFIED
	view.refresh_view()
	await view.get_tree().create_timer(0.35).timeout

	var c0 := view.slot_panels[0]
	var c1 := view.slot_panels[1]
	assert_equal((c0.find_child("TotemIcon", true, false) as Label).text, "🔥", "凤凰觉醒后必须翻转亮出火焰图腾立绘")
	assert_false((c0.find_child("JewelBadge", true, false) as Label).visible, "未净化凤凰不可显示宝石")
	assert_equal((c1.find_child("TotemIcon", true, false) as Label).text, "🐂", "米诺陶必须显示牛角图腾立绘")
	assert_false((c1.find_child("JewelBadge", true, false) as Label).visible, "PRD #98: 已净化米诺陶不可残留宝石覆盖印记")

	print("  >>> [QA-82-03] 调用 UIGeometryAuditor 验证 RevivalAreaView 1920px 视口无越界/挤压/重叠")
	var geo := UIGeometryAuditor.audit_tree(view, true)
	if not geo.passed:
		for iss in geo.issues:
			print("    ⚠️ 几何缺陷: ", iss)
	assert_true(geo.passed, "RevivalAreaView 必须 100% 通过 UIGeometryAuditor 几何审计")

	await _unmount_and_free(view)
