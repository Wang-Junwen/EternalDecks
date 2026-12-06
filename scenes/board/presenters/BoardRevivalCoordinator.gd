# 永恒者实体牌与复苏神殿表现协调器 (靠右对齐、金色高光流光、升空飞行动效、宝石飞跃净化调度)
class_name BoardRevivalCoordinator
extends BoardPresenterBase

const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")

const REF_ROW_ETERNAL_NODES := &"row_eternal_nodes"
const REF_ETERNAL_VIEW_NODES := &"eternal_view_nodes"
const REF_REVIVAL_AREA := &"revival_area"
const REF_ROW_BOXES_ETERNALS := &"row_boxes_eternals"

var row_eternal_nodes: Array = [[], [], []]
var eternal_view_nodes: Dictionary = {} # et_id -> EternalCardView
var revival_area: RevivalAreaView = null
var row_boxes_eternals: Array = []

var pending_revival_row: int = -1
var pending_revival_candidates: Array[StringName] = []
var _is_revival_flight_pending: bool = false

func _on_setup(refs: Dictionary) -> void:
	var ext_rows = refs.get(REF_ROW_ETERNAL_NODES, null)
	row_eternal_nodes = ext_rows if ext_rows is Array else [[], [], []]
	var ext_views = refs.get(REF_ETERNAL_VIEW_NODES, null)
	eternal_view_nodes = ext_views if ext_views is Dictionary else {}
	revival_area = refs.get(REF_REVIVAL_AREA, null) as RevivalAreaView
	var ext_boxes = refs.get(REF_ROW_BOXES_ETERNALS, null)
	row_boxes_eternals = ext_boxes if ext_boxes is Array else []

	if revival_area != null:
		if _engine != null:
			revival_area.setup(_engine)
		if not revival_area.inspect_requested.is_connected(_on_inspect_requested):
			revival_area.inspect_requested.connect(_on_inspect_requested)
		if not revival_area.inspect_canceled.is_connected(_on_inspect_canceled):
			revival_area.inspect_canceled.connect(_on_inspect_canceled)

func _on_render(state: GameState) -> void:
	refresh_eternals(state)

func _on_dispose() -> void:
	if revival_area != null and is_instance_valid(revival_area):
		if revival_area.inspect_requested.is_connected(_on_inspect_requested):
			revival_area.inspect_requested.disconnect(_on_inspect_requested)
		if revival_area.inspect_canceled.is_connected(_on_inspect_canceled):
			revival_area.inspect_canceled.disconnect(_on_inspect_canceled)
	for et_id in eternal_view_nodes:
		var ev = eternal_view_nodes[et_id]
		if ev != null and is_instance_valid(ev):
			if ev.inspect_requested.is_connected(_on_inspect_requested):
				ev.inspect_requested.disconnect(_on_inspect_requested)
			if ev.inspect_canceled.is_connected(_on_inspect_canceled):
				ev.inspect_canceled.disconnect(_on_inspect_canceled)
	row_eternal_nodes.clear()
	eternal_view_nodes.clear()
	revival_area = null
	row_boxes_eternals.clear()
	pending_revival_row = -1
	pending_revival_candidates.clear()
	_is_revival_flight_pending = false

func _on_inspect_requested(data: TooltipData, pos: Vector2 = Vector2.ZERO) -> void:
	_emit_tooltip(data, pos)

func _on_inspect_canceled(immediate: bool = false) -> void:
	_emit_tooltip_canceled(immediate)

func _on_eternal_card_clicked_proxy(card_view: EternalCardView, row_idx: int) -> void:
	on_eternal_card_clicked(row_idx, card_view)

