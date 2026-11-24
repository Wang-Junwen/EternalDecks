# 【任务 #77】河流区 5 槽位与 R 牌错位叠放展示防回归专项测试
# 验证河流区严格 5 插槽、Slot 4 作为 R 牌奖励专用错位叠放展示槽、溢流清空与扣减刷新
extends "res://tests/framework/test_case.gd"

const BoardViewPrefab = preload("res://scenes/board/BoardView.tscn")
const CardSlot = preload("res://scenes/components/CardSlot.gd")

func _init() -> void:
	super("【任务 #77】河流区 5 槽位与 R 牌错位叠放展示专项测试")

func run_tests() -> void:
	await test_river_slot_count_and_special_slot()
	await test_rare_cards_stacking_in_slot_4()
	await test_rare_cards_decrement_and_game_over_card()
	await test_river_slots_0_to_3_normal_flow()
	await test_card_slot_component_stacking_offsets()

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
	assert_equal(rare_slot.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Slot 5 必须完全忽略鼠标输入 (纯展台)")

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

	# 验证层级顺序递增（后面的卡牌半遮挡前一张）
	assert_true(card_1.z_index > card_0.z_index, "卡牌 1 的 z_index 应高于卡牌 0")
	assert_true(card_2.z_index > card_1.z_index, "卡牌 2 的 z_index 应高于卡牌 1")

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
