# 任务 #66 专项验收测试：永恒者复苏场域网格自适应、右边缘垂直对齐与 1920px 视口守恒验证
class_name TestEternalRevivalLayoutVerification
extends TestCase

func _init() -> void:
	super._init("任务 #66 永恒者复苏布局与视口守恒专项验收测试")

func run_tests() -> void:
	await test_baseline_initial_alignment_and_viewport_budget()
	await test_single_row_single_revival_alignment()
	await test_single_row_double_revival_alignment()
	await test_multi_row_heterogeneous_revival_combination()
	await test_all_rows_max_expansion_stress()
	await test_full_cards_populated_layout_stability()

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
		await tree.process_frame

func _get_eternal_rights(board: BoardView) -> Array[float]:
	var et0: Control = board.row_mountain_eternals
	var et1: Control = board.row_cave_eternals
	var et2: Control = board.row_camp_eternals
	return [
		et0.global_position.x + et0.size.x,
		et1.global_position.x + et1.size.x,
		et2.global_position.x + et2.size.x
	]

func _get_slots_boxes(board: BoardView) -> Array[HBoxContainer]:
	return [board.row_mountain_slots, board.row_cave_slots, board.row_camp_slots]

func _get_viewport_right_bound(board: BoardView) -> float:
	var stage_col: Control = board.stage_column_area as Control
	if stage_col:
		return stage_col.global_position.x + stage_col.size.x
	return board.global_position.x + board.size.x

## 1. 验证初始未复苏基准态
func test_baseline_initial_alignment_and_viewport_budget() -> void:
	print("\n>>> 开始测试: 【Task #66 验收 1】初始基准态 3 行对齐与视口边界验证")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	# 验证初始三行卡槽数均为 4，永恒者数均为 3
	var slot_boxes := _get_slots_boxes(board)
	for r in range(FieldState.ROWS_COUNT):
		assert_equal(board.field_slot_nodes[r].size(), 4, "初始第 %d 行卡槽数必须为 4" % r)
		var slots_box: HBoxContainer = slot_boxes[r]
		assert_true(slots_box.size.x <= 490.0, "初始第 %d 行卡槽容器宽度应约为 486px (当前: %f)" % [r, slots_box.size.x])

	# 验证三行永恒者右边缘严格对齐 (公差 <= 1.0px)
	var rights := _get_eternal_rights(board)
	assert_true(absf(rights[0] - rights[1]) <= 1.0, "初始状态 Row 0 与 Row 1 永恒者右边缘必须对齐 (差: %f)" % absf(rights[0] - rights[1]))
	assert_true(absf(rights[1] - rights[2]) <= 1.0, "初始状态 Row 1 与 Row 2 永恒者右边缘必须对齐 (差: %f)" % absf(rights[1] - rights[2]))

	# 验证视口总边界严格 <= 1920.0px
	var right_bound := _get_viewport_right_bound(board)
	assert_true(right_bound <= 1920.0, "初始状态右侧关卡区域绝不能突破 1920px (当前: %f)" % right_bound)

	await _unmount_and_free(board)

