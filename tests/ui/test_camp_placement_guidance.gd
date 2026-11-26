# tests/ui/test_camp_placement_guidance.gd
# Task #81 UI 专属自动化测试：
# 验证获得营地奖励卡时的顶部醒目引导横幅、合法空槽位专属高亮、cancel_to_idle 防冲刷守卫及放置后全清理闭环
class_name TestCampPlacementGuidance
extends TestCase

func get_suite_name() -> String:
	return "【UI 自测 #81】营地卡获取醒目引导横幅与合法空槽位高亮闭环测试"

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

func _make_number_card(st: GameState, num: int, color: CardDefinition.CardColor) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("test_camp_guide_%d_%d" % [num, int(color)])
	def.card_type = CardDefinition.CardType.NUMBER
	def.rarity = CardDefinition.Rarity.COMMON
	def.number_value = num
	def.primary_color = color
	def.secondary_color = color
	return st.create_card_instance(def)

func run() -> void:
	await _test_real_play_card_trigger_keeps_banner_and_highlights()
	await _test_partial_eligible_rows_and_placement_cleanup()

func _test_real_play_card_trigger_keeps_banner_and_highlights() -> void:
	print("  >>> [UI-81-01] 真实出牌完成山脉第 4 回触发营地卡，验证 cancel_to_idle 绝不抹除高亮与顶部引导横幅")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	var engine := GameEngine.new()
	engine.initialize_stage_a(101)
	var st := engine.get_state()
	await _mount_board(board)
	board.setup(engine)

	# 准备山脉行第 4 回：真实对局前 3 回已复苏该行全部永恒者，row_eternal_stacks[0] 已空，row_laps[0] = 3，填满前 cap0 - 1 槽
	st.row_eternal_stacks[FieldState.ROW_MOUNTAIN].clear()
	for et_id in st.eternals.keys():
		var et: EternalState = st.eternals[et_id]
		if et != null and et.row_index == FieldState.ROW_MOUNTAIN:
			et.status = EternalState.Status.PURIFIED
	st.field.row_laps[FieldState.ROW_MOUNTAIN] = 3
	var cap0 := st.field.get_row_capacity(FieldState.ROW_MOUNTAIN)
	for s in range(cap0 - 1):
		var c := _make_number_card(st, s + 1, CardDefinition.CardColor.RED if s % 2 == 0 else CardDefinition.CardColor.BLUE)
		c.current_zone = CardInstance.Zone.FIELD
		c.slot_coord = Vector2i(FieldState.ROW_MOUNTAIN, s)
		st.field.set_card_at(FieldState.ROW_MOUNTAIN, s, c.instance_id)

	# 给当前玩家塞入一张数字更大的合法牌（cap0），确保严格递增且不撞色
	var trigger_color := CardDefinition.CardColor.GREEN
	var trigger_card := _make_number_card(st, cap0, trigger_color)
	trigger_card.current_zone = CardInstance.Zone.PLAYER_HAND
	trigger_card.owner_seat_id = st.current_seat_id
	var cur_player := st.get_current_player()
	cur_player.hand.append(trigger_card.instance_id)

	board.refresh_all()
	await board.get_tree().process_frame

	# 真实交互：选中手牌 -> 点击山脉最后一个空槽打出（会依次执行 action_executed -> refresh_all -> cancel_to_idle -> highlight_slots_requested([])）
	board.state_machine.on_hand_card_clicked(trigger_card.instance_id)
	var last_slot_idx := cap0 - 1
	var mountain_last_slot: CardSlot = board.field_slot_nodes[FieldState.ROW_MOUNTAIN][last_slot_idx]
	mountain_last_slot.slot_clicked.emit(FieldState.ROW_MOUNTAIN, last_slot_idx, false)
	await board.get_tree().process_frame

	assert_equal(st.phase, GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "真实出牌完成山脉第4回后必须进入 AWAITING_CAMP_REWARD_TARGET 阶段")
	assert_not_null(board.camp_guidance_banner, "顶部营地卡引导横幅节点必须存在")
	assert_true(board.camp_guidance_banner.visible, "获得营地卡后顶部醒目引导横幅必须立刻显示且不被 cancel_to_idle 隐藏")
	assert_true(board.camp_guidance_label.text.contains("获得营地卡"), "引导横幅文案必须明确提示获得营地卡")
	assert_true(board.camp_guidance_label.text.contains("高亮"), "引导横幅文案必须引导点击高亮空槽位")

	# 校验中层与下层首个空槽必须高亮（经过 cancel_to_idle 后依然保持高亮！）
	var row1_slot0: CardSlot = board.field_slot_nodes[FieldState.ROW_CAVE][0]
	var row2_slot0: CardSlot = board.field_slot_nodes[FieldState.ROW_CAMP][0]
	assert_true(row1_slot0.is_legal, "中层首个空槽必须保持 is_legal=true 高亮状态")
	assert_true(row1_slot0.is_camp_highlight, "中层首个空槽必须开启营地专属高亮 is_camp_highlight=true")
	assert_true(row1_slot0.guide_label.text.contains("⛺"), "高亮空槽内引导文案必须显示 ⛺ 提示")

	assert_true(row2_slot0.is_legal, "下层首个空槽必须保持 is_legal=true 高亮状态")
	assert_true(row2_slot0.is_camp_highlight, "下层首个空槽必须开启营地专属高亮 is_camp_highlight=true")

	# 校验不可放置的槽位严禁高亮（山脉行全部槽、中下层非首空槽、河流所有槽）
	for s in range(board.field_slot_nodes[FieldState.ROW_MOUNTAIN].size()):
		assert_false(board.field_slot_nodes[FieldState.ROW_MOUNTAIN][s].is_legal, "山脉行槽位 (%d) 严禁高亮" % s)
	assert_false(board.field_slot_nodes[FieldState.ROW_CAVE][1].is_legal, "中层非首个空槽 (1,1) 严禁高亮")
	assert_false(board.field_slot_nodes[FieldState.ROW_CAMP][1].is_legal, "下层非首个空槽 (2,1) 严禁高亮")
	for r_slot in board.river_slot_nodes:
		assert_false(r_slot.is_legal, "生命之河槽位在营地卡放置态下严禁高亮")

	await _unmount_board(board)

