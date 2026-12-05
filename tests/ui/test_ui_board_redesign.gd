# 桌面 16:9 实物桌布 5 大分区重构与多人选择弹窗专项测试套件
# 验证：OPT-010 五大分区对齐、BUG-004 前端多人人数选择、单人 3 魔像全平铺及洞察沟通免费抓牌
class_name TestUIBoardRedesign
extends TestCase

func _init() -> void:
	super._init("桌面实物桌布 5 大分区与多人选择重构专项测试")

func run_tests() -> void:
	await test_player_count_modal()
	await test_revival_area_view()
	await test_jewel_workshop_and_recipes()
	await test_solo_golems_tray_and_insight_command()
	await test_multiplayer_board_presentation()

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

# 1. 验证多人模式人数选择弹窗 (PlayerCountModal)
func test_player_count_modal() -> void:
	print("  >>> 子测试: PlayerCountModal 多人人数选择弹窗与战术卡片")
	var modal_scene: PackedScene = load("res://scenes/ui/PlayerCountModal.tscn")
	assert_true(modal_scene != null, "PlayerCountModal.tscn 必须能够成功加载")
	
	var modal: PlayerCountModal = modal_scene.instantiate()
	await _mount_scene(modal)
	
	var selected_holder := [-1]
	var cancel_called := [false]
	modal.player_count_selected.connect(func(cnt: int): selected_holder[0] = cnt)
	modal.cancelled.connect(func(): cancel_called[0] = true)
	
	# 打开弹窗
	modal.open_modal()
	assert_true(modal.visible, "打开弹窗后 modal 应处于可见态")
	
	# 验证 2人局按钮
	var btn_2p: Button = modal.get_node_or_null("ModalPanel/Margin/VBox/CardsHBox/Card2P/BtnSelect2P")
	assert_true(btn_2p != null, "2人局选择按钮必须存在")
	btn_2p.emit_signal("pressed")
	assert_equal(selected_holder[0], 2, "点击 2P 按钮应发射 2 人信号")
	assert_false(modal.visible, "选定后弹窗应自动关闭")
	
	# 再次打开并验证 3人局
	modal.open_modal()
	var btn_3p: Button = modal.get_node_or_null("ModalPanel/Margin/VBox/CardsHBox/Card3P/BtnSelect3P")
	assert_true(btn_3p != null, "3人局选择按钮必须存在")
	btn_3p.emit_signal("pressed")
	assert_equal(selected_holder[0], 3, "点击 3P 按钮应发射 3 人信号")
	
	# 再次打开并验证 4人局
	modal.open_modal()
	var btn_4p: Button = modal.get_node_or_null("ModalPanel/Margin/VBox/CardsHBox/Card4P/BtnSelect4P")
	assert_true(btn_4p != null, "4人局选择按钮必须存在")
	btn_4p.emit_signal("pressed")
	assert_equal(selected_holder[0], 4, "点击 4P 按钮应发射 4 人信号")
	
	# 验证取消按钮
	modal.open_modal()
	var btn_cancel: Button = modal.get_node_or_null("ModalPanel/Margin/VBox/BtnCancel")
	assert_true(btn_cancel != null, "取消按钮必须存在")
	btn_cancel.emit_signal("pressed")
	assert_true(cancel_called[0], "点击取消按钮应发射 cancelled 信号")
	assert_false(modal.visible, "取消后弹窗应自动关闭")
	
	await _unmount_and_free(modal)

# 2. 验证顶部复苏恢复区 (RevivalAreaView)
func test_revival_area_view() -> void:
	print("  >>> 子测试: RevivalAreaView 顶部 9 神座槽位与诅咒/解咒微光联动")
	var revival_scene: PackedScene = load("res://scenes/board/RevivalAreaView.tscn")
	assert_true(revival_scene != null, "RevivalAreaView.tscn 必须能够成功加载")
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var revival_view: RevivalAreaView = revival_scene.instantiate()
	await _mount_scene(revival_view)
	revival_view.setup(engine)
	
	assert_equal(revival_view.slot_panels.size(), 9, "复苏区必须排布 9 个神座槽位")
	assert_true(revival_view.shrine_count_label.text.contains("0/9"), "初始入驻神座数应为 0/9")
	
	# 监听解咒请求信号
	var appease_holder := [&""]
	revival_view.curse_appease_requested.connect(func(eid: StringName): appease_holder[0] = eid)
	
	# 模拟凤凰永恒者被唤醒并入驻神殿神座
	var st := engine.get_state()
	st.eternals[&"ET_PHOENIX"].status = EternalState.Status.AWAKENED
	st.revival_shrine.append(&"ET_PHOENIX")
	revival_view.refresh_view()
	assert_true(revival_view.shrine_count_label.text.contains("神座入驻: 1/9"), "1位永恒者入驻后计数应为 1/9")
	
	# 模拟供奉净化凤凰
	st.eternals[&"ET_PHOENIX"].status = EternalState.Status.PURIFIED
	revival_view.refresh_view()
	assert_true(revival_view.shrine_count_label.text.contains("已净化: 1/9"), "1位永恒者净化后计数应为 1/9")
	
	await _unmount_and_free(revival_view)

