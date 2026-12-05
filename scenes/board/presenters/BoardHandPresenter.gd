# 手牌与魔像席位表现调度器 (负责单人魔像托盘池化复用、多人同机手牌与免费抓牌技能)
class_name BoardHandPresenter
extends BoardPresenterBase

signal active_card_clicked(card_id: int)
signal active_card_rotated(card_id: int, is_rotated: bool)
signal inactive_card_clicked(seat_id: int)
signal golem_panel_mummy_clicked(seat_id: int)

const REF_HAND_CARD_NODES := &"hand_card_nodes"
const REF_SOLO_GOLEMS_TRAY := &"solo_golems_tray"
const REF_CENTER_HAND_AREA := &"center_hand_area"
const REF_LEFT_SEATS_CONTAINER := &"left_seats_container"
const REF_RIGHT_SEATS_CONTAINER := &"right_seats_container"
const REF_CURRENT_PLAYER_LABEL := &"current_player_label"
const REF_HAND_CONTAINER := &"hand_container"

var hand_card_nodes: Dictionary = {} # card_id -> Control
var solo_golems_tray: HBoxContainer = null
var center_hand_area: VBoxContainer = null
var left_seats_container: VBoxContainer = null
var right_seats_container: VBoxContainer = null
var current_player_label: Label = null
var hand_container: HBoxContainer = null

# 节点池化缓存
var _state_machine: InputStateMachine = null
var _cached_panel_players: Array[int] = []
var golem_panel_nodes: Dictionary = {} # seat_id -> PanelContainer
var _mummy_pulse_tweens: Dictionary = {} # seat_id -> Tween
var _give_pulse_tweens: Dictionary = {} # seat_id -> Tween
var _cached_in_give_mode: bool = false
var _cached_give_target_seat: int = -1

func _on_setup(refs: Dictionary) -> void:
	_state_machine = refs.get(REF_STATE_MACHINE, null) as InputStateMachine
	var ext_hand_nodes = refs.get(REF_HAND_CARD_NODES, null)
	hand_card_nodes = ext_hand_nodes if ext_hand_nodes is Dictionary else {}
	solo_golems_tray = refs.get(REF_SOLO_GOLEMS_TRAY, null) as HBoxContainer
	center_hand_area = refs.get(REF_CENTER_HAND_AREA, null) as VBoxContainer
	left_seats_container = refs.get(REF_LEFT_SEATS_CONTAINER, null) as VBoxContainer
	right_seats_container = refs.get(REF_RIGHT_SEATS_CONTAINER, null) as VBoxContainer
	current_player_label = refs.get(REF_CURRENT_PLAYER_LABEL, null) as Label
	hand_container = refs.get(REF_HAND_CONTAINER, null) as HBoxContainer

func _on_render(state: GameState) -> void:
	refresh_hand(state)

func _on_dispose() -> void:
	_kill_mummy_tweens()
	_kill_give_tweens()
	_state_machine = null
	_cached_in_give_mode = false
	_cached_give_target_seat = -1
	hand_card_nodes.clear()
	_cached_panel_players.clear()
	golem_panel_nodes.clear()
	solo_golems_tray = null
	center_hand_area = null
	left_seats_container = null
	right_seats_container = null
	current_player_label = null
	hand_container = null

func _kill_mummy_tweens() -> void:
	_tween_group.kill_tag(&"mummy_pulse")
	_mummy_pulse_tweens.clear()

func _kill_give_tweens() -> void:
	for sid in _give_pulse_tweens:
		var tw: Tween = _give_pulse_tweens[sid]
		if tw != null and tw.is_valid():
			tw.kill()
	_give_pulse_tweens.clear()

func _on_active_hand_card_clicked(_view_node: Control, cid: int) -> void:
	active_card_clicked.emit(cid)

func _on_active_hand_card_rotated(view_node: Control, cid: int) -> void:
	var rot: bool = bool(view_node.get("is_rotated")) if view_node != null else false
	active_card_rotated.emit(cid, rot)

