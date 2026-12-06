# 【任务 #80】玩家行动状态机流转与五维高亮规范专属自动化测试
# 依据 docs/designer/PRD_Task_80_Action_Workflow_And_Highlight_Redesign.md 落实 6 大验收标准
class_name TestUITask80ActionWorkflowAndHighlights
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super._init("【任务 #80】行动状态机手牌防冲刷与五维高亮专项测试")

func run_tests() -> void:
	await test_tc_80_01_hand_retention_craft_flow()
	await test_tc_80_02_hand_retention_give_flow()
	await test_tc_80_03_craft_guard_block()
	await test_tc_80_04_craft_two_phase_consecration()
	await test_tc_80_05_stage1_cancel_safe_boundary()
	await test_tc_80_06_visual_contrast_active_vs_target_seat()
	await test_tc_80_07_multiplayer_give_dialog_with_preselected_cards()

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

## TC-80-01: 手牌防冲刷验证 (先选牌后点操作，已选手牌维持浮起不被清空)
func test_tc_80_01_hand_retention_craft_flow() -> void:
	print("\n>>> 开始子测试 TC-80-01: 手牌防冲刷验证 (先选手牌后点击制作宝石)")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	# 复苏神明入驻神殿满足合成前提
	var phoenix = engine.get_state().get_eternal(&"ET_PHOENIX")
	if phoenix:
		phoenix.revive_into_shrine(0)
		if not engine.get_state().revival_shrine.has(&"ET_PHOENIX"):
			engine.get_state().revival_shrine.append(&"ET_PHOENIX")
			
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	var cur_player := engine.get_state().get_current_player()
	assert_true(cur_player.hand.size() >= 2, "当前玩家至少需要 2 张手牌")
	
	var card1_id := cur_player.hand[0]
	var card2_id := cur_player.hand[1]
	
	# 1. 非制作宝石模式下，依次点击 2 张手牌必须严格互斥单选（仅最后一张保留选中）
	board.state_machine.on_hand_card_clicked(card1_id)
	assert_true(board.state_machine.selected_hand_cards.has(card1_id), "点击卡牌 1 后必须选中卡牌 1")
	board.state_machine.on_hand_card_clicked(card2_id)
	assert_false(board.state_machine.selected_hand_cards.has(card1_id), "普通模式点击卡牌 2 后，卡牌 1 必须互斥取消选中")
	assert_true(board.state_machine.selected_hand_cards.has(card2_id), "卡牌 2 必须处于选中态")
	assert_equal(board.state_machine.selected_hand_cards.size(), 1, "非制宝模式下只能有 1 张手牌被选中")
	
	# 2. 玩家随后点击“制作宝石”，选择 2 张牌配方，并在 CRAFT_MODE 中补充选中第 2 张素材
	board._on_btn_craft_pressed()
	assert_equal(board.state_machine.current_state, InputStateMachine.State.CRAFT_MODE, "状态机必须成功切入 CRAFT_MODE")
	board.state_machine.select_craft_recipe(RuleEngine.RECIPE_BASIC_2)
	assert_true(board.state_machine.selected_craft_cards.has(card2_id), "制宝模式必须保留此前选中的卡牌 2")
	board.state_machine.on_hand_card_clicked(card1_id)
	assert_equal(board.state_machine.selected_craft_cards.size(), 2, "多张牌宝石配方模式下，应允许同时选中 2 张手牌素材！")
	assert_true(board.state_machine.selected_craft_cards.has(card1_id), "素材中必须包含卡牌 1")
	assert_true(board.state_machine.selected_craft_cards.has(card2_id), "素材中必须包含卡牌 2")
	
	# 验证表现层视图组件维持选中浮起
	if board.hand_card_nodes.has(card1_id):
		var v1: NumberCardView = board.hand_card_nodes[card1_id] as NumberCardView
		if v1:
			assert_true(v1.is_selected, "卡牌 1 视图在进入制作宝石后必须维持选中浮起态")
	if board.hand_card_nodes.has(card2_id):
		var v2: NumberCardView = board.hand_card_nodes[card2_id] as NumberCardView
		if v2:
			assert_true(v2.is_selected, "卡牌 2 视图在进入制作宝石后必须维持选中浮起态")
			
	await _unmount_and_free(board)

