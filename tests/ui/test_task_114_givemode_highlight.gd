# 【任务 #114】传递卡牌模式 (GIVE_MODE) 席位选中态与候选态视觉区分专项单测
# 覆盖 PRD_114_GiveMode_Player_Highlight.md 全部验收标准 AC-1 ~ AC-6
class_name TestTask114GiveModeHighlight
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const UIGeometryAuditor := preload("res://tests/framework/ui_geometry_auditor.gd")
const LocalizationKeys := preload("res://scripts/presentation/LocalizationKeys.gd")

func _init() -> void:
	super._init("【任务 #114】传递卡牌模式 (GIVE_MODE) 席位选中态与候选态视觉区分测试")

func run_tests() -> void:
	TranslationServer.set_locale("zh_CN")
	await test_ac1_multiplayer_unselected_state_and_signal()
	await test_ac2_multiplayer_selected_target_and_dimmed_candidates()
	await test_ac3_target_switching_self_block_invalid_seat_and_idempotence()
	await test_ac4_solo_golems_give_mode_closed_loop()
	await test_ac5_refresh_retention_skeleton_gate_and_exit_reset()
	await test_ac6_zero_leak_stress_and_1080p_geometry_audit()

func _mount_board_1080p(engine: GameEngine) -> BoardView:
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.size = Vector2i(1920, 1080)
		tree.root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.setup(engine)
		await tree.process_frame
		await tree.process_frame
	else:
		board.setup(engine)
	return board