func refresh_eternals(state: GameState) -> void:
	if state == null:
		return
	if revival_area != null and is_instance_valid(revival_area):
		if revival_area.has_method("refresh_view"):
			revival_area.refresh_view()
		elif revival_area.has_method("update_from_state"):
			revival_area.update_from_state(state)

	# BUG-005: 自动清除已离开行或已释放/等待释放的永恒者卡牌野指针
	var dead_ids: Array = []
	for et_id in eternal_view_nodes:
		var node = eternal_view_nodes[et_id]
		if not is_instance_valid(node) or (node is Node and node.is_queued_for_deletion()):
			dead_ids.append(et_id)
	for did in dead_ids:
		eternal_view_nodes.erase(did)

	# 刷新三行中央右侧真实实体永恒者牌
	for r in range(FieldState.ROWS_COUNT):
		var target_et_box: HBoxContainer = row_boxes_eternals[r] if r < row_boxes_eternals.size() else null
		if target_et_box == null:
			continue
		var stack_ids: Array = state.row_eternal_stacks[r] if r < state.row_eternal_stacks.size() else []

		var current_views: Array = row_eternal_nodes[r] if r < row_eternal_nodes.size() else []
		var existing_ids: Array[StringName] = []
		for v in current_views:
			if is_instance_valid(v):
				existing_ids.append(v.eternal_id)

		if existing_ids != stack_ids:
			for child in target_et_box.get_children():
				if child is EternalCardView:
					eternal_view_nodes.erase(child.eternal_id)
				child.queue_free()
			current_views.clear()
			for et_id in stack_ids:
				var et_state: EternalState = state.get_eternal(et_id)
				var ev: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
				target_et_box.add_child(ev)
				ev.setup_from_state(et_state)
				ev.eternal_clicked.connect(_on_eternal_card_clicked_proxy.bind(r))
				ev.inspect_requested.connect(_on_inspect_requested)
				ev.inspect_canceled.connect(_on_inspect_canceled)
				current_views.append(ev)
				eternal_view_nodes[et_id] = ev
		else:
			for v in current_views:
				if is_instance_valid(v):
					var et_state: EternalState = state.get_eternal(v.eternal_id)
					v.setup_from_state(et_state)

func defer_purify_visual(eternal_id: StringName) -> void:
	if revival_area != null and is_instance_valid(revival_area) and eternal_id != &"":
		revival_area.defer_purify_visual(eternal_id)

func sync_curse_triggered_alerts(new_state: InputStateMachine.State, ctx: StateChangeContext) -> void:
	if revival_area == null or not is_instance_valid(revival_area):
		return
	var blocked_ids: Array[StringName] = []
	var st := _get_state()
	if st != null and ctx != null and new_state == InputStateMachine.State.PLAY_MODE and ctx.selected_card_id != -1:
		var card := st.get_card(ctx.selected_card_id)
		if card != null:
			blocked_ids = CurseFilter.get_blocking_eternal_ids(st, card)
	revival_area.update_curse_triggered_alerts(blocked_ids)

func sync_craft_selection(new_state: InputStateMachine.State, ctx: StateChangeContext) -> void:
	if revival_area == null or not is_instance_valid(revival_area):
		return
	var c := ctx if ctx != null else StateChangeContext.empty()
	var is_craft: bool = (new_state == InputStateMachine.State.CRAFT_MODE)
	var is_witch_eternal: bool = (new_state == InputStateMachine.State.ABILITY_TARGET_MODE and c.ability_id == &"ABILITY_WITCH" and c.ability_step == &"SELECT_ETERNAL")
	revival_area.update_craft_selection(is_craft or is_witch_eternal, c.target_slot, 2 if is_witch_eternal else c.craft_stage)

## 供 BoardView jewel_purify_sequence Step 1 调用的受控宝石净化步骤
func run_jewel_purify_step(
	start_pos: Vector2,
	slot_idx: int,
	eternal_id: StringName,
	step_done: Callable,
	task_ctx: Dictionary = {}
) -> void:
	var resolved_slot: int = slot_idx
	var st := _get_state()
	if resolved_slot < 0 and eternal_id != &"" and st != null:
		resolved_slot = st.revival_shrine.find(eternal_id)

	var target_node: Control = null
	var curse_anchor: Vector2 = Vector2.INF
	if resolved_slot >= 0 and revival_area != null and resolved_slot < revival_area.slot_panels.size():
		target_node = revival_area.slot_panels[resolved_slot]
		curse_anchor = revival_area.get_curse_anchor_global_pos(resolved_slot)

	var on_impact := func() -> void:
		if revival_area != null and is_instance_valid(revival_area):
			if eternal_id != &"":
				revival_area.clear_deferred_purify_visual(eternal_id)
			revival_area.refresh_view()
		var vfx_ctrl = _board_view.get("vfx_controller") if (_board_view != null and is_instance_valid(_board_view)) else null
		if vfx_ctrl != null and vfx_ctrl.has_method("play_curse_purify_impact_vfx"):
			var impact_pos: Vector2 = curse_anchor
			if impact_pos == Vector2.INF and target_node != null and is_instance_valid(target_node):
				impact_pos = target_node.get_global_rect().get_center()
			if impact_pos != Vector2.INF:
				vfx_ctrl.play_curse_purify_impact_vfx(impact_pos)

	if bool(task_ctx.get("instant", false)) or not _is_tree_ready():
		on_impact.call()
		if step_done.is_valid():
			step_done.call()
		return

	if revival_area != null and eternal_id != &"":
		revival_area.defer_purify_visual(eternal_id)

	var on_finished := func() -> void:
		if revival_area != null and is_instance_valid(revival_area) and eternal_id != &"":
			revival_area.clear_deferred_purify_visual(eternal_id)
		if step_done.is_valid():
			step_done.call()

	var vfx_ctrl_launch = _board_view.get("vfx_controller") if (_board_view != null and is_instance_valid(_board_view)) else null
	if vfx_ctrl_launch != null and vfx_ctrl_launch.has_method("play_jewel_launch_vfx"):
		vfx_ctrl_launch.play_jewel_launch_vfx(start_pos, false)

	CardAnimator.animate_jewel_fly_and_purify(
		start_pos,
		target_node,
		_board_view,
		_get_tree(),
		0.48,
		on_finished,
		curse_anchor,
		on_impact,
		task_ctx.get("group", _tween_group) as TweenGroup,
		float(task_ctx.get("speed_scale", -1.0)),
		task_ctx.get("reduce_motion", null)
	)

