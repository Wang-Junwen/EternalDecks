# 战役关卡权威静态索引层 (只读加载与索引薄层，零 UI 依赖)
class_name StageDatabase
extends RefCounted

const DATA_DIR: String = "res://data/stages"

static var _stages_by_id: Dictionary = {}
static var _stages_by_run_id: Dictionary = {}
static var _ordered_stages: Array[StageDefinition] = []
static var _initialized: bool = false

static func _ensure_initialized() -> void:
	if _initialized:
		return
	_load_from_resources()
	_initialized = true

static func reload() -> void:
	_initialized = false
	_ensure_initialized()

static func _load_from_resources() -> void:
	_stages_by_id.clear()
	_stages_by_run_id.clear()
	_ordered_stages.clear()

	var loaded := ResourceCatalogLoader.load_resources_from_dir(DATA_DIR, StageDefinition)
	for res in loaded:
		var def := res as StageDefinition
		if def == null or def.stage_id == &"":
			continue
		_stages_by_id[def.stage_id] = def
		if def.run_stage_id != &"":
			_stages_by_run_id[def.run_stage_id] = def
		_ordered_stages.append(def)

	_ordered_stages.sort_custom(func(a: StageDefinition, b: StageDefinition) -> bool:
		if a.sort_order != b.sort_order:
			return a.sort_order < b.sort_order
		return String(a.stage_id) < String(b.stage_id)
	)

static func _normalize_to_stage_id(stage_id: Variant) -> StringName:
	_ensure_initialized()
	var raw := String(stage_id).strip_edges().to_upper()
	if raw == "":
		return &""
	var direct := StringName(raw)
	if _stages_by_id.has(direct):
		return direct
	if _stages_by_run_id.has(direct):
		return (_stages_by_run_id[direct] as StageDefinition).stage_id
	for def in _ordered_stages:
		var sid := String(def.stage_id)
		if raw == sid or raw.begins_with(sid + "_") or raw == def.code.to_upper():
			return def.stage_id
	return &""

## 根据 stage_id / run_stage_id / code 查询 StageDefinition
static func get_stage(stage_id: Variant) -> StageDefinition:
	var sid := _normalize_to_stage_id(stage_id)
	if sid == &"":
		return null
	return _stages_by_id.get(sid, null)

## 判断关卡是否存在
static func has_stage(stage_id: Variant) -> bool:
	return get_stage(stage_id) != null

## 获取按 sort_order 升序排列的全部关卡定义
static func get_all_stages() -> Array[StageDefinition]:
	_ensure_initialized()
	return _ordered_stages.duplicate()

## 获取官方关卡标准顺序 ID 列表 (["STAGE_A", ..., "STAGE_F"])
static func get_stage_order() -> Array[String]:
	_ensure_initialized()
	var order: Array[String] = []
	for def in _ordered_stages:
		order.append(String(def.stage_id))
	return order

## 获取兼容原 CampaignProgress.STAGE_METADATA 的全量字典
static func get_all_metadata() -> Dictionary:
	_ensure_initialized()
	var metadata := {}
	for def in _ordered_stages:
		metadata[String(def.stage_id)] = def.to_metadata_dict()
	return metadata

## 获取兼容原 SceneRouter.STAGE_CONFIGS (Stage A~D 简版兼容字典，亦涵盖 E~F)
static func get_stage_configs_compat() -> Dictionary:
	_ensure_initialized()
	var configs := {}
	for def in _ordered_stages:
		configs[String(def.stage_id)] = {
			"title": def.title,
			"difficulty": def.difficulty_stars,
			"target_stars": def.target_stars,
			"unlocked_by_default": def.unlocked_by_default,
			"description": def.description
		}
	return configs