## 2. 验证单行单次复苏场景 (覆盖山脉、洞窟、营地三行各复苏 1 位的情况)
func test_single_row_single_revival_alignment() -> void:
	print("\n>>> 开始测试: 【Task #66 验收 2】单行单次复苏场景与自适应列宽验证")
	for target_row in range(FieldState.ROWS_COUNT):
		var engine := GameEngine.new()
		engine.initialize_stage_a(42 + target_row)
		var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
		await _mount_scene(board)
		board.setup(engine)

		var tree := Engine.get_main_loop() as SceneTree
		if tree != null:
			await tree.process_frame
			await tree.process_frame

		# 执行指定行的永恒者复苏
		var state := engine.get_state()
		var et_id: StringName = state.row_eternal_stacks[target_row][0]
		var ok: bool = ActionResolver.perform_eternal_revival(state, target_row, et_id, 0, engine.get_events())
		assert_true(ok, "行 %d 永恒者复苏必须成功" % target_row)

		board.refresh_all()
		if tree != null:
			await tree.process_frame
			await tree.process_frame

		# 验证目标行扩充为 5 槽，其余行维持 4 槽
		var slot_boxes := _get_slots_boxes(board)
		for r in range(FieldState.ROWS_COUNT):
			var expected_slots: int = 5 if r == target_row else 4
			assert_equal(board.field_slot_nodes[r].size(), expected_slots, "复苏后行 %d 卡槽数应为 %d" % [r, expected_slots])
			var slots_box: HBoxContainer = slot_boxes[r]
			if r == target_row:
				assert_true(slots_box.size.x >= 600.0 and slots_box.size.x <= 620.0, "复苏行 %d 卡槽容器宽度应约为 610px (当前: %f)" % [r, slots_box.size.x])
			else:
				# 关键核心防回归：未复苏行绝对不能被拉大为 610px！
				assert_true(slots_box.size.x <= 490.0, "未复苏行 %d 绝不能被跨行拉伸撑大 (当前: %f)" % [r, slots_box.size.x])

		# 验证三行永恒者右边缘严格对齐 (公差 <= 1.0px)
		var rights := _get_eternal_rights(board)
		assert_true(absf(rights[0] - rights[1]) <= 1.0, "行 %d 复苏后 Row 0 与 Row 1 永恒者右边缘必须对齐 (差: %f)" % [target_row, absf(rights[0] - rights[1])])
		assert_true(absf(rights[1] - rights[2]) <= 1.0, "行 %d 复苏后 Row 1 与 Row 2 永恒者右边缘必须对齐 (差: %f)" % [target_row, absf(rights[1] - rights[2])])

		# 验证视口守恒
		var right_bound := _get_viewport_right_bound(board)
		assert_true(right_bound <= 1920.0, "行 %d 复苏后总宽度必须锁定在 1920px 安全视口以内 (当前: %f)" % [target_row, right_bound])

		await _unmount_and_free(board)

## 3. 验证单行连续复苏 2 次 (4 槽 -> 6 槽极限)
func test_single_row_double_revival_alignment() -> void:
	print("\n>>> 开始测试: 【Task #66 验收 3】单行连续复苏 2 位 (6 槽极限) 守恒验证")
	var engine := GameEngine.new()
	engine.initialize_stage_a(101)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	var state := engine.get_state()
	# 山脉行连续复苏 2 位
	var et1: StringName = state.row_eternal_stacks[0][0]
	var ok1: bool = ActionResolver.perform_eternal_revival(state, 0, et1, 0, engine.get_events())
	assert_true(ok1, "第 1 次复苏执行成功")

	var et2: StringName = state.row_eternal_stacks[0][0]
	var ok2: bool = ActionResolver.perform_eternal_revival(state, 0, et2, 0, engine.get_events())
	assert_true(ok2, "第 2 次复苏执行成功")

	board.refresh_all()
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	assert_equal(board.field_slot_nodes[0].size(), 6, "山脉行连续 2 次复苏后槽位数应为 6")
	assert_equal(state.row_eternal_stacks[0].size(), 1, "山脉行剩余永恒者应为 1 位")

	# 验证 Slots 容器达到约 734px，其余两行仍为 486px
	var slot_boxes := _get_slots_boxes(board)
	assert_true(slot_boxes[0].size.x >= 730.0 and slot_boxes[0].size.x <= 740.0, "6 槽容器宽度应约为 734px (当前: %f)" % slot_boxes[0].size.x)
	assert_true(slot_boxes[1].size.x <= 490.0, "洞窟行仍为 486px 保持不变 (当前: %f)" % slot_boxes[1].size.x)
	assert_true(slot_boxes[2].size.x <= 490.0, "营地行仍为 486px 保持不变 (当前: %f)" % slot_boxes[2].size.x)

	# 验证右边缘垂直对齐
	var rights := _get_eternal_rights(board)
	assert_true(absf(rights[0] - rights[1]) <= 1.0, "连续 2 次复苏后 Row 0 与 Row 1 永恒者右边缘必须对齐 (差: %f)" % absf(rights[0] - rights[1]))
	assert_true(absf(rights[1] - rights[2]) <= 1.0, "连续 2 次复苏后 Row 1 与 Row 2 永恒者右边缘必须对齐 (差: %f)" % absf(rights[1] - rights[2]))

	# 验证视口
	var right_bound := _get_viewport_right_bound(board)
	assert_true(right_bound <= 1920.0, "连续 2 次复苏后总宽度必须锁定在 1920px 视口内 (当前: %f)" % right_bound)

	await _unmount_and_free(board)

