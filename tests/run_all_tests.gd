# 全套自动化测试调度执行入口 (Headless 执行，支持分套件运行)
extends SceneTree

const TestCase = preload("res://tests/framework/test_case.gd")

func _collect_cli_args() -> PackedStringArray:
	var combined: PackedStringArray = PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		combined.append(arg)
	for arg in OS.get_cmdline_args():
		if not combined.has(arg):
			combined.append(arg)
	return combined

func _initialize() -> void:
	TranslationServer.set_locale("zh_CN")
	print("=================================================================")
	print("【永恒牌 Eternal Decks】自动化测试套件调度器 (Test Suite Runner)")
	print("=================================================================")

	var user_args: PackedStringArray = _collect_cli_args()
	var filter_suite: String = ""
	for arg in user_args:
		if arg.begins_with("--suite="):
			filter_suite = arg.substr("--suite=".length()).to_lower()

	var suites: Array[TestCase] = []

	# 动态加载并实例化符合条件的测试用例
	_register_suites(suites, filter_suite)

	var total_passed: int = 0
	var total_failed: int = 0

	for s in suites:
		await s.run()
		total_passed += s.passed_count
		total_failed += s.failed_count

	var total_asserts: int = total_passed + total_failed
	var pass_rate: float = (float(total_passed) / float(total_asserts) * 100.0) if total_asserts > 0 else 0.0

	print("\n=================================================================")
	print("测试总体汇总: %d 套件 | 断言总数: %d | 通过: %d | 失败: %d" % [suites.size(), total_asserts, total_passed, total_failed])
	print("通过率: %.2f%%" % pass_rate)
	print("=================================================================")

	# 优雅释放测试期间挂载在根视口上的所有残留孤儿节点，彻底杜绝 RID / ObjectDB 泄漏
	if root != null:
		for child in root.get_children():
			child.queue_free()
	for _frame in range(3):
		await process_frame

	quit(0 if total_failed == 0 else 1)

func _register_suites(suites: Array[TestCase], filter_suite: String) -> void:
	var user_args: PackedStringArray = _collect_cli_args()
	for arg in user_args:
		if arg.begins_with("--file="):
			var file_path := arg.substr("--file=".length())
			if not file_path.begins_with("res://"):
				file_path = "res://" + file_path.replace("\\", "/")
			print(">> 运行单一测试文件: %s" % file_path)
			var script_res = load(file_path)
			if script_res != null:
				var inst = script_res.new()
				if inst is TestCase:
					suites.append(inst)
			return

	var target_dirs: Array[String] = []

	if filter_suite == "core":
		target_dirs = ["res://tests/core/"]
		print(">> 运行指定套件: [Core Dev 核心引擎与逻辑单测]")
	elif filter_suite == "ui":
		target_dirs = ["res://tests/ui/"]
		print(">> 运行指定套件: [UI Dev 界面交互与动效单测]")
	elif filter_suite == "bugfix":
		target_dirs = ["res://tests/bugfix/"]
		print(">> 运行指定套件: [Bugfixer 缺陷防回归测试]")
	elif filter_suite == "qa":
		target_dirs = ["res://tests/qa/"]
		print(">> 运行指定套件: [QA 验收与全流程打压套件]")
	else:
		target_dirs = ["res://tests/core/", "res://tests/ui/", "res://tests/bugfix/", "res://tests/qa/"]
		print(">> 运行全量套件: [Core + UI + Bugfix + QA]")

	var discovered_paths: Array[String] = []

	for dir_path in target_dirs:
		var dir = DirAccess.open(dir_path)
		if dir != null:
			dir.list_dir_begin()
			var file_name = dir.get_next()
			while file_name != "":
				if not dir.current_is_dir() and file_name.ends_with(".gd"):
					discovered_paths.append(dir_path + file_name)
				file_name = dir.get_next()
			dir.list_dir_end()

	discovered_paths.sort()
	for full_path in discovered_paths:
		var script_res = load(full_path)
		if script_res != null:
			var inst = script_res.new()
			if inst is TestCase:
				suites.append(inst)
			else:
				print("跳过非 TestCase 脚本: %s" % full_path)
