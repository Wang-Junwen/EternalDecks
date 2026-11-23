# 质量验收与极端打压套件：Task #69 永恒者卡牌物理比例与共轴对齐独立验收 (QA Independent Acceptance & Stress Suite)
# 针对永恒者卡牌长宽比严格锁定 (114x158, 1:1.386)、与普通卡槽/手牌垂直共轴对齐、极端容器高度弹性打压、超长文本撑破防御及高频状态流转形变打压进行客观极限验收
class_name TestQAEternalCardScale
extends TestCase

const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")
const PREFAB_NUMBER_CARD := preload("res://scenes/cards/NumberCardView.tscn")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super._init("QA-验收打压套件: Task #69 永恒者卡牌比例守恒与垂直共轴对齐")

func run_tests() -> void:
	print("=================================================================")
	print("【QA 独立验收套件】Task #69 永恒者卡牌比例与共轴对齐极限边界打压")
	print("=================================================================")
	await test_qa_69_dynamic_container_height_stress()
	await test_qa_69_coaxial_alignment_with_slots_and_cards()
	await test_qa_69_extreme_text_overflow_and_containment()
	await test_qa_69_lifecycle_status_rapid_toggle_stress()
	await test_qa_69_in_game_board_view_full_row_alignment()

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
# 场景 1: 【QA-69-1】极端父级动态拉伸与压缩打压 (158px ~ 500px 弹性父容器抗形变)
# ==============================================================================
func test_qa_69_dynamic_container_height_stress() -> void:
	print("  >>> [QA-69-1] 极端弹性父容器高度打压 (158px ~ 500px) 下永恒者抗拉伸与垂直居中守恒")
	var host := HBoxContainer.new()
	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	host.add_child(card)
	await _mount_scene(host)

	var test_heights: Array[float] = [158.0, 180.0, 200.0, 240.0, 320.0, 500.0]
	var expected_ratio: float = 158.0 / 114.0

	for h in test_heights:
		host.custom_minimum_size = Vector2(800, h)
		host.size = Vector2(800, h)
		host.queue_sort()

		var tree := Engine.get_main_loop() as SceneTree
		if tree != null:
			await tree.process_frame
			await tree.process_frame

		# 验证尺寸严格锁定
		assert_equal(card.size.x, 114.0, "父容器高度 %.0fpx 下，永恒者宽度必须恒定为 114.0px" % h)
		assert_equal(card.size.y, 158.0, "父容器高度 %.0fpx 下，永恒者高度必须恒定为 158.0px (严禁垂直形变)" % h)

		# 验证长宽比严格锁定 (公差 <= 0.001)
		var actual_ratio: float = card.size.y / card.size.x
		var ratio_diff: float = abs(actual_ratio - expected_ratio)
		assert_true(ratio_diff <= 0.001, "父容器高度 %.0fpx 下，长宽比必须严格守恒 1:1.386 (实际: %.4f)" % [h, actual_ratio])

		# 验证垂直居中对齐守恒：顶边 Y = (h - 158) / 2
		var expected_pos_y: float = (h - 158.0) * 0.5
		var pos_diff: float = abs(card.position.y - expected_pos_y)
		assert_true(pos_diff <= 1.0, "父容器高度 %.0fpx 下，卡牌必须保持垂直几何居中 (预期: %.1f, 实际: %.1f)" % [h, expected_pos_y, card.position.y])

	await _unmount_and_free(host)

