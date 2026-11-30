# 场地地形静态定义 Resource (只读数据资产，零 UI 依赖)
class_name TerrainDefinition
extends Resource

@export var terrain_id: StringName = &""
@export var aliases: PackedStringArray = PackedStringArray()
@export var display_name: String = ""
@export var en_name: String = ""
@export var title_badge: String = ""
@export var symbol_text: String = ""
@export var tooltip_symbol: String = ""
@export var difficulty_level: int = 1
@export var difficulty_stars: String = "✦"
@export var rule_short: String = ""
@export var rule_detail: String = ""
@export_multiline var tooltip_rule_bbcode: String = ""
@export_multiline var tooltip_example: String = ""
@export var accent_color: Color = Color.WHITE
@export var bg_color: Color = Color(0.12, 0.14, 0.18, 0.95)
@export var border_color: Color = Color(0.4, 0.45, 0.55, 0.8)
@export var card_bg_color: Color = Color(0.12, 0.08, 0.04, 0.96)
@export var card_accent_color: Color = Color(0.96, 0.65, 0.3)
@export var tooltip_header_color: Color = Color(0.47, 0.21, 0.06)
@export var icon_texture: Texture2D = null

## 返回兼容原 BoardTerrainPresenter / BoardView.TERRAIN_DISPLAY_CONFIG 的字典结构
func to_display_dict() -> Dictionary:
	return {
		"title": title_badge,
		"desc": rule_short,
		"detail": rule_detail,
		"color": accent_color,
		"bg_color": bg_color,
		"border_color": border_color
	}

## 返回兼容原 TerrainCardSlot.TERRAIN_VISUALS 的字典结构
func to_visual_dict() -> Dictionary:
	return {
		"name": display_name,
		"title": title_badge,
		"stars": difficulty_stars,
		"symbol": symbol_text,
		"rule_short": rule_short,
		"detail": rule_detail,
		"bg_color": card_bg_color,
		"accent_color": card_accent_color
	}

## 返回兼容原 TooltipData.TERRAIN_MASTER_SPECS 的字典结构
func to_tooltip_spec_dict() -> Dictionary:
	return {
		"id": String(terrain_id),
		"name": display_name,
		"en_name": en_name,
		"color": tooltip_header_color,
		"symbol": tooltip_symbol,
		"stars": difficulty_stars,
		"rule": tooltip_rule_bbcode,
		"example": tooltip_example
	}
