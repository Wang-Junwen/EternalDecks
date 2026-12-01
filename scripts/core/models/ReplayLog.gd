## 强类型整局动作流与终局校验日志 (Resource)
## 支持从开局 100% 确定性复现整局，并支持校验每一步与终局哈希一致性
class_name ReplayLog
extends Resource

const CURRENT_SCHEMA_VERSION: int = 2

@export var schema_version: int = CURRENT_SCHEMA_VERSION
@export var stage_id: StringName = &"STAGE_A_NATURE_STAR"
@export var initial_seed: int = 0
@export var initial_seed_hex: String = MatchSnapshot.ZERO_HEX_64
@export var run_config_data: Dictionary = {}
@export var actions: Array[ReplayActionRecord] = []
@export var final_turn_count: int = 1
@export var final_is_game_over: bool = false
@export var final_is_victory: bool = false
@export var final_stars_collected: int = 0
@export var final_state_hash: String = ""
@export var recorded_at_unix: int = 0


## 深拷贝整个 ReplayLog（确保导出和恢复互不干扰）
func duplicate_log() -> ReplayLog:
	var copy := ReplayLog.new()
	copy.schema_version = schema_version
	copy.stage_id = stage_id
	var resolved_seed: int = MatchSnapshot.resolve_uint64(initial_seed, initial_seed_hex)
	copy.initial_seed = resolved_seed
	copy.initial_seed_hex = MatchSnapshot.uint64_to_hex(resolved_seed)
	copy.run_config_data = run_config_data.duplicate(true)
	copy.actions.clear()
	for rec in actions:
		if rec != null:
			copy.actions.append(ReplayActionRecord.from_dict(rec.to_dict()))
	copy.final_turn_count = final_turn_count
	copy.final_is_game_over = final_is_game_over
	copy.final_is_victory = final_is_victory
	copy.final_stars_collected = final_stars_collected
	copy.final_state_hash = final_state_hash
	copy.recorded_at_unix = recorded_at_unix
	return copy


## 序列化为纯字典
func to_dict() -> Dictionary:
	var resolved_seed: int = MatchSnapshot.resolve_uint64(initial_seed, initial_seed_hex)
	var actions_arr: Array = []
	for rec in actions:
		if rec != null:
			actions_arr.append(rec.to_dict())
	return {
		"schema_version": schema_version,
		"stage_id": String(stage_id),
		"initial_seed": resolved_seed,
		"initial_seed_hex": MatchSnapshot.uint64_to_hex(resolved_seed),
		"run_config_data": run_config_data.duplicate(true),
		"actions": actions_arr,
		"final_turn_count": final_turn_count,
		"final_is_game_over": final_is_game_over,
		"final_is_victory": final_is_victory,
		"final_stars_collected": final_stars_collected,
		"final_state_hash": final_state_hash,
		"recorded_at_unix": recorded_at_unix
	}


## 从字典反序列化构造 ReplayLog
static func from_dict(data: Dictionary) -> ReplayLog:
	var log := ReplayLog.new()
	log.schema_version = int(data.get("schema_version", CURRENT_SCHEMA_VERSION))
	log.stage_id = StringName(data.get("stage_id", "STAGE_A_NATURE_STAR"))
	var raw_seed: int = int(data.get("initial_seed", 0))
	var raw_hex: String = String(data.get("initial_seed_hex", ""))
	var resolved_seed: int = MatchSnapshot.resolve_uint64(raw_seed, raw_hex)
	log.initial_seed = resolved_seed
	log.initial_seed_hex = MatchSnapshot.uint64_to_hex(resolved_seed)

	var rc: Variant = data.get("run_config_data", {})
	log.run_config_data = (rc as Dictionary).duplicate(true) if rc is Dictionary else {}

	log.actions.clear()
	var raw_actions: Variant = data.get("actions", [])
	if raw_actions is Array:
		for item in raw_actions:
			if item is ReplayActionRecord:
				log.actions.append(ReplayActionRecord.from_dict((item as ReplayActionRecord).to_dict()))
			elif item is Dictionary:
				log.actions.append(ReplayActionRecord.from_dict(item as Dictionary))

	log.final_turn_count = int(data.get("final_turn_count", 1))
	log.final_is_game_over = bool(data.get("final_is_game_over", false))
	log.final_is_victory = bool(data.get("final_is_victory", false))
	log.final_stars_collected = int(data.get("final_stars_collected", 0))
	log.final_state_hash = String(data.get("final_state_hash", ""))
	log.recorded_at_unix = int(data.get("recorded_at_unix", 0))
	return log
