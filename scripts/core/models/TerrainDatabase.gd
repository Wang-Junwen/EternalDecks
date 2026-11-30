# 场地地形权威静态索引层 (只读加载与索引薄层，零 UI 依赖)
class_name TerrainDatabase
extends RefCounted

const DATA_DIR: String = "res://data/terrains"

static var _terrains_by_id: Dictionary = {}
static var _alias_to_id: Dictionary = {}
static var _ordered_terrains: Array[TerrainDefinition] = []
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
	_terrains_by_id.clear()
	_alias_to_id.clear()
	_ordered_terrains.clear()

	var loaded := ResourceCatalogLoader.load_resources_from_dir(DATA_DIR, TerrainDefinition)
	for res in loaded:
		var def := res as TerrainDefinition
		if def == null or def.terrain_id == &"":
			continue
		_terrains_by_id[def.terrain_id] = def
		_alias_to_id[String(def.terrain_id).to_lower()] = def.terrain_id
		if def.display_name != "":
			_alias_to_id[def.display_name.to_lower()] = def.terrain_id
		for alias in def.aliases:
			var norm_alias := String(alias).strip_edges().to_lower()
			if norm_alias != "":
				_alias_to_id[norm_alias] = def.terrain_id
		_ordered_terrains.append(def)

	_ordered_terrains.sort_custom(func(a: TerrainDefinition, b: TerrainDefinition) -> bool:
		if a.difficulty_level != b.difficulty_level:
			return a.difficulty_level < b.difficulty_level
		return String(a.terrain_id) < String(b.terrain_id)
	)

static func _resolve_terrain_id(id_or_alias: Variant) -> StringName:
	_ensure_initialized()
	if id_or_alias is StringName:
		if _terrains_by_id.has(id_or_alias):
			return id_or_alias
		var sn_key := String(id_or_alias).strip_edges().to_lower()
		if _alias_to_id.has(sn_key):
			return _alias_to_id[sn_key]
		return &""
	var str_key := String(id_or_alias).strip_edges().to_lower()
	if _alias_to_id.has(str_key):
		return _alias_to_id[str_key]
	return &""

## 根据 terrain_id 或中文别名查询 TerrainDefinition（未命中返回 null）
static func get_terrain(id_or_alias: Variant) -> TerrainDefinition:
	var tid := _resolve_terrain_id(id_or_alias)
	if tid == &"":
		return null
	return _terrains_by_id.get(tid, null)

## 判断地形是否存在
static func has_terrain(id_or_alias: Variant) -> bool:
	return get_terrain(id_or_alias) != null

## 获取全部地形定义列表
static func get_all_terrains() -> Array[TerrainDefinition]:
	_ensure_initialized()
	return _ordered_terrains.duplicate()

## 获取兼容 BoardTerrainPresenter / BoardView.TERRAIN_DISPLAY_CONFIG 的展示字典
static func get_display_config(terrain_id: Variant) -> Dictionary:
	var def := get_terrain(terrain_id)
	if def == null:
		return {}
	return def.to_display_dict()

## 获取兼容 TerrainCardSlot.TERRAIN_VISUALS 的视觉字典
static func get_visual_config(terrain_id: Variant) -> Dictionary:
	var def := get_terrain(terrain_id)
	if def == null:
		def = get_terrain(&"camp")
	if def == null:
		return {}
	return def.to_visual_dict()

## 获取兼容 TooltipData.TERRAIN_MASTER_SPECS 的规格字典
static func get_tooltip_spec(terrain_id: Variant) -> Dictionary:
	var def := get_terrain(terrain_id)
	if def == null:
		def = get_terrain(&"camp")
	if def == null:
		return {}
	return def.to_tooltip_spec_dict()

## 构造全量兼容 TERRAIN_MASTER_SPECS 的字典视图
static func get_all_tooltip_specs() -> Dictionary:
	_ensure_initialized()
	var specs := {}
	for def in _ordered_terrains:
		specs[String(def.terrain_id)] = def.to_tooltip_spec_dict()
	return specs
