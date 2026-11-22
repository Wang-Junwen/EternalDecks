# 关卡对局运行上下文配置模型 (继承 RefCounted，无 UI 依赖，统筹人数模式与特化开局参数)
class_name StageRunConfig
extends RefCounted

enum GameMode {
	SOLO_GOLEMS,           # 官方单人模式 (魔像崛起: 1人控3魔像, 主3次2, 沟通圆片免费抓牌)
	MULTIPLAYER_PASS_PLAY  # 本地多人合作模式 (Pass-and-Play: 2~4人, 手牌全私密各3张)
}

var game_mode: GameMode = GameMode.SOLO_GOLEMS
var player_count: int = 3         # 席位/玩家数量 (单人魔像为 3; 多人模式为 2, 3, 4)
var stage_id: StringName = &"STAGE_A_NATURE_STAR"
var starting_deck_size: int = 5    # 起始牌库深度 (2人模式为 7，其余为 5)
var main_seat_hand_limit: int = 3  # 主魔像/多人模式玩家手牌上限为 3
var sub_seat_hand_limit: int = 2   # 单人模式次要魔像为 2，多人模式为 3
var total_jewels_in_bank: int = 6  # 宝石工坊初始储备 (3人模式与单人模式为 6，2人/4人模式为 8)
var target_stars: int = 4          # 胜利所需目标星星数 (4 颗)
var total_available_stars: int = 6 # 关卡可获得星星总数 (6 颗)

# 各席位专属配置列表 (Array[Dictionary]，包含 name, hand_limit, insight_tokens, primary_color)
var seat_configs: Array = []

func _init() -> void:
	game_mode = GameMode.SOLO_GOLEMS
	player_count = 3
	stage_id = &"STAGE_A_NATURE_STAR"
	starting_deck_size = 5
	main_seat_hand_limit = 3
	sub_seat_hand_limit = 2
	total_jewels_in_bank = 6
	target_stars = 4
	total_available_stars = 6
	seat_configs = []

# 创建单人探索 (魔像崛起) 配置
static func create_solo_golems(p_stage_id: StringName = &"STAGE_A_NATURE_STAR") -> StageRunConfig:
	var cfg = StageRunConfig.new()
	cfg.game_mode = GameMode.SOLO_GOLEMS
	cfg.player_count = 3
	cfg.stage_id = p_stage_id
	cfg.starting_deck_size = 5
	cfg.main_seat_hand_limit = 3
	cfg.sub_seat_hand_limit = 2
	cfg.total_jewels_in_bank = 6 # 单人魔像采用 3 人宝石板块 (6 颗宝石)
	cfg.seat_configs = [
		{
			"seat_id": 0,
			"name": "Golem A (主要魔像)",
			"hand_limit": 3,
			"insight_tokens": 2,
			"color": CardDefinition.CardColor.RED
		},
		{
			"seat_id": 1,
			"name": "Golem B (次要魔像)",
			"hand_limit": 2,
			"insight_tokens": 2,
			"color": CardDefinition.CardColor.BLUE
		},
		{
			"seat_id": 2,
			"name": "Golem C (次要魔像)",
			"hand_limit": 2,
			"insight_tokens": 2,
			"color": CardDefinition.CardColor.GREEN
		}
	]
	return cfg

# 创建本地多人合作配置 (支持 2、3、4 人局)
static func create_multiplayer(
	p_count: int,
	p_stage_id: StringName = &"STAGE_A_NATURE_STAR"
) -> StageRunConfig:
	var count = clampi(p_count, 2, 4)
	var cfg = StageRunConfig.new()
	cfg.game_mode = GameMode.MULTIPLAYER_PASS_PLAY
	cfg.player_count = count
	cfg.stage_id = p_stage_id
	cfg.main_seat_hand_limit = 3
	cfg.sub_seat_hand_limit = 3

	match count:
		2:
			# 2 人局: 7 张牌库 (主色 5 张 + 第二副颜色随机 2 张垫底，其余 3 张移出), 标准 8 颗宝石
			cfg.starting_deck_size = 7
			cfg.total_jewels_in_bank = 8
			cfg.seat_configs = [
				{
					"seat_id": 0,
					"name": "Player 1",
					"hand_limit": 3,
					"insight_tokens": 0,
					"color": CardDefinition.CardColor.RED,
					"secondary_color": CardDefinition.CardColor.GREEN
				},
				{
					"seat_id": 1,
					"name": "Player 2",
					"hand_limit": 3,
					"insight_tokens": 0,
					"color": CardDefinition.CardColor.BLUE,
					"secondary_color": CardDefinition.CardColor.YELLOW
				}
			]
		3:
			# 3 人局: 各 5 张单色起始牌, 3 人宝石板块 (共 6 颗宝石，防牌库枯竭)
			cfg.starting_deck_size = 5
			cfg.total_jewels_in_bank = 6
			cfg.seat_configs = [
				{
					"seat_id": 0,
					"name": "Player 1",
					"hand_limit": 3,
					"insight_tokens": 0,
					"color": CardDefinition.CardColor.RED
				},
				{
					"seat_id": 1,
					"name": "Player 2",
					"hand_limit": 3,
					"insight_tokens": 0,
					"color": CardDefinition.CardColor.BLUE
				},
				{
					"seat_id": 2,
					"name": "Player 3",
					"hand_limit": 3,
					"insight_tokens": 0,
					"color": CardDefinition.CardColor.GREEN
				}
			]
		4:
			# 4 人局: 4 副颜色全开各 5 张 (红、蓝、绿、黄), 标准 8 颗宝石
			cfg.starting_deck_size = 5
			cfg.total_jewels_in_bank = 8
			cfg.seat_configs = [
				{
					"seat_id": 0,
					"name": "Player 1",
					"hand_limit": 3,
					"insight_tokens": 0,
					"color": CardDefinition.CardColor.RED
				},
				{
					"seat_id": 1,
					"name": "Player 2",
					"hand_limit": 3,
					"insight_tokens": 0,
					"color": CardDefinition.CardColor.BLUE
				},
				{
					"seat_id": 2,
					"name": "Player 3",
					"hand_limit": 3,
					"insight_tokens": 0,
					"color": CardDefinition.CardColor.GREEN
				},
				{
					"seat_id": 3,
					"name": "Player 4",
					"hand_limit": 3,
					"insight_tokens": 0,
					"color": CardDefinition.CardColor.YELLOW
				}
			]

	return cfg
