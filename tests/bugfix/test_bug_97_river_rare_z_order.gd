# 缺陷防回归测试：Task #97 【[bug]UI-切换玩家时R牌高亮】
# 验证河流 Slot 5 叠放的 R 牌不抬升 z_index（依赖子节点顺序渲染层叠），且 TurnHandoverOverlay 层级严格高于河流 R 牌
extends "res://tests/framework/test_case.gd"

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_HANDOVER_OVERLAY := preload("res://scenes/ui/TurnHandoverOverlay.tscn")

func _init() -> void:
	super("【BUG-97】河流 R 牌 z_index 层级与切人隐私遮罩防穿透回归测试")

func run_tests() -> void:
	await test_river_rare_cards_keep_zero_z_index_with_child_order()
	await test_turn_handover_overlay_z_index_above_river_rare_cards()

func _mount(node: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame

func _unmount(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func test_river_rare_cards_keep_zero_z_index_with_child_order() -> void:
	print("  >>> 子测试 1: 河流 Slot 5 叠放 3 张 R 牌时，全部 z_index == 0 且子节点顺序严格递增")
	var board = PREFAB_BOARD_VIEW.instantiate()
	await _mount(board)
	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 42)
	board.setup(engine)
	board.refresh_all()

	var rare_slot: CardSlot = board.river_slot_nodes[5]
	assert_equal(rare_slot.stacked_card_views.size(), 3, "Slot 5 初始必须叠放 3 张 R 牌")

	var card_0: Control = rare_slot.stacked_card_views[0]
	var card_1: Control = rare_slot.stacked_card_views[1]
	var card_2: Control = rare_slot.stacked_card_views[2]

	# 所有叠放 R 牌必须保持 z_index == 0，严禁抬升导致穿透全局暗色遮罩
	assert_equal(card_0.z_index, 0, "第 1 张 R 牌 z_index 必须为 0")
	assert_equal(card_1.z_index, 0, "第 2 张 R 牌 z_index 必须为 0")
	assert_equal(card_2.z_index, 0, "第 3 张 R 牌 z_index 必须为 0")

	# 依赖场景树子节点顺序实现由底到顶的自然渲染层叠
	assert_true(card_1.get_index() > card_0.get_index(), "第 2 张 R 牌子节点顺序应严格高于第 1 张")
	assert_true(card_2.get_index() > card_1.get_index(), "第 3 张 R 牌子节点顺序应严格高于第 2 张")

	await _unmount(board)

func test_turn_handover_overlay_z_index_above_river_rare_cards() -> void:
	print("  >>> 子测试 2: TurnHandoverOverlay 的 z_index >= 500 且严格高于河流 R 牌")
	var board = PREFAB_BOARD_VIEW.instantiate()
	var overlay = PREFAB_HANDOVER_OVERLAY.instantiate()
	await _mount(board)
	await _mount(overlay)

	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.PASS_AND_PLAY, 42)
	board.setup(engine)
	board.refresh_all()

	var rare_slot: CardSlot = board.river_slot_nodes[5]
	assert_equal(rare_slot.stacked_card_views.size(), 3, "多人模式下 Slot 5 必须叠放 3 张 R 牌")

	assert_true(overlay.z_index >= 500, "TurnHandoverOverlay 的 z_index 必须 >= 500 作为隐私遮罩双保险防御")
	for i in range(rare_slot.stacked_card_views.size()):
		var cv: Control = rare_slot.stacked_card_views[i]
		assert_true(overlay.z_index > cv.z_index, "TurnHandoverOverlay.z_index 必须严格高于第 %d 张 R 牌" % (i + 1))

	await _unmount(overlay)
	await _unmount(board)
