# 缺陷防回归测试：Task #115 【bug】场地UI-封死后又变亮
# 验证场地某行第 4 轮封门后（含跨回合推进、营地奖励待放阶段、点击选牌、拖拽 _get_drag_data、模式切换），
# 已封锁行的 CardSlot 始终维持暗灰半透明 Color(0.45, 0.45, 0.45, 0.6)、MOUSE_FILTER_IGNORE 与 is_legal = false，不被任何刷新或高亮冲刷点亮
class_name TestBug115SealedRowBrightness
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PlayCardCommand := preload("res://scripts/core/commands/PlayCardCommand.gd")
const PlayCampRewardCommand := preload("res://scripts/core/commands/PlayCampRewardCommand.gd")

const SEALED_MODULATE := Color(0.45, 0.45, 0.45, 0.6)

func _init() -> void:
	super._init("BUG-115 场地UI封死行跨回合选牌/拖拽/营地引导防变亮回归测试")

func run_tests() -> void:
	await test_sealed_cave_row_stays_dim_across_turns_and_interactions()
	await test_sealed_mountain_row_stays_dim_in_camp_reward_and_next_turn()
	await test_card_slot_sealed_state_guards_and_unseal()

func _create_board_env(seed_val: int) -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var sync_ctrl := PresentationSyncController.new()
	sync_ctrl.name = "TestPresentationSyncController"
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	if tree != null and tree.root != null:
		tree.root.add_child(sync_ctrl)
		tree.root.add_child(board)
		await tree.process_frame

	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	var cfg := StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR", seed_val)
	engine.initialize_stage_a(cfg, seed_val)

	board.setup(engine)
	sync_ctrl.setup(engine, board.state_machine)
	board.set_presentation_sync_controller(sync_ctrl)
	board.refresh_all()
	if tree != null:
		await tree.process_frame

	return {
		"engine": engine,
		"board": board,
		"sync": sync_ctrl
	}

func _cleanup_board_env(env: Dictionary) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var board: BoardView = env.get("board")
	var sync_ctrl: PresentationSyncController = env.get("sync")
	if sync_ctrl != null and is_instance_valid(sync_ctrl):
		sync_ctrl.force_flush()
		sync_ctrl.setup(null, null)
		if sync_ctrl.get_parent():
			sync_ctrl.get_parent().remove_child(sync_ctrl)
		sync_ctrl.free()
	if board != null and is_instance_valid(board):
		if board.get_parent():
			board.get_parent().remove_child(board)
		board.free()
	if tree != null:
		await tree.process_frame

func _create_number_card(
	state: GameState,
	seat_id: int,
	card_id: StringName,
	num: int,
	col: CardDefinition.CardColor
) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = card_id
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	def.card_type = CardDefinition.CardType.NUMBER
	var inst := state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

func _clear_row_curses_for_deterministic_setup(st: GameState) -> void:
	for et_id in st.eternals:
		var et: EternalState = st.eternals[et_id]
		if et != null:
			et.status = EternalState.Status.UNREVIVED

func _get_first_interactive_hand_card(board: BoardView, st: GameState) -> Control:
	var active_seat := st.current_seat_id
	var player := st.get_player(active_seat)
	if player != null:
		for cid in player.hand:
			if board.hand_card_nodes.has(cid):
				return board.hand_card_nodes[cid] as Control
	for cid in board.hand_card_nodes:
		var cv := board.hand_card_nodes[cid] as Control
		if cv != null and is_instance_valid(cv):
			return cv
	return null

