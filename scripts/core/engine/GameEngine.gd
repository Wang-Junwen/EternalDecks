# 游戏引擎对局总控门面 (继承 RefCounted，无 UI 依赖，严格对齐官方 27 张说明书母本与 BUG-004 规范)
class_name GameEngine
extends RefCounted

var state: GameState
var events: GameEvents
var lifecycle: TurnLifecycleManager
var _presentation_sync_enabled: bool = false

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
	lifecycle.require_presentation_sync = _presentation_sync_enabled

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
	for s_cfg: SeatConfig in config.seat_configs:
		var p_seat: int = s_cfg.seat_id
		var p_name: String = s_cfg.seat_name if s_cfg.seat_name != "" else "Seat %d" % p_seat
		var p_hand_limit: int = s_cfg.hand_limit
		var p_tokens: int = s_cfg.insight_tokens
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
				CardZones.move_card(state, cid, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_hand(p.seat_id))

	# 8. 启动第一回合 (自动执行席位合法性前检)
	lifecycle.start_turn()

	return state

# 执行操作命令
func execute_command(cmd: GameCommand) -> ValidationResult:
	return lifecycle.execute_action(cmd)

## 开启/关闭表现层动画阻塞同步（默认 false，纯引擎/headless 测试保持全同步）
func set_presentation_sync_enabled(enabled: bool) -> void:
	_presentation_sync_enabled = enabled
	if lifecycle != null:
		lifecycle.require_presentation_sync = enabled

## 查询当前是否处于等待表现层动画挂起态
func is_awaiting_presentation() -> bool:
	if lifecycle == null:
		return false
	return lifecycle.is_awaiting_presentation()

## 由表现层在所有注册动画播完（或超时兜底）后回调，恢复推进状态机
## 返回 true 表示成功匹配 sync_id 并完成推进；返回 false 表示 sync_id 过期或非等待态（幂等忽略）
func complete_presentation_sync(sync_id: int) -> bool:
	if lifecycle == null:
		return false
	return lifecycle.complete_presentation_sync(sync_id)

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

