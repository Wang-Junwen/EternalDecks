extends Node

## 全局音频、显示与无障碍设置服务 (SettingsService Autoload)
## 使用 Godot 原生 ConfigFile (user://settings.cfg) 持久化玩家配置，全程 Headless 安全
## 注意：严禁声明 class_name，避免遮蔽 project.godot 注册的 Autoload 单例名

const SETTINGS_PATH: String = "user://settings.cfg"

signal settings_changed(key: StringName, value: Variant)
signal settings_loaded()

var _settings_path: String = SETTINGS_PATH

var master_volume: float = 0.8
var bgm_volume: float = 0.8
var sfx_volume: float = 0.8
var master_muted: bool = false
var bgm_muted: bool = false
var sfx_muted: bool = false
var fullscreen: bool = false
var animation_speed_scale: float = 1.0
var reduce_motion: bool = false

func _ready() -> void:
	load_settings()

## 加载设置文件；若不存在且存在旧版战役存档中的 audio_volume 则平滑迁移一次
func load_settings(path: String = "") -> void:
	var target_path: String = path if path != "" else _settings_path
	_reset_fields_to_defaults()

	var cfg := ConfigFile.new()
	if FileAccess.file_exists(target_path):
		if cfg.load(target_path) == OK:
			master_volume = clampf(float(cfg.get_value("audio", "master_volume", 0.8)), 0.0, 1.0)
			bgm_volume = clampf(float(cfg.get_value("audio", "bgm_volume", 0.8)), 0.0, 1.0)
			sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.8)), 0.0, 1.0)
			master_muted = bool(cfg.get_value("audio", "master_muted", false))
			bgm_muted = bool(cfg.get_value("audio", "bgm_muted", false))
			sfx_muted = bool(cfg.get_value("audio", "sfx_muted", false))
			fullscreen = bool(cfg.get_value("display", "fullscreen", false))
			animation_speed_scale = clampf(float(cfg.get_value("accessibility", "animation_speed_scale", 1.0)), 0.5, 3.0)
			reduce_motion = bool(cfg.get_value("accessibility", "reduce_motion", false))
	else:
		_try_migrate_legacy_audio_volume(target_path)

	_apply_all_runtime_settings()
	settings_loaded.emit()

## 将当前设置写入 ConfigFile
func save_settings(path: String = "") -> bool:
	var target_path: String = path if path != "" else _settings_path
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "bgm_volume", bgm_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "master_muted", master_muted)
	cfg.set_value("audio", "bgm_muted", bgm_muted)
	cfg.set_value("audio", "sfx_muted", sfx_muted)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("accessibility", "animation_speed_scale", animation_speed_scale)
	cfg.set_value("accessibility", "reduce_motion", reduce_motion)
	return cfg.save(target_path) == OK

## 恢复全部默认设置，安全应用并落盘
func reset_to_defaults() -> void:
	_reset_fields_to_defaults()
	_apply_all_runtime_settings()
	save_settings()
	settings_changed.emit(&"master_volume", master_volume)
	settings_changed.emit(&"bgm_volume", bgm_volume)
	settings_changed.emit(&"sfx_volume", sfx_volume)
	settings_changed.emit(&"master_muted", master_muted)
	settings_changed.emit(&"bgm_muted", bgm_muted)
	settings_changed.emit(&"sfx_muted", sfx_muted)
	settings_changed.emit(&"fullscreen", fullscreen)
	settings_changed.emit(&"animation_speed_scale", animation_speed_scale)
	settings_changed.emit(&"reduce_motion", reduce_motion)

func set_master_volume(volume: float, persist: bool = true) -> void:
	master_volume = clampf(volume, 0.0, 1.0)
	_apply_audio_bus_volume(&"Master", master_volume, master_muted)
	if persist:
		save_settings()
	settings_changed.emit(&"master_volume", master_volume)

func get_master_volume() -> float:
	return master_volume

func set_master_muted(muted: bool, persist: bool = true) -> void:
	master_muted = muted
	_apply_audio_bus_volume(&"Master", master_volume, master_muted)
	if persist:
		save_settings()
	settings_changed.emit(&"master_muted", master_muted)

func is_master_muted() -> bool:
	return master_muted

