# 质量验收与极端打压套件：Task #77 专属全景验证 (QA Independent Acceptance & Stress Suite)
# 针对河流区 5 槽位纠偏、Slot 4 专属奖励槽防御、错位叠放 3 张古金 R✦ 卡牌几何排布、
# 满溢抽牌动态刷新、清空动效隔离、终局底牌展示与极限压力进行全方位独立验收与打压测试
class_name TestQABug77RiverSlotsStacking
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")
const PREFAB_NUMBER_CARD := preload("res://scenes/cards/NumberCardView.tscn")
const CardSlotScript = preload("res://scenes/components/CardSlot.gd")

func _init() -> void:
	super._init("QA-验收打压套件: Task #77 河流区 5 槽位纠偏与 Slot 4 错位叠放 R 牌全景打压")

func run_tests() -> void:
	print("=================================================================")
	print("【QA 独立质量验收】Task #77 河流区 5 槽位纠偏与 R 牌错位叠放全景打压")
	print("=================================================================")
	await test_qa_77_1_river_slot_count_and_dedicated_reward_slot()
	await test_qa_77_2_input_state_machine_highlight_and_drop_defense()
	await test_qa_77_3_stacked_rare_cards_visual_geometry_and_styling()
	await test_qa_77_4_river_overflow_draw_and_dynamic_refresh()
	await test_qa_77_5_river_clear_animation_isolation_defense()
	await test_qa_77_6_rapid_refresh_and_overload_stress_test()
	await test_qa_77_7_card_slot_component_stacking_robustness()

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
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	board.setup(engine)
	await board.get_tree().process_frame
	return {"board": board, "engine": engine}

# ==============================================================================
# 场景 1: 河流插槽总数严格为 6 个 (5+1 架构) 与 Slot 5 专属奖励展台属性核验
# ==============================================================================
func test_qa_77_1_river_slot_count_and_dedicated_reward_slot() -> void:
	print("  >>> [QA-77-1] 河流插槽总数严格为 6 个 (5+1 架构) 与 Slot 5 专用奖励展台属性核验")
	var fixture = await _create_test_board()
	var board: BoardView = fixture["board"]

	# 1. 严格断言河流槽位数量为 6 (5 个流水空槽 + 1 个独立 R 牌奖励展示槽)
	assert_equal(board.river_slot_nodes.size(), 6, "河流区必须严格包含 6 个 CardSlot 节点 (5 普通 + 1 独立展台)")
	assert_equal(board.river_slots_container.get_child_count(), 8, "PRD #93: river_slots_container 直接子节点包含 6 个 CardSlot + RareDeckDivider + RareDeckRightPad 共 8 个")

	# 2. 验证 Slot 0 ~ 4 为普通河流卡槽
	for i in range(5):
		var slot: CardSlot = board.river_slot_nodes[i]
		assert_true(slot != null, "Slot %d 必须有效存在" % i)
		assert_equal(slot.row_index, -1, "Slot %d 的 row_index 必须为 -1" % i)
		assert_equal(slot.slot_index, i, "Slot %d 的 slot_index 必须为 %d" % [i, i])
		assert_true(slot.is_river, "Slot %d 必须标记为 is_river == true" % i)
		assert_false(slot.is_special_reward_slot, "Slot %d 绝不能被标记为特殊奖励展示槽" % i)
		assert_equal(slot.custom_minimum_size, ThemeStyles.CARD_SIZE_SLOT, "Slot %d 尺寸必须符合标准卡槽规范" % i)

	# 3. 验证 Slot 5 专属 R 牌奖励展示展台
	var rare_slot: CardSlot = board.river_slot_nodes[5]
	assert_true(rare_slot != null, "Slot 5 专用展示槽必须有效存在")
	assert_equal(rare_slot.row_index, -1, "Slot 5 的 row_index 必须为 -1")
	assert_equal(rare_slot.slot_index, 5, "Slot 5 的 slot_index 必须为 5")
	assert_true(rare_slot.is_river, "Slot 5 必须标记为 is_river == true")
	assert_true(rare_slot.is_special_reward_slot, "Slot 5 必须被标记为 is_special_reward_slot == true")
	assert_false(rare_slot.is_legal, "Slot 5 初始状态下 is_legal 严禁为 true")
	assert_equal(rare_slot.mouse_filter, Control.MOUSE_FILTER_STOP, "Slot 5 必须设置为 MOUSE_FILTER_STOP 以支持 Hover 扇形展开并拦截底层点击")
	assert_true(rare_slot._get_drag_data(Vector2.ZERO) == null, "Slot 5 严禁发起拖拽")

	# 4. 验证 Slot 5 的防御锁定机制：调用 set_legal(true) 依然被拦截
	rare_slot.set_legal(true)
	assert_false(rare_slot.is_legal, "Slot 5 在强制调用 set_legal(true) 后仍必须坚挺防御保持 false")

	# 5. 验证河流容量与提示文字
	assert_true(board.river_count_label != null, "river_count_label 必须有效")
	assert_true(board.river_count_label.text.contains("容量:"), "容量标签必须包含 '容量:' 前缀")
	assert_true(board.river_count_label.text.contains("/ 5"), "容量标签必须明确分子分母为 / 5 (上限5张普通流水牌)")

	await _unmount_and_free(board)

