# 魔像席位面板组件 (PRD Task #80: 帝皇金行动席位与定向翡翠脉冲传牌目标席位)
class_name PlayerSeatPanel
extends Control

signal seat_clicked(seat_id: int)

@export var seat_id: int = 0
@export var seat_name: String = "Golem A"
@export var deck_count: int = 3
@export var hand_count: int = 3
@export var is_active_turn: bool = false
@export var is_targetable: bool = false
var target_prompt_text: String = "▼ 点击传牌给TA"

var pulse_tween: Tween
var arrow_tween: Tween
var hover_tween: Tween

@onready var bg_panel: Panel = $BgPanel
@onready var name_label: Label = $Margin/VBox/NameLabel
@onready var turn_indicator: Label = $Margin/VBox/TurnIndicator
@onready var stats_label: Label = $Margin/VBox/StatsLabel

# PRD Task #80: 头部皇冠挂件与传牌动态指针组件
var crown_badge: Label = null
var target_pointer_arrow: Control = null
var arrow_label: Label = null

func _ready() -> void:
	custom_minimum_size = Vector2(140, 85)
	size = Vector2(140, 85)
	mouse_filter = Control.MOUSE_FILTER_STOP
	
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
		crown_badge.text = "👑 【当前回合】"
		crown_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		crown_badge.add_theme_font_size_override("font_size", 11)
		crown_badge.add_theme_color_override("font_color", Color(1.0, 0.84, 0.0, 1.0)) # #FFD700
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
		arrow_label.text = "▼ 点击传牌给TA"
		arrow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		arrow_label.add_theme_font_size_override("font_size", 11)
		arrow_label.add_theme_color_override("font_color", Color(0.0, 1.0, 0.53, 1.0)) # #00FF88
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

func set_targetable(targetable: bool, custom_prompt: String = "▼ 点击传牌给TA") -> void:
	is_targetable = targetable
	target_prompt_text = custom_prompt if targetable else "▼ 点击传牌给TA"
	if arrow_label:
		arrow_label.text = target_prompt_text
	_update_view()

func _update_view() -> void:
	if not is_inside_tree() or name_label == null:
		return
	name_label.text = seat_name
	stats_label.text = "手牌: %d  |  牌库: %d" % [hand_count, deck_count]
	var is_mummy_prompt: bool = is_targetable and target_prompt_text.contains("抽")

	if is_active_turn and is_targetable:
		turn_indicator.text = "▶ 掌权 · 点击抽牌 ◀" if is_mummy_prompt else "▶ 掌权 · 可选目标 ◀"
		turn_indicator.add_theme_color_override("font_color", Color(1.0, 0.84, 0.25))
	elif is_active_turn:
		turn_indicator.text = "▶ 掌权行动 ◀"
		turn_indicator.add_theme_color_override("font_color", Color(1.0, 0.84, 0.0))
	elif is_targetable:
		if is_mummy_prompt:
			turn_indicator.text = "【点击抽牌】"
			turn_indicator.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
		else:
			turn_indicator.text = "【点击传牌】"
			turn_indicator.add_theme_color_override("font_color", Color(0.0, 1.0, 0.53))
	else:
		turn_indicator.text = "待命中"
		turn_indicator.add_theme_color_override("font_color", Color(0.5, 0.55, 0.6))
		
	_update_style()

func _exit_tree() -> void:
	_kill_tweens()

func _kill_tweens() -> void:
	if pulse_tween and pulse_tween.is_valid():
		pulse_tween.kill()
		pulse_tween = null
	if arrow_tween and arrow_tween.is_valid():
		arrow_tween.kill()
		arrow_tween = null
	if hover_tween and hover_tween.is_valid():
		hover_tween.kill()
		hover_tween = null

