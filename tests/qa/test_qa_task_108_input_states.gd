# QA 独立黑盒验收套件：Task #108 InputStateMachine 状态对象化拆分
# 严格遵循独立盲审原则：直接依据 PRD_108_InputStateMachine_States.md 与《官方规则母本》编写，
# 验证多模式高频切换零残留隔离、Task #80 智能吸附/FIFO/截断/降级/Stage 2 供奉锁、
# 全部 19 入口全局守卫矩阵、能力卡多步目标流、兼容属性直写、空值/终局防御，
# 以及 1920x1080 BoardView 真实黑盒点击流与 UIGeometryAuditor 几何审计。
class_name TestQATask108InputStates
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const UIGeometryAuditor := preload("res://tests/framework/ui_geometry_auditor.gd")

func _init() -> void:
	super._init("QA-独立验收套件: Task #108 InputStateMachine 状态对象化拆分")

func run_tests() -> void:
	print("=================================================================")
	print("【QA 独立验收套件】Task #108 InputStateMachine 状态对象化质量验收")
	print("=================================================================")
	test_qa_01_high_freq_mode_cycling_and_zero_residual_isolation()
	test_qa_02_task80_adsorption_fifo_truncate_and_cancel_preservation()
	test_qa_03_stage2_consecration_lock_and_all_guard_interceptions()
	test_qa_04_ability_target_streams_compat_writes_and_null_gameover_guards()
	await test_qa_05_board_view_e2e_blackbox_flow_and_ui_geometry()

# ------------------------------------------------------------------------------
# 测试辅助设施
# ------------------------------------------------------------------------------
func _create_engine(seed_val: int = 108, multiplayer_seats: int = 0) -> GameEngine:
	var engine := GameEngine.new()
	if multiplayer_seats >= 2:
		var cfg := StageRunConfig.create_multiplayer(multiplayer_seats, &"STAGE_A_NATURE_STAR")
		engine.initialize_stage_a(cfg, seed_val)
	else:
		engine.initialize_stage_a(null, seed_val)
	return engine

func _revive_eternal_to_shrine(st: GameState, eternal_id: StringName, slot_idx: int) -> void:
	var et := st.get_eternal(eternal_id)
	if et != null:
		et.revive_into_shrine(slot_idx)
		if not st.revival_shrine.has(eternal_id):
			var arr := st.revival_shrine.duplicate()
			arr.append(eternal_id)
			st.revival_shrine = arr

func _create_number_card_in_hand(st: GameState, seat_id: int, num: int, color: CardDefinition.CardColor = CardDefinition.CardColor.RED) -> int:
	var def := CardDefinition.new()
	def.card_id = StringName("QA108_NUM_%d_%d" % [num, st.next_instance_id])
	def.card_type = CardDefinition.CardType.NUMBER
	def.rarity = CardDefinition.Rarity.COMMON
	def.number_value = num
	def.primary_color = color
	def.secondary_color = CardDefinition.CardColor.NONE
	def.description = "QA测试数字牌 %d" % num
	var inst := st.create_card_instance(def, seat_id)
	CardZones.move_card(st, inst.instance_id, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_hand(seat_id))
	return inst.instance_id

func _create_ability_card_in_hand(st: GameState, seat_id: int, ability_id: StringName, eternal_group: StringName = &"C") -> int:
	var def := CardDefinition.new()
	def.card_id = StringName("QA108_AB_%s_%d" % [String(ability_id), st.next_instance_id])
	def.card_type = CardDefinition.CardType.ABILITY
	def.rarity = CardDefinition.Rarity.COMMON
	def.ability_id = ability_id
	def.eternal_group = eternal_group
	def.description = InputStateMachine.get_ability_short_name(ability_id)
	var inst := st.create_card_instance(def, seat_id)
	CardZones.move_card(st, inst.instance_id, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_hand(seat_id))
	return inst.instance_id

func _create_rare_wild_card_in_vortex(st: GameState) -> int:
	var def := CardDefinition.new()
	def.card_id = StringName("QA108_RARE_%d" % st.next_instance_id)
	def.card_type = CardDefinition.CardType.RARE
	def.rarity = CardDefinition.Rarity.RARE
	def.number_value = 0
	def.primary_color = CardDefinition.CardColor.NONE
	def.description = "神鹿 R 牌"
	var inst := st.create_card_instance(def, -1)
	CardZones.move_card(st, inst.instance_id, CardInstance.Zone.VORTEX)
	return inst.instance_id

func _create_number_card_in_river(st: GameState, num: int) -> int:
	var def := CardDefinition.new()
	def.card_id = StringName("QA108_RV_%d_%d" % [num, st.next_instance_id])
	def.card_type = CardDefinition.CardType.NUMBER
	def.rarity = CardDefinition.Rarity.COMMON
	def.number_value = num
	def.primary_color = CardDefinition.CardColor.BLUE
	def.description = "QA河流数字牌 %d" % num
	var inst := st.create_card_instance(def, -1)
	CardZones.move_card(st, inst.instance_id, CardInstance.Zone.RIVER)
	return inst.instance_id