func _test_partial_eligible_rows_and_placement_cleanup() -> void:
	print("  >>> [UI-81-02] 验证部分行封印/已有卡牌时仅精准高亮合法空槽，且点击落槽后彻底清除高亮与横幅")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	var engine := GameEngine.new()
	engine.initialize_stage_a(202)
	var st := engine.get_state()
	await _mount_board(board)
	board.setup(engine)

	# 中层已有 1 张卡在 slot 0 -> 合法空槽应为 (1, 1)
	var existing := _make_number_card(st, 8, CardDefinition.CardColor.YELLOW)
	existing.current_zone = CardInstance.Zone.FIELD
	existing.slot_coord = Vector2i(FieldState.ROW_CAVE, 0)
	st.field.set_card_at(FieldState.ROW_CAVE, 0, existing.instance_id)

	# 下层设为已封印 -> 不可放置，严禁高亮
	st.field.row_sealed[FieldState.ROW_CAMP] = true

	# 进入营地卡待放置状态
	var camp_def := CardFactory.get_camp_reward_definition()
	var camp_inst := st.create_card_instance(camp_def)
	st.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
	st.pending_camp_reward_seat = st.current_seat_id
	st.pending_camp_reward_card_id = camp_inst.instance_id
	board.refresh_all()
	await board.get_tree().process_frame

	assert_true(board.camp_guidance_banner.visible, "顶部引导横幅必须显示")
	assert_false(board.field_slot_nodes[FieldState.ROW_CAVE][0].is_legal, "中层已占用槽 (1,0) 不得高亮")
	assert_true(board.field_slot_nodes[FieldState.ROW_CAVE][1].is_legal, "中层首个空槽 (1,1) 必须高亮")
	assert_true(board.field_slot_nodes[FieldState.ROW_CAVE][1].is_camp_highlight, "中层首个空槽 (1,1) 必须为营地专属高亮")
	assert_false(board.field_slot_nodes[FieldState.ROW_CAVE][2].is_legal, "中层后续空槽 (1,2) 不得高亮")
	assert_false(board.field_slot_nodes[FieldState.ROW_CAMP][0].is_legal, "已封印的下层行槽位 (2,0) 严禁高亮")

	# 点击合法高亮空槽 (1, 1) 放置营地卡
	var target_slot: CardSlot = board.field_slot_nodes[FieldState.ROW_CAVE][1]
	target_slot.slot_clicked.emit(FieldState.ROW_CAVE, 1, false)
	await board.get_tree().process_frame

	assert_true(st.phase != GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "点击合法槽位后必须退出营地卡待放置态")
	assert_false(board.camp_guidance_banner.visible, "营地卡放置成功后顶部引导横幅必须立即隐藏")
	for r in range(board.field_slot_nodes.size()):
		for s in range(board.field_slot_nodes[r].size()):
			var slot_node: CardSlot = board.field_slot_nodes[r][s]
			assert_false(slot_node.is_legal, "放置成功后槽位 (%d,%d) 的 is_legal 必须清零" % [r, s])
			assert_false(slot_node.is_camp_highlight, "放置成功后槽位 (%d,%d) 的 is_camp_highlight 必须清零" % [r, s])

	var placed_view := target_slot.current_card_view as NumberCardView
	assert_not_null(placed_view, "目标槽位 (1,1) 必须渲染实体营地卡视图")
	assert_true(placed_view.is_camp_reward, "渲染的卡牌视图必须开启 is_camp_reward 样式")
	assert_equal(placed_view.center_num_label.text, "⛺", "营地卡中央必须清晰渲染 ⛺ 图标")

	await _unmount_board(board)
