# 场景流转系统与游戏模式解耦测试套件
# 验证 SceneRouter 存档、关卡解锁、SoloGolem 与 Pass-and-Play 控制器
class_name TestSceneFlowAndModes
extends TestCase

const SceneRouter = preload("res://scripts/core/SceneRouter.gd")
const SoloGolemController = preload("res://scripts/interaction/SoloGolemController.gd")
const PassAndPlayController = preload("res://scripts/interaction/PassAndPlayController.gd")

func _init() -> void:
	super._init("场景流转与模式解耦测试")

func run_tests() -> void:
	test_scene_router_save_and_unlock()
	test_solo_golem_insight_draw()
	test_pass_and_play_handover_flow()
	test_ui_dialogs_instantiation()
	await test_main_e2e_real_scene_tree_flow()

func test_scene_router_save_and_unlock() -> void:
	print("  >>> 子测试: SceneRouter 存档与战役关卡解锁")
	
	var router = SceneRouter.new()
	router.reset_save_data() # 保证初始干净环境
	assert_true(router.is_stage_unlocked("STAGE_A"), "Stage A 默认必须处于解锁开放状态")
	assert_false(router.is_stage_unlocked("STAGE_B"), "Stage B 初始必须处于锁链封印状态")
	assert_false(router.is_stage_unlocked("STAGE_C"), "Stage C 初始必须处于锁链封印状态")
	
	# 模拟 Stage A 达成 4 星通关，用时 16 回合
	var unlocked_signals: Array[String] = []
	router.stage_unlocked.connect(func(stage_id: String): unlocked_signals.append(stage_id))
	
	router.record_stage_victory("STAGE_A", 4, 16)
	
	assert_true(router.is_stage_unlocked("STAGE_B"), "通关 Stage A 后，Stage B 必须自动解锁")
	assert_equal(unlocked_signals.size(), 1, "必须发射 1 次关卡解锁信号")
	assert_equal(unlocked_signals[0], "STAGE_B", "解锁的关卡 ID 应为 STAGE_B")
	assert_equal(router.save_data["stage_stars"]["STAGE_A"], 4, "Stage A 记录星数应为 4")
	assert_equal(router.save_data["best_turns"]["STAGE_A"], 16, "Stage A 记录最佳回合应为 16")
	
	# 支持随时重复游玩已解锁关卡
	assert_true(router.select_stage("STAGE_A"), "已解锁的 Stage A 必须支持随时重新选择出征")
	assert_true(router.select_stage("STAGE_B"), "已解锁的 Stage B 必须支持选择出征")
	assert_false(router.select_stage("STAGE_C"), "尚未解锁的 Stage C 禁止选择出征")

func test_solo_golem_insight_draw() -> void:
	print("  >>> 子测试: SoloGolemController 沟通圆片免费抽牌")
	
	var engine = GameEngine.new()
	var _st = engine.initialize_stage_a(12345)
	
	var controller = SoloGolemController.new()
	controller.setup(0, engine)
	
	assert_equal(controller.remaining_insight_tokens, 2, "魔像初始应拥有 2 枚洞察沟通圆片")
	
	var player = engine.game_state.get_player(0)
	var initial_hand_size = player.get_hand_size()
	var initial_deck_size = player.draw_pile.size()
	
	# 使用第 1 次洞察抽牌
	var ok1 = controller.use_insight_token()
	assert_true(ok1, "第 1 次使用沟通圆片免费抽牌应成功")
	assert_equal(controller.remaining_insight_tokens, 1, "剩余洞察圆片数应为 1")
	assert_equal(player.get_hand_size(), initial_hand_size + 1, "手牌数应增加 1 张")
	assert_equal(player.draw_pile.size(), initial_deck_size - 1, "个人牌库应扣除 1 张")
	
	# 使用第 2 次洞察抽牌
	var ok2 = controller.use_insight_token()
	assert_true(ok2, "第 2 次使用沟通圆片免费抽牌应成功")
	assert_equal(controller.remaining_insight_tokens, 0, "剩余洞察圆片数应为 0")
	
	# 第 3 次使用应被拦截
	var ok3 = controller.use_insight_token()
	assert_false(ok3, "洞察圆片耗尽后再次抽牌应失败被拦截")

