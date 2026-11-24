# 【QA 独立验收与极端边界打压套件】Task #80 行动交互流手牌防冲刷与两阶段宝石供奉
# 依据 docs/designer/PRD_Task_80_Action_Workflow_And_Highlight_Redesign.md 全面对齐验收标准
class_name TestQATask80InteractionStress
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super._init("【QA-80】两阶段宝石供奉向导与手牌防冲刷极限边界打压套件")

func run_tests() -> void:
	await test_qa_80_01_frequent_mode_switching_and_hand_retention_stress()
	await test_qa_80_02_craft_material_toggle_and_safe_rollback_stress()
	await test_qa_80_03_stage2_consecration_lock_and_illegal_interception_stress()
	await test_qa_80_04_give_mode_edge_cases_and_illegal_target_stress()
	await test_qa_80_05_visual_highlight_lifecycle_and_node_leak_stress()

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

## QA-80-01: 高频连续模式切换与手牌驻留极限打压
func test_qa_80_01_frequent_mode_switching_and_hand_retention_stress() -> void:
	print("\n>>> [QA-80-01] 高频连续模式切换与手牌驻留极限打压 (25 轮混合切换)")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	# 神殿入驻 1 位神明以满足制宝前置条件
	var phoenix := engine.get_state().get_eternal(&"ET_PHOENIX")
	if phoenix:
		phoenix.revive_into_shrine(0)
		engine.get_state().revival_shrine = [&"ET_PHOENIX"]
		
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	var cur_player := engine.get_state().get_current_player()
	assert_true(cur_player.hand.size() >= 3, "当前玩家初始手牌至少 3 张")
	var initial_hand_count := cur_player.hand.size()
	var card_a := cur_player.hand[0]
	var card_b := cur_player.hand[1]
	var card_c := cur_player.hand[2]
	
	# 极速连续循环 25 轮混杂切换
	for cycle in range(25):
		# 确保初始选中 card_a 和 card_b (模拟先选手牌)
		board.state_machine.selected_hand_cards = [card_a, card_b]
		board.state_machine.selected_hand_card_id = card_b
		board.state_machine.current_state = InputStateMachine.State.IDLE
		
		# 1. 切换至制宝模式 (先选后点)
		board.state_machine.start_craft_mode(RuleEngine.RECIPE_BASIC_2)
		assert_equal(board.state_machine.current_state, InputStateMachine.State.CRAFT_MODE, "第 %d 轮: 应切入 CRAFT_MODE" % cycle)
		assert_equal(board.state_machine.selected_craft_cards.size(), 2, "第 %d 轮: 制宝模式应按配方吸附 2 张素材" % cycle)
		assert_true(board.state_machine.selected_craft_cards.has(card_a), "第 %d 轮: 素材必须包含 card_a" % cycle)
		assert_true(board.state_machine.selected_craft_cards.has(card_b), "第 %d 轮: 素材必须包含 card_b" % cycle)
		
		# 2. 从制宝模式直接切换至传牌模式 (模式间自由无损横跳)
		board.state_machine.start_give_mode()
		assert_equal(board.state_machine.current_state, InputStateMachine.State.GIVE_MODE, "第 %d 轮: 应切入 GIVE_MODE" % cycle)
		assert_equal(board.state_machine.selected_hand_cards.size(), 1, "第 %d 轮: 传牌模式应智能保留最后选中的 1 张手牌" % cycle)
		assert_equal(board.state_machine.selected_hand_card_id, card_b, "第 %d 轮: 必须精准保留最后选中的 card_b" % cycle)
		
		# 3. 撤销行动回 IDLE
		board.state_machine.cancel_action()
		assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "第 %d 轮: 撤销后应回到 IDLE" % cycle)
		assert_true(board.state_machine.selected_hand_cards.size() >= 1, "第 %d 轮: 撤销后手牌严禁被冲刷清空！" % cycle)
		assert_not_equal(board.state_machine.selected_hand_card_id, -1, "第 %d 轮: 撤销后单卡指针依然保留" % cycle)
		
		# 4. 在 IDLE 态追加选手牌 card_c
		if not board.state_machine.selected_hand_cards.has(card_c):
			board.state_machine.on_hand_card_clicked(card_c)
		assert_true(board.state_machine.selected_hand_cards.has(card_c), "第 %d 轮: card_c 应处于选中态" % cycle)
		
		# 5. 再次安全撤销回退
		board.state_machine.cancel_action()
		assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "第 %d 轮: 撤销回 IDLE" % cycle)
		
	# 最终一致性检查
	assert_equal(cur_player.hand.size(), initial_hand_count, "全量模式高频切换后手牌总量必须绝对守恒")
	for cid in cur_player.hand:
		assert_not_null(engine.get_state().get_card(cid), "手牌实例在切换中不可被破坏")
		
	await _unmount_and_free(board)

