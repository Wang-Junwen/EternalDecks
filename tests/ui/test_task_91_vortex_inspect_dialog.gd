# tests/ui/test_task_91_vortex_inspect_dialog.gd
# Task #91 (战场弃牌区漩涡视窗与卡牌查看检索系统专项测试)
class_name TestTask91VortexInspectDialog
extends TestCase

const VortexInspectDialog = preload("res://scenes/ui/VortexInspectDialog.gd")

func get_suite_name() -> String:
	return "【任务 #91】战场弃牌区（漩涡）视窗与卡牌检索专项测试"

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
	print("  >>> 子测试 1: 验证 VortexInspectDialog 基础结构与空状态提示")
	var dialog := VortexInspectDialog.new()
	await _mount_scene(dialog)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var st: GameState = engine.get_state()
	st.vortex_cards.clear()
	
	dialog.open_dialog(engine, false, false)
	assert_true(dialog.visible, "打开后视窗必须可见")
	assert_not_null(dialog.title_label, "标题必须存在")
	assert_true(dialog.empty_hint_label.visible, "弃牌区为空时必须展示空状态提示")
	assert_equal(dialog.subtitle_label.text, "共 0 张弃牌 (其中稀有神鹿 R 牌: 0 张, 普通牌: 0 张)", "统计数据必须准确显示 0")

	print("  >>> 子测试 2: 填充弃牌区卡牌与卡牌网格展示 (包含 R 牌)")
	var normal_cid: int = -1
	var rare_cid: int = -1
	for cid in st.card_instances:
		var c: CardInstance = st.card_instances[cid]
		if c.is_rare_wild() and rare_cid < 0:
			rare_cid = cid
		elif not c.is_rare_wild() and normal_cid < 0:
			normal_cid = cid
		if normal_cid >= 0 and rare_cid >= 0:
			break
			
	assert_true(normal_cid >= 0, "必须找到普通卡牌")
	assert_true(rare_cid >= 0, "必须找到稀有 R 牌")
	
	st.vortex_cards.append(normal_cid)
	st.vortex_cards.append(rare_cid)
	
	dialog.open_dialog(engine, false, false)
	assert_false(dialog.empty_hint_label.visible, "弃牌区有牌时空状态提示必须隐藏")
	assert_true(dialog.subtitle_label.text.contains("共 2 张弃牌"), "必须正确统计共 2 张")
	assert_true(dialog.subtitle_label.text.contains("稀有神鹿 R 牌: 1 张"), "必须正确识别出 1 张稀有 R 牌")
	assert_equal(dialog.cards_grid.get_child_count(), 2, "卡牌网格必须展示 2 张卡牌控件")

	print("  >>> 子测试 3: 检索模式仅筛选稀有牌与选择交互")
	var selected_card := [-1]
	dialog.card_selected.connect(func(cid: int): selected_card[0] = cid)
	
	dialog.open_dialog(engine, true, true)
	assert_equal(dialog.cards_grid.get_child_count(), 1, "仅筛选稀有牌模式下必须只展示 1 张 R 牌")
	
	var r_btn: Button = dialog.cards_grid.get_child(0) as Button
	assert_not_null(r_btn, "R 牌按钮必须存在")
	r_btn.emit_signal("pressed")
	assert_equal(selected_card[0], rare_cid, "点击 R 牌必须发射 card_selected 信号并带出正确的卡牌 ID")

	print("  >>> 子测试 4: 验证从 BoardView 点击 VortexSlot 展开检视视窗")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: Node = board_scene.instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	assert_true(board.vortex_inspect_dialog == null, "初始状态下未点击时弹窗不初始化")
	board.vortex_slot.inspect_requested.emit()
	assert_not_null(board.vortex_inspect_dialog, "点击漩涡后必须动态创建视窗")
	assert_true(board.vortex_inspect_dialog.visible, "点击漩涡后视窗必须处于打开展示态")

	await _unmount_and_free(board)
	await _unmount_and_free(dialog)