func _on_inactive_hand_card_clicked(_view_node: Control, seat_id: int = -1) -> void:
	inactive_card_clicked.emit(seat_id)

func _on_golem_panel_gui_input(event: InputEvent, panel: PanelContainer) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var sid: int = int(panel.get_meta("seat_id", -1))
		if sid >= 0:
			if _state_machine != null and _state_machine.current_state == InputStateMachine.State.GIVE_MODE:
				_state_machine.set_give_target_seat(sid)
				return
			golem_panel_mummy_clicked.emit(sid)

func _on_insight_button_pressed(seat_id: int) -> void:
	on_use_insight_pressed(seat_id)

func _on_use_insight_pressed(seat_id: int) -> void:
	on_use_insight_pressed(seat_id)

func set_selected_cards(ctx: StateChangeContext) -> void:
	var c := ctx if ctx != null else StateChangeContext.empty()
	for cid in hand_card_nodes:
		var node = hand_card_nodes[cid]
		if is_instance_valid(node) and node.has_method("set_selected"):
			var is_sel: bool = (cid == c.selected_card_id) or c.selected_cards.has(cid) or (cid == c.give_card_id) or (cid == c.extra_discard)
			node.set_selected(is_sel)
	call_deferred("_reapply_selected_offsets")

func _reapply_selected_offsets() -> void:
	for cid in hand_card_nodes:
		var node = hand_card_nodes[cid]
		if is_instance_valid(node) and node.has_method("_update_selected_offset"):
			node._update_selected_offset()

func refresh_hand(state: GameState) -> void:
	if state == null:
		return
	var cur_player := state.get_current_player()
	hand_card_nodes.clear()

	if state.game_mode == GameState.GameMode.SOLO_GOLEMS:
		if center_hand_area != null:
			center_hand_area.visible = false
		if left_seats_container != null:
			left_seats_container.visible = false
		if right_seats_container != null:
			right_seats_container.visible = false
		if solo_golems_tray != null:
			solo_golems_tray.visible = true
			render_solo_golems_tray(state)
	else:
		if solo_golems_tray != null:
			solo_golems_tray.visible = false
		if left_seats_container != null:
			left_seats_container.visible = true
		if right_seats_container != null:
			right_seats_container.visible = false
		if center_hand_area != null:
			center_hand_area.visible = true
			if current_player_label != null:
				current_player_label.text = tr(LocalizationKeys.UI_BOARD_HAND_TITLE_FMT) % [cur_player.seat_name, cur_player.hand.size()]
			if hand_container != null:
				for child in hand_container.get_children():
					child.queue_free()
				for cid in cur_player.hand:
					var card: CardInstance = state.get_card(cid)
					var cv := CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.INTERACTIVE_HAND)
					if cv != null:
						cv.card_clicked.connect(_on_active_hand_card_clicked.bind(cid))
						if cv.has_signal("card_rotated"):
							cv.card_rotated.connect(_on_active_hand_card_rotated.bind(cid))
						hand_container.add_child(cv)
						hand_card_nodes[cid] = cv

func render_solo_golems_tray(state: GameState) -> void:
	if solo_golems_tray == null:
		return

	var cur_seat := state.current_seat_id
	var need_rebuild := (solo_golems_tray.get_child_count() != state.players.size())

	if need_rebuild:
		_kill_mummy_tweens()
		for child in solo_golems_tray.get_children():
			child.queue_free()
		_cached_panel_players.clear()
		golem_panel_nodes.clear()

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
		panel.set_meta("seat_id", p.seat_id)
		golem_panel_nodes[p.seat_id] = panel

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
						if cv.has_signal("card_rotated"):
							cv.card_rotated.connect(_on_active_hand_card_rotated.bind(cid))
						hand_card_nodes[cid] = cv
					else:
						cv.card_clicked.connect(_on_inactive_hand_card_clicked.bind(p.seat_id))
					cards_row.add_child(cv)

	var in_give: bool = (_state_machine != null and _state_machine.current_state == InputStateMachine.State.GIVE_MODE) or (_state_machine == null and _cached_in_give_mode)
	var target_seat: int = _state_machine.selected_give_target_seat if _state_machine != null else _cached_give_target_seat
	if state.phase == GameState.Phase.AWAITING_MUMMY_DRAW:
		_hide_all_give_banners()
		refresh_mummy_target_highlights(state)
	elif in_give:
		refresh_give_target_highlights(state, true, target_seat)
	else:
		refresh_mummy_target_highlights(state)

