# 权威游戏全局状态树 (继承 RefCounted，持有全局唯一卡牌注册表与所有业务子状态)
class_name GameState
extends RefCounted

# 元数据与生命周期
var stage_id: StringName = &"STAGE_A_NATURE_STAR"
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
var card_instances: Dictionary = {} # Dictionary[int, CardInstance]
var next_instance_id: int = 1

# 子系统模型
var players: Array[PlayerState] = []
var field: FieldState
var resources: GameResources
var eternals: Dictionary = {}       # Dictionary[StringName, EternalState]

# 公共卡牌容器 (只保存 instance_id)
var river_cards: Array[int] = []    # 生命之河
var vortex_cards: Array[int] = []   # 弃牌旋涡
var rare_river_deck: Array[int] = [] # 河流奖励专属稀有牌堆

func _init() -> void:
	rng = RandomNumberGenerator.new()
	field = FieldState.new()
	resources = GameResources.new()
	players = []
	eternals = {}
	card_instances = {}
	river_cards = []
	vortex_cards = []
	rare_river_deck = []
	turn_count = 1
	current_seat_id = 0
	is_game_over = false
	is_victory = false
	game_over_reason = ""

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

# 获取所有当前激活生效的诅咒 ID 列表
func get_active_curses() -> Array[StringName]:
	var result: Array[StringName] = []
	for et_id in eternals:
		var et: EternalState = eternals[et_id]
		if et.is_curse_active():
			result.append(et.curse_id)
	return result

# 检查特定诅咒是否处于激活状态
func is_curse_active(curse_id: StringName) -> bool:
	for et_id in eternals:
		var et: EternalState = eternals[et_id]
		if et.curse_id == curse_id and et.is_curse_active():
			return true
	return false

# 状态不变量完整性自检 (任意卡牌在任意合法时刻必须且只能存在于一个有效容器)
func verify_state_invariants() -> Dictionary:
	var container_counts: Dictionary = {} # instance_id -> count
	var locations: Dictionary = {}        # instance_id -> location_desc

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
		for s in range(FieldState.SLOTS_PER_ROW):
			var id: int = field.get_card_at(r, s)
			if id != -1:
				container_counts[id] = container_counts.get(id, 0) + 1
				locations[id] = "Field (%d, %d)" % [r, s]

	# 3. 河流与漩涡与稀有牌堆
	for id in river_cards:
		container_counts[id] = container_counts.get(id, 0) + 1
		locations[id] = "River"
	for id in vortex_cards:
		container_counts[id] = container_counts.get(id, 0) + 1
		locations[id] = "Vortex"
	for id in rare_river_deck:
		container_counts[id] = container_counts.get(id, 0) + 1
		locations[id] = "RareRiverDeck"

	# 4. 永恒者专属牌堆
	for et_id in eternals:
		var et: EternalState = eternals[et_id]
		for id in et.exclusive_deck:
			container_counts[id] = container_counts.get(id, 0) + 1
			locations[id] = "Eternal %s Deck" % String(et.eternal_id)

	# 检查冲突或遗漏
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

# 序列化为字典快照 (供 ActionTransaction 快照与存档)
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
		var card_dict: Dictionary = {
			"instance_id": inst.instance_id,
			"card_id": String(inst.definition.card_id) if inst.definition else "",
			"owner_seat_id": inst.owner_seat_id,
			"current_zone": int(inst.current_zone),
			"slot_coord_x": inst.slot_coord.x,
			"slot_coord_y": inst.slot_coord.y,
			"is_face_down": inst.is_face_down
		}
		serialized_cards.append(card_dict)

	return {
		"stage_id": String(stage_id),
		"turn_count": turn_count,
		"current_seat_id": current_seat_id,
		"is_game_over": is_game_over,
		"is_victory": is_victory,
		"game_over_reason": game_over_reason,
		"rng_seed": rng_seed,
		"rng_state": rng.state,
		"next_instance_id": next_instance_id,
		"field": field.serialize(),
		"resources": resources.serialize(),
		"players": serialized_players,
		"eternals": serialized_eternals,
		"river_cards": river_cards.duplicate(),
		"vortex_cards": vortex_cards.duplicate(),
		"rare_river_deck": rare_river_deck.duplicate(),
		"card_instances": serialized_cards
	}

# 反序列化恢复状态
func deserialize(data: Dictionary) -> void:
	stage_id = StringName(data.get("stage_id", "STAGE_A_NATURE_STAR"))
	turn_count = data.get("turn_count", 1)
	current_seat_id = data.get("current_seat_id", 0)
	is_game_over = data.get("is_game_over", false)
	is_victory = data.get("is_victory", false)
	game_over_reason = data.get("game_over_reason", "")
	rng_seed = data.get("rng_seed", 0)
	rng.seed = rng_seed
	rng.state = data.get("rng_state", 0)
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

	river_cards.clear()
	for id in data.get("river_cards", []):
		river_cards.append(int(id))

	vortex_cards.clear()
	for id in data.get("vortex_cards", []):
		vortex_cards.append(int(id))

	rare_river_deck.clear()
	for id in data.get("rare_river_deck", []):
		rare_river_deck.append(int(id))

	# 恢复 CardInstance 的动态属性
	var cards_data: Array = data.get("card_instances", [])
	for c_dict in cards_data:
		var inst_id: int = int(c_dict.get("instance_id", 0))
		if card_instances.has(inst_id):
			var inst: CardInstance = card_instances[inst_id]
			inst.owner_seat_id = int(c_dict.get("owner_seat_id", -1))
			inst.current_zone = c_dict.get("current_zone", CardInstance.Zone.UNKNOWN) as CardInstance.Zone
			inst.slot_coord = Vector2i(int(c_dict.get("slot_coord_x", -1)), int(c_dict.get("slot_coord_y", -1)))
			inst.is_face_down = c_dict.get("is_face_down", false)
