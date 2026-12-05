# 牌桌两翼席位与心心恢复脉冲调度器 (顺时针席位排布、数据刷新、木乃伊/传递目标高亮、回心脉冲)
class_name BoardSeatPresenter
extends BoardPresenterBase

signal seat_panel_clicked(seat_id: int)
signal heart_restored_notified(msg: String)

const DEFAULT_PREFAB_SEAT_PANEL := preload("res://scenes/components/PlayerSeatPanel.tscn")

const REF_LEFT_SEATS_CONTAINER := &"left_seats_container"
const REF_RIGHT_SEATS_CONTAINER := &"right_seats_container"
const REF_SEAT_PANEL_NODES := &"seat_panel_nodes"
const REF_GIVE_TARGET_LABEL := &"give_target_label"
const REF_HEART_TOKEN_NODES := &"heart_token_nodes"
const REF_PREFAB_SEAT_PANEL := &"prefab_seat_panel"

var left_seats_container: VBoxContainer = null
var right_seats_container: VBoxContainer = null
var seat_panel_nodes: Dictionary = {}
var give_target_label: Label = null
var heart_token_nodes: Array[ResourceToken] = []
var _prefab_seat_panel: PackedScene = DEFAULT_PREFAB_SEAT_PANEL

var last_available_hearts: int = -1
var _state_machine: InputStateMachine = null
var _cached_input_state: InputStateMachine.State = InputStateMachine.State.IDLE
var _cached_target_seat: int = -1
var _wheel_viewport: Control = null
var _wheel_wrappers: Dictionary = {} # seat_id -> Control
var _wheel_mirror_wrapper: Control = null
var _wheel_mirror_panel: PlayerSeatPanel = null
var _last_wheel_seat_id: int = -1
var _give_target_dialog: GiveTargetDialog = null
var _deck_pile_root: VBoxContainer = null
var _deck_stack_holder: Control = null
var _deck_count_label: Label = null
var _cached_deck_seat_id: int = -1
var _cached_deck_count: int = -1

func _on_setup(refs: Dictionary) -> void:
	_state_machine = refs.get(REF_STATE_MACHINE, null) as InputStateMachine
	left_seats_container = refs.get(REF_LEFT_SEATS_CONTAINER, null) as VBoxContainer
	right_seats_container = refs.get(REF_RIGHT_SEATS_CONTAINER, null) as VBoxContainer
	var ext_seats = refs.get(REF_SEAT_PANEL_NODES, null)
	seat_panel_nodes = ext_seats if ext_seats is Dictionary else {}
	give_target_label = refs.get(REF_GIVE_TARGET_LABEL, null) as Label
	var ext_hearts = refs.get(REF_HEART_TOKEN_NODES, null)
	if ext_hearts is Array[ResourceToken]:
		heart_token_nodes = ext_hearts
	else:
		heart_token_nodes = []
	var custom_sp := refs.get(REF_PREFAB_SEAT_PANEL, null) as PackedScene
	_prefab_seat_panel = custom_sp if custom_sp != null else DEFAULT_PREFAB_SEAT_PANEL

	_cached_input_state = InputStateMachine.State.IDLE
	_cached_target_seat = -1
	var st := _get_state()
	if st != null:
		if st.resources != null:
			last_available_hearts = st.resources.available_hearts
		rebuild_seats(st)

