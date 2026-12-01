## 存档版本校验与平滑迁移器 (RefCounted)
## 支持 v0 (旧 SceneRouter / 裸 GameState) -> v1 (扁平 SaveData) -> v2 (强类型 MatchSnapshot + ReplayLog)
## 严格拦截未来高版本存档 (ERR_FUTURE_SCHEMA_VERSION) 与损坏数据 (ERR_CORRUPTED_SAVE_DATA)
class_name SaveSchemaMigrator
extends RefCounted

const CURRENT_SCHEMA_VERSION: int = 2
const SAVE_KIND_CAMPAIGN_ONLY: int = 0
const SAVE_KIND_MID_MATCH: int = 1
const SAVE_KIND_REPLAY_ARCHIVE: int = 2

static var _eternal_card_def_cache: Dictionary = {}
static var _eternal_card_cache_loaded: bool = false


## 将任意原始字典迁移至最新 v2 规范化 SaveData 字典
## 返回: { "ok": bool, "error_code": StringName, "message": String, "data": Dictionary, "migrated_from_version": int }
static func migrate_dict_to_latest(raw_dict: Dictionary) -> Dictionary:
	if raw_dict == null or raw_dict.is_empty():
		return _fail(&"ERR_CORRUPTED_SAVE_DATA", "存档字典为空，无法解析", -1)

	var source_version: int = 0
	if raw_dict.has("schema_version"):
		var raw_ver: Variant = raw_dict.get("schema_version")
		if not (raw_ver is int or raw_ver is float):
			return _fail(&"ERR_CORRUPTED_SAVE_DATA", "schema_version 字段类型非法", -1)
		source_version = int(raw_ver)

	if source_version < 0:
		return _fail(&"ERR_CORRUPTED_SAVE_DATA", "非法的负版本号: %d" % source_version, source_version)

	if source_version > CURRENT_SCHEMA_VERSION:
		return _fail(
			&"ERR_FUTURE_SCHEMA_VERSION",
			"存档版本 (v%d) 高于当前引擎支持版本 (v%d)，已拒绝加载以防损坏数据" % [source_version, CURRENT_SCHEMA_VERSION],
			source_version
		)

	var working: Dictionary = raw_dict.duplicate(true)
	var current_ver: int = source_version

	# v0 -> v1
	if current_ver == 0:
		var m0 := _migrate_v0_to_v1(working)
		if not m0["ok"]:
			return _fail(m0["error_code"], m0["message"], source_version)
		working = m0["data"]
		current_ver = 1

	# v1 -> v2
	if current_ver == 1:
		var m1 := _migrate_v1_to_v2(working)
		if not m1["ok"]:
			return _fail(m1["error_code"], m1["message"], source_version)
		working = m1["data"]
		current_ver = 2

	# v2 完整性校验
	var v2_check := _validate_v2_dict(working)
	if not v2_check["ok"]:
		return _fail(v2_check["error_code"], v2_check["message"], source_version)

	return {
		"ok": true,
		"error_code": &"",
		"message": "",
		"data": working,
		"migrated_from_version": source_version
	}


## 校验并迁移 SaveData Resource 至最新版本
## 返回: { "ok": bool, "error_code": StringName, "message": String, "save_data": Resource, "migrated_from_version": int }
static func migrate_resource_to_latest(res: Resource) -> Dictionary:
	if res == null:
		return {
			"ok": false,
			"error_code": &"ERR_CORRUPTED_SAVE_DATA",
			"message": "存档资源为 null 或加载失败",
			"save_data": null,
			"migrated_from_version": -1
		}

	var raw_ver: Variant = res.get("schema_version")
	var ver: int = int(raw_ver) if (raw_ver is int or raw_ver is float) else 0
	if ver > CURRENT_SCHEMA_VERSION:
		return {
			"ok": false,
			"error_code": &"ERR_FUTURE_SCHEMA_VERSION",
			"message": "存档资源版本 (v%d) 高于当前支持版本 (v%d)" % [ver, CURRENT_SCHEMA_VERSION],
			"save_data": null,
			"migrated_from_version": ver
		}

	if not res.has_method("to_dict"):
		return {
			"ok": false,
			"error_code": &"ERR_CORRUPTED_SAVE_DATA",
			"message": "资源对象缺少 to_dict() 方法，非有效 SaveData 资源",
			"save_data": null,
			"migrated_from_version": ver
		}

	var raw_dict: Dictionary = res.call("to_dict")
	raw_dict["schema_version"] = ver
	var migrated := migrate_dict_to_latest(raw_dict)
	if not migrated["ok"]:
		return {
			"ok": false,
			"error_code": migrated["error_code"],
			"message": migrated["message"],
			"save_data": null,
			"migrated_from_version": ver
		}

	var script_res: Variant = res.get_script()
	if ver == CURRENT_SCHEMA_VERSION and script_res != null:
		# 补齐 hex 等派生字段后返回原强类型实例或重建标准实例
		var rebuilt: Resource = script_res.call("from_dict", migrated["data"])
		return {
			"ok": true,
			"error_code": &"",
			"message": "",
			"save_data": rebuilt,
			"migrated_from_version": ver
		}
	elif script_res != null and script_res.has_method("from_dict"):
		var migrated_res: Resource = script_res.call("from_dict", migrated["data"])
		return {
			"ok": true,
			"error_code": &"",
			"message": "",
			"save_data": migrated_res,
			"migrated_from_version": ver
		}

	return {
		"ok": false,
		"error_code": &"ERR_CORRUPTED_SAVE_DATA",
		"message": "无法实例化目标 SaveData 脚本",
		"save_data": null,
		"migrated_from_version": ver
	}


