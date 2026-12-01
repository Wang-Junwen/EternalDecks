## 项目统一顶层强类型存档容器 (Resource)
## 封装战役进度、中盘状态快照 (MatchSnapshot) 与完整动作回放日志 (ReplayLog)
## 支持 .tres/.res 原生资源与 .json 文本格式双向等价落盘与版本迁移
class_name SaveData
extends Resource

enum SaveKind {
	CAMPAIGN_ONLY = 0,   ## 仅包含战役进度（兼容旧版 campaign_save）
	MID_MATCH = 1,       ## 中盘断点续局存档（含 MatchSnapshot 与累计 ReplayLog）
	REPLAY_ARCHIVE = 2   ## 完整对局回放归档（含 ReplayLog 与终局摘要）
}

const CURRENT_SCHEMA_VERSION: int = 2
const DEFAULT_MID_MATCH_PATH: String = "user://mid_match_save.tres"
const DEFAULT_REPLAY_DIR: String = "user://replays/"

@export var schema_version: int = CURRENT_SCHEMA_VERSION
@export var save_kind: SaveKind = SaveKind.MID_MATCH
@export var saved_at_unix: int = 0
@export var stage_id: StringName = &"STAGE_A_NATURE_STAR"
@export var rng_seed: int = 0
@export var rng_seed_hex: String = MatchSnapshot.ZERO_HEX_64
@export var rng_state: int = 0
@export var rng_state_hex: String = MatchSnapshot.ZERO_HEX_64
@export var current_seat_id: int = 0
@export var turn_count: int = 1
@export var stars_collected: int = 0
@export var active_curses: Array[StringName] = []
@export var match_snapshot: MatchSnapshot = null
@export var replay_log: ReplayLog = null
@export var campaign_data: Dictionary = {}


## 序列化为纯字典（供 JSON 存储与跨版本迁移）
func to_dict() -> Dictionary:
	var resolved_seed: int = MatchSnapshot.resolve_uint64(rng_seed, rng_seed_hex)
	var resolved_state: int = MatchSnapshot.resolve_uint64(rng_state, rng_state_hex)
	var curses_arr: Array = []
	for c in active_curses:
		curses_arr.append(String(c))

	return {
		"schema_version": schema_version,
		"save_kind": int(save_kind),
		"saved_at_unix": saved_at_unix,
		"stage_id": String(stage_id),
		"rng_seed": resolved_seed,
		"rng_seed_hex": MatchSnapshot.uint64_to_hex(resolved_seed),
		"rng_state": resolved_state,
		"rng_state_hex": MatchSnapshot.uint64_to_hex(resolved_state),
		"current_seat_id": current_seat_id,
		"turn_count": turn_count,
		"stars_collected": stars_collected,
		"active_curses": curses_arr,
		"match_snapshot": match_snapshot.to_dict() if match_snapshot != null else null,
		"replay_log": replay_log.to_dict() if replay_log != null else null,
		"campaign_data": campaign_data.duplicate(true)
	}


## 从字典反序列化构造强类型 SaveData
static func from_dict(data: Dictionary) -> SaveData:
	var save := SaveData.new()
	save.schema_version = int(data.get("schema_version", CURRENT_SCHEMA_VERSION))
	save.save_kind = int(data.get("save_kind", SaveKind.MID_MATCH)) as SaveKind
	save.saved_at_unix = int(data.get("saved_at_unix", 0))
	save.stage_id = StringName(data.get("stage_id", "STAGE_A_NATURE_STAR"))

	var raw_seed: int = int(data.get("rng_seed", 0))
	var raw_seed_hex: String = String(data.get("rng_seed_hex", ""))
	var resolved_seed: int = MatchSnapshot.resolve_uint64(raw_seed, raw_seed_hex)
	save.rng_seed = resolved_seed
	save.rng_seed_hex = MatchSnapshot.uint64_to_hex(resolved_seed)

	var raw_state: int = int(data.get("rng_state", 0))
	var raw_state_hex: String = String(data.get("rng_state_hex", ""))
	var resolved_state: int = MatchSnapshot.resolve_uint64(raw_state, raw_state_hex)
	save.rng_state = resolved_state
	save.rng_state_hex = MatchSnapshot.uint64_to_hex(resolved_state)

	save.current_seat_id = int(data.get("current_seat_id", 0))
	save.turn_count = int(data.get("turn_count", 1))
	save.stars_collected = int(data.get("stars_collected", 0))

	save.active_curses.clear()
	var raw_curses: Variant = data.get("active_curses", [])
	if raw_curses is Array:
		for c in raw_curses:
			save.active_curses.append(StringName(c))

	var raw_snap: Variant = data.get("match_snapshot", null)
	if raw_snap is MatchSnapshot:
		save.match_snapshot = MatchSnapshot.from_dict((raw_snap as MatchSnapshot).to_dict())
	elif raw_snap is Dictionary and not (raw_snap as Dictionary).is_empty():
		save.match_snapshot = MatchSnapshot.from_dict(raw_snap as Dictionary)
	else:
		save.match_snapshot = null

	var raw_log: Variant = data.get("replay_log", null)
	if raw_log is ReplayLog:
		save.replay_log = (raw_log as ReplayLog).duplicate_log()
	elif raw_log is Dictionary and not (raw_log as Dictionary).is_empty():
		save.replay_log = ReplayLog.from_dict(raw_log as Dictionary)
	else:
		save.replay_log = null

	var raw_camp: Variant = data.get("campaign_data", {})
	save.campaign_data = (raw_camp as Dictionary).duplicate(true) if raw_camp is Dictionary else {}
	return save