func rebuild_seats(state: GameState) -> void:
	if state == null or left_seats_container == null or right_seats_container == null:
		return
	_tween_group.kill_tag(&"wheel_spin")
	for child in left_seats_container.get_children():
		left_seats_container.remove_child(child)
		child.queue_free()
	for child in right_seats_container.get_children():
		right_seats_container.remove_child(child)
		child.queue_free()
	right_seats_container.visible = true
	seat_panel_nodes.clear()
	_wheel_wrappers.clear()
	_wheel_mirror_wrapper = null
	_wheel_mirror_panel = null
	_last_wheel_seat_id = -1
	_cached_deck_seat_id = -1
	_cached_deck_count = -1

	_build_right_deck_pile()

	_wheel_viewport = Control.new()
	_wheel_viewport.name = "SeatWheelViewport"
	_wheel_viewport.clip_contents = true
	_wheel_viewport.custom_minimum_size = Vector2(280, 224)
	_wheel_viewport.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_wheel_viewport.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_wheel_viewport.mouse_filter = Control.MOUSE_FILTER_PASS
	left_seats_container.add_child(_wheel_viewport)

	for p in state.players:
		var wrapper := _create_wheel_wrapper("SeatWrapper_%d" % p.seat_id)
		_wheel_viewport.add_child(wrapper)
		var sp: PlayerSeatPanel = _prefab_seat_panel.instantiate()
		sp.setup(p.seat_id, p.seat_name)
		sp.seat_clicked.connect(_on_seat_clicked)
		wrapper.add_child(sp)
		seat_panel_nodes[p.seat_id] = sp
		_wheel_wrappers[p.seat_id] = wrapper

	if state.players.size() == 2:
		_wheel_mirror_wrapper = _create_wheel_wrapper("SeatWrapper_Mirror")
		_wheel_viewport.add_child(_wheel_mirror_wrapper)
		_wheel_mirror_panel = _prefab_seat_panel.instantiate()
		_wheel_mirror_panel.seat_clicked.connect(_on_seat_clicked)
		_wheel_mirror_wrapper.add_child(_wheel_mirror_panel)

	_layout_wheel(state, false)

func _create_wheel_wrapper(p_name: String) -> Control:
	var w := Control.new()
	w.name = p_name
	w.custom_minimum_size = Vector2(240.0, 80.0)
	w.size = Vector2(240.0, 80.0)
	w.pivot_offset = Vector2(120.0, 40.0)
	w.mouse_filter = Control.MOUSE_FILTER_PASS
	return w

func _on_seat_clicked(seat_id: int) -> void:
	seat_panel_clicked.emit(seat_id)

func _on_render(state: GameState) -> void:
	for p in state.players:
		if seat_panel_nodes.has(p.seat_id):
			var sp: PlayerSeatPanel = seat_panel_nodes[p.seat_id]
			if sp == null or not is_instance_valid(sp):
				continue
			sp.update_data(p.hand.size(), p.draw_pile.size(), p.seat_id == state.current_seat_id)
	_layout_wheel(state, false)
	_update_right_deck_pile(state)
	var active_state: InputStateMachine.State = _state_machine.current_state if _state_machine != null else _cached_input_state
	var active_target: int = _state_machine.selected_give_target_seat if _state_machine != null else _cached_target_seat
	sync_target_highlights(state, active_state, active_target)
	if state.resources != null:
		last_available_hearts = state.resources.available_hearts

func run_wheel_spin_step(state: GameState, step_done: Callable, task_ctx: Dictionary = {}) -> void:
	if state == null or state.get_mode_strategy().allows_insight_skill() or _wheel_viewport == null or not is_instance_valid(_wheel_viewport):
		if step_done.is_valid():
			step_done.call()
		return
	var is_instant := bool(task_ctx.get("instant", false))
	var reduce := bool(task_ctx.get("reduce_motion", _tween_group.is_reduce_motion()))
	var cur_sid := state.current_seat_id
	if is_instant or reduce or not _wheel_viewport.is_inside_tree() or _last_wheel_seat_id == -1 or _last_wheel_seat_id == cur_sid:
		_layout_wheel(state, false)
		if step_done.is_valid():
			step_done.call()
		return
	var grp := task_ctx.get("group", _tween_group) as TweenGroup
	_layout_wheel(state, true, step_done, grp)