## v0 -> v1 迁移
static func _migrate_v0_to_v1(raw: Dictionary) -> Dictionary:
	var has_campaign_keys: bool = raw.has("unlocked_stages") or raw.has("stage_records")
	var has_match_keys: bool = raw.has("players") or raw.has("players_data") or raw.has("field") or raw.has("field_data") or raw.has("card_instances") or raw.has("card_instances_data")

	# 情况 A：旧 SceneRouter / CampaignProgress 战役字典
	if has_campaign_keys and not raw.has("players") and not raw.has("players_data"):
		var camp_copy := raw.duplicate(true)
		var v1_camp: Dictionary = {
			"schema_version": 1,
			"save_kind": SAVE_KIND_CAMPAIGN_ONLY,
			"saved_at_unix": int(raw.get("saved_at_unix", 0)),
			"stage_id": String(raw.get("stage_id", "STAGE_A_NATURE_STAR")),
			"campaign_data": camp_copy
		}
		return {"ok": true, "error_code": &"", "message": "", "data": v1_camp}

	# 情况 B：裸 GameState.serialize() 字典
	if has_match_keys:
		var seed_int: int = int(raw.get("rng_seed", 0))
		var seed_hex: String = String(raw.get("rng_seed_hex", ""))
		if not MatchSnapshot.is_valid_hex64(seed_hex):
			seed_hex = MatchSnapshot.uint64_to_hex(seed_int)

		var state_int: int = int(raw.get("rng_state", 0))
		var state_hex: String = String(raw.get("rng_state_hex", ""))
		if not MatchSnapshot.is_valid_hex64(state_hex):
			state_hex = MatchSnapshot.uint64_to_hex(state_int)

		var run_cfg: Dictionary = {}
		if raw.has("run_config_data") and raw["run_config_data"] is Dictionary and not (raw["run_config_data"] as Dictionary).is_empty():
			run_cfg = (raw["run_config_data"] as Dictionary).duplicate(true)
		elif raw.has("run_config") and raw["run_config"] is Dictionary and not (raw["run_config"] as Dictionary).is_empty():
			run_cfg = (raw["run_config"] as Dictionary).duplicate(true)
		else:
			run_cfg = _infer_run_config_dict(raw)

		var res_dict: Dictionary = {}
		if raw.get("resources") is Dictionary:
			res_dict = (raw["resources"] as Dictionary).duplicate(true)
		elif raw.get("resources_data") is Dictionary:
			res_dict = (raw["resources_data"] as Dictionary).duplicate(true)

		var v1_match: Dictionary = raw.duplicate(true)
		v1_match["schema_version"] = 1
		v1_match["save_kind"] = SAVE_KIND_MID_MATCH
		v1_match["rng_seed"] = seed_int
		v1_match["rng_seed_hex"] = seed_hex
		v1_match["rng_state"] = state_int
		v1_match["rng_state_hex"] = state_hex
		v1_match["run_config_data"] = run_cfg
		v1_match["stars_collected"] = int(res_dict.get("star_count", raw.get("stars_collected", 0)))
		v1_match["active_curses"] = _extract_active_curses_from_eternals(raw.get("eternals", raw.get("eternals_data", {})))
		return {"ok": true, "error_code": &"", "message": "", "data": v1_match}

	return _fail(&"ERR_CORRUPTED_SAVE_DATA", "v0 存档既不包含战役进度字段也不包含对局状态字段", 0)