# ==============================================================================
# 场景 2: 状态机高亮与拖拽出牌全防御打压 (State Machine Highlighting & Drop Defense)
# ==============================================================================
func test_qa_77_2_input_state_machine_highlight_and_drop_defense() -> void:
	print("  >>> [QA-77-2] 状态机出牌高亮与拖放交互对 Slot 5 的绝对防御打压")
	var fixture = await _create_test_board()
	var board: BoardView = fixture["board"]
	var engine: GameEngine = fixture["engine"]
	var st: GameState = engine.get_state()
	var sm := board.state_machine
	var rare_slot: CardSlot = board.river_slot_nodes[5]

	# 1. 拖拽接收防御打压：各种数据类型尝试 drop 进 Slot 5 均必须被严格拦截
	var test_payloads: Array[Variant] = [
		{"type": "card", "card_id": 101},
		{"type": "card", "card_id": 999},
		{"type": "ability", "card_id": 201},
		{"type": "jewel", "color": 1},
		{"random_key": "unexpected"},
		"invalid_string_payload",
		12345,
		null
	]
	for payload in test_payloads:
		var can_drop: bool = rare_slot._can_drop_data(Vector2.ZERO, payload)
		assert_false(can_drop, "Slot 5 必须拒绝任何形式的拖拽吸附 (payload: %s)" % str(payload))

	# 2. 模拟河流从 0 张到 5 张状态，验证选牌进入出牌模式时高亮绝对不波及 Slot 5
	st.river_cards.clear()
	var hand_cards := st.get_current_player().hand
	assert_true(hand_cards.size() > 0, "当前玩家必须有手牌用于测试")
	var hand_card_id: int = hand_cards[0]

	for river_len in range(6):
		st.river_cards.clear()
		for n in range(river_len):
			st.river_cards.append(1000 + n)
		
		# 触发状态机进入出牌模式
		sm.on_hand_card_clicked(hand_card_id)
		await board.get_tree().process_frame

		# 验证 Slot 5 绝对不高亮
		assert_false(rare_slot.is_legal, "河流卡牌数为 %d 时，Slot 5 绝不可被高亮 (is_legal 必须为 false)" % river_len)

		# 验证普通河流槽高亮符合预期 (0~4 张时依次高亮 0~4 槽，满 5 张时打入第 6 张触发满溢高亮在 Slot 4)
		var expected_slot_idx: int = mini(river_len, 4)
		var target_slot: CardSlot = board.river_slot_nodes[expected_slot_idx]
		assert_true(target_slot.is_legal, "河流卡牌数为 %d 时，目标普通卡槽 Slot %d 必须高亮可放" % [river_len, expected_slot_idx])

		sm.cancel_to_idle()

	# 3. 边界恶意调用：直接向 Slot 5 触发 slot_clicked 信号，验证系统防崩溃
	rare_slot.slot_clicked.emit(-1, 5, true)
	await board.get_tree().process_frame
	assert_true(board.is_inside_tree(), "向 Slot 5 触发点击信号后系统必须安全稳定，无崩溃")

	await _unmount_and_free(board)