func _layout_wheel(state: GameState, allow_animate: bool, on_spin_done: Callable = Callable(), p_group: TweenGroup = null) -> void:
	if state == null or _wheel_viewport == null or not is_instance_valid(_wheel_viewport):
		return
	var total := state.players.size()
	if total <= 0:
		return

	var cur_idx := 0
	for i in range(total):
		if state.players[i].seat_id == state.current_seat_id:
			cur_idx = i
			break

	var cur_sid: int = state.players[cur_idx].seat_id
	var prev_idx: int = (cur_idx - 1 + total) % total
	var next_idx: int = (cur_idx + 1) % total
	var prev_sid: int = state.players[prev_idx].seat_id
	var next_sid: int = state.players[next_idx].seat_id

	var vw := _wheel_viewport.size.x if _wheel_viewport.size.x > 40.0 else _wheel_viewport.custom_minimum_size.x
	var panel_sz := Vector2(240.0, 80.0)
	var base_x := (vw - panel_sz.x) * 0.5
	var pos_exit := Vector2(base_x, -36.0 - panel_sz.y * 0.5)
	var pos_prev := Vector2(base_x, 38.0 - panel_sz.y * 0.5)
	var pos_cur := Vector2(base_x, 112.0 - panel_sz.y * 0.5)
	var pos_next := Vector2(base_x, 186.0 - panel_sz.y * 0.5)
	var pos_enter := Vector2(base_x, 260.0 - panel_sz.y * 0.5)

	var scale_side := Vector2(0.82, 0.82)
	var scale_cur := Vector2(1.04, 1.04)

	# 先隐藏全部外层滚轮槽位，再按滚轮三槽精确激活（内层 PlayerSeatPanel 的状态刷新绝不污染外层滚轮比例）
	for sid in _wheel_wrappers:
		var w: Control = _wheel_wrappers[sid]
		if w != null and is_instance_valid(w):
			w.visible = false
			w.pivot_offset = panel_sz * 0.5

	var cur_wrap: Control = _wheel_wrappers.get(cur_sid, null) as Control
	var next_wrap: Control = _wheel_wrappers.get(next_sid, null) as Control if total > 1 else null
	var prev_wrap: Control = null
	var exit_wrap: Control = null
	if total == 2:
		prev_wrap = _wheel_mirror_wrapper
		if _wheel_mirror_panel != null and is_instance_valid(_wheel_mirror_panel):
			var prev_p := state.players[prev_idx]
			_wheel_mirror_panel.setup(prev_p.seat_id, prev_p.seat_name)
			_wheel_mirror_panel.update_data(prev_p.hand.size(), prev_p.draw_pile.size(), false)
		if prev_wrap != null and is_instance_valid(prev_wrap):
			prev_wrap.pivot_offset = panel_sz * 0.5
	elif total >= 3:
		prev_wrap = _wheel_wrappers.get(prev_sid, null) as Control
		if total >= 4:
			var exit_idx: int = (cur_idx - 2 + total) % total
			var exit_sid: int = state.players[exit_idx].seat_id
			if exit_sid != next_sid and exit_sid != prev_sid and exit_sid != cur_sid:
				exit_wrap = _wheel_wrappers.get(exit_sid, null) as Control

	var should_spin: bool = allow_animate and (_last_wheel_seat_id != -1) and (_last_wheel_seat_id != cur_sid) and _wheel_viewport.is_inside_tree() and not _tween_group.is_reduce_motion()
	if allow_animate or _last_wheel_seat_id == -1:
		_last_wheel_seat_id = cur_sid

	if should_spin:
		var grp := p_group if p_group != null else _tween_group
		var tw := grp.create_tween(_wheel_viewport, &"wheel_spin", true)
		if tw != null:
			const SPIN_DUR := 0.62
			if exit_wrap != null and is_instance_valid(exit_wrap):
				exit_wrap.visible = true
				exit_wrap.z_index = 0
				exit_wrap.position = pos_prev
				exit_wrap.scale = scale_side
				exit_wrap.modulate.a = 0.70
			if prev_wrap != null and is_instance_valid(prev_wrap):
				prev_wrap.visible = true
				prev_wrap.z_index = 2
				prev_wrap.position = pos_cur
				prev_wrap.scale = scale_cur
				prev_wrap.modulate.a = 1.0
			if cur_wrap != null and is_instance_valid(cur_wrap):
				cur_wrap.visible = true
				cur_wrap.z_index = 5
				cur_wrap.position = pos_next
				cur_wrap.scale = scale_side
				cur_wrap.modulate.a = 0.70
			if next_wrap != null and is_instance_valid(next_wrap):
				next_wrap.visible = true
				next_wrap.z_index = 1
				next_wrap.position = pos_enter
				next_wrap.scale = Vector2(0.70, 0.70)
				next_wrap.modulate.a = 0.0

			tw.tween_method(func(t: float):
				var e := CardAnimator.cubic_bezier_ease(t, 0.18, 1.10, 0.30, 1.0)
				var e_clamped := clampf(e, 0.0, 1.15)
				if exit_wrap != null and is_instance_valid(exit_wrap):
					exit_wrap.position = pos_prev.lerp(pos_exit, e)
					exit_wrap.scale = scale_side.lerp(Vector2(0.70, 0.70), clampf(t, 0.0, 1.0))
					exit_wrap.modulate.a = lerpf(0.70, 0.0, clampf(t * 1.25, 0.0, 1.0))
				if prev_wrap != null and is_instance_valid(prev_wrap):
					prev_wrap.position = pos_cur.lerp(pos_prev, e)
					prev_wrap.scale = scale_cur.lerp(scale_side, e_clamped)
					prev_wrap.modulate.a = lerpf(1.0, 0.70, clampf(t, 0.0, 1.0))
				if cur_wrap != null and is_instance_valid(cur_wrap):
					cur_wrap.position = pos_next.lerp(pos_cur, e)
					cur_wrap.scale = scale_side.lerp(scale_cur, e_clamped)
					cur_wrap.modulate.a = lerpf(0.70, 1.0, clampf(t, 0.0, 1.0))
				if next_wrap != null and is_instance_valid(next_wrap):
					next_wrap.position = pos_enter.lerp(pos_next, e)
					next_wrap.scale = Vector2(0.70, 0.70).lerp(scale_side, e_clamped)
					next_wrap.modulate.a = lerpf(0.0, 0.70, clampf(t, 0.0, 1.0))
			, 0.0, 1.0, SPIN_DUR)
			tw.tween_callback(func():
				if exit_wrap != null and is_instance_valid(exit_wrap):
					exit_wrap.visible = false
					exit_wrap.modulate.a = 1.0
				if on_spin_done.is_valid():
					on_spin_done.call()
			)
			return

	if should_spin and on_spin_done.is_valid():
		on_spin_done.call()

	_tween_group.kill_tag(&"wheel_spin")
	if prev_wrap != null and is_instance_valid(prev_wrap):
		prev_wrap.visible = true
		prev_wrap.z_index = 1
		prev_wrap.position = pos_prev
		prev_wrap.scale = scale_side
		prev_wrap.modulate.a = 0.70
	if cur_wrap != null and is_instance_valid(cur_wrap):
		cur_wrap.visible = true
		cur_wrap.z_index = 5
		cur_wrap.position = pos_cur
		cur_wrap.scale = scale_cur
		cur_wrap.modulate.a = 1.0
	if next_wrap != null and is_instance_valid(next_wrap):
		next_wrap.visible = true
		next_wrap.z_index = 1
		next_wrap.position = pos_next
		next_wrap.scale = scale_side
		next_wrap.modulate.a = 0.70

