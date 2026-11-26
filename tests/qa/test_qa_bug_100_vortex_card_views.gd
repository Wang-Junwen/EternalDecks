# tests/qa/test_qa_bug_100_vortex_card_views.gd
# QA 独立黑盒验收套件：Task #100 弃牌区（漩涡）卡牌标准视图复用、交互穿透与 1920x1080 几何审计
class_name TestQABug100VortexCardViews
extends TestCase

const UIGeometryAuditor = preload("res://tests/framework/ui_geometry_auditor.gd")
const BOARD_SCENE = preload("res://scenes/board/BoardView.tscn")

func get_suite_name() -> String:
	return "【QA 独立黑盒验收】Task #100 弃牌区 5 类标准卡牌视图、点击流与 1920x1080 几何审计"

func _mount_1080p(node: Control) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.content_scale_factor = 1.0
		tree.root.size = Vector2i(1920, 1080)
		tree.root.add_child(node)
		node.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		node.position = Vector2.ZERO
		node.size = Vector2(1920, 1080)
		await tree.process_frame
		await tree.process_frame

func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func _wait_frames(count: int = 2) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for _i in range(count):
		await tree.process_frame

func _register_card(state: GameState, inst_id: int, def: CardDefinition) -> int:
	var inst := CardInstance.new()
	inst.instance_id = inst_id
	inst.definition = def
	state.card_instances[inst_id] = inst
	return inst_id

func _make_number_def(id_name: StringName, num: int, color: CardDefinition.CardColor) -> CardDefinition:
	var d := CardDefinition.new()
	d.card_id = id_name
	d.card_type = CardDefinition.CardType.NUMBER
	d.number_value = num
	d.primary_color = color
	d.secondary_color = CardDefinition.CardColor.NONE
	d.rarity = CardDefinition.Rarity.COMMON
	return d

func _make_dual_def(id_name: StringName, num: int, c1: CardDefinition.CardColor, c2: CardDefinition.CardColor) -> CardDefinition:
	var d := CardDefinition.new()
	d.card_id = id_name
	d.card_type = CardDefinition.CardType.DUAL_COLOR
	d.number_value = num
	d.primary_color = c1
	d.secondary_color = c2
	d.rarity = CardDefinition.Rarity.SPECIAL
	return d

func _make_rare_wild_def(id_name: StringName) -> CardDefinition:
	var d := CardDefinition.new()
	d.card_id = id_name
	d.card_type = CardDefinition.CardType.RARE
	d.number_value = 0
	d.primary_color = CardDefinition.CardColor.NONE
	d.secondary_color = CardDefinition.CardColor.NONE
	d.rarity = CardDefinition.Rarity.RARE
	return d

func _make_ability_def(id_name: StringName, ab_id: StringName, desc: String) -> CardDefinition:
	var d := CardDefinition.new()
	d.card_id = id_name
	d.card_type = CardDefinition.CardType.ABILITY
	d.number_value = 0
	d.primary_color = CardDefinition.CardColor.NONE
	d.secondary_color = CardDefinition.CardColor.NONE
	d.rarity = CardDefinition.Rarity.SPECIAL
	d.ability_id = ab_id
	d.description = desc
	return d

func _find_embedded_card_view(btn: Button) -> Control:
	var center := btn.get_node_or_null("CardCenter")
	if center == null or center.get_child_count() == 0:
		return null
	return center.get_child(0) as Control

func _assert_all_controls_ignore_mouse(node: Node, tag: String) -> void:
	if node is Control:
		assert_equal(
			(node as Control).mouse_filter,
			Control.MOUSE_FILTER_IGNORE,
			"%s 内嵌节点 %s 必须设为 MOUSE_FILTER_IGNORE" % [tag, node.name]
		)
	for child in node.get_children():
		_assert_all_controls_ignore_mouse(child, tag)

func _assert_no_white_zero_placeholder(card_view: Control, tag: String) -> void:
	# 递归检查所有 Label，严禁能力卡或营地奖励卡被错误渲染成 "0" 或 "普通牌"
	var stack: Array[Node] = [card_view]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Label:
			var txt := (cur as Label).text.strip_edges()
			assert_true(txt != "0", "%s 绝不得显示占位白字 '0' (节点: %s)" % [tag, cur.name])
			assert_true(txt != "普通牌", "%s 绝不得退化为旧占位文案 '普通牌' (节点: %s)" % [tag, cur.name])
		for child in cur.get_children():
			stack.append(child)