func _assert_all_compat_defaults(sm: InputStateMachine, label: String) -> void:
	assert_equal(sm.craft_stage, 1, "%s: craft_stage 必须归位 1" % label)
	assert_false(sm.is_consecration_locked, "%s: is_consecration_locked 必须归位 false" % label)
	assert_true(sm.selected_craft_cards.is_empty(), "%s: selected_craft_cards 必须为空" % label)
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_BASIC_2, "%s: selected_craft_recipe 必须归位 RECIPE_2" % label)
	assert_equal(sm.selected_recipe, RuleEngine.RECIPE_BASIC_2, "%s: selected_recipe 必须归位 RECIPE_2" % label)
	assert_equal(sm.selected_appease_curse, &"", "%s: selected_appease_curse 必须归位空" % label)
	assert_equal(sm.selected_craft_shrine_slot, -1, "%s: selected_craft_shrine_slot 必须归位 -1" % label)
	assert_equal(sm.selected_craft_eternal_id, &"", "%s: selected_craft_eternal_id 必须归位空" % label)
	assert_equal(sm.selected_give_target_seat, -1, "%s: selected_give_target_seat 必须归位 -1" % label)
	assert_equal(sm.selected_give_extra_card, -1, "%s: selected_give_extra_card 必须归位 -1" % label)
	assert_equal(sm.pending_ability_id, &"", "%s: pending_ability_id 必须归位空" % label)
	assert_equal(sm.pending_ability_card_id, -1, "%s: pending_ability_card_id 必须归位 -1" % label)
	assert_equal(sm.pending_ability_recipe, &"", "%s: pending_ability_recipe 必须归位空" % label)
	assert_true(sm.pending_ability_targets.is_empty(), "%s: pending_ability_targets 必须为空" % label)
	assert_equal(sm.pending_ability_shrine_slot, -1, "%s: pending_ability_shrine_slot 必须归位 -1" % label)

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

# ------------------------------------------------------------------------------
# QA-01: 多模式高频切换、状态对象隔离与零残留复位验证
# ------------------------------------------------------------------------------
func test_qa_01_high_freq_mode_cycling_and_zero_residual_isolation() -> void:
	print("  >>> [QA-01] 多模式高频循环切换、私有 Context 隔离与零残留复位")
	var engine := _create_engine(10801)
	var st := engine.get_state()
	_revive_eternal_to_shrine(st, &"ET_PHOENIX", 0)
	_revive_eternal_to_shrine(st, &"ET_MERMAID", 1)

	var sm := InputStateMachine.new(engine)
	var p0 := st.get_current_player()
	var c1: int = p0.hand[0]
	var c2: int = p0.hand[1]
	var witch_cid := _create_ability_card_in_hand(st, 0, &"ABILITY_WITCH", &"B")
	var kraken_cid := _create_ability_card_in_hand(st, 0, &"ABILITY_KRAKEN", &"C")
	var tax_cid := _create_number_card_in_hand(st, 0, 7, CardDefinition.CardColor.BLUE)

	# 给生命之河填充 2 张卡供克拉肯使用
	_create_number_card_in_river(st, 2)
	_create_number_card_in_river(st, 4)

	for cycle in range(12):
		# 1. IDLE -> PLAY_MODE -> CRAFT_MODE (配置神座与配方)
		sm.on_hand_card_clicked(c1)
		sm.on_hand_card_clicked(c2)
		assert_equal(sm.current_state, InputStateMachine.State.PLAY_MODE, "循环 %d: 应处于 PLAY_MODE" % cycle)
		sm.start_craft_mode(RuleEngine.RECIPE_2)
		assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "循环 %d: 应处于 CRAFT_MODE" % cycle)
		sm.select_craft_target_eternal(1, &"ET_MERMAID")
		assert_equal(sm.selected_craft_shrine_slot, 1, "循环 %d: 神座应为 1" % cycle)
		assert_equal(sm.selected_craft_eternal_id, &"ET_MERMAID", "循环 %d: 永恒者应为 ET_MERMAID" % cycle)

		# 2. CRAFT_MODE -> GIVE_MODE（验证离开 CRAFT_MODE 后所有制宝数据归位默认）
		sm.start_give_mode()
		assert_equal(sm.current_state, InputStateMachine.State.GIVE_MODE, "循环 %d: 应处于 GIVE_MODE" % cycle)
		assert_equal(sm.selected_craft_shrine_slot, -1, "循环 %d: 离开 CraftState 后神座立即归位 -1" % cycle)
		assert_equal(sm.selected_craft_eternal_id, &"", "循环 %d: 离开 CraftState 后永恒者立即归位空" % cycle)
		assert_true(sm.selected_craft_cards.is_empty(), "循环 %d: 离开 CraftState 后制宝素材立即清空" % cycle)

		sm.set_give_target_seat(1)
		assert_equal(sm.selected_give_target_seat, 1, "循环 %d: 传牌目标席位应为 1" % cycle)

		# 3. 撤销回 IDLE -> 验证传牌私有数据立即清零且保留手牌选中
		sm.cancel_action()
		assert_equal(sm.current_state, InputStateMachine.State.IDLE, "循环 %d: 撤销后回 IDLE" % cycle)
		_assert_all_compat_defaults(sm, "循环 %d 传牌撤销回 IDLE" % cycle)
		assert_false(sm.selected_hand_cards.is_empty(), "循环 %d: cancel_action 必须保留手牌选中" % cycle)

		# 4. 切入 ABILITY_TARGET_MODE (女巫选配方) -> 切入克拉肯选 1 张 -> cancel_to_idle 彻底清零
		sm.play_card_to_vortex(witch_cid)
		assert_equal(sm.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "循环 %d: 应切入女巫 ABILITY_TARGET_MODE" % cycle)
		sm.select_witch_recipe(RuleEngine.RECIPE_3)
		assert_equal(sm.pending_ability_recipe, RuleEngine.RECIPE_3, "循环 %d: 女巫配方应为 RECIPE_3" % cycle)

		sm.cancel_action()
		assert_equal(sm.current_state, InputStateMachine.State.IDLE, "循环 %d: 女巫撤销应回到 IDLE" % cycle)
		_assert_all_compat_defaults(sm, "循环 %d 女巫撤销回 IDLE" % cycle)

		sm.play_card_to_vortex(kraken_cid)
		assert_equal(sm.pending_ability_id, &"ABILITY_KRAKEN", "循环 %d: 应切入克拉肯模式" % cycle)
		assert_equal(sm.pending_ability_recipe, &"", "循环 %d: 新建 AbilityContext 不得残留女巫配方" % cycle)
		sm.on_slot_clicked(-1, 0, true)
		assert_equal(sm.pending_ability_targets.size(), 1, "循环 %d: 克拉肯已选 1 张河流牌" % cycle)

		sm.cancel_to_idle()
		assert_equal(sm.current_state, InputStateMachine.State.IDLE, "循环 %d: cancel_to_idle 回到 IDLE" % cycle)
		_assert_all_compat_defaults(sm, "循环 %d cancel_to_idle" % cycle)
		assert_true(sm.selected_hand_cards.is_empty(), "循环 %d: cancel_to_idle 必须清空手牌缓冲" % cycle)
		assert_equal(sm.selected_hand_card_id, -1, "循环 %d: cancel_to_idle 必须复位 selected_hand_card_id" % cycle)

	# 避免未使用警告
	assert_true(tax_cid > 0, "测试牌实例创建应有效")

