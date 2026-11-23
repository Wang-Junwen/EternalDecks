# 卡牌插槽组件 (场域与生命之河插槽，支持合法放置高亮光晕脉冲、拖拽吸附与落牌容纳)
class_name CardSlot
extends Control

signal slot_clicked(row_index: int, slot_index: int, is_river: bool)

@export var row_index: int = -1
@export var slot_index: int = -1
@export var is_river: bool = false
@export var is_legal: bool = false

var current_card_view: Control = null
var current_card_id: int = -1
var pulse_tween: Tween
var is_drag_hovered: bool = false

@onready var bg_panel: Panel = $BgPanel
@onready var card_holder: CenterContainer = $CardHolder
@onready var guide_label: Label = $GuideLabel

func _ready() -> void:
	custom_minimum_size = ThemeStyles.CARD_SIZE_SLOT
	size = ThemeStyles.CARD_SIZE_SLOT
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pivot_offset = size * 0.5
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

# --- OPT-004: 原生拖放接收 (Drag & Drop Receiver) ---

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.get("type", "") == "card"):
		return false
	if is_occupied():
		return false
	if not is_legal:
		return false
	# 场地普通卡槽额外防御：能力卡严禁打入场地
	if not is_river:
		var cid: int = data.get("card_id", -1)
		var card: CardInstance = CardInstance.get_instance_by_id(cid)
		if card and card.definition:
			if card.definition.card_type != CardDefinition.CardType.NUMBER \
				and card.definition.card_type != CardDefinition.CardType.DUAL_COLOR \
				and not card.is_rare_wild():
				return false
	return true

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if _can_drop_data(_at_position, data):
		# 触发吸附落地与落牌信号
		scale = Vector2(1.08, 1.08)
		var drop_tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		drop_tween.tween_property(self, "scale", Vector2.ONE, 0.16)
		slot_clicked.emit(row_index, slot_index, is_river)

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_DRAG_BEGIN:
			pass
		NOTIFICATION_DRAG_END:
			if scale != Vector2.ONE:
				create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(self, "scale", Vector2.ONE, 0.12)

func set_card_view(card_view: Control, p_card_id: int = -1) -> void:
	clear_card_view()
	current_card_id = p_card_id
	if card_view != null and card_holder != null:
		current_card_view = card_view
		card_holder.add_child(card_view)
		card_view.scale = Vector2.ONE
		card_view.rotation = 0.0
		if card_view.has_method("set_interactive"):
			card_view.is_interactive = false
		scale = Vector2.ONE
		# 落入槽位瞬间播放微撞击反馈动画
		CardAnimator.animate_card_snap_to_slot(card_view, self, get_tree())
	_update_style()

func clear_card_view() -> void:
	current_card_id = -1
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
	else:
		guide_label.text = "空槽"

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
		
		# 亮青色光晕微光脉冲动效
		pulse_tween = create_tween().set_loops()
		pulse_tween.tween_property(bg_panel, "modulate:a", 0.65, 0.40)
		pulse_tween.tween_property(bg_panel, "modulate:a", 1.0, 0.40)
	else:
		bg_panel.modulate.a = 1.0
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		var sb := ThemeStyles.create_slot_style(false, occupied)
		bg_panel.add_theme_stylebox_override("panel", sb)

func _on_mouse_entered() -> void:
	if is_legal and not is_occupied():
		bg_panel.modulate = Color(1.2, 1.2, 1.2, 1.0)
		var t := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(self, "scale", Vector2(1.05, 1.05), 0.1)

func _on_mouse_exited() -> void:
	bg_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
	var t := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "scale", Vector2(1.0, 1.0), 0.1)

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		slot_clicked.emit(row_index, slot_index, is_river)