func test_pass_and_play_handover_flow() -> void:
	print("  >>> 子测试: PassAndPlayController 隐私交接与传牌暗置")
	
	var engine = GameEngine.new()
	var _st = engine.initialize_stage_a(12345)
	
	var controller = PassAndPlayController.new()
	controller.setup(1, engine)
	
	# 接收队友传递的暗置手牌
	controller.receive_face_down_card(101)
	assert_equal(controller.pending_incoming_cards.size(), 1, "接收的暗置卡牌应暂存于待查验队列中")
	
	# 启动新回合交接
	var started_box: Array[bool] = [false]
	controller.privacy_handover_started.connect(func(_seat): started_box[0] = true)
	controller.notify_turn_started({})
	
	assert_true(controller.is_privacy_locked, "换人开始时控制器必须处于防窥锁定态")
	assert_true(started_box[0], "必须触发换人开始信号")
	
	# 锁定态下提交行动应被拦截
	var dummy_cmd = PlayCardCommand.new(1, 0, 0, 0)
	assert_false(controller.submit_action(dummy_cmd), "防窥锁定态下提交行动必须被安全拦截")
	
	# 玩家确认接管设备就位
	var completed_box: Array[bool] = [false]
	controller.privacy_handover_completed.connect(func(_seat): completed_box[0] = true)
	controller.confirm_handover_ready()
	
	assert_false(controller.is_privacy_locked, "接管设备后防窥锁定必须解除")
	assert_true(completed_box[0], "必须触发换人完成信号")
	assert_true(controller.pending_incoming_cards.is_empty(), "待查验暗置牌队列已清空并揭示入正式手牌")

func test_ui_dialogs_instantiation() -> void:
	print("  >>> 子测试: UI 界面进树挂载与生命周期真实测试")
	
	var tree := Engine.get_main_loop() as SceneTree
	assert_not_null(tree, "全局 SceneTree 必须有效存在")
	if tree == null or tree.root == null:
		return
	
	# 1. 标题界面挂载进树并驱动 process_frame
	var title_scene = load("res://scenes/title/TitleScreen.tscn").instantiate()
	assert_not_null(title_scene, "TitleScreen 必须能正常实例化")
	tree.root.add_child(title_scene)
	await tree.process_frame
	assert_not_null(title_scene.get_node("VBoxContainer/SoloButton"), "必须包含单人模式按钮")
	assert_not_null(title_scene.get_node("VBoxContainer/PassPlayButton"), "必须包含本地多人按钮")
	tree.root.remove_child(title_scene)
	title_scene.free()
	await tree.process_frame
	
	# 2. 选关大地图挂载进树并驱动 process_frame
	var select_scene = load("res://scenes/stages/StageSelectScreen.tscn").instantiate()
	assert_not_null(select_scene, "StageSelectScreen 必须能正常实例化")
	tree.root.add_child(select_scene)
	await tree.process_frame
	assert_not_null(select_scene.get_node("BriefingPanel/VBoxContainer/StartButton"), "必须包含出征按钮")
	tree.root.remove_child(select_scene)
	select_scene.free()
	await tree.process_frame
	
	# 3. 暂停菜单挂载进树并驱动 process_frame
	var pause_scene = load("res://scenes/ui/PauseDialog.tscn").instantiate()
	assert_not_null(pause_scene, "PauseDialog 必须能正常实例化")
	tree.root.add_child(pause_scene)
	await tree.process_frame
	assert_false(pause_scene.visible, "暂停菜单初始应为隐藏状态")
	tree.root.remove_child(pause_scene)
	pause_scene.free()
	await tree.process_frame
	
	# 4. 换人遮罩挂载进树并驱动 process_frame
	var handover_scene = load("res://scenes/ui/TurnHandoverOverlay.tscn").instantiate()
	assert_not_null(handover_scene, "TurnHandoverOverlay 必须能正常实例化")
	tree.root.add_child(handover_scene)
	await tree.process_frame
	assert_false(handover_scene.visible, "换人遮罩初始应为隐藏状态")
	handover_scene.display_handover(2)
	assert_true(handover_scene.visible, "display_handover 后遮罩应立即可见")
	tree.root.remove_child(handover_scene)
	handover_scene.free()
	await tree.process_frame