## TC-80-02: 手牌防冲刷验证 (传牌模式：保留最后选中的1张，激活队友动态指针)
func test_tc_80_02_hand_retention_give_flow() -> void:
	print("\n>>> 开始子测试 TC-80-02: 传牌手牌防冲刷与队友席位翡翠指针激活")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	var cur_player := engine.get_state().get_current_player()
	var card1_id := cur_player.hand[0]
	var card2_id := cur_player.hand[1]
	
	# 1. 玩家先选中 2 张手牌
	board.state_machine.on_hand_card_clicked(card1_id)
	board.state_machine.on_hand_card_clicked(card2_id)
	
	# 2. 点击“传递卡牌”
	board._on_btn_give_pressed()
	
	# 3. 验证传牌吸附：保留最后选中的那 1 张 (card2_id)
	assert_equal(board.state_machine.current_state, InputStateMachine.State.GIVE_MODE, "必须切入 GIVE_MODE")
	assert_equal(board.state_machine.selected_hand_card_id, card2_id, "传牌模式必须自动保留最后选中的卡牌 2")
	
	# 4. 验证其他队友席位立即激活翡翠绿光与向上/向下跳动的动态指针
	var active_seat := cur_player.seat_id
	for sid in board.seat_panel_nodes:
		var sp: PlayerSeatPanel = board.seat_panel_nodes[sid]
		if sid != active_seat:
			assert_true(sp.is_targetable, "队友席位必须被激活为可传递目标 (is_targetable = true)")
			assert_not_null(sp.target_pointer_arrow, "队友席位必须挂载 TargetPointerArrow 组件")
			assert_true(sp.target_pointer_arrow.visible, "队友席位上方跳动箭头必须处于可见展示态")
		else:
			assert_false(sp.is_targetable, "当前行动玩家席位绝不可为传牌目标")
			assert_true(sp.is_active_turn, "当前行动席位必须保持行动高亮")
			
	await _unmount_and_free(board)

## TC-80-03: 合成宝石前置校验阻断 (场上无未解咒神明时禁用并提示)
func test_tc_80_03_craft_guard_block() -> void:
	print("\n>>> 开始子测试 TC-80-03: 宝石工坊前置守卫阻断验证")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	# 确保神殿中没有任何未净化的永恒者 (清空或全部净化)
	var st := engine.get_state()
	st.revival_shrine.clear()
	assert_false(st.has_unpurified_eternal(), "场上无未净化神明")
	
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	# 验证主界面“制作宝石”按钮置灰并提示
	assert_not_null(board.btn_mode_craft, "制作宝石按钮必须存在")
	assert_true(board.btn_mode_craft.disabled, "神殿无未解咒神明时，制作宝石按钮必须处于 disabled = true")
	assert_true(board.btn_mode_craft.tooltip_text.contains("神殿中没有需要供奉解除诅咒的永恒者"), "Tooltip 必须明确提示神殿无需要解咒神明")
	
	# 模拟点击触发拦截
	var fb_holder := {"msg": ""}
	board.state_machine.feedback_updated.connect(func(msg, _w): fb_holder["msg"] = msg)
	board._on_btn_craft_pressed()
	assert_true(fb_holder["msg"].contains("【无法合成】神殿中没有需要供奉解除诅咒的永恒者"), "点击被拦截时必须弹出明确警示反馈")
	assert_true(board.state_machine.current_state != InputStateMachine.State.CRAFT_MODE, "状态机严禁切入 CRAFT_MODE")
	
	await _unmount_and_free(board)

