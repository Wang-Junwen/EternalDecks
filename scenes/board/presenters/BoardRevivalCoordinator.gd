# 永恒者实体牌与复苏神殿表现协调器 (负责靠右对齐、金色高光流光与升空飞行动效)
class_name BoardRevivalCoordinator
extends RefCounted

const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const EternalCardView := preload("res://scenes/cards/EternalCardView.gd")
const RevivalAreaView := preload("res://scenes/board/RevivalAreaView.gd")
const ChooseRevivalEternalCommand := preload("res://scripts/core/commands/ChooseRevivalEternalCommand.gd")

var view: BoardView
var row_eternal_nodes: Array = [[], [], []]
var eternal_view_nodes: Dictionary = {} # et_id -> EternalCardView
var revival_area: RevivalAreaView = null
var row_boxes_eternals: Array = []

var pending_revival_row: int = -1
var pending_revival_candidates: Array[StringName] = []

func setup(
	p_view: BoardView,
	p_row_nodes: Array,
	p_view_nodes: Dictionary,
	p_revival_area: RevivalAreaView,
	p_boxes: Array
) -> void:
	view = p_view
	row_eternal_nodes = p_row_nodes
	eternal_view_nodes = p_view_nodes
	revival_area = p_revival_area
	row_boxes_eternals = p_boxes

func dispose() -> void:
	view = null
	row_eternal_nodes.clear()
	eternal_view_nodes.clear()
	revival_area = null
	row_boxes_eternals.clear()
	pending_revival_candidates.clear()

func _on_eternal_card_clicked_proxy(card_view: EternalCardView, row_idx: int) -> void:
	on_eternal_card_clicked(row_idx, card_view)

func refresh_eternals(state: GameState) -> void:
	if state == null:
		return
	if revival_area and is_instance_valid(revival_area):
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
				if view != null:
					ev.inspect_requested.connect(view.show_tooltip)
					ev.inspect_canceled.connect(view.hide_tooltip)
				current_views.append(ev)
				eternal_view_nodes[et_id] = ev
		else:
			for v in current_views:
				if is_instance_valid(v):
					var et_state: EternalState = state.get_eternal(v.eternal_id)
					v.setup_from_state(et_state)

func on_eternal_revival_choice_requested(row_index: int, candidate_ids: Array[StringName]) -> void:
	pending_revival_row = row_index
	pending_revival_candidates = candidate_ids.duplicate()
	
	if row_index >= 0 and row_index < row_eternal_nodes.size():
		for ev in row_eternal_nodes[row_index]:
			if is_instance_valid(ev) and ev.eternal_id in pending_revival_candidates:
				ev.set_revival_candidate(true)
				
	if view != null:
		view.on_feedback_updated("✦ 【场地填满复苏】请点击选择你要复苏的一位永恒者！", true)

func on_eternal_card_clicked(row_index: int, card_view: EternalCardView) -> void:
	if card_view == null or not is_instance_valid(card_view):
		return
		
	if pending_revival_row == row_index and card_view.eternal_id in pending_revival_candidates:
		var chosen_id: StringName = card_view.eternal_id
		
		if pending_revival_row >= 0 and pending_revival_row < row_eternal_nodes.size():
			for ev in row_eternal_nodes[pending_revival_row]:
				if is_instance_valid(ev):
					ev.set_revival_candidate(false)
					
		animate_eternal_revival_flight(card_view, _on_revival_flight_completed.bind(pending_revival_row, chosen_id, card_view.eternal_name))
		return
		
	if view != null:
		view.on_feedback_updated("永恒者【%s】: %s (专属牌 %d 张)" % [card_view.eternal_name, card_view.curse_desc, card_view.remaining_deck_count], false)

func _on_revival_flight_completed(row_idx: int, chosen_id: StringName, eternal_name: String) -> void:
	if view == null or view.engine == null:
		return
	var cmd := ChooseRevivalEternalCommand.new(row_idx, chosen_id)
	var res := view.engine.execute_command(cmd)
	pending_revival_row = -1
	pending_revival_candidates.clear()
	if res.is_valid:
		view.on_feedback_updated("✦ 永恒者【%s】已成功复苏升入神座！诅咒降临，可用卡槽扩展！" % eternal_name, false)
		view.refresh_all()
	else:
		view.on_feedback_updated("复苏选择失败: %s" % res.error_message, true)
		view.refresh_all()

func _on_flying_card_tween_finished(flying_card: EternalCardView, on_complete: Callable) -> void:
	if is_instance_valid(flying_card):
		flying_card.queue_free()
	if on_complete.is_valid():
		on_complete.call()

func animate_eternal_revival_flight(card_view: EternalCardView, on_complete: Callable) -> void:
	if view == null or not view.is_inside_tree() or revival_area == null:
		if on_complete.is_valid():
			on_complete.call()
		return
		
	var start_pos := card_view.global_position
	var target_pos := revival_area.get_next_shrine_slot_global_pos()
	
	var flying_card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	UILayers.mount_to_layer(view, flying_card, UILayers.LAYER_FX)
	flying_card.global_position = start_pos
	flying_card.size = card_view.size
	flying_card.custom_minimum_size = card_view.custom_minimum_size
	flying_card.z_index = 0
	flying_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if view.engine and view.engine.get_state():
		flying_card.setup_from_state(view.engine.get_state().get_eternal(card_view.eternal_id))
		
	card_view.modulate.a = 0.0
	
	var tw := view.create_tween().set_parallel(true)
	tw.bind_node(flying_card)
	tw.tween_property(flying_card, "global_position", target_pos, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(flying_card, "scale", Vector2(1.15, 1.15), 0.21).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(flying_card, "scale", Vector2(1.0, 1.0), 0.21).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	
	tw.finished.connect(_on_flying_card_tween_finished.bind(flying_card, on_complete))
