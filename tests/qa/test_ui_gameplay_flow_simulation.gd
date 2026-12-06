# 端到端 UI 真实交互游戏流程模拟测试套件 (End-to-End UI Gameplay Flow Simulation)
# 针对真实玩家游玩全生命周期：UI 按钮点击、状态机流转、生成宝石、卡牌放置、团队传牌、河流满溢与多回合对局模拟
# 彻底杜绝无 UI 的假阳性，真实入树挂载并驱动引擎生命周期帧
extends "res://tests/framework/test_case.gd"

func _init() -> void:
	super("端到端 UI 真实交互游戏流程模拟测试")

func run_tests() -> void:
	print("=================================================================")
	print("【端到端 UI 真实交互游戏流程模拟测试套件】")
	print("=================================================================")
	await test_ui_craft_jewel_end_to_end_flow()
	await test_ui_play_card_and_clear_row_flow()
	await test_ui_give_card_end_to_end_flow()
	await test_ui_multiplayer_preselected_give_dialog_flow()
	await test_ui_multi_turn_gameplay_simulation()

# 辅助夹具：将节点真实挂载到全局 SceneTree，并驱动至少一帧 process_frame 触发 _ready
func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame
	return node

# 辅助夹具：安全卸载并释放节点，等待一帧垃圾回收
func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.queue_free()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame

# ==============================================================================
# 1. 模拟真实游玩：端到端点击 UI 按钮生成宝石与供奉解咒全流程 (专项修复防倒退测试)
# ==============================================================================
func test_ui_craft_jewel_end_to_end_flow() -> void:
	print("  >>> 仿真 1: 真实 UI 按钮点击生成宝石与供奉解咒全流程 (防闪退崩溃)")

	var board_scene = load("res://scenes/board/BoardView.tscn")
	assert_not_null(board_scene, "BoardView.tscn 必须成功加载")
	var board: BoardView = board_scene.instantiate()
	await _mount_scene(board)

	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 42)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame

	var st := engine.get_state()
	# 初始复苏一位永恒者到神殿 (凤凰入驻神座 0)
	var phoenix: EternalState = st.get_eternal(&"ET_PHOENIX")
	phoenix.revive_into_shrine(0)
	st.revival_shrine.append(&"ET_PHOENIX")
	board.refresh_all()
	await tree.process_frame

	assert_true(st.has_unpurified_eternal(), "神殿中必须存在待解咒神明")
	assert_equal(phoenix.status, EternalState.Status.REVIVED, "凤凰初始应为激活生效态")

	# 1. 玩家点击左侧工坊的配方 1 按钮
	print("    [UI] 玩家点击配方 1 按钮...")
	var btn_r1: Button = board.recipe_buttons[RuleEngine.RECIPE_1]
	assert_not_null(btn_r1, "配方 1 按钮必须有效存在")
	assert_false(btn_r1.disabled, "神殿有待解咒神明时，配方 1 按钮必须处于可用状态")
	btn_r1.emit_signal("pressed")
	await tree.process_frame

	# 验证状态机平滑进入 CRAFT_MODE
	assert_equal(board.state_machine.current_state, InputStateMachine.State.CRAFT_MODE, "点击配方后状态机必须处于 CRAFT_MODE")
	assert_equal(board.state_machine.selected_craft_recipe, RuleEngine.RECIPE_1, "选中配方应为 RECIPE_1")

	# 2. 玩家在手牌中点击挑选 2 张材料卡牌
	print("    [UI] 玩家点击选择 2 张素材手牌...")
	var p0 := st.get_player(0)
	assert_true(p0.hand.size() >= 2, "玩家 0 初始必须拥有至少 2 张手牌")
	var card_a := p0.hand[0]
	var card_b := p0.hand[1]

	# 模拟点击手牌
	board.state_machine.on_hand_card_clicked(card_a)
	assert_equal(board.state_machine.selected_craft_cards.size(), 1, "选中 1 张素材卡")
	board.state_machine.on_hand_card_clicked(card_b)
	assert_equal(board.state_machine.selected_craft_cards.size(), 2, "选中 2 张素材卡")

	# 3. 真实触发点击下方【确认合成】按钮 (此前导致闪退崩溃的核心命案现场)
	print("    [UI] 玩家点击【确认合成】按钮 (btn_confirm_craft)...")
	var btn_confirm := board.btn_confirm_craft
	assert_not_null(btn_confirm, "确认合成按钮必须有效存在")

	# 捕获 action_executed 信号 (使用字典引用避免 GDScript 4 闭包值拷贝)
	var tracker := {"called": false, "valid": false}
	var on_action = func(_cmd, res):
		tracker["called"] = true
		tracker["valid"] = res.is_valid
	board.state_machine.action_executed.connect(on_action)

	# 触发真实点击信号
	btn_confirm.emit_signal("pressed")
	await tree.process_frame
	await tree.process_frame

	# 核心断言：必须顺利执行，绝对不可抛出 Nonexistent function 'confirm_action' 崩溃！
	assert_true(tracker["called"], "action_executed 信号必须被成功发射")
	assert_true(tracker["valid"], "合成宝石命令必须成功执行通过")
	assert_equal(phoenix.status, EternalState.Status.PURIFIED, "凤凰神明必须被宝石供奉解咒成功！")
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "合成完成后状态机必须自动恢复至 IDLE")
	assert_true(st.is_recipe_used(RuleEngine.RECIPE_1), "配方 1 必须标记为已使用")
	assert_true(btn_r1.disabled, "已使用的配方 1 按钮在 UI 上必须被自动置灰禁用")

	# 验证素材手牌被打入河流
	assert_true(st.river_cards.has(card_a) or st.vortex_cards.has(card_a), "素材卡 A 必须进入河流或漩涡")
	assert_true(st.river_cards.has(card_b) or st.vortex_cards.has(card_b), "素材卡 B 必须进入河流或漩涡")

	await _unmount_and_free(board)

