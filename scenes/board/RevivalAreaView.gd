# 顶部复苏恢复区 (Top Revival Area View, 实物桌布 A 分区)
# 横向排布 9 个竖向卡牌比例神座 (114x158)：空槽沉睡灰背 -> 入驻内嵌 EternalCardView 全彩立绘与 2x4 牌库 + 数字UI诅咒徽章，嵌入 3 枚物理星标
class_name RevivalAreaView
extends PanelContainer

const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")

signal curse_appease_requested(et_id: StringName)
signal inspect_requested(data: TooltipData)
signal inspect_canceled()
signal shrine_slot_selected(slot_index: int, eternal_id: StringName)

@onready var slots_container: HBoxContainer = $Margin/VBox/SlotsHBox
@onready var star1_indicator: Label = $Margin/VBox/HeaderHBox/Star1Badge
@onready var star2_indicator: Label = $Margin/VBox/HeaderHBox/Star2Badge
@onready var star3_indicator: Label = $Margin/VBox/HeaderHBox/Star3Badge
@onready var shrine_count_label: Label = $Margin/VBox/HeaderHBox/ShrineCountLabel

var engine: GameEngine = null
var slot_panels: Array[PanelContainer] = []
var physical_star_nodes: Array[Control] = []

var _empty_views: Array[Control] = []
var _embedded_cards: Array[EternalCardView] = []
var _slot_flip_tweens: Dictionary = {} # slot_index -> Tween
var _tween_group: TweenGroup = TweenGroup.new()
var _craft_mode_active: bool = false
var _selected_slot_index: int = -1
var _craft_stage: int = 1
var _known_shrine_ids: Array[StringName] = [] # 记录已入驻神明以触发首次翻面动效
var _deferred_purify_eternal_ids: Dictionary = {} # Task #98: 宝石飞行命中前暂缓渲染为净化态的永恒者集合
var _just_purified_impact_ids: Dictionary = {} # Task #102: 宝石命中瞬间需要播放净化消散过渡的永恒者

const ROMAN_NUMS: Array[String] = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"]
const CARD_SLOT_SIZE := ThemeStyles.CARD_SIZE_SLOT

func _ready() -> void:
	_init_styles()
	_build_shrine_slots()

func _exit_tree() -> void:
	_tween_group.kill_all()
	_slot_flip_tweens.clear()
	_cleanup_detached_slot_children()

func _cleanup_detached_slot_children() -> void:
	for v in _empty_views:
		if is_instance_valid(v) and v.get_parent() == null:
			v.free()
	_empty_views.clear()
	for c in _embedded_cards:
		if is_instance_valid(c) and c.get_parent() == null:
			c.free()
	_embedded_cards.clear()

func _ensure_nodes() -> void:
	if slots_container == null:
		slots_container = $Margin/VBox/SlotsHBox
		star1_indicator = $Margin/VBox/HeaderHBox/Star1Badge
		star2_indicator = $Margin/VBox/HeaderHBox/Star2Badge
		star3_indicator = $Margin/VBox/HeaderHBox/Star3Badge
		shrine_count_label = $Margin/VBox/HeaderHBox/ShrineCountLabel

func _init_styles() -> void:
	_ensure_nodes()
	var sb := ThemeStyles.make_flat_style(ThemeStyles.COLOR_SURFACE_OBSIDIAN, ThemeStyles.COLOR_GOLD_ACCENT, ThemeStyles.RADIUS_LG, 1)
	sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL
	sb.shadow_size = 6
	add_theme_stylebox_override("panel", sb)
	var title_lbl := get_node_or_null("Margin/VBox/HeaderHBox/Title") as Label
	if title_lbl:
		title_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_HIGHLIGHT_SELECT)
	if shrine_count_label:
		shrine_count_label.text = tr(LocalizationKeys.UI_REVIVAL_COUNT_FMT) % [0, 0]
		shrine_count_label.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)
	for star_lbl in [star1_indicator, star2_indicator, star3_indicator]:
		if star_lbl:
			star_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_SLATE_DIM_TEXT)

