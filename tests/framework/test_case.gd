# 轻量级纯 GDScript 自动化测试基类 (提供标准断言工具与统计)
class_name TestCase
extends RefCounted

var test_suite_name: String = "TestCase"
var passed_count: int = 0
var failed_count: int = 0
var failure_messages: Array[String] = []

func _init(suite_name: String = "TestCase") -> void:
	TranslationServer.set_locale("zh_CN")
	test_suite_name = suite_name
	passed_count = 0
	failed_count = 0
	failure_messages = []

# 执行套件内所有测试 (子类覆写 run_tests())
func run() -> void:
	passed_count = 0
	failed_count = 0
	failure_messages.clear()
	print("\n>>> 开始测试套件: 【%s】" % test_suite_name)
	await run_tests()
	print("--- 套件【%s】完成: 通过 %d / 失败 %d" % [test_suite_name, passed_count, failed_count])
	if failed_count > 0:
		for msg in failure_messages:
			print("    [X] %s" % msg)

func run_tests() -> void:
	# 由子类实现
	pass

# 断言: 必须为 true
func assert_true(condition: bool, message: String) -> void:
	if condition:
		passed_count += 1
		print("  [PASS] %s" % message)
	else:
		failed_count += 1
		var err: String = "断言失败 (期望 true，实际 false): %s" % message
		failure_messages.append(err)
		print("  [FAIL] %s" % err)

# 断言: 必须为 false
func assert_false(condition: bool, message: String) -> void:
	assert_true(not condition, message)

# 断言: 两个值必须相等
func assert_equal(actual: Variant, expected: Variant, message: String) -> void:
	if actual == expected:
		passed_count += 1
		print("  [PASS] %s (值: %s)" % [message, str(actual)])
	else:
		failed_count += 1
		var err: String = "断言失败: %s (期望: %s, 实际: %s)" % [message, str(expected), str(actual)]
		failure_messages.append(err)
		print("  [FAIL] %s" % err)

# 断言: 两个值不可相等
func assert_not_equal(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		passed_count += 1
		print("  [PASS] %s" % message)
	else:
		failed_count += 1
		var err: String = "断言失败: %s (不期望相同，实际均为: %s)" % [message, str(actual)]
		failure_messages.append(err)
		print("  [FAIL] %s" % err)

# 断言: 不为 null
func assert_not_null(val: Variant, message: String) -> void:
	assert_true(val != null, message)
