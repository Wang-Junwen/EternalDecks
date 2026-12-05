# 【任务 #77】河流区 5 槽位与 R 牌错位叠放展示防回归专项测试
# 验证河流区严格 5 插槽、Slot 4 作为 R 牌奖励专用错位叠放展示槽、溢流清空与扣减刷新
extends "res://tests/framework/test_case.gd"

const BoardViewPrefab = preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super("【任务 #77】河流区 5 槽位与 R 牌错位叠放展示专项测试")

func run_tests() -> void:
	await test_river_slot_count_and_special_slot()
	await test_rare_cards_stacking_in_slot_4()
	await test_rare_cards_decrement_and_game_over_card()
	await test_river_slots_0_to_3_normal_flow()
	await test_card_slot_component_stacking_offsets()
	await test_rare_slot_hover_fan_out_and_no_slot_border_glow()
	await test_kraken_river_selection_highlight_and_toggle_cancel()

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

func _create_test_board() -> Dictionary:
	var board = BoardViewPrefab.instantiate()
	await _mount_scene(board)
	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 42)
	board.setup(engine)
	return {"board": board, "engine": engine}

# ------------------------------------------------------------------------------
# 1. 验证河流插槽数量严格为 6 个，Slot 5 为特殊展示槽
# ------------------------------------------------------------------------------
func test_river_slot_count_and_special_slot() -> void:
	print("  >>> 子测试 1: 河流插槽数量严格为 6 个 (5+1 架构) 与 Slot 5 专用奖励展台属性")
	var fixture = await _create_test_board()
	var board = fixture["board"]

	# 断言河流插槽数严格为 6
	assert_equal(board.river_slot_nodes.size(), 6, "河流插槽数必须严格为 6 个 (Slot 0~4 为普通河流槽，Slot 5 为 R 牌奖励专用展台)")

	# 验证 Slot 0 ~ 4 为普通槽
	for i in range(5):
		var slot: CardSlot = board.river_slot_nodes[i]
		assert_false(slot.is_special_reward_slot, "Slot %d 应为普通河流卡槽" % i)

	# 验证 Slot 5 为特殊奖励展示槽
	var rare_slot: CardSlot = board.river_slot_nodes[5]
	assert_true(rare_slot.is_special_reward_slot, "Slot 5 必须标记为特殊展示槽 (is_special_reward_slot)")
	assert_false(rare_slot.is_legal, "Slot 5 严禁标记为合法可出牌槽位")
	assert_equal(rare_slot.mouse_filter, Control.MOUSE_FILTER_STOP, "Slot 5 必须设置为 MOUSE_FILTER_STOP 以捕获悬浮扇形交互并拦截底层点击")
	assert_true(rare_slot._get_drag_data(Vector2.ZERO) == null, "Slot 5 坚决禁止发起任何拖拽行为")

	# 验证 Slot 5 拒斥普通玩家落牌拖拽
	var drop_allowed: bool = rare_slot._can_drop_data(Vector2.ZERO, {"type": "card", "card_id": 101})
	assert_false(drop_allowed, "Slot 5 必须拒斥普通出牌拖拽吸附 (_can_drop_data 必须返回 false)")

	# 验证即便外部请求置 legal，Slot 5 依然被防御锁定为 false
	rare_slot.set_legal(true)
	assert_false(rare_slot.is_legal, "Slot 5 调用 set_legal(true) 后仍必须保持 is_legal == false")

	# 验证 Header 标签
	if board.river_count_label:
		assert_true(board.river_count_label.text.contains("5"), "河流容量标签应展示上限 5")
		assert_true(board.river_count_label.text.contains("容量:"), "河流容量标签应展示 '容量:' 前缀")

	await _unmount_and_free(board)