# ==============================================================================
# 场景 3: Slot 5 错位叠放 3 张极光星钻 R✦ 卡牌视觉几何与图层深度核验
# ==============================================================================
func test_qa_77_3_stacked_rare_cards_visual_geometry_and_styling() -> void:
	print("  >>> [QA-77-3] Slot 5 错位叠放 3 张极光星钻 R✦ 卡牌视觉几何与图层深度核验")
	var fixture = await _create_test_board()
	var board: BoardView = fixture["board"]
	var engine: GameEngine = fixture["engine"]
	var st: GameState = engine.get_state()
	var rare_slot: CardSlot = board.river_slot_nodes[5]

	board.refresh_all()
	await board.get_tree().process_frame

	# 1. 验证叠放卡牌数量
	assert_equal(rare_slot.stacked_card_views.size(), 3, "Slot 5 初始必须错位叠放展示 3 张 R 牌")
	assert_true(rare_slot.is_occupied(), "存在叠放卡牌时 is_occupied() 必须为 true")

	# 2. 验证 StackRoot 容器挂载与属性
	assert_true(rare_slot.stack_root != null, "rare_slot.stack_root 必须有效存在")
	assert_equal(rare_slot.stack_root.mouse_filter, Control.MOUSE_FILTER_IGNORE, "StackRoot 的 mouse_filter 必须设为 IGNORE 确保交互穿透")

	# 3. 验证 3 张叠放卡牌的对称错位几何位置
	var c0: Control = rare_slot.stacked_card_views[0]
	var c1: Control = rare_slot.stacked_card_views[1]
	var c2: Control = rare_slot.stacked_card_views[2]

	assert_equal(c0.position, Vector2(-8, 4), "第 0 张卡牌局部位置应为 Vector2(-8, 4)")
	assert_equal(c1.position, Vector2(0, 0), "第 1 张卡牌局部位置应为居中原点 Vector2(0, 0)")
	assert_equal(c2.position, Vector2(8, -4), "第 2 张卡牌局部位置应为 Vector2(8, -4)")

	# 验证相邻相对偏移量
	assert_equal(c1.position - c0.position, Vector2(8, -4), "卡牌 1 相对卡牌 0 阶梯偏移必须严格为 Vector2(8, -4)")
	assert_equal(c2.position - c1.position, Vector2(8, -4), "卡牌 2 相对卡牌 1 阶梯偏移必须严格为 Vector2(8, -4)")

	# 4. 验证层叠遮挡关系 (Task #97 校准：依赖子节点顺序自然层叠，全部保持 z_index == 0 防止穿透全局遮罩)
	assert_equal(c0.z_index, 0, "底层卡牌 z_index 应保持为 0")
	assert_equal(c1.z_index, 0, "中层卡牌 z_index 应保持为 0")
	assert_equal(c2.z_index, 0, "顶层卡牌 z_index 应保持为 0")
	assert_true(c1.get_index() > c0.get_index(), "中层卡牌子节点顺序 get_index() 应严格高于底层卡牌")
	assert_true(c2.get_index() > c1.get_index(), "顶层卡牌子节点顺序 get_index() 应严格高于中层卡牌")

	# 5. 验证每张卡牌的母本 R✦ 尊贵视觉规范 (Task #75 成果守恒：极光星钻配色)
	for i in range(3):
		var cv = rare_slot.stacked_card_views[i]
		assert_true(cv is NumberCardView, "叠放卡牌视图 %d 必须为 NumberCardView 类型" % i)
		var ncv: NumberCardView = cv as NumberCardView
		assert_true(ncv.is_rare_wild, "叠放卡牌 %d 必须为万能长角神鹿 (is_rare_wild == true)" % i)
		assert_equal(ncv.corner_num_label.text, "R", "叠放卡牌 %d 左上角角标必须为 'R'" % i)
		assert_equal(ncv.center_num_label.text, "R", "叠放卡牌 %d 正中心大字必须为 'R'" % i)
		assert_equal(ncv.bottom_num_label.text, "R", "叠放卡牌 %d 右下角角标必须为 'R'" % i)
		assert_equal(ncv.corner_suit_label.text, "✦", "叠放卡牌 %d 花色图腾必须为星芒 '✦'" % i)
		assert_equal(ncv.bottom_suit_label.text, "✦", "叠放卡牌 %d 底部花色图腾必须为星芒 '✦'" % i)
		# 验证专属极光配色
		assert_equal(ncv.corner_num_label.get_theme_color("font_color"), ThemeStyles.COLOR_RARE_DIAMOND_WHITE, "叠放卡牌 %d 数值必须为星钻银白" % i)
		assert_equal(ncv.corner_suit_label.get_theme_color("font_color"), ThemeStyles.COLOR_RARE_AURA_CYAN, "叠放卡牌 %d 图腾必须为极光冰青" % i)

		# 验证防御拖拽与事件穿透：绝不可触发拖拽，mouse_filter 必须为 IGNORE
		assert_false(ncv.is_interactive, "叠放卡牌 %d 必须禁用交互 (is_interactive == false)" % i)
		assert_equal(ncv.mouse_filter, Control.MOUSE_FILTER_IGNORE, "叠放卡牌 %d 必须完全忽略鼠标事件" % i)
		assert_equal(ncv._get_drag_data(Vector2.ZERO), null, "叠放卡牌 %d 拖拽数据必须严格返回 null (严禁拖拽)" % i)

	await _unmount_and_free(board)

