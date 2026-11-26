# 牌桌地形表现调度器 (负责三行动态地形展示、牌堆徽标、更迭动效与槽位等宽对齐)
class_name BoardTerrainPresenter
extends RefCounted

const TerrainCardSlot = preload("res://scenes/components/TerrainCardSlot.gd")
const CardSlot = preload("res://scenes/components/CardSlot.gd")

const TERRAIN_DISPLAY_CONFIG: Dictionary = {
	FieldState.TERRAIN_CAMP: {
		"title": "≠【营地】",
		"desc": "颜色互斥",
		"detail": "相邻花色不同",
		"color": Color(0.3, 0.8, 0.6, 1.0),
		"bg_color": Color(0.08, 0.18, 0.14, 0.95),
		"border_color": Color(0.25, 0.68, 0.48, 0.8)
	},
	FieldState.TERRAIN_MOUNTAIN: {
		"title": "▲【山脉】",
		"desc": "严格递增",
		"detail": "1 < 2 < 3 < 4",
		"color": Color(0.85, 0.38, 0.3, 1.0),
		"bg_color": Color(0.18, 0.11, 0.09, 0.95),
		"border_color": Color(0.75, 0.35, 0.25, 0.8)
	},
	FieldState.TERRAIN_CAVE: {
		"title": "▼【洞窟】",
		"desc": "严格递减",
		"detail": "4 > 3 > 2 > 1",
		"color": Color(0.3, 0.6, 0.85, 1.0),
		"bg_color": Color(0.08, 0.14, 0.22, 0.95),
		"border_color": Color(0.25, 0.52, 0.78, 0.8)
	},
	FieldState.TERRAIN_FOREST: {
		"title": "🌲【森林】",
		"desc": "相邻非连续",
		"detail": "数值差 |Δ| ≥ 2",
		"color": Color(0.22, 0.82, 0.52, 1.0),
		"bg_color": Color(0.06, 0.19, 0.12, 0.95),
		"border_color": Color(0.2, 0.75, 0.45, 0.85)
	},
	FieldState.TERRAIN_LAKE: {
		"title": "💧【湖泊】",
		"desc": "顺时针五色环",
		"detail": "红➔蓝➔绿➔黄",
		"color": Color(0.25, 0.75, 0.98, 1.0),
		"bg_color": Color(0.06, 0.16, 0.24, 0.95),
		"border_color": Color(0.2, 0.65, 0.92, 0.85)
	},
	FieldState.TERRAIN_GRASSLAND: {
		"title": "🌾【草原】",
		"desc": "严禁 5 / 6 / 7",
		"detail": "仅限 1234 / 89",
		"color": Color(0.92, 0.78, 0.28, 1.0),
		"bg_color": Color(0.22, 0.18, 0.06, 0.95),
		"border_color": Color(0.85, 0.7, 0.22, 0.85)
	},
	FieldState.TERRAIN_RIVERSIDE: {
		"title": "🌊【河畔】",
		"desc": "仅限奇数卡牌",
		"detail": "1/3/5/7/9 (禁偶)",
		"color": Color(0.28, 0.88, 0.82, 1.0),
		"bg_color": Color(0.06, 0.18, 0.19, 0.95),
		"border_color": Color(0.25, 0.78, 0.72, 0.85)
	}
}

var view: BoardView
var row_terrain_tags: Array[Label] = []
var rule_explanation_label: Label = null

func setup(p_view: BoardView, p_tags: Array[Label], p_rule_lbl: Label) -> void:
	view = p_view
	row_terrain_tags = p_tags
	rule_explanation_label = p_rule_lbl

func dispose() -> void:
	view = null
	row_terrain_tags.clear()
	rule_explanation_label = null

func get_row_terrain_name(row: int) -> String:
	if view == null or view.engine == null or view.engine.get_state() == null or view.engine.get_state().field == null:
		return ""
	var t_id: StringName = view.engine.get_state().field.get_row_terrain(row)
	var cfg: Dictionary = TERRAIN_DISPLAY_CONFIG.get(t_id, {})
	return cfg.get("title", String(t_id))

func get_row_terrain_deck_count(row: int) -> int:
	if view == null or view.engine == null or view.engine.get_state() == null or view.engine.get_state().field == null:
		return 0
	return view.engine.get_state().field.get_remaining_terrain_count(row)

func refresh_terrains(state: GameState) -> void:
	if state == null or state.field == null:
		return
	for r in range(FieldState.ROWS_COUNT):
		var terrain_id: StringName = state.field.get_row_terrain(r)
		var remaining_count: int = state.field.get_remaining_terrain_count(r)
		var is_sealed: bool = state.field.is_row_sealed(r)
		var has_dynamic_deck: bool = state.field.terrain_decks[r].size() > 0 or (state.run_config != null and state.run_config.dynamic_terrain_bottom and r == FieldState.ROW_CAMP)
		update_terrain_tag_display(r, terrain_id, remaining_count, is_sealed, has_dynamic_deck)