# ------------------------------------------------------------------------------
# 2. 验证 Slot 5 错位叠放展示 3 张 R 牌
# ------------------------------------------------------------------------------
func test_rare_cards_stacking_in_slot_4() -> void:
	print("  >>> 子测试 2: Slot 5 错位叠放展示 3 张 R 牌与视觉阶梯偏移")
	var fixture = await _create_test_board()
	var board = fixture["board"]
	var engine = fixture["engine"]
	var state: GameState = engine.get_state()

	# 初始普通模式下 river_rare_deck 有 3 张 R 牌 + 1 张底牌
	board.refresh_all()
	var rare_slot: CardSlot = board.river_slot_nodes[5]

	# 验证 Slot 5 中叠放的卡牌数量为 3
	assert_equal(rare_slot.stacked_card_views.size(), 3, "Slot 5 必须错位叠放展示 3 张 R 牌")
	assert_true(rare_slot.is_occupied(), "Slot 5 在叠放卡牌时应被判定为 is_occupied == true")

	# 验证卡牌错位偏移步长 Vector2(8, -4)
	var card_0: Control = rare_slot.stacked_card_views[0]
	var card_1: Control = rare_slot.stacked_card_views[1]
	var card_2: Control = rare_slot.stacked_card_views[2]

	var delta_0_1 := card_1.position - card_0.position
	var delta_1_2 := card_2.position - card_1.position

	assert_equal(delta_0_1, Vector2(8, -4), "卡牌 1 相对卡牌 0 偏移必须为 Vector2(8, -4)")
	assert_equal(delta_1_2, Vector2(8, -4), "卡牌 2 相对卡牌 1 偏移必须为 Vector2(8, -4)")

	# 验证层叠渲染顺序：依赖子节点顺序递增，同时保持 z_index == 0 防止穿透全局遮罩
	assert_equal(card_0.z_index, 0, "卡牌 0 的 z_index 应保持为 0")
	assert_equal(card_1.z_index, 0, "卡牌 1 的 z_index 应保持为 0")
	assert_equal(card_2.z_index, 0, "卡牌 2 的 z_index 应保持为 0")
	assert_true(card_1.get_index() > card_0.get_index(), "卡牌 1 的子节点顺序应高于卡牌 0")
	assert_true(card_2.get_index() > card_1.get_index(), "卡牌 2 的子节点顺序应高于卡牌 1")

	# 验证 R 牌属性正确渲染 (is_rare_wild 为 true)
	if card_0.get("is_rare_wild") != null:
		assert_true(card_0.get("is_rare_wild"), "叠放的卡牌应正确识别为万能神鹿 R 牌 (is_rare_wild)")

	await _unmount_and_free(board)

# ------------------------------------------------------------------------------
# 3. 验证河流抽走 R 牌后 Slot 5 叠放数量实时减少与底牌展示
# ------------------------------------------------------------------------------
func test_rare_cards_decrement_and_game_over_card() -> void:
	print("  >>> 子测试 3: 抽走 R 牌后 Slot 5 数量实时减少与底牌终局展示")
	var fixture = await _create_test_board()
	var board = fixture["board"]
	var engine = fixture["engine"]
	var state: GameState = engine.get_state()
	var rare_slot: CardSlot = board.river_slot_nodes[5]

	# 1. 抽走 1 张 R 牌 (剩余 2 张 R 牌 + 1 底牌)
	state.river_rare_deck.pop_front()
	board.refresh_all()
	assert_equal(rare_slot.stacked_card_views.size(), 2, "抽走 1 张 R 牌后 Slot 5 叠放数量应实时减少为 2 张")
	var d := rare_slot.stacked_card_views[1].position - rare_slot.stacked_card_views[0].position
	assert_equal(d, Vector2(8, -4), "2 张牌时阶梯偏移依然保持 Vector2(8, -4)")

	# 2. 再抽走 1 张 R 牌 (剩余 1 张 R 牌 + 1 底牌)
	state.river_rare_deck.pop_front()
	board.refresh_all()
	assert_equal(rare_slot.stacked_card_views.size(), 1, "再抽走 1 张 R 牌后 Slot 5 叠放数量应实时减少为 1 张")

	# 3. 抽走最后 1 张 R 牌 (仅剩 1 张底层游戏结束牌)
	state.river_rare_deck.pop_front()
	board.refresh_all()
	assert_equal(rare_slot.stacked_card_views.size(), 0, "全部 3 张 R 牌取光后叠放视图应清空")
	assert_true(rare_slot.guide_label.text.contains("底牌"), "R 牌取完后导向文字必须提示暴露底牌")

	# 4. 底层牌也被抽完 (牌池彻底为空)
	state.river_rare_deck.clear()
	board.refresh_all()
	assert_equal(rare_slot.stacked_card_views.size(), 0, "彻底清空后叠放卡牌为 0")
	assert_true(rare_slot.guide_label.text.contains("取尽") or rare_slot.guide_label.text.contains("空"), "彻底清空后提示已取尽")

	await _unmount_and_free(board)

