# QA 独立异源验收测试：Task #99 【全项目模态弹窗与遮罩 CanvasLayer 渲染层级统一治理】
# 脱离开发自测思路，严格依照 PRD #99 五级层级契约与 AC-1 ~ AC-5 黑盒设计：
# 1. AC-1: UILayers 常量契约、坐标系 1:1 对齐及 resolve_layer / mount_to_layer / get_effective_canvas_layer 边界测试；
# 2. AC-2: Main 五级常驻 CanvasLayer 容器生命周期及黑盒切屏流转，无误删容器且无孤儿弹窗残留；
# 3. AC-3: 极限 z_index=4096 穿透攻防打压（BoardView 卡牌/R牌、StageCard 悬停态 vs 弹窗/特效/切人遮罩）；
# 4. AC-4: Main 托管模式单一 PauseDialog 校验、Tooltip 位于 Layer 100 且打开任意弹窗/交接遮罩时立即清场；
# 5. AC-5: 独立实例化向后兼容降级（LocalLayer_*）及 _exit_tree() 清理无泄漏验证；
# 6. 1920x1080 视口下 UIGeometryAuditor 全链路几何审计与连续切屏/高频连击逆向压力打压。
extends "res://tests/framework/test_case.gd"

const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")
const PREFAB_TITLE := preload("res://scenes/title/TitleScreen.tscn")
const PREFAB_STAGE_SELECT := preload("res://scenes/stages/StageSelectScreen.tscn")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super("【QA-99】全项目五级 CanvasLayer 渲染层级治理独立黑盒验收套件")

func run_tests() -> void:
	await test_qa_99_1_ac1_uilayers_contract_and_edge_cases()
	await test_qa_99_2_ac2_main_five_layers_and_e2e_screen_flow()
	await test_qa_99_3_ac3_z_index_bombardment_anti_penetration()
	await test_qa_99_4_ac4_single_pause_and_tooltip_immediate_clear()
	await test_qa_99_5_ac5_standalone_fallback_and_exit_cleanup()
	await test_qa_99_6_geometry_audit_1080p_and_rapid_stress()

# ==============================================================================
# 通用挂载、卸载与树扫描工具
# ==============================================================================
func _get_tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

func _mount_1080p(node: Control) -> void:
	var tree := _get_tree()
	if tree != null and tree.root != null:
		tree.root.size = Vector2i(1920, 1080)
		tree.root.add_child(node)
		node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await tree.process_frame
		await tree.process_frame

