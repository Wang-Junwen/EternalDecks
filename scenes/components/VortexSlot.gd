# 战场弃牌区与能力卡生效插槽 (继承 PanelContainer，支持高亮光晕脉冲、点击检视与原生拖拽接收, Task #76 / #91)
class_name VortexSlot
extends PanelContainer

signal slot_clicked(card_id: int)
signal inspect_requested()

@export var is_legal: bool = false

var pulse_tween: Tween
var style_normal: StyleBoxFlat
var style_legal: StyleBoxFlat

@onready var vortex_slot_label: Label = get_node_or_null("VortexSlotLabel")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(0, 44)
	pivot_offset = size * 0.5
	
	_setup_styles()
	_update_style()
	gui_input.connect(_on_gui_input)

func _setup_styles() -> void:
	style_normal = StyleBoxFlat.new()
	style_normal.bg_color = Color(0.12, 0.11, 0.18, 0.75)
	style_normal.border_color = Color(0.35, 0.28, 0.45, 0.8)
	style_normal.set_border_width_all(1)
	style_normal.set_corner_radius_all(6)
	
	style_legal = StyleBoxFlat.new()
	style_legal.bg_color = Color(0.24, 0.16, 0.32, 0.9)
	style_legal.border_color = Color(0.85, 0.45, 1.0, 1.0) # 紫金色微光高亮
	style_legal.set_border_width_all(2)
	style_legal.set_corner_radius_all(6)
	style_legal.shadow_color = Color(0.85, 0.45, 1.0, 0.45)
	style_legal.shadow_size = 6

func set_legal(legal: bool) -> void:
	if is_legal == legal:
		return
	is_legal = legal
	_update_style()

func _update_style() -> void:
	if pulse_tween and pulse_tween.is_valid():
		pulse_tween.kill()
		
	if is_legal:
		add_theme_stylebox_override("panel", style_legal)
		modulate = Color(1.2, 1.1, 1.3)
		pulse_tween = create_tween().set_loops()
		pulse_tween.tween_property(self, "modulate:a", 0.75, 0.6).set_trans(Tween.TRANS_SINE)
		pulse_tween.tween_property(self, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		add_theme_stylebox_override("panel", style_normal)
		modulate = Color.WHITE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		scale = Vector2(0.96, 0.96)
		var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "scale", Vector2.ONE, 0.15)
		
		if is_legal:
			slot_clicked.emit(-1)
		else:
			# Task #91: 常态下点击展开弃牌区检视视窗
			inspect_requested.emit()

# 原生拖放支持
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.get("type", "") == "card"):
		return false
	return is_legal

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if _can_drop_data(_at_position, data):
		var card_id: int = data.get("card_id", -1)
		scale = Vector2(1.06, 1.06)
		var drop_tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		drop_tween.tween_property(self, "scale", Vector2.ONE, 0.16)
		slot_clicked.emit(card_id)
