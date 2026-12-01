# 关卡对局运行上下文配置模型 (继承 RefCounted，无 UI 依赖，统筹人数模式、难度梯度与特化开局参数)
class_name StageRunConfig
extends RefCounted

## 游戏主模式
enum GameMode {
	SOLO_GOLEMS,           # 官方单人模式 (魔像崛起: 1人控3魔像, 主3次2, 沟通圆片免费抓牌)
	MULTIPLAYER_PASS_PLAY  # 本地多人合作模式 (Pass-and-Play: 2~4人, 手牌全私密各3张)
}

## 关卡难度梯度 (遵循官方 4 级难度标准)
enum Difficulty {
	NOVICE,    # 新手 (Novice) - 静态地形，3 颗可用心心，全额保留 R 牌，未移除永恒者
	STANDARD,  # 标准 (Standard) - 下层动态场地卡轮换，3 颗心心，全额保留 R 牌
	VETERAN,   # 资深 (Veteran / Advanced) - 中下两层双动态场地轮换，2 颗心心
	EXPERT     # 专业 (Expert) - 中下双动态场地，2 颗心心，剔除 R 牌替换为紫色星星卡
}

# 别名兼容 PRD 中部分 ADVANCED 的表述
const ADVANCED: Difficulty = Difficulty.VETERAN

var game_mode: GameMode = GameMode.SOLO_GOLEMS
var difficulty: Difficulty = Difficulty.NOVICE
var player_count: int = 3         # 席位/玩家数量 (单人魔像为 3; 多人模式为 2, 3, 4)
var stage_id: StringName = &"STAGE_A_NATURE_STAR"
var starting_deck_size: int = 5    # 起始牌库深度 (2人模式为 7，其余为 5)
var main_seat_hand_limit: int = 3  # 主魔像/多人模式玩家手牌上限为 3
var sub_seat_hand_limit: int = 2   # 单人模式次要魔像为 2，多人模式为 3
var total_jewels_in_bank: int = 6  # 宝石工坊初始储备 (3人模式与单人模式为 6，2人/4人模式为 8)
var initial_hearts: int = 3        # 初始可用心心数 (新手/标准为 3，资深/专业为 2)
var max_hearts: int = 3            # 心心最大上限 (新手/标准为 3，资深/专业为 2)
var removed_eternals_count: int = 0# 移除的永恒者数量 (新手难度为 0: 未移除永恒者)
var has_r_cards_pool: bool = true  # 河流奖励区是否配置 3 张神鹿 R 牌 (专业难度剔除)
var dynamic_terrain_middle: bool = false # 中层是否使用动态场地卡堆 (资深/专业为 true)
var dynamic_terrain_bottom: bool = false # 下层是否使用动态场地卡堆 (标准/资深/专业为 true)
var target_stars: int = 4          # 胜利所需目标星星数 (4 颗)
var total_available_stars: int = 6 # 关卡可获得星星总数 (6 颗)
var randomize_eternals: bool = false # 是否使用 4 面骰随机剔除永恒者 (4 选 3)

# 各席位专属配置列表 (Array[SeatConfig])
var seat_configs: Array[SeatConfig] = []

func _init() -> void:
	game_mode = GameMode.SOLO_GOLEMS
	difficulty = Difficulty.NOVICE
	player_count = 3
	stage_id = &"STAGE_A_NATURE_STAR"
	starting_deck_size = 5
	main_seat_hand_limit = 3
	sub_seat_hand_limit = 2
	total_jewels_in_bank = 6
	initial_hearts = 3
	max_hearts = 3
	removed_eternals_count = 0
	has_r_cards_pool = true
	dynamic_terrain_middle = false
	dynamic_terrain_bottom = false
	target_stars = 4
	total_available_stars = 6
	seat_configs.clear()
	recalculate_parameters()

## 重新计算难度与人数模式的联合参数
func recalculate_parameters() -> void:
	# 1. 难度维度：心心与生命上限
	match difficulty:
		Difficulty.NOVICE, Difficulty.STANDARD:
			initial_hearts = 3
			max_hearts = 3
		Difficulty.VETERAN, Difficulty.EXPERT:
			initial_hearts = 2
			max_hearts = 2

	# 2. 难度维度：永恒者移除规则 (新手难度: 0，未移除永恒者)
	match difficulty:
		Difficulty.NOVICE:
			removed_eternals_count = 0
		Difficulty.STANDARD:
			removed_eternals_count = 0
		Difficulty.VETERAN:
			removed_eternals_count = 0
		Difficulty.EXPERT:
			removed_eternals_count = 0

	# 3. 难度维度：河流奖励池神鹿 R 牌
	match difficulty:
		Difficulty.EXPERT:
			has_r_cards_pool = false # 剔除 R 牌，替换为紫色星星卡
		_:
			has_r_cards_pool = true

	# 4. 难度维度：场地动态机制
	match difficulty:
		Difficulty.NOVICE:
			dynamic_terrain_middle = false
			dynamic_terrain_bottom = false
		Difficulty.STANDARD:
			dynamic_terrain_middle = false
			dynamic_terrain_bottom = true
		Difficulty.VETERAN, Difficulty.EXPERT:
			dynamic_terrain_middle = true
			dynamic_terrain_bottom = true

	# 5. 人数维度：宝石工坊储备与起始牌库深度
	if game_mode == GameMode.SOLO_GOLEMS or player_count == 3:
		total_jewels_in_bank = 6 # 单人魔像与 3 人模式采用 6 颗稀缺宝石
		starting_deck_size = 5
	elif player_count == 2:
		total_jewels_in_bank = 8 # 2 人模式为 8 颗宝石，起始牌库 7 张
		starting_deck_size = 7
	elif player_count == 4:
		total_jewels_in_bank = 8 # 4 人模式为 8 颗宝石，起始牌库 5 张
		starting_deck_size = 5

