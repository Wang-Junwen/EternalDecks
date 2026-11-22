# UI 交互增强与多汁手感专项自动化测试套件
# 验证：OPT-004 拖拽吸附、双色旋转、CardSlot 拖拽感知、StageCard 锁链自绘、TurnHandoverOverlay 与 PauseDialog
class_name TestUIInteractions
extends TestCase

func _init() -> void:
	super._init("UI 交互增强与自绘系统专项测试")

func run_tests() -> void:
	await test_number_card_drag_preview()
	await test_dual_color_rotation()
	await test_card_slot_drag_and_drop()
	await test_stage_card_unlocked_and_locked_presentation()
	await test_turn_handover_overlay_flow()
	await test_pause_dialog_signals()
	await test_drag_and_drop_flow_without_cancelling()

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

# 1. 测试 NumberCardView 拖拽生成幽灵预览
func test_number_card_drag_preview() -> void:
	print("  >>> 子测试: NumberCardView 拖拽数据与半透明幽灵预览")
	var card_scene: PackedScene = load("res://scenes/cards/NumberCardView.tscn")
	assert_true(card_scene != null, "NumberCardView.tscn 必须能够成功加载")
	
	var card_view: NumberCardView = card_scene.instantiate()
	await _mount_scene(card_view)
	card_view.setup(101, 7, CardDefinition.CardColor.RED, CardDefinition.CardColor.BLUE)
	
	# 触发拖拽数据生成
	var drag_data = card_view._get_drag_data(Vector2.ZERO)
	assert_true(drag_data is Dictionary, "拖拽数据必须返回 Dictionary")
	assert_equal(drag_data.get("type"), "card", "拖拽类型必须为 card")
	assert_equal(drag_data.get("card_id"), 101, "拖拽卡牌 ID 应匹配")
	assert_equal(drag_data.get("view"), card_view, "拖拽 view 应为自身")
	
	await _unmount_and_free(card_view)

# 2. 测试双色卡 180° 旋转物理微光与主副颜色互换
func test_dual_color_rotation() -> void:
	print("  >>> 子测试: 双色卡物理旋转与主副颜色对调")
	var card_scene: PackedScene = load("res://scenes/cards/NumberCardView.tscn")
	var card_view: NumberCardView = card_scene.instantiate()
	await _mount_scene(card_view)
	
	# 设置红蓝双色卡
	card_view.setup(102, 5, CardDefinition.CardColor.RED, CardDefinition.CardColor.BLUE)
	assert_true(card_view.secondary_color != CardDefinition.CardColor.NONE, "双色牌副色应有效")
	assert_equal(card_view.primary_color, CardDefinition.CardColor.RED, "初始主色应为 RED")
	assert_equal(card_view.secondary_color, CardDefinition.CardColor.BLUE, "初始副色应为 BLUE")
	
	# 执行第 1 次旋转 (非动画模式即刻生效)
	card_view.rotate_colors(false)
	assert_equal(card_view.primary_color, CardDefinition.CardColor.BLUE, "旋转后主色应对调为 BLUE")
	assert_equal(card_view.secondary_color, CardDefinition.CardColor.RED, "旋转后副色应对调为 RED")
	
	# 执行第 2 次旋转，复原
	card_view.rotate_colors(false)
	assert_equal(card_view.primary_color, CardDefinition.CardColor.RED, "再次旋转后主色应恢复为 RED")
	assert_equal(card_view.secondary_color, CardDefinition.CardColor.BLUE, "再次旋转后副色应恢复为 BLUE")
	
	# 单色牌旋转应保持不变
	card_view.setup(103, 3, CardDefinition.CardColor.YELLOW, CardDefinition.CardColor.NONE)
	assert_true(card_view.secondary_color == CardDefinition.CardColor.NONE, "单色牌副色应为 NONE")
	card_view.rotate_colors(false)
	assert_equal(card_view.primary_color, CardDefinition.CardColor.YELLOW, "单色牌旋转不应改变主色")
	
	await _unmount_and_free(card_view)

