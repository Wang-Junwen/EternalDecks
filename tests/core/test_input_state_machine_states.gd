# #108 InputStateMachine 状态对象化拆分单元测试
# 覆盖：AC-2 生命周期与零残留、Task #80 吸附/撤销保留、全部守卫、AbilityTargetState 完整流、AC-4 边界兼容
class_name TestInputStateMachineStates
extends TestCase

func _init() -> void:
	super._init("#108 InputStateMachine 状态对象化单元测试")

func run_tests() -> void:
	test_lifecycle_and_zero_residue_reset()
	test_task80_adsorption_and_cancel_preservation()
	test_all_facade_guards()
	test_ability_target_state_full_flows()
	test_ac4_boundary_and_legacy_property_compat()

func _create_engine(seed_val: int = 10801) -> GameEngine:
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR")
	engine.initialize_stage_a(cfg, seed_val)
	return engine

func _create_ability_card(st: GameState, seat_id: int, ab_id: StringName, card_id_str: StringName) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = card_id_str
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = ab_id
	var inst := st.create_card_instance(def, seat_id)
	CardZones.move_card(st, inst.instance_id, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_hand(seat_id))
	return inst

func _assert_all_compat_defaults(sm: InputStateMachine, tag: String) -> void:
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "%s: current_state 应为 IDLE" % tag)
	assert_equal(sm.craft_stage, 1, "%s: craft_stage 应复位为 1" % tag)
	assert_false(sm.is_consecration_locked, "%s: is_consecration_locked 应为 false" % tag)
	assert_true(sm.selected_craft_cards.is_empty(), "%s: selected_craft_cards 应为空" % tag)
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_BASIC_2, "%s: selected_craft_recipe 应归位默认" % tag)
	assert_equal(sm.selected_appease_curse, &"", "%s: selected_appease_curse 应清空" % tag)
	assert_equal(sm.selected_craft_shrine_slot, -1, "%s: selected_craft_shrine_slot 应为 -1" % tag)
	assert_equal(sm.selected_craft_eternal_id, &"", "%s: selected_craft_eternal_id 应清空" % tag)
	assert_equal(sm.selected_give_target_seat, -1, "%s: selected_give_target_seat 应为 -1" % tag)
	assert_equal(sm.selected_give_extra_card, -1, "%s: selected_give_extra_card 应为 -1" % tag)
	assert_equal(sm.pending_ability_id, &"", "%s: pending_ability_id 应清空" % tag)
	assert_equal(sm.pending_ability_card_id, -1, "%s: pending_ability_card_id 应为 -1" % tag)
	assert_equal(sm.pending_ability_recipe, &"", "%s: pending_ability_recipe 应清空" % tag)
	assert_true(sm.pending_ability_targets.is_empty(), "%s: pending_ability_targets 应为空" % tag)
	assert_equal(sm.pending_ability_shrine_slot, -1, "%s: pending_ability_shrine_slot 应为 -1" % tag)