# ------------------------------------------------------------------------------
# QA-02: Task #80 智能吸附、FIFO 上限、配方截断、撤销保留与传牌降级/骷髅税
# ------------------------------------------------------------------------------
func test_qa_02_task80_adsorption_fifo_truncate_and_cancel_preservation() -> void:
	print("  >>> [QA-02] Task #80 吸附/FIFO/截断/降级/撤销保留与传牌边界")
	var engine := _create_engine(10802)
	var st := engine.get_state()
	_revive_eternal_to_shrine(st, &"ET_PHOENIX", 0)
	_revive_eternal_to_shrine(st, &"ET_SKELETON", 1)

	var sm := InputStateMachine.new(engine)
	var sig_box := {"last_state": -1, "last_ctx": null}
	sm.state_changed.connect(func(ns: InputStateMachine.State, c: StateChangeContext):
		sig_box["last_state"] = ns
		sig_box["last_ctx"] = c
	)

	# 构造可控手牌：1, 5, 9, 4
	var c1 := _create_number_card_in_hand(st, 0, 1, CardDefinition.CardColor.RED)
	var c5 := _create_number_card_in_hand(st, 0, 5, CardDefinition.CardColor.BLUE)
	var c9 := _create_number_card_in_hand(st, 0, 9, CardDefinition.CardColor.GREEN)
	var c4 := _create_number_card_in_hand(st, 0, 4, CardDefinition.CardColor.YELLOW)

	# 1. PLAY_MODE 4 张连点触发 FIFO 淘汰第 1 张，上限 3 张
	sm.on_hand_card_clicked(c1)
	sm.on_hand_card_clicked(c5)
	sm.on_hand_card_clicked(c9)
	assert_equal(sm.selected_hand_cards.size(), 3, "PLAY_MODE 选中 3 张应全保留")
	sm.on_hand_card_clicked(c4)
	assert_equal(sm.selected_hand_cards.size(), 3, "PLAY_MODE 选中第 4 张必须维持上限 3 张")
	assert_false(sm.selected_hand_cards.has(c1), "PLAY_MODE 第 4 张点击必须 FIFO 挤出最早的 c1")
	assert_equal(sm.selected_hand_card_id, c4, "PLAY_MODE 主选中指针应为最新点击的 c4")

	# 全反选自动回 IDLE
	sm.on_hand_card_clicked(c5)
	sm.on_hand_card_clicked(c9)
	sm.on_hand_card_clicked(c4)
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "PLAY_MODE 反选清空全部手牌必须自动退回 IDLE")

	# 2. 选中 1, 5, 9 智能匹配 RECIPE_8，然后切 RECIPE_5 自动尾部截断为 1 张
	sm.on_hand_card_clicked(c1)
	sm.on_hand_card_clicked(c5)
	sm.on_hand_card_clicked(c9)
	sm.start_craft_mode(&"")
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "应进入 CRAFT_MODE")
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_8, "1・5・9 候选牌应智能匹配 RECIPE_8")
	assert_equal(sm.selected_craft_cards.size(), 3, "RECIPE_8 应吸附全部 3 张素材")

	sm.set_craft_parameters(RuleEngine.RECIPE_5)
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_5, "切换配方应更新为 RECIPE_5")
	assert_equal(sm.selected_craft_cards.size(), 1, "切至 1 张配方时必须从尾部截断至 1 张")
	assert_equal(sm.selected_hand_cards.size(), 1, "共享手牌缓冲应同步截断至 1 张")
	assert_equal(sm.selected_craft_cards[0], c1, "尾部截断应保留首张 c1")

	# 3. CRAFT_MODE Stage 1 撤销回 IDLE 必须保留手牌并在 StateChangeContext 携带保留信息
	sm.cancel_action()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "Stage 1 撤销应返回 IDLE")
	assert_equal(sig_box["last_state"], InputStateMachine.State.IDLE, "state_changed 应发射 IDLE")
	var last_ctx: StateChangeContext = sig_box["last_ctx"]
	assert_not_null(last_ctx, "state_changed 应附带强类型 StateChangeContext")
	if last_ctx != null:
		assert_equal(last_ctx.selected_card_id, c1, "IDLE 保留上下文 selected_card_id 应为 c1")
		assert_equal(last_ctx.selected_cards.size(), 1, "IDLE 保留上下文 selected_cards 数量应为 1")

	# 4. GIVE_MODE 多张候选降级保留最后 1 张 + 禁止自传 + 骷髅税额外弃牌 + 心心不足拦截
	sm.on_hand_card_clicked(c5) # 再加入 c5 成为 2 张
	sm.start_give_mode()
	assert_equal(sm.current_state, InputStateMachine.State.GIVE_MODE, "心心充足时应进入 GIVE_MODE")
	assert_equal(sm.selected_hand_cards.size(), 1, "多张候选进入 GIVE_MODE 必须降级为 1 张")
	assert_equal(sm.selected_hand_card_id, c5, "多张候选进入 GIVE_MODE 必须保留最后一张 c5")

	var warn_msgs: Array[String] = []
	sm.feedback_updated.connect(func(txt: String, is_w: bool):
		if is_w: warn_msgs.append(txt)
	)
	sm.set_give_target_seat(0)
	assert_equal(sm.selected_give_target_seat, -1, "传牌目标禁止设为当前自身席位 0")
	assert_true(warn_msgs.size() > 0, "自传必须发射警告提示")

	# 激活骷髅税后点击另一张手牌应记录 extra_discard 而不覆盖主传牌
	assert_true(st.is_curse_active(CurseFilter.CURSE_SKELETON_GIVE_TAX), "ET_SKELETON 在神殿时骨冢重压应处于激活态")
	sm.on_hand_card_clicked(c9)
	assert_equal(sm.selected_hand_card_id, c5, "骷髅税下点击第 2 张牌不得覆盖主传牌 c5")
	assert_equal(sm.selected_give_extra_card, c9, "骷髅税下点击第 2 张牌必须记录为 selected_give_extra_card")

	# 心心耗尽时禁止切入 GIVE_MODE
	sm.cancel_to_idle()
	var old_hearts := st.resources.available_hearts
	st.resources.available_hearts = 0
	sm.start_give_mode()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "可用心心为 0 时禁止切入 GIVE_MODE")
	st.resources.available_hearts = old_hearts

