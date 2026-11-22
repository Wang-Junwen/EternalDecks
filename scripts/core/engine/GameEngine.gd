# 游戏引擎对局总控门面 (继承 RefCounted，无 UI 依赖，严格对齐官方 27 张说明书母本与 BUG-004 规范)
class_name GameEngine
extends RefCounted

var state: GameState
var events: GameEvents
var lifecycle: TurnLifecycleManager

var game_state: GameState:
	get:
		return state

var turn_manager: TurnLifecycleManager:
	get:
		return lifecycle

func _init() -> void:
	events = GameEvents.new()
	state = GameState.new()
	lifecycle = TurnLifecycleManager.new(state, events)

# 初始化 Stage A: Nature Star 对局 (支持单人魔像模式与 2~4 人本地多人合作模式)
# 参数 config_or_mode 可为:
#   1. StageRunConfig 实例 (推荐)
#   2. GameState.GameMode 枚举 (向后兼容)
#   3. null (默认单人魔像模式)
func initialize_stage_a(
	config_or_mode: Variant = null,
	seed_val: int = 0
) -> GameState:
	state = GameState.new()
	state.stage_id = &"STAGE_A_NATURE_STAR"
	state.set_seed(seed_val)
	lifecycle = TurnLifecycleManager.new(state, events)

	# 1. 解析对局运行配置 (StageRunConfig)
	var config: StageRunConfig = _resolve_run_config(config_or_mode)
	state.run_config = config
	state.game_mode = GameState.GameMode.SOLO_GOLEMS if config.game_mode == StageRunConfig.GameMode.SOLO_GOLEMS else GameState.GameMode.PASS_AND_PLAY

	# 2. 官方资源初始化 (心心依据难度梯度配置 2 或 3 颗，宝石工坊依据人数差异化配置 6 或 8 颗，目标 4 颗黄金星)
	state.resources = GameResources.new(
		config.initial_hearts,
		config.total_jewels_in_bank,
		0,
		config.max_hearts
	)
	state.resources.target_stars = config.target_stars

	# 3. 初始化席位 (单人模式 3 魔像 / 多人模式 2~4 位玩家)
	state.players.clear()
	for s_cfg in config.seat_configs:
		var p_seat: int = int(s_cfg.get("seat_id", state.players.size()))
		var p_name: String = String(s_cfg.get("name", "Seat %d" % p_seat))
		var p_hand_limit: int = int(s_cfg.get("hand_limit", 3))
		var p_tokens: int = int(s_cfg.get("insight_tokens", 0))
		state.players.append(PlayerState.new(p_seat, p_name, p_hand_limit, p_tokens))

	# 4. 初始化场域 (标准模式下层行混洗 4 张进阶场地牌堆)
	state.field = FieldState.new()
	if config.dynamic_terrain_bottom:
		state.field.setup_standard_mode_terrains(state.rng)

	# 5. 构建 Stage A 9 位永恒者阵容与待复苏牌叠
	_init_stage_a_eternals(state)

	# 6. 构建与分发各模式起始牌组 (含 2 人局 7 张牌库垫底算法)
	_init_starter_decks_by_mode(state, config)

	# 7. 初始抽牌入各席位手牌
	for p in state.players:
		var draw_target: int = p.hand_size_limit
		for _d in range(draw_target):
			if not p.draw_pile.is_empty():
				var cid: int = p.draw_pile[0]
				CardZones.move_card(state, cid, CardInstance.Zone.PLAYER_HAND, {"seat_id": p.seat_id})

	# 8. 启动第一回合 (自动执行席位合法性前检)
	lifecycle.start_turn()

	return state

# 执行操作命令
func execute_command(cmd: GameCommand) -> ValidationResult:
	return lifecycle.execute_action(cmd)

# 获取当前激活席位的所有合法行动
func get_legal_actions() -> Array[GameCommand]:
	return RuleEngine.get_legal_actions(state, state.current_seat_id)

# 获取权威全局状态
func get_state() -> GameState:
	return state

# 获取事件信号中心
func get_events() -> GameEvents:
	return events

# 供奉/安抚永恒者诅咒 (消耗 1 颗宝石)
func appease_curse(curse_or_et_id: StringName) -> bool:
	if state == null or state.resources.jewel_count <= 0:
		return false
	for et_id in state.eternals:
		var et: EternalState = state.eternals[et_id]
		if et.eternal_id == curse_or_et_id:
			if et.status == EternalState.Status.REVIVED:
				if state.resources.spend_jewel(1):
					et.purify()
					events.eternal_curse_appeased.emit(et.eternal_id)
					ObjectiveTracker.evaluate_stars(state, events)
					return true
	return false

# 门面方法：增获黄金星星 (CF-03 兼容)
func gain_star(amount: int = 1) -> void:
	if state != null and state.resources != null:
		state.resources.gain_star(amount)

