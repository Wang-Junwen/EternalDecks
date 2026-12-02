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
var _tween_group: TweenGroup = TweenGroup.new()

func _exit_tree() -> void:
	_tween_group.kill_all()
	fade_tween = null
	pulse_tween = null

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
	var sb := ThemeStyles.make_flat_style(
		ThemeStyles.COLOR_SURFACE_OBSIDIAN,
		ThemeStyles.COLOR_GOLD_ACCENT,
		ThemeStyles.RADIUS_XL,
		2
	)
	sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL
	sb.shadow_size = 16
	panel.add_theme_stylebox_override("panel", sb)

func display_handover(next_seat_id: int, seat_name: String = "") -> void:
	target_seat_id = next_seat_id
	var display_name := seat_name if seat_name != "" else (tr(LocalizationKeys.UI_DIALOG_HANDOVER_PLAYER_FMT) % (target_seat_id + 1))
	
	if title_label:
		title_label.text = tr(LocalizationKeys.UI_DIALOG_HANDOVER_HEADER)
		title_label.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
	if prompt_label:
		prompt_label.text = tr(LocalizationKeys.UI_DIALOG_HANDOVER_TITLE_FMT) % display_name
		prompt_label.add_theme_color_override("font_color", ThemeStyles.COLOR_BTN_TEXT_HOVER)
	if hint_label:
		hint_label.text = tr(LocalizationKeys.UI_DIALOG_HANDOVER_SUBTITLE)
		hint_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
	if click_label:
		click_label.text = tr(LocalizationKeys.UI_DIALOG_HANDOVER_CONFIRM)
		click_label.add_theme_color_override("font_color", ThemeStyles.COLOR_STATUS_SUCCESS)
		
	# 呼吸脉冲文字
	_tween_group.kill_tag(&"pulse")
	pulse_tween = null
	if click_label:
		click_label.modulate.a = 1.0
		if is_inside_tree() and not _tween_group.is_reduce_motion():
			pulse_tween = _tween_group.create_tween(click_label, &"pulse")
			if pulse_tween != null:
				pulse_tween.set_loops()
				pulse_tween.tween_property(click_label, "modulate:a", 0.4, 0.6)
				pulse_tween.tween_property(click_label, "modulate:a", 1.0, 0.6)
	
	# 平滑淡入
	_tween_group.kill_tag(&"fade")
	fade_tween = null
	visible = true
	if _tween_group.is_reduce_motion() or not is_inside_tree():
		modulate.a = 1.0
	else:
		modulate.a = 0.0
		fade_tween = _tween_group.create_tween(self, &"fade")
		if fade_tween != null:
			fade_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			fade_tween.tween_property(self, "modulate:a", 1.0, 0.2)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_dismiss()

func _dismiss(animated: bool = true) -> void:
	_tween_group.kill_tag(&"fade")
	_tween_group.kill_tag(&"pulse")
	fade_tween = null
	pulse_tween = null
	if animated and is_inside_tree() and not _tween_group.is_reduce_motion():
		fade_tween = _tween_group.create_tween(self, &"fade")
		if fade_tween != null:
			fade_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			fade_tween.tween_property(self, "modulate:a", 0.0, 0.15)
			fade_tween.tween_callback(func():
				visible = false
				handover_confirmed.emit(target_seat_id)
			)
			return
	visible = false
	modulate.a = 0.0
	handover_confirmed.emit(target_seat_id)

func _draw() -> void:
	# 绘制背景深色半透遮罩
	draw_rect(Rect2(Vector2.ZERO, size), ThemeStyles.COLOR_SURFACE_OVERLAY, true)
	
	# 在中央 Panel 上方绘制程序化烫金诸神几何徽章 (双重同心圆与四芒星)
	var center := size * 0.5
	var badge_center := center + Vector2(0, -140)
	var r := 32.0
	var gold := ThemeStyles.COLOR_GOLD_ACCENT
	
	draw_arc(badge_center, r, 0, TAU, 32, gold, 1.8, true)
	draw_arc(badge_center, r * 0.75, 0, TAU, 24, Color(gold, 0.5), 1.0, true)
	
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