func sync_target_highlights(state: GameState, current_input_state: InputStateMachine.State, target_seat: int = -1) -> void:
	_cached_input_state = current_input_state
	_cached_target_seat = target_seat
	if state == null:
		return
	var is_mummy_phase: bool = state.is_executing_effect(&"ABILITY_MUMMY") or (state.phase == GameState.Phase.AWAITING_MUMMY_DRAW)
	var in_give_mode: bool = (not is_mummy_phase) and (current_input_state == InputStateMachine.State.GIVE_MODE)
	var has_any_sel: bool = (target_seat != -1)

	for sid in seat_panel_nodes:
		var sp: PlayerSeatPanel = seat_panel_nodes[sid]
		if sp == null or not is_instance_valid(sp):
			continue
		if is_mummy_phase:
			var p_mummy := state.get_player(sid)
			if p_mummy != null and not p_mummy.draw_pile.is_empty():
				sp.set_targetable(true, tr(LocalizationKeys.UI_BOARD_SEAT_MUMMY_DRAW_FMT) % p_mummy.draw_pile.size())
			else:
				sp.set_targetable(false)
		elif in_give_mode:
			if sid == state.current_seat_id:
				sp.set_give_state(PlayerSeatPanel.GiveHighlightRole.SENDER_SELF, has_any_sel)
			elif sid == target_seat:
				sp.set_give_state(PlayerSeatPanel.GiveHighlightRole.SELECTED_TARGET, has_any_sel)
			else:
				sp.set_give_state(PlayerSeatPanel.GiveHighlightRole.CANDIDATE, has_any_sel)
		else:
			sp.set_give_state(PlayerSeatPanel.GiveHighlightRole.NONE, false)

	_update_give_target_label(state, current_input_state, target_seat)
	_sync_give_target_dialog(state, in_give_mode, target_seat)

