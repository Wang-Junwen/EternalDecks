# tests/qa/test_qa_geometry_audit.gd
# QA 独立黑盒视觉几何与布局不变量全场景扫描套件
class_name TestQAGeometryAudit
extends TestCase

const UIGeometryAuditor = preload("res://tests/framework/ui_geometry_auditor.gd")

func _init() -> void:
	super._init("【QA 独立黑盒审计】全场景 UI 几何塌陷/重叠/越界自动化扫描")

func get_suite_name() -> String:
	return test_suite_name

func _mount_scene_1080p(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.content_scale_factor = 1.0
		tree.root.size = Vector2i(1920, 1080)
		tree.root.add_child(node)
		if node is Control:
			var ctrl := node as Control
			ctrl.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			ctrl.position = Vector2.ZERO
			ctrl.size = Vector2(1920, 1080)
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

func run_tests() -> void:
	print("  >>> [QA-GEO-01] 扫描 StageSelectScreen + StageBriefingDialog 实机几何不变量")
	var select_scene: PackedScene = load("res://scenes/stages/StageSelectScreen.tscn")
	var select_screen: Control = select_scene.instantiate()
	await _mount_scene_1080p(select_screen)
	
	var res_select := UIGeometryAuditor.audit_tree(select_screen, true)
	if not res_select.passed:
		for iss in res_select.issues:
			print("    ⚠️ 发现几何缺陷: ", iss)
	assert_true(res_select.passed, "StageSelectScreen 初始态不得存在任何几何塌陷/重叠/越界")

	# 模拟点击 Stage A 弹出战备指挥台
	select_screen._on_stage_card_clicked("STAGE_A")
	await select_screen.get_tree().process_frame
	await select_screen.get_tree().process_frame
	var res_dialog := UIGeometryAuditor.audit_tree(select_screen, true)
	if not res_dialog.passed:
		for iss in res_dialog.issues:
			print("    ⚠️ 发现弹窗几何缺陷: ", iss)
	assert_true(res_dialog.passed, "StageBriefingDialog 展开态不得存在任何几何塌陷/重叠/越界")
	await _unmount_and_free(select_screen)

	print("  >>> [QA-GEO-02] 扫描 BoardView 核心牌桌 1920x1080 实机几何不变量")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: Control = board_scene.instantiate()
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	await _mount_scene_1080p(board)
	board.setup(engine)
	await board.get_tree().process_frame
	await board.get_tree().process_frame

	var res_board := UIGeometryAuditor.audit_tree(board, true)
	if not res_board.passed:
		for iss in res_board.issues:
			print("    ⚠️ 发现牌桌几何缺陷: ", iss)
	assert_true(res_board.passed, "BoardView 牌桌不得存在任何几何塌陷/重叠/越界")
	await _unmount_and_free(board)
