# QA 独立异源验收测试：Task #97 【[bug]UI-切换玩家时R牌高亮】
# 脱离开发实现思路，从真实场景入口（Main.tscn / BoardView / TurnHandoverOverlay）黑盒验证：
# 1. 河流 Slot 5 叠放 1/2/3 张 R 牌时渲染顺序正确（子节点 get_index 递增）且全局有效 z_index 严格为 0；
# 2. Pass-and-Play 切换玩家触发 display_handover(seat_id) 时，TurnHandoverOverlay 可见且 z_index >= 500，
#    严格覆盖全部桌面元素（含 Slot 5 叠放的第 2/3 张 R 牌及其内部所有子控件），杜绝穿模高亮；
# 3. 1920x1080 视口下通过 UIGeometryAuditor 自动几何审计；
# 4. 逆向打压：连续多轮切换玩家、高频连击打断淡出动画、R 牌数量动态缩减交替切人，全程无残留异常。
extends "res://tests/framework/test_case.gd"

const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super("【QA-97】河流 R 牌层级防穿模与切人隐私遮罩端到端独立验收套件")

func run_tests() -> void:
	await test_qa_97_1_river_slot5_1_2_3_rare_cards_order_and_zero_effective_z()
	await test_qa_97_2_pass_and_play_main_e2e_handover_covers_all_board_elements()
	await test_qa_97_3_handover_overlay_ui_geometry_audit_1920x1080()
	await test_qa_97_4_stress_multi_round_handover_and_rapid_interrupts()

# ==============================================================================
# 辅助函数：挂载、卸载、全局有效 z_index 计算与全树扫描
# ==============================================================================
func _mount_1080p(node: Control) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.size = Vector2i(1920, 1080)
		tree.root.add_child(node)
		node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await tree.process_frame
		await tree.process_frame