## v1 -> v2 迁移
static func _migrate_v1_to_v2(raw: Dictionary) -> Dictionary:
	var save_kind: int = int(raw.get("save_kind", -1))
	if save_kind < 0:
		if raw.has("campaign_data") and not raw.has("players") and not raw.has("players_data") and not raw.has("card_instances_data") and not raw.has("card_instances") and not raw.has("match_snapshot"):
			save_kind = SAVE_KIND_CAMPAIGN_ONLY
		elif raw.has("replay_log") and not raw.has("match_snapshot") and not raw.has("players") and not raw.has("players_data") and not raw.has("card_instances_data"):
			save_kind = SAVE_KIND_REPLAY_ARCHIVE
		else:
			save_kind = SAVE_KIND_MID_MATCH

	var seed_int: int = int(raw.get("rng_seed", 0))
	var seed_hex: String = String(raw.get("rng_seed_hex", ""))
	var resolved_seed: int = MatchSnapshot.resolve_uint64(seed_int, seed_hex)
	seed_hex = MatchSnapshot.uint64_to_hex(resolved_seed)

	var state_int: int = int(raw.get("rng_state", 0))
	var state_hex: String = String(raw.get("rng_state_hex", ""))
	var resolved_state: int = MatchSnapshot.resolve_uint64(state_int, state_hex)
	state_hex = MatchSnapshot.uint64_to_hex(resolved_state)

	var stage_id_str: String = String(raw.get("stage_id", "STAGE_A_NATURE_STAR"))
	var snap_dict: Variant = null

	if save_kind == SAVE_KIND_MID_MATCH:
		snap_dict = _build_v2_snapshot_from_v1(raw, resolved_seed, seed_hex, resolved_state, state_hex)
		if snap_dict == null:
			return _fail(&"ERR_CORRUPTED_SAVE_DATA", "v1 中盘存档缺少必要的对局快照字段", 1)

	var replay_dict: Variant = null
	if raw.has("replay_log") and raw["replay_log"] is Dictionary:
		replay_dict = _normalize_replay_log_dict(raw["replay_log"] as Dictionary)

	var stars_collected: int = int(raw.get("stars_collected", 0))
	var current_seat_id: int = int(raw.get("current_seat_id", 0))
	var turn_count: int = int(raw.get("turn_count", 1))
	var active_curses: Array = []
	if raw.get("active_curses") is Array:
		for c in raw["active_curses"]:
			active_curses.append(String(c))

	if snap_dict is Dictionary:
		var sd: Dictionary = snap_dict as Dictionary
		current_seat_id = int(sd.get("current_seat_id", current_seat_id))
		turn_count = int(sd.get("turn_count", turn_count))
		stage_id_str = String(sd.get("stage_id", stage_id_str))
		resolved_seed = MatchSnapshot.resolve_uint64(int(sd.get("rng_seed", resolved_seed)), String(sd.get("rng_seed_hex", seed_hex)))
		seed_hex = MatchSnapshot.uint64_to_hex(resolved_seed)
		resolved_state = MatchSnapshot.resolve_uint64(int(sd.get("rng_state", resolved_state)), String(sd.get("rng_state_hex", state_hex)))
		state_hex = MatchSnapshot.uint64_to_hex(resolved_state)
		var r_dict: Variant = sd.get("resources_data", {})
		if r_dict is Dictionary:
			stars_collected = int((r_dict as Dictionary).get("star_count", stars_collected))
		if active_curses.is_empty():
			active_curses = _extract_active_curses_from_eternals(sd.get("eternals_data", {}))

	var camp_data: Dictionary = {}
	if raw.get("campaign_data") is Dictionary:
		camp_data = (raw["campaign_data"] as Dictionary).duplicate(true)

	var v2_dict: Dictionary = {
		"schema_version": CURRENT_SCHEMA_VERSION,
		"save_kind": save_kind,
		"saved_at_unix": int(raw.get("saved_at_unix", 0)),
		"stage_id": stage_id_str,
		"rng_seed": resolved_seed,
		"rng_seed_hex": seed_hex,
		"rng_state": resolved_state,
		"rng_state_hex": state_hex,
		"current_seat_id": current_seat_id,
		"turn_count": turn_count,
		"stars_collected": stars_collected,
		"active_curses": active_curses,
		"match_snapshot": snap_dict,
		"replay_log": replay_dict,
		"campaign_data": camp_data
	}
	return {"ok": true, "error_code": &"", "message": "", "data": v2_dict}


