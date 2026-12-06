# 稀有能力卡牌视图组件 (浅金紫调底，大徽标与自动换行说明)
class_name AbilityCardView
extends Control

signal card_clicked(card_view: AbilityCardView)

@export var card_instance_id: int = 0
@export var ability_title: String = ""
@export var ability_desc: String = ""
@export var ability_symbol: String = "✦"

var is_selected: bool = false
var is_interactive: bool = true
var enable_hover_lift: bool = true
var base_pos_y: float = 0.0
var hover_tween: Tween
var _tween_group: TweenGroup = TweenGroup.new()
var suppress_aura_glow: bool = false
var is_stacked_bottom: bool = false
var _ability_id: StringName = &""
var _art_base_rect: TextureRect = null
var _art_frame_rect: TextureRect = null
var _art_illust_rect: TextureRect = null
var _art_icon_rect: TextureRect = null
var _art_back_rect: TextureRect = null
var _art_select_rect: Control = null
var _art_select_tex: Texture2D = null
var _art_top_crest_lbl: Label = null
var is_face_down: bool = false
var _is_dragging: bool = false
var art_overrides: Dictionary = {}

## 全量永恒者能力卡及兼容条目静态展示配置表（使用本地化键）
const ABILITY_DISPLAY_CONFIG: Dictionary = {
	&"ABILITY_PHOENIX": {
		"title_key": LocalizationKeys.UI_ABILITY_PHOENIX_TITLE,
		"symbol": "🔥",
		"desc_key": LocalizationKeys.UI_ABILITY_PHOENIX_DESC
	},
	&"ABILITY_MERMAID": {
		"title_key": LocalizationKeys.UI_ABILITY_MERMAID_TITLE,
		"symbol": "🧜",
		"desc_key": LocalizationKeys.UI_ABILITY_MERMAID_DESC
	},
	&"ABILITY_KING": {
		"title_key": LocalizationKeys.UI_ABILITY_KING_TITLE,
		"symbol": "👑",
		"desc_key": LocalizationKeys.UI_ABILITY_KING_DESC
	},
	&"ABILITY_FAIRY": {
		"title_key": LocalizationKeys.UI_ABILITY_FAIRY_TITLE,
		"symbol": "🧚",
		"desc_key": LocalizationKeys.UI_ABILITY_FAIRY_DESC
	},
	&"ABILITY_GHOST": {
		"title_key": LocalizationKeys.UI_ABILITY_GHOST_TITLE,
		"symbol": "👻",
		"desc_key": LocalizationKeys.UI_ABILITY_GHOST_DESC
	},
	&"ABILITY_SKELETON": {
		"title_key": LocalizationKeys.UI_ABILITY_SKELETON_TITLE,
		"symbol": "💀",
		"desc_key": LocalizationKeys.UI_ABILITY_SKELETON_DESC
	},
	&"ABILITY_WITCH": {
		"title_key": LocalizationKeys.UI_ABILITY_WITCH_TITLE,
		"symbol": "🧙",
		"desc_key": LocalizationKeys.UI_ABILITY_WITCH_DESC
	},
	&"ABILITY_MEDUSA": {
		"title_key": LocalizationKeys.UI_ABILITY_MEDUSA_TITLE,
		"symbol": "🐍",
		"desc_key": LocalizationKeys.UI_ABILITY_MEDUSA_DESC
	},
	&"ABILITY_MINOTAUR": {
		"title_key": LocalizationKeys.UI_ABILITY_MINOTAUR_TITLE,
		"symbol": "🐂",
		"desc_key": LocalizationKeys.UI_ABILITY_MINOTAUR_DESC
	},
	&"ABILITY_KRAKEN": {
		"title_key": LocalizationKeys.UI_ABILITY_KRAKEN_TITLE,
		"symbol": "🐙",
		"desc_key": LocalizationKeys.UI_ABILITY_KRAKEN_DESC
	},
	&"ABILITY_MUMMY": {
		"title_key": LocalizationKeys.UI_ABILITY_MUMMY_TITLE,
		"symbol": "🧟",
		"desc_key": LocalizationKeys.UI_ABILITY_MUMMY_DESC
	},
	&"ABILITY_REFRESH_HEART": {
		"title_key": LocalizationKeys.UI_ABILITY_REFRESH_HEART_TITLE,
		"symbol": "♥",
		"desc_key": LocalizationKeys.UI_ABILITY_REFRESH_HEART_DESC
	}
}