func _sync_give_target_dialog(state: GameState, in_give_mode: bool, target_seat: int) -> void:
	if in_give_mode and state.get_mode_strategy().should_suspend_on_ghost() and target_seat == -1:
		if _board_view != null and is_instance_valid(_board_view) and _board_view.is_inside_tree():
			if _give_target_dialog == null or not is_instance_valid(_give_target_dialog):
				_give_target_dialog = GiveTargetDialog.new()
				_give_target_dialog.target_selected.connect(_on_give_dialog_target_selected)
				_give_target_dialog.canceled.connect(_on_give_dialog_canceled)
			UILayers.mount_to_layer(_board_view, _give_target_dialog, UILayers.LAYER_MODAL)
			if not _give_target_dialog.visible:
				var sel_cid: int = _state_machine.selected_hand_card_id if _state_machine != null else -1
				_give_target_dialog.open_dialog(state, sel_cid)
	elif _give_target_dialog != null and is_instance_valid(_give_target_dialog):
		_give_target_dialog.close_dialog()

func _on_give_dialog_target_selected(seat_id: int) -> void:
	if _state_machine == null:
		return
	_state_machine.set_give_target_seat(seat_id)
	if _state_machine.selected_hand_card_id >= 0:
		_state_machine.confirm_give_card()

func _on_give_dialog_canceled() -> void:
	if _state_machine != null:
		_state_machine.cancel_to_idle()

func _update_give_target_label(state: GameState, current_input_state: InputStateMachine.State, target_seat: int) -> void:
	if give_target_label == null:
		return
	if current_input_state == InputStateMachine.State.GIVE_MODE and target_seat != -1:
		var target_player := state.get_player(target_seat)
		if target_player != null:
			give_target_label.text = tr(LocalizationKeys.UI_BOARD_GIVE_TARGET_SELECTED_FMT) % target_player.seat_name
			give_target_label.add_theme_color_override("font_color", ThemeStyles.COLOR_GIVE_TARGET_EMERALD)
			return
	give_target_label.text = tr(LocalizationKeys.UI_BOARD_GIVE_TARGET_FMT) % tr(LocalizationKeys.UI_BOARD_GIVE_TARGET_UNSELECTED_HINT)
	give_target_label.add_theme_color_override("font_color", ThemeStyles.COLOR_STATUS_WARNING)

func handle_resources_changed(avail_hearts: int, state: GameState) -> void:
	if last_available_hearts >= 0 and avail_hearts > last_available_hearts:
		var restored_idx: int = avail_hearts - 1
		if restored_idx >= 0 and restored_idx < heart_token_nodes.size():
			var tok: ResourceToken = heart_token_nodes[restored_idx]
			if tok != null and is_instance_valid(tok) and tok.has_method("pulse_restore"):
				tok.pulse_restore()
		if state != null and state.resources != null:
			var r := state.resources
			var msg := tr(LocalizationKeys.UI_BOARD_HEART_RESTORED_FMT) % [r.available_hearts, r.max_hearts]
			heart_restored_notified.emit(msg)
	last_available_hearts = avail_hearts

func _on_dispose() -> void:
	for sid in seat_panel_nodes:
		var sp = seat_panel_nodes[sid]
		if sp != null and is_instance_valid(sp) and sp.seat_clicked.is_connected(_on_seat_clicked):
			sp.seat_clicked.disconnect(_on_seat_clicked)
	_tween_group.kill_tag(&"wheel_spin")
	if _give_target_dialog != null and is_instance_valid(_give_target_dialog) and not _give_target_dialog.is_queued_for_deletion():
		_give_target_dialog.queue_free()
	_give_target_dialog = null
	seat_panel_nodes.clear()
	heart_token_nodes.clear()
	_wheel_viewport = null
	_wheel_wrappers.clear()
	_wheel_mirror_wrapper = null
	_wheel_mirror_panel = null
	_deck_pile_root = null
	_deck_stack_holder = null
	_deck_count_label = null
	_cached_deck_seat_id = -1
	_cached_deck_count = -1
	_last_wheel_seat_id = -1
	left_seats_container = null
	right_seats_container = null
	give_target_label = null
	_state_machine = null
	last_available_hearts = -1
	_cached_input_state = InputStateMachine.State.IDLE
	_cached_target_seat = -1