# 解析传入的配置或模式参数
func _resolve_run_config(config_or_mode: Variant) -> StageRunConfig:
	if config_or_mode is StageRunConfig:
		return config_or_mode
	elif config_or_mode is int:
		var mode_int: int = config_or_mode as int
		if mode_int == 1: # GameState.GameMode.PASS_AND_PLAY
			return StageRunConfig.create_multiplayer(3)
		else:
			return StageRunConfig.create_solo_golems()
	elif config_or_mode is Dictionary:
		var mode_type: int = config_or_mode.get("mode", 0)
		var p_count: int = config_or_mode.get("player_count", 3)
		var diff = config_or_mode.get("difficulty", StageRunConfig.Difficulty.NOVICE)
		var diff_enum = StageRunConfig.parse_difficulty(diff)
		var s_id: StringName = StringName(config_or_mode.get("stage_id", "STAGE_A_NATURE_STAR"))
		if mode_type == 1:
			return StageRunConfig.create_multiplayer(p_count, s_id, diff_enum)
		else:
			return StageRunConfig.create_solo_golems(s_id, diff_enum)
	else:
		return StageRunConfig.create_solo_golems()

# 初始化 Stage A 9 位永恒者及 3 行待复苏牌叠
func _init_stage_a_eternals(p_state: GameState) -> void:
	p_state.eternals.clear()
	p_state.revival_shrine.clear()
	p_state.row_eternal_stacks = [[], [], []]

	# --- A 组 (山脉 Row 0: 凤凰、美人鱼、国王) ---
	var phoenix: EternalState = EternalState.new(&"ET_PHOENIX", "凤凰", &"A", 0)
	phoenix.forbidden_numbers = [1]
	phoenix.curse_description = "禁止在场地区域出数字 1"
	p_state.eternals[&"ET_PHOENIX"] = phoenix

	var mermaid: EternalState = EternalState.new(&"ET_MERMAID", "美人鱼", &"A", 0)
	mermaid.forbidden_numbers = [4]
	mermaid.curse_description = "禁止在场地区域出数字 4"
	p_state.eternals[&"ET_MERMAID"] = mermaid

	var king: EternalState = EternalState.new(&"ET_KING", "国王", &"A", 0)
	king.forbidden_numbers = [6]
	king.curse_description = "禁止在场地区域出数字 6"
	p_state.eternals[&"ET_KING"] = king

	p_state.row_eternal_stacks[0] = [&"ET_PHOENIX", &"ET_MERMAID", &"ET_KING"]

	# --- B 组 (洞穴 Row 1: 幽灵、骷髅、女巫) ---
	var ghost: EternalState = EternalState.new(&"ET_GHOST", "幽灵", &"B", 1)
	ghost.forbidden_numbers = [5, 7]
	ghost.curse_description = "禁止在场地区域出数字 5 和 7"
	p_state.eternals[&"ET_GHOST"] = ghost

	var skeleton: EternalState = EternalState.new(&"ET_SKELETON", "骷髅", &"B", 1)
	skeleton.forbidden_numbers = [2, 8]
	skeleton.curse_description = "禁止在场地区域出数字 2 和 8"
	p_state.eternals[&"ET_SKELETON"] = skeleton

	var witch: EternalState = EternalState.new(&"ET_WITCH", "女巫", &"B", 1)
	witch.forbid_rare_cards = true
	witch.curse_description = "禁止打出稀有卡牌 (R 牌)"
	p_state.eternals[&"ET_WITCH"] = witch

	p_state.row_eternal_stacks[1] = [&"ET_GHOST", &"ET_SKELETON", &"ET_WITCH"]

	# --- C 组 (营地 Row 2: 美杜莎、米诺陶、克拉肯) ---
	var medusa: EternalState = EternalState.new(&"ET_MEDUSA", "美杜莎", &"C", 2)
	medusa.curse_description = "禁止打出红色与红绿双色卡"
	p_state.eternals[&"ET_MEDUSA"] = medusa

	var minotaur: EternalState = EternalState.new(&"ET_MINOTAUR", "米诺陶", &"C", 2)
	minotaur.curse_description = "禁止打出蓝色与蓝黄双色卡"
	p_state.eternals[&"ET_MINOTAUR"] = minotaur

	var kraken: EternalState = EternalState.new(&"ET_KRAKEN", "克拉肯", &"C", 2)
	kraken.curse_description = "禁止打出绿色与红绿双色卡"
	p_state.eternals[&"ET_KRAKEN"] = kraken

	p_state.row_eternal_stacks[2] = [&"ET_MEDUSA", &"ET_MINOTAUR", &"ET_KRAKEN"]