## AC-2.1: 生命周期切换与零残留自动清理
func test_lifecycle_and_zero_residue_reset() -> void:
	print("  >>> 子测试 1: 生命周期迁移与零残留复位")
	var engine := _create_engine(10801)
	var st := engine.get_state()
	var sm := InputStateMachine.new(engine)

	var et_keys: Array = st.eternals.keys()
	var et1: StringName = et_keys[0]
	var et2: StringName = et_keys[1]
	st.get_eternal(et1).status = EternalState.Status.REVIVED
	st.get_eternal(et2).status = EternalState.Status.REVIVED
	st.revival_shrine = [et1, et2]

	var p0 := st.get_current_player()
	# 1) CRAFT_MODE 选配方、选素材、推进 Stage 2 -> cancel_to_idle() 彻底清零
	sm.start_craft_mode(RuleEngine.RECIPE_1)
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "应进入 CRAFT_MODE")
	sm.on_hand_card_clicked(p0.hand[0])
	sm.on_hand_card_clicked(p0.hand[1])
	sm.confirm_craft_jewel()
	assert_equal(sm.craft_stage, 2, "多神明未选目标时应进入 Stage 2")
	assert_true(sm.is_consecration_locked, "Stage 2 应触发供奉锁")

	sm.cancel_to_idle()
	_assert_all_compat_defaults(sm, "CRAFT Stage 2 -> cancel_to_idle")
	assert_true(sm.selected_hand_cards.is_empty(), "cancel_to_idle 必须清空 selected_hand_cards")
	assert_equal(sm.selected_hand_card_id, -1, "cancel_to_idle 必须清空 selected_hand_card_id")

	# 2) CRAFT Stage 1 (指定神座) -> GIVE_MODE (指定席位 + 骷髅税) -> cancel_action() -> ABILITY_TARGET_MODE -> cancel_to_idle()
	sm.start_craft_mode(RuleEngine.RECIPE_1)
	sm.on_hand_card_clicked(p0.hand[0])
	sm.select_craft_target_eternal(1, et2)
	assert_equal(sm.selected_craft_shrine_slot, 1, "应记录神座 1")
	assert_equal(sm.selected_craft_eternal_id, et2, "应记录目标永恒者")

	var skel_et := EternalState.new()
	skel_et.eternal_id = &"ET_SKELETON"
	skel_et.status = EternalState.Status.REVIVED
	st.eternals[&"ET_SKELETON"] = skel_et
	st.revival_shrine.append(&"ET_SKELETON")
	sm.start_give_mode()
	assert_equal(sm.current_state, InputStateMachine.State.GIVE_MODE, "应由 CRAFT Stage 1 直接切入 GIVE_MODE")
	assert_equal(sm.selected_craft_shrine_slot, -1, "切入 GIVE_MODE 后 CraftContext 应已丢弃")
	assert_equal(sm.selected_craft_eternal_id, &"", "切入 GIVE_MODE 后目标神明应归位")
	sm.set_give_target_seat(1)
	sm.on_hand_card_clicked(p0.hand[1])
	assert_equal(sm.selected_give_target_seat, 1, "应记录接收席位 1")
	assert_equal(sm.selected_give_extra_card, p0.hand[1], "骷髅税下点击第二张牌应记录 extra_card")

	sm.cancel_action()
	_assert_all_compat_defaults(sm, "GIVE_MODE -> cancel_action")
	assert_equal(sm.selected_hand_card_id, p0.hand[0], "cancel_action 应保留待传主手牌")

	var witch := _create_ability_card(st, 0, &"ABILITY_WITCH", &"T108_WITCH_1")
	sm.play_card_to_vortex(witch.instance_id)
	assert_equal(sm.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "女巫卡应切入 ABILITY_TARGET_MODE")
	sm.select_witch_recipe(RuleEngine.RECIPE_2)
	assert_equal(sm.pending_ability_recipe, RuleEngine.RECIPE_2, "应记录女巫配方")

	sm.cancel_to_idle()
	_assert_all_compat_defaults(sm, "ABILITY_TARGET_MODE -> cancel_to_idle")

## AC-2.2: Task #80 手牌跨模式吸附与撤销保留
func test_task80_adsorption_and_cancel_preservation() -> void:
	print("  >>> 子测试 2: Task #80 手牌跨模式吸附与撤销保留")
	var engine := _create_engine(10802)
	var st := engine.get_state()
	var sm := InputStateMachine.new(engine)
	var p0 := st.get_current_player()
	var c0 := p0.hand[0]
	var c1 := p0.hand[1]
	var c2 := p0.hand[2]

	var last_ctx: Array[StateChangeContext] = [null]
	sm.state_changed.connect(func(_ns: InputStateMachine.State, ctx: StateChangeContext): last_ctx[0] = ctx)

	sm.on_hand_card_clicked(c0)
	sm.on_hand_card_clicked(c1)
	assert_equal(sm.current_state, InputStateMachine.State.PLAY_MODE, "点击手牌应进入 PLAY_MODE")
	assert_equal(sm.selected_hand_cards, [c1], "PLAY_MODE 必须严格互斥单选最后点击的 1 张手牌")

	# 切入制宝模式保留当前选中 c1，并在 CRAFT_MODE 中多选追加 c0，再切入传牌模式降级保留最后 1 张
	sm.start_craft_mode(RuleEngine.RECIPE_BASIC_2)
	assert_equal(sm.selected_craft_cards, [c1], "CRAFT_MODE 应吸附已选中的手牌 c1")
	sm.on_hand_card_clicked(c0)
	assert_equal(sm.selected_craft_cards, [c1, c0], "CRAFT_MODE 多张宝石配方应支持同时选中 2 张手牌")
	sm.start_give_mode()
	assert_equal(sm.selected_hand_cards, [c0], "GIVE_MODE 多选应优雅降级保留最后 1 张")
	assert_equal(sm.selected_hand_card_id, c0, "GIVE_MODE 单卡指针应为 c0")

	# cancel_action 保留到 IDLE，cancel_to_idle 彻底清空
	sm.cancel_action()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "cancel_action 应退回 IDLE")
	assert_equal(sm.selected_hand_cards, [c0], "cancel_action 应保留手牌")
	assert_equal(last_ctx[0].selected_card_id, c0, "StateChangeContext 应携带保留卡 ID")

	sm.on_hand_card_clicked(c2)
	assert_equal(sm.selected_hand_cards, [c2], "IDLE 保留态再点击 c2 应互斥切换为 c2 并进入 PLAY_MODE")
	sm.cancel_to_idle()
	assert_true(sm.selected_hand_cards.is_empty(), "cancel_to_idle 必须清空全部手牌选中")
	assert_equal(sm.selected_hand_card_id, -1, "cancel_to_idle 必须复位 selected_hand_card_id")