## 从 v1 扁平字段或混合结构构建标准 v2 MatchSnapshot 字典
static func _build_v2_snapshot_from_v1(
	raw: Dictionary,
	fallback_seed: int,
	fallback_seed_hex: String,
	fallback_state: int,
	fallback_state_hex: String
) -> Variant:
	var src: Dictionary = raw
	if raw.has("match_snapshot") and raw["match_snapshot"] is Dictionary and not (raw["match_snapshot"] as Dictionary).is_empty():
		src = (raw["match_snapshot"] as Dictionary).duplicate(true)

	var zones: Dictionary = {}
	if src.get("zones_data") is Dictionary:
		zones = src["zones_data"] as Dictionary

	# 提取 players
	var players_arr: Array = []
	var raw_players: Variant = src.get("players_data", src.get("players", zones.get("players_data", zones.get("players", null))))
	if raw_players is Array:
		for p in raw_players:
			if p is Dictionary:
				players_arr.append((p as Dictionary).duplicate(true))

	# 提取 field
	var field_dict: Dictionary = {}
	var raw_field: Variant = src.get("field_data", src.get("field", zones.get("field_data", zones.get("field", null))))
	if raw_field is Dictionary:
		field_dict = (raw_field as Dictionary).duplicate(true)

	# 提取 resources
	var resources_dict: Dictionary = {}
	var raw_res: Variant = src.get("resources_data", src.get("resources", zones.get("resources_data", zones.get("resources", null))))
	if raw_res is Dictionary:
		resources_dict = (raw_res as Dictionary).duplicate(true)

	# 提取 eternals
	var eternals_dict: Dictionary = {}
	var raw_eternals: Variant = src.get("eternals_data", src.get("eternals", zones.get("eternals_data", zones.get("eternals", null))))
	if raw_eternals is Dictionary:
		eternals_dict = (raw_eternals as Dictionary).duplicate(true)

	# 提取并补齐 card_instances_data
	var cards_arr: Array = []
	var raw_cards: Variant = src.get("card_instances_data", src.get("card_instances", zones.get("card_instances_data", zones.get("card_instances", null))))
	if raw_cards is Array:
		for item in raw_cards:
			if item is Dictionary:
				cards_arr.append(_upgrade_card_instance_dict(item as Dictionary))
	elif raw_cards is Dictionary:
		for k in (raw_cards as Dictionary).keys():
			var item: Variant = (raw_cards as Dictionary)[k]
			if item is Dictionary:
				cards_arr.append(_upgrade_card_instance_dict(item as Dictionary))

	if players_arr.is_empty() and field_dict.is_empty() and cards_arr.is_empty():
		return null

	var seed_int: int = int(src.get("rng_seed", fallback_seed))
	var seed_hex: String = String(src.get("rng_seed_hex", fallback_seed_hex))
	var resolved_seed: int = MatchSnapshot.resolve_uint64(seed_int, seed_hex)
	seed_hex = MatchSnapshot.uint64_to_hex(resolved_seed)

	var state_int: int = int(src.get("rng_state", fallback_state))
	var state_hex: String = String(src.get("rng_state_hex", fallback_state_hex))
	var resolved_state: int = MatchSnapshot.resolve_uint64(state_int, state_hex)
	state_hex = MatchSnapshot.uint64_to_hex(resolved_state)

	var run_cfg: Dictionary = {}
	if src.get("run_config_data") is Dictionary and not (src["run_config_data"] as Dictionary).is_empty():
		run_cfg = (src["run_config_data"] as Dictionary).duplicate(true)
	elif src.get("run_config") is Dictionary and not (src["run_config"] as Dictionary).is_empty():
		run_cfg = (src["run_config"] as Dictionary).duplicate(true)
	else:
		run_cfg = _infer_run_config_dict({
			"stage_id": src.get("stage_id", raw.get("stage_id", "STAGE_A_NATURE_STAR")),
			"game_mode": src.get("game_mode", raw.get("game_mode", 0)),
			"players": players_arr,
			"resources": resources_dict,
			"field": field_dict,
			"river_rare_deck": src.get("river_rare_deck", zones.get("river_rare_deck", []))
		})

	var max_inst_id: int = 0
	for c in cards_arr:
		max_inst_id = maxi(max_inst_id, int(c.get("instance_id", 0)))
	var next_inst_id: int = int(src.get("next_instance_id", max_inst_id + 1))
	if next_inst_id <= max_inst_id:
		next_inst_id = max_inst_id + 1

	var revival_shrine: Array = _to_string_array(src.get("revival_shrine", zones.get("revival_shrine", [])))
	var used_recipes: Array = _to_string_array(src.get("used_recipes", zones.get("used_recipes", [])))
	var river_cards: Array = _to_int_array(src.get("river_cards", zones.get("river_cards", [])))
	var vortex_cards: Array = _to_int_array(src.get("vortex_cards", zones.get("vortex_cards", [])))
	var rare_src: Variant = src.get("river_rare_deck", src.get("rare_river_deck", zones.get("river_rare_deck", [])))
	var river_rare_deck: Array = _to_int_array(rare_src)
	var stage_abilities: Array = _to_int_array(src.get("stage_a_abilities_played", zones.get("stage_a_abilities_played", [])))

	var row_stacks: Array = [[], [], []]
	var raw_stacks: Variant = src.get("row_eternal_stacks", zones.get("row_eternal_stacks", [[], [], []]))
	if raw_stacks is Array:
		for r in range(mini(3, (raw_stacks as Array).size())):
			row_stacks[r] = _to_string_array(raw_stacks[r])

	# 若从 AWAITING_PRESENTATION 迁出，安全回退为对应的逻辑挂起态或 NORMAL
	var raw_phase: int = int(src.get("phase", 0))
	var p_rev_row: int = int(src.get("pending_revival_row", -1))
	var p_rev_cands: Array = _to_string_array(src.get("pending_revival_candidates", []))
	var p_camp_id: int = int(src.get("pending_camp_reward_card_id", -1))
	var p_mummy_seat: int = int(src.get("pending_mummy_seat", -1))
	var p_mummy_left: int = int(src.get("pending_mummy_draws_left", 0))
	var p_ghost_seat: int = int(src.get("pending_ghost_seat", -1))
	if raw_phase == GameState.Phase.AWAITING_PRESENTATION:
		if p_rev_row >= 0 and not p_rev_cands.is_empty():
			raw_phase = GameState.Phase.AWAITING_REVIVAL_CHOICE
		elif p_camp_id > 0:
			raw_phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
		elif p_mummy_seat >= 0 and p_mummy_left > 0:
			raw_phase = GameState.Phase.AWAITING_MUMMY_DRAW
		elif p_ghost_seat >= 0:
			raw_phase = GameState.Phase.AWAITING_GHOST_DISCUSSION
		else:
			raw_phase = GameState.Phase.NORMAL

	return {
		"schema_version": CURRENT_SCHEMA_VERSION,
		"stage_id": String(src.get("stage_id", raw.get("stage_id", "STAGE_A_NATURE_STAR"))),
		"game_mode": int(src.get("game_mode", raw.get("game_mode", 0))),
		"phase": raw_phase,
		"turn_count": int(src.get("turn_count", raw.get("turn_count", 1))),
		"current_seat_id": int(src.get("current_seat_id", raw.get("current_seat_id", 0))),
		"is_game_over": bool(src.get("is_game_over", false)),
		"is_victory": bool(src.get("is_victory", false)),
		"game_over_reason": String(src.get("game_over_reason", "")),
		"rng_seed": resolved_seed,
		"rng_seed_hex": seed_hex,
		"rng_state": resolved_state,
		"rng_state_hex": state_hex,
		"run_config_data": run_cfg,
		"pending_revival_row": p_rev_row,
		"pending_revival_candidates": p_rev_cands,
		"pending_revival_seat": int(src.get("pending_revival_seat", -1)),
		"pending_camp_reward_card_id": p_camp_id,
		"pending_camp_reward_seat": int(src.get("pending_camp_reward_seat", -1)),
		"pending_mummy_seat": p_mummy_seat,
		"pending_mummy_draws_left": p_mummy_left,
		"pending_mummy_drawn_cards": _to_int_array(src.get("pending_mummy_drawn_cards", [])),
		"pending_ghost_seat": p_ghost_seat,
		"next_instance_id": next_inst_id,
		"card_instances_data": cards_arr,
		"players_data": players_arr,
		"field_data": field_dict,
		"resources_data": resources_dict,
		"eternals_data": eternals_dict,
		"revival_shrine": revival_shrine,
		"row_eternal_stacks": row_stacks,
		"used_recipes": used_recipes,
		"river_cards": river_cards,
		"vortex_cards": vortex_cards,
		"river_rare_deck": river_rare_deck,
		"stage_a_abilities_played": stage_abilities,
		"state_checksum": String(src.get("state_checksum", ""))
	}


