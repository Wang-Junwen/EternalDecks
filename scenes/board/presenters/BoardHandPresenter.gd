# 手牌与魔像席位表现调度器 (负责单人魔像托盘池化复用、多人同机手牌与免费抓牌技能)
class_name BoardHandPresenter
extends RefCounted

var view: BoardView
var hand_card_nodes: Dictionary = {} # card_id -> Control
var solo_golems_tray: HBoxContainer = null
var center_hand_area: VBoxContainer = null
var left_seats_container: VBoxContainer = null
var right_seats_container: VBoxContainer = null
var current_player_label: Label = null
var hand_container: HBoxContainer = null

# 节点池化缓存
var _cached_panel_players: Array[int] = []

func setup(
	p_view: BoardView,
	p_hand_nodes: Dictionary,
	p_solo_tray: HBoxContainer,
	p_center_area: VBoxContainer,
	p_left_seats: VBoxContainer,
	p_right_seats: VBoxContainer,
	p_cur_lbl: Label,
	p_hand_cnt: HBoxContainer
) -> void:
	view = p_view
	hand_card_nodes = p_hand_nodes
	solo_golems_tray = p_solo_tray
	center_hand_area = p_center_area
	left_seats_container = p_left_seats
	right_seats_container = p_right_seats
	current_player_label = p_cur_lbl
	hand_container = p_hand_cnt

func dispose() -> void:
	view = null
	hand_card_nodes.clear()
	_cached_panel_players.clear()
	solo_golems_tray = null
	center_hand_area = null
	left_seats_container = null
	right_seats_container = null
	current_player_label = null
	hand_container = null

func _on_active_hand_card_clicked(_view_node: Control, cid: int) -> void:
	if view != null and view.state_machine != null:
		view.state_machine.on_hand_card_clicked(cid)

func _on_inactive_hand_card_clicked(_view_node: Control) -> void:
	if view != null and view.engine != null and view.engine.get_state() != null:
		view.on_feedback_updated("当前为【%s】的回合，请操作其高亮手牌。" % view.engine.get_state().get_current_player().seat_name, false)

func _on_insight_button_pressed(seat_id: int) -> void:
	on_use_insight_pressed(seat_id)

func _on_use_insight_pressed(seat_id: int) -> void:
	on_use_insight_pressed(seat_id)

func refresh_hand(state: GameState) -> void:
	if state == null:
		return
	var cur_player := state.get_current_player()
	hand_card_nodes.clear()

	if state.game_mode == GameState.GameMode.SOLO_GOLEMS:
		if center_hand_area:
			center_hand_area.visible = false
		if left_seats_container:
			left_seats_container.visible = false
		if right_seats_container:
			right_seats_container.visible = false
		if solo_golems_tray:
			solo_golems_tray.visible = true
			render_solo_golems_tray(state)
	else:
		if solo_golems_tray:
			solo_golems_tray.visible = false
		if left_seats_container:
			left_seats_container.visible = true
		if right_seats_container:
			right_seats_container.visible = true
		if center_hand_area:
			center_hand_area.visible = true
			if current_player_label:
				current_player_label.text = "【%s】专属手牌 (共 %d 张)" % [cur_player.seat_name, cur_player.hand.size()]
			for child in hand_container.get_children():
				child.queue_free()
			for cid in cur_player.hand:
				var card: CardInstance = state.get_card(cid)
				var cv := CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.INTERACTIVE_HAND)
				if cv != null:
					cv.card_clicked.connect(_on_active_hand_card_clicked.bind(cid))
					hand_container.add_child(cv)
					hand_card_nodes[cid] = cv

func render_solo_golems_tray(state: GameState) -> void:
	if solo_golems_tray == null:
		return

	# 为满足外部测试断言 (assert_equal child_count 3)，在结构未建立时完整构建
	var cur_seat := state.current_seat_id
	var need_rebuild := (solo_golems_tray.get_child_count() != state.players.size())
	
	if need_rebuild:
		for child in solo_golems_tray.get_children():
			child.queue_free()
		_cached_panel_players.clear()

	for idx in range(state.players.size()):
		var p: PlayerState = state.players[idx]
		var is_active_seat := (p.seat_id == cur_seat)
		
		var panel: PanelContainer
		if need_rebuild:
			panel = _create_golem_panel_container(p, is_active_seat)
			solo_golems_tray.add_child(panel)
		else:
			panel = solo_golems_tray.get_child(idx) as PanelContainer
			_update_golem_panel_container(panel, p, is_active_seat)
			
		# 渲染内部卡牌
		var cards_row: HBoxContainer = panel.get_node("Margin/VBox/CardsRow") as HBoxContainer
		if cards_row != null:
			for child in cards_row.get_children():
				child.queue_free()
				
			var card_sep := 6
			if p.hand.size() > 3:
				card_sep = int((300.0 - 110.0 * p.hand.size()) / max(1, p.hand.size() - 1))
			cards_row.add_theme_constant_override("separation", card_sep)
			
			for cid in p.hand:
				var card: CardInstance = state.get_card(cid)
				var cv := CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.INTERACTIVE_HAND)
				if cv != null:
					if is_active_seat:
						cv.card_clicked.connect(_on_active_hand_card_clicked.bind(cid))
						hand_card_nodes[cid] = cv
					else:
						cv.card_clicked.connect(_on_inactive_hand_card_clicked)
					cards_row.add_child(cv)

