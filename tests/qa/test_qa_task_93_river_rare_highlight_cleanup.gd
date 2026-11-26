# QA 独立黑盒质量验收套件：Task #93 河流区 R 牌堆与槽位高亮双层发光视觉清理
# 严格依据 docs/designer/PRD_93_River_Rare_Highlight_Cleanup.md 独立编写
# 覆盖：AC-1 双层边框消除 / AC-2 手牌态不降级 / AC-3 物理分区防碰撞 (1920x1080)
#       AC-4 右边界防截断 / AC-5 Z-Order 与端到端满溢流 / UIGeometryAuditor 审计 / 逆向打压
class_name TestQATask93RiverRareHighlightCleanup
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_NUMBER_CARD := preload("res://scenes/cards/NumberCardView.tscn")
const UIGeometryAuditor := preload("res://tests/framework/ui_geometry_auditor.gd")

func _init() -> void:
	super._init("QA-93: 河流区 R 牌堆与槽位高亮双层发光视觉清理独立黑盒验收")

func run_tests() -> void:
	print("=================================================================")
	print("【QA-93 独立黑盒验收】河流区 R 牌堆与槽位高亮双层发光视觉清理")
	print("=================================================================")
	await test_93_1_scene_defaults_and_divider_contract()
	await test_93_2_rare_display_tier_styling_and_inner_frame_cleanup()
	await test_93_3_hand_rare_card_retains_full_aurora_glow()
	await test_93_4_1080p_geometry_collision_and_right_clip_audit()
	await test_93_5_e2e_river_overflow_and_stress_resilience()

func _mount_board_1080p() -> Dictionary:
	# 使用 1920x1080 固定尺寸容器包裹 FULL_RECT 的 BoardView，确保在任意 DPI/Headless 窗口下严格按 1920x1080 排版
	var host := Control.new()
	host.name = "QA1080pHost"
	host.set_anchors_preset(Control.PRESET_TOP_LEFT)
	host.position = Vector2.ZERO
	host.size = Vector2(1920, 1080)
	host.custom_minimum_size = Vector2(1920, 1080)

	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	host.add_child(board)

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(host)
		await tree.process_frame

	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	board.setup(engine)
	if tree != null:
		await tree.process_frame
		await tree.process_frame
	return {"board": board, "engine": engine, "host": host}

func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	var target: Node = node
	if node.get_parent() != null and node.get_parent().name == "QA1080pHost":
		target = node.get_parent()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and target.get_parent() == tree.root:
		tree.root.remove_child(target)
	target.free()
	if tree != null:
		await tree.process_frame

func _wait_seconds(node: Node, sec: float) -> void:
	if node == null or not node.is_inside_tree():
		return
	var tree := node.get_tree()
	if tree != null:
		await tree.create_timer(sec).timeout
		await tree.process_frame

func _get_transformed_global_aabb(ctrl: Control) -> Rect2:
	var xf: Transform2D = ctrl.get_global_transform()
	var sz: Vector2 = ctrl.size
	var corners: Array[Vector2] = [
		xf * Vector2.ZERO,
		xf * Vector2(sz.x, 0.0),
		xf * sz,
		xf * Vector2(0.0, sz.y),
	]
	var min_x: float = corners[0].x
	var max_x: float = corners[0].x
	var min_y: float = corners[0].y
	var max_y: float = corners[0].y
	for c in corners:
		min_x = minf(min_x, c.x)
		max_x = maxf(max_x, c.x)
		min_y = minf(min_y, c.y)
		max_y = maxf(max_y, c.y)
	return Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))

func _approx_color(a: Color, b: Color, eps: float = 0.02) -> bool:
	return absf(a.r - b.r) <= eps and absf(a.g - b.g) <= eps and absf(a.b - b.b) <= eps and absf(a.a - b.a) <= eps

func _assert_stylebox_uniform_border(sb: StyleBoxFlat, expected_w: int, ctx: String) -> void:
	assert_true(sb != null, "%s: StyleBoxFlat 必须有效" % ctx)
	if sb == null:
		return
	assert_equal(sb.border_width_left, expected_w, "%s: 左边框宽应为 %dpx" % [ctx, expected_w])
	assert_equal(sb.border_width_top, expected_w, "%s: 上边框宽应为 %dpx" % [ctx, expected_w])
	assert_equal(sb.border_width_right, expected_w, "%s: 右边框宽应为 %dpx" % [ctx, expected_w])
	assert_equal(sb.border_width_bottom, expected_w, "%s: 下边框宽应为 %dpx" % [ctx, expected_w])

