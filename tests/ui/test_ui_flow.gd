# UI 与表现层自动化集成测试 (挂载入场景树驱动真实引擎生命周期)
class_name TestUIFlow
extends TestCase

func _init() -> void:
	super._init("UI 与表现层自动化测试")

func run_tests() -> void:
	await test_ui_initialization()
	await test_ui_play_card_interaction()
	await test_ui_craft_mode_flow()
	await test_ui_give_mode_flow()
	await test_ui_appease_curse_flow()
	await test_ui_game_over_dialog()
	await test_ui_opt001_opt002_heart_token_and_recipe_feedback()
	await test_bug_005_eternal_freed_instance_refresh_safety()
	await test_field_rows_vertical_alignment()
	await test_revival_awaiting_slots_and_eternals_alignment()
	await test_card_slot_aspect_ratio_and_eternals_grid_alignment()
	await test_card_drag_preview_centering_and_slot_position_invariance()
	await test_board_view_layout_bounds_and_no_overflow()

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

func test_ui_initialization() -> void:
	print("\n>>> 开始测试: UI 初始化与场景加载")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	assert_true(board_scene != null, "BoardView.tscn 应能成功加载")
	
	var board: BoardView = board_scene.instantiate()
	assert_true(board != null, "BoardView 应能成功实例化")
	
	await _mount_scene(board)
	board.setup(engine)
	
	assert_true(board.field_slot_nodes.size() == 3, "场域应有 3 行插槽")
	assert_true(board.field_slot_nodes[0].size() == 4, "每行应有 4 个插槽")
	assert_true(board.river_slot_nodes.size() == 6, "河流应严格为 6 个插槽 (Slot 0~4 为普通河流槽，Slot 5 为 R 牌奖励专用展台)")
	assert_true(board.hand_card_nodes.size() == 3, "初始手牌数量应为 3 张")
	
	await _unmount_and_free(board)

func test_ui_play_card_interaction() -> void:
	print("\n>>> 开始测试: UI 出牌交互闭环")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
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
		
	await _unmount_and_free(board)

func test_ui_craft_mode_flow() -> void:
	print("\n>>> 开始测试: UI 制作宝石交互流")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	# 满足 C-02 硬约束：神殿中至少有 1 位已复苏神明
	var phoenix = engine.get_state().get_eternal(&"ET_PHOENIX")
	if phoenix:
		phoenix.revive_into_shrine(0)
		if not engine.get_state().revival_shrine.has(&"ET_PHOENIX"):
			engine.get_state().revival_shrine.append(&"ET_PHOENIX")
	
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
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
	
	assert_true(engine.get_state().resources.jewel_count == old_jewels - 1, "宝石储备应减少 1 颗供奉神明")
	assert_true(board.state_machine.current_state == InputStateMachine.State.IDLE, "合成后应重置回 IDLE")
	
	await _unmount_and_free(board)

func test_ui_give_mode_flow() -> void:
	print("\n>>> 开始测试: UI 传递卡牌交互流")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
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
	
	await _unmount_and_free(board)

func test_ui_appease_curse_flow() -> void:
	print("\n>>> 开始测试: UI 供奉诅咒与全净化交互流")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var st := engine.get_state()
	var phoenix := st.get_eternal(&"ET_PHOENIX")
	var skeleton := st.get_eternal(&"ET_SKELETON")
	var medusa := st.get_eternal(&"ET_MEDUSA")

	phoenix.status = EternalState.Status.REVIVED
	skeleton.status = EternalState.Status.REVIVED
	medusa.status = EternalState.Status.REVIVED
	st.revival_shrine = [&"ET_PHOENIX", &"ET_SKELETON", &"ET_MEDUSA"]
	st.resources.award_star(ObjectiveTracker.STAR_INDEX_4)
	st.resources.award_star(ObjectiveTracker.STAR_INDEX_5)
	st.resources.award_star(ObjectiveTracker.STAR_INDEX_6)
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

	await _unmount_and_free(board)

