# ==============================================================================
# 《Eternal Decks》独立质量验收与极端打压测试套件 (QA Acceptance & Stress Suite)
# 针对 Vikunja Task #72【优化】宝石工坊-UI重新设计进行全面客观质量验收
# 覆盖要点：
# 1. 取消孤立 8/8 宝石展示与紧凑工坊面板验收 (JewelCountLabel / JewelGrid 隐藏)
# 2. 2x4 双列从上到下、从左到右严格排布核验 (左列 1~4，右列 5~8)
# 3. 宝石 UI 与配方深度融合及状态机联动 (8 个配方均内嵌 JewelToken，消耗即暗石)
# 4. 配方 8 专属金黄色星星 UI ★ (StarToken 嵌入与同步联动消耗)
# 5. 标题极致精简与配方 4 纠偏 (去除“配方”前缀，配方 4 无“复原翻面心心”伪规则)
# 6. 端到端连续合成极限打压 (配方 1 -> 配方 4 -> 配方 8 连环合成与星 4 激活)
# 7. 全配方消耗耗尽极限打压与高频刷新防泄漏 (50 次连击无多余代币节点泄漏)
# 8. 交互穿透与配方切换状态机防御 (代币不挡点击、配方切换自如)
# ==============================================================================
class_name TestQATask72WorkshopRedesign
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super._init("【QA-72】宝石工坊 UI 重新设计与配方代币融合深度验收打压")

func run_tests() -> void:
	print("=================================================================")
	print("【QA 独立质量验收】Task #72 宝石工坊 UI 重新设计全景与边界打压测试")
	print("=================================================================")
	await test_qa_72_1_isolated_jewel_display_hidden_and_compact_layout()
	await test_qa_72_2_recipe_2x4_columns_vertical_order_verification()
	await test_qa_72_3_jewel_tokens_embedded_and_dynamic_flip()
	await test_qa_72_4_recipe_8_star_token_embedded_and_sync()
	await test_qa_72_5_title_simplification_and_recipe4_strict_audit()
	await test_qa_72_6_continuous_crafting_stress_and_state_sync()
	await test_qa_72_7_all_recipes_exhaustion_and_refresh_memory_stability()
	await test_qa_72_8_click_penetration_and_craft_mode_switching_defense()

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

