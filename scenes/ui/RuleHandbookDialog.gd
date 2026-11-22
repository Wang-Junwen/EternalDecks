class_name RuleHandbookDialog
extends Control

## 《永恒牌》诸神图鉴与规则手册弹窗 (Rule Handbook & Codex Dialog)
## 提供 Stage A 核心规则速查、三行地形约束、宝石配方与 12 诸神永恒者诅咒图鉴

signal closed()

@onready var close_btn: Button = $Panel/MarginContainer/VBoxContainer/Header/CloseButton
@onready var bottom_close_btn: Button = $Panel/MarginContainer/VBoxContainer/Footer/BottomCloseButton
@onready var tab_container: TabContainer = $Panel/MarginContainer/VBoxContainer/TabContainer

func _init() -> void:
	visible = false

func _ready() -> void:
	visible = false
	if close_btn:
		close_btn.pressed.connect(close_dialog)
	if bottom_close_btn:
		bottom_close_btn.pressed.connect(close_dialog)

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_dialog()
		get_viewport().set_input_as_handled()

## 打开规则手册
func open_dialog() -> void:
	visible = true

## 关闭规则手册
func close_dialog() -> void:
	visible = false
	closed.emit()
