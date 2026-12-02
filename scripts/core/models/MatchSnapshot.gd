## 强类型单局中盘状态快照 (Resource)
## 自包含完整对局状态，支持从零重建 GameState 与 64 位无损 RNG 恢复
class_name MatchSnapshot
extends Resource

const CURRENT_SCHEMA_VERSION: int = 2
const ZERO_HEX_64: String = "0000000000000000"

@export var schema_version: int = CURRENT_SCHEMA_VERSION
@export var stage_id: StringName = &"STAGE_A_NATURE_STAR"
@export var game_mode: int = 0
@export var phase: int = 0
@export var turn_count: int = 1
@export var current_seat_id: int = 0
@export var is_game_over: bool = false
@export var is_victory: bool = false
@export var game_over_reason: String = ""

## 随机种子与状态（同时保存 64 位整数与无损 16 进制字符串，防止 JSON 53-bit 精度截断）
@export var rng_seed: int = 0
@export var rng_seed_hex: String = ZERO_HEX_64
@export var rng_state: int = 0
@export var rng_state_hex: String = ZERO_HEX_64

## 对局运行配置字典（由 StageRunConfig.to_dict() 生成）
@export var run_config_data: Dictionary = {}

## 逻辑挂起态上下文
@export var pending_revival_row: int = -1
@export var pending_revival_candidates: Array[StringName] = []
@export var pending_revival_seat: int = -1
@export var pending_camp_reward_card_id: int = -1
@export var pending_camp_reward_seat: int = -1
@export var pending_mummy_seat: int = -1
@export var pending_mummy_draws_left: int = 0
@export var pending_mummy_drawn_cards: Array[int] = []
@export var pending_ghost_seat: int = -1

## 全局唯一卡牌实例注册表与子系统状态
@export var next_instance_id: int = 1
@export var card_instances_data: Array[Dictionary] = []
@export var players_data: Array[Dictionary] = []
@export var field_data: Dictionary = {}
@export var resources_data: Dictionary = {}
@export var eternals_data: Dictionary = {}
@export var revival_shrine: Array[StringName] = []
@export var row_eternal_stacks: Array = [[], [], []]
@export var used_recipes: Array[StringName] = []
@export var river_cards: Array[int] = []
@export var vortex_cards: Array[int] = []
@export var river_rare_deck: Array[int] = []
@export var stage_a_abilities_played: Array[int] = []

## 基于规范化状态计算的 SHA-256 确定性指纹
@export var state_checksum: String = ""


## 将 64 位整数无损编码为固定 16 字符小写 16 进制字符串
static func uint64_to_hex(val: int) -> String:
	var buf := PackedByteArray()
	buf.resize(8)
	buf.encode_u64(0, val)
	return buf.hex_encode()


## 校验 64 位 16 进制字符串格式是否合法
static func is_valid_hex64(hex_str: String) -> bool:
	var clean := hex_str.strip_edges().trim_prefix("0x").trim_prefix("0X")
	return clean.length() == 16 and clean.is_valid_hex_number(false)


## 将 16 进制字符串无损解码为 64 位整数
static func hex_to_uint64(hex_str: String) -> int:
	var clean := hex_str.strip_edges().trim_prefix("0x").trim_prefix("0X")
	if clean.length() != 16 or not clean.is_valid_hex_number(false):
		return 0
	var buf := clean.hex_decode()
	if buf.size() != 8:
		return 0
	return buf.decode_u64(0)


## 从整数与 hex 备份中解析无损 64 位值（优先采信有效的非全零 hex，兼容全零与手工整型赋值）
static func resolve_uint64(int_val: int, hex_val: String) -> int:
	if is_valid_hex64(hex_val):
		var clean := hex_val.strip_edges().trim_prefix("0x").trim_prefix("0X").to_lower()
		if clean != ZERO_HEX_64 or int_val == 0:
			return hex_to_uint64(clean)
	return int_val