func _assert_row_sealed_visuals(board: BoardView, row: int, phase_tag: String) -> void:
	assert_true(row >= 0 and row < board.field_slot_nodes.size(), "[%s] 行索引有效: %d" % [phase_tag, row])
	for s in range(board.field_slot_nodes[row].size()):
		var slot: CardSlot = board.field_slot_nodes[row][s]
		assert_true(slot.is_sealed, "[%s] Row %d Slot %d 必须保持 is_sealed == true" % [phase_tag, row, s])
		assert_true(slot.modulate.is_equal_approx(SEALED_MODULATE), "[%s] Row %d Slot %d modulate 必须保持暗灰 %s，实际: %s" % [phase_tag, row, s, str(SEALED_MODULATE), str(slot.modulate)])
		assert_equal(slot.mouse_filter, Control.MOUSE_FILTER_IGNORE, "[%s] Row %d Slot %d mouse_filter 必须为 MOUSE_FILTER_IGNORE" % [phase_tag, row, s])
		assert_false(slot.is_legal, "[%s] Row %d Slot %d is_legal 必须为 false" % [phase_tag, row, s])
		assert_false(slot.is_camp_highlight, "[%s] Row %d Slot %d is_camp_highlight 必须为 false" % [phase_tag, row, s])

func test_sealed_cave_row_stays_dim_across_turns_and_interactions() -> void:
	print("  >>> 子测试 1: 洞穴行第 4 轮封门后，跨回合点击选牌 / _get_drag_data 拖拽 / 取消 / 模式切换均保持暗灰")
	var env := await _create_board_env(11501)
	var engine: GameEngine = env["engine"]
	var board: BoardView = env["board"]
	var tree := Engine.get_main_loop() as SceneTree
	var st := engine.get_state()

	_clear_row_curses_for_deterministic_setup(st)

	# 配置 Row 1 (洞穴，严格递减) 为第 4 轮待封门状态 (6 格容量，已放 5 张，第 6 张封门)
	var row := FieldState.ROW_CAVE
	st.row_eternal_stacks[row].clear()
	st.field.row_laps[row] = 3
	st.field.row_capacities[row] = FieldState.MAX_SLOTS_PER_ROW

	var seat_id := st.current_seat_id
	var nums := [9, 8, 7, 6, 5]
	var cols := [
		CardDefinition.CardColor.RED,
		CardDefinition.CardColor.BLUE,
		CardDefinition.CardColor.GREEN,
		CardDefinition.CardColor.YELLOW,
		CardDefinition.CardColor.RED
	]
	for s in range(5):
		var c := _create_number_card(st, seat_id, StringName("CAVE_%d" % s), nums[s], cols[s])
		CardZones.move_card(st, c.instance_id, CardInstance.Zone.FIELD, {"row": row, "slot": s})

	var final_card := _create_number_card(st, seat_id, &"CAVE_FINAL", 4, CardDefinition.CardColor.BLUE)
	board.refresh_all()
	if tree != null:
		await tree.process_frame

	# 打入第 6 张卡牌填满洞穴行触发封门
	var cmd := PlayCardCommand.new(seat_id, final_card.instance_id, PlayCardCommand.DestinationType.FIELD, row, 5)
	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "第 4 轮洞穴末槽出牌必须合法: %s" % res.error_message)
	assert_true(st.field.is_row_sealed(row), "洞穴行第 4 轮填满后必须被封印")

	# 等待 PresentationSyncController 帧末推进 turn_started 进入下一回合
	for _i in range(4):
		if tree != null:
			await tree.process_frame

	assert_true(st.turn_count >= 2, "回合必须已推进至下一回合 (当前: %d)" % st.turn_count)
	_assert_row_sealed_visuals(board, row, "洞穴封门后回合初")

	# 确保当前手牌视图存在且可交互
	var hand_cv: Control = _get_first_interactive_hand_card(board, st)
	assert_not_null(hand_cv, "下一回合手牌区必须有可用手牌")
	var drag_cid: int = hand_cv.get("card_instance_id")

	# 1. 模拟点击选牌（触发 PlayState -> highlight_slots_requested -> set_legal(false)）
	board.state_machine.on_hand_card_clicked(drag_cid)
	if tree != null:
		await tree.process_frame
	_assert_row_sealed_visuals(board, row, "下一回合点击选牌后")

	# 2. 模拟取消选牌（cancel_to_idle -> highlight_slots_requested([])）
	board.state_machine.cancel_to_idle()
	if tree != null:
		await tree.process_frame
	_assert_row_sealed_visuals(board, row, "取消选牌回 Idle 后")

	# 3. 模拟真实拖拽手牌（调用 _get_drag_data）
	var drag_data = hand_cv._get_drag_data(Vector2.ZERO)
	assert_true(drag_data is Dictionary and drag_data.get("type", "") == "card", "手牌 _get_drag_data 必须返回合法拖拽数据")
	if tree != null:
		await tree.process_frame
	_assert_row_sealed_visuals(board, row, "下一回合触发 _get_drag_data 拖拽后")

	# 校验封印行所有卡槽拒绝拖放
	for slot: CardSlot in board.field_slot_nodes[row]:
		assert_false(slot._can_drop_data(Vector2.ZERO, drag_data), "已封印卡槽 _can_drop_data 必须返回 false")

	# 4. 切换制宝模式与传牌模式，再取消回 Idle
	board.state_machine.enter_craft_mode()
	if tree != null:
		await tree.process_frame
	_assert_row_sealed_visuals(board, row, "切换制宝模式后")

	board.state_machine.enter_give_mode()
	if tree != null:
		await tree.process_frame
	_assert_row_sealed_visuals(board, row, "切换传牌模式后")

	board.state_machine.cancel_to_idle()
	if tree != null:
		await tree.process_frame
	_assert_row_sealed_visuals(board, row, "退出模式后")

	await _cleanup_board_env(env)