# 3. 验证左侧宝石工坊 (Jewel Workshop) 与配方
func test_jewel_workshop_and_recipes() -> void:
	print("  >>> 子测试: 左侧宝石工坊储备代币与 8 大配方")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	# 单人魔像模式: 6 颗宝石
	engine.initialize_stage_a(StageRunConfig.create_solo_golems())
	board.setup(engine)
	
	assert_equal(board.jewel_token_nodes.size(), 8, "宝石工坊托盘应建立标准 8 颗八面体代币槽位")
	assert_true(board.jewel_count_label.text.contains("6/8"), "单人魔像模式初始储备应显示 6/8 宝石")
	
	# 验证配方 8 (1・5・9 奇迹合成) 按钮存在并可切入
	assert_true(board.btn_recipe_159 != null, "配方 8 奇迹合成按钮必须存在")
	board.btn_recipe_159.emit_signal("pressed")
	assert_equal(board.state_machine.selected_recipe, RuleEngine.RECIPE_8, "点击配方 8 按钮后状态机配方应切换为 RECIPE_8")
	
	await _unmount_and_free(board)

# 4. 验证单人 3 魔像全平铺与洞察沟通免费抓牌
func test_solo_golems_tray_and_insight_command() -> void:
	print("  >>> 子测试: 单人 3 台魔像全平铺与免费抓牌技能")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems())
	board.setup(engine)
	
	assert_true(board.solo_golems_tray.visible, "单人模式下 SoloGolemsTray 必须处于可见展示态")
	assert_false(board.center_hand_area.visible, "单人模式下 CenterHandArea 必须隐藏")
	assert_equal(board.solo_golems_tray.get_child_count(), 3, "平铺托盘中必须包含 3 台魔像的独立面板")
	
	# 验证主魔像 Golem A 初始有 3 张手牌，次魔像 B/C 各 2 张
	var st := engine.get_state()
	var golem_a := st.get_player(0)
	var golem_b := st.get_player(1)
	assert_equal(golem_a.hand.size(), 3, "主魔像 Golem A 初始手牌应为 3 张")
	assert_equal(golem_b.hand.size(), 2, "次魔像 Golem B 初始手牌应为 2 张")
	assert_equal(golem_a.insight_tokens, 2, "主魔像初始洞察圆片应为 2 枚")
	
	# 执行 Golem A 免费抓牌技能
	var initial_hand_count: int = golem_a.hand.size()
	board._on_use_insight_pressed(0)
	
	assert_equal(golem_a.insight_tokens, 1, "使用免费抓牌后洞察圆片应扣减为 1 枚")
	assert_equal(golem_a.hand.size(), initial_hand_count + 1, "使用免费抓牌后手牌数应增加 1 张")
	assert_equal(st.current_seat_id, 0, "免费抓牌属于非行动沟通，不应轮转席位")
	
	await _unmount_and_free(board)

# 5. 验证多人模式下桌面手牌呈现
func test_multiplayer_board_presentation() -> void:
	print("  >>> 子测试: 多人模式下桌面手牌与席位面板呈现")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	# 初始化 4 人局合作
	var config_4p := StageRunConfig.create_multiplayer(4)
	engine.initialize_stage_a(config_4p)
	board.setup(engine)
	
	assert_false(board.solo_golems_tray.visible, "多人模式下 SoloGolemsTray 必须隐藏")
	assert_true(board.center_hand_area.visible, "多人模式下 CenterHandArea 必须可见展示当前行动手牌")
	assert_true(board.left_seats_container.visible, "多人模式下左侧滚轮席位容器必须可见")
	assert_false(board.right_seats_container.visible, "多人模式下右侧席位容器必须隐藏（席位统一归置左侧滚轮）")
	assert_equal(board.jewel_token_nodes.size(), 8, "4人局工坊储备宝石上限应为 8 颗")
	
	await _unmount_and_free(board)