func _create_golem_panel_container(p: PlayerState, is_active_seat: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(340, 185)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.set_meta("seat_id", p.seat_id)
	panel.gui_input.connect(_on_golem_panel_gui_input.bind(panel))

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

	var mummy_banner := Label.new()
	mummy_banner.name = "MummyBanner"
	mummy_banner.text = ""
	mummy_banner.visible = false
	mummy_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mummy_banner.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
	mummy_banner.add_theme_color_override("font_color", ThemeStyles.COLOR_HAND_MUMMY_BANNER)
	vbox.add_child(mummy_banner)

	var give_banner := Label.new()
	give_banner.name = "GiveBanner"
	give_banner.text = ""
	give_banner.visible = false
	give_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	give_banner.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
	vbox.add_child(give_banner)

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
	btn_insight.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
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
		sb.bg_color = ThemeStyles.COLOR_HAND_PANEL_ACTIVE_BG
		sb.border_color = ThemeStyles.COLOR_BOARD_RECIPE_LABEL
		sb.set_border_width_all(2)
	else:
		sb.bg_color = ThemeStyles.COLOR_HAND_PANEL_IDLE_BG
		sb.border_color = ThemeStyles.COLOR_HAND_PANEL_IDLE_BDR
		sb.set_border_width_all(1)
	sb.set_corner_radius_all(ThemeStyles.RADIUS_MD)

func _update_title_label(lbl: Label, p: PlayerState, is_active_seat: bool) -> void:
	if is_active_seat:
		lbl.text = tr(LocalizationKeys.UI_BOARD_GOLEM_ACTIVE_FMT) % [p.seat_name, p.hand.size()]
		lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_BOARD_RECIPE_LABEL)
	else:
		lbl.text = tr(LocalizationKeys.UI_BOARD_GOLEM_IDLE_FMT) % [p.seat_name, p.hand.size()]
		lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
	lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)

func _update_insight_button(btn: Button, p: PlayerState) -> void:
	btn.text = tr(LocalizationKeys.UI_BOARD_INSIGHT_BTN_FMT) % p.insight_tokens
	btn.tooltip_text = tr(LocalizationKeys.UI_BOARD_INSIGHT_TOOLTIP)
	for conn in btn.pressed.get_connections():
		btn.pressed.disconnect(conn.callable)
	if p.insight_tokens <= 0 or p.draw_pile.is_empty():
		btn.disabled = true
	else:
		btn.disabled = false
		btn.pressed.connect(_on_insight_button_pressed.bind(p.seat_id))

func on_use_insight_pressed(seat_id: int) -> void:
	if _engine == null:
		return
	var cmd := UseInsightCommand.new(seat_id)
	var res := _engine.execute_command(cmd)
	if res.is_valid:
		_emit_feedback(tr(LocalizationKeys.UI_BOARD_INSIGHT_SUCCESS_FMT) % seat_id, false)
		_emit_refresh()
	else:
		_emit_feedback(tr(LocalizationKeys.UI_BOARD_INSIGHT_FAIL_FMT) % res.error_message, true)