@onready var bg_panel: Panel = $BgPanel
@onready var title_label: Label = $Margin/Content/TitleBar/TitleLabel
@onready var icon_label: Label = $Margin/Content/IconBox/IconLabel
@onready var desc_label: Label = $Margin/Content/DescBox/DescLabel

func _ready() -> void:
	if ability_title == "":
		ability_title = tr(LocalizationKeys.UI_CARD_ABILITY_DEFAULT_TITLE)
	if ability_desc == "":
		ability_desc = tr(LocalizationKeys.UI_CARD_ABILITY_DEFAULT_DESC)
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = ThemeStyles.CARD_SIZE_NORMAL
	if size == Vector2.ZERO:
		size = custom_minimum_size
	pivot_offset = size * 0.5
	if is_interactive:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		mouse_default_cursor_shape = Control.CURSOR_ARROW

	if title_label:
		title_label.add_theme_font_override("font", ThemeStyles.get_serif_font_cn())
		title_label.add_theme_font_size_override("font_size", 9)
		title_label.add_theme_color_override("font_color", ThemeStyles.COLOR_MINERAL_PURPLE)
	if icon_label:
		icon_label.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
	if desc_label:
		desc_label.add_theme_font_override("font", ThemeStyles.get_serif_font_cn())
		desc_label.add_theme_font_size_override("font_size", 7)
		desc_label.add_theme_constant_override("line_spacing", -2)
		desc_label.add_theme_color_override("font_color", ThemeStyles.COLOR_MINERAL_INK)
	
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	gui_input.connect(_on_gui_input)
	
	_update_view()

func _exit_tree() -> void:
	_tween_group.kill_all()
	hover_tween = null

func setup_from_instance(card: CardInstance) -> void:
	if card == null or card.definition == null:
		return
	card_instance_id = card.instance_id
	var def := card.definition
	var norm_id := StringName(String(def.ability_id).replace("ABILITY_ET_", "ABILITY_"))
	_ability_id = norm_id

	if ABILITY_DISPLAY_CONFIG.has(norm_id):
		var cfg: Dictionary = ABILITY_DISPLAY_CONFIG[norm_id]
		ability_title = tr(cfg["title_key"])
		ability_symbol = cfg["symbol"]
		ability_desc = def.description if def.description != "" else tr(cfg["desc_key"])
	elif def.card_type == CardDefinition.CardType.DUAL_COLOR:
		ability_title = tr(LocalizationKeys.UI_CARD_DUAL_ABILITY_TITLE)
		ability_symbol = "▲◆"
		ability_desc = def.description if def.description != "" else (tr(LocalizationKeys.UI_CARD_DUAL_ABILITY_DESC_FMT) % def.number_value)
	else:
		ability_title = tr(LocalizationKeys.UI_CARD_SECRET_TITLE)
		ability_symbol = "★"
		ability_desc = def.description if def.description != "" else tr(LocalizationKeys.UI_CARD_SECRET_DESC)

	var def_art: Dictionary = def.to_art_overrides_dict()
	for k in def_art:
		if not art_overrides.has(k):
			art_overrides[k] = def_art[k]
	_update_view()

func setup(p_id: int, p_title: String, p_symbol: String, p_desc: String) -> void:
	card_instance_id = p_id
	ability_title = p_title
	ability_symbol = p_symbol
	ability_desc = p_desc
	_update_view()

func set_selected(selected: bool) -> void:
	if is_selected == selected:
		return
	is_selected = selected
	_update_style()
	_update_selected_offset()

func _update_selected_offset() -> void:
	var target_y := base_pos_y - (28.0 if is_selected else 0.0)
	var target_scale := Vector2(1.06, 1.06) if is_selected else Vector2.ONE
	z_index = 20 if is_selected else 0
	var p1 := Vector2(0.22, 1.32) if is_selected else Vector2(0.25, 1.12)
	var p2 := Vector2(0.36, 1.0) if is_selected else Vector2(0.45, 1.0)
	hover_tween = CardAnimator.animate_card_lift(self, target_y, target_scale, _tween_group, 0.24 if is_selected else 0.20, p1, p2)

func set_suppress_aura_glow(suppress: bool, p_is_bottom: bool = false) -> void:
	suppress_aura_glow = suppress
	is_stacked_bottom = p_is_bottom
	_update_style()
	queue_redraw()

# --- OPT-004: 原生拖拽支持 (Drag & Drop) ---

