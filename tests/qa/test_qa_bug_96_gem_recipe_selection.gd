# QA 独立黑盒端到端验收套件：Task #96 宝石模块-配方判断错误
# 严格遵循异源盲审原则：从 BoardView 真实场景挂载出发，模拟玩家真实手牌点击、工坊配方按钮点击、
# 主合成按钮点击、神殿供奉槽位点击与取消操作，覆盖跨回合合成、自动降级、全配方已用过滤、
# state_changed("recipe") 高亮联动、Stage 2 锁定态高频防重入打压及 1920x1080 几何审计。
class_name TestQABug96GemRecipeSelection
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const UIGeometryAuditor = preload("res://tests/framework/ui_geometry_auditor.gd")

func _init() -> void:
	super._init("QA-独立验收套件: Task #96 宝石工坊配方选择与已用过滤 E2E")

func run_tests() -> void:
	print("=================================================================")
	print("【QA 独立验收套件】Task #96 宝石模块配方选择端到端黑盒验收")
	print("=================================================================")
	await test_e2e_scene_1_recipe6_then_explicit_recipe1_cross_turn()
	await test_e2e_scene_2_auto_mode_skips_used_recipe6_and_falls_back()
	await test_e2e_scene_3_other_used_recipes_never_misselected()
	await test_e2e_scene_4_workshop_highlight_stage2_lock_cancel_and_geometry()

# ------------------------------------------------------------------------------
# 测试基础设施：1920x1080 真实场景挂载与清理、可控手牌注入
# ------------------------------------------------------------------------------
func _mount_board_1080p(engine: GameEngine) -> BoardView:
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.size = Vector2i(1920, 1080)
		tree.root.add_child(board)
		board.setup(engine)
		await tree.process_frame
		await tree.process_frame
	else:
		board.setup(engine)
	return board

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

func _create_engine_with_revived_eternals(seed_val: int, eternal_count: int = 2) -> GameEngine:
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, seed_val)
	var st := engine.get_state()
	st.revival_shrine.clear()
	var et_keys: Array = st.eternals.keys()
	for i in range(mini(eternal_count, et_keys.size())):
		var eid: StringName = et_keys[i]
		var et: EternalState = st.get_eternal(eid)
		et.status = EternalState.Status.REVIVED
		st.revival_shrine.append(eid)
	return engine

# 为当前活跃玩家配置指定数字序列的手牌，并刷新 BoardView 手牌节点
func _prepare_current_hand_numbers(board: BoardView, numbers: Array[int], colors: Array[int] = []) -> Array[int]:
	var st := board.engine.get_state()
	var player := st.get_current_player()
	var selected_ids: Array[int] = []
	var default_colors: Array[int] = [
		CardDefinition.CardColor.RED,
		CardDefinition.CardColor.BLUE,
		CardDefinition.CardColor.GREEN,
		CardDefinition.CardColor.YELLOW,
		CardDefinition.CardColor.PURPLE
	]

	for i in range(numbers.size()):
		var num: int = numbers[i]
		var col: int = colors[i] if i < colors.size() else default_colors[i % default_colors.size()]
		var def := CardDefinition.new()
		def.card_id = StringName("qa_num_%d_%d_%d" % [num, col, i])
		def.card_type = CardDefinition.CardType.NUMBER
		def.number_value = num
		def.primary_color = col

		if i < player.hand.size():
			var cid: int = player.hand[i]
			var inst := st.get_card(cid)
			inst.definition = def
			inst.modifiers.clear()
			selected_ids.append(cid)
		else:
			var new_id: int = 96000 + st.cards_by_id.size() + i
			var new_inst := CardInstance.new(new_id, def)
			new_inst.owner_seat_id = player.seat_id
			st.cards_by_id[new_id] = new_inst
			player.hand.append(new_id)
			selected_ids.append(new_id)

	board.refresh_all()
	return selected_ids

# 通过真实手牌节点信号模拟玩家逐张点击手牌
func _click_hand_cards_via_ui(board: BoardView, card_ids: Array[int]) -> void:
	for cid in card_ids:
		var cv: Control = board.hand_card_nodes.get(cid, null)
		assert_not_null(cv, "手牌区必须渲染存在对应手牌节点 (cid=%d)" % cid)
		if cv != null and cv.has_signal("card_clicked"):
			cv.card_clicked.emit(cv)