func _hide_all_give_banners() -> void:
	_kill_give_tweens()
	for sid in golem_panel_nodes:
		var panel: PanelContainer = golem_panel_nodes[sid] as PanelContainer
		if panel == null or not is_instance_valid(panel):
			continue
		panel.set_meta("give_role", PlayerSeatPanel.GiveHighlightRole.NONE)
		var g_banner := panel.get_node_or_null("Margin/VBox/GiveBanner") as Label
		if g_banner != null:
			g_banner.text = ""
			g_banner.visible = false
			g_banner.remove_theme_stylebox_override("normal")

func refresh_give_target_highlights(state: GameState, in_give_mode: bool, selected_target_seat: int = -1) -> void:
	_cached_in_give_mode = in_give_mode
	_cached_give_target_seat = selected_target_seat
	_kill_give_tweens()
	if state == null or state.game_mode != GameState.GameMode.SOLO_GOLEMS:
		return
	if state.phase == GameState.Phase.AWAITING_MUMMY_DRAW:
		_hide_all_give_banners()
		return
	if not in_give_mode:
		for p in state.players:
			_restore_golem_normal_style(p.seat_id, p.seat_id == state.current_seat_id)
			var panel: PanelContainer = golem_panel_nodes.get(p.seat_id, null) as PanelContainer
			if panel != null and is_instance_valid(panel):
				var title_lbl := panel.get_node_or_null("Margin/VBox/TopRow/TitleLabel") as Label
				if title_lbl != null:
					_update_title_label(title_lbl, p, p.seat_id == state.current_seat_id)
		return

	var has_any_sel: bool = (selected_target_seat != -1)
	for p in state.players:
		if not golem_panel_nodes.has(p.seat_id):
			continue
		var panel: PanelContainer = golem_panel_nodes[p.seat_id] as PanelContainer
		if panel == null or not is_instance_valid(panel):
			continue
		var mummy_banner := panel.get_node_or_null("Margin/VBox/MummyBanner") as Label
		if mummy_banner != null:
			mummy_banner.text = ""
			mummy_banner.visible = false
		var give_banner := panel.get_node_or_null("Margin/VBox/GiveBanner") as Label
		var title_lbl := panel.get_node_or_null("Margin/VBox/TopRow/TitleLabel") as Label

		var is_sender := (p.seat_id == state.current_seat_id)
		var is_selected := (not is_sender and p.seat_id == selected_target_seat)
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(ThemeStyles.RADIUS_MD)

		if is_sender:
			panel.set_meta("give_role", PlayerSeatPanel.GiveHighlightRole.SENDER_SELF)
			_apply_panel_stylebox(sb, true)
			panel.modulate = Color.WHITE
			panel.mouse_default_cursor_shape = Control.CURSOR_ARROW
			if give_banner != null:
				give_banner.text = tr(LocalizationKeys.UI_BOARD_GOLEM_GIVE_SENDER_BANNER)
				give_banner.add_theme_color_override("font_color", ThemeStyles.COLOR_ACTIVE_SEAT_GOLD)
				give_banner.remove_theme_stylebox_override("normal")
				give_banner.visible = true
			if title_lbl != null:
				title_lbl.text = tr(LocalizationKeys.UI_BOARD_GOLEM_GIVE_SENDER_TITLE_FMT) % p.seat_name
				title_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_ACTIVE_SEAT_GOLD)
		elif is_selected:
			panel.set_meta("give_role", PlayerSeatPanel.GiveHighlightRole.SELECTED_TARGET)
			sb.bg_color = ThemeStyles.COLOR_GIVE_SELECTED_BG
			sb.border_color = ThemeStyles.COLOR_GIVE_SELECTED_BORDER
			sb.set_border_width_all(4)
			sb.shadow_color = ThemeStyles.COLOR_GIVE_SELECTED_SHADOW
			sb.shadow_size = 18
			panel.modulate = Color.WHITE
			panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			if give_banner != null:
				give_banner.text = tr(LocalizationKeys.UI_BOARD_GOLEM_GIVE_SELECTED_BANNER)
				give_banner.add_theme_color_override("font_color", Color.WHITE)
				give_banner.add_theme_stylebox_override(
					"normal",
					ThemeStyles.make_flat_style(ThemeStyles.COLOR_GIVE_SELECTED_BADGE, ThemeStyles.COLOR_GIVE_SELECTED_TEXT, ThemeStyles.RADIUS_SM, 1)
				)
				give_banner.visible = true
			if title_lbl != null:
				title_lbl.text = tr(LocalizationKeys.UI_BOARD_GOLEM_GIVE_SELECTED_TITLE_FMT) % p.seat_name
				title_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_GIVE_SELECTED_TEXT)
		elif not has_any_sel:
			panel.set_meta("give_role", PlayerSeatPanel.GiveHighlightRole.CANDIDATE)
			sb.bg_color = ThemeStyles.COLOR_SEAT_GIVE_BG
			sb.border_color = ThemeStyles.COLOR_GIVE_TARGET_EMERALD
			sb.set_border_width_all(3)
			sb.shadow_color = ThemeStyles.COLOR_SEAT_GIVE_SHADOW
			sb.shadow_size = 14
			panel.modulate = Color.WHITE
			panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			if give_banner != null:
				give_banner.text = tr(LocalizationKeys.UI_BOARD_GOLEM_GIVE_CANDIDATE_BANNER)
				give_banner.add_theme_color_override("font_color", ThemeStyles.COLOR_GIVE_TARGET_EMERALD)
				give_banner.remove_theme_stylebox_override("normal")
				give_banner.visible = true
			if title_lbl != null:
				title_lbl.text = tr(LocalizationKeys.UI_BOARD_GOLEM_GIVE_CANDIDATE_TITLE_FMT) % p.seat_name
				title_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_GIVE_TARGET_EMERALD)
			if panel.is_inside_tree():
				var tw := panel.create_tween().set_loops()
				tw.tween_property(panel, "modulate:a", 0.72, 0.38)
				tw.tween_property(panel, "modulate:a", 1.0, 0.38)
				_give_pulse_tweens[p.seat_id] = tw
		else:
			panel.set_meta("give_role", PlayerSeatPanel.GiveHighlightRole.CANDIDATE)
			sb.bg_color = ThemeStyles.COLOR_GIVE_DIM_BG
			sb.border_color = ThemeStyles.COLOR_GIVE_DIM_BORDER
			sb.set_border_width_all(1)
			sb.shadow_size = 0
			panel.modulate = ThemeStyles.COLOR_GIVE_DIM_MODULATE
			panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			if give_banner != null:
				give_banner.text = tr(LocalizationKeys.UI_BOARD_GOLEM_GIVE_SWITCH_BANNER)
				give_banner.add_theme_color_override("font_color", ThemeStyles.COLOR_GIVE_DIM_TEXT)
				give_banner.remove_theme_stylebox_override("normal")
				give_banner.visible = true
			if title_lbl != null:
				title_lbl.text = tr(LocalizationKeys.UI_BOARD_GOLEM_GIVE_SWITCH_TITLE_FMT) % p.seat_name
				title_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_GIVE_DIM_NAME_TEXT)

		panel.add_theme_stylebox_override("panel", sb)