## 串联执行宝石净化飞行 (Step 1) + 回调视图刷新与新星弹出 (Step 2)，统一持有单一序列票据
func play_jewel_purify_sequence(
	start_pos: Vector2,
	slot_idx: int,
	eternal_id: StringName,
	on_after_purify_step: Callable = Callable()
) -> void:
	var sched := _get_scheduler()
	if sched != null:
		var step1 := func(step_done: Callable, task_ctx: Dictionary) -> void:
			run_jewel_purify_step(start_pos, slot_idx, eternal_id, step_done, task_ctx)
		var step2 := func(step_done: Callable, task_ctx: Dictionary) -> void:
			if on_after_purify_step.is_valid():
				on_after_purify_step.call(step_done, task_ctx)
			else:
				_emit_refresh()
				step_done.call()
		sched.play_sequence(&"jewel_purify_sequence", [step1, step2], 3.5)
	else:
		play_jewel_purify_vfx(start_pos, slot_idx, eternal_id)

func play_jewel_purify_vfx(start_pos: Vector2, slot_idx: int, eternal_id: StringName) -> void:
	var sched := _get_scheduler()
	if sched != null:
		sched.play_blocking(&"jewel_purify", func(step_done: Callable, ctx: Dictionary) -> void:
			run_jewel_purify_step(start_pos, slot_idx, eternal_id, step_done, ctx)
		, 2.5, func(): _emit_refresh())
		return

	var resolved_slot: int = slot_idx
	var st := _get_state()
	if resolved_slot < 0 and eternal_id != &"" and st != null:
		resolved_slot = st.revival_shrine.find(eternal_id)

	var target_node: Control = null
	var curse_anchor: Vector2 = Vector2.INF
	if resolved_slot >= 0 and revival_area != null and resolved_slot < revival_area.slot_panels.size():
		target_node = revival_area.slot_panels[resolved_slot]
		curse_anchor = revival_area.get_curse_anchor_global_pos(resolved_slot)

	var ticket_id: int = _acquire_ticket("jewel_purify", 2.5)
	if revival_area != null and eternal_id != &"" and ticket_id > 0:
		revival_area.defer_purify_visual(eternal_id)

	var vfx_ctrl_launch = _board_view.get("vfx_controller") if (_board_view != null and is_instance_valid(_board_view)) else null
	if vfx_ctrl_launch != null and vfx_ctrl_launch.has_method("play_jewel_launch_vfx"):
		vfx_ctrl_launch.play_jewel_launch_vfx(start_pos, false)

	CardAnimator.animate_jewel_fly_and_purify(
		start_pos,
		target_node,
		_board_view,
		_get_tree(),
		0.48,
		func():
			if revival_area != null and is_instance_valid(revival_area) and eternal_id != &"":
				revival_area.clear_deferred_purify_visual(eternal_id)
			_emit_refresh()
			_release_ticket(ticket_id),
		curse_anchor,
		func():
			if revival_area != null and is_instance_valid(revival_area):
				if eternal_id != &"":
					revival_area.clear_deferred_purify_visual(eternal_id)
				revival_area.refresh_view(),
		_tween_group
	)

func on_eternal_revival_choice_requested(row_index: int, candidate_ids: Array[StringName]) -> void:
	pending_revival_row = row_index
	pending_revival_candidates = candidate_ids.duplicate()
	_is_revival_flight_pending = false

	if row_index >= 0 and row_index < row_eternal_nodes.size():
		for ev in row_eternal_nodes[row_index]:
			if is_instance_valid(ev) and ev.eternal_id in pending_revival_candidates:
				ev.set_revival_candidate(true)

	_emit_feedback(tr(LocalizationKeys.UI_SM_IDLE_REVIVAL_CHOICE), true)