## 持久化落盘（支持 .tres/.res 原生 Resource 格式与 .json 文本格式）
func save_to_file(path: String) -> Error:
	if path.strip_edges() == "":
		return ERR_INVALID_PARAMETER

	var base_dir: String = path.get_base_dir()
	if base_dir != "" and not DirAccess.dir_exists_absolute(base_dir):
		var mk_err: Error = DirAccess.make_dir_recursive_absolute(base_dir)
		if mk_err != OK:
			return mk_err

	var lower := path.to_lower()
	if lower.ends_with(".json"):
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			return FileAccess.get_open_error()
		file.store_string(JSON.stringify(to_dict(), "\t"))
		file.close()
		return OK

	# .tres / .res 原生强类型资源保存
	return ResourceSaver.save(self, path)


## 从磁盘加载并校验/迁移存档文件
## 返回规范化结果字典: { "ok": bool, "error_code": StringName, "message": String, "save_data": SaveData, "migrated_from_version": int }
static func load_from_file(path: String) -> Dictionary:
	if path.strip_edges() == "" or not FileAccess.file_exists(path):
		return {
			"ok": false,
			"error_code": &"ERR_FILE_NOT_FOUND",
			"message": "存档文件不存在: %s" % path,
			"save_data": null,
			"migrated_from_version": -1
		}

	var lower := path.to_lower()
	if lower.ends_with(".json"):
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			return {
				"ok": false,
				"error_code": &"ERR_FILE_OPEN_FAILED",
				"message": "无法打开存档文件: %s" % path,
				"save_data": null,
				"migrated_from_version": -1
			}
		var text := file.get_as_text()
		file.close()
		var parsed: Variant = JSON.parse_string(text)
		if not (parsed is Dictionary):
			return {
				"ok": false,
				"error_code": &"ERR_CORRUPTED_SAVE_DATA",
				"message": "JSON 解析失败或根节点非字典: %s" % path,
				"save_data": null,
				"migrated_from_version": -1
			}
		var mig := SaveSchemaMigrator.migrate_dict_to_latest(parsed as Dictionary)
		if not mig["ok"]:
			return {
				"ok": false,
				"error_code": mig["error_code"],
				"message": mig["message"],
				"save_data": null,
				"migrated_from_version": mig["migrated_from_version"]
			}
		var loaded_save: SaveData = SaveData.from_dict(mig["data"] as Dictionary)
		return {
			"ok": true,
			"error_code": &"",
			"message": "",
			"save_data": loaded_save,
			"migrated_from_version": mig["migrated_from_version"]
		}

	# .tres / .res 原生资源加载（强制 CACHE_MODE_IGNORE 避免返回陈旧缓存对象）
	var res: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if res == null:
		return {
			"ok": false,
			"error_code": &"ERR_CORRUPTED_SAVE_DATA",
			"message": "ResourceLoader 加载存档失败或文件损坏: %s" % path,
			"save_data": null,
			"migrated_from_version": -1
		}

	var res_mig := SaveSchemaMigrator.migrate_resource_to_latest(res)
	if not res_mig["ok"]:
		return {
			"ok": false,
			"error_code": res_mig["error_code"],
			"message": res_mig["message"],
			"save_data": null,
			"migrated_from_version": res_mig["migrated_from_version"]
		}

	return {
		"ok": true,
		"error_code": &"",
		"message": "",
		"save_data": res_mig["save_data"] as SaveData,
		"migrated_from_version": res_mig["migrated_from_version"]
	}