func _get_drag_data(_at_position: Vector2) -> Variant:
	if not is_interactive:
		return null
		
	if not is_selected:
		card_clicked.emit(self)
	
	# 创建与真实卡牌一致的美术预览虚影
	var preview := _create_visual_proxy()
	# BUG-011: 使用透明无尺寸根容器包裹 preview，消除 Godot 4 引擎每帧将根节点位置覆盖归零的问题
	var drag_root := Control.new()
	drag_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_root.add_child(preview)
	preview.position = -size * 0.5
	set_drag_preview(drag_root)
	_is_dragging = true
	modulate.a = 0.0
	
	return {
		"type": "card",
		"card_id": card_instance_id,
		"view": self
	}

func _create_visual_proxy() -> Control:
	var preview := CardViewFactory.PREFAB_ABILITY_CARD.instantiate() as AbilityCardView
	preview.custom_minimum_size = size
	preview.size = size
	preview.is_interactive = false
	preview.is_selected = false
	preview.suppress_aura_glow = true
	preview._ability_id = _ability_id
	preview.art_overrides = art_overrides.duplicate(true)
	preview.setup(card_instance_id, ability_title, ability_symbol, ability_desc)
	CardViewFactory.set_mouse_passthrough_recursive(preview, true)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.modulate.a = 0.88
	return preview

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _is_dragging:
		_is_dragging = false
		if not is_inside_tree():
			return
		var vp := get_viewport()
		if vp != null and vp.gui_is_drag_successful():
			modulate.a = 1.0
			return
		var tree := get_tree()
		var host: Node = tree.current_scene if (tree != null and tree.current_scene != null) else get_parent()
		if host == null or not host.is_inside_tree() or _tween_group.is_reduce_motion():
			modulate.a = 1.0
			return
		var proxy := _create_visual_proxy()
		proxy.modulate.a = 0.95
		UILayers.mount_to_layer(host, proxy, UILayers.LAYER_FX)
		_tween_group.track_fx_node(proxy)
		proxy.global_position = get_global_mouse_position() - size * 0.5
		var tw := _tween_group.create_tween(proxy, &"drag_return")
		if tw == null:
			var p_n := proxy.get_parent()
			if p_n != null: p_n.remove_child(proxy)
			proxy.queue_free()
			modulate.a = 1.0
			return
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(proxy, "global_position", global_position, 0.18)
		tw.tween_callback(func():
			if proxy != null and is_instance_valid(proxy):
				var p_n := proxy.get_parent()
				if p_n != null: p_n.remove_child(proxy)
				proxy.queue_free()
			if is_instance_valid(self):
				modulate.a = 1.0
		)

## 设置能力卡美术要素覆盖（供美术测试沙盒热替换使用）
func set_art_override(key: StringName, value: Variant) -> void:
	if value == null or (value is String and value == ""):
		art_overrides.erase(key)
	else:
		art_overrides[key] = value
	_update_view()

## 批量合并美术覆盖配置
func apply_art_overrides(overrides: Dictionary) -> void:
	for k in overrides:
		var v: Variant = overrides[k]
		if v == null or (v is String and v == ""):
			art_overrides.erase(StringName(k))
		else:
			art_overrides[StringName(k)] = v
	_update_view()

## 清除所有美术覆盖
func clear_art_overrides() -> void:
	art_overrides.clear()
	_update_view()

## 设置正/背面状态（支持卡背翻转动画）
func set_face_down(face_down: bool, animated: bool = false) -> void:
	if is_face_down == face_down:
		_update_art_layers()
		return
	if animated and is_inside_tree():
		CardAnimator.animate_card_spin_180(self, get_tree(), func():
			is_face_down = face_down
			_update_art_layers()
		, Callable(), _tween_group)
	else:
		is_face_down = face_down
		_update_art_layers()

func _update_view() -> void:
	if not is_inside_tree() or bg_panel == null:
		return
	var resolved_title := String(art_overrides.get(&"custom_title_text", ability_title if ability_title != "" else tr(LocalizationKeys.UI_CARD_ABILITY_DEFAULT_TITLE)))
	var resolved_desc := String(art_overrides.get(&"custom_desc_text", ability_desc if ability_desc != "" else tr(LocalizationKeys.UI_CARD_ABILITY_DEFAULT_DESC)))
	var resolved_icon := String(art_overrides.get(&"custom_icon_text", ability_symbol))
	title_label.text = resolved_title
	icon_label.text = resolved_icon
	desc_label.text = resolved_desc
	tooltip_text = tr(LocalizationKeys.UI_CARD_ABILITY_TOOLTIP_FMT) % [resolved_title, resolved_desc]
	_update_style()

