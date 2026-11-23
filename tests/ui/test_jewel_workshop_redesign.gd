# 【任务 #72】宝石工坊 UI 重新设计专项测试
# 验证点：
# 1. 取消顶部孤立 8/8 宝石展示 (JewelCountLabel 与 JewelGrid 隐藏)
# 2. 8 大配方 2x4 双列网格 (从上到下、从左到右：左列 1~4，右列 5~8)
# 3. 宝石 UI 与配方融合：每个配方按钮内嵌一颗宝石 ResourceToken，消耗后变暗/凹槽态
# 4. 配方 8 专属：除了宝石 UI 额外内嵌醒目的金黄色星星 UI ★
# 5. 配方 Title 极致精简：去除“配方x”，配方 4 修复伪规则仅保留“异色 3 张”
class_name TestJewelWorkshopRedesign
extends TestCase

func _init() -> void:
	super._init("【任务 #72】宝石工坊 UI 重新设计专项测试")

func run_tests() -> void:
	await test_isolated_jewel_display_hidden()
	await test_recipe_2x4_columns_layout()
	await test_recipe_titles_simplified_and_recipe4_fix()
	await test_jewel_ui_embedded_in_recipes_and_state_sync()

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

## 1. 验证取消顶部孤立 8/8 宝石展示
func test_isolated_jewel_display_hidden() -> void:
	print("  >>> 子测试 1: 验证取消顶部孤立 8/8 宝石展示")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	
	assert_true(board.jewel_count_label != null, "JewelCountLabel 节点应存在以保逻辑兼容")
	assert_false(board.jewel_count_label.visible, "JewelCountLabel 必须在视口中隐藏，取消多余孤立文字")
	
	assert_true(board.jewel_grid != null, "JewelGrid 节点应存在以保兼容")
	assert_false(board.jewel_grid.visible, "JewelGrid 必须在视口中隐藏，取消孤立的 8 颗代币托盘")
	
	await _unmount_and_free(board)

## 2. 验证 8 大配方 2x4 双列网格 (从上到下、从左到右：左列 1~4，右列 5~8)
func test_recipe_2x4_columns_layout() -> void:
	print("  >>> 子测试 2: 验证 8 大配方从上到下、从左到右双列排布")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	
	var left_col = board.find_child("LeftCol", true, false) as VBoxContainer
	var right_col = board.find_child("RightCol", true, false) as VBoxContainer
	assert_true(left_col != null, "工坊左列容器 LeftCol 必须存在")
	assert_true(right_col != null, "工坊右列容器 RightCol 必须存在")
	
	# 左列自上而下应为 配方 1、2、3、4
	assert_equal(left_col.get_child_count(), 4, "左列容器必须严格包含 4 个配方按钮")
	assert_equal(left_col.get_child(0).name, "BtnRecipe1", "左列第 1 项必须为 BtnRecipe1")
	assert_equal(left_col.get_child(1).name, "BtnRecipe2", "左列第 2 项必须为 BtnRecipe2")
	assert_equal(left_col.get_child(2).name, "BtnRecipe3", "左列第 3 项必须为 BtnRecipe3")
	assert_equal(left_col.get_child(3).name, "BtnRecipe4", "左列第 4 项必须为 BtnRecipe4")
	
	# 右列自上而下应为 配方 5、6、7、8
	assert_equal(right_col.get_child_count(), 4, "右列容器必须严格包含 4 个配方按钮")
	assert_equal(right_col.get_child(0).name, "BtnRecipe5", "右列第 1 项必须为 BtnRecipe5")
	assert_equal(right_col.get_child(1).name, "BtnRecipe6", "右列第 2 项必须为 BtnRecipe6")
	assert_equal(right_col.get_child(2).name, "BtnRecipe7", "右列第 3 项必须为 BtnRecipe7")
	assert_equal(right_col.get_child(3).name, "BtnRecipe8", "右列第 4 项必须为 BtnRecipe8")
	
	await _unmount_and_free(board)

