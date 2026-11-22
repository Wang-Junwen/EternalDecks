# 战役关卡进度与持久化模型 (继承 RefCounted，零 UI 依赖，管理 Stage A~F 解锁链与通关记录)
class_name CampaignProgress
extends RefCounted

const StageRunConfig = preload("res://scripts/core/models/StageRunConfig.gd")

## 官方 6 大关卡标准顺序定义
const STAGE_ORDER: Array[String] = [
	"STAGE_A",
	"STAGE_B",
	"STAGE_C",
	"STAGE_D",
	"STAGE_E",
	"STAGE_F"
]

## 关卡静态元数据字典
const STAGE_METADATA: Dictionary = {
	"STAGE_A": {
		"id": "STAGE_A",
		"code": "A",
		"title": "自然之星 (Nature Star)",
		"subtitle": "沉睡的森林与古老生灵",
		"target_stars": 4,
		"unlocked_by_default": true,
		"prerequisite_stage": "",
		"description": "在古老森林中与生灵共鸣，夺取 4 颗黄金星星唤醒沉睡的永恒者！"
	},
	"STAGE_B": {
		"id": "STAGE_B",
		"code": "B",
		"title": "幽灵镇 (Ghost Town)",
		"subtitle": "迷雾荒原与被困黑猫",
		"target_stars": 4,
		"unlocked_by_default": false,
		"prerequisite_stage": "STAGE_A",
		"description": "穿越浓雾弥漫的古镇，收集 4 把幽灵钥匙解救被困黑猫！"
	},
	"STAGE_C": {
		"id": "STAGE_C",
		"code": "C",
		"title": "迷宫 (Labyrinth)",
		"subtitle": "变幻莫测的地下回廊",
		"target_stars": 4,
		"unlocked_by_default": false,
		"prerequisite_stage": "STAGE_B",
		"description": "探索错综复杂的地下迷宫，解开 4 组古老钥匙谜题！"
	},
	"STAGE_D": {
		"id": "STAGE_D",
		"code": "D",
		"title": "守门人 (Gate Keeper)",
		"subtitle": "禁断门前的神殿古神",
		"target_stars": 4,
		"unlocked_by_default": false,
		"prerequisite_stage": "STAGE_C",
		"description": "挑战神殿门前的巨型守门人，削减其 HP 直至归零！"
	},
	"STAGE_E": {
		"id": "STAGE_E",
		"code": "E",
		"title": "寂静 (Silent)",
		"subtitle": "失去语言的虚空试炼",
		"target_stars": 4,
		"unlocked_by_default": false,
		"prerequisite_stage": "STAGE_D",
		"description": "在绝对静默中并肩作战，全员达成各自私密任务卡！"
	},
	"STAGE_F": {
		"id": "STAGE_F",
		"code": "F",
		"title": "龙之复苏 (Dragon Awakening)",
		"subtitle": "终极奥秘与神龙涅槃",
		"target_stars": 4,
		"unlocked_by_default": false,
		"prerequisite_stage": "STAGE_E",
		"description": "战胜一切试炼守护龙蛋，见证神龙涅槃破壳复苏！"
	}
}

## 解锁关卡列表 (初始仅 STAGE_A)
var unlocked_stages: Array[String] = ["STAGE_A"]

## 各关卡历史记录映射
## key: "STAGE_A" ~ "STAGE_F"
## value: { "cleared": bool, "highest_difficulty": String, "mastery_stars": int, "best_turns": int, "total_victories": int }
var stage_records: Dictionary = {}

func _init() -> void:
	unlocked_stages = ["STAGE_A"]
	stage_records = {}
	for s_id in STAGE_ORDER:
		stage_records[s_id] = _create_blank_record()

## 创建默认纯净存档
static func create_default() -> RefCounted:
	var prog = load("res://scripts/core/models/CampaignProgress.gd").new()
	return prog

