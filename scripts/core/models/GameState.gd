# 权威游戏全局状态树 (继承 RefCounted，持有全局唯一卡牌注册表与全景业务子状态)
class_name GameState
extends RefCounted

enum GameMode {
	SOLO_GOLEMS,   # 官方单人探索模式 (魔像崛起: 1 主要魔像 3 手牌 + 2 次要魔像各 2 手牌，全公开，2 圆片免费抽牌)
	PASS_AND_PLAY  # 本地多人合作模式 (同机传屏: 各 3 手牌，回合交接遮罩屏)
}

enum TurnStage {
	PRE_TURN,           # 回合开始前：胜负/死局前置检查
	TURN_START,         # 回合开始：发射回合开始信号与发牌表现
	IN_TURN,            # 回合中：等待当前席位决策
	ABILITY_EXECUTING,  # 回合中：通用能力/挂起效果执行态
	TURN_END,           # 回合结束：补牌结算、胜负复核与轮转
	GAME_OVER           # 对局终局
}

enum Phase {
	NORMAL,                      # 正常回合行动阶段
	AWAITING_REVIVAL_CHOICE,     # 挂起态：等待打出末张卡牌的玩家自由选择复苏神明
	AWAITING_CAMP_REWARD_TARGET, # 挂起态：等待山脉第4回清行后放置营地奖励卡
	AWAITING_PRESENTATION,       # 挂起态：等待表现层动画结算完毕
	AWAITING_MUMMY_DRAW,         # 挂起态：木乃伊逐张选库抽牌
	AWAITING_GHOST_DISCUSSION    # 挂起态：多人模式幽灵全员手牌公开讨论
}

# 元数据与生命周期
var stage_id: StringName = &"STAGE_A_NATURE_STAR"
var game_mode: GameMode = GameMode.SOLO_GOLEMS
var turn_stage: TurnStage = TurnStage.IN_TURN
var phase: Phase = Phase.NORMAL
var effect_queue: Array[PendingEffectContext] = []
var _mode_strategy: GameModeStrategy = null
var pending_revival_row: int = -1
var pending_revival_candidates: Array[StringName] = []
var pending_revival_seat: int = -1
## 挂起的待放置营地奖励卡 instance_id (-1 表示无待放置营地卡)
var pending_camp_reward_card_id: int = -1
## 营地奖励卡必须由该席位玩家打出
var pending_camp_reward_seat: int = -1
## 木乃伊逐张选库抽牌挂起态上下文
var pending_mummy_seat: int = -1
var pending_mummy_draws_left: int = 0
var pending_mummy_drawn_cards: Array[int] = []
## 多人模式幽灵全员手牌公开讨论挂起态上下文
var pending_ghost_seat: int = -1
var run_config: StageRunConfig = null # 当前对局运行上下文配置
var difficulty: StageRunConfig.Difficulty:
	get:
		if run_config != null:
			return run_config.difficulty
		return StageRunConfig.Difficulty.NOVICE
var turn_count: int = 1
var current_seat_id: int = 0
var is_game_over: bool = false
var is_victory: bool = false
var game_over_reason: String = ""

# 独立伪随机生成器
var rng: RandomNumberGenerator
var rng_seed: int = 0
var rng_state: int = 0

# 全局唯一卡牌实例注册表 (instance_id -> CardInstance)
var card_instances: Dictionary = {}
var next_instance_id: int = 1

# 子系统模型
var players: Array[PlayerState] = []
var player_count: int:
	get:
		return players.size()
var field: FieldState
var resources: GameResources
var eternals: Dictionary = {} # eternal_id -> EternalState

# 永恒者专属卡牌池向后兼容映射 (兼容旧测试及外部逻辑访问)
var eternal_card_pools: Dictionary:
	get:
		var pools: Dictionary = {}
		for et_id in eternals:
			var et: EternalState = eternals[et_id]
			if et != null:
				pools[et_id] = et.exclusive_deck
		return pools
	set(v):
		if v is Dictionary:
			for et_id in v:
				if eternals.has(et_id):
					eternals[et_id].exclusive_deck.clear()
					for cid in v[et_id]:
						eternals[et_id].exclusive_deck.append(int(cid))

# 复苏神殿 (Revival Area，共 9 个神座，存放按复苏先后入驻的 eternal_id)
var _revival_shrine: Array[StringName] = []
var revival_shrine: Array:
	get:
		return _revival_shrine
	set(v):
		_revival_shrine.clear()
		for item in v:
			_revival_shrine.append(StringName(item))

# 行末永恒者待复苏牌叠 (3 行，每行对应 3 位永恒者):
# Row 0 (山脉): [A-1, A-2, A-3]
# Row 1 (洞穴): [B-1, B-2, B-3]
# Row 2 (营地): [C-1, C-2, C-3]
var row_eternal_stacks: Array = [[], [], []]