# ==============================================================================
# 场景 4: 河流满溢抽牌、Slot 5 动态刷新递减与终局底牌暴露
# ==============================================================================
func test_qa_77_4_river_overflow_draw_and_dynamic_refresh() -> void:
	print("  >>> [QA-77-4] 真实河流满溢抽牌、Slot 5 数量实时递减与终局底牌暴露打压")
	var fixture = await _create_test_board()
	var board: BoardView = fixture["board"]
	var engine: GameEngine = fixture["engine"]
	var st: GameState = engine.get_state()
	var rare_slot: CardSlot = board.river_slot_nodes[5]

	# 步骤 1: 连续打入 5 张卡牌填满前 5 格河流槽
	st.river_cards.clear()
	var river_test_card_ids: Array[int] = []
	for n in range(5):
		var def := CardDefinition.new()
		def.card_id = StringName("QA_RIVER_OVERFLOW_CARD_%d" % n)
		def.primary_color = CardDefinition.CardColor.RED
		def.number_value = n + 1
		var inst := st.create_card_instance(def, -1)
		st.river_cards.append(inst.instance_id)
		river_test_card_ids.append(inst.instance_id)

	board.refresh_all()
	await board.get_tree().process_frame

	for s in range(5):
		assert_true(board.river_slot_nodes[s].is_occupied(), "Slot %d 必须已容纳卡牌" % s)
		assert_equal(board.river_slot_nodes[s].current_card_id, river_test_card_ids[s], "Slot %d 卡牌 ID 必须对应" % s)

	assert_true(board.river_count_label.text.contains("5 / 5"), "打入 5 张牌后河流容量标签应展示 5 / 5")

	# 步骤 2: 模拟满溢溢流，河流抽走第 1 张 R 牌 (触发 river_rare_deck.pop_front)
	var drawn_r_id: int = st.river_rare_deck.pop_front()
	st.river_cards.clear() # 河流清空
	board.refresh_all()
	await board.get_tree().process_frame

	# 验证前 5 格河流槽已清空
	for s in range(5):
		assert_false(board.river_slot_nodes[s].is_occupied(), "满溢清空后 Slot %d 必须恢复为空" % s)

	# 验证 Slot 5 实时重绘为 2 张叠放
	assert_equal(rare_slot.stacked_card_views.size(), 2, "抽走 1 张 R 牌后 Slot 5 必须实时重绘为 2 张叠放")
	assert_equal(rare_slot.stacked_card_views[0].position, Vector2(-4, 2), "2 张时第 0 张卡牌局部位置应为 Vector2(-4, 2)")
	assert_equal(rare_slot.stacked_card_views[1].position, Vector2(4, -2), "2 张时第 1 张卡牌局部位置应为 Vector2(4, -2)")
	assert_equal(rare_slot.stacked_card_views[1].position - rare_slot.stacked_card_views[0].position, Vector2(8, -4), "2 张时步长仍为 Vector2(8, -4)")
	assert_true(board.river_rare_preview.text.contains("2张"), "R牌池预览标签应实时显示 2张")

	# 步骤 3: 再次抽走第 2 张 R 牌 (剩余 1 张 R 牌 + 1 底牌)
	var drawn_r_id_2: int = st.river_rare_deck.pop_front()
	board.refresh_all()
	await board.get_tree().process_frame

	assert_equal(rare_slot.stacked_card_views.size(), 1, "再抽走 1 张 R 牌后 Slot 5 必须实时重绘为 1 张")
	assert_equal(rare_slot.stacked_card_views[0].position, Vector2(0, 0), "仅剩 1 张时位置居中于原点 Vector2(0, 0)")
	assert_true(board.river_rare_preview.text.contains("1张"), "R牌池预览标签应实时显示 1张")

	# 步骤 4: 抽走最后 1 张 R 牌 (池中仅剩 1 张终局底牌)
	var drawn_r_id_3: int = st.river_rare_deck.pop_front()
	board.refresh_all()
	await board.get_tree().process_frame

	assert_equal(rare_slot.stacked_card_views.size(), 0, "R 牌取完后叠放卡牌视图必须清空为 0")
	assert_true(rare_slot.guide_label != null, "rare_slot.guide_label 必须有效")
	assert_true(rare_slot.guide_label.text.contains("底牌") or rare_slot.guide_label.text.contains("终局"), "R 牌取尽但有底牌时导向文本必须提示底牌或终局 (实际: %s)" % rare_slot.guide_label.text)
	assert_true(board.river_rare_preview.text.contains("游戏结束") or board.river_rare_preview.text.contains("底牌"), "头部预览应明确警告游戏结束底牌")

	# 步骤 5: 终局底牌也被移出 (牌池彻底为空)
	st.river_rare_deck.clear()
	board.refresh_all()
	await board.get_tree().process_frame

	assert_equal(rare_slot.stacked_card_views.size(), 0, "彻底清空后叠放卡牌视图依然为 0")
	assert_true(rare_slot.guide_label.text.contains("取尽") or rare_slot.guide_label.text.contains("空"), "彻底清空后导向文本必须提示已取尽 (实际: %s)" % rare_slot.guide_label.text)
	assert_true(board.river_rare_preview.text.contains("已空"), "头部预览应显示 R牌池已空")

	await _unmount_and_free(board)