## AC-2.3: 全部守卫验证（动画锁 / Stage 2 供奉锁 / 木乃伊 / 幽灵 / 营地奖励）
func test_all_facade_guards() -> void:
	print("  >>> 子测试 3: 门面与状态机全部守卫闭环")
	var engine := _create_engine(10803)
	var st := engine.get_state()
	var sm := InputStateMachine.new(engine)
	var p0 := st.get_current_player()

	var et_keys: Array = st.eternals.keys()
	st.get_eternal(et_keys[0]).status = EternalState.Status.REVIVED
	st.get_eternal(et_keys[1]).status = EternalState.Status.REVIVED
	st.revival_shrine = [et_keys[0], et_keys[1]]

	# 1. is_input_locked 全入口拦截
	sm.set_input_locked(true)
	sm.on_hand_card_clicked(p0.hand[0])
	sm.start_craft_mode(RuleEngine.RECIPE_1)
	sm.start_give_mode()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "is_input_locked=true 时所有交互入口必须被拦截")
	sm.set_input_locked(false)

	# 2. Stage 2 供奉锁定守卫
	sm.start_craft_mode(RuleEngine.RECIPE_1)
	sm.on_hand_card_clicked(p0.hand[0])
	sm.on_hand_card_clicked(p0.hand[1])
	sm.confirm_craft_jewel()
	assert_true(sm.is_consecration_locked, "必须进入 Stage 2 供奉锁")

	sm.cancel_action()
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "Stage 2 必须阻断 cancel_action")
	sm.on_hand_card_clicked(p0.hand[2])
	assert_false(sm.selected_craft_cards.has(p0.hand[2]), "Stage 2 必须阻断手牌点击")
	sm.set_craft_parameters(RuleEngine.RECIPE_COLOR_3)
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_1, "Stage 2 必须阻断切换配方")
	sm.start_give_mode()
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "Stage 2 必须阻断切入传牌模式")
	sm.start_craft_mode(RuleEngine.RECIPE_COLOR_3)
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_1, "Stage 2 必须阻断重入 start_craft_mode")
	sm.cancel_to_idle()

	# 3. AWAITING_MUMMY_DRAW 守卫与完成推进
	st.phase = GameState.Phase.AWAITING_MUMMY_DRAW
	st.pending_mummy_seat = 0
	st.pending_mummy_draws_left = 1
	st.pending_mummy_drawn_cards.clear()
	sm.on_hand_card_clicked(p0.hand[0])
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "木乃伊抽牌期禁止点手牌入 PLAY_MODE")
	sm.start_craft_mode(RuleEngine.RECIPE_1)
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "木乃伊抽牌期禁止切制宝模式")
	sm.start_give_mode()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "木乃伊抽牌期禁止切传牌模式")
	sm.cancel_action()
	assert_equal(st.phase, GameState.Phase.AWAITING_MUMMY_DRAW, "木乃伊抽牌期禁止撤销")
	sm.submit_mummy_draw_seat(1)
	assert_equal(st.phase, GameState.Phase.NORMAL, "完成木乃伊最后 1 次抽牌后应恢复 NORMAL")

	# 4. AWAITING_GHOST_DISCUSSION 守卫与结束讨论
	st.phase = GameState.Phase.AWAITING_GHOST_DISCUSSION
	st.pending_ghost_seat = 0
	sm.on_hand_card_clicked(p0.hand[0])
	sm.start_craft_mode(RuleEngine.RECIPE_1)
	sm.start_give_mode()
	sm.cancel_action()
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "幽灵讨论期禁止手牌点击或切换模式")
	sm.confirm_end_ghost_discussion()
	assert_equal(st.phase, GameState.Phase.NORMAL, "确认结束幽灵讨论后应恢复 NORMAL")

	# 5. AWAITING_CAMP_REWARD_TARGET 最高优先级截获槽位点击
	var camp_def := CardDefinition.new()
	camp_def.card_id = &"T108_CAMP_CARD"
	camp_def.card_type = CardDefinition.CardType.CAMP_REWARD
	camp_def.number_value = 5
	camp_def.primary_color = CardDefinition.CardColor.GREEN
	var camp_card := st.create_card_instance(camp_def, 0)
	st.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
	st.pending_camp_reward_seat = 0
	st.pending_camp_reward_card_id = camp_card.instance_id
	var camp_signals := [false]
	sm.action_executed.connect(func(cmd: GameCommand, _res: ValidationResult):
		if cmd is PlayCampRewardCommand: camp_signals[0] = true
	)
	sm.on_slot_clicked(0, 0, false)
	assert_true(camp_signals[0], "营地奖励阶段点击场域行必须优先触发 PlayCampRewardCommand")