# 已使用的宝石配方列表 (8 大配方每配方整局限用 1 次)
var _used_recipes: Array[StringName] = []
var used_recipes: Array:
	get:
		return _used_recipes
	set(v):
		_used_recipes.clear()
		for item in v:
			_used_recipes.append(StringName(item))

# 公共卡牌容器 (只保存 instance_id)
var river_cards: Array[int] = []          # 生命之河 (容量 5 张，满 5 张触发抽 R 牌并清空)
var vortex_cards: Array[int] = []         # 弃牌旋涡
var discard_pile: Array:                  # 官方母本弃牌区 (Discard Pile) 等价门面
	get:
		return vortex_cards
	set(v):
		vortex_cards.clear()
		if v is Array:
			for item in v:
				vortex_cards.append(int(item))
var river_rare_deck: Array[int] = []      # 河流奖励堆 (3 张 R 牌，底层 1 张游戏结束牌)
var rare_river_deck: Array:
	get:
		return river_rare_deck
	set(v):
		river_rare_deck.clear()
		for item in v:
			river_rare_deck.append(int(item))
var stage_a_abilities_played: Array[int] = [] # 打入右上角关卡板块区的 A 组能力牌 (凑齐 3 张激活星 6)

func _init() -> void:
	rng = RandomNumberGenerator.new()
	field = FieldState.new()
	resources = GameResources.new()
	players = []
	eternals = {}
	card_instances = {}
	revival_shrine = []
	row_eternal_stacks = [[], [], []]
	used_recipes = []
	river_cards = []
	vortex_cards = []
	river_rare_deck = []
	stage_a_abilities_played = []
	turn_count = 1
	current_seat_id = 0
	turn_stage = TurnStage.PRE_TURN
	phase = Phase.NORMAL
	effect_queue.clear()
	_mode_strategy = null
	pending_revival_row = -1
	pending_revival_candidates = []
	pending_revival_seat = -1
	pending_camp_reward_card_id = -1
	pending_camp_reward_seat = -1
	pending_mummy_seat = -1
	pending_mummy_draws_left = 0
	pending_mummy_drawn_cards = []
	pending_ghost_seat = -1
	is_game_over = false
	is_victory = false
	game_over_reason = ""

# 获取当前模式对应的规则策略对象 (解耦多人合作与单人魔像分支)
func get_mode_strategy() -> GameModeStrategy:
	if _mode_strategy == null or _mode_strategy.get_mode_id() != game_mode:
		_mode_strategy = GameModeStrategy.create_for_mode(game_mode)
	return _mode_strategy

func push_pending_effect(ctx: PendingEffectContext) -> void:
	if ctx == null:
		return
	effect_queue.append(ctx)
	turn_stage = TurnStage.ABILITY_EXECUTING

func get_active_effect() -> PendingEffectContext:
	return effect_queue[0] if not effect_queue.is_empty() else null

func pop_active_effect() -> PendingEffectContext:
	if effect_queue.is_empty():
		return null
	var top: PendingEffectContext = effect_queue.pop_front()
	if effect_queue.is_empty() and not is_game_over:
		turn_stage = TurnStage.IN_TURN
	return top

func is_executing_effect(eff_id: StringName = &"") -> bool:
	if effect_queue.is_empty():
		return false
	if eff_id == &"":
		return true
	return effect_queue[0].effect_id == eff_id

func clear_effects() -> void:
	effect_queue.clear()

func sync_turn_stage_from_state() -> void:
	if is_game_over:
		turn_stage = TurnStage.GAME_OVER
		return
	if not effect_queue.is_empty() or phase in [Phase.AWAITING_REVIVAL_CHOICE, Phase.AWAITING_CAMP_REWARD_TARGET, Phase.AWAITING_MUMMY_DRAW, Phase.AWAITING_GHOST_DISCUSSION]:
		turn_stage = TurnStage.ABILITY_EXECUTING
	else:
		turn_stage = TurnStage.IN_TURN

# 设置随机种子
func set_seed(p_seed: int) -> void:
	rng_seed = p_seed
	rng.seed = p_seed
	rng_state = rng.state

# 注册新的卡牌实例并返回
func create_card_instance(def: CardDefinition, owner_seat: int = -1) -> CardInstance:
	var inst_id: int = next_instance_id
	next_instance_id += 1
	var inst: CardInstance = CardInstance.new(inst_id, def, owner_seat)
	card_instances[inst_id] = inst
	return inst

# 查询指定卡牌实例
func get_card(instance_id: int) -> CardInstance:
	return card_instances.get(instance_id, null)

# 兼容别名 (BUG-014 / 引擎规范)
func get_card_instance(instance_id: int) -> CardInstance:
	return get_card(instance_id)

# 获取指定席位魔像状态
func get_player(seat_id: int) -> PlayerState:
	if seat_id >= 0 and seat_id < players.size():
		return players[seat_id]
	return null