func _unmount_and_free(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func _wait_frames(count: int = 2) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for _i in range(count):
		await tree.process_frame

func _make_left_click(ctrl: Control) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	var center := ctrl.size * 0.5 if ctrl != null else Vector2(10, 10)
	ev.position = center
	ev.global_position = ctrl.global_position + center if ctrl != null else center
	return ev

func _create_multiplayer_engine(player_count: int = 4, seed_val: int = 11401) -> GameEngine:
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_multiplayer(player_count, &"STAGE_A_NATURE_STAR")
	engine.initialize_stage_a(cfg, seed_val)
	return engine

func _create_solo_engine(seed_val: int = 11402) -> GameEngine:
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", seed_val)
	engine.initialize_stage_a(cfg, seed_val)
	return engine

## AC-1: 多人模式未选定目标态与 give_target_selection_changed 初始信号
func test_ac1_multiplayer_unselected_state_and_signal() -> void:
	print("  >>> [AC-1] 4 人局进入 GIVE_MODE 未选目标：发起方帝皇金 vs 全队友翡翠脉冲")
	var engine := _create_multiplayer_engine(4, 11401)
	var board := await _mount_board_1080p(engine)
	var sm := board.state_machine

	var sig_events: Array = []
	sm.give_target_selection_changed.connect(func(eligibles: Array[int], selected: int):
		sig_events.append({"eligibles": eligibles.duplicate(), "selected": selected})
	)

	board.btn_mode_give.pressed.emit()
	await _wait_frames(2)

	assert_equal(sm.current_state, InputStateMachine.State.GIVE_MODE, "必须切入 GIVE_MODE")
	assert_equal(sm.selected_give_target_seat, -1, "刚进入 GIVE_MODE 时 selected_give_target_seat 应为 -1")
	assert_true(sig_events.size() >= 1, "进入 GIVE_MODE 必须发射 give_target_selection_changed")
	assert_equal(sig_events[-1]["eligibles"], [1, 2, 3], "4 人局可选传牌席位应为 [1, 2, 3]")
	assert_equal(sig_events[-1]["selected"], -1, "初始选中目标应为 -1")

	# 验证发起方 (席位 0) SENDER_SELF
	var sp0: PlayerSeatPanel = board.seat_panel_nodes[0]
	assert_equal(sp0.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.SENDER_SELF, "席位 0 应为 SENDER_SELF")
	assert_false(sp0.is_targetable, "发起方不可被选为传牌目标")
	assert_false(sp0.is_give_selected, "发起方 is_give_selected 必须为 false")
	assert_true(sp0.crown_badge.visible, "发起方皇冠徽章必须保持可见")
	assert_equal(sp0.crown_badge.text, "👑 【当前回合】", "发起方皇冠文案符合 PRD")
	assert_false(sp0.target_pointer_arrow.visible, "发起方不得显示传牌箭头")
	assert_equal(sp0.turn_indicator.text, "▶ 掌权 · 传出卡牌 ◀", "发起方内部指示文案符合 PRD 2.2")
	var sb0 := sp0.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_equal(sb0.border_color, ThemeStyles.COLOR_ACTIVE_SEAT_GOLD, "发起方边框应为帝皇金 #FFD700")
	assert_equal(sb0.shadow_size, 14, "发起方阴影扩散应为 14px")

	# 验证全部候选队友 (席位 1, 2, 3) CANDIDATE 未选引导态
	for sid in [1, 2, 3]:
		var sp: PlayerSeatPanel = board.seat_panel_nodes[sid]
		assert_equal(sp.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.CANDIDATE, "席位 %d 应为 CANDIDATE" % sid)
		assert_false(sp.has_any_give_selection, "尚无人被选时 has_any_give_selection 应为 false")
		assert_true(sp.is_targetable, "候选席位 %d is_targetable 必须为 true" % sid)
		assert_false(sp.is_give_selected, "未选定前候选席位 %d is_give_selected 必须为 false" % sid)
		assert_false(sp.crown_badge.visible, "候选席位 %d 不得显示皇冠" % sid)
		assert_true(sp.target_pointer_arrow.visible, "候选席位 %d 指针必须可见" % sid)
		assert_not_null(sp.selected_badge_bg, "席位 %d 必须预创建 SelectedBadgeBg" % sid)
		assert_false(sp.selected_badge_bg.visible, "未选中候选席位 %d SelectedBadgeBg 必须隐藏" % sid)
		assert_equal(sp.arrow_label.text, "▼ 点击传牌给TA", "候选席位 %d 指针文案符合 Task #80" % sid)
		assert_equal(sp.turn_indicator.text, "【点击传牌】", "候选席位 %d 状态文案符合 PRD" % sid)
		var sb := sp.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
		assert_equal(sb.border_color, ThemeStyles.COLOR_GIVE_TARGET_EMERALD, "候选席位 %d 边框必须为 #00FF88" % sid)
		assert_equal(sb.border_width_bottom, 3, "候选席位 %d 边框厚度必须为 3px" % sid)
		assert_equal(sb.shadow_size, 20, "候选席位 %d 光晕必须为 20px" % sid)
		assert_not_null(sp.pulse_tween, "未选目标前候选席位 %d 必须激活呼吸脉冲" % sid)
		assert_not_null(sp.arrow_tween, "未选目标前候选席位 %d 必须激活跳动箭头" % sid)

	# 右侧 GiveSubPanel 门控
	assert_true(board.give_sub_panel.visible, "GiveSubPanel 必须可见")
	assert_true(board.give_target_label.text.contains("未选择"), "未选目标时 TargetLabel 应显示未选择提示")
	assert_equal(board.give_target_label.get_theme_color("font_color"), ThemeStyles.COLOR_STATUS_WARNING, "未选目标时 TargetLabel 应使用警示琥珀金而非暗红")
	assert_true(board.btn_confirm_give.disabled, "未选卡牌与目标时 BtnConfirmGive 必须禁用")

	await _unmount_and_free(board)

## AC-2: 多人模式已选定目标态与落选候选退隐降噪强对比
func test_ac2_multiplayer_selected_target_and_dimmed_candidates() -> void:
	print("  >>> [AC-2] 选定席位 1 后：席位 1 亮白翠常亮锁边 1.03x vs 席位 2/3 退隐熄灭")
	var engine := _create_multiplayer_engine(4, 11402)
	var board := await _mount_board_1080p(engine)
	var sm := board.state_machine
	var p0 := engine.get_state().get_current_player()

	var sig_events: Array = []
	sm.give_target_selection_changed.connect(func(eligibles: Array[int], selected: int):
		sig_events.append({"eligibles": eligibles.duplicate(), "selected": selected})
	)

	# 先选中 1 张待传手牌，再进入 GIVE_MODE，并点击席位 1
	sm.on_hand_card_clicked(p0.hand[0])
	board.btn_mode_give.pressed.emit()
	await _wait_frames(1)
	assert_true(board.btn_confirm_give.disabled, "已选手牌但未选目标时 BtnConfirmGive 仍须禁用")

	var sp1: PlayerSeatPanel = board.seat_panel_nodes[1]
	sp1._on_gui_input(_make_left_click(sp1))
	await _wait_frames(2)

	assert_equal(sm.selected_give_target_seat, 1, "必须记录目标席位 1")
	assert_equal(sig_events[-1]["selected"], 1, "give_target_selection_changed 必须同步广播选中席位 1")

	# 1. 验证唯一选中目标 (席位 1): SELECTED_TARGET
	assert_equal(sp1.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.SELECTED_TARGET, "席位 1 应切为 SELECTED_TARGET")
	assert_true(sp1.is_give_selected, "席位 1 is_give_selected 必须为 true")
	assert_true(sp1.is_targetable, "席位 1 is_targetable 必须保持 true")
	assert_true(sp1.target_pointer_arrow.visible, "席位 1 徽章容器必须可见")
	assert_true(sp1.selected_badge_bg.visible, "席位 1 实心胶囊 SelectedBadgeBg 必须激活可见")
	assert_equal(sp1.arrow_label.text, "✔ 已选中 · 接收此牌", "席位 1 选中徽章文案符合 PRD")
	assert_equal(sp1.turn_indicator.text, "✔ 【已选为接收方】", "席位 1 内部指示文案符合 PRD")
	assert_true(sp1.pulse_tween == null, "席位 1 稳态锁定后 pulse_tween 必须停止为 null")
	assert_true(sp1.arrow_tween == null, "席位 1 稳态锁定后 arrow_tween 必须停止为 null")
	assert_equal(sp1.scale, Vector2(1.03, 1.03), "席位 1 必须保持 1.03x 居中放大")
	assert_equal(sp1.pivot_offset, sp1.size * 0.5, "席位 1 pivot_offset 必须居中")

	var sb1 := sp1.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_equal(sb1.border_color, ThemeStyles.COLOR_GIVE_SELECTED_BORDER, "席位 1 边框必须为 #7CFFC4")
	assert_equal(sb1.border_width_bottom, 4, "席位 1 边框宽度必须加粗为 4px")
	assert_equal(sb1.bg_color, ThemeStyles.COLOR_GIVE_SELECTED_BG, "席位 1 底色必须为深翠底衬")
	assert_equal(sb1.shadow_size, 22, "席位 1 光晕扩散必须为 22px")
	assert_equal(sp1.bg_panel.modulate, Color.WHITE, "席位 1 底板调制应为纯白常亮")

	# 2. 验证落选候选 (席位 2, 3): CANDIDATE 退隐降噪
	for dim_sid in [2, 3]:
		var sp_dim: PlayerSeatPanel = board.seat_panel_nodes[dim_sid]
		assert_equal(sp_dim.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.CANDIDATE, "落选席位 %d 角色保持 CANDIDATE" % dim_sid)
		assert_true(sp_dim.has_any_give_selection, "落选席位 %d has_any_give_selection 应为 true" % dim_sid)
		assert_true(sp_dim.is_targetable, "落选席位 %d 仍允许点击切换目标" % dim_sid)
		assert_false(sp_dim.is_give_selected, "落选席位 %d is_give_selected 必须为 false" % dim_sid)
		assert_false(sp_dim.target_pointer_arrow.visible, "落选席位 %d 必须强制隐藏跳动箭头" % dim_sid)
		assert_false(sp_dim.selected_badge_bg.visible, "落选席位 %d SelectedBadgeBg 必须隐藏" % dim_sid)
		assert_true(sp_dim.pulse_tween == null, "落选席位 %d 必须停止呼吸脉冲" % dim_sid)
		assert_true(sp_dim.arrow_tween == null, "落选席位 %d 必须停止跳动箭头 Tween" % dim_sid)
		assert_equal(sp_dim.turn_indicator.text, "点击切换目标", "落选席位 %d 文案应降级为点击切换目标" % dim_sid)
		var sb_dim := sp_dim.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
		assert_equal(sb_dim.shadow_size, 0, "落选席位 %d 必须彻底熄灭外发光 (shadow_size=0)" % dim_sid)
		assert_equal(sb_dim.border_width_bottom, 1, "落选席位 %d 边框厚度应退隐为 1px" % dim_sid)
		assert_equal(sb_dim.border_color, ThemeStyles.COLOR_GIVE_DIM_BORDER, "落选席位 %d 边框色应为暗灰绿" % dim_sid)
		assert_equal(sp_dim.bg_panel.modulate, ThemeStyles.COLOR_GIVE_DIM_MODULATE, "落选席位 %d 应应用退隐调暗" % dim_sid)

	# 3. 发起方 (席位 0) 保持 SENDER_SELF
	var sp0: PlayerSeatPanel = board.seat_panel_nodes[0]
	assert_equal(sp0.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.SENDER_SELF, "发起方席位 0 保持 SENDER_SELF")
	assert_true(sp0.crown_badge.visible, "发起方席位 0 保持皇冠")

	# 4. Hover 退隐候选临时提亮与离开恢复
	var sp2: PlayerSeatPanel = board.seat_panel_nodes[2]
	sp2._on_mouse_entered()
	var sb2_hover := sp2.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_equal(sb2_hover.border_color, ThemeStyles.COLOR_GIVE_HOVER_BORDER, "悬停退隐候选时边框应临时提亮")
	assert_equal(sb2_hover.border_width_bottom, 2, "悬停退隐候选时边框应增至 2px")
	sp2._on_mouse_exited()
	var sb2_leave := sp2.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_equal(sb2_leave.border_color, ThemeStyles.COLOR_GIVE_DIM_BORDER, "离开退隐候选时边框应恢复暗灰绿")
	assert_equal(sb2_leave.border_width_bottom, 1, "离开退隐候选时边框应恢复 1px")

	# 5. 右侧 GiveSubPanel 更新与按钮激活
	var p1_name := engine.get_state().get_player(1).seat_name
	assert_true(board.give_target_label.text.contains("✔") and board.give_target_label.text.contains(p1_name), "TargetLabel 必须展示选中席位名")
	assert_equal(board.give_target_label.get_theme_color("font_color"), ThemeStyles.COLOR_GIVE_TARGET_EMERALD, "已选目标时 TargetLabel 必须为翡翠绿")
	assert_false(board.btn_confirm_give.disabled, "手牌与目标均就绪后 BtnConfirmGive 必须启用")

	await _unmount_and_free(board)

## AC-3: 自由切换目标、幂等重点击与非法自传/无效席位阻断
func test_ac3_target_switching_self_block_invalid_seat_and_idempotence() -> void:
	print("  >>> [AC-3] 席位 1 -> 席位 2 自由切换、自传阻断、无效席位防御与幂等重点击")
	var engine := _create_multiplayer_engine(3, 11403)
	var board := await _mount_board_1080p(engine)
	var sm := board.state_machine
	var st := engine.get_state()

	board.btn_mode_give.pressed.emit()
	await _wait_frames(1)

	var sp0: PlayerSeatPanel = board.seat_panel_nodes[0]
	var sp1: PlayerSeatPanel = board.seat_panel_nodes[1]
	var sp2: PlayerSeatPanel = board.seat_panel_nodes[2]

	# 先选席位 1
	sp1._on_gui_input(_make_left_click(sp1))
	await _wait_frames(1)
	assert_true(sp1.is_give_selected, "席位 1 应已选中")

	# 自由切换至席位 2
	sp2._on_gui_input(_make_left_click(sp2))
	await _wait_frames(1)
	assert_equal(sm.selected_give_target_seat, 2, "应切换选中席位 2")
	assert_false(sp1.is_give_selected, "切换后原席位 1 必须立即退隐")
	assert_false(sp1.target_pointer_arrow.visible, "切换后原席位 1 指针必须隐藏")
	assert_true(sp2.is_give_selected, "切换后席位 2 必须变为选中态")
	assert_true(sp2.selected_badge_bg.visible, "切换后席位 2 胶囊必须激活")
	assert_true(board.give_target_label.text.contains(st.get_player(2).seat_name), "TargetLabel 应同步更新为席位 2")

	# 误点自身席位 0 -> 阻断提示且不改变席位 2 选中状态
	var last_fb := {"msg": "", "warn": false}
	sm.feedback_updated.connect(func(m: String, w: bool):
		last_fb["msg"] = m
		last_fb["warn"] = w
	)
	sp0._on_gui_input(_make_left_click(sp0))
	await _wait_frames(1)
	assert_true(last_fb["warn"], "点击自身席位必须发射警告反馈")
	assert_true(last_fb["msg"].contains("不能向自身传递卡牌"), "点击自身席位必须给出明确提示")
	assert_equal(sm.selected_give_target_seat, 2, "误点自身后原目标席位 2 绝不能被清除")
	assert_true(sp2.is_give_selected, "误点自身后席位 2 视觉状态保持选中")

	# 传入无效席位 99 -> 防御返回，不污染状态
	sm.set_give_target_seat(99)
	assert_true(last_fb["msg"].contains("无效的目标席位"), "无效席位 ID 必须被防御提示")
	assert_equal(sm.selected_give_target_seat, 2, "无效席位后原目标席位 2 绝不能被覆盖")

	# 幂等重点击席位 2 -> 保持选中
	sp2._on_gui_input(_make_left_click(sp2))
	await _wait_frames(1)
	assert_equal(sm.selected_give_target_seat, 2, "重复点击已选中席位 2 应幂等保持")
	assert_true(sp2.is_give_selected, "幂等重点击后席位 2 依然保持 SELECTED_TARGET")

	await _unmount_and_free(board)

## AC-4: 单人魔像模式 (SOLO_GOLEMS) 传牌目标交互与三态高亮闭环
func test_ac4_solo_golems_give_mode_closed_loop() -> void:
	print("  >>> [AC-4] SOLO_GOLEMS 单人魔像托盘进入 GIVE_MODE 点击面板/手牌选目标与高亮区分")
	var engine := _create_solo_engine(11404)
	var board := await _mount_board_1080p(engine)
	var sm := board.state_machine
	var st := engine.get_state()

	board.btn_mode_give.pressed.emit()
	await _wait_frames(2)

	var gp0: PanelContainer = board.hand_presenter.golem_panel_nodes[0]
	var gp1: PanelContainer = board.hand_presenter.golem_panel_nodes[1]
	var gp2: PanelContainer = board.hand_presenter.golem_panel_nodes[2]
	assert_not_null(gp0, "魔像 0 面板必须存在")
	assert_not_null(gp1, "魔像 1 面板必须存在")
	assert_not_null(gp2, "魔像 2 面板必须存在")

	# 1. 验证 MummyBanner 隐藏且 GiveBanner 全部可见
	for gp: PanelContainer in [gp0, gp1, gp2]:
		var mb: Label = gp.get_node_or_null("Margin/VBox/MummyBanner") as Label
		var gb: Label = gp.get_node_or_null("Margin/VBox/GiveBanner") as Label
		assert_not_null(mb, "MummyBanner 节点名必须保留")
		assert_false(mb.visible, "非木乃伊阶段 MummyBanner.visible 必须严格为 false")
		assert_not_null(gb, "GiveBanner 必须预创建")
		assert_true(gb.visible, "GIVE_MODE 下 GiveBanner 必须可见")

	var gb0 := gp0.get_node("Margin/VBox/GiveBanner") as Label
	var gb1 := gp1.get_node("Margin/VBox/GiveBanner") as Label
	var gb2 := gp2.get_node("Margin/VBox/GiveBanner") as Label
	assert_true(gb0.text.contains("传出方"), "发起魔像 GiveBanner 必须提示传出方")
	assert_equal(gb1.text, "▼ 点击此魔像设为接收目标", "未选时候选魔像 1 GiveBanner 符合 PRD")
	assert_equal(gb2.text, "▼ 点击此魔像设为接收目标", "未选时候选魔像 2 GiveBanner 符合 PRD")

	# 2. 点击魔像 1 面板空白区设为接收目标
	gp1.gui_input.emit(_make_left_click(gp1))
	await _wait_frames(2)

	assert_equal(sm.selected_give_target_seat, 1, "点击魔像 1 面板必须选定 seat 1")
	var sb1 := gp1.get_theme_stylebox("panel") as StyleBoxFlat
	var sb2 := gp2.get_theme_stylebox("panel") as StyleBoxFlat
	var title1 := gp1.get_node("Margin/VBox/TopRow/TitleLabel") as Label
	var title2 := gp2.get_node("Margin/VBox/TopRow/TitleLabel") as Label

	assert_equal(sb1.border_color, ThemeStyles.COLOR_GIVE_SELECTED_BORDER, "选中魔像 1 边框必须为 #7CFFC4")
	assert_equal(sb1.border_width_bottom, 4, "选中魔像 1 边框厚度必须为 4px")
	assert_equal(sb1.shadow_size, 18, "选中魔像 1 阴影扩散必须为 18px")
	assert_equal(gb1.text, "✔ 已选中 · 接收此牌", "选中魔像 1 GiveBanner 必须显示已选中")
	assert_true(title1.text.contains("✔") and title1.text.contains("接收目标"), "选中魔像 1 标题必须标记接收目标")

	assert_equal(sb2.border_color, ThemeStyles.COLOR_GIVE_DIM_BORDER, "未选中魔像 2 边框必须退隐为暗灰绿")
	assert_equal(sb2.shadow_size, 0, "未选中魔像 2 光晕必须熄灭")
	assert_equal(gb2.text, "点击切换为接收目标", "未选中魔像 2 GiveBanner 应提示点击切换")
	assert_true(title2.text.contains("未选中"), "未选中魔像 2 标题应提示未选中")

	# 3. 点击魔像 2 手牌区卡牌 -> 直接切换接收魔像为 2
	var cards_row2 := gp2.get_node("Margin/VBox/CardsRow") as HBoxContainer
	assert_true(cards_row2.get_child_count() > 0, "魔像 2 手牌区应有卡牌视图")
	var card_view2 := cards_row2.get_child(0)
	card_view2.card_clicked.emit(card_view2)
	await _wait_frames(2)

	assert_equal(sm.selected_give_target_seat, 2, "点击魔像 2 手牌区应直接切换目标为 seat 2")
	assert_equal(gb2.text, "✔ 已选中 · 接收此牌", "魔像 2 必须切换为已选中态")
	assert_equal(gb1.text, "点击切换为接收目标", "原选中魔像 1 必须退隐")

	# 4. 点击发起魔像 0 面板不改变 seat 2 选中，并点自身手牌选定待传牌后确认传递
	gp0.gui_input.emit(_make_left_click(gp0))
	await _wait_frames(1)
	assert_equal(sm.selected_give_target_seat, 2, "点击自身魔像 0 不得改变已选目标 seat 2")

	var p0_cid := st.get_current_player().hand[0]
	var p2_before := st.get_player(2).hand.size()
	sm.on_hand_card_clicked(p0_cid)
	await _wait_frames(1)
	assert_false(board.btn_confirm_give.disabled, "SOLO_GOLEMS 选牌+选魔像后 BtnConfirmGive 必须启用")

	board.btn_confirm_give.pressed.emit()
	await _wait_frames(2)
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "确认传牌后必须复位回 IDLE")
	assert_equal(st.get_player(2).hand.size(), p2_before + 1, "魔像 2 必须收到传递的卡牌")

	await _unmount_and_free(board)