# ==============================================================================
# 场景 1: 场景默认值对齐与 5+1 物理隔离节点契约
# ==============================================================================
func test_93_1_scene_defaults_and_divider_contract() -> void:
	print("  >>> [QA-93-1] 场景默认文案、RiverSection 宽度与物理隔离节点契约核验")
	# 未执行 setup 前即核查场景静态默认占位值，防止首帧闪现旧文案
	var raw_board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var raw_count_lbl := raw_board.get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection/HeaderHBox/RiverCountLabel") as Label
	var raw_river_sec := raw_board.get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection") as VBoxContainer
	var raw_river_slots := raw_board.get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection/RiverSlots") as HBoxContainer
	assert_not_null(raw_count_lbl, "BoardView.tscn 中 RiverCountLabel 必须存在")
	assert_equal(raw_count_lbl.text, "容量: 0 / 5", "RiverCountLabel 静态默认文本必须已更新为 '容量: 0 / 5'")
	assert_not_null(raw_river_sec, "BoardView.tscn 中 RiverSection 必须存在")
	assert_true(raw_river_sec.custom_minimum_size.x >= 780.0, "RiverSection.custom_minimum_size.x 必须 >= 780 (实际: %.1f)" % raw_river_sec.custom_minimum_size.x)
	assert_not_null(raw_river_slots, "RiverSlots 必须存在")
	assert_equal(raw_river_slots.get_theme_constant("separation"), 8, "RiverSlots separation 必须保持 8")
	raw_board.free()

	var fixture := await _mount_board_1080p()
	var board: BoardView = fixture["board"]

	# 1. river_slot_nodes 必须严格保持 6 个 CardSlot (不混入隔离节点)
	assert_equal(board.river_slot_nodes.size(), 6, "board.river_slot_nodes 必须严格维持 6 个 CardSlot")
	for i in range(6):
		assert_true(board.river_slot_nodes[i] is CardSlot, "river_slot_nodes[%d] 必须为 CardSlot" % i)
		assert_equal(board.river_slot_nodes[i].slot_index, i, "river_slot_nodes[%d].slot_index 必须为 %d" % [i, i])
		assert_equal(board.river_slot_nodes[i].is_special_reward_slot, i == 5, "仅 Slot 5 为特殊奖励槽 (索引 %d)" % i)

	# 2. RareDeckDivider 契约 (位于 Slot 4 与 Slot 5 之间)
	var divider := board.river_slots_container.get_node_or_null("RareDeckDivider") as Control
	assert_not_null(divider, "RiverSlots 中必须存在 RareDeckDivider 物理隔离节点")
	if divider != null:
		assert_equal(divider.mouse_filter, Control.MOUSE_FILTER_IGNORE, "RareDeckDivider 必须忽略鼠标事件")
		assert_true(divider.custom_minimum_size.x >= 20.0, "RareDeckDivider 最小宽度应 >= 20px (实际: %.1f)" % divider.custom_minimum_size.x)
		assert_true(divider.custom_minimum_size.y >= 100.0, "RareDeckDivider 最小高度应 >= 100px (实际: %.1f)" % divider.custom_minimum_size.y)
		var slot4_idx := board.river_slot_nodes[4].get_index()
		var div_idx := divider.get_index()
		var slot5_idx := board.river_slot_nodes[5].get_index()
		assert_true(slot4_idx < div_idx and div_idx < slot5_idx, "RareDeckDivider 必须严格位于 Slot 4 与 Slot 5 之间 (顺序: %d < %d < %d)" % [slot4_idx, div_idx, slot5_idx])
		var has_line := false
		for ch in divider.get_children():
			if ch is ColorRect:
				has_line = true
				assert_equal((ch as ColorRect).mouse_filter, Control.MOUSE_FILTER_IGNORE, "DividerLine 必须忽略鼠标事件")
		assert_true(has_line, "RareDeckDivider 内部必须包含淡暗金竖线节点 (ColorRect)")

	# 3. RareDeckRightPad 契约 (位于 Slot 5 右侧)
	var right_pad := board.river_slots_container.get_node_or_null("RareDeckRightPad") as Control
	assert_not_null(right_pad, "RiverSlots 中必须存在 RareDeckRightPad 右保护边距节点")
	if right_pad != null:
		assert_equal(right_pad.mouse_filter, Control.MOUSE_FILTER_IGNORE, "RareDeckRightPad 必须忽略鼠标事件")
		assert_true(right_pad.custom_minimum_size.x >= 16.0, "RareDeckRightPad 最小宽度应 >= 16px (实际: %.1f)" % right_pad.custom_minimum_size.x)
		assert_true(right_pad.get_index() > board.river_slot_nodes[5].get_index(), "RareDeckRightPad 必须严格位于 Slot 5 右侧")

	await _unmount_and_free(board)