# 获取当前激活行动的魔像席位
func get_current_player() -> PlayerState:
	return get_player(current_seat_id)

# 获取指定永恒者状态
func get_eternal(eternal_id: StringName) -> EternalState:
	return eternals.get(eternal_id, null)

# 检查指定永恒者诅咒是否处于激活生效中
func is_eternal_curse_active(eternal_id: StringName) -> bool:
	var et: EternalState = get_eternal(eternal_id)
	return et != null and et.is_curse_active()

# 兼容旧接口：查询当前激活的诅咒 ID 列表
func get_active_curses() -> Array[StringName]:
	var list: Array[StringName] = []
	for et_id in revival_shrine:
		var et: EternalState = get_eternal(et_id)
		if et and et.is_curse_active():
			list.append(et.eternal_id)
	return list

# 兼容旧接口：检查特定诅咒是否处于激活状态
func is_curse_active(curse_name: StringName) -> bool:
	for et_id in revival_shrine:
		var et: EternalState = get_eternal(et_id)
		if et and et.is_curse_active():
			if et.eternal_id == curse_name:
				return true
			if curse_name == &"CURSE_PHOENIX_EVEN" and et.eternal_id == &"ET_PHOENIX":
				return true
			if curse_name == &"CURSE_MEDUSA_GREEN" and et.eternal_id == &"ET_MEDUSA":
				return true
			if curse_name == &"CURSE_SKELETON_GIVE_TAX" and et.eternal_id == &"ET_SKELETON":
				return true
	return false

# 获取神殿中已净化的永恒者数量
func get_purified_eternals_count() -> int:
	var count: int = 0
	for et in eternals.values():
		if et and et.status == EternalState.Status.PURIFIED:
			count += 1
	return count

# 获取神殿中已入驻复苏的永恒者数量
func get_revived_eternals_count() -> int:
	return revival_shrine.size()

# 获取神殿中从左至右首个尚未供奉解咒的永恒者 ID (若无返回 &"")
func get_first_unpurified_eternal_id() -> StringName:
	for et_id in revival_shrine:
		var et: EternalState = get_eternal(et_id)
		if et and et.status == EternalState.Status.REVIVED:
			return et_id
	return &""

# 检查神殿中是否存在至少 1 位未解咒的永恒者 (宝石合成前置硬约束 C-02)
func has_unpurified_eternal() -> bool:
	return get_first_unpurified_eternal_id() != &""

# 检查指定配方是否已在本局被消耗 (单次消耗状态)
func is_recipe_used(recipe_id: StringName) -> bool:
	return _used_recipes.has(recipe_id)

# 检查指定配方是否处于可用状态 (未被消耗且工坊仍有储备宝石)
func is_recipe_available(recipe_id: StringName) -> bool:
	return not is_recipe_used(recipe_id) and resources.jewel_count > 0

# 获取当前所有可用的配方 ID 列表
func get_available_recipes() -> Array[StringName]:
	var available: Array[StringName] = []
	for r_id in RuleEngine.ALL_RECIPES:
		if is_recipe_available(r_id):
			available.append(r_id)
	return available

# 获取宝石工坊 8 大配方详细状态字典列表 (供 UI 与状态展示使用)
func get_workshop_recipes_info() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var recipe_names := {
		RuleEngine.RECIPE_1: "配方 1: 任意 2 张",
		RuleEngine.RECIPE_2: "配方 2: 任意 3 张",
		RuleEngine.RECIPE_3: "配方 3: 同色 3 张",
		RuleEngine.RECIPE_4: "配方 4: 异色 3 张",
		RuleEngine.RECIPE_5: "配方 5: 1 或 9 (1张)",
		RuleEngine.RECIPE_6: "配方 6: 同数 2 张",
		RuleEngine.RECIPE_7: "配方 7: 同数 3 张",
		RuleEngine.RECIPE_8: "配方 8: 1・5・9 组合"
	}
	var recipe_desc := {
		RuleEngine.RECIPE_1: "消耗手牌任意 2 张，获得 1 宝石",
		RuleEngine.RECIPE_2: "消耗手牌任意 3 张，获得 1 宝石",
		RuleEngine.RECIPE_3: "消耗手牌 3 张相同主颜色，获得 1 宝石",
		RuleEngine.RECIPE_4: "消耗手牌 3 张不同主颜色，获得 1 宝石",
		RuleEngine.RECIPE_5: "消耗手牌 1 张数字为 1 或 9，获得 1 宝石",
		RuleEngine.RECIPE_6: "消耗手牌 2 张数字相同，获得 1 宝石",
		RuleEngine.RECIPE_7: "消耗手牌 3 张数字相同，获得 1 宝石",
		RuleEngine.RECIPE_8: "消耗手牌 1、5、9 各 1 张，获得 1 宝石 + ★黄金星 4"
	}
	for r_id in RuleEngine.ALL_RECIPES:
		var used := is_recipe_used(r_id)
		result.append({
			"id": r_id,
			"name": recipe_names.get(r_id, String(r_id)),
			"description": recipe_desc.get(r_id, ""),
			"is_used": used,
			"has_jewel": not used,
			"gives_star": (r_id == RuleEngine.RECIPE_8)
		})
	return result

