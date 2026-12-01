extends Node

## 全局战役存档与持久化 I/O 服务 (SaveService Autoload)
## 接管原 SceneRouter 中的战役进度持久化，维护 CampaignProgress 单一真值
## 注意：严禁声明 class_name，避免遮蔽 project.godot 注册的 Autoload 单例名

const CAMPAIGN_SAVE_PATH: String = "user://campaign_save.json"
const SCHEMA_VERSION: int = 1

signal save_loaded(progress: CampaignProgress)
signal save_written(path: String, ok: bool)
signal stage_unlocked(stage_id: String)
signal save_reset()

var _save_path: String = CAMPAIGN_SAVE_PATH
var campaign_progress: CampaignProgress = null
var raw_save_data: Dictionary = {}
var _last_disk_snapshot: String = ""
var has_legacy_audio_volume: bool = false
var legacy_audio_volume: float = -1.0

func _ready() -> void:
	load_campaign()

## 加载战役存档；文件不存在或 JSON 损坏时优雅回退至默认进度
func load_campaign(path: String = "") -> CampaignProgress:
	var target_path: String = path if path != "" else _save_path
	has_legacy_audio_volume = false
	legacy_audio_volume = -1.0

	if FileAccess.file_exists(target_path):
		var file := FileAccess.open(target_path, FileAccess.READ)
		if file != null:
			var content: String = file.get_as_text()
			file.close()
			var json := JSON.new()
			if json.parse(content) == OK and typeof(json.data) == TYPE_DICTIONARY:
				var parsed: Dictionary = json.data
				campaign_progress = CampaignProgress.from_dict(parsed)
				_merge_legacy_fields_into_progress(parsed)
				if parsed.has("audio_volume") and (parsed["audio_volume"] is float or parsed["audio_volume"] is int):
					has_legacy_audio_volume = true
					legacy_audio_volume = clampf(float(parsed["audio_volume"]), 0.0, 1.0)
				_sync_raw_save_data()
				_last_disk_snapshot = content
				save_loaded.emit(campaign_progress)
				return campaign_progress

	# 文件不存在或损坏时回退至默认纯净进度
	campaign_progress = CampaignProgress.create_default()
	_sync_raw_save_data()
	_last_disk_snapshot = _read_raw_text_safe(target_path)
	save_loaded.emit(campaign_progress)
	return campaign_progress

## 保存当前战役进度至 JSON 文件
func save_campaign(path: String = "") -> bool:
	var target_path: String = path if path != "" else _save_path
	_sync_raw_save_data()
	var file := FileAccess.open(target_path, FileAccess.WRITE)
	if file == null:
		save_written.emit(target_path, false)
		return false
	var json_string: String = JSON.stringify(raw_save_data, "\t")
	file.store_string(json_string)
	file.close()
	if target_path == _save_path:
		_last_disk_snapshot = json_string
	save_written.emit(target_path, true)
	return true

## 重置战役进度为初始状态并落盘
func reset_campaign(path: String = "") -> void:
	campaign_progress = CampaignProgress.create_default()
	_sync_raw_save_data()
	save_campaign(path)
	save_reset.emit()

## 获取战役进度实例（懒初始化 + 旁路修改感知同步）
func get_campaign_progress() -> CampaignProgress:
	if campaign_progress == null:
		return load_campaign()
	if FileAccess.file_exists(_save_path):
		var disk_content: String = _read_raw_text_safe(_save_path)
		if disk_content != "" and disk_content != _last_disk_snapshot:
			return load_campaign(_save_path)
	return campaign_progress

## 判断指定关卡是否已解锁
func is_stage_unlocked(stage_id: String) -> bool:
	return get_campaign_progress().is_stage_unlocked(stage_id)

