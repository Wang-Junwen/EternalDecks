# tests/qa/test_qa_task_114_givemode_highlight.gd
# Task #114【优化】传递卡牌-被选中玩家显示不明确 — 独立异源 QA 验收套件
# 严格依据 docs/designer/PRD_114_GiveMode_Player_Highlight.md (AC-1 ~ AC-7) 与官方母本规则，
# 从真实 BoardView 场景入口执行黑盒点击流、四态互斥视觉校验、SOLO_GOLEMS 魔像托盘闭环、
# 骷髅税与 GiveSubPanel 就绪门控、刷新防冲刷、30 轮泄漏打压、1920x1080 几何审计与 zh_CN/en 双语审计。
class_name TestQATask114GiveModeHighlight
extends "res://tests/framework/test_case.gd"

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const UIGeometryAuditorScript := preload("res://tests/framework/ui_geometry_auditor.gd")
const LocalizationKeysScript := preload("res://scripts/presentation/LocalizationKeys.gd")

func _init() -> void:
	super._init("【QA-114】传递卡牌模式四态互斥高亮与魔像/面板闭环独立验收套件")

func run_tests() -> void:
	var orig_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")

	await test_qa_114_01_multiplayer_four_role_exclusivity_and_switching()
	await test_qa_114_02_solo_golems_tray_interaction_banner_isolation_and_refresh_guard()
	await test_qa_114_03_give_subpanel_gating_and_skeleton_tax()
	await test_qa_114_04_thirty_cycle_stress_geometry_1080p_and_bilingual_audit()

	TranslationServer.set_locale(orig_locale)

# ==============================================================================
# 通用舞台与黑盒交互辅助工具
# ==============================================================================
func _mount_board(engine: GameEngine) -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.size = Vector2i(1920, 1080)
	var stage := Control.new()
	stage.name = "QA114Stage"
	stage.custom_minimum_size = Vector2(1920, 1080)
	stage.size = Vector2(1920, 1080)
	tree.root.add_child(stage)

	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	stage.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await tree.process_frame
	await tree.process_frame
	board.setup(engine)
	await tree.process_frame
	await tree.process_frame
	return {"stage": stage, "board": board}