# ------------------------------------------------------------------------------
# 4. 验证 Slot 0 ~ 4 正常展示打入的普通河流卡
# ------------------------------------------------------------------------------
func test_river_slots_0_to_3_normal_flow() -> void:
	print("  >>> 子测试 4: Slot 0~4 普通河流卡入河展示与容量更新")
	var fixture = await _create_test_board()
	var board = fixture["board"]
	var engine = fixture["engine"]
	var state: GameState = engine.get_state()

	# 初始河流为空
	state.river_cards.clear()
	board.refresh_all()
	for i in range(5):
		assert_false(board.river_slot_nodes[i].is_occupied(), "初始 Slot %d 必须为空" % i)

	# 创建测试卡牌加入河流
	var def1: CardDefinition = CardDefinition.new()
	def1.card_id = &"TEST_CARD_RIVER_1"
	def1.primary_color = CardDefinition.CardColor.RED
	def1.number_value = 2
	var inst1: CardInstance = state.create_card_instance(def1, -1)
	state.river_cards.append(inst1.instance_id)

	board.refresh_all()
	assert_true(board.river_slot_nodes[0].is_occupied(), "Slot 0 必须已容纳打入的卡牌")
	assert_equal(board.river_slot_nodes[0].current_card_id, inst1.instance_id, "Slot 0 容纳的卡牌 ID 必须匹配")
	assert_false(board.river_slot_nodes[1].is_occupied(), "Slot 1 必须仍保持为空")

	# 验证 Header 标签展示
	if board.river_count_label:
		assert_true(board.river_count_label.text.contains("1 / 5"), "打入 1 张牌后 Header 应显示 1 / 5")

	# 加入第 2, 3, 4, 5 张卡牌
	for n in range(2, 6):
		var def_n: CardDefinition = CardDefinition.new()
		def_n.card_id = StringName("TEST_CARD_RIVER_%d" % n)
		def_n.primary_color = CardDefinition.CardColor.BLUE
		def_n.number_value = n
		var inst_n: CardInstance = state.create_card_instance(def_n, -1)
		state.river_cards.append(inst_n.instance_id)

	board.refresh_all()
	for i in range(5):
		assert_true(board.river_slot_nodes[i].is_occupied(), "Slot %d 此时必须容纳卡牌" % i)

	if board.river_count_label:
		assert_true(board.river_count_label.text.contains("5 / 5"), "打入 5 张牌后 Header 应显示 5 / 5")

	await _unmount_and_free(board)

# ------------------------------------------------------------------------------
# 5. 验证 CardSlot 组件本身的 set_stacked_card_views 接口与阶梯偏移
# ------------------------------------------------------------------------------
func test_card_slot_component_stacking_offsets() -> void:
	print("  >>> 子测试 5: CardSlot 组件原生叠放接口与清除机制")
	var slot_prefab = load("res://scenes/components/CardSlot.tscn")
	var slot: CardSlot = slot_prefab.instantiate()
	await _mount_scene(slot)

	var c1 := Control.new()
	var c2 := Control.new()
	var c3 := Control.new()
	var views: Array[Control] = [c1, c2, c3]

	var step := Vector2(10, -6)
	slot.set_stacked_card_views(views, step)

	assert_equal(slot.stacked_card_views.size(), 3, "stacked_card_views 必须持有 3 个元素")
	assert_true(slot.is_occupied(), "拥有叠放卡牌时 is_occupied 必须为 true")

	var offset_1 := c2.position - c1.position
	var offset_2 := c3.position - c2.position
	assert_equal(offset_1, step, "叠放控件 1 相对 0 偏移必须严格匹配 offset_step")
	assert_equal(offset_2, step, "叠放控件 2 相对 1 偏移必须严格匹配 offset_step")

	# 清空叠放
	slot.clear_stacked_card_views()
	assert_equal(slot.stacked_card_views.size(), 0, "clear_stacked_card_views 后数组必须为空")
	assert_false(slot.is_occupied(), "清空后 is_occupied 必须为 false")

	await _unmount_and_free(slot)