## 记录关卡胜利并持久化，若触发新关解锁则发射 stage_unlocked
func record_stage_victory(
	stage_id: String,
	stars: int,
	turns: int,
	difficulty: Variant = StageRunConfig.Difficulty.NOVICE
) -> Dictionary:
	var norm_id: String = CampaignProgress.normalize_stage_id(stage_id)
	var progress: CampaignProgress = get_campaign_progress()
	var result: Dictionary = progress.record_stage_victory(norm_id, difficulty, stars, turns)
	_sync_raw_save_data()
	save_campaign()

	var newly_unlocked: String = String(result.get("newly_unlocked", ""))
	if newly_unlocked != "":
		stage_unlocked.emit(newly_unlocked)
	return result

## 返回与原 SceneRouter.save_data 同构的只读兼容字典副本
func get_legacy_save_dict() -> Dictionary:
	get_campaign_progress()
	if raw_save_data.is_empty():
		_sync_raw_save_data()
	return raw_save_data.duplicate(true)

## 获取当前生效的存档路径（供 SettingsService 迁移旧音频设置或测试查询）
func get_save_path() -> String:
	return _save_path

## 测试隔离钩子：切换存档路径并重新加载，避免污染正式玩家存档
func set_save_path_for_test(path: String) -> void:
	_save_path = path if path != "" else CAMPAIGN_SAVE_PATH
	_last_disk_snapshot = ""
	load_campaign(_save_path)

## 将旧版存档中可能仅存于 stage_stars / best_turns 的战绩无损合并入 CampaignProgress
func _merge_legacy_fields_into_progress(parsed: Dictionary) -> void:
	if campaign_progress == null:
		return
	var raw_stars: Variant = parsed.get("stage_stars", {})
	if raw_stars is Dictionary:
		for raw_sid in raw_stars:
			var norm_id: String = CampaignProgress.normalize_stage_id(raw_sid)
			var rec: Dictionary = campaign_progress.get_stage_record(norm_id)
			var star_val: int = maxi(0, int(raw_stars[raw_sid]))
			if star_val > int(rec.get("mastery_stars", 0)):
				rec["mastery_stars"] = star_val
			if star_val > 0:
				rec["cleared"] = true
			campaign_progress.stage_records[norm_id] = rec

	var raw_turns: Variant = parsed.get("best_turns", {})
	if raw_turns is Dictionary:
		for raw_sid in raw_turns:
			var norm_id: String = CampaignProgress.normalize_stage_id(raw_sid)
			var rec: Dictionary = campaign_progress.get_stage_record(norm_id)
			var turn_val: int = maxi(1, int(raw_turns[raw_sid]))
			var old_turns: int = int(rec.get("best_turns", 999))
			if turn_val < old_turns:
				rec["best_turns"] = turn_val
			rec["cleared"] = true
			campaign_progress.stage_records[norm_id] = rec

## 将 CampaignProgress 同步回写到 raw_save_data 镜像字典
func _sync_raw_save_data() -> void:
	if campaign_progress == null:
		campaign_progress = CampaignProgress.create_default()
	var stars_dict: Dictionary = {}
	var turns_dict: Dictionary = {}
	for s_id in CampaignProgress.get_stage_order():
		var rec: Dictionary = campaign_progress.get_stage_record(s_id)
		var m_stars: int = int(rec.get("mastery_stars", 0))
		var b_turns: int = int(rec.get("best_turns", 999))
		var is_cleared: bool = bool(rec.get("cleared", false))
		if is_cleared or m_stars > 0:
			stars_dict[s_id] = m_stars
		if is_cleared or b_turns < 999:
			turns_dict[s_id] = b_turns

	raw_save_data = {
		"schema_version": SCHEMA_VERSION,
		"unlocked_stages": campaign_progress.unlocked_stages.duplicate(),
		"stage_stars": stars_dict,
		"best_turns": turns_dict,
		"stage_records": campaign_progress.stage_records.duplicate(true)
	}

func _read_raw_text_safe(target_path: String) -> String:
	if not FileAccess.file_exists(target_path):
		return ""
	var file := FileAccess.open(target_path, FileAccess.READ)
	if file == null:
		return ""
	var content: String = file.get_as_text()
	file.close()
	return content