## 补齐单张卡牌实例的 v1->v2 缺失字段 (is_rotated, modifiers, definition_data)
static func _upgrade_card_instance_dict(card_dict: Dictionary) -> Dictionary:
	var copy := card_dict.duplicate(true)
	if not copy.has("is_rotated"):
		copy["is_rotated"] = false
	if not copy.has("modifiers") or not (copy["modifiers"] is Array):
		copy["modifiers"] = []

	var def_data: Variant = copy.get("definition_data", {})
	if not (def_data is Dictionary) or (def_data as Dictionary).is_empty():
		var cid: String = String(copy.get("card_id", ""))
		copy["definition_data"] = infer_definition_data_from_card_id(cid)
	return copy


## 根据 card_id 模式与 EternalDatabase 自动推导补齐缺失的 definition_data
static func infer_definition_data_from_card_id(card_id_str: String) -> Dictionary:
	var cid := card_id_str.strip_edges()
	if cid == String(CardDefinition.CAMP_REWARD_DEF_ID):
		return MatchSnapshot.serialize_card_definition(CardFactory.get_camp_reward_definition())

	if cid == "CARD_GAME_OVER":
		return {
			"card_id": "CARD_GAME_OVER",
			"card_type": int(CardDefinition.CardType.GAME_OVER_CARD),
			"number_value": 0,
			"primary_color": int(CardDefinition.CardColor.NONE),
			"secondary_color": int(CardDefinition.CardColor.NONE),
			"rarity": int(CardDefinition.Rarity.COMMON),
			"ability_id": "",
			"eternal_group": "",
			"display_name": "",
			"description": "💀 游戏结束牌：摸到此牌全队覆没"
		}

	if cid.begins_with("RARE_WILD_DEER_"):
		return {
			"card_id": cid,
			"card_type": int(CardDefinition.CardType.RARE),
			"number_value": 0,
			"primary_color": int(CardDefinition.CardColor.NONE),
			"secondary_color": int(CardDefinition.CardColor.NONE),
			"rarity": int(CardDefinition.Rarity.RARE),
			"ability_id": "",
			"eternal_group": "",
			"display_name": "",
			"description": ""
		}

	if cid.begins_with("EXPERT_STAR_PURPLE_"):
		var num_str := cid.trim_prefix("EXPERT_STAR_PURPLE_")
		var num_val := int(num_str) if num_str.is_valid_int() else 0
		return {
			"card_id": cid,
			"card_type": int(CardDefinition.CardType.NUMBER),
			"number_value": num_val,
			"primary_color": int(CardDefinition.CardColor.PURPLE),
			"secondary_color": int(CardDefinition.CardColor.NONE),
			"rarity": int(CardDefinition.Rarity.SPECIAL),
			"ability_id": "",
			"eternal_group": "",
			"display_name": "",
			"description": "专业模式紫色 %d 星星卡牌" % num_val
		}

	if cid.begins_with("STARTER_SEC_") or cid.begins_with("STARTER_"):
		var rest := cid.trim_prefix("STARTER_SEC_").trim_prefix("STARTER_")
		var parts := rest.split("_")
		if parts.size() >= 2:
			var col := _parse_color_name(parts[0])
			var num_val := int(parts[1]) if parts[1].is_valid_int() else 0
			return {
				"card_id": cid,
				"card_type": int(CardDefinition.CardType.NUMBER),
				"number_value": num_val,
				"primary_color": int(col),
				"secondary_color": int(CardDefinition.CardColor.NONE),
				"rarity": int(CardDefinition.Rarity.COMMON),
				"ability_id": "",
				"eternal_group": "",
				"display_name": "",
				"description": ""
			}

	# 查询 EternalDatabase 资产定义
	_ensure_eternal_card_cache()
	if _eternal_card_def_cache.has(cid):
		return (_eternal_card_def_cache[cid] as Dictionary).duplicate(true)

	# 兜底解析 <ET_ID>_CARD_<NN>
	var idx := cid.rfind("_CARD_")
	if idx > 0:
		var et_id := cid.substr(0, idx)
		var slot_str := cid.substr(idx + 6)
		var slot_num := int(slot_str) if slot_str.is_valid_int() else 1
		var et_meta := EternalDatabase.get_eternal(et_id)
		var grp := String(et_meta.get("group", "A"))
		var col := CardDefinition.CardColor.RED if grp == "A" else (CardDefinition.CardColor.PURPLE if grp == "B" else CardDefinition.CardColor.GREEN)
		var is_ab := (grp == "A" and slot_num == 8)
		return {
			"card_id": cid,
			"card_type": int(CardDefinition.CardType.ABILITY if is_ab else CardDefinition.CardType.ETERNAL_SKILL),
			"number_value": ((slot_num - 1) % 9) + 1,
			"primary_color": int(col),
			"secondary_color": int(CardDefinition.CardColor.NONE),
			"rarity": int(CardDefinition.Rarity.SPECIAL),
			"ability_id": ("ABILITY_" + et_id) if is_ab else "",
			"eternal_group": grp,
			"display_name": "",
			"description": ""
		}

	return {
		"card_id": cid,
		"card_type": int(CardDefinition.CardType.NUMBER),
		"number_value": 0,
		"primary_color": int(CardDefinition.CardColor.NONE),
		"secondary_color": int(CardDefinition.CardColor.NONE),
		"rarity": int(CardDefinition.Rarity.COMMON),
		"ability_id": "",
		"eternal_group": "",
		"display_name": "",
		"description": ""
	}


