# 全局音频与系统设置弹窗（局内与局外通用，实时联动 SettingsService）
class_name SettingsDialog
extends Control

signal dialog_closed()

@onready var dim_backdrop: ColorRect = $DimBackdrop
@onready var panel: Panel = $CenterContainer/Panel

@onready var master_toggle: Button = $CenterContainer/Panel/Margin/VBox/MasterRow/MuteToggle
@onready var master_slider: HSlider = $CenterContainer/Panel/Margin/VBox/MasterRow/VolumeSlider
@onready var master_percent: Label = $CenterContainer/Panel/Margin/VBox/MasterRow/PercentLabel

@onready var bgm_toggle: Button = $CenterContainer/Panel/Margin/VBox/BgmRow/MuteToggle
@onready var bgm_slider: HSlider = $CenterContainer/Panel/Margin/VBox/BgmRow/VolumeSlider
@onready var bgm_percent: Label = $CenterContainer/Panel/Margin/VBox/BgmRow/PercentLabel

@onready var sfx_toggle: Button = $CenterContainer/Panel/Margin/VBox/SfxRow/MuteToggle
@onready var sfx_slider: HSlider = $CenterContainer/Panel/Margin/VBox/SfxRow/VolumeSlider
@onready var sfx_percent: Label = $CenterContainer/Panel/Margin/VBox/SfxRow/PercentLabel

@onready var reset_btn: Button = $CenterContainer/Panel/Margin/VBox/ActionsRow/ResetButton
@onready var close_btn: Button = $CenterContainer/Panel/Margin/VBox/ActionsRow/CloseButton

var _tween_group: TweenGroup = TweenGroup.new()
var _syncing_ui: bool = false

func _init() -> void:
	visible = false

func _exit_tree() -> void:
	_tween_group.kill_all()
	var sets := _get_settings_service()
	if sets != null and sets.has_signal("settings_changed") and sets.settings_changed.is_connected(_on_external_settings_changed):
		sets.settings_changed.disconnect(_on_external_settings_changed)

func _get_settings_service() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/SettingsService")
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("SettingsService")
	return null

func _ensure_nodes() -> void:
	if panel == null:
		dim_backdrop = get_node_or_null("DimBackdrop") as ColorRect
		panel = get_node_or_null("CenterContainer/Panel") as Panel
		master_toggle = get_node_or_null("CenterContainer/Panel/Margin/VBox/MasterRow/MuteToggle") as Button
		master_slider = get_node_or_null("CenterContainer/Panel/Margin/VBox/MasterRow/VolumeSlider") as HSlider
		master_percent = get_node_or_null("CenterContainer/Panel/Margin/VBox/MasterRow/PercentLabel") as Label
		bgm_toggle = get_node_or_null("CenterContainer/Panel/Margin/VBox/BgmRow/MuteToggle") as Button
		bgm_slider = get_node_or_null("CenterContainer/Panel/Margin/VBox/BgmRow/VolumeSlider") as HSlider
		bgm_percent = get_node_or_null("CenterContainer/Panel/Margin/VBox/BgmRow/PercentLabel") as Label
		sfx_toggle = get_node_or_null("CenterContainer/Panel/Margin/VBox/SfxRow/MuteToggle") as Button
		sfx_slider = get_node_or_null("CenterContainer/Panel/Margin/VBox/SfxRow/VolumeSlider") as HSlider
		sfx_percent = get_node_or_null("CenterContainer/Panel/Margin/VBox/SfxRow/PercentLabel") as Label
		reset_btn = get_node_or_null("CenterContainer/Panel/Margin/VBox/ActionsRow/ResetButton") as Button
		close_btn = get_node_or_null("CenterContainer/Panel/Margin/VBox/ActionsRow/CloseButton") as Button

func _ready() -> void:
	visible = false
	_ensure_nodes()
	_init_styles()
	_bind_signals()
	sync_from_service()

func _init_styles() -> void:
	if dim_backdrop:
		dim_backdrop.color = ThemeStyles.COLOR_SURFACE_OVERLAY
	if panel:
		var sb := ThemeStyles.make_flat_style(
			ThemeStyles.COLOR_SURFACE_OBSIDIAN,
			ThemeStyles.COLOR_GOLD_ACCENT,
			ThemeStyles.RADIUS_XL,
			2
		)
		sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL
		sb.shadow_size = 14
		panel.add_theme_stylebox_override("panel", sb)

	for btn in [master_toggle, bgm_toggle, sfx_toggle, reset_btn, close_btn]:
		if btn != null:
			ThemeStyles.apply_button_theme(btn)

func _bind_signals() -> void:
	if dim_backdrop and not dim_backdrop.gui_input.is_connected(_on_backdrop_gui_input):
		dim_backdrop.gui_input.connect(_on_backdrop_gui_input)

	if master_toggle and not master_toggle.toggled.is_connected(_on_master_toggled):
		master_toggle.toggled.connect(_on_master_toggled)
	if master_slider and not master_slider.value_changed.is_connected(_on_master_slider_changed):
		master_slider.value_changed.connect(_on_master_slider_changed)

	if bgm_toggle and not bgm_toggle.toggled.is_connected(_on_bgm_toggled):
		bgm_toggle.toggled.connect(_on_bgm_toggled)
	if bgm_slider and not bgm_slider.value_changed.is_connected(_on_bgm_slider_changed):
		bgm_slider.value_changed.connect(_on_bgm_slider_changed)

	if sfx_toggle and not sfx_toggle.toggled.is_connected(_on_sfx_toggled):
		sfx_toggle.toggled.connect(_on_sfx_toggled)
	if sfx_slider and not sfx_slider.value_changed.is_connected(_on_sfx_slider_changed):
		sfx_slider.value_changed.connect(_on_sfx_slider_changed)

	if reset_btn and not reset_btn.pressed.is_connected(_on_reset_pressed):
		reset_btn.pressed.connect(_on_reset_pressed)
	if close_btn and not close_btn.pressed.is_connected(close_dialog):
		close_btn.pressed.connect(close_dialog)

	var sets := _get_settings_service()
	if sets != null and sets.has_signal("settings_changed") and not sets.settings_changed.is_connected(_on_external_settings_changed):
		sets.settings_changed.connect(_on_external_settings_changed)

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_dialog()
		get_viewport().set_input_as_handled()

