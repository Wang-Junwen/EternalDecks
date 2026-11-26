# 缺陷防回归测试：Task #95 传牌耗心事件补发与 BoardView 心心缓存同步（修复骷髅回心播报与脉冲失效）
extends "res://tests/framework/test_case.gd"

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super("【BUG-95】传牌耗心事件广播与 BoardView 心心缓存同步修复骷髅回心播报")

func run_tests() -> void:
	await test_give_card_emits_resources_changed_and_skeleton_restores_heart_ui()
	await test_refresh_all_syncs_last_available_hearts_cache()

func _mount_board(engine: GameEngine) -> BoardView:
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.size = Vector2i(1920, 1080)
		tree.root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.setup(engine)
	board.refresh_all()
	if tree != null:
		await tree.process_frame
		await tree.process_frame
	return board

func _unmount_board(board: BoardView) -> void:
	if board == null or not is_instance_valid(board):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and board.get_parent() == tree.root:
		tree.root.remove_child(board)
	board.free()
	if tree != null:
		await tree.process_frame

func _inject_skeleton_card(state: GameState, seat_id: int, card_id: StringName) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = card_id
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = &"ABILITY_SKELETON"
	def.eternal_group = &"B"
	var inst := state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

func _make_left_click(pos: Vector2 = Vector2(10, 10)) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	return ev

func test_give_card_emits_resources_changed_and_skeleton_restores_heart_ui() -> void:
	print("  >>> 子测试 1: 满心挂载真实 BoardView -> 传牌耗心触发 resources_changed -> 骷髅回心播报与脉冲生效")
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR"), 9595)
	var state := engine.get_state()
	assert_equal(state.resources.available_hearts, 3, "开局应为满心 3/3")

	var board := await _mount_board(engine)
	assert_equal(board._last_available_hearts, 3, "初始 _last_available_hearts 缓存应为 3")

	# 监听 resources_changed 信号，验证传牌耗心必须正确广播资源变更事件
	var res_events: Array = []
	engine.get_events().resources_changed.connect(func(ah: int, sh: int, jw: int, stc: int):
		res_events.append([ah, sh, jw, stc])
	)

	var from_seat := state.current_seat_id
	var to_seat := (from_seat + 1) % state.players.size()
	var give_cid: int = state.get_player(from_seat).hand[0]
	var give_res := engine.execute_command(GiveCardCommand.new(from_seat, to_seat, give_cid))
	assert_true(give_res.is_valid, "满心执行 GiveCardCommand 传牌应成功")
	assert_equal(state.resources.available_hearts, 2, "传牌消耗 1 颗心心后可用心心应为 2")
	assert_equal(res_events.size(), 1, "GiveCardCommand 消耗心心后必须发射 1 次 resources_changed 事件")
	if res_events.size() == 1:
		assert_equal(res_events[0][0], 2, "resources_changed 事件载荷中 available_hearts 应为 2")
		assert_equal(res_events[0][1], 1, "resources_changed 事件载荷中 spent_hearts 应为 1")
	assert_equal(board._last_available_hearts, 2, "传牌耗心后 BoardView._last_available_hearts 必须同步更新为 2")

	# 轮转到下一席位，注入并点击打出骷髅 ABILITY_SKELETON 恢复至 3 颗心心
	var next_seat := state.current_seat_id
	var sk_card := _inject_skeleton_card(state, next_seat, &"BUG95_SKELETON")
	board.refresh_all()
	await board.get_tree().process_frame

	res_events.clear()
	board.hand_card_nodes[sk_card.instance_id].gui_input.emit(_make_left_click())
	await board.get_tree().process_frame
	board.vortex_slot.gui_input.emit(_make_left_click())
	await board.get_tree().process_frame

	assert_equal(state.resources.available_hearts, 3, "打出骷髅后可用心心应恢复至 3/3")
	assert_equal(res_events.size(), 1, "骷髅回心应发射 1 次 resources_changed 事件")
	assert_equal(board._last_available_hearts, 3, "骷髅回心后 _last_available_hearts 应同步更新为 3")

	var feedback_text := board.rule_explanation_label.text
	assert_false(feedback_text.contains("心心已满，未产生恢复效果"), "非满心打骷髅绝不能误报为心心已满空放: %s" % feedback_text)
	assert_true(feedback_text.contains("恢复 1 颗心心") or feedback_text.contains("心心恢复成功"), "右侧反馈栏必须播报骷髅回心成功: %s" % feedback_text)

	await _unmount_board(board)

func test_refresh_all_syncs_last_available_hearts_cache() -> void:
	print("  >>> 子测试 2: refresh_all() 必须同步 _last_available_hearts 缓存以防外部耗心后状态漂移")
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR"), 9596)
	var state := engine.get_state()
	var board := await _mount_board(engine)

	# 模拟外部逻辑直接消耗 1 颗心心并调用 refresh_all() 刷新视图
	assert_true(state.resources.spend_heart(1), "前置消耗 1 颗心心")
	board.refresh_all()
	assert_equal(board._last_available_hearts, 2, "refresh_all() 必须同步刷新 _last_available_hearts 为当前可用心心数 2")

	# 随后在当前行动席位打出骷髅恢复心心，仍应精准触发回心成功播报
	var sk_card := _inject_skeleton_card(state, state.current_seat_id, &"BUG95_SKELETON_SYNC")
	board.refresh_all()
	await board.get_tree().process_frame

	board.hand_card_nodes[sk_card.instance_id].gui_input.emit(_make_left_click())
	await board.get_tree().process_frame
	board.vortex_slot.gui_input.emit(_make_left_click())
	await board.get_tree().process_frame

	var feedback_text := board.rule_explanation_label.text
	assert_false(feedback_text.contains("心心已满，未产生恢复效果"), "refresh_all 同步缓存后骷髅回心不得误报空放: %s" % feedback_text)
	assert_true(feedback_text.contains("恢复 1 颗心心") or feedback_text.contains("心心恢复成功"), "refresh_all 同步缓存后应正常播报回心成功: %s" % feedback_text)

	await _unmount_board(board)
