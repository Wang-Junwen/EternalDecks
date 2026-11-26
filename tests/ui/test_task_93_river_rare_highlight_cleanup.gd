# 【任务 #93】河流区 R 牌堆与槽位高亮双层发光视觉清理专项测试
# 验证 NumberCardView 展示态双层边框抑制、手牌态完整保留、5+1 物理分区间隔及 1920x1080 防碰撞/防截断
extends "res://tests/framework/test_case.gd"

const BoardViewPrefab = preload("res://scenes/board/BoardView.tscn")
const NumberCardViewPrefab = preload("res://scenes/cards/NumberCardView.tscn")
const CardSlot = preload("res://scenes/components/CardSlot.gd")

func _init() -> void:
	super("【任务 #93】河流区 R 牌堆与槽位高亮双层发光视觉清理专项测试")

func run_tests() -> void:
	await test_rare_card_display_vs_hand_inner_frame_and_styles()
	await test_river_physical_divider_and_scene_defaults()
	await test_1920x1080_no_collision_and_no_right_clipping()

func _mount_scene(node: Node, custom_size: Vector2 = Vector2.ZERO) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		if custom_size != Vector2.ZERO and node is Control:
			node.size = custom_size
		await tree.process_frame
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

func _create_test_board_1080p() -> Dictionary:
	var board: BoardView = BoardViewPrefab.instantiate()
	await _mount_scene(board, Vector2(1920, 1080))
	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 42)
	board.setup(engine)
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame
	return {"board": board, "engine": engine}

# ------------------------------------------------------------------------------
# 1. AC-1 & AC-2: 验证展示态关闭内层边框与层级降噪，手牌态完整保留极光双层质感
# ------------------------------------------------------------------------------
func test_rare_card_display_vs_hand_inner_frame_and_styles() -> void:
	print("  >>> 子测试 1 (AC-1 / AC-2): 展示态内层边框消除与手牌态极光质感保留")
	var fixture = await _create_test_board_1080p()
	var board: BoardView = fixture["board"]
	board.refresh_all()

	var rare_slot: CardSlot = board.river_slot_nodes[5]
	assert_equal(rare_slot.stacked_card_views.size(), 3, "Slot 5 必须叠放 3 张 R 牌")
	assert_false(rare_slot.bg_panel.visible, "AC-1: Slot 5 有牌时底座 bg_panel.visible 必须为 false")

	for i in range(3):
		var cv := rare_slot.stacked_card_views[i] as NumberCardView
		assert_true(cv != null, "叠放节点 %d 必须为 NumberCardView" % i)
		assert_true(cv.is_rare_wild, "叠放节点 %d 必须为 R 牌" % i)
		assert_true(cv.suppress_aura_glow, "AC-1: 展台卡牌 %d 必须开启 suppress_aura_glow" % i)
		assert_false(cv.should_draw_rare_inner_frame(), "AC-1: 展台卡牌 %d 必须关闭内层幻彩紫框绘制" % i)
		assert_equal(cv.z_index, 0, "AC-5: 展台卡牌 %d z_index 必须保持为 0" % i)

		var sb := cv.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
		assert_true(sb != null, "卡牌 %d BgPanel 必须存在 StyleBoxFlat" % i)
		if i < 2:
			assert_true(cv.is_stacked_bottom, "底层卡牌 %d is_stacked_bottom 必须为 true" % i)
			assert_equal(sb.border_width_left, 1, "AC-1: 底层卡牌 %d 边框宽必须为 1px" % i)
			assert_equal(sb.border_color, Color(0.22, 0.85, 0.84, 0.45), "AC-1: 底层卡牌 %d 边框颜色必须为暗晶青" % i)
			assert_equal(sb.shadow_size, 0, "AC-1: 底层卡牌 %d shadow_size 必须归 0" % i)
		else:
			assert_false(cv.is_stacked_bottom, "顶层卡牌 %d is_stacked_bottom 必须为 false" % i)
			assert_equal(sb.border_width_left, 2, "AC-1: 顶层卡牌 %d 边框宽必须为 2px" % i)
			assert_equal(sb.border_color, ThemeStyles.COLOR_RARE_AURA_CYAN, "AC-1: 顶层卡牌 %d 边框颜色必须为冰青" % i)
			assert_equal(sb.shadow_size, 2, "AC-1: 顶层卡牌 %d shadow_size 必须为 2" % i)
			assert_equal(sb.shadow_color, Color(0, 0, 0, 0.45), "AC-1: 顶层卡牌 %d shadow_color 必须为暗色微投影" % i)
			assert_equal(sb.shadow_offset, Vector2(0, 2), "AC-1: 顶层卡牌 %d shadow_offset 必须为 (0, 2)" % i)

	# 验证手牌态 R 牌完整保留极光双层边框与冰青外发光
	var hand_rare := NumberCardViewPrefab.instantiate() as NumberCardView
	await _mount_scene(hand_rare)
	hand_rare.setup(999, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, true)
	assert_false(hand_rare.suppress_aura_glow, "AC-2: 手牌态 R 牌 suppress_aura_glow 必须为 false")
	assert_true(hand_rare.should_draw_rare_inner_frame(), "AC-2: 手牌态 R 牌 should_draw_rare_inner_frame() 必须为 true")
	var hand_sb := hand_rare.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_true(hand_sb != null, "手牌态 R 牌 BgPanel 必须存在 StyleBoxFlat")
	assert_equal(hand_sb.border_width_left, 2, "AC-2: 手牌态 R 牌外边框必须为 2px")
	assert_equal(hand_sb.border_color, ThemeStyles.COLOR_RARE_AURA_CYAN, "AC-2: 手牌态 R 牌外边框必须为极光冰青")
	assert_equal(hand_sb.shadow_size, 7, "AC-2: 手牌态未选中 R 牌必须保留 7px 冰青光晕")

	# 切换为抑制态时确认 should_draw_rare_inner_frame() 与样式同步生效
	hand_rare.set_suppress_aura_glow(true, true)
	assert_false(hand_rare.should_draw_rare_inner_frame(), "set_suppress_aura_glow(true, true) 后内框查询必须返回 false")
	hand_rare.set_suppress_aura_glow(false, false)
	assert_true(hand_rare.should_draw_rare_inner_frame(), "恢复手牌态后内框查询必须返回 true")

	await _unmount_and_free(hand_rare)
	await _unmount_and_free(board)