# ==============================================================================
# 场景 1：完整跨回合 E2E 黑盒点击流
# 先用 RECIPE_6（同数字 2 张）成功合成宝石并净化一名永恒者；
# 下一回合手上再次预选 2 张同数字牌，显式点击工坊 RECIPE_1（任意 2 张），
# 验证绝不报错 ERR_RECIPE_ALREADY_USED 且成功合成净化。
# ==============================================================================
func test_e2e_scene_1_recipe6_then_explicit_recipe1_cross_turn() -> void:
	print("  >>> [QA-96-1] 跨回合黑盒 E2E：先用 RECIPE_6 净化，下回合预选同数 2 张显式点击 RECIPE_1")
	var engine := _create_engine_with_revived_eternals(96101, 2)
	var board := await _mount_board_1080p(engine)
	var st := engine.get_state()
	var sm: InputStateMachine = board.state_machine

	var et1_id: StringName = st.revival_shrine[0]
	var et2_id: StringName = st.revival_shrine[1]
	var error_logs: Array[String] = []
	var last_action_err := {"code": &"", "msg": ""}

	sm.feedback_updated.connect(func(msg: String, is_warn: bool):
		if is_warn:
			error_logs.append(msg)
	)
	sm.action_executed.connect(func(_cmd: GameCommand, res: ValidationResult):
		if not res.is_valid:
			last_action_err["code"] = res.error_code
			last_action_err["msg"] = res.error_message
	)

	# --- 回合 1：真实点击 2 张同数字牌 (4, 4)，显式点击工坊 RECIPE_6 合成并净化 et1 ---
	var turn1_pair := _prepare_current_hand_numbers(board, [4, 4])
	await _wait_frames(2)

	_click_hand_cards_via_ui(board, turn1_pair)
	var btn_r6: Button = board.recipe_buttons.get(RuleEngine.RECIPE_6)
	var btn_r1: Button = board.recipe_buttons.get(RuleEngine.RECIPE_1)
	assert_not_null(btn_r6, "工坊必须包含 RECIPE_6 按钮")
	assert_not_null(btn_r1, "工坊必须包含 RECIPE_1 按钮")
	assert_false(btn_r6.disabled, "回合 1 时 RECIPE_6 按钮应可用")
	assert_false(btn_r1.disabled, "回合 1 时 RECIPE_1 按钮应可用")

	# 点击工坊「同数 2 张」按钮
	btn_r6.pressed.emit()
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_6, "点击 RECIPE_6 按钮后激活配方应为 RECIPE_6")
	assert_equal(btn_r6.modulate, Color(1.2, 1.2, 1.0, 1.0), "点击 RECIPE_6 后按钮应高亮")

	# 点击「确认合成」进入 Stage 2 供奉锁定，再点击神座 0 净化 et1
	board.btn_confirm_craft.pressed.emit()
	assert_equal(sm.craft_stage, 2, "双神明在场未选目标时确认合成应进入 Stage 2")
	board.revival_area.shrine_slot_selected.emit(0, et1_id)

	# 刷新并核对回合 1 结果（绕开 0.35s 飞跃动效延迟直接调用 refresh_all 模拟动效收尾）
	board.refresh_all()
	await _wait_frames(2)

	assert_equal(st.get_eternal(et1_id).status, EternalState.Status.PURIFIED, "回合 1 使用 RECIPE_6 必须成功净化第一位永恒者")
	assert_true(st.is_recipe_used(RuleEngine.RECIPE_6), "回合 1 后 RECIPE_6 必须标记为已使用")
	assert_false(st.is_recipe_used(RuleEngine.RECIPE_1), "回合 1 后 RECIPE_1 必须仍为未使用")
	assert_true(btn_r6.disabled, "RECIPE_6 使用后工坊按钮必须变为禁用态")
	assert_false(btn_r1.disabled, "RECIPE_1 未使用，工坊按钮必须保持可点击态")
	assert_equal(last_action_err["code"], &"", "回合 1 合成过程不得出现任何动作失败")

	# --- 回合 2：当前玩家再次手选 2 张同数字牌 (7, 7)，显式点击工坊 RECIPE_1（「任意 2 张」）---
	error_logs.clear()
	last_action_err["code"] = &""
	last_action_err["msg"] = ""

	var turn2_pair := _prepare_current_hand_numbers(board, [7, 7])
	await _wait_frames(2)

	_click_hand_cards_via_ui(board, turn2_pair)
	assert_equal(sm.selected_hand_cards.size(), 2, "回合 2 应通过手牌点击预选 2 张同数牌")

	# 玩家显式点击工坊「任意 2 张」(RECIPE_1)
	btn_r1.pressed.emit()
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "点击 RECIPE_1 后必须进入制宝模式")
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_1, "显式点击 RECIPE_1 绝不可被自动篡改为已用的 RECIPE_6")
	assert_equal(btn_r1.modulate, Color(1.2, 1.2, 1.0, 1.0), "显式点击 RECIPE_1 后工坊按钮必须高亮")
	assert_equal(sm.selected_craft_cards.size(), 2, "预选的 2 张同数牌应完整吸附进素材槽")

	# 点击「确认合成」并点击神座 1 净化 et2
	board.btn_confirm_craft.pressed.emit()
	if sm.craft_stage == 2:
		board.revival_area.shrine_slot_selected.emit(1, et2_id)

	board.refresh_all()
	await _wait_frames(2)

	assert_not_equal(last_action_err["code"], &"ERR_RECIPE_ALREADY_USED", "显式点击 RECIPE_1 绝不可触发 ERR_RECIPE_ALREADY_USED")
	assert_equal(last_action_err["code"], &"", "回合 2 使用 RECIPE_1 合成必须完全合法无错误码")
	assert_equal(error_logs.size(), 0, "回合 2 合成全程不得弹出任何警告错误提示")
	assert_equal(st.get_eternal(et2_id).status, EternalState.Status.PURIFIED, "回合 2 使用 RECIPE_1 必须成功净化第二位永恒者")
	assert_true(st.is_recipe_used(RuleEngine.RECIPE_1), "回合 2 成功后 RECIPE_1 应记入已使用列表")

	await _unmount_and_free(board)

