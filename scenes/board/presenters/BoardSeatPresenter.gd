# 牌桌两翼席位与心心恢复脉冲调度器 (顺时针席位排布、数据刷新、木乃伊/传递目标高亮、回心脉冲)
class_name BoardSeatPresenter
extends BoardPresenterBase

signal seat_panel_clicked(seat_id: int)
signal heart_restored_notified(msg: String)

const DEFAULT_PREFAB_SEAT_PANEL := preload("res://scenes/components/PlayerSeatPanel.tscn")
const LocalizationKeys := preload("res://scripts/presentation/LocalizationKeys.gd")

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
	for child in left_seats_container.get_children():
		child.queue_free()
	for child in right_seats_container.get_children():
		child.queue_free()
	seat_panel_nodes.clear()

	var players: Array = state.players
	var total_players: int = players.size()
	var left_indices: Array[int] = []
	var right_indices: Array[int] = []
	match total_players:
		2:
			left_indices = [0]
			right_indices = [1]
		3:
			left_indices = [0, 2]
			right_indices = [1]
		4:
			left_indices = [0, 3]
			right_indices = [1, 2]
		_:
			# 1 人或 >4 人兜底分支：安全分栏且防止索引越界
			var split_idx: int = ceili(total_players / 2.0)
			for i in range(split_idx):
				left_indices.append(i)
			for i in range(split_idx, total_players):
				right_indices.append(i)

	var wings := [
		{"container": left_seats_container, "indices": left_indices},
		{"container": right_seats_container, "indices": right_indices}
	]
	for wing in wings:
		var container: VBoxContainer = wing["container"]
		var indices: Array[int] = wing["indices"]
		for idx in indices:
			if idx >= 0 and idx < total_players:
				var p: PlayerState = players[idx]
				var sp: PlayerSeatPanel = _prefab_seat_panel.instantiate()
				sp.setup(p.seat_id, p.seat_name)
				sp.seat_clicked.connect(_on_seat_clicked)
				container.add_child(sp)
				seat_panel_nodes[p.seat_id] = sp

func _on_seat_clicked(seat_id: int) -> void:
	seat_panel_clicked.emit(seat_id)

func _on_render(state: GameState) -> void:
	for p in state.players:
		if seat_panel_nodes.has(p.seat_id):
			var sp: PlayerSeatPanel = seat_panel_nodes[p.seat_id]
			if sp == null or not is_instance_valid(sp):
				continue
			sp.update_data(p.hand.size(), p.draw_pile.size(), p.seat_id == state.current_seat_id)
	var active_state: InputStateMachine.State = _state_machine.current_state if _state_machine != null else _cached_input_state
	var active_target: int = _state_machine.selected_give_target_seat if _state_machine != null else _cached_target_seat
	sync_target_highlights(state, active_state, active_target)
	if state.resources != null:
		last_available_hearts = state.resources.available_hearts

func sync_target_highlights(state: GameState, current_input_state: InputStateMachine.State, target_seat: int = -1) -> void:
	_cached_input_state = current_input_state
	_cached_target_seat = target_seat
	if state == null:
		return
	var is_mummy_phase: bool = (state.phase == GameState.Phase.AWAITING_MUMMY_DRAW)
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
	seat_panel_nodes.clear()
	heart_token_nodes.clear()
	left_seats_container = null
	right_seats_container = null
	give_target_label = null
	_state_machine = null
	last_available_hearts = -1
	_cached_input_state = InputStateMachine.State.IDLE
	_cached_target_seat = -1