## TC-80-04: 合成两阶段流转 (多永恒者：Stage 1 装配 ➔ Stage 2 圣光呼唤锁定 ➔ 点击神明解咒)
func test_tc_80_04_craft_two_phase_consecration() -> void:
	print("\n>>> 开始子测试 TC-80-04: 两阶段神殿供奉向导与圣光呼唤流转")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var st := engine.get_state()
	
	# 入驻 2 位未解咒神明
	var phoenix := st.get_eternal(&"ET_PHOENIX")
	var medusa := st.get_eternal(&"ET_MEDUSA")
	phoenix.revive_into_shrine(0)
	medusa.revive_into_shrine(1)
	st.revival_shrine = [&"ET_PHOENIX", &"ET_MEDUSA"]
	
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	# 1. 阶段一：炼金装配
	board.state_machine.start_craft_mode(RuleEngine.RECIPE_BASIC_2)
	assert_equal(board.state_machine.craft_stage, 1, "初始必须处于 Stage 1 炼金装配阶段")
	assert_false(board.state_machine.is_consecration_locked, "Stage 1 阶段尚未锁定")
	
	var cur_player := st.get_current_player()
	board.state_machine.on_hand_card_clicked(cur_player.hand[0])
	board.state_machine.on_hand_card_clicked(cur_player.hand[1])
	assert_equal(board.state_machine.selected_craft_cards.size(), 2, "装配 2 张素材手牌")
	
	# 2. 点击【确认合成】(此时未选定具体神明，必须平滑推进至 Stage 2 强制神殿选人锁定)
	board._on_btn_confirm_craft_pressed()
	
	assert_equal(board.state_machine.craft_stage, 2, "必须成功推进进入 Stage 2 神殿供奉锁定态")
	assert_true(board.state_machine.is_consecration_locked, "进入 Stage 2 后必须处于 is_consecration_locked = true")
	
	# 3. 验证神殿神座进入【圣光呼唤态】(放大 1.05x，绿白圣光)
	assert_not_null(board.revival_area, "RevivalArea 必须存在")
	var p1: PanelContainer = board.revival_area.slot_panels[0]
	var p2: PanelContainer = board.revival_area.slot_panels[1]
	assert_equal(p1.scale, Vector2(1.05, 1.05), "神座 1 在 Stage 2 必须呈现 1.05x 圣光微放大")
	assert_equal(p2.scale, Vector2(1.05, 1.05), "神座 2 在 Stage 2 必须呈现 1.05x 圣光微放大")
	
	var p1_lbl := p1.find_child("EternalName", true, false) as Label
	assert_not_null(p1_lbl, "神座 1 永恒者名称标签必须存在")
	assert_true(p1_lbl.text.contains("圣光呼唤"), "神座 1 必须提示圣光呼唤待点击")
	
	# 4. 模拟玩家点击神座 1 (供奉 Phoenix)
	board._on_shrine_slot_selected(0, &"ET_PHOENIX")
	
	# 5. 验证解咒闭环与重置
	assert_equal(phoenix.status, EternalState.Status.PURIFIED, "Phoenix 必须成功净化解咒")
	assert_equal(medusa.status, EternalState.Status.REVIVED, "Medusa 必须依然保持未解咒生效态")
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "供奉完成后状态机必须回到 IDLE")
	assert_false(board.state_machine.is_consecration_locked, "供奉完成后锁定解除")
	
	await _unmount_and_free(board)

## TC-80-05: 两阶段撤销安全边界 (Stage 1 按 ESC 或取消，素材安全留手中，手牌维持选中)
func test_tc_80_05_stage1_cancel_safe_boundary() -> void:
	print("\n>>> 开始子测试 TC-80-05: Stage 1 炼金装配无损撤销与手牌驻留验证")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var phoenix := engine.get_state().get_eternal(&"ET_PHOENIX")
	phoenix.revive_into_shrine(0)
	engine.get_state().revival_shrine = [&"ET_PHOENIX"]
	
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	var cur_player := engine.get_state().get_current_player()
	var initial_hand_size := cur_player.hand.size()
	var card1_id := cur_player.hand[0]
	
	# 进入制作宝石并选定素材
	board.state_machine.start_craft_mode(RuleEngine.RECIPE_BASIC_2)
	board.state_machine.on_hand_card_clicked(card1_id)
	
	# 模拟按下 ESC 取消
	board.state_machine.cancel_action()
	
	# 验证安全边界
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "撤销后必须回到 IDLE")
	assert_equal(cur_player.hand.size(), initial_hand_size, "手牌总数必须完全不变，卡牌无任何丢失")
	assert_true(board.state_machine.selected_hand_cards.has(card1_id), "撤销后卡牌 1 必须依然维持在选中集合中")
	assert_equal(board.state_machine.selected_hand_card_id, card1_id, "撤销后单卡指针依然保留")
	
	await _unmount_and_free(board)