func _update_style() -> void:
	if bg_panel == null:
		return
	var border_color: Color = ThemeStyles.COLOR_GOLD_ACCENT
	var border_width: int = 1
	if is_selected:
		border_color = ThemeStyles.COLOR_HIGHLIGHT_SELECT
		border_width = 3
		
	# 浅金紫调纸底
	var sb := ThemeStyles.create_card_base_style(ThemeStyles.COLOR_PAPER_WARM, border_color, ThemeStyles.RADIUS_MD)
	sb.set_border_width_all(border_width)
	if is_selected:
		sb.shadow_color = ThemeStyles.COLOR_ABILITY_SELECT_SHADOW
		sb.shadow_size = 8
	elif suppress_aura_glow and is_stacked_bottom:
		sb.shadow_size = 0
		sb.shadow_color = ThemeStyles.COLOR_TRANSPARENT
		sb.set_expand_margin_all(0)
	elif suppress_aura_glow:
		sb.shadow_color = ThemeStyles.COLOR_SHADOW_CARD_STRONG
		sb.shadow_size = 2
		sb.shadow_offset = Vector2(0, 2)
		sb.set_expand_margin_all(0)
	bg_panel.add_theme_stylebox_override("panel", sb)
	_update_art_layers()

func _ensure_art_layers() -> void:
	if bg_panel == null:
		return
	bg_panel.clip_contents = true
	if _art_base_rect == null:
		_art_base_rect = TextureRect.new()
		_art_base_rect.name = "ArtAbilityBaseLayer"
		_art_base_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_base_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_base_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_art_base_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_art_base_rect.visible = false
		bg_panel.add_child(_art_base_rect)
	if _art_frame_rect == null:
		_art_frame_rect = TextureRect.new()
		_art_frame_rect.name = "ArtAbilityFrameLayer"
		_art_frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_frame_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_frame_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_frame_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_art_frame_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg_panel.add_child(_art_frame_rect)
	if _art_top_crest_lbl == null:
		_art_top_crest_lbl = Label.new()
		_art_top_crest_lbl.name = "ArtTopCrestLabel"
		_art_top_crest_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_top_crest_lbl.text = "✦"
		_art_top_crest_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_art_top_crest_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_art_top_crest_lbl.anchor_left = 0.5
		_art_top_crest_lbl.anchor_top = 0.072
		_art_top_crest_lbl.anchor_right = 0.5
		_art_top_crest_lbl.anchor_bottom = 0.072
		_art_top_crest_lbl.offset_left = -10.0
		_art_top_crest_lbl.offset_top = -10.0
		_art_top_crest_lbl.offset_right = 10.0
		_art_top_crest_lbl.offset_bottom = 10.0
		_art_top_crest_lbl.add_theme_font_override("font", ThemeStyles.get_serif_font_display())
		_art_top_crest_lbl.add_theme_font_size_override("font_size", 11)
		_art_top_crest_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_MINERAL_PURPLE)
		_art_top_crest_lbl.visible = false
		_art_frame_rect.add_child(_art_top_crest_lbl)
	if _art_illust_rect == null and icon_label != null and icon_label.get_parent() != null:
		_art_illust_rect = TextureRect.new()
		_art_illust_rect.name = "ArtAbilityIllustLayer"
		_art_illust_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_illust_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_illust_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_illust_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_art_illust_rect.custom_minimum_size = Vector2(68, 68)
		_art_illust_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_art_illust_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_label.get_parent().add_child(_art_illust_rect)
	if _art_icon_rect == null and icon_label != null and icon_label.get_parent() != null:
		_art_icon_rect = TextureRect.new()
		_art_icon_rect.name = "ArtAbilityIconLayer"
		_art_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_art_icon_rect.custom_minimum_size = Vector2(28, 28)
		_art_icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_art_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_art_icon_rect.visible = false
		icon_label.get_parent().add_child(_art_icon_rect)
	if _art_select_rect == null:
		_art_select_rect = Control.new()
		_art_select_rect.name = "ArtSelectVfxLayer"
		_art_select_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_select_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_select_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_art_select_rect.offset_left = -16.0
		_art_select_rect.offset_top = -16.0
		_art_select_rect.offset_right = 16.0
		_art_select_rect.offset_bottom = 16.0
		_art_select_rect.visible = false
		_art_select_rect.draw.connect(_on_art_select_draw)
		add_child(_art_select_rect)
	if _art_back_rect == null:
		_art_back_rect = TextureRect.new()
		_art_back_rect.name = "ArtBackLayer"
		_art_back_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_back_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_back_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_art_back_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_art_back_rect.visible = false
		add_child(_art_back_rect)