# ==============================================================================
# 场景 2: AC-1 展台分层边框清理 & should_draw_rare_inner_frame 开关验证
# ==============================================================================
func test_93_2_rare_display_tier_styling_and_inner_frame_cleanup() -> void:
	print("  >>> [QA-93-2] AC-1 展台叠放 3/2/1/0 张 R 牌分层边框与内层幻彩消除核验")
	var fixture := await _mount_board_1080p()
	var board: BoardView = fixture["board"]
	var engine: GameEngine = fixture["engine"]
	var st: GameState = engine.get_state()
	var rare_slot: CardSlot = board.river_slot_nodes[5]

	# --- A. 3 张 R 牌叠放态 ---
	assert_equal(rare_slot.stacked_card_views.size(), 3, "初始 Slot 5 应叠放 3 张 R 牌")
	assert_false(rare_slot.bg_panel.visible, "Slot 5 有叠放牌时底座 bg_panel 必须隐藏")
	var slot_sb := rare_slot.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if slot_sb != null:
		assert_equal(slot_sb.shadow_size, 0, "Slot 5 有牌时底座 shadow_size 必须归 0")
		assert_equal(slot_sb.border_width_left, 0, "Slot 5 有牌时底座 border_width 必须归 0")

	for i in range(3):
		var ncv := rare_slot.stacked_card_views[i] as NumberCardView
		assert_not_null(ncv, "叠放视图 %d 必须为 NumberCardView" % i)
		assert_true(ncv.is_rare_wild, "叠放卡牌 %d 必须为 R 牌" % i)
		assert_true(ncv.suppress_aura_glow, "叠放卡牌 %d 必须启用 suppress_aura_glow" % i)
		assert_false(ncv.should_draw_rare_inner_frame(), "叠放卡牌 %d 必须关闭内层幻彩框与流光线" % i)
		assert_equal(ncv.z_index, 0, "叠放卡牌 %d z_index 必须保持为 0 (Bug #97 契约)" % i)
		assert_false(ncv.is_interactive, "叠放卡牌 %d 必须不可交互" % i)
		assert_equal(ncv.mouse_filter, Control.MOUSE_FILTER_IGNORE, "叠放卡牌 %d 必须透传鼠标" % i)
		assert_true(ncv._get_drag_data(Vector2.ZERO) == null, "叠放卡牌 %d 严禁发起拖拽" % i)

		var sb := ncv.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
		var is_bottom := (i < 2)
		assert_equal(ncv.is_stacked_bottom, is_bottom, "索引 %d 的 is_stacked_bottom 应为 %s" % [i, str(is_bottom)])
		if is_bottom:
			_assert_stylebox_uniform_border(sb, 1, "3张叠放-底层牌[%d]" % i)
			assert_true(_approx_color(sb.border_color, Color(0.22, 0.85, 0.84, 0.45)), "底层牌[%d] 边框色应为暗晶青" % i)
			assert_equal(sb.shadow_size, 0, "底层牌[%d] shadow_size 必须为 0" % i)
			assert_true(_approx_color(sb.shadow_color, Color(0, 0, 0, 0)), "底层牌[%d] shadow_color 必须完全透明" % i)
			assert_equal(sb.expand_margin_left, 0.0, "底层牌[%d] expand_margin 必须归 0" % i)
		else:
			_assert_stylebox_uniform_border(sb, 2, "3张叠放-顶层牌[%d]" % i)
			assert_true(_approx_color(sb.border_color, ThemeStyles.COLOR_RARE_AURA_CYAN), "顶层牌[%d] 边框色应为冰青" % i)
			assert_equal(sb.shadow_size, 2, "顶层牌[%d] shadow_size 必须为 2" % i)
			assert_true(_approx_color(sb.shadow_color, Color(0, 0, 0, 0.45)), "顶层牌[%d] shadow_color 应为半透明暗色" % i)
			assert_equal(sb.shadow_offset, Vector2(0, 2), "顶层牌[%d] shadow_offset 应为 (0, 2)" % i)
			assert_equal(sb.expand_margin_left, 0.0, "顶层牌[%d] expand_margin 必须归 0" % i)

	# 验证子节点自然层叠顺序严格递增
	assert_true(rare_slot.stacked_card_views[0].get_index() < rare_slot.stacked_card_views[1].get_index(), "中层 get_index() 必须大于底层")
	assert_true(rare_slot.stacked_card_views[1].get_index() < rare_slot.stacked_card_views[2].get_index(), "顶层 get_index() 必须大于中层")

	# --- B. 递减至 2 张叠放态 (0=底层, 1=顶层) ---
	st.river_rare_deck.pop_front()
	board.refresh_all()
	await board.get_tree().process_frame
	assert_equal(rare_slot.stacked_card_views.size(), 2, "抽取 1 张后应剩 2 张叠放 R 牌")
	var cv2_0 := rare_slot.stacked_card_views[0] as NumberCardView
	var cv2_1 := rare_slot.stacked_card_views[1] as NumberCardView
	assert_true(cv2_0.is_stacked_bottom and not cv2_0.should_draw_rare_inner_frame(), "2张时索引 0 应为底层态且关闭内层框")
	assert_false(cv2_1.is_stacked_bottom or cv2_1.should_draw_rare_inner_frame(), "2张时索引 1 应为顶层态且关闭内层框")
	_assert_stylebox_uniform_border(cv2_0.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat, 1, "2张-底层")
	_assert_stylebox_uniform_border(cv2_1.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat, 2, "2张-顶层")

	# --- C. 递减至 1 张展台态 (0=顶层) ---
	st.river_rare_deck.pop_front()
	board.refresh_all()
	await board.get_tree().process_frame
	assert_equal(rare_slot.stacked_card_views.size(), 1, "再抽取 1 张后应剩 1 张展台 R 牌")
	var cv1_0 := rare_slot.stacked_card_views[0] as NumberCardView
	assert_true(cv1_0.suppress_aura_glow, "1张展台态 suppress_aura_glow 必须为 true")
	assert_false(cv1_0.is_stacked_bottom, "仅 1 张时自身即顶层，is_stacked_bottom 应为 false")
	assert_false(cv1_0.should_draw_rare_inner_frame(), "1张展台态也必须关闭内层幻彩框")
	var sb1 := cv1_0.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	_assert_stylebox_uniform_border(sb1, 2, "1张-顶层")
	assert_equal(sb1.shadow_size, 2, "1张-顶层 shadow_size 应为 2")

	# --- D. 抽完最后 1 张暴露终局底牌态 (底座恢复可见且 1px 无光) ---
	st.river_rare_deck.pop_front()
	board.refresh_all()
	await board.get_tree().process_frame
	assert_equal(rare_slot.stacked_card_views.size(), 0, "R 牌取尽后叠放视图应为 0")
	assert_true(rare_slot.bg_panel.visible, "R 牌取尽后 Slot 5 底座 bg_panel 必须恢复可见")
	var empty_slot_sb := rare_slot.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	_assert_stylebox_uniform_border(empty_slot_sb, 1, "Slot5空槽底牌态")
	assert_equal(empty_slot_sb.shadow_size, 0, "Slot 5 空槽态 shadow_size 必须为 0")

	await _unmount_and_free(board)