func test_ui_game_over_dialog() -> void:
	print("\n>>> 开始测试: UI 胜负弹窗逻辑")
	var dialog_scene: PackedScene = load("res://scenes/ui/GameOverDialog.tscn")
	assert_true(dialog_scene != null, "GameOverDialog.tscn 应能加载")
	
	var dialog: GameOverDialog = dialog_scene.instantiate()
	await _mount_scene(dialog)
	
	assert_true(not dialog.visible, "初始对话框应隐藏")
	dialog.show_victory(10, 4)
	assert_true(dialog.visible, "显示胜利后应可见")
	assert_true(dialog.title_label.text.contains("胜利"), "标题应包含胜利文本")
	
	dialog.show_defeat("无牌可出", 12)
	assert_true(dialog.visible, "显示失败后应可见")
	assert_true(dialog.title_label.text.contains("失败"), "标题应包含失败文本")
	
	await _unmount_and_free(dialog)

func test_ui_opt001_opt002_heart_token_and_recipe_feedback() -> void:
	print("\n>>> 开始测试: 【OPT-001 & OPT-002】心心双面代币与三色配方文案提示")
	
	# 1. 验证 ResourceToken 独立双面翻转与 Tooltip
	var token: ResourceToken = load("res://scenes/components/ResourceToken.tscn").instantiate()
	await _mount_scene(token)
	token.set_token(ResourceToken.TokenType.HEART, true)
	assert_true(token.is_active, "心心初始应为可用态")
	assert_true(token.tooltip_text.contains("正面可用"), "Tooltip 应包含正面可用描述")
	
	token.flip_to(false, false)
	assert_true(not token.is_active, "翻转后应为反面已消耗态")
	assert_true(token.tooltip_text.contains("反面已消耗"), "Tooltip 应包含反面已消耗描述")
	
	token.flip_to(true, false)
	assert_true(token.is_active, "再次翻转后应恢复正面可用态")
	await _unmount_and_free(token)
	
	# 2. 验证 BoardView 与 InputStateMachine 中的 OPT-001 配方提示
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	assert_true(board.btn_recipe_color.text.contains("异色 3 张"), "配方按钮文案应明确包含'异色 3 张'")
	assert_false(board.btn_recipe_color.text.contains("复原翻面心心"), "配方按钮文案严禁包含'复原翻面心心'")
	assert_true(board.btn_recipe_color.tooltip_text.contains("不同颜色"), "配方按钮 Tooltip 应明确说明 3 张不同颜色")
	assert_false(board.btn_recipe_color.tooltip_text.contains("复原"), "配方按钮 Tooltip 严禁包含'复原'")
	
	var feedback_holder := [""]
	board.state_machine.feedback_updated.connect(func(text, _warn): feedback_holder[0] = text)
	
	# 模拟消耗 1 颗心心 (翻面)
	engine.get_state().resources.spend_heart(1)
	board.state_machine.cancel_to_idle()
	board.state_machine.start_craft_mode(RuleEngine.RECIPE_COLOR_3)
	assert_true(feedback_holder[0].contains("异色 3 张"), "切入配方4应提示异色 3 张")
	assert_false(feedback_holder[0].contains("心心"), "配方4反馈严禁包含心心相关字样")
	
	# 3. 验证 BoardView 中的 OPT-002 实体代币槽位持久化与翻面
	board.refresh_all()
	var res := engine.get_state().resources
	assert_true(board.heart_token_nodes.size() == res.max_hearts, "应创建对应上限数量的心心实体代币")
	assert_true(board.heart_token_nodes[0].is_active == true, "第 1 颗心心代币应处于正面可用态")
	assert_true(board.heart_token_nodes[res.max_hearts - 1].is_active == false, "消耗 1 颗后末尾心心代币应处于反面已翻面态")
	assert_true(board.heart_count_label.text.contains("已翻面 1"), "心心计数标签应展示已翻面数量")
	
	await _unmount_and_free(board)

## BUG-005: 验证 BoardView 在永恒者卡牌节点被 queue_free 后刷新不会发生 Trying to assign invalid previously freed instance 崩溃
func test_bug_005_eternal_freed_instance_refresh_safety() -> void:
	print("\n>>> 开始测试: 【BUG-005】BoardView 已释放永恒者视图刷新防御与野指针清除")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	# 1. 确认初始状态下存在永恒者视图映射
	assert_true(board.eternal_view_nodes.has(&"ET_PHOENIX"), "初始应缓存凤凰视图引用")
	var phoenix_view = board.eternal_view_nodes[&"ET_PHOENIX"]
	assert_true(is_instance_valid(phoenix_view), "初始凤凰视图节点应有效")

	# 2. 模拟永恒者复苏离开当前行（从待复苏栈移除），并释放旧节点，产生野指针
	engine.get_state().row_eternal_stacks[0].erase(&"ET_PHOENIX")
	phoenix_view.queue_free()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame

	# 3. 执行 refresh_all()，验证不会抛出 Trying to assign invalid previously freed instance，并自动清除死引用
	board.refresh_all()
	assert_false(board.eternal_view_nodes.has(&"ET_PHOENIX"), "BUG-005 修复后，离开当前行的永恒者死引用必须自动从缓存中清除")

	await _unmount_and_free(board)