# ------------------------------------------------------------------------------
# 2. 验证 5+1 物理分区节点结构、尺寸及静态默认文案
# ------------------------------------------------------------------------------
func test_river_physical_divider_and_scene_defaults() -> void:
	print("  >>> 子测试 2: RiverSection 物理分区节点结构与场景默认占位文本")
	# 检验场景刚实例化（setup 前）的初始占位文案与容器最小宽度
	var raw_board: BoardView = BoardViewPrefab.instantiate()
	await _mount_scene(raw_board, Vector2(1920, 1080))
	var river_sec := raw_board.get_node("RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection") as Control
	var count_lbl := raw_board.get_node("RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection/HeaderHBox/RiverCountLabel") as Label
	assert_equal(river_sec.custom_minimum_size.x, 780.0, "RiverSection.custom_minimum_size.x 必须为 780")
	assert_equal(count_lbl.text, "容量: 0 / 5", "RiverCountLabel 默认文本必须对齐 '容量: 0 / 5'")
	await _unmount_and_free(raw_board)

	# 检验 setup 后的物理隔离节点
	var fixture = await _create_test_board_1080p()
	var board: BoardView = fixture["board"]
	assert_equal(board.river_slot_nodes.size(), 6, "river_slot_nodes 必须严格保持 6 个 CardSlot")

	var slots_box := board.river_slots_container
	var divider := slots_box.get_node_or_null("RareDeckDivider") as Control
	var right_pad := slots_box.get_node_or_null("RareDeckRightPad") as Control
	assert_true(divider != null, "RiverSlots 必须存在 RareDeckDivider 节点")
	assert_true(right_pad != null, "RiverSlots 必须存在 RareDeckRightPad 节点")

	if divider != null:
		assert_equal(divider.mouse_filter, Control.MOUSE_FILTER_IGNORE, "RareDeckDivider 必须忽略鼠标事件")
		assert_equal(divider.custom_minimum_size, Vector2(20, 120), "RareDeckDivider 尺寸必须为 (20, 120)")
		var slot4: CardSlot = board.river_slot_nodes[4]
		var slot5: CardSlot = board.river_slot_nodes[5]
		assert_true(divider.get_index() > slot4.get_index() and divider.get_index() < slot5.get_index(), "RareDeckDivider 必须精确插入在 Slot 4 与 Slot 5 之间")
		var line := divider.get_node_or_null("DividerLine") as ColorRect
		assert_true(line != null, "RareDeckDivider 内部必须包含 DividerLine 竖线")
		if line != null:
			assert_equal(line.color, Color(0.83, 0.69, 0.22, 0.25), "DividerLine 颜色必须为淡暗金 Color(0.83, 0.69, 0.22, 0.25)")

	if right_pad != null:
		assert_equal(right_pad.mouse_filter, Control.MOUSE_FILTER_IGNORE, "RareDeckRightPad 必须忽略鼠标事件")
		assert_equal(right_pad.custom_minimum_size, Vector2(16, 0), "RareDeckRightPad 尺寸必须为 (16, 0)")
		var slot5: CardSlot = board.river_slot_nodes[5]
		assert_true(right_pad.get_index() > slot5.get_index(), "RareDeckRightPad 必须位于 Slot 5 右侧")

	await _unmount_and_free(board)