## 序列化单张 CardDefinition 为自包含字典
static func serialize_card_definition(def: CardDefinition) -> Dictionary:
	if def == null:
		return {}
	return {
		"card_id": String(def.card_id),
		"card_type": int(def.card_type),
		"number_value": int(def.number_value),
		"primary_color": int(def.primary_color),
		"secondary_color": int(def.secondary_color),
		"rarity": int(def.rarity),
		"ability_id": String(def.ability_id),
		"eternal_group": String(def.eternal_group),
		"display_name": String(def.display_name),
		"description": String(def.description)
	}


## 从自包含字典还原强类型 CardDefinition（营地奖励卡复用静态单例）
static func deserialize_card_definition(def_data: Dictionary, fallback_card_id: String = "") -> CardDefinition:
	var cid_str: String = String(def_data.get("card_id", fallback_card_id))
	if cid_str == String(CardDefinition.CAMP_REWARD_DEF_ID):
		return CardFactory.get_camp_reward_definition()

	var def := CardDefinition.new()
	def.card_id = StringName(cid_str)
	def.card_type = int(def_data.get("card_type", CardDefinition.CardType.NUMBER)) as CardDefinition.CardType
	def.number_value = int(def_data.get("number_value", 0))
	def.primary_color = int(def_data.get("primary_color", CardDefinition.CardColor.NONE)) as CardDefinition.CardColor
	def.secondary_color = int(def_data.get("secondary_color", CardDefinition.CardColor.NONE)) as CardDefinition.CardColor
	def.rarity = int(def_data.get("rarity", CardDefinition.Rarity.COMMON)) as CardDefinition.Rarity
	def.ability_id = StringName(def_data.get("ability_id", ""))
	def.eternal_group = StringName(def_data.get("eternal_group", ""))
	def.display_name = String(def_data.get("display_name", ""))
	def.description = String(def_data.get("description", ""))
	return def


## 规范化 JSON 编码（字典按键名升序，String 与 StringName 统一编码，保证跨平台/跨格式确定性）
static func canonical_json_encode(val: Variant) -> String:
	if val == null:
		return "null"
	if val is bool:
		return "true" if val else "false"
	if val is int:
		return str(val)
	if val is float:
		var f: float = val
		if is_equal_approx(f, round(f)) and absf(f) < 9007199254740992.0:
			return str(int(round(f)))
		return JSON.stringify(f)
	if val is String or val is StringName:
		return JSON.stringify(String(val))
	if val is Array:
		var arr: Array = val
		var parts: PackedStringArray = PackedStringArray()
		for item in arr:
			parts.append(canonical_json_encode(item))
		return "[" + ",".join(parts) + "]"
	if val is Dictionary:
		var dict: Dictionary = val
		var keys_str: PackedStringArray = PackedStringArray()
		var key_map: Dictionary = {}
		for k in dict.keys():
			var ks: String = String(k)
			keys_str.append(ks)
			key_map[ks] = k
		keys_str.sort()
		var parts: PackedStringArray = PackedStringArray()
		for k_str in keys_str:
			parts.append(JSON.stringify(k_str) + ":" + canonical_json_encode(dict[key_map[k_str]]))
		return "{" + ",".join(parts) + "}"
	return JSON.stringify(str(val))


## 计算任意规范化字典或字符串的 SHA-256 16 进制摘要
static func compute_sha256_hex(val: Variant) -> String:
	var canonical_str: String = val if val is String else canonical_json_encode(val)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(canonical_str.to_utf8_buffer())
	return ctx.finish().hex_encode()


