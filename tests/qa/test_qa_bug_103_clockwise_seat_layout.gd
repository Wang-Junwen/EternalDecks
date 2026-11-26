# 【QA 独立黑盒验收与几何审计套件】Bug #103 多人模式两翼座席顺时针排布与回合流转
# 依据 docs/official_rules/Official_Rulebook_Master_Transcription.md 与 #103 原始缺陷描述独立设计
class_name TestQABug103ClockwiseSeatLayout
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const UIGeometryAuditor := preload("res://tests/framework/ui_geometry_auditor.gd")

func _init() -> void:
	super._init("【QA-103】多人模式顺时针席位排布、黑盒轮转流转与 1080p 几何审计")

func run_tests() -> void:
	await test_qa_103_01_seat_layout_and_clockwise_geometry_all_counts()
	await test_qa_103_02_e2e_turn_rotation_and_crown_wraparound()
	await test_qa_103_03_geometry_audit_1080p_multiplayer_layouts()
	await test_qa_103_04_adversarial_mode_switching_and_give_mode_seat_clicks()

func _mount_board_1080p(player_count: int, seed_val: int = 42) -> Dictionary:
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_multiplayer(player_count, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	engine.initialize_stage_a(cfg, seed_val)
	return await _mount_board_with_engine_1080p(engine)

func _mount_board_with_engine_1080p(engine: GameEngine) -> Dictionary:
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.content_scale_factor = 1.0
		tree.root.size = Vector2i(1920, 1080)
		tree.root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		board.position = Vector2.ZERO
		board.size = Vector2(1920, 1080)
		await tree.process_frame
	board.setup(engine)
	await tree.process_frame
	await tree.process_frame
	return {"board": board, "engine": engine}

func _unmount_board(board: Node) -> void:
	if board == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and board.get_parent() == tree.root:
		tree.root.remove_child(board)
	board.free()
	if tree != null:
		await tree.process_frame

func _get_live_seat_panels(container: Control) -> Array[PlayerSeatPanel]:
	var panels: Array[PlayerSeatPanel] = []
	if container == null:
		return panels
	for child in container.get_children():
		if not child.is_queued_for_deletion() and child is PlayerSeatPanel:
			panels.append(child as PlayerSeatPanel)
	return panels

func _extract_seat_ids(panels: Array[PlayerSeatPanel]) -> Array[int]:
	var ids: Array[int] = []
	for sp in panels:
		ids.append(sp.seat_id)
	return ids

func _simulate_left_click(ctrl: Control) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = ctrl.size * 0.5
	ev.global_position = ctrl.get_global_rect().get_center()
	ctrl.gui_input.emit(ev)

func _collect_all_seat_panels(board: BoardView) -> Dictionary:
	var map := {}
	for sp in _get_live_seat_panels(board.left_seats_container):
		map[sp.seat_id] = sp
	for sp in _get_live_seat_panels(board.right_seats_container):
		map[sp.seat_id] = sp
	return map

func _compute_seats_centroid(seat_map: Dictionary) -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for sid in seat_map:
		var sp: PlayerSeatPanel = seat_map[sid]
		sum += sp.get_global_rect().get_center()
		count += 1
	return sum / float(maxi(count, 1))

# 在屏幕坐标系（X向右、Y向下）中，围绕质心顺时针移动对应极角 atan2(dy, dx) 递增
func _assert_clockwise_screen_topology(board: BoardView, player_count: int) -> void:
	var seat_map := _collect_all_seat_panels(board)
	assert_equal(seat_map.size(), player_count, "%d 人局桌面必须渲染恰好 %d 个席位面板" % [player_count, player_count])

	var left_panels := _get_live_seat_panels(board.left_seats_container)
	var right_panels := _get_live_seat_panels(board.right_seats_container)
	var center_rect := board.center_hand_area.get_global_rect()

	# 1. 左右翼必须在中央手牌区两侧，且各自从上到下排列不重叠
	for i in range(left_panels.size()):
		var r := left_panels[i].get_global_rect()
		assert_true(r.end.x <= center_rect.position.x + 2.0, "%d 人局左翼 seat %d 必须位于手牌区左侧" % [player_count, left_panels[i].seat_id])
		if i > 0:
			var prev_r := left_panels[i - 1].get_global_rect()
			assert_true(prev_r.end.y <= r.position.y + 1.0, "%d 人局左翼上层席位必须严格位于下层席位上方" % player_count)

	for i in range(right_panels.size()):
		var r := right_panels[i].get_global_rect()
		assert_true(r.position.x >= center_rect.end.x - 2.0, "%d 人局右翼 seat %d 必须位于手牌区右侧" % [player_count, right_panels[i].seat_id])
		if i > 0:
			var prev_r := right_panels[i - 1].get_global_rect()
			assert_true(prev_r.end.y <= r.position.y + 1.0, "%d 人局右翼上层席位必须严格位于下层席位上方" % player_count)

	# 2. 基于屏幕坐标质心的顺时针拓扑角序与起手方位校验
	var centroid := _compute_seats_centroid(seat_map)
	var seat0: PlayerSeatPanel = seat_map[0]
	var seat0_center := seat0.get_global_rect().get_center()
	assert_true(seat0_center.x < centroid.x, "%d 人局起手席位 seat 0 必须位于桌面左半侧 (左上起点)" % player_count)
	if left_panels.size() >= 2:
		assert_true(seat0_center.y < centroid.y, "%d 人局起手席位 seat 0 必须位于左上象限" % player_count)

	if player_count >= 3:
		var total_cw_angle := 0.0
		for sid in range(player_count):
			var next_sid := (sid + 1) % player_count
			var p_cur := (seat_map[sid] as PlayerSeatPanel).get_global_rect().get_center() - centroid
			var p_next := (seat_map[next_sid] as PlayerSeatPanel).get_global_rect().get_center() - centroid
			var a_cur := atan2(p_cur.y, p_cur.x)
			var a_next := atan2(p_next.y, p_next.x)
			var delta := fposmod(a_next - a_cur, TAU)
			assert_true(delta > 0.05 and delta < PI + 0.05, "%d 人局 seat %d -> seat %d 在屏幕坐标下必须呈顺时针推进 (delta=%.3f rad)" % [player_count, sid, next_sid, delta])
			total_cw_angle += delta
		assert_true(absf(total_cw_angle - TAU) < 0.05, "%d 人局完整一圈顺时针角度和必须闭合为 2π (实际=%.3f)" % [player_count, total_cw_angle])

func _assert_single_active_crown_at(board: BoardView, expected_seat: int, context_msg: String) -> void:
	var seat_map := _collect_all_seat_panels(board)
	var active_seats: Array[int] = []
	for sid in seat_map:
		var sp: PlayerSeatPanel = seat_map[sid]
		if sp.is_active_turn:
			active_seats.append(sid)
			assert_true(sp.crown_badge != null and sp.crown_badge.visible, "%s: 活跃席位 seat %d 的皇冠挂件必须可见" % [context_msg, sid])
			assert_equal(sp.turn_indicator.text, "▶ 掌权行动 ◀", "%s: 活跃席位 seat %d 指示文案必须为掌权行动" % [context_msg, sid])
		else:
			assert_false(sp.crown_badge != null and sp.crown_badge.visible, "%s: 非活跃席位 seat %d 皇冠挂件必须隐藏" % [context_msg, sid])
			assert_equal(sp.turn_indicator.text, "待命中", "%s: 非活跃席位 seat %d 指示文案必须为待命中" % [context_msg, sid])
	assert_equal(active_seats.size(), 1, "%s: 同一时刻有且仅有 1 个席位处于行动高亮" % context_msg)
	assert_equal(active_seats[0], expected_seat, "%s: 高亮皇冠必须准确落在 seat %d" % [context_msg, expected_seat])

# 通过真实 UI 点击流推进当前玩家回合（优先点击手牌+合法场域槽位出牌；无合法出牌位则通过传牌推进）
func _advance_turn_via_ui_click(board: BoardView, engine: GameEngine) -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var st := engine.get_state()
	var prev_turn := st.turn_count
	var cur_seat := st.current_seat_id

	# 确保处于 IDLE 状态
	if board.state_machine.current_state != InputStateMachine.State.IDLE:
		board.btn_cancel_action.emit_signal("pressed")
		await tree.process_frame

	# 收集当前显示在手牌区中的可见手牌节点
	var hand_cards: Array[Control] = []
	for child in board.hand_container.get_children():
		if not child.is_queued_for_deletion() and child is Control:
			hand_cards.append(child as Control)

	# 1. 尝试遍历当前手牌，点击寻找合法出牌槽位并点击落牌
	for cv in hand_cards:
		_simulate_left_click(cv)
		await tree.process_frame

		var target_slot: CardSlot = null
		for row_slots in board.field_slot_nodes:
			for slot in row_slots:
				if slot is CardSlot and (slot as CardSlot).is_legal:
					target_slot = slot as CardSlot
					break
			if target_slot != null:
				break

		if target_slot != null:
			_simulate_left_click(target_slot)
			await tree.process_frame
			await tree.process_frame
			if engine.get_state().turn_count > prev_turn:
				return true

	# 2. 若需传牌兜底推进（例如场域卡死或仅有传牌可行）
	if st.resources.hearts > 0 and not hand_cards.is_empty():
		board.btn_mode_give.emit_signal("pressed")
		await tree.process_frame
		_simulate_left_click(hand_cards[0])
		await tree.process_frame
		var next_sid := (cur_seat + 1) % st.players.size()
		var seat_map := _collect_all_seat_panels(board)
		if seat_map.has(next_sid):
			_simulate_left_click(seat_map[next_sid])
			await tree.process_frame
			board.btn_confirm_give.emit_signal("pressed")
			await tree.process_frame
			await tree.process_frame
			return engine.get_state().turn_count > prev_turn

	return false

# ==============================================================================
# QA-103-01: 2/3/4 人局两翼座席顺时针闭环排布与屏幕几何拓扑验证
# ==============================================================================
func test_qa_103_01_seat_layout_and_clockwise_geometry_all_counts() -> void:
	print("\n>>> [QA-103-01] 2/3/4 人局两翼座席排布与屏幕顺时针几何闭环验收")
	var expected_layouts := {
		2: {"left": [0], "right": [1]},
		3: {"left": [0, 2], "right": [1]},
		4: {"left": [0, 3], "right": [1, 2]},
	}

	for count_v in [2, 3, 4]:
		var count: int = int(count_v)
		var ctx := await _mount_board_1080p(count, 100 + count)
		var board: BoardView = ctx["board"]
		var engine: GameEngine = ctx["engine"]

		assert_true(board.left_seats_container.visible, "%d 人局左翼容器必须可见" % count)
		assert_true(board.right_seats_container.visible, "%d 人局右翼容器必须可见" % count)
		assert_false(board.solo_golems_tray.visible, "%d 人局单人魔像托盘必须隐藏" % count)

		var left_ids := _extract_seat_ids(_get_live_seat_panels(board.left_seats_container))
		var right_ids := _extract_seat_ids(_get_live_seat_panels(board.right_seats_container))
		var exp_left: Array[int] = []
		var exp_right: Array[int] = []
		for v in expected_layouts[count]["left"]:
			exp_left.append(int(v))
		for v in expected_layouts[count]["right"]:
			exp_right.append(int(v))

		assert_equal(left_ids, exp_left, "%d 人局 LeftSeatsBox 从上到下顺序必须为 %s" % [count, str(exp_left)])
		assert_equal(right_ids, exp_right, "%d 人局 RightSeatsBox 从上到下顺序必须为 %s" % [count, str(exp_right)])

		# 验证玩家名称和席位 ID 一致性
		var seat_map := _collect_all_seat_panels(board)
		for p in engine.get_state().players:
			assert_true(seat_map.has(p.seat_id), "%d 人局必须存在 seat %d 面板" % [count, p.seat_id])
			assert_equal((seat_map[p.seat_id] as PlayerSeatPanel).seat_name, p.seat_name, "%d 人局 seat %d 显示名称必须与模型一致" % [count, p.seat_id])

		_assert_clockwise_screen_topology(board, count)
		_assert_single_active_crown_at(board, 0, "%d 人局开局初始态" % count)

		await _unmount_board(board)

# ==============================================================================
# QA-103-02: 端到端连续点击出牌推进完整轮次（含末位回绕至 seat 0）
# ==============================================================================
func test_qa_103_02_e2e_turn_rotation_and_crown_wraparound() -> void:
	print("\n>>> [QA-103-02] 2/3/4 人局端到端出牌推进完整轮次与皇冠顺时针流转验收")
	for count_v in [2, 3, 4]:
		var count: int = int(count_v)
		var ctx := await _mount_board_1080p(count, 2026 + count)
		var board: BoardView = ctx["board"]
		var engine: GameEngine = ctx["engine"]
		var seat_map := _collect_all_seat_panels(board)
		var centroid := _compute_seats_centroid(seat_map)

		# 初始起手为 seat 0
		assert_equal(engine.get_state().current_seat_id, 0, "%d 人局初始当前玩家必须为 seat 0" % count)
		_assert_single_active_crown_at(board, 0, "%d 人局 Step 0" % count)

		# 推进 count + 1 步（确保覆盖完整一圈 + 末位回绕至 seat 0 后再次顺时针推进到 seat 1）
		var total_steps: int = count + 1
		var prev_seat: int = 0
		var full_circle_angle := 0.0

		for step in range(1, total_steps + 1):
			var advanced := await _advance_turn_via_ui_click(board, engine)
			assert_true(advanced, "%d 人局 Step %d: 通过黑盒点击流必须成功完成出牌并推进回合" % [count, step])

			var expected_seat: int = step % count
			assert_equal(engine.get_state().current_seat_id, expected_seat, "%d 人局 Step %d: 引擎回合必须推进到 seat %d" % [count, step, expected_seat])
			_assert_single_active_crown_at(board, expected_seat, "%d 人局 Step %d" % [count, step])

			# 验证桌面高亮皇冠在屏幕上的实际旋转方向为顺时针
			var p_prev := (seat_map[prev_seat] as PlayerSeatPanel).get_global_rect().get_center() - centroid
			var p_cur := (seat_map[expected_seat] as PlayerSeatPanel).get_global_rect().get_center() - centroid
			var delta := fposmod(atan2(p_cur.y, p_cur.x) - atan2(p_prev.y, p_prev.x), TAU)
			if count >= 3:
				assert_true(delta > 0.05 and delta < PI + 0.05, "%d 人局 Step %d: 皇冠屏幕移动方向 (seat %d -> seat %d) 必须为顺时针" % [count, step, prev_seat, expected_seat])
			else:
				assert_true(absf(delta - PI) < 0.1, "2 人局 Step %d: 皇冠必须在左右两翼对向交替切换" % step)

			if step <= count:
				full_circle_angle += delta
			prev_seat = expected_seat

		assert_true(absf(full_circle_angle - TAU) < 0.05, "%d 人局完整轮转一圈（含末位回绕 seat 0）屏幕旋转角必须精确闭合为 2π" % count)
		await _unmount_board(board)

# ==============================================================================
# QA-103-03: 1920x1080 实机分辨率 UI 几何与遮挡自动审计
# ==============================================================================
func test_qa_103_03_geometry_audit_1080p_multiplayer_layouts() -> void:
	print("\n>>> [QA-103-03] 1920x1080 分辨率下 2/3/4 人局座席/手牌/牌桌几何与遮挡审计")
	for count_v in [2, 3, 4]:
		var count: int = int(count_v)
		var ctx := await _mount_board_1080p(count, 303 + count)
		var board: BoardView = ctx["board"]

		# 1. 全树通用 UIGeometryAuditor 扫描
		var audit_res := UIGeometryAuditor.audit_tree(board, true)
		if not audit_res.passed:
			for iss in audit_res.issues:
				print("    ⚠️ [%d人局] UIGeometryAuditor 异常: %s" % [count, iss])
		assert_true(audit_res.passed, "%d 人局 BoardView 在 1920x1080 下不得存在高度塌陷/文本挤压/按钮重叠/视口越界" % count)

		# 2. 专项审计：所有座席面板、皇冠挂件与周边分区（中央手牌、生命之河、中央牌桌）不得重叠或越界
		var seat_panels: Array[PlayerSeatPanel] = []
		seat_panels.append_array(_get_live_seat_panels(board.left_seats_container))
		seat_panels.append_array(_get_live_seat_panels(board.right_seats_container))

		var hand_rect := board.center_hand_area.get_global_rect()
		var river_rect := board.river_slots_container.get_global_rect()
		var field_panel := board.get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel") as Control
		var field_rect := field_panel.get_global_rect() if field_panel != null else Rect2()

		for i in range(seat_panels.size()):
			var sp := seat_panels[i]
			var r := sp.get_global_rect()
			assert_true(r.size.x >= 139.0 and r.size.y >= 84.0, "%d 人局 seat %d 尺寸不得塌陷 (实际: %s)" % [count, sp.seat_id, str(r.size)])
			assert_true(r.position.x >= -1.0 and r.position.y >= -1.0 and r.end.x <= 1921.0 and r.end.y <= 1081.0, "%d 人局 seat %d 不可越出 1920x1080 视口 (rect=%s)" % [count, sp.seat_id, str(r)])

			# 与中央手牌区、生命之河槽位、中央牌桌面板互不重叠
			assert_false(r.intersects(hand_rect), "%d 人局 seat %d 不得与中央手牌区重叠" % [count, sp.seat_id])
			assert_false(r.intersects(river_rect), "%d 人局 seat %d 不得与生命之河槽位重叠" % [count, sp.seat_id])
			if field_panel != null:
				assert_false(r.intersects(field_rect), "%d 人局 seat %d 不得与中央牌桌重叠" % [count, sp.seat_id])

			# 席位间互不重叠
			for j in range(i + 1, seat_panels.size()):
				var other_r := seat_panels[j].get_global_rect()
				var inter := r.intersection(other_r)
				assert_true(inter.size.x <= 1.0 or inter.size.y <= 1.0, "%d 人局 seat %d 与 seat %d 不得发生重叠" % [count, sp.seat_id, seat_panels[j].seat_id])

			# 活跃皇冠挂件必须完整处于 1920x1080 内
			if sp.is_active_turn and sp.crown_badge != null:
				var cr := sp.crown_badge.get_global_rect()
				assert_true(cr.position.y >= -1.0 and cr.end.y <= 1081.0, "%d 人局活跃皇冠挂件不可越出视口" % count)

		await _unmount_board(board)

# ==============================================================================
# QA-103-04: 逆向边界打压（动态切换人数重构建清理、非传牌态误触、传牌自选防御）
# ==============================================================================
func test_qa_103_04_adversarial_mode_switching_and_give_mode_seat_clicks() -> void:
	print("\n>>> [QA-103-04] 逆向边界打压：同实例重构建切换人数、误触与传牌目标流转")
	var ctx := await _mount_board_1080p(4, 901)
	var board: BoardView = ctx["board"]
	var engine: GameEngine = ctx["engine"]
	var tree := Engine.get_main_loop() as SceneTree

	# 1. 非 GIVE_MODE 下高频点击所有席位面板，不应引起状态异常或回合误切
	var seat_map := _collect_all_seat_panels(board)
	for sid in seat_map:
		_simulate_left_click(seat_map[sid])
	await tree.process_frame
	assert_equal(engine.get_state().current_seat_id, 0, "IDLE 态高频点击席位面板不得越权切换回合")
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "IDLE 态点击席位面板应保持 IDLE")

	# 2. 进入 GIVE_MODE：验证其他席位进入可传牌目标态，自身不可作为合法目标，且点击右翼席位可成功传牌推进至顺时针下一位
	board.btn_mode_give.emit_signal("pressed")
	await tree.process_frame
	var hand_cards := board.hand_container.get_children()
	assert_true(hand_cards.size() > 0, "4 人局起手必须存在手牌")
	_simulate_left_click(hand_cards[0] as Control)
	await tree.process_frame

	assert_false((seat_map[0] as PlayerSeatPanel).is_targetable, "GIVE_MODE 下当前行动席位 seat 0 不可高亮为传牌目标")
	assert_true((seat_map[1] as PlayerSeatPanel).is_targetable, "GIVE_MODE 下顺时针下家 seat 1 必须高亮为可点击目标")
	assert_true((seat_map[2] as PlayerSeatPanel).is_targetable, "GIVE_MODE 下 seat 2 必须高亮为可点击目标")
	assert_true((seat_map[3] as PlayerSeatPanel).is_targetable, "GIVE_MODE 下 seat 3 必须高亮为可点击目标")

	# 尝试点击自己 seat 0 后确认传牌（应被拦截，回合不推进）
	_simulate_left_click(seat_map[0])
	await tree.process_frame
	board.btn_confirm_give.emit_signal("pressed")
	await tree.process_frame
	assert_equal(engine.get_state().current_seat_id, 0, "尝试传牌给自己必须被拒绝，回合保持在 seat 0")

	# 点击顺时针下家 seat 1 并确认传牌 -> 回合应推进到 seat 1
	_simulate_left_click(seat_map[1])
	await tree.process_frame
	board.btn_confirm_give.emit_signal("pressed")
	await tree.process_frame
	await tree.process_frame
	assert_equal(engine.get_state().current_seat_id, 1, "传牌结束后当前行动权必须按顺时针推进至 seat 1")
	for sid in seat_map:
		var sp: PlayerSeatPanel = seat_map[sid]
		assert_false(sp.is_targetable, "传牌结束后 seat %d 目标脉冲态必须关闭" % sid)
		if sid == 1:
			assert_true(sp.is_active_turn and sp.crown_badge.visible, "传牌推进后 seat 1 必须获得行动权与皇冠高亮")
		else:
			assert_false(sp.is_active_turn or sp.crown_badge.visible, "传牌推进后非活跃席位 seat %d 皇冠高亮必须关闭" % sid)

	await _unmount_board(board)

	# 3. 连续新建切换为 2 人 -> 3 人 -> 单人模式场景实例，验证无脏状态且排布始终正确
	for target_count_v in [2, 3]:
		var target_count: int = int(target_count_v)
		var sub_ctx := await _mount_board_1080p(target_count, 77 + target_count)
		var sub_board: BoardView = sub_ctx["board"]
		var total_rendered := _get_live_seat_panels(sub_board.left_seats_container).size() + _get_live_seat_panels(sub_board.right_seats_container).size()
		assert_equal(total_rendered, target_count, "切换为 %d 人局后席位总数必须精确匹配" % target_count)
		_assert_clockwise_screen_topology(sub_board, target_count)
		await _unmount_board(sub_board)

	# 切换为单人魔像模式
	var solo_eng := GameEngine.new()
	solo_eng.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE), 88)
	var solo_ctx := await _mount_board_with_engine_1080p(solo_eng)
	var solo_board: BoardView = solo_ctx["board"]
	assert_false(solo_board.left_seats_container.visible, "单人模式左翼容器必须隐藏")
	assert_false(solo_board.right_seats_container.visible, "单人模式右翼容器必须隐藏")
	assert_true(solo_board.solo_golems_tray.visible, "单人模式魔像托盘必须显示")
	await _unmount_board(solo_board)
