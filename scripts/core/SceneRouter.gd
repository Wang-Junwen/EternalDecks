class_name SceneRouter
extends Node

## 《永恒牌》全局场景路由与战役持久化调度器 (Scene & Campaign Router)
## 遵循 DOC-DESIGN-2026-STAGEA-FLOW-V1 定本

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
	load_save_data()

## 重置存档数据为初始状态
func reset_save_data() -> void:
	save_data = {
		"unlocked_stages": ["STAGE_A"],
		"stage_stars": {},
		"best_turns": {},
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
				if not save_data.has("unlocked_stages"):
					save_data["unlocked_stages"] = ["STAGE_A"]
				if not "STAGE_A" in save_data["unlocked_stages"]:
					save_data["unlocked_stages"].append("STAGE_A")
				return
	# 默认初始化
	save_data = {
		"unlocked_stages": ["STAGE_A"],
		"stage_stars": {},
		"best_turns": {},
		"audio_volume": 0.8
	}

## 保存存档
func save_progress() -> void:
	var file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		var json_string = JSON.stringify(save_data, "\t")
		file.store_string(json_string)

## 判断关卡是否已解锁
func is_stage_unlocked(stage_id: String) -> bool:
	if STAGE_CONFIGS.has(stage_id) and STAGE_CONFIGS[stage_id].get("unlocked_by_default", false):
		return true
	var list: Array = save_data.get("unlocked_stages", ["STAGE_A"])
	return stage_id in list

## 关卡结算与解锁流转
func record_stage_victory(stage_id: String, stars: int, turns: int) -> void:
	# 更新星级与最佳回合
	if not save_data.has("stage_stars"):
		save_data["stage_stars"] = {}
	if not save_data.has("best_turns"):
		save_data["best_turns"] = {}
	
	var old_stars: int = save_data["stage_stars"].get(stage_id, 0)
	if stars > old_stars:
		save_data["stage_stars"][stage_id] = stars
		
	var old_best: int = save_data["best_turns"].get(stage_id, 9999)
	if turns < old_best:
		save_data["best_turns"][stage_id] = turns

	# 顺序解锁下一关
	var stage_order = ["STAGE_A", "STAGE_B", "STAGE_C", "STAGE_D"]
	var idx = stage_order.find(stage_id)
	if idx != -1 and idx + 1 < stage_order.size():
		var next_stage = stage_order[idx + 1]
		var unlocked: Array = save_data.get("unlocked_stages", [])
		if not next_stage in unlocked:
			unlocked.append(next_stage)
			save_data["unlocked_stages"] = unlocked
			stage_unlocked.emit(next_stage)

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
