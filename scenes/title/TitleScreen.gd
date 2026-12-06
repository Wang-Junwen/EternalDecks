class_name TitleScreen
extends Control

## 《永恒牌》主菜单与模式选择界面 (Title & Mode Select)

signal mode_selected(mode: SceneRouter.GameMode)
signal run_config_selected(config: StageRunConfig)
signal handbook_opened()
signal settings_opened()
signal art_sandbox_opened()
signal exit_game_requested()

const PREFAB_PLAYER_COUNT_MODAL := preload("res://scenes/ui/PlayerCountModal.tscn")
const PREFAB_SETTINGS_DIALOG := preload("res://scenes/ui/SettingsDialog.tscn")

@onready var solo_btn: Button = $VBoxContainer/SoloButton
@onready var passplay_btn: Button = $VBoxContainer/PassPlayButton
@onready var handbook_btn: Button = $VBoxContainer/HandbookButton
@onready var settings_btn: Button = get_node_or_null("VBoxContainer/SettingsButton") as Button
@onready var exit_btn: Button = $VBoxContainer/ExitButton
@onready var art_sandbox_btn: Button = get_node_or_null("ArtSandboxButton") as Button

var router: SceneRouter = null
var current_run_config: StageRunConfig = null
var player_count_modal: PlayerCountModal = null
var settings_dialog: SettingsDialog = null

func _get_game_session() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/GameSession")
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameSession")
	return null

func _ready() -> void:
	var gs := _get_game_session()
	if gs == null and router == null:
		router = SceneRouter.new()
	if solo_btn:
		ThemeStyles.apply_button_theme(solo_btn)
		solo_btn.pressed.connect(_on_solo_pressed)
	if passplay_btn:
		ThemeStyles.apply_button_theme(passplay_btn)
		passplay_btn.pressed.connect(_on_passplay_pressed)
	if handbook_btn:
		ThemeStyles.apply_button_theme(handbook_btn)
		handbook_btn.pressed.connect(_on_handbook_pressed)
	if settings_btn:
		ThemeStyles.apply_button_theme(settings_btn)
		settings_btn.pressed.connect(_on_settings_pressed)
	if exit_btn:
		ThemeStyles.apply_button_theme(exit_btn)
		exit_btn.pressed.connect(_on_exit_pressed)
	if art_sandbox_btn:
		ThemeStyles.apply_button_theme(art_sandbox_btn)
		art_sandbox_btn.pressed.connect(_on_art_sandbox_pressed)
		
	_ensure_player_count_modal()

func _exit_tree() -> void:
	if player_count_modal != null and is_instance_valid(player_count_modal) and not player_count_modal.is_queued_for_deletion():
		player_count_modal.queue_free()
	player_count_modal = null
	if settings_dialog != null and is_instance_valid(settings_dialog) and not settings_dialog.is_queued_for_deletion():
		settings_dialog.queue_free()
	settings_dialog = null

func _ensure_player_count_modal() -> void:
	if player_count_modal == null or not is_instance_valid(player_count_modal):
		player_count_modal = get_node_or_null("PlayerCountModal") as PlayerCountModal
		if player_count_modal == null:
			player_count_modal = PREFAB_PLAYER_COUNT_MODAL.instantiate()
	if player_count_modal != null and is_instance_valid(player_count_modal):
		if is_inside_tree():
			UILayers.mount_to_layer(self, player_count_modal, UILayers.LAYER_MODAL)
		elif player_count_modal.get_parent() == null:
			add_child(player_count_modal)
		if not player_count_modal.player_count_selected.is_connected(_on_player_count_selected):
			player_count_modal.player_count_selected.connect(_on_player_count_selected)

func _on_solo_pressed() -> void:
	current_run_config = StageRunConfig.create_solo_golems()
	var gs := _get_game_session()
	if gs != null:
		gs.set_mode(gs.GameMode.SOLO_GOLEM)
		gs.set_run_config(current_run_config)
	elif router != null:
		router.set_mode(SceneRouter.GameMode.SOLO_GOLEM)
	run_config_selected.emit(current_run_config)
	mode_selected.emit(SceneRouter.GameMode.SOLO_GOLEM)

func _on_passplay_pressed() -> void:
	_ensure_player_count_modal()
	player_count_modal.open_dialog()

func _on_player_count_selected(count: int) -> void:
	current_run_config = StageRunConfig.create_multiplayer(count)
	var gs := _get_game_session()
	if gs != null:
		gs.set_mode(gs.GameMode.PASS_AND_PLAY)
		gs.set_run_config(current_run_config)
	elif router != null:
		router.set_mode(SceneRouter.GameMode.PASS_AND_PLAY)
	run_config_selected.emit(current_run_config)
	mode_selected.emit(SceneRouter.GameMode.PASS_AND_PLAY)

func _on_handbook_pressed() -> void:
	handbook_opened.emit()

func _on_settings_pressed() -> void:
	if not settings_opened.get_connections().is_empty():
		settings_opened.emit()
		return
	if settings_dialog == null or not is_instance_valid(settings_dialog):
		settings_dialog = PREFAB_SETTINGS_DIALOG.instantiate() as SettingsDialog
		if is_inside_tree():
			UILayers.mount_to_layer(self, settings_dialog, UILayers.LAYER_MODAL)
		else:
			add_child(settings_dialog)
	if settings_dialog != null:
		settings_dialog.open_dialog()

func _on_art_sandbox_pressed() -> void:
	art_sandbox_opened.emit()

func _on_exit_pressed() -> void:
	exit_game_requested.emit()