## 设置难度并自动刷新联合参数
func apply_difficulty(p_diff: Difficulty) -> void:
	difficulty = p_diff
	recalculate_parameters()

# 创建单人探索 (魔像崛起) 配置
static func create_solo(
	p_stage_id: StringName = &"STAGE_A_NATURE_STAR",
	p_difficulty: Difficulty = Difficulty.NOVICE
) -> StageRunConfig:
	return create_solo_golems(p_stage_id, p_difficulty)

static func create_solo_golems(
	p_stage_id: StringName = &"STAGE_A_NATURE_STAR",
	p_difficulty: Difficulty = Difficulty.NOVICE
) -> StageRunConfig:
	var cfg = StageRunConfig.new()
	cfg.game_mode = GameMode.SOLO_GOLEMS
	cfg.difficulty = p_difficulty
	cfg.player_count = 3
	cfg.stage_id = p_stage_id
	cfg.starting_deck_size = 5
	cfg.main_seat_hand_limit = 3
	cfg.sub_seat_hand_limit = 2
	cfg.recalculate_parameters()
	cfg.seat_configs.assign([
		SeatConfig.create(0, "Golem A (主要魔像)", 3, 2, CardDefinition.CardColor.RED),
		SeatConfig.create(1, "Golem B (次要魔像)", 2, 2, CardDefinition.CardColor.BLUE),
		SeatConfig.create(2, "Golem C (次要魔像)", 2, 2, CardDefinition.CardColor.GREEN)
	])
	return cfg

# 创建本地多人合作配置 (支持 2、3、4 人局与四级难度)
static func create_multiplayer(
	p_count: int,
	p_stage_id: StringName = &"STAGE_A_NATURE_STAR",
	p_difficulty: Difficulty = Difficulty.NOVICE
) -> StageRunConfig:
	var count = clampi(p_count, 2, 4)
	var cfg = StageRunConfig.new()
	cfg.game_mode = GameMode.MULTIPLAYER_PASS_PLAY
	cfg.difficulty = p_difficulty
	cfg.player_count = count
	cfg.stage_id = p_stage_id
	cfg.main_seat_hand_limit = 3
	cfg.sub_seat_hand_limit = 3
	cfg.recalculate_parameters()

	match count:
		2:
			# 2 人局: 7 张牌库 (主色 5 张 + 第二副颜色随机 2 张垫底，其余 3 张移出), 标准 8 颗宝石
			cfg.seat_configs.assign([
				SeatConfig.create(0, "Player 1", 3, 0, CardDefinition.CardColor.RED, CardDefinition.CardColor.GREEN),
				SeatConfig.create(1, "Player 2", 3, 0, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.YELLOW)
			])
		3:
			# 3 人局: 各 5 张单色起始牌, 3 人宝石板块 (共 6 颗宝石，防牌库枯竭)
			cfg.seat_configs.assign([
				SeatConfig.create(0, "Player 1", 3, 0, CardDefinition.CardColor.RED),
				SeatConfig.create(1, "Player 2", 3, 0, CardDefinition.CardColor.BLUE),
				SeatConfig.create(2, "Player 3", 3, 0, CardDefinition.CardColor.GREEN)
			])
		4:
			# 4 人局: 4 副颜色全开各 5 张 (红、蓝、绿、黄), 标准 8 颗宝石
			cfg.seat_configs.assign([
				SeatConfig.create(0, "Player 1", 3, 0, CardDefinition.CardColor.RED),
				SeatConfig.create(1, "Player 2", 3, 0, CardDefinition.CardColor.BLUE),
				SeatConfig.create(2, "Player 3", 3, 0, CardDefinition.CardColor.GREEN),
				SeatConfig.create(3, "Player 4", 3, 0, CardDefinition.CardColor.YELLOW)
			])

	return cfg

## 获取难度英文代号字符串
static func get_difficulty_name(diff: Difficulty) -> String:
	match diff:
		Difficulty.NOVICE:
			return "NOVICE"
		Difficulty.STANDARD:
			return "STANDARD"
		Difficulty.VETERAN:
			return "VETERAN"
		Difficulty.EXPERT:
			return "EXPERT"
		_:
			return "NOVICE"

