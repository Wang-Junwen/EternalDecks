# 牌桌地形与中央场域表现调度器 (三行动态地形、牌堆徽标、更迭动效、3x4场地卡槽、石门封印文案与合法高亮)
class_name BoardTerrainPresenter
extends BoardPresenterBase

signal slot_clicked(row: int, slot: int, is_river: bool)

const TerrainCardSlot = preload("res://scenes/components/TerrainCardSlot.gd")
const CardSlot = preload("res://scenes/components/CardSlot.gd")
const DEFAULT_PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")
const LocalizationKeys := preload("res://scripts/presentation/LocalizationKeys.gd")

const REF_ROW_TERRAIN_TAGS := &"row_terrain_tags"
const REF_RULE_EXPLANATION_LABEL := &"rule_explanation_label"
const REF_ROW_SLOT_BOXES := &"row_slot_boxes"
const REF_FIELD_SLOT_NODES := &"field_slot_nodes"
const REF_SEAL_BONUS_LABELS := &"seal_bonus_labels"
const REF_PREFAB_CARD_SLOT := &"prefab_card_slot"

var row_terrain_tags: Array[Label] = []
var rule_explanation_label: Label = null
var row_slot_boxes: Array = []
var field_slot_nodes: Array = []
var seal_bonus_labels: Array = []
var _prefab_card_slot: PackedScene = DEFAULT_PREFAB_CARD_SLOT

func _on_legacy_setup(p_view: Variant, p_tags: Variant, p_rule_lbl: Variant) -> void:
	var extracted_engine: GameEngine = null
	if p_view != null and is_instance_valid(p_view) and "engine" in p_view:
		extracted_engine = p_view.get("engine") as GameEngine
	setup({
		REF_ENGINE: extracted_engine,
		REF_BOARD_VIEW: p_view,
		REF_ROW_TERRAIN_TAGS: p_tags if p_tags is Array else [],
		REF_RULE_EXPLANATION_LABEL: p_rule_lbl,
	})

func _on_setup(refs: Dictionary) -> void:
	var tags_arg = refs.get(REF_ROW_TERRAIN_TAGS, [])
	row_terrain_tags = []
	if tags_arg is Array:
		for item in tags_arg:
			row_terrain_tags.append(item as Label)
	rule_explanation_label = refs.get(REF_RULE_EXPLANATION_LABEL, null) as Label
	var boxes_arg = refs.get(REF_ROW_SLOT_BOXES, [])
	row_slot_boxes = boxes_arg if boxes_arg is Array else []
	var slots_arg = refs.get(REF_FIELD_SLOT_NODES, null)
	field_slot_nodes = slots_arg if slots_arg is Array else []
	var seals_arg = refs.get(REF_SEAL_BONUS_LABELS, [])
	seal_bonus_labels = seals_arg if seals_arg is Array else []
	var custom_slot := refs.get(REF_PREFAB_CARD_SLOT, null) as PackedScene
	_prefab_card_slot = custom_slot if custom_slot != null else DEFAULT_PREFAB_CARD_SLOT

	_bind_terrain_hover_tips()
	if not row_slot_boxes.is_empty():
		build_field_slots()

func _bind_terrain_hover_tips() -> void:
	for slot in row_terrain_tags:
		if slot is TerrainCardSlot:
			var ts := slot as TerrainCardSlot
			if not ts.inspect_requested.is_connected(_on_terrain_inspect_requested):
				ts.inspect_requested.connect(_on_terrain_inspect_requested)
			if not ts.inspect_canceled.is_connected(_on_terrain_inspect_canceled):
				ts.inspect_canceled.connect(_on_terrain_inspect_canceled)

func build_field_slots() -> void:
	field_slot_nodes.clear()
	for r in range(FieldState.ROWS_COUNT):
		var target_box: HBoxContainer = row_slot_boxes[r] if r < row_slot_boxes.size() else null
		if target_box != null:
			for child in target_box.get_children():
				child.queue_free()
		var row_slots: Array[CardSlot] = []
		for s in range(FieldState.MIN_SLOTS_PER_ROW):
			var slot: CardSlot = _prefab_card_slot.instantiate()
			if target_box != null:
				target_box.add_child(slot)
			slot.setup(r, s, false)
			slot.slot_clicked.connect(_on_card_slot_clicked)
			row_slots.append(slot)
		field_slot_nodes.append(row_slots)
	sync_field_slots_width(row_slot_boxes, field_slot_nodes)

func _on_card_slot_clicked(row: int, slot: int, is_river: bool) -> void:
	slot_clicked.emit(row, slot, is_river)

func _on_terrain_inspect_requested(data: TooltipData, pos: Vector2 = Vector2.ZERO) -> void:
	_emit_tooltip(data, pos)