# ==============================================================================
# 场景 2：RECIPE_6 已使用后点击主合成按钮（自动模式 &""）
# 验证自动跳过已用配方并降级选中可用的 RECIPE_1；以及两者均已用时的安全回退。
# ==============================================================================
func test_e2e_scene_2_auto_mode_skips_used_recipe6_and_falls_back() -> void:
	print("  >>> [QA-96-2] 主合成按钮自动模式：RECIPE_6 已用自动降级 RECIPE_1 及双已用回退")
	var engine := _create_engine_with_revived_eternals(96102, 1)
	var board := await _mount_board_1080p(engine)
	var st := engine.get_state()
	var sm: InputStateMachine = board.state_machine
	var et1_id: StringName = st.revival_shrine[0]

	# 2.1 仅 RECIPE_6 已用 + 预选 2 张同数牌 (8, 8) + 点击主合成按钮 btn_mode_craft
	st.used_recipes = [RuleEngine.RECIPE_6]
	var pair_ids := _prepare_current_hand_numbers(board, [8, 8])
	await _wait_frames(2)

	_click_hand_cards_via_ui(board, pair_ids)
	board.btn_mode_craft.pressed.emit()

	var btn_r1: Button = board.recipe_buttons.get(RuleEngine.RECIPE_1)
	var btn_r6: Button = board.recipe_buttons.get(RuleEngine.RECIPE_6)
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_1, "RECIPE_6 已用时点击主合成按钮必须自动降级选中 RECIPE_1")
	assert_equal(btn_r1.modulate, Color(1.2, 1.2, 1.0, 1.0), "自动降级至 RECIPE_1 后，RECIPE_1 按钮必须呈现高亮")
	assert_true(btn_r6.disabled, "已使用的 RECIPE_6 按钮必须维持禁用态")
	assert_equal(btn_r6.modulate, Color(0.4, 0.4, 0.4, 0.5), "已使用的 RECIPE_6 按钮必须保持暗灰态不得误高亮")

	# 单神明在场时直接点击确认合成，验证端到端合成净化成功
	var action_failed := {"flag": false}
	sm.action_executed.connect(func(_cmd: GameCommand, res: ValidationResult):
		if not res.is_valid:
			action_failed["flag"] = true
	)
	board.btn_confirm_craft.pressed.emit()
	assert_false(action_failed["flag"], "自动降级至 RECIPE_1 后确认合成必须执行成功")
	assert_equal(st.get_eternal(et1_id).status, EternalState.Status.PURIFIED, "自动降级合成必须成功净化永恒者")
	assert_true(st.is_recipe_used(RuleEngine.RECIPE_1), "自动降级合成完成后 RECIPE_1 必须记为已使用")

	await _unmount_and_free(board)

	# 2.2 极端边界：RECIPE_6 与 RECIPE_1 均已用时，预选 2 张同数牌点击主合成按钮应回退至首个可用配方 (RECIPE_2)
	var engine2 := _create_engine_with_revived_eternals(96103, 1)
	var board2 := await _mount_board_1080p(engine2)
	var st2 := engine2.get_state()
	var sm2: InputStateMachine = board2.state_machine
	st2.used_recipes = [RuleEngine.RECIPE_1, RuleEngine.RECIPE_6]

	var pair_ids2 := _prepare_current_hand_numbers(board2, [2, 2])
	await _wait_frames(2)
	_click_hand_cards_via_ui(board2, pair_ids2)
	board2.btn_mode_craft.pressed.emit()

	assert_not_equal(sm2.selected_craft_recipe, RuleEngine.RECIPE_6, "RECIPE_6 与 RECIPE_1 均已用时不得选中 RECIPE_6")
	assert_not_equal(sm2.selected_craft_recipe, RuleEngine.RECIPE_1, "RECIPE_6 与 RECIPE_1 均已用时不得选中 RECIPE_1")
	assert_equal(sm2.selected_craft_recipe, RuleEngine.RECIPE_2, "RECIPE_6 与 RECIPE_1 均已用时应回退至首个可用配方 RECIPE_2")

	await _unmount_and_free(board2)