func refresh_mummy_target_highlights(state: GameState) -> void:
	if state == null:
		return
	_kill_mummy_tweens()
	var is_mummy_phase: bool = (state.phase == GameState.Phase.AWAITING_MUMMY_DRAW)
	for p in state.players:
		if not golem_panel_nodes.has(p.seat_id):
			continue
		if is_mummy_phase:
			set_golem_mummy_targetable(p.seat_id, not p.draw_pile.is_empty(), p.draw_pile.size())
		else:
			_restore_golem_normal_style(p.seat_id, p.seat_id == state.current_seat_id)

func set_golem_mummy_targetable(seat_id: int, targetable: bool, deck_count: int) -> void:
	if not golem_panel_nodes.has(seat_id):
		return
	var panel: PanelContainer = golem_panel_nodes[seat_id] as PanelContainer
	if panel == null or not is_instance_valid(panel):
		return
	panel.set_meta("mummy_targetable", targetable)

	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(ThemeStyles.RADIUS_MD)
	var banner := panel.get_node_or_null("Margin/VBox/MummyBanner") as Label
	if targetable:
		sb.bg_color = ThemeStyles.COLOR_SEAT_MUMMY_BG
		sb.border_color = ThemeStyles.COLOR_SEAT_MUMMY_BORDER
		sb.set_border_width_all(3)
		sb.shadow_color = ThemeStyles.COLOR_HAND_MUMMY_SHADOW
		sb.shadow_size = 14
		panel.modulate = Color.WHITE
		panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if banner != null:
			banner.text = tr(LocalizationKeys.UI_BOARD_GOLEM_MUMMY_TARGET_FMT) % deck_count
			banner.add_theme_color_override("font_color", ThemeStyles.COLOR_HAND_MUMMY_BANNER)
			banner.visible = true
		if panel.is_inside_tree() and not _tween_group.is_reduce_motion():
			var tw := _tween_group.create_tween(panel, &"mummy_pulse", false)
			if tw != null:
				tw.set_loops()
				tw.tween_property(panel, "modulate:a", 0.78, 0.4)
				tw.tween_property(panel, "modulate:a", 1.0, 0.4)
				_mummy_pulse_tweens[seat_id] = tw
	else:
		sb.bg_color = ThemeStyles.COLOR_HAND_EMPTY_MUMMY_BG
		sb.border_color = ThemeStyles.COLOR_HAND_PANEL_IDLE_BDR
		sb.set_border_width_all(1)
		panel.modulate = ThemeStyles.COLOR_HAND_DIM_MODULATE
		panel.mouse_default_cursor_shape = Control.CURSOR_ARROW
		if banner != null:
			banner.text = tr(LocalizationKeys.UI_BOARD_GOLEM_MUMMY_EMPTY)
			banner.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_MUTED)
			banner.visible = true
	panel.add_theme_stylebox_override("panel", sb)