## BUG-002 & BUG-003 端到端真实进树测试 (挂载入全局场景树驱动 process_frame)
func test_main_e2e_real_scene_tree_flow() -> void:
	print("  >>> 子测试: Main.tscn 真实场景树挂载与完整流转 E2E 测试")
	
	var tree := Engine.get_main_loop() as SceneTree
	assert_not_null(tree, "全局 SceneTree 必须有效存在")
	if tree == null or tree.root == null:
		return
		
	var main_res := load("res://scenes/main/Main.tscn") as PackedScene
	assert_not_null(main_res, "Main.tscn 必须能够成功 load")
	
	var main_node = main_res.instantiate()
	assert_not_null(main_node, "Main.tscn 必须能够成功 instantiate")
	
	# 挂载进全局树，触发完整生命周期
	tree.root.add_child(main_node)
	await tree.process_frame
	await tree.process_frame
	
	# 1. 验证标题界面正常进树加载
	var title_screen = main_node.get("title_screen")
	assert_not_null(title_screen, "Main 进入场景树后必须成功初始化 TitleScreen")
	var solo_btn: Button = title_screen.get_node_or_null("VBoxContainer/SoloButton") as Button
	var handbook_btn: Button = title_screen.get_node_or_null("VBoxContainer/HandbookButton") as Button
	assert_not_null(solo_btn, "TitleScreen 必须存在 SoloButton")
	assert_not_null(handbook_btn, "TitleScreen 必须存在 HandbookButton")
	
	# 2. 模拟点击【📖 诸神图鉴与规则手册】按钮 (BUG-003 端到端闭环验证)
	handbook_btn.pressed.emit()
	await tree.process_frame
	var handbook_dialog = main_node.get("rule_handbook_dialog")
	assert_not_null(handbook_dialog, "点击图鉴按钮后 Main 必须创建 RuleHandbookDialog 实例")
	assert_true(handbook_dialog.visible, "RuleHandbookDialog 弹窗必须处于可见展示态")
	
	# 模拟点击图鉴右上角关闭按钮
	var close_btn: Button = handbook_dialog.get_node_or_null("Panel/MarginContainer/VBoxContainer/Header/CloseButton") as Button
	assert_not_null(close_btn, "RuleHandbookDialog 必须包含 CloseButton")
	close_btn.pressed.emit()
	await tree.process_frame
	assert_false(handbook_dialog.visible, "点击关闭后 RuleHandbookDialog 必须恢复隐藏态")
	
	# 3. 模拟点击【🔮 单人探索 (魔像崛起)】按钮 (BUG-002 端到端闭环验证: 触发 StageSelectScreen._ready() & _build_stage_cards())
	solo_btn.pressed.emit()
	await tree.process_frame
	await tree.process_frame
	
	var stage_select_screen = main_node.get("stage_select_screen")
	assert_not_null(stage_select_screen, "点击单人模式后必须成功流转至 StageSelectScreen")
	var stage_container: HBoxContainer = stage_select_screen.stage_container
	assert_not_null(stage_container, "StageSelectScreen 必须存在 stage_container")
	assert_equal(stage_container.get_child_count(), 4, "战役大地图必须成功渲染 4 张关卡卡片 (彻底排除 theme_override 运行时崩溃)")
	
	# 4. 模拟点击选关界面出征按钮，验证完整载入对局 BoardView
	var start_btn: Button = stage_select_screen.start_btn
	assert_not_null(start_btn, "StageSelectScreen 必须存在 start_btn")
	assert_false(start_btn.disabled, "Stage A 初始开放状态下出征按钮必须为可点击态")
	
	start_btn.pressed.emit()
	await tree.process_frame
	await tree.process_frame
	
	var board_view = main_node.get("board_view")
	var game_engine = main_node.get("engine")
	assert_not_null(board_view, "点击出征后必须成功载入 BoardView 桌面")
	assert_not_null(game_engine, "核心纯逻辑 GameEngine 必须完成初始化")
	assert_equal(game_engine.get_state().resources.star_count, 0, "对局初始星星数应为 0")
	
	# 清理节点，防止内存泄露
	main_node.queue_free()
	await tree.process_frame