func _on_backdrop_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close_dialog()

## 打开设置弹窗并同步最新音频配置
func open_dialog() -> void:
	_ensure_nodes()
	sync_from_service()
	visible = true
	move_to_front()
	ThemeStyles.play_ui_sfx(&"U-04")
	if _tween_group.is_reduce_motion() or not is_inside_tree():
		modulate.a = 1.0
	else:
		modulate.a = 0.0
		var tw := _tween_group.create_tween(self, &"fade")
		if tw != null:
			tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(self, "modulate:a", 1.0, 0.15)

## 关闭设置弹窗
func close_dialog() -> void:
	if not visible:
		return
	visible = false
	ThemeStyles.play_ui_sfx(&"U-05")
	dialog_closed.emit()

## 从 SettingsService 拉取最新值刷新所有开关与滑块
func sync_from_service() -> void:
	_ensure_nodes()
	var sets := _get_settings_service()
	if sets == null:
		return
	_syncing_ui = true
	_apply_row_ui(master_toggle, master_slider, master_percent, float(sets.master_volume), bool(sets.master_muted))
	_apply_row_ui(bgm_toggle, bgm_slider, bgm_percent, float(sets.bgm_volume), bool(sets.bgm_muted))
	_apply_row_ui(sfx_toggle, sfx_slider, sfx_percent, float(sets.sfx_volume), bool(sets.sfx_muted))
	_syncing_ui = false

func _apply_row_ui(toggle_btn: Button, slider: HSlider, percent_label: Label, volume: float, muted: bool) -> void:
	var pct: int = clampi(int(round(volume * 100.0)), 0, 100)
	var is_on: bool = (not muted) and pct > 0
	if toggle_btn:
		toggle_btn.set_pressed_no_signal(is_on)
		toggle_btn.text = "开启" if is_on else "静音"
		toggle_btn.modulate = Color.WHITE if is_on else Color(0.65, 0.68, 0.72, 1.0)
	if slider:
		slider.set_value_no_signal(float(pct))
		slider.modulate = Color.WHITE if is_on else Color(0.55, 0.58, 0.62, 0.85)
	if percent_label:
		percent_label.text = "%d%%" % pct if not muted else "静音"
		percent_label.modulate = Color.WHITE if is_on else Color(0.65, 0.68, 0.72, 1.0)

func _on_external_settings_changed(_key: StringName, _value: Variant) -> void:
	if not _syncing_ui:
		sync_from_service()

func _on_master_toggled(pressed_on: bool) -> void:
	if _syncing_ui:
		return
	var sets := _get_settings_service()
	if sets == null:
		return
	if pressed_on and float(sets.master_volume) <= 0.001:
		sets.set_master_volume(0.8, false)
	sets.set_master_muted(not pressed_on)
	sync_from_service()

func _on_master_slider_changed(val: float) -> void:
	if _syncing_ui:
		return
	var sets := _get_settings_service()
	if sets == null:
		return
	var norm := clampf(val / 100.0, 0.0, 1.0)
	if norm > 0.001 and bool(sets.master_muted):
		sets.set_master_muted(false, false)
	sets.set_master_volume(norm)
	sync_from_service()

func _on_bgm_toggled(pressed_on: bool) -> void:
	if _syncing_ui:
		return
	var sets := _get_settings_service()
	if sets == null:
		return
	if pressed_on and float(sets.bgm_volume) <= 0.001:
		sets.set_bgm_volume(0.8, false)
	sets.set_bgm_muted(not pressed_on)
	sync_from_service()

func _on_bgm_slider_changed(val: float) -> void:
	if _syncing_ui:
		return
	var sets := _get_settings_service()
	if sets == null:
		return
	var norm := clampf(val / 100.0, 0.0, 1.0)
	if norm > 0.001 and bool(sets.bgm_muted):
		sets.set_bgm_muted(false, false)
	sets.set_bgm_volume(norm)
	sync_from_service()

func _on_sfx_toggled(pressed_on: bool) -> void:
	if _syncing_ui:
		return
	var sets := _get_settings_service()
	if sets == null:
		return
	if pressed_on and float(sets.sfx_volume) <= 0.001:
		sets.set_sfx_volume(0.8, false)
	sets.set_sfx_muted(not pressed_on)
	sync_from_service()

func _on_sfx_slider_changed(val: float) -> void:
	if _syncing_ui:
		return
	var sets := _get_settings_service()
	if sets == null:
		return
	var norm := clampf(val / 100.0, 0.0, 1.0)
	if norm > 0.001 and bool(sets.sfx_muted):
		sets.set_sfx_muted(false, false)
	sets.set_sfx_volume(norm)
	sync_from_service()

func _on_reset_pressed() -> void:
	var sets := _get_settings_service()
	if sets != null:
		sets.reset_to_defaults()
	sync_from_service()