func test_sealed_mountain_row_stays_dim_in_camp_reward_and_next_turn() -> void:
	print("  >>> 子测试 2: 山脉行第 4 轮封门触发营地待放阶段与后续回合拖拽，山脉行始终保持暗灰")
	var env := await _create_board_env(11502)
	var engine: GameEngine = env["engine"]
	var board: BoardView = env["board"]
	var tree := Engine.get_main_loop() as SceneTree
	var st := engine.get_state()

	_clear_row_curses_for_deterministic_setup(st)

	# 配置 Row 0 (山脉，严格递增) 为第 4 轮待封门状态
	var row := FieldState.ROW_MOUNTAIN
	st.row_eternal_stacks[row].clear()
	st.field.row_laps[row] = 3
	st.field.row_capacities[row] = FieldState.MAX_SLOTS_PER_ROW

	var seat_id := st.current_seat_id
	var nums := [1, 2, 3, 4, 5]
	var cols := [
		CardDefinition.CardColor.RED,
		CardDefinition.CardColor.BLUE,
		CardDefinition.CardColor.GREEN,
		CardDefinition.CardColor.YELLOW,
		CardDefinition.CardColor.RED
	]
	for s in range(5):
		var c := _create_number_card(st, seat_id, StringName("MTN_%d" % s), nums[s], cols[s])
		CardZones.move_card(st, c.instance_id, CardInstance.Zone.FIELD, {"row": row, "slot": s})

	var final_card := _create_number_card(st, seat_id, &"MTN_FINAL", 6, CardDefinition.CardColor.BLUE)
	board.refresh_all()
	if tree != null:
		await tree.process_frame

	# 打入第 6 张卡牌填满山脉行 -> 封门并进入 AWAITING_CAMP_REWARD_TARGET
	var cmd := PlayCardCommand.new(seat_id, final_card.instance_id, PlayCardCommand.DestinationType.FIELD, row, 5)
	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "第 4 轮山脉末槽出牌必须合法: %s" % res.error_message)
	assert_true(st.field.is_row_sealed(row), "山脉行必须已被封印")
	assert_equal(st.phase, GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "山脉封门后必须进入营地奖励放置阶段")

	for _i in range(3):
		if tree != null:
			await tree.process_frame

	# 关键断言：处于 AWAITING_CAMP_REWARD_TARGET 时，_sync_camp_reward_guidance 不得冲刷 Row 0 的暗灰封印表现
	_assert_row_sealed_visuals(board, row, "营地待放阶段山脉封门行")
	assert_true(board.field_slot_nodes[FieldState.ROW_CAVE][0].is_camp_highlight, "未封锁的洞穴首个空槽必须呈现营地高亮")

	# 放置营地奖励卡至 Row 1 并推进至下一回合
	var camp_cmd := PlayCampRewardCommand.new(seat_id, FieldState.ROW_CAVE)
	var camp_res := engine.execute_command(camp_cmd)
	assert_true(camp_res.is_valid, "放置营地奖励卡必须成功: %s" % camp_res.error_message)

	for _i in range(4):
		if tree != null:
			await tree.process_frame

	assert_equal(st.phase, GameState.Phase.NORMAL, "营地卡放置后阶段应恢复 NORMAL")
	_assert_row_sealed_visuals(board, row, "放置营地卡并进入下一回合后")

	# 在下一回合选牌与拖拽，验证山脉封印行仍保持暗灰
	var next_hand_cv: Control = _get_first_interactive_hand_card(board, st)
	assert_not_null(next_hand_cv, "营地放置后下一回合手牌区必须有可用手牌")
	if next_hand_cv != null:
		next_hand_cv._get_drag_data(Vector2.ZERO)
		if tree != null:
			await tree.process_frame
		_assert_row_sealed_visuals(board, row, "营地放置后下一回合拖拽手牌")

	await _cleanup_board_env(env)