# 全 12 位永恒者官方母本 8 张专属卡牌配置表 (附录 A 权威数据字典)
const ETERNAL_DECK_SPECS: Dictionary = {
	&"ET_PHOENIX": [
		{"color": CardDefinition.CardColor.GREEN, "num": 3},
		{"color": CardDefinition.CardColor.RED, "num": 6},
		{"color": CardDefinition.CardColor.YELLOW, "num": 6},
		{"color": CardDefinition.CardColor.RED, "num": 7},
		{"color": CardDefinition.CardColor.RED, "num": 8},
		{"color": CardDefinition.CardColor.RED, "num": 8},
		{"color": CardDefinition.CardColor.PURPLE, "num": 9},
		{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_PHOENIX", "desc": "凤凰专属能力卡：打入关卡板块区集星"}
	],
	&"ET_MERMAID": [
		{"color": CardDefinition.CardColor.BLUE, "num": 1},
		{"color": CardDefinition.CardColor.GREEN, "num": 2},
		{"color": CardDefinition.CardColor.RED, "num": 5},
		{"color": CardDefinition.CardColor.RED, "num": 5},
		{"color": CardDefinition.CardColor.BLUE, "num": 6},
		{"color": CardDefinition.CardColor.BLUE, "num": 7},
		{"color": CardDefinition.CardColor.BLUE, "num": 7},
		{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_MERMAID", "desc": "美人鱼专属能力卡：打入关卡板块区集星"}
	],
	&"ET_KING": [
		{"color": CardDefinition.CardColor.YELLOW, "num": 1},
		{"color": CardDefinition.CardColor.RED, "num": 3},
		{"color": CardDefinition.CardColor.GREEN, "num": 4},
		{"color": CardDefinition.CardColor.YELLOW, "num": 5},
		{"color": CardDefinition.CardColor.YELLOW, "num": 8},
		{"color": CardDefinition.CardColor.YELLOW, "num": 9},
		{"color": CardDefinition.CardColor.YELLOW, "num": 9},
		{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_KING", "desc": "国王专属能力卡：打入关卡板块区集星"}
	],
	&"ET_FAIRY": [
		{"color": CardDefinition.CardColor.BLUE, "num": 1},
		{"color": CardDefinition.CardColor.BLUE, "num": 1},
		{"color": CardDefinition.CardColor.GREEN, "num": 2},
		{"color": CardDefinition.CardColor.RED, "num": 3},
		{"color": CardDefinition.CardColor.GREEN, "num": 6},
		{"color": CardDefinition.CardColor.BLUE, "num": 7},
		{"color": CardDefinition.CardColor.YELLOW, "num": 8},
		{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_FAIRY", "desc": "妖精专属能力卡：打入关卡板块区集星"}
	],
	&"ET_GHOST": [
		{"color": CardDefinition.CardColor.GREEN, "num": 2},
		{"color": CardDefinition.CardColor.PURPLE, "num": 2},
		{"color": CardDefinition.CardColor.PURPLE, "num": 3},
		{"color": CardDefinition.CardColor.GREEN, "num": 6},
		{"color": CardDefinition.CardColor.GREEN, "num": 8},
		{"color": CardDefinition.CardColor.PURPLE, "num": 9},
		{"type": CardDefinition.CardType.RARE, "wild": true},
		{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_GHOST", "desc": "幽灵专属能力卡：揭示手牌与抽牌"}
	],
	&"ET_SKELETON": [
		{"color": CardDefinition.CardColor.PURPLE, "num": 1},
		{"color": CardDefinition.CardColor.YELLOW, "num": 3},
		{"color": CardDefinition.CardColor.YELLOW, "num": 4},
		{"color": CardDefinition.CardColor.PURPLE, "num": 4},
		{"color": CardDefinition.CardColor.PURPLE, "num": 7},
		{"color": CardDefinition.CardColor.YELLOW, "num": 9},
		{"type": CardDefinition.CardType.RARE, "wild": true},
		{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_SKELETON", "desc": "骷髅专属能力卡：恢复 1 个心心"}
	],
	&"ET_WITCH": [
		{"color": CardDefinition.CardColor.BLUE, "num": 2},
		{"color": CardDefinition.CardColor.PURPLE, "num": 3},
		{"color": CardDefinition.CardColor.YELLOW, "num": 4},
		{"color": CardDefinition.CardColor.PURPLE, "num": 5},
		{"color": CardDefinition.CardColor.PURPLE, "num": 6},
		{"color": CardDefinition.CardColor.BLUE, "num": 7},
		{"color": CardDefinition.CardColor.PURPLE, "num": 8},
		{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_WITCH", "desc": "女巫专属能力卡：免费生成宝石"}
	],
	&"ET_VAMPIRE": [
		{"color": CardDefinition.CardColor.BLUE, "num": 1},
		{"color": CardDefinition.CardColor.BLUE, "num": 3},
		{"color": CardDefinition.CardColor.RED, "num": 3},
		{"color": CardDefinition.CardColor.RED, "num": 3},
		{"color": CardDefinition.CardColor.GREEN, "num": 5},
		{"color": CardDefinition.CardColor.YELLOW, "num": 8},
		{"type": CardDefinition.CardType.RARE, "wild": true},
		{"type": CardDefinition.CardType.RARE, "wild": true}
	],
	&"ET_MEDUSA": [
		{"color": CardDefinition.CardColor.YELLOW, "num": 1},
		{"color": CardDefinition.CardColor.GREEN, "num": 2},
		{"color": CardDefinition.CardColor.YELLOW, "num": 3},
		{"color": CardDefinition.CardColor.YELLOW, "num": 4},
		{"color": CardDefinition.CardColor.BLUE, "num": 6},
		{"color": CardDefinition.CardColor.YELLOW, "num": 8},
		{"color": CardDefinition.CardColor.YELLOW, "num": 8},
		{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_MEDUSA", "desc": "美杜莎专属能力卡：回收稀有卡至河流"}
	],
	&"ET_MINOTAUR": [
		{"color": CardDefinition.CardColor.RED, "num": 1},
		{"color": CardDefinition.CardColor.GREEN, "num": 2},
		{"color": CardDefinition.CardColor.RED, "num": 4},
		{"color": CardDefinition.CardColor.RED, "num": 4},
		{"color": CardDefinition.CardColor.RED, "num": 5},
		{"color": CardDefinition.CardColor.RED, "num": 9},
		{"color": CardDefinition.CardColor.RED, "num": 9},
		{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_MINOTAUR", "desc": "米诺陶专属能力卡：与场上卡牌交换"}
	],
	&"ET_KRAKEN": [
		{"color": CardDefinition.CardColor.YELLOW, "num": 2},
		{"color": CardDefinition.CardColor.BLUE, "num": 4},
		{"color": CardDefinition.CardColor.YELLOW, "num": 5},
		{"color": CardDefinition.CardColor.YELLOW, "num": 5},
		{"color": CardDefinition.CardColor.YELLOW, "num": 7},
		{"color": CardDefinition.CardColor.YELLOW, "num": 7},
		{"color": CardDefinition.CardColor.YELLOW, "num": 9},
		{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_KRAKEN", "desc": "克拉肯专属能力卡：拿取河流 2 张牌"}
	],
	&"ET_MUMMY": [
		{"color": CardDefinition.CardColor.BLUE, "num": 1},
		{"color": CardDefinition.CardColor.RED, "num": 1},
		{"color": CardDefinition.CardColor.GREEN, "num": 3},
		{"color": CardDefinition.CardColor.RED, "num": 5},
		{"color": CardDefinition.CardColor.BLUE, "num": 6},
		{"color": CardDefinition.CardColor.BLUE, "num": 7},
		{"color": CardDefinition.CardColor.YELLOW, "num": 8},
		{"type": CardDefinition.CardType.ABILITY, "ability": &"ABILITY_MUMMY", "desc": "木乃伊专属能力卡：抽取任意玩家 3 张手牌"}
	]
}

# 初始化 Stage A 9 位永恒者及 3 行待复苏牌叠 (支持母本 4 面骰随机 4 选 3 机制)
func _init_stage_a_eternals(p_state: GameState) -> void:
	p_state.eternals.clear()
	p_state.revival_shrine.clear()
	p_state.row_eternal_stacks = [[], [], []]

	# 官方母本 A/B/C 三组每组 4 位候选永恒者
	var group_a_pool: Array = [
		{"id": &"ET_PHOENIX", "name": "凤凰", "num": [1], "desc": "禁止在场地区域出数字 1"},
		{"id": &"ET_MERMAID", "name": "美人鱼", "num": [4], "desc": "禁止在场地区域出数字 4"},
		{"id": &"ET_KING", "name": "国王", "num": [6], "desc": "禁止在场地区域出数字 6"},
		{"id": &"ET_FAIRY", "name": "妖精", "num": [9], "desc": "禁止在场地区域出数字 9"}
	]
	var group_b_pool: Array = [
		{"id": &"ET_GHOST", "name": "幽灵", "num": [5, 7], "desc": "禁止在场地区域出数字 5 和 7"},
		{"id": &"ET_SKELETON", "name": "骷髅", "num": [2, 8], "desc": "禁止在场地区域出数字 2 和 8"},
		{"id": &"ET_WITCH", "name": "女巫", "num": [], "desc": "禁止打出稀有卡牌 (R 牌)", "rare": true},
		{"id": &"ET_VAMPIRE", "name": "吸血鬼", "num": [], "desc": "禁止打出紫色卡牌", "colors": ["purple"]}
	]
	var group_c_pool: Array = [
		{"id": &"ET_MEDUSA", "name": "美杜莎", "num": [], "desc": "禁止打出红色与红绿双色卡", "colors": ["red"]},
		{"id": &"ET_MINOTAUR", "name": "米诺陶", "num": [], "desc": "禁止打出蓝色与蓝黄双色卡", "colors": ["blue"]},
		{"id": &"ET_KRAKEN", "name": "克拉肯", "num": [], "desc": "禁止打出绿色与红绿双色卡", "colors": ["green"]},
		{"id": &"ET_MUMMY", "name": "木乃伊", "num": [], "desc": "禁止打出黄色与蓝黄双色卡", "colors": ["yellow"]}
	]

	var pools: Array = [group_a_pool, group_b_pool, group_c_pool]
	var group_names: Array = [&"A", &"B", &"C"]
	var do_random_d4: bool = (p_state.run_config != null and p_state.run_config.randomize_eternals)

	for row_idx in range(3):
		var pool: Array = pools[row_idx].duplicate()
		var g_name: StringName = group_names[row_idx]
		var remove_idx: int = 3 # 默认剔除第 4 位以保证旧测试行为稳定
		if do_random_d4:
			remove_idx = p_state.rng.randi_range(0, 3) # 4 面骰随机剔除 1 位
		pool.remove_at(remove_idx)

		var stack_ids: Array[StringName] = []
		for item in pool:
			var et_id: StringName = item["id"]
			var et_name: String = item["name"]
			var et: EternalState = EternalState.new(et_id, et_name, g_name, row_idx)
			et.forbidden_numbers = item.get("num", [])
			et.curse_description = item.get("desc", "")
			if item.get("rare", false):
				et.forbid_rare_cards = true
			if item.has("colors"):
				et.forbidden_colors = item["colors"]
			p_state.eternals[et_id] = et
			stack_ids.append(et_id)

		p_state.row_eternal_stacks[row_idx] = stack_ids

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
		CardZones.move_card(p_state, inst.instance_id, CardInstance.Zone.PLAYER_DECK, ZoneMoveArgs.for_deck(seat_id, true))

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
		CardZones.move_card(p_state, inst.instance_id, CardInstance.Zone.PLAYER_DECK, ZoneMoveArgs.for_deck(seat_id, true))

# 构建 9 位永恒者的专属 8 张卡牌 (依据母本附录 A 权威配置表构建)
func _build_all_eternal_decks(p_state: GameState) -> void:
	for et_id in p_state.eternals.keys():
		var et: EternalState = p_state.eternals[et_id]
		var specs: Array = ETERNAL_DECK_SPECS.get(et_id, [])

		if not specs.is_empty():
			for i in range(specs.size()):
				var spec: Dictionary = specs[i]
				var def: CardDefinition = CardDefinition.new()
				def.card_id = StringName("%s_CARD_%02d" % [String(et_id), i + 1])
				def.eternal_group = et.group

				var c_type: int = spec.get("type", CardDefinition.CardType.NUMBER)
				if c_type == CardDefinition.CardType.ABILITY:
					def.card_type = CardDefinition.CardType.ABILITY
					def.ability_id = spec.get("ability", StringName("ABILITY_%s" % String(et_id)))
					def.description = spec.get("desc", "%s 专属能力卡" % et.eternal_name)
					def.rarity = CardDefinition.Rarity.SPECIAL
					def.primary_color = CardDefinition.CardColor.NONE
					def.number_value = 0
				elif c_type == CardDefinition.CardType.RARE:
					def.card_type = CardDefinition.CardType.RARE
					def.rarity = CardDefinition.Rarity.RARE
					def.number_value = 0
					def.primary_color = CardDefinition.CardColor.NONE
					def.secondary_color = CardDefinition.CardColor.NONE
					def.description = "万能神灵鹿 R 牌"
				else:
					def.card_type = CardDefinition.CardType.NUMBER
					def.number_value = spec.get("num", 0)
					def.primary_color = spec.get("color", CardDefinition.CardColor.NONE)
					def.rarity = CardDefinition.Rarity.SPECIAL

				var inst: CardInstance = p_state.create_card_instance(def, -1)
				CardZones.move_card(p_state, inst.instance_id, CardInstance.Zone.ETERNAL_POOL, ZoneMoveArgs.for_eternal(et_id))
		else:
			# Fallback 兼容
			for i in range(1, 9):
				var def: CardDefinition = CardDefinition.new()
				def.card_id = StringName("%s_CARD_%02d" % [String(et_id), i])
				def.number_value = ((i - 1) % 9) + 1
				def.primary_color = CardDefinition.CardColor.RED if et.group == &"A" else (CardDefinition.CardColor.PURPLE if et.group == &"B" else CardDefinition.CardColor.GREEN)
				def.rarity = CardDefinition.Rarity.SPECIAL
				def.eternal_group = et.group
				if et.group == &"A" and i == 8:
					def.card_type = CardDefinition.CardType.ABILITY
					def.ability_id = StringName("ABILITY_%s" % String(et_id))
					def.description = "%s 专属能力卡：打入关卡板块区集星" % et.eternal_name
				else:
					def.card_type = CardDefinition.CardType.ETERNAL_SKILL

				var inst: CardInstance = p_state.create_card_instance(def, -1)
				CardZones.move_card(p_state, inst.instance_id, CardInstance.Zone.ETERNAL_POOL, ZoneMoveArgs.for_eternal(et_id))

# 构建河流奖励堆 (专业模式替换为紫色 1/5/9 星星卡，普通模式为 3 张 R 牌 + 底层 1 张游戏结束牌)
func _build_river_rare_deck(p_state: GameState) -> void:
	p_state.river_rare_deck.clear()

	var is_expert: bool = false
	if p_state.run_config != null:
		if p_state.run_config.difficulty == StageRunConfig.Difficulty.EXPERT or not p_state.run_config.has_r_cards_pool:
			is_expert = true

	if is_expert:
		# BUG-022: 专业模式河流奖励区剔除 R 牌，替换为紫色 1/5/9 星星卡牌
		var star_nums: Array[int] = [1, 5, 9]
		for s_num in star_nums:
			var s_def: CardDefinition = CardDefinition.new()
			s_def.card_id = StringName("EXPERT_STAR_PURPLE_%d" % s_num)
			s_def.number_value = s_num
			s_def.primary_color = CardDefinition.CardColor.PURPLE
			s_def.card_type = CardDefinition.CardType.NUMBER
			s_def.rarity = CardDefinition.Rarity.SPECIAL
			s_def.description = "专业模式紫色 %d 星星卡牌" % s_num
			var inst_s: CardInstance = p_state.create_card_instance(s_def, -1)
			CardZones.move_card(p_state, inst_s.instance_id, CardInstance.Zone.ETERNAL_POOL, ZoneMoveArgs.for_rare_deck())
	else:
		# 普通模式: 3 张官方万能神灵鹿 R 牌 (BUG-015)
		for i in range(1, 4):
			var r_def: CardDefinition = CardDefinition.new()
			r_def.card_id = StringName("RARE_WILD_DEER_%d" % i)
			r_def.card_type = CardDefinition.CardType.RARE
			r_def.rarity = CardDefinition.Rarity.RARE
			r_def.number_value = 0
			r_def.primary_color = CardDefinition.CardColor.NONE
			r_def.secondary_color = CardDefinition.CardColor.NONE
			var inst_r: CardInstance = p_state.create_card_instance(r_def, -1)
			CardZones.move_card(p_state, inst_r.instance_id, CardInstance.Zone.ETERNAL_POOL, ZoneMoveArgs.for_rare_deck())

	# 底层【💀 游戏结束牌】
	var go_def: CardDefinition = CardDefinition.new()
	go_def.card_id = &"CARD_GAME_OVER"
	go_def.card_type = CardDefinition.CardType.GAME_OVER_CARD
	go_def.number_value = 0
	go_def.primary_color = CardDefinition.CardColor.NONE
	go_def.description = "💀 游戏结束牌：摸到此牌全队覆没"
	var inst_go: CardInstance = p_state.create_card_instance(go_def, -1)
	CardZones.move_card(p_state, inst_go.instance_id, CardInstance.Zone.ETERNAL_POOL, ZoneMoveArgs.for_rare_deck())

func _color_to_string(c: CardDefinition.CardColor) -> String:
	match c:
		CardDefinition.CardColor.RED: return "RED"
		CardDefinition.CardColor.BLUE: return "BLUE"
		CardDefinition.CardColor.GREEN: return "GREEN"
		CardDefinition.CardColor.YELLOW: return "YELLOW"
		CardDefinition.CardColor.PURPLE: return "PURPLE"
	return "NONE"
