# Pass-and-Play 本地多人防窥隐私交接遮罩屏 (纯代码自绘烫金图腾与暗灰羊皮纸质感遮罩)
class_name TurnHandoverOverlay
extends Control

signal handover_confirmed(seat_id: int)

@onready var title_label: Label = $CenterContainer/Panel/Margin/VBox/TitleLabel
@onready var prompt_label: Label = $CenterContainer/Panel/Margin/VBox/PromptLabel
@onready var hint_label: Label = $CenterContainer/Panel/Margin/VBox/HintLabel
@onready var click_label: Label = $CenterContainer/Panel/Margin/VBox/ClickLabel
@onready var panel: Panel = $CenterContainer/Panel

var target_seat_id: int = 0
var fade_tween: Tween
var pulse_tween: Tween

func _init() -> void:
	visible = false

func _ready() -> void:
	visible = false
	# 隐私交接遮罩双保险防御：显式置顶层级，防止棋盘组件穿透暗色遮罩
	z_index = 500
	mouse_filter = Control.MOUSE_FILTER_STOP
	_init_panel_style()

func _init_panel_style() -> void:
	if panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.10, 0.13, 0.98)
	sb.border_color = ThemeStyles.COLOR_GOLD_ACCENT
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.shadow_color = Color(0, 0, 0, 0.7)
	sb.shadow_size = 16
	panel.add_theme_stylebox_override("panel", sb)

func display_handover(next_seat_id: int, seat_name: String = "") -> void:
	target_seat_id = next_seat_id
	var display_name := seat_name if seat_name != "" else ("玩家 %d" % (target_seat_id + 1))
	
	if title_label:
		title_label.text = "✦ 回 合 隐 私 交 接 ✦"
		title_label.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
	if prompt_label:
		prompt_label.text = "请将设备交还给【%s】" % display_name
		prompt_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.6))
	if hint_label:
		hint_label.text = "请其他玩家暂时回避屏幕以保持纯粹的限制交流机制\n独享私密推演视野"
		hint_label.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
	if click_label:
		click_label.text = "[ 点击屏幕任意位置揭示私密手牌 ]"
		click_label.add_theme_color_override("font_color", Color(0.2, 0.9, 0.6))
		
	# 呼吸脉冲文字
	if pulse_tween and pulse_tween.is_valid():
		pulse_tween.kill()
	pulse_tween = create_tween().set_loops()
	pulse_tween.tween_property(click_label, "modulate:a", 0.4, 0.6)
	pulse_tween.tween_property(click_label, "modulate:a", 1.0, 0.6)
	
	# 平滑淡入
	modulate.a = 0.0
	visible = true
	if fade_tween and fade_tween.is_valid():
		fade_tween.kill()
	fade_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade_tween.tween_property(self, "modulate:a", 1.0, 0.2)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_dismiss()

func _dismiss(animated: bool = true) -> void:
	if fade_tween and fade_tween.is_valid():
		fade_tween.kill()
	if animated and is_inside_tree():
		fade_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fade_tween.tween_property(self, "modulate:a", 0.0, 0.15)
		fade_tween.tween_callback(func():
			visible = false
			handover_confirmed.emit(target_seat_id)
		)
	else:
		visible = false
		modulate.a = 0.0
		handover_confirmed.emit(target_seat_id)

func _draw() -> void:
	# 绘制背景深色半透遮罩
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.04, 0.06, 0.85), true)
	
	# 在中央 Panel 上方绘制程序化烫金诸神几何徽章 (双重同心圆与四芒星)
	var center := size * 0.5
	var badge_center := center + Vector2(0, -140)
	var r := 32.0
	var gold := ThemeStyles.COLOR_GOLD_ACCENT
	
	draw_arc(badge_center, r, 0, TAU, 32, gold, 1.8, true)
	draw_arc(badge_center, r * 0.75, 0, TAU, 24, Color(gold.r, gold.g, gold.b, 0.5), 1.0, true)
	
	# 四芒星徽记
	var star_pts := PackedVector2Array([
		badge_center + Vector2(0, -r * 0.6),
		badge_center + Vector2(r * 0.2, -r * 0.2),
		badge_center + Vector2(r * 0.6, 0),
		badge_center + Vector2(r * 0.2, r * 0.2),
		badge_center + Vector2(0, r * 0.6),
		badge_center + Vector2(-r * 0.2, r * 0.2),
		badge_center + Vector2(-r * 0.6, 0),
		badge_center + Vector2(-r * 0.2, -r * 0.2),
	])
	draw_colored_polygon(star_pts, gold)
