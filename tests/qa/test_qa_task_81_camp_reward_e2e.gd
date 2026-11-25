# tests/qa/test_qa_task_81_camp_reward_e2e.gd
# Task #81 独立 QA 黑盒端到端验收：
# 验证山脉第 4 回通关后高亮中/下层目标槽位、点击落槽渲染实体 ⛺ 营地卡、且后续槽位突变营地法则
class_name TestQATask81CampRewardE2E
extends TestCase

func get_suite_name() -> String:
	return "【QA 独立验收 #81】营地卡UI高亮引导、实体⛺卡面渲染与规则突变全链路测试"

func _mount_board(board: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(board)
		await tree.process_frame
		await tree.process_frame

func _unmount_board(board: Node) -> void:
	if board == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and board.get_parent() == tree.root:
		tree.root.remove_child(board)
	board.free()
	if tree != null:
		await tree.process_frame

func run() -> void:
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var st := engine.get_state()
	await _mount_board(board)
	board.setup(engine)

	print("  >>> [QA-81-01] 模拟山脉达成第 4 回通关进入 AWAITING_CAMP_REWARD_TARGET，核验 UI 自动高亮与提示")
	var camp_def := CardFactory.get_camp_reward_definition()
	var camp_inst := st.create_card_instance(camp_def)
	st.field.row_laps[0] = 3
	st.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
	st.pending_camp_reward_seat = st.current_seat_id
	st.pending_camp_reward_card_id = camp_inst.instance_id
	board.refresh_all()
	await board.get_tree().process_frame

	var row1_slot0: CardSlot = board.field_slot_nodes[1][0]
	var row2_slot0: CardSlot = board.field_slot_nodes[2][0]
	assert_true(row1_slot0.is_legal, "触发营地卡决策时，中层行首个空槽必须自动高亮可点击！")
	assert_true(row2_slot0.is_legal, "触发营地卡决策时，下层行首个空槽必须自动高亮可点击！")
	assert_true(board.seal_bonus_0.text.contains("营地卡就绪"), "右侧奖励区必须提示营地卡就绪")
	assert_true(board.rule_explanation_label.text.contains("营地奖励"), "底部规则提示条必须引导玩家点击高亮空槽")

	print("  >>> [QA-81-02] 模拟玩家点击中层高亮槽位落入营地卡，验证实体 ⛺ 卡牌渲染")
	row1_slot0.slot_clicked.emit(1, 0, false)
	await board.get_tree().process_frame

	assert_true(st.phase != GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "营地卡打入后必须退出待放置决策态")
	assert_equal(st.pending_camp_reward_card_id, -1, "营地卡打入后待放置卡牌 ID 必须清零")

	var placed_cid := st.field.get_card_at(1, 0)
	assert_true(placed_cid != -1, "中层 (1, 0) 必须已放入营地卡实例")
	var placed_inst := st.get_card(placed_cid)
	assert_true(placed_inst.is_camp_reward(), "放入的卡牌类型必须为 CAMP_REWARD")

	var placed_view := row1_slot0.current_card_view as NumberCardView
	assert_not_null(placed_view, "槽位 (1, 0) 必须挂载实体卡牌视图")
	assert_true(placed_view.is_camp_reward, "卡牌视图必须开启 is_camp_reward 专属样式")
	assert_equal(placed_view.center_num_label.text, "⛺", "营地卡中央必须显示 ⛺ 图标，严禁显示数字 0！")

	await _unmount_board(board)