func set_bgm_volume(volume: float, persist: bool = true) -> void:
	bgm_volume = clampf(volume, 0.0, 1.0)
	_apply_audio_bus_volume(&"BGM", bgm_volume, bgm_muted)
	if persist:
		save_settings()
	settings_changed.emit(&"bgm_volume", bgm_volume)

func get_bgm_volume() -> float:
	return bgm_volume

func set_bgm_muted(muted: bool, persist: bool = true) -> void:
	bgm_muted = muted
	_apply_audio_bus_volume(&"BGM", bgm_volume, bgm_muted)
	if persist:
		save_settings()
	settings_changed.emit(&"bgm_muted", bgm_muted)

func is_bgm_muted() -> bool:
	return bgm_muted

func set_sfx_volume(volume: float, persist: bool = true) -> void:
	sfx_volume = clampf(volume, 0.0, 1.0)
	_apply_audio_bus_volume(&"SFX", sfx_volume, sfx_muted)
	if persist:
		save_settings()
	settings_changed.emit(&"sfx_volume", sfx_volume)

func get_sfx_volume() -> float:
	return sfx_volume

func set_sfx_muted(muted: bool, persist: bool = true) -> void:
	sfx_muted = muted
	_apply_audio_bus_volume(&"SFX", sfx_volume, sfx_muted)
	if persist:
		save_settings()
	settings_changed.emit(&"sfx_muted", sfx_muted)

func is_sfx_muted() -> bool:
	return sfx_muted

func set_fullscreen(enabled: bool, persist: bool = true) -> void:
	fullscreen = enabled
	_apply_fullscreen(fullscreen)
	if persist:
		save_settings()
	settings_changed.emit(&"fullscreen", fullscreen)

func set_animation_speed_scale(scale: float, persist: bool = true) -> void:
	animation_speed_scale = clampf(scale, 0.5, 3.0)
	if persist:
		save_settings()
	settings_changed.emit(&"animation_speed_scale", animation_speed_scale)

func set_reduce_motion(enabled: bool, persist: bool = true) -> void:
	reduce_motion = enabled
	if persist:
		save_settings()
	settings_changed.emit(&"reduce_motion", reduce_motion)

## 测试隔离钩子：切换配置文件路径并重新加载，防止改写真实玩家配置
func set_settings_path_for_test(path: String) -> void:
	_settings_path = path if path != "" else SETTINGS_PATH
	load_settings(_settings_path)

func _reset_fields_to_defaults() -> void:
	master_volume = 0.8
	bgm_volume = 0.8
	sfx_volume = 0.8
	master_muted = false
	bgm_muted = false
	sfx_muted = false
	fullscreen = false
	animation_speed_scale = 1.0
	reduce_motion = false

func _apply_all_runtime_settings() -> void:
	_apply_audio_bus_volume(&"Master", master_volume, master_muted)
	_apply_audio_bus_volume(&"BGM", bgm_volume, bgm_muted)
	_apply_audio_bus_volume(&"SFX", sfx_volume, sfx_muted)
	_apply_fullscreen(fullscreen)

func _apply_audio_bus_volume(bus_name: StringName, volume: float, muted: bool = false) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		return
	if OS.has_feature("headless") or DisplayServer.get_name() == "headless":
		return
	AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(bus_idx, muted or volume <= 0.0001)

func _apply_fullscreen(enabled: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var target_mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(target_mode)

## 从旧版 campaign_save.json 中一次性平滑迁移 audio_volume 至 master_volume
func _get_save_service() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/SaveService")
	var parent_node := get_parent()
	if parent_node != null:
		return parent_node.get_node_or_null("SaveService")
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("SaveService")
	return null

func _try_migrate_legacy_audio_volume(target_settings_path: String) -> void:
	var save_path: String = "user://campaign_save.json"
	var save_service := _get_save_service()
	if save_service != null and save_service.has_method("get_save_path"):
		save_path = String(save_service.get_save_path())

	if not FileAccess.file_exists(save_path):
		return
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return
	var content: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(content) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return
	var data: Dictionary = json.data
	if not data.has("audio_volume"):
		return
	var raw_vol: Variant = data["audio_volume"]
	if not (raw_vol is float or raw_vol is int):
		return

	master_volume = clampf(float(raw_vol), 0.0, 1.0)
	save_settings(target_settings_path)
