class_name TitleScreen
extends Control

## 《永恒牌》主菜单与模式选择界面 (Title & Mode Select)

signal mode_selected(mode: SceneRouter.GameMode)
signal handbook_opened()
signal exit_game_requested()

@onready var solo_btn: Button = $VBoxContainer/SoloButton
@onready var passplay_btn: Button = $VBoxContainer/PassPlayButton
@onready var handbook_btn: Button = $VBoxContainer/HandbookButton
@onready var exit_btn: Button = $VBoxContainer/ExitButton

var router: SceneRouter = null

func _ready() -> void:
	if router == null:
		router = SceneRouter.new()
	if solo_btn:
		solo_btn.pressed.connect(_on_solo_pressed)
	if passplay_btn:
		passplay_btn.pressed.connect(_on_passplay_pressed)
	if handbook_btn:
		handbook_btn.pressed.connect(_on_handbook_pressed)
	if exit_btn:
		exit_btn.pressed.connect(_on_exit_pressed)

func _on_solo_pressed() -> void:
	router.set_mode(SceneRouter.GameMode.SOLO_GOLEM)
	mode_selected.emit(SceneRouter.GameMode.SOLO_GOLEM)

func _on_passplay_pressed() -> void:
	router.set_mode(SceneRouter.GameMode.PASS_AND_PLAY)
	mode_selected.emit(SceneRouter.GameMode.PASS_AND_PLAY)

func _on_handbook_pressed() -> void:
	handbook_opened.emit()

func _on_exit_pressed() -> void:
	exit_game_requested.emit()