func _restore_golem_normal_style(seat_id: int, is_active_seat: bool) -> void:
	if not golem_panel_nodes.has(seat_id):
		return
	var panel: PanelContainer = golem_panel_nodes[seat_id] as PanelContainer
	if panel == null or not is_instance_valid(panel):
		return
	panel.set_meta("mummy_targetable", false)
	panel.set_meta("give_role", PlayerSeatPanel.GiveHighlightRole.NONE)
	panel.modulate = Color.WHITE
	panel.mouse_default_cursor_shape = Control.CURSOR_ARROW
	var sb := StyleBoxFlat.new()
	_apply_panel_stylebox(sb, is_active_seat)
	panel.add_theme_stylebox_override("panel", sb)
	var banner := panel.get_node_or_null("Margin/VBox/MummyBanner") as Label
	if banner != null:
		banner.text = ""
		banner.visible = false
	var g_banner := panel.get_node_or_null("Margin/VBox/GiveBanner") as Label
	if g_banner != null:
		g_banner.text = ""
		g_banner.visible = false
		g_banner.remove_theme_stylebox_override("normal")

func highlight_drawn_card(card_id: int) -> void:
	if not hand_card_nodes.has(card_id):
		return
	var node: Control = hand_card_nodes[card_id] as Control
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return
	node.modulate = ThemeStyles.COLOR_HAND_DRAW_FLASH
	var tw := _tween_group.create_tween(node, StringName("drawn_card_%d" % card_id))
	if tw == null:
		node.modulate = Color.WHITE
		node.scale = Vector2.ONE
		return
	if _tween_group.is_reduce_motion():
		tw.tween_property(node, "modulate", Color.WHITE, 0.1)
	else:
		tw.tween_property(node, "scale", Vector2(1.08, 1.08), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(node, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_property(node, "modulate", Color.WHITE, 0.45)