func _add_test_card(st: GameState, seat_id: int, color: int, number: int) -> int:
	var def := CardDefinition.new()
	def.card_type = CardDefinition.CardType.NUMBER
	def.primary_color = color
	def.number_value = number
	var inst: CardInstance = st.create_card_instance(def, seat_id)
	CardZones.move_card(st, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst.instance_id

## 1. 取消孤立 8/8 宝石展示与紧凑工坊面板验收
func test_qa_72_1_isolated_jewel_display_hidden_and_compact_layout() -> void:
	print("  >>> [QA-72-1] 取消孤立 8/8 宝石展示与紧凑工坊面板验收")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	
	# 验证 JewelCountLabel 节点和 JewelGrid 节点必须在视口中强制隐藏
	assert_true(board.jewel_count_label != null, "JewelCountLabel 节点句柄必须有效")
	assert_false(board.jewel_count_label.visible, "JewelCountLabel 文本必须完全隐藏 (visible == false)")
	
	assert_true(board.jewel_grid != null, "JewelGrid 节点句柄必须有效")
	assert_false(board.jewel_grid.visible, "JewelGrid 托盘必须完全隐藏 (visible == false)")
	
	# 检查工坊外层布局容器 LeftJewelWorkshop 必须可见且结构紧凑
	var workshop_panel: Control = board.find_child("LeftJewelWorkshop", true, false) as Control
	assert_true(workshop_panel != null, "LeftJewelWorkshop 面板必须存在")
	assert_true(workshop_panel.visible, "LeftJewelWorkshop 面板本身必须正常展示")
	
	var recipe_box: Control = board.find_child("RecipeBox", true, false) as Control
	assert_true(recipe_box != null, "RecipeBox 配方容器必须存在")
	assert_true(recipe_box.visible, "RecipeBox 必须正常展示")
	
	await _unmount_and_free(board)

## 2. 2x4 双列从上到下、从左到右严格排布核验
func test_qa_72_2_recipe_2x4_columns_vertical_order_verification() -> void:
	print("  >>> [QA-72-2] 2x4 双列从上到下、从左到右严格排布核验")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	
	var recipe_cols: HBoxContainer = board.find_child("RecipeColumns", true, false) as HBoxContainer
	assert_true(recipe_cols != null, "RecipeColumns 容器必须存在且为 HBoxContainer")
	assert_equal(recipe_cols.get_child_count(), 2, "RecipeColumns 必须严格包含 2 个子列 (左右双列)")
	
	var left_col: VBoxContainer = recipe_cols.get_node_or_null("LeftCol") as VBoxContainer
	var right_col: VBoxContainer = recipe_cols.get_node_or_null("RightCol") as VBoxContainer
	assert_true(left_col != null, "左列 LeftCol 必须存在且为 VBoxContainer")
	assert_true(right_col != null, "右列 RightCol 必须存在且为 VBoxContainer")
	
	# 左列自上而下严格依次为配方 1、配方 2、配方 3、配方 4
	assert_equal(left_col.get_child_count(), 4, "左列必须包含恰好 4 个配方项")
	assert_equal(left_col.get_child(0).name, "BtnRecipe1", "左列第 0 项必须为 BtnRecipe1")
	assert_equal(left_col.get_child(1).name, "BtnRecipe2", "左列第 1 项必须为 BtnRecipe2")
	assert_equal(left_col.get_child(2).name, "BtnRecipe3", "左列第 2 项必须为 BtnRecipe3")
	assert_equal(left_col.get_child(3).name, "BtnRecipe4", "左列第 3 项必须为 BtnRecipe4")
	
	# 右列自上而下严格依次为配方 5、配方 6、配方 7、配方 8
	assert_equal(right_col.get_child_count(), 4, "右列必须包含恰好 4 个配方项")
	assert_equal(right_col.get_child(0).name, "BtnRecipe5", "右列第 0 项必须为 BtnRecipe5")
	assert_equal(right_col.get_child(1).name, "BtnRecipe6", "右列第 1 项必须为 BtnRecipe6")
	assert_equal(right_col.get_child(2).name, "BtnRecipe7", "右列第 2 项必须为 BtnRecipe7")
	assert_equal(right_col.get_child(3).name, "BtnRecipe8", "右列第 3 项必须为 BtnRecipe8")
	
	# 检查字典映射与按钮句柄一致性
	assert_equal(board.recipe_buttons[RuleEngine.RECIPE_1], left_col.get_child(0), "配方 1 映射必须匹配")
	assert_equal(board.recipe_buttons[RuleEngine.RECIPE_4], left_col.get_child(3), "配方 4 映射必须匹配")
	assert_equal(board.recipe_buttons[RuleEngine.RECIPE_5], right_col.get_child(0), "配方 5 映射必须匹配")
	assert_equal(board.recipe_buttons[RuleEngine.RECIPE_8], right_col.get_child(3), "配方 8 映射必须匹配")
	
	await _unmount_and_free(board)

## 3. 宝石 UI 与配方深度融合及代币属性核验
func test_qa_72_3_jewel_tokens_embedded_and_dynamic_flip() -> void:
	print("  >>> [QA-72-3] 宝石 UI 与配方深度融合及代币属性核验")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	
	var st: GameState = engine.get_state()
	# 激活一位永恒者处于复苏诅咒中并入驻神殿，满足“场上有未解咒神明时配方按钮可用”的规则
	var et_keys: Array = st.eternals.keys()
	var et: EternalState = st.get_eternal(et_keys[0])
	et.status = EternalState.Status.REVIVED
	st.revival_shrine = [et_keys[0]]
	board.refresh_all()
	
	# 验证全部 8 个配方按钮均内嵌有 JewelToken 节点
	for i in range(8):
		var r_id: StringName = RuleEngine.ALL_RECIPES[i]
		var btn: Button = board.recipe_buttons[r_id]
		var tok: ResourceToken = btn.get_node_or_null("JewelToken") as ResourceToken
		assert_true(tok != null, "配方 %s 必须内嵌 JewelToken 节点" % r_id)
		assert_equal(tok.token_type, ResourceToken.TokenType.JEWEL, "代币类型必须为 JEWEL")
		assert_true(tok.is_active, "未消耗状态下内嵌宝石必须为激活态 (亮绿宝石)")
		assert_equal(tok.mouse_filter, Control.MOUSE_FILTER_IGNORE, "内嵌代币的 mouse_filter 必须为 IGNORE，避免阻断点击")
		assert_false(btn.disabled, "神明受诅咒且配方未消耗时，配方按钮必须处于可用态")
	
	# 模拟消耗配方 2 与配方 6
	st.used_recipes.append(RuleEngine.RECIPE_2)
	st.used_recipes.append(RuleEngine.RECIPE_6)
	board.refresh_all()
	
	var btn2: Button = board.recipe_buttons[RuleEngine.RECIPE_2]
	var tok2: ResourceToken = btn2.get_node_or_null("JewelToken") as ResourceToken
	assert_true(btn2.disabled, "消耗后配方 2 按钮必须置灰禁用")
	assert_false(tok2.is_active, "消耗后配方 2 内嵌宝石必须变为暗石/凹槽态")
	
	var btn6: Button = board.recipe_buttons[RuleEngine.RECIPE_6]
	var tok6: ResourceToken = btn6.get_node_or_null("JewelToken") as ResourceToken
	assert_true(btn6.disabled, "消耗后配方 6 按钮必须置灰禁用")
	assert_false(tok6.is_active, "消耗后配方 6 内嵌宝石必须变为暗石/凹槽态")
	
	# 检查其他未消耗配方保持激活
	var btn1: Button = board.recipe_buttons[RuleEngine.RECIPE_1]
	var tok1: ResourceToken = btn1.get_node_or_null("JewelToken") as ResourceToken
	assert_false(btn1.disabled, "未消耗的配方 1 必须保持可用")
	assert_true(tok1.is_active, "未消耗的配方 1 内嵌宝石必须保持激活亮绿")
	
	await _unmount_and_free(board)

## 4. 配方 8 专属星星 UI ★ 与同步联动消耗核验
func test_qa_72_4_recipe_8_star_token_embedded_and_sync() -> void:
	print("  >>> [QA-72-4] 配方 8 专属星星 UI ★ 与同步联动消耗核验")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	
	var btn8: Button = board.recipe_buttons[RuleEngine.RECIPE_8]
	var star_tok: ResourceToken = btn8.get_node_or_null("StarToken") as ResourceToken
	var jewel_tok: ResourceToken = btn8.get_node_or_null("JewelToken") as ResourceToken
	
	assert_true(star_tok != null, "配方 8 必须内嵌专属 StarToken 节点")
	assert_true(jewel_tok != null, "配方 8 必须内嵌 JewelToken 节点")
	assert_equal(star_tok.token_type, ResourceToken.TokenType.STAR, "StarToken 代币类型必须为 STAR")
	assert_true(star_tok.is_active, "初始状态下星星代币必须为激活亮金态")
	assert_equal(star_tok.mouse_filter, Control.MOUSE_FILTER_IGNORE, "StarToken mouse_filter 必须为 IGNORE")
	
	# 验证其他 7 个配方绝对不得含有 StarToken (防污染)
	for i in range(7):
		var r_id: StringName = RuleEngine.ALL_RECIPES[i]
		var btn: Button = board.recipe_buttons[r_id]
		var stray_star: ResourceToken = btn.get_node_or_null("StarToken") as ResourceToken
		assert_true(stray_star == null, "配方 %s 严禁含有 StarToken" % r_id)
	
	# 模拟配方 8 消耗
	var st: GameState = engine.get_state()
	st.used_recipes.append(RuleEngine.RECIPE_8)
	board.refresh_all()
	
	assert_true(btn8.disabled, "配方 8 消耗后按钮必须禁用")
	assert_false(jewel_tok.is_active, "配方 8 消耗后宝石代币必须变为暗石态")
	assert_false(star_tok.is_active, "配方 8 消耗后星星代币必须同步变为凹槽态")
	
	await _unmount_and_free(board)

## 5. 标题精简与配方 4 纠偏客观核验
func test_qa_72_5_title_simplification_and_recipe4_strict_audit() -> void:
	print("  >>> [QA-72-5] 标题精简与配方 4 纠偏客观核验")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	
	# 检查全部 8 大配方的标题严格匹配 PRD 与 Admin 要求
	var expected_titles: Dictionary = {
		RuleEngine.RECIPE_1: "任意 2 张",
		RuleEngine.RECIPE_2: "任意 3 张",
		RuleEngine.RECIPE_3: "同色 3 张",
		RuleEngine.RECIPE_4: "异色 3 张",
		RuleEngine.RECIPE_5: "1 或 9 (1张)",
		RuleEngine.RECIPE_6: "同数 2 张",
		RuleEngine.RECIPE_7: "同数 3 张",
		RuleEngine.RECIPE_8: "1・5・9 ★"
	}
	
	for r_id in RuleEngine.ALL_RECIPES:
		var btn: Button = board.recipe_buttons[r_id]
		var exp_title: String = expected_titles[r_id]
		assert_equal(btn.text, exp_title, "配方 %s 按钮标题必须严格为 '%s'" % [r_id, exp_title])
		assert_false(btn.text.begins_with("配方"), "配方 %s 按钮标题严禁含有'配方'前缀" % r_id)
		assert_false(btn.text.contains("配方"), "配方 %s 按钮标题严禁出现'配方'字样" % r_id)
	
	# 重点核查配方 4：绝无“复原翻面心心”字样，Tooltip 亦彻底消除伪规则
	var btn4: Button = board.recipe_buttons[RuleEngine.RECIPE_4]
	assert_false(btn4.text.contains("复原"), "配方 4 文本严禁包含'复原'")
	assert_false(btn4.text.contains("心心"), "配方 4 文本严禁包含'心心'")
	assert_false(btn4.text.contains("翻面"), "配方 4 文本严禁包含'翻面'")
	assert_false(btn4.tooltip_text.contains("复原"), "配方 4 Tooltip 严禁包含'复原'")
	assert_false(btn4.tooltip_text.contains("心心"), "配方 4 Tooltip 严禁包含'心心'")
	assert_false(btn4.tooltip_text.contains("翻面"), "配方 4 Tooltip 严禁包含'翻面'")
	
	await _unmount_and_free(board)

## 6. 端到端连续合成极限打压 (配方 1 -> 配方 4 -> 配方 8 连环合成与星 4 激活)
func test_qa_72_6_continuous_crafting_stress_and_state_sync() -> void:
	print("  >>> [QA-72-6] 端到端连续合成极限打压与状态机闭环")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	board.setup(engine)
	
	var st: GameState = engine.get_state()
	
	# 保证有处于复苏诅咒中的神明供奉在神殿
	var et_keys: Array = st.eternals.keys()
	var et_id: StringName = et_keys[0]
	var et: EternalState = st.get_eternal(et_id)
	et.status = EternalState.Status.REVIVED
	st.revival_shrine = [et_id]
	
	var sm: InputStateMachine = board.state_machine
	
	# --- 步骤 1: 当前魔像使用配方 1 (任意 2 张) ---
	var p1 := st.get_current_player()
	assert_true(p1 != null, "当前行动玩家必须有效")
	var id1 := _add_test_card(st, p1.seat_id, CardDefinition.CardColor.RED, 2)
	var id2 := _add_test_card(st, p1.seat_id, CardDefinition.CardColor.RED, 3)
	board.refresh_all()
	
	var btn1: Button = board.recipe_buttons[RuleEngine.RECIPE_1]
	board._on_recipe_button_pressed(RuleEngine.RECIPE_1)
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "点击配方 1 必须进入 CRAFT_MODE")
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_1, "选中配方必须为 RECIPE_1")
	
	sm.on_hand_card_clicked(id1)
	sm.on_hand_card_clicked(id2)
	assert_equal(sm.selected_craft_cards.size(), 2, "选中 2 张手牌")
	
	sm.confirm_action()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "配方 1 合成完成后必须自动返回 IDLE")
	assert_true(st.is_recipe_used(RuleEngine.RECIPE_1), "GameState 中配方 1 必须被记录为已使用")
	
	# 验证配方 1 按钮置灰，内嵌宝石变暗
	var j_tok1: ResourceToken = btn1.get_node_or_null("JewelToken") as ResourceToken
	assert_true(btn1.disabled, "已消耗配方 1 按钮必须禁用")
	assert_false(j_tok1.is_active, "已消耗配方 1 内嵌宝石必须变为凹槽态")
	
	# --- 步骤 2: 轮转至下一席位魔像，使用配方 4 (异色 3 张) ---
	et.status = EternalState.Status.REVIVED
	st.revival_shrine = [et_id]
	var p2 := st.get_current_player()
	assert_true(p2 != null, "轮转后当前玩家必须有效")
	var id3 := _add_test_card(st, p2.seat_id, CardDefinition.CardColor.RED, 4)
	var id4 := _add_test_card(st, p2.seat_id, CardDefinition.CardColor.BLUE, 4)
	var id5 := _add_test_card(st, p2.seat_id, CardDefinition.CardColor.GREEN, 4)
	board.refresh_all()
	
	var btn4: Button = board.recipe_buttons[RuleEngine.RECIPE_4]
	board._on_recipe_button_pressed(RuleEngine.RECIPE_4)
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "点击配方 4 必须进入 CRAFT_MODE")
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_4, "选中配方必须为 RECIPE_4")
	
	sm.on_hand_card_clicked(id3)
	sm.on_hand_card_clicked(id4)
	sm.on_hand_card_clicked(id5)
	assert_equal(sm.selected_craft_cards.size(), 3, "选中 3 张异色手牌")
	
	sm.confirm_action()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "配方 4 合成完成后必须返回 IDLE")
	assert_true(st.is_recipe_used(RuleEngine.RECIPE_4), "GameState 中配方 4 必须被记录为已使用")
	
	var j_tok4: ResourceToken = btn4.get_node_or_null("JewelToken") as ResourceToken
	assert_true(btn4.disabled, "已消耗配方 4 按钮必须禁用")
	assert_false(j_tok4.is_active, "已消耗配方 4 内嵌宝石必须变为凹槽态")
	
	# --- 步骤 3: 轮转至第三席位魔像，使用配方 8 (1・5・9 奇迹合成) ---
	et.status = EternalState.Status.REVIVED
	st.revival_shrine = [et_id]
	var p3 := st.get_current_player()
	assert_true(p3 != null, "轮转后当前玩家必须有效")
	var id6 := _add_test_card(st, p3.seat_id, CardDefinition.CardColor.YELLOW, 1)
	var id7 := _add_test_card(st, p3.seat_id, CardDefinition.CardColor.PURPLE, 5)
	var id8 := _add_test_card(st, p3.seat_id, CardDefinition.CardColor.RED, 9)
	board.refresh_all()
	
	var btn8: Button = board.recipe_buttons[RuleEngine.RECIPE_8]
	board._on_recipe_button_pressed(RuleEngine.RECIPE_8)
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "点击配方 8 必须进入 CRAFT_MODE")
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_8, "选中配方必须为 RECIPE_8")
	
	sm.on_hand_card_clicked(id6)
	sm.on_hand_card_clicked(id7)
	sm.on_hand_card_clicked(id8)
	assert_equal(sm.selected_craft_cards.size(), 3, "选中 1, 5, 9 手牌")
	
	sm.confirm_action()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "配方 8 合成完成后必须返回 IDLE")
	assert_true(st.is_recipe_used(RuleEngine.RECIPE_8), "GameState 中配方 8 必须被记录为已使用")
	
	var j_tok8: ResourceToken = btn8.get_node_or_null("JewelToken") as ResourceToken
	var s_tok8: ResourceToken = btn8.get_node_or_null("StarToken") as ResourceToken
	assert_true(btn8.disabled, "已消耗配方 8 按钮必须禁用")
	assert_false(j_tok8.is_active, "已消耗配方 8 内嵌宝石必须变为凹槽态")
	assert_false(s_tok8.is_active, "已消耗配方 8 内嵌星星必须变为凹槽态")
	
	# 验证黄金星 4 是否因此被点亮激活 (星 1~6 对应索引 0~5)
	assert_true(st.resources.is_star_achieved(3), "配方 8 奇迹合成完成后必须成功激活黄金星 4！")
	
	await _unmount_and_free(board)