## QA-80-02: 宝石工坊素材装配反选与多级撤销打压
func test_qa_80_02_craft_material_toggle_and_safe_rollback_stress() -> void:
	print("\n>>> [QA-80-02] 宝石工坊素材装配反选、容量溢出与多级撤销打压 (15 轮)")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var phoenix := engine.get_state().get_eternal(&"ET_PHOENIX")
	if phoenix:
		phoenix.revive_into_shrine(0)
		engine.get_state().revival_shrine = [&"ET_PHOENIX"]
		
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	var cur_player := engine.get_state().get_current_player()
	var card_0 := cur_player.hand[0]
	var card_1 := cur_player.hand[1]
	var card_2 := cur_player.hand[2]
	
	for i in range(15):
		# 进入 Basic 2 配方装配 (需要 2 张)
		board.state_machine.start_craft_mode(RuleEngine.RECIPE_BASIC_2)
		board.state_machine.selected_craft_cards.clear()
		board.state_machine.selected_hand_cards.clear()
		
		# 1. 连续点击 card_0: 选中 -> 反选 -> 再次选中
		board.state_machine.on_hand_card_clicked(card_0)
		assert_true(board.state_machine.selected_craft_cards.has(card_0), "轮次 %d: card_0 选中" % i)
		board.state_machine.on_hand_card_clicked(card_0)
		assert_false(board.state_machine.selected_craft_cards.has(card_0), "轮次 %d: card_0 反选移除" % i)
		board.state_machine.on_hand_card_clicked(card_0)
		assert_true(board.state_machine.selected_craft_cards.has(card_0), "轮次 %d: card_0 重新选中" % i)
		
		# 2. 选中 card_1 (达到上限 2 张)
		board.state_machine.on_hand_card_clicked(card_1)
		assert_equal(board.state_machine.selected_craft_cards.size(), 2, "轮次 %d: 素材槽满 2 张" % i)
		
		# 3. 选中 card_2 (溢出触发 FIFO 替换: 挤出最旧的 card_0)
		board.state_machine.on_hand_card_clicked(card_2)
		assert_equal(board.state_machine.selected_craft_cards.size(), 2, "轮次 %d: 溢出后应维持上限 2 张" % i)
		assert_false(board.state_machine.selected_craft_cards.has(card_0), "轮次 %d: card_0 应被 FIFO 移除" % i)
		assert_true(board.state_machine.selected_craft_cards.has(card_1), "轮次 %d: card_1 保持" % i)
		assert_true(board.state_machine.selected_craft_cards.has(card_2), "轮次 %d: card_2 填入" % i)
		
		# 4. 切换为 3 张配方 (RECIPE_COLOR_3)，容量扩大，再添加 card_0
		board.state_machine.set_craft_parameters(RuleEngine.RECIPE_COLOR_3)
		board.state_machine.on_hand_card_clicked(card_0)
		assert_equal(board.state_machine.selected_craft_cards.size(), 3, "轮次 %d: 扩展配方后应容纳 3 张素材" % i)
		
		# 5. 切换回 2 张配方 (RECIPE_BASIC_2)，容量自动截断超额素材
		board.state_machine.set_craft_parameters(RuleEngine.RECIPE_BASIC_2)
		assert_equal(board.state_machine.selected_craft_cards.size(), 2, "轮次 %d: 切回 2 张配方后应自动截断至 2 张" % i)
		
		# 6. ESC / 右键安全撤销
		board.state_machine.cancel_action()
		assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "轮次 %d: 撤销后应安全回归 IDLE" % i)
		assert_equal(cur_player.hand.size(), 3, "轮次 %d: 手牌总数始终保持 3 张，严禁丢失" % i)
		
	await _unmount_and_free(board)