func setup(p_engine: GameEngine) -> void:
	engine = p_engine
	_known_shrine_ids.clear()
	_deferred_purify_eternal_ids.clear()
	_just_purified_impact_ids.clear()
	_ensure_nodes()
	_init_styles()
	_build_shrine_slots()
	refresh_view()

## 获取指定神座内嵌的 EternalCardView 实例（空槽返回 null）(PRD #102)
func get_shrine_eternal_card(slot_index: int) -> EternalCardView:
	if slot_index < 0 or slot_index >= _embedded_cards.size():
		return null
	var card_view: EternalCardView = _embedded_cards[slot_index]
	if card_view != null and is_instance_valid(card_view) and card_view.get_parent() != null:
		return card_view
	return null

## Task #98: 在宝石飞抵诅咒位置前暂缓将指定永恒者渲染为已净化态，防止提前跳变
func defer_purify_visual(eternal_id: StringName) -> void:
	if eternal_id != &"":
		_deferred_purify_eternal_ids[eternal_id] = true

## Task #98: 宝石命中诅咒位置瞬间清除暂缓标记（配合 refresh_view 切换为净化态并播净化过渡）
func clear_deferred_purify_visual(eternal_id: StringName) -> void:
	if eternal_id != &"":
		if _deferred_purify_eternal_ids.erase(eternal_id):
			_just_purified_impact_ids[eternal_id] = true

## Task #98 & #102: 获取指定神座的诅咒区域显示控件节点（已入驻时返回内嵌卡的 CurseConceSlot）
func get_curse_area_node(slot_index: int) -> Control:
	_ensure_nodes()
	if slot_index < 0 or slot_index >= slot_panels.size():
		return null
	var embedded := get_shrine_eternal_card(slot_index)
	if embedded != null:
		var curse_slot := embedded.get_curse_slot_node()
		if curse_slot != null:
			return curse_slot
	var slot_p: PanelContainer = slot_panels[slot_index]
	if slot_p == null or not is_instance_valid(slot_p):
		return null
	var curse_lbl: Control = slot_p.find_child("CurseLabel", true, false) as Control
	if curse_lbl != null:
		return curse_lbl
	var name_lbl: Control = slot_p.find_child("EternalName", true, false) as Control
	if name_lbl != null:
		return name_lbl
	return slot_p

## Task #98 & #102: 获取指定神座的“诅咒区域”全局中心坐标（用于宝石飞行净化终点）
func get_curse_anchor_global_pos(slot_index: int) -> Vector2:
	_ensure_nodes()
	if slot_index < 0 or slot_index >= slot_panels.size():
		return global_position + size * 0.5
	var slot_p: PanelContainer = slot_panels[slot_index]
	if slot_p == null or not is_instance_valid(slot_p):
		return global_position + size * 0.5

	var embedded := get_shrine_eternal_card(slot_index)
	if embedded != null:
		var curse_slot := embedded.get_curse_slot_node()
		if curse_slot != null and curse_slot.is_inside_tree() and curse_slot.size.y > 0.0:
			return curse_slot.global_position + curse_slot.size * 0.5
		var eff_embedded := slot_p.size if slot_p.size.y > 0.0 else CARD_SLOT_SIZE
		return slot_p.global_position + Vector2(eff_embedded.x * 0.72, eff_embedded.y * 0.84)

	var name_lbl: Control = slot_p.find_child("EternalName", true, false) as Control
	var curse_lbl: Control = slot_p.find_child("CurseLabel", true, false) as Control
	if name_lbl != null and curse_lbl != null and name_lbl.is_inside_tree() and curse_lbl.is_inside_tree():
		if name_lbl.size.y > 0.0 and curse_lbl.size.y > 0.0:
			var name_center := name_lbl.global_position + name_lbl.size * 0.5
			var curse_center := curse_lbl.global_position + curse_lbl.size * 0.5
			return (name_center + curse_center) * 0.5
	if curse_lbl != null and curse_lbl.is_inside_tree() and curse_lbl.size.y > 0.0:
		return curse_lbl.global_position + curse_lbl.size * 0.5

	var eff_size := slot_p.size if slot_p.size.y > 0.0 else CARD_SLOT_SIZE
	return slot_p.global_position + Vector2(eff_size.x * 0.5, eff_size.y * 0.78)

