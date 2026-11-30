# 战役关卡静态定义 Resource (只读数据资产，零 UI 依赖)
class_name StageDefinition
extends Resource

@export var stage_id: StringName = &""
@export var run_stage_id: StringName = &""
@export var code: String = ""
@export var sort_order: int = 0
@export var title: String = ""
@export var subtitle: String = ""
@export var target_stars: int = 4
@export var total_available_stars: int = 6
@export var difficulty_stars: int = 1
@export var default_difficulty: int = 0
@export var unlocked_by_default: bool = false
@export var prerequisite_stage: StringName = &""
@export_multiline var description: String = ""
@export_multiline var lore: String = ""
@export_multiline var objective_desc: String = ""
@export_multiline var eternals_briefing: String = ""
@export_multiline var mechanics_briefing: String = ""
@export var row_default_terrains: Array[StringName] = [&"mountain", &"cave", &"camp"]
@export var eternal_groups: Array[StringName] = [&"A", &"B", &"C"]
@export var eternals_per_row: int = 3

## 返回完全兼容原 CampaignProgress.STAGE_METADATA[id] 的字典结构
func to_metadata_dict() -> Dictionary:
	return {
		"id": String(stage_id),
		"code": code,
		"title": title,
		"subtitle": subtitle,
		"target_stars": target_stars,
		"unlocked_by_default": unlocked_by_default,
		"prerequisite_stage": String(prerequisite_stage),
		"description": description
	}

## 返回兼容 StageBriefingDialog._get_stage_master_info 的字典结构
func to_briefing_dict() -> Dictionary:
	return {
		"title": title,
		"lore": lore,
		"objective": objective_desc,
		"eternals": eternals_briefing,
		"mechanics": mechanics_briefing
	}