func test_card_slot_sealed_state_guards_and_unseal() -> void:
	print("  >>> 子测试 3: CardSlot 组件级 set_sealed / set_legal / set_camp_highlight / hover / clear 防护与解封验证")
	const PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")
	var tree := Engine.get_main_loop() as SceneTree
	var slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
	if tree != null and tree.root != null:
		tree.root.add_child(slot)
		await tree.process_frame

	slot.setup(0, 0, false)
	slot.set_legal(true)
	assert_true(slot.is_legal, "封印前 set_legal(true) 应生效")

	slot.set_sealed(true)
	assert_true(slot.is_sealed, "set_sealed(true) 后 is_sealed 必须为 true")
	assert_false(slot.is_legal, "封印后 is_legal 必须重置为 false")
	assert_true(slot.modulate.is_equal_approx(SEALED_MODULATE), "封印后 modulate 必须为暗灰")
	assert_equal(slot.mouse_filter, Control.MOUSE_FILTER_IGNORE, "封印后 mouse_filter 必须为 IGNORE")

	# 恶意/外部高频重刷状态尝试点亮
	slot.set_legal(true)
	slot.set_legal(false)
	slot.set_camp_highlight(true)
	slot._on_mouse_entered()
	slot.clear_card_view()
	assert_true(slot.is_sealed, "多次刷新后 is_sealed 仍为 true")
	assert_false(slot.is_legal, "封印态调用 set_legal(true) 必须被阻断")
	assert_false(slot.is_camp_highlight, "封印态调用 set_camp_highlight(true) 必须被阻断")
	assert_true(slot.modulate.is_equal_approx(SEALED_MODULATE), "封印态下所有刷新都必须保持暗灰")
	assert_equal(slot.mouse_filter, Control.MOUSE_FILTER_IGNORE, "封印态下 mouse_filter 必须保持 IGNORE")
	assert_equal(slot.bg_panel.modulate, Color.WHITE, "封印态 hover 不得抬亮 bg_panel")

	# 解除封印后应恢复默认可交互亮态
	slot.set_sealed(false)
	assert_false(slot.is_sealed, "set_sealed(false) 后 is_sealed 必须为 false")
	assert_equal(slot.mouse_filter, Control.MOUSE_FILTER_STOP, "解封后 mouse_filter 必须恢复为 MOUSE_FILTER_STOP")
	assert_true(slot.modulate.is_equal_approx(Color.WHITE), "解封后 modulate 必须恢复为 Color.WHITE")

	if slot.get_parent():
		slot.get_parent().remove_child(slot)
	slot.free()
	if tree != null:
		await tree.process_frame