func get_next_shrine_slot_global_pos() -> Vector2:
	_ensure_nodes()
	var next_idx := 0
	if engine and engine.get_state():
		next_idx = mini(engine.get_state().revival_shrine.size(), 8)
	if next_idx < slot_panels.size() and slot_panels[next_idx] != null:
		return slot_panels[next_idx].global_position
	return global_position

func _create_star_badge(star_idx: int, label_text: String) -> Control:
	var container := VBoxContainer.new()
	container.name = "PhysicalStar_%d" % star_idx
	container.alignment = BoxContainer.ALIGNMENT_CENTER
	container.custom_minimum_size = Vector2(36, CARD_SLOT_SIZE.y)
	container.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	container.mouse_filter = Control.MOUSE_FILTER_PASS

	var icon_label := Label.new()
	icon_label.name = "StarIcon"
	icon_label.text = "★"
	icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_HEADING)
	icon_label.add_theme_color_override("font_color", ThemeStyles.COLOR_SLATE_MUTED_ICON)
	container.add_child(icon_label)

	var title_lbl := Label.new()
	title_lbl.name = "StarTitle"
	title_lbl.text = label_text
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
	title_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_SLATE_DIM_TEXT)
	container.add_child(title_lbl)

	var status_lbl := Label.new()
	status_lbl.name = "StarStatus"
	status_lbl.text = tr(LocalizationKeys.UI_REVIVAL_STAR_LOCKED)
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
	status_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_SLATE_MUTED_ICON)
	container.add_child(status_lbl)

	return container

func _create_empty_shrine_view(slot_idx: int) -> Control:
	var m := MarginContainer.new()
	m.name = "EmptyShrineView"
	m.add_theme_constant_override("margin_left", 6)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_right", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var empty_tex := ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_ETERNAL_EMPTY_SHRINE)
	if empty_tex != null:
		var bg_rect := TextureRect.new()
		bg_rect.name = "ArtEmptyShrineBg"
		bg_rect.texture = empty_tex
		bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
		bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg_rect.modulate = Color(1, 1, 1, 0.92)
		m.add_child(bg_rect)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(vb)

	# 1. 顶部卡头：神座序号
	var title_lbl := Label.new()
	title_lbl.name = "SlotTitle"
	title_lbl.text = tr(LocalizationKeys.UI_REVIVAL_SLOT_TITLE_FMT) % ROMAN_NUMS[slot_idx]
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.clip_text = true
	title_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
	title_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(title_lbl)

	# 2. 中央石雕卡背立绘
	var portrait_box := CenterContainer.new()
	portrait_box.name = "PortraitBox"
	portrait_box.custom_minimum_size = Vector2(100, 68)
	portrait_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(portrait_box)

	var portrait_center := Control.new()
	portrait_center.name = "PortraitCenter"
	portrait_center.custom_minimum_size = Vector2(58, 58)
	portrait_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_box.add_child(portrait_center)

	var aura_panel := Panel.new()
	aura_panel.name = "AuraBackdrop"
	aura_panel.custom_minimum_size = Vector2(58, 58)
	aura_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	aura_panel.offset_left = -29.0
	aura_panel.offset_top = -29.0
	aura_panel.offset_right = 29.0
	aura_panel.offset_bottom = 29.0
	aura_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_aura_style(aura_panel, ThemeStyles.COLOR_SUIT_FALLBACK, true, false)
	portrait_center.add_child(aura_panel)

	var totem_lbl := Label.new()
	totem_lbl.name = "TotemIcon"
	totem_lbl.text = "🗿"
	totem_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	totem_lbl.offset_left = -29.0
	totem_lbl.offset_top = -29.0
	totem_lbl.offset_right = 29.0
	totem_lbl.offset_bottom = 29.0
	totem_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	totem_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	totem_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_DISPLAY)
	totem_lbl.modulate = ThemeStyles.COLOR_SLATE_MUTED_ICON
	totem_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_center.add_child(totem_lbl)

	var jewel_badge := Label.new()
	jewel_badge.name = "JewelBadge"
	jewel_badge.text = "💎"
	jewel_badge.visible = false
	jewel_badge.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	jewel_badge.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_HEADING)
	jewel_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_center.add_child(jewel_badge)

	# 3. 沉睡卡背状态
	var name_lbl := Label.new()
	name_lbl.name = "EternalName"
	name_lbl.text = tr(LocalizationKeys.UI_REVIVAL_EMPTY_NAME)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	name_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
	name_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_SLATE_DIM_TEXT)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(name_lbl)

	# 4. 提示短语
	var curse_lbl := Label.new()
	curse_lbl.name = "CurseLabel"
	curse_lbl.text = tr(LocalizationKeys.UI_REVIVAL_EMPTY_CURSE)
	curse_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	curse_lbl.clip_text = true
	curse_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
	curse_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_MUTED)
	curse_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(curse_lbl)

	return m