# ==============================================================================
# 2. 模拟真实游玩：端到端卡牌放置、打满 4 张清行与动态插槽扩容
# ==============================================================================
func test_ui_play_card_and_clear_row_flow() -> void:
	print("  >>> 仿真 2: 真实 UI 点击出牌、打满 4 张清行与插槽动态扩容")

	var board_scene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	await _mount_scene(board)

	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 100)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame

	var st := engine.get_state()
	var p0 := st.get_player(0)

	# 1. 玩家点击手牌，触发 PLAY_MODE
	var hand_card_id := p0.hand[0]
	board.state_machine.on_hand_card_clicked(hand_card_id)
	assert_equal(board.state_machine.current_state, InputStateMachine.State.PLAY_MODE, "点击手牌必须进入 PLAY_MODE")
	assert_equal(board.state_machine.selected_hand_card_id, hand_card_id, "选中手牌 ID 正确")

	# 2. 验证场域卡槽高亮与真实插槽点击
	var row_0_slot_0: CardSlot = board.field_slot_nodes[0][0]
	assert_not_null(row_0_slot_0, "山脉行 Slot 0 必须存在")

	# 模拟点击该卡槽落牌
	row_0_slot_0.emit_signal("slot_clicked", 0, 0, false)
	await tree.process_frame

	# 验证卡牌打出成功，回到 IDLE
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "打牌完成后回到 IDLE")

	# 3. 模拟填满山脉行第 4 张卡牌触发清行
	for s in range(4):
		var sim_def := CardDefinition.new()
		sim_def.card_id = StringName("SIM_FILL_CARD_%d" % s)
		sim_def.primary_color = CardDefinition.CardColor.RED
		sim_def.number_value = s + 1
		var sim_inst := st.create_card_instance(sim_def, -1)
		st.field.set_card_at(0, s, sim_inst.instance_id)

	# 驱动清行与永恒者复苏扩容结算
	var et_id: StringName = st.row_eternal_stacks[0][0] if not st.row_eternal_stacks[0].is_empty() else &""
	if et_id != &"":
		ActionResolver.perform_eternal_revival(st, 0, et_id, 0, engine.events)
	board.refresh_all()
	await tree.process_frame

	# 验证清行后山脉行卡槽扩容至 5 个
	assert_equal(st.field.get_row_laps(0), 1, "山脉行圈数应为 1")
	assert_equal(board.field_slot_nodes[0].size(), 5, "清行第 1 回后山脉行必须动态扩容至 5 个卡槽！")

	await _unmount_and_free(board)

