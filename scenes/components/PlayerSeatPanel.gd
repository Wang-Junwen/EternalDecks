# 魔像席位面板组件 (展示席位名称、手牌数、牌库数、激活高亮、支持传牌交互点击)
class_name PlayerSeatPanel
extends Control

signal seat_clicked(seat_id: int)

@export var seat_id: int = 0
@export var seat_name: String = "Golem A"
@export var deck_count: int = 3
@export var hand_count: int = 3
@export var is_active_turn: bool = false
@export var is_targetable: bool = false

var pulse_tween: Tween

@onready var bg_panel: Panel = $BgPanel
@onready var name_label: Label = $Margin/VBox/NameLabel
@onready var turn_indicator: Label = $Margin/VBox/TurnIndicator
@onready var stats_label: Label = $Margin/VBox/StatsLabel

func _ready() -> void:
	custom_minimum_size = Vector2(140, 85)
	size = Vector2(140, 85)
	mouse_filter = Control.MOUSE_FILTER_STOP
	
	gui_input.connect(_on_gui_input)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	
	_update_view()

func setup(p_seat_id: int, p_name: String) -> void:
	seat_id = p_seat_id
	seat_name = p_name
	_update_view()

func update_data(p_hand: int, p_deck: int, p_is_turn: bool) -> void:
	hand_count = p_hand
	deck_count = p_deck
	is_active_turn = p_is_turn
	_update_view()

func set_targetable(targetable: bool) -> void:
	is_targetable = targetable
	_update_style()

func _update_view() -> void:
	if not is_inside_tree() or name_label == null:
		return
	name_label.text = seat_name
	stats_label.text = "手牌: %d  |  牌库: %d" % [hand_count, deck_count]
	
	if is_active_turn:
		turn_indicator.text = "▶ 当前行动 ◀"
		turn_indicator.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	elif is_targetable:
		turn_indicator.text = "【点击传牌】"
		turn_indicator.add_theme_color_override("font_color", Color(0.2, 0.9, 0.6))
	else:
		turn_indicator.text = "待命中"
		turn_indicator.add_theme_color_override("font_color", Color(0.5, 0.55, 0.6))
		
	_update_style()

func _exit_tree() -> void:
	if pulse_tween and pulse_tween.is_valid():
		pulse_tween.kill()
		pulse_tween = null

func _update_style() -> void:
	if bg_panel == null or not is_inside_tree():
		return
		
	if pulse_tween and pulse_tween.is_valid():
		pulse_tween.kill()
		pulse_tween = null
		
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(2)
	
	if is_active_turn:
		sb.bg_color = Color(0.18, 0.20, 0.26, 0.95)
		sb.border_color = ThemeStyles.COLOR_HIGHLIGHT_SELECT
		sb.shadow_color = Color(1.0, 0.82, 0.4, 0.5)
		sb.shadow_size = 8
		mouse_default_cursor_shape = Control.CURSOR_ARROW
	elif is_targetable:
		sb.bg_color = Color(0.12, 0.22, 0.20, 0.95)
		sb.border_color = ThemeStyles.COLOR_HIGHLIGHT_LEGAL
		sb.shadow_color = Color(0.02, 0.84, 0.63, 0.5)
		sb.shadow_size = 6
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		
		# 传牌目标提示脉冲
		pulse_tween = create_tween().set_loops()
		pulse_tween.tween_property(bg_panel, "modulate:a", 0.7, 0.4)
		pulse_tween.tween_property(bg_panel, "modulate:a", 1.0, 0.4)
	else:
		bg_panel.modulate.a = 1.0
		sb.bg_color = Color(0.12, 0.14, 0.17, 0.85)
		sb.border_color = Color(0.25, 0.28, 0.35, 0.5)
		sb.shadow_color = Color(0, 0, 0, 0.3)
		sb.shadow_size = 3
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		
	bg_panel.add_theme_stylebox_override("panel", sb)

func _on_mouse_entered() -> void:
	if is_targetable:
		bg_panel.modulate = Color(1.2, 1.2, 1.2, 1.0)

func _on_mouse_exited() -> void:
	bg_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		seat_clicked.emit(seat_id)