## 生成用于确定性哈希计算的规范化状态字典（严格排序，排除时间戳与校验和自身）
func to_canonical_state_dict() -> Dictionary:
	var resolved_seed: int = resolve_uint64(rng_seed, rng_seed_hex)
	var resolved_state: int = resolve_uint64(rng_state, rng_state_hex)

	var sorted_cards: Array = []
	for c in card_instances_data:
		if c is Dictionary:
			var raw_c: Dictionary = c as Dictionary
			var raw_mods: Array = raw_c.get("modifiers", [])
			if raw_mods.is_empty():
				sorted_cards.append(raw_c)
			else:
				var c_copy: Dictionary = raw_c.duplicate(false)
				var norm_mods: Array = []
				for m in raw_mods:
					if m is Dictionary:
						norm_mods.append({
							"modifier_id": String(m.get("modifier_id", "")),
							"modifier_type": int(m.get("modifier_type", 0)),
							"int_param": int(m.get("int_param", 0)),
							"string_param": String(m.get("string_param", "")),
							"turns_remaining": int(m.get("turns_remaining", 1))
						})
				c_copy["modifiers"] = norm_mods
				sorted_cards.append(c_copy)
	if sorted_cards.size() > 1:
		var needs_sort := false
		var prev_id: int = int(sorted_cards[0].get("instance_id", 0))
		for idx in range(1, sorted_cards.size()):
			var cur_id: int = int(sorted_cards[idx].get("instance_id", 0))
			if cur_id < prev_id:
				needs_sort = true
				break
			prev_id = cur_id
		if needs_sort:
			sorted_cards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a.get("instance_id", 0)) < int(b.get("instance_id", 0))
			)

	var sorted_players: Array = []
	for p in players_data:
		if p is Dictionary:
			sorted_players.append(p)
	if sorted_players.size() > 1:
		var p_needs_sort := false
		var prev_seat: int = int(sorted_players[0].get("seat_id", 0))
		for idx in range(1, sorted_players.size()):
			var cur_seat: int = int(sorted_players[idx].get("seat_id", 0))
			if cur_seat < prev_seat:
				p_needs_sort = true
				break
			prev_seat = cur_seat
		if p_needs_sort:
			sorted_players.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a.get("seat_id", 0)) < int(b.get("seat_id", 0))
			)

	var sorted_eternals: Dictionary = {}
	for k in eternals_data.keys():
		var raw_et: Variant = eternals_data[k]
		if raw_et is Dictionary:
			sorted_eternals[String(k)] = raw_et

	var rev_cand_arr: Array = []
	for item in pending_revival_candidates:
		rev_cand_arr.append(String(item))

	var shrine_arr: Array = []
	for item in revival_shrine:
		shrine_arr.append(String(item))

	var stacks_arr: Array = []
	for row_list in row_eternal_stacks:
		var r_arr: Array = []
		if row_list is Array:
			for item in row_list:
				r_arr.append(String(item))
		stacks_arr.append(r_arr)

	var used_rec_arr: Array = []
	for item in used_recipes:
		used_rec_arr.append(String(item))

	return {
		"stage_id": String(stage_id),
		"game_mode": int(game_mode),
		"phase": int(phase),
		"turn_count": int(turn_count),
		"current_seat_id": int(current_seat_id),
		"is_game_over": bool(is_game_over),
		"is_victory": bool(is_victory),
		"game_over_reason": String(game_over_reason),
		"rng_seed_hex": uint64_to_hex(resolved_seed),
		"rng_state_hex": uint64_to_hex(resolved_state),
		"run_config_data": run_config_data.duplicate(true),
		"pending_revival_row": int(pending_revival_row),
		"pending_revival_candidates": rev_cand_arr,
		"pending_revival_seat": int(pending_revival_seat),
		"pending_camp_reward_card_id": int(pending_camp_reward_card_id),
		"pending_camp_reward_seat": int(pending_camp_reward_seat),
		"pending_mummy_seat": int(pending_mummy_seat),
		"pending_mummy_draws_left": int(pending_mummy_draws_left),
		"pending_mummy_drawn_cards": pending_mummy_drawn_cards.duplicate(),
		"pending_ghost_seat": int(pending_ghost_seat),
		"next_instance_id": int(next_instance_id),
		"card_instances_data": sorted_cards,
		"players_data": sorted_players,
		"field_data": field_data.duplicate(true),
		"resources_data": resources_data.duplicate(true),
		"eternals_data": sorted_eternals,
		"revival_shrine": shrine_arr,
		"row_eternal_stacks": stacks_arr,
		"used_recipes": used_rec_arr,
		"river_cards": river_cards.duplicate(),
		"vortex_cards": vortex_cards.duplicate(),
		"river_rare_deck": river_rare_deck.duplicate(),
		"stage_a_abilities_played": stage_a_abilities_played.duplicate()
	}