## QA-80-03: Stage 2 强制神殿供奉锁定与非法输入拦截打压
func test_qa_80_03_stage2_consecration_lock_and_illegal_interception_stress() -> void:
	print("\n>>> [QA-80-03] Stage 2 强制神殿供奉锁定与非法输入拦截打压")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var st := engine.get_state()
	
	# 入驻 2 位未解咒神明: Phoenix 与 Medusa
	var phoenix := st.get_eternal(&"ET_PHOENIX")
	var medusa := st.get_eternal(&"ET_MEDUSA")
	phoenix.revive_into_shrine(0)
	medusa.revive_into_shrine(1)
	st.revival_shrine = [&"ET_PHOENIX", &"ET_MEDUSA"]
	
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	var cur_player := st.get_current_player()
	
	# 1. 阶段一：装配素材 (使用当前手牌的前 2 张)
	board.state_machine.start_craft_mode(RuleEngine.RECIPE_BASIC_2)
	board.state_machine.selected_craft_cards = [cur_player.hand[0], cur_player.hand[1]]
	board.state_machine.selected_hand_cards = board.state_machine.selected_craft_cards.duplicate()
	
	# 2. 点击确认合成推进进入 Stage 2 (强制供奉锁定)
	board._on_btn_confirm_craft_pressed()
	assert_equal(board.state_machine.craft_stage, 2, "必须推进到 Stage 2 强制供奉锁定")
	assert_true(board.state_machine.is_consecration_locked, "is_consecration_locked 必须为 true")
	
	# 打压 1: 在 Stage 2 锁定态下，尝试执行 cancel_action (ESC/右键)
	var feedback_log := {"text": "", "is_warning": false}
	board.state_machine.feedback_updated.connect(func(t, w): feedback_log["text"] = t; feedback_log["is_warning"] = w)
	
	board.state_machine.cancel_action()
	assert_true(board.state_machine.is_consecration_locked, "Stage 2 锁定期间 cancel_action 必须被拒绝，不可退出锁定！")
	assert_equal(board.state_machine.craft_stage, 2, "Stage 2 状态绝不可被重置回 1")
	assert_true(feedback_log["text"].contains("不可撤销") or feedback_log["text"].contains("供奉锁定"), "必须向玩家明确警告不可撤销")
	
	# 打压 2: 在 Stage 2 锁定态下，尝试切换配方
	board.state_machine.set_craft_parameters(RuleEngine.RECIPE_COLOR_3)
	assert_equal(board.state_machine.selected_craft_recipe, RuleEngine.RECIPE_BASIC_2, "Stage 2 锁定期间严禁篡改配方参数！")
	
	# 打压 3: 在 Stage 2 锁定态下，尝试点击手牌
	board.state_machine.on_hand_card_clicked(cur_player.hand[2])
	assert_false(board.state_machine.selected_craft_cards.has(cur_player.hand[2]), "Stage 2 锁定期间手牌点击必须被阻断，不可篡改素材！")
	
	# 打压 4: 连续在两个合法神明之间切换
	board.state_machine.select_craft_target_eternal(1, &"ET_MEDUSA")
	
	# 验证最终供奉 Medusa 解咒成功
	assert_equal(medusa.status, EternalState.Status.PURIFIED, "Medusa 必须成功解除诅咒！")
	assert_equal(phoenix.status, EternalState.Status.REVIVED, "未选择的 Phoenix 必须依然生效保持诅咒")
	
	# 验证供奉完成后状态机安全解绑
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "供奉完成后状态机必须安全重置为 IDLE")
	assert_false(board.state_machine.is_consecration_locked, "供奉完成后锁定必须解除")
	assert_equal(board.state_machine.craft_stage, 1, "供奉完成后 craft_stage 必须复位为 1")
	
	await _unmount_and_free(board)