func _on_terrain_inspect_canceled(immediate: bool = false) -> void:
	_emit_tooltip_canceled(immediate)

func _on_render(state: GameState) -> void:
	refresh_terrains(state)
	refresh_field(state)

func get_row_terrain_name(row: int) -> String:
	var st := _get_state()
	if st == null or st.field == null:
		return ""
	var t_id: StringName = st.field.get_row_terrain(row)
	var cfg: Dictionary = TerrainDatabase.get_display_config(t_id)
	return cfg.get("title", String(t_id))

func get_row_terrain_deck_count(row: int) -> int:
	var st := _get_state()
	if st == null or st.field == null:
		return 0
	return st.field.get_remaining_terrain_count(row)

func refresh_terrains(state: GameState) -> void:
	if state == null or state.field == null:
		return
	for r in range(FieldState.ROWS_COUNT):
		var terrain_id: StringName = state.field.get_row_terrain(r)
		var remaining_count: int = state.field.get_remaining_terrain_count(r)
		var is_sealed: bool = state.field.is_row_sealed(r)
		var has_dynamic_deck: bool = state.field.terrain_decks[r].size() > 0 or (state.run_config != null and state.run_config.dynamic_terrain_bottom and r == FieldState.ROW_CAMP)
		update_terrain_tag_display(r, terrain_id, remaining_count, is_sealed, has_dynamic_deck)

func refresh_field(state: GameState) -> void:
	if state == null or state.field == null:
		return
	for r in range(FieldState.ROWS_COUNT):
		var laps: int = state.field.get_row_laps(r)
		var cap: int = maxi(state.field.get_row_capacity(r), clampi(FieldState.MIN_SLOTS_PER_ROW + laps, FieldState.MIN_SLOTS_PER_ROW, FieldState.MAX_SLOTS_PER_ROW))
		if state.phase == GameState.Phase.AWAITING_REVIVAL_CHOICE and r == state.pending_revival_row:
			cap = FieldState.MIN_SLOTS_PER_ROW + laps
		var is_sealed: bool = state.field.is_row_sealed(r)
		var target_box: HBoxContainer = row_slot_boxes[r] if r < row_slot_boxes.size() else null

		# 动态卡槽扩展
		if r < field_slot_nodes.size() and target_box != null:
			while field_slot_nodes[r].size() < cap:
				var new_s: int = field_slot_nodes[r].size()
				var new_slot: CardSlot = _prefab_card_slot.instantiate()
				target_box.add_child(new_slot)
				new_slot.setup(r, new_s, false)
				new_slot.slot_clicked.connect(_on_card_slot_clicked)
				field_slot_nodes[r].append(new_slot)

		# 渲染当前开放卡槽中的卡牌 (差异化比对更新)
		if r < field_slot_nodes.size():
			for s in range(field_slot_nodes[r].size()):
				var slot_node: CardSlot = field_slot_nodes[r][s]
				slot_node.set_sealed(is_sealed)

				var cid: int = state.field.get_card_at(r, s)
				if cid == -1:
					if slot_node.current_card_id != -1 or slot_node.is_occupied():
						slot_node.clear_card_view()
				else:
					if slot_node.current_card_id != cid:
						var card: CardInstance = state.get_card(cid)
						var cv := CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.FIELD_SLOT)
						slot_node.set_card_view(cv, cid)

	sync_field_slots_width(row_slot_boxes, field_slot_nodes)
	_refresh_seal_bonuses(state)
	sync_camp_slot_highlights(state)

func _refresh_seal_bonuses(state: GameState) -> void:
	var laps_0: int = state.field.row_laps[0] if state.field.row_laps.size() > 0 else 0
	var laps_1: int = state.field.row_laps[1] if state.field.row_laps.size() > 1 else 0
	var laps_2: int = state.field.row_laps[2] if state.field.row_laps.size() > 2 else 0

	var seal_0: Label = seal_bonus_labels[0] if seal_bonus_labels.size() > 0 else null
	var seal_1: Label = seal_bonus_labels[1] if seal_bonus_labels.size() > 1 else null
	var seal_2: Label = seal_bonus_labels[2] if seal_bonus_labels.size() > 2 else null

	if seal_0 != null:
		if state.field.is_row_sealed(0):
			seal_0.text = tr(LocalizationKeys.UI_BOARD_SEAL_ROW0_SEALED)
		elif state.phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
			seal_0.text = tr(LocalizationKeys.UI_BOARD_SEAL_ROW0_READY)
		else:
			seal_0.text = tr(LocalizationKeys.UI_BOARD_SEAL_ROW0_PROGRESS_FMT) % laps_0
	if seal_1 != null:
		seal_1.text = tr(LocalizationKeys.UI_BOARD_SEAL_ROW1_PROGRESS_FMT) % laps_1
	if seal_2 != null:
		seal_2.text = tr(LocalizationKeys.UI_BOARD_SEAL_ROW2_PROGRESS_FMT) % laps_2