## AC-2.4: AbilityTargetState 三大能力卡完整流
func test_ability_target_state_full_flows() -> void:
	print("  >>> 子测试 4: AbilityTargetState 女巫/克拉肯/美杜莎完整流")
	var engine := _create_engine(10804)
	var st := engine.get_state()
	var sm := InputStateMachine.new(engine)
	var p0 := st.get_current_player()

	var et_keys: Array = st.eternals.keys()
	var et_revived: StringName = et_keys[0]
	var et_purified: StringName = et_keys[1]
	st.get_eternal(et_revived).status = EternalState.Status.REVIVED
	st.get_eternal(et_purified).status = EternalState.Status.PURIFIED
	st.revival_shrine = [et_revived, et_purified]

	# 1. 女巫：禁配方 8、禁已用配方、失败留在当前态、成功复位 IDLE
	st.used_recipes.append(RuleEngine.RECIPE_1)
	var witch := _create_ability_card(st, 0, &"ABILITY_WITCH", &"T108_WITCH_FLOW")
	sm.play_card_to_vortex(witch.instance_id)
	assert_equal(sm.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "女巫进入 ABILITY_TARGET_MODE")

	sm.select_witch_recipe(RuleEngine.RECIPE_8)
	assert_equal(sm.pending_ability_recipe, &"", "女巫必须拦截配方 8")
	sm.select_witch_recipe(RuleEngine.RECIPE_1)
	assert_equal(sm.pending_ability_recipe, &"", "女巫必须拦截已耗配方 1")
	sm.select_witch_target_eternal(0, et_revived)
	assert_equal(sm.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "未选配方先选永恒者不可执行")

	sm.select_witch_recipe(RuleEngine.RECIPE_2)
	assert_equal(sm.pending_ability_recipe, RuleEngine.RECIPE_2, "女巫成功选定配方 2")
	var saved_jewels := st.resources.jewel_count
	st.resources.jewel_count = 0
	sm.select_witch_target_eternal(0, et_revived)
	assert_equal(sm.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "女巫命令失败后必须停留在当前态")
	st.resources.jewel_count = saved_jewels
	sm.select_witch_target_eternal(0, et_revived)
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "女巫解咒成功后必须复位回 IDLE")
	assert_equal(st.get_eternal(et_revived).status, EternalState.Status.PURIFIED, "目标永恒者应已被净化")

	# 2. 克拉肯：生命之河逐张去重选择，选满后提交复位
	var turn_seat := st.current_seat_id
	CardZones.move_card(st, p0.hand[0], CardInstance.Zone.RIVER)
	CardZones.move_card(st, p0.hand[0], CardInstance.Zone.RIVER)
	var kraken := _create_ability_card(st, turn_seat, &"ABILITY_KRAKEN", &"T108_KRAKEN_FLOW")
	sm.play_card_to_vortex(kraken.instance_id)
	assert_equal(sm.pending_ability_id, &"ABILITY_KRAKEN", "应进入克拉肯能力选择态")
	sm.on_slot_clicked(-1, 0, true)
	assert_equal(sm.pending_ability_targets.size(), 1, "点击第 1 个河流槽位后应选 1 张")
	sm.on_slot_clicked(-1, 0, true)
	assert_equal(sm.pending_ability_targets.size(), 0, "再次点击已选河流槽位必须取消选中")
	sm.on_slot_clicked(-1, 0, true)
	assert_equal(sm.pending_ability_targets.size(), 1, "取消后应可重新点选该河流槽位")
	sm.on_slot_clicked(-1, 1, true)
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "选满 2 张后克拉肯结算并复位 IDLE")

	# 3. 美杜莎：发射漩涡弹窗信号、执行后无论成败均复位 IDLE
	var rare_def := CardDefinition.new()
	rare_def.card_id = &"T108_RARE"
	rare_def.card_type = CardDefinition.CardType.RARE
	rare_def.rarity = CardDefinition.Rarity.RARE
	var rare_inst := st.create_card_instance(rare_def, -1)
	CardZones.move_card(st, rare_inst.instance_id, CardInstance.Zone.VORTEX)

	var medusa := _create_ability_card(st, st.current_seat_id, &"ABILITY_MEDUSA", &"T108_MEDUSA_FLOW")
	var inspect_fired := [false]
	sm.ability_vortex_inspect_requested.connect(func(aid: StringName, _cid: int):
		if aid == &"ABILITY_MEDUSA": inspect_fired[0] = true
	)
	sm.play_card_to_vortex(medusa.instance_id)
	assert_true(inspect_fired[0], "美杜莎必须发射 ability_vortex_inspect_requested")
	sm.select_medusa_vortex_card(999999)
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "美杜莎即使选到非法 ID 失败后也必须复位回 IDLE")