# ------------------------------------------------------------------------------
# 3. AC-3 & AC-4: 1920x1080 视口下物理分区防碰撞与右边界防截断几何断言
# ------------------------------------------------------------------------------
func test_1920x1080_no_collision_and_no_right_clipping() -> void:
	print("  >>> 子测试 3 (AC-3 / AC-4): 1920x1080 下 Slot 4 高亮与 Slot 5 悬停展开零碰撞及右边界防截断")
	var fixture = await _create_test_board_1080p()
	var board: BoardView = fixture["board"]
	board.refresh_all()

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame

	var river_sec := board.get_node("RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection") as Control
	var v_sep := board.get_node("RootMargin/MainVBox/BottomArea/Margin/HBox/VSeparator") as Control
	var slot4: CardSlot = board.river_slot_nodes[4]
	var slot5: CardSlot = board.river_slot_nodes[5]

	var slot4_right: float = slot4.global_position.x + slot4.size.x
	var slot5_left: float = slot5.global_position.x
	var net_gap: float = slot5_left - slot4_right
	assert_true(net_gap >= 32.0, "AC-3: Slot 5 左边界与 Slot 4 右边界水平净间距必须 >= 32px (实测: %.1fpx)" % net_gap)

	# 模拟 Slot 4 进入合法高亮 + 悬停放大 1.05x
	slot4.set_legal(true)
	slot4.scale = Vector2(1.05, 1.05)
	# 模拟 Slot 5 鼠标悬停触发扇形展开
	slot5._on_mouse_entered()
	if tree != null:
		await tree.create_timer(0.25).timeout

	assert_true(slot5.is_fan_expanded, "Slot 5 悬停后必须处于扇形展开态")

	var left_card := slot5.stacked_card_views[0]
	var right_card := slot5.stacked_card_views[2]

	# 验证 Slot 4 高亮+缩放+阴影右扩不与 Slot 5 最左侧展开牌重叠（使用精确全局变换包围盒）
	var slot4_xform := slot4.get_global_transform()
	var slot4_max_x := _get_transformed_max_x(slot4_xform, slot4.size) + 6.0
	var left_card_min_x := _get_transformed_min_x(left_card.get_global_transform(), left_card.size)
	assert_true(left_card_min_x > slot4_max_x, "AC-3: Slot 4 高亮外扩区与 Slot 5 悬停左展卡牌严禁发生包围盒重叠 (Slot4右=%.1f, 左牌左=%.1f)" % [slot4_max_x, left_card_min_x])

	# 验证悬停展开增量已收敛至 fan_x = 8px（未计旋转的水平位置相对 Slot 5 右边界溢出 <= 15px）
	var right_card_local_right: float = right_card.position.x + right_card.size.x
	var card_holder_offset_x: float = (slot5.size.x - ThemeStyles.CARD_SIZE_NORMAL.x) * 0.5
	var right_overflow: float = (card_holder_offset_x + right_card_local_right) - slot5.size.x
	assert_true(right_overflow <= 15.0, "悬停扇形展开右溢偏移应收敛在 14px 左右 (<=15px，实测: %.1fpx)" % right_overflow)

	# 验证 AC-4：最右侧展开牌（含旋转后的真实 4 顶点包围盒）严格位于 RiverSection 右边界与 VSeparator 左侧以内
	var right_card_global_right: float = _get_transformed_max_x(right_card.get_global_transform(), right_card.size)
	var river_sec_right: float = river_sec.global_position.x + river_sec.size.x
	var v_sep_left: float = v_sep.global_position.x
	assert_true(right_card_global_right <= river_sec_right, "AC-4: 最右侧展开牌右边缘必须位于 RiverSection 右边界以内 (牌右=%.1f <= 区右=%.1f)" % [right_card_global_right, river_sec_right])
	assert_true(right_card_global_right < v_sep_left, "AC-4: 最右侧展开牌严禁触碰或越过 VSeparator (牌右=%.1f < 分隔线=%.1f)" % [right_card_global_right, v_sep_left])

	# 复位验证
	slot5._on_mouse_exited()
	slot4.scale = Vector2.ONE
	slot4.set_legal(false)
	await _unmount_and_free(board)

func _get_transformed_min_x(xform: Transform2D, sz: Vector2) -> float:
	var pts := [Vector2.ZERO, Vector2(sz.x, 0.0), Vector2(0.0, sz.y), sz]
	var min_x: float = (xform * pts[0]).x
	for i in range(1, pts.size()):
		min_x = minf(min_x, (xform * pts[i]).x)
	return min_x

func _get_transformed_max_x(xform: Transform2D, sz: Vector2) -> float:
	var pts := [Vector2.ZERO, Vector2(sz.x, 0.0), Vector2(0.0, sz.y), sz]
	var max_x: float = (xform * pts[0]).x
	for i in range(1, pts.size()):
		max_x = maxf(max_x, (xform * pts[i]).x)
	return max_x