# 状态不变量完整性自检 (任意卡牌在任意合法时刻必须且只能存在于一个有效容器)
func verify_state_invariants() -> Dictionary:
	var container_counts: Dictionary = {}
	var locations: Dictionary = {}

	for inst_id in card_instances.keys():
		container_counts[inst_id] = 0

	# 1. 席位容器
	for p in players:
		for id in p.draw_pile:
			container_counts[id] = container_counts.get(id, 0) + 1
			locations[id] = "Player %d Deck" % p.seat_id
		for id in p.hand:
			container_counts[id] = container_counts.get(id, 0) + 1
			locations[id] = "Player %d Hand" % p.seat_id
		for id in p.discard_pile:
			container_counts[id] = container_counts.get(id, 0) + 1
			locations[id] = "Player %d Discard" % p.seat_id

	# 2. 场域
	for r in range(FieldState.ROWS_COUNT):
		for s in range(FieldState.MAX_SLOTS_PER_ROW):
			var id: int = field.get_card_at(r, s)
			if id != -1:
				container_counts[id] = container_counts.get(id, 0) + 1
				locations[id] = "Field (%d, %d)" % [r, s]

	# 3. 河流与漩涡与河流稀有奖励堆
	for id in river_cards:
		container_counts[id] = container_counts.get(id, 0) + 1
		locations[id] = "River"
	for id in vortex_cards:
		container_counts[id] = container_counts.get(id, 0) + 1
		locations[id] = "Vortex"
	for id in river_rare_deck:
		container_counts[id] = container_counts.get(id, 0) + 1
		locations[id] = "RiverRareDeck"

	# 4. 关卡板块区 (A 组打出的能力卡)
	for id in stage_a_abilities_played:
		container_counts[id] = container_counts.get(id, 0) + 1
		locations[id] = "StageArea"

	# 5. 永恒者专属牌堆
	for et_id in eternals:
		var et: EternalState = eternals[et_id]
		for id in et.exclusive_deck:
			container_counts[id] = container_counts.get(id, 0) + 1
			locations[id] = "Eternal %s Deck" % String(et.eternal_id)

	# 6. 挂起的待打出营地奖励卡
	if pending_camp_reward_card_id > 0:
		container_counts[pending_camp_reward_card_id] = container_counts.get(pending_camp_reward_card_id, 0) + 1
		locations[pending_camp_reward_card_id] = "PendingCampReward"

	var violated_cards: Array[int] = []
	for inst_id in container_counts.keys():
		var c: int = container_counts[inst_id]
		if c != 1:
			violated_cards.append(inst_id)

	return {
		"is_valid": violated_cards.is_empty(),
		"violated_count": violated_cards.size(),
		"violated_cards": violated_cards,
		"counts": container_counts,
		"locations": locations
	}

# 序列化单张卡牌实例（供 serialize 与 to_save 共用）
func _serialize_card_instance(inst: CardInstance) -> Dictionary:
	var mods_arr: Array = []
	for mod in inst.modifiers:
		if mod != null:
			mods_arr.append({
				"modifier_id": String(mod.modifier_id),
				"modifier_type": int(mod.modifier_type),
				"int_param": int(mod.int_param),
				"string_param": String(mod.string_param),
				"turns_remaining": int(mod.turns_remaining)
			})
	return {
		"instance_id": inst.instance_id,
		"card_id": String(inst.definition.card_id) if inst.definition else "",
		"owner_seat_id": inst.owner_seat_id,
		"current_zone": int(inst.current_zone),
		"slot_coord_x": inst.slot_coord.x,
		"slot_coord_y": inst.slot_coord.y,
		"is_face_down": inst.is_face_down,
		"is_rotated": inst.is_rotated,
		"modifiers": mods_arr,
		"definition_data": MatchSnapshot.serialize_card_definition(inst.definition)
	}