# ==============================================================================
# 场景 2: 【QA-69-2】与普通卡槽 CardSlot & 数字牌 NumberCardView 物理垂直共轴打压
# ==============================================================================
func test_qa_69_coaxial_alignment_with_slots_and_cards() -> void:
	print("  >>> [QA-69-2] 永恒者与普通卡槽/手牌在多高度容器中的中心轴线与上下边界共轴对齐打压")
	var host := HBoxContainer.new()
	host.custom_minimum_size = Vector2(1000, 220)
	host.size = Vector2(1000, 220)
	host.add_theme_constant_override("separation", 15)

	var slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
	var eternal: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	var number_card: NumberCardView = PREFAB_NUMBER_CARD.instantiate()
	number_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	host.add_child(slot)
	host.add_child(eternal)
	host.add_child(number_card)
	await _mount_scene(host)

	host.queue_sort()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	# 1. 验证 Eternal 与 Slot 尺寸严格完全相同
	assert_equal(eternal.size, slot.size, "永恒者卡牌与普通卡槽尺寸必须完全一致 (114x158)")

	# 2. 验证垂直中心轴 Y 坐标完全共轴 (偏差 <= 0.5px)
	var slot_center_y: float = slot.position.y + slot.size.y * 0.5
	var eternal_center_y: float = eternal.position.y + eternal.size.y * 0.5
	var card_center_y: float = number_card.position.y + number_card.size.y * 0.5

	assert_true(abs(eternal_center_y - slot_center_y) <= 0.5, "永恒者与普通卡槽垂直中心轴线必须完全共轴 (Slot: %.1f, Eternal: %.1f)" % [slot_center_y, eternal_center_y])
	assert_true(abs(eternal_center_y - card_center_y) <= 0.5, "永恒者与数字牌垂直中心轴线必须完全共轴 (Card: %.1f, Eternal: %.1f)" % [card_center_y, eternal_center_y])

	# 3. 验证上边界与下边界完全吻合 (与 Slot 之间)
	assert_true(abs(eternal.position.y - slot.position.y) <= 0.5, "永恒者与卡槽上边界必须绝对齐平 (差值 <= 0.5px)")
	var slot_bottom: float = slot.position.y + slot.size.y
	var eternal_bottom: float = eternal.position.y + eternal.size.y
	assert_true(abs(eternal_bottom - slot_bottom) <= 0.5, "永恒者与卡槽下边界必须绝对齐平 (差值 <= 0.5px)")

	await _unmount_and_free(host)

# ==============================================================================
# 场景 3: 【QA-69-3】极端超长文本与溢出打压 (防控件撑破外形)
# ==============================================================================
func test_qa_69_extreme_text_overflow_and_containment() -> void:
	print("  >>> [QA-69-3] 极端超长文本 (卡名/诅咒描述/特大数值) 撑破防御与文字排版打压")
	var host := HBoxContainer.new()
	host.custom_minimum_size = Vector2(800, 240)
	host.size = Vector2(800, 240)

	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	host.add_child(card)
	await _mount_scene(host)

	# 注入极端长文本
	card.eternal_name = "👑 远古泰坦神王阿斯加德之傲世永生尊者"
	card.curse_name = "深渊无尽永恒禁断之万象封绝诅咒"
	card.curse_desc = "在整场对局中，所有玩家在执行出牌动作时均不得打出质数、合数、奇数与偶数之任何牌张，否则立即受到天火湮灭！"
	card.remaining_deck_count = 9999
	card.max_deck_count = 9999
	card.current_status = EternalState.Status.AWAKENED
	card._update_view()

	host.queue_sort()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	# 验证在超长文本冲击下，卡牌根节点物理尺寸严禁被撑破扩大
	assert_equal(card.size.x, 114.0, "超长文本下永恒者宽度不得被撑开，必须锁定 114.0px")
	assert_equal(card.size.y, 158.0, "超长文本下永恒者高度不得被撑开，必须锁定 158.0px")

	# 检查内部诅咒摘要文本是否开启自动换行或裁剪，未撑爆卡牌
	assert_true(card.curse_summary_label.autowrap_mode != TextServer.AUTOWRAP_OFF, "CurseSummaryLabel 必须配置自动换行防溢出")
	assert_true(card.size.x * card.size.y == 114.0 * 158.0, "卡牌有效像素面积严格恒定为 18012px²")

	await _unmount_and_free(host)