## 7. 全配方消耗耗尽极限打压与高频刷新防泄漏 (50 次连击无多余代币节点泄漏)
func test_qa_72_7_all_recipes_exhaustion_and_refresh_memory_stability() -> void:
	print("  >>> [QA-72-7] 全配方消耗耗尽极限打压与高频刷新防泄漏")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	
	var st: GameState = engine.get_state()
	# 将全部 8 个配方设为已消耗
	st.used_recipes = RuleEngine.ALL_RECIPES.duplicate()
	st.resources.jewel_count = 0
	
	# 触发刷新
	board.refresh_all()
	
	# 检查全部 8 个按钮和代币
	for i in range(8):
		var r_id: StringName = RuleEngine.ALL_RECIPES[i]
		var btn: Button = board.recipe_buttons[r_id]
		var j_tok: ResourceToken = btn.get_node_or_null("JewelToken") as ResourceToken
		assert_true(btn.disabled, "全耗尽下配方 %s 必须禁用" % r_id)
		assert_false(j_tok.is_active, "全耗尽下配方 %s 内嵌宝石必须变暗" % r_id)
		if r_id == RuleEngine.RECIPE_8:
			var s_tok: ResourceToken = btn.get_node_or_null("StarToken") as ResourceToken
			assert_false(s_tok.is_active, "全耗尽下配方 8 星星代币必须变暗")
	
	# 极速连续调用 refresh_workshop_recipes 50 次，打压防重入
	for cycle in range(50):
		board.workshop_presenter.refresh_workshop_recipes(st)
		board.workshop_presenter.refresh_resources(st)
	
	# 校验各按钮内子节点数量：绝不能产生节点爆炸
	for i in range(8):
		var r_id: StringName = RuleEngine.ALL_RECIPES[i]
		var btn: Button = board.recipe_buttons[r_id]
		var jewel_nodes: Array[Node] = []
		var star_nodes: Array[Node] = []
		for child in btn.get_children():
			if child.name == "JewelToken":
				jewel_nodes.append(child)
			elif child.name == "StarToken":
				star_nodes.append(child)
		assert_equal(jewel_nodes.size(), 1, "配方 %s 经 50 次高频刷新后 JewelToken 数量必须严格保持为 1" % r_id)
		if r_id == RuleEngine.RECIPE_8:
			assert_equal(star_nodes.size(), 1, "配方 8 经 50 次高频刷新后 StarToken 数量必须严格保持为 1")
		else:
			assert_equal(star_nodes.size(), 0, "配方 %s 严禁有任何 StarToken" % r_id)
	
	await _unmount_and_free(board)

## 8. 交互穿透与配方切换状态机防御 (代币不挡点击、配方切换自如)
func test_qa_72_8_click_penetration_and_craft_mode_switching_defense() -> void:
	print("  >>> [QA-72-8] 交互穿透与配方切换状态机防御")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	
	var sm: InputStateMachine = board.state_machine
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "初始必须为 IDLE")
	
	# 模拟点击配方 1 进入 CRAFT_MODE
	var btn1: Button = board.recipe_buttons[RuleEngine.RECIPE_1]
	btn1.pressed.emit()
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "点击配方 1 后进入 CRAFT_MODE")
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_1, "当前选中配方为 RECIPE_1")
	
	# 在 CRAFT_MODE 下直接点击配方 5 (切换配方)
	var btn5: Button = board.recipe_buttons[RuleEngine.RECIPE_5]
	btn5.pressed.emit()
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "切换配方后依然保持 CRAFT_MODE")
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_5, "当前选中配方已切换为 RECIPE_5")
	
	# 取消回到 IDLE
	sm.cancel_to_idle()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "取消后必须返回 IDLE")
	assert_true(sm.selected_craft_cards.is_empty(), "取消后选中的材料手牌必须清空")
	
	await _unmount_and_free(board)