# 从卡牌序列化条目列表还原/重建全局 card_instances 注册表
func _restore_card_instances(cards_data: Array, clear_unlisted: bool = true) -> void:
	var valid_ids: Dictionary = {}
	for c_dict in cards_data:
		if not (c_dict is Dictionary):
			continue
		var inst_id: int = int(c_dict.get("instance_id", 0))
		if inst_id <= 0:
			continue
		valid_ids[inst_id] = true

		var inst: CardInstance = card_instances.get(inst_id, null)
		if inst == null:
			var raw_def: Variant = c_dict.get("definition_data", {})
			var def_dict: Dictionary = (raw_def as Dictionary) if raw_def is Dictionary else {}
			var fallback_cid: String = String(c_dict.get("card_id", ""))
			if def_dict.is_empty() and fallback_cid != "":
				def_dict = SaveSchemaMigrator.infer_definition_data_from_card_id(fallback_cid)
			var def: CardDefinition = MatchSnapshot.deserialize_card_definition(def_dict, fallback_cid)
			inst = CardInstance.new(inst_id, def, int(c_dict.get("owner_seat_id", -1)))
			card_instances[inst_id] = inst
		elif inst.definition == null:
			var raw_def2: Variant = c_dict.get("definition_data", {})
			var def_dict2: Dictionary = (raw_def2 as Dictionary) if raw_def2 is Dictionary else {}
			var fallback_cid2: String = String(c_dict.get("card_id", ""))
			if not def_dict2.is_empty() or fallback_cid2 != "":
				inst.definition = MatchSnapshot.deserialize_card_definition(def_dict2, fallback_cid2)

		inst.owner_seat_id = int(c_dict.get("owner_seat_id", -1))
		inst.current_zone = int(c_dict.get("current_zone", CardInstance.Zone.UNKNOWN)) as CardInstance.Zone
		inst.slot_coord = Vector2i(int(c_dict.get("slot_coord_x", -1)), int(c_dict.get("slot_coord_y", -1)))
		inst.is_face_down = bool(c_dict.get("is_face_down", false))
		inst.is_rotated = bool(c_dict.get("is_rotated", false))

		inst.modifiers.clear()
		var raw_mods: Variant = c_dict.get("modifiers", [])
		if raw_mods is Array:
			for m_dict in raw_mods:
				if m_dict is Dictionary:
					var mod := CardModifier.new()
					mod.modifier_id = StringName(m_dict.get("modifier_id", ""))
					mod.modifier_type = int(m_dict.get("modifier_type", CardModifier.ModifierType.MODIFY_NUMBER)) as CardModifier.ModifierType
					mod.int_param = int(m_dict.get("int_param", 0))
					mod.string_param = StringName(m_dict.get("string_param", ""))
					mod.turns_remaining = int(m_dict.get("turns_remaining", 1))
					inst.modifiers.append(mod)

	if clear_unlisted:
		var existing_keys: Array = card_instances.keys()
		for k in existing_keys:
			if not valid_ids.has(k):
				card_instances.erase(k)


# 构建当前状态对应的 MatchSnapshot（内部共用，不直接拦截 phase，由公开 API 把关）
func _build_snapshot_internal() -> MatchSnapshot:
	var snap := MatchSnapshot.new()
	snap.schema_version = MatchSnapshot.CURRENT_SCHEMA_VERSION
	snap.stage_id = stage_id
	snap.game_mode = int(game_mode)
	snap.phase = int(phase)
	snap.turn_count = turn_count
	snap.current_seat_id = current_seat_id
	snap.is_game_over = is_game_over
	snap.is_victory = is_victory
	snap.game_over_reason = game_over_reason

	var cur_rng_state: int = rng.state if rng != null else rng_state
	snap.rng_seed = rng_seed
	snap.rng_seed_hex = MatchSnapshot.uint64_to_hex(rng_seed)
	snap.rng_state = cur_rng_state
	snap.rng_state_hex = MatchSnapshot.uint64_to_hex(cur_rng_state)

	snap.run_config_data = run_config.to_dict() if run_config != null else {}

	snap.pending_revival_row = pending_revival_row
	snap.pending_revival_candidates = pending_revival_candidates.duplicate()
	snap.pending_revival_seat = pending_revival_seat
	snap.pending_camp_reward_card_id = pending_camp_reward_card_id
	snap.pending_camp_reward_seat = pending_camp_reward_seat
	snap.pending_mummy_seat = pending_mummy_seat
	snap.pending_mummy_draws_left = pending_mummy_draws_left
	snap.pending_mummy_drawn_cards = pending_mummy_drawn_cards.duplicate()
	snap.pending_ghost_seat = pending_ghost_seat

	snap.next_instance_id = next_instance_id

	var sorted_inst_ids: Array = card_instances.keys()
	sorted_inst_ids.sort()
	snap.card_instances_data.clear()
	for inst_id in sorted_inst_ids:
		var inst: CardInstance = card_instances[inst_id]
		if inst != null:
			snap.card_instances_data.append(_serialize_card_instance(inst))

	snap.players_data.clear()
	for p in players:
		if p != null:
			snap.players_data.append(p.serialize())

	snap.field_data = field.serialize() if field != null else {}
	snap.resources_data = resources.serialize() if resources != null else {}

	snap.eternals_data = {}
	var et_keys: Array[String] = []
	for k in eternals.keys():
		et_keys.append(String(k))
	et_keys.sort()
	for k_str in et_keys:
		var et: EternalState = eternals[StringName(k_str)]
		if et != null:
			snap.eternals_data[k_str] = et.serialize()

	snap.revival_shrine = _revival_shrine.duplicate()
	snap.row_eternal_stacks = [[], [], []]
	for r in range(mini(3, row_eternal_stacks.size())):
		var row_arr: Array = []
		for et_name in row_eternal_stacks[r]:
			row_arr.append(StringName(et_name))
		snap.row_eternal_stacks[r] = row_arr

	snap.used_recipes = _used_recipes.duplicate()
	snap.river_cards = river_cards.duplicate()
	snap.vortex_cards = vortex_cards.duplicate()
	snap.river_rare_deck = river_rare_deck.duplicate()
	snap.stage_a_abilities_played = stage_a_abilities_played.duplicate()
	return snap