# ==============================================================================
# 场景 3：验证其他配方（RECIPE_5 / RECIPE_7 / RECIPE_8）已用时均不会被误选
# 以及仅剩单一可用配方时的极限过滤验证。
# ==============================================================================
func test_e2e_scene_3_other_used_recipes_never_misselected() -> void:
	print("  >>> [QA-96-3] 已用配方过滤矩阵：RECIPE_5 / RECIPE_7 / RECIPE_8 及仅剩单配方极值")

	# 3.1 RECIPE_5 (1 或 9 单张) 已用：预选 1 张数字 1 与数字 9 均不可选中 RECIPE_5
	for num in [1, 9]:
		var eng5 := _create_engine_with_revived_eternals(96110 + num, 1)
		var board5 := await _mount_board_1080p(eng5)
		var st5 := eng5.get_state()
		st5.used_recipes = [RuleEngine.RECIPE_5]
		var ids5 := _prepare_current_hand_numbers(board5, [num])
		await _wait_frames(2)

		_click_hand_cards_via_ui(board5, ids5)
		board5.btn_mode_craft.pressed.emit()

		assert_not_equal(board5.state_machine.selected_craft_recipe, RuleEngine.RECIPE_5, "RECIPE_5 已用时预选数字 %d 不得误选 RECIPE_5" % num)
		assert_true(st5.get_available_recipes().has(board5.state_machine.selected_craft_recipe), "RECIPE_5 已用时选中的回退配方必须在可用列表中")
		await _unmount_and_free(board5)

	# 3.2 RECIPE_7 (同数 3 张) 已用：预选 (5, 5, 5) 不得误选 RECIPE_7
	var eng7 := _create_engine_with_revived_eternals(96120, 1)
	var board7 := await _mount_board_1080p(eng7)
	var st7 := eng7.get_state()
	st7.used_recipes = [RuleEngine.RECIPE_7]
	var ids7 := _prepare_current_hand_numbers(board7, [5, 5, 5])
	await _wait_frames(2)

	_click_hand_cards_via_ui(board7, ids7)
	board7.btn_mode_craft.pressed.emit()

	assert_not_equal(board7.state_machine.selected_craft_recipe, RuleEngine.RECIPE_7, "RECIPE_7 已用时预选 3 张同数牌不得误选 RECIPE_7")
	assert_true(st7.get_available_recipes().has(board7.state_machine.selected_craft_recipe), "RECIPE_7 已用时回退配方必须有效可用")
	await _unmount_and_free(board7)

	# 3.3 RECIPE_8 (1・5・9) 已用：预选 (1, 5, 9) 不得误选 RECIPE_8
	var eng8 := _create_engine_with_revived_eternals(96121, 1)
	var board8 := await _mount_board_1080p(eng8)
	var st8 := eng8.get_state()
	st8.used_recipes = [RuleEngine.RECIPE_8]
	var ids8 := _prepare_current_hand_numbers(board8, [1, 5, 9])
	await _wait_frames(2)

	_click_hand_cards_via_ui(board8, ids8)
	board8.btn_mode_craft.pressed.emit()

	assert_not_equal(board8.state_machine.selected_craft_recipe, RuleEngine.RECIPE_8, "RECIPE_8 已用时预选 1・5・9 不得误选 RECIPE_8")
	assert_true(st8.get_available_recipes().has(board8.state_machine.selected_craft_recipe), "RECIPE_8 已用时回退配方必须有效可用")
	await _unmount_and_free(board8)

	# 3.4 极限压测：7 个配方全部已用，仅剩 RECIPE_4 可用，预选 (1, 5, 9) 点击主合成按钮必须落到 RECIPE_4
	var eng_last := _create_engine_with_revived_eternals(96122, 1)
	var board_last := await _mount_board_1080p(eng_last)
	var st_last := eng_last.get_state()
	st_last.used_recipes = [
		RuleEngine.RECIPE_1, RuleEngine.RECIPE_2, RuleEngine.RECIPE_3,
		RuleEngine.RECIPE_5, RuleEngine.RECIPE_6, RuleEngine.RECIPE_7, RuleEngine.RECIPE_8
	]
	var ids_last := _prepare_current_hand_numbers(board_last, [1, 5, 9])
	await _wait_frames(2)

	_click_hand_cards_via_ui(board_last, ids_last)
	board_last.btn_mode_craft.pressed.emit()

	assert_equal(board_last.state_machine.selected_craft_recipe, RuleEngine.RECIPE_4, "仅剩 RECIPE_4 可用时自动模式必须精准选中 RECIPE_4")
	await _unmount_and_free(board_last)