# ==============================================================================
# 场景 3: AC-2 手牌态 R 牌完整保留极光双层边框与发光
# ==============================================================================
func test_93_3_hand_rare_card_retains_full_aurora_glow() -> void:
	print("  >>> [QA-93-3] AC-2 手牌态 R 牌极光双层边框、冰青光晕与选中交互守恒核验")
	var fixture := await _mount_board_1080p()
	var board: BoardView = fixture["board"]
	var engine: GameEngine = fixture["engine"]
	var st: GameState = engine.get_state()

	# 向当前玩家手牌真实注入一张从 R 牌池转移过来的 R 牌
	var p0: PlayerState = st.get_current_player()
	var rare_card_id: int = st.river_rare_deck.pop_front()
	p0.hand.append(rare_card_id)
	board.refresh_all()
	await board.get_tree().process_frame

	assert_true(board.hand_card_nodes.has(rare_card_id), "手牌区必须生成该 R 牌的视图节点")
	var hand_rare := board.hand_card_nodes[rare_card_id] as NumberCardView
	assert_not_null(hand_rare, "手牌区 R 牌视图必须为 NumberCardView")
	assert_true(hand_rare.is_rare_wild, "手牌区 R 牌 is_rare_wild 必须为 true")
	assert_false(hand_rare.suppress_aura_glow, "手牌态 R 牌严禁抑制发光 (suppress_aura_glow == false)")
	assert_false(hand_rare.is_stacked_bottom, "手牌态 R 牌 is_stacked_bottom 必须为 false")
	assert_true(hand_rare.should_draw_rare_inner_frame(), "手牌态 R 牌必须保留内层幻彩紫框与流光线")

	var hand_sb := hand_rare.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	_assert_stylebox_uniform_border(hand_sb, 2, "手牌态R牌未选中")
	assert_true(_approx_color(hand_sb.border_color, ThemeStyles.COLOR_RARE_AURA_CYAN), "手牌态未选中外框应为冰青")
	assert_equal(hand_sb.shadow_size, 7, "手牌态未选中必须保留 shadow_size = 7 冰青光晕")

	# 真实点击手牌 R 牌进入选中/出牌态
	board.state_machine.on_hand_card_clicked(rare_card_id)
	await board.get_tree().process_frame
	assert_true(hand_rare.is_selected, "点击手牌 R 牌后必须进入选中态")
	assert_true(hand_rare.should_draw_rare_inner_frame(), "选中态 R 牌仍必须保留内层幻彩框")
	var sel_sb := hand_rare.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	_assert_stylebox_uniform_border(sel_sb, 3, "手牌态R牌选中")
	assert_true(_approx_color(sel_sb.border_color, Color(1.0, 1.0, 1.0, 0.95)), "选中态外框应切换为纯白 3px")
	assert_equal(sel_sb.shadow_size, 10, "选中态光晕 shadow_size 应增强为 10")

	# 取消选中回到常规手牌态
	board.state_machine.cancel_to_idle()
	await board.get_tree().process_frame
	assert_false(hand_rare.is_selected, "取消操作后 R 牌应退出选中态")
	assert_true(hand_rare.should_draw_rare_inner_frame(), "取消选中后仍保留内层幻彩框")

	# 独立组件切换开关验证：suppress_aura_glow 切换不波及普通非稀有卡
	var normal_cv: NumberCardView = PREFAB_NUMBER_CARD.instantiate()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(normal_cv)
	await tree.process_frame
	normal_cv.setup(99901, 5, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.NONE, false)
	assert_false(normal_cv.should_draw_rare_inner_frame(), "普通数字牌永远不绘制稀有内层框")
	normal_cv.setup(99902, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, true)
	assert_true(normal_cv.should_draw_rare_inner_frame(), "R 牌默认态应绘制稀有内层框")
	normal_cv.set_suppress_aura_glow(true, false)
	assert_false(normal_cv.should_draw_rare_inner_frame(), "set_suppress_aura_glow(true) 后应立即关闭内层框")
	normal_cv.set_suppress_aura_glow(false, false)
	assert_true(normal_cv.should_draw_rare_inner_frame(), "恢复 set_suppress_aura_glow(false) 后应重新开启内层框")
	await _unmount_and_free(normal_cv)

	await _unmount_and_free(board)