## 计算快照的规范化 SHA-256 校验和
func compute_checksum() -> String:
	return compute_sha256_hex(to_canonical_state_dict())


## 序列化为纯字典（供 JSON 存储）
func to_dict() -> Dictionary:
	var resolved_seed: int = resolve_uint64(rng_seed, rng_seed_hex)
	var resolved_state: int = resolve_uint64(rng_state, rng_state_hex)
	var rev_cands: Array = []
	for item in pending_revival_candidates:
		rev_cands.append(String(item))
	var shrine_arr: Array = []
	for item in revival_shrine:
		shrine_arr.append(String(item))
	var stacks_arr: Array = []
	for row_list in row_eternal_stacks:
		var row_arr: Array = []
		if row_list is Array:
			for item in row_list:
				row_arr.append(String(item))
		stacks_arr.append(row_arr)
	var used_arr: Array = []
	for item in used_recipes:
		used_arr.append(String(item))

	var cards_arr: Array = []
	for c in card_instances_data:
		if c is Dictionary:
			cards_arr.append((c as Dictionary).duplicate(true))

	var players_arr: Array = []
	for p in players_data:
		if p is Dictionary:
			players_arr.append((p as Dictionary).duplicate(true))

	return {
		"schema_version": schema_version,
		"stage_id": String(stage_id),
		"game_mode": int(game_mode),
		"phase": int(phase),
		"turn_count": int(turn_count),
		"current_seat_id": int(current_seat_id),
		"is_game_over": bool(is_game_over),
		"is_victory": bool(is_victory),
		"game_over_reason": String(game_over_reason),
		"rng_seed": resolved_seed,
		"rng_seed_hex": uint64_to_hex(resolved_seed),
		"rng_state": resolved_state,
		"rng_state_hex": uint64_to_hex(resolved_state),
		"run_config_data": run_config_data.duplicate(true),
		"pending_revival_row": int(pending_revival_row),
		"pending_revival_candidates": rev_cands,
		"pending_revival_seat": int(pending_revival_seat),
		"pending_camp_reward_card_id": int(pending_camp_reward_card_id),
		"pending_camp_reward_seat": int(pending_camp_reward_seat),
		"pending_mummy_seat": int(pending_mummy_seat),
		"pending_mummy_draws_left": int(pending_mummy_draws_left),
		"pending_mummy_drawn_cards": pending_mummy_drawn_cards.duplicate(),
		"pending_ghost_seat": int(pending_ghost_seat),
		"next_instance_id": int(next_instance_id),
		"card_instances_data": cards_arr,
		"players_data": players_arr,
		"field_data": field_data.duplicate(true),
		"resources_data": resources_data.duplicate(true),
		"eternals_data": eternals_data.duplicate(true),
		"revival_shrine": shrine_arr,
		"row_eternal_stacks": stacks_arr,
		"used_recipes": used_arr,
		"river_cards": river_cards.duplicate(),
		"vortex_cards": vortex_cards.duplicate(),
		"river_rare_deck": river_rare_deck.duplicate(),
		"stage_a_abilities_played": stage_a_abilities_played.duplicate(),
		"state_checksum": state_checksum
	}