func _update_style() -> void:
	if bg_panel == null or not is_inside_tree():
		return
		
	_kill_tweens()
	
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	
	# 控制头部挂件显示（当同时为当前行动席位与可选目标时，优先显示顶部目标指针避免叠字）
	if crown_badge:
		crown_badge.visible = is_active_turn and not is_targetable
	if target_pointer_arrow:
		target_pointer_arrow.visible = is_targetable
	if arrow_label:
		arrow_label.text = target_prompt_text
		var is_mummy_prompt: bool = target_prompt_text.contains("抽")
		arrow_label.add_theme_color_override(
			"font_color",
			Color(1.0, 0.85, 0.3, 1.0) if is_mummy_prompt else Color(0.0, 1.0, 0.53, 1.0)
		)
		
	if is_targetable:
		var is_mummy_prompt: bool = target_prompt_text.contains("抽")
		if is_mummy_prompt:
			# PRD #95: 木乃伊选库抽牌（琥珀金脉冲，含当前行动玩家自身！）
			sb.bg_color = Color(0.22, 0.17, 0.10, 0.96) if is_active_turn else Color(0.18, 0.14, 0.09, 0.95)
			sb.border_color = Color(1.0, 0.82, 0.25, 1.0)
			sb.set_border_width_all(3)
			sb.shadow_color = Color(1.0, 0.78, 0.2, 0.65)
			sb.shadow_size = 20
		else:
			# PRD Task #80: 定向翡翠绿 (Emerald Pulse)
			sb.bg_color = Color(0.08, 0.20, 0.16, 0.95)
			sb.border_color = ThemeStyles.COLOR_GIVE_TARGET_EMERALD # #00FF88
			sb.set_border_width_all(3)
			sb.shadow_color = Color(0.0, 1.0, 0.53, 0.6)
			sb.shadow_size = 20
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		
		# 边框呼吸脉冲
		pulse_tween = create_tween().set_loops()
		pulse_tween.tween_property(bg_panel, "modulate:a", 0.65, 0.35)
		pulse_tween.tween_property(bg_panel, "modulate:a", 1.0, 0.35)
		
		# 指针箭头上下跳动 (0.5s 周期)
		if target_pointer_arrow:
			target_pointer_arrow.position.y = -26.0
			arrow_tween = create_tween().set_loops()
			arrow_tween.tween_property(target_pointer_arrow, "position:y", -32.0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			arrow_tween.tween_property(target_pointer_arrow, "position:y", -26.0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
			
	elif is_active_turn:
		# PRD Task #80: 尊贵帝皇金 (Imperial Gold)
		sb.bg_color = Color(0.18, 0.16, 0.12, 0.98) # 金色底衬微光
		sb.border_color = ThemeStyles.COLOR_ACTIVE_SEAT_GOLD # #FFD700 纯正亮金
		sb.set_border_width_all(3)
		sb.shadow_color = Color(1.0, 0.75, 0.0, 0.6) # 金色暖光外泛
		sb.shadow_size = 14
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		bg_panel.modulate.a = 1.0
			
	else:
		# 普通闲置态
		bg_panel.modulate.a = 1.0
		sb.bg_color = Color(0.12, 0.14, 0.17, 0.85)
		sb.border_color = Color(0.25, 0.28, 0.35, 0.5)
		sb.set_border_width_all(2)
		sb.shadow_color = Color(0, 0, 0, 0.3)
		sb.shadow_size = 3
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		scale = Vector2(1.0, 1.0)
		
	bg_panel.add_theme_stylebox_override("panel", sb)

func _on_mouse_entered() -> void:
	if is_targetable:
		# PRD Task #80: 鼠标移入时席位微放大 1.03x，光标手势高亮
		if hover_tween and hover_tween.is_valid():
			hover_tween.kill()
		hover_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hover_tween.tween_property(self, "scale", Vector2(1.03, 1.03), 0.1)
		if target_pointer_arrow:
			target_pointer_arrow.position.y = -22.0

func _on_mouse_exited() -> void:
	if is_targetable:
		if hover_tween and hover_tween.is_valid():
			hover_tween.kill()
		hover_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hover_tween.tween_property(self, "scale", Vector2(1.0, 1.0), 0.1)
		if target_pointer_arrow:
			target_pointer_arrow.position.y = -26.0

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		seat_clicked.emit(seat_id)