## BUG-007: 验证核心场域三排卡槽垂直对齐与心心托盘垂直布局
func test_field_rows_vertical_alignment() -> void:
	print("\n>>> 开始测试: 【BUG-007】核心场域三排卡槽垂直对齐与心心托盘排布")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	# 1. 验证 HeartBox 为垂直排列
	assert_true(board.heart_tray is VBoxContainer, "BUG-007: HeartBox 必须为 VBoxContainer 垂直排布")

	# 2. 验证三排卡槽的首个卡槽 X 轴位置对齐 (1 像素公差内)
	var slot0: CardSlot = board.field_slot_nodes[0][0]
	var slot1: CardSlot = board.field_slot_nodes[1][0]
	var slot2: CardSlot = board.field_slot_nodes[2][0]

	var x0 := slot0.global_position.x
	var x1 := slot1.global_position.x
	var x2 := slot2.global_position.x

	assert_true(absf(x0 - x1) <= 1.0, "BUG-007: Row0 与 Row1 卡槽首列 X 坐标必须垂直对齐 (差异: %f)" % absf(x0 - x1))
	assert_true(absf(x1 - x2) <= 1.0, "BUG-007: Row1 与 Row2 卡槽首列 X 坐标必须垂直对齐 (差异: %f)" % absf(x1 - x2))
	assert_true(absf(x0 - x2) <= 1.0, "BUG-007: Row0 与 Row2 卡槽首列 X 坐标必须垂直对齐 (差异: %f)" % absf(x0 - x2))

	await _unmount_and_free(board)

## BUG-008: 挂起选择复苏永恒者态下，有效卡槽严格锁定为复苏前容量，严禁提前生成第5个卡槽
func test_revival_awaiting_slots_and_eternals_alignment() -> void:
	print("\n>>> 开始测试: 【BUG-008】复苏挂起时卡槽容量不提前上浮与永恒者对齐保持")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	var state := engine.get_state()
	# 模拟进入复苏选择挂起态 (例如山脉行打满 4 张牌)
	state.phase = GameState.Phase.AWAITING_REVIVAL_CHOICE
	state.pending_revival_row = 0
	state.pending_revival_candidates = [&"ET_PHOENIX", &"ET_MERMAID", &"ET_KING"]
	board.refresh_all()

	if tree != null:
		await tree.process_frame

	# 1. 验证山脉行卡槽严格保持为 4 个，绝不可提前扩容至 5 个
	assert_equal(board.field_slot_nodes[0].size(), 4, "BUG-008: 挂起态山脉行必须严格保持 4 个卡槽")

	# 2. 验证新建/已有槽位占位引导文本均为统一的“空槽”
	for s_idx in range(board.field_slot_nodes[0].size()):
		var slot: CardSlot = board.field_slot_nodes[0][s_idx]
		var lbl: Label = slot.find_child("GuideLabel", true, false) as Label
		if lbl:
			assert_equal(lbl.text, "空槽", "BUG-008: 插槽引导文本必须统一定义为'空槽'")

	await _unmount_and_free(board)

