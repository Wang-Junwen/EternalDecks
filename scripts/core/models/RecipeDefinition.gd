# 宝石工坊配方静态定义 Resource (只读数据资产，零 UI 依赖)
class_name RecipeDefinition
extends Resource

@export var recipe_id: int = 1
@export var recipe_name: String = ""
@export var requirement_text: String = ""
@export var short_req_text: String = ""
@export var cards_count: int = 2
@export var reward_text: String = ""
@export var short_reward_text: String = ""
@export var is_star_recipe: bool = false
@export_multiline var rule_desc: String = ""

## 返回兼容原 TooltipData.RECIPE_MASTER_SPECS[id] 的字典结构
func to_spec_dict() -> Dictionary:
	return {
		"id": recipe_id,
		"name": recipe_name,
		"req": requirement_text,
		"short_req": short_req_text if short_req_text != "" else requirement_text,
		"cards_count": cards_count,
		"reward": reward_text,
		"short_reward": short_reward_text if short_reward_text != "" else reward_text,
		"is_star_recipe": is_star_recipe,
		"rule_desc": rule_desc
	}