func sync_camp_slot_highlights(state: GameState) -> void:
	if state == null:
		return
	if state.phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
		for r in range(field_slot_nodes.size()):
			for s in range(field_slot_nodes[r].size()):
				field_slot_nodes[r][s].set_legal(false)
		for r in range(FieldState.ROWS_COUNT):
			var check := PlacementValidator.validate_camp_reward_placement(state, state.pending_camp_reward_seat, r)
			if not check.is_valid:
				continue
			var empty_s := state.field.get_first_empty_slot(r)
			if empty_s >= 0 and r < field_slot_nodes.size() and empty_s < field_slot_nodes[r].size():
				field_slot_nodes[r][empty_s].set_camp_highlight(true)
	else:
		for r in range(field_slot_nodes.size()):
			for s in range(field_slot_nodes[r].size()):
				var slot_node: CardSlot = field_slot_nodes[r][s]
				if slot_node.is_camp_highlight:
					slot_node.set_legal(false)

func highlight_field_slots(legal_slots: Array[SlotRef]) -> void:
	for r in range(field_slot_nodes.size()):
		for s in range(field_slot_nodes[r].size()):
			field_slot_nodes[r][s].set_legal(false)
	for slot_info: SlotRef in legal_slots:
		if slot_info == null:
			continue
		if not slot_info.is_river and not slot_info.is_stage_zone and not slot_info.is_vortex:
			var r: int = slot_info.row
			var s: int = slot_info.slot
			if r >= 0 and r < field_slot_nodes.size() and s >= 0 and s < field_slot_nodes[r].size():
				field_slot_nodes[r][s].set_legal(true)

func on_terrain_changed(row_index: int, new_terrain: StringName, _old_terrain: StringName, remaining_count: int) -> void:
	var tag_node: Label = get_terrain_tag_node(row_index)
	var cfg: Dictionary = TerrainDatabase.get_display_config(new_terrain)
	var title: String = cfg.get("title", String(new_terrain))
	var desc: String = cfg.get("desc", "")
	var msg := tr(LocalizationKeys.UI_BOARD_TERRAIN_CHANGE_FMT) % [row_index + 1, title, desc]
	if rule_explanation_label != null:
		rule_explanation_label.text = msg
	_emit_feedback(msg, false)

	update_terrain_tag_display(row_index, new_terrain, remaining_count, false, true)

	if tag_node != null and _is_tree_ready():
		var sched := _get_scheduler()
		if sched != null:
			sched.play_blocking(&"terrain_flip", func(step_done: Callable, ctx: Dictionary) -> void:
				if bool(ctx.get("instant", false)) or not _is_tree_ready() or not is_instance_valid(tag_node):
					if step_done.is_valid():
						step_done.call()
					return
				CardAnimator.animate_terrain_card_flip(
					tag_node,
					_get_tree(),
					Callable(),
					step_done,
					ctx.get("group", _tween_group) as TweenGroup,
					float(ctx.get("speed_scale", -1.0)),
					ctx.get("reduce_motion", null)
				)
			, 1.5)
		else:
			var ticket_id: int = _acquire_ticket("terrain_flip", 1.5)
			CardAnimator.animate_terrain_card_flip(
				tag_node,
				_get_tree(),
				Callable(),
				func():
					_release_ticket(ticket_id)
			, _tween_group)