func _create_empty_slot_style() -> StyleBoxFlat:
	var sb := ThemeStyles.make_flat_style(ThemeStyles.COLOR_SLATE_SLEEP_BG, ThemeStyles.COLOR_SLATE_SLEEP_BORDER, ThemeStyles.RADIUS_LG, 2)
	sb.set_content_margin_all(0.0)
	return sb

func _create_occupied_slot_style() -> StyleBoxEmpty:
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = 0.0
	sb.content_margin_top = 0.0
	sb.content_margin_right = 0.0
	sb.content_margin_bottom = 0.0
	return sb

func _build_shrine_slots() -> void:
	_ensure_nodes()
	if slots_container == null:
		return

	_cleanup_detached_slot_children()
	for child in slots_container.get_children():
		slots_container.remove_child(child)
		child.queue_free()
	slot_panels.clear()
	physical_star_nodes.clear()

	var star1_node := _create_star_badge(1, tr(LocalizationKeys.UI_REVIVAL_STAR_SHORT_FMT) % 1)
	var star2_node := _create_star_badge(2, tr(LocalizationKeys.UI_REVIVAL_STAR_SHORT_FMT) % 2)
	var star3_node := _create_star_badge(3, tr(LocalizationKeys.UI_REVIVAL_STAR_SHORT_FMT) % 3)
	physical_star_nodes = [star1_node, star2_node, star3_node]

	var revival_tex := ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_REVIVAL_PANEL)
	for g in range(3):
		var group_panel := PanelContainer.new()
		group_panel.name = "ShrineGroupPanel_%d" % (g + 1)
		group_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		group_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		group_panel.mouse_filter = Control.MOUSE_FILTER_PASS
		if revival_tex != null:
			var g_sb := ArtCatalog.make_scaled_h3_stylebox(revival_tex, 0.155, 0.155, 182, Color(1, 1, 1, 0.98))
			g_sb.content_margin_left = 24.0
			g_sb.content_margin_right = 24.0
			g_sb.content_margin_top = 12.0
			g_sb.content_margin_bottom = 12.0
			group_panel.add_theme_stylebox_override("panel", g_sb)
		else:
			var g_sb := ThemeStyles.make_flat_style(ThemeStyles.COLOR_SURFACE_OBSIDIAN, ThemeStyles.COLOR_GOLD_ACCENT, ThemeStyles.RADIUS_MD, 1)
			g_sb.set_content_margin_all(4.0)
			group_panel.add_theme_stylebox_override("panel", g_sb)

		var group_hbox := HBoxContainer.new()
		group_hbox.name = "GroupSlotsHBox"
		group_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		group_hbox.add_theme_constant_override("separation", 6)
		group_hbox.mouse_filter = Control.MOUSE_FILTER_PASS
		group_panel.add_child(group_hbox)

		for k in range(3):
			var i := g * 3 + k
			var slot_p := PanelContainer.new()
			slot_p.name = "ShrineCard_%d" % (i + 1)
			slot_p.custom_minimum_size = CARD_SLOT_SIZE
			slot_p.size = CARD_SLOT_SIZE
			slot_p.pivot_offset = CARD_SLOT_SIZE * 0.5
			slot_p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			slot_p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			slot_p.mouse_filter = Control.MOUSE_FILTER_PASS
			slot_p.add_theme_stylebox_override("panel", _create_empty_slot_style())

			var empty_view := _create_empty_shrine_view(i)
			slot_p.add_child(empty_view)
			_empty_views.append(empty_view)
			_embedded_cards.append(null)

			slot_p.mouse_entered.connect(_on_shrine_slot_mouse_entered.bind(i))
			slot_p.mouse_exited.connect(_on_shrine_slot_mouse_exited.bind(i))
			slot_p.gui_input.connect(_on_shrine_slot_gui_input.bind(i))

			group_hbox.add_child(slot_p, true)
			slot_panels.append(slot_p)

		slots_container.add_child(group_panel, true)
		slots_container.add_child(physical_star_nodes[g], true)