## 获取难度中文展示名称
static func get_difficulty_display_name(diff: Difficulty) -> String:
	match diff:
		Difficulty.NOVICE:
			return "新手模式 (Novice)"
		Difficulty.STANDARD:
			return "标准模式 (Standard)"
		Difficulty.VETERAN:
			return "资深模式 (Veteran)"
		Difficulty.EXPERT:
			return "专业模式 (Expert)"
		_:
			return "新手模式"

## 将变体（整型、浮点、字符串）安全解析为 Difficulty 枚举
static func parse_difficulty(val: Variant) -> Difficulty:
	if val is int or val is float:
		var i: int = int(val)
		if i in [Difficulty.NOVICE, Difficulty.STANDARD, Difficulty.VETERAN, Difficulty.EXPERT]:
			return i as Difficulty
		return Difficulty.NOVICE
	elif val is String or val is StringName:
		var s: String = String(val).to_upper().strip_edges()
		match s:
			"NOVICE", "0":
				return Difficulty.NOVICE
			"STANDARD", "1":
				return Difficulty.STANDARD
			"VETERAN", "ADVANCED", "2":
				return Difficulty.VETERAN
			"EXPERT", "3":
				return Difficulty.EXPERT
			_:
				return Difficulty.NOVICE
	return Difficulty.NOVICE

## 序列化字典
func to_dict() -> Dictionary:
	var serialized_seats: Array[Dictionary] = []
	for s_cfg in seat_configs:
		if s_cfg != null:
			serialized_seats.append(s_cfg.to_dict())
	return {
		"game_mode": int(game_mode),
		"difficulty": int(difficulty),
		"difficulty_name": get_difficulty_name(difficulty),
		"player_count": player_count,
		"stage_id": String(stage_id),
		"starting_deck_size": starting_deck_size,
		"main_seat_hand_limit": main_seat_hand_limit,
		"sub_seat_hand_limit": sub_seat_hand_limit,
		"total_jewels_in_bank": total_jewels_in_bank,
		"initial_hearts": initial_hearts,
		"max_hearts": max_hearts,
		"removed_eternals_count": removed_eternals_count,
		"has_r_cards_pool": has_r_cards_pool,
		"dynamic_terrain_middle": dynamic_terrain_middle,
		"dynamic_terrain_bottom": dynamic_terrain_bottom,
		"target_stars": target_stars,
		"total_available_stars": total_available_stars,
		"randomize_eternals": randomize_eternals,
		"seat_configs": serialized_seats
	}

## 从字典还原
static func from_dict(data: Dictionary) -> StageRunConfig:
	var cfg = StageRunConfig.new()
	cfg.game_mode = int(data.get("game_mode", GameMode.SOLO_GOLEMS)) as GameMode
	cfg.difficulty = parse_difficulty(data.get("difficulty", Difficulty.NOVICE))
	cfg.player_count = int(data.get("player_count", 3))
	cfg.stage_id = StringName(data.get("stage_id", "STAGE_A_NATURE_STAR"))
	cfg.starting_deck_size = int(data.get("starting_deck_size", 5))
	cfg.main_seat_hand_limit = int(data.get("main_seat_hand_limit", 3))
	cfg.sub_seat_hand_limit = int(data.get("sub_seat_hand_limit", 2))
	cfg.target_stars = int(data.get("target_stars", 4))
	cfg.total_available_stars = int(data.get("total_available_stars", 6))
	var raw_seats: Array = data.get("seat_configs", [])
	var typed_seats: Array[SeatConfig] = []
	for item in raw_seats:
		if item is SeatConfig:
			typed_seats.append((item as SeatConfig).duplicate_config())
		elif item is Dictionary:
			typed_seats.append(SeatConfig.from_dict(item as Dictionary))
	cfg.seat_configs = typed_seats
	cfg.recalculate_parameters()
	# 在 recalculate_parameters() 之后保留持久化的开关与派生参数，防止被默认值覆盖
	cfg.randomize_eternals = bool(data.get("randomize_eternals", false))
	if data.has("has_r_cards_pool"):
		cfg.has_r_cards_pool = bool(data.get("has_r_cards_pool"))
	if data.has("dynamic_terrain_middle"):
		cfg.dynamic_terrain_middle = bool(data.get("dynamic_terrain_middle"))
	if data.has("dynamic_terrain_bottom"):
		cfg.dynamic_terrain_bottom = bool(data.get("dynamic_terrain_bottom"))
	if data.has("removed_eternals_count"):
		cfg.removed_eternals_count = int(data.get("removed_eternals_count"))
	if data.has("total_jewels_in_bank"):
		cfg.total_jewels_in_bank = int(data.get("total_jewels_in_bank"))
	if data.has("initial_hearts"):
		cfg.initial_hearts = int(data.get("initial_hearts"))
	if data.has("max_hearts"):
		cfg.max_hearts = int(data.get("max_hearts"))
	return cfg
