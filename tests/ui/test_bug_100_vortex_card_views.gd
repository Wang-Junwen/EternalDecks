# tests/ui/test_bug_100_vortex_card_views.gd
# Bug #100 (弃牌区-卡牌展示有错误) UI 防回归测试
# 验证普通数字牌、双色牌、R 牌、能力卡、营地奖励卡在 VortexInspectDialog 中均正确实例化为标准卡牌视图
class_name TestBug100VortexCardViews
extends TestCase

const VortexInspectDialog = preload("res://scenes/ui/VortexInspectDialog.gd")

func get_suite_name() -> String:
	return "【Bug #100】弃牌区标准卡牌视图复用防回归测试"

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

func _make_card_instance(st: GameState, cid: int, def: CardDefinition) -> CardInstance:
	var inst := CardInstance.new(cid, def, -1)
	inst.current_zone = CardInstance.Zone.VORTEX
	st.card_instances[cid] = inst
	st.vortex_cards.append(cid)
	return inst

func _find_embedded_card_view(btn: Button) -> Control:
	var center := btn.get_node_or_null("CardCenter")
	if center != null and center.get_child_count() > 0:
		return center.get_child(0) as Control
	return null

func _assert_all_controls_mouse_ignore(node: Node, label: String) -> void:
	if node is Control:
		assert_equal((node as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE,
			"%s 节点 %s 的 mouse_filter 必须为 MOUSE_FILTER_IGNORE" % [label, node.name])
	for child in node.get_children():
		_assert_all_controls_mouse_ignore(child, label)

func run() -> void:
	var dialog := VortexInspectDialog.new()
	await _mount_scene(dialog)

	var engine := GameEngine.new()
	engine.initialize_stage_a(100)
	var st: GameState = engine.get_state()
	st.vortex_cards.clear()

	# 构造全部 5 类卡牌并注入弃牌区
	var base_id := 91000

	# 1. 普通数字牌 (红 4)
	var def_num := CardDefinition.new()
	def_num.card_id = &"TEST_NUM_RED_4"
	def_num.card_type = CardDefinition.CardType.NUMBER
	def_num.number_value = 4
	def_num.primary_color = CardDefinition.CardColor.RED
	_make_card_instance(st, base_id + 1, def_num)

	# 2. 双色牌 (红 + 绿 5)
	var def_dual := CardDefinition.new()
	def_dual.card_id = &"TEST_DUAL_RG_5"
	def_dual.card_type = CardDefinition.CardType.DUAL_COLOR
	def_dual.number_value = 5
	def_dual.primary_color = CardDefinition.CardColor.RED
	def_dual.secondary_color = CardDefinition.CardColor.GREEN
	_make_card_instance(st, base_id + 2, def_dual)

	# 3. 稀有万能神鹿 R 牌
	var def_rare := CardDefinition.new()
	def_rare.card_id = &"RARE_TEST_WILD"
	def_rare.card_type = CardDefinition.CardType.RARE
	def_rare.rarity = CardDefinition.Rarity.RARE
	_make_card_instance(st, base_id + 3, def_rare)

	# 4. 能力卡 (涌潮之泉)
	var def_ability := CardDefinition.new()
	def_ability.card_id = &"TEST_ABILITY_HEART"
	def_ability.card_type = CardDefinition.CardType.ABILITY
	def_ability.ability_id = &"ABILITY_REFRESH_HEART"
	def_ability.description = "打出时恢复 1 颗已消耗的心心"
	_make_card_instance(st, base_id + 4, def_ability)

	# 5. 营地奖励卡
	var def_camp := CardDefinition.new()
	def_camp.card_id = CardDefinition.CAMP_REWARD_DEF_ID
	def_camp.card_type = CardDefinition.CardType.CAMP_REWARD
	_make_card_instance(st, base_id + 5, def_camp)

	dialog.open_dialog(engine, false, false)

	print("  >>> 子测试 1: 验证弹窗网格列数与 5 张卡牌按钮外壳尺寸")
	assert_equal(dialog.cards_grid.columns, 5, "弃牌区网格列数应为 5 以容纳标准尺寸卡牌")
	assert_equal(dialog.cards_grid.get_child_count(), 5, "弃牌区必须完整渲染 5 张卡牌")

	var widgets: Array[Button] = []
	for i in range(5):
		var btn := dialog.cards_grid.get_child(i) as Button
		assert_not_null(btn, "第 %d 项外层交互壳必须为 Button" % i)
		assert_equal(btn.custom_minimum_size, ThemeStyles.CARD_SIZE_SLOT, "外层 Button 尺寸必须匹配 CARD_SIZE_SLOT")
		assert_equal(btn.mouse_filter, Control.MOUSE_FILTER_STOP, "外层 Button 必须接收鼠标事件")
		widgets.append(btn)

	print("  >>> 子测试 2: 验证普通数字牌渲染花色颜色与数值")
	var v_num := _find_embedded_card_view(widgets[0]) as NumberCardView
	assert_not_null(v_num, "普通数字牌必须实例化为 NumberCardView")
	assert_equal(v_num.center_num_label.text, "4", "普通数字牌中心数字应为 4")
	assert_equal(v_num.corner_suit_label.text, ThemeStyles.get_suit_symbol(CardDefinition.CardColor.RED), "普通数字牌角标花色应为红色符号")
	assert_equal(v_num.center_num_label.get_theme_color("font_color"), ThemeStyles.get_suit_color(CardDefinition.CardColor.RED), "普通数字牌必须渲染红色花色而非纯白")
	assert_false(v_num.is_interactive, "弃牌区内嵌数字牌必须禁用交互")
	assert_true(widgets[0].tooltip_text.contains("数字牌"), "普通数字牌 Tooltip 必须透传至外层 Button")
	_assert_all_controls_mouse_ignore(v_num, "普通数字牌")

	print("  >>> 子测试 3: 验证双色牌渲染主副双色")
	var v_dual := _find_embedded_card_view(widgets[1]) as NumberCardView
	assert_not_null(v_dual, "双色牌必须实例化为 NumberCardView")
	assert_equal(v_dual.primary_color, CardDefinition.CardColor.RED, "双色牌主色应为红")
	assert_equal(v_dual.secondary_color, CardDefinition.CardColor.GREEN, "双色牌副色应为绿")
	assert_equal(v_dual.bottom_suit_label.text, ThemeStyles.get_suit_symbol(CardDefinition.CardColor.GREEN), "双色牌底角应显示副色符号")
	assert_true(widgets[1].tooltip_text.contains("双色牌"), "双色牌 Tooltip 必须透传至外层 Button")
	_assert_all_controls_mouse_ignore(v_dual, "双色牌")

	print("  >>> 子测试 4: 验证稀有 R 牌渲染标准 R 牌视图并抑制外溢出光晕")
	var v_rare := _find_embedded_card_view(widgets[2]) as NumberCardView
	assert_not_null(v_rare, "R 牌必须实例化为 NumberCardView")
	assert_true(v_rare.is_rare_wild, "R 牌视图必须处于 is_rare_wild 状态")
	assert_equal(v_rare.center_num_label.text, "R", "R 牌中心文字应为 R")
	assert_true(v_rare.suppress_aura_glow, "R 牌在弃牌区中必须抑制外溢出光晕")
	assert_true(widgets[2].tooltip_text.contains("稀有卡牌"), "R 牌 Tooltip 必须透传至外层 Button")
	_assert_all_controls_mouse_ignore(v_rare, "稀有 R 牌")

	print("  >>> 子测试 5: 验证能力卡渲染为 AbilityCardView 而非白字 0")
	var v_ability := _find_embedded_card_view(widgets[3]) as AbilityCardView
	assert_not_null(v_ability, "能力卡必须实例化为 AbilityCardView")
	assert_equal(v_ability.title_label.text, "涌潮之泉", "能力卡标题必须正确显示而非 0")
	assert_equal(v_ability.icon_label.text, "♥", "能力卡图标必须正确显示")
	assert_false(v_ability.is_interactive, "弃牌区内嵌能力卡必须禁用交互")
	assert_true(widgets[3].tooltip_text.contains("涌潮之泉"), "能力卡 Tooltip 必须透传至外层 Button")
	_assert_all_controls_mouse_ignore(v_ability, "能力卡")

	print("  >>> 子测试 6: 验证营地奖励卡渲染为营地专属样式而非白字 0")
	var v_camp := _find_embedded_card_view(widgets[4]) as NumberCardView
	assert_not_null(v_camp, "营地奖励卡必须实例化为 NumberCardView")
	assert_true(v_camp.is_camp_reward, "营地奖励卡视图必须处于 is_camp_reward 状态")
	assert_equal(v_camp.center_num_label.text, "⛺", "营地奖励卡中心应显示 ⛺ 而非 0")
	assert_equal(v_camp.corner_suit_label.text, "营地", "营地奖励卡角标应显示 营地")
	assert_true(widgets[4].tooltip_text.contains("营地奖励卡"), "营地奖励卡 Tooltip 必须透传至外层 Button")
	_assert_all_controls_mouse_ignore(v_camp, "营地奖励卡")

	print("  >>> 子测试 7: 验证 5 类卡牌外层按钮点击信号回调完整")
	var clicked_ids: Array[int] = []
	dialog.card_selected.connect(func(cid: int): clicked_ids.append(cid))
	for btn in widgets:
		btn.emit_signal("pressed")
	assert_equal(clicked_ids.size(), 5, "点击全部 5 张卡牌必须发射 5 次 card_selected 信号")
	for i in range(5):
		assert_equal(clicked_ids[i], base_id + i + 1, "第 %d 张卡牌发射的 card_id 必须一致" % i)

	await _unmount_and_free(dialog)
