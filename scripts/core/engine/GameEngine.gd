# 游戏引擎对局总控门面 (继承 RefCounted，无 UI 依赖，纯逻辑统一入口)
class_name GameEngine
extends RefCounted

var state: GameState
var events: GameEvents
var lifecycle: TurnLifecycleManager

func _init() -> void:
	events = GameEvents.new()
	state = GameState.new()
	lifecycle = TurnLifecycleManager.new(state, events)

# 初始化 Stage A: Nature Star 对局
# 参数:
#   seed_val: 随机种子 (默认 0)
#   config_paths: 可选自定义 JSON 配置文件路径字典
func initialize_stage_a(seed_val: int = 0, config_paths: Dictionary = {}) -> GameState:
	state = GameState.new()
	state.stage_id = &"STAGE_A_NATURE_STAR"
	state.set_seed(seed_val)
	lifecycle = TurnLifecycleManager.new(state, events)

	# 1. 初始化资源 (Heart: 2, Jewel: 0, Star: 0)
	state.resources = GameResources.new(2, 0, 0)

	# 2. 初始化 3 个魔像席位
	state.players.clear()
	var golem_names: Array[String] = ["Golem A", "Golem B", "Golem C"]
	for i in range(3):
		state.players.append(PlayerState.new(i, golem_names[i]))

	# 3. 初始化场域
	state.field = FieldState.new()

	# 4. 初始化永恒者
	_init_eternals(state)

	# 5. 加载与构建卡牌
	_init_cards_and_decks(state, config_paths)

	# 6. 各魔像席位初始从牌库各抽 3 张卡牌到手牌
	for p in state.players:
		for d in range(3):
			if not p.draw_pile.is_empty():
				var cid: int = p.draw_pile[0]
				CardZones.move_card(state, cid, CardInstance.Zone.PLAYER_HAND, {"seat_id": p.seat_id})

	# 7. 启动第一回合
	lifecycle.start_turn()

	return state

# 执行操作命令
func execute_command(cmd: GameCommand) -> ValidationResult:
	return lifecycle.execute_action(cmd)

# 领域方法：消耗 1 颗宝石供奉净化已激活的永恒者诅咒
func appease_curse(curse_or_et_id: StringName) -> bool:
	if state.is_game_over:
		return false
	if state.resources.jewel_count <= 0:
		return false

	var target_et: EternalState = null
	for et_id in state.eternals:
		var et: EternalState = state.eternals[et_id]
		if et.eternal_id == curse_or_et_id or et.curse_id == curse_or_et_id:
			if et.status == EternalState.Status.AWAKENED:
				target_et = et
				break

	if target_et == null:
		return false

	if not state.resources.spend_jewel(1):
		return false

	target_et.purify()

	if events:
		events.eternal_curse_appeased.emit(target_et.curse_id)
		events.resources_changed.emit(
			state.resources.available_hearts,
			state.resources.spent_hearts,
			state.resources.jewel_count,
			state.resources.star_count
		)

	# 检查全净化里程碑
	ActionResolver.check_all_eternals_purified_milestone(state, events)

	# 若达成胜利，触发全局胜利事件
	if state.is_victory and events:
		events.game_victory.emit(state.game_over_reason)

	return true

# 获取当前激活席位的所有合法行动
func get_legal_actions() -> Array[GameCommand]:
	return RuleEngine.get_legal_actions(state, state.current_seat_id)

# 获取权威全局状态
func get_state() -> GameState:
	return state

# 获取事件信号中心
func get_events() -> GameEvents:
	return events

# 初始化 3 位永恒者
func _init_eternals(p_state: GameState) -> void:
	p_state.eternals.clear()

	var phoenix: EternalState = EternalState.new(&"ET_PHOENIX", "Phoenix (凤凰)", 0)
	phoenix.curse_id = &"CURSE_PHOENIX_EVEN"
	phoenix.curse_name = "灰烬禁制"
	phoenix.curse_description = "所有席位禁止向场域放置偶数数值的卡牌。"
	phoenix.reward_stars = 1
	phoenix.appease_cost_jewels = 1
	p_state.eternals[&"ET_PHOENIX"] = phoenix

	var skeleton: EternalState = EternalState.new(&"ET_SKELETON", "Skeleton (骷髅)", 1)
	skeleton.curse_id = &"CURSE_SKELETON_GIVE_TAX"
	skeleton.curse_name = "骨冢重压"
	skeleton.curse_description = "执行传牌行动时，必须额外弃置 1 张手牌打入河流。"
	skeleton.reward_stars = 1
	skeleton.appease_cost_jewels = 1
	p_state.eternals[&"ET_SKELETON"] = skeleton

	var medusa: EternalState = EternalState.new(&"ET_MEDUSA", "Medusa (美杜莎)", 2)
	medusa.curse_id = &"CURSE_MEDUSA_GREEN"
	medusa.curse_name = "石化凝视"
	medusa.curse_description = "禁止向场域放置绿色 (Green) 卡牌。"
	medusa.reward_stars = 1
	medusa.appease_cost_jewels = 1
	p_state.eternals[&"ET_MEDUSA"] = medusa

