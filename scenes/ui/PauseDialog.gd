class_name PauseDialog
extends Control

## 局内暂停与战术设置弹窗

signal resume_requested()
signal restart_requested()
signal return_to_stage_select_requested()

@onready var resume_btn: Button = $Panel/VBoxContainer/ResumeButton
@onready var restart_btn: Button = $Panel/VBoxContainer/RestartButton
@onready var exit_btn: Button = $Panel/VBoxContainer/ExitButton

func _init() -> void:
	visible = false

func _ready() -> void:
	visible = false
	if resume_btn:
		resume_btn.pressed.connect(_on_resume_pressed)
	if restart_btn:
		restart_btn.pressed.connect(_on_restart_pressed)
	if exit_btn:
		exit_btn.pressed.connect(_on_exit_pressed)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if visible:
			_on_resume_pressed()
		else:
			open_dialog()

func open_dialog() -> void:
	visible = true

func _on_resume_pressed() -> void:
	visible = false
	resume_requested.emit()

func _on_restart_pressed() -> void:
	visible = false
	restart_requested.emit()

func _on_exit_pressed() -> void:
	visible = false
	return_to_stage_select_requested.emit()