func _unmount_and_free(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tree := _get_tree()
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame
		await tree.process_frame

func _wait_frames(count: int = 2) -> void:
	var tree := _get_tree()
	if tree == null:
		return
	for _i in range(count):
		await tree.process_frame

func _count_nodes_of_script(root: Node, target_script: Script) -> Array[Node]:
	var found: Array[Node] = []
	if root == null or not is_instance_valid(root):
		return found
	_collect_by_script_recursive(root, target_script, found)
	return found

func _collect_by_script_recursive(node: Node, target_script: Script, out: Array[Node]) -> void:
	if node.get_script() == target_script and not node.is_queued_for_deletion():
		out.append(node)
	for child in node.get_children():
		_collect_by_script_recursive(child, target_script, out)

func _assert_all_mouse_filter_ignore(node: Node, context_label: String) -> void:
	if node is Control:
		var ctrl := node as Control
		assert_equal(ctrl.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s 节点 %s 的 mouse_filter 必须为 IGNORE" % [context_label, ctrl.name])
	for child in node.get_children():
		_assert_all_mouse_filter_ignore(child, context_label)

func _build_dummy_tooltip_data(title_text: String = "测试检视标题") -> TooltipData:
	var data := TooltipData.new()
	data.title = title_text
	data.subtitle = "层级验证副标题"
	data.tag_text = "QA"
	data.footer_hint = "用于验证 Tooltip 置顶与清场"
	return data

# ==============================================================================
# AC-1: UILayers 常量契约、坐标系一致性与静态工具边界条件
# ==============================================================================
func test_qa_99_1_ac1_uilayers_contract_and_edge_cases() -> void:
	print("  >>> [QA-99-1] AC-1: 验证 UILayers 五级层级常量契约、坐标系参数与边界防呆")
	assert_equal(UILayers.LAYER_SCREEN, 0, "UILayers.LAYER_SCREEN 必须严格为 0")
	assert_equal(UILayers.LAYER_FX, 10, "UILayers.LAYER_FX 必须严格为 10")
	assert_equal(UILayers.LAYER_MODAL, 50, "UILayers.LAYER_MODAL 必须严格为 50")
	assert_equal(UILayers.LAYER_HANDOVER, 70, "UILayers.LAYER_HANDOVER 必须严格为 70")
	assert_equal(UILayers.LAYER_TOOLTIP, 100, "UILayers.LAYER_TOOLTIP 必须严格为 100")

	assert_equal(UILayers.ORDERED_LAYERS, [0, 10, 50, 70, 100], "ORDERED_LAYERS 顺序必须为 [0, 10, 50, 70, 100]")
	assert_equal(UILayers.LAYER_NODE_NAMES[UILayers.LAYER_SCREEN], &"ScreenLayer", "LAYER_SCREEN 容器名契约")
	assert_equal(UILayers.LAYER_NODE_NAMES[UILayers.LAYER_FX], &"FXLayer", "LAYER_FX 容器名契约")
	assert_equal(UILayers.LAYER_NODE_NAMES[UILayers.LAYER_MODAL], &"ModalLayer", "LAYER_MODAL 容器名契约")
	assert_equal(UILayers.LAYER_NODE_NAMES[UILayers.LAYER_HANDOVER], &"HandoverLayer", "LAYER_HANDOVER 容器名契约")
	assert_equal(UILayers.LAYER_NODE_NAMES[UILayers.LAYER_TOOLTIP], &"TooltipLayer", "LAYER_TOOLTIP 容器名契约")

	# 边界打压：null 输入不得崩溃
	assert_true(UILayers.resolve_layer(null, UILayers.LAYER_MODAL) == null, "resolve_layer(null) 必须安全返回 null")
	assert_true(UILayers.mount_to_layer(null, null, UILayers.LAYER_MODAL) == null, "mount_to_layer(null, null) 必须安全返回 null")
	assert_equal(UILayers.get_effective_canvas_layer(null), 0, "get_effective_canvas_layer(null) 必须安全返回 0")

	# 独立上下文节点的 LocalLayer 懒创建、复用与空层清理
	var ctx := Control.new()
	var child_node := Control.new()
	var tree := _get_tree()
	tree.root.add_child(ctx)

	var layer_fx := UILayers.resolve_layer(ctx, UILayers.LAYER_FX)
	assert_not_null(layer_fx, "独立上下文应创建本地 LocalLayer_10")
	assert_equal(layer_fx.name, &"LocalLayer_10", "本地降级层名称应为 LocalLayer_10")
	assert_equal(layer_fx.layer, 10, "LocalLayer_10 的 layer 应为 10")
	assert_false(layer_fx.follow_viewport_enabled, "LocalLayer 不得启用 follow_viewport_enabled")
	assert_equal(layer_fx.offset, Vector2.ZERO, "LocalLayer offset 必须为 ZERO")
	assert_equal(layer_fx.scale, Vector2.ONE, "LocalLayer scale 必须为 ONE")
	assert_equal(layer_fx.rotation, 0.0, "LocalLayer rotation 必须为 0.0")

	UILayers.mount_to_layer(ctx, child_node, UILayers.LAYER_FX)
	assert_equal(UILayers.get_effective_canvas_layer(child_node), 10, "挂载至 LocalLayer_10 后有效层级应为 10")

	# 迁移至另一层级，原空 LocalLayer 应清理释放
	var layer_modal := UILayers.mount_to_layer(ctx, child_node, UILayers.LAYER_MODAL)
	assert_equal(layer_modal.layer, 50, "迁移后目标层应为 50")
	assert_equal(UILayers.get_effective_canvas_layer(child_node), 50, "迁移后有效层级应更新为 50")
	await _wait_frames(2)
	assert_false(is_instance_valid(layer_fx), "子节点迁出后空的 LocalLayer_10 应自动 queue_free 释放")

	await _unmount_and_free(ctx)

# ==============================================================================
# AC-2: Main 常驻五级 CanvasLayer 与端到端黑盒切屏流转无泄漏
# ==============================================================================
func test_qa_99_2_ac2_main_five_layers_and_e2e_screen_flow() -> void:
	print("  >>> [QA-99-2] AC-2: 验证 Main 常驻 5 层容器契约及全链路切屏无残留")
	var main: Main = PREFAB_MAIN.instantiate()
	await _mount_1080p(main)

	# 1. 验证 Main 常驻五级 CanvasLayer 及其坐标系一致性
	var layer_refs: Dictionary = {}
	for lid in UILayers.ORDERED_LAYERS:
		var lname: StringName = UILayers.LAYER_NODE_NAMES[lid]
		var layer_node := main.get_node_or_null(NodePath(lname)) as CanvasLayer
		assert_not_null(layer_node, "Main 必须常驻 %s 容器" % String(lname))
		assert_equal(main.get_ui_layer(lid), layer_node, "Main.get_ui_layer(%d) 必须返回 %s" % [lid, String(lname)])
		assert_equal(layer_node.layer, lid, "%s.layer 必须严格等于 %d" % [String(lname), lid])
		assert_false(layer_node.follow_viewport_enabled, "%s.follow_viewport_enabled 必须为 false" % String(lname))
		assert_equal(layer_node.offset, Vector2.ZERO, "%s.offset 必须为 Vector2.ZERO" % String(lname))
		assert_equal(layer_node.scale, Vector2.ONE, "%s.scale 必须为 Vector2.ONE" % String(lname))
		assert_equal(layer_node.rotation, 0.0, "%s.rotation 必须为 0.0" % String(lname))
		layer_refs[lid] = layer_node

	# 2. TitleScreen 阶段黑盒流：点击图鉴按钮 + 点击多人模式按钮
	assert_not_null(main.title_screen, "Main 启动后必须默认处于 TitleScreen")
	assert_equal(UILayers.get_effective_canvas_layer(main.title_screen), UILayers.LAYER_SCREEN, "TitleScreen 必须处于 ScreenLayer (0)")

	main.title_screen.handbook_btn.pressed.emit()
	await _wait_frames(2)
	assert_not_null(main.rule_handbook_dialog, "点击图鉴按钮必须实例化 RuleHandbookDialog")
	assert_true(main.rule_handbook_dialog.visible, "RuleHandbookDialog 必须可见")
	assert_equal(UILayers.get_effective_canvas_layer(main.rule_handbook_dialog), UILayers.LAYER_MODAL, "RuleHandbookDialog 必须处于 ModalLayer (50)")
	var handbook_ref := main.rule_handbook_dialog

	# 点击本地多人按钮打开 PlayerCountModal
	main.title_screen.passplay_btn.pressed.emit()
	await _wait_frames(2)
	var pcm := main.title_screen.player_count_modal
	assert_not_null(pcm, "TitleScreen 必须存在 PlayerCountModal")
	assert_true(pcm.visible, "PlayerCountModal 必须可见")
	assert_equal(UILayers.get_effective_canvas_layer(pcm), UILayers.LAYER_MODAL, "PlayerCountModal 必须处于 ModalLayer (50)")

	# 选择 2 人局进入选关大地图
	pcm.card_2p_btn.pressed.emit()
	await _wait_frames(2)
	assert_not_null(main.stage_select_screen, "选择 2 人局后必须切换至 StageSelectScreen")
	assert_false(is_instance_valid(handbook_ref), "切入 StageSelectScreen 后旧 RuleHandbookDialog 必须已销毁")
	assert_equal(UILayers.get_effective_canvas_layer(main.stage_select_screen), UILayers.LAYER_SCREEN, "StageSelectScreen 必须处于 ScreenLayer (0)")

	# 3. 选关界面弹窗归层验证：打开 StageBriefingDialog
	var stage_a_card: StageCard = main.stage_select_screen.card_nodes.get("STAGE_A", null)
	assert_not_null(stage_a_card, "StageSelectScreen 必须包含 STAGE_A 卡片")
	stage_a_card.stage_clicked.emit("STAGE_A")
	await _wait_frames(2)
	var briefing := main.stage_select_screen.stage_briefing_dialog
	assert_not_null(briefing, "点击关卡卡片必须呼出 StageBriefingDialog")
	assert_true(briefing.visible, "StageBriefingDialog 必须可见")
	assert_equal(UILayers.get_effective_canvas_layer(briefing), UILayers.LAYER_MODAL, "StageBriefingDialog 必须处于 ModalLayer (50)")

	# 同时验证兼容性面板 StageDetailsPanel & DifficultyDialog
	main.stage_select_screen.open_stage_details("STAGE_A")
	main.stage_select_screen.open_difficulty_dialog("STAGE_A")
	await _wait_frames(2)
	assert_equal(UILayers.get_effective_canvas_layer(main.stage_select_screen.stage_details_panel), UILayers.LAYER_MODAL, "StageDetailsPanel 必须处于 ModalLayer (50)")
	assert_equal(UILayers.get_effective_canvas_layer(main.stage_select_screen.difficulty_dialog), UILayers.LAYER_MODAL, "DifficultyDialog 必须处于 ModalLayer (50)")

	# 4. 点击战备指挥台出征按钮进入 Gameplay
	briefing._on_embark_button_pressed()
	await _wait_frames(2)
	assert_not_null(main.board_view, "确认出征后必须挂载 BoardView")
	assert_equal(UILayers.get_effective_canvas_layer(main.board_view), UILayers.LAYER_SCREEN, "BoardView 必须处于 ScreenLayer (0)")
	assert_equal(UILayers.get_effective_canvas_layer(main.pause_dialog), UILayers.LAYER_MODAL, "PauseDialog 必须处于 ModalLayer (50)")
	assert_equal(UILayers.get_effective_canvas_layer(main.game_over_dialog), UILayers.LAYER_MODAL, "GameOverDialog 必须处于 ModalLayer (50)")
	assert_equal(UILayers.get_effective_canvas_layer(main.handover_overlay), UILayers.LAYER_HANDOVER, "TurnHandoverOverlay 必须处于 HandoverLayer (70)")
	assert_equal(UILayers.get_effective_canvas_layer(main.board_view.hover_tooltip), UILayers.LAYER_TOOLTIP, "UniversalHoverTooltip 必须处于 TooltipLayer (100)")

	var old_board := main.board_view
	var old_pause := main.pause_dialog
	var old_handover := main.handover_overlay
	var old_tooltip := main.board_view.hover_tooltip

	# 5. 返回主界面，核验 5 个常驻层实例完全保留且高层无任何孤儿节点
	main.show_title_screen()
	await _wait_frames(3)

	for lid in UILayers.ORDERED_LAYERS:
		var kept_layer: CanvasLayer = layer_refs[lid]
		assert_true(is_instance_valid(kept_layer), "切回主界面后常驻层 %d 绝不可被销毁" % lid)
		assert_equal(main.get_ui_layer(lid), kept_layer, "切回主界面后常驻层 %d 引用必须保持同一实例" % lid)

	assert_equal((layer_refs[UILayers.LAYER_SCREEN] as CanvasLayer).get_child_count(), 1, "ScreenLayer 切屏后应仅保留 1 个 TitleScreen")
	assert_equal((layer_refs[UILayers.LAYER_FX] as CanvasLayer).get_child_count(), 0, "FXLayer 切屏后必须无残留节点")
	var modal_layer := layer_refs[UILayers.LAYER_MODAL] as CanvasLayer
	assert_equal(modal_layer.get_child_count(), 1, "ModalLayer 切回 TitleScreen 后仅应保留新 TitleScreen 预挂载的隐藏 PlayerCountModal")
	if modal_layer.get_child_count() == 1:
		assert_equal(modal_layer.get_child(0), main.title_screen.player_count_modal, "ModalLayer 唯一子节点必须是当前 TitleScreen 的 PlayerCountModal")
		assert_false(main.title_screen.player_count_modal.visible, "切回 TitleScreen 后 PlayerCountModal 必须处于隐藏态")
	assert_equal((layer_refs[UILayers.LAYER_HANDOVER] as CanvasLayer).get_child_count(), 0, "HandoverLayer 切屏后必须无残留遮罩")
	assert_equal((layer_refs[UILayers.LAYER_TOOLTIP] as CanvasLayer).get_child_count(), 0, "TooltipLayer 切屏后必须无残留 Tooltip")

	assert_false(is_instance_valid(old_board), "切屏后旧 BoardView 必须已彻底释放")
	assert_false(is_instance_valid(old_pause), "切屏后旧 PauseDialog 必须已彻底释放")
	assert_false(is_instance_valid(old_handover), "切屏后旧 TurnHandoverOverlay 必须已彻底释放")
	assert_false(is_instance_valid(old_tooltip), "切屏后旧 UniversalHoverTooltip 必须已彻底释放")

	await _unmount_and_free(main)

# ==============================================================================
# AC-3: 极限 z_index = 4096 穿透打压与五级绝对压制链校验
# ==============================================================================
func test_qa_99_3_ac3_z_index_bombardment_anti_penetration() -> void:
	print("  >>> [QA-99-3] AC-3: 极限 z_index=4096 穿透打压（棋盘卡牌/R牌/悬停 StageCard vs 弹窗/特效/遮罩）")
	var main: Main = PREFAB_MAIN.instantiate()
	await _mount_1080p(main)

	# A. 选关界面悬停态 StageCard 抗穿透打压
	main.show_stage_select_screen()
	await _wait_frames(2)
	var stage_card: StageCard = main.stage_select_screen.card_nodes.get("STAGE_A", null)
	assert_not_null(stage_card, "选关界面必须存在 STAGE_A 卡片")
	stage_card._on_mouse_entered()
	stage_card.z_index = 4096 # 极限放大/抬高 z_index 打压
	await _wait_frames(1)

	main.stage_select_screen.open_stage_briefing("STAGE_A")
	await _wait_frames(1)
	var briefing := main.stage_select_screen.stage_briefing_dialog
	assert_equal(UILayers.get_effective_canvas_layer(stage_card), UILayers.LAYER_SCREEN, "悬停 StageCard 仍处于 ScreenLayer (0)")
	assert_equal(UILayers.get_effective_canvas_layer(briefing), UILayers.LAYER_MODAL, "StageBriefingDialog 处于 ModalLayer (50)")
	assert_true(UILayers.get_effective_canvas_layer(briefing) > UILayers.get_effective_canvas_layer(stage_card), "StageBriefingDialog 物理 CanvasLayer 必须严格高于极限 z_index 悬停 StageCard")
	assert_equal(briefing.mouse_filter, Control.MOUSE_FILTER_STOP, "StageBriefingDialog 根节点必须阻断底层点击穿透")

	# B. 对局界面极限 z_index 穿透打压
	main.router.current_mode = SceneRouter.GameMode.PASS_AND_PLAY
	main.current_run_config = StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	main.start_gameplay("STAGE_A_NATURE_STAR", 9903)
	await _wait_frames(2)

	var board := main.board_view
	# 强行将棋盘、手牌、Slot 5 R 牌、永恒者牌全部抬升至极限 z_index = 4096 且 z_as_relative = false
	board.z_as_relative = false
	board.z_index = 4096
	for cid in board.hand_card_nodes:
		var hv: Control = board.hand_card_nodes[cid]
		if is_instance_valid(hv):
			hv.z_as_relative = false
			hv.z_index = 4096
	var rare_slot: CardSlot = board.river_slot_nodes[5]
	for cv in rare_slot.stacked_card_views:
		if is_instance_valid(cv):
			cv.z_as_relative = false
			cv.z_index = 4096
	for et_id in board.eternal_view_nodes:
		var ev: Control = board.eternal_view_nodes[et_id]
		if is_instance_valid(ev):
			ev.z_as_relative = false
			ev.z_index = 4096

	# 1. 验证 FXLayer (10)：CardAnimator 宝石飞行动效进入 FXLayer 且自身 z_index 归 0
	var fx_layer := main.get_ui_layer(UILayers.LAYER_FX)
	var fx_state := {"done": false}
	CardAnimator.animate_jewel_fly_and_purify(Vector2(200, 500), board.revival_area, board, main.get_tree(), 0.25, func(): fx_state["done"] = true)
	await _wait_frames(1)
	assert_true(fx_layer.get_child_count() >= 1, "触发宝石飞行动效时 FXLayer (10) 必须挂载 jewel_fx 节点")
	if fx_layer.get_child_count() >= 1:
		var jewel_fx := fx_layer.get_child(0) as Control
		assert_not_null(jewel_fx, "FXLayer 子节点必须为 Control")
		assert_equal(jewel_fx.z_index, 0, "jewel_fx 自身 z_index 不得再硬编码 100，必须为 0")
		assert_equal(UILayers.get_effective_canvas_layer(jewel_fx), UILayers.LAYER_FX, "jewel_fx 必须处于 FXLayer (10)")
		assert_true(UILayers.get_effective_canvas_layer(jewel_fx) > UILayers.get_effective_canvas_layer(board), "FXLayer (10) 必须严格高于 ScreenLayer (0)")

	# 2. 验证 ModalLayer (50)：PauseDialog / VortexInspectDialog / GameOverDialog / RuleHandbookDialog
	board._on_pause_pressed()
	board.open_vortex_inspect()
	main._on_handbook_opened()
	main.game_over_dialog.show_victory(3, 4)
	await _wait_frames(1)

	var modal_nodes := [main.pause_dialog, board.vortex_inspect_dialog, main.rule_handbook_dialog, main.game_over_dialog]
	for m_node in modal_nodes:
		assert_not_null(m_node, "弹窗实例不可为空")
		var m_layer := UILayers.get_effective_canvas_layer(m_node)
		assert_equal(m_layer, UILayers.LAYER_MODAL, "弹窗 %s 必须处于 ModalLayer (50)" % m_node.name)
		assert_true(m_layer > UILayers.LAYER_FX, "ModalLayer (%d) 必须严格高于 FXLayer (%d)" % [m_layer, UILayers.LAYER_FX])
		assert_true(m_layer > UILayers.get_effective_canvas_layer(board), "ModalLayer 必须严格高于 z_index=4096 的 ScreenLayer 节点")
		assert_equal((m_node as Control).mouse_filter, Control.MOUSE_FILTER_STOP, "弹窗 %s 必须设置 MOUSE_FILTER_STOP 拦截底层鼠标穿透" % m_node.name)

	# 3. 验证 HandoverLayer (70)：Pass-and-Play 隐私遮罩严格高于所有弹窗与特效
	main.engine.get_events().turn_started.emit(1, 2)
	await _wait_frames(1)
	var handover_layer := UILayers.get_effective_canvas_layer(main.handover_overlay)
	assert_equal(handover_layer, UILayers.LAYER_HANDOVER, "TurnHandoverOverlay 必须处于 HandoverLayer (70)")
	assert_true(handover_layer > UILayers.LAYER_MODAL, "HandoverLayer (70) 必须严格高于 ModalLayer (50)")
	assert_equal(main.handover_overlay.mouse_filter, Control.MOUSE_FILTER_STOP, "TurnHandoverOverlay 必须设置 MOUSE_FILTER_STOP")

	# 等待宝石飞行 Tween 结束（带 2s 超时保护，兼容 headless 帧率），验证 FXLayer 自动回收
	var fx_wait_elapsed: float = 0.0
	var fx_start_msec := Time.get_ticks_msec()
	while not bool(fx_state["done"]) and fx_wait_elapsed < 2.0:
		await _wait_frames(1)
		fx_wait_elapsed = float(Time.get_ticks_msec() - fx_start_msec) / 1000.0
	await _wait_frames(2)
	assert_true(bool(fx_state["done"]), "宝石飞行动效回调必须正常触发")
	assert_equal(fx_layer.get_child_count(), 0, "宝石飞行动效完成后 FXLayer 必须自动回收清理")

	await _unmount_and_free(main)

# ==============================================================================
# AC-4: 单一 PauseDialog 实例验证 & 打开弹窗/遮罩时 Tooltip 立即清场
# ==============================================================================
func test_qa_99_4_ac4_single_pause_and_tooltip_immediate_clear() -> void:
	print("  >>> [QA-99-4] AC-4: 验证 Main 托管唯一 PauseDialog 及弹窗/遮罩触发 Tooltip 立即清场")
	var main: Main = PREFAB_MAIN.instantiate()
	await _mount_1080p(main)

	main.router.current_mode = SceneRouter.GameMode.PASS_AND_PLAY
	main.current_run_config = StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	main.start_gameplay("STAGE_A_NATURE_STAR", 9904)
	await _wait_frames(2)

	var board := main.board_view
	var tooltip := board.hover_tooltip
	assert_not_null(tooltip, "BoardView 必须持有 hover_tooltip 引用")
	assert_equal(UILayers.get_effective_canvas_layer(tooltip), UILayers.LAYER_TOOLTIP, "Tooltip 必须挂载在 TooltipLayer (100)")
	_assert_all_mouse_filter_ignore(tooltip, "UniversalHoverTooltip")

	# 1. 场景 1: 唤起 Tooltip 后黑盒点击暂停按钮 -> 单一 PauseDialog 弹出 + Tooltip 立即清场
	tooltip.display(_build_dummy_tooltip_data("暂停前残留Tooltip"), Vector2(500, 400))
	assert_true(tooltip.visible, "测试前置：Tooltip 应处于可见态")

	board.pause_button.pressed.emit()
	await _wait_frames(1)

	var pause_script := preload("res://scenes/ui/PauseDialog.gd")
	var pause_instances := _count_nodes_of_script(main, pause_script)
	assert_equal(pause_instances.size(), 1, "Main 托管模式下整棵场景树中仅允许存在 1 个 PauseDialog 实例 (杜绝双重实例化)")
	assert_true(main.pause_dialog == board.pause_dialog, "main.pause_dialog 与 board_view.pause_dialog 必须指向同一实例")
	assert_true(main.pause_dialog.visible, "点击暂停按钮后 PauseDialog 必须可见")
	assert_equal(UILayers.get_effective_canvas_layer(main.pause_dialog), UILayers.LAYER_MODAL, "PauseDialog 必须位于 ModalLayer (50)")
	assert_false(tooltip.visible, "打开 PauseDialog 时必须立即隐藏清场 UniversalHoverTooltip")
	main.pause_dialog.resume()

	# 2. 场景 2: 唤起 Tooltip 后黑盒点击漩涡检视 -> VortexInspectDialog 打开 + Tooltip 立即清场
	tooltip.display(_build_dummy_tooltip_data("漩涡前残留Tooltip"), Vector2(500, 400))
	assert_true(tooltip.visible, "测试前置：Tooltip 应处于可见态")
	board.vortex_slot.inspect_requested.emit()
	await _wait_frames(1)
	assert_not_null(board.vortex_inspect_dialog, "触发 inspect_requested 必须打开 VortexInspectDialog")
	assert_true(board.vortex_inspect_dialog.visible, "VortexInspectDialog 必须可见")
	assert_equal(UILayers.get_effective_canvas_layer(board.vortex_inspect_dialog), UILayers.LAYER_MODAL, "VortexInspectDialog 必须位于 ModalLayer (50)")
	assert_false(tooltip.visible, "打开 VortexInspectDialog 时必须立即隐藏清场 UniversalHoverTooltip")
	board.vortex_inspect_dialog.close_dialog()

	# 3. 场景 3: 唤起 Tooltip 后触发 Pass-and-Play 切换玩家 -> TurnHandoverOverlay 打开 + Tooltip 立即清场
	tooltip.display(_build_dummy_tooltip_data("切人前残留Tooltip"), Vector2(500, 400))
	assert_true(tooltip.visible, "测试前置：Tooltip 应处于可见态")
	main.engine.get_events().turn_started.emit(1, 2)
	await _wait_frames(1)
	assert_true(main.handover_overlay.visible, "TurnHandoverOverlay 必须可见")
	assert_false(tooltip.visible, "打开 TurnHandoverOverlay 时必须立即隐藏清场 UniversalHoverTooltip")
	main.handover_overlay._dismiss(false)

	# 4. 场景 4: 唤起 Tooltip 后触发图鉴打开 -> RuleHandbookDialog 打开 + Tooltip 立即清场
	tooltip.display(_build_dummy_tooltip_data("图鉴前残留Tooltip"), Vector2(500, 400))
	assert_true(tooltip.visible, "测试前置：Tooltip 应处于可见态")
	main._on_handbook_opened()
	await _wait_frames(1)
	assert_true(main.rule_handbook_dialog.visible, "RuleHandbookDialog 必须可见")
	assert_false(tooltip.visible, "打开 RuleHandbookDialog 时必须立即隐藏清场 UniversalHoverTooltip")
	(main.rule_handbook_dialog as RuleHandbookDialog).close_dialog()

	# 5. 场景 5: 唤起 Tooltip 后触发胜负结算 -> GameOverDialog 打开 + Tooltip 立即清场
	tooltip.display(_build_dummy_tooltip_data("结算前残留Tooltip"), Vector2(500, 400))
	assert_true(tooltip.visible, "测试前置：Tooltip 应处于可见态")
	main.engine.get_events().game_victory.emit("QA测试通关")
	await _wait_frames(1)
	assert_true(main.game_over_dialog.visible, "GameOverDialog 必须可见")
	assert_false(tooltip.visible, "打开 GameOverDialog 时必须立即隐藏清场 UniversalHoverTooltip")

	await _unmount_and_free(main)

# ==============================================================================
# AC-5: 独立实例化向后兼容降级 (LocalLayer_*) 与 _exit_tree() 清理验证
# ==============================================================================
func test_qa_99_5_ac5_standalone_fallback_and_exit_cleanup() -> void:
	print("  >>> [QA-99-5] AC-5: 验证脱离 Main 独立实例化各场景的 LocalLayer_* 降级与 _exit_tree 释放无泄漏")

	# 1. 独立 TitleScreen + PlayerCountModal
	var title: TitleScreen = PREFAB_TITLE.instantiate()
	await _mount_1080p(title)
	title.passplay_btn.pressed.emit()
	await _wait_frames(1)
	var pcm := title.player_count_modal
	assert_not_null(pcm, "独立 TitleScreen 必须正常持有 player_count_modal")
	assert_true(pcm.visible, "独立 TitleScreen 点击多人必须呼出 PlayerCountModal")
	assert_equal(UILayers.get_effective_canvas_layer(pcm), UILayers.LAYER_MODAL, "独立 TitleScreen 的 PlayerCountModal 必须降级挂载到 LocalLayer_50")
	await _unmount_and_free(title)
	assert_false(is_instance_valid(pcm), "独立 TitleScreen 释放后 PlayerCountModal 必须无泄漏")

	# 2. 独立 StageSelectScreen + 3 个选关弹窗
	var select: StageSelectScreen = PREFAB_STAGE_SELECT.instantiate()
	await _mount_1080p(select)
	select.open_stage_briefing("STAGE_A")
	select.open_stage_details("STAGE_A")
	select.open_difficulty_dialog("STAGE_A")
	await _wait_frames(1)
	var dlg_brief := select.stage_briefing_dialog
	var dlg_details := select.stage_details_panel
	var dlg_diff := select.difficulty_dialog
	assert_equal(UILayers.get_effective_canvas_layer(dlg_brief), UILayers.LAYER_MODAL, "独立 StageSelectScreen 的 StageBriefingDialog 应位于 LocalLayer_50")
	assert_equal(UILayers.get_effective_canvas_layer(dlg_details), UILayers.LAYER_MODAL, "独立 StageSelectScreen 的 StageDetailsPanel 应位于 LocalLayer_50")
	assert_equal(UILayers.get_effective_canvas_layer(dlg_diff), UILayers.LAYER_MODAL, "独立 StageSelectScreen 的 DifficultyDialog 应位于 LocalLayer_50")
	await _unmount_and_free(select)
	assert_false(is_instance_valid(dlg_brief), "独立 StageSelectScreen 释放后 StageBriefingDialog 必须无泄漏")
	assert_false(is_instance_valid(dlg_details), "独立 StageSelectScreen 释放后 StageDetailsPanel 必须无泄漏")
	assert_false(is_instance_valid(dlg_diff), "独立 StageSelectScreen 释放后 DifficultyDialog 必须无泄漏")

	# 3. 独立 BoardView + PauseDialog + VortexInspectDialog + Tooltip + FX
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_1080p(board)
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR"), 9905)
	board.setup(engine)
	await _wait_frames(1)

	board.pause_button.pressed.emit()
	board.open_vortex_inspect()
	await _wait_frames(1)

	var standalone_pause := board.pause_dialog
	var standalone_vortex := board.vortex_inspect_dialog
	var standalone_tooltip := board.hover_tooltip
	assert_not_null(standalone_pause, "独立 BoardView 点击暂停必须懒加载本地 PauseDialog")
	assert_true(standalone_pause.visible, "独立 BoardView 本地 PauseDialog 必须可见")
	assert_equal(UILayers.get_effective_canvas_layer(standalone_pause), UILayers.LAYER_MODAL, "独立 BoardView 的 PauseDialog 应位于 LocalLayer_50")
	assert_equal(UILayers.get_effective_canvas_layer(standalone_vortex), UILayers.LAYER_MODAL, "独立 BoardView 的 VortexInspectDialog 应位于 LocalLayer_50")
	assert_equal(UILayers.get_effective_canvas_layer(standalone_tooltip), UILayers.LAYER_TOOLTIP, "独立 BoardView 的 Tooltip 应位于 LocalLayer_100")

	var fx_state2 := {"done": false}
	CardAnimator.animate_jewel_fly_and_purify(Vector2(100, 400), board.revival_area, board, _get_tree(), 0.15, func(): fx_state2["done"] = true)
	await _wait_frames(1)
	var local_fx := board.get_node_or_null("LocalLayer_10") as CanvasLayer
	assert_not_null(local_fx, "独立 BoardView 触发宝石特效必须创建 LocalLayer_10")
	assert_true(local_fx.get_child_count() >= 1, "LocalLayer_10 必须挂载特效节点")
	var fx_start_msec2 := Time.get_ticks_msec()
	while not bool(fx_state2["done"]) and float(Time.get_ticks_msec() - fx_start_msec2) / 1000.0 < 2.0:
		await _wait_frames(1)
	await _wait_frames(2)
	assert_true(bool(fx_state2["done"]), "独立 BoardView 宝石特效回调必须正常完成")
	assert_equal(local_fx.get_child_count(), 0, "独立 BoardView 宝石特效完成后 LocalLayer_10 必须自动清理")

	await _unmount_and_free(board)
	assert_false(is_instance_valid(standalone_pause), "独立 BoardView 释放后 PauseDialog 必须无泄漏")
	assert_false(is_instance_valid(standalone_vortex), "独立 BoardView 释放后 VortexInspectDialog 必须无泄漏")
	assert_false(is_instance_valid(standalone_tooltip), "独立 BoardView 释放后 UniversalHoverTooltip 必须无泄漏")

# ==============================================================================
# 1920x1080 UIGeometryAuditor 全链几何审计 & 连续切屏/高频连击逆向打压
# ==============================================================================
func test_qa_99_6_geometry_audit_1080p_and_rapid_stress() -> void:
	print("  >>> [QA-99-6] 1920x1080 UIGeometryAuditor 全链几何审计与高频切屏/连击打压")
	var main: Main = PREFAB_MAIN.instantiate()
	await _mount_1080p(main)

	# 1. 审计 TitleScreen + PlayerCountModal
	main.title_screen.passplay_btn.pressed.emit()
	await _wait_frames(2)
	var audit_title := UIGeometryAuditor.audit_tree(main, true)
	assert_true(audit_title.passed, "1920x1080 TitleScreen+PlayerCountModal 必须通过 UIGeometryAuditor (问题: %s)" % str(audit_title.issues))

	# 2. 审计 StageSelectScreen + StageBriefingDialog
	main.show_stage_select_screen()
	main.stage_select_screen.open_stage_briefing("STAGE_A")
	await _wait_frames(2)
	var audit_stage := UIGeometryAuditor.audit_tree(main.stage_select_screen.stage_briefing_dialog, true)
	assert_true(audit_stage.passed, "1920x1080 StageBriefingDialog 必须通过 UIGeometryAuditor (问题: %s)" % str(audit_stage.issues))

	# 3. 审计 Gameplay 对局中 PauseDialog / VortexInspectDialog / TurnHandoverOverlay / GameOverDialog
	main.router.current_mode = SceneRouter.GameMode.PASS_AND_PLAY
	main.current_run_config = StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	main.start_gameplay("STAGE_A_NATURE_STAR", 9906)
	await _wait_frames(2)

	main.board_view.pause_button.pressed.emit()
	await _wait_frames(2)
	var audit_pause := UIGeometryAuditor.audit_tree(main.pause_dialog, true)
	assert_true(audit_pause.passed, "1920x1080 PauseDialog 必须通过 UIGeometryAuditor (问题: %s)" % str(audit_pause.issues))
	main.pause_dialog.resume()

	main.board_view.open_vortex_inspect()
	await _wait_frames(2)
	var audit_vortex := UIGeometryAuditor.audit_tree(main.board_view.vortex_inspect_dialog, true)
	assert_true(audit_vortex.passed, "1920x1080 VortexInspectDialog 必须通过 UIGeometryAuditor (问题: %s)" % str(audit_vortex.issues))
	main.board_view.vortex_inspect_dialog.close_dialog()

	main.handover_overlay.display_handover(1, "玩家 2")
	main.handover_overlay.modulate.a = 1.0
	await _wait_frames(2)
	var audit_handover := UIGeometryAuditor.audit_tree(main.handover_overlay, true)
	assert_true(audit_handover.passed, "1920x1080 TurnHandoverOverlay 必须通过 UIGeometryAuditor (问题: %s)" % str(audit_handover.issues))
	main.handover_overlay._dismiss(false)

	# 4. 逆向打压：快速切屏 3 轮 + 高频连击暂停按钮 5 次，无残留/无重影
	for round_idx in range(3):
		main.show_title_screen()
		main.show_stage_select_screen()
		main.start_gameplay("STAGE_A_NATURE_STAR", 9910 + round_idx)
		for _click in range(5):
			main.board_view.pause_button.pressed.emit()
		await _wait_frames(1)

	var pause_script := preload("res://scenes/ui/PauseDialog.gd")
	var final_pauses := _count_nodes_of_script(main, pause_script)
	assert_equal(final_pauses.size(), 1, "连续 3 轮高频切屏 + 5 次连击暂停后，场景树中仍只能有 1 个 PauseDialog")
	assert_equal(UILayers.get_effective_canvas_layer(main.board_view), UILayers.LAYER_SCREEN, "高频切屏打压后 BoardView 层级仍为 0")

	main.show_title_screen()
	await _wait_frames(3)
	var final_modal_layer := main.get_ui_layer(UILayers.LAYER_MODAL)
	assert_equal(final_modal_layer.get_child_count(), 1, "最终切回 TitleScreen 后 ModalLayer 仅保留新 TitleScreen 预挂载的隐藏 PlayerCountModal")
	if final_modal_layer.get_child_count() == 1:
		assert_equal(final_modal_layer.get_child(0), main.title_screen.player_count_modal, "ModalLayer 唯一子节点必须为 TitleScreen.player_count_modal")
		assert_false(main.title_screen.player_count_modal.visible, "TitleScreen.player_count_modal 必须保持隐藏")
	assert_equal((main.get_ui_layer(UILayers.LAYER_HANDOVER)).get_child_count(), 0, "最终切回主界面后 HandoverLayer 必须清零")
	assert_equal((main.get_ui_layer(UILayers.LAYER_TOOLTIP)).get_child_count(), 0, "最终切回主界面后 TooltipLayer 必须清零")

	await _unmount_and_free(main)
