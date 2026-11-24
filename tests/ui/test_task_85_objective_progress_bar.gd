# tests/ui/test_task_85_objective_progress_bar.gd
# Task #85 (关卡目标进度条优化·每张涨 1/3)
class_name TestTask85ObjectiveProgressBar
extends TestCase

func get_suite_name() -> String:
	return "【任务 #85】关卡目标能力卡收集进度条优化专项测试"

func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame
	return node

func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func run() -> void:
	print("  >>> 子测试 1: 验证 StageAbilitySlot 包含 ProgressBar 与微型文字")
	var slot := StageAbilitySlot.new()
	await _mount_scene(slot)
	
	slot.update_progress(0, 3)
	assert_not_null(slot.progress_bar, "必须具备 ProgressBar 组件")
	assert_equal(slot.progress_bar.value, 0.0, "初始进度必须为 0.0%")
	assert_equal(slot.progress_label.text, "0/3", "初始进度文字必须为 0/3")

	print("  >>> 子测试 2: 收集 1 张能力牌时涨 1/3 (33.33%)")
	slot.update_progress(1, 3)
	# 等待缓动
	for _i in range(16):
		await slot.get_tree().process_frame
	assert_true(slot.progress_bar.value >= 33.0 and slot.progress_bar.value <= 34.0, "收集1张涨1/3")
	assert_equal(slot.progress_label.text, "1/3", "进度文字更新为 1/3")

	print("  >>> 子测试 3: 收集 3 张能力牌时进度达到 100% 满格")
	slot.update_progress(3, 3)
	for _i in range(16):
		await slot.get_tree().process_frame
	assert_equal(slot.progress_bar.value, 100.0, "收集3张进度必须达到 100%")
	assert_true(slot.progress_label.text.contains("已获星 6"), "满格提示已获星 6")

	await _unmount_and_free(slot)