func _on_shrine_slot_mouse_entered(idx: int) -> void:
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	if idx < st.revival_shrine.size():
		var et_id: StringName = st.revival_shrine[idx]
		var data := TooltipData.build_eternal_tooltip_data(String(et_id), st)
		data.set_meta("is_eternal", true)
		data.set_meta("eternal_id", et_id)
		var embedded_card := get_shrine_eternal_card(idx)
		if embedded_card != null:
			data.source_node = embedded_card
		elif idx < slot_panels.size() and slot_panels[idx] != null:
			data.source_node = slot_panels[idx]
		inspect_requested.emit(data)

func _on_shrine_slot_mouse_exited(_idx: int) -> void:
	inspect_canceled.emit()

func _on_shrine_slot_gui_input(event: InputEvent, idx: int) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	if idx < st.revival_shrine.size():
		var et_id: StringName = st.revival_shrine[idx]
		shrine_slot_selected.emit(idx, et_id)

func _get_eternal_group_color(et_id: StringName) -> Color:
	var spec := EternalDatabase.get_eternal(et_id)
	if not spec.is_empty():
		return ThemeStyles.get_group_color(spec.get("group", EternalDatabase.GROUP_A))
	return ThemeStyles.COLOR_GOLD_ACCENT

func _apply_aura_style(aura_panel: Panel, base_color: Color, is_sleeping: bool, is_purified: bool) -> void:
	if aura_panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(ThemeStyles.RADIUS_PILL)
	if is_sleeping:
		sb.bg_color = ThemeStyles.COLOR_SLATE_SLEEP_BG
		sb.border_color = ThemeStyles.COLOR_SLATE_SLEEP_BORDER
		sb.set_border_width_all(1)
	elif is_purified:
		sb.bg_color = ThemeStyles.with_alpha(base_color, 0.30)
		sb.border_color = ThemeStyles.COLOR_ETERNAL_PURIFIED_BDR
		sb.set_border_width_all(2)
		sb.shadow_color = ThemeStyles.COLOR_ETERNAL_PURIFIED_SHD
		sb.shadow_size = 8
	else:
		sb.bg_color = ThemeStyles.with_alpha(base_color, 0.28)
		sb.border_color = base_color
		sb.set_border_width_all(2)
		sb.shadow_color = ThemeStyles.with_alpha(base_color, 0.35)
		sb.shadow_size = 6
	aura_panel.add_theme_stylebox_override("panel", sb)

