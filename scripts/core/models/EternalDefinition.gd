# 永恒者静态定义 Resource (只读数据资产，内含 8 张专属 CardDefinition 子资源，零 UI 依赖)
class_name EternalDefinition
extends Resource

# 基础身份
@export var eternal_id: StringName = &""
@export var code: String = ""
@export var display_name: String = ""
@export var en_name: String = ""
@export var title: String = ""
@export var group: StringName = &"A"
@export var row_index: int = 0
@export var totem_icon: String = ""
@export var theme_color: Color = Color.WHITE

# 诅咒规则
@export var curse_rule: String = ""
@export_multiline var curse_description: String = ""
@export var curse_icon: String = ""
@export var forbidden_numbers: Array[int] = []
@export var forbidden_colors: Array[CardDefinition.CardColor] = []
@export var forbid_rare_cards: bool = false
@export var forbid_red_green_dual: bool = false
@export var forbid_blue_yellow_dual: bool = false
@export var affected_zone: StringName = &"FIELD"

# 复苏与供奉
@export var revival_reward: String = ""
@export var jewel_need: String = ""

# 专属能力
@export var ability_id: StringName = &""
@export var ability_name: String = ""
@export_multiline var ability_desc: String = ""

# 专属牌库 (严格 8 张 CardDefinition)
@export var deck_cards: Array[CardDefinition] = []

# Tooltip 兼容文案 (精确保留历史输出等价性)
@export var tooltip_accent_color: Color = Color.WHITE
@export var tooltip_group_label: String = ""
@export var tooltip_curse_icon: String = ""
@export_multiline var tooltip_curse_rule: String = ""
@export_multiline var tooltip_curse_lift: String = ""
@export var tooltip_ability_name: String = ""
@export_multiline var tooltip_ability_desc: String = ""
@export_multiline var tooltip_deck_desc: String = ""

## 返回兼容原 TooltipData.ETERNAL_MASTER_SPECS[code] 的字典结构
func to_tooltip_spec_dict() -> Dictionary:
	return {
		"id": code,
		"alias": String(eternal_id),
		"name": display_name,
		"en_name": en_name.to_upper(),
		"group": String(group),
		"group_name": tooltip_group_label,
		"color": tooltip_accent_color,
		"jewel_need": jewel_need,
		"deck_desc": tooltip_deck_desc,
		"curse_icon": tooltip_curse_icon,
		"curse_rule": tooltip_curse_rule,
		"curse_lift": tooltip_curse_lift,
		"ability_name": tooltip_ability_name,
		"ability_desc": tooltip_ability_desc
	}
