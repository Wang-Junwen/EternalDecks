# 缺陷防回归测试：Task #68 [Bug] 主流程 - 对局中点击重新开始卡死
class_name TestBug68RestartGameCrash
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")

func _init() -> void:
	super._init("BUG-68 对局中点击重新开始与重置防崩溃测试")

func run_tests() -> void:
	await test_board_view_restart_and_reset_no_crash()
	await test_main_restart_gameplay_flow()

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

## 测试 1: BoardView 单体触发重启与重置必须发射 restart_game_requested 且无未实现方法崩溃
func test_board_view_restart_and_reset_no_crash() -> void:
	print("  >>> 子测试: BoardView 触发 _on_pause_restarted 与 _on_reset_pressed")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)

	var board_view: BoardView = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	await _mount_scene(board_view)

	var restart_box := {"count": 0}
	board_view.restart_game_requested.connect(func(): restart_box["count"] += 1)

	# 1. 模拟点击暂停菜单中的重新开始
	board_view._on_pause_restarted()
	assert_true(restart_box["count"] >= 1, "调用 _on_pause_restarted 必须发射 restart_game_requested 信号")

	# 2. 模拟点击 TopBar 的重置按钮
	if "_is_restarting" in board_view:
		board_view._is_restarting = false
	var prev_count: int = restart_box["count"]
	board_view._on_reset_pressed()
	assert_true(restart_box["count"] > prev_count, "调用 _on_reset_pressed 必须发射 restart_game_requested 信号，坚决不得调用不存在的 engine.reset()")

	await _unmount_and_free(board_view)

## 测试 2: Main 全局集成下重新开始对局场景流转平滑
func test_main_restart_gameplay_flow() -> void:
	print("  >>> 子测试: Main 控制器完整重建对局流程")
	var main_scene: Main = PREFAB_MAIN.instantiate()
	await _mount_scene(main_scene)

	var tree := Engine.get_main_loop() as SceneTree

	# 启动关卡对局
	main_scene.start_gameplay("stage_a", 100)
	if tree:
		await tree.process_frame
		await tree.process_frame

	assert_not_null(main_scene.board_view, "Main 必须成功创建 board_view 实例")
	var old_board := main_scene.board_view

	# 触发对局重启信号
	old_board.restart_game_requested.emit()
	if tree:
		await tree.process_frame
		await tree.process_frame

	assert_not_null(main_scene.board_view, "重启后 Main 必须存在新的 board_view 实例")
	assert_not_equal(main_scene.board_view, old_board, "重启后旧 board_view 必须被新实例替换")
	assert_not_null(main_scene.engine, "重启后必须存在新的 engine 实例")
	assert_equal(main_scene.engine.get_state().turn_count, 1, "新牌局回合数应重置为 1")

	await _unmount_and_free(main_scene)