func _build_right_deck_pile() -> void:
	if right_seats_container == null:
		return
	_deck_pile_root = VBoxContainer.new()
	_deck_pile_root.name = "RightPlayerDeckPile"
	_deck_pile_root.alignment = BoxContainer.ALIGNMENT_CENTER
	_deck_pile_root.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_deck_pile_root.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_deck_pile_root.add_theme_constant_override("separation", 6)
	right_seats_container.add_child(_deck_pile_root)

	_deck_stack_holder = Control.new()
	_deck_stack_holder.name = "DeckStackHolder"
	_deck_stack_holder.custom_minimum_size = Vector2(126.0, 152.0)
	_deck_stack_holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_deck_stack_holder.mouse_filter = Control.MOUSE_FILTER_PASS
	_deck_pile_root.add_child(_deck_stack_holder)

	_deck_count_label = Label.new()
	_deck_count_label.name = "DeckCountLabel"
	_deck_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_deck_count_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	_deck_count_label.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)
	_deck_pile_root.add_child(_deck_count_label)

func _update_right_deck_pile(state: GameState) -> void:
	if state == null or _deck_stack_holder == null or not is_instance_valid(_deck_stack_holder):
		return
	var cur_p := state.get_current_player()
	if cur_p == null:
		return
	var count := cur_p.draw_pile.size()
	if _deck_count_label != null and is_instance_valid(_deck_count_label):
		_deck_count_label.text = "%s 牌库: %d 张" % [cur_p.seat_name, count]
		_deck_count_label.add_theme_color_override("font_color", ThemeStyles.COLOR_STATUS_DANGER if count == 0 else ThemeStyles.COLOR_GOLD_ACCENT)

	if _cached_deck_seat_id == cur_p.seat_id and _cached_deck_count == count:
		return
	_cached_deck_seat_id = cur_p.seat_id
	_cached_deck_count = count

	for ch in _deck_stack_holder.get_children():
		_deck_stack_holder.remove_child(ch)
		ch.queue_free()

	var card_sz := Vector2(96.0, 134.0)
	var base_pos := Vector2(18.0, 14.0)
	if count <= 0:
		var empty_panel := PanelContainer.new()
		empty_panel.position = base_pos
		empty_panel.custom_minimum_size = card_sz
		empty_panel.size = card_sz
		var empty_sb := ThemeStyles.make_flat_style(Color(0.06, 0.08, 0.12, 0.45), Color(0.45, 0.48, 0.56, 0.55), ThemeStyles.RADIUS_MD, 2)
		empty_panel.add_theme_stylebox_override("panel", empty_sb)
		var empty_lbl := Label.new()
		empty_lbl.text = "牌库已空"
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
		empty_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
		empty_panel.add_child(empty_lbl)
		_deck_stack_holder.add_child(empty_panel)
		return

	var layers := mini(count, 5)
	var back_tex := ArtCatalog.get_card_back_texture()
	for i in range(layers):
		var layer_card := PanelContainer.new()
		layer_card.custom_minimum_size = card_sz
		layer_card.size = card_sz
		layer_card.position = base_pos + Vector2(-3.0 * float(i), -2.5 * float(i))
		layer_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var is_top := (i == layers - 1)
		var sb := ThemeStyles.make_flat_style(
			Color(0.11, 0.13, 0.20, 0.98),
			ThemeStyles.COLOR_GOLD_ACCENT if is_top else Color(0.35, 0.38, 0.48, 0.85),
			ThemeStyles.RADIUS_MD,
			2 if is_top else 1
		)
		if is_top:
			sb.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
			sb.shadow_size = 8
		layer_card.add_theme_stylebox_override("panel", sb)
		if back_tex != null:
			var tex_rect := TextureRect.new()
			tex_rect.texture = back_tex
			tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			layer_card.add_child(tex_rect)
		_deck_stack_holder.add_child(layer_card)

		if is_top:
			var badge := PanelContainer.new()
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var badge_sb := ThemeStyles.make_flat_style(Color(0.06, 0.08, 0.14, 0.86), ThemeStyles.COLOR_GOLD_ACCENT, ThemeStyles.RADIUS_SM, 1)
			badge.add_theme_stylebox_override("panel", badge_sb)
			badge.position = layer_card.position + Vector2(card_sz.x * 0.5 - 20.0, card_sz.y * 0.5 - 15.0)
			badge.custom_minimum_size = Vector2(40.0, 30.0)
			var num_lbl := Label.new()
			num_lbl.text = str(count)
			num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			num_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			num_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_HEADING)
			num_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
			badge.add_child(num_lbl)
			_deck_stack_holder.add_child(badge)
