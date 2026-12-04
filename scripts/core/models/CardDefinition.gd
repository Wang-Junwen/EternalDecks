# 静态卡牌配置蓝图 (只读 Resource，禁止运行时篡改)
class_name CardDefinition
extends Resource

enum CardType {
	NUMBER,         # 普通基础数字牌
	DUAL_COLOR,     # 双色牌 (同时具备主副双色)
	ABILITY,        # 能力牌
	ETERNAL_SKILL,  # 永恒者专属牌
	RARE,           # 河流稀有卡牌 (R 牌)
	GAME_OVER_CARD, # 河流底层游戏结束牌 (摸到直接判负)
	CAMP_REWARD     # 【新增】第 4 回山脉封印专属营地奖励卡
}

const CAMP_REWARD_DEF_ID: StringName = &"card_camp_reward"

enum CardColor {
	NONE,
	RED,     # 火 / 红色 (▲)
	BLUE,    # 水 / 蓝色 (◆)
	GREEN,   # 地 / 绿色 (✚)
	YELLOW,  # 日 / 黄色 (●)
	PURPLE   # 奥 / 紫色 (⬣)
}

enum Rarity {
	COMMON,   # 基础起始牌
	RARE,     # 河流稀有牌
	SPECIAL   # 永恒者专属牌
}

@export var card_id: StringName = &""
@export var card_type: CardType = CardType.NUMBER
@export var number_value: int = 0
@export var primary_color: CardColor = CardColor.NONE
@export var secondary_color: CardColor = CardColor.NONE
@export var rarity: Rarity = Rarity.COMMON
@export var ability_id: StringName = &""
@export var eternal_group: StringName = &"" # 所属永恒者组别: &"A", &"B", &"C"
@export var display_name: String = "" # 展示简称（用于永恒者专属能力卡或稀有卡）
@export_multiline var description: String = ""

@export_group("Art Overrides (可选美术覆盖)")
@export var base_texture: Texture2D = null
@export var frame_texture: Texture2D = null
@export var back_texture: Texture2D = null
@export var icon_texture: Texture2D = null
@export var illust_texture: Texture2D = null
@export var custom_icon_text: String = ""
@export var custom_title_text: String = ""
@export var custom_desc_text: String = ""

## 提取当前资源中已配置的非空美术覆盖字典
func to_art_overrides_dict() -> Dictionary:
	var result: Dictionary = {}
	if base_texture != null:
		result[&"base_tex"] = base_texture
	if frame_texture != null:
		result[&"frame_tex"] = frame_texture
	if back_texture != null:
		result[&"back_tex"] = back_texture
	if icon_texture != null:
		result[&"icon_tex"] = icon_texture
	if illust_texture != null:
		result[&"illust_tex"] = illust_texture
	if custom_icon_text != "":
		result[&"custom_icon_text"] = custom_icon_text
	if custom_title_text != "":
		result[&"custom_title_text"] = custom_title_text
	if custom_desc_text != "":
		result[&"custom_desc_text"] = custom_desc_text
	return result

# 检查是否为双色卡
func is_dual_color() -> bool:
	return card_type == CardType.DUAL_COLOR or (primary_color != CardColor.NONE and secondary_color != CardColor.NONE)

# 检查是否为红绿双色卡 (用于美杜莎/克拉肯诅咒判定)
func is_red_green_dual() -> bool:
	if not is_dual_color():
		return false
	return (primary_color == CardColor.RED and secondary_color == CardColor.GREEN) or (primary_color == CardColor.GREEN and secondary_color == CardColor.RED)

# 检查是否为蓝黄双色卡 (用于米诺陶/木乃伊诅咒判定)
func is_blue_yellow_dual() -> bool:
	if not is_dual_color():
		return false
	return (primary_color == CardColor.BLUE and secondary_color == CardColor.YELLOW) or (primary_color == CardColor.YELLOW and secondary_color == CardColor.BLUE)

# 检查是否为稀有卡 (R 牌)
func is_rare() -> bool:
	return card_type == CardType.RARE or rarity == Rarity.RARE

# 检查是否为万能稀有神鹿卡 (R 牌万能通配)
func is_rare_wild() -> bool:
	return is_rare() or card_id.begins_with("RARE_")