# ==============================================================================
# 场景 5: 动效隔离打压：满溢清空动效严禁误吸/销毁 Slot 5 奖励牌
# ==============================================================================
func test_qa_77_5_river_clear_animation_isolation_defense() -> void:
	print("  >>> [QA-77-5] 动效隔离打压：满溢清空动效严禁误吸/销毁 Slot 5 奖励牌")
	var fixture = await _create_test_board()
	var board: BoardView = fixture["board"]
	var engine: GameEngine = fixture["engine"]
	var st: GameState = engine.get_state()
	var rare_slot: CardSlot = board.river_slot_nodes[5]

	# 准备前 5 格河流卡牌
	st.river_cards.clear()
	for n in range(5):
		var def := CardDefinition.new()
		def.card_id = StringName("QA_ANIM_CARD_%d" % n)
		def.primary_color = CardDefinition.CardColor.BLUE
		def.number_value = n + 1
		var inst := st.create_card_instance(def, -1)
		st.river_cards.append(inst.instance_id)

	board.refresh_all()
	await board.get_tree().process_frame

	# 记录清空动效前 Slot 5 中叠放卡牌引用的有效性
	var pre_stack_count := rare_slot.stacked_card_views.size()
	assert_equal(pre_stack_count, 3, "清空动效触发前 Slot 5 应有 3 张叠放卡牌")
	var stack_card_0: Control = rare_slot.stacked_card_views[0]
	assert_true(is_instance_valid(stack_card_0), "Slot 5 卡牌 0 实例在动画前必须有效")

	# 触发生命之河奖励清空动效 (BoardRiverPresenter.on_river_bonus_triggered)
	var river_pres: BoardRiverPresenter = board.river_presenter
	assert_true(river_pres != null, "river_presenter 必须有效")

	# 执行清空动效
	river_pres.on_river_bonus_triggered(101)
	await board.get_tree().process_frame

	# 验证 Slot 5 中的卡牌绝对未被加入清空动效的 Tween 队列中，其父节点依旧在 StackRoot 下且未被 queue_free
	assert_true(is_instance_valid(stack_card_0), "清空动效过程中 Slot 5 卡牌实例绝对不得被误销毁！")
	assert_equal(rare_slot.stacked_card_views.size(), 3, "动效触发过程中 Slot 5 的叠放数量必须稳固保持为 3")

	await _unmount_and_free(board)