## 计算当前全量状态的确定性 SHA-256 指纹（键序严格确定，排除时间戳等非状态字段）
func compute_state_hash() -> String:
	return MatchSnapshot.compute_sha256_hex(JSON.stringify(_build_snapshot_internal().to_canonical_state_dict(), "", true))


## 导出强类型中盘状态快照（禁止在未结算 AWAITING_PRESENTATION 时导出半成品）
func to_save() -> MatchSnapshot:
	if phase == Phase.AWAITING_PRESENTATION:
		push_warning("GameState.to_save: 禁止在 Phase.AWAITING_PRESENTATION 期间导出半成品快照")
		return null
	var snap := _build_snapshot_internal()
	snap.state_checksum = snap.compute_checksum()
	return snap


## 从强类型 MatchSnapshot 从零完整还原 GameState，并校验状态不变量与校验和
func from_save(snapshot: MatchSnapshot) -> ValidationResult:
	if snapshot == null:
		return ValidationResult.failure(&"ERR_NULL_SNAPSHOT", "存档快照为 null")
	if snapshot.phase == Phase.AWAITING_PRESENTATION:
		return ValidationResult.failure(&"ERR_AWAITING_PRESENTATION", "禁止恢复未结算的 AWAITING_PRESENTATION 快照")
	if snapshot.players_data.is_empty():
		return ValidationResult.failure(&"ERR_CORRUPTED_SAVE_DATA", "快照中玩家席位列表为空")

	stage_id = snapshot.stage_id
	game_mode = snapshot.game_mode as GameMode
	phase = snapshot.phase as Phase
	turn_count = snapshot.turn_count
	current_seat_id = snapshot.current_seat_id
	is_game_over = snapshot.is_game_over
	is_victory = snapshot.is_victory
	sync_turn_stage_from_state()
	game_over_reason = snapshot.game_over_reason

	pending_revival_row = snapshot.pending_revival_row
	pending_revival_candidates = snapshot.pending_revival_candidates.duplicate()
	pending_revival_seat = snapshot.pending_revival_seat
	pending_camp_reward_card_id = snapshot.pending_camp_reward_card_id
	pending_camp_reward_seat = snapshot.pending_camp_reward_seat
	pending_mummy_seat = snapshot.pending_mummy_seat
	pending_mummy_draws_left = snapshot.pending_mummy_draws_left
	pending_mummy_drawn_cards = snapshot.pending_mummy_drawn_cards.duplicate()
	pending_ghost_seat = snapshot.pending_ghost_seat

	# 严格按顺序恢复 64 位 RNG（必须先写 seed 再写 state，最后回写成员变量）
	var resolved_seed: int = MatchSnapshot.resolve_uint64(snapshot.rng_seed, snapshot.rng_seed_hex)
	var resolved_state: int = MatchSnapshot.resolve_uint64(snapshot.rng_state, snapshot.rng_state_hex)
	if rng == null:
		rng = RandomNumberGenerator.new()
	rng.seed = resolved_seed
	rng.state = resolved_state
	rng_seed = resolved_seed
	rng_state = rng.state

	if not snapshot.run_config_data.is_empty():
		run_config = StageRunConfig.from_dict(snapshot.run_config_data)
	else:
		run_config = null

	next_instance_id = snapshot.next_instance_id

	if field == null:
		field = FieldState.new()
	field.deserialize(snapshot.field_data)

	if resources == null:
		resources = GameResources.new()
	resources.deserialize(snapshot.resources_data)

	players.clear()
	for p_dict in snapshot.players_data:
		var p := PlayerState.new()
		p.deserialize(p_dict)
		players.append(p)

	if current_seat_id < 0 or current_seat_id >= players.size():
		return ValidationResult.failure(&"ERR_INVALID_SEAT", "当前行动席位索引越界: %d" % current_seat_id)

	eternals.clear()
	for k in snapshot.eternals_data.keys():
		var et_dict: Variant = snapshot.eternals_data[k]
		if et_dict is Dictionary:
			var et := EternalState.new()
			et.deserialize(et_dict as Dictionary)
			eternals[StringName(k)] = et

	revival_shrine = snapshot.revival_shrine.duplicate()

	row_eternal_stacks = [[], [], []]
	for r in range(mini(3, snapshot.row_eternal_stacks.size())):
		var row_arr: Array = []
		if snapshot.row_eternal_stacks[r] is Array:
			for et_str in snapshot.row_eternal_stacks[r]:
				row_arr.append(StringName(et_str))
		row_eternal_stacks[r] = row_arr

	used_recipes = snapshot.used_recipes.duplicate()
	river_cards = snapshot.river_cards.duplicate()
	vortex_cards = snapshot.vortex_cards.duplicate()
	river_rare_deck = snapshot.river_rare_deck.duplicate()
	stage_a_abilities_played = snapshot.stage_a_abilities_played.duplicate()

	card_instances.clear()
	_restore_card_instances(snapshot.card_instances_data, true)

	# 校验卡牌唯一容器不变量
	var inv := verify_state_invariants()
	if not inv.get("is_valid", false):
		return ValidationResult.failure(
			&"ERR_STATE_INVARIANT_VIOLATION",
			"存档恢复后卡牌唯一容器不变量校验失败，异常卡牌: %s" % str(inv.get("violated_cards", []))
		)

	# 若快照携带校验和，核对数据未被篡改或截断
	if snapshot.state_checksum != "":
		var actual_hash: String = compute_state_hash()
		if actual_hash != snapshot.state_checksum:
			return ValidationResult.failure(
				&"ERR_CHECKSUM_MISMATCH",
				"快照校验和不匹配 (期望: %s, 实际: %s)" % [snapshot.state_checksum, actual_hash]
			)

	return ValidationResult.success()


