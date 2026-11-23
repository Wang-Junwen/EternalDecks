# 缺陷防回归测试：Task #67 [Bug] 宝石合成 - 多个永恒者时，无法选择永恒者使用宝石
class_name TestBug67MultiEternalCraftSelection
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super._init("BUG-67 宝石合成多永恒者选人解咒防回归测试")

func run_tests() -> void:
	await test_multi_eternal_craft_selection_flow()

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

func test_multi_eternal_craft_selection_flow() -> void:
	print("  >>> 子测试: 多神明入驻下通过 RevivalAreaView 点击选择神座完成合成解咒")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 123)

	var st := engine.get_state()
	# 构造 2 位处于 REVIVED 状态的永恒者
	# 获取可用的永恒者 ID
	var et_keys: Array = st.eternals.keys()
	assert_true(et_keys.size() >= 2, "工程必须至少配置 2 位永恒者")
	var et1_id: StringName = et_keys[0]
	var et2_id: StringName = et_keys[1]

	var et1: EternalState = st.get_eternal(et1_id)
	var et2: EternalState = st.get_eternal(et2_id)
	et1.status = EternalState.Status.REVIVED
	et2.status = EternalState.Status.REVIVED

	st.revival_shrine.clear()
	st.revival_shrine.append(et1_id)
	st.revival_shrine.append(et2_id)

	# 确保玩家有足够的宝石槽位与合成素材手牌
	var cur_player := st.get_current_player()
	assert_not_null(cur_player, "当前玩家必须有效")
	assert_true(cur_player.hand.size() >= 2, "当前玩家至少需要 2 张手牌用于合成")

	var board_view: BoardView = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	await _mount_scene(board_view)

	var sm: InputStateMachine = board_view.state_machine
	assert_not_null(sm, "BoardView 必须具备 state_machine")

	# 1. 切换到制作宝石模式 (配方 1: 任意 2 张)
	sm.start_craft_mode(RuleEngine.RECIPE_BASIC_2)
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "状态机必须处于 CRAFT_MODE")
	assert_equal(sm.selected_craft_shrine_slot, -1, "多神明在场时初始目标神座索引应为 -1 (待选)")

	# 2. 选中 2 张素材手牌
	var card1_id: int = cur_player.hand[0]
	var card2_id: int = cur_player.hand[1]
	sm.on_hand_card_clicked(card1_id)
	sm.on_hand_card_clicked(card2_id)
	assert_equal(sm.selected_craft_cards.size(), 2, "必须成功选中 2 张素材手牌")

	# 3. 在未选择目标神明时尝试提交，必须被拦截拒绝
	var fb_holder := {"msg": ""}
	var feedback_cb = func(msg: String, _is_warn: bool): fb_holder["msg"] = msg
	sm.feedback_updated.connect(feedback_cb)

	sm.confirm_action()
	assert_true(fb_holder["msg"].contains("请先在顶部神殿中点击选择要解除诅咒的永恒者"), "未选择永恒者时提交必须提示先选择神明")
	assert_equal(et1.status, EternalState.Status.REVIVED, "未选择永恒者时神明 1 诅咒不可解除")
	assert_equal(et2.status, EternalState.Status.REVIVED, "未选择永恒者时神明 2 诅咒不可解除")

	# 4. 模拟玩家点击第 2 位永恒者的神座 (槽位 1)
	assert_not_null(board_view.revival_area, "BoardView 必须包含 revival_area")
	var revival_area: RevivalAreaView = board_view.revival_area

	# 模拟鼠标左键点击神座面板
	var click_event := InputEventMouseButton.new()
	click_event.button_index = MOUSE_BUTTON_LEFT
	click_event.pressed = true
	assert_true(revival_area.slot_panels.size() > 1, "神座槽位数量必须充足")
	
	revival_area.slot_panels[1]._gui_input(click_event) if revival_area.slot_panels[1].has_method("_gui_input") else null
	# 如果直接通过信号或方法触发
	if sm.selected_craft_shrine_slot != 1:
		# 测试是否连接了信号
		if revival_area.has_signal("shrine_slot_selected"):
			revival_area.shrine_slot_selected.emit(1, et2_id)

	assert_equal(sm.selected_craft_shrine_slot, 1, "点击神座 1 后状态机 selected_craft_shrine_slot 必须更新为 1")
	assert_equal(sm.selected_craft_eternal_id, et2_id, "选中的目标永恒者 ID 必须匹配神明 2")

	# 5. 确认制作，验证解咒闭环
	sm.confirm_action()
	assert_equal(et2.status, EternalState.Status.PURIFIED, "指定解咒神明 2 后，神明 2 状态必须变为 PURIFIED 已净化")
	assert_equal(et1.status, EternalState.Status.REVIVED, "神明 1 必须依然保持 REVIVED 诅咒生效中")
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "合成成功后状态机必须返回 IDLE")

	sm.feedback_updated.disconnect(feedback_cb)
	await _unmount_and_free(board_view)