## AC-5: 刷新防冲刷、骷髅税就绪门控与退出彻底复位
func test_ac5_refresh_retention_skeleton_gate_and_exit_reset() -> void:
	print("  >>> [AC-5] refresh_all 防冲刷、骷髅税门控与取消/完成彻底复位")
	# 1. 多人模式 refresh_all 防冲刷 + 骷髅税门控
	var engine := _create_multiplayer_engine(3, 11405)
	var st := engine.get_state()
	var skel := st.get_eternal(&"ET_SKELETON")
	if skel != null:
		skel.revive_into_shrine(0)
		st.revival_shrine = [&"ET_SKELETON"]

	var board := await _mount_board_1080p(engine)
	var sm := board.state_machine
	var p0 := st.get_current_player()

	sm.on_hand_card_clicked(p0.hand[0])
	board.btn_mode_give.pressed.emit()
	sm.set_give_target_seat(1)
	await _wait_frames(1)

	# 触发 refresh_all()，校验选中态不丢失
	board.refresh_all()
	await _wait_frames(1)
	var sp1: PlayerSeatPanel = board.seat_panel_nodes[1]
	assert_true(sp1.is_give_selected, "refresh_all 后席位 1 SELECTED_TARGET 必须保持")
	assert_true(sp1.selected_badge_bg.visible, "refresh_all 后席位 1 选中胶囊必须保持可见")
	var sb1 := sp1.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_equal(sb1.border_color, ThemeStyles.COLOR_GIVE_SELECTED_BORDER, "refresh_all 后席位 1 边框必须保持 #7CFFC4")

	# 骷髅税激活且未选 extra_discard 时，BtnConfirmGive 必须禁用
	assert_true(board.btn_confirm_give.disabled, "骷髅税生效且未选额外弃牌时 BtnConfirmGive 必须保持禁用")
	assert_true(board.btn_confirm_give.tooltip_text.contains("Skeleton"), "未选额外弃牌时 Tooltip 应提示 Skeleton 诅咒")
	sm.on_hand_card_clicked(p0.hand[1])
	await _wait_frames(1)
	assert_false(board.btn_confirm_give.disabled, "选定额外弃牌后 BtnConfirmGive 必须启用")

	# 取消操作 (cancel_action) 彻底复位
	var exit_signals: Array = []
	sm.give_target_selection_changed.connect(func(eligibles: Array[int], selected: int):
		exit_signals.append({"eligibles": eligibles.duplicate(), "selected": selected})
	)
	board.btn_cancel_action.pressed.emit()
	await _wait_frames(2)

	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "取消后状态机应回到 IDLE")
	assert_true(exit_signals.size() >= 1 and exit_signals[-1]["selected"] == -1, "退出 GIVE_MODE 应广播 selected == -1")
	for sid in board.seat_panel_nodes:
		var sp: PlayerSeatPanel = board.seat_panel_nodes[sid]
		assert_equal(sp.give_highlight_role, PlayerSeatPanel.GiveHighlightRole.NONE, "取消后席位 %d role 必须复位 NONE" % sid)
		assert_false(sp.is_give_selected, "取消后席位 %d is_give_selected 必须复位 false" % sid)
		assert_false(sp.is_targetable, "取消后席位 %d is_targetable 必须复位 false" % sid)
		assert_false(sp.target_pointer_arrow.visible, "取消后席位 %d 箭头容器必须隐藏" % sid)
		assert_false(sp.selected_badge_bg.visible, "取消后席位 %d 胶囊背景必须隐藏" % sid)
		assert_equal(sp.scale, Vector2.ONE, "取消后席位 %d 缩放必须归位 1.0" % sid)

	await _unmount_and_free(board)

	# 2. SOLO_GOLEMS 下 refresh_all (如使用免费抓牌) 防冲刷 + 取消复位
	var solo_eng := _create_solo_engine(11406)
	var solo_board := await _mount_board_1080p(solo_eng)
	var solo_sm := solo_board.state_machine
	solo_board.btn_mode_give.pressed.emit()
	solo_sm.set_give_target_seat(1)
	await _wait_frames(1)

	solo_board.refresh_all()
	await _wait_frames(1)
	var gp1: PanelContainer = solo_board.hand_presenter.golem_panel_nodes[1] as PanelContainer
	assert_equal((gp1.get_node("Margin/VBox/GiveBanner") as Label).text, "✔ 已选中 · 接收此牌", "SOLO_GOLEMS refresh_all 后选中态必须保持")

	solo_sm.cancel_action()
	await _wait_frames(2)
	for sid in solo_board.hand_presenter.golem_panel_nodes:
		var gp: PanelContainer = solo_board.hand_presenter.golem_panel_nodes[sid]
		var gb := gp.get_node("Margin/VBox/GiveBanner") as Label
		assert_false(gb.visible, "SOLO_GOLEMS 退出 GIVE_MODE 后 GiveBanner 必须彻底隐藏")
		assert_equal(int(gp.get_meta("give_role", -1)), PlayerSeatPanel.GiveHighlightRole.NONE, "SOLO_GOLEMS 退出后 give_role 必须复位 NONE")

	await _unmount_and_free(solo_board)

