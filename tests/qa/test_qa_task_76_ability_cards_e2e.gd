# tests/qa/test_qa_task_76_ability_cards_e2e.gd
# Task #76 独立 QA 端到端黑盒验收：
# 覆盖女巫(选配方+选神明)、克拉肯(从河流选2张)、米诺陶(场上置换)、美杜莎(漩涡选R牌)完整交互流程
class_name TestQATask76AbilityCardsE2E
extends TestCase

func get_suite_name() -> String:
	return "【QA 独立验收 #76】女巫/克拉肯/米诺陶/美杜莎能力卡多步交互全链路测试"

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

func _make_num_def(num: int, col: CardDefinition.CardColor) -> CardDefinition:
	var d := CardDefinition.new()
	d.card_id = StringName("TEST_NUM_%d_%d" % [num, col])
	d.card_type = CardDefinition.CardType.NUMBER
	d.number_value = num
	d.primary_color = col
	return d

func _make_rare_def() -> CardDefinition:
	var d := CardDefinition.new()
	d.card_id = &"TEST_RARE_WILD"
	d.card_type = CardDefinition.CardType.RARE
	return d

func _create_ability_card(st: GameState, seat: int, ab_id: StringName, name_str: String) -> CardInstance:
	var d := CardDefinition.new()
	d.card_id = StringName("CARD_" + String(ab_id))
	d.card_type = CardDefinition.CardType.ABILITY
	d.ability_id = ab_id
	d.eternal_group = &"C" if (ab_id == &"ABILITY_KRAKEN" or ab_id == &"ABILITY_MINOTAUR" or ab_id == &"ABILITY_MEDUSA") else &"B"
	d.description = name_str
	var inst := st.create_card_instance(d, seat)
	CardZones.move_card(st, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat})
	return inst