## TC-80-06: 视觉焦点绝对反差测试 (行动席位纯正金光 #FFD700 皇冠标 vs 目标席位翡翠绿 #00FF88 动态箭头光标)
func test_tc_80_06_visual_contrast_active_vs_target_seat() -> void:
	print("\n>>> 开始子测试 TC-80-06: 五维视觉高亮行动席位与传牌目标席位绝对反差测试")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	var cur_seat := engine.get_state().current_seat_id
	var active_panel: PlayerSeatPanel = board.seat_panel_nodes[cur_seat]
	assert_not_null(active_panel, "当前行动席位面板必须存在")
	
	# 1. 验证行动玩家专属视觉：帝皇金光与皇冠徽章
	assert_true(active_panel.is_active_turn, "行动席位必须处于 is_active_turn = true")
	assert_not_null(active_panel.crown_badge, "行动席位必须挂载 CrownBadge")
	assert_true(active_panel.crown_badge.visible, "行动席位皇冠标必须常驻可见")
	assert_equal(active_panel.crown_badge.text, "👑 【当前回合】", "皇冠文案必须符合 PRD")
	
	var active_sb := active_panel.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(active_sb, "行动面板必须应用 StyleBoxFlat")
	assert_equal(active_sb.border_color, ThemeStyles.COLOR_ACTIVE_SEAT_GOLD, "行动席位边框必须为尊贵帝皇金 (#FFD700)")
	assert_equal(active_sb.border_width_bottom, 3, "行动席位边框厚度必须为 3px")
	assert_equal(active_sb.shadow_size, 14, "行动席位外发光扩散必须为 14px")
	
	# 2. 模拟进入传牌模式，选定目标席位
	board.state_machine.start_give_mode()
	var other_seat := -1
	for sid in board.seat_panel_nodes:
		if sid != cur_seat:
			other_seat = sid
			break
			
	var target_panel: PlayerSeatPanel = board.seat_panel_nodes[other_seat]
	assert_not_null(target_panel, "目标队友席位面板必须存在")
	
	# 3. 验证传牌目标专属视觉：翡翠绿光与向下跳动动态光标
	assert_true(target_panel.is_targetable, "目标席位必须处于 is_targetable = true")
	assert_not_null(target_panel.target_pointer_arrow, "目标席位必须存在 TargetPointerArrow")
	assert_true(target_panel.target_pointer_arrow.visible, "目标席位跳动光标必须可见")
	assert_equal(target_panel.arrow_label.text, "▼ 点击传牌给TA", "光标文案必须符合 PRD 规范")
	
	var target_sb := target_panel.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(target_sb, "目标面板必须应用 StyleBoxFlat")
	assert_equal(target_sb.border_color, ThemeStyles.COLOR_GIVE_TARGET_EMERALD, "目标席位边框必须为定向翡翠绿 (#00FF88)")
	assert_equal(target_sb.border_width_bottom, 3, "目标席位边框厚度必须为 3px")
	assert_equal(target_sb.shadow_size, 20, "目标席位外发光扩散必须为 20px")
	
	# 4. 绝对反差核验：全场仅当前席位有皇冠金光，目标席位绝无皇冠
	assert_false(target_panel.crown_badge.visible, "目标席位绝不能显示行动皇冠标")
	assert_false(active_panel.target_pointer_arrow.visible, "行动席位绝不能显示传牌目标箭头")
	
	await _unmount_and_free(board)