# ------------------------------------------------------------------------------
# QA-03: Stage 2 供奉锁逆向打压 + 全部 19 入口守卫矩阵验证
# ------------------------------------------------------------------------------
func test_qa_03_stage2_consecration_lock_and_all_guard_interceptions() -> void:
	print("  >>> [QA-03] Stage 2 供奉锁逆向打压与全局守卫矩阵 (动画锁/木乃伊/幽灵/营地)")
	var engine := _create_engine(10803)
	var st := engine.get_state()
	_revive_eternal_to_shrine(st, &"ET_PHOENIX", 0)
	_revive_eternal_to_shrine(st, &"ET_MERMAID", 1)

	var sm := InputStateMachine.new(engine)
	var p0 := st.get_current_player()
	var c1: int = p0.hand[0]
	var c2: int = p0.hand[1]
	var c3: int = p0.hand[2]

	var stage2_signals: Array = []
	sm.craft_stage2_consecration_requested.connect(func(r_id: StringName, ets: Array[StringName]):
		stage2_signals.append({"recipe": r_id, "eternals": ets})
	)

	# 1. 多神明未指定目标直接 confirm -> 进入 Stage 2 供奉锁
	sm.on_hand_card_clicked(c1)
	sm.on_hand_card_clicked(c2)
	sm.start_craft_mode(RuleEngine.RECIPE_1)
	sm.confirm_craft_jewel()
	assert_equal(sm.craft_stage, 2, "多神明未指定目标提交后必须进入 Stage 2")
	assert_true(sm.is_consecration_locked, "Stage 2 必须激活 is_consecration_locked")
	assert_equal(stage2_signals.size(), 1, "应发射 1 次 craft_stage2_consecration_requested")
	assert_equal(stage2_signals[0]["eternals"].size(), 2, "Stage 2 候选神明应包含 2 位未净化永恒者")

	# 逆向破坏打压：Stage 2 下高频尝试撤销/点手牌/改配方/切制宝/切传牌
	for _i in range(5):
		sm.cancel_action()
		sm.on_hand_card_clicked(c3)
		sm.set_craft_parameters(RuleEngine.RECIPE_2)
		sm.start_craft_mode(RuleEngine.RECIPE_2)
		sm.start_give_mode()
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "Stage 2 期间所有退出/切换尝试必须全部被拦截")
	assert_equal(sm.craft_stage, 2, "Stage 2 状态不可退回 Stage 1")
	assert_true(sm.is_consecration_locked, "Stage 2 锁定标记必须持续保持")
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_1, "Stage 2 期间配方不可被篡改")

	# 点选神座 0 完成一键供奉并自动零残留复位
	sm.select_craft_target_eternal(0, &"ET_PHOENIX")
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "Stage 2 点选神明供奉成功后必须回到 IDLE")
	assert_equal(st.get_eternal(&"ET_PHOENIX").status, EternalState.Status.PURIFIED, "ET_PHOENIX 必须已净化")
	_assert_all_compat_defaults(sm, "Stage 2 完成供奉后")

	# 2. 单神明场景：剩余 1 位未净化神明时进入 CRAFT_MODE 应自动预选并一次提交成功
	# 清理已有的 revival_shrine 只保留 ET_MERMAID（或测试 single shrine）
	st.revival_shrine = [&"ET_MERMAID"]
	var extra_a := _create_number_card_in_hand(st, 0, 3)
	var extra_b := _create_number_card_in_hand(st, 0, 7)
	# 当前轮次推进后可能是 seat 1，确保切回当前玩家手牌
	var cur_seat := st.current_seat_id
	var cur_hand := st.get_player(cur_seat).hand
	var sa := _create_number_card_in_hand(st, cur_seat, 2)
	var sb := _create_number_card_in_hand(st, cur_seat, 6)
	sm.on_hand_card_clicked(sa)
	sm.on_hand_card_clicked(sb)
	sm.start_craft_mode(RuleEngine.RECIPE_6)
	# 手动切为可用的未用配方 RECIPE_6 若不匹配也测试自动预选神座
	assert_equal(sm.selected_craft_shrine_slot, 0, "单神明时进入 CraftState 必须自动预选 slot 0")
	assert_equal(sm.selected_craft_eternal_id, &"ET_MERMAID", "单神明时进入 CraftState 必须自动预选 ET_MERMAID")
	assert_true(cur_hand.has(sa) and extra_a > 0 and extra_b > 0, "单神明辅助牌构造有效")

	# 3. is_input_locked == true 拦截全部 19 个交互入口
	sm.cancel_to_idle()
	var counters := {"actions": 0, "states": 0}
	sm.action_executed.connect(func(_c, _r): counters["actions"] += 1)
	sm.state_changed.connect(func(_s, _ctx): counters["states"] += 1)

	sm.set_input_locked(true)
	var actions_before: int = counters["actions"]
	var states_before: int = counters["states"]
	sm.cancel_action()
	sm.on_hand_card_clicked(sa)
	sm.on_slot_clicked(0, 0, false)
	sm.play_card_to_stage_zone(sa)
	sm.play_card_to_vortex(sa)
	sm.select_witch_recipe(RuleEngine.RECIPE_2)
	sm.select_witch_target_eternal(0, &"ET_MERMAID")
	sm.select_medusa_vortex_card(sa)
	sm.submit_mummy_draw_seat(0)
	sm.confirm_end_ghost_discussion()
	sm.start_craft_mode()
	sm.select_craft_target_eternal(0, &"ET_MERMAID")
	sm.set_craft_parameters(RuleEngine.RECIPE_2)
	sm.confirm_action()
	sm.confirm_craft_jewel()
	sm.start_give_mode()
	sm.set_give_target_seat(1)
	sm.confirm_give_card()
	sm.request_appease_curse(&"ET_MERMAID")
	assert_equal(counters["actions"], actions_before, "is_input_locked=true 时严禁执行任何命令")
	assert_equal(counters["states"], states_before, "is_input_locked=true 时严禁触发任何状态迁移")

	# 验证系统级强复位 cancel_to_idle 不受 is_input_locked 阻断
	sm.cancel_to_idle()
	assert_true(counters["states"] > states_before, "cancel_to_idle 即使在输入锁期间也必须支持系统强复位")
	sm.set_input_locked(false)

	# 4. AWAITING_MUMMY_DRAW / AWAITING_GHOST_DISCUSSION / AWAITING_CAMP_REWARD_TARGET 守卫
	st.phase = GameState.Phase.AWAITING_MUMMY_DRAW
	st.pending_mummy_seat = cur_seat
	st.pending_mummy_draws_left = 1
	sm.cancel_action()
	sm.on_hand_card_clicked(sa)
	sm.start_craft_mode()
	sm.start_give_mode()
	sm.request_appease_curse(&"ET_MERMAID")
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "木乃伊阶段严禁切出 IDLE")
	assert_equal(counters["actions"], actions_before, "木乃伊阶段非法入口严禁发射命令")

	# 木乃伊空牌库防御
	var target_seat := (cur_seat + 1) % st.players.size()
	var saved_pile := st.get_player(target_seat).draw_pile.duplicate()
	st.get_player(target_seat).draw_pile.clear()
	sm.submit_mummy_draw_seat(target_seat)
	assert_equal(counters["actions"], actions_before, "目标牌库为空时 submit_mummy_draw_seat 必须拦截并不发射命令")
	st.get_player(target_seat).draw_pile = saved_pile

	# 幽灵讨论阶段守卫
	st.phase = GameState.Phase.AWAITING_GHOST_DISCUSSION
	st.pending_ghost_seat = cur_seat
	sm.cancel_action()
	sm.on_hand_card_clicked(sa)
	sm.start_craft_mode()
	sm.start_give_mode()
	sm.request_appease_curse(&"ET_MERMAID")
	assert_equal(counters["actions"], actions_before, "幽灵讨论阶段非法入口严禁发射命令")

	# 营地奖励阶段守卫：越界行不触发，合法行优先截获
	st.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
	st.pending_camp_reward_seat = cur_seat
	var camp_def := CardFactory.get_camp_reward_definition()
	var camp_inst := st.create_card_instance(camp_def, cur_seat)
	st.pending_camp_reward_card_id = camp_inst.instance_id
	sm.on_slot_clicked(-1, 0, false)
	sm.on_slot_clicked(99, 0, false)
	assert_equal(counters["actions"], actions_before, "营地奖励阶段越界行号不得提交命令")
	sm.on_slot_clicked(0, 0, false)
	assert_equal(counters["actions"], actions_before + 1, "营地奖励阶段合法行号必须优先截获并提交 PlayCampRewardCommand")

