# 魔像席位面板组件 (PRD Task #80: 帝皇金行动席位与定向翡翠脉冲传牌目标席位)
class_name PlayerSeatPanel
extends Control

const LocalizationKeys = preload("res://scripts/presentation/LocalizationKeys.gd")

signal seat_clicked(seat_id: int)

@export var seat_id: int = 0
@export var seat_name: String = "Golem A"
@export var deck_count: int = 3
@export var hand_count: int = 3
@export var is_active_turn: bool = false
@export var is_targetable: bool = false
var target_prompt_text: String = ""

var pulse_tween: Tween
var arrow_tween: Tween
var hover_tween: Tween
var _tween_group: TweenGroup = TweenGroup.new()

@onready var bg_panel: Panel = $BgPanel
@onready var name_label: Label = $Margin/VBox/NameLabel
@onready var turn_indicator: Label = $Margin/VBox/TurnIndicator
@onready var stats_label: Label = $Margin/VBox/StatsLabel

# PRD Task #80: 头部皇冠挂件与传牌动态指针组件
var crown_badge: Label = null
var target_pointer_arrow: Control = null
var arrow_label: Label = null

func _ready() -> void:
	if target_prompt_text == "":
		target_prompt_text = tr(LocalizationKeys.UI_SEAT_GIVE_POINTER)
	custom_minimum_size = Vector2(140, 85)
	size = Vector2(140, 85)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if name_label:
		name_label.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)
	if stats_label:
		stats_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
	
	_create_badge_and_arrow_nodes()
	
	gui_input.connect(_on_gui_input)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	
	_update_view()

func _create_badge_and_arrow_nodes() -> void:
	# 1. 顶部金色皇冠挂件 👑 【当前回合】
	if crown_badge == null:
		crown_badge = Label.new()
		crown_badge.name = "CrownBadge"
		crown_badge.text = tr(LocalizationKeys.UI_SEAT_ACTIVE_CROWN)
		crown_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		crown_badge.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
		crown_badge.add_theme_color_override("font_color", ThemeStyles.COLOR_ACTIVE_SEAT_GOLD) # #FFD700
		crown_badge.set_anchors_preset(Control.PRESET_TOP_WIDE)
		crown_badge.offset_top = -22.0
		crown_badge.offset_bottom = -2.0
		crown_badge.visible = false
		crown_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(crown_badge)
		
	# 2. 传牌目标动态光标组件 TargetPointerArrow
	if target_pointer_arrow == null:
		target_pointer_arrow = Control.new()
		target_pointer_arrow.name = "TargetPointerArrow"
		target_pointer_arrow.set_anchors_preset(Control.PRESET_TOP_WIDE)
		target_pointer_arrow.offset_top = -26.0
		target_pointer_arrow.offset_bottom = -2.0
		target_pointer_arrow.visible = false
		target_pointer_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		
		arrow_label = Label.new()
		arrow_label.name = "ArrowLabel"
		arrow_label.text = tr(LocalizationKeys.UI_SEAT_GIVE_POINTER)
		arrow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		arrow_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
		arrow_label.add_theme_color_override("font_color", ThemeStyles.COLOR_GIVE_TARGET_EMERALD) # #00FF88
		arrow_label.set_anchors_preset(Control.PRESET_FULL_RECT)
		arrow_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		target_pointer_arrow.add_child(arrow_label)
		
		add_child(target_pointer_arrow)

func setup(p_seat_id: int, p_name: String) -> void:
	seat_id = p_seat_id
	seat_name = p_name
	_update_view()

func update_data(p_hand: int, p_deck: int, p_is_turn: bool) -> void:
	hand_count = p_hand
	deck_count = p_deck
	is_active_turn = p_is_turn
	_update_view()

func set_targetable(targetable: bool, custom_prompt: String = "") -> void:
	is_targetable = targetable
	var default_give := tr(LocalizationKeys.UI_SEAT_GIVE_POINTER)
	target_prompt_text = (custom_prompt if custom_prompt != "" else default_give) if targetable else default_give
	if arrow_label:
		arrow_label.text = target_prompt_text
	_update_view()

func _is_mummy_target_prompt(prompt: String) -> bool:
	return prompt == tr(LocalizationKeys.UI_SEAT_MUMMY_POINTER) or prompt.contains("抽")

func _update_view() -> void:
	if not is_inside_tree() or name_label == null:
		return
	name_label.text = seat_name
	stats_label.text = tr(LocalizationKeys.UI_SEAT_STATS_FMT) % [hand_count, deck_count]
	var is_mummy_prompt: bool = is_targetable and _is_mummy_target_prompt(target_prompt_text)

	if is_active_turn and is_targetable:
		turn_indicator.text = tr(LocalizationKeys.UI_SEAT_TURN_MUMMY) if is_mummy_prompt else tr(LocalizationKeys.UI_SEAT_TURN_TARGET)
		turn_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_SEAT_MUMMY_BORDER)
	elif is_active_turn:
		turn_indicator.text = tr(LocalizationKeys.UI_SEAT_TURN_ACTIVE)
		turn_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_ACTIVE_SEAT_GOLD)
	elif is_targetable:
		if is_mummy_prompt:
			turn_indicator.text = tr(LocalizationKeys.UI_SEAT_ACTION_MUMMY)
			turn_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_SEAT_MUMMY_BORDER)
		else:
			turn_indicator.text = tr(LocalizationKeys.UI_SEAT_ACTION_GIVE)
			turn_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_GIVE_TARGET_EMERALD)
	else:
		turn_indicator.text = tr(LocalizationKeys.UI_SEAT_IDLE)
		turn_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_MUTED)
		
	_update_style()

