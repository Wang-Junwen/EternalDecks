# tests/qa/test_qa_task_104_board_presenters.gd
# Task #104 (BoardView 瘦身与 Presenter 契约统一) 独立异源 QA 验收套件
class_name TestQATask104BoardPresenters
extends TestCase

const BoardViewPrefab: PackedScene = preload("res://scenes/board/BoardView.tscn")
const UIGeometryAuditor = preload("res://tests/framework/ui_geometry_auditor.gd")

const PRESENTER_NAMES := [
	"BoardTopBarPresenter",
	"BoardSeatPresenter",
	"BoardFeedbackPresenter",
	"BoardInputRouter",
	"BoardTerrainPresenter",
	"BoardRiverPresenter",
	"BoardWorkshopPresenter",
	"BoardHandPresenter",
	"BoardRevivalCoordinator",
]

func _init() -> void:
	super("【QA-104】BoardView 瘦身与 9 大 Presenter 契约独立验收")

func _mount_1080p(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.content_scale_factor = 1.0
		tree.root.size = Vector2i(1920, 1080)
		tree.root.add_child(node)
		if node is Control:
			var ctrl := node as Control
			ctrl.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			ctrl.position = Vector2.ZERO
			ctrl.size = Vector2(1920, 1080)
		await tree.process_frame
		await tree.process_frame
	return node

func _unmount_and_free(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func _make_left_click() -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(10, 10)
	return ev

func _make_right_click() -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	return ev

func _make_esc_key() -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	ev.echo = false
	return ev

func run_tests() -> void:
	await _test_01_static_architecture_and_isolation()
	await _test_02_reinit_three_times_and_signal_leak_guard()
	await _test_03_1080p_blackbox_flows_and_geometry_audit()
	await _test_04_hover_tips_fix_detached_facade_and_stress()

## 1. AC-1 & AC-2: 静态体量、节点引用规范、TSC层级兼容性与 Presenter 横向零耦合盲审
func _test_01_static_architecture_and_isolation() -> void:
	print("  >>> [QA-104-01] AC-1/AC-2 体量红线、%UniqueName 与横向零耦合静态盲审")
	var bv_src := FileAccess.get_file_as_string("res://scenes/board/BoardView.gd")
	assert_false(bv_src.is_empty(), "BoardView.gd 必须可读")

	var raw_lines := bv_src.split("\n")
	var physical_lines := raw_lines.size()
	if physical_lines > 0 and raw_lines[physical_lines - 1].strip_edges() == "":
		physical_lines -= 1
	assert_true(physical_lines <= 400, "BoardView.gd 物理行数 (%d) 必须 <= 400 行" % physical_lines)
	assert_false(bv_src.contains("RootMargin"), "BoardView.gd 严禁包含 RootMargin 长路径查找")
	assert_false(bv_src.contains("const TERRAIN_DISPLAY_CONFIG"), "BoardView.gd 必须删除冗余 TERRAIN_DISPLAY_CONFIG 常量")
	assert_false(bv_src.contains("func _ensure_nodes"), "BoardView.gd 必须已移除旧版 137 行 _ensure_nodes()")

	var base_src := FileAccess.get_file_as_string("res://scenes/board/presenters/BoardPresenterBase.gd")
	assert_false(base_src.is_empty(), "BoardPresenterBase.gd 必须存在")
	for required_sig in ["signal feedback_requested", "signal tooltip_requested", "signal tooltip_canceled", "signal refresh_requested"]:
		assert_true(base_src.contains(required_sig), "BoardPresenterBase 必须声明 %s" % required_sig)
	for required_fn in ["func setup(", "func render(", "func dispose(", "func _on_setup(", "func _on_render(", "func _on_dispose("]:
		assert_true(base_src.contains(required_fn), "BoardPresenterBase 必须定义 %s" % required_fn)

	for p_name: String in PRESENTER_NAMES:
		var path := "res://scenes/board/presenters/%s.gd" % p_name
		var src := FileAccess.get_file_as_string(path)
		assert_false(src.is_empty(), "%s 文件必须存在" % path)
		assert_true(src.contains("extends BoardPresenterBase"), "%s 必须继承 BoardPresenterBase" % p_name)
		assert_true(src.contains("func _on_setup("), "%s 必须实现 _on_setup()" % p_name)
		assert_true(src.contains("func _on_render("), "%s 必须实现 _on_render()" % p_name)
		assert_true(src.contains("func _on_dispose("), "%s 必须实现 _on_dispose()" % p_name)
		assert_false(src.contains("RootMargin"), "%s 严禁存在 RootMargin 长路径" % p_name)

		for other_name: String in PRESENTER_NAMES:
			if other_name == p_name:
				continue
			assert_false(src.contains(other_name), "%s 不得横向引用兄弟类名 %s" % [p_name, other_name])

		for prop_access in [
			"top_bar_presenter", "seat_presenter", "feedback_presenter", "input_router",
			"terrain_presenter", "river_presenter", "workshop_presenter", "hand_presenter", "revival_coordinator"
		]:
			assert_false(src.contains("." + prop_access), "%s 不得通过 .%s 跨区访问兄弟 Presenter" % [p_name, prop_access])

	# 验证 BoardView.tscn 原有层级与节点名未被破坏，且 %UniqueName 生效
	var probe_board := BoardViewPrefab.instantiate() as BoardView
	assert_not_null(probe_board, "BoardView.tscn 必须成功实例化")
	assert_not_null(probe_board.get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/VSeparator"), "BoardView.tscn 原有 VSeparator 路径必须保留")
	assert_not_null(probe_board.get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection"), "BoardView.tscn 原有 RiverSection 路径必须保留")
	for uniq in ["%StageTitleLabel", "%TurnLabel", "%StarTrack", "%Row0", "%Row1", "%Row2", "%BtnRecipe1", "%BtnRecipe8", "%UniversalHoverTooltip"]:
		assert_not_null(probe_board.get_node_or_null(uniq), "BoardView.tscn 必须已启用唯一名 %s" % uniq)
	probe_board.free()

## 2. AC-2: 连续 3 次重开（跨单人/多人模式切换）、信号防累加与 dispose() 清理防泄漏打压
func _test_02_reinit_three_times_and_signal_leak_guard() -> void:
	print("  >>> [QA-104-02] 连续 3 次跨模式重开 setup()、信号连接数防膨胀与 dispose() 防泄漏验证")
	var board := BoardViewPrefab.instantiate() as BoardView
	await _mount_1080p(board)

	var configs: Array[StageRunConfig] = [
		StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE),
		StageRunConfig.create_multiplayer(4, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD),
		StageRunConfig.create_multiplayer(3, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.VETERAN),
	]

	var tracked_presenters: Array = []
	for round_idx in range(configs.size()):
		var eng := GameEngine.new()
		eng.initialize_stage_a(configs[round_idx], 200 + round_idx)
		board.setup(eng)
		# 等待至少 2 帧，让前一轮 queue_free() 的旧子节点彻底销毁
		await board.get_tree().process_frame
		await board.get_tree().process_frame

		var round_presenters := [
			board.top_bar_presenter, board.seat_presenter, board.feedback_presenter, board.input_router,
			board.terrain_presenter, board.river_presenter, board.workshop_presenter, board.hand_presenter, board.revival_coordinator
		]
		for p in round_presenters:
			assert_not_null(p, "第 %d 轮重开后 Presenter 不可为空" % (round_idx + 1))
			assert_true(p is BoardPresenterBase, "第 %d 轮重开后 Presenter 必须为 BoardPresenterBase 子类" % (round_idx + 1))
			assert_false(p._is_disposed, "第 %d 轮新 Presenter _is_disposed 应为 false" % (round_idx + 1))

		# 确认上一轮保存的旧 Presenter 已被 dispose
		for old_p in tracked_presenters:
			assert_true(old_p._is_disposed, "第 %d 轮重开后旧 Presenter 必须已被 dispose()" % (round_idx + 1))
		tracked_presenters = round_presenters

		# 验证 UI 子节点数量未发生叠加膨胀
		var star_box := board.get_node_or_null("%StarTrack") as HBoxContainer
		assert_equal(star_box.get_child_count(), 4, "第 %d 轮重开后 StarTrack 子节点必须严格为 4" % (round_idx + 1))
		assert_equal(board.river_slot_nodes.size(), 6, "第 %d 轮重开后河流槽必须为 6" % (round_idx + 1))
		var expected_players := configs[round_idx].player_count
		assert_equal(board.seat_panel_nodes.size(), expected_players, "第 %d 轮重开后席位面板数应为 %d" % [round_idx + 1, expected_players])
		var seat_widget_count := board.left_seats_container.get_child_count() + board.right_seats_container.get_child_count()
		assert_equal(seat_widget_count, expected_players, "第 %d 轮重开后两翼席位控件总数不叠加，应为 %d" % [round_idx + 1, expected_players])

		# 验证按钮与 Hover 信号连接数保持唯一，未随重复 setup 叠加
		assert_equal(board.btn_mode_play.pressed.get_connections().size(), 1, "第 %d 轮 btn_mode_play.pressed 连接数必须为 1" % (round_idx + 1))
		assert_equal(board.btn_mode_craft.pressed.get_connections().size(), 1, "第 %d 轮 btn_mode_craft.pressed 连接数必须为 1" % (round_idx + 1))
		assert_equal(board.btn_mode_give.pressed.get_connections().size(), 1, "第 %d 轮 btn_mode_give.pressed 连接数必须为 1" % (round_idx + 1))
		assert_equal(board.btn_recipe_basic.pressed.get_connections().size(), 1, "第 %d 轮 btn_recipe_basic.pressed 连接数必须为 1" % (round_idx + 1))
		assert_equal(star_box.mouse_entered.get_connections().size(), 1, "第 %d 轮 StarTrack.mouse_entered 连接数必须为 1" % (round_idx + 1))
		assert_equal(board.heart_count_label.mouse_entered.get_connections().size(), 1, "第 %d 轮 heart_count_label.mouse_entered 连接数必须为 1" % (round_idx + 1))
		assert_equal(board.river_slots_container.mouse_entered.get_connections().size(), 1, "第 %d 轮 river_slots_container.mouse_entered 连接数必须为 1" % (round_idx + 1))
		assert_equal(board.revival_area.shrine_slot_selected.get_connections().size(), 1, "第 %d 轮 shrine_slot_selected 连接数必须为 1" % (round_idx + 1))

	# 销毁 BoardView，验证 _exit_tree() 驱动全部 Presenter 完成 dispose()
	var final_presenters := tracked_presenters.duplicate()
	await _unmount_and_free(board)
	for p in final_presenters:
		assert_true(p._is_disposed, "BoardView 释放后所有 Presenter 必须已完成 dispose()")
		# dispose() 幂等性二次调用与销毁后 render() 空操作保护
		p.dispose()
		assert_true(p._is_disposed, "重复调用 dispose() 应保持幂等安全")

## 3. 1920x1080 端到端黑盒点击流 + 多状态 UIGeometryAuditor 几何审计
func _test_03_1080p_blackbox_flows_and_geometry_audit() -> void:
	print("  >>> [QA-104-03] 1920x1080 黑盒交互点击流、ESC/右键取消与全状态几何审计")
	# --- 场景 A: SOLO_GOLEMS 模式 ---
	var eng_solo := GameEngine.new()
	eng_solo.initialize_stage_a(StageRunConfig.create_solo_golems(), 42)
	var board := BoardViewPrefab.instantiate() as BoardView
	await _mount_1080p(board)
	board.setup(eng_solo)
	await board.get_tree().process_frame
	await board.get_tree().process_frame

	var audit_idle := UIGeometryAuditor.audit_tree(board, true)
	if not audit_idle.passed:
		for iss in audit_idle.issues:
			print("    ⚠️ Solo IDLE 几何问题: ", iss)
	assert_true(audit_idle.passed, "Solo IDLE 态 1920x1080 几何审计必须 100% 通过")

	# 找一张当前玩家手牌中的数字牌，通过真实 gui_input 左键触发选牌
	var cur_p := eng_solo.get_state().get_current_player()
	var number_cid: int = -1
	for cid in cur_p.hand:
		var c := eng_solo.get_state().get_card(cid)
		if c != null and c.definition != null and c.definition.card_type == CardDefinition.CardType.NUMBER:
			number_cid = cid
			break
	assert_true(number_cid >= 0, "起手应至少包含 1 张数字牌用于黑盒出牌测试")

	var card_view: Control = board.hand_card_nodes.get(number_cid, null) as Control
	assert_not_null(card_view, "活跃数字手牌必须在 hand_card_nodes 中存在视图")
	card_view.gui_input.emit(_make_left_click())
	await board.get_tree().process_frame

	assert_equal(board.state_machine.current_state, InputStateMachine.State.PLAY_MODE, "黑盒左键手牌后应进入 PLAY_MODE")
	assert_true(board.btn_cancel_action.visible, "PLAY_MODE 下取消按钮必须可见")
	assert_true(card_view.get("is_selected") == true, "PLAY_MODE 下被点击手牌必须处于选中态")

	var audit_play := UIGeometryAuditor.audit_tree(board, true)
	if not audit_play.passed:
		for iss in audit_play.issues:
			print("    ⚠️ Solo PLAY_MODE 几何问题: ", iss)
	assert_true(audit_play.passed, "Solo PLAY_MODE 态 1920x1080 几何审计必须 100% 通过")

	# 逆向取消测试：按 ESC 键回滚至 IDLE（依据 PRD #80，cancel_action 保留手牌浮起选中态）
	board._unhandled_input(_make_esc_key())
	await board.get_tree().process_frame
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "ESC 取消后必须回滚至 IDLE")
	assert_false(board.btn_cancel_action.visible, "回滚 IDLE 后取消按钮必须隐藏")
	assert_true(card_view.get("is_selected") == true, "PRD #80 安全撤销后手牌浮起选中态必须保留")

	# 再次点击同一张已选中手牌执行反选归零，随后重新点击进入 PLAY_MODE 并点击合法空槽出牌
	card_view.gui_input.emit(_make_left_click())
	await board.get_tree().process_frame
	assert_false(card_view.get("is_selected") == true, "反选手牌后选中高亮必须取消")
	card_view.gui_input.emit(_make_left_click())
	await board.get_tree().process_frame
	var legal_slot: CardSlot = null
	for row_arr in board.field_slot_nodes:
		for slot_node: CardSlot in row_arr:
			if slot_node.is_legal:
				legal_slot = slot_node
				break
		if legal_slot != null:
			break
	assert_not_null(legal_slot, "选中数字牌后场地上必须至少高亮 1 个合法空槽")
	var draw_before := cur_p.draw_pile.size()
	var turn_before := eng_solo.get_state().turn_count
	legal_slot.gui_input.emit(_make_left_click())
	await board.get_tree().process_frame

	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "成功落牌后状态机必须回到 IDLE")
	assert_false(cur_p.hand.has(number_cid), "落牌后已打出的卡牌必须离开原席位手牌")
	assert_equal(cur_p.draw_pile.size(), draw_before - 1, "落牌回合结束后自动补抽 1 张，原席位牌库应减 1")
	assert_equal(eng_solo.get_state().turn_count, turn_before + 1, "成功落牌后回合数必须推进 +1")
	assert_equal(legal_slot.current_card_id, number_cid, "被点击的场地卡槽必须已挂载出牌视图")

	# 唤醒 1 位未净化神明至复苏神殿后，黑盒点击制作宝石按钮进入 CRAFT_MODE 并审计几何
	var solo_st := eng_solo.get_state()
	if solo_st.revival_shrine.is_empty():
		var test_et_id: StringName = &"ET_PHOENIX"
		var test_et := solo_st.get_eternal(test_et_id)
		if test_et != null:
			test_et.status = EternalState.Status.REVIVED
			solo_st.revival_shrine.append(test_et_id)
			board.refresh_all()
			await board.get_tree().process_frame

	board.btn_mode_craft.pressed.emit()
	await board.get_tree().process_frame
	assert_equal(board.state_machine.current_state, InputStateMachine.State.CRAFT_MODE, "神殿有未解咒神明时点击制作宝石按钮应进入 CRAFT_MODE")
	assert_true(board.btn_confirm_craft.visible, "CRAFT_MODE 下确认合成按钮必须可见")
	var audit_craft := UIGeometryAuditor.audit_tree(board, true)
	assert_true(audit_craft.passed, "CRAFT_MODE 1920x1080 几何审计必须 100% 通过")

	# 右键取消回滚
	board._unhandled_input(_make_right_click())
	await board.get_tree().process_frame
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "右键取消后 CRAFT_MODE 应回到 IDLE")

	# 黑盒点击弃牌漩涡打开弹窗并审计几何
	board.vortex_slot.inspect_requested.emit()
	await board.get_tree().process_frame
	assert_not_null(board.vortex_inspect_dialog, "点击漩涡查看必须创建 VortexInspectDialog")
	assert_true(board.vortex_inspect_dialog.visible, "VortexInspectDialog 必须可见")
	var audit_vortex := UIGeometryAuditor.audit_tree(board, true)
	assert_true(audit_vortex.passed, "VortexInspectDialog 展开态 1920x1080 几何审计必须 100% 通过")
	board.vortex_inspect_dialog.hide()

	# 模拟营地奖励悬浮横幅激活态几何审计
	eng_solo.get_state().phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
	eng_solo.get_state().pending_camp_reward_seat = eng_solo.get_state().current_seat_id
	board.refresh_all()
	await board.get_tree().process_frame
	assert_true(board.camp_guidance_banner.visible, "AWAITING_CAMP_REWARD_TARGET 阶段 CampGuidanceBanner 必须显示")
	var audit_camp := UIGeometryAuditor.audit_tree(board, true)
	assert_true(audit_camp.passed, "CampGuidanceBanner 展开态 1920x1080 几何审计必须 100% 通过")

	await _unmount_and_free(board)

	# --- 场景 B: 4 人本地多人模式 (GIVE_MODE 与双翼席位交互) ---
	var eng_4p := GameEngine.new()
	eng_4p.initialize_stage_a(StageRunConfig.create_multiplayer(4), 99)
	var board_4p := BoardViewPrefab.instantiate() as BoardView
	await _mount_1080p(board_4p)
	board_4p.setup(eng_4p)
	await board_4p.get_tree().process_frame
	await board_4p.get_tree().process_frame

	board_4p.btn_mode_give.pressed.emit()
	await board_4p.get_tree().process_frame
	assert_equal(board_4p.state_machine.current_state, InputStateMachine.State.GIVE_MODE, "4人局点击传递卡牌按钮应进入 GIVE_MODE")
	assert_true(board_4p.give_sub_panel.visible, "GIVE_MODE 下 give_sub_panel 必须可见")
	assert_true(board_4p.give_target_label.text.contains("未选择"), "初始未选传牌目标时 give_target_label 应显示未选择")

	var cur_sid := eng_4p.get_state().current_seat_id
	var target_seat_panel: PlayerSeatPanel = null
	var target_seat_id: int = -1
	for sid in board_4p.seat_panel_nodes:
		var sp: PlayerSeatPanel = board_4p.seat_panel_nodes[sid]
		if sid != cur_sid:
			assert_true(sp.is_targetable, "GIVE_MODE 下非当前玩家席位 %d 必须高亮可选" % sid)
			if target_seat_panel == null:
				target_seat_panel = sp
				target_seat_id = sid
		else:
			assert_false(sp.is_targetable, "GIVE_MODE 下当前玩家自身席位不可作为传牌目标")

	var audit_give := UIGeometryAuditor.audit_tree(board_4p, true)
	assert_true(audit_give.passed, "4 人局 GIVE_MODE 1920x1080 几何审计必须 100% 通过")

	assert_not_null(target_seat_panel, "必须找到至少 1 个其他玩家席位面板")
	target_seat_panel.gui_input.emit(_make_left_click())
	await board_4p.get_tree().process_frame
	var expected_name := eng_4p.get_state().get_player(target_seat_id).seat_name
	assert_true(board_4p.give_target_label.text.contains(expected_name), "点击席位面板后 give_target_label 必须更新为目标名 %s" % expected_name)

	board_4p.btn_cancel_action.pressed.emit()
	await board_4p.get_tree().process_frame
	assert_equal(board_4p.state_machine.current_state, InputStateMachine.State.IDLE, "点击取消按钮后应恢复 IDLE")

	await _unmount_and_free(board_4p)