## AC-4: 空值防御、游戏结束拦截、兼容属性直写与强类型出口检查
func test_ac4_boundary_and_legacy_property_compat() -> void:
	print("  >>> 子测试 5: AC-4 边界防御与兼容属性直写")
	# 1. engine == null 安全调用不崩溃
	var sm_null := InputStateMachine.new(null)
	sm_null.cancel_to_idle()
	sm_null.cancel_action()
	sm_null.on_hand_card_clicked(1)
	sm_null.on_slot_clicked(0, 0, false)
	sm_null.play_card_to_stage_zone()
	sm_null.play_card_to_vortex()
	sm_null.start_craft_mode()
	sm_null.start_give_mode()
	sm_null.confirm_action()
	sm_null.request_appease_curse(&"ET_PHOENIX")
	assert_equal(sm_null.current_state, InputStateMachine.State.IDLE, "engine == null 全入口调用不可崩溃")

	# 2. st.is_game_over == true 守卫
	var engine := _create_engine(10805)
	var st := engine.get_state()
	var sm := InputStateMachine.new(engine)
	st.is_game_over = true
	var p0 := st.get_current_player()
	sm.on_hand_card_clicked(p0.hand[0])
	sm.start_craft_mode()
	sm.start_give_mode()
	sm.request_appease_curse(&"ET_PHOENIX")
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "对局结束时所有交互必须拦截在 IDLE")
	st.is_game_over = false

	# 3. 兼容属性直写（current_state = IDLE, selected_craft_cards.clear(), selected_craft_cards = [...]）
	sm.start_craft_mode(RuleEngine.RECIPE_1)
	sm.selected_craft_cards = [p0.hand[0], p0.hand[1]]
	assert_equal(sm.selected_craft_cards.size(), 2, "直接赋值字面量数组给 selected_craft_cards 必须同步到 CraftContext")
	sm.selected_craft_cards.clear()
	assert_true(sm.selected_craft_cards.is_empty(), "selected_craft_cards.clear() 必须同步清空 CraftContext")

	sm.selected_hand_cards = [p0.hand[0]]
	sm.selected_hand_card_id = p0.hand[0]
	sm.current_state = InputStateMachine.State.IDLE
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "直写 current_state = IDLE 必须切回 IdleState")
	assert_equal(sm.selected_hand_cards, [p0.hand[0]], "直写 current_state = IDLE 应保留手牌选中")

	# 4. 门面出口强类型输出验证（StateChangeContext 与 Array[SlotRef]）
	var got_ctx: Array = []
	var got_slots: Array = []
	sm.state_changed.connect(func(_s: InputStateMachine.State, c: StateChangeContext): got_ctx.append(c))
	sm.highlight_slots_requested.connect(func(sl: Array[SlotRef]): got_slots.append(sl))
	sm.emit_state_changed({"fallback": true})
	assert_true(got_ctx[-1] is StateChangeContext, "emit_state_changed 必须输出强类型 StateChangeContext")
	sm.emit_highlight_slots([{"row": 1, "slot": 2, "is_river": false}])
	assert_equal(got_slots[-1].size(), 1, "emit_highlight_slots 必须兼容转换并输出 Array[SlotRef]")
	assert_true(got_slots[-1][0] is SlotRef and got_slots[-1][0].row == 1, "转换后的 SlotRef 字段应匹配")
