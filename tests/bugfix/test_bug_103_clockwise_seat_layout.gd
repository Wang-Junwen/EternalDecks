# 缺陷防回归测试：Task #103 【[bug] 出牌顺序-玩家顺序不是按照顺时针】
# 验证 2/3/4 人局两翼座席按顺时针闭环排布，且回合推进时当前行动玩家皇冠高亮按顺时针席位依次迁移
extends "res://tests/framework/test_case.gd"

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super("【BUG-103】多人模式两翼座席顺时针排布与回合高亮轮转防回归测试")

func run_tests() -> void:
	await test_2_player_clockwise_seat_layout()
	await test_3_player_clockwise_seat_layout()
	await test_4_player_clockwise_seat_layout()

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

func _extract_seat_ids(container: VBoxContainer) -> Array[int]:
	var ids: Array[int] = []
	for child in container.get_children():
		if not child.is_queued_for_deletion() and child is PlayerSeatPanel:
			ids.append((child as PlayerSeatPanel).seat_id)
	return ids

func _extract_seat_panels(container: VBoxContainer) -> Array[PlayerSeatPanel]:
	var panels: Array[PlayerSeatPanel] = []
	for child in container.get_children():
		if not child.is_queued_for_deletion() and child is PlayerSeatPanel:
			panels.append(child as PlayerSeatPanel)
	return panels

func _advance_one_turn(engine: GameEngine) -> void:
	var actions: Array[GameCommand] = engine.get_legal_actions()
	assert_true(not actions.is_empty(), "当前玩家必须存在合法行动以推进回合")
	var chosen_cmd: GameCommand = null
	# 优先选择打入河流或普通打牌指令，避免触发耗时/异步选择阶段阻断单步推进
	for cmd in actions:
		if cmd is PlayCardCommand and (cmd as PlayCardCommand).destination == PlayCardCommand.DestinationType.RIVER:
			chosen_cmd = cmd
			break
	if chosen_cmd == null:
		for cmd in actions:
			if not (cmd is CraftJewelCommand):
				chosen_cmd = cmd
				break
	if chosen_cmd == null and not actions.is_empty():
		chosen_cmd = actions[0]

	var res: ValidationResult = engine.execute_command(chosen_cmd)
	assert_true(res.is_valid, "推进回合的合法行动应成功执行: %s" % res.error_message)
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame

func _verify_clockwise_turn_cycle(board: BoardView, engine: GameEngine, clockwise_panels: Array[PlayerSeatPanel], expected_order: Array[int], player_count: int) -> void:
	var total_steps: int = player_count + 1
	for step in range(total_steps):
		var expected_seat: int = expected_order[step % player_count]
		assert_equal(engine.get_state().current_seat_id, expected_seat, "%d 人局第 %d 步当前回合应为 seat %d" % [player_count, step, expected_seat])
		for idx in range(clockwise_panels.size()):
			var sp: PlayerSeatPanel = clockwise_panels[idx]
			var should_be_active: bool = (idx == (step % player_count))
			assert_equal(sp.is_active_turn, should_be_active, "%d 人局第 %d 步顺时针第 %d 席位 (seat %d) is_active_turn 应为 %s" % [player_count, step, idx, sp.seat_id, str(should_be_active)])
			assert_not_null(sp.crown_badge, "PlayerSeatPanel 必须已构建皇冠挂件节点")
			assert_equal(sp.crown_badge.visible, should_be_active, "%d 人局第 %d 步顺时针第 %d 席位 (seat %d) 皇冠显隐应为 %s" % [player_count, step, idx, sp.seat_id, str(should_be_active)])
		if step < total_steps - 1:
			await _advance_one_turn(engine)

func test_2_player_clockwise_seat_layout() -> void:
	print("  >>> 子测试 1: 2 人局两翼座席排布 (left=[0], right=[1]) 与顺时针轮转")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount(board)

	var cfg := StageRunConfig.create_multiplayer(2)
	var engine := GameEngine.new()
	engine.initialize_stage_a(cfg, 103)
	board.setup(engine)
	board.refresh_all()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame

	assert_true(board.left_seats_container.get_index() < board.right_seats_container.get_index(), "LeftSeatsBox 必须位于 RightSeatsBox 左侧")
	assert_equal(_extract_seat_ids(board.left_seats_container), [0] as Array[int], "2 人局 LeftSeatsBox 席位顺序应为 [0]")
	assert_equal(_extract_seat_ids(board.right_seats_container), [1] as Array[int], "2 人局 RightSeatsBox 席位顺序应为 [1]")

	var left_panels := _extract_seat_panels(board.left_seats_container)
	var right_panels := _extract_seat_panels(board.right_seats_container)
	var clockwise_panels: Array[PlayerSeatPanel] = [left_panels[0], right_panels[0]]
	await _verify_clockwise_turn_cycle(board, engine, clockwise_panels, [0, 1] as Array[int], 2)

	await _unmount(board)

func test_3_player_clockwise_seat_layout() -> void:
	print("  >>> 子测试 2: 3 人局两翼座席排布 (left=[0, 2], right=[1]) 与顺时针轮转")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount(board)

	var cfg := StageRunConfig.create_multiplayer(3)
	var engine := GameEngine.new()
	engine.initialize_stage_a(cfg, 103)
	board.setup(engine)
	board.refresh_all()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame

	assert_equal(_extract_seat_ids(board.left_seats_container), [0, 2] as Array[int], "3 人局 LeftSeatsBox 席位顺序应为 [0, 2]")
	assert_equal(_extract_seat_ids(board.right_seats_container), [1] as Array[int], "3 人局 RightSeatsBox 席位顺序应为 [1]")

	var left_panels := _extract_seat_panels(board.left_seats_container)
	var right_panels := _extract_seat_panels(board.right_seats_container)
	# 顺时针闭环：左上(0) -> 右(1) -> 左下(2)
	var clockwise_panels: Array[PlayerSeatPanel] = [left_panels[0], right_panels[0], left_panels[1]]
	await _verify_clockwise_turn_cycle(board, engine, clockwise_panels, [0, 1, 2] as Array[int], 3)

	await _unmount(board)

func test_4_player_clockwise_seat_layout() -> void:
	print("  >>> 子测试 3: 4 人局两翼座席排布 (left=[0, 3], right=[1, 2]) 与顺时针闭环轮转")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount(board)

	var cfg := StageRunConfig.create_multiplayer(4)
	var engine := GameEngine.new()
	engine.initialize_stage_a(cfg, 103)
	board.setup(engine)
	board.refresh_all()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame

	assert_equal(_extract_seat_ids(board.left_seats_container), [0, 3] as Array[int], "4 人局 LeftSeatsBox 席位顺序应为 [0, 3]")
	assert_equal(_extract_seat_ids(board.right_seats_container), [1, 2] as Array[int], "4 人局 RightSeatsBox 席位顺序应为 [1, 2]")

	var left_panels := _extract_seat_panels(board.left_seats_container)
	var right_panels := _extract_seat_panels(board.right_seats_container)
	# 顺时针闭环：左上(0) -> 右上(1) -> 右下(2) -> 左下(3)
	var clockwise_panels: Array[PlayerSeatPanel] = [left_panels[0], right_panels[0], right_panels[1], left_panels[1]]
	await _verify_clockwise_turn_cycle(board, engine, clockwise_panels, [0, 1, 2, 3] as Array[int], 4)

	await _unmount(board)
