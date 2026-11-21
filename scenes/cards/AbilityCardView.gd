# 稀有能力卡牌视图组件 (浅金紫调底，大徽标与自动换行说明)
class_name AbilityCardView
extends Control

signal card_clicked(card_view: AbilityCardView)

@export var card_instance_id: int = 0
@export var ability_title: String = "稀有能力"
@export var ability_desc: String = "打出时产生强力共鸣效果。"
@export var ability_symbol: String = "✦"

var is_selected: bool = false
var is_interactive: bool = true
var base_pos_y: float = 0.0
var hover_tween: Tween

@onready var bg_panel: Panel = $BgPanel
@onready var title_label: Label = $Margin/Content/TitleBar/TitleLabel
@onready var icon_label: Label = $Margin/Content/IconBox/IconLabel
@onready var desc_label: Label = $Margin/Content/DescBox/DescLabel

func _ready() -> void:
	custom_minimum_size = ThemeStyles.CARD_SIZE_NORMAL
	size = ThemeStyles.CARD_SIZE_NORMAL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	gui_input.connect(_on_gui_input)
	
	_update_view()

func setup_from_instance(card: CardInstance) -> void:
	if card == null or card.definition == null:
		return
	card_instance_id = card.instance_id
	var def := card.definition
	
	if def.ability_id == &"ABILITY_REFRESH_HEART":
		ability_title = "涌潮之泉"
		ability_symbol = "♥"
		ability_desc = "打出时恢复 1 颗已消耗的心心"
	elif def.card_type == CardDefinition.CardType.DUAL_COLOR:
		ability_title = "双生辉映"
		ability_symbol = "▲◆"
		ability_desc = "数值 %d 的红蓝双色共鸣牌" % def.number_value
	else:
		ability_title = "秘技卡"
		ability_symbol = "★"
		ability_desc = def.description if def.description != "" else "稀有奥术加护"
		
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

func _update_view() -> void:
	if not is_inside_tree() or bg_panel == null:
		return
	title_label.text = ability_title
	icon_label.text = ability_symbol
	desc_label.text = ability_desc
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
	var paper_color := Color("#f5f0e6")
	var sb := ThemeStyles.create_card_base_style(paper_color, border_color, 6)
	sb.set_border_width_all(border_width)
	if is_selected:
		sb.shadow_color = Color(1.0, 0.82, 0.4, 0.7)
		sb.shadow_size = 8
	bg_panel.add_theme_stylebox_override("panel", sb)

func _on_mouse_entered() -> void:
	if not is_interactive:
		return
	if hover_tween and hover_tween.is_valid():
		hover_tween.kill()
	hover_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hover_tween.tween_property(self, "position:y", base_pos_y - 10.0, 0.12)

func _on_mouse_exited() -> void:
	if not is_interactive:
		return
	if hover_tween and hover_tween.is_valid():
		hover_tween.kill()
	hover_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hover_tween.tween_property(self, "position:y", base_pos_y, 0.12)

func _on_gui_input(event: InputEvent) -> void:
	if not is_interactive:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		card_clicked.emit(self)
