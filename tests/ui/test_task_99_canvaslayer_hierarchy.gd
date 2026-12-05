# tests/ui/test_task_99_canvaslayer_hierarchy.gd
# Task #99：全项目模态弹窗与遮罩 CanvasLayer 渲染层级统一治理专项测试
class_name TestTask99CanvasLayerHierarchy
extends TestCase

const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_TITLE_SCREEN := preload("res://scenes/title/TitleScreen.tscn")
const PREFAB_STAGE_SELECT := preload("res://scenes/stages/StageSelectScreen.tscn")

func _init() -> void:
	super._init("【任务 #99】全项目五级 CanvasLayer 渲染层级治理专项测试")

func run_tests() -> void:
	await test_ui_layers_contract_and_utilities()
	await test_main_five_layers_persistence_and_clear_screens()
	await test_main_hosted_dialogs_and_z_index_isolation()
	await test_single_pause_dialog_and_tooltip_auto_hide()
	await test_stage_select_and_title_screen_modal_layers()
	await test_standalone_instantiation_backward_compatibility()

func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame
	return node

func _wait_frames(count: int = 2) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		for _i in range(count):
			await tree.process_frame

func _unmount_and_free(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	await _wait_frames(2)

func _collect_nodes_by_script(root: Node, target_class: Variant) -> Array[Node]:
	var result: Array[Node] = []
	if root == null or not is_instance_valid(root):
		return result
	for child in root.get_children():
		if is_instance_of(child, target_class) and not child.is_queued_for_deletion():
			result.append(child)
		result.append_array(_collect_nodes_by_script(child, target_class))
	return result

# AC-1: UILayers 层级常量与静态工具方法契约校验
func test_ui_layers_contract_and_utilities() -> void:
	print("  >>> 子测试 1 (AC-1): UILayers 五级常量与静态工具方法校验")
	assert_equal(UILayers.LAYER_SCREEN, 0, "LAYER_SCREEN 必须等于 0")
	assert_equal(UILayers.LAYER_FX, 10, "LAYER_FX 必须等于 10")
	assert_equal(UILayers.LAYER_MODAL, 50, "LAYER_MODAL 必须等于 50")
	assert_equal(UILayers.LAYER_HANDOVER, 70, "LAYER_HANDOVER 必须等于 70")
	assert_equal(UILayers.LAYER_TOOLTIP, 100, "LAYER_TOOLTIP 必须等于 100")

	assert_equal(UILayers.LAYER_NODE_NAMES.get(UILayers.LAYER_SCREEN), &"ScreenLayer", "LAYER_SCREEN 容器名契约")
	assert_equal(UILayers.LAYER_NODE_NAMES.get(UILayers.LAYER_FX), &"FXLayer", "LAYER_FX 容器名契约")
	assert_equal(UILayers.LAYER_NODE_NAMES.get(UILayers.LAYER_MODAL), &"ModalLayer", "LAYER_MODAL 容器名契约")
	assert_equal(UILayers.LAYER_NODE_NAMES.get(UILayers.LAYER_HANDOVER), &"HandoverLayer", "LAYER_HANDOVER 容器名契约")
	assert_equal(UILayers.LAYER_NODE_NAMES.get(UILayers.LAYER_TOOLTIP), &"TooltipLayer", "LAYER_TOOLTIP 容器名契约")

	var standalone_root := Control.new()
	await _mount_scene(standalone_root)

	assert_equal(UILayers.get_effective_canvas_layer(standalone_root), 0, "无 CanvasLayer 祖先节点默认有效层级应为 0")

	var child_ctrl := Control.new()
	var mounted_layer := UILayers.mount_to_layer(standalone_root, child_ctrl, UILayers.LAYER_MODAL)
	assert_not_null(mounted_layer, "独立上下文调用 mount_to_layer 必须自动创建本地 CanvasLayer")
	assert_equal(mounted_layer.layer, 50, "懒创建的本地 CanvasLayer.layer 必须为 50")
	assert_equal(mounted_layer.name, &"LocalLayer_50", "懒创建的本地 CanvasLayer 命名应为 LocalLayer_50")
	assert_equal(UILayers.get_effective_canvas_layer(child_ctrl), 50, "子节点的有效渲染层级必须解析为 50")

	var child_nested := Control.new()
	child_ctrl.add_child(child_nested)
	assert_equal(UILayers.get_effective_canvas_layer(child_nested), 50, "深层嵌套后代节点的有效渲染层级必须沿父链解析为 50")

	# 幂等性校验：重复调用 resolve_layer 不应重复创建 LocalLayer_50
	var resolved_again := UILayers.resolve_layer(standalone_root, UILayers.LAYER_MODAL)
	assert_equal(resolved_again, mounted_layer, "resolve_layer 多次调用必须复用同一本地 CanvasLayer")

	await _unmount_and_free(standalone_root)

# AC-2: Main 五层常驻容器与全链路切屏无泄漏验证
func test_main_five_layers_persistence_and_clear_screens() -> void:
	print("  >>> 子测试 2 (AC-2): Main 五层常驻骨架与切屏清理无泄漏")
	var main: Main = PREFAB_MAIN.instantiate()
	await _mount_scene(main)
	await _wait_frames(2)

	var expected_layers := [
		[UILayers.LAYER_SCREEN, &"ScreenLayer"],
		[UILayers.LAYER_FX, &"FXLayer"],
		[UILayers.LAYER_MODAL, &"ModalLayer"],
		[UILayers.LAYER_HANDOVER, &"HandoverLayer"],
		[UILayers.LAYER_TOOLTIP, &"TooltipLayer"],
	]

	for entry in expected_layers:
		var lid: int = entry[0]
		var lname: StringName = entry[1]
		var layer_node := main.get_ui_layer(lid)
		assert_not_null(layer_node, "Main 必须存在常驻层 %s" % lname)
		assert_equal(layer_node.name, lname, "层节点名称必须匹配 %s" % lname)
		assert_equal(layer_node.layer, lid, "%s 的 layer 属性必须严格等于 %d" % [lname, lid])
		assert_false(layer_node.follow_viewport_enabled, "%s 必须保持 follow_viewport_enabled == false" % lname)
		assert_equal(layer_node.offset, Vector2.ZERO, "%s 必须保持 offset == ZERO" % lname)
		assert_equal(layer_node.scale, Vector2.ONE, "%s 必须保持 scale == ONE" % lname)

	# 连续切屏：TitleScreen -> StageSelectScreen -> Gameplay -> TitleScreen
	main.show_stage_select_screen()
	await _wait_frames(2)
	assert_not_null(main.stage_select_screen, "切入选关页后 stage_select_screen 必须存在")
	assert_equal(UILayers.get_effective_canvas_layer(main.stage_select_screen), UILayers.LAYER_SCREEN, "StageSelectScreen 必须位于 ScreenLayer (0)")

	main.start_gameplay("STAGE_A", 42)
	await _wait_frames(2)
	assert_not_null(main.board_view, "进入对局后 board_view 必须存在")
	assert_equal(UILayers.get_effective_canvas_layer(main.board_view), UILayers.LAYER_SCREEN, "BoardView 必须位于 ScreenLayer (0)")

	main.show_title_screen()
	await _wait_frames(3)
	assert_not_null(main.title_screen, "返回标题页后 title_screen 必须存在")
	assert_equal(UILayers.get_effective_canvas_layer(main.title_screen), UILayers.LAYER_SCREEN, "TitleScreen 必须位于 ScreenLayer (0)")

	# 校验 5 个常驻层依然存活，且无旧局残留弹窗/面板
	for entry in expected_layers:
		var layer_node := main.get_ui_layer(entry[0])
		assert_true(layer_node != null and is_instance_valid(layer_node), "切屏后常驻层 %s 绝不能被销毁" % entry[1])

	assert_equal(main.get_ui_layer(UILayers.LAYER_FX).get_child_count(), 0, "切回标题页后 FXLayer 必须无残留")
	assert_equal(main.get_ui_layer(UILayers.LAYER_HANDOVER).get_child_count(), 0, "切回标题页后 HandoverLayer 必须无残留")
	assert_equal(main.get_ui_layer(UILayers.LAYER_TOOLTIP).get_child_count(), 0, "切回标题页后 TooltipLayer 必须无残留")
	assert_equal(_collect_nodes_by_script(main, BoardView).size(), 0, "切回标题页后不得残留 BoardView")
	assert_equal(_collect_nodes_by_script(main, PauseDialog).size(), 0, "切回标题页后不得残留 PauseDialog")
	assert_equal(_collect_nodes_by_script(main, GameOverDialog).size(), 0, "切回标题页后不得残留 GameOverDialog")
	assert_equal(_collect_nodes_by_script(main, TurnHandoverOverlay).size(), 0, "切回标题页后不得残留 TurnHandoverOverlay")

	await _unmount_and_free(main)

# AC-3: Main 托管全量弹窗、特效归层与极限 z_index = 4000 防穿透打压
func test_main_hosted_dialogs_and_z_index_isolation() -> void:
	print("  >>> 子测试 3 (AC-3): 全量弹窗归层与 z_index=4000 极限防穿透验证")
	var main: Main = PREFAB_MAIN.instantiate()
	await _mount_scene(main)
	main.router.set_mode(SceneRouter.GameMode.PASS_AND_PLAY)
	main.current_run_config = StageRunConfig.create_multiplayer(2)
	main.start_gameplay("STAGE_A", 99)
	await _wait_frames(2)

	var board := main.board_view
	assert_not_null(board, "BoardView 必须就绪")
	assert_equal(UILayers.get_effective_canvas_layer(board), 0, "BoardView 必须位于 LAYER_SCREEN (0)")
	assert_equal(UILayers.get_effective_canvas_layer(main.pause_dialog), 50, "PauseDialog 必须位于 LAYER_MODAL (50)")
	assert_equal(UILayers.get_effective_canvas_layer(main.game_over_dialog), 50, "GameOverDialog 必须位于 LAYER_MODAL (50)")
	assert_equal(UILayers.get_effective_canvas_layer(main.handover_overlay), 70, "TurnHandoverOverlay 必须位于 LAYER_HANDOVER (70)")
	assert_equal(UILayers.get_effective_canvas_layer(board.hover_tooltip), 100, "UniversalHoverTooltip 必须位于 LAYER_TOOLTIP (100)")

	# 打开 VortexInspectDialog 并验证归层
	board.open_vortex_inspect(false, false)
	await _wait_frames(1)
	assert_not_null(board.vortex_inspect_dialog, "VortexInspectDialog 必须被实例化")
	assert_equal(UILayers.get_effective_canvas_layer(board.vortex_inspect_dialog), 50, "VortexInspectDialog 必须位于 LAYER_MODAL (50)")

	# 验证 CardAnimator 宝石飞行特效挂载至 FXLayer (10) 且 z_index == 0
	var fx_layer := main.get_ui_layer(UILayers.LAYER_FX)
	var target_slot: Control = board.revival_area.slot_panels[0] if board.revival_area and board.revival_area.slot_panels.size() > 0 else board
	CardAnimator.animate_jewel_fly_and_purify(Vector2(100, 100), target_slot, board, main.get_tree(), 0.25)
	assert_true(fx_layer.get_child_count() >= 1, "jewel_fx 必须挂载至 Main 的 FXLayer (10)")
	if fx_layer.get_child_count() > 0:
		var jewel_fx := fx_layer.get_child(fx_layer.get_child_count() - 1) as Control
		assert_equal(UILayers.get_effective_canvas_layer(jewel_fx), 10, "jewel_fx 有效渲染层必须为 10")
		assert_equal(jewel_fx.z_index, 0, "jewel_fx 局部 z_index 必须归零，由 FXLayer 隔离层级")

	# 极限穿透打压：强行将河流 R 牌与 EternalCardView 抬升至 z_index = 4000
	var rare_slot: CardSlot = board.river_slot_nodes[5]
	assert_true(rare_slot.stacked_card_views.size() >= 1, "Pass-and-Play 模式下河流 Slot 5 必须存在 R 牌")
	var rare_card: Control = rare_slot.stacked_card_views[0]
	rare_card.z_index = 4000

	var eternal_node: Control = null
	for k in board.eternal_view_nodes:
		eternal_node = board.eternal_view_nodes[k]
		break
	if eternal_node != null:
		eternal_node.z_index = 4000

	assert_equal(UILayers.get_effective_canvas_layer(rare_card), 0, "即使河流 R 牌强行设为 z_index=4000，其有效 CanvasLayer 仍锁定为 0")
	assert_true(UILayers.get_effective_canvas_layer(main.handover_overlay) > UILayers.get_effective_canvas_layer(rare_card), "TurnHandoverOverlay (70) 必须物理高于高 z_index 河流 R 牌 (0)")
	assert_true(UILayers.get_effective_canvas_layer(main.pause_dialog) > UILayers.get_effective_canvas_layer(rare_card), "PauseDialog (50) 必须物理高于高 z_index 河流 R 牌 (0)")
	assert_true(UILayers.get_effective_canvas_layer(board.vortex_inspect_dialog) > UILayers.get_effective_canvas_layer(rare_card), "VortexInspectDialog (50) 必须物理高于高 z_index 河流 R 牌 (0)")
	if eternal_node != null:
		assert_true(UILayers.get_effective_canvas_layer(main.handover_overlay) > UILayers.get_effective_canvas_layer(eternal_node), "TurnHandoverOverlay (70) 必须物理高于 z_index=4000 的永恒者卡 (0)")

	await _wait_frames(20)
	await _unmount_and_free(main)

# AC-4: 单一 PauseDialog 与弹窗打开时 Tooltip 自动隐藏校验
func test_single_pause_dialog_and_tooltip_auto_hide() -> void:
	print("  >>> 子测试 4 (AC-4): 单一 PauseDialog 实例与 Tooltip 主动清场")
	var main: Main = PREFAB_MAIN.instantiate()
	await _mount_scene(main)
	main.router.set_mode(SceneRouter.GameMode.PASS_AND_PLAY)
	main.current_run_config = StageRunConfig.create_multiplayer(2)
	main.start_gameplay("STAGE_A", 77)
	await _wait_frames(2)

	var board := main.board_view
	var tip := board.hover_tooltip
	assert_not_null(tip, "UniversalHoverTooltip 必须存在")
	assert_equal(tip.mouse_filter, Control.MOUSE_FILTER_IGNORE, "UniversalHoverTooltip 必须保持 MOUSE_FILTER_IGNORE")

	# 1. 激活 Tooltip 后点击暂停按钮
	tip.visible = true
	board._on_pause_pressed()
	await _wait_frames(1)

	var pause_dialogs := _collect_nodes_by_script(main, PauseDialog)
	assert_equal(pause_dialogs.size(), 1, "Main 托管模式下全场景树仅能存在 1 个 PauseDialog 实例")
	assert_equal(board.pause_dialog, main.pause_dialog, "board.pause_dialog 必须与 main.pause_dialog 为同一实例")
	assert_true(main.pause_dialog.visible, "点击暂停按钮后 Main.pause_dialog 必须可见")
	assert_false(tip.visible, "打开 PauseDialog 时必须主动隐藏 UniversalHoverTooltip")
	main.pause_dialog.visible = false

	# 2. 激活 Tooltip 后打开漩涡弹窗
	tip.visible = true
	board.open_vortex_inspect()
	await _wait_frames(1)
	assert_false(tip.visible, "打开 VortexInspectDialog 时必须主动隐藏 UniversalHoverTooltip")
	board.vortex_inspect_dialog.close_dialog()

	# 3. 激活 Tooltip 后触发切回合（不再弹出隐私交接遮罩，但必须主动隐藏 Tooltip）
	tip.visible = true
	main.engine.get_events().turn_started.emit(1, 2)
	await _wait_frames(1)
	assert_false(tip.visible, "切回合时必须主动隐藏 UniversalHoverTooltip")
	assert_false(main.handover_overlay.visible, "切回合时已取消自动弹出 TurnHandoverOverlay")
	main.handover_overlay.display_handover(1)
	assert_true(main.handover_overlay.visible, "手动调用 display_handover 时 TurnHandoverOverlay 应可见")

	await _unmount_and_free(main)

# AC-3 (补充): TitleScreen 与 StageSelectScreen 弹窗归层及切屏防穿透验证
func test_stage_select_and_title_screen_modal_layers() -> void:
	print("  >>> 子测试 5 (AC-3 补充): TitleScreen 与 StageSelectScreen 弹窗归层校验")
	var main: Main = PREFAB_MAIN.instantiate()
	await _mount_scene(main)
	await _wait_frames(2)

	# 1. TitleScreen: PlayerCountModal & RuleHandbookDialog
	var title_scr := main.title_screen
	assert_not_null(title_scr, "TitleScreen 必须就绪")
	assert_equal(UILayers.get_effective_canvas_layer(title_scr.player_count_modal), 50, "PlayerCountModal 必须位于 LAYER_MODAL (50)")

	title_scr._on_handbook_pressed()
	await _wait_frames(1)
	assert_not_null(main.rule_handbook_dialog, "点击图鉴后 RuleHandbookDialog 必须已实例化")
	assert_equal(UILayers.get_effective_canvas_layer(main.rule_handbook_dialog), 50, "RuleHandbookDialog 必须位于 LAYER_MODAL (50)")

	# 2. StageSelectScreen: StageBriefingDialog, StageDetailsPanel, DifficultyDialog vs 悬停 StageCard
	main.show_stage_select_screen()
	await _wait_frames(2)
	var stage_scr := main.stage_select_screen
	assert_not_null(stage_scr, "StageSelectScreen 必须就绪")
	assert_equal(UILayers.get_effective_canvas_layer(stage_scr.stage_briefing_dialog), 50, "StageBriefingDialog 必须位于 LAYER_MODAL (50)")
	assert_equal(UILayers.get_effective_canvas_layer(stage_scr.stage_details_panel), 50, "StageDetailsPanel 必须位于 LAYER_MODAL (50)")
	assert_equal(UILayers.get_effective_canvas_layer(stage_scr.difficulty_dialog), 50, "DifficultyDialog 必须位于 LAYER_MODAL (50)")

	var card_a: StageCard = stage_scr.card_nodes.get("STAGE_A", null)
	assert_not_null(card_a, "StageCard STAGE_A 必须存在")
	card_a.z_index = 10 # 模拟悬停态 z_index 抬升
	assert_equal(UILayers.get_effective_canvas_layer(card_a), 0, "悬停态 StageCard 有效 CanvasLayer 仍为 0")
	assert_true(UILayers.get_effective_canvas_layer(stage_scr.stage_briefing_dialog) > UILayers.get_effective_canvas_layer(card_a), "StageBriefingDialog (50) 严格高于悬停态 StageCard (0)")
	assert_true(UILayers.get_effective_canvas_layer(stage_scr.difficulty_dialog) > UILayers.get_effective_canvas_layer(card_a), "DifficultyDialog (50) 严格高于悬停态 StageCard (0)")

	await _unmount_and_free(main)

# AC-5: 脱离 Main 独立实例化 BoardView / TitleScreen / StageSelectScreen 向后兼容验证
func test_standalone_instantiation_backward_compatibility() -> void:
	print("  >>> 子测试 6 (AC-5): 脱离 Main 独立实例化兼容性与兜底降级验证")
	# 1. 独立 BoardView
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 101)
	board.setup(engine)
	await _wait_frames(1)

	assert_equal(UILayers.get_effective_canvas_layer(board.hover_tooltip), 100, "独立 BoardView 下 Tooltip 必须自动降级挂载至 LocalLayer_100")

	board._on_pause_pressed()
	await _wait_frames(1)
	assert_not_null(board.pause_dialog, "独立 BoardView 下点击暂停必须懒加载本地 PauseDialog")
	assert_equal(UILayers.get_effective_canvas_layer(board.pause_dialog), 50, "独立 BoardView 下 PauseDialog 必须位于 LocalLayer_50")

	board.open_vortex_inspect()
	await _wait_frames(1)
	assert_not_null(board.vortex_inspect_dialog, "独立 BoardView 下必须打开本地 VortexInspectDialog")
	assert_equal(UILayers.get_effective_canvas_layer(board.vortex_inspect_dialog), 50, "独立 BoardView 下 VortexInspectDialog 必须位于 LocalLayer_50")

	await _unmount_and_free(board)

	# 2. 独立 TitleScreen
	var title_scr: TitleScreen = PREFAB_TITLE_SCREEN.instantiate()
	await _mount_scene(title_scr)
	assert_not_null(title_scr.player_count_modal, "独立 TitleScreen 必须拥有 player_count_modal")
	assert_equal(UILayers.get_effective_canvas_layer(title_scr.player_count_modal), 50, "独立 TitleScreen 下 PlayerCountModal 必须位于 LocalLayer_50")
	await _unmount_and_free(title_scr)

	# 3. 独立 StageSelectScreen
	var stage_scr: StageSelectScreen = PREFAB_STAGE_SELECT.instantiate()
	await _mount_scene(stage_scr)
	assert_equal(UILayers.get_effective_canvas_layer(stage_scr.stage_briefing_dialog), 50, "独立 StageSelectScreen 下 StageBriefingDialog 必须位于 LocalLayer_50")
	assert_equal(UILayers.get_effective_canvas_layer(stage_scr.stage_details_panel), 50, "独立 StageSelectScreen 下 StageDetailsPanel 必须位于 LocalLayer_50")
	assert_equal(UILayers.get_effective_canvas_layer(stage_scr.difficulty_dialog), 50, "独立 StageSelectScreen 下 DifficultyDialog 必须位于 LocalLayer_50")
	await _unmount_and_free(stage_scr)