# 序列化为深度快照（用于 ActionTransaction 事务回滚与轻量状态导出）
func serialize() -> Dictionary:
	var serialized_players: Array = []
	for p in players:
		serialized_players.append(p.serialize())

	var serialized_eternals: Dictionary = {}
	for k in eternals.keys():
		serialized_eternals[String(k)] = eternals[k].serialize()

	var serialized_cards: Array = []
	for inst_id in card_instances.keys():
		var inst: CardInstance = card_instances[inst_id]
		if inst != null:
			serialized_cards.append(_serialize_card_instance(inst))

	var shrine_arr: Array = []
	for s in revival_shrine:
		shrine_arr.append(String(s))

	var row_stacks_data: Array = []
	for r in range(3):
		var row_s: Array = []
		for et_name in row_eternal_stacks[r]:
			row_s.append(String(et_name))
		row_stacks_data.append(row_s)

	var used_rec: Array = []
	for r_id in used_recipes:
		used_rec.append(String(r_id))

	var cur_rng_state: int = rng.state if rng != null else rng_state

	return {
		"stage_id": String(stage_id),
		"game_mode": int(game_mode),
		"phase": int(phase),
		"pending_revival_row": pending_revival_row,
		"pending_revival_candidates": pending_revival_candidates.map(func(c): return String(c)),
		"pending_revival_seat": pending_revival_seat,
		"pending_camp_reward_card_id": pending_camp_reward_card_id,
		"pending_camp_reward_seat": pending_camp_reward_seat,
		"pending_mummy_seat": pending_mummy_seat,
		"pending_mummy_draws_left": pending_mummy_draws_left,
		"pending_mummy_drawn_cards": pending_mummy_drawn_cards.duplicate(),
		"pending_ghost_seat": pending_ghost_seat,
		"turn_count": turn_count,
		"current_seat_id": current_seat_id,
		"is_game_over": is_game_over,
		"is_victory": is_victory,
		"game_over_reason": game_over_reason,
		"rng_seed": rng_seed,
		"rng_seed_hex": MatchSnapshot.uint64_to_hex(rng_seed),
		"rng_state": cur_rng_state,
		"rng_state_hex": MatchSnapshot.uint64_to_hex(cur_rng_state),
		"run_config": run_config.to_dict() if run_config != null else {},
		"next_instance_id": next_instance_id,
		"field": field.serialize(),
		"resources": resources.serialize(),
		"players": serialized_players,
		"eternals": serialized_eternals,
		"revival_shrine": shrine_arr,
		"row_eternal_stacks": row_stacks_data,
		"used_recipes": used_rec,
		"river_cards": river_cards.duplicate(),
		"vortex_cards": vortex_cards.duplicate(),
		"river_rare_deck": river_rare_deck.duplicate(),
		"rare_river_deck": river_rare_deck.duplicate(),
		"stage_a_abilities_played": stage_a_abilities_played.duplicate(),
		"card_instances": serialized_cards
	}