func run() -> void:
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var st := engine.get_state()
	await _mount_board(board)
	board.setup(engine)
	var seat := st.current_seat_id

	print("  >>> [QA-76-01] 女巫能力卡：打入漩涡后禁止随机结算，必须由玩家选配方 1~7 并选神殿目标")
	st.revival_shrine = [&"ET_PHOENIX", &"ET_MERMAID"]
	st.eternals[&"ET_PHOENIX"].status = EternalState.Status.REVIVED
	st.eternals[&"ET_MERMAID"].status = EternalState.Status.REVIVED
	board.revival_area.refresh_view()

	var witch := _create_ability_card(st, seat, &"ABILITY_WITCH", "女巫")
	board.refresh_all()
	board.state_machine.on_hand_card_clicked(witch.instance_id)
	board.vortex_slot.slot_clicked.emit(witch.instance_id)
	await board.get_tree().process_frame

	assert_equal(board.state_machine.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "女巫打入漩涡后必须停留在目标选择模式，严禁跳过玩家操作")
	assert_equal(st.current_seat_id, seat, "未选配方与目标前绝不可切到下一位玩家")

	# 尝试选配方 8 必须被拒斥
	board.recipe_buttons[RuleEngine.RECIPE_8].emit_signal("pressed")
	assert_equal(board.state_machine.pending_ability_recipe, &"", "女巫不得选用配方 8")

	# 选配方 3 并点选第 2 位神明 (美人鱼)
	board.recipe_buttons[RuleEngine.RECIPE_3].emit_signal("pressed")
	assert_equal(board.state_machine.pending_ability_recipe, RuleEngine.RECIPE_3, "配方 3 必须被选中")
	board.revival_area.shrine_slot_selected.emit(1, &"ET_MERMAID")
	await board.get_tree().process_frame

	assert_equal(st.eternals[&"ET_MERMAID"].status, EternalState.Status.PURIFIED, "指定的美人鱼必须被净化解咒")
	assert_equal(st.eternals[&"ET_PHOENIX"].status, EternalState.Status.REVIVED, "未选中的凤凰必须依然保持诅咒态")
	assert_true(st.is_recipe_used(RuleEngine.RECIPE_3), "配方 3 必须被消耗")
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "女巫结算后必须回到 IDLE")

	print("  >>> [QA-76-02] 克拉肯能力卡：打入漩涡后禁止随机给牌，必须由玩家从河流点选 2 张")
	seat = st.current_seat_id
	st.river_cards.clear()
	var r0 := st.create_card_instance(_make_num_def(2, CardDefinition.CardColor.RED), -1)
	var r1 := st.create_card_instance(_make_num_def(5, CardDefinition.CardColor.BLUE), -1)
	var r2 := st.create_card_instance(_make_num_def(8, CardDefinition.CardColor.GREEN), -1)
	CardZones.move_card(st, r0.instance_id, CardInstance.Zone.RIVER)
	CardZones.move_card(st, r1.instance_id, CardInstance.Zone.RIVER)
	CardZones.move_card(st, r2.instance_id, CardInstance.Zone.RIVER)

	var kraken := _create_ability_card(st, seat, &"ABILITY_KRAKEN", "克拉肯")
	board.refresh_all()
	board.state_machine.on_hand_card_clicked(kraken.instance_id)
	board.vortex_slot.slot_clicked.emit(kraken.instance_id)
	await board.get_tree().process_frame

	assert_equal(board.state_machine.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "克拉肯打入漩涡后必须等待玩家在河流选牌")
	assert_true(board.river_slot_nodes[0].is_legal, "河流槽 0 必须高亮可选")
	assert_true(board.river_slot_nodes[1].is_legal, "河流槽 1 必须高亮可选")
	assert_true(board.river_slot_nodes[2].is_legal, "河流槽 2 必须高亮可选")

	# 玩家点选第 2 张 (r1) 和第 3 张 (r2)
	board.river_slot_nodes[1].slot_clicked.emit(-1, 1, true)
	assert_equal(board.state_machine.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "只选 1 张时必须继续等待选第 2 张")
	board.river_slot_nodes[2].slot_clicked.emit(-1, 2, true)
	await board.get_tree().process_frame

	var p_kraken := st.get_player(seat)
	assert_true(p_kraken.has_card_in_hand(r1.instance_id), "手牌必须精准获得玩家选中的第 2 张河流牌")
	assert_true(p_kraken.has_card_in_hand(r2.instance_id), "手牌必须精准获得玩家选中的第 3 张河流牌")
	assert_true(st.river_cards.has(r0.instance_id), "未选中的第 1 张河流牌必须留在河流中")

	print("  >>> [QA-76-03] 米诺陶能力卡：选中时场上已有数字卡槽必须高亮并支持点击/拖放置换")
	seat = st.current_seat_id
	var target_num := st.create_card_instance(_make_num_def(4, CardDefinition.CardColor.YELLOW), -1)
	CardZones.move_card(st, target_num.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	var minotaur := _create_ability_card(st, seat, &"ABILITY_MINOTAUR", "米诺陶")
	board.refresh_all()

	board.state_machine.on_hand_card_clicked(minotaur.instance_id)
	await board.get_tree().process_frame

	var slot_00: CardSlot = board.field_slot_nodes[0][0]
	assert_true(slot_00.is_occupied(), "目标槽位已被数字卡占用")
	assert_true(slot_00.is_legal, "选中米诺陶后，已占用的非营地卡槽必须被高亮激活！")
	assert_true(slot_00._can_drop_data(Vector2.ZERO, {"type": "card", "card_id": minotaur.instance_id}), "已占用槽位必须允许米诺陶能力卡拖放置换！")

	slot_00.slot_clicked.emit(0, 0, false)
	await board.get_tree().process_frame

	assert_equal(st.field.get_card_at(0, 0), minotaur.instance_id, "置换后米诺陶必须留在场上 (0, 0)")
	assert_true(minotaur.is_rare_wild(), "留场的米诺陶必须被视为万能 R 牌")
	assert_true(st.get_player(seat).has_card_in_hand(target_num.instance_id), "被置换的场上原数字卡必须回到玩家手中")

	print("  >>> [QA-76-04] 美杜莎能力卡：打开漩涡视窗由玩家点选稀有 R 牌放回河流")
	seat = st.current_seat_id
	var rare_vortex := st.create_card_instance(_make_rare_def(), -1)
	CardZones.move_card(st, rare_vortex.instance_id, CardInstance.Zone.VORTEX)
	var medusa := _create_ability_card(st, seat, &"ABILITY_MEDUSA", "美杜莎")
	board.refresh_all()

	board.state_machine.on_hand_card_clicked(medusa.instance_id)
	board.vortex_slot.slot_clicked.emit(medusa.instance_id)
	await board.get_tree().process_frame

	assert_not_null(board.vortex_inspect_dialog, "美杜莎触发时必须弹出漩涡检视视窗")
	assert_true(board.vortex_inspect_dialog.visible, "漩涡检视视窗必须可见")
	board.vortex_inspect_dialog.card_selected.emit(rare_vortex.instance_id)
	await board.get_tree().process_frame

	assert_true(st.river_rare_deck.has(rare_vortex.instance_id), "被美杜莎选中的 R 牌必须已回到河流 R 牌奖励堆 (river_rare_deck)")
	assert_false(st.vortex_cards.has(rare_vortex.instance_id), "被美杜莎选中的 R 牌必须已离开弃牌漩涡")
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "美杜莎结算后必须回到 IDLE")

	await _unmount_board(board)