# ==============================================================================
# 场景 6: 极端高频刷新与超载压力打压 (Stress & Overload Testing)
# ==============================================================================
func test_qa_77_6_rapid_refresh_and_overload_stress_test() -> void:
	print("  >>> [QA-77-6] 50 次连续高速 refresh_all 与超载牌堆边界打压")
	var fixture = await _create_test_board()
	var board: BoardView = fixture["board"]
	var engine: GameEngine = fixture["engine"]
	var st: GameState = engine.get_state()
	var rare_slot: CardSlot = board.river_slot_nodes[5]

	# 1. 50 次极速往复刷新压力测试：检验无子节点累加与无内存泄露
	for i in range(50):
		board.refresh_all()

	await board.get_tree().process_frame
	assert_equal(rare_slot.stacked_card_views.size(), 3, "50 次高速刷新后 Slot 5 依然精准维护 3 张叠放牌")
	assert_equal(rare_slot.card_holder.get_child_count(), 1, "card_holder 中只能有且仅有 1 个 StackRoot 容器，严禁产生孤儿节点残留")
	assert_equal(rare_slot.stack_root.get_child_count(), 3, "StackRoot 下只能有且仅有 3 个卡牌视图子节点，绝不累加")

	# 2. 超载压力打压：向 river_rare_deck 异常注入 8 张 R 牌，验证前端最多只展示前 3 张，防无限叠放爆炸
	st.river_rare_deck.clear()
	for i in range(8):
		var def := CardDefinition.new()
		def.card_id = StringName("QA_OVERLOAD_RARE_%d" % i)
		def.card_type = CardDefinition.CardType.RARE
		def.rarity = CardDefinition.Rarity.RARE
		var inst := st.create_card_instance(def, -1)
		st.river_rare_deck.append(inst.instance_id)

	board.refresh_all()
	await board.get_tree().process_frame

	assert_equal(rare_slot.stacked_card_views.size(), 3, "即使 R 牌池有 8 张牌，Slot 5 也最多错位叠放展示前 3 张")
	assert_true(board.river_rare_preview.text.contains("8张"), "头部文本应诚实提示实际总数 8张")

	# 3. 频繁跨度变异：3张 -> 0张 -> 2张 -> 1张 -> 0张
	var variations: Array[int] = [0, 2, 1, 0, 3]
	for target_count in variations:
		st.river_rare_deck.clear()
		for j in range(target_count):
			var def := CardDefinition.new()
			def.card_id = StringName("QA_VAR_RARE_%d_%d" % [target_count, j])
			def.card_type = CardDefinition.CardType.RARE
			def.rarity = CardDefinition.Rarity.RARE
			var inst := st.create_card_instance(def, -1)
			st.river_rare_deck.append(inst.instance_id)
		board.refresh_all()
		await board.get_tree().process_frame
		assert_equal(rare_slot.stacked_card_views.size(), target_count, "变异至 %d 张时 Slot 5 视图数量必须严格对齐 %d" % [target_count, target_count])

	await _unmount_and_free(board)

# ==============================================================================
# 场景 7: CardSlot 原生叠放与错位能力组件级打压
# ==============================================================================
func test_qa_77_7_card_slot_component_stacking_robustness() -> void:
	print("  >>> [QA-77-7] CardSlot 原生组件叠放接口参数与生命周期深度打压")
	var slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
	await _mount_scene(slot)

	# 1. 空视图数组调用
	var empty_views: Array[Control] = []
	slot.set_stacked_card_views(empty_views)
	assert_equal(slot.stacked_card_views.size(), 0, "空数组传入后 stacked_card_views 必须为空")
	assert_false(slot.is_occupied(), "空数组传入后 is_occupied 必须为 false")

	# 2. 自定义步长参数 (offset_step = Vector2(12, -8))
	var c1 := Control.new()
	var c2 := Control.new()
	var c3 := Control.new()
	var c4 := Control.new()
	var custom_views: Array[Control] = [c1, c2, c3, c4]
	var custom_step := Vector2(12, -8)

	slot.set_stacked_card_views(custom_views, custom_step)
	assert_equal(slot.stacked_card_views.size(), 4, "传入 4 个视图时 stacked_card_views 大小应为 4")
	assert_true(slot.is_occupied(), "有 4 个视图时 is_occupied 必须为 true")

	# 验证相邻相对位移严格匹配自定义 step
	assert_equal(c2.position - c1.position, custom_step, "相邻偏移必须匹配 custom_step (12, -8)")
	assert_equal(c3.position - c2.position, custom_step, "相邻偏移必须匹配 custom_step (12, -8)")
	assert_equal(c4.position - c3.position, custom_step, "相邻偏移必须匹配 custom_step (12, -8)")

	# 3. 频繁清空与重置生命周期
	slot.clear_stacked_card_views()
	assert_equal(slot.stacked_card_views.size(), 0, "clear_stacked_card_views 后大小必须为 0")
	assert_false(slot.is_occupied(), "clear_stacked_card_views 后 is_occupied 必须为 false")
	assert_true(slot.stack_root == null, "clear 后 stack_root 必须置为 null 避免悬挂引用")

	await _unmount_and_free(slot)