## 4. AC-3 & AC-4: 历史 Hover Tips 嵌套修复验证、未入树实例化兼容与逆向境界打压
func _test_04_hover_tips_fix_detached_facade_and_stress() -> void:
	print("  >>> [QA-104-04] AC-3 Hover Tips 修复、AC-4 未入树兼容门面与边界打压")
	# A. 未入树实例化 (不挂载进 SceneTree，不触发 _ready())
	var eng_detached := GameEngine.new()
	eng_detached.initialize_stage_a(StageRunConfig.create_solo_golems(), 77)
	var detached_board := BoardViewPrefab.instantiate() as BoardView
	detached_board.setup(eng_detached)

	assert_false(detached_board.is_inside_tree(), "此用例必须验证未入树状态")
	assert_not_null(detached_board.get_row_terrain_card(0), "未入树时 get_row_terrain_card(0) 不可为 null")
	assert_false(detached_board.get_row_terrain_name(0).is_empty(), "未入树时 get_row_terrain_name(0) 不可为空")
	assert_true(detached_board.get_row_terrain_deck_count(2) >= 0, "未入树时 get_row_terrain_deck_count(2) 应有效")

	var sample_cid: int = eng_detached.get_state().players[0].hand[0]
	var sample_cv := detached_board.create_card_view_for_instance(eng_detached.get_state().get_card(sample_cid))
	assert_not_null(sample_cv, "create_card_view_for_instance() 必须有效")
	sample_cv.free()

	# 兼容回调与属性透传验证
	detached_board.on_feedback_updated("兼容反馈测试", true)
	assert_equal(detached_board.rule_explanation_label.text, "兼容反馈测试", "on_feedback_updated 必须正常写入文案")
	detached_board.pending_revival_row = 1
	assert_equal(detached_board.revival_coordinator.pending_revival_row, 1, "pending_revival_row setter 必须透传至 revival_coordinator")
	detached_board._last_available_hearts = 2
	assert_equal(detached_board.seat_presenter.last_available_hearts, 2, "_last_available_hearts setter 必须透传至 seat_presenter")

	# 开局无未解咒神明时点击合成应被阻断；将 1 位神明置入神殿后应能通过兼容回调进入 CRAFT_MODE
	detached_board._on_btn_craft_pressed()
	assert_equal(detached_board.state_machine.current_state, InputStateMachine.State.IDLE, "开局神殿为空时 _on_btn_craft_pressed 应被前置守卫阻断")
	var det_st := eng_detached.get_state()
	var det_et := det_st.get_eternal(&"ET_PHOENIX")
	if det_et != null:
		det_et.status = EternalState.Status.REVIVED
		det_st.revival_shrine.append(&"ET_PHOENIX")
		detached_board.refresh_all()
	detached_board._on_btn_craft_pressed()
	assert_equal(detached_board.state_machine.current_state, InputStateMachine.State.CRAFT_MODE, "_on_btn_craft_pressed 兼容委托应有效")
	detached_board._on_btn_give_pressed()
	assert_equal(detached_board.state_machine.current_state, InputStateMachine.State.GIVE_MODE, "_on_btn_give_pressed 兼容委托应有效")
	detached_board._on_recipe_button_pressed(RuleEngine.RECIPE_1)
	assert_equal(detached_board.state_machine.current_state, InputStateMachine.State.CRAFT_MODE, "_on_recipe_button_pressed 兼容委托应有效")

	# 逆向边界：清空所有未解咒永恒者时点击合成应被前置守卫拦截并提示警告
	for et_id in eng_detached.get_state().eternals:
		var et: EternalState = eng_detached.get_state().eternals[et_id]
		et.status = EternalState.Status.PURIFIED
	detached_board.refresh_all()
	assert_true(detached_board.btn_mode_craft.disabled, "无未解咒永恒者时 btn_mode_craft 必须禁用")
	detached_board.state_machine.cancel_to_idle()
	detached_board._on_btn_craft_pressed()
	assert_equal(detached_board.state_machine.current_state, InputStateMachine.State.IDLE, "无未解咒永恒者时强调 _on_btn_craft_pressed 必须被守卫阻断保持 IDLE")
	assert_true(detached_board.rule_explanation_label.text.contains("无法合成"), "阻断提示文案必须送达规则标签")

	# 未入树释放不报空指针
	detached_board.free()

	# B. AC-3: 入树新局不经配方按钮悬停，直接悬停 4 大独立区域验证 Hover Tips
	var eng_tips := GameEngine.new()
	eng_tips.initialize_stage_a(StageRunConfig.create_solo_golems(), 88)
	var board_tips := BoardViewPrefab.instantiate() as BoardView
	await _mount_1080p(board_tips)
	board_tips.setup(eng_tips)
	await board_tips.get_tree().process_frame

	var star_box := board_tips.get_node_or_null("%StarTrack") as Control
	var checks := [
		[board_tips.river_slots_container, "生命之河"],
		[board_tips.river_rare_preview, "生命之河"],
		[board_tips.heart_count_label, "心心"],
		[star_box, "星"],
	]
	for item in checks:
		var ctrl: Control = item[0]
		var keyword: String = item[1]
		assert_not_null(ctrl, "Hover 目标控件 %s 必须存在" % keyword)
		board_tips.hover_tooltip.pending_data = null
		ctrl.mouse_entered.emit()
		assert_not_null(board_tips.hover_tooltip.pending_data, "直接悬停含 '%s' 控件必须触发 TooltipData" % keyword)
		assert_true(board_tips.hover_tooltip.pending_data.title.contains(keyword) or board_tips.hover_tooltip.pending_data.subtitle.contains(keyword) or board_tips.hover_tooltip.pending_data.description.contains(keyword), "生成的 TooltipData 内容必须匹配区域 '%s'" % keyword)
		ctrl.mouse_exited.emit()
		assert_true(board_tips.hover_tooltip.pending_data == null, "移出 '%s' 后必须取消待展示 Tooltip" % keyword)

	await _unmount_and_free(board_tips)
