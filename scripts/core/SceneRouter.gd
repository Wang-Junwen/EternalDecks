class_name SceneRouter
extends RefCounted

## 《永恒牌》全局场景路由与战役持久化调度器 (Scene & Campaign Router)
## 遵循 DOC-DESIGN-2026-STAGEA-FLOW-V1 定本

const CampaignProgress = preload("res://scripts/core/models/CampaignProgress.gd")
const StageRunConfig = preload("res://scripts/core/models/StageRunConfig.gd")

enum GameMode {
	SOLO_GOLEM,     ## 单人魔像模式 (Rise of the Golems)
	PASS_AND_PLAY   ## 本地多人同机轮换 (Pass-and-Play)
}

const SAVE_PATH: String = "user://campaign_save.json"

const STAGE_CONFIGS: Dictionary = {
	"STAGE_A": {
		"title": "自然之星 (Nature Star)",
		"difficulty": 1,
		"target_stars": 4,
		"unlocked_by_default": true,
		"description": "探索古老森林与沉睡的永恒者。达成4颗黄金星星唤醒自然之力。"
	},
	"STAGE_B": {
		"title": "幽灵镇 (Ghost Town)",
		"difficulty": 2,
		"target_stars": 4,
		"unlocked_by_default": false,
		"description": "弥漫迷雾的废弃古镇。收集钥匙驱散幽灵迷雾。"
	},
	"STAGE_C": {
		"title": "迷宫 (Labyrinth)",
		"difficulty": 3,
		"target_stars": 4,
		"unlocked_by_default": false,
		"description": "变幻莫测的地下回廊。拼凑古老谜题逃出生天。"
	},
	"STAGE_D": {
		"title": "守门人 (Gate Keeper)",
		"difficulty": 4,
		"target_stars": 4,
		"unlocked_by_default": false,
		"description": "神殿门前的巨型机械构造体。破坏所有充能节点。"
	}
}

# 全量 6 大关卡元数据引用 (对齐 CampaignProgress.STAGE_METADATA 与 Stage A~F)
const ALL_STAGE_CONFIGS: Dictionary = CampaignProgress.STAGE_METADATA

# 战役进度轻量模型
var campaign_progress: CampaignProgress = null

# 当前对局上下文
var current_mode: GameMode = GameMode.SOLO_GOLEM
var current_stage_id: String = "STAGE_A"
var active_controller_type: String = "SoloGolemController"

# 存档数据
var save_data: Dictionary = {
	"unlocked_stages": ["STAGE_A"],
	"stage_stars": {},
	"best_turns": {},
	"audio_volume": 0.8
}

signal stage_unlocked(stage_id: String)
signal mode_changed(new_mode: GameMode)

func _init() -> void:
	campaign_progress = CampaignProgress.new()
	load_save_data()

## 重置存档数据为初始状态
func reset_save_data() -> void:
	campaign_progress = CampaignProgress.create_default()
	save_data = {
		"unlocked_stages": campaign_progress.unlocked_stages.duplicate(),
		"stage_stars": {},
		"best_turns": {},
		"stage_records": campaign_progress.stage_records.duplicate(true),
		"audio_volume": 0.8
	}
	save_progress()

## 加载存档
func load_save_data() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var file = FileAccess.open(SAVE_PATH, FileAccess.READ)
		if file:
			var content = file.get_as_text()
			var json = JSON.new()
			if json.parse(content) == OK and typeof(json.data) == TYPE_DICTIONARY:
				save_data = json.data
				campaign_progress = CampaignProgress.from_dict(save_data)
				# 双向对齐保证兼容性
				save_data["unlocked_stages"] = campaign_progress.unlocked_stages.duplicate()
				return
	# 默认初始化
	campaign_progress = CampaignProgress.create_default()
	save_data = {
		"unlocked_stages": campaign_progress.unlocked_stages.duplicate(),
		"stage_stars": {},
		"best_turns": {},
		"stage_records": campaign_progress.stage_records.duplicate(true),
		"audio_volume": 0.8
	}

## 保存存档
func save_progress() -> void:
	if campaign_progress != null:
		save_data["unlocked_stages"] = campaign_progress.unlocked_stages.duplicate()
		save_data["stage_records"] = campaign_progress.stage_records.duplicate(true)
	var file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		var json_string = JSON.stringify(save_data, "\t")
		file.store_string(json_string)

## 判断关卡是否已解锁
func is_stage_unlocked(stage_id: String) -> bool:
	if STAGE_CONFIGS.has(stage_id) and STAGE_CONFIGS[stage_id].get("unlocked_by_default", false):
		return true
	if campaign_progress != null:
		return campaign_progress.is_stage_unlocked(stage_id)
	var list: Array = save_data.get("unlocked_stages", ["STAGE_A"])
	return stage_id in list

## 关卡结算与解锁流转
func record_stage_victory(stage_id: String, stars: int, turns: int, difficulty: Variant = StageRunConfig.Difficulty.NOVICE) -> void:
	# 更新 CampaignProgress
	var norm_id = CampaignProgress.normalize_stage_id(stage_id)
	if campaign_progress == null:
		campaign_progress = CampaignProgress.create_default()

	var result = campaign_progress.record_stage_victory(norm_id, difficulty, stars, turns)

	# 同步回写 save_data 旧字段以保证旧测试与 UI 兼容
	if not save_data.has("stage_stars"):
		save_data["stage_stars"] = {}
	if not save_data.has("best_turns"):
		save_data["best_turns"] = {}
	
	save_data["stage_stars"][norm_id] = campaign_progress.get_mastery_stars(norm_id)
	save_data["best_turns"][norm_id] = campaign_progress.get_best_turns(norm_id)
	save_data["unlocked_stages"] = campaign_progress.unlocked_stages.duplicate()
	save_data["stage_records"] = campaign_progress.stage_records.duplicate(true)

	if result.get("newly_unlocked", "") != "":
		stage_unlocked.emit(result["newly_unlocked"])

	save_progress()

## 模式设置
func set_mode(mode: GameMode) -> void:
	current_mode = mode
	if mode == GameMode.SOLO_GOLEM:
		active_controller_type = "SoloGolemController"
	else:
		active_controller_type = "PassAndPlayController"
	mode_changed.emit(mode)

## 关卡选择
func select_stage(stage_id: String) -> bool:
	if not is_stage_unlocked(stage_id):
		return false
	current_stage_id = stage_id
	return true