## TC-80-07: 多人合作模式下先选手牌再点传牌，验证 GiveTargetDialog 弹窗、全卡种简称展示与闭环传牌
func test_tc_80_07_multiplayer_give_dialog_with_preselected_cards() -> void:
	print("\n>>> 开始子测试 TC-80-07: 多人合作模式先选牌再传牌 GiveTargetDialog 防回归验证")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_multiplayer(3)
	var st := engine.initialize_stage_a(cfg, 8007)

	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	board.setup(engine)

	var cur_player := st.get_current_player()
	var num_cid := cur_player.hand[0]
	var num_card := st.get_card(num_cid)

	# 注入双色牌、能力牌、稀有 R 牌到当前玩家手牌以覆盖全部卡牌类型
	var dual_def := CardDefinition.new()
	dual_def.card_id = &"TEST_DUAL_GIVE"
	dual_def.card_type = CardDefinition.CardType.DUAL_COLOR
	dual_def.number_value = 5
	dual_def.primary_color = CardDefinition.CardColor.RED
	dual_def.secondary_color = CardDefinition.CardColor.GREEN
	var dual_inst := st.create_card_instance(dual_def, cur_player.seat_id)
	CardZones.move_card(st, dual_inst.instance_id, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_seat(cur_player.seat_id))

	var ab_def := CardDefinition.new()
	ab_def.card_id = &"TEST_AB_GIVE"
	ab_def.card_type = CardDefinition.CardType.ABILITY
	ab_def.ability_id = &"ABILITY_PHOENIX"
	ab_def.primary_color = CardDefinition.CardColor.RED
	var ab_inst := st.create_card_instance(ab_def, cur_player.seat_id)
	CardZones.move_card(st, ab_inst.instance_id, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_seat(cur_player.seat_id))

	var rare_def := CardDefinition.new()
	rare_def.card_id = &"TEST_RARE_GIVE"
	rare_def.card_type = CardDefinition.CardType.RARE
	rare_def.rarity = CardDefinition.Rarity.RARE
	var rare_inst := st.create_card_instance(rare_def, cur_player.seat_id)
	CardZones.move_card(st, rare_inst.instance_id, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_seat(cur_player.seat_id))

	board.refresh_all()

	var test_cases := [
		{"id": num_cid, "expected": ThemeStyles.format_card_brief(num_card), "label": "普通数字牌"},
		{"id": dual_inst.instance_id, "expected": ThemeStyles.format_card_brief(dual_inst), "label": "双色牌"},
		{"id": ab_inst.instance_id, "expected": ThemeStyles.format_card_brief(ab_inst), "label": "能力牌"},
		{"id": rare_inst.instance_id, "expected": ThemeStyles.format_card_brief(rare_inst), "label": "稀有 R 牌"}
	]

	for tc in test_cases:
		board.state_machine.on_hand_card_clicked(tc["id"])
		board._on_btn_give_pressed()
		var dlg: GiveTargetDialog = board.seat_presenter._give_target_dialog
		assert_not_null(dlg, "%s: 多人模式下点击传牌必须创建 GiveTargetDialog" % tc["label"])
		assert_true(dlg.visible, "%s: GiveTargetDialog 必须弹出可见" % tc["label"])
		assert_true(dlg._subtitle_label.text.contains(tc["expected"]), "%s: 弹窗副标题必须包含格式化牌名 '%s'，实际: %s" % [tc["label"], tc["expected"], dlg._subtitle_label.text])
		assert_equal(dlg._seats_box.get_child_count(), 2, "%s: 多人 3 席位模式下弹窗必须列出 2 位队友" % tc["label"])
		dlg._cancel_btn.pressed.emit()
		assert_false(dlg.visible, "%s: 点击取消后弹窗必须关闭" % tc["label"])
		assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "%s: 取消后状态机必须退回 IDLE" % tc["label"])

	# 真实点击弹窗中的魔像队友完成传牌闭环
	var hearts_before: int = st.resources.available_hearts
	var self_hand_before: int = cur_player.hand.size()

	board.state_machine.on_hand_card_clicked(num_cid)
	board._on_btn_give_pressed()
	var active_dlg: GiveTargetDialog = board.seat_presenter._give_target_dialog
	var first_holder := active_dlg._seats_box.get_child(0)
	var first_seat_panel := first_holder.get_child(0) as PlayerSeatPanel
	assert_not_null(first_seat_panel, "弹窗首位队友面板必须为 PlayerSeatPanel")
	var picked_sid: int = first_seat_panel.seat_id
	var picked_hand_before: int = st.get_player(picked_sid).hand.size()
	first_seat_panel.seat_clicked.emit(picked_sid)

	assert_false(active_dlg.visible, "点选队友后 GiveTargetDialog 必须自动关闭")
	assert_equal(st.resources.available_hearts, hearts_before - 1, "通过弹窗传牌后可用心心必须减少 1")
	assert_equal(st.get_player(picked_sid).hand.size(), picked_hand_before + 1, "弹窗选中的队友手牌必须 +1")
	assert_equal(cur_player.hand.size(), self_hand_before - 1, "当前玩家手牌必须 -1")
	assert_false(cur_player.hand.has(num_cid), "传出的卡牌必须已从原手牌移除")
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "传牌完成后状态机必须回到 IDLE")

	await _unmount_and_free(board)
