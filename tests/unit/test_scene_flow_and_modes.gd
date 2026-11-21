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
	print("  >>> 子测试: UI 界面实例化完整性")
	
	# 1. 标题界面
	var title_scene = load("res://scenes/title/TitleScreen.tscn").instantiate()
	assert_not_null(title_scene, "TitleScreen 必须能正常实例化")
	assert_not_null(title_scene.get_node("VBoxContainer/SoloButton"), "必须包含单人模式按钮")
	assert_not_null(title_scene.get_node("VBoxContainer/PassPlayButton"), "必须包含本地多人按钮")
	title_scene.queue_free()
	
	# 2. 选关大地图
	var select_scene = load("res://scenes/stages/StageSelectScreen.tscn").instantiate()
	assert_not_null(select_scene, "StageSelectScreen 必须能正常实例化")
	assert_not_null(select_scene.get_node("BriefingPanel/VBoxContainer/StartButton"), "必须包含出征按钮")
	select_scene.queue_free()
	
	# 3. 暂停菜单
	var pause_scene = load("res://scenes/ui/PauseDialog.tscn").instantiate()
	assert_not_null(pause_scene, "PauseDialog 必须能正常实例化")
	assert_false(pause_scene.visible, "暂停菜单初始应为隐藏状态")
	pause_scene.queue_free()
	
	# 4. 换人遮罩
	var handover_scene = load("res://scenes/ui/TurnHandoverOverlay.tscn").instantiate()
	assert_not_null(handover_scene, "TurnHandoverOverlay 必须能正常实例化")
	assert_false(handover_scene.visible, "换人遮罩初始应为隐藏状态")
	handover_scene.display_handover(2)
	assert_true(handover_scene.visible, "display_handover 后遮罩应立即可见")
	handover_scene.queue_free()