# ==============================================================================
# 3. 模拟真实游玩：端到端团队传牌行动与心心翻面扣除
# ==============================================================================
func test_ui_give_card_end_to_end_flow() -> void:
	print("  >>> 仿真 3: 真实 UI 点击传牌模式与 btn_confirm_give 信号全链路")

	var board_scene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	await _mount_scene(board)

	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 200)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame

	var st := engine.get_state()
	var init_hearts: int = st.resources.available_hearts
	assert_true(init_hearts > 0, "初始可用心心必须大于 0")

	# 1. 玩家点击右侧行动面板的【传牌】按钮 (btn_mode_give)
	print("    [UI] 玩家点击右侧【传牌】模式按钮...")
	var btn_give_mode := board.btn_mode_give
	assert_not_null(btn_give_mode, "传牌模式按钮必须存在")
	btn_give_mode.emit_signal("pressed")
	await tree.process_frame

	assert_equal(board.state_machine.current_state, InputStateMachine.State.GIVE_MODE, "必须进入 GIVE_MODE")

	# 2. 玩家在手牌中选中一张牌，并选择目标魔像席位 1 (Golem Beta)
	var p0 := st.get_player(0)
	var card_to_give := p0.hand[0]
	board.state_machine.on_hand_card_clicked(card_to_give)
	board.state_machine.set_give_target_seat(1)

	# 3. 玩家点击传牌确认按钮 (btn_confirm_give)
	print("    [UI] 玩家点击【确认传牌】按钮 (btn_confirm_give)...")
	var btn_confirm_give := board.btn_confirm_give
	assert_not_null(btn_confirm_give, "确认传牌按钮必须存在")

	btn_confirm_give.emit_signal("pressed")
	await tree.process_frame
	await tree.process_frame

	# 核心断言：心心扣减 1 颗，卡牌转移给目标席位，状态机恢复 IDLE
	assert_equal(st.resources.available_hearts, init_hearts - 1, "传牌后可用心心必须减少 1 颗")
	var p1 := st.get_player(1)
	assert_true(p1.hand.has(card_to_give), "目标席位 1 必须成功接收被传递的卡牌")
	assert_false(p0.hand.has(card_to_give), "发送席位 0 的手牌中该卡牌必须已移出")
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "传牌成功后回到 IDLE")

	await _unmount_and_free(board)

