# tests/ui/test_task_104_board_presenters.gd
# Task #104 (BoardView 瘦身与 Presenter 契约统一) 专项单元测试
class_name TestTask104BoardPresenters
extends TestCase

const BoardViewPrefab: PackedScene = preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super("【Task #104】BoardView 瘦身、Presenter 统一契约与解耦审计测试")

func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame
	return node

func _unmount_and_free(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func run_tests() -> void:
	test_ac1_boardview_slimming_and_no_legacy_paths()
	test_ac2_presenter_isolation_and_contract_audit()
	test_ac4_detached_instantiation_and_facade_compat()
	await test_ac2_lifecycle_reinit_and_dispose_safety()
	await test_ac3_hover_tips_nesting_bug_fixed()

## AC-1: 验证 BoardView.gd 行数 <= 400 且无任何 RootMargin 长路径查找
func test_ac1_boardview_slimming_and_no_legacy_paths() -> void:
	print("  >>> 子测试 1 (AC-1): BoardView 体量红线 (<= 400行) 与节点路径审计")
	var bv_text := FileAccess.get_file_as_string("res://scenes/board/BoardView.gd")
	assert_false(bv_text.is_empty(), "应能读取 scenes/board/BoardView.gd")
	var lines := bv_text.split("\n")
	var line_count := lines.size()
	if lines.size() > 0 and lines[lines.size() - 1] == "":
		line_count -= 1
	assert_true(line_count <= 400, "BoardView.gd 物理行数 (%d) 必须 <= 400 行" % line_count)
	assert_false(bv_text.contains("RootMargin"), "BoardView.gd 中严禁出现任何 RootMargin 长路径查找")

## AC-2: 验证全部 9 个 Presenter 继承基类、实现钩子且零横向引用
func test_ac2_presenter_isolation_and_contract_audit() -> void:
	print("  >>> 子测试 2 (AC-2): 9 大 Presenter 基类契约与横向隔离审计")
	var presenter_classes := [
		"BoardTopBarPresenter",
		"BoardSeatPresenter",
		"BoardFeedbackPresenter",
		"BoardInputRouter",
		"BoardTerrainPresenter",
		"BoardRiverPresenter",
		"BoardWorkshopPresenter",
		"BoardHandPresenter",
		"BoardRevivalCoordinator",
	]
	for cls_name: String in presenter_classes:
		var path := "res://scenes/board/presenters/%s.gd" % cls_name
		var src := FileAccess.get_file_as_string(path)
		assert_false(src.is_empty(), "Presenter 文件 %s 必须存在" % path)
		assert_true(src.contains("extends BoardPresenterBase"), "%s 必须继承 BoardPresenterBase" % cls_name)
		assert_true(src.contains("func _on_setup("), "%s 必须实现 _on_setup(refs)" % cls_name)
		assert_true(src.contains("func _on_render("), "%s 必须实现 _on_render(state)" % cls_name)
		assert_true(src.contains("func _on_dispose("), "%s 必须实现 _on_dispose()" % cls_name)
		assert_false(src.contains("RootMargin"), "%s 严禁包含 RootMargin 长路径" % cls_name)

		for other_cls: String in presenter_classes:
			if other_cls == cls_name:
				continue
			assert_false(src.contains(other_cls), "%s 严禁横向引用兄弟组件 %s" % [cls_name, other_cls])

		for forbidden_call: String in [
			".top_bar_presenter", ".seat_presenter", ".feedback_presenter", ".input_router",
			".terrain_presenter", ".river_presenter", ".workshop_presenter", ".hand_presenter", ".revival_coordinator"
		]:
			assert_false(src.contains(forbidden_call), "%s 严禁通过 board_view 跨区访问 %s" % [cls_name, forbidden_call])

## AC-4: 验证未入树实例化 + setup(engine) 向后兼容与统一基类多态
func test_ac4_detached_instantiation_and_facade_compat() -> void:
	print("  >>> 子测试 3 (AC-4): 未入树实例化、门面兼容属性与信号向上冒泡验证")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)

	var board := BoardViewPrefab.instantiate() as BoardView
	assert_not_null(board, "BoardView.tscn 必须可实例化")
	board.setup(engine)

	# 1. 验证 9 大 Presenter 实例均继承自 BoardPresenterBase
	var presenters: Array = [
		board.top_bar_presenter, board.seat_presenter, board.feedback_presenter, board.input_router,
		board.terrain_presenter, board.river_presenter, board.workshop_presenter, board.hand_presenter, board.revival_coordinator
	]
	for p in presenters:
		assert_not_null(p, "Presenter 实例不可为 null")
		assert_true(p is BoardPresenterBase, "Presenter 必须继承 BoardPresenterBase")

	# 2. 验证外部测试依赖的关键门面节点与容器均已正确装配
	assert_not_null(board.btn_mode_craft, "未入树时 btn_mode_craft 必须绑定就绪")
	assert_not_null(board.btn_mode_give, "未入树时 btn_mode_give 必须绑定就绪")
	assert_not_null(board.btn_cancel_action, "未入树时 btn_cancel_action 必须绑定就绪")
	assert_not_null(board.rule_explanation_label, "未入树时 rule_explanation_label 必须绑定就绪")
	assert_not_null(board.camp_guidance_banner, "camp_guidance_banner 代理必须有效")
	assert_equal(board.field_slot_nodes.size(), 3, "未入树时应初始化 3 行场地卡槽")
	assert_equal(board.river_slot_nodes.size(), 6, "未入树时应初始化 6 个河流槽")
	assert_equal(board.recipe_buttons.size(), 8, "未入树时应绑定 8 个配方按钮")
	assert_true(board._last_available_hearts >= 0, "_last_available_hearts 代理读写应有效")

	# 3. 验证 Presenter 向上冒泡信号路由 (未入树下 feedback_requested 可正常更新文案)
	board.hand_presenter.feedback_requested.emit("测试向上反馈", false)
	assert_equal(board.rule_explanation_label.text, "测试向上反馈", "feedback_requested 信号必须路由至 rule_explanation_label")

	board.free()

