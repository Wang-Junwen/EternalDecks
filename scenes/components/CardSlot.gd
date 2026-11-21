# 卡牌插槽组件 (场域与生命之河插槽，支持合法放置高亮光晕脉冲与落牌容纳)
class_name CardSlot
extends Control

signal slot_clicked(row_index: int, slot_index: int, is_river: bool)

@export var row_index: int = -1
@export var slot_index: int = -1
@export var is_river: bool = false
@export var is_legal: bool = false

var current_card_view: Control = null
var pulse_tween: Tween

@onready var bg_panel: Panel = $BgPanel
@onready var card_holder: CenterContainer = $CardHolder
@onready var guide_label: Label = $GuideLabel

func _ready() -> void:
	custom_minimum_size = ThemeStyles.CARD_SIZE_SLOT
	size = ThemeStyles.CARD_SIZE_SLOT
	mouse_filter = Control.MOUSE_FILTER_STOP
	
	gui_input.connect(_on_gui_input)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	
	_update_style()

func setup(p_row: int, p_slot: int, p_is_river: bool = false) -> void:
	row_index = p_row
	slot_index = p_slot
	is_river = p_is_river
	_update_guide_text()
	_update_style()

func set_legal(legal: bool) -> void:
	is_legal = legal
	_update_style()

func set_card_view(card_view: Control) -> void:
	clear_card_view()
	if card_view != null and card_holder != null:
		current_card_view = card_view
		card_holder.add_child(card_view)
		card_view.position = Vector2.ZERO
		if card_view.has_method("set_interactive"):
			card_view.is_interactive = false
	_update_style()

func clear_card_view() -> void:
	if card_holder == null:
		return
	if current_card_view != null:
		if current_card_view.get_parent() == card_holder:
			card_holder.remove_child(current_card_view)
		current_card_view = null
	for child in card_holder.get_children():
		child.queue_free()
	_update_style()

func is_occupied() -> bool:
	if card_holder == null:
		return false
	return current_card_view != null or card_holder.get_child_count() > 0

func _update_guide_text() -> void:
	if guide_label == null:
		return
	if is_river:
		guide_label.text = "河 #%d" % (slot_index + 1)
	elif row_index == 0:
		guide_label.text = "山 ▲%d" % (slot_index + 1)
	elif row_index == 1:
		guide_label.text = "洞 ▼%d" % (slot_index + 1)
	elif row_index == 2:
		guide_label.text = "营 ≠%d" % (slot_index + 1)
	else:
		guide_label.text = ""

func _update_style() -> void:
	if not is_inside_tree() or bg_panel == null:
		return
		
	if pulse_tween and pulse_tween.is_valid():
		pulse_tween.kill()
		
	var occupied := is_occupied()
	guide_label.visible = not occupied
	
	if is_legal and not occupied:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var sb := ThemeStyles.create_slot_style(true, false)
		bg_panel.add_theme_stylebox_override("panel", sb)
		
		# 亮青色光晕脉冲动效
		pulse_tween = create_tween().set_loops()
		pulse_tween.tween_property(bg_panel, "modulate:a", 0.6, 0.45)
		pulse_tween.tween_property(bg_panel, "modulate:a", 1.0, 0.45)
	else:
		bg_panel.modulate.a = 1.0
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		var sb := ThemeStyles.create_slot_style(false, occupied)
		bg_panel.add_theme_stylebox_override("panel", sb)

func _on_mouse_entered() -> void:
	if is_legal:
		bg_panel.modulate = Color(1.2, 1.2, 1.2, 1.0)

func _on_mouse_exited() -> void:
	bg_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		slot_clicked.emit(row_index, slot_index, is_river)