func _play_card_flip_reveal(slot_idx: int, slot_p: PanelContainer) -> void:
	if slot_p == null or not slot_p.is_inside_tree():
		return
	var flip_tag := StringName("slot_flip_%d" % slot_idx)
	_tween_group.kill_tag(flip_tag)
	_slot_flip_tweens.erase(slot_idx)
	if _tween_group.is_reduce_motion():
		slot_p.scale = Vector2.ONE
		return
	slot_p.pivot_offset = slot_p.size * 0.5 if slot_p.size.x > 0.0 else CARD_SLOT_SIZE * 0.5
	var tw := _tween_group.create_tween(slot_p, flip_tag)
	if tw == null:
		return
	tw.tween_property(slot_p, "scale:x", 0.05, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(slot_p, "scale:x", 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_slot_flip_tweens[slot_idx] = tw

func _attach_embedded_card(slot_idx: int, slot_p: PanelContainer) -> EternalCardView:
	var empty_view: Control = _empty_views[slot_idx]
	if is_instance_valid(empty_view) and empty_view.get_parent() == slot_p:
		slot_p.remove_child(empty_view)

	var card_view: EternalCardView = _embedded_cards[slot_idx]
	if card_view == null or not is_instance_valid(card_view):
		card_view = PREFAB_ETERNAL_CARD.instantiate() as EternalCardView
		card_view.name = "EmbeddedEternalCard"
		card_view.display_context = EternalCardView.DisplayContext.REVIVAL_SHRINE
		_embedded_cards[slot_idx] = card_view

	if card_view.get_parent() != slot_p:
		slot_p.add_child(card_view)
	card_view.set_display_context(EternalCardView.DisplayContext.REVIVAL_SHRINE)
	slot_p.add_theme_stylebox_override("panel", _create_occupied_slot_style())
	return card_view

func _attach_empty_view(slot_idx: int, slot_p: PanelContainer) -> void:
	var card_view: EternalCardView = _embedded_cards[slot_idx]
	if is_instance_valid(card_view) and card_view.get_parent() == slot_p:
		slot_p.remove_child(card_view)

	var empty_view: Control = _empty_views[slot_idx]
	if is_instance_valid(empty_view) and empty_view.get_parent() != slot_p:
		slot_p.add_child(empty_view)
	slot_p.add_theme_stylebox_override("panel", _create_empty_slot_style())

func refresh_view() -> void:
	if engine == null:
		return
	var st := engine.get_state()
	if st == null:
		return

	_ensure_nodes()
	if slot_panels.size() < 9:
		_build_shrine_slots()

	var shrine: Array[StringName] = st.revival_shrine
	var purified_count: int = 0
	var group1_purified: int = 0
	var group2_purified: int = 0

	for i in range(9):
		var slot_p: PanelContainer = slot_panels[i]

		if i < shrine.size():
			var et_id: StringName = shrine[i]
			var et: EternalState = st.get_eternal(et_id)
			if et != null:
				var card_view := _attach_embedded_card(i, slot_p)

				var is_newly_awakened := not _known_shrine_ids.has(et_id)
				if is_newly_awakened:
					_known_shrine_ids.append(et_id)
					_play_card_flip_reveal(i, slot_p)

				var is_visually_purified: bool = (et.status == EternalState.Status.PURIFIED) and not _deferred_purify_eternal_ids.has(et_id)
				card_view.setup_from_state(et)
				_set_slot_purify_overlay(slot_p, is_visually_purified)
				if is_visually_purified:
					purified_count += 1
					if i < 3:
						group1_purified += 1
					elif i < 6:
						group2_purified += 1
					if _just_purified_impact_ids.erase(et_id):
						card_view.play_curse_purify_transition()
				elif et.status == EternalState.Status.PURIFIED:
					# Task #98: 宝石飞行命中前暂缓渲染为已净化态，维持觉醒生效态
					card_view.update_status(EternalState.Status.AWAKENED)
			else:
				_set_slot_purify_overlay(slot_p, false)
				_attach_empty_view(i, slot_p)
		else:
			_set_slot_purify_overlay(slot_p, false)
			_attach_empty_view(i, slot_p)
			var empty_v := _empty_views[i]
			if is_instance_valid(empty_v):
				var title_lbl: Label = empty_v.find_child("SlotTitle", true, false) as Label
				var totem_lbl: Label = empty_v.find_child("TotemIcon", true, false) as Label
				var jewel_badge: Label = empty_v.find_child("JewelBadge", true, false) as Label
				var name_lbl: Label = empty_v.find_child("EternalName", true, false) as Label
				var curse_lbl: Label = empty_v.find_child("CurseLabel", true, false) as Label
				if title_lbl:
					title_lbl.text = tr(LocalizationKeys.UI_REVIVAL_SLOT_TITLE_FMT) % ROMAN_NUMS[i]
				if totem_lbl:
					totem_lbl.text = "🗿"
					totem_lbl.modulate = ThemeStyles.COLOR_SLATE_MUTED_ICON
				if jewel_badge:
					jewel_badge.visible = false
				if name_lbl:
					name_lbl.text = tr(LocalizationKeys.UI_REVIVAL_EMPTY_NAME)
				if curse_lbl:
					curse_lbl.text = tr(LocalizationKeys.UI_REVIVAL_EMPTY_CURSE)

	if shrine_count_label:
		shrine_count_label.text = tr(LocalizationKeys.UI_REVIVAL_COUNT_FMT) % [shrine.size(), purified_count]

	var has_star1: bool = st.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_1)
	var has_star2: bool = st.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_2)
	var has_star3: bool = st.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_3)

	var achieved_tag := tr(LocalizationKeys.UI_REVIVAL_STAR_ACHIEVED_TAG)
	if star1_indicator:
		star1_indicator.text = (tr(LocalizationKeys.UI_REVIVAL_STAR_PREFIX_FMT) % 1) + (achieved_tag if has_star1 else "(解咒1~3: %d/3)" % group1_purified)
		star1_indicator.tooltip_text = "第 1~3 位永恒者全部解除诅咒时获得（当前 %d/3）" % group1_purified
		star1_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT if has_star1 else ThemeStyles.COLOR_SLATE_DIM_TEXT)

	if star2_indicator:
		star2_indicator.text = (tr(LocalizationKeys.UI_REVIVAL_STAR_PREFIX_FMT) % 2) + (achieved_tag if has_star2 else "(解咒4~6: %d/3)" % group2_purified)
		star2_indicator.tooltip_text = "第 4~6 位永恒者全部解除诅咒时获得（当前 %d/3）" % group2_purified
		star2_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT if has_star2 else ThemeStyles.COLOR_SLATE_DIM_TEXT)

	if star3_indicator:
		star3_indicator.text = (tr(LocalizationKeys.UI_REVIVAL_STAR_PREFIX_FMT) % 3) + (achieved_tag if has_star3 else "(第9位复苏: %d/9)" % shrine.size())
		star3_indicator.tooltip_text = "第 9 位永恒者复苏入驻时获得（当前 %d/9）" % shrine.size()
		star3_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT if has_star3 else ThemeStyles.COLOR_SLATE_DIM_TEXT)

	_update_physical_stars(has_star1, has_star2, has_star3, group1_purified, group2_purified, shrine.size())
	_update_slot_highlights()