## AC-2: 验证重复 setup (重开 3 次) 与 dispose() 幂等安全清理
func test_ac2_lifecycle_reinit_and_dispose_safety() -> void:
	print("  >>> 子测试 4 (AC-2): 连续重开 3 次 setup 与 dispose() 幂等防泄漏验证")
	var board := BoardViewPrefab.instantiate() as BoardView
	await _mount_scene(board)

	for round_idx in range(3):
		var eng := GameEngine.new()
		eng.initialize_stage_a(100 + round_idx)
		board.setup(eng)
		await board.get_tree().process_frame
		assert_equal(board.field_slot_nodes.size(), 3, "第 %d 次重开后场地应维持 3 行" % (round_idx + 1))
		assert_equal(board.river_slot_nodes.size(), 6, "第 %d 次重开后河流应维持 6 槽" % (round_idx + 1))
		assert_equal(board.star_token_nodes.size(), 4, "第 %d 次重开后星轨应维持 4 颗星" % (round_idx + 1))

	# 检验单 Presenter dispose() 后 render() 为安全空操作，不抛异常
	var top_p := board.top_bar_presenter
	var prev_title := board.stage_title_label.text
	top_p.dispose()
	board.stage_title_label.text = "LOCKED_AFTER_DISPOSE"
	top_p.render(board.engine.get_state())
	assert_equal(board.stage_title_label.text, "LOCKED_AFTER_DISPOSE", "dispose() 后再调用 render() 必须被安全忽略")
	board.stage_title_label.text = prev_title

	await _unmount_and_free(board)

## AC-3: 验证历史 _setup_hover_tips() 嵌套 Bug 修复（无需悬停配方按钮即可直接触发河流/心心/星轨 Tips）
func test_ac3_hover_tips_nesting_bug_fixed() -> void:
	print("  >>> 子测试 5 (AC-3): 修复 _setup_hover_tips() 嵌套缺陷 - 新局直触各区 Hover Tips")
	var eng := GameEngine.new()
	eng.initialize_stage_a(42)

	var board := BoardViewPrefab.instantiate() as BoardView
	await _mount_scene(board)
	board.setup(eng)
	await board.get_tree().process_frame

	var star_box := board.get_node_or_null("%StarTrack") as HBoxContainer
	assert_not_null(star_box, "StarTrack 节点必须存在")

	var hover_targets: Array = [
		[board.river_slots_container, "河流槽"],
		[board.river_rare_preview, "稀有牌预览"],
		[board.heart_count_label, "心心计数"],
		[star_box, "黄金星轨"],
	]
	for pair in hover_targets:
		var ctrl: Control = pair[0]
		var label_name: String = pair[1]
		assert_not_null(ctrl, "%s 控件必须存在" % label_name)
		board.hover_tooltip.pending_data = null
		ctrl.mouse_entered.emit()
		assert_not_null(board.hover_tooltip.pending_data, "新局未经配方悬停，直接悬停【%s】必须立即触发 Tooltip" % label_name)
		ctrl.mouse_exited.emit()
		assert_true(board.hover_tooltip.pending_data == null, "移出【%s】后应取消待展示 Tooltip" % label_name)

	var fake_tip := TooltipData.new()
	fake_tip.title = "测试Tooltip"
	board.top_bar_presenter.tooltip_requested.emit(fake_tip, Vector2(10, 20))
	assert_true(board.hover_tooltip.pending_data == fake_tip, "tooltip_requested 信号必须路由至 hover_tooltip")
	board.top_bar_presenter.tooltip_canceled.emit(true)
	assert_true(board.hover_tooltip.pending_data == null, "tooltip_canceled 信号必须取消 hover_tooltip")

	await _unmount_and_free(board)