# 依据对局人数模式构建起始卡牌与分发
func _init_starter_decks_by_mode(p_state: GameState, config: StageRunConfig) -> void:
	p_state.card_instances.clear()

	var mode = config.game_mode
	var count = config.player_count

	if mode == StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY and count == 2:
		# --- 2 人局官方特殊规则: 7 张起始牌库算法 ---
		# 玩家 1 (Seat 0): 主色红色 1~5 (5张) + 绿色混抽 2 张垫底
		_create_seat_color_deck(p_state, 0, CardDefinition.CardColor.RED, [1, 2, 3, 4, 5])
		_add_random_secondary_color_cards(p_state, 0, CardDefinition.CardColor.GREEN, 2)

		# 玩家 2 (Seat 1): 主色蓝色 1~5 (5张) + 黄色混抽 2 张垫底
		_create_seat_color_deck(p_state, 1, CardDefinition.CardColor.BLUE, [1, 2, 3, 4, 5])
		_add_random_secondary_color_cards(p_state, 1, CardDefinition.CardColor.YELLOW, 2)

	elif mode == StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY and count == 4:
		# --- 4 人局官方规则: 4 副颜色全开各 5 张 ---
		_create_seat_color_deck(p_state, 0, CardDefinition.CardColor.RED, [1, 2, 3, 4, 5])
		_create_seat_color_deck(p_state, 1, CardDefinition.CardColor.BLUE, [1, 2, 3, 4, 5])
		_create_seat_color_deck(p_state, 2, CardDefinition.CardColor.GREEN, [1, 2, 3, 4, 5])
		_create_seat_color_deck(p_state, 3, CardDefinition.CardColor.YELLOW, [1, 2, 3, 4, 5])

	else:
		# --- 单人模式 (3魔像) 与 3 人局: 各 5 张标准单色牌 ---
		_create_seat_color_deck(p_state, 0, CardDefinition.CardColor.RED, [1, 2, 3, 4, 5])
		_create_seat_color_deck(p_state, 1, CardDefinition.CardColor.BLUE, [1, 2, 3, 4, 5])
		_create_seat_color_deck(p_state, 2, CardDefinition.CardColor.GREEN, [1, 2, 3, 4, 5])

	# 各席位牌库独立洗牌 (使用统一可复现 RNG)
	for p in p_state.players:
		ActionResolver._shuffle_array(p.draw_pile, p_state.rng)

	# 9 位永恒者专属牌堆构建
	_build_all_eternal_decks(p_state)

	# 河流奖励堆 (3 张 R 牌 + 底层 1 张游戏结束牌)
	_build_river_rare_deck(p_state)

# 创建并分配某席位的整套单色基础数字牌 (1~5)
func _create_seat_color_deck(
	p_state: GameState,
	seat_id: int,
	color: CardDefinition.CardColor,
	numbers: Array[int]
) -> void:
	for num in numbers:
		var def: CardDefinition = CardDefinition.new()
		def.card_id = StringName("STARTER_%s_%d" % [_color_to_string(color), num])
		def.number_value = num
		def.primary_color = color
		def.rarity = CardDefinition.Rarity.COMMON
		def.card_type = CardDefinition.CardType.NUMBER

		var inst: CardInstance = p_state.create_card_instance(def, seat_id)
		CardZones.move_card(p_state, inst.instance_id, CardInstance.Zone.PLAYER_DECK, {"seat_id": seat_id, "at_bottom": true})

# 2 人局专用算法：从第二副 5 张单色牌中随机抽取 pick_count 张正面朝下垫入指定席位牌库底，其余移出
func _add_random_secondary_color_cards(
	p_state: GameState,
	seat_id: int,
	color: CardDefinition.CardColor,
	pick_count: int
) -> void:
	var available_nums: Array[int] = [1, 2, 3, 4, 5]
	ActionResolver._shuffle_array(available_nums, p_state.rng)

	# 仅抽取前 pick_count 个数字生成卡牌实例加入牌库底，其余数字彻底不生成实例，保证状态不变量
	for i in range(mini(pick_count, available_nums.size())):
		var num: int = available_nums[i]
		var def: CardDefinition = CardDefinition.new()
		def.card_id = StringName("STARTER_SEC_%s_%d" % [_color_to_string(color), num])
		def.number_value = num
		def.primary_color = color
		def.rarity = CardDefinition.Rarity.COMMON
		def.card_type = CardDefinition.CardType.NUMBER

		var inst: CardInstance = p_state.create_card_instance(def, seat_id)
		# 垫在牌库底部
		CardZones.move_card(p_state, inst.instance_id, CardInstance.Zone.PLAYER_DECK, {"seat_id": seat_id, "at_bottom": true})