func on_eternal_card_clicked(row_index: int, card_view: EternalCardView) -> void:
	if card_view == null or not is_instance_valid(card_view):
		return
	if _is_revival_flight_pending:
		return
	if _board_view != null and is_instance_valid(_board_view) and "state_machine" in _board_view:
		var sm: Variant = _board_view.get("state_machine")
		if sm != null and bool(sm.get("is_input_locked")):
			return

	if pending_revival_row == row_index and card_view.eternal_id in pending_revival_candidates:
		_is_revival_flight_pending = true
		var chosen_id: StringName = card_view.eternal_id

		if pending_revival_row >= 0 and pending_revival_row < row_eternal_nodes.size():
			for ev in row_eternal_nodes[pending_revival_row]:
				if is_instance_valid(ev):
					ev.set_revival_candidate(false)

		animate_eternal_revival_flight(card_view, _on_revival_flight_completed.bind(pending_revival_row, chosen_id, card_view.eternal_name))
		return

	_emit_feedback(tr(LocalizationKeys.UI_BOARD_ETERNAL_INFO_FMT) % [card_view.eternal_name, card_view.curse_desc, card_view.remaining_deck_count], false)

func _on_revival_flight_completed(row_idx: int, chosen_id: StringName, eternal_name: String) -> void:
	_is_revival_flight_pending = false
	if _engine == null:
		return
	var cmd := ChooseRevivalEternalCommand.new(row_idx, chosen_id)
	var res := _engine.execute_command(cmd)
	pending_revival_row = -1
	pending_revival_candidates.clear()
	if res.is_valid:
		_emit_feedback(tr(LocalizationKeys.UI_BOARD_ETERNAL_REVIVED_FMT) % eternal_name, false)
		_emit_refresh()
	else:
		_emit_feedback(tr(LocalizationKeys.UI_BOARD_ETERNAL_REVIVE_FAIL_FMT) % res.error_message, true)
		_emit_refresh()

func _on_flying_card_tween_finished(flying_card: EternalCardView, on_complete: Callable) -> void:
	if is_instance_valid(flying_card):
		var p := flying_card.get_parent()
		if p != null:
			p.remove_child(flying_card)
		flying_card.queue_free()
	if on_complete.is_valid():
		on_complete.call()

func _run_revival_flight_anim(card_view: EternalCardView, done: Callable, group: TweenGroup, instant: bool, reduce_motion: bool) -> void:
	if instant or not _is_tree_ready() or revival_area == null or card_view == null or not is_instance_valid(card_view):
		if done.is_valid():
			done.call()
		return

	var start_pos := card_view.global_position
	var target_pos := revival_area.get_next_shrine_slot_global_pos()

	var flying_card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	UILayers.mount_to_layer(_board_view, flying_card, UILayers.LAYER_FX)
	if group != null:
		group.track_fx_node(flying_card)
	flying_card.global_position = start_pos
	flying_card.size = card_view.size
	flying_card.custom_minimum_size = card_view.custom_minimum_size
	flying_card.z_index = 0
	flying_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := _get_state()
	if st != null:
		flying_card.setup_from_state(st.get_eternal(card_view.eternal_id))

	card_view.modulate.a = 0.0

	var tw := group.create_tween(flying_card, &"revival_flight_tween") if group != null else _create_tween(&"revival_flight_tween", flying_card)
	if tw == null:
		_on_flying_card_tween_finished(flying_card, done)
		return

	if reduce_motion:
		flying_card.global_position = target_pos
		flying_card.modulate.a = 0.35
		tw.tween_property(flying_card, "modulate:a", 1.0, 0.08).set_trans(Tween.TRANS_SINE)
	else:
		tw.set_parallel(true)
		tw.tween_property(flying_card, "global_position", target_pos, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(flying_card, "scale", Vector2(1.15, 1.15), 0.21).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.chain().tween_property(flying_card, "scale", Vector2(1.0, 1.0), 0.21).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	tw.finished.connect(_on_flying_card_tween_finished.bind(flying_card, done), CONNECT_ONE_SHOT)

func animate_eternal_revival_flight(card_view: EternalCardView, on_complete: Callable) -> void:
	if not _is_tree_ready() or revival_area == null:
		if on_complete.is_valid():
			on_complete.call()
		return

	var sched := _get_scheduler()
	if sched != null:
		sched.play_locked_action(
			&"revival_flight",
			func(step_done: Callable, ctx: Dictionary) -> void:
				_run_revival_flight_anim(
					card_view,
					step_done,
					ctx.get("group", _tween_group) as TweenGroup,
					bool(ctx.get("instant", false)),
					bool(ctx.get("reduce_motion", false))
				),
			on_complete,
			2.0
		)
	else:
		_run_revival_flight_anim(card_view, on_complete, _tween_group, false, _tween_group.is_reduce_motion())