func _set_slot_purify_overlay(slot_p: PanelContainer, visible_overlay: bool) -> void:
	if slot_p == null or not is_instance_valid(slot_p):
		return
	var ov := slot_p.get_node_or_null("ArtPurifyOverlay") as TextureRect
	if visible_overlay:
		var tex := ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_ETERNAL_PURIFY_OVERLAY)
		if tex == null:
			if ov != null:
				ov.visible = false
			return
		if ov == null:
			ov = TextureRect.new()
			ov.name = "ArtPurifyOverlay"
			ov.texture = tex
			ov.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			ov.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ov.stretch_mode = TextureRect.STRETCH_SCALE
			ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ov.modulate = Color(1, 1, 1, 0.28)
			ov.z_index = 2
			slot_p.add_child(ov)
		ov.visible = true
	elif ov != null:
		ov.visible = false

func _update_physical_stars(has_star1: bool, has_star2: bool, has_star3: bool, group1_purified: int, group2_purified: int, shrine_count: int) -> void:
	if physical_star_nodes.size() < 3:
		return

	var configs := [
		[physical_star_nodes[0], has_star1, "%d/3" % group1_purified, "第 1~3 位永恒者全部解除诅咒时获得（当前 %d/3）" % group1_purified],
		[physical_star_nodes[1], has_star2, "%d/3" % group2_purified, "第 4~6 位永恒者全部解除诅咒时获得（当前 %d/3）" % group2_purified],
		[physical_star_nodes[2], has_star3, "%d/9" % shrine_count, "第 9 位永恒者复苏入驻时获得（当前 %d/9）" % shrine_count]
	]
	for cfg in configs:
		var node: Control = cfg[0]
		var achieved: bool = cfg[1]
		var txt: String = cfg[2]
		node.tooltip_text = String(cfg[3])
		var icon := node.get_node_or_null("StarIcon") as Label
		var stat := node.get_node_or_null("StarStatus") as Label
		if icon and stat:
			if achieved:
				icon.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
				stat.text = tr(LocalizationKeys.UI_REVIVAL_STAR_ACHIEVED)
				stat.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
			else:
				icon.add_theme_color_override("font_color", ThemeStyles.COLOR_SLATE_MUTED_ICON)
				stat.text = txt
				stat.add_theme_color_override("font_color", ThemeStyles.COLOR_SLATE_DIM_TEXT)