func on_terrain_changed(row_index: int, new_terrain: StringName, _old_terrain: StringName, remaining_count: int) -> void:
	var tag_node: Label = get_terrain_tag_node(row_index)
	var cfg: Dictionary = TERRAIN_DISPLAY_CONFIG.get(new_terrain, {})
	var title: String = cfg.get("title", String(new_terrain))
	var desc: String = cfg.get("desc", "")
	
	if rule_explanation_label:
		rule_explanation_label.text = "✦【场地更迭】✦\n第 %d 行翻开全新进阶地形 %s！\n规则约束: %s" % [row_index + 1, title, desc]
	
	update_terrain_tag_display(row_index, new_terrain, remaining_count, false, true)

	if tag_node and view != null and view.is_inside_tree():
		# Task #94: 地形卡翻牌轮换接入表现层同步票据锁
		var ticket_id: int = view.acquire_presentation_ticket("terrain_flip", 1.5)
		CardAnimator.animate_terrain_card_flip(
			tag_node,
			view.get_tree(),
			Callable(),
			func():
				if view != null:
					view.release_presentation_ticket(ticket_id)
		)

func update_terrain_tag_display(row: int, terrain_id: StringName, remaining_count: int, is_sealed: bool, has_dynamic_deck: bool) -> void:
	var tag_node: Label = get_terrain_tag_node(row)
	if tag_node == null:
		return

	if tag_node is TerrainCardSlot:
		var slot: TerrainCardSlot = tag_node as TerrainCardSlot
		slot.setup(row, terrain_id, remaining_count, is_sealed, has_dynamic_deck)
		if view != null:
			if not slot.inspect_requested.is_connected(view.show_tooltip):
				slot.inspect_requested.connect(view.show_tooltip)
			if not slot.inspect_canceled.is_connected(view.hide_tooltip):
				slot.inspect_canceled.connect(view.hide_tooltip)
		return
		
	var cfg: Dictionary = TERRAIN_DISPLAY_CONFIG.get(terrain_id, {
		"title": "【%s】" % String(terrain_id),
		"desc": "特殊场地",
		"detail": "",
		"color": Color(0.8, 0.85, 0.95),
		"bg_color": Color(0.12, 0.14, 0.18, 0.95),
		"border_color": Color(0.4, 0.45, 0.55, 0.8)
	})
	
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
		badge.text = "%d张" % remaining_count
		badge.visible = true
	elif badge != null:
		badge.visible = false
	
	if is_sealed:
		tag_node.text = "%s\n[已封印]\n第4回达成" % title_str
		tag_node.modulate = Color(0.5, 0.5, 0.5, 0.8)
		tag_node.tooltip_text = "【%s】第4回石门已封印闭锁，本局无法继续打入卡牌。" % title_str
	else:
		tag_node.modulate = Color.WHITE
		if show_badge:
			tag_node.text = "%s\n%s" % [title_str, desc_str]
		else:
			tag_node.text = "%s\n%s\n%s" % [title_str, desc_str, detail_str]
		tag_node.tooltip_text = "【%s】\n规则：%s\n详情：%s\n剩余地形牌堆：%d 张" % [title_str, desc_str, detail_str, remaining_count]
	
	var sb := StyleBoxFlat.new()
	sb.bg_color = cfg.get("bg_color", Color(0.12, 0.14, 0.18, 0.95))
	sb.border_color = cfg.get("border_color", Color(0.4, 0.45, 0.55, 0.8))
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	tag_node.add_theme_stylebox_override("normal", sb)
	tag_node.add_theme_color_override("font_color", accent_color)

func get_terrain_tag_node(row: int) -> Label:
	if row >= 0 and row < row_terrain_tags.size():
		return row_terrain_tags[row]
	return null

func sync_field_slots_width(row_boxes: Array, field_slot_nodes: Array) -> void:
	if field_slot_nodes.is_empty():
		return
	# Task #66: 每行 Slots 容器宽度严格依实际卡槽数自适应，禁止跨行强行统一撑大未扩容行
	# 实体桌游物理守恒律: 卡槽扩充(114+10=124px)与永恒者减少(-124px)天然完全守恒抵消，总宽恒定848px
	for r in range(FieldState.ROWS_COUNT):
		var target_box: HBoxContainer = row_boxes[r] if r < row_boxes.size() else null
		if target_box:
			var slot_count: int = field_slot_nodes[r].size() if r < field_slot_nodes.size() else FieldState.MIN_SLOTS_PER_ROW
			target_box.custom_minimum_size.x = float(114 * slot_count + 10 * (slot_count - 1))

func _create_deck_badge(parent: Control) -> Label:
	var badge := Label.new()
	badge.name = "DeckBadge"
	badge.custom_minimum_size = Vector2(34, 18)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 10)
	badge.add_theme_color_override("font_color", Color(1.0, 0.92, 0.65, 1.0))
	
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.18, 0.12, 0.05, 0.95)
	sb.border_color = Color(0.95, 0.75, 0.25, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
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