# ==============================================================================
# 4. 连续多回合全 UI 交互驱动模拟对局 (Multi-Turn Simulation)
# ==============================================================================
func test_ui_multi_turn_gameplay_simulation() -> void:
	print("  >>> 仿真 4: 连续多回合真实 UI 与状态机联动模拟对局")

	var board_scene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	await _mount_scene(board)

	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 333)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame

	var st := engine.get_state()
	var simulated_turns: int = 0
	var max_simulated_turns: int = 15

	while not st.is_game_over and simulated_turns < max_simulated_turns:
		simulated_turns += 1
		var cur_p := st.get_current_player()
		assert_not_null(cur_p, "当前行动席位玩家不应为空")

		# 获取当前合法行动
		var legal_actions := engine.get_legal_actions()
		if legal_actions.is_empty():
			break

		# 优先执行出牌或制宝
		var chosen_action = legal_actions[0]
		if chosen_action is PlayCardCommand:
			var play_cmd: PlayCardCommand = chosen_action as PlayCardCommand
			board.state_machine.on_hand_card_clicked(play_cmd.card_instance_id)
			if play_cmd.destination == PlayCardCommand.DestinationType.FIELD:
				var r := play_cmd.field_row
				var s := play_cmd.field_slot
				if r < board.field_slot_nodes.size() and s < board.field_slot_nodes[r].size():
					board.field_slot_nodes[r][s].emit_signal("slot_clicked", r, s, false)
			else:
				# 打入河流
				if not board.river_slot_nodes.is_empty():
					board.river_slot_nodes[0].emit_signal("slot_clicked", -1, 0, true)
		elif chosen_action is CraftJewelCommand:
			var craft_cmd: CraftJewelCommand = chosen_action as CraftJewelCommand
			board.state_machine.start_craft_mode(craft_cmd.recipe_id)
			for cid in craft_cmd.ingredient_card_ids:
				board.state_machine.on_hand_card_clicked(cid)
			board.state_machine.select_craft_target_eternal(craft_cmd.target_shrine_slot, craft_cmd.chosen_eternal_id)
			board.btn_confirm_craft.emit_signal("pressed")
		elif chosen_action is GiveCardCommand:
			var give_cmd: GiveCardCommand = chosen_action as GiveCardCommand
			board.state_machine.start_give_mode()
			board.state_machine.on_hand_card_clicked(give_cmd.card_instance_id)
			board.state_machine.set_give_target_seat(give_cmd.to_seat_id)
			board.btn_confirm_give.emit_signal("pressed")

		await tree.process_frame

		# 验证每一步状态机与 UI 均保持健康稳定，无不变量崩溃
		var inv := st.verify_state_invariants()
		assert_true(inv.is_valid, "步数 %d: 状态不变量保持正常" % simulated_turns)

	print("    [INFO] UI 交互多回合对局模拟顺利完成 %d 回合，全程 0 崩溃！" % simulated_turns)
	await _unmount_and_free(board)

# ------------------------------------------------------------------------------
# 仿真 5: 多人合作模式先选手牌再点传牌按钮 -> GiveTargetDialog 弹窗选人完成传牌
# ------------------------------------------------------------------------------
func test_ui_multiplayer_preselected_give_dialog_flow() -> void:
	print("  >>> 仿真 5: 多人合作模式先选牌再点传牌弹窗闭环 (防 GiveTargetDialog 崩溃回归)")
	var engine := GameEngine.new()
	var st := engine.initialize_stage_a(StageRunConfig.create_multiplayer(3), 54321)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var p0 := st.get_current_player()
	var card_to_give: int = p0.hand[0]
	var hearts_before: int = st.resources.available_hearts

	# 1. 先点选手牌，再点击传牌模式按钮（触发 GiveTargetDialog.open_dialog 带 selected_card_id 分支）
	board.state_machine.on_hand_card_clicked(card_to_give)
	board.input_router.on_btn_give_pressed()

	var dlg: GiveTargetDialog = board.seat_presenter._give_target_dialog
	assert_not_null(dlg, "多人模式下先选牌再点传牌必须生成 GiveTargetDialog")
	assert_true(dlg.visible, "GiveTargetDialog 必须弹出")
	assert_true(dlg._seats_box.get_child_count() > 0, "弹窗中必须列出可选队友")

	var target_sp := dlg._seats_box.get_child(0).get_child(0) as PlayerSeatPanel
	var target_sid := target_sp.seat_id
	var target_hand_before := st.get_player(target_sid).hand.size()

	target_sp.seat_clicked.emit(target_sid)
	assert_false(dlg.visible, "选中队友后弹窗必须关闭")
	assert_equal(st.resources.available_hearts, hearts_before - 1, "传牌后心心必须 -1")
	assert_equal(st.get_player(target_sid).hand.size(), target_hand_before + 1, "目标魔像手牌必须 +1")
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "传牌完成后必须回到 IDLE")

	await _unmount_and_free(board)