func _update_art_layers() -> void:
	_ensure_art_layers()
	var margin_node := get_node_or_null("Margin") as Control
	if _art_back_rect != null:
		if is_face_down:
			var back_tex: Texture2D = art_overrides.get(&"back_tex", null) as Texture2D
			if back_tex == null:
				back_tex = ArtCatalog.get_card_back_texture()
			_art_back_rect.texture = back_tex
			_art_back_rect.visible = back_tex != null
			if _art_select_rect != null:
				_art_select_rect.visible = false
			if margin_node != null:
				margin_node.visible = false
			return
		else:
			_art_back_rect.visible = false
			if margin_node != null:
				margin_node.visible = true

	if _art_base_rect != null:
		var base_tex: Texture2D = art_overrides.get(&"base_tex", null) as Texture2D
		_art_base_rect.texture = base_tex
		_art_base_rect.visible = base_tex != null
		_art_base_rect.modulate = art_overrides.get(&"base_modulate", Color(1, 1, 1, 0.9))

	if _art_frame_rect != null:
		var frame_tex: Texture2D = art_overrides.get(&"frame_tex", null) as Texture2D if art_overrides.has(&"frame_tex") else ArtCatalog.get_ability_frame_texture()
		_art_frame_rect.texture = frame_tex
		_art_frame_rect.visible = frame_tex != null
		_art_frame_rect.modulate = art_overrides.get(&"frame_modulate", Color.WHITE)
	if _art_top_crest_lbl != null:
		_art_top_crest_lbl.visible = (_art_frame_rect != null and _art_frame_rect.visible)

	var illust_tex: Texture2D = art_overrides.get(&"illust_tex", null) as Texture2D if art_overrides.has(&"illust_tex") else ArtCatalog.get_ability_illustration_texture(_ability_id)
	if _art_illust_rect != null:
		_art_illust_rect.texture = illust_tex
		_art_illust_rect.visible = illust_tex != null
		_art_illust_rect.modulate = art_overrides.get(&"illust_modulate", Color.WHITE)

	var icon_tex: Texture2D = art_overrides.get(&"icon_tex", null) as Texture2D
	if _art_icon_rect != null:
		_art_icon_rect.texture = icon_tex
		_art_icon_rect.visible = icon_tex != null and illust_tex == null

	if icon_label != null:
		icon_label.visible = (illust_tex == null and icon_tex == null)

	if _art_select_rect != null:
		if is_selected:
			var sel_tex := ArtCatalog.load_texture(ArtCatalog.PATH_VFX_CARD_SELECT)
			_art_select_tex = sel_tex
			_art_select_rect.visible = sel_tex != null
			_art_select_rect.queue_redraw()
		else:
			_art_select_rect.visible = false

func _on_art_select_draw() -> void:
	if _art_select_rect == null or _art_select_tex == null:
		return
	ArtCatalog.draw_card_select_vfx(_art_select_rect, _art_select_tex, _art_select_rect.size, 16.0)

func _on_mouse_entered() -> void:
	if not is_interactive or not enable_hover_lift or is_selected:
		return
	var p := get_parent()
	if p is FlowContainer or p is GridContainer:
		return
	z_index = 10
	hover_tween = CardAnimator.animate_card_lift(self, base_pos_y - 10.0, Vector2(1.03, 1.03), _tween_group, 0.20, Vector2(0.22, 1.24), Vector2(0.36, 1.0))

func _on_mouse_exited() -> void:
	if not is_interactive or not enable_hover_lift or is_selected:
		return
	var p := get_parent()
	if p is FlowContainer or p is GridContainer:
		return
	z_index = 0
	hover_tween = CardAnimator.animate_card_lift(self, base_pos_y, Vector2.ONE, _tween_group, 0.18, Vector2(0.25, 1.10), Vector2(0.45, 1.0))

func _on_gui_input(event: InputEvent) -> void:
	if not is_interactive:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		card_clicked.emit(self)