# 构建 9 位永恒者的专属 8 张卡牌
func _build_all_eternal_decks(p_state: GameState) -> void:
	for et_id in p_state.eternals.keys():
		var et: EternalState = p_state.eternals[et_id]
		for i in range(1, 9):
			var def: CardDefinition = CardDefinition.new()
			def.card_id = StringName("%s_CARD_%02d" % [String(et_id), i])
			def.number_value = ((i - 1) % 9) + 1
			def.primary_color = CardDefinition.CardColor.RED if et.group == &"A" else (CardDefinition.CardColor.PURPLE if et.group == &"B" else CardDefinition.CardColor.GREEN)
			def.rarity = CardDefinition.Rarity.SPECIAL
			def.eternal_group = et.group

			# 若为 A 组且为第 8 张牌，定义为专属能力卡 (可打入关卡板块区激活星 6)
			if et.group == &"A" and i == 8:
				def.card_type = CardDefinition.CardType.ABILITY
				def.ability_id = StringName("ABILITY_%s" % String(et_id))
				def.description = "%s 专属能力卡：打入关卡板块区集星" % et.eternal_name
			else:
				def.card_type = CardDefinition.CardType.ETERNAL_SKILL

			var inst: CardInstance = p_state.create_card_instance(def, -1)
			CardZones.move_card(p_state, inst.instance_id, CardInstance.Zone.ETERNAL_POOL, {"eternal_id": et_id})

# 构建河流奖励堆 (3 张 R 牌 + 底层 1 张游戏结束牌)
func _build_river_rare_deck(p_state: GameState) -> void:
	p_state.river_rare_deck.clear()

	# R 牌 1: 官方万能神灵鹿卡 1 (BUG-015: 还原五色与 1~9 全数字通配属性)
	var r1_def: CardDefinition = CardDefinition.new()
	r1_def.card_id = &"RARE_WILD_DEER_1"
	r1_def.card_type = CardDefinition.CardType.RARE
	r1_def.rarity = CardDefinition.Rarity.RARE
	r1_def.number_value = 0
	r1_def.primary_color = CardDefinition.CardColor.NONE
	r1_def.secondary_color = CardDefinition.CardColor.NONE
	var inst_r1: CardInstance = p_state.create_card_instance(r1_def, -1)
	CardZones.move_card(p_state, inst_r1.instance_id, CardInstance.Zone.ETERNAL_POOL, {"is_rare_deck": true})

	# R 牌 2: 官方万能神灵鹿卡 2
	var r2_def: CardDefinition = CardDefinition.new()
	r2_def.card_id = &"RARE_WILD_DEER_2"
	r2_def.card_type = CardDefinition.CardType.RARE
	r2_def.rarity = CardDefinition.Rarity.RARE
	r2_def.number_value = 0
	r2_def.primary_color = CardDefinition.CardColor.NONE
	r2_def.secondary_color = CardDefinition.CardColor.NONE
	var inst_r2: CardInstance = p_state.create_card_instance(r2_def, -1)
	CardZones.move_card(p_state, inst_r2.instance_id, CardInstance.Zone.ETERNAL_POOL, {"is_rare_deck": true})

	# R 牌 3: 官方万能神灵鹿卡 3
	var r3_def: CardDefinition = CardDefinition.new()
	r3_def.card_id = &"RARE_WILD_DEER_3"
	r3_def.card_type = CardDefinition.CardType.RARE
	r3_def.rarity = CardDefinition.Rarity.RARE
	r3_def.number_value = 0
	r3_def.primary_color = CardDefinition.CardColor.NONE
	r3_def.secondary_color = CardDefinition.CardColor.NONE
	var inst_r3: CardInstance = p_state.create_card_instance(r3_def, -1)
	CardZones.move_card(p_state, inst_r3.instance_id, CardInstance.Zone.ETERNAL_POOL, {"is_rare_deck": true})

	# 底层【💀 游戏结束牌】
	var go_def: CardDefinition = CardDefinition.new()
	go_def.card_id = &"CARD_GAME_OVER"
	go_def.card_type = CardDefinition.CardType.GAME_OVER_CARD
	go_def.number_value = 0
	go_def.primary_color = CardDefinition.CardColor.NONE
	go_def.description = "💀 游戏结束牌：摸到此牌全队覆没"
	var inst_go: CardInstance = p_state.create_card_instance(go_def, -1)
	CardZones.move_card(p_state, inst_go.instance_id, CardInstance.Zone.ETERNAL_POOL, {"is_rare_deck": true})

func _color_to_string(c: CardDefinition.CardColor) -> String:
	match c:
		CardDefinition.CardColor.RED: return "RED"
		CardDefinition.CardColor.BLUE: return "BLUE"
		CardDefinition.CardColor.GREEN: return "GREEN"
		CardDefinition.CardColor.YELLOW: return "YELLOW"
		CardDefinition.CardColor.PURPLE: return "PURPLE"
	return "NONE"