## 创建空白关卡记录
static func _create_blank_record() -> Dictionary:
	return {
		"cleared": false,
		"highest_difficulty": "NOVICE",
		"highest_difficulty_tier": int(StageRunConfig.Difficulty.NOVICE),
		"mastery_stars": 0,
		"best_turns": 999,
		"total_victories": 0
	}

## 关卡 ID 规范化 (支持 "STAGE_A_NATURE_STAR", "stage_a", &"STAGE_A" 等转换为标准 "STAGE_A")
static func normalize_stage_id(p_stage: Variant) -> String:
	var raw = String(p_stage).to_upper().strip_edges()
	for standard_id in STAGE_ORDER:
		if raw == standard_id or raw.begins_with(standard_id + "_") or raw == standard_id.replace("STAGE_", ""):
			return standard_id
	return "STAGE_A"

## 判断关卡是否已解锁
func is_stage_unlocked(p_stage: Variant) -> bool:
	var norm_id = normalize_stage_id(p_stage)
	# Stage A 铁律默认解锁
	if norm_id == "STAGE_A":
		return true
	return norm_id in unlocked_stages

## 检查关卡是否满足解锁的前置条件 (前一关已通关)
func can_unlock_stage(p_stage: Variant) -> bool:
	var norm_id = normalize_stage_id(p_stage)
	if norm_id == "STAGE_A":
		return true
	var idx = STAGE_ORDER.find(norm_id)
	if idx <= 0:
		return false
	var prev_id = STAGE_ORDER[idx - 1]
	return is_stage_cleared(prev_id)

## 解锁指定关卡 (若前置满足或强制解锁)
func unlock_stage(p_stage: Variant) -> bool:
	var norm_id = normalize_stage_id(p_stage)
	if not norm_id in unlocked_stages:
		unlocked_stages.append(norm_id)
		return true
	return false

## 判断关卡是否已经成功通关过
func is_stage_cleared(p_stage: Variant) -> bool:
	var norm_id = normalize_stage_id(p_stage)
	var rec = stage_records.get(norm_id, {})
	return rec.get("cleared", false)

## 获取指定关卡的完整记录
func get_stage_record(p_stage: Variant) -> Dictionary:
	var norm_id = normalize_stage_id(p_stage)
	if not stage_records.has(norm_id):
		stage_records[norm_id] = _create_blank_record()
	return stage_records[norm_id]

## 获取关卡最高通关难度枚举值
func get_highest_difficulty(p_stage: Variant) -> StageRunConfig.Difficulty:
	var rec = get_stage_record(p_stage)
	var tier = rec.get("highest_difficulty_tier", -1)
	if tier >= 0:
		return StageRunConfig.parse_difficulty(tier)
	return StageRunConfig.parse_difficulty(rec.get("highest_difficulty", "NOVICE"))

## 获取关卡最高通关难度英文字符串
func get_highest_difficulty_name(p_stage: Variant) -> String:
	return StageRunConfig.get_difficulty_name(get_highest_difficulty(p_stage))

## 获取关卡获得的最佳星数 (0~3 星)
func get_mastery_stars(p_stage: Variant) -> int:
	var rec = get_stage_record(p_stage)
	return rec.get("mastery_stars", 0)

## 获取关卡最少通关回合数
func get_best_turns(p_stage: Variant) -> int:
	var rec = get_stage_record(p_stage)
	return rec.get("best_turns", 999)