# ------------------------------------------------------------------------------
# 6. 验证 Admin 打回返工项：Slot 5 槽位面板取消发光边框 & 悬浮扇形展开平滑收拢微动效
# ------------------------------------------------------------------------------
func test_rare_slot_hover_fan_out_and_no_slot_border_glow() -> void:
	print("  >>> 子测试 6: Slot 5 底层槽位无发光边框 & 鼠标悬浮扇形轻晃展开与复位收拢微动效")
	var fixture = await _create_test_board()
	var board = fixture["board"]
	board.refresh_all()
	var rare_slot: CardSlot = board.river_slot_nodes[5]

	# 1. 验证底层槽位外边框发光取消 (层级视觉纠偏)
	assert_true(rare_slot.is_occupied(), "Slot 5 当前有叠放卡牌")
	var panel_sb := rare_slot.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_true(panel_sb != null, "Slot 5 必须挂载 StyleBoxFlat")
	if panel_sb != null:
		assert_equal(panel_sb.shadow_size, 0, "叠放状态下底层槽位面板 shadow_size 必须为 0，绝对禁止发光光晕！")
		assert_equal(panel_sb.border_width_left, 0, "叠放状态下底层槽位外边框宽度必须为 0，杜绝与卡牌混淆！")
		assert_equal(panel_sb.border_width_top, 0, "叠放状态下底层槽位外边框宽度必须为 0")

	# 2. 验证 3 张卡牌展示态样式分层：顶层保留 2px 冰青边框，底层收敛为 1px 暗晶青（PRD #93）
	assert_equal(rare_slot.stacked_card_views.size(), 3, "必须有 3 张叠放卡牌")
	for i in range(3):
		var cv := rare_slot.stacked_card_views[i]
		if cv is NumberCardView:
			var card_sb := cv.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
			if card_sb != null:
				if i < 2:
					assert_equal(card_sb.border_color, Color(0.22, 0.85, 0.84, 0.45), "底层卡牌 %d 边框应收敛为暗晶青" % i)
					assert_equal(card_sb.border_width_left, 1, "底层卡牌 %d 边框厚度必须为 1px" % i)
				else:
					assert_equal(card_sb.border_color, ThemeStyles.COLOR_RARE_AURA_CYAN, "顶层卡牌 %d 必须保持极光冰青边框" % i)
					assert_equal(card_sb.border_width_left, 2, "顶层卡牌 %d 边框厚度必须为 2px" % i)

	# 3. 初始未悬浮状态
	assert_false(rare_slot.is_fan_expanded, "初始状态扇形展开应为 false")
	var c0 := rare_slot.stacked_card_views[0]
	var c1 := rare_slot.stacked_card_views[1]
	var c2 := rare_slot.stacked_card_views[2]
	assert_equal(c0.rotation, 0.0, "初始卡牌 0 旋转应为 0")
	assert_equal(c1.rotation, 0.0, "初始卡牌 1 旋转应为 0")
	assert_equal(c2.rotation, 0.0, "初始卡牌 2 旋转应为 0")

	# 4. 模拟鼠标悬浮 (mouse_entered) -> 触发扇形展开
	rare_slot._on_mouse_entered()
	assert_true(rare_slot.is_fan_expanded, "mouse_entered 后 is_fan_expanded 必须为 true")

	# 等待 Tween 展开完成
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.create_timer(0.25).timeout

	# 验证扇形微动效呈现：两翼展开，X 轴错开更大，旋转角度呈现扇面
	assert_true(c0.position.x < c1.position.x, "卡牌 0 展开后 X 应位于卡牌 1 左侧")
	assert_true(c1.position.x < c2.position.x, "卡牌 1 展开后 X 应位于卡牌 2 左侧")
	assert_true(c0.rotation < -0.02, "卡牌 0 展开后应有负向旋转角度 (向左倾斜)")
	assert_true(c2.rotation > 0.02, "卡牌 2 展开后应有正向旋转角度 (向右倾斜)")
	assert_true(abs(c1.rotation) < 0.02, "中间卡牌 1 旋转角度接近 0")

	# 5. 模拟鼠标移出 (mouse_exited) -> 触发平滑收拢复位
	rare_slot._on_mouse_exited()
	assert_false(rare_slot.is_fan_expanded, "mouse_exited 后 is_fan_expanded 必须为 false")

	if tree != null:
		await tree.create_timer(0.22).timeout

	# 验证平滑归位到原始错位步长
	var delta_0_1 := c1.position - c0.position
	var delta_1_2 := c2.position - c1.position
	assert_true(delta_0_1.is_equal_approx(Vector2(8, -4)), "复位收拢后卡牌 1 相对 0 偏移必须完全恢复 Vector2(8, -4)")
	assert_true(delta_1_2.is_equal_approx(Vector2(8, -4)), "复位收拢后卡牌 2 相对 1 偏移必须完全恢复 Vector2(8, -4)")
	assert_equal(c0.rotation, 0.0, "复位后卡牌 0 旋转必须恢复为 0")
	assert_equal(c1.rotation, 0.0, "复位后卡牌 1 旋转必须恢复为 0")
	assert_equal(c2.rotation, 0.0, "复位后卡牌 2 旋转必须恢复为 0")

	# 6. 严防拖拽发起
	assert_true(rare_slot._get_drag_data(Vector2.ZERO) == null, "即便处于 Hover 扇形状态，Slot 5 也严禁发起拖拽！")

	await _unmount_and_free(board)