func _unmount_stage(stage: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if stage != null and is_instance_valid(stage):
		if stage.get_parent() != null:
			stage.get_parent().remove_child(stage)
		stage.queue_free()
	if tree != null:
		await tree.process_frame
		await tree.process_frame
		await tree.process_frame

func _click_control_left(ctrl: Control) -> void:
	if ctrl == null:
		return
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = ctrl.size * 0.5
	ctrl.gui_input.emit(ev)

func _press_button(btn: Button) -> void:
	if btn != null and not btn.disabled:
		btn.pressed.emit()

func _send_escape_key(board: BoardView) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	ev.echo = false
	board._unhandled_input(ev)

func _get_seat_style(sp: PlayerSeatPanel) -> StyleBoxFlat:
	if sp == null or sp.bg_panel == null:
		return null
	return sp.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat

func _get_golem_style(panel: PanelContainer) -> StyleBoxFlat:
	if panel == null:
		return null
	return panel.get_theme_stylebox("panel") as StyleBoxFlat

func _colors_approx_equal(a: Color, b: Color, eps: float = 0.02) -> bool:
	return absf(a.r - b.r) <= eps and absf(a.g - b.g) <= eps and absf(a.b - b.b) <= eps and absf(a.a - b.a) <= eps

func _collect_raw_ui_key_hits(root_node: Node) -> Array[String]:
	var hits: Array[String] = []
	var key_re := RegEx.new()
	key_re.compile("\\bUI_[A-Z0-9_]+\\b")
	_scan_ui_keys_recursive(root_node, key_re, hits)
	return hits

func _scan_ui_keys_recursive(node: Node, key_re: RegEx, hits: Array[String]) -> void:
	if node == null:
		return
	if node is Control:
		var ctrl := node as Control
		var tt := ctrl.tooltip_text if ctrl.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED else ctrl.atr(ctrl.tooltip_text)
		if tt != "" and key_re.search(tt) != null:
			hits.append("%s.tooltip_text=%s" % [ctrl.name, tt])
	if node is Label:
		var lbl := node as Label
		var txt := lbl.text if lbl.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED else lbl.atr(lbl.text)
		if txt != "" and key_re.search(txt) != null:
			hits.append("%s.text=%s" % [lbl.name, txt])
	elif node is Button:
		var btn := node as Button
		var btxt := btn.text if btn.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED else btn.atr(btn.text)
		if btxt != "" and key_re.search(btxt) != null:
			hits.append("%s.text=%s" % [btn.name, btxt])
	for ch in node.get_children():
		_scan_ui_keys_recursive(ch, key_re, hits)

# ==============================================================================
# 用例 1: 多人模式 (4人局) 黑盒点击流与四态互斥视觉区分 (AC-1, AC-2, AC-3)
# ==============================================================================
func test_qa_114_01_multiplayer_four_role_exclusivity_and_switching() -> void:
	print("\n>>> [QA-114-01] 多人模式 4 态互斥视觉区分与点击切换/自传阻断验证")
	var cfg := StageRunConfig.create_multiplayer(4, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	var engine := GameEngine.new()
	engine.initialize_stage_a(cfg, 101)
	var ctx := await _mount_board(engine)
	var stage: Control = ctx["stage"]
	var board: BoardView = ctx["board"]
	var tree := Engine.get_main_loop() as SceneTree

	# 监听信号与反馈
	var selection_events: Array = []
	board.state_machine.give_target_selection_changed.connect(
		func(eligibles: Array[int], sel: int):
			selection_events.append({"eligibles": eligibles.duplicate(), "selected": sel})
	)
	var warning_msgs: Array[String] = []
	board.state_machine.feedback_updated.connect(
		func(txt: String, is_warn: bool):
			if is_warn:
				warning_msgs.append(txt)
	)

	var seats: Dictionary = board.seat_panel_nodes
	assert_equal(seats.size(), 4, "4人局应构建 4 个 PlayerSeatPanel")
	var sp0: PlayerSeatPanel = seats[0]
	var sp1: PlayerSeatPanel = seats[1]
	var sp2: PlayerSeatPanel = seats[2]
	var sp3: PlayerSeatPanel = seats[3]

	# 1. 黑盒点击进入传牌模式 (AC-1: 未选目标态)
	_press_button(board.btn_mode_give)
	await tree.process_frame

	assert_equal(board.state_machine.current_state, InputStateMachine.State.GIVE_MODE, "点击传牌按钮应进入 GIVE_MODE")
	assert_equal(board.state_machine.selected_give_target_seat, -1, "刚进入 GIVE_MODE 时 selected_give_target_seat 必须为 -1")
	assert_true(selection_events.size() >= 1, "应发射 give_target_selection_changed 信号")
	assert_equal(selection_events[-1]["selected"], -1, "信号中 selected_seat_id 应为 -1")
	assert_equal(selection_events[-1]["eligibles"].size(), 3, "4人局可选目标席位应有 3 个")

	# 发起方席位 0: 帝皇金 + 皇冠 + 传出卡牌文案 + 非可点击目标
	assert_equal(sp0.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.SENDER_SELF, "发起方应为 SENDER_SELF")
	assert_false(sp0.is_targetable, "发起方不可被选为传牌目标")
	assert_false(sp0.is_give_selected, "发起方 is_give_selected 必须为 false")
	assert_true(sp0.crown_badge.visible, "发起方必须保留皇冠挂件")
	assert_false(sp0.target_pointer_arrow.visible, "发起方严禁显示传牌箭头")
	var sb0 := _get_seat_style(sp0)
	assert_not_null(sb0, "发起方 StyleBoxFlat 存在")
	assert_true(_colors_approx_equal(sb0.border_color, ThemeStyles.COLOR_ACTIVE_SEAT_GOLD), "发起方边框保持帝皇金 #FFD700")
	assert_equal(sb0.border_width_bottom, 3, "发起方边框厚度为 3px")
	assert_equal(sb0.shadow_size, 14, "发起方外发光为 14px")
	assert_true(sp0.turn_indicator.text.contains("传出"), "发起方指示器应提示传出卡牌")

	# 全部队友席位 1/2/3: 翡翠脉冲 #00FF88 + ▼ 点击传牌给TA (兼容 Task #80)
	for sid in [1, 2, 3]:
		var sp: PlayerSeatPanel = seats[sid]
		assert_equal(sp.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.CANDIDATE, "未选目标时席位 %d 应为 CANDIDATE" % sid)
		assert_true(sp.is_targetable, "队友席位 %d 应为 is_targetable=true" % sid)
		assert_false(sp.is_give_selected, "未选目标时席位 %d is_give_selected=false" % sid)
		assert_false(sp.crown_badge.visible, "队友席位 %d 隐藏皇冠" % sid)
		assert_true(sp.target_pointer_arrow.visible, "队友席位 %d 显示目标箭头" % sid)
		assert_false(sp.selected_badge_bg.visible, "未选目标时席位 %d 胶囊底必须隐藏" % sid)
		assert_equal(sp.arrow_label.text, "▼ 点击传牌给TA", "未选目标时席位 %d 箭头文案兼容 Task #80" % sid)
		assert_not_null(sp.pulse_tween, "未选目标时席位 %d 应启动呼吸脉冲 Tween" % sid)
		assert_true(sp.pulse_tween.is_valid(), "未选目标时席位 %d 呼吸脉冲 Tween 有效" % sid)
		assert_not_null(sp.arrow_tween, "未选目标时席位 %d 应启动箭头跳动 Tween" % sid)
		var sb := _get_seat_style(sp)
		assert_true(_colors_approx_equal(sb.border_color, ThemeStyles.COLOR_GIVE_TARGET_EMERALD), "席位 %d 边框为翡翠绿 #00FF88" % sid)
		assert_equal(sb.border_width_bottom, 3, "席位 %d 边框宽度为 3px" % sid)
		assert_equal(sb.shadow_size, 20, "席位 %d 外发光为 20px" % sid)

	# 2. 黑盒左键点击队友席位 1 -> 验证 AC-2 四态强对比区分
	_click_control_left(sp1)
	await tree.process_frame

	assert_equal(board.state_machine.selected_give_target_seat, 1, "点击席位 1 后选中目标应为 1")
	assert_equal(selection_events[-1]["selected"], 1, "give_target_selection_changed 应发射 selected=1")

	# 席位 1: SELECTED_TARGET
	assert_equal(sp1.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.SELECTED_TARGET, "席位 1 应进入 SELECTED_TARGET")
	assert_true(sp1.is_give_selected, "席位 1 is_give_selected=true")
	assert_true(sp1.is_targetable, "席位 1 保持 is_targetable=true")
	assert_false(sp1.crown_badge.visible, "席位 1 隐藏皇冠")
	assert_true(sp1.target_pointer_arrow.visible, "席位 1 顶部指针保持可见")
	assert_true(sp1.selected_badge_bg.visible, "席位 1 激活实心胶囊背景")
	assert_equal(sp1.arrow_label.text, "✔ 已选中 · 接收此牌", "席位 1 顶部显示已选中接收文")
	assert_equal(sp1.turn_indicator.text, "✔ 【已选为接收方】", "席位 1 内部指示器显示已选为接收方")
	assert_true(sp1.pulse_tween == null, "已选中目标严禁继续呼吸脉冲")
	assert_true(sp1.arrow_tween == null, "已选中目标严禁继续上下跳动")
	assert_true(sp1.scale.is_equal_approx(Vector2(1.03, 1.03)), "已选中目标稳定放大 1.03x")
	assert_true(sp1.pivot_offset.is_equal_approx(sp1.size * 0.5), "pivot_offset 必须位于中心以保证对称缩放")
	var sb1 := _get_seat_style(sp1)
	assert_true(_colors_approx_equal(sb1.border_color, ThemeStyles.COLOR_GIVE_SELECTED_BORDER), "席位 1 边框为亮白翡翠 #7CFFC4")
	assert_equal(sb1.border_width_bottom, 4, "席位 1 边框厚度为 4px")
	assert_equal(sb1.shadow_size, 22, "席位 1 外发光为 22px")

	# 落选队友席位 2 和 3: 退隐降噪
	for dim_sid in [2, 3]:
		var sp_dim: PlayerSeatPanel = seats[dim_sid]
		assert_equal(sp_dim.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.CANDIDATE, "落选席位 %d 仍为 CANDIDATE" % dim_sid)
		assert_false(sp_dim.is_give_selected, "落选席位 %d is_give_selected=false" % dim_sid)
		assert_true(sp_dim.is_targetable, "落选席位 %d 仍可点击切换" % dim_sid)
		assert_false(sp_dim.target_pointer_arrow.visible, "落选席位 %d 必须隐藏跳动箭头" % dim_sid)
		assert_false(sp_dim.selected_badge_bg.visible, "落选席位 %d 隐藏胶囊背景" % dim_sid)
		assert_true(sp_dim.pulse_tween == null, "落选席位 %d 必须停止脉冲" % dim_sid)
		assert_true(sp_dim.arrow_tween == null, "落选席位 %d 必须停止箭头跳动" % dim_sid)
		assert_equal(sp_dim.turn_indicator.text, "点击切换目标", "落选席位 %d 显示点击切换目标" % dim_sid)
		var sb_dim := _get_seat_style(sp_dim)
		assert_equal(sb_dim.shadow_size, 0, "落选席位 %d 必须彻底熄灭外发光" % dim_sid)
		assert_equal(sb_dim.border_width_bottom, 1, "落选席位 %d 边框退隐为 1px" % dim_sid)
		assert_true(_colors_approx_equal(sb_dim.border_color, ThemeStyles.COLOR_GIVE_DIM_BORDER), "落选席位 %d 边框为暗灰绿" % dim_sid)
		assert_true(_colors_approx_equal(sp_dim.bg_panel.modulate, ThemeStyles.COLOR_GIVE_DIM_MODULATE), "落选席位 %d 应用退隐调暗" % dim_sid)

	# 退隐候选 Hover 临时提亮与恢复
	sp2.mouse_entered.emit()
	await tree.process_frame
	var sb2_hover := _get_seat_style(sp2)
	assert_equal(sb2_hover.border_width_bottom, 2, "退隐候选 Hover 时边框升为 2px")
	assert_true(_colors_approx_equal(sb2_hover.border_color, ThemeStyles.COLOR_GIVE_HOVER_BORDER), "退隐候选 Hover 时边框临时提亮")
	sp2.mouse_exited.emit()
	await tree.process_frame
	var sb2_unhover := _get_seat_style(sp2)
	assert_equal(sb2_unhover.border_width_bottom, 1, "移出退隐候选后边框恢复 1px")

	# 发起方席位 0 不受影响
	assert_equal(sp0.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.SENDER_SELF, "选定队友后发起方保持 SENDER_SELF")
	assert_true(sp0.crown_badge.visible, "选定队友后发起方保持皇冠")

	# 3. 切换目标至席位 2 + 非法自传阻断 + 非法越界席位防御 + 幂等重点击 (AC-3)
	_click_control_left(sp2)
	await tree.process_frame
	assert_equal(board.state_machine.selected_give_target_seat, 2, "点击席位 2 后应切换选中为席位 2")
	assert_equal(sp2.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.SELECTED_TARGET, "席位 2 晋升为 SELECTED_TARGET")
	assert_equal(sp1.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.CANDIDATE, "原席位 1 退回 CANDIDATE")
	assert_false(sp1.target_pointer_arrow.visible, "原席位 1 退出选中后箭头应隐藏")
	assert_equal(_get_seat_style(sp1).shadow_size, 0, "原席位 1 退出选中后光晕熄灭")
	assert_true(board.give_target_label.text.contains("Player 3"), "TargetLabel 同步更新为席位 2 (Player 3)")

	# 误点击发起方自身席位 0
	var warn_before := warning_msgs.size()
	_click_control_left(sp0)
	await tree.process_frame
	assert_true(warning_msgs.size() > warn_before, "点击自身席位必须弹出警示反馈")
	assert_equal(board.state_machine.selected_give_target_seat, 2, "误点自身席位不得改变已选目标 2")
	assert_equal(sp2.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.SELECTED_TARGET, "席位 2 仍保持 SELECTED_TARGET")

	# 非法席位 ID 注入防御
	warn_before = warning_msgs.size()
	board.state_machine.set_give_target_seat(99)
	await tree.process_frame
	assert_true(warning_msgs.size() > warn_before, "传入无效席位 99 必须给出警告提示")
	assert_equal(board.state_machine.selected_give_target_seat, 2, "非法席位 99 不得污染已选目标 2")

	# 幂等重复点击当前已选席位 2
	_click_control_left(sp2)
	await tree.process_frame
	assert_equal(board.state_machine.selected_give_target_seat, 2, "重复点击已选中目标应保持幂等选中")
	assert_equal(sp2.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.SELECTED_TARGET, "重复点击后席位 2 仍为 SELECTED_TARGET")

	await _unmount_stage(stage)

# ==============================================================================
# 用例 2: SOLO_GOLEMS 单人魔像托盘传牌闭环、MummyBanner 隔离与刷新防冲刷 (AC-4, AC-5)
# ==============================================================================
func test_qa_114_02_solo_golems_tray_interaction_banner_isolation_and_refresh_guard() -> void:
	print("\n>>> [QA-114-02] SOLO_GOLEMS 魔像托盘传牌点击闭环、Banner 隔离与刷新防冲刷验证")
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	var engine := GameEngine.new()
	engine.initialize_stage_a(cfg, 202)
	var ctx := await _mount_board(engine)
	var stage: Control = ctx["stage"]
	var board: BoardView = ctx["board"]
	var tree := Engine.get_main_loop() as SceneTree

	var golem_panels: Dictionary = board.hand_presenter.golem_panel_nodes
	assert_equal(golem_panels.size(), 3, "SOLO_GOLEMS 必须渲染 3 个魔像托盘面板")

	# 校验初始阶段 GiveBanner 与 MummyBanner 均处于隐藏状态
	for sid in [0, 1, 2]:
		var gp: PanelContainer = golem_panels[sid]
		var mummy_b := gp.get_node_or_null("Margin/VBox/MummyBanner") as Label
		var give_b := gp.get_node_or_null("Margin/VBox/GiveBanner") as Label
		assert_not_null(mummy_b, "魔像 %d 必须保留 MummyBanner 节点" % sid)
		assert_not_null(give_b, "魔像 %d 必须预建 GiveBanner 节点" % sid)
		assert_false(mummy_b.visible, "常规阶段魔像 %d MummyBanner 必须隐藏" % sid)
		assert_false(give_b.visible, "常规阶段魔像 %d GiveBanner 必须隐藏" % sid)

	# 进入 GIVE_MODE
	_press_button(board.btn_mode_give)
	await tree.process_frame
	assert_equal(board.state_machine.current_state, InputStateMachine.State.GIVE_MODE, "SOLO_GOLEMS 应进入 GIVE_MODE")

	var gp0: PanelContainer = golem_panels[0]
	var gp1: PanelContainer = golem_panels[1]
	var gp2: PanelContainer = golem_panels[2]
	var gb0 := gp0.get_node("Margin/VBox/GiveBanner") as Label
	var gb1 := gp1.get_node("Margin/VBox/GiveBanner") as Label
	var gb2 := gp2.get_node("Margin/VBox/GiveBanner") as Label

	# 未选目标态校核
	assert_true(gb0.visible and gb0.text.contains("传出方"), "Golem 0 GiveBanner 应提示传出方")
	assert_true(gb1.visible and gb1.text.contains("点击此魔像设为接收目标"), "Golem 1 GiveBanner 应提示待选接收目标")
	assert_true(gb2.visible and gb2.text.contains("点击此魔像设为接收目标"), "Golem 2 GiveBanner 应提示待选接收目标")
	assert_true(_colors_approx_equal(_get_golem_style(gp1).border_color, ThemeStyles.COLOR_GIVE_TARGET_EMERALD), "未选目标时 Golem 1 边框为翡翠绿")
	assert_equal(_get_golem_style(gp1).shadow_size, 14, "未选目标时 Golem 1 shadow_size=14")

	# 1. 黑盒点击 Golem 1 的“非当前手牌区卡牌”选中 Golem 1
	var cards_row1 := gp1.get_node("Margin/VBox/CardsRow") as HBoxContainer
	assert_true(cards_row1.get_child_count() > 0, "Golem 1 应有手牌视图")
	var inactive_card1 := cards_row1.get_child(0) as Control
	_click_control_left(inactive_card1)
	await tree.process_frame

	assert_equal(board.state_machine.selected_give_target_seat, 1, "点击次要魔像手牌应直接选定 Golem 1 为传牌目标")
	assert_true(_colors_approx_equal(_get_golem_style(gp1).border_color, ThemeStyles.COLOR_GIVE_SELECTED_BORDER), "Golem 1 选中后边框变为亮白翡翠 #7CFFC4")
	assert_equal(_get_golem_style(gp1).border_width_bottom, 4, "Golem 1 选中后边框为 4px")
	assert_equal(_get_golem_style(gp1).shadow_size, 18, "Golem 1 选中后 shadow_size=18")
	assert_equal(gb1.text, "✔ 已选中 · 接收此牌", "Golem 1 GiveBanner 显示已选中接收此牌")
	var title1 := gp1.get_node("Margin/VBox/TopRow/TitleLabel") as Label
	assert_true(title1.text.contains("[接收目标]"), "Golem 1 TitleLabel 标注 [接收目标]")

	# Golem 2 应同时退隐
	assert_equal(_get_golem_style(gp2).shadow_size, 0, "Golem 2 退隐后 shadow_size=0")
	assert_equal(_get_golem_style(gp2).border_width_bottom, 1, "Golem 2 退隐后边框 1px")
	assert_equal(gb2.text, "点击切换为接收目标", "Golem 2 GiveBanner 提示点击切换为接收目标")

	# 非木乃伊阶段 MummyBanner 绝对不可误显
	for sid in [0, 1, 2]:
		var mb := golem_panels[sid].get_node("Margin/VBox/MummyBanner") as Label
		assert_false(mb.visible, "GIVE_MODE 下魔像 %d MummyBanner 必须保持隐藏" % sid)

	# 2. 黑盒点击 Golem 2 面板背景切换接收目标
	_click_control_left(gp2)
	await tree.process_frame
	assert_equal(board.state_machine.selected_give_target_seat, 2, "点击 Golem 2 面板背景应切换目标为 Golem 2")
	assert_equal(gb2.text, "✔ 已选中 · 接收此牌", "Golem 2 GiveBanner 更新为已选中")
	assert_equal(gb1.text, "点击切换为接收目标", "Golem 1 GiveBanner 退隐为点击切换")

	# 3. AC-5 刷新防冲刷测试：已选目标 2 期间调用 refresh_all()
	board.refresh_all()
	await tree.process_frame
	assert_equal(board.state_machine.selected_give_target_seat, 2, "refresh_all() 后目标 2 不得丢失")
	assert_equal(int(gp2.get_meta("give_role", -1)), PlayerSeatPanel.GiveHighlightRole.SELECTED_TARGET, "refresh_all() 后 Golem 2 仍保持 SELECTED_TARGET")
	assert_true(_colors_approx_equal(_get_golem_style(gp2).border_color, ThemeStyles.COLOR_GIVE_SELECTED_BORDER), "refresh_all() 后 Golem 2 亮白翡翠边框必须保留")
	assert_equal(gb2.text, "✔ 已选中 · 接收此牌", "refresh_all() 后 Golem 2 GiveBanner 文案必须保留")
	assert_true(board.give_target_label.text.contains("Golem C"), "refresh_all() 后 TargetLabel 仍显示 Golem C")

	# 4. 选定 Golem 0 一张手牌并执行真实传牌，验证退出与全盘彻底复位
	var g0_player := engine.get_state().get_player(0)
	var g2_player := engine.get_state().get_player(2)
	var g0_deck_before := g0_player.draw_pile.size()
	var g2_hand_before := g2_player.hand.size()
	var card_to_give := g0_player.hand[0]
	var card_view0 := board.hand_presenter.hand_card_nodes.get(card_to_give) as Control
	assert_not_null(card_view0, "Golem 0 必须存在待传手牌节点")
	_click_control_left(card_view0)
	await tree.process_frame

	assert_false(board.btn_confirm_give.disabled, "选定手牌与接收魔像后 BtnConfirmGive 必须启用")
	_press_button(board.btn_confirm_give)
	await tree.process_frame
	await tree.process_frame

	assert_false(g0_player.hand.has(card_to_give), "传牌后 Golem 0 不再持有传出卡牌")
	assert_true(g2_player.hand.has(card_to_give), "传牌后 Golem 2 手牌必须收到该卡牌")
	assert_equal(g0_player.draw_pile.size(), g0_deck_before - 1, "回合结束后 Golem 0 从牌库补抽 1 张")
	assert_equal(g2_player.hand.size(), g2_hand_before + 1, "传牌后 Golem 2 手牌应加 1")
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "传牌完成后状态机应回到 IDLE")
	assert_false(board.give_sub_panel.visible, "传牌完成后 GiveSubPanel 必须隐藏")
	for sid in [0, 1, 2]:
		var gp_after: PanelContainer = golem_panels[sid]
		var gb_after := gp_after.get_node("Margin/VBox/GiveBanner") as Label
		var mb_after := gp_after.get_node("Margin/VBox/MummyBanner") as Label
		assert_false(gb_after.visible, "传牌完成后魔像 %d GiveBanner 必须复位隐藏" % sid)
		assert_false(mb_after.visible, "传牌完成后魔像 %d MummyBanner 必须复位隐藏" % sid)
		assert_equal(int(gp_after.get_meta("give_role", -1)), PlayerSeatPanel.GiveHighlightRole.NONE, "传牌完成后魔像 %d give_role 复位 NONE" % sid)

	# 5. 验证木乃伊抽牌阶段 GiveBanner 与 MummyBanner 互斥隔离
	engine.get_state().phase = GameState.Phase.AWAITING_MUMMY_DRAW
	board.refresh_all()
	await tree.process_frame
	var any_mummy_visible := false
	for sid in [0, 1, 2]:
		var gp_m: PanelContainer = golem_panels[sid]
		var mb_m := gp_m.get_node("Margin/VBox/MummyBanner") as Label
		var gb_m := gp_m.get_node("Margin/VBox/GiveBanner") as Label
		assert_false(gb_m.visible, "AWAITING_MUMMY_DRAW 时魔像 %d GiveBanner 必须隐藏" % sid)
		if mb_m.visible:
			any_mummy_visible = true
	assert_true(any_mummy_visible, "AWAITING_MUMMY_DRAW 时至少 1 个魔像 MummyBanner 应亮起")

	await _unmount_stage(stage)

# ==============================================================================
# 用例 3: GiveSubPanel 视觉配色与 BtnConfirmGive 就绪门控 (含骷髅税 CURSE_SKELETON_GIVE_TAX)
# ==============================================================================
func test_qa_114_03_give_subpanel_gating_and_skeleton_tax() -> void:
	print("\n>>> [QA-114-03] GiveSubPanel 配色与 BtnConfirmGive 就绪门控 (含骷髅重压税) 验证")
	var cfg := StageRunConfig.create_multiplayer(3, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	var engine := GameEngine.new()
	engine.initialize_stage_a(cfg, 303)
	# 激活骷髅永恒者诅咒 (CURSE_SKELETON_GIVE_TAX)
	var skel := engine.get_state().get_eternal(&"ET_SKELETON")
	assert_not_null(skel, "应存在永恒者 ET_SKELETON")
	skel.revive_into_shrine(0)
	engine.get_state().revival_shrine = [&"ET_SKELETON"]
	assert_true(engine.get_state().is_curse_active(CurseFilter.CURSE_SKELETON_GIVE_TAX), "应激活骷髅重压税诅咒")

	var ctx := await _mount_board(engine)
	var stage: Control = ctx["stage"]
	var board: BoardView = ctx["board"]
	var tree := Engine.get_main_loop() as SceneTree

	# 进入 GIVE_MODE
	_press_button(board.btn_mode_give)
	await tree.process_frame

	# 未选目标态 TargetLabel 配色应为警示琥珀而非误导暗红
	var tl_color := board.give_target_label.get_theme_color("font_color")
	assert_true(_colors_approx_equal(tl_color, ThemeStyles.COLOR_STATUS_WARNING), "未选目标时 TargetLabel 字色必须为 STATUS_WARNING (#F59E0B)")
	assert_true(board.btn_confirm_give.disabled, "未选牌未选目标时 BtnConfirmGive 必须禁用")
	assert_equal(board.btn_confirm_give.tooltip_text, tr(LocalizationKeysScript.UI_BOARD_GIVE_CONFIRM_DISABLED_TIP), "缺前置项时 tooltip 提示选牌与目标")

	# 先选中 1 张待传手牌 (仍无目标)
	var cur_p := engine.get_state().get_current_player()
	assert_true(cur_p.hand.size() >= 2, "当前玩家手牌至少 2 张用于骷髅税弃牌")
	var cid0 := cur_p.hand[0]
	var cid1 := cur_p.hand[1]
	_click_control_left(board.hand_presenter.hand_card_nodes[cid0])
	await tree.process_frame
	assert_true(board.btn_confirm_give.disabled, "有牌无目标时 BtnConfirmGive 必须仍禁用")

	# 再点击席位 1 选中目标 (有牌+有目标，但缺骷髅税额外弃牌!)
	_click_control_left(board.seat_panel_nodes[1])
	await tree.process_frame
	var tl_sel_color := board.give_target_label.get_theme_color("font_color")
	assert_true(_colors_approx_equal(tl_sel_color, ThemeStyles.COLOR_GIVE_TARGET_EMERALD), "已选目标后 TargetLabel 必须转为翡翠绿 #00FF88")
	assert_true(board.btn_confirm_give.disabled, "骷髅税激活且未选额外弃牌时，BtnConfirmGive 必须继续禁用")
	assert_equal(board.btn_confirm_give.tooltip_text, tr(LocalizationKeysScript.UI_BOARD_GIVE_CONFIRM_SKELETON_TIP), "缺额外弃牌时 tooltip 必须提示 Skeleton 诅咒")

	# 点选第 2 张手牌作为额外弃牌 -> 就绪解锁
	_click_control_left(board.hand_presenter.hand_card_nodes[cid1])
	await tree.process_frame
	assert_false(board.btn_confirm_give.disabled, "传牌+目标+骷髅税额外弃牌全部就绪后，BtnConfirmGive 必须启用")
	assert_equal(board.btn_confirm_give.tooltip_text, tr(LocalizationKeysScript.UI_BOARD_GIVE_CONFIRM_READY_TIP), "就绪态 tooltip 正确")

	# 模拟 ESC 取消回到 IDLE -> 全盘复位
	_send_escape_key(board)
	await tree.process_frame
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "ESC 取消后必须回到 IDLE")
	assert_false(board.give_sub_panel.visible, "ESC 取消后 GiveSubPanel 必须隐藏")
	assert_true(board.btn_confirm_give.disabled, "回到 IDLE 后 BtnConfirmGive 禁用")
	for sid in [0, 1, 2]:
		var sp: PlayerSeatPanel = board.seat_panel_nodes[sid]
		assert_equal(sp.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.NONE, "取消后席位 %d 复位 NONE" % sid)
		assert_false(sp.is_give_selected, "取消后席位 %d is_give_selected=false" % sid)
		assert_false(sp.is_targetable, "取消后席位 %d is_targetable=false" % sid)
		assert_false(sp.target_pointer_arrow.visible, "取消后席位 %d 箭头隐藏" % sid)

	await _unmount_stage(stage)

# ==============================================================================
# 用例 4: 30 次选/切/取消泄漏打压 + 1920x1080 几何审计 + zh_CN/en 双语审计 (AC-5, AC-6)
# ==============================================================================
func test_qa_114_04_thirty_cycle_stress_geometry_1080p_and_bilingual_audit() -> void:
	print("\n>>> [QA-114-04] 30 轮连续选切取消零泄漏、1920x1080 几何审计与双语本地化验证")
	var tree := Engine.get_main_loop() as SceneTree

	# A. 4人局 30 轮选/切/刷新/取消零泄漏打压
	var cfg4 := StageRunConfig.create_multiplayer(4, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	var eng4 := GameEngine.new()
	eng4.initialize_stage_a(cfg4, 404)
	var ctx4 := await _mount_board(eng4)
	var stage4: Control = ctx4["stage"]
	var board4: BoardView = ctx4["board"]

	var base_seat_children := {}
	for sid in [0, 1, 2, 3]:
		base_seat_children[sid] = (board4.seat_panel_nodes[sid] as PlayerSeatPanel).get_child_count()

	for cycle in range(30):
		_press_button(board4.btn_mode_give)
		_click_control_left(board4.seat_panel_nodes[1 + (cycle % 3)])
		_click_control_left(board4.seat_panel_nodes[1 + ((cycle + 1) % 3)])
		if cycle % 5 == 0:
			board4.refresh_all()
		if cycle % 2 == 0:
			_press_button(board4.btn_cancel_action)
		else:
			_send_escape_key(board4)

	await tree.process_frame
	for sid in [0, 1, 2, 3]:
		var sp: PlayerSeatPanel = board4.seat_panel_nodes[sid]
		assert_equal(sp.get_child_count(), base_seat_children[sid], "30 轮压力后席位 %d 子节点数严禁增殖泄漏" % sid)
		assert_true(sp.pulse_tween == null, "30 轮取消退出后席位 %d 不得残留 pulse_tween" % sid)
		assert_true(sp.arrow_tween == null, "30 轮取消退出后席位 %d 不得残留 arrow_tween" % sid)
		assert_false(sp.is_give_selected, "30 轮退出后席位 %d is_give_selected=false" % sid)
		assert_false(sp.is_targetable, "30 轮退出后席位 %d is_targetable=false" % sid)
		assert_false(sp.target_pointer_arrow.visible, "30 轮退出后席位 %d 箭头隐藏" % sid)

	# 1920x1080 双语几何审计 & 裸 UI_ 键扫描 (4人局: 未选人态 & 已选人态)
	for loc in ["zh_CN", "en"]:
		TranslationServer.set_locale(loc)
		board4.refresh_all()
		_press_button(board4.btn_mode_give)
		await tree.process_frame
		await tree.process_frame
		var res_unselected := UIGeometryAuditorScript.audit_tree(board4, true)
		assert_true(res_unselected.passed, "[%s] 4人局 GIVE_MODE 未选人态 1920x1080 几何审计应全过 (问题: %s)" % [loc, str(res_unselected.issues)])

		_click_control_left(board4.seat_panel_nodes[1])
		await tree.process_frame
		await tree.process_frame
		var res_selected := UIGeometryAuditorScript.audit_tree(board4, true)
		assert_true(res_selected.passed, "[%s] 4人局 GIVE_MODE 已选人态 1920x1080 几何审计应全过 (问题: %s)" % [loc, str(res_selected.issues)])

		var raw_hits := _collect_raw_ui_key_hits(board4)
		assert_equal(raw_hits.size(), 0, "[%s] 4人局 GIVE_MODE 不得存在未翻译裸 UI_ 键: %s" % [loc, str(raw_hits)])

		if loc == "en":
			assert_equal((board4.seat_panel_nodes[1] as PlayerSeatPanel).arrow_label.text, "✔ Selected · Recipient", "en 语境席位选中标签应为英文")
			assert_true(board4.give_target_label.text.contains("Target Seat"), "en 语境 TargetLabel 应为英文")
		_press_button(board4.btn_cancel_action)
		await tree.process_frame

	await _unmount_stage(stage4)

	# B. SOLO_GOLEMS 30 轮选/切/取消零泄漏 + 双语几何审计
	TranslationServer.set_locale("zh_CN")
	var cfg_solo := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	var eng_solo := GameEngine.new()
	eng_solo.initialize_stage_a(cfg_solo, 505)
	var ctx_s := await _mount_board(eng_solo)
	var stage_s: Control = ctx_s["stage"]
	var board_s: BoardView = ctx_s["board"]

	var base_golem_children := {}
	for sid in [0, 1, 2]:
		base_golem_children[sid] = (board_s.hand_presenter.golem_panel_nodes[sid] as PanelContainer).get_child_count()

	for cycle in range(30):
		_press_button(board_s.btn_mode_give)
		_click_control_left(board_s.hand_presenter.golem_panel_nodes[1 + (cycle % 2)])
		_click_control_left(board_s.hand_presenter.golem_panel_nodes[1 + ((cycle + 1) % 2)])
		if cycle % 5 == 0:
			board_s.refresh_all()
		_send_escape_key(board_s)

	await tree.process_frame
	for sid in [0, 1, 2]:
		var gp: PanelContainer = board_s.hand_presenter.golem_panel_nodes[sid]
		assert_equal(gp.get_child_count(), base_golem_children[sid], "30 轮压力后魔像 %d 子节点数零泄漏" % sid)
		var gb := gp.get_node("Margin/VBox/GiveBanner") as Label
		assert_false(gb.visible, "30 轮退出后魔像 %d GiveBanner 彻底隐藏" % sid)
	assert_equal(board_s.hand_presenter._give_pulse_tweens.size(), 0, "30 轮退出后魔像脉冲 Tween 字典必须清空")

	for loc in ["zh_CN", "en"]:
		TranslationServer.set_locale(loc)
		board_s.refresh_all()
		_press_button(board_s.btn_mode_give)
		await tree.process_frame
		await tree.process_frame
		var res_solo_un := UIGeometryAuditorScript.audit_tree(board_s, true)
		assert_true(res_solo_un.passed, "[%s] SOLO_GOLEMS 未选人态 1920x1080 几何审计应全过 (问题: %s)" % [loc, str(res_solo_un.issues)])

		_click_control_left(board_s.hand_presenter.golem_panel_nodes[1])
		await tree.process_frame
		await tree.process_frame
		var res_solo_sel := UIGeometryAuditorScript.audit_tree(board_s, true)
		assert_true(res_solo_sel.passed, "[%s] SOLO_GOLEMS 已选人态 1920x1080 几何审计应全过 (问题: %s)" % [loc, str(res_solo_sel.issues)])

		var raw_hits_s := _collect_raw_ui_key_hits(board_s)
		assert_equal(raw_hits_s.size(), 0, "[%s] SOLO_GOLEMS 不得存在未翻译裸 UI_ 键: %s" % [loc, str(raw_hits_s)])

		if loc == "en":
			var gb1_en := (board_s.hand_presenter.golem_panel_nodes[1] as PanelContainer).get_node("Margin/VBox/GiveBanner") as Label
			assert_equal(gb1_en.text, "✔ Selected · Recipient", "en 语境魔像选中 GiveBanner 应为英文")
		_send_escape_key(board_s)
		await tree.process_frame

	await _unmount_stage(stage_s)