# 初始化并构建所有卡牌
func _init_cards_and_decks(p_state: GameState, _config_paths: Dictionary) -> void:
	p_state.card_instances.clear()

	# 15 张魔像初始牌定义配置
	var starter_specs: Array[Dictionary] = [
		# Golem A (Seat 0): 红1, 蓝2, 绿3, 黄4, 紫5
		{"id": &"CARD_01", "num": 1, "col": CardDefinition.CardColor.RED, "seat": 0},
		{"id": &"CARD_02", "num": 2, "col": CardDefinition.CardColor.BLUE, "seat": 0},
		{"id": &"CARD_03", "num": 3, "col": CardDefinition.CardColor.GREEN, "seat": 0},
		{"id": &"CARD_04", "num": 4, "col": CardDefinition.CardColor.YELLOW, "seat": 0},
		{"id": &"CARD_05", "num": 5, "col": CardDefinition.CardColor.PURPLE, "seat": 0},
		# Golem B (Seat 1): 蓝1, 绿2, 黄3, 紫4, 红5
		{"id": &"CARD_06", "num": 1, "col": CardDefinition.CardColor.BLUE, "seat": 1},
		{"id": &"CARD_07", "num": 2, "col": CardDefinition.CardColor.GREEN, "seat": 1},
		{"id": &"CARD_08", "num": 3, "col": CardDefinition.CardColor.YELLOW, "seat": 1},
		{"id": &"CARD_09", "num": 4, "col": CardDefinition.CardColor.PURPLE, "seat": 1},
		{"id": &"CARD_10", "num": 5, "col": CardDefinition.CardColor.RED, "seat": 1},
		# Golem C (Seat 2): 绿1, 黄2, 紫3, 红4, 蓝5
		{"id": &"CARD_11", "num": 1, "col": CardDefinition.CardColor.GREEN, "seat": 2},
		{"id": &"CARD_12", "num": 2, "col": CardDefinition.CardColor.YELLOW, "seat": 2},
		{"id": &"CARD_13", "num": 3, "col": CardDefinition.CardColor.PURPLE, "seat": 2},
		{"id": &"CARD_14", "num": 4, "col": CardDefinition.CardColor.RED, "seat": 2},
		{"id": &"CARD_15", "num": 5, "col": CardDefinition.CardColor.BLUE, "seat": 2}
	]

	for spec in starter_specs:
		var def: CardDefinition = CardDefinition.new()
		def.card_id = spec["id"]
		def.number_value = spec["num"]
		def.primary_color = spec["col"]
		def.rarity = CardDefinition.Rarity.COMMON
		def.card_type = CardDefinition.CardType.NUMBER

		var seat: int = spec["seat"]
		var inst: CardInstance = p_state.create_card_instance(def, seat)
		CardZones.move_card(p_state, inst.instance_id, CardInstance.Zone.PLAYER_DECK, {"seat_id": seat, "at_bottom": true})

	# 各席位牌库洗牌
	for p in p_state.players:
		ActionResolver._shuffle_array(p.draw_pile, p_state.rng)

	# 永恒者专属牌堆 (每位 8 张)
	_build_eternal_exclusive_deck(p_state, &"ET_PHOENIX", CardDefinition.CardColor.RED)
	_build_eternal_exclusive_deck(p_state, &"ET_SKELETON", CardDefinition.CardColor.PURPLE)
	_build_eternal_exclusive_deck(p_state, &"ET_MEDUSA", CardDefinition.CardColor.GREEN)

	# 河流稀有牌池 (RARE_RIVER_01: 红蓝双色 3, RARE_RIVER_02: 恢复心心能力牌)
	var rare1_def: CardDefinition = CardDefinition.new()
	rare1_def.card_id = &"RARE_RIVER_01"
	rare1_def.card_type = CardDefinition.CardType.DUAL_COLOR
	rare1_def.number_value = 3
	rare1_def.primary_color = CardDefinition.CardColor.RED
	rare1_def.secondary_color = CardDefinition.CardColor.BLUE
	rare1_def.rarity = CardDefinition.Rarity.RARE
	var inst_r1: CardInstance = p_state.create_card_instance(rare1_def, -1)
	CardZones.move_card(p_state, inst_r1.instance_id, CardInstance.Zone.ETERNAL_POOL, {"is_rare_deck": true})

	var rare2_def: CardDefinition = CardDefinition.new()
	rare2_def.card_id = &"RARE_RIVER_02"
	rare2_def.card_type = CardDefinition.CardType.ABILITY
	rare2_def.number_value = 0
	rare2_def.primary_color = CardDefinition.CardColor.NONE
	rare2_def.rarity = CardDefinition.Rarity.RARE
	rare2_def.ability_id = &"ABILITY_REFRESH_HEART"
	var inst_r2: CardInstance = p_state.create_card_instance(rare2_def, -1)
	CardZones.move_card(p_state, inst_r2.instance_id, CardInstance.Zone.ETERNAL_POOL, {"is_rare_deck": true})

# 构建永恒者专属 8 张卡牌
func _build_eternal_exclusive_deck(p_state: GameState, et_id: StringName, main_color: CardDefinition.CardColor) -> void:
	for i in range(1, 9):
		var def: CardDefinition = CardDefinition.new()
		def.card_id = StringName("%s_CARD_%02d" % [String(et_id), i])
		def.number_value = ((i - 1) % 5) + 1
		def.primary_color = main_color
		def.rarity = CardDefinition.Rarity.SPECIAL
		def.card_type = CardDefinition.CardType.ETERNAL_SKILL

		var inst: CardInstance = p_state.create_card_instance(def, -1)
		CardZones.move_card(p_state, inst.instance_id, CardInstance.Zone.ETERNAL_POOL, {"eternal_id": et_id})
