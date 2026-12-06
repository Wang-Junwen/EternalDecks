# 局内暂停与战术设置弹窗 (纯代码自绘石板古金质感，支持安全返回关卡选择，OPT-007)
class_name PauseDialog
extends Control

signal resume_requested()
signal settings_requested()
signal restart_requested()
signal return_to_stage_select_requested()

const PREFAB_SETTINGS_DIALOG := preload("res://scenes/ui/SettingsDialog.tscn")

@onready var panel: Panel = $CenterContainer/Panel
@onready var title_label: Label = $CenterContainer/Panel/Margin/VBox/TitleLabel
@onready var resume_btn: Button = $CenterContainer/Panel/Margin/VBox/ResumeButton
@onready var settings_btn: Button = get_node_or_null("CenterContainer/Panel/Margin/VBox/SettingsButton") as Button
@onready var restart_btn: Button = $CenterContainer/Panel/Margin/VBox/RestartButton
@onready var exit_btn: Button = $CenterContainer/Panel/Margin/VBox/ExitButton
var _tween_group: TweenGroup = TweenGroup.new()
var _local_settings_dialog: SettingsDialog = null

func _exit_tree() -> void:
	_tween_group.kill_all()
	if _local_settings_dialog != null and is_instance_valid(_local_settings_dialog) and not _local_settings_dialog.is_queued_for_deletion():
		_local_settings_dialog.queue_free()
	_local_settings_dialog = null

func _init() -> void:
	visible = false

func _ensure_nodes() -> void:
	if panel == null:
		panel = $CenterContainer/Panel
		title_label = $CenterContainer/Panel/Margin/VBox/TitleLabel
		resume_btn = $CenterContainer/Panel/Margin/VBox/ResumeButton
		settings_btn = get_node_or_null("CenterContainer/Panel/Margin/VBox/SettingsButton") as Button
		restart_btn = $CenterContainer/Panel/Margin/VBox/RestartButton
		exit_btn = $CenterContainer/Panel/Margin/VBox/ExitButton

func _ready() -> void:
	visible = false
	_ensure_nodes()
	_init_styles()
	
	if resume_btn and not resume_btn.pressed.is_connected(_on_resume_pressed):
		resume_btn.pressed.connect(_on_resume_pressed)
	if settings_btn and not settings_btn.pressed.is_connected(_on_settings_pressed):
		settings_btn.pressed.connect(_on_settings_pressed)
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
	if settings_btn:
		ThemeStyles.apply_button_theme(settings_btn)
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
	ThemeStyles.play_ui_sfx(&"U-04")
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
	ThemeStyles.play_ui_sfx(&"U-05")
	resume_requested.emit()

func _on_settings_pressed() -> void:
	if not settings_requested.get_connections().is_empty():
		settings_requested.emit()
		return
	if _local_settings_dialog == null or not is_instance_valid(_local_settings_dialog):
		_local_settings_dialog = PREFAB_SETTINGS_DIALOG.instantiate() as SettingsDialog
		if is_inside_tree():
			UILayers.mount_to_layer(self, _local_settings_dialog, UILayers.LAYER_MODAL)
		else:
			add_child(_local_settings_dialog)
	if _local_settings_dialog != null:
		_local_settings_dialog.open_dialog()

func _on_restart_pressed() -> void:
	visible = false
	restart_requested.emit()

func _on_exit_pressed() -> void:
	visible = false
	return_to_stage_select_requested.emit()