static func _ensure_eternal_card_cache() -> void:
	if _eternal_card_cache_loaded:
		return
	_eternal_card_cache_loaded = true
	_eternal_card_def_cache.clear()
	for et_def in EternalDatabase.get_all_eternal_defs():
		if et_def == null:
			continue
		for c_def in et_def.deck_cards:
			if c_def != null and c_def.card_id != &"":
				_eternal_card_def_cache[String(c_def.card_id)] = MatchSnapshot.serialize_card_definition(c_def)


static func _parse_color_name(name: String) -> CardDefinition.CardColor:
	match name.to_upper().strip_edges():
		"RED": return CardDefinition.CardColor.RED
		"BLUE": return CardDefinition.CardColor.BLUE
		"GREEN": return CardDefinition.CardColor.GREEN
		"YELLOW": return CardDefinition.CardColor.YELLOW
		"PURPLE": return CardDefinition.CardColor.PURPLE
		_: return CardDefinition.CardColor.NONE


## 根据旧快照的 stage_id、人数与地形特征推导 StageRunConfig 字典
static func _infer_run_config_dict(raw: Dictionary) -> Dictionary:
	var s_id := StringName(raw.get("stage_id", "STAGE_A_NATURE_STAR"))
	var g_mode: int = int(raw.get("game_mode", 0))
	var players_arr: Variant = raw.get("players", raw.get("players_data", []))
	var p_count: int = (players_arr as Array).size() if players_arr is Array else 3
	if p_count <= 0:
		p_count = 3

	var diff := StageRunConfig.Difficulty.NOVICE
	var res_dict: Variant = raw.get("resources", raw.get("resources_data", {}))
	var field_dict: Variant = raw.get("field", raw.get("field_data", {}))
	var max_hearts: int = int((res_dict as Dictionary).get("max_hearts", 3)) if res_dict is Dictionary else 3
	var t_decks: Variant = (field_dict as Dictionary).get("terrain_decks", []) if field_dict is Dictionary else []
	var has_mid_deck: bool = (t_decks is Array and (t_decks as Array).size() > 1 and t_decks[1] is Array and not (t_decks[1] as Array).is_empty())
	var has_bot_deck: bool = (t_decks is Array and (t_decks as Array).size() > 2 and t_decks[2] is Array and not (t_decks[2] as Array).is_empty())

	if max_hearts <= 2:
		var has_expert_star: bool = false
		var rare_list: Variant = raw.get("river_rare_deck", [])
		if rare_list is Array:
			for _item in rare_list:
				pass
		var cards_list: Variant = raw.get("card_instances", raw.get("card_instances_data", []))
		if cards_list is Array:
			for c in cards_list:
				if c is Dictionary and String(c.get("card_id", "")).begins_with("EXPERT_STAR_PURPLE_"):
					has_expert_star = true
					break
		diff = StageRunConfig.Difficulty.EXPERT if has_expert_star else StageRunConfig.Difficulty.VETERAN
	elif has_mid_deck:
		diff = StageRunConfig.Difficulty.VETERAN
	elif has_bot_deck:
		diff = StageRunConfig.Difficulty.STANDARD

	var cfg: StageRunConfig
	if g_mode == int(GameState.GameMode.PASS_AND_PLAY):
		cfg = StageRunConfig.create_multiplayer(p_count, s_id, diff)
	else:
		cfg = StageRunConfig.create_solo_golems(s_id, diff)
	return cfg.to_dict()


