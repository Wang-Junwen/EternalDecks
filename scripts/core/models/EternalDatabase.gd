# 永恒者权威元数据提供层 (单例数据字典与元数据检索中心，零 UI 依赖)
# 严格依循 docs/designer/PRD_Task_73_Eternal_Card_And_Tips_Redesign.md 与桌游母本定本规范
class_name EternalDatabase
extends RefCounted

const CardDefinition = preload("res://scripts/core/models/CardDefinition.gd")

# ==============================================================================
# 1. 三大阵营组别常量与官方色彩体系规范 (PRD 第二节)
# ==============================================================================
const GROUP_A: StringName = &"A"
const GROUP_B: StringName = &"B"
const GROUP_C: StringName = &"C"

## A 组基准主题色: 苍穹天青 (Sky Cyan)
const COLOR_GROUP_A: Color = Color("#38BDF8")

## B 组基准主题色: 幽冥紫晶 (Spectral Violet)
const COLOR_GROUP_B: Color = Color("#C084FC")

## C 组基准主题色: 熔岩琥珀 (Abyssal Coral)
const COLOR_GROUP_C: Color = Color("#FB923C")

const GROUP_INFOS: Dictionary = {
	GROUP_A: {
		"name": "天界与自然",
		"en_name": "Sky & Nature",
		"terrain": "上层山脉地貌",
		"row_index": 0,
		"theme_color": COLOR_GROUP_A,
		"theme_hex": "#38BDF8",
		"visual_keyword": "苍穹天青 / 纯洁神圣"
	},
	GROUP_B: {
		"name": "幽冥与死灵",
		"en_name": "Nether & Undead",
		"terrain": "中层洞穴地貌",
		"row_index": 1,
		"theme_color": COLOR_GROUP_B,
		"theme_hex": "#C084FC",
		"visual_keyword": "幽冥紫晶 / 神秘死寂"
	},
	GROUP_C: {
		"name": "深渊与巨兽",
		"en_name": "Abyss & Behemoths",
		"terrain": "下层营地地貌",
		"row_index": 2,
		"theme_color": COLOR_GROUP_C,
		"theme_hex": "#FB923C",
		"visual_keyword": "熔岩琥珀 / 原始威压"
	}
}

# 卡牌色相 hex 代码
const SUIT_HEX_RED: String = "#DC2626"
const SUIT_HEX_BLUE: String = "#2563EB"
const SUIT_HEX_GREEN: String = "#16A34A"
const SUIT_HEX_YELLOW: String = "#D97706"
const SUIT_HEX_PURPLE: String = "#9333EA"
const SUIT_HEX_RARE: String = "#1E1B4B"
const SUIT_HEX_ABILITY: String = "#4B5563"

# ==============================================================================
# 2. 全 12 位永恒者 8 张牌库清单权威完整数据表 (PRD 附录 A)
# ==============================================================================
static var _database: Dictionary = {}
static var _code_to_id: Dictionary = {}
static var _initialized: bool = false

static func _ensure_initialized() -> void:
	if _initialized:
		return
	_build_database()
	_initialized = true