## 3. 验证配方 Title 极致精简与配方 4 伪规则修正
func test_recipe_titles_simplified_and_recipe4_fix() -> void:
	print("  >>> 子测试 3: 验证配方 Title 精简与配方 4 伪规则清除")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	
	var btn1: Button = board.recipe_buttons[RuleEngine.RECIPE_1]
	var btn2: Button = board.recipe_buttons[RuleEngine.RECIPE_2]
	var btn3: Button = board.recipe_buttons[RuleEngine.RECIPE_3]
	var btn4: Button = board.recipe_buttons[RuleEngine.RECIPE_4]
	var btn5: Button = board.recipe_buttons[RuleEngine.RECIPE_5]
	var btn6: Button = board.recipe_buttons[RuleEngine.RECIPE_6]
	var btn7: Button = board.recipe_buttons[RuleEngine.RECIPE_7]
	var btn8: Button = board.recipe_buttons[RuleEngine.RECIPE_8]
	
	assert_equal(btn1.text, "任意 2 张", "配方 1 title 必须为'任意 2 张'")
	assert_equal(btn2.text, "任意 3 张", "配方 2 title 必须为'任意 3 张'")
	assert_equal(btn3.text, "同色 3 张", "配方 3 title 必须为'同色 3 张'")
	assert_equal(btn4.text, "异色 3 张", "配方 4 title 必须为'异色 3 张'")
	assert_false(btn4.text.contains("复原"), "配方 4 严禁保留任何'复原翻面心心'字样")
	assert_false(btn4.tooltip_text.contains("复原"), "配方 4 Tooltip 严禁保留任何'复原'伪规则")
	assert_equal(btn5.text, "1 或 9 (1张)", "配方 5 title 必须为'1 或 9 (1张)'")
	assert_equal(btn6.text, "同数 2 张", "配方 6 title 必须为'同数 2 张'")
	assert_equal(btn7.text, "同数 3 张", "配方 7 title 必须为'同数 3 张'")
	assert_equal(btn8.text, "1・5・9 ★", "配方 8 title 必须为'1・5・9 ★'")
	
	# 确保所有按钮均不再含有“配方x”前缀
	for r_id in RuleEngine.ALL_RECIPES:
		var btn: Button = board.recipe_buttons[r_id]
		assert_false(btn.text.begins_with("配方"), "配方按钮标题严禁含有'配方'前缀: %s" % btn.text)
	
	await _unmount_and_free(board)

## 4. 验证宝石 UI 与星星 UI 内嵌融合与消耗状态机联动
func test_jewel_ui_embedded_in_recipes_and_state_sync() -> void:
	print("  >>> 子测试 4: 验证宝石与星星 UI 内嵌及消耗状态机联动")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	
	# 验证全部 8 个配方均内嵌一颗宝石 ResourceToken
	assert_equal(board.jewel_token_nodes.size(), 8, "jewel_token_nodes 必须包含 8 颗配方内嵌宝石")
	for i in range(8):
		var r_id: StringName = RuleEngine.ALL_RECIPES[i]
		var btn: Button = board.recipe_buttons[r_id]
		var tok: ResourceToken = btn.get_node_or_null("JewelToken") as ResourceToken
		assert_true(tok != null, "配方 %s 必须内嵌 JewelToken 节点" % r_id)
		assert_equal(tok.token_type, ResourceToken.TokenType.JEWEL, "内嵌代币类型必须为 JEWEL")
		assert_true(tok.is_active, "未消耗状态下宝石必须处于可用亮绿态")
		assert_equal(tok.mouse_filter, Control.MOUSE_FILTER_IGNORE, "内嵌宝石鼠标滤镜必须为 IGNORE 以免阻断按钮点击")
	
	# 验证配方 8 额外内嵌一颗金色星星 ResourceToken
	var btn8: Button = board.recipe_buttons[RuleEngine.RECIPE_8]
	var star_tok: ResourceToken = btn8.get_node_or_null("StarToken") as ResourceToken
	assert_true(star_tok != null, "配方 8 必须额外内嵌金黄色星星 StarToken 节点")
	assert_equal(star_tok.token_type, ResourceToken.TokenType.STAR, "内嵌星星代币类型必须为 STAR")
	assert_true(star_tok.is_active, "未消耗状态下星星必须处于可用亮金态")
	assert_equal(star_tok.mouse_filter, Control.MOUSE_FILTER_IGNORE, "内嵌星星鼠标滤镜必须为 IGNORE")
	
	# 模拟使用配方 1 与配方 8
	var st: GameState = engine.get_state()
	st.used_recipes.append(RuleEngine.RECIPE_1)
	st.used_recipes.append(RuleEngine.RECIPE_8)
	
	board.refresh_all()
	
	var btn1: Button = board.recipe_buttons[RuleEngine.RECIPE_1]
	var j_tok1: ResourceToken = btn1.get_node_or_null("JewelToken") as ResourceToken
	assert_true(btn1.disabled, "已消耗配方 1 按钮必须处于禁用态")
	assert_false(j_tok1.is_active, "已消耗配方 1 内嵌宝石必须变为暗色凹槽态")
	
	var j_tok8: ResourceToken = btn8.get_node_or_null("JewelToken") as ResourceToken
	assert_true(btn8.disabled, "已消耗配方 8 按钮必须处于禁用态")
	assert_false(j_tok8.is_active, "已消耗配方 8 内嵌宝石必须变为暗色凹槽态")
	assert_false(star_tok.is_active, "已消耗配方 8 内嵌星星必须变为暗色凹槽态")
	
	# 未消耗的配方 2 依然保持亮绿
	var btn2: Button = board.recipe_buttons[RuleEngine.RECIPE_2]
	var j_tok2: ResourceToken = btn2.get_node_or_null("JewelToken") as ResourceToken
	assert_true(j_tok2.is_active, "未消耗配方 2 内嵌宝石必须依然保持亮绿可用")
	
	await _unmount_and_free(board)