# ------------------------------------------------------------------------------
# 7. 验证克拉肯河流选牌高亮选中态与再次点击取消选中闭环
# ------------------------------------------------------------------------------
func test_kraken_river_selection_highlight_and_toggle_cancel() -> void:
	print("  >>> 子测试 7: 克拉肯河流选牌醒目高亮与再次点击取消选中")
	var fixture = await _create_test_board()
	var board = fixture["board"]
	var engine: GameEngine = fixture["engine"]
	var state: GameState = engine.get_state()

	state.river_cards.clear()
	for i in range(2):
		var def_n := CardDefinition.new()
		def_n.card_id = StringName("TEST_KRAKEN_RIVER_%d" % i)
		def_n.card_type = CardDefinition.CardType.NUMBER
		def_n.primary_color = CardDefinition.CardColor.BLUE
		def_n.number_value = i + 3
		var inst_n := state.create_card_instance(def_n, -1)
		state.river_cards.append(inst_n.instance_id)

	var kraken_def := CardDefinition.new()
	kraken_def.card_id = &"TEST_KRAKEN_CARD"
	kraken_def.card_type = CardDefinition.CardType.ABILITY
	kraken_def.ability_id = &"ABILITY_KRAKEN"
	kraken_def.eternal_group = &"C"
	var kraken_inst := state.create_card_instance(kraken_def, state.current_seat_id)
	state.get_player(state.current_seat_id).hand.append(kraken_inst.instance_id)

	board.refresh_all()

	var sm: InputStateMachine = board.state_machine
	sm.play_card_to_vortex(kraken_inst.instance_id)
	assert_equal(sm.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "应进入克拉肯选牌态")

	var slot0: CardSlot = board.river_slot_nodes[0]
	var slot1: CardSlot = board.river_slot_nodes[1]
	assert_false(slot0.is_ability_selected, "初始 Slot 0 不应处于选中态")

	# 1. 点击第 1 张河流牌 -> 选中并展示醒目高亮与角标
	sm.on_slot_clicked(-1, 0, true)
	assert_equal(sm.pending_ability_targets.size(), 1, "点选第 1 张后应选中 1 张")
	assert_true(slot0.is_ability_selected, "Slot 0 必须进入 is_ability_selected=true")
	assert_true(slot0.current_card_view != null and slot0.current_card_view.get("is_selected") == true, "Slot 0 内卡牌视图必须同步进入 is_selected=true")
	assert_true(slot0._selected_badge != null and slot0._selected_badge.visible, "Slot 0 必须展示 ✓ 选中角标")
	assert_false(slot1.is_ability_selected, "Slot 1 应保持未选中")

	# 2. 再次点击 Slot 0 -> 取消选中并清除视觉高亮与角标
	sm.on_slot_clicked(-1, 0, true)
	assert_equal(sm.pending_ability_targets.size(), 0, "再次点击已选河流牌必须取消选中")
	assert_false(slot0.is_ability_selected, "取消选中后 Slot 0 is_ability_selected 必须恢复 false")
	assert_true(slot0.current_card_view != null and slot0.current_card_view.get("is_selected") == false, "取消选中后卡牌视图 is_selected 必须恢复 false")
	assert_false(slot0._selected_badge != null and slot0._selected_badge.visible, "取消选中后选中角标必须隐藏")

	# 3. 重新点选 Slot 0 与 Slot 1 -> 选满 2 张结算并复位 IDLE，清空所有河流选中态
	sm.on_slot_clicked(-1, 0, true)
	sm.on_slot_clicked(-1, 1, true)
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "选满 2 张后必须回到 IDLE")
	assert_false(slot0.is_ability_selected, "结算后 Slot 0 选中态必须清空")
	assert_false(slot1.is_ability_selected, "结算后 Slot 1 选中态必须清空")

	await _unmount_and_free(board)
