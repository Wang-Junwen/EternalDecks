# 统一静态 Resource 目录加载工具 (继承 RefCounted，零 UI 依赖)
# 兼容编辑器模式 (.tres) 与 Godot 4 导出打包模式 (.tres.remap)，确保确定性排序加载
class_name ResourceCatalogLoader
extends RefCounted

## 从指定资源目录加载全部 .tres 资产，支持按预期脚本类型过滤与文件名升序稳定排序
static func load_resources_from_dir(dir_path: String, expected_script: Script = null) -> Array[Resource]:
	var results: Array[Resource] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_warning("[ResourceCatalogLoader] 无法打开资源目录: %s" % dir_path)
		return results

	var base_dir := dir_path
	if not base_dir.ends_with("/"):
		base_dir += "/"

	var discovered_names: Dictionary = {}
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			var normalized_name := ""
			if file_name.ends_with(".tres.remap"):
				normalized_name = file_name.substr(0, file_name.length() - ".remap".length())
			elif file_name.ends_with(".tres"):
				normalized_name = file_name
			if normalized_name != "":
				discovered_names[normalized_name] = true
		file_name = dir.get_next()
	dir.list_dir_end()

	var sorted_names: Array[String] = []
	for key in discovered_names.keys():
		sorted_names.append(String(key))
	sorted_names.sort()

	for res_name in sorted_names:
		var full_path := base_dir + res_name
		var loaded := ResourceLoader.load(full_path)
		if loaded == null:
			push_warning("[ResourceCatalogLoader] 加载资源失败: %s" % full_path)
			continue
		if expected_script != null and loaded.get_script() != expected_script:
			continue
		results.append(loaded)

	return results