# 3. 测试 CardSlot 的拖拽感知与放置
func test_card_slot_drag_and_drop() -> void:
	print("  >>> 子测试: CardSlot 拖拽吸附感知与落牌回调")
	var slot_scene: PackedScene = load("res://scenes/components/CardSlot.tscn")
	assert_true(slot_scene != null, "CardSlot.tscn 必须能够成功加载")
	
	var slot: CardSlot = slot_scene.instantiate()
	await _mount_scene(slot)
	slot.setup(0, 1, false)
	
	# 1. 非规范拖拽数据被拦截
	assert_false(slot._can_drop_data(Vector2.ZERO, "invalid_data"), "非规范拖拽数据必须被拦截")
	
	# 2. 未标记为合法时，_can_drop_data 应拒斥
	var drag_data = {"type": "card", "card_id": 201, "view": null}
	slot.set_legal(false)
	assert_false(slot._can_drop_data(Vector2.ZERO, drag_data), "未激活合法光晕时插槽应拒斥拖放")
	
	# 3. 激活合法光晕后，_can_drop_data 应允许吸附
	slot.set_legal(true)
	assert_true(slot._can_drop_data(Vector2.ZERO, drag_data), "激活合法光晕后应允许吸附")
	
	# 4. 模拟落牌并验证 slot_clicked 回调
	var clicked_slots := []
	slot.slot_clicked.connect(func(r, s, is_r): clicked_slots.append([r, s, is_r]))
	slot._drop_data(Vector2.ZERO, drag_data)
	assert_equal(clicked_slots.size(), 1, "必须成功发射 1 次 slot_clicked 信号")
	assert_equal(clicked_slots[0], [0, 1, false], "槽位行/列与河流属性应完全匹配")
	
	await _unmount_and_free(slot)

# 4. 测试 StageCard 已解锁与封印锁链自绘
func test_stage_card_unlocked_and_locked_presentation() -> void:
	print("  >>> 子测试: StageCard 展台卡片解锁微光与暗金锁链封印自绘")
	var stage_card_scene: PackedScene = load("res://scenes/stages/StageCard.tscn")
	assert_true(stage_card_scene != null, "StageCard.tscn 必须能够成功加载")
	
	# 验证已解锁状态
	var card_unlocked: StageCard = stage_card_scene.instantiate()
	await _mount_scene(card_unlocked)
	card_unlocked.setup("STAGE_A", "自然之星", "Nature Star", 1, 4, true, 4, 12)
	assert_true(card_unlocked.is_unlocked, "Stage A 必须为已解锁状态")
	assert_true(card_unlocked.status_label.text.contains("已开放"), "已解锁状态文本应包含已开放")
	assert_true(card_unlocked.stats_label.text.contains("12"), "最佳记录应展示 12 回合")
	assert_false(card_unlocked.action_button.disabled, "已解锁卡片操作按钮必须可用")
	
	# 验证未解锁封印状态
	var card_locked: StageCard = stage_card_scene.instantiate()
	await _mount_scene(card_locked)
	card_locked.setup("STAGE_C", "烈焰深渊", "Flame Abyss", 4, 4, false, 0, 0)
	assert_false(card_locked.is_unlocked, "Stage C 初始应为未解锁封印状态")
	assert_true(card_locked.status_label.text.contains("封印"), "未解锁状态文本应展示封印")
	assert_true(card_locked.stats_label.text.contains("通关前置关卡"), "未解锁应提示通关前置")
	assert_true(card_locked.action_button.disabled, "未解锁卡片操作按钮必须禁用")
	
	await _unmount_and_free(card_unlocked)
	await _unmount_and_free(card_locked)

# 5. 测试 TurnHandoverOverlay 防窥隐私交接遮罩
func test_turn_handover_overlay_flow() -> void:
	print("  >>> 子测试: TurnHandoverOverlay 防窥隐私交接遮罩生命周期")
	var overlay_scene: PackedScene = load("res://scenes/ui/TurnHandoverOverlay.tscn")
	assert_true(overlay_scene != null, "TurnHandoverOverlay.tscn 必须能够成功加载")
	
	var overlay: TurnHandoverOverlay = overlay_scene.instantiate()
	await _mount_scene(overlay)
	assert_false(overlay.visible, "初始状态遮罩应为隐藏态")
	
	# 触发换人展示
	overlay.display_handover(1, "魔像 Beta")
	assert_true(overlay.visible, "调用 display_handover 后遮罩应立刻可见")
	assert_true(overlay.prompt_label.text.contains("魔像 Beta"), "提示文本必须包含接棒席位名称")
	
	# 测试点击交接与淡出
	var confirmed_holder := [-1]
	overlay.handover_confirmed.connect(func(seat): confirmed_holder[0] = seat)
	overlay._dismiss(false)
		
	assert_equal(confirmed_holder[0], 1, "交接确认信号必须成功发射并携带席位 ID")
	assert_false(overlay.visible, "交接完成后遮罩应恢复隐藏")
	
	await _unmount_and_free(overlay)

