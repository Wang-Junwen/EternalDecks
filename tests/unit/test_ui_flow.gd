# UI 与表现层自动化集成测试
class_name TestUIFlow
extends TestCase

func run_tests() -> void:
	test_ui_initialization()
	test_ui_play_card_interaction()
	test_ui_craft_mode_flow()
	test_ui_give_mode_flow()
	test_ui_appease_curse_flow()
	test_ui_game_over_dialog()
	test_ui_opt001_opt002_heart_token_and_recipe_feedback()

func _attach_and_ready(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
	if not node.is_node_ready():
		node.propagate_notification(Node.NOTIFICATION_READY)
	return node

func _call_ready_recursive(node: Node) -> void:
	for child in node.get_children():
		_call_ready_recursive(child)
	if node.has_method("_ready"):
		node._ready()

func test_ui_initialization() -> void:
	print("\n>>> 开始测试: UI 初始化与场景加载")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	assert_true(board_scene != null, "BoardView.tscn 应能成功加载")
	
	var board: BoardView = board_scene.instantiate()
	assert_true(board != null, "BoardView 应能成功实例化")
	
	_attach_and_ready(board)
	board.setup(engine)
	
	assert_true(board.field_slot_nodes.size() == 3, "场域应有 3 行插槽")
	assert_true(board.field_slot_nodes[0].size() == 4, "每行应有 4 个插槽")
	assert_true(board.river_slot_nodes.size() == 6, "河流应有 6 个插槽")
	assert_true(board.hand_card_nodes.size() == 3, "初始手牌数量应为 3 张")
	
	board.free()

func test_ui_play_card_interaction() -> void:
	print("\n>>> 开始测试: UI 出牌交互闭环")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	_attach_and_ready(board)
	board.setup(engine)
	
	var player := engine.get_state().get_current_player()
	var first_card_id := player.hand[0]
	
	# 模拟点击手牌
	board.state_machine.on_hand_card_clicked(first_card_id)
	assert_true(board.state_machine.current_state == InputStateMachine.State.PLAY_MODE, "应进入 PLAY_MODE")
	assert_true(board.state_machine.selected_hand_card_id == first_card_id, "选中的手牌 ID 应匹配")
	
	# 检查是否有槽位被高亮
	var has_legal_slot := false
	var legal_r := -1
	var legal_s := -1
	for r in range(3):
		for s in range(4):
			if board.field_slot_nodes[r][s].is_legal:
				has_legal_slot = true
				legal_r = r
				legal_s = s
				break
		if has_legal_slot:
			break
			
	# 如果场域有合法槽位，点击该槽位
	if has_legal_slot:
		board.state_machine.on_slot_clicked(legal_r, legal_s, false)
		assert_true(board.state_machine.current_state == InputStateMachine.State.IDLE, "出牌后状态机应重置回 IDLE")
		assert_true(engine.get_state().field.get_card_at(legal_r, legal_s) == first_card_id, "场域对应插槽应已落牌")
	else:
		# 否则打入河流
		board.state_machine.on_slot_clicked(-1, 0, true)
		assert_true(board.state_machine.current_state == InputStateMachine.State.IDLE, "出牌入河后状态机应重置回 IDLE")
		assert_true(engine.get_state().river_cards.has(first_card_id), "河流应包含打出的手牌")
		
	board.free()

func test_ui_craft_mode_flow() -> void:
	print("\n>>> 开始测试: UI 制作宝石交互流")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	_attach_and_ready(board)
	board.setup(engine)
	
	board.state_machine.start_craft_mode(RuleEngine.RECIPE_BASIC_2)
	assert_true(board.state_machine.current_state == InputStateMachine.State.CRAFT_MODE, "应进入 CRAFT_MODE")
	
	var p := engine.get_state().get_current_player()
	# 选中前 2 张手牌
	board.state_machine.on_hand_card_clicked(p.hand[0])
	board.state_machine.on_hand_card_clicked(p.hand[1])
	assert_true(board.state_machine.selected_craft_cards.size() == 2, "应选中 2 张手牌作为合成材料")
	
	var old_jewels := engine.get_state().resources.jewel_count
	board.state_machine.confirm_craft_jewel()
	
	assert_true(engine.get_state().resources.jewel_count == old_jewels + 1, "宝石数量应增加 1")
	assert_true(board.state_machine.current_state == InputStateMachine.State.IDLE, "合成后应重置回 IDLE")
	
	board.free()

func test_ui_give_mode_flow() -> void:
	print("\n>>> 开始测试: UI 传递卡牌交互流")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	_attach_and_ready(board)
	board.setup(engine)
	
	board.state_machine.start_give_mode()
	assert_true(board.state_machine.current_state == InputStateMachine.State.GIVE_MODE, "应进入 GIVE_MODE")
	
	var cur_seat := engine.get_state().current_seat_id
	var p := engine.get_state().get_current_player()
	var target_seat := (cur_seat + 1) % 3
	var card_to_give := p.hand[0]
	
	board.state_machine.on_hand_card_clicked(card_to_give)
	board.state_machine.set_give_target_seat(target_seat)
	
	var old_hearts := engine.get_state().resources.available_hearts
	board.state_machine.confirm_give_card()
	
	assert_true(engine.get_state().resources.available_hearts == old_hearts - 1, "可用心心应消耗 1 颗")
	assert_true(engine.get_state().get_player(target_seat).has_card_in_hand(card_to_give), "目标席位手牌应包含接收的卡牌")
	assert_true(board.state_machine.current_state == InputStateMachine.State.IDLE, "传牌后应重置回 IDLE")
	
	board.free()

func test_ui_appease_curse_flow() -> void:
	print("\n>>> 开始测试: UI 供奉诅咒与全净化交互流")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	_attach_and_ready(board)
	board.setup(engine)

	var st := engine.get_state()
	var phoenix := st.get_eternal(&"ET_PHOENIX")
	var skeleton := st.get_eternal(&"ET_SKELETON")
	var medusa := st.get_eternal(&"ET_MEDUSA")

	phoenix.awaken()
	skeleton.awaken()
	medusa.awaken()
	st.resources.star_count = 3
	st.resources.jewel_count = 3

	# 通过 UI 交互状态机供奉前两位
	board.state_machine.request_appease_curse(&"ET_PHOENIX")
	assert_true(phoenix.status == EternalState.Status.PURIFIED, "凤凰应已被净化")
	assert_true(st.resources.star_count == 3, "尚未全净化时星星数仍为 3")

	board.state_machine.request_appease_curse(&"ET_SKELETON")
	assert_true(skeleton.status == EternalState.Status.PURIFIED, "骷髅应已被净化")
	assert_true(st.resources.star_count == 3, "尚未全净化时星星数仍为 3")

	# 供奉最后一位，触发第 4 颗星与胜利
	board.state_machine.request_appease_curse(&"ET_MEDUSA")
	assert_true(medusa.status == EternalState.Status.PURIFIED, "美杜莎应已被净化")
	assert_true(st.resources.star_count == 4, "全净化后星星数应增长至 4")
	assert_true(st.is_victory, "全净化后应达成胜利")
	assert_true(st.is_game_over, "全净化后游戏应已结束")

	board.free()

func test_ui_game_over_dialog() -> void:
	print("\n>>> 开始测试: UI 胜负弹窗逻辑")
	var dialog_scene: PackedScene = load("res://scenes/ui/GameOverDialog.tscn")
	assert_true(dialog_scene != null, "GameOverDialog.tscn 应能加载")
	
	var dialog: GameOverDialog = dialog_scene.instantiate()
	_attach_and_ready(dialog)
	
	assert_true(not dialog.visible, "初始对话框应隐藏")
	dialog.show_victory(10, 4)
	assert_true(dialog.visible, "显示胜利后应可见")
	assert_true(dialog.title_label.text.contains("胜利"), "标题应包含胜利文本")
	
	dialog.show_defeat("无牌可出", 12)
	assert_true(dialog.visible, "显示失败后应可见")
	assert_true(dialog.title_label.text.contains("失败"), "标题应包含失败文本")
	
	dialog.free()

func test_ui_opt001_opt002_heart_token_and_recipe_feedback() -> void:
	print("\n>>> 开始测试: 【OPT-001 & OPT-002】心心双面代币与三色配方文案提示")
	
	# 1. 验证 ResourceToken 独立双面翻转与 Tooltip
	var token: ResourceToken = load("res://scenes/components/ResourceToken.tscn").instantiate()
	_attach_and_ready(token)
	token.set_token(ResourceToken.TokenType.HEART, true)
	assert_true(token.is_active, "心心初始应为可用态")
	assert_true(token.tooltip_text.contains("正面可用"), "Tooltip 应包含正面可用描述")
	
	token.flip_to(false, false)
	assert_true(not token.is_active, "翻转后应为反面已消耗态")
	assert_true(token.tooltip_text.contains("反面已消耗"), "Tooltip 应包含反面已消耗描述")
	
	token.flip_to(true, false)
	assert_true(token.is_active, "再次翻转后应恢复正面可用态")
	token.free()
	
	# 2. 验证 BoardView 与 InputStateMachine 中的 OPT-001 配方提示
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	_attach_and_ready(board)
	board.setup(engine)
	
	assert_true(board.btn_recipe_color.text.contains("复原翻面心心"), "配方按钮文案应明确包含复原翻面心心")
	assert_true(board.btn_recipe_color.tooltip_text.contains("复原 1 颗已翻面的心心"), "配方按钮 Tooltip 应明确说明复原机制")
	
	var feedback_holder := [""]
	board.state_machine.feedback_updated.connect(func(text, _warn): feedback_holder[0] = text)
	
	# 此时已消耗心心为 0，切入三色配方
	board.state_machine.start_craft_mode(RuleEngine.RECIPE_COLOR_3)
	assert_true(feedback_holder[0].contains("不会溢出额外心心"), "心心未消耗时应提示不会溢出额外心心")
	
	# 模拟消耗 1 颗心心 (翻面)
	engine.get_state().resources.spend_heart(1)
	board.state_machine.cancel_to_idle()
	board.state_machine.start_craft_mode(RuleEngine.RECIPE_COLOR_3)
	assert_true(feedback_holder[0].contains("额外复原 1 颗已翻面的心心"), "心心已消耗时应提示额外复原 1 颗翻面心心")
	
	# 3. 验证 BoardView 中的 OPT-002 实体代币槽位持久化与翻面
	board.refresh_all()
	var res := engine.get_state().resources
	assert_true(board.heart_token_nodes.size() == res.max_hearts, "应创建对应上限数量的心心实体代币")
	assert_true(board.heart_token_nodes[0].is_active == true, "第 1 颗心心代币应处于正面可用态")
	assert_true(board.heart_token_nodes[1].is_active == false, "消耗 1 颗后第 2 颗心心代币应处于反面已翻面态")
	assert_true(board.heart_count_label.text.contains("已翻面 1"), "心心计数标签应展示已翻面数量")
	
	board.free()