func _unmount_and_free(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

## 严格按 Godot 4 CanvasItem 渲染规则计算节点在同一 CanvasLayer 内的全局有效 z_index
func _calc_effective_z_index(node: Node) -> int:
	var total_z: int = 0
	var cur: Node = node
	while cur != null:
		if cur is CanvasLayer:
			break
		if cur is CanvasItem:
			var ci := cur as CanvasItem
			total_z += ci.z_index
			if not ci.z_as_relative:
				break
		cur = cur.get_parent()
	return total_z

## 收集子树中所有可见 CanvasItem 的最大全局有效 z_index 及其路径，用于排查任何隐蔽的 Z-Index 穿模
func _scan_max_effective_z(root: Node) -> Dictionary:
	var info := {"max_z": -99999, "node_path": "", "count": 0}
	_scan_recursive(root, info)
	return info

func _scan_recursive(node: Node, info: Dictionary) -> void:
	if node is CanvasItem:
		var ci := node as CanvasItem
		if not ci.visible:
			return
		info["count"] = int(info["count"]) + 1
		var eff_z := _calc_effective_z_index(ci)
		if eff_z > int(info["max_z"]):
			info["max_z"] = eff_z
			info["node_path"] = str(ci.get_path())
	for child in node.get_children():
		_scan_recursive(child, info)

func _create_left_click_event(pos: Vector2) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	return ev

# ==============================================================================
# 场景 1: 河流 Slot 5 叠放 3 / 2 / 1 张 R 牌时，渲染顺序正确且全局有效 z_index 严格为 0
# ==============================================================================
func test_qa_97_1_river_slot5_1_2_3_rare_cards_order_and_zero_effective_z() -> void:
	print("  >>> [QA-97-1] 河流 Slot 5 叠放 3/2/1 张 R 牌渲染顺序、全局有效 z_index==0 与悬停扇形核验")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_1080p(board)

	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	engine.initialize_stage_a(cfg, 9701)
	board.setup(engine)
	board.refresh_all()
	await board.get_tree().process_frame

	var st: GameState = engine.get_state()
	var rare_slot: CardSlot = board.river_slot_nodes[5]
	assert_true(rare_slot != null, "河流 Slot 5 节点必须存在")
	assert_true(rare_slot.is_special_reward_slot, "河流 Slot 5 必须标记为 is_special_reward_slot")

	# 依次验证 3 张 -> 2 张 -> 1 张 R 牌状态
	for expected_count in [3, 2, 1]:
		while st.river_rare_deck.size() > expected_count:
			st.river_rare_deck.pop_back()
		board.refresh_all()
		await board.get_tree().process_frame

		var displayed_views: Array[Control] = []
		if not rare_slot.stacked_card_views.is_empty():
			displayed_views = rare_slot.stacked_card_views
		elif rare_slot.current_card_view != null:
			displayed_views = [rare_slot.current_card_view]

		assert_equal(displayed_views.size(), expected_count, "Slot 5 剩余 %d 张 R 牌时，实际渲染卡牌视图数必须严格一致" % expected_count)

		var prev_child_idx: int = -1
		for i in range(displayed_views.size()):
			var cv: Control = displayed_views[i]
			assert_true(cv != null and is_instance_valid(cv), "第 %d/%d 张 R 牌视图必须有效" % [i + 1, expected_count])
			assert_equal(cv.z_index, 0, "当叠放 %d 张 R 牌时，第 %d 张自身 z_index 必须为 0" % [expected_count, i + 1])
			var eff_z := _calc_effective_z_index(cv)
			assert_equal(eff_z, 0, "当叠放 %d 张 R 牌时，第 %d 张全局有效 z_index 必须为 0" % [expected_count, i + 1])

			# 校验 R 牌内部子树（如 BgPanel、角标、图腾等）无任何子元素私自抬升 z_index
			var sub_scan := _scan_max_effective_z(cv)
			assert_equal(int(sub_scan["max_z"]), 0, "当叠放 %d 张 R 牌时，第 %d 张内部子树最大有效 z_index 必须为 0 (节点: %s)" % [expected_count, i + 1, str(sub_scan["node_path"])])

			# 验证多张叠放时，场景树子节点顺序严格递增以保证自然从底到顶层叠
			if expected_count >= 2:
				var cur_idx := cv.get_index()
				assert_true(cur_idx > prev_child_idx, "当叠放 %d 张 R 牌时，第 %d 张子节点顺序 (%d) 必须严格高于前一张 (%d)" % [expected_count, i + 1, cur_idx, prev_child_idx])
				prev_child_idx = cur_idx

		# 触发鼠标移入/移出 Slot 5（悬停扇形展开与收起），验证动效绝不抬升 z_index
		rare_slot._on_mouse_entered()
		await board.get_tree().process_frame
		for i in range(displayed_views.size()):
			assert_equal(_calc_effective_z_index(displayed_views[i]), 0, "悬停扇形展开期间，第 %d/%d 张 R 牌全局有效 z_index 仍必须为 0" % [i + 1, expected_count])
		rare_slot._on_mouse_exited()
		await board.get_tree().process_frame
		for i in range(displayed_views.size()):
			assert_equal(_calc_effective_z_index(displayed_views[i]), 0, "悬停扇形收起后，第 %d/%d 张 R 牌全局有效 z_index 仍必须为 0" % [i + 1, expected_count])

	await _unmount_and_free(board)

# ==============================================================================
# 场景 2: 真实 Main 场景 Pass-and-Play 端到端切换玩家，验证遮罩严格压制全部桌面元素
# ==============================================================================
func test_qa_97_2_pass_and_play_main_e2e_handover_covers_all_board_elements() -> void:
	print("  >>> [QA-97-2] 真实 Main.tscn Pass-and-Play 端到端切换玩家，验证 TurnHandoverOverlay 严格覆盖全部 R 牌与桌面组件")
	var main: Main = PREFAB_MAIN.instantiate()
	await _mount_1080p(main)

	# 通过真实 Main 入口配置本地多人 Pass-and-Play 模式并启动对局
	main.router.current_mode = SceneRouter.GameMode.PASS_AND_PLAY
	main.current_run_config = StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	main.start_gameplay("STAGE_A_NATURE_STAR", 9702)
	await main.get_tree().process_frame
	await main.get_tree().process_frame

	assert_true(main.board_view != null, "Main 必须成功挂载 BoardView")
	assert_true(main.handover_overlay != null, "Main 必须成功挂载 TurnHandoverOverlay")
	assert_false(main.handover_overlay.visible, "未切换玩家前 TurnHandoverOverlay 初始应为隐藏")

	var rare_slot: CardSlot = main.board_view.river_slot_nodes[5]
	assert_equal(rare_slot.stacked_card_views.size(), 3, "Pass-and-Play 开局 Slot 5 必须叠放 3 张 R 牌")

	# 通过引擎真实信号 ev.turn_started 触发 Pass-and-Play 切换至玩家 2 (seat_id = 1)
	main.engine.get_events().turn_started.emit(1, 2)
	await main.get_tree().process_frame

	var overlay: TurnHandoverOverlay = main.handover_overlay
	assert_true(overlay.visible, "触发 turn_started 后 TurnHandoverOverlay 必须立即可见")
	assert_equal(overlay.target_seat_id, 1, "TurnHandoverOverlay 目标席位必须更新为 1")
	assert_true(overlay.z_index >= 500, "TurnHandoverOverlay 自身 z_index 必须 >= 500 (实际: %d)" % overlay.z_index)
	assert_equal(overlay.mouse_filter, Control.MOUSE_FILTER_STOP, "TurnHandoverOverlay 必须阻断底层鼠标穿透")

	var overlay_eff_z := _calc_effective_z_index(overlay)
	assert_true(overlay_eff_z >= 500, "TurnHandoverOverlay 全局有效 z_index 必须 >= 500 (实际: %d)" % overlay_eff_z)

	# 1. 逐一校验 Slot 5 的 3 张 R 牌（特别是原 Bug 中穿模的第 2、3 张）均严格处于遮罩下方
	var overlay_rect := overlay.get_global_rect()
	for i in range(rare_slot.stacked_card_views.size()):
		var cv: Control = rare_slot.stacked_card_views[i]
		var card_eff_z := _calc_effective_z_index(cv)
		assert_equal(card_eff_z, 0, "切人遮罩激活时，第 %d 张 R 牌全局有效 z_index 必须为 0" % (i + 1))
		assert_true(overlay_eff_z > card_eff_z, "TurnHandoverOverlay 有效层级(%d) 必须严格高于第 %d 张 R 牌(%d)" % [overlay_eff_z, i + 1, card_eff_z])
		var card_rect := cv.get_global_rect()
		assert_true(overlay_rect.encloses(card_rect), "TurnHandoverOverlay 全屏矩形 %s 必须完全包覆第 %d 张 R 牌矩形 %s" % [str(overlay_rect), i + 1, str(card_rect)])

	# 2. 全树扫描 BoardView 中全部可见桌面元素，杜绝任何其他组件穿透遮罩
	var board_scan := _scan_max_effective_z(main.board_view)
	assert_true(int(board_scan["count"]) > 20, "BoardView 全树应包含足够数量的可见桌面元素 (实际扫描 %d 个)" % int(board_scan["count"]))
	assert_true(overlay_eff_z > int(board_scan["max_z"]), "TurnHandoverOverlay 有效层级(%d) 必须严格高于桌面全部可见元素最大层级(%d, 节点: %s)" % [overlay_eff_z, int(board_scan["max_z"]), str(board_scan["node_path"])])

	# 3. 验证 CanvasLayer 五级物理隔离层级：TurnHandoverOverlay 处于 HandoverLayer (>= 70)，严格高于 BoardView 所处的 ScreenLayer (0)
	var overlay_canvas_layer := UILayers.get_effective_canvas_layer(overlay)
	var board_canvas_layer := UILayers.get_effective_canvas_layer(main.board_view)
	assert_true(overlay_canvas_layer >= UILayers.LAYER_HANDOVER, "TurnHandoverOverlay 所在 CanvasLayer (%d) 必须 >= UILayers.LAYER_HANDOVER (%d)" % [overlay_canvas_layer, UILayers.LAYER_HANDOVER])
	assert_true(overlay_canvas_layer > board_canvas_layer, "TurnHandoverOverlay 所在 CanvasLayer (%d) 必须严格高于 BoardView 所在 ScreenLayer (%d)" % [overlay_canvas_layer, board_canvas_layer])

	await _unmount_and_free(main)

# ==============================================================================
# 场景 3: 1920x1080 视口下 TurnHandoverOverlay UI 几何与遮挡自动审计
# ==============================================================================
func test_qa_97_3_handover_overlay_ui_geometry_audit_1920x1080() -> void:
	print("  >>> [QA-97-3] 1920x1080 下调用 UIGeometryAuditor 扫描 TurnHandoverOverlay 几何不变量")
	var main: Main = PREFAB_MAIN.instantiate()
	await _mount_1080p(main)

	main.router.current_mode = SceneRouter.GameMode.PASS_AND_PLAY
	main.current_run_config = StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	main.start_gameplay("STAGE_A_NATURE_STAR", 9703)
	await main.get_tree().process_frame
	await main.get_tree().process_frame

	var overlay: TurnHandoverOverlay = main.handover_overlay
	overlay.display_handover(1, "玩家 2")
	# 将淡入透明度置满以便审计器对全部可见文本进行严格检查
	overlay.modulate.a = 1.0
	await main.get_tree().process_frame

	var audit_res: UIGeometryAuditor.AuditResult = UIGeometryAuditor.audit_tree(overlay, true)
	assert_true(audit_res.passed, "TurnHandoverOverlay 在 1920x1080 下必须通过 UIGeometryAuditor 几何审计 (问题: %s)" % str(audit_res.issues))
	assert_equal(overlay.get_global_rect().size, Vector2(1920, 1080), "TurnHandoverOverlay 在 1920x1080 视口下必须铺满全屏")

	await _unmount_and_free(main)

# ==============================================================================
# 场景 4: 逆向破坏打压 —— 连续多轮切换玩家、点击确认、高频打断与动态 R 牌消耗无残留
# ==============================================================================
func test_qa_97_4_stress_multi_round_handover_and_rapid_interrupts() -> void:
	print("  >>> [QA-97-4] 连续 6 轮切人、黑盒左键确认、高频连击打断与 R 牌动态缩减压力打压")
	var main: Main = PREFAB_MAIN.instantiate()
	await _mount_1080p(main)

	main.router.current_mode = SceneRouter.GameMode.PASS_AND_PLAY
	main.current_run_config = StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	main.start_gameplay("STAGE_A_NATURE_STAR", 9704)
	await main.get_tree().process_frame
	await main.get_tree().process_frame

	var overlay: TurnHandoverOverlay = main.handover_overlay
	var rare_slot: CardSlot = main.board_view.river_slot_nodes[5]
	var st: GameState = main.engine.get_state()

	var confirmed_seats: Array[int] = []
	overlay.handover_confirmed.connect(func(sid: int): confirmed_seats.append(sid))

	# 连续 6 轮切换玩家（覆盖 3 张 -> 2 张 -> 1 张 R 牌场景）
	for round_idx in range(6):
		var target_seat: int = round_idx % 2
		# 在第 2 轮、第 4 轮消耗 1 张 R 牌并刷新桌面，验证动态叠放缩减与切人交替不漂移 z_index
		if round_idx == 2 or round_idx == 4:
			if st.river_rare_deck.size() > 1:
				st.river_rare_deck.pop_back()
				main.board_view.refresh_all()
				await main.get_tree().process_frame

		overlay.display_handover(target_seat)
		await main.get_tree().process_frame

		assert_true(overlay.visible, "第 %d 轮切人时遮罩必须可见" % (round_idx + 1))
		assert_true(overlay.z_index >= 500, "第 %d 轮切人时遮罩 z_index 必须维持 >= 500" % (round_idx + 1))

		# 验证当前桌面全部 R 牌（含单张或叠放）均被严格压制
		var overlay_eff_z := _calc_effective_z_index(overlay)
		for cv in rare_slot.stacked_card_views:
			assert_equal(_calc_effective_z_index(cv), 0, "第 %d 轮切人时叠放 R 牌全局有效 z_index 必须为 0" % (round_idx + 1))
			assert_true(overlay_eff_z > _calc_effective_z_index(cv), "第 %d 轮切人时遮罩必须严格高于叠放 R 牌" % (round_idx + 1))
		if rare_slot.current_card_view != null:
			assert_equal(_calc_effective_z_index(rare_slot.current_card_view), 0, "第 %d 轮切人时单张 R 牌全局有效 z_index 必须为 0" % (round_idx + 1))

		# 模拟黑盒玩家点击屏幕左键确认交接（触发 _gui_input -> _dismiss）
		var click_ev := _create_left_click_event(Vector2(960, 540))
		overlay._gui_input(click_ev)

		# 在偶数轮故意制造“淡出尚未结束即高频再次切人”的逆向打断场景，验证 Tween 清理与状态不残留
		if round_idx % 2 == 0:
			await main.get_tree().process_frame
			overlay.display_handover(target_seat)
			await main.get_tree().process_frame
			assert_true(overlay.visible, "第 %d 轮高频打断重开后遮罩必须保持可见" % (round_idx + 1))
			assert_true(overlay.z_index >= 500, "第 %d 轮高频打断重开后遮罩 z_index 仍必须 >= 500" % (round_idx + 1))
			# 使用无动画关闭确保立即收敛并发射 handover_confirmed
			overlay._dismiss(false)
		else:
			# 等待淡出动画完成（0.15s，给足 0.25s 缓冲）
			await main.get_tree().create_timer(0.25).timeout

		assert_false(overlay.visible, "第 %d 轮确认交接后遮罩必须彻底隐藏" % (round_idx + 1))

	assert_equal(confirmed_seats.size(), 6, "连续 6 轮切人确认后必须精准收到 6 次 handover_confirmed 信号")
	assert_equal(confirmed_seats, [0, 1, 0, 1, 0, 1], "6 轮交接确认的席位顺序必须与切人序列完全一致")
	assert_equal(overlay.z_index, 500, "6 轮压力打压结束后 TurnHandoverOverlay.z_index 不得发生漂移")

	await _unmount_and_free(main)
