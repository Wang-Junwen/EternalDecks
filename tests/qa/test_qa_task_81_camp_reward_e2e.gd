# tests/qa/test_qa_task_81_camp_reward_e2e.gd
# Task #81 独立 QA 黑盒端到端验收：
# 验证山脉第 4 回通关后高亮中/下层目标槽位、点击落槽渲染实体 ⛺ 营地卡、且后续槽位突变营地法则
# 返工复测扩充：真实出牌走 InputStateMachine 验证 cancel_to_idle 防冲刷守卫、顶部 CampGuidanceBanner 几何与零遮挡、逆向打压与彻底清零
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

	# =========================================================================
	# 以下为 Admin 验收打回返工后的异源黑盒复测专项（QA-81-03 ~ QA-81-05）
	# =========================================================================
	await _run_rework_real_play_and_banner_verification()

func _make_number_card(st: GameState, color: int, val: int) -> CardInstance:
	var def := CardDefinition.new()
	def.card_type = CardDefinition.CardType.NUMBER
	def.primary_color = color
	def.number_value = val
	return st.create_card_instance(def)

func _run_rework_real_play_and_banner_verification() -> void:
	print("  >>> [QA-81-03] 真实出牌走 InputStateMachine 完成山脉第 4 回，验证 cancel_to_idle 同帧防冲刷与顶部横幅")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	var engine := GameEngine.new()
	engine.initialize_stage_a(8103)
	var st := engine.get_state()

	# 准备山脉行第 4 回（前 3 回已完成且该行 3 位永恒者已全部复苏），前 3 格递增（1红、2蓝、3绿），第 4 格留空
	st.field.row_laps[0] = 3
	st.row_eternal_stacks[0].clear()
	var c1 := _make_number_card(st, CardDefinition.CardColor.RED, 1)
	var c2 := _make_number_card(st, CardDefinition.CardColor.BLUE, 2)
	var c3 := _make_number_card(st, CardDefinition.CardColor.GREEN, 3)
	CardZones.move_card(st, c1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	CardZones.move_card(st, c2.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 1})
	CardZones.move_card(st, c3.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 2})

	# 给当前玩家塞入一张合法的递增牌（5黄）用于真实出牌
	var cur_player := st.get_current_player()
	var play_card := _make_number_card(st, CardDefinition.CardColor.YELLOW, 5)
	CardZones.move_card(st, play_card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": cur_player.seat_id})

	await _mount_board(board)
	board.set_size(Vector2(1920, 1080))
	board.setup(engine)
	await board.get_tree().process_frame

	# 真实黑盒交互流：选中手牌 -> 点击山脉行第 4 槽打出（触发 action_executed 后同帧执行 cancel_to_idle）
	board.state_machine.on_hand_card_clicked(play_card.instance_id)
	await board.get_tree().process_frame
	board.field_slot_nodes[0][3].slot_clicked.emit(0, 3, false)
	await board.get_tree().process_frame
	await board.get_tree().process_frame

	assert_equal(st.phase, GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "真实出牌完成山脉第 4 回后必须进入 AWAITING_CAMP_REWARD_TARGET")
	assert_true(st.field.is_row_sealed(0), "山脉第 4 回完成后山脉行必须被封印")

	# 1. 核验顶部置顶横幅 CampGuidanceBanner 可见性、文案、零遮挡属性与 1920x1080 几何边界
	var banner := board.camp_guidance_banner
	assert_not_null(banner, "顶部引导横幅 CampGuidanceBanner 必须存在")
	assert_equal(banner.name, "CampGuidanceBanner", "横幅节点名必须为 CampGuidanceBanner")
	assert_true(banner.visible, "cancel_to_idle() 同帧执行后，CampGuidanceBanner 必须保持可见")
	assert_equal(banner.mouse_filter, Control.MOUSE_FILTER_IGNORE, "CampGuidanceBanner 必须为 MOUSE_FILTER_IGNORE 防止遮挡点击")
	assert_not_null(board.camp_guidance_label, "横幅内部引导标签 CampGuidanceLabel 必须存在")
	assert_equal(board.camp_guidance_label.mouse_filter, Control.MOUSE_FILTER_IGNORE, "CampGuidanceLabel 必须为 MOUSE_FILTER_IGNORE")
	assert_true(board.camp_guidance_label.text.contains("获得营地卡"), "横幅文案必须清晰包含“获得营地卡”")
	assert_true(board.camp_guidance_label.text.contains("高亮"), "横幅文案必须清晰包含高亮槽位引导")

	var banner_rect := banner.get_global_rect()
	assert_true(banner_rect.size.x > 100.0 and banner_rect.size.y > 20.0, "1920x1080 视口下横幅不得出现尺寸/高度塌陷")
	assert_true(banner_rect.position.x >= 0.0 and banner_rect.end.x <= 1920.0, "横幅水平位置不得越出 1920 视口边界")
	assert_true(banner_rect.position.y >= 0.0 and banner_rect.end.y <= 1080.0, "横幅垂直位置不得越出 1080 视口边界")

	# 2. 核验合法空槽高亮与 ⛺ 提示文案、以及非法槽位绝不高亮
	var r1s0: CardSlot = board.field_slot_nodes[1][0]
	var r2s0: CardSlot = board.field_slot_nodes[2][0]
	assert_true(r1s0.is_camp_highlight, "中层首个空槽 (1,0) 必须处于 is_camp_highlight == true")
	assert_true(r1s0.is_legal, "中层首个空槽 (1,0) 必须处于 is_legal == true")
	assert_true(r1s0.guide_label != null and r1s0.guide_label.text.contains("⛺"), "中层高亮空槽必须带有 ⛺ 放置提示文案")
	assert_true(r2s0.is_camp_highlight, "下层首个空槽 (2,0) 必须处于 is_camp_highlight == true")
	assert_true(r2s0.is_legal, "下层首个空槽 (2,0) 必须处于 is_legal == true")
	assert_true(r2s0.guide_label != null and r2s0.guide_label.text.contains("⛺"), "下层高亮空槽必须带有 ⛺ 放置提示文案")

	for s in range(board.field_slot_nodes[0].size()):
		assert_false(board.field_slot_nodes[0][s].is_camp_highlight, "首行(山脉)槽位 (0,%d) 绝不得出现营地高亮" % s)
		assert_false(board.field_slot_nodes[0][s].is_legal, "首行(山脉)槽位 (0,%d) 绝不得可点高亮" % s)
	for s in range(1, board.field_slot_nodes[1].size()):
		assert_false(board.field_slot_nodes[1][s].is_camp_highlight, "中层非首个空槽 (1,%d) 绝不得高亮" % s)
	for s in range(1, board.field_slot_nodes[2].size()):
		assert_false(board.field_slot_nodes[2][s].is_camp_highlight, "下层非首个空槽 (2,%d) 绝不得高亮" % s)

	# =========================================================================
	print("  >>> [QA-81-04] 逆向破坏打压：非法槽误点、中途取消/误点手牌、以及已占槽与封印行过滤")
	# 1. 玩家误点非法首行山脉槽 -> 保持挂起、横幅与高亮不丢失
	board.field_slot_nodes[0][0].slot_clicked.emit(0, 0, false)
	await board.get_tree().process_frame
	assert_equal(st.phase, GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "点击非法首行后仍必须保持 AWAITING_CAMP_REWARD_TARGET")
	assert_true(banner.visible, "点击非法首行后顶部横幅必须保持可见")
	assert_true(r1s0.is_camp_highlight and r2s0.is_camp_highlight, "点击非法首行后合法空槽高亮不得丢失")

	# 2. 玩家触发右键取消(cancel_to_idle)或误点手牌 -> 防冲刷守卫必须拦截并保活高亮与横幅
	board.state_machine.cancel_to_idle()
	await board.get_tree().process_frame
	assert_true(banner.visible, "主动触发 cancel_to_idle() 后横幅仍必须保持可见")
	assert_true(r1s0.is_camp_highlight and r2s0.is_camp_highlight, "主动触发 cancel_to_idle() 后合法空槽营地高亮绝不得被清空")

	if not cur_player.hand.is_empty():
		board.state_machine.on_hand_card_clicked(cur_player.hand[0])
		await board.get_tree().process_frame
		assert_true(banner.visible, "待放营地卡期间误点手牌后横幅仍必须保持可见")
		assert_true(r1s0.is_camp_highlight and r2s0.is_camp_highlight, "待放营地卡期间误点手牌后营地高亮绝不得被冲刷")

	# 3. 构造中层 (1,0) 已占用 + 下层行已封印，验证已占槽/封印行绝不高亮，仅中层 (1,1) 高亮
	var occ_card := _make_number_card(st, CardDefinition.CardColor.RED, 8)
	CardZones.move_card(st, occ_card.instance_id, CardInstance.Zone.FIELD, {"row": 1, "slot": 0})
	st.field.seal_row(2)
	board.refresh_all()
	await board.get_tree().process_frame

	var r1s1: CardSlot = board.field_slot_nodes[1][1]
	assert_false(board.field_slot_nodes[1][0].is_camp_highlight, "中层已占槽 (1,0) 绝不得高亮")
	assert_true(r1s1.is_camp_highlight, "中层首个空槽 (1,1) 必须高亮")
	assert_true(r1s1.guide_label != null and r1s1.guide_label.text.contains("⛺"), "中层首个空槽 (1,1) 必须显示 ⛺ 放置提示")
	assert_false(board.field_slot_nodes[1][2].is_camp_highlight, "中层后续空槽 (1,2) 绝不得高亮")
	assert_false(board.field_slot_nodes[2][0].is_camp_highlight, "已封印下层行 (2,0) 绝不得高亮")

	# =========================================================================
	print("  >>> [QA-81-05] 点击合法高亮空槽放置营地卡：验证横幅隐藏、全槽高亮清零与实体 ⛺ 卡面渲染")
	r1s1.slot_clicked.emit(1, 1, false)
	await board.get_tree().process_frame
	await board.get_tree().process_frame

	assert_true(st.phase != GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "放置营地卡后必须退出 AWAITING_CAMP_REWARD_TARGET")
	assert_equal(st.pending_camp_reward_card_id, -1, "放置营地卡后待放置卡牌 ID 必须清零")
	assert_false(banner.visible, "营地卡放置后顶部引导横幅 CampGuidanceBanner 必须立即隐藏")

	var any_camp_hl := false
	var any_legal_hl := false
	for r in range(board.field_slot_nodes.size()):
		for s in range(board.field_slot_nodes[r].size()):
			if board.field_slot_nodes[r][s].is_camp_highlight:
				any_camp_hl = true
			if board.field_slot_nodes[r][s].is_legal:
				any_legal_hl = true
	assert_false(any_camp_hl, "放置营地卡后全部场域槽位的 is_camp_highlight 必须彻底清零")
	assert_false(any_legal_hl, "放置营地卡后全部场域槽位的 is_legal 必须彻底清零")

	var final_view := r1s1.current_card_view as NumberCardView
	assert_not_null(final_view, "目标槽位 (1,1) 必须渲染出实体卡牌视图")
	assert_true(final_view.is_camp_reward, "目标槽位 (1,1) 卡牌视图必须开启 is_camp_reward")
	assert_equal(final_view.center_num_label.text, "⛺", "目标槽位 (1,1) 营地卡面必须显示 ⛺ 图标")
	assert_equal(st.field.get_row_camp_slot(1), 1, "核心场域模型必须记录中层行营地卡槽位为 1")

	await _unmount_board(board)