## 从字典反序列化构造 MatchSnapshot
static func from_dict(data: Dictionary) -> MatchSnapshot:
	var snap := MatchSnapshot.new()
	snap.schema_version = int(data.get("schema_version", CURRENT_SCHEMA_VERSION))
	snap.stage_id = StringName(data.get("stage_id", "STAGE_A_NATURE_STAR"))
	snap.game_mode = int(data.get("game_mode", 0))
	snap.phase = int(data.get("phase", 0))
	snap.turn_count = int(data.get("turn_count", 1))
	snap.current_seat_id = int(data.get("current_seat_id", 0))
	snap.is_game_over = bool(data.get("is_game_over", false))
	snap.is_victory = bool(data.get("is_victory", false))
	snap.game_over_reason = String(data.get("game_over_reason", ""))

	var raw_seed_int: int = int(data.get("rng_seed", 0))
	var raw_seed_hex: String = String(data.get("rng_seed_hex", ""))
	var resolved_seed: int = resolve_uint64(raw_seed_int, raw_seed_hex)
	snap.rng_seed = resolved_seed
	snap.rng_seed_hex = uint64_to_hex(resolved_seed)

	var raw_state_int: int = int(data.get("rng_state", 0))
	var raw_state_hex: String = String(data.get("rng_state_hex", ""))
	var resolved_state: int = resolve_uint64(raw_state_int, raw_state_hex)
	snap.rng_state = resolved_state
	snap.rng_state_hex = uint64_to_hex(resolved_state)

	var rc: Variant = data.get("run_config_data", {})
	snap.run_config_data = (rc as Dictionary).duplicate(true) if rc is Dictionary else {}

	snap.pending_revival_row = int(data.get("pending_revival_row", -1))
	snap.pending_revival_candidates.clear()
	for item in data.get("pending_revival_candidates", []):
		snap.pending_revival_candidates.append(StringName(item))
	snap.pending_revival_seat = int(data.get("pending_revival_seat", -1))
	snap.pending_camp_reward_card_id = int(data.get("pending_camp_reward_card_id", -1))
	snap.pending_camp_reward_seat = int(data.get("pending_camp_reward_seat", -1))
	snap.pending_mummy_seat = int(data.get("pending_mummy_seat", -1))
	snap.pending_mummy_draws_left = int(data.get("pending_mummy_draws_left", 0))
	snap.pending_mummy_drawn_cards.clear()
	for cid in data.get("pending_mummy_drawn_cards", []):
		snap.pending_mummy_drawn_cards.append(int(cid))
	snap.pending_ghost_seat = int(data.get("pending_ghost_seat", -1))

	snap.next_instance_id = int(data.get("next_instance_id", 1))

	snap.card_instances_data.clear()
	for c in data.get("card_instances_data", []):
		if c is Dictionary:
			snap.card_instances_data.append((c as Dictionary).duplicate(true))

	snap.players_data.clear()
	for p in data.get("players_data", []):
		if p is Dictionary:
			snap.players_data.append((p as Dictionary).duplicate(true))

	var fd: Variant = data.get("field_data", {})
	snap.field_data = (fd as Dictionary).duplicate(true) if fd is Dictionary else {}

	var rd: Variant = data.get("resources_data", {})
	snap.resources_data = (rd as Dictionary).duplicate(true) if rd is Dictionary else {}

	var ed: Variant = data.get("eternals_data", {})
	snap.eternals_data = (ed as Dictionary).duplicate(true) if ed is Dictionary else {}

	snap.revival_shrine.clear()
	for item in data.get("revival_shrine", []):
		snap.revival_shrine.append(StringName(item))

	snap.row_eternal_stacks = [[], [], []]
	var raw_stacks: Variant = data.get("row_eternal_stacks", [])
	if raw_stacks is Array:
		for r in range(mini(3, (raw_stacks as Array).size())):
			var row_arr: Array = []
			if raw_stacks[r] is Array:
				for item in raw_stacks[r]:
					row_arr.append(StringName(item))
			snap.row_eternal_stacks[r] = row_arr

	snap.used_recipes.clear()
	for item in data.get("used_recipes", []):
		snap.used_recipes.append(StringName(item))

	snap.river_cards.clear()
	for cid in data.get("river_cards", []):
		snap.river_cards.append(int(cid))

	snap.vortex_cards.clear()
	for cid in data.get("vortex_cards", []):
		snap.vortex_cards.append(int(cid))

	snap.river_rare_deck.clear()
	for cid in data.get("river_rare_deck", []):
		snap.river_rare_deck.append(int(cid))

	snap.stage_a_abilities_played.clear()
	for cid in data.get("stage_a_abilities_played", []):
		snap.stage_a_abilities_played.append(int(cid))

	snap.state_checksum = String(data.get("state_checksum", ""))
	return snap
