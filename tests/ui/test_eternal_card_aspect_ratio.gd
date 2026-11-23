# 永恒者卡牌物理尺寸与长宽比例守恒专项测试 (Task #69)
# 验证：未复苏与神殿永恒者卡牌物理比例与普通卡槽/手牌保持绝对一致 (114px × 158px，比例 1:1.386)
# 且在父级容器垂直拉伸展开时，自动保持优雅居中 (SIZE_SHRINK_CENTER)，绝不失真拉伸
class_name TestEternalCardAspectRatio
extends TestCase

const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super._init("【任务 #69】永恒者卡牌比例与居中守恒专项测试")

func run_tests() -> void:
	await test_eternal_card_base_dimensions()
	await test_eternal_card_in_expanded_container()
	await test_eternal_aspect_ratio_matches_cardslot()
	await test_board_view_eternal_alignment()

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

# 1. 验证永恒者卡牌基础尺寸、长宽比与垂直对齐标志
func test_eternal_card_base_dimensions() -> void:
	print("  >>> 子测试 1: 永恒者卡牌基础尺寸规范与长宽比 (114px × 158px, 1:1.386)")
	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	await _mount_scene(card)
	
	assert_equal(card.custom_minimum_size, ThemeStyles.CARD_SIZE_SLOT, "EternalCardView 最小尺寸必须等于 ThemeStyles.CARD_SIZE_SLOT (114x158)")
	assert_equal(card.size, ThemeStyles.CARD_SIZE_SLOT, "EternalCardView 尺寸必须严格为 (114, 158)")
	assert_equal(int(card.size_flags_vertical), int(Control.SIZE_SHRINK_CENTER), "EternalCardView 垂直标志必须为 SIZE_SHRINK_CENTER (4)")
	
	var expected_ratio: float = ThemeStyles.CARD_SIZE_SLOT.y / ThemeStyles.CARD_SIZE_SLOT.x
	var actual_ratio: float = card.size.y / card.size.x
	var ratio_diff: float = abs(actual_ratio - expected_ratio)
	assert_true(ratio_diff <= 0.001, "长宽比必须严格符合 158/114 (公差 <= 0.001, 实际: %.4f)" % actual_ratio)
	
	# 内部排版边界检查，确保不溢出 114 宽
	var content: VBoxContainer = card.get_node_or_null("Margin/Content") as VBoxContainer
	assert_true(content != null, "Margin/Content 容器必须存在")
	assert_true(card.size.x >= 114.0, "卡牌宽度必须达到标准 114px")
	assert_true(card.size.y >= 158.0, "卡牌高度必须达到标准 158px")
	
	await _unmount_and_free(card)

# 2. 验证在垂直拉伸展开的父级容器 (高 240px+) 中，永恒者卡牌拒绝被拉伸并保持垂直居中
func test_eternal_card_in_expanded_container() -> void:
	print("  >>> 子测试 2: 高度展开行容器 (240px) 下永恒者抗拉伸与垂直居中守恒")
	var parent_container := HBoxContainer.new()
	parent_container.custom_minimum_size = Vector2(800, 240)
	parent_container.size = Vector2(800, 240)
	
	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	parent_container.add_child(card)
	await _mount_scene(parent_container)
	
	# 刷新布局
	parent_container.queue_sort()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame
	
	assert_equal(card.size.y, 158.0, "在 240px 展开容器中，永恒者高度必须稳定锁定在 158.0px，严禁被拉伸")
	assert_equal(card.size.x, 114.0, "永恒者宽度必须保持 114.0px")
	
	var ratio: float = card.size.y / card.size.x
	var expected_ratio: float = 158.0 / 114.0
	assert_true(abs(ratio - expected_ratio) <= 0.001, "拉伸容器中长宽比公差必须 <= 0.001")
	
	# 验证垂直居中：position.y 应该在 (240 - 158) / 2 = 41px 附近
	var expected_top: float = (240.0 - 158.0) * 0.5
	var pos_y_diff: float = abs(card.position.y - expected_top)
	assert_true(pos_y_diff <= 1.0, "永恒者卡牌在父级容器中必须优雅垂直居中 (预期 y: %.1f, 实际 y: %.1f)" % [expected_top, card.position.y])
	
	await _unmount_and_free(parent_container)

# 3. 验证永恒者卡牌与普通卡槽 CardSlot 物理比例完全一致
func test_eternal_aspect_ratio_matches_cardslot() -> void:
	print("  >>> 子测试 3: 永恒者卡牌与普通卡槽 CardSlot 物理尺寸与长宽比一致性")
	var eternal_card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	var card_slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
	
	var host := HBoxContainer.new()
	host.add_child(eternal_card)
	host.add_child(card_slot)
	await _mount_scene(host)
	
	assert_equal(eternal_card.size, card_slot.size, "永恒者卡牌与普通卡槽尺寸必须完全一致 (114, 158)")
	assert_equal(eternal_card.custom_minimum_size, card_slot.custom_minimum_size, "永恒者与普通卡槽最小声明尺寸必须一致")
	
	var eternal_ratio: float = eternal_card.size.y / eternal_card.size.x
	var slot_ratio: float = card_slot.size.y / card_slot.size.x
	var diff: float = abs(eternal_ratio - slot_ratio)
	assert_true(diff <= 0.0001, "永恒者与普通卡槽长宽比必须完全一致 (差值: %.6f)" % diff)
	
	assert_equal(int(eternal_card.size_flags_vertical), int(card_slot.size_flags_vertical), "永恒者与普通卡槽的垂直对齐标志必须一致 (SIZE_SHRINK_CENTER)")
	
	await _unmount_and_free(host)

# 4. 验证在实机 BoardView 核心场域三排中，永恒者容器与卡牌对齐守恒
func test_board_view_eternal_alignment() -> void:
	print("  >>> 子测试 4: 实机 BoardView 场域三行永恒者容器垂直居中与比例验证")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame
	
	# 检查三行永恒者容器的 size_flags_vertical
	var row_boxes := [board.row_mountain_eternals, board.row_cave_eternals, board.row_camp_eternals]
	for r in range(row_boxes.size()):
		var box: HBoxContainer = row_boxes[r]
		assert_true(box != null, "Row %d 永恒者容器必须存在" % r)
		assert_equal(int(box.size_flags_vertical), int(Control.SIZE_SHRINK_CENTER), "Row %d 永恒者容器必须为 SIZE_SHRINK_CENTER (4)" % r)
		
		# 验证行内生成的永恒者卡牌尺寸
		for child in box.get_children():
			if child is EternalCardView:
				assert_equal(child.size, ThemeStyles.CARD_SIZE_SLOT, "Row %d 场域永恒者必须锁定在标准尺寸 (114, 158)" % r)
				var ratio: float = child.size.y / child.size.x
				assert_true(abs(ratio - (158.0 / 114.0)) <= 0.001, "Row %d 场域永恒者长宽比必须守恒" % r)
	
	await _unmount_and_free(board)