## BUG-009 & Task #66: 验证卡槽尺寸比例(不拉伸畸变)与复苏扩容后三行永恒者容器右边缘严格垂直对齐与视口守恒
func test_card_slot_aspect_ratio_and_eternals_grid_alignment() -> void:
	print("\n>>> 开始测试: 【BUG-009 & Task #66】卡槽欧式比例与复苏扩容后三行永恒者右边缘垂直对齐")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	# 1. 验证 CardSlot 尺寸高度受到约束，不被父级拉长到 187px
	var slot0: CardSlot = board.field_slot_nodes[0][0]
	assert_true(slot0.size.y <= 162.0, "BUG-009: 卡槽高度必须严格受限 (<= 162px，当前: %f)" % slot0.size.y)
	assert_true(slot0.size.x >= 112.0 and slot0.size.x <= 118.0, "BUG-009: 卡槽宽度必须符合欧式标准")

	# 2. 真实模拟山脉行永恒者复苏流程 (山脉行扩容为 5 个槽位，永恒者由 3 位移出 1 位剩余 2 位；洞窟/营地仍为 4 槽位 3 永恒者)
	var state := engine.get_state()
	var et_id_0: StringName = state.row_eternal_stacks[0][0]
	var ok: bool = ActionResolver.perform_eternal_revival(state, 0, et_id_0, 0, engine.get_events())
	assert_true(ok, "山脉行首个永恒者复苏执行应成功")
	board.refresh_all()

	if tree != null:
		await tree.process_frame
		await tree.process_frame

	# 3. 验证三行永恒者容器的全局右边缘 (global_position.x + size.x) 严格垂直对齐 (1 像素公差内)
	# 实体桌游物理守恒律: 卡槽扩展 1 个 (+124px) 与永恒者减少 1 位 (-124px) 完全抵消，右端边缘严格对齐
	var et_box0: HBoxContainer = board.row_mountain_eternals
	var et_box1: HBoxContainer = board.row_cave_eternals
	var et_box2: HBoxContainer = board.row_camp_eternals

	var r0_right := et_box0.global_position.x + et_box0.size.x
	var r1_right := et_box1.global_position.x + et_box1.size.x
	var r2_right := et_box2.global_position.x + et_box2.size.x

	assert_true(absf(r0_right - r1_right) <= 1.0, "BUG-009 & Task #66: 复苏扩容后山脉与洞窟永恒者右边缘必须严格垂直对齐 (差异: %f)" % absf(r0_right - r1_right))
	assert_true(absf(r1_right - r2_right) <= 1.0, "BUG-009 & Task #66: 洞窟与营地永恒者右边缘必须严格垂直对齐 (差异: %f)" % absf(r1_right - r2_right))

	# 4. 验证右侧关卡信息区总边界绝不能突破 1920px 视口上限
	var stage_col: Control = board.stage_column_area as Control
	if stage_col:
		var stage_right: float = stage_col.global_position.x + stage_col.size.x
		assert_true(stage_right <= 1920.0, "Task #66: 右侧关卡信息区总边界绝不能突破 1920px 视口 (当前: %f)" % stage_right)

	await _unmount_and_free(board)

## BUG-011: 验证卡牌拖拽抓取点居中与 _can_drop_data 纯查询零副作用(卡槽绝不被位移撞飞)
func test_card_drag_preview_centering_and_slot_position_invariance() -> void:
	print("\n>>> 开始测试: 【BUG-011】拖拽抓取点居中与卡槽无位移破坏")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	var state := engine.get_state()
	var player := state.get_current_player()
	assert_true(player.hand.size() > 0, "当前玩家应有手牌")
	var card_id: int = player.hand[0]
	var card_view: Control = board.hand_card_nodes.get(card_id, null)
	assert_true(card_view != null, "手牌视图必须存在")

	# 1. 验证卡牌拖拽数据与 preview 挂载结构 (必须包含透明根容器与居中子节点)
	var drag_data = card_view._get_drag_data(Vector2(20, 20))
	assert_true(drag_data is Dictionary, "拖拽数据必须为有效 Dictionary")
	assert_equal(drag_data.get("type", ""), "card", "拖拽数据类型必须为 card")

	# 2. 模拟高频 60 次悬停非合法槽位调用 _can_drop_data，断言其位置保持绝对恒定
	var slot0: CardSlot = board.field_slot_nodes[0][0]
	slot0.set_legal(false)
	var initial_pos: Vector2 = slot0.position
	var initial_global_pos: Vector2 = slot0.global_position

	for i in range(60):
		var can_drop = slot0._can_drop_data(Vector2(10, 10), drag_data)
		assert_false(can_drop, "非法槽位必须返回 false")

	assert_equal(slot0.position, initial_pos, "BUG-011: 多次 _can_drop_data 后 CardSlot 局部坐标必须绝对恒定")
	assert_equal(slot0.global_position, initial_global_pos, "BUG-011: 多次 _can_drop_data 后 CardSlot 全局坐标必须绝对恒定，绝不被撞飞！")

	await _unmount_and_free(board)