# ------------------------------------------------------------------------------
# QA-04: 能力卡三分支完整流、兼容直写与空值/终局防御
# ------------------------------------------------------------------------------
func test_qa_04_ability_target_streams_compat_writes_and_null_gameover_guards() -> void:
	print("  >>> [QA-04] AbilityTargetState 三分支、兼容直写及 null/终局边界防御")
	var engine := _create_engine(10804)
	var st := engine.get_state()
	_revive_eternal_to_shrine(st, &"ET_PHOENIX", 0)
	_revive_eternal_to_shrine(st, &"ET_MERMAID", 1)

	var sm := InputStateMachine.new(engine)
	var witch_cid := _create_ability_card_in_hand(st, 0, &"ABILITY_WITCH", &"B")
	var kraken_cid := _create_ability_card_in_hand(st, 0, &"ABILITY_KRAKEN", &"C")
	var medusa_cid := _create_ability_card_in_hand(st, 0, &"ABILITY_MEDUSA", &"C")

	# 1. 女巫流：禁止 RECIPE_8 与已用配方；未选配方点神殿停留；合法选择成功复位
	st._used_recipes.append(RuleEngine.RECIPE_1)
	sm.play_card_to_vortex(witch_cid)
	assert_equal(sm.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "女巫必须进入 ABILITY_TARGET_MODE")
	sm.select_witch_recipe(RuleEngine.RECIPE_8)
	assert_equal(sm.pending_ability_recipe, &"", "女巫必须拦截 RECIPE_8")
	sm.select_witch_recipe(RuleEngine.RECIPE_1)
	assert_equal(sm.pending_ability_recipe, &"", "女巫必须拦截已使用配方")
	sm.select_witch_target_eternal(0, &"ET_PHOENIX")
	assert_equal(sm.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "未选配方点选神殿必须拦截并留在当前态")

	sm.select_witch_recipe(RuleEngine.RECIPE_3)
	assert_equal(sm.pending_ability_recipe, RuleEngine.RECIPE_3, "女巫选择可用 RECIPE_3 应生效")
	# 先临时清空可用宝石以测试女巫结算失败时停留在当前态，再恢复宝石完成净化
	var saved_jewels := st.resources.jewel_count
	st.resources.jewel_count = 0
	sm.select_witch_target_eternal(0, &"ET_PHOENIX")
	assert_equal(sm.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "女巫结算失败时必须停留在当前态供重选")
	st.resources.jewel_count = saved_jewels
	sm.select_witch_target_eternal(1, &"ET_MERMAID")
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "女巫成功净化 ET_MERMAID 后必须复位回 IDLE")

	# 2. 克拉肯流：空河拦截 -> 1张河牌点1次即提交 -> >=2张支持再次点击取消选中，选满2张后提交
	st.river_cards.clear()
	sm.play_card_to_vortex(kraken_cid)
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "空河时克拉肯必须被预检拦截并停留在 IDLE")

	# 放 2 张牌进河流，验证再次点击同一槽位可取消选中并可重新点选
	_create_number_card_in_river(st, 2)
	_create_number_card_in_river(st, 4)

	# 此时是 seat 1 回合（因为女巫成功结束回合）
	var cur_s := st.current_seat_id
	var kraken2_cid := _create_ability_card_in_hand(st, cur_s, &"ABILITY_KRAKEN", &"C")
	sm.play_card_to_vortex(kraken2_cid)
	assert_equal(sm.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "河流有牌时克拉肯进入 ABILITY_TARGET_MODE")
	sm.on_slot_clicked(-1, 0, true)
	assert_equal(sm.pending_ability_targets.size(), 1, "克拉肯点击第 1 张河流牌应选中 1 张")
	sm.on_slot_clicked(-1, 0, true) # 再次点击同一张牌应取消选中
	assert_equal(sm.pending_ability_targets.size(), 0, "克拉肯再次点击已选河流槽位必须取消选中")
	sm.on_slot_clicked(-1, 0, true)
	sm.on_slot_clicked(-1, 1, true)
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "克拉肯选满 2 张后必须提交并复位回 IDLE")

	# 3. 美杜莎流：无 R 牌拦截；有 R 牌时发射 ability_vortex_inspect_requested，执行无论成败均复位
	var cur_s2 := st.current_seat_id
	var medusa2_cid := _create_ability_card_in_hand(st, cur_s2, &"ABILITY_MEDUSA", &"C")
	sm.play_card_to_vortex(medusa2_cid)
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "漩涡无 R 牌时美杜莎必须被拦截")

	var inspect_hits: Array = []
	sm.ability_vortex_inspect_requested.connect(func(ab_id: StringName, cid: int):
		inspect_hits.append({"ab": ab_id, "cid": cid})
	)
	var rare_cid := _create_rare_wild_card_in_vortex(st)
	sm.play_card_to_vortex(medusa2_cid)
	assert_equal(sm.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "漩涡有 R 牌时美杜莎进入 ABILITY_TARGET_MODE")
	assert_equal(inspect_hits.size(), 1, "美杜莎进入时必须发射 ability_vortex_inspect_requested")
	assert_equal(inspect_hits[0]["ab"], &"ABILITY_MEDUSA", "inspect 信号 ability_id 必须为 ABILITY_MEDUSA")
	# 先传一个非法目标 ID 验证失败也会安全复位
	sm.select_medusa_vortex_card(999999)
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "美杜莎提交后即使失败也必须安全复位回 IDLE")
	assert_true(rare_cid > 0 and medusa_cid > 0, "辅助能力牌 ID 有效")

	# 4. 兼容属性直接读写与状态切换
	sm.current_state = InputStateMachine.State.CRAFT_MODE
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "直接赋值 current_state = CRAFT_MODE 应切换状态对象")
	sm.selected_craft_cards = [11, 22]
	assert_equal(sm.selected_craft_cards.size(), 2, "直写 selected_craft_cards 应写入 CraftContext")
	sm.selected_craft_cards.clear()
	assert_equal(sm.selected_craft_cards.size(), 0, "直调 selected_craft_cards.clear() 应原地清空 CraftContext")
	sm.selected_recipe = RuleEngine.RECIPE_4
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_4, "直写 selected_recipe 应代理到 selected_craft_recipe")

	# 在 CRAFT_MODE 下读写 GIVE/ABILITY 属性必须返回默认值且写入静默忽略
	sm.selected_give_target_seat = 2
	sm.pending_ability_recipe = RuleEngine.RECIPE_3
	assert_equal(sm.selected_give_target_seat, -1, "非 GIVE_MODE 读取/写入 selected_give_target_seat 保持安全默认 -1")
	assert_equal(sm.pending_ability_recipe, &"", "非 ABILITY_TARGET_MODE 读取/写入 pending_ability_recipe 保持安全默认空")

	sm.selected_hand_cards = [11]
	sm.selected_hand_card_id = 11
	sm.current_state = InputStateMachine.State.IDLE
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "直写 current_state = IDLE 应返回 IDLE")
	assert_equal(sm.selected_hand_card_id, 11, "直写 current_state = IDLE 应保留手牌选中")

	# 5. 空值防御 (engine == null / get_state() == null) 与 终局防御 (is_game_over == true)
	var null_sm := InputStateMachine.new(null)
	null_sm.on_hand_card_clicked(1)
	null_sm.on_slot_clicked(0, 0, false)
	null_sm.start_craft_mode()
	null_sm.start_give_mode()
	null_sm.confirm_action()
	null_sm.cancel_action()
	null_sm.cancel_to_idle()
	null_sm.request_appease_curse(&"ET_PHOENIX")
	assert_equal(null_sm.current_state, InputStateMachine.State.IDLE, "engine == null 全入口调用必须零崩溃且维持 IDLE")

	var uninit_engine := GameEngine.new()
	uninit_engine.state = null
	null_sm.set_engine(uninit_engine)
	null_sm.on_hand_card_clicked(1)
	null_sm.start_craft_mode()
	null_sm.confirm_craft_jewel()
	null_sm.confirm_give_card()
	assert_equal(null_sm.current_state, InputStateMachine.State.IDLE, "engine.get_state() == null 全入口调用必须零崩溃")

	# 终局态防御
	st.is_game_over = true
	sm.cancel_to_idle()
	sm.on_hand_card_clicked(st.get_current_player().hand[0])
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "is_game_over=true 时点击手牌禁止切入 PLAY_MODE")
	sm.start_craft_mode()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "is_game_over=true 时禁止切入 CRAFT_MODE")
	sm.start_give_mode()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "is_game_over=true 时禁止切入 GIVE_MODE")
	sm.request_appease_curse(&"ET_MERMAID")
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "is_game_over=true 时禁止安抚诅咒")