## 4. 验证多行异构复苏组合 (Row 0 扩容 5 槽，Row 1 扩容 6 槽，Row 2 保持 4 槽)
func test_multi_row_heterogeneous_revival_combination() -> void:
	print("\n>>> 开始测试: 【Task #66 验收 4】多行异构阶梯复苏组合 (5槽/6槽/4槽) 对齐验证")
	var engine := GameEngine.new()
	engine.initialize_stage_a(202)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	var state := engine.get_state()
	# Row 0 复苏 1 位 (5 槽)
	var et0: StringName = state.row_eternal_stacks[0][0]
	ActionResolver.perform_eternal_revival(state, 0, et0, 0, engine.get_events())

	# Row 1 连续复苏 2 位 (6 槽)
	var et1_a: StringName = state.row_eternal_stacks[1][0]
	ActionResolver.perform_eternal_revival(state, 1, et1_a, 0, engine.get_events())
	var et1_b: StringName = state.row_eternal_stacks[1][0]
	ActionResolver.perform_eternal_revival(state, 1, et1_b, 0, engine.get_events())

	# Row 2 不复苏 (4 槽)

	board.refresh_all()
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	assert_equal(board.field_slot_nodes[0].size(), 5, "Row 0 槽位数应为 5")
	assert_equal(board.field_slot_nodes[1].size(), 6, "Row 1 槽位数应为 6")
	assert_equal(board.field_slot_nodes[2].size(), 4, "Row 2 槽位数应为 4")

	# 验证三行各行自适应宽度
	var slot_boxes := _get_slots_boxes(board)
	assert_true(slot_boxes[0].size.x >= 600.0 and slot_boxes[0].size.x <= 620.0, "Row 0 宽度约为 610px")
	assert_true(slot_boxes[1].size.x >= 730.0 and slot_boxes[1].size.x <= 740.0, "Row 1 宽度约为 734px")
	assert_true(slot_boxes[2].size.x <= 490.0, "Row 2 宽度约为 486px")

	# 验证三行永恒者右边缘严格对齐 (公差 <= 1.0px)
	var rights := _get_eternal_rights(board)
	assert_true(absf(rights[0] - rights[1]) <= 1.0, "异构复苏组合 Row 0 与 Row 1 永恒者右边缘必须对齐 (差: %f)" % absf(rights[0] - rights[1]))
	assert_true(absf(rights[1] - rights[2]) <= 1.0, "异构复苏组合 Row 1 与 Row 2 永恒者右边缘必须对齐 (差: %f)" % absf(rights[1] - rights[2]))

	# 验证视口
	var right_bound := _get_viewport_right_bound(board)
	assert_true(right_bound <= 1920.0, "异构复苏组合总宽必须严格 <= 1920px (当前: %f)" % right_bound)

	await _unmount_and_free(board)