## 记录关卡胜利结果，并触发线性下一关解锁判定
## 参数:
##   - p_stage: 关卡 ID
##   - difficulty: 通关时所用难度 (StageRunConfig.Difficulty 或 int 或 String)
##   - stars: 获得的星级 (1~3 星)
##   - turns: 通关耗费回合数
## 返回包含结算与解锁结果的字典
func record_stage_victory(
	p_stage: Variant,
	difficulty: Variant,
	stars: int = 1,
	turns: int = 999
) -> Dictionary:
	var norm_id = normalize_stage_id(p_stage)
	var diff_enum = StageRunConfig.parse_difficulty(difficulty)
	var diff_tier = int(diff_enum)
	var safe_stars = maxi(0, stars)
	var safe_turns = maxi(1, turns)

	var rec = get_stage_record(norm_id)
	rec["cleared"] = true
	rec["total_victories"] = rec.get("total_victories", 0) + 1

	# 更新最高难度
	var old_tier = rec.get("highest_difficulty_tier", -1)
	if diff_tier > old_tier:
		rec["highest_difficulty_tier"] = diff_tier
		rec["highest_difficulty"] = StageRunConfig.get_difficulty_name(diff_enum)

	# 更新精通星级 (取最高)
	var old_stars = rec.get("mastery_stars", 0)
	if safe_stars > old_stars:
		rec["mastery_stars"] = safe_stars

	# 更新最少回合数 (取最小)
	var old_turns = rec.get("best_turns", 999)
	if safe_turns < old_turns:
		rec["best_turns"] = safe_turns

	stage_records[norm_id] = rec

	# 线性解锁下一关
	var newly_unlocked: String = ""
	var idx = STAGE_ORDER.find(norm_id)
	if idx >= 0 and idx + 1 < STAGE_ORDER.size():
		var next_stage = STAGE_ORDER[idx + 1]
		if not next_stage in unlocked_stages:
			unlocked_stages.append(next_stage)
			newly_unlocked = next_stage

	return {
		"stage_id": norm_id,
		"cleared": true,
		"highest_difficulty": rec["highest_difficulty"],
		"mastery_stars": rec["mastery_stars"],
		"best_turns": rec["best_turns"],
		"total_victories": rec["total_victories"],
		"newly_unlocked": newly_unlocked
	}

## 序列化为字典 (供持久化保存)
func to_dict() -> Dictionary:
	var records_copy = {}
	for s_id in stage_records:
		records_copy[s_id] = stage_records[s_id].duplicate()
	return {
		"version": "1.0.0",
		"unlocked_stages": unlocked_stages.duplicate(),
		"stage_records": records_copy
	}

## 从字典强容错反序列化 (文件损坏时优雅回退)
static func from_dict(data: Dictionary) -> RefCounted:
	var prog = load("res://scripts/core/models/CampaignProgress.gd").new()
	if data == null or data.is_empty():
		return prog

	# 恢复解锁列表
	var raw_unlocked = data.get("unlocked_stages", ["STAGE_A"])
	if raw_unlocked is Array:
		prog.unlocked_stages.clear()
		for item in raw_unlocked:
			var norm = normalize_stage_id(item)
			if not norm in prog.unlocked_stages:
				prog.unlocked_stages.append(norm)

	# 确保 STAGE_A 永不丢失
	if not "STAGE_A" in prog.unlocked_stages:
		prog.unlocked_stages.push_front("STAGE_A")

	# 恢复战绩记录
	var raw_records = data.get("stage_records", {})
	if raw_records is Dictionary:
		for s_id in STAGE_ORDER:
			var rec_data = raw_records.get(s_id, {})
			if rec_data is Dictionary and not rec_data.is_empty():
				var rec = _create_blank_record()
				rec["cleared"] = bool(rec_data.get("cleared", false))
				rec["highest_difficulty"] = String(rec_data.get("highest_difficulty", "NOVICE"))
				rec["highest_difficulty_tier"] = int(rec_data.get("highest_difficulty_tier", StageRunConfig.parse_difficulty(rec["highest_difficulty"])))
				rec["mastery_stars"] = clampi(int(rec_data.get("mastery_stars", 0)), 0, 3)
				rec["best_turns"] = int(rec_data.get("best_turns", 999))
				rec["total_victories"] = int(rec_data.get("total_victories", 0))
				prog.stage_records[s_id] = rec

	return prog