# ==============================================================================
# 场景 4: 【QA-69-4】生命周期与状态高频流转形变打压
# ==============================================================================
func test_qa_69_lifecycle_status_rapid_toggle_stress() -> void:
	print("  >>> [QA-69-4] 永恒者状态机高频流转与流光 Tween 动画形变打压")
	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	await _mount_scene(card)

	var statuses: Array[EternalState.Status] = [
		EternalState.Status.SLEEPING,
		EternalState.Status.AWAKENED,
		EternalState.Status.PURIFIED,
		EternalState.Status.SLEEPING
	]

	# 极速连续流转状态 20 轮 (80 次状态切换)
	for round in range(20):
		for st in statuses:
			card.update_status(st)

	# 验证尺寸依然未发生漂移
	assert_equal(card.size, ThemeStyles.CARD_SIZE_SLOT, "80 次极速状态流转后卡牌尺寸依然精确为 (114, 158)")

	# 模拟复苏候选流光 Tween 高频启动与终止
	for i in range(15):
		card.set_revival_candidate(true)
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null:
			await tree.process_frame
		card.set_revival_candidate(false)

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	assert_equal(card.scale, Vector2.ONE, "复苏候选状态关闭后，卡牌 scale 必须精确复位为 (1.0, 1.0)")
	assert_equal(card.size, ThemeStyles.CARD_SIZE_SLOT, "流光 Tween 结束后尺寸仍严格保持 (114, 158)")

	await _unmount_and_free(card)

# ==============================================================================
# 场景 5: 【QA-69-5】实机 BoardView 完整对局初始化及三行永恒者轴线与边界验收
# ==============================================================================
func test_qa_69_in_game_board_view_full_row_alignment() -> void:
	print("  >>> [QA-69-5] 实机 BoardView 完整对局初始化及三行卡槽与永恒者共轴严密对齐验收")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)

	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		for _f in range(3):
			await tree.process_frame

	var rows_data := [
		{"name": "山脉行(Row0)", "slots_box": board.row_mountain_slots, "eternals_box": board.row_mountain_eternals},
		{"name": "洞穴行(Row1)", "slots_box": board.row_cave_slots, "eternals_box": board.row_cave_eternals},
		{"name": "营地行(Row2)", "slots_box": board.row_camp_slots, "eternals_box": board.row_camp_eternals}
	]

	for r_idx in range(rows_data.size()):
		var r_info = rows_data[r_idx]
		var s_box: HBoxContainer = r_info["slots_box"]
		var e_box: HBoxContainer = r_info["eternals_box"]

		assert_true(s_box != null and e_box != null, "%s 卡槽与永恒者容器必须均有效" % r_info["name"])
		assert_equal(int(e_box.size_flags_vertical), int(Control.SIZE_SHRINK_CENTER), "%s 永恒者容器必须为 SIZE_SHRINK_CENTER" % r_info["name"])

		# 检查卡槽与永恒者卡牌
		var first_slot: CardSlot = null
		for c in s_box.get_children():
			if c is CardSlot:
				first_slot = c
				break

		var first_eternal: EternalCardView = null
		for c in e_box.get_children():
			if c is EternalCardView:
				first_eternal = c
				break

		if first_slot != null and first_eternal != null:
			# 验证全局垂直中心轴对齐 (公差 <= 1.0px)
			var slot_center_y: float = first_slot.global_position.y + first_slot.size.y * 0.5
			var eternal_center_y: float = first_eternal.global_position.y + first_eternal.size.y * 0.5
			var center_diff: float = abs(eternal_center_y - slot_center_y)
			assert_true(center_diff <= 1.0, "%s 永恒者与卡槽垂直中心轴线在实机对局中必须精确对齐 (偏差: %.2fpx)" % [r_info["name"], center_diff])

			# 验证全局上下边界对齐 (公差 <= 1.0px)
			var top_diff: float = abs(first_eternal.global_position.y - first_slot.global_position.y)
			assert_true(top_diff <= 1.0, "%s 永恒者与卡槽上边界必须精确齐平 (偏差: %.2fpx)" % [r_info["name"], top_diff])

			var slot_bottom_y: float = first_slot.global_position.y + first_slot.size.y
			var eternal_bottom_y: float = first_eternal.global_position.y + first_eternal.size.y
			var bottom_diff: float = abs(eternal_bottom_y - slot_bottom_y)
			assert_true(bottom_diff <= 1.0, "%s 永恒者与卡槽下边界必须精确齐平 (偏差: %.2fpx)" % [r_info["name"], bottom_diff])

	await _unmount_and_free(board)
