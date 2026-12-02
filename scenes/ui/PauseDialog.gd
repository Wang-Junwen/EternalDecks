# 局内暂停与战术设置弹窗 (纯代码自绘石板古金质感，支持安全返回关卡选择，OPT-007)
class_name PauseDialog
extends Control

signal resume_requested()
signal restart_requested()
signal return_to_stage_select_requested()

@onready var panel: Panel = $CenterContainer/Panel
@onready var title_label: Label = $CenterContainer/Panel/Margin/VBox/TitleLabel
@onready var resume_btn: Button = $CenterContainer/Panel/Margin/VBox/ResumeButton
@onready var restart_btn: Button = $CenterContainer/Panel/Margin/VBox/RestartButton
@onready var exit_btn: Button = $CenterContainer/Panel/Margin/VBox/ExitButton
var _tween_group: TweenGroup = TweenGroup.new()

func _exit_tree() -> void:
	_tween_group.kill_all()

func _init() -> void:
	visible = false

func _ensure_nodes() -> void:
	if panel == null:
		panel = $CenterContainer/Panel
		title_label = $CenterContainer/Panel/Margin/VBox/TitleLabel
		resume_btn = $CenterContainer/Panel/Margin/VBox/ResumeButton
		restart_btn = $CenterContainer/Panel/Margin/VBox/RestartButton
		exit_btn = $CenterContainer/Panel/Margin/VBox/ExitButton

func _ready() -> void:
	visible = false
	_ensure_nodes()
	_init_styles()
	
	if resume_btn and not resume_btn.pressed.is_connected(_on_resume_pressed):
		resume_btn.pressed.connect(_on_resume_pressed)
	if restart_btn and not restart_btn.pressed.is_connected(_on_restart_pressed):
		restart_btn.pressed.connect(_on_restart_pressed)
	if exit_btn and not exit_btn.pressed.is_connected(_on_exit_pressed):
		exit_btn.pressed.connect(_on_exit_pressed)

func resume() -> void:
	_on_resume_pressed()

func restart() -> void:
	_on_restart_pressed()

func return_to_stage_select() -> void:
	_on_exit_pressed()

func _init_styles() -> void:
	var backdrop := get_node_or_null("DimBackdrop") as ColorRect
	if backdrop:
		backdrop.color = ThemeStyles.COLOR_SURFACE_OVERLAY
	if panel == null:
		return
	var sb := ThemeStyles.make_flat_style(
		ThemeStyles.COLOR_SURFACE_OBSIDIAN,
		ThemeStyles.COLOR_GOLD_ACCENT,
		ThemeStyles.RADIUS_XL,
		2
	)
	sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL
	sb.shadow_size = 14
	panel.add_theme_stylebox_override("panel", sb)
	
	ThemeStyles.apply_button_theme(resume_btn)
	ThemeStyles.apply_button_theme(restart_btn)
	ThemeStyles.apply_button_theme(exit_btn)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if visible:
			_on_resume_pressed()
		else:
			open_dialog()
		get_viewport().set_input_as_handled()

func open_dialog() -> void:
	visible = true
	if _tween_group.is_reduce_motion() or not is_inside_tree():
		modulate.a = 1.0
	else:
		modulate.a = 0.0
		var tw := _tween_group.create_tween(self, &"fade")
		if tw != null:
			tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(self, "modulate:a", 1.0, 0.15)

func _on_resume_pressed() -> void:
	visible = false
	resume_requested.emit()

func _on_restart_pressed() -> void:
	visible = false
	restart_requested.emit()

func _on_exit_pressed() -> void:
	visible = false
	return_to_stage_select_requested.emit()
