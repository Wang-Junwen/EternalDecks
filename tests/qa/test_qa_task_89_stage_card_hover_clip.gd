# tests/qa/test_qa_task_89_stage_card_hover_clip.gd
# Task #89 独立 QA 黑盒验收：验证 StageCard Hover 放大与发光不被黑色边缘或兄弟节点截断
class_name TestQATask89StageCardHoverClip
extends TestCase

func get_suite_name() -> String:
	return "【QA 独立验收 #89】关卡卡片 Hover 发光与边框防截断黑盒测试"

func _mount_scene_1080p(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		if node is Control:
			(node as Control).size = Vector2(1920, 1080)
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

func run() -> void:
	print("  >>> [QA-89-01] 1920x1080 挂载 StageSelectScreen 并核查 STAGE_A 留白与抗裁切几何")
	var select_scene: PackedScene = load("res://scenes/stages/StageSelectScreen.tscn")
	var screen: Control = select_scene.instantiate()
	await _mount_scene_1080p(screen)

	var carousel: ScrollContainer = screen.stage_carousel
	var card_a: StageCard = screen.card_nodes["STAGE_A"]
	var card_b: StageCard = screen.card_nodes["STAGE_B"]
	assert_not_null(carousel, "StageCarousel 必须存在")
	assert_not_null(card_a, "STAGE_A 卡片必须存在")

	# 1. 验证卡片未被父容器强行拉满高度，保持垂直居中 360px
	assert_equal(card_a.size_flags_vertical, Control.SIZE_SHRINK_CENTER, "StageCard 必须垂直收缩居中，禁止拉满 ScrollContainer 高度导致上下边框被裁")
	assert_true(card_a.size.y <= 362.0, "StageCard 高度必须维持在 360px 附近，留出上下阴影安全区 (实际: %.1f)" % card_a.size.y)

	# 2. 验证 STAGE_A 距离 ScrollContainer 左边界和上下边界均有足够留白 (>= 20px)
	var c_rect := carousel.get_global_rect()
	var a_rect := card_a.get_global_rect()
	assert_true(a_rect.position.x - c_rect.position.x >= 20.0, "STAGE_A 左侧必须留有 >=20px 缓冲，防止金色光晕左边缘被裁 (实际差值: %.1f)" % (a_rect.position.x - c_rect.position.x))
	assert_true(a_rect.position.y - c_rect.position.y >= 20.0, "STAGE_A 顶部必须留有 >=20px 缓冲，防止上边框被裁 (实际差值: %.1f)" % (a_rect.position.y - c_rect.position.y))

	# 3. 模拟鼠标 Hover 进入 STAGE_A，验证 z_index 抬升至兄弟之上且卡片间距足以容纳光晕
	card_a._on_mouse_entered()
	await screen.get_tree().create_timer(0.22).timeout
	assert_true(card_a.z_index > card_b.z_index, "Hover 时 STAGE_A z_index (%d) 必须大于相邻兄弟 STAGE_B (%d)，防止右边框光晕被覆盖截断" % [card_a.z_index, card_b.z_index])
	assert_true(card_a.scale.x >= 1.029, "Hover 后应平滑放大至 1.03x")

	# 4. 鼠标移出后 z_index 与缩放恢复
	card_a._on_mouse_exited()
	await screen.get_tree().create_timer(0.22).timeout
	assert_equal(card_a.z_index, 0, "移出后 z_index 必须归零")
	assert_true(card_a.scale.x <= 1.001, "移出后缩放恢复 1.0x")

	await _unmount_and_free(screen)