# ==============================================================================
# 场景 4：实机 UI 场景级核查
# 1) BoardView 与 BoardWorkshopPresenter 收到 state_changed 的 "recipe" 键后高亮 100% 一致；
# 2) Stage 2 锁定态高频点击其他配方与主合成按钮均不可重入重置；
# 3) 中途取消回滚恢复默认态与高亮清除；
# 4) 1920x1080 下 UIGeometryAuditor 扫描通过。
# ==============================================================================
func test_e2e_scene_4_workshop_highlight_stage2_lock_cancel_and_geometry() -> void:
	print("  >>> [QA-96-4] UI 高亮联动、Stage 2 高频防重入、取消回滚与 1920x1080 几何审计")
	var engine := _create_engine_with_revived_eternals(96130, 2)
	var board := await _mount_board_1080p(engine)
	var st := engine.get_state()
	var sm: InputStateMachine = board.state_machine
	var et1_id: StringName = st.revival_shrine[0]

	# 预先将 RECIPE_6 置为已用，检查暗灰禁用与其他可用按钮高亮隔离
	st.used_recipes = [RuleEngine.RECIPE_6]
	var hand_ids := _prepare_current_hand_numbers(board, [3, 3, 6])
	await _wait_frames(2)

	var signal_capture := {"has_recipe_key": false, "recipe": &""}
	sm.state_changed.connect(func(_st_enum: InputStateMachine.State, ctx: StateChangeContext):
		signal_capture["has_recipe_key"] = (ctx != null and ctx.recipe != &"")
		signal_capture["recipe"] = ctx.recipe if ctx != null else &""
	)

	# 4.1 逐一点击多个可用配方按钮，校验 state_changed("recipe") 与工坊高亮 100% 同步
	var test_recipes: Array[StringName] = [
		RuleEngine.RECIPE_1,
		RuleEngine.RECIPE_2,
		RuleEngine.RECIPE_3,
		RuleEngine.RECIPE_8
	]
	for target_r in test_recipes:
		var target_btn: Button = board.recipe_buttons.get(target_r)
		assert_not_null(target_btn, "配方按钮 %s 必须存在" % String(target_r))
		target_btn.pressed.emit()

		assert_true(signal_capture["has_recipe_key"], "点击 %s 后 state_changed 上下文必须包含 \"recipe\" 键" % String(target_r))
		assert_equal(signal_capture["recipe"], target_r, "state_changed[\"recipe\"] 必须与点击配方 %s 严格一致" % String(target_r))
		assert_equal(target_btn.modulate, Color(1.2, 1.2, 1.0, 1.0), "激活配方 %s 按钮必须呈高亮色" % String(target_r))

		for other_r in RuleEngine.ALL_RECIPES:
			if other_r == target_r:
				continue
			var other_btn: Button = board.recipe_buttons.get(other_r)
			if st.is_recipe_used(other_r):
				assert_equal(other_btn.modulate, Color(0.4, 0.4, 0.4, 0.5), "已用配方 %s 必须维持暗灰态" % String(other_r))
			else:
				assert_equal(other_btn.modulate, Color.WHITE, "未选中的可用配方 %s 必须保持默认白色" % String(other_r))

	# 4.2 Stage 1 取消回滚测试：在 Stage 1 点击取消应安全退回 IDLE 且清除高亮
	var btn_r1: Button = board.recipe_buttons.get(RuleEngine.RECIPE_1)
	btn_r1.pressed.emit()
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "点击 RECIPE_1 后应进入 CRAFT_MODE Stage 1")
	assert_equal(btn_r1.modulate, Color(1.2, 1.2, 1.0, 1.0), "Stage 1 选中 RECIPE_1 时按钮应高亮")
	board.btn_cancel_action.pressed.emit()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "Stage 1 点击取消应安全回滚至 IDLE")
	assert_equal(btn_r1.modulate, Color.WHITE, "Stage 1 取消回到 IDLE 后 RECIPE_1 高亮必须清除恢复白色")

	# 4.3 重新选满 2 张牌进入 Stage 1 -> 几何审计 -> 推进进入 Stage 2 锁定态高频打压
	_click_hand_cards_via_ui(board, [hand_ids[0], hand_ids[1]])
	btn_r1.pressed.emit()
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_1, "Stage 1 应稳定锁定 RECIPE_1")

	# 1920x1080 CRAFT_MODE 高亮态 UI 几何与遮挡审计
	await _wait_frames(2)
	var geo_res := UIGeometryAuditor.audit_tree(board, true)
	if not geo_res.passed:
		for iss in geo_res.issues:
			print("    ⚠️ 发现几何缺陷: ", iss)
	assert_true(geo_res.passed, "CRAFT_MODE 工坊高亮态下 BoardView 在 1920x1080 下不得存在几何塌陷/重叠/越界")

	# 点击确认合成，由于双神明在场且未选目标，进入 Stage 2 锁定态
	board.btn_confirm_craft.pressed.emit()
	assert_equal(sm.craft_stage, 2, "确认合成后应进入 Stage 2 神殿供奉锁定态")
	assert_true(sm.is_consecration_locked, "Stage 2 必须设置 is_consecration_locked = true")
	var locked_cards_snapshot := sm.selected_craft_cards.duplicate()

	# 高频破坏打压：连续点击其他配方按钮各 3 次 + 主合成按钮 5 次 + 取消按钮 3 次
	for _round in range(3):
		for spam_r in [RuleEngine.RECIPE_2, RuleEngine.RECIPE_3, RuleEngine.RECIPE_5, RuleEngine.RECIPE_8]:
			var spam_btn: Button = board.recipe_buttons.get(spam_r)
			if spam_btn:
				spam_btn.pressed.emit()
	for _i in range(5):
		board.btn_mode_craft.pressed.emit()
	for _j in range(3):
		board.btn_cancel_action.pressed.emit()

	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "Stage 2 锁定态下按取消按钮不得撤销退回 IDLE")
	assert_equal(sm.craft_stage, 2, "Stage 2 锁定态高频点击其他按钮后不得被重置回 Stage 1")
	assert_true(sm.is_consecration_locked, "Stage 2 锁定态高频打压后 is_consecration_locked 必须仍为 true")
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_1, "Stage 2 锁定态高频打压后配方不得被篡改")
	assert_equal(sm.selected_craft_cards, locked_cards_snapshot, "Stage 2 锁定态高频打压后已锁素材手牌不得被清空或改写")
	assert_equal(btn_r1.modulate, Color(1.2, 1.2, 1.0, 1.0), "Stage 2 锁定态高频打压后 RECIPE_1 高亮不得丢失")

	# 高频打压后点击神座 0 仍应正常完成供奉净化闭环
	board.revival_area.shrine_slot_selected.emit(0, et1_id)
	assert_equal(st.get_eternal(et1_id).status, EternalState.Status.PURIFIED, "Stage 2 锁定态打压后点击神座仍应顺利完成合成与净化")
	assert_false(sm.is_consecration_locked, "供奉净化完成后 is_consecration_locked 必须解除")

	await _unmount_and_free(board)