## AC-6: 30 次连续切换无子节点泄漏、无残留 Tween 与 1920x1080 几何审计
func test_ac6_zero_leak_stress_and_1080p_geometry_audit() -> void:
	print("  >>> [AC-6] 30 次高频切换防子节点泄漏/Tween 残留与 1920x1080 几何审计")
	# 1. 4 人局压测与几何审计
	var engine := _create_multiplayer_engine(4, 11407)
	var board := await _mount_board_1080p(engine)
	var sm := board.state_machine

	var initial_panel_children: Dictionary = {}
	var initial_arrow_children: Dictionary = {}
	for sid in board.seat_panel_nodes:
		var sp: PlayerSeatPanel = board.seat_panel_nodes[sid]
		initial_panel_children[sid] = sp.get_child_count()
		initial_arrow_children[sid] = sp.target_pointer_arrow.get_child_count()

	for _i in range(30):
		board.btn_mode_give.pressed.emit()
		sm.set_give_target_seat(1)
		sm.set_give_target_seat(2)
		sm.cancel_action()
	await _wait_frames(2)

	for sid in board.seat_panel_nodes:
		var sp: PlayerSeatPanel = board.seat_panel_nodes[sid]
		assert_equal(sp.get_child_count(), initial_panel_children[sid], "30 次循环后席位 %d 子节点数严禁增殖" % sid)
		assert_equal(sp.target_pointer_arrow.get_child_count(), initial_arrow_children[sid], "30 次循环后席位 %d 指针子节点数严禁增殖" % sid)
		assert_true(sp.pulse_tween == null, "退出后席位 %d 不得残留运行中的 pulse_tween" % sid)
		assert_true(sp.arrow_tween == null, "退出后席位 %d 不得残留运行中的 arrow_tween" % sid)

	# 4 人局 GIVE_MODE 未选与已选状态 1920x1080 几何审计
	board.btn_mode_give.pressed.emit()
	await _wait_frames(2)
	var audit_4p_unselected := UIGeometryAuditor.audit_tree(board, true)
	assert_true(audit_4p_unselected.passed, "4 人局 GIVE_MODE 未选目标 1920x1080 几何审计必须全绿: %s" % str(audit_4p_unselected.issues))

	sm.set_give_target_seat(1)
	await _wait_frames(2)
	var audit_4p_selected := UIGeometryAuditor.audit_tree(board, true)
	assert_true(audit_4p_selected.passed, "4 人局 GIVE_MODE 已选目标 1920x1080 几何审计必须全绿: %s" % str(audit_4p_selected.issues))

	await _unmount_and_free(board)

	# 2. SOLO_GOLEMS 压测与 1920x1080 几何审计
	var solo_eng := _create_solo_engine(11408)
	var solo_board := await _mount_board_1080p(solo_eng)
	var solo_sm := solo_board.state_machine
	var initial_golem_children: Dictionary = {}
	for sid in solo_board.hand_presenter.golem_panel_nodes:
		initial_golem_children[sid] = solo_board.hand_presenter.golem_panel_nodes[sid].get_child_count()

	for _j in range(30):
		solo_board.btn_mode_give.pressed.emit()
		solo_sm.set_give_target_seat(1)
		solo_sm.set_give_target_seat(2)
		solo_sm.cancel_action()
	await _wait_frames(2)

	for sid in solo_board.hand_presenter.golem_panel_nodes:
		assert_equal(solo_board.hand_presenter.golem_panel_nodes[sid].get_child_count(), initial_golem_children[sid], "SOLO_GOLEMS 30 次循环后魔像 %d 子节点严禁增殖" % sid)
	assert_true(solo_board.hand_presenter._give_pulse_tweens.is_empty(), "SOLO_GOLEMS 退出后不得残留 _give_pulse_tweens")

	solo_board.btn_mode_give.pressed.emit()
	await _wait_frames(2)
	var audit_solo_unselected := UIGeometryAuditor.audit_tree(solo_board, true)
	assert_true(audit_solo_unselected.passed, "SOLO_GOLEMS GIVE_MODE 未选目标 1920x1080 几何审计必须全绿: %s" % str(audit_solo_unselected.issues))

	solo_sm.set_give_target_seat(1)
	await _wait_frames(2)
	var audit_solo_selected := UIGeometryAuditor.audit_tree(solo_board, true)
	assert_true(audit_solo_selected.passed, "SOLO_GOLEMS GIVE_MODE 已选目标 1920x1080 几何审计必须全绿: %s" % str(audit_solo_selected.issues))

	await _unmount_and_free(solo_board)