func run() -> void:
	var board: BoardView = BOARD_SCENE.instantiate()
	var engine := GameEngine.new()
	engine.initialize_stage_a(1001)
	await _mount_1080p(board)
	board.setup(engine)
	await _wait_frames(2)

	var st := engine.get_state()
	st.vortex_cards.clear()

	# 构造 5 类代表性卡牌 + 1 张通用能力卡（共 6 张用于同时覆盖 5 类与跨行排版）
	var id_num := _register_card(st, 95001, _make_number_def(&"QA_NUM_BLUE_7", 7, CardDefinition.CardColor.BLUE))
	var id_dual := _register_card(st, 95002, _make_dual_def(&"QA_DUAL_BY_6", 6, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.YELLOW))
	var id_rare := _register_card(st, 95003, _make_rare_wild_def(&"RARE_QA_DEER"))
	var id_ability_heart := _register_card(st, 95004, _make_ability_def(&"QA_AB_HEART", &"ABILITY_REFRESH_HEART", "恢复 1 颗已消耗的心心"))
	var id_camp := _register_card(st, 95005, CardFactory.get_camp_reward_definition())
	var id_ability_generic := _register_card(st, 95006, _make_ability_def(&"QA_AB_MEDUSA", &"ABILITY_MEDUSA_RECOVER", "从漩涡检索 1 张稀有 R 牌"))

	var five_ids: Array[int] = [id_num, id_dual, id_rare, id_ability_heart, id_camp]
	for cid in five_ids:
		st.vortex_cards.append(cid)

	# =========================================================================
	# 维度 1 & 2：端到端入口（VortexSlot 信号）+ 5 类卡牌标准视图与交互穿透核查
	# =========================================================================
	print("  >>> [QA-100-01] 从 BoardView.vortex_slot 真实入口打开弃牌区，核查 5 类标准卡牌视图")
	assert_true(board.vortex_slot != null, "BoardView 必须挂载 VortexSlot")
	board.vortex_slot.inspect_requested.emit()
	await _wait_frames(3)

	var dlg: VortexInspectDialog = board.vortex_inspect_dialog
	assert_true(dlg != null, "触发 inspect_requested 后必须创建 VortexInspectDialog")
	assert_true(dlg.visible, "VortexInspectDialog 必须处于可见状态")
	assert_equal(dlg.cards_grid.columns, 5, "弃牌区网格必须为 5 列布局")
	assert_equal(dlg.cards_grid.get_child_count(), 5, "弃牌区必须完整渲染 5 类卡牌")
	assert_false(dlg.empty_hint_label.visible, "有卡牌时空提示必须隐藏")

	var expected_views := [
		{"tag": "普通数字牌(蓝7)", "id": id_num, "is_ability": false},
		{"tag": "双色牌(蓝黄6)", "id": id_dual, "is_ability": false},
		{"tag": "万能R牌", "id": id_rare, "is_ability": false},
		{"tag": "永恒者能力卡(涌潮之泉)", "id": id_ability_heart, "is_ability": true},
		{"tag": "营地奖励卡", "id": id_camp, "is_ability": false},
	]

	var clicked_ids: Array[int] = []
	var on_selected := func(cid: int):
		clicked_ids.append(cid)
	dlg.card_selected.connect(on_selected)

	for i in range(expected_views.size()):
		var spec: Dictionary = expected_views[i]
		var tag: String = spec["tag"]
		var btn := dlg.cards_grid.get_child(i) as Button
		assert_true(btn != null, "%s 外层节点必须为 Button" % tag)
		assert_equal(btn.mouse_filter, Control.MOUSE_FILTER_STOP, "%s 外层 Button 必须拦截鼠标事件" % tag)
		assert_true(btn.tooltip_text.strip_edges() != "", "%s 外层 Button 必须透传非空 Tooltip" % tag)

		var cv := _find_embedded_card_view(btn)
		assert_true(cv != null, "%s 内部必须嵌入标准卡牌视图" % tag)
		assert_false(cv.get("is_interactive"), "%s 内嵌卡牌视图 is_interactive 必须为 false" % tag)
		_assert_all_controls_ignore_mouse(cv, tag)

		if spec["is_ability"]:
			assert_true(cv is AbilityCardView, "%s 必须实例化为 AbilityCardView" % tag)
			var av := cv as AbilityCardView
			assert_equal(av.title_label.text, "涌潮之泉", "能力卡标题必须渲染正确")
			assert_equal(av.icon_label.text, "♥", "能力卡图标必须渲染正确")
			assert_true(btn.tooltip_text.contains("涌潮之泉"), "能力卡 Tooltip 必须包含能力名")
			_assert_no_white_zero_placeholder(av, tag)
		else:
			assert_true(cv is NumberCardView, "%s 必须实例化为 NumberCardView" % tag)
			var nv := cv as NumberCardView
			if i == 0:
				assert_equal(nv.number_value, 7, "普通数字牌数值应为 7")
				assert_equal(nv.primary_color, CardDefinition.CardColor.BLUE, "普通数字牌主色应为蓝色")
				assert_equal(nv.secondary_color, CardDefinition.CardColor.NONE, "普通数字牌副色应为 NONE")
				assert_equal(nv.center_num_label.text, "7", "普通数字牌中心文本应为 7")
				assert_equal(nv.corner_suit_label.text, ThemeStyles.get_suit_symbol(CardDefinition.CardColor.BLUE), "普通数字牌花色角标应为蓝菱形")
				assert_equal(nv.center_num_label.get_theme_color("font_color"), ThemeStyles.get_suit_color(CardDefinition.CardColor.BLUE), "普通数字牌字体颜色应为蓝色而非白字")
			elif i == 1:
				assert_equal(nv.number_value, 6, "双色牌数值应为 6")
				assert_equal(nv.primary_color, CardDefinition.CardColor.BLUE, "双色牌主色应为蓝")
				assert_equal(nv.secondary_color, CardDefinition.CardColor.YELLOW, "双色牌副色应为黄")
				assert_equal(nv.bottom_suit_label.text, ThemeStyles.get_suit_symbol(CardDefinition.CardColor.YELLOW), "双色牌右下副色符号应为黄圆点")
				assert_equal(nv.bottom_suit_label.get_theme_color("font_color"), ThemeStyles.get_suit_color(CardDefinition.CardColor.YELLOW), "双色牌右下副色颜色应为黄色")
				assert_true(btn.tooltip_text.contains("双色牌"), "双色牌 Tooltip 必须包含双色提示")
			elif i == 2:
				assert_true(nv.is_rare_wild, "万能 R 牌视图 is_rare_wild 必须为 true")
				assert_equal(nv.center_num_label.text, "R", "万能 R 牌中心必须显示 R")
				assert_equal(nv.corner_suit_label.text, "✦", "万能 R 牌角标必须显示星钻符号")
				assert_true(nv.suppress_aura_glow, "弃牌区内嵌 R 牌必须抑制外溢出光晕")
				assert_true(btn.tooltip_text.contains("R牌"), "万能 R 牌 Tooltip 必须包含 R牌 说明")
			elif i == 4:
				assert_true(nv.is_camp_reward, "营地奖励卡视图 is_camp_reward 必须为 true")
				assert_equal(nv.center_num_label.text, "⛺", "营地奖励卡中心必须显示 ⛺")
				assert_equal(nv.corner_suit_label.text, "营地", "营地奖励卡角标必须显示 营地")
				assert_true(btn.tooltip_text.contains("营地奖励卡"), "营地奖励卡 Tooltip 必须包含营地说明")
				_assert_no_white_zero_placeholder(nv, tag)

		# 黑盒点击外层 Button 验证信号透传
		btn.pressed.emit()

	assert_equal(clicked_ids.size(), 5, "依次点击 5 张卡牌外层 Button 必须触发 5 次 card_selected")
	for i in range(5):
		assert_equal(clicked_ids[i], five_ids[i], "第 %d 次点击的 card_id 必须精确匹配" % i)

	# =========================================================================
	# 维度 3：1920x1080 视口 UI 几何审计 + 5 列跨行排版不截断不溢出
	# =========================================================================
	print("  >>> [QA-100-02] 1920x1080 视口 UIGeometryAuditor 扫描与 5 列跨行排版几何验证")
	# 再追加第 6 张通用能力卡 + 6 张额外混合牌（共 12 张，跨 3 行）检验换行与滚动容器边界
	st.vortex_cards.append(id_ability_generic)
	for extra_i in range(6):
		var extra_id := _register_card(st, 95100 + extra_i, _make_number_def(StringName("QA_EXTRA_%d" % extra_i), (extra_i % 9) + 1, CardDefinition.CardColor.GREEN))
		st.vortex_cards.append(extra_id)

	board.open_vortex_inspect(false, false)
	await _wait_frames(3)
	assert_equal(dlg.cards_grid.get_child_count(), 12, "12 张弃牌必须全部渲染进网格")

	# 额外验证第 6 张通用能力卡（非涌潮之泉）也不显示白字 0
	var btn_gen_ab := dlg.cards_grid.get_child(5) as Button
	var cv_gen_ab := _find_embedded_card_view(btn_gen_ab)
	assert_true(cv_gen_ab is AbilityCardView, "通用能力卡也必须实例化为 AbilityCardView")
	assert_true(btn_gen_ab.tooltip_text.contains("漩涡检索"), "通用能力卡 Tooltip 必须透传描述")
	_assert_no_white_zero_placeholder(cv_gen_ab, "通用能力卡")

	# 等待打开动画完毕（0.18s）后做精确全局矩形审计
	var tree := Engine.get_main_loop() as SceneTree
	await tree.create_timer(0.25).timeout
	await _wait_frames(2)

	var geo_res := UIGeometryAuditor.audit_tree(board, true)
	if not geo_res.passed:
		for iss in geo_res.issues:
			print("    ⚠️ 几何审计发现缺陷: ", iss)
	assert_true(geo_res.passed, "1920x1080 视口下打开 12 张牌弃牌区弹窗不得存在塌陷/重叠/越界")

	# 验证 5 列排版几何精确对齐且无水平截断溢出
	var scroll := dlg.cards_grid.get_parent() as ScrollContainer
	assert_true(scroll != null, "CardsGrid 必须位于 ScrollContainer 内")
	var scroll_rect := scroll.get_global_rect()
	var panel_rect := dlg.panel.get_global_rect()

	assert_true(panel_rect.position.x >= 0.0 and panel_rect.end.x <= 1920.0, "弹窗水平位置必须完整位于 1920 视口内")
	assert_true(panel_rect.position.y >= 0.0 and panel_rect.end.y <= 1080.0, "弹窗垂直位置必须完整位于 1080 视口内")

	var first_row_rects: Array[Rect2] = []
	for col in range(5):
		var b := dlg.cards_grid.get_child(col) as Button
		var br := b.get_global_rect()
		first_row_rects.append(br)
		assert_true(br.position.x >= scroll_rect.position.x - 1.0, "第 %d 列按钮左边界不得溢出 ScrollContainer" % col)
		assert_true(br.end.x <= scroll_rect.end.x + 1.0, "第 %d 列按钮右边界不得被 ScrollContainer 水平截断 (btn_end=%.1f, scroll_end=%.1f)" % [col, br.end.x, scroll_rect.end.x])
		assert_true(br.end.x <= panel_rect.end.x + 1.0, "第 %d 列按钮不得超出弹窗面板右边界" % col)
		if col > 0:
			assert_true(abs(br.position.y - first_row_rects[0].position.y) <= 2.0, "前 5 张卡牌必须在同一水平行")
			assert_true(br.position.x > first_row_rects[col - 1].end.x - 1.0, "第 %d 列与第 %d 列不得水平重叠" % [col, col - 1])

	# 验证第 6 张（索引 5）正确换到第 2 行第 0 列
	var row2_col0 := (dlg.cards_grid.get_child(5) as Button).get_global_rect()
	assert_true(row2_col0.position.y > first_row_rects[0].end.y - 1.0, "第 6 张卡牌必须正确换行至第 2 行")
	assert_true(abs(row2_col0.position.x - first_row_rects[0].position.x) <= 2.0, "第 2 行第 0 列必须与第 1 行第 0 列左对齐")

	# =========================================================================
	# 维度 4：选择检索模式（美杜莎 R 牌过滤）+ 逆向破坏与边界打压
	# =========================================================================
	print("  >>> [QA-100-03] 验证美杜莎检索模式 (filter_rare_only=true) 与逆向边界打压")
	clicked_ids.clear()
	board.open_vortex_inspect(true, true)
	await _wait_frames(2)

	assert_equal(dlg.cards_grid.get_child_count(), 1, "仅筛选稀有 R 牌模式下必须仅展示 1 张 R 牌")
	var rare_btn := dlg.cards_grid.get_child(0) as Button
	var rare_cv := _find_embedded_card_view(rare_btn)
	assert_true(rare_cv is NumberCardView and (rare_cv as NumberCardView).is_rare_wild, "检索模式下 R 牌也必须复用 NumberCardView")
	rare_btn.pressed.emit()
	await tree.create_timer(0.18).timeout
	await _wait_frames(1)
	assert_equal(clicked_ids.size(), 1, "检索模式点击 R 牌必须触发 card_selected")
	assert_equal(clicked_ids[0], id_rare, "检索模式必须返回正确的 R 牌 ID")
	assert_false(dlg.visible, "选择模式下点击卡牌后弹窗必须自动关闭")

	# 边界打压 1：空弃牌区 + 高频反复开关
	st.vortex_cards.clear()
	for _round in range(3):
		board.open_vortex_inspect(false, false)
		await _wait_frames(1)
		dlg.close_btn.pressed.emit()
		await _wait_frames(1)
	board.open_vortex_inspect(false, false)
	await _wait_frames(2)
	assert_equal(dlg.cards_grid.get_child_count(), 0, "空弃牌区网格必须为 0 项")
	assert_true(dlg.empty_hint_label.visible, "空弃牌区必须展示空提示")

	# 边界打压 2：脏数据（无效 card_id 夹杂合法卡牌）容错
	st.vortex_cards.append(999999)
	st.vortex_cards.append(id_camp)
	st.vortex_cards.append(-1)
	st.vortex_cards.append(id_ability_heart)
	board.open_vortex_inspect(false, false)
	await _wait_frames(2)
	assert_equal(dlg.cards_grid.get_child_count(), 2, "夹杂无效 card_id 时必须安全跳过且正确渲染 2 张合法卡牌")

	dlg.card_selected.disconnect(on_selected)
	await _unmount_and_free(board)