func update_terrain_tag_display(row: int, terrain_id: StringName, remaining_count: int, is_sealed: bool, has_dynamic_deck: bool) -> void:
	var tag_node: Label = get_terrain_tag_node(row)
	if tag_node == null:
		return

	if tag_node is TerrainCardSlot:
		var slot: TerrainCardSlot = tag_node as TerrainCardSlot
		slot.setup(row, terrain_id, remaining_count, is_sealed, has_dynamic_deck)
		if not slot.inspect_requested.is_connected(_on_terrain_inspect_requested):
			slot.inspect_requested.connect(_on_terrain_inspect_requested)
		if not slot.inspect_canceled.is_connected(_on_terrain_inspect_canceled):
			slot.inspect_canceled.connect(_on_terrain_inspect_canceled)
		return

	var cfg: Dictionary = TerrainDatabase.get_display_config(terrain_id)
	if cfg.is_empty():
		cfg = {
			"title": "【%s】" % String(terrain_id),
			"desc": tr(LocalizationKeys.UI_BOARD_TERRAIN_SPECIAL_DESC),
			"detail": "",
			"color": ThemeStyles.COLOR_LIGHT_TEXT,
			"bg_color": ThemeStyles.COLOR_TERRAIN_FALLBACK_BG,
			"border_color": ThemeStyles.COLOR_TERRAIN_FALLBACK_BDR
		}

	var title_str: String = cfg.get("title", "")
	var desc_str: String = cfg.get("desc", "")
	var detail_str: String = cfg.get("detail", "")
	var accent_color: Color = cfg.get("color", Color.WHITE)

	var badge: Label = tag_node.get_node_or_null("DeckBadge") as Label
	var show_badge: bool = false
	if has_dynamic_deck and remaining_count > 0 and not is_sealed:
		show_badge = true
		if badge == null:
			badge = _create_deck_badge(tag_node)
		badge.text = tr(LocalizationKeys.UI_COMMON_CARDS_COUNT_FMT).replace(" ", "") % remaining_count
		badge.visible = true
	elif badge != null:
		badge.visible = false

	if is_sealed:
		tag_node.text = tr(LocalizationKeys.UI_BOARD_TERRAIN_SEALED_TAG_FMT) % title_str
		tag_node.modulate = ThemeStyles.COLOR_TERRAIN_SEALED_MOD
		tag_node.tooltip_text = tr(LocalizationKeys.UI_BOARD_TERRAIN_SEALED_TIP_FMT) % title_str
	else:
		tag_node.modulate = Color.WHITE
		if show_badge:
			tag_node.text = "%s\n%s" % [title_str, desc_str]
		else:
			tag_node.text = "%s\n%s\n%s" % [title_str, desc_str, detail_str]
		tag_node.tooltip_text = tr(LocalizationKeys.UI_BOARD_TERRAIN_OPEN_TIP_FMT) % [title_str, desc_str, detail_str, remaining_count]

	var sb := ThemeStyles.make_flat_style(
		cfg.get("bg_color", ThemeStyles.COLOR_TERRAIN_FALLBACK_BG),
		cfg.get("border_color", ThemeStyles.COLOR_TERRAIN_FALLBACK_BDR),
		ThemeStyles.RADIUS_MD,
		2
	)
	tag_node.add_theme_stylebox_override("normal", sb)
	tag_node.add_theme_color_override("font_color", accent_color)

func get_terrain_tag_node(row: int) -> Label:
	if row >= 0 and row < row_terrain_tags.size():
		return row_terrain_tags[row]
	return null

func sync_field_slots_width(row_boxes_arg: Array = [], field_slots_arg: Array = []) -> void:
	var boxes := row_boxes_arg if not row_boxes_arg.is_empty() else row_slot_boxes
	var slots := field_slots_arg if not field_slots_arg.is_empty() else field_slot_nodes
	if slots.is_empty():
		return
	for r in range(FieldState.ROWS_COUNT):
		var target_box: HBoxContainer = boxes[r] if r < boxes.size() else null
		if target_box != null:
			var slot_count: int = slots[r].size() if r < slots.size() else FieldState.MIN_SLOTS_PER_ROW
			target_box.custom_minimum_size.x = float(114 * slot_count + 10 * (slot_count - 1))

func _create_deck_badge(parent: Control) -> Label:
	var badge := Label.new()
	badge.name = "DeckBadge"
	badge.custom_minimum_size = Vector2(34, 18)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
	badge.add_theme_color_override("font_color", ThemeStyles.COLOR_TERRAIN_BADGE_TEXT)

	var sb := ThemeStyles.make_flat_style(ThemeStyles.COLOR_TERRAIN_BADGE_BG, ThemeStyles.COLOR_TERRAIN_BADGE_BDR, ThemeStyles.RADIUS_SM, 1)
	badge.add_theme_stylebox_override("normal", sb)

	badge.anchor_left = 1.0
	badge.anchor_right = 1.0
	badge.anchor_top = 0.0
	badge.anchor_bottom = 0.0
	badge.offset_left = -38
	badge.offset_top = 4
	badge.offset_right = -4
	badge.offset_bottom = 22

	parent.add_child(badge)
	return badge

func _on_dispose() -> void:
	for slot in row_terrain_tags:
		if slot is TerrainCardSlot:
			var ts := slot as TerrainCardSlot
			if is_instance_valid(ts):
				if ts.inspect_requested.is_connected(_on_terrain_inspect_requested):
					ts.inspect_requested.disconnect(_on_terrain_inspect_requested)
				if ts.inspect_canceled.is_connected(_on_terrain_inspect_canceled):
					ts.inspect_canceled.disconnect(_on_terrain_inspect_canceled)
	for row_arr in field_slot_nodes:
		if row_arr is Array:
			for s_node in row_arr:
				if s_node != null and is_instance_valid(s_node) and s_node.slot_clicked.is_connected(_on_card_slot_clicked):
					s_node.slot_clicked.disconnect(_on_card_slot_clicked)
	row_terrain_tags.clear()
	row_slot_boxes.clear()
	field_slot_nodes.clear()
	seal_bonus_labels.clear()
	rule_explanation_label = null