static func _build_database() -> void:
	_database.clear()
	_code_to_id.clear()

	# --------------------------------------------------------------------------
	# A 组：天界与自然 (上层行 / 山脉地貌 / 主色 #38BDF8)
	# --------------------------------------------------------------------------
	_register_eternal({
		"id": &"ET_PHOENIX",
		"code": "A-1",
		"name": "凤凰",
		"en_name": "Phoenix",
		"title": "烈焰涅槃之神",
		"group": GROUP_A,
		"row_index": 0,
		"curse_rule": "禁止在场地区域出数字 1",
		"curse_description": "浴火的羽翼焚尽了一切初始，全场所有玩家禁止向场地放置数值为 1 的任何卡牌。",
		"curse_icon": "[ 1 ❌ ]",
		"forbidden_numbers": [1],
		"forbidden_colors": [],
		"forbid_rare_cards": false,
		"forbid_red_green_dual": false,
		"forbid_blue_yellow_dual": false,
		"affected_zone": "FIELD",
		"revival_reward": "★ 1 星",
		"ability_id": &"ABILITY_PHOENIX",
		"ability_name": "不死火鸟之羽",
		"ability_desc": "在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星！",
		"cards": [
			{"color": CardDefinition.CardColor.GREEN, "num": 3},
			{"color": CardDefinition.CardColor.RED, "num": 6},
			{"color": CardDefinition.CardColor.YELLOW, "num": 6},
			{"color": CardDefinition.CardColor.RED, "num": 7},
			{"color": CardDefinition.CardColor.RED, "num": 8},
			{"color": CardDefinition.CardColor.RED, "num": 8},
			{"color": CardDefinition.CardColor.PURPLE, "num": 9},
			{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_PHOENIX", "name": "不死火鸟之羽", "desc": "在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星！"}
		]
	})

	_register_eternal({
		"id": &"ET_MERMAID",
		"code": "A-2",
		"name": "美人鱼",
		"en_name": "Mermaid",
		"title": "潮汐碧浪之灵",
		"group": GROUP_A,
		"row_index": 0,
		"curse_rule": "禁止在场地区域出数字 4",
		"curse_description": "潮汐之音迷乱了心智，全场所有玩家禁止向场地放置数值为 4 的任何卡牌。",
		"curse_icon": "[ 4 ❌ ]",
		"forbidden_numbers": [4],
		"forbidden_colors": [],
		"forbid_rare_cards": false,
		"forbid_red_green_dual": false,
		"forbid_blue_yellow_dual": false,
		"affected_zone": "FIELD",
		"revival_reward": "★ 1 星",
		"ability_id": &"ABILITY_MERMAID",
		"ability_name": "海妖潮汐之泪",
		"ability_desc": "在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星！",
		"cards": [
			{"color": CardDefinition.CardColor.BLUE, "num": 1},
			{"color": CardDefinition.CardColor.GREEN, "num": 2},
			{"color": CardDefinition.CardColor.RED, "num": 5},
			{"color": CardDefinition.CardColor.RED, "num": 5},
			{"color": CardDefinition.CardColor.BLUE, "num": 6},
			{"color": CardDefinition.CardColor.BLUE, "num": 7},
			{"color": CardDefinition.CardColor.BLUE, "num": 7},
			{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_MERMAID", "name": "海妖潮汐之泪", "desc": "在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星！"}
		]
	})

	_register_eternal({
		"id": &"ET_KING",
		"code": "A-3",
		"name": "国王",
		"en_name": "King",
		"title": "荣耀王权之尊",
		"group": GROUP_A,
		"row_index": 0,
		"curse_rule": "禁止在场地区域出数字 6",
		"curse_description": "帝王的敕令封锁了中庸，全场所有玩家禁止向场地放置数值为 6 的任何卡牌。",
		"curse_icon": "[ 6 ❌ ]",
		"forbidden_numbers": [6],
		"forbidden_colors": [],
		"forbid_rare_cards": false,
		"forbid_red_green_dual": false,
		"forbid_blue_yellow_dual": false,
		"affected_zone": "FIELD",
		"revival_reward": "★ 1 星",
		"ability_id": &"ABILITY_KING",
		"ability_name": "先王统御王权",
		"ability_desc": "在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星！",
		"cards": [
			{"color": CardDefinition.CardColor.YELLOW, "num": 1},
			{"color": CardDefinition.CardColor.RED, "num": 3},
			{"color": CardDefinition.CardColor.GREEN, "num": 4},
			{"color": CardDefinition.CardColor.YELLOW, "num": 5},
			{"color": CardDefinition.CardColor.YELLOW, "num": 8},
			{"color": CardDefinition.CardColor.YELLOW, "num": 9},
			{"color": CardDefinition.CardColor.YELLOW, "num": 9},
			{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_KING", "name": "先王统御王权", "desc": "在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星！"}
		]
	})

	_register_eternal({
		"id": &"ET_FAIRY",
		"code": "A-4",
		"name": "妖精",
		"en_name": "Fairy",
		"title": "苍穹幻光之精灵",
		"group": GROUP_A,
		"row_index": 0,
		"curse_rule": "禁止在场地区域出数字 9",
		"curse_description": "妖精的迷雾掩盖了巅峰，全场所有玩家禁止向场地放置数值为 9 的任何卡牌。",
		"curse_icon": "[ 9 ❌ ]",
		"forbidden_numbers": [9],
		"forbidden_colors": [],
		"forbid_rare_cards": false,
		"forbid_red_green_dual": false,
		"forbid_blue_yellow_dual": false,
		"affected_zone": "FIELD",
		"revival_reward": "★ 1 星",
		"ability_id": &"ABILITY_FAIRY",
		"ability_name": "妖精幻境之尘",
		"ability_desc": "在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星！",
		"cards": [
			{"color": CardDefinition.CardColor.BLUE, "num": 1},
			{"color": CardDefinition.CardColor.BLUE, "num": 1},
			{"color": CardDefinition.CardColor.GREEN, "num": 2},
			{"color": CardDefinition.CardColor.RED, "num": 3},
			{"color": CardDefinition.CardColor.GREEN, "num": 6},
			{"color": CardDefinition.CardColor.BLUE, "num": 7},
			{"color": CardDefinition.CardColor.YELLOW, "num": 8},
			{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_FAIRY", "name": "妖精幻境之尘", "desc": "在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星！"}
		]
	})

	# --------------------------------------------------------------------------
	# B 组：幽冥与死灵 (中层行 / 洞穴地貌 / 主色 #C084FC)
	# --------------------------------------------------------------------------
	_register_eternal({
		"id": &"ET_GHOST",
		"code": "B-1",
		"name": "幽灵",
		"en_name": "Ghost",
		"title": "冥府虚妄之灵",
		"group": GROUP_B,
		"row_index": 1,
		"curse_rule": "禁止在场地区域出数字 5 和 7",
		"curse_description": "死灵游荡于缝隙，全场所有玩家禁止向场地放置数值为 5 和 7 的卡牌。",
		"curse_icon": "[ 5 7 ❌ ]",
		"forbidden_numbers": [5, 7],
		"forbidden_colors": [],
		"forbid_rare_cards": false,
		"forbid_red_green_dual": false,
		"forbid_blue_yellow_dual": false,
		"affected_zone": "FIELD",
		"revival_reward": "🎴 抽牌奖励",
		"ability_id": &"ABILITY_GHOST",
		"ability_name": "摄魂洞察",
		"ability_desc": "揭示所有玩家手牌并允许讨论；单人模式下改为每个魔像从各自牌库免费抽 1 张牌。",
		"cards": [
			{"color": CardDefinition.CardColor.GREEN, "num": 2},
			{"color": CardDefinition.CardColor.PURPLE, "num": 2},
			{"color": CardDefinition.CardColor.PURPLE, "num": 3},
			{"color": CardDefinition.CardColor.GREEN, "num": 6},
			{"color": CardDefinition.CardColor.GREEN, "num": 8},
			{"color": CardDefinition.CardColor.PURPLE, "num": 9},
			{"type": CardDefinition.CardType.RARE, "wild": true, "name": "万能神鹿 R 牌", "desc": "通配任意颜色与数值的万能稀有牌"},
			{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_GHOST", "name": "摄魂洞察", "desc": "揭示所有玩家手牌，全队自由讨论手牌；单人魔像各抽 1 张牌。"}
		]
	})

	_register_eternal({
		"id": &"ET_SKELETON",
		"code": "B-2",
		"name": "骷髅",
		"en_name": "Skeleton",
		"title": "不朽白骨统领",
		"group": GROUP_B,
		"row_index": 1,
		"curse_rule": "禁止在场地区域出数字 2 和 8",
		"curse_description": "枯骨敲响了丧钟，全场所有玩家禁止向场地放置数值为 2 和 8 的卡牌。",
		"curse_icon": "[ 2 8 ❌ ]",
		"forbidden_numbers": [2, 8],
		"forbidden_colors": [],
		"forbid_rare_cards": false,
		"forbid_red_green_dual": false,
		"forbid_blue_yellow_dual": false,
		"affected_zone": "FIELD",
		"revival_reward": "+🤍 恢复1心",
		"ability_id": &"ABILITY_SKELETON",
		"ability_name": "亡者复苏之骨",
		"ability_desc": "恢复 1 个已消耗的心心（将 1 个消耗的心心恢复为可用状态）。",
		"cards": [
			{"color": CardDefinition.CardColor.PURPLE, "num": 1},
			{"color": CardDefinition.CardColor.YELLOW, "num": 3},
			{"color": CardDefinition.CardColor.YELLOW, "num": 4},
			{"color": CardDefinition.CardColor.PURPLE, "num": 4},
			{"color": CardDefinition.CardColor.PURPLE, "num": 7},
			{"color": CardDefinition.CardColor.YELLOW, "num": 9},
			{"type": CardDefinition.CardType.RARE, "wild": true, "name": "万能神鹿 R 牌", "desc": "通配任意颜色与数值的万能稀有牌"},
			{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_SKELETON", "name": "亡者复苏之骨", "desc": "恢复 1 个已消耗的心心。"}
		]
	})

	_register_eternal({
		"id": &"ET_WITCH",
		"code": "B-3",
		"name": "女巫",
		"en_name": "Witch",
		"title": "秘术炼金魔女",
		"group": GROUP_B,
		"row_index": 1,
		"curse_rule": "禁止打出稀有卡牌 (R 牌)",
		"curse_description": "邪恶的秘药封锁了奇迹，全场所有玩家禁止在场地区域打出稀有卡牌 (R 牌)。",
		"curse_icon": "[ R 牌 ❌ ]",
		"forbidden_numbers": [],
		"forbidden_colors": [],
		"forbid_rare_cards": true,
		"forbid_red_green_dual": false,
		"forbid_blue_yellow_dual": false,
		"affected_zone": "FIELD",
		"revival_reward": "💎 免费宝石",
		"ability_id": &"ABILITY_WITCH",
		"ability_name": "炼金秘药之釜",
		"ability_desc": "不使用任何手牌，免费合成任意 1 个宝石并供奉解咒（配方 8 除外）。",
		"cards": [
			{"color": CardDefinition.CardColor.BLUE, "num": 2},
			{"color": CardDefinition.CardColor.PURPLE, "num": 3},
			{"color": CardDefinition.CardColor.YELLOW, "num": 4},
			{"color": CardDefinition.CardColor.PURPLE, "num": 5},
			{"color": CardDefinition.CardColor.PURPLE, "num": 6},
			{"color": CardDefinition.CardColor.BLUE, "num": 7},
			{"color": CardDefinition.CardColor.PURPLE, "num": 8},
			{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_WITCH", "name": "炼金秘药之釜", "desc": "不消耗手牌免费合成 1 个宝石并供奉解咒。"}
		]
	})

	_register_eternal({
		"id": &"ET_VAMPIRE",
		"code": "B-4",
		"name": "吸血鬼",
		"en_name": "Vampire",
		"title": "猩红暗夜伯爵",
		"group": GROUP_B,
		"row_index": 1,
		"curse_rule": "禁止打出紫色卡牌",
		"curse_description": "暗夜的诅咒笼罩了虚空，全场所有玩家禁止向场地放置紫色卡牌。",
		"curse_icon": "[ ⬣ 紫 ❌ ]",
		"forbidden_numbers": [],
		"forbidden_colors": [CardDefinition.CardColor.PURPLE],
		"forbid_rare_cards": false,
		"forbid_red_green_dual": false,
		"forbid_blue_yellow_dual": false,
		"affected_zone": "FIELD",
		"revival_reward": "💎 双R牌库",
		"ability_id": &"",
		"ability_name": "狂暴真祖（双R牌）",
		"ability_desc": "吸血鬼无专属能力卡，但专属牌库中包含 2 张万能神鹿稀有卡 (R 牌)！",
		"cards": [
			{"color": CardDefinition.CardColor.BLUE, "num": 1},
			{"color": CardDefinition.CardColor.BLUE, "num": 3},
			{"color": CardDefinition.CardColor.RED, "num": 3},
			{"color": CardDefinition.CardColor.RED, "num": 3},
			{"color": CardDefinition.CardColor.GREEN, "num": 5},
			{"color": CardDefinition.CardColor.YELLOW, "num": 8},
			{"type": CardDefinition.CardType.RARE, "wild": true, "name": "万能神鹿 R 牌", "desc": "通配任意颜色与数值的万能稀有牌"},
			{"type": CardDefinition.CardType.RARE, "wild": true, "name": "万能神鹿 R 牌", "desc": "通配任意颜色与数值的万能稀有牌"}
		]
	})

	# --------------------------------------------------------------------------
	# C 组：深渊与巨兽 (下层行 / 营地地貌 / 主色 #FB923C)
	# --------------------------------------------------------------------------
	_register_eternal({
		"id": &"ET_MEDUSA",
		"code": "C-1",
		"name": "美杜莎",
		"en_name": "Medusa",
		"title": "蛇发石化女皇",
		"group": GROUP_C,
		"row_index": 2,
		"curse_rule": "禁止打出红色与红绿双色卡",
		"curse_description": "石化凝视剥夺了烈火的生机，全场所有玩家禁止向场地放置红色卡牌及红绿双色卡牌。",
		"curse_icon": "[ ▲ 红 ❌ ]",
		"forbidden_numbers": [],
		"forbidden_colors": [CardDefinition.CardColor.RED],
		"forbid_rare_cards": false,
		"forbid_red_green_dual": true,
		"forbid_blue_yellow_dual": false,
		"affected_zone": "FIELD",
		"revival_reward": "🌀 回收卡牌",
		"ability_id": &"ABILITY_MEDUSA",
		"ability_name": "石化之眸",
		"ability_desc": "从弃牌旋涡中将任意 1 张稀有卡 (R 牌) 放回生命之河奖励区。",
		"cards": [
			{"color": CardDefinition.CardColor.YELLOW, "num": 1},
			{"color": CardDefinition.CardColor.GREEN, "num": 2},
			{"color": CardDefinition.CardColor.YELLOW, "num": 3},
			{"color": CardDefinition.CardColor.YELLOW, "num": 4},
			{"color": CardDefinition.CardColor.BLUE, "num": 6},
			{"color": CardDefinition.CardColor.YELLOW, "num": 8},
			{"color": CardDefinition.CardColor.YELLOW, "num": 8},
			{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_MEDUSA", "name": "石化之眸", "desc": "从弃牌旋涡将 1 张稀有 R 牌放回生命之河。"}
		]
	})

	_register_eternal({
		"id": &"ET_MINOTAUR",
		"code": "C-2",
		"name": "米诺陶",
		"en_name": "Minotaur",
		"title": "迷宫狂暴牛魔",
		"group": GROUP_C,
		"row_index": 2,
		"curse_rule": "禁止打出蓝色与蓝黄双色卡",
		"curse_description": "迷宫的巨力撕碎了流水，全场所有玩家禁止向场地放置蓝色卡牌及蓝黄双色卡牌。",
		"curse_icon": "[ ◆ 蓝 ❌ ]",
		"forbidden_numbers": [],
		"forbidden_colors": [CardDefinition.CardColor.BLUE],
		"forbid_rare_cards": false,
		"forbid_red_green_dual": false,
		"forbid_blue_yellow_dual": true,
		"affected_zone": "FIELD",
		"revival_reward": "↔ 卡牌位移",
		"ability_id": &"ABILITY_MINOTAUR",
		"ability_name": "蛮牛撼地置换",
		"ability_desc": "将此卡与场上任意已有数字卡置换，原卡回手，米诺陶留场视为万能神鹿 R 牌（严禁与营地奖励卡置换）。",
		"cards": [
			{"color": CardDefinition.CardColor.RED, "num": 1},
			{"color": CardDefinition.CardColor.GREEN, "num": 2},
			{"color": CardDefinition.CardColor.RED, "num": 4},
			{"color": CardDefinition.CardColor.RED, "num": 4},
			{"color": CardDefinition.CardColor.RED, "num": 5},
			{"color": CardDefinition.CardColor.RED, "num": 9},
			{"color": CardDefinition.CardColor.RED, "num": 9},
			{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_MINOTAUR", "name": "蛮牛撼地置换", "desc": "与场上卡牌交换，米诺陶留场视为 Wild R 牌。"}
		]
	})

	_register_eternal({
		"id": &"ET_KRAKEN",
		"code": "C-3",
		"name": "克拉肯",
		"en_name": "Kraken",
		"title": "深海巨触魔神",
		"group": GROUP_C,
		"row_index": 2,
		"curse_rule": "禁止打出绿色与红绿双色卡",
		"curse_description": "海渊的触须绞碎了大地，全场所有玩家禁止向场地放置绿色卡牌及红绿双色卡牌。",
		"curse_icon": "[ ✚ 绿 ❌ ]",
		"forbidden_numbers": [],
		"forbidden_colors": [CardDefinition.CardColor.GREEN],
		"forbid_rare_cards": false,
		"forbid_red_green_dual": true,
		"forbid_blue_yellow_dual": false,
		"affected_zone": "FIELD",
		"revival_reward": "≈ 河流强化",
		"ability_id": &"ABILITY_KRAKEN",
		"ability_name": "深渊巨触捞取",
		"ability_desc": "从生命之河中将任意 2 张卡牌拿入手牌。",
		"cards": [
			{"color": CardDefinition.CardColor.YELLOW, "num": 2},
			{"color": CardDefinition.CardColor.BLUE, "num": 4},
			{"color": CardDefinition.CardColor.YELLOW, "num": 5},
			{"color": CardDefinition.CardColor.YELLOW, "num": 5},
			{"color": CardDefinition.CardColor.YELLOW, "num": 7},
			{"color": CardDefinition.CardColor.YELLOW, "num": 7},
			{"color": CardDefinition.CardColor.YELLOW, "num": 9},
			{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_KRAKEN", "name": "深渊巨触捞取", "desc": "将生命之河中任意 2 张卡牌拿入手牌。"}
		]
	})

	_register_eternal({
		"id": &"ET_MUMMY",
		"code": "C-4",
		"name": "木乃伊",
		"en_name": "Mummy",
		"title": "沙漠金棺法老",
		"group": GROUP_C,
		"row_index": 2,
		"curse_rule": "禁止打出黄色与蓝黄双色卡",
		"curse_description": "死寂的黄沙掩埋了日轮，全场所有玩家禁止向场地放置黄色卡牌及蓝黄双色卡牌。",
		"curse_icon": "[ ● 黄 ❌ ]",
		"forbidden_numbers": [],
		"forbidden_colors": [CardDefinition.CardColor.YELLOW],
		"forbid_rare_cards": false,
		"forbid_red_green_dual": false,
		"forbid_blue_yellow_dual": true,
		"affected_zone": "FIELD",
		"revival_reward": "🎴 掠取抽牌",
		"ability_id": &"ABILITY_MUMMY",
		"ability_name": "法老亡魂引渡",
		"ability_desc": "从任意玩家牌库连续抽取 3 张卡牌加入当前手牌。",
		"cards": [
			{"color": CardDefinition.CardColor.BLUE, "num": 1},
			{"color": CardDefinition.CardColor.RED, "num": 1},
			{"color": CardDefinition.CardColor.GREEN, "num": 3},
			{"color": CardDefinition.CardColor.RED, "num": 5},
			{"color": CardDefinition.CardColor.BLUE, "num": 6},
			{"color": CardDefinition.CardColor.BLUE, "num": 7},
			{"color": CardDefinition.CardColor.YELLOW, "num": 8},
			{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_MUMMY", "name": "法老亡魂引渡", "desc": "从任意玩家牌库抽取 3 张卡牌加入手牌。"}
		]
	})

static func _register_eternal(data: Dictionary) -> void:
	var et_id: StringName = data["id"]
	var code: String = data["code"]
	var group: StringName = data["group"]

	# 补齐组别派生字段
	var grp_info: Dictionary = GROUP_INFOS.get(group, {})
	data["group_name"] = grp_info.get("name", "")
	data["theme_color"] = grp_info.get("theme_color", Color.WHITE)
	data["theme_hex"] = grp_info.get("theme_hex", "#FFFFFF")

	# 格式化 deck_spec 卡牌信息
	var raw_cards: Array = data.get("cards", [])
	var formatted_deck: Array[Dictionary] = []
	for i in range(raw_cards.size()):
		var c_spec: Dictionary = raw_cards[i]
		var c_type: int = c_spec.get("type", CardDefinition.CardType.NUMBER)
		var col_enum: CardDefinition.CardColor = c_spec.get("color", CardDefinition.CardColor.NONE)
		var num: int = c_spec.get("num", 0)
		var is_rare: bool = (c_type == CardDefinition.CardType.RARE or c_spec.get("wild", false))
		var is_ab: bool = (c_type == CardDefinition.CardType.ABILITY)

		var item := {
			"index": i,
			"card_type": c_type,
			"color": col_enum,
			"num": num,
			"is_rare": is_rare,
			"is_ability": is_ab,
			"ability_id": c_spec.get("ability", &""),
			"name": c_spec.get("name", ""),
			"desc": c_spec.get("desc", ""),
			"color_name": _get_color_name(col_enum, is_rare, is_ab),
			"color_hex": _get_color_hex(col_enum, is_rare, is_ab),
			"symbol": _get_color_symbol(col_enum, is_rare, is_ab),
			"label": _get_card_label(num, is_rare, is_ab),
			"full_title": _get_card_full_title(col_enum, num, is_rare, is_ab, c_spec.get("name", ""))
		}
		formatted_deck.append(item)

	data["deck_spec"] = formatted_deck
	_database[et_id] = data
	_code_to_id[code] = et_id

# ==============================================================================
# 3. 辅助格式化方法
# ==============================================================================
static func _get_color_name(col: CardDefinition.CardColor, is_rare: bool, is_ab: bool) -> String:
	if is_rare:
		return "稀有"
	if is_ab:
		return "专属"
	match col:
		CardDefinition.CardColor.RED: return "红"
		CardDefinition.CardColor.BLUE: return "蓝"
		CardDefinition.CardColor.GREEN: return "绿"
		CardDefinition.CardColor.YELLOW: return "黄"
		CardDefinition.CardColor.PURPLE: return "紫"
		_: return "无"

static func _get_color_hex(col: CardDefinition.CardColor, is_rare: bool, is_ab: bool) -> String:
	if is_rare:
		return SUIT_HEX_RARE
	if is_ab:
		return SUIT_HEX_ABILITY
	match col:
		CardDefinition.CardColor.RED: return SUIT_HEX_RED
		CardDefinition.CardColor.BLUE: return SUIT_HEX_BLUE
		CardDefinition.CardColor.GREEN: return SUIT_HEX_GREEN
		CardDefinition.CardColor.YELLOW: return SUIT_HEX_YELLOW
		CardDefinition.CardColor.PURPLE: return SUIT_HEX_PURPLE
		_: return "#6B7280"

static func _get_color_symbol(col: CardDefinition.CardColor, is_rare: bool, is_ab: bool) -> String:
	if is_rare:
		return "💎"
	if is_ab:
		return "✦"
	match col:
		CardDefinition.CardColor.RED: return "▲"
		CardDefinition.CardColor.BLUE: return "◆"
		CardDefinition.CardColor.GREEN: return "✚"
		CardDefinition.CardColor.YELLOW: return "●"
		CardDefinition.CardColor.PURPLE: return "⬣"
		_: return "•"

static func _get_card_label(num: int, is_rare: bool, is_ab: bool) -> String:
	if is_rare:
		return "R"
	if is_ab:
		return "专属"
	return str(num)

static func _get_card_full_title(col: CardDefinition.CardColor, num: int, is_rare: bool, is_ab: bool, ab_name: String) -> String:
	if is_rare:
		return "万能神灵鹿 R 牌"
	if is_ab:
		return "专属能力: " + (ab_name if ab_name != "" else "专属能力卡")
	var c_name = _get_color_name(col, false, false)
	return "%s色 %d" % [c_name, num]

# ==============================================================================
# 4. 核心查询 API (面向 Core 引擎与 UI 视图)
# ==============================================================================

## 依据 eternal_id (如 &"ET_PHOENIX") 或编号代码 (如 "A-1") 查询完整神明数据
static func get_eternal(id_or_code: Variant) -> Dictionary:
	_ensure_initialized()
	if id_or_code is StringName:
		return _database.get(id_or_code, {})
	elif id_or_code is String:
		var s: String = id_or_code
		if s.begins_with("ET_"):
			return _database.get(StringName(s), {})
		var matched_id: StringName = _code_to_id.get(s.to_upper(), &"")
		if matched_id != &"":
			return _database.get(matched_id, {})
		return _database.get(StringName(s), {})
	return {}

## 判断是否存在指定永恒者
static func has_eternal(id_or_code: Variant) -> bool:
	_ensure_initialized()
	return not get_eternal(id_or_code).is_empty()

## 获取全部 12 位永恒者完整元数据列表
static func get_all_eternals() -> Array[Dictionary]:
	_ensure_initialized()
	var list: Array[Dictionary] = []
	for et_id in _database.keys():
		list.append(_database[et_id])
	return list

## 获取全部永恒者 ID 列表 (共 12 个 StringName)
static func get_all_ids() -> Array[StringName]:
	_ensure_initialized()
	var ids: Array[StringName] = []
	for et_id in _database.keys():
		ids.append(et_id)
	return ids

## 获取全部永恒者编号代码列表 (A-1 ~ C-4)
static func get_all_codes() -> Array[String]:
	_ensure_initialized()
	var codes: Array[String] = []
	for c in _code_to_id.keys():
		codes.append(c)
	codes.sort()
	return codes

## 依据组别 (A / B / C) 获取该组 4 位永恒者列表
static func get_eternals_by_group(group: Variant) -> Array[Dictionary]:
	_ensure_initialized()
	var g_name := StringName(group)
	var list: Array[Dictionary] = []
	for et_id in _database.keys():
		var data: Dictionary = _database[et_id]
		if data.get("group") == g_name:
			list.append(data)
	return list

## 获取指定组别的基准主题色 (Sky Cyan / Spectral Violet / Abyssal Coral)
static func get_group_color(group: Variant) -> Color:
	var g_name := StringName(group)
	match g_name:
		GROUP_A: return COLOR_GROUP_A
		GROUP_B: return COLOR_GROUP_B
		GROUP_C: return COLOR_GROUP_C
		_: return Color.WHITE

## 获取指定组别的中文名称
static func get_group_name(group: Variant) -> String:
	var g_name := StringName(group)
	var info: Dictionary = GROUP_INFOS.get(g_name, {})
	return info.get("name", "未知阵营")

## 获取指定永恒者 8 张牌库清单 (结构化数组，直接供 UI DeckGridVisualizer 渲染)
static func get_deck_spec(id_or_code: Variant) -> Array[Dictionary]:
	var data := get_eternal(id_or_code)
	var res: Array[Dictionary] = []
	var raw = data.get("deck_spec", [])
	for item in raw:
		res.append(item)
	return res

## 获取卡牌本体下半部 2x4 微缩色块点阵所需轻量数据 (8 个字典)
static func get_deck_chips_data(id_or_code: Variant) -> Array[Dictionary]:
	var deck := get_deck_spec(id_or_code)
	var chips: Array[Dictionary] = []
	for c in deck:
		chips.append({
			"color_hex": c["color_hex"],
			"label": c["label"],
			"is_rare": c["is_rare"],
			"is_ability": c["is_ability"]
		})
	return chips
