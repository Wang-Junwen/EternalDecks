# Task #95 (其余永恒者能力卡 UI 交互与表现反馈防回归专项测试)
# 覆盖：C-4 木乃伊逐张选库交互（多人/单人/空牌库/防撤销）、B-1 幽灵多人明牌讨论弹窗与单人播报、
#       B-2 骷髅满心预警与回心反馈、A 组 4 卡金色收集槽指引与名牌展示
class_name TestRemainingAbilitiesUI
extends TestCase

const BoardViewScene := preload("res://scenes/board/BoardView.tscn")
const GhostRevealDialogScript := preload("res://scenes/ui/GhostRevealDialog.gd")

func _init() -> void:
	super._init("【任务 #95】其余永恒者能力卡 UI 交互与表现反馈专项测试")

func run_tests() -> void:
	await test_mummy_multiplayer_step_draw_ui()
	await test_mummy_solo_golems_panel_target_ui()
	await test_ghost_multiplayer_reveal_dialog_ui()
	await test_ghost_solo_draw_announcement_ui()
	await test_skeleton_full_heart_warning_and_restore_feedback_ui()
	await test_group_a_four_cards_guidance_and_collected_names_ui()

func _mount(node: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame

func _unmount(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func _make_ability_card(st: GameState, seat_id: int, ab_id: StringName, group: StringName, desc: String) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("CARD_" + String(ab_id))
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = ab_id
	def.eternal_group = group
	def.description = desc
	var inst := st.create_card_instance(def, seat_id)
	CardZones.move_card(st, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

# 合法清空某玩家的牌库（保留至多 keep_count 张），不破坏 GameState 卡牌总数不变量
func _trim_player_deck(st: GameState, player: PlayerState, keep_count: int = 0) -> void:
	while player.draw_pile.size() > keep_count:
		var cid: int = player.draw_pile[player.draw_pile.size() - 1]
		CardZones.move_card(st, cid, CardInstance.Zone.VORTEX)

# 合法清空某玩家的手牌，不破坏 GameState 卡牌总数不变量
func _clear_player_hand(st: GameState, player: PlayerState) -> void:
	while not player.hand.is_empty():
		var cid: int = player.hand[player.hand.size() - 1]
		CardZones.move_card(st, cid, CardInstance.Zone.VORTEX)

func _create_board_multiplayer(seed_val: int = 101) -> Dictionary:
	var board: BoardView = BoardViewScene.instantiate()
	await _mount(board)
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_multiplayer(3, &"STAGE_A_NATURE_STAR")
	engine.initialize_stage_a(cfg, seed_val)
	board.setup(engine)
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	return {"board": board, "engine": engine, "tree": tree}

func _create_board_solo(seed_val: int = 102) -> Dictionary:
	var board: BoardView = BoardViewScene.instantiate()
	await _mount(board)
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR", seed_val)
	engine.initialize_stage_a(cfg, seed_val)
	board.setup(engine)
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	return {"board": board, "engine": engine, "tree": tree}

# ==============================================================================
# 1. C-4 木乃伊：多人模式逐张选库交互（含自身高亮、空牌库不可点、防撤销）
# ==============================================================================
func test_mummy_multiplayer_step_draw_ui() -> void:
	print("  >>> 子测试 1: C-4 木乃伊多人模式逐张选库、自身高亮、空牌库过滤与防撤销")
	var ctx: Dictionary = await _create_board_multiplayer(201)
	var board: BoardView = ctx["board"]
	var engine: GameEngine = ctx["engine"]
	var tree: SceneTree = ctx["tree"]
	var st := engine.get_state()
	var seat0: int = st.current_seat_id
	var seat1: int = st.players[1].seat_id
	var seat2: int = st.players[2].seat_id

	# 清空席位 2 的牌库，测试空牌库不高亮/不可点
	_trim_player_deck(st, st.players[2], 0)
	assert_true(st.players[0].draw_pile.size() >= 2, "席位 0 牌库应至少有 2 张牌")
	assert_true(st.players[1].draw_pile.size() >= 1, "席位 1 牌库应至少有 1 张牌")

	var mummy_card := _make_ability_card(st, seat0, &"ABILITY_MUMMY", &"C", "法老亡魂引渡")
	board.refresh_all()
	await tree.process_frame

	# 选中木乃伊卡
	board.state_machine.on_hand_card_clicked(mummy_card.instance_id)
	await tree.process_frame
	assert_true(board.vortex_slot.is_legal, "选中木乃伊卡必须高亮弃牌槽")
	assert_true(board.rule_explanation_label.text.contains("法老亡魂引渡"), "选中木乃伊卡应展示专属指引文案")

	# 打入漩涡 -> 进入 AWAITING_MUMMY_DRAW
	board.vortex_slot.slot_clicked.emit(mummy_card.instance_id)
	await tree.process_frame
	assert_equal(st.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "打入木乃伊卡后应进入 AWAITING_MUMMY_DRAW")
	assert_equal(st.pending_mummy_draws_left, 3, "剩余抽牌数应为 3")

	# 校验多人席位面板高亮：当前玩家自身(seat0) 与 seat1 必须高亮，空牌库 seat2 不高亮
	var sp0: PlayerSeatPanel = board.seat_panel_nodes[seat0]
	var sp1: PlayerSeatPanel = board.seat_panel_nodes[seat1]
	var sp2: PlayerSeatPanel = board.seat_panel_nodes[seat2]
	assert_true(sp0.is_targetable, "木乃伊阶段当前行动玩家自身有余牌时必须高亮可选")
	assert_true(sp0.target_pointer_arrow.visible, "当前行动玩家自身作为木乃伊目标时指针必须可见")
	assert_true(sp1.is_targetable, "有余牌的队友席位必须高亮可选")
	assert_false(sp2.is_targetable, "空牌库席位严禁高亮")
	assert_true(board.rule_explanation_label.text.contains("3/3"), "引导栏应展示 3/3 抽牌进度")

	# 尝试撤销 -> 必须被阻断
	board.state_machine.cancel_action()
	await tree.process_frame
	assert_equal(st.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "木乃伊抽牌期间严禁撤销")
	assert_true(board.rule_explanation_label.text.contains("锁定"), "撤销被阻断应提示锁定文案")

	# 点击空牌库席位 -> 不消耗次数
	sp2.seat_clicked.emit(seat2)
	await tree.process_frame
	assert_equal(st.pending_mummy_draws_left, 3, "点击空牌库不应消耗抽牌次数")

	var hand_before_draws: int = st.get_player(seat0).hand.size()

	# 第 1 张：点击自身牌库 (seat0)
	sp0.seat_clicked.emit(seat0)
	await tree.process_frame
	assert_equal(st.pending_mummy_draws_left, 2, "抽第 1 张后剩余应为 2")
	assert_equal(st.get_player(seat0).hand.size(), hand_before_draws + 1, "抽第 1 张后手牌应实时 +1")
	assert_true(board.rule_explanation_label.text.contains("2/3"), "抽第 1 张后应播报还需 2/3")

	# 第 2 张：点击队友牌库 (seat1)
	sp1.seat_clicked.emit(seat1)
	await tree.process_frame
	assert_equal(st.pending_mummy_draws_left, 1, "抽第 2 张后剩余应为 1")
	assert_equal(st.get_player(seat0).hand.size(), hand_before_draws + 2, "抽第 2 张后手牌应实时 +2")

	# 第 3 张：再次点击自身牌库 (seat0)
	sp0.seat_clicked.emit(seat0)
	await tree.process_frame
	assert_equal(st.phase, GameState.Phase.NORMAL, "抽满 3 张后必须恢复 NORMAL 阶段")
	assert_false(sp0.is_targetable, "木乃伊结束后席位高亮必须熄灭")
	assert_false(sp1.is_targetable, "木乃伊结束后席位高亮必须熄灭")

	await _unmount(board)

# ==============================================================================
# 2. C-4 木乃伊：单人模式魔像面板目标高亮与不足 3 张边界
# ==============================================================================
func test_mummy_solo_golems_panel_target_ui() -> void:
	print("  >>> 子测试 2: C-4 木乃伊单人模式魔像面板高亮与空牌库置灰")
	var ctx: Dictionary = await _create_board_solo(202)
	var board: BoardView = ctx["board"]
	var engine: GameEngine = ctx["engine"]
	var tree: SceneTree = ctx["tree"]
	var st := engine.get_state()
	var seat0: int = st.current_seat_id
	var seat1: int = st.players[1].seat_id
	var seat2: int = st.players[2].seat_id

	# 构造边界：seat0 留 1 张，seat1 留 1 张，seat2 清空（全场仅剩 2 张 < 3）
	_trim_player_deck(st, st.players[0], 1)
	_trim_player_deck(st, st.players[1], 1)
	_trim_player_deck(st, st.players[2], 0)

	var mummy_card := _make_ability_card(st, seat0, &"ABILITY_MUMMY", &"C", "法老亡魂引渡")
	board.refresh_all()
	await tree.process_frame

	board.state_machine.on_hand_card_clicked(mummy_card.instance_id)
	board.vortex_slot.slot_clicked.emit(mummy_card.instance_id)
	await tree.process_frame

	assert_equal(st.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "单人模式打入木乃伊应进入 AWAITING_MUMMY_DRAW")
	assert_equal(st.pending_mummy_draws_left, 2, "全场余牌仅 2 张时，pending_mummy_draws_left 应为 2")

	var gp0: PanelContainer = board.hand_presenter.golem_panel_nodes[seat0]
	var gp1: PanelContainer = board.hand_presenter.golem_panel_nodes[seat1]
	var gp2: PanelContainer = board.hand_presenter.golem_panel_nodes[seat2]
	assert_true(gp0.get_meta("mummy_targetable", false), "单人当前行动魔像有余牌时必须高亮可选")
	assert_true(gp1.get_meta("mummy_targetable", false), "单人有余牌魔像必须高亮可选")
	assert_false(gp2.get_meta("mummy_targetable", false), "单人空牌库魔像不可高亮")
	var banner2: Label = gp2.get_node("Margin/VBox/MummyBanner") as Label
	assert_true(banner2.visible and banner2.text.contains("牌库已空"), "空牌库魔像应显示牌库已空提示")

	# 抽光 seat0（第 1 张）-> seat0 应实时熄灭
	board.state_machine.submit_mummy_draw_seat(seat0)
	await tree.process_frame
	assert_false(gp0.get_meta("mummy_targetable", false), "抽空某魔像后必须实时取消该魔像高亮")
	assert_true(gp1.get_meta("mummy_targetable", false), "仍有余牌的魔像应保持高亮")

	# 抽光 seat1（第 2 张）-> 自动结束
	board.state_machine.submit_mummy_draw_seat(seat1)
	await tree.process_frame
	assert_equal(st.phase, GameState.Phase.NORMAL, "抽完所有剩余牌后必须自动恢复 NORMAL")

	await _unmount(board)

# ==============================================================================
# 3. B-1 幽灵：多人模式全员明牌讨论弹窗与归还结束
# ==============================================================================
func test_ghost_multiplayer_reveal_dialog_ui() -> void:
	print("  >>> 子测试 3: B-1 幽灵多人模式明牌讨论弹窗展示、防误关与归还结束")
	var ctx: Dictionary = await _create_board_multiplayer(203)
	var board: BoardView = ctx["board"]
	var engine: GameEngine = ctx["engine"]
	var tree: SceneTree = ctx["tree"]
	var st := engine.get_state()
	var seat0: int = st.current_seat_id
	var seat1_hand_before: int = st.players[1].hand.size()

	# 将玩家 2 设为 0 手牌，验证空手牌边界不崩溃
	_clear_player_hand(st, st.players[2])

	var ghost_card := _make_ability_card(st, seat0, &"ABILITY_GHOST", &"B", "摄魂洞察")
	board.refresh_all()
	await tree.process_frame

	# 选中幽灵卡验证提示
	board.state_machine.on_hand_card_clicked(ghost_card.instance_id)
	await tree.process_frame
	assert_true(board.rule_explanation_label.text.contains("公开展示全员手牌"), "多人模式选中幽灵应提示公开讨论")

	# 打入漩涡 -> 弹出 GhostRevealDialog 且绝不抽牌
	board.vortex_slot.slot_clicked.emit(ghost_card.instance_id)
	await tree.process_frame

	assert_equal(st.phase, GameState.Phase.AWAITING_GHOST_DISCUSSION, "多人模式打入幽灵必须进入 AWAITING_GHOST_DISCUSSION")
	assert_equal(st.players[1].hand.size(), seat1_hand_before, "多人模式幽灵绝不能给队友抽牌")
	assert_not_null(board.ghost_reveal_dialog, "收到 ghost_hands_revealed 后必须创建 GhostRevealDialog")
	assert_true(board.ghost_reveal_dialog.visible, "GhostRevealDialog 必须自动弹出可见")
	assert_equal(board.ghost_reveal_dialog.seats_container.get_child_count(), 3, "弹窗应列出全部 3 名玩家分组")

	# 校验空手牌玩家分组显示无手牌提示
	var seat2_section: PanelContainer = board.ghost_reveal_dialog.seats_container.get_child(2) as PanelContainer
	var empty_lbl := seat2_section.find_child("EmptyHandLabel", true, false) as Label
	assert_not_null(empty_lbl, "空手牌玩家栏位必须展示 EmptyHandLabel")
	assert_true(empty_lbl.text.contains("无手牌"), "空手牌玩家应显示无手牌提示")

	# 校验有手牌玩家复用标准卡牌视图
	var seat1_section: PanelContainer = board.ghost_reveal_dialog.seats_container.get_child(1) as PanelContainer
	var cards_row1 := seat1_section.find_child("CardsRow", true, false) as HBoxContainer
	assert_equal(cards_row1.get_child_count(), seat1_hand_before, "队友手牌展示数量必须与实际手牌一致")

	# 尝试撤销 -> 不可撤销
	board.state_machine.cancel_action()
	await tree.process_frame
	assert_true(board.ghost_reveal_dialog.visible, "讨论期间撤销不得关闭明牌弹窗")
	assert_equal(st.phase, GameState.Phase.AWAITING_GHOST_DISCUSSION, "讨论期间不可回退阶段")

	# 点击底部按钮结束讨论 -> 归还手牌并轮转回合
	board.ghost_reveal_dialog.finish_btn.emit_signal("pressed")
	await tree.process_frame
	assert_false(board.ghost_reveal_dialog.visible, "点击结束讨论按钮后弹窗必须关闭")
	assert_equal(st.phase, GameState.Phase.NORMAL, "结束讨论后必须恢复 NORMAL 阶段")
	assert_true(st.current_seat_id != seat0, "结束讨论后回合必须轮转至下一位玩家")

	await _unmount(board)

# ==============================================================================
# 4. B-1 幽灵：单人模式全魔像抽牌播报
# ==============================================================================
func test_ghost_solo_draw_announcement_ui() -> void:
	print("  >>> 子测试 4: B-1 幽灵单人模式全魔像抽牌与播报提示")
	var ctx: Dictionary = await _create_board_solo(204)
	var board: BoardView = ctx["board"]
	var engine: GameEngine = ctx["engine"]
	var tree: SceneTree = ctx["tree"]
	var st := engine.get_state()
	var seat0: int = st.current_seat_id
	var p1_hand_before: int = st.players[1].hand.size()
	_trim_player_deck(st, st.players[2], 0)

	var ghost_card := _make_ability_card(st, seat0, &"ABILITY_GHOST", &"B", "摄魂洞察")
	board.refresh_all()
	await tree.process_frame

	board.state_machine.on_hand_card_clicked(ghost_card.instance_id)
	await tree.process_frame
	assert_true(board.rule_explanation_label.text.contains("单人模式"), "单人模式选中幽灵应提示全魔像抽牌")

	board.vortex_slot.slot_clicked.emit(ghost_card.instance_id)
	await tree.process_frame

	assert_equal(st.phase, GameState.Phase.NORMAL, "单人模式幽灵即时结算，不进入讨论挂起态")
	assert_true(board.ghost_reveal_dialog == null or not board.ghost_reveal_dialog.visible, "单人模式不应弹出多人明牌弹窗")
	assert_equal(st.players[1].hand.size(), p1_hand_before + 1, "单人模式非空魔像应各抽 1 张")
	assert_true(board.rule_explanation_label.text.contains("摄魂洞察"), "引导栏应播报幽灵单人抽牌结果")
	assert_true(board.rule_explanation_label.text.contains("牌库已空"), "空牌库魔像应在播报中清晰标注")

	await _unmount(board)

# ==============================================================================
# 5. B-2 骷髅：满心预警与回心播报反馈
# ==============================================================================
func test_skeleton_full_heart_warning_and_restore_feedback_ui() -> void:
	print("  >>> 子测试 5: B-2 骷髅满心预警、空放播报与回心反馈")
	var ctx: Dictionary = await _create_board_solo(205)
	var board: BoardView = ctx["board"]
	var engine: GameEngine = ctx["engine"]
	var tree: SceneTree = ctx["tree"]
	var st := engine.get_state()
	var seat0: int = st.current_seat_id

	# 情况 A：满心（3/3）选中与空放
	assert_equal(st.resources.spent_hearts, 0, "初始应为满心")
	var skel_card_1 := _make_ability_card(st, seat0, &"ABILITY_SKELETON", &"B", "亡者复苏之骨")
	board.refresh_all()
	await tree.process_frame

	var last_warn := [false]
	board.state_machine.feedback_updated.connect(func(_t: String, w: bool): last_warn[0] = w)

	board.state_machine.on_hand_card_clicked(skel_card_1.instance_id)
	await tree.process_frame
	assert_true(last_warn[0], "满心选中骷髅卡必须触发预警样式 (is_warning = true)")
	assert_true(board.rule_explanation_label.text.contains("满心"), "满心选中骷髅卡必须展示满心预警提示")

	board.vortex_slot.slot_clicked.emit(skel_card_1.instance_id)
	await tree.process_frame
	assert_true(board.rule_explanation_label.text.contains("心心已满"), "满心打入骷髅应播报未产生恢复效果")

	# 情况 B：消耗 1 颗心心后再选中与打出回心
	st.resources.spend_heart(1)
	board._last_available_hearts = st.resources.available_hearts
	var cur_seat: int = st.current_seat_id
	var skel_card_2 := _make_ability_card(st, cur_seat, &"ABILITY_SKELETON", &"B", "亡者复苏之骨")
	board.refresh_all()
	await tree.process_frame

	board.state_machine.on_hand_card_clicked(skel_card_2.instance_id)
	await tree.process_frame
	assert_false(last_warn[0], "未满心选中骷髅卡应为正常提示 (is_warning = false)")
	assert_true(board.rule_explanation_label.text.contains("恢复 1 颗"), "未满心选中骷髅卡应提示可恢复 1 颗心心")

	board.vortex_slot.slot_clicked.emit(skel_card_2.instance_id)
	await tree.process_frame
	assert_equal(st.resources.available_hearts, st.resources.max_hearts, "打出骷髅卡后可用心心应恢复至满心")
	assert_true(board.rule_explanation_label.text.contains("成功恢复 1 颗心心"), "回心后引导栏应播报回心成功")

	await _unmount(board)

# ==============================================================================
# 6. A 组 4 卡（凤凰/美人鱼/国王/妖精）：金色收集槽指引与名牌展示
# ==============================================================================
func test_group_a_four_cards_guidance_and_collected_names_ui() -> void:
	print("  >>> 子测试 6: A 组 4 卡金色【★ 能力牌收集】槽指引与名牌列表展示")
	var ctx: Dictionary = await _create_board_solo(206)
	var board: BoardView = ctx["board"]
	var engine: GameEngine = ctx["engine"]
	var tree: SceneTree = ctx["tree"]
	var st := engine.get_state()

	var test_specs := [
		{"id": &"ABILITY_PHOENIX", "name": "凤凰"},
		{"id": &"ABILITY_MERMAID", "name": "美人鱼"},
		{"id": &"ABILITY_KING", "name": "国王"},
		{"id": &"ABILITY_FAIRY", "name": "妖精"}
	]

	# 先验证 4 张卡选中均只高亮金色收集槽，不高亮漩涡，且文案带金色收集槽指引
	for spec in test_specs:
		var c := _make_ability_card(st, st.current_seat_id, spec["id"], &"A", spec["name"])
		board.refresh_all()
		await tree.process_frame
		board.state_machine.cancel_to_idle()
		board.state_machine.on_hand_card_clicked(c.instance_id)
		await tree.process_frame
		assert_true(board.stage_ability_slot.is_legal, "关卡 A 选中【%s】必须高亮金色收集槽" % spec["name"])
		assert_false(board.vortex_slot.is_legal, "关卡 A 选中【%s】严禁高亮弃牌漩涡槽" % spec["name"])
		assert_true(board.rule_explanation_label.text.contains("★ 能力牌收集"), "选中【%s】引导文案必须提及【★ 能力牌收集】槽" % spec["name"])

	# 依次打入 3 张（凤凰、美人鱼、妖精）到 STAGE_ZONE，验证名牌列表展示与星 6 达成
	var to_play := [&"ABILITY_PHOENIX", &"ABILITY_MERMAID", &"ABILITY_FAIRY"]
	for idx in range(to_play.size()):
		var cur_seat: int = st.current_seat_id
		var ab_id: StringName = to_play[idx]
		var card := _make_ability_card(st, cur_seat, ab_id, &"A", String(ab_id))
		board.refresh_all()
		await tree.process_frame
		board.state_machine.cancel_to_idle()
		board.state_machine.on_hand_card_clicked(card.instance_id)
		board.stage_ability_slot.slot_clicked.emit(card.instance_id)
		await tree.process_frame

	assert_equal(st.stage_a_abilities_played.size(), 3, "应成功打入 3 张 A 组能力卡")
	assert_not_null(board.stage_ability_slot.collected_names_label, "StageAbilitySlot 必须具备 collected_names_label")
	assert_true(board.stage_ability_slot.collected_names_label.visible, "收集后名牌列表标签必须可见")
	var names_txt: String = board.stage_ability_slot.collected_names_label.text
	assert_true(names_txt.contains("凤凰"), "名牌列表必须包含凤凰")
	assert_true(names_txt.contains("美人鱼"), "名牌列表必须包含美人鱼")
	assert_true(names_txt.contains("妖精"), "名牌列表必须包含妖精")
	assert_true(board.stage_ability_slot.progress_bar.value >= 99.9, "集齐 3 张后进度条必须满格 100%")

	await _unmount(board)
