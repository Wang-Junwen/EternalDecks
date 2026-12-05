# 战场弃牌区与能力卡生效插槽 (继承 PanelContainer，支持高亮光晕脉冲、点击检视与原生拖拽接收, Task #76 / #91)
class_name VortexSlot
extends PanelContainer

signal slot_clicked(card_id: int)
signal inspect_requested()

@export var is_legal: bool = false

var pulse_tween: Tween
var style_normal: StyleBoxFlat
var style_legal: StyleBoxFlat
var _tween_group: TweenGroup = TweenGroup.new()
var _well_rect: TextureRect = null
var _stack_container: Control = null
var _stacked_card_ids: Array[int] = []

func _exit_tree() -> void:
	_tween_group.kill_all()
	pulse_tween = null
	_clear_stacked_cards()

@onready var vortex_slot_label: Label = get_node_or_null("VortexSlotLabel")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	if custom_minimum_size.y < 184.0 or custom_minimum_size.x < 270.0:
		custom_minimum_size = Vector2(maxf(custom_minimum_size.x, 270.0), maxf(custom_minimum_size.y, 184.0))
	pivot_offset = size * 0.5
	
	_setup_styles()
	_setup_vortex_well_art()
	_ensure_stack_container()
	_update_style()
	gui_input.connect(_on_gui_input)

func _setup_vortex_well_art() -> void:
	if _well_rect != null:
		return
	var existing := get_node_or_null("ArtVortexWellBg") as TextureRect
	if existing != null:
		_well_rect = existing
		return
	var tex := ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_VORTEX_WELL)
	if tex == null:
		return
	_well_rect = TextureRect.new()
	_well_rect.name = "ArtVortexWellBg"
	_well_rect.texture = tex
	_well_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_well_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_well_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_well_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_well_rect.modulate = Color(1, 1, 1, 0.90)
	_well_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_well_rect.offset_top = 4.0
	_well_rect.offset_bottom = -22.0
	add_child(_well_rect)
	move_child(_well_rect, 0)

func _ensure_stack_container() -> void:
	if _stack_container != null and is_instance_valid(_stack_container):
		return
	_stack_container = Control.new()
	_stack_container.name = "VortexStackContainer"
	_stack_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stack_container.offset_top = 4.0
	_stack_container.offset_bottom = -22.0
	_stack_container.resized.connect(_layout_stacked_cards)
	add_child(_stack_container)
	if vortex_slot_label != null and vortex_slot_label.get_parent() == self:
		move_child(_stack_container, vortex_slot_label.get_index())

func _clear_stacked_cards() -> void:
	_stacked_card_ids.clear()
	if _stack_container == null or not is_instance_valid(_stack_container):
		return
	for child in _stack_container.get_children():
		_stack_container.remove_child(child)
		child.free()

func refresh_vortex_cards(state: GameState) -> void:
	_ensure_stack_container()
	if state == null or _stack_container == null:
		return
	var total := state.vortex_cards.size()
	var start_idx := maxi(0, total - 4)
	var top_ids: Array[int] = []
	for i in range(start_idx, total):
		top_ids.append(state.vortex_cards[i])
	if top_ids == _stacked_card_ids:
		_layout_stacked_cards()
		return
	_clear_stacked_cards()
	_stacked_card_ids = top_ids.duplicate()
	if top_ids.is_empty():
		return

	for cid in top_ids:
		var card: CardInstance = state.get_card(cid)
		if card == null:
			continue
		var cv := CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.DIALOG_PREVIEW)
		if cv == null:
			continue
		if cv.has_method("set_interactive"):
			cv.set_interactive(false)
		_set_mouse_filter_ignore_recursive(cv)
		_stack_container.add_child(cv)
	_layout_stacked_cards()

# 将弃牌堆卡牌横置并严格居中对齐漩涡中心
func _layout_stacked_cards() -> void:
	if _stack_container == null or not is_instance_valid(_stack_container):
		return
	var count := _stack_container.get_child_count()
	if count <= 0:
		return

	const CARD_SCALE := 1.0
	const STEP := Vector2(10.0, -3.0)
	var container_size := _stack_container.size
	if container_size.x <= 10.0 or container_size.y <= 10.0:
		var slot_w := size.x if size.x > 10.0 else maxf(custom_minimum_size.x, 270.0)
		var slot_h := size.y if size.y > 10.0 else maxf(custom_minimum_size.y, 184.0)
		container_size = Vector2(slot_w, maxf(slot_h - 26.0, 150.0))
	var center := container_size * 0.5
	var base_offset := -STEP * float(count - 1) * 0.5

	for idx in range(count):
		var cv := _stack_container.get_child(idx) as Control
		if cv == null or not is_instance_valid(cv):
			continue
		var card_sz := cv.custom_minimum_size if cv.custom_minimum_size.x > 0.0 else ThemeStyles.CARD_SIZE_NORMAL
		cv.size = card_sz
		cv.pivot_offset = card_sz * 0.5
		cv.rotation_degrees = -90.0
		cv.scale = Vector2(CARD_SCALE, CARD_SCALE)
		cv.position = center - card_sz * 0.5 + base_offset + STEP * float(idx)

func _set_mouse_filter_ignore_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in node.get_children():
		_set_mouse_filter_ignore_recursive(ch)

func _setup_styles() -> void:
	style_normal = ThemeStyles.make_flat_style(Color(0.04, 0.05, 0.09, 0.55), ThemeStyles.COLOR_VORTEX_BORDER, ThemeStyles.RADIUS_LG, 1)
	
	style_legal = ThemeStyles.make_flat_style(ThemeStyles.COLOR_VORTEX_LEGAL_BG, ThemeStyles.COLOR_VORTEX_LEGAL_BORDER, ThemeStyles.RADIUS_LG, 2)
	style_legal.shadow_color = ThemeStyles.COLOR_VORTEX_LEGAL_SHADOW
	style_legal.shadow_size = 8

func set_legal(legal: bool) -> void:
	if is_legal == legal:
		return
	is_legal = legal
	_update_style()

func _update_style() -> void:
	_tween_group.kill_tag(&"pulse")
	pulse_tween = null
		
	if is_legal:
		add_theme_stylebox_override("panel", style_legal)
		modulate = ThemeStyles.COLOR_PULSE_VORTEX
		if is_inside_tree() and not _tween_group.is_reduce_motion():
			pulse_tween = _tween_group.create_tween(self, &"pulse")
			if pulse_tween != null:
				pulse_tween.set_loops()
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
		if not _tween_group.is_reduce_motion() and is_inside_tree():
			scale = Vector2(0.96, 0.96)
			var tw := _tween_group.create_tween(self, &"press_scale")
			if tw != null:
				tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				tw.tween_property(self, "scale", Vector2.ONE, 0.15)
		else:
			scale = Vector2.ONE
		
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
		if not _tween_group.is_reduce_motion() and is_inside_tree():
			scale = Vector2(1.06, 1.06)
			var drop_tween := _tween_group.create_tween(self, &"drop_scale")
			if drop_tween != null:
				drop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				drop_tween.tween_property(self, "scale", Vector2.ONE, 0.16)
		else:
			scale = Vector2.ONE
		slot_clicked.emit(card_id)