static func _extract_active_curses_from_eternals(eternals_raw: Variant) -> Array:
	var result: Array = []
	if not (eternals_raw is Dictionary):
		return result
	for k in (eternals_raw as Dictionary).keys():
		var et_dict: Variant = (eternals_raw as Dictionary)[k]
		if et_dict is Dictionary:
			var status_val: int = int((et_dict as Dictionary).get("status", 0))
			if status_val == int(EternalState.Status.REVIVED) or status_val == int(EternalState.Status.AWAKENED):
				result.append(String((et_dict as Dictionary).get("eternal_id", k)))
	return result


static func _normalize_replay_log_dict(raw_log: Dictionary) -> Dictionary:
	var copy := raw_log.duplicate(true)
	copy["schema_version"] = CURRENT_SCHEMA_VERSION
	var s_int: int = int(copy.get("initial_seed", 0))
	var s_hex: String = String(copy.get("initial_seed_hex", ""))
	var resolved := MatchSnapshot.resolve_uint64(s_int, s_hex)
	copy["initial_seed"] = resolved
	copy["initial_seed_hex"] = MatchSnapshot.uint64_to_hex(resolved)
	if not (copy.get("actions") is Array):
		copy["actions"] = []
	return copy


## v2 字典完整性结构校验
static func _validate_v2_dict(data: Dictionary) -> Dictionary:
	if int(data.get("schema_version", -1)) != CURRENT_SCHEMA_VERSION:
		return _fail(&"ERR_CORRUPTED_SAVE_DATA", "迁移后版本号异常", -1)

	var save_kind: int = int(data.get("save_kind", -1))
	if not (save_kind in [SAVE_KIND_CAMPAIGN_ONLY, SAVE_KIND_MID_MATCH, SAVE_KIND_REPLAY_ARCHIVE]):
		return _fail(&"ERR_CORRUPTED_SAVE_DATA", "非法的 save_kind 值: %d" % save_kind, 2)

	if save_kind == SAVE_KIND_MID_MATCH:
		var snap: Variant = data.get("match_snapshot", null)
		if not (snap is Dictionary) or (snap as Dictionary).is_empty():
			return _fail(&"ERR_CORRUPTED_SAVE_DATA", "MID_MATCH 存档缺少 match_snapshot", 2)
		var sd := snap as Dictionary
		if not (sd.get("players_data") is Array) or (sd["players_data"] as Array).is_empty():
			return _fail(&"ERR_CORRUPTED_SAVE_DATA", "match_snapshot.players_data 缺失或为空", 2)
		if not (sd.get("card_instances_data") is Array):
			return _fail(&"ERR_CORRUPTED_SAVE_DATA", "match_snapshot.card_instances_data 类型非法", 2)
		if not (sd.get("field_data") is Dictionary):
			return _fail(&"ERR_CORRUPTED_SAVE_DATA", "match_snapshot.field_data 类型非法", 2)
		if not (sd.get("resources_data") is Dictionary):
			return _fail(&"ERR_CORRUPTED_SAVE_DATA", "match_snapshot.resources_data 类型非法", 2)
		if not (sd.get("eternals_data") is Dictionary):
			return _fail(&"ERR_CORRUPTED_SAVE_DATA", "match_snapshot.eternals_data 类型非法", 2)
		for c in sd["card_instances_data"]:
			if not (c is Dictionary) or int((c as Dictionary).get("instance_id", 0)) <= 0:
				return _fail(&"ERR_CORRUPTED_SAVE_DATA", "match_snapshot.card_instances_data 包含无效卡牌条目", 2)

	if save_kind == SAVE_KIND_REPLAY_ARCHIVE:
		var rlog: Variant = data.get("replay_log", null)
		if not (rlog is Dictionary) or not ((rlog as Dictionary).get("actions") is Array):
			return _fail(&"ERR_CORRUPTED_SAVE_DATA", "REPLAY_ARCHIVE 存档缺少有效 replay_log", 2)

	return {"ok": true, "error_code": &"", "message": ""}


static func _to_string_array(raw: Variant) -> Array:
	var arr: Array = []
	if raw is Array:
		for item in raw:
			arr.append(String(item))
	return arr


static func _to_int_array(raw: Variant) -> Array:
	var arr: Array = []
	if raw is Array:
		for item in raw:
			arr.append(int(item))
	return arr


static func _fail(code: StringName, msg: String, from_ver: int) -> Dictionary:
	return {
		"ok": false,
		"error_code": code,
		"message": msg,
		"data": {},
		"migrated_from_version": from_ver
	}
