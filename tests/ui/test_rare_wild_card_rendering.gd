# 万能长角神鹿 (R牌) 表现层渲染防回归自动化测试套件 (Task #75)
class_name TestRareWildCardRendering
extends TestCase

func _init() -> void:
	super._init("【Task #75】万能神鹿 R 牌渲染防回归专项测试")

func run_tests() -> void:
	await test_rare_wild_card_creation_and_rendering()
	await test_board_view_factory_routing()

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

# 1. 验证万能神鹿 R 牌的牌面渲染、角标、颜色与 Tooltip
func test_rare_wild_card_creation_and_rendering() -> void:
	print("  >>> 子测试: 万能神鹿 R 牌正统尊贵渲染与防 0 牌回归")
	var r_def := CardDefinition.new()
	r_def.card_id = &"RARE_WILD_DEER_1"
	r_def.card_type = CardDefinition.CardType.RARE
	r_def.rarity = CardDefinition.Rarity.RARE
	r_def.number_value = 0
	r_def.primary_color = CardDefinition.CardColor.NONE
	r_def.secondary_color = CardDefinition.CardColor.NONE
	
	var r_card := CardInstance.new(999, r_def, 0)
	
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	assert_true(board_scene != null, "BoardView.tscn 必须能够成功加载")
	var board_view: BoardView = board_scene.instantiate()
	await _mount_scene(board_view)
	
	var card_view: Control = board_view.create_card_view_for_instance(r_card)
	assert_true(card_view != null, "视图工厂必须成功创建卡牌视图")
	assert_true(card_view is NumberCardView, "万能神鹿 R 牌必须由 NumberCardView 承载")
	
	await _mount_scene(card_view)
	
	var num_view := card_view as NumberCardView
	assert_true(num_view.is_rare_wild, "is_rare_wild 标志必须为 true")
	
	# 核心断言：角标与中心绝对不能出现数字 0 与灰色点 •
	assert_equal(num_view.corner_num_label.text, "R", "四角角标数值必须为大写字母 R")
	assert_equal(num_view.center_num_label.text, "R", "卡牌中心必须为大写字母 R")
	assert_equal(num_view.bottom_num_label.text, "R", "底部角标数值必须为大写字母 R")
	assert_false(num_view.corner_num_label.text.contains("0"), "四角角标绝不能包含数字 0")
	assert_false(num_view.center_num_label.text.contains("0"), "中心数值绝不能包含数字 0")
	
	assert_true(num_view.corner_suit_label.text != "•", "花色标识绝不能为灰色圆点 •")
	assert_equal(num_view.corner_suit_label.text, "✦", "花色标识必须为尊贵星芒 ✦")
	assert_equal(num_view.bottom_suit_label.text, "✦", "底部花色标识必须为尊贵星芒 ✦")
	
	# Task #75 返工专项：颜色彻底与黄色及五色区分，采用专属全息极光星钻
	var font_color: Color = num_view.corner_num_label.get_theme_color("font_color")
	assert_equal(font_color, ThemeStyles.COLOR_RARE_DIAMOND_WHITE, "R 牌数值文字必须为星钻耀白强反差主光")
	assert_true(font_color != ThemeStyles.COLOR_SUIT_YELLOW, "R 牌文字颜色绝对不能等于黄色手牌颜色")
	assert_true(font_color != ThemeStyles.COLOR_GOLD_ACCENT, "R 牌文字颜色彻底弃用偏黄古金")
	
	var suit_color: Color = num_view.corner_suit_label.get_theme_color("font_color")
	assert_equal(suit_color, ThemeStyles.COLOR_RARE_AURA_CYAN, "R 牌图腾标识必须为极光冰青电光")
	assert_true(suit_color != ThemeStyles.COLOR_SUIT_YELLOW, "R 牌图腾标识绝对不能等于黄色手牌颜色")
	
	# 验证卡牌背景底板为独立暗夜全息底色，彻底区别于浅白羊皮纸
	var sb_style: StyleBox = num_view.bg_panel.get_theme_stylebox("panel")
	assert_true(sb_style is StyleBoxFlat, "底板样式必须为 StyleBoxFlat")
	if sb_style is StyleBoxFlat:
		assert_equal(sb_style.bg_color, ThemeStyles.COLOR_RARE_BG, "R 牌底板必须为深邃星夜暗晶色，杜绝与浅白羊皮纸混淆")
		assert_equal(sb_style.border_color, ThemeStyles.COLOR_RARE_AURA_CYAN, "R 牌边框必须为极光冰青色")
	
	# 验证 Tooltip 规范
	assert_true(num_view.tooltip_text.contains("【稀有卡牌】万能长角神鹿 (R牌)"), "Tooltip 必须包含稀有卡牌规范标题")
	assert_true(num_view.tooltip_text.contains("万能通配"), "Tooltip 必须说明万能通配效果")
	assert_false(num_view.tooltip_text.contains("0"), "Tooltip 绝不能包含数字 0 牌描述")
	
	# 验证拖拽虚影预览
	var drag_data = num_view._get_drag_data(Vector2.ZERO)
	assert_true(drag_data is Dictionary, "拖拽数据必须有效")
	assert_equal(drag_data.get("card_id"), 999, "拖拽卡牌 ID 匹配")
	
	await _unmount_and_free(card_view)
	await _unmount_and_free(board_view)

# 2. 验证视图工厂对各类卡牌的分流正交性
func test_board_view_factory_routing() -> void:
	print("  >>> 子测试: BoardView 工厂针对能力牌与非能力牌的正交分流")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board_view: BoardView = board_scene.instantiate()
	await _mount_scene(board_view)
	
	# 能力牌 -> AbilityCardView
	var ab_def := CardDefinition.new()
	ab_def.card_id = &"ABILITY_HEAL"
	ab_def.card_type = CardDefinition.CardType.ABILITY
	var ab_card := CardInstance.new(801, ab_def, 0)
	var ab_view: Control = board_view.create_card_view_for_instance(ab_card)
	assert_true(ab_view is AbilityCardView, "能力牌必须路由分流至 AbilityCardView")
	ab_view.free()
	
	# 双色牌 -> NumberCardView
	var dual_def := CardDefinition.new()
	dual_def.card_id = &"DUAL_RED_BLUE"
	dual_def.card_type = CardDefinition.CardType.DUAL_COLOR
	dual_def.primary_color = CardDefinition.CardColor.RED
	dual_def.secondary_color = CardDefinition.CardColor.BLUE
	dual_def.number_value = 5
	var dual_card := CardInstance.new(802, dual_def, 0)
	var dual_view: Control = board_view.create_card_view_for_instance(dual_card)
	assert_true(dual_view is NumberCardView, "双色卡牌必须路由分流至 NumberCardView")
	dual_view.free()
	
	# 普通数字牌 -> NumberCardView
	var num_def := CardDefinition.new()
	num_def.card_id = &"NUM_GREEN_3"
	num_def.card_type = CardDefinition.CardType.NUMBER
	num_def.primary_color = CardDefinition.CardColor.GREEN
	num_def.number_value = 3
	var num_card := CardInstance.new(803, num_def, 0)
	var normal_num_view: Control = board_view.create_card_view_for_instance(num_card)
	assert_true(normal_num_view is NumberCardView, "普通数字牌必须路由分流至 NumberCardView")
	normal_num_view.free()
	
	await _unmount_and_free(board_view)