# 6. 测试 PauseDialog 暂停菜单生命周期与信号
func test_pause_dialog_signals() -> void:
	print("  >>> 子测试: PauseDialog 暂停菜单信号流")
	var pause_scene: PackedScene = load("res://scenes/ui/PauseDialog.tscn")
	assert_true(pause_scene != null, "PauseDialog.tscn 必须能够成功加载")
	
	var pause_dlg: PauseDialog = pause_scene.instantiate()
	await _mount_scene(pause_dlg)
	assert_false(pause_dlg.visible, "初始暂停菜单应为隐藏")
	
	pause_dlg.open_dialog()
	assert_true(pause_dlg.visible, "open_dialog 后暂停菜单应为可见")
	
	var flags := {"resume": false, "restart": false, "return": false}
	pause_dlg.resume_requested.connect(func(): flags["resume"] = true)
	pause_dlg.restart_requested.connect(func(): flags["restart"] = true)
	pause_dlg.return_to_stage_select_requested.connect(func(): flags["return"] = true)
	
	pause_dlg.resume()
	assert_true(flags["resume"], "必须发射 resume_requested 信号")
	assert_false(pause_dlg.visible, "继续后菜单应自动隐藏")
	
	pause_dlg.open_dialog()
	pause_dlg.restart()
	assert_true(flags["restart"], "必须发射 restart_requested 信号")
	assert_false(pause_dlg.visible, "重开后菜单应自动隐藏")
	
	pause_dlg.open_dialog()
	pause_dlg.return_to_stage_select()
	assert_true(flags["return"], "必须发射 return_to_stage_select_requested 信号")
	assert_false(pause_dlg.visible, "返回选关后菜单应自动隐藏")
	
	await _unmount_and_free(pause_dlg)

# 7. 测试 BUG-006: 拖拽出牌全流程与防自我冲刷取消
func test_drag_and_drop_flow_without_cancelling() -> void:
	print("  >>> 子测试: 【BUG-006】卡牌拖拽落位判定与状态机防自我冲刷")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var p0 := engine.get_state().get_player(0)
	assert_true(p0.get_hand_size() > 0, "玩家 0 应拥有手牌")
	var card_id := p0.hand[0]

	# 从 board.hand_card_nodes 中获取当前席位的手牌视图
	var target_card_view: NumberCardView = board.hand_card_nodes.get(card_id) as NumberCardView
	assert_not_null(target_card_view, "手牌容器中必须能找到卡牌视图")

	# 1. 模拟鼠标在卡牌上按下触发 _on_gui_input
	var press_event := InputEventMouseButton.new()
	press_event.button_index = MOUSE_BUTTON_LEFT
	press_event.pressed = true
	target_card_view._on_gui_input(press_event)

	assert_equal(board.state_machine.current_state, InputStateMachine.State.PLAY_MODE, "点击手牌后状态机应进入 PLAY_MODE")
	assert_equal(board.state_machine.selected_hand_card_id, card_id, "选中手牌 ID 应匹配")

	# 2. 模拟发起拖拽，调用 _get_drag_data()
	var drag_data = target_card_view._get_drag_data(Vector2.ZERO)
	assert_not_null(drag_data, "拖拽数据不应为空")
	
	# BUG-006 核心断言：拖拽启动后，状态机绝不可被第 2 次点击冲刷回 IDLE，必须严格保持 PLAY_MODE！
	assert_equal(board.state_machine.current_state, InputStateMachine.State.PLAY_MODE, "BUG-006: 发起拖拽后状态机必须严格维持在 PLAY_MODE")
	assert_equal(board.state_machine.selected_hand_card_id, card_id, "BUG-006: 选中手牌必须保持有效")

	# 3. 寻找一个合法槽位，验证 _can_drop_data 为 true
	var found_legal_slot: CardSlot = null
	for r in range(FieldState.ROWS_COUNT):
		for slot in board.field_slot_nodes[r]:
			if slot.is_legal:
				found_legal_slot = slot
				break
		if found_legal_slot != null:
			break
			
	assert_not_null(found_legal_slot, "在 PLAY_MODE 下必须存在至少一个高亮合法槽位")
	assert_true(found_legal_slot._can_drop_data(Vector2.ZERO, drag_data), "BUG-006: 合法槽位的 _can_drop_data 必须返回 true，允许吸附")

	# 4. 模拟在合法槽位上释放落位
	var slot_clicked_fired := [false]
	found_legal_slot.slot_clicked.connect(func(_r, _s, _is_r): slot_clicked_fired[0] = true)
	found_legal_slot._drop_data(Vector2.ZERO, drag_data)
	assert_true(slot_clicked_fired[0], "BUG-006: 松手后必须成功触发 slot_clicked 信号完成出牌")

	await _unmount_and_free(board)