# ==============================================================================
# 场景 4: AC-3 & AC-4 在 1920x1080 下物理间距、防碰撞、防右截断与 UIGeometryAuditor 审计
# ==============================================================================
func test_93_4_1080p_geometry_collision_and_right_clip_audit() -> void:
	print("  >>> [QA-93-4] 1920x1080 物理间距、Slot 4 高亮 vs Slot 5 悬停展开防碰撞与防右截断几何审计")
	var fixture := await _mount_board_1080p()
	var board: BoardView = fixture["board"]
	var engine: GameEngine = fixture["engine"]
	var st: GameState = engine.get_state()

	# 1. 初始态全场景 1920x1080 UIGeometryAuditor 审计
	var audit_init := UIGeometryAuditor.audit_tree(board, true)
	if not audit_init.passed:
		for iss in audit_init.issues:
			print("    [几何缺陷-初始态] ", iss)
	assert_true(audit_init.passed, "1920x1080 下 BoardView 初始态必须通过 UIGeometryAuditor 全树审计")

	var slot4: CardSlot = board.river_slot_nodes[4]
	var slot5: CardSlot = board.river_slot_nodes[5]
	var divider := board.river_slots_container.get_node("RareDeckDivider") as Control
	var right_pad := board.river_slots_container.get_node("RareDeckRightPad") as Control
	var river_sec: Control = board.river_container
	var header_hbox := river_sec.get_node("HeaderHBox") as Control
	var vsep := board.get_node("RootMargin/MainVBox/BottomArea/Margin/HBox/VSeparator") as Control

	var s4_rect := slot4.get_global_rect()
	var s5_rect := slot5.get_global_rect()
	var div_rect := divider.get_global_rect()
	var rsec_rect := river_sec.get_global_rect()
	var vsep_rect := vsep.get_global_rect()
	var header_rect := header_hbox.get_global_rect()

	# 2. AC-3: Slot 4 右边缘与 Slot 5 左边缘水平净间距 >= 32px (设计值 36px)
	var gap_s4_s5 := s5_rect.position.x - s4_rect.end.x
	assert_true(gap_s4_s5 >= 32.0, "Slot 4 与 Slot 5 水平净间距必须 >= 32px (设计 36px, 实际: %.2fpx)" % gap_s4_s5)
	assert_true(div_rect.position.x >= s4_rect.end.x and div_rect.end.x <= s5_rect.position.x, "RareDeckDivider 必须严格夹在 Slot 4 与 Slot 5 之间")

	# 3. 填入 4 张河流牌并选中手牌，使 Slot 4 进入真实 is_legal == true 高亮状态
	st.river_cards.clear()
	for n in range(4):
		var def := CardDefinition.new()
		def.card_id = StringName("QA_93_RIVER_%d" % n)
		def.primary_color = CardDefinition.CardColor.GREEN
		def.number_value = n + 1
		var inst := st.create_card_instance(def, -1)
		st.river_cards.append(inst.instance_id)
	board.refresh_all()
	await board.get_tree().process_frame

	var hand_card_id: int = st.get_current_player().hand[0]
	board.state_machine.on_hand_card_clicked(hand_card_id)
	await board.get_tree().process_frame

	assert_true(slot4.is_legal, "河流已有 4 张牌时，选牌后 Slot 4 必须亮起可放置高亮")
	assert_false(slot5.is_legal, "Slot 5 R 牌展台绝不可被高亮")

	# 4. 同时触发 Slot 5 悬停扇形展开，并等待 Tween (0.20s) 完全收敛
	slot5._on_mouse_entered()
	await _wait_seconds(board, 0.30)
	assert_true(slot5.is_fan_expanded, "鼠标进入 Slot 5 后必须进入悬停扇形展开态")

	# 核验 CardSlot.gd 悬停收敛参数 (fan_x = t * 8.0, fan_y = -1/-3, fan_rot = t * 3.5 deg)
	assert_equal(slot5.stacked_card_views.size(), 3, "悬停展开时应保持 3 张叠放卡牌")
	var c0: Control = slot5.stacked_card_views[0]
	var c1: Control = slot5.stacked_card_views[1]
	var c2: Control = slot5.stacked_card_views[2]
	assert_true(absf(c0.position.x - (-8.0 + (-8.0))) < 0.8, "底层牌展开后 X 偏移应收敛至 -16px (实际: %.2f)" % c0.position.x)
	assert_true(absf(c2.position.x - (8.0 + 8.0)) < 0.8, "顶层牌展开后 X 偏移应收敛至 +16px (实际: %.2f)" % c2.position.x)
	assert_true(absf(c0.rotation - deg_to_rad(-3.5)) < 0.02, "底层牌扇形倾角应收敛至 -3.5°")
	assert_true(absf(c1.rotation) < 0.02, "中层牌扇形倾角应为 0°")
	assert_true(absf(c2.rotation - deg_to_rad(3.5)) < 0.02, "顶层牌扇形倾角应收敛至 +3.5°")
	assert_true(absf(c1.position.y - (-3.0)) < 0.8, "中层牌纵向微拱应收敛至 -3px (实际: %.2f)" % c1.position.y)

	# 5. AC-3: 计算 Slot 4 外扩视觉包围盒 (含高亮 6px 发光 + 悬停 1.05x 缩放外扩预算 ~9px)
	#    与 Slot 5 最左卡牌旋转后全局包围盒 (含 1px 边框)，验证绝对零重叠
	var s4_visual_rect := slot4.get_global_rect().grow(9.0)
	var c0_aabb := _get_transformed_global_aabb(c0).grow(1.0)
	var c2_raw_aabb := _get_transformed_global_aabb(c2)
	# 顶层牌阴影为 shadow_offset=(0,2), shadow_size=2，仅向右/下略扩展，不向上外扩
	var c2_aabb := c2_raw_aabb.grow_individual(2.0, 0.0, 2.0, 4.0)

	var overlap_s4_c0 := s4_visual_rect.intersection(c0_aabb)
	assert_true(overlap_s4_c0.size.x <= 0.0 or overlap_s4_c0.size.y <= 0.0,
		"Slot 4 高亮+缩放外扩区 (end.x=%.1f) 与 Slot 5 悬停最左卡牌 (pos.x=%.1f) 必须绝对零重叠" % [s4_visual_rect.end.x, c0_aabb.position.x])
	assert_true(c0_aabb.position.x > s4_visual_rect.end.x,
		"Slot 5 悬停最左牌左边缘 (%.1f) 必须严格大于 Slot 4 外扩右边缘 (%.1f)" % [c0_aabb.position.x, s4_visual_rect.end.x])

	# 6. AC-4: 检验最右顶层牌 (含旋转与 2px 阴影) 严格位于 RiverSection 右边界以内且不触碰 VSeparator
	assert_true(c2_aabb.end.x <= rsec_rect.end.x,
		"悬停展开最右牌右边缘 (%.1f) 必须严格位于 RiverSection 右边界 (%.1f) 以内" % [c2_aabb.end.x, rsec_rect.end.x])
	assert_true(c2_aabb.end.x < vsep_rect.position.x,
		"悬停展开最右牌右边缘 (%.1f) 必须严格位于 VSeparator 左边缘 (%.1f) 左侧，绝对不触碰" % [c2_aabb.end.x, vsep_rect.position.x])
	var c1_aabb := _get_transformed_global_aabb(c1)
	assert_true(c1_aabb.position.y >= header_rect.end.y,
		"悬停展开中层微拱卡牌顶部 (%.1f) 必须严格位于 HeaderHBox 底部 (%.1f) 以下" % [c1_aabb.position.y, header_rect.end.y])
	assert_true(c2_raw_aabb.position.y >= header_rect.end.y - 3.0,
		"悬停展开顶层牌旋转后顶部 (%.1f) 收敛在 HeaderHBox 底部 (%.1f) 3px 容差安全范围内" % [c2_raw_aabb.position.y, header_rect.end.y])
	assert_true(right_pad.get_global_rect().size.x >= 16.0, "RareDeckRightPad 实际渲染宽度应 >= 16px")

	# 7. 高亮+悬停态对 RiverSection 执行 UIGeometryAuditor 审计 (验证河流区在活跃高亮态下无塌陷/重叠/越界)
	var audit_active := UIGeometryAuditor.audit_tree(river_sec, true)
	if not audit_active.passed:
		for iss in audit_active.issues:
			print("    [几何缺陷-高亮悬停态] ", iss)
	assert_true(audit_active.passed, "Slot 4 高亮 + Slot 5 悬停展开态 RiverSection 必须通过 UIGeometryAuditor 审计")

	# 移出鼠标并确认扇形收敛归位
	slot5._on_mouse_exited()
	await _wait_seconds(board, 0.25)
	assert_false(slot5.is_fan_expanded, "鼠标移出 Slot 5 后必须收起扇形")
	assert_true(absf(c0.rotation) < 0.01 and absf(c2.rotation) < 0.01, "收起后所有 R 牌旋转角必须归 0")

	board.state_machine.cancel_to_idle()
	await _unmount_and_free(board)