## 5. 验证极限全行满扩容状态 (Row 0、1、2 全部复苏 2 位，全 6 槽满槽)
func test_all_rows_max_expansion_stress() -> void:
	print("\n>>> 开始测试: 【Task #66 验收 5】全行极限满槽复苏 (6槽/6槽/6槽) 打压验证")
	var engine := GameEngine.new()
	engine.initialize_stage_a(303)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	var state := engine.get_state()
	# 三行各自复苏 2 位
	for r in range(FieldState.ROWS_COUNT):
		var e1: StringName = state.row_eternal_stacks[r][0]
		ActionResolver.perform_eternal_revival(state, r, e1, 0, engine.get_events())
		var e2: StringName = state.row_eternal_stacks[r][0]
		ActionResolver.perform_eternal_revival(state, r, e2, 0, engine.get_events())

	board.refresh_all()
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	var slot_boxes := _get_slots_boxes(board)
	for r in range(FieldState.ROWS_COUNT):
		assert_equal(board.field_slot_nodes[r].size(), 6, "极限打压下第 %d 行槽位数应为 6" % r)
		assert_equal(state.row_eternal_stacks[r].size(), 1, "极限打压下第 %d 行剩余永恒者应为 1" % r)
		assert_true(slot_boxes[r].size.x >= 730.0 and slot_boxes[r].size.x <= 740.0, "极限打压下第 %d 行卡槽容器宽度应约为 734px" % r)

	# 验证三行永恒者右边缘严格对齐
	var rights := _get_eternal_rights(board)
	assert_true(absf(rights[0] - rights[1]) <= 1.0, "全行满槽状态 Row 0 与 Row 1 永恒者右边缘必须对齐 (差: %f)" % absf(rights[0] - rights[1]))
	assert_true(absf(rights[1] - rights[2]) <= 1.0, "全行满槽状态 Row 1 与 Row 2 永恒者右边缘必须对齐 (差: %f)" % absf(rights[1] - rights[2]))

	# 验证视口
	var right_bound := _get_viewport_right_bound(board)
	assert_true(right_bound <= 1920.0, "全行满槽状态总宽必须严格 <= 1920px (当前: %f)" % right_bound)

	await _unmount_and_free(board)

## 6. 验证全行填满卡牌渲染时的布局稳定性 (卡牌实例化打压)
func test_full_cards_populated_layout_stability() -> void:
	print("\n>>> 开始测试: 【Task #66 验收 6】满载实体卡牌渲染布局稳定性打压")
	var engine := GameEngine.new()
	engine.initialize_stage_a(404)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	var state := engine.get_state()
	# Row 0 扩容为 5 槽，Row 1 扩容为 6 槽，Row 2 维持 4 槽
	var et0: StringName = state.row_eternal_stacks[0][0]
	ActionResolver.perform_eternal_revival(state, 0, et0, 0, engine.get_events())
	var et1_a: StringName = state.row_eternal_stacks[1][0]
	ActionResolver.perform_eternal_revival(state, 1, et1_a, 0, engine.get_events())
	var et1_b: StringName = state.row_eternal_stacks[1][0]
	ActionResolver.perform_eternal_revival(state, 1, et1_b, 0, engine.get_events())

	# 从 state.card_instances 中获取真实存在的卡牌 ID 填入槽位
	var available_card_ids: Array = state.card_instances.keys()
	var card_idx: int = 0
	for r in range(FieldState.ROWS_COUNT):
		var cap: int = state.field.get_row_capacity(r)
		for c in range(cap):
			if card_idx < available_card_ids.size():
				state.field.set_card_at(r, c, available_card_ids[card_idx])
				card_idx += 1

	board.refresh_all()
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	# 验证各卡槽均被正确填充卡牌节点且尺寸稳定
	for r in range(FieldState.ROWS_COUNT):
		var cap: int = state.field.get_row_capacity(r)
		for c in range(cap):
			var slot: CardSlot = board.field_slot_nodes[r][c]
			assert_true(slot.size.y <= 162.0, "满载卡牌下卡槽高度不可被拉伸 (<= 162px，当前: %f)" % slot.size.y)
			assert_true(slot.size.x >= 112.0 and slot.size.x <= 118.0, "满载卡牌下卡槽宽度保持欧式标准 (当前: %f)" % slot.size.x)

	# 验证永恒者右边缘垂直对齐
	var rights := _get_eternal_rights(board)
	assert_true(absf(rights[0] - rights[1]) <= 1.0, "满载卡牌下 Row 0 与 Row 1 永恒者右边缘必须对齐 (差: %f)" % absf(rights[0] - rights[1]))
	assert_true(absf(rights[1] - rights[2]) <= 1.0, "满载卡牌下 Row 1 与 Row 2 永恒者右边缘必须对齐 (差: %f)" % absf(rights[1] - rights[2]))

	# 验证视口总宽严格 <= 1920.0px
	var right_bound := _get_viewport_right_bound(board)
	assert_true(right_bound <= 1920.0, "满载卡牌下总宽必须严格 <= 1920px (当前: %f)" % right_bound)

	await _unmount_and_free(board)
