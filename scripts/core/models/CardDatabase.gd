# 真实卡牌资产权威加载与管理层 (统一从 res://data/cards/*.tres 加载基础/特殊卡牌，零 UI 依赖)
class_name CardDatabase
extends RefCounted

const DATA_DIR: String = "res://data/cards"

static var _cache_loaded: bool = false
static var _defs_by_id: Dictionary = {} # StringName -> CardDefinition
static var _ordered_defs: Array[CardDefinition] = []

static func _ensure_loaded() -> void:
	if _cache_loaded:
		return
	_cache_loaded = true
	_defs_by_id.clear()
	_ordered_defs.clear()
	var res_list := ResourceCatalogLoader.load_resources_from_dir(DATA_DIR)
	for res in res_list:
		if res is CardDefinition:
			var def := res as CardDefinition
			if def.card_id != &"":
				_defs_by_id[def.card_id] = def
				_ordered_defs.append(def)

## 清空缓存并重新加载（供沙盒保存后刷新使用）
static func reload() -> void:
	_cache_loaded = false
	_ensure_loaded()

## 根据 card_id 获取真实 CardDefinition 资产（未找到返回 null）
static func get_card_def(card_id: StringName) -> CardDefinition:
	_ensure_loaded()
	return _defs_by_id.get(card_id, null) as CardDefinition

## 获取全部已注册的基础/特殊真实卡牌资产列表
static func get_all_card_defs() -> Array[CardDefinition]:
	_ensure_loaded()
	return _ordered_defs.duplicate()

## 将修改后的 CardDefinition 保存回磁盘 .tres 文件
static func save_card_def(def: CardDefinition) -> Error:
	if def == null:
		return ERR_INVALID_PARAMETER
	var path := def.resource_path
	if path == "":
		path = "%s/%s.tres" % [DATA_DIR, String(def.card_id).to_lower()]
	var err := ResourceSaver.save(def, path)
	if err == OK:
		def.resource_path = path
		_defs_by_id[def.card_id] = def
	return err