## QA-80-04: 传牌交互极限边界与非法目标防御
func test_qa_80_04_give_mode_edge_cases_and_illegal_target_stress() -> void:
	print("\n>>> [QA-80-04] 传牌交互极限边界与非法目标防御")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var st := engine.get_state()
	
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	var cur_player := st.get_current_player()
	var cur_seat := cur_player.seat_id
	
	# 边界 1: 心心为 0 时尝试进入传牌模式，必须被阻断
	st.resources.available_hearts = 0
	board.state_machine.start_give_mode()
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "心心不足时严禁进入传牌模式")
	
	# 恢复心心
	st.resources.available_hearts = 3
	
	# 边界 2: 传牌目标指向自己席位，必须被防御
	board.state_machine.start_give_mode()
	assert_equal(board.state_machine.current_state, InputStateMachine.State.GIVE_MODE, "应成功切入传牌模式")
	
	# 模拟点击自身席位
	board.state_machine.select_give_target_seat(cur_seat)
	assert_equal(board.state_machine.selected_give_target_seat, -1, "绝不可将自身席位设为传牌接收方")
	
	# 边界 3: 先进入传牌模式，后在手牌中连续切换选择卡牌
	var card_0 := cur_player.hand[0]
	var card_1 := cur_player.hand[1]
	
	board.state_machine.on_hand_card_clicked(card_0)
	assert_equal(board.state_machine.selected_hand_card_id, card_0, "应选定 card_0 为待传牌")
	board.state_machine.on_hand_card_clicked(card_1)
	assert_equal(board.state_machine.selected_hand_card_id, card_1, "应切换选定 card_1 为待传牌")
	
	# 边界 4: 选定合法队友席位并完成传牌
	var teammate_seat := (cur_seat + 1) % st.players.size()
	var teammate_player := st.get_player(teammate_seat)
	var teammate_initial_hand := teammate_player.hand.size()
	
	board.state_machine.select_give_target_seat(teammate_seat)
	board.state_machine.confirm_give_card()
	
	# 验证卡牌流转与心心消耗
	assert_equal(st.resources.available_hearts, 2, "成功传牌应消耗 1 颗心心")
	assert_true(teammate_player.hand.has(card_1), "目标队友手牌中必须包含已传递的卡牌 1")
	assert_false(cur_player.hand.has(card_1), "发起者手中必须不再拥有该卡牌")
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "传牌完成后状态机必须回到 IDLE")
	
	await _unmount_and_free(board)

## QA-80-05: 五维视觉层级与节点生命周期无泄漏打压
func test_qa_80_05_visual_highlight_lifecycle_and_node_leak_stress() -> void:
	print("\n>>> [QA-80-05] 五维视觉层级与节点生命周期无泄漏打压 (30 次快速反复)")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	var cur_seat := engine.get_state().current_seat_id
	var active_panel: PlayerSeatPanel = board.seat_panel_nodes[cur_seat]
	
	# 记录初始子节点总数，用于防内存与节点泄漏检测
	var initial_child_counts := {}
	for sid in board.seat_panel_nodes:
		var sp: PlayerSeatPanel = board.seat_panel_nodes[sid]
		initial_child_counts[sid] = sp.get_child_count()
		
	# 快速反复切入/退出传牌模式 30 次
	for i in range(30):
		board.state_machine.start_give_mode()
		# 验证当前席位不显示传牌箭头，队友席位显示传牌箭头
		for sid in board.seat_panel_nodes:
			var sp: PlayerSeatPanel = board.seat_panel_nodes[sid]
			if sid == cur_seat:
				assert_false(sp.target_pointer_arrow.visible, "循环 %d: 行动席位绝不显示传牌箭头" % i)
				assert_true(sp.crown_badge.visible, "循环 %d: 行动席位皇冠标必须常驻" % i)
			else:
				assert_true(sp.target_pointer_arrow.visible, "循环 %d: 队友席位传牌箭头必须可见" % i)
				assert_false(sp.crown_badge.visible, "循环 %d: 队友席位绝不可显示皇冠标" % i)
				
		board.state_machine.cancel_action()
		# 验证退出传牌模式后，队友席位的传牌箭头全部隐退
		for sid in board.seat_panel_nodes:
			var sp: PlayerSeatPanel = board.seat_panel_nodes[sid]
			assert_false(sp.target_pointer_arrow.visible, "循环 %d: 撤销后所有席位传牌箭头必须隐退" % i)
			
	# 防节点泄漏断言：30 次快速反复后，每个面板的子节点总数必须完全不变
	for sid in board.seat_panel_nodes:
		var sp: PlayerSeatPanel = board.seat_panel_nodes[sid]
		assert_equal(sp.get_child_count(), initial_child_counts[sid], "席位 %d 经历 30 次模式反复后子节点数严禁增殖泄漏！" % sid)
		
	await _unmount_and_free(board)