func _exit_tree() -> void:
	_tween_group.kill_all()
	pulse_tween = null
	arrow_tween = null
	hover_tween = null

func _kill_tweens() -> void:
	_tween_group.kill_all()
	pulse_tween = null
	arrow_tween = null
	hover_tween = null

func _update_style() -> void:
	if bg_panel == null or not is_inside_tree():
		return
		
	_kill_tweens()
	
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(ThemeStyles.RADIUS_MD)
	
	# 控制头部挂件显示（当同时为当前行动席位与可选目标时，优先显示顶部目标指针避免叠字）
	if crown_badge:
		crown_badge.visible = is_active_turn and not is_targetable
	if target_pointer_arrow:
		target_pointer_arrow.visible = is_targetable
	if arrow_label:
		arrow_label.text = target_prompt_text
		var is_mummy_prompt: bool = _is_mummy_target_prompt(target_prompt_text)
		arrow_label.add_theme_color_override(
			"font_color",
			ThemeStyles.COLOR_SEAT_MUMMY_BORDER if is_mummy_prompt else ThemeStyles.COLOR_GIVE_TARGET_EMERALD
		)
		
	if is_targetable:
		var is_mummy_prompt: bool = _is_mummy_target_prompt(target_prompt_text)
		if is_mummy_prompt:
			# PRD #95: 木乃伊选库抽牌（琥珀金脉冲，含当前行动玩家自身！）
			sb.bg_color = ThemeStyles.COLOR_SEAT_MUMMY_BG if is_active_turn else ThemeStyles.COLOR_SEAT_MUMMY_BG_INACTIVE
			sb.border_color = ThemeStyles.COLOR_SEAT_MUMMY_BORDER
			sb.set_border_width_all(3)
			sb.shadow_color = ThemeStyles.COLOR_SEAT_MUMMY_SHADOW
			sb.shadow_size = 20
		else:
			# PRD Task #80: 定向翡翠绿 (Emerald Pulse)
			sb.bg_color = ThemeStyles.COLOR_SEAT_GIVE_BG
			sb.border_color = ThemeStyles.COLOR_GIVE_TARGET_EMERALD # #00FF88
			sb.set_border_width_all(3)
			sb.shadow_color = ThemeStyles.COLOR_SEAT_GIVE_SHADOW
			sb.shadow_size = 20
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		bg_panel.modulate.a = 1.0
		if target_pointer_arrow:
			target_pointer_arrow.position.y = -26.0

		if not _tween_group.is_reduce_motion():
			# 边框呼吸脉冲
			pulse_tween = _tween_group.create_tween(bg_panel, &"pulse")
			if pulse_tween != null:
				pulse_tween.set_loops()
				pulse_tween.tween_property(bg_panel, "modulate:a", 0.65, 0.35)
				pulse_tween.tween_property(bg_panel, "modulate:a", 1.0, 0.35)

			# 指针箭头上下跳动 (0.5s 周期)
			if target_pointer_arrow:
				arrow_tween = _tween_group.create_tween(target_pointer_arrow, &"arrow")
				if arrow_tween != null:
					arrow_tween.set_loops()
					arrow_tween.tween_property(target_pointer_arrow, "position:y", -32.0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
					arrow_tween.tween_property(target_pointer_arrow, "position:y", -26.0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
			
	elif is_active_turn:
		# PRD Task #80: 尊贵帝皇金 (Imperial Gold)
		sb.bg_color = ThemeStyles.COLOR_SEAT_ACTIVE_BG # 金色底衬微光
		sb.border_color = ThemeStyles.COLOR_ACTIVE_SEAT_GOLD # #FFD700 纯正亮金
		sb.set_border_width_all(3)
		sb.shadow_color = ThemeStyles.COLOR_SEAT_ACTIVE_SHADOW # 金色暖光外泛
		sb.shadow_size = 14
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		bg_panel.modulate.a = 1.0
			
	else:
		# 普通闲置态
		bg_panel.modulate.a = 1.0
		sb.bg_color = ThemeStyles.COLOR_SEAT_IDLE_BG
		sb.border_color = ThemeStyles.COLOR_SEAT_IDLE_BORDER
		sb.set_border_width_all(2)
		sb.shadow_color = ThemeStyles.COLOR_SHADOW_CARD
		sb.shadow_size = 3
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		scale = Vector2(1.0, 1.0)
		
	bg_panel.add_theme_stylebox_override("panel", sb)

func _on_mouse_entered() -> void:
	if is_targetable:
		if _tween_group.is_reduce_motion():
			_tween_group.kill_tag(&"hover")
			hover_tween = null
			scale = Vector2(1.02, 1.02)
		else:
			# PRD Task #80: 鼠标移入时席位微放大 1.03x，光标手势高亮
			hover_tween = _tween_group.create_tween(self, &"hover")
			if hover_tween != null:
				hover_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				hover_tween.tween_property(self, "scale", Vector2(1.03, 1.03), 0.1)
		if target_pointer_arrow:
			target_pointer_arrow.position.y = -22.0

func _on_mouse_exited() -> void:
	if is_targetable:
		if _tween_group.is_reduce_motion():
			_tween_group.kill_tag(&"hover")
			hover_tween = null
			scale = Vector2(1.0, 1.0)
		else:
			hover_tween = _tween_group.create_tween(self, &"hover")
			if hover_tween != null:
				hover_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				hover_tween.tween_property(self, "scale", Vector2(1.0, 1.0), 0.1)
		if target_pointer_arrow:
			target_pointer_arrow.position.y = -26.0

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		seat_clicked.emit(seat_id)