# ------------------------------------------------------------------------------
# QA-05: 真实 BoardView.tscn (1920x1080) 端到端黑盒点击流 + UIGeometryAuditor 审计
# ------------------------------------------------------------------------------
func test_qa_05_board_view_e2e_blackbox_flow_and_ui_geometry() -> void:
	print("  >>> [QA-05] BoardView.tscn 1920x1080 黑盒点击流与 UIGeometryAuditor 几何审计")
	var engine := _create_engine(10805, 2)
	var st := engine.get_state()
	_revive_eternal_to_shrine(st, &"ET_PHOENIX", 0)
	_revive_eternal_to_shrine(st, &"ET_MERMAID", 1)

	var board := await _mount_board_1080p(engine)
	var sm := board.state_machine
	assert_not_null(sm, "BoardView 必须初始化 InputStateMachine")

	# 记录门面强类型信号
	var captured_contexts: Array[StateChangeContext] = []
	var captured_highlights: Array = []
	sm.state_changed.connect(func(_s: InputStateMachine.State, ctx: StateChangeContext):
		captured_contexts.append(ctx)
	)
	sm.highlight_slots_requested.connect(func(slots: Array[SlotRef]):
		captured_highlights.append(slots)
	)

	# 1. 真实模拟手牌视图点击信号 (cv.card_clicked)
	var p0 := st.get_current_player()
	var c0: int = p0.hand[0]
	var c1: int = p0.hand[1]
	assert_true(board.hand_card_nodes.has(c0), "BoardView 必须渲染手牌视图 c0")
	var cv0: Control = board.hand_card_nodes[c0]
	var cv1: Control = board.hand_card_nodes[c1]
	cv0.card_clicked.emit(cv0)
	cv1.card_clicked.emit(cv1)
	assert_equal(sm.current_state, InputStateMachine.State.PLAY_MODE, "真实点击 2 张手牌视图后必须进入 PLAY_MODE")
	assert_true(captured_contexts.size() >= 2 and captured_contexts[-1] is StateChangeContext, "state_changed 必须发射 StateChangeContext")
	assert_true(captured_highlights.size() >= 2, "highlight_slots_requested 必须随点击发射")

	# 2. 点击工坊按钮进入 CRAFT_MODE 并撤销保留手牌，再切 GIVE_MODE
	assert_not_null(board.btn_mode_craft, "BoardView 必须存在 btn_mode_craft")
	board.btn_mode_craft.pressed.emit()
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "点击制作宝石按钮后必须进入 CRAFT_MODE")
	assert_equal(sm.selected_craft_cards.size(), 2, "先选手牌再点制作宝石应自动吸附 2 张手牌")

	assert_not_null(board.btn_cancel_action, "BoardView 必须存在 btn_cancel_action")
	board.btn_cancel_action.pressed.emit()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "点击取消按钮后应回退 IDLE")
	assert_equal(sm.selected_hand_cards.size(), 2, "撤销回 IDLE 必须保留 2 张手牌选中")

	# 3. 验证 UI 布局在 1920x1080 IDLE 态与交互切换下无几何缺陷
	await get_tree_wait_frames(board, 2)
	var geo_idle := UIGeometryAuditor.audit_tree(board, true)
	assert_true(geo_idle.passed, "1920x1080 BoardView 撤销回 IDLE 后不得存在几何塌陷/按钮重叠/视口越界: %s" % str(geo_idle.issues))

	assert_not_null(board.btn_mode_give, "BoardView 必须存在 btn_mode_give")
	board.btn_mode_give.pressed.emit()
	assert_equal(sm.current_state, InputStateMachine.State.GIVE_MODE, "点击传牌按钮后应进入 GIVE_MODE")
	assert_equal(sm.selected_hand_cards.size(), 1, "进入传牌模式应降级保留最后 1 张手牌")

	await get_tree_wait_frames(board, 2)
	var geo_give := UIGeometryAuditor.audit_tree(board, false)
	assert_true(geo_give.passed, "BoardView GIVE_MODE 下不得存在高度塌陷/按钮重叠/文本挤压: %s" % str(geo_give.issues))

	await _unmount_and_free(board)

func get_tree_wait_frames(node: Node, count: int) -> void:
	if node == null or not node.is_inside_tree():
		return
	var tree := node.get_tree()
	if tree == null:
		return
	for _i in range(count):
		await tree.process_frame
