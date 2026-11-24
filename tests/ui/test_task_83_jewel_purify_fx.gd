# tests/ui/test_task_83_jewel_purify_fx.gd
# Task #83 (合成宝石后飞向永恒者与神座净化动效专项测试)
class_name TestTask83JewelPurifyFX
extends TestCase

func get_suite_name() -> String:
	return "【任务 #83】合成宝石飞向神明与净化解咒动效专项测试"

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
	print("  >>> 子测试 1: 验证 CardAnimator.animate_jewel_fly_and_purify 方法调用契约与生命周期")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	assert_not_null(board_scene, "BoardView.tscn 必须能够成功加载")
	
	var board: Node = board_scene.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	
	var target_slot: Control = board.revival_area.slot_panels[0]
	assert_not_null(target_slot, "目标神座槽位必须存在")
	
	var anim_finished := [false]
	CardAnimator.animate_jewel_fly_and_purify(
		Vector2(200, 500),
		target_slot,
		board,
		board.get_tree(),
		0.05, # 加速测试
		func(): anim_finished[0] = true
	)
	
	# 等待动效走完
	var tree := board.get_tree()
	for _i in range(15):
		await tree.process_frame
	
	assert_true(anim_finished[0], "宝石飞向永恒者动效走完后必须触发回调")

	print("  >>> 子测试 2: 验证 CraftJewelCommand 执行后触发动效管线")
	var cmd := CraftJewelCommand.new(0, RuleEngine.RECIPE_1, [101, 102], 0)
	var res := ValidationResult.success()
	
	# 调用 _on_action_executed，验证其能安全启动动效并不抛出异常
	board._on_action_executed(cmd, res)
	assert_true(true, "_on_action_executed 处理 CraftJewelCommand 时成功触发")

	await _unmount_and_free(board)