func _create_golem_panel_container(p: PlayerState, is_active_seat: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(340, 185)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var sb := StyleBoxFlat.new()
	_apply_panel_stylebox(sb, is_active_seat)
	panel.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.name = "VBox"
	vbox.add_theme_constant_override("separation", 4)
	margin.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.name = "TopRow"
	top_row.add_theme_constant_override("separation", 6)
	vbox.add_child(top_row)

	var title_lbl := Label.new()
	title_lbl.name = "TitleLabel"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_title_label(title_lbl, p, is_active_seat)
	top_row.add_child(title_lbl)

	var btn_insight := Button.new()
	btn_insight.name = "BtnInsight"
	btn_insight.custom_minimum_size = Vector2(110, 24)
	btn_insight.add_theme_font_size_override("font_size", 11)
	ThemeStyles.apply_button_theme(btn_insight)
	_update_insight_button(btn_insight, p)
	top_row.add_child(btn_insight)

	var cards_row := HBoxContainer.new()
	cards_row.name = "CardsRow"
	cards_row.custom_minimum_size = Vector2(0, 140)
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(cards_row)

	return panel

func _update_golem_panel_container(panel: PanelContainer, p: PlayerState, is_active_seat: bool) -> void:
	var sb := panel.get_theme_stylebox("panel") as StyleBoxFlat
	if sb != null:
		_apply_panel_stylebox(sb, is_active_seat)
	var title_lbl := panel.get_node_or_null("Margin/VBox/TopRow/TitleLabel") as Label
	if title_lbl != null:
		_update_title_label(title_lbl, p, is_active_seat)
	var btn_insight := panel.get_node_or_null("Margin/VBox/TopRow/BtnInsight") as Button
	if btn_insight != null:
		_update_insight_button(btn_insight, p)

func _apply_panel_stylebox(sb: StyleBoxFlat, is_active_seat: bool) -> void:
	if is_active_seat:
		sb.bg_color = Color(0.16, 0.18, 0.24, 0.95)
		sb.border_color = Color(0.95, 0.82, 0.45, 1.0)
		sb.set_border_width_all(2)
	else:
		sb.bg_color = Color(0.10, 0.11, 0.14, 0.85)
		sb.border_color = Color(0.28, 0.32, 0.40, 0.5)
		sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)

func _update_title_label(lbl: Label, p: PlayerState, is_active_seat: bool) -> void:
	if is_active_seat:
		lbl.text = "▶ %s (%d张)" % [p.seat_name, p.hand.size()]
		lbl.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45, 1))
	else:
		lbl.text = "%s (%d张)" % [p.seat_name, p.hand.size()]
		lbl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.88, 1))
	lbl.add_theme_font_size_override("font_size", 12)

func _update_insight_button(btn: Button, p: PlayerState) -> void:
	btn.text = "免费抓牌 (%d)" % p.insight_tokens
	btn.tooltip_text = "【洞察沟通】消耗 1 枚圆片，从该魔像个人牌库免费抽取 1 张手牌（不推进回合、不消耗行动）。"
	for conn in btn.pressed.get_connections():
		btn.pressed.disconnect(conn.callable)
	if p.insight_tokens <= 0 or p.draw_pile.is_empty():
		btn.disabled = true
	else:
		btn.disabled = false
		btn.pressed.connect(_on_insight_button_pressed.bind(p.seat_id))

func on_use_insight_pressed(seat_id: int) -> void:
	if view == null or view.engine == null:
		return
	var cmd := UseInsightCommand.new(seat_id)
	var res := view.engine.execute_command(cmd)
	if res.is_valid:
		view.on_feedback_updated("✦ 魔像 Seat %d 成功使用洞察沟通，免费抽得 1 张手牌！" % seat_id, false)
		view.refresh_all()
	else:
		view.on_feedback_updated("抓牌失败: %s" % res.error_message, true)
