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

func _exit_tree() -> void:
	_tween_group.kill_all()
	pulse_tween = null

@onready var vortex_slot_label: Label = get_node_or_null("VortexSlotLabel")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(0, 44)
	pivot_offset = size * 0.5
	
	_setup_styles()
	_setup_vortex_well_art()
	_update_style()
	gui_input.connect(_on_gui_input)

func _setup_vortex_well_art() -> void:
	if get_node_or_null("ArtVortexWellBg") != null:
		return
	var tex := ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_VORTEX_WELL)
	if tex == null:
		return
	var well := TextureRect.new()
	well.name = "ArtVortexWellBg"
	well.texture = tex
	well.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	well.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	well.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	well.modulate = Color(1, 1, 1, 0.42)
	well.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(well)
	move_child(well, 0)

func _setup_styles() -> void:
	style_normal = ThemeStyles.make_flat_style(ThemeStyles.COLOR_VORTEX_BG, ThemeStyles.COLOR_VORTEX_BORDER, ThemeStyles.RADIUS_MD, 1)
	
	style_legal = ThemeStyles.make_flat_style(ThemeStyles.COLOR_VORTEX_LEGAL_BG, ThemeStyles.COLOR_VORTEX_LEGAL_BORDER, ThemeStyles.RADIUS_MD, 2)
	style_legal.shadow_color = ThemeStyles.COLOR_VORTEX_LEGAL_SHADOW
	style_legal.shadow_size = 6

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
