# 静态卡牌配置蓝图 (只读 Resource，禁止运行时篡改)
class_name CardDefinition
extends Resource

enum CardType {
	NUMBER,       # 普通基础数字牌
	DUAL_COLOR,   # 双色牌 (同时具备主副双色)
	ABILITY,      # 稀有/能力牌
	ETERNAL_SKILL # 永恒者专属牌
}

enum CardColor {
	NONE,
	RED,     # 火 / 红色 (▲)
	BLUE,    # 水 / 蓝色 (◆)
	GREEN,   # 地 / 绿色 (✚)
	YELLOW,  # 日 / 黄色 (●)
	PURPLE   # 奥 / 紫色 (⬣)
}

enum Rarity {
	COMMON,  # 基础起始牌
	RARE,    # 河流稀有牌
	SPECIAL  # 永恒者专属
}

@export var card_id: StringName = &""
@export var card_type: CardType = CardType.NUMBER
@export var number_value: int = 0
@export var primary_color: CardColor = CardColor.NONE
@export var secondary_color: CardColor = CardColor.NONE
@export var rarity: Rarity = Rarity.COMMON
@export var ability_id: StringName = &""
@export_multiline var description: String = ""
