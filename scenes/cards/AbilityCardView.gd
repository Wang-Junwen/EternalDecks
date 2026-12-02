# 稀有能力卡牌视图组件 (浅金紫调底，大徽标与自动换行说明)
class_name AbilityCardView
extends Control

const LocalizationKeys = preload("res://scripts/presentation/LocalizationKeys.gd")

signal card_clicked(card_view: AbilityCardView)

@export var card_instance_id: int = 0
@export var ability_title: String = ""
@export var ability_desc: String = ""
@export var ability_symbol: String = "✦"

var is_selected: bool = false
var is_interactive: bool = true
var base_pos_y: float = 0.0
var hover_tween: Tween
var _tween_group: TweenGroup = TweenGroup.new()
var suppress_aura_glow: bool = false
var is_stacked_bottom: bool = false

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
		title_label.add_theme_color_override("font_color", ThemeStyles.COLOR_SUIT_PURPLE)
	if icon_label:
		icon_label.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
	if desc_label:
		desc_label.add_theme_color_override("font_color", ThemeStyles.COLOR_INK_SOFT)
	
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
		
	_update_view()

func setup(p_id: int, p_title: String, p_symbol: String, p_desc: String) -> void:
	card_instance_id = p_id
	ability_title = p_title
	ability_symbol = p_symbol
	ability_desc = p_desc
	_update_view()

func set_selected(selected: bool) -> void:
	is_selected = selected
	_update_style()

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
	
	var preview := Control.new()
	preview.custom_minimum_size = size
	preview.size = size
	
	var preview_panel := Panel.new()
	preview_panel.size = size
	var sb := ThemeStyles.create_card_base_style(ThemeStyles.COLOR_PAPER_WARM, ThemeStyles.COLOR_GOLD_ACCENT, ThemeStyles.RADIUS_MD)
	sb.shadow_color = ThemeStyles.COLOR_SHADOW_CARD_STRONG
	sb.shadow_size = 12
	preview_panel.add_theme_stylebox_override("panel", sb)
	preview.add_child(preview_panel)
	
	var title_lbl := Label.new()
	title_lbl.text = "%s %s" % [ability_symbol, ability_title]
	title_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
	title_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.size = size
	preview.add_child(title_lbl)
	
	preview.modulate.a = 0.85
	# BUG-011: 使用透明无尺寸根容器包裹 preview，消除 Godot 4 引擎每帧将根节点位置覆盖归零的问题
	var drag_root := Control.new()
	drag_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_root.add_child(preview)
	preview.position = -size * 0.5
	set_drag_preview(drag_root)
	
	return {
		"type": "card",
		"card_id": card_instance_id,
		"view": self
	}

func _update_view() -> void:
	if not is_inside_tree() or bg_panel == null:
		return
	var resolved_title := ability_title if ability_title != "" else tr(LocalizationKeys.UI_CARD_ABILITY_DEFAULT_TITLE)
	var resolved_desc := ability_desc if ability_desc != "" else tr(LocalizationKeys.UI_CARD_ABILITY_DEFAULT_DESC)
	title_label.text = resolved_title
	icon_label.text = ability_symbol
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

func _on_mouse_entered() -> void:
	if not is_interactive:
		return
	if _tween_group.is_reduce_motion():
		_tween_group.kill_tag(&"hover")
		hover_tween = null
		position.y = base_pos_y - 10.0
		return
	hover_tween = _tween_group.create_tween(self, &"hover")
	if hover_tween != null:
		hover_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hover_tween.tween_property(self, "position:y", base_pos_y - 10.0, 0.12)

func _on_mouse_exited() -> void:
	if not is_interactive:
		return
	if _tween_group.is_reduce_motion():
		_tween_group.kill_tag(&"hover")
		hover_tween = null
		position.y = base_pos_y
		return
	hover_tween = _tween_group.create_tween(self, &"hover")
	if hover_tween != null:
		hover_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hover_tween.tween_property(self, "position:y", base_pos_y, 0.12)

func _on_gui_input(event: InputEvent) -> void:
	if not is_interactive:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		card_clicked.emit(self)