# ==============================================================================
# 场景 5: AC-5 真实端到端河流满溢抽 R 牌流程 + 逆向连击/非法注入打压
# ==============================================================================
func test_93_5_e2e_river_overflow_and_stress_resilience() -> void:
	print("  >>> [QA-93-5] AC-5 真实端到端河流满溢抽 R 牌入局 + 高频悬停连击与非法注入打压")
	var fixture := await _mount_board_1080p()
	var board: BoardView = fixture["board"]
	var engine: GameEngine = fixture["engine"]
	var st: GameState = engine.get_state()
	var rare_slot: CardSlot = board.river_slot_nodes[5]

	# 1. 经由 CardZones 合法移入 5 张卡牌填满河流 (保持状态不变量 100% 合法)，再通过真实交互打入第 6 张触发满溢抽 R 牌
	for old_cid in st.river_cards.duplicate():
		CardZones.move_card(st, old_cid, CardInstance.Zone.VORTEX)
	for n in range(5):
		var def := CardDefinition.new()
		def.card_id = StringName("QA_93_FLOW_%d" % n)
		def.primary_color = CardDefinition.CardColor.RED
		def.number_value = n + 1
		var inst := st.create_card_instance(def, -1)
		CardZones.move_card(st, inst.instance_id, CardInstance.Zone.RIVER)
	board.refresh_all()
	await board.get_tree().process_frame
	assert_true(board.river_count_label.text.contains("5 / 5"), "满 5 张后容量文本应显示 5 / 5")

	# 记录即将被抽出的第 1 张 R 牌 ID
	var expected_drawn_rare_id: int = st.river_rare_deck[0]
	var cur_seat: int = st.current_seat_id
	var cur_player: PlayerState = st.get_current_player()
	var hand_card_to_river: int = cur_player.hand[0]

	# 通过状态机真实点击手牌 -> 点击 Slot 4 (第 5 格满溢投放点) 触发真实命令流转
	board.state_machine.on_hand_card_clicked(hand_card_to_river)
	await board.get_tree().process_frame
	assert_true(board.river_slot_nodes[4].is_legal, "满 5 张时点击手牌，Slot 4 必须亮起允许满溢投牌")
	assert_false(rare_slot.is_legal, "满 5 张时 Slot 5 仍绝对禁止高亮")

	board.river_slot_nodes[4].slot_clicked.emit(-1, 4, true)
	# 等待 animate_river_clear (0.35s) 回调触发 refresh_all()
	await _wait_seconds(board, 0.55)

	# 若是 SOLO_GOLEMS 且魔像自动衔接了下一回合，仍可在状态里检查该玩家是否拿到了 R 牌，
	# 以及 Slot 5 此时是否已正确递减为 2 张 R 牌并重分顶/底层边框
	assert_true(cur_player.hand.has(expected_drawn_rare_id), "满溢后玩家 %d 手牌中必须真实获得抽出的 R 牌 (ID=%d)" % [cur_seat, expected_drawn_rare_id])
	assert_equal(rare_slot.stacked_card_views.size(), 2, "满溢抽走 1 张 R 牌后 Slot 5 必须自动重绘为 2 张")

	var post_bot := rare_slot.stacked_card_views[0] as NumberCardView
	var post_top := rare_slot.stacked_card_views[1] as NumberCardView
	assert_false(post_bot.should_draw_rare_inner_frame(), "满溢后新底层牌仍必须关闭内层幻彩")
	assert_false(post_top.should_draw_rare_inner_frame(), "满溢后新顶层牌仍必须关闭内层幻彩")
	_assert_stylebox_uniform_border(post_bot.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat, 1, "满溢后新底层牌")
	_assert_stylebox_uniform_border(post_top.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat, 2, "满溢后新顶层牌")

	# 2. 逆向打压 A：高频交替 mouse_entered / mouse_exited 连击 20 次 + 中途重建
	for _k in range(20):
		rare_slot._on_mouse_entered()
		rare_slot._on_mouse_exited()
	await _wait_seconds(board, 0.25)
	assert_false(rare_slot.is_fan_expanded, "20 次连击后最终状态应安全收起")
	assert_equal(rare_slot.stacked_card_views.size(), 2, "高频连击不得丢失或复制叠放卡牌")
	for cv in rare_slot.stacked_card_views:
		assert_true(is_instance_valid(cv), "高频连击后叠放视图实例必须全部有效")
		assert_true(absf(cv.rotation) < 0.01, "高频连击收起后角度必须归 0")

	# 3. 逆向打压 B：非法高亮/营地高亮/拖放/点击注入对 Slot 5 完全免疫
	rare_slot.set_legal(true)
	assert_false(rare_slot.is_legal, "Slot 5 对 set_legal(true) 必须免疫")
	rare_slot.set_camp_highlight(true)
	assert_false(rare_slot.is_camp_highlight, "Slot 5 对 set_camp_highlight(true) 必须免疫")
	assert_false(rare_slot._can_drop_data(Vector2.ZERO, {"type": "card", "card_id": expected_drawn_rare_id}), "Slot 5 严禁接收任何手牌拖放")
	rare_slot.slot_clicked.emit(-1, 5, true)
	await board.get_tree().process_frame
	assert_true(board.is_inside_tree(), "恶意触发 Slot 5 点击后 BoardView 必须保持稳定不崩溃")

	# 4. 终态再次对 RiverSection 执行 UIGeometryAuditor 几何审计
	var audit_final := UIGeometryAuditor.audit_tree(board.river_container, true)
	if not audit_final.passed:
		for iss in audit_final.issues:
			print("    [几何缺陷-终态] ", iss)
	assert_true(audit_final.passed, "端到端满溢与高压打压结束后 RiverSection 仍必须通过 UIGeometryAuditor 审计")

	await _unmount_and_free(board)
