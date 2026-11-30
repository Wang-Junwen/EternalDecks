# 宝石工坊配方权威静态索引层 (只读加载与索引薄层，零 UI 依赖)
class_name RecipeDatabase
extends RefCounted

const DATA_DIR: String = "res://data/recipes"

static var _recipes_by_id: Dictionary = {}
static var _ordered_recipes: Array[RecipeDefinition] = []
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
	_recipes_by_id.clear()
	_ordered_recipes.clear()

	var loaded := ResourceCatalogLoader.load_resources_from_dir(DATA_DIR, RecipeDefinition)
	for res in loaded:
		var def := res as RecipeDefinition
		if def == null or def.recipe_id <= 0:
			continue
		_recipes_by_id[def.recipe_id] = def
		_ordered_recipes.append(def)

	_ordered_recipes.sort_custom(func(a: RecipeDefinition, b: RecipeDefinition) -> bool:
		return a.recipe_id < b.recipe_id
	)

static func _parse_recipe_id(recipe_id: Variant) -> int:
	if recipe_id is int:
		return recipe_id
	var s := String(recipe_id).to_upper().strip_edges()
	if s.begins_with("RECIPE_"):
		s = s.substr("RECIPE_".length())
	if s.is_valid_int():
		return s.to_int()
	return -1

## 根据配方编号 (1~8 或 "RECIPE_1"~"RECIPE_8") 查询 RecipeDefinition
static func get_recipe(recipe_id: Variant) -> RecipeDefinition:
	_ensure_initialized()
	var rid := _parse_recipe_id(recipe_id)
	return _recipes_by_id.get(rid, null)

## 判断配方是否存在
static func has_recipe(recipe_id: Variant) -> bool:
	return get_recipe(recipe_id) != null

## 获取全部按 recipe_id 升序排列的配方定义
static func get_all_recipes() -> Array[RecipeDefinition]:
	_ensure_initialized()
	return _ordered_recipes.duplicate()

## 构造兼容原 TooltipData.RECIPE_MASTER_SPECS 的字典视图
static func get_all_specs() -> Dictionary:
	_ensure_initialized()
	var specs := {}
	for def in _ordered_recipes:
		specs[def.recipe_id] = def.to_spec_dict()
	return specs