# 反序列化恢复快照（支持从零重建缺失的 CardInstance 与回滚清除冗余卡牌）
func deserialize(data: Dictionary) -> void:
	stage_id = StringName(data.get("stage_id", "STAGE_A_NATURE_STAR"))
	game_mode = data.get("game_mode", GameMode.SOLO_GOLEMS) as GameMode
	var raw_phase: int = int(data.get("phase", Phase.NORMAL))
	pending_revival_row = int(data.get("pending_revival_row", -1))
	pending_revival_seat = int(data.get("pending_revival_seat", -1))
	pending_camp_reward_card_id = int(data.get("pending_camp_reward_card_id", -1))
	pending_camp_reward_seat = int(data.get("pending_camp_reward_seat", -1))
	pending_mummy_seat = int(data.get("pending_mummy_seat", -1))
	pending_mummy_draws_left = int(data.get("pending_mummy_draws_left", 0))
	pending_mummy_drawn_cards.clear()
	for cid in data.get("pending_mummy_drawn_cards", []):
		pending_mummy_drawn_cards.append(int(cid))
	pending_ghost_seat = int(data.get("pending_ghost_seat", -1))
	pending_revival_candidates.clear()
	for c_str in data.get("pending_revival_candidates", []):
		pending_revival_candidates.append(StringName(c_str))
	# 若存档恢复时处于表现层动画等待态，安全回退为对应的目标阶段或 NORMAL，避免读档卡死
	if raw_phase == Phase.AWAITING_PRESENTATION:
		if pending_revival_row >= 0 and not pending_revival_candidates.is_empty():
			phase = Phase.AWAITING_REVIVAL_CHOICE
		elif pending_camp_reward_card_id > 0:
			phase = Phase.AWAITING_CAMP_REWARD_TARGET
		elif pending_mummy_seat >= 0 and pending_mummy_draws_left > 0:
			phase = Phase.AWAITING_MUMMY_DRAW
		elif pending_ghost_seat >= 0:
			phase = Phase.AWAITING_GHOST_DISCUSSION
		else:
			phase = Phase.NORMAL
	else:
		phase = raw_phase as Phase
	turn_count = data.get("turn_count", 1)
	current_seat_id = data.get("current_seat_id", 0)
	is_game_over = data.get("is_game_over", false)
	is_victory = data.get("is_victory", false)
	game_over_reason = data.get("game_over_reason", "")
	effect_queue.clear()
	for eff_d in data.get("effect_queue", []):
		if eff_d is Dictionary:
			effect_queue.append(PendingEffectContext.from_dict(eff_d))
	sync_turn_stage_from_state()

	var resolved_seed: int = MatchSnapshot.resolve_uint64(int(data.get("rng_seed", 0)), String(data.get("rng_seed_hex", "")))
	var resolved_state: int = MatchSnapshot.resolve_uint64(int(data.get("rng_state", 0)), String(data.get("rng_state_hex", "")))
	if rng == null:
		rng = RandomNumberGenerator.new()
	rng.seed = resolved_seed
	rng.state = resolved_state
	rng_seed = resolved_seed
	rng_state = rng.state

	var rc_data: Variant = data.get("run_config", data.get("run_config_data", {}))
	if rc_data is Dictionary and not (rc_data as Dictionary).is_empty():
		run_config = StageRunConfig.from_dict(rc_data as Dictionary)
	elif data.has("run_config"):
		run_config = null

	next_instance_id = data.get("next_instance_id", 1)

	field.deserialize(data.get("field", {}))
	resources.deserialize(data.get("resources", {}))

	var players_data: Array = data.get("players", [])
	players.clear()
	for p_dict in players_data:
		var p: PlayerState = PlayerState.new()
		p.deserialize(p_dict)
		players.append(p)

	var eternals_data: Dictionary = data.get("eternals", {})
	eternals.clear()
	for k in eternals_data.keys():
		var et: EternalState = EternalState.new()
		et.deserialize(eternals_data[k])
		eternals[StringName(k)] = et

	revival_shrine.clear()
	for s in data.get("revival_shrine", []):
		revival_shrine.append(StringName(s))

	row_eternal_stacks = [[], [], []]
	var row_stacks_data: Array = data.get("row_eternal_stacks", [[], [], []])
	for r in range(mini(3, row_stacks_data.size())):
		for et_str in row_stacks_data[r]:
			row_eternal_stacks[r].append(StringName(et_str))

	used_recipes.clear()
	for r_str in data.get("used_recipes", []):
		used_recipes.append(StringName(r_str))

	river_cards.clear()
	for id in data.get("river_cards", []):
		river_cards.append(int(id))

	vortex_cards.clear()
	for id in data.get("vortex_cards", []):
		vortex_cards.append(int(id))

	river_rare_deck.clear()
	var rare_data: Array = data.get("river_rare_deck", data.get("rare_river_deck", []))
	for id in rare_data:
		river_rare_deck.append(int(id))

	stage_a_abilities_played.clear()
	for id in data.get("stage_a_abilities_played", []):
		stage_a_abilities_played.append(int(id))

	var cards_data: Array = data.get("card_instances", [])
	_restore_card_instances(cards_data, true)