func update_curse_triggered_alerts(blocked_eternal_ids: Array[StringName]) -> void:
	for i in range(slot_panels.size()):
		var card_view: EternalCardView = get_shrine_eternal_card(i)
		if card_view == null:
			continue
		card_view.set_curse_triggered_alert(blocked_eternal_ids.has(card_view.eternal_id))

func update_craft_selection(in_craft_mode: bool, selected_slot: int, craft_stage: int = 1) -> void:
	_craft_mode_active = in_craft_mode
	_selected_slot_index = selected_slot
	_craft_stage = craft_stage
	_update_slot_highlights()

func _update_slot_highlights() -> void:
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	var shrine: Array[StringName] = st.revival_shrine

	for i in range(slot_panels.size()):
		var slot_p: PanelContainer = slot_panels[i]
		var card_view: EternalCardView = get_shrine_eternal_card(i)
		var is_flipping: bool = _slot_flip_tweens.has(i) and (_slot_flip_tweens[i] is Tween) and (_slot_flip_tweens[i] as Tween).is_valid()

		if i >= shrine.size() or card_view == null:
			if not is_flipping:
				slot_p.scale = Vector2.ONE
			slot_p.mouse_default_cursor_shape = Control.CURSOR_ARROW
			continue

		var et_id: StringName = shrine[i]
		var et: EternalState = st.get_eternal(et_id)
		var is_visually_purified: bool = (et != null and et.status == EternalState.Status.PURIFIED and not _deferred_purify_eternal_ids.has(et_id))
		if et == null or is_visually_purified:
			card_view.set_craft_highlight("")
			if not is_flipping:
				slot_p.scale = Vector2.ONE
			slot_p.mouse_default_cursor_shape = Control.CURSOR_ARROW
			continue

		if _craft_mode_active:
			if _craft_stage == 2:
				card_view.set_craft_highlight("call")
				slot_p.scale = Vector2(1.05, 1.05)
				slot_p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			elif i == _selected_slot_index:
				card_view.set_craft_highlight("selected")
				if not is_flipping:
					slot_p.pivot_offset = slot_p.size * 0.5
					slot_p.scale = Vector2(1.06, 1.06)
				slot_p.mouse_default_cursor_shape = Control.CURSOR_ARROW
			else:
				card_view.set_craft_highlight("candidate")
				if not is_flipping:
					slot_p.scale = Vector2.ONE
				slot_p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		else:
			card_view.set_craft_highlight("")
			if not is_flipping:
				slot_p.scale = Vector2.ONE
			slot_p.mouse_default_cursor_shape = Control.CURSOR_ARROW