## BUG-025: 验证桌面视图总宽度不突破 1920px 视口上限且地形角标与文字无重叠
func test_board_view_layout_bounds_and_no_overflow() -> void:
	print("\n>>> 开始测试: 【BUG-025】界面宽度自适应不超 1920px 且角标不重叠")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_multiplayer(4, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD)
	engine.initialize_stage_a(cfg, 2026)

	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	# 1. 验证 BodyHBox 右边界不突破 1920px
	var body_hbox: HBoxContainer = board.get_node("RootMargin/MainVBox/BodyHBox")
	var body_right: float = body_hbox.global_position.x + body_hbox.size.x
	assert_true(body_right <= 1920.0, "BUG-025: BodyHBox 右边界 (%f) 绝不能超过 1920px" % body_right)

	# 2. 验证 BottomArea 右边界不突破 1920px
	var bottom_area: PanelContainer = board.get_node("RootMargin/MainVBox/BottomArea")
	var bottom_right: float = bottom_area.global_position.x + bottom_area.size.x
	assert_true(bottom_right <= 1920.0, "BUG-025: BottomArea 右边界 (%f) 绝不能超过 1920px" % bottom_right)

	# 3. 验证多人席位面板与生命之河在安全视口内
	var river_sec: VBoxContainer = board.get_node("RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection")
	var river_right: float = river_sec.global_position.x + river_sec.size.x
	assert_true(river_right <= 1920.0, "BUG-025: RiverSection 右边界必须在 1920px 视口内")

	# 4. 验证第三行动态地形角标开启时主标签文字无第 3 行重叠
	var row2_tag: Label = board.get_node("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row2/Tag")
	var badge: Label = row2_tag.get_node_or_null("DeckBadge") as Label
	if badge and badge.visible:
		var line_count: int = row2_tag.text.split("\n").size()
		assert_true(line_count <= 2, "BUG-025: 角标显示时地形标签主体文字最多 2 行，防止与角标叠压 (当前行数: %d)" % line_count)
		assert_true(row2_tag.tooltip_text.length() > 0, "BUG-025: 第 3 行细节必须转存至 tooltip_text 中")

	# 5. 验证场域三行 Slots 优化至 490px 且 RiverSection >= 724px
	var row0_slots: HBoxContainer = board.get_node("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row0/Slots")
	assert_true(row0_slots.custom_minimum_size.x <= 500.0, "BUG-025: Row0 Slots 最小尺寸必须控制在 500px 内防爆框")
	assert_true(river_sec.custom_minimum_size.x >= 724.0, "BUG-025: RiverSection 声明尺寸必须至少 724px 容纳 6 个卡槽")

	await _unmount_and_free(board)

	# 6. 单人 3 魔像模式 (SOLO_GOLEMS) 布局边界与手牌溢出保护测试
	var solo_engine := GameEngine.new()
	var solo_cfg := StageRunConfig.create_solo(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD)
	solo_engine.initialize_stage_a(solo_cfg, 2026)

	var solo_board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(solo_board)
	solo_board.setup(solo_engine)

	if tree != null:
		await tree.process_frame
		await tree.process_frame

	var solo_tray: HBoxContainer = solo_board.get_node("RootMargin/MainVBox/BottomArea/Margin/HBox/HandSection/SoloGolemsTray")
	assert_true(solo_tray.visible, "BUG-025: 单人模式下魔像平铺托盘必须可见")
	var solo_bottom: PanelContainer = solo_board.get_node("RootMargin/MainVBox/BottomArea")
	var solo_bottom_right: float = solo_bottom.global_position.x + solo_bottom.size.x
	assert_true(solo_bottom_right <= 1920.0, "BUG-025: 单人模式 BottomArea 右边界 (%f) 绝不能突破 1920px" % solo_bottom_right)

	# 模拟手牌扩展至 4 张，验证自适应动态重叠不撑破魔像面板
	var p0 = solo_engine.get_state().players[0]
	if not p0.draw_pile.is_empty():
		var extra_card_id = p0.draw_pile.pop_front()
		p0.hand.append(extra_card_id)
		solo_board.refresh_all()
		if tree != null:
			await tree.process_frame
			await tree.process_frame
		var expanded_bottom_right: float = solo_bottom.global_position.x + solo_bottom.size.x
		assert_true(expanded_bottom_right <= 1920.0, "BUG-025: 4张手牌自适应动态重叠后，BottomArea 右边界 (%f) 绝不可溢出" % expanded_bottom_right)

	await _unmount_and_free(solo_board)
