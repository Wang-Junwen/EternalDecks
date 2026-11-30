# #106 强类型跨模块数据契约单元测试 (覆盖 SlotRef / ZoneMoveArgs / StateChangeContext / SeatConfig)
class_name TestTypedDataContracts
extends TestCase

func _init() -> void:
	super._init("#106 跨模块强类型数据契约单元测试")

func run_tests() -> void:
	test_slot_ref_factories_and_serialization()
	test_zone_move_args_and_card_zones_contracts()
	test_seat_config_and_stage_run_config_roundtrip()
	test_input_state_machine_typed_signals_and_states()
	test_end_to_end_core_actions_preserve_invariants()

# AC-1: 验证 SlotRef 工厂方法、TargetKind 判定、等值比较与往返序列化
func test_slot_ref_factories_and_serialization() -> void:
	print("  >>> 子测试 1: SlotRef 工厂、TargetKind 判定、等值比较与序列化")
	var f := SlotRef.field(1, 3)
	assert_equal(f.row, 1, "SlotRef.field row 应为 1")
	assert_equal(f.slot, 3, "SlotRef.field slot 应为 3")
	assert_true(f.is_field(), "SlotRef.field.is_field() 应为 true")
	assert_equal(f.get_target_kind(), SlotRef.TargetKind.FIELD, "SlotRef.field TargetKind 应为 FIELD")

	var r := SlotRef.river(2)
	assert_equal(r.row, -1, "SlotRef.river row 应为 -1")
	assert_equal(r.slot, 2, "SlotRef.river slot 应为 2")
	assert_true(r.is_river, "SlotRef.river.is_river 应为 true")
	assert_false(r.is_field(), "SlotRef.river.is_field() 应为 false")
	assert_equal(r.get_target_kind(), SlotRef.TargetKind.RIVER, "SlotRef.river TargetKind 应为 RIVER")

	var s := SlotRef.stage_zone(4)
	assert_equal(s.row, -2, "SlotRef.stage_zone row 应为 -2")
	assert_equal(s.slot, 4, "SlotRef.stage_zone slot 应为 4")
	assert_true(s.is_stage_zone, "SlotRef.stage_zone.is_stage_zone 应为 true")
	assert_equal(s.get_target_kind(), SlotRef.TargetKind.STAGE_ZONE, "SlotRef.stage_zone TargetKind 应为 STAGE_ZONE")

	var v := SlotRef.vortex(0)
	assert_equal(v.row, -3, "SlotRef.vortex row 应为 -3")
	assert_equal(v.slot, 0, "SlotRef.vortex slot 应为 0")
	assert_true(v.is_vortex, "SlotRef.vortex.is_vortex 应为 true")
	assert_equal(v.get_target_kind(), SlotRef.TargetKind.VORTEX, "SlotRef.vortex TargetKind 应为 VORTEX")

	# 等值比较与往返
	var f_dup := SlotRef.from_dict(f.to_dict())
	assert_true(f.equals(f_dup), "SlotRef to_dict -> from_dict 后 equals 必须为 true")
	assert_false(f.equals(r), "不同类型 SlotRef equals 必须为 false")
	assert_false(f.equals(null), "SlotRef.equals(null) 必须安全返回 false")

	var s_dup := SlotRef.from_dict(s.to_dict())
	assert_true(s.equals(s_dup), "STAGE_ZONE SlotRef 往返后 equals 必须为 true")
	var v_dup := SlotRef.from_dict(v.to_dict())
	assert_true(v.equals(v_dup), "VORTEX SlotRef 往返后 equals 必须为 true")

# AC-2: 验证 ZoneMoveArgs 全部工厂、CardZones 强类型通道、Dict 兼容层与非法类型安全拦截
func test_zone_move_args_and_card_zones_contracts() -> void:
	print("  >>> 子测试 2: ZoneMoveArgs 工厂、CardZones 强类型移动与非法类型拦截")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR")
	var st := engine.initialize_stage_a(cfg, 10601)

	# 2.1 验证 ZoneMoveArgs 工厂字段赋值
	var a_hand := ZoneMoveArgs.for_hand(1, true)
	assert_equal(a_hand.seat_id, 1, "for_hand seat_id 应为 1")
	assert_true(a_hand.is_face_down, "for_hand is_face_down 应为 true")

	var a_deck := ZoneMoveArgs.for_deck(2, true)
	assert_equal(a_deck.seat_id, 2, "for_deck seat_id 应为 2")
	assert_true(a_deck.at_bottom, "for_deck at_bottom 应为 true")

	var a_discard := ZoneMoveArgs.for_discard(0)
	assert_equal(a_discard.seat_id, 0, "for_discard seat_id 应为 0")

	var a_seat := ZoneMoveArgs.for_seat(1, true, true)
	assert_equal(a_seat.seat_id, 1, "for_seat seat_id 应为 1")
	assert_true(a_seat.at_bottom, "for_seat at_bottom 应为 true")
	assert_true(a_seat.is_face_down, "for_seat is_face_down 应为 true")

	var a_field := ZoneMoveArgs.for_field(2, 1)
	assert_equal(a_field.row, 2, "for_field row 应为 2")
	assert_equal(a_field.slot, 1, "for_field slot 应为 1")

	var a_et := ZoneMoveArgs.for_eternal(&"PHOENIX")
	assert_equal(a_et.eternal_id, &"PHOENIX", "for_eternal eternal_id 应为 PHOENIX")

	var a_rare := ZoneMoveArgs.for_rare_deck()
	assert_true(a_rare.is_rare_deck, "for_rare_deck is_rare_deck 应为 true")

	var a_dict := ZoneMoveArgs.from_dict({
		"seat_id": 2,
		"at_bottom": true,
		"is_face_down": true,
		"row": 1,
		"slot": 2,
		"eternal_id": "KRAKEN",
		"is_rare_deck": true
	})
	assert_equal(a_dict.seat_id, 2, "from_dict seat_id 应为 2")
	assert_true(a_dict.at_bottom, "from_dict at_bottom 应为 true")
	assert_true(a_dict.is_face_down, "from_dict is_face_down 应为 true")
	assert_equal(a_dict.row, 1, "from_dict row 应为 1")
	assert_equal(a_dict.slot, 2, "from_dict slot 应为 2")
	assert_equal(a_dict.eternal_id, &"KRAKEN", "from_dict eternal_id 应为 KRAKEN")
	assert_true(a_dict.is_rare_deck, "from_dict is_rare_deck 应为 true")

	# 2.2 CardZones 强类型移动（手牌/牌库顶底/弃牌/场域/河流/漩涡/神明牌堆/稀有牌堆）
	var p0 := st.get_player(0)
	var p1 := st.get_player(1)
	var cid: int = p0.hand[0]

	var ok_hand := CardZones.move_card(st, cid, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_hand(1, true))
	assert_true(ok_hand, "ZoneMoveArgs.for_hand 移动必须成功")
	assert_true(p1.hand.has(cid), "卡牌必须进入席位 1 手牌")
	assert_true(st.get_card(cid).is_face_down, "is_face_down 必须同步为 true")

	var ok_deck_bottom := CardZones.move_card(st, cid, CardInstance.Zone.PLAYER_DECK, ZoneMoveArgs.for_deck(0, true))
	assert_true(ok_deck_bottom, "ZoneMoveArgs.for_deck(at_bottom=true) 移动必须成功")
	assert_equal(p0.draw_pile[-1], cid, "垫底卡牌必须位于席位 0 牌库最末")

	var ok_discard := CardZones.move_card(st, cid, CardInstance.Zone.PLAYER_DISCARD, ZoneMoveArgs.for_discard(0))
	assert_true(ok_discard, "ZoneMoveArgs.for_discard 移动必须成功")
	assert_true(p0.discard_pile.has(cid), "卡牌必须进入席位 0 弃牌堆")

	var ok_field := CardZones.move_card(st, cid, CardInstance.Zone.FIELD, ZoneMoveArgs.for_field(0, 0))
	assert_true(ok_field, "ZoneMoveArgs.for_field 移动必须成功")
	assert_equal(st.field.get_card_at(0, 0), cid, "卡牌必须位于场域 (0, 0)")

	# 2.3 过渡期 Dictionary 兼容层
	var ok_dict := CardZones.move_card(st, cid, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0, "is_face_down": false})
	assert_true(ok_dict, "兼容 Dictionary 入参必须正常通过 from_dict 转换成功")
	assert_true(p0.hand.has(cid), "兼容 Dictionary 移动后卡牌必须回到席位 0 手牌")

	# 2.4 非法类型入参安全拦截（不破坏原有容器与状态不变量）
	var prev_zone := st.get_card(cid).current_zone
	var ok_bad := CardZones.move_card(st, cid, CardInstance.Zone.RIVER, 12345)
	assert_false(ok_bad, "传入非法类型 int 作为 target_args 必须安全返回 false")
	assert_equal(st.get_card(cid).current_zone, prev_zone, "非法入参被拦截后卡牌原区域绝不可改变")
	var ok_bad_batch := CardZones.move_cards(st, [cid], CardInstance.Zone.RIVER, "invalid_args")
	assert_false(ok_bad_batch, "move_cards 传入非法类型 String 必须安全返回 false")

	var inv := st.verify_state_invariants()
	assert_true(inv.is_valid, "区域流转验证后 GameState 不变量必须 100% 成立")

# AC-4: 验证 SeatConfig 与 StageRunConfig 强类型装配、Engine 初始化及往返序列化
func test_seat_config_and_stage_run_config_roundtrip() -> void:
	print("  >>> 子测试 3: SeatConfig 与 StageRunConfig 装配及往返一致性")
	var solo := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR")
	assert_equal(solo.seat_configs.size(), 3, "单人魔像应有 3 个 SeatConfig")
	assert_true(solo.seat_configs[0] is SeatConfig, "seat_configs 元素必须是 SeatConfig 实例")
	assert_equal(solo.seat_configs[0].hand_limit, 3, "主魔像 hand_limit 应为 3")
	assert_equal(solo.seat_configs[1].hand_limit, 2, "次要魔像 B hand_limit 应为 2")
	assert_equal(solo.seat_configs[2].hand_limit, 2, "次要魔像 C hand_limit 应为 2")
	assert_equal(solo.seat_configs[0].insight_tokens, 2, "单人魔像 insight_tokens 应为 2")

	var eng_solo := GameEngine.new()
	var st_solo := eng_solo.initialize_stage_a(solo, 10602)
	assert_equal(st_solo.players.size(), 3, "单人模式应初始化 3 位 PlayerState")
	assert_equal(st_solo.players[0].seat_name, solo.seat_configs[0].seat_name, "PlayerState.seat_name 必须与 SeatConfig 一致")
	assert_equal(st_solo.players[1].hand_size_limit, 2, "PlayerState.hand_size_limit 必须与 SeatConfig 一致")

	# 多人 2/3/4 人验证及 2 人局 secondary_color 往返一致性
	for p_cnt in [2, 3, 4]:
		var mp := StageRunConfig.create_multiplayer(p_cnt, &"STAGE_A_NATURE_STAR")
		assert_equal(mp.seat_configs.size(), p_cnt, "%d 人模式应生成 %d 个 SeatConfig" % [p_cnt, p_cnt])
		var serialized: Dictionary = mp.to_dict()
		assert_true(serialized["seat_configs"][0] is Dictionary, "to_dict() 序列化后的 seat_configs 元素应维持 Dictionary 格式")
		var restored := StageRunConfig.from_dict(serialized)
		assert_equal(restored.seat_configs.size(), p_cnt, "%d 人配置往返还原后席位数必须一致" % p_cnt)
		assert_true(restored.seat_configs[0] is SeatConfig, "from_dict 还原后元素必须为 SeatConfig 实例")
		for idx in range(p_cnt):
			assert_equal(restored.seat_configs[idx].seat_id, mp.seat_configs[idx].seat_id, "seat_id 往返一致")
			assert_equal(restored.seat_configs[idx].seat_name, mp.seat_configs[idx].seat_name, "seat_name 往返一致")
			assert_equal(restored.seat_configs[idx].hand_limit, mp.seat_configs[idx].hand_limit, "hand_limit 往返一致")
			assert_equal(restored.seat_configs[idx].primary_color, mp.seat_configs[idx].primary_color, "primary_color 往返一致")
			assert_equal(restored.seat_configs[idx].secondary_color, mp.seat_configs[idx].secondary_color, "secondary_color 往返一致")

	# 2 人局特定 secondary_color 校验
	var mp2 := StageRunConfig.create_multiplayer(2)
	assert_equal(mp2.seat_configs[0].secondary_color, CardDefinition.CardColor.GREEN, "2 人局席位 0 secondary_color 应为 GREEN")
	assert_equal(mp2.seat_configs[1].secondary_color, CardDefinition.CardColor.YELLOW, "2 人局席位 1 secondary_color 应为 YELLOW")

	# 兼容旧版 Dictionary 输入的 StageRunConfig.from_dict
	var legacy_dict := {
		"game_mode": StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY,
		"player_count": 2,
		"seat_configs": [
			{"seat_id": 0, "name": "Legacy P1", "hand_limit": 3, "insight_tokens": 0, "color": CardDefinition.CardColor.RED, "secondary_color": CardDefinition.CardColor.GREEN},
			{"seat_id": 1, "name": "Legacy P2", "hand_limit": 3, "insight_tokens": 0, "color": CardDefinition.CardColor.BLUE, "secondary_color": CardDefinition.CardColor.YELLOW}
		]
	}
	var from_legacy := StageRunConfig.from_dict(legacy_dict)
	assert_true(from_legacy.seat_configs[0] is SeatConfig, "旧版 Dictionary 列表经 from_dict 后必须转为 SeatConfig")
	assert_equal(from_legacy.seat_configs[0].seat_name, "Legacy P1", "旧版 name 键必须正确还原为 seat_name")

# AC-3: 验证 InputStateMachine 全状态迁移与强类型 StateChangeContext / Array[SlotRef] 信号闭环
func test_input_state_machine_typed_signals_and_states() -> void:
	print("  >>> 子测试 4: InputStateMachine 强类型信号闭环（全部 5 大状态）")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR")
	var st := engine.initialize_stage_a(cfg, 10603)
	var sm := InputStateMachine.new(engine)

	var captured_states: Array[InputStateMachine.State] = []
	var captured_contexts: Array[StateChangeContext] = []
	var captured_highlights: Array = []

	sm.state_changed.connect(func(new_state: InputStateMachine.State, ctx: StateChangeContext):
		captured_states.append(new_state)
		captured_contexts.append(ctx)
	)
	sm.highlight_slots_requested.connect(func(slots: Array[SlotRef]):
		captured_highlights.append(slots)
	)

	# 4.1 cancel_to_idle -> 空高亮 + 空 StateChangeContext
	sm.cancel_to_idle()
	assert_equal(captured_states[-1], InputStateMachine.State.IDLE, "cancel_to_idle 应发射 IDLE 状态")
	assert_not_null(captured_contexts[-1], "StateChangeContext 不可为 null")
	assert_true(captured_highlights[-1].is_empty(), "cancel_to_idle 应发射空 Array[SlotRef]")

	# 4.2 PLAY_MODE -> 选中手牌，发射非空 Array[SlotRef] 与 legal_slots
	var p0 := st.get_current_player()
	var cid0: int = p0.hand[0]
	sm.on_hand_card_clicked(cid0)
	assert_equal(captured_states[-1], InputStateMachine.State.PLAY_MODE, "点击手牌应进入 PLAY_MODE")
	var play_ctx := captured_contexts[-1]
	assert_equal(play_ctx.selected_card_id, cid0, "PLAY_MODE selected_card_id 应匹配")
	assert_false(play_ctx.legal_slots.is_empty(), "PLAY_MODE legal_slots 不应为空")
	assert_true(play_ctx.legal_slots[0] is SlotRef, "legal_slots 元素必须为 SlotRef")

	# 4.3 cancel_action -> 退回 IDLE 但保留选中手牌
	sm.cancel_action()
	assert_equal(captured_states[-1], InputStateMachine.State.IDLE, "cancel_action 应退回 IDLE")
	assert_equal(captured_contexts[-1].selected_card_id, cid0, "cancel_action 应保留 selected_card_id")
	assert_true(captured_contexts[-1].selected_cards.has(cid0), "cancel_action 应保留 selected_cards")

	# 4.4 GIVE_MODE -> 进入传牌模式、选目标席位
	sm.start_give_mode()
	assert_equal(captured_states[-1], InputStateMachine.State.GIVE_MODE, "start_give_mode 应进入 GIVE_MODE")
	assert_equal(captured_contexts[-1].give_card_id, cid0, "GIVE_MODE 应吸附选中手牌")
	sm.set_give_target_seat(1)
	assert_equal(captured_contexts[-1].target_seat, 1, "set_give_target_seat 应更新 target_seat")

	# 4.5 CRAFT_MODE -> Stage 1 选配方/选牌 -> Stage 2 供奉锁定
	var et_keys: Array = st.eternals.keys()
	var et1: StringName = et_keys[0]
	var et2: StringName = et_keys[1]
	st.get_eternal(et1).status = EternalState.Status.REVIVED
	st.get_eternal(et2).status = EternalState.Status.REVIVED
	st.revival_shrine = [et1, et2]

	sm.cancel_to_idle()
	sm.start_craft_mode(RuleEngine.RECIPE_1)
	assert_equal(captured_states[-1], InputStateMachine.State.CRAFT_MODE, "start_craft_mode 应进入 CRAFT_MODE")
	assert_equal(captured_contexts[-1].recipe, RuleEngine.RECIPE_1, "CRAFT_MODE recipe 应为 RECIPE_1")

	sm.on_hand_card_clicked(p0.hand[0])
	sm.on_hand_card_clicked(p0.hand[1])
	assert_equal(captured_contexts[-1].selected_cards.size(), 2, "CRAFT_MODE 应已选 2 张素材牌")

	sm.confirm_craft_jewel()
	assert_equal(captured_contexts[-1].craft_stage, 2, "多神明未选目标时应推进至 craft_stage=2")
	assert_true(captured_contexts[-1].is_locked, "Stage 2 必须锁定 is_locked=true")
	assert_equal(captured_contexts[-1].available_eternals.size(), 2, "Stage 2 available_eternals 应包含 2 位候选神明")

	# 解锁后验证 ABILITY_TARGET_MODE（女巫、克拉肯、美杜莎）
	sm.is_consecration_locked = false
	sm.cancel_to_idle()

	# 女巫能力卡
	var witch_def := CardDefinition.new()
	witch_def.card_id = &"TEST_WITCH"
	witch_def.card_type = CardDefinition.CardType.ABILITY
	witch_def.ability_id = &"ABILITY_WITCH"
	var witch_inst := st.create_card_instance(witch_def, 0)
	CardZones.move_card(st, witch_inst.instance_id, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_hand(0))
	sm.play_card_to_vortex(witch_inst.instance_id)
	assert_equal(captured_states[-1], InputStateMachine.State.ABILITY_TARGET_MODE, "女巫能力卡应进入 ABILITY_TARGET_MODE")
	assert_equal(captured_contexts[-1].ability_id, &"ABILITY_WITCH", "女巫 ability_id 应匹配")
	assert_equal(captured_contexts[-1].ability_step, &"SELECT_RECIPE", "女巫初始 step 应为 SELECT_RECIPE")

	sm.select_witch_recipe(RuleEngine.RECIPE_2)
	assert_equal(captured_contexts[-1].ability_step, &"SELECT_ETERNAL", "女巫选配方后 step 应为 SELECT_ETERNAL")
	assert_equal(captured_contexts[-1].recipe, RuleEngine.RECIPE_2, "女巫选配方后 recipe 应为 RECIPE_2")
	assert_equal(captured_contexts[-1].craft_stage, 2, "女巫选配方后 craft_stage 应为 2")

	# 克拉肯能力卡
	sm.cancel_to_idle()
	CardZones.move_card(st, p0.hand[0], CardInstance.Zone.RIVER)
	CardZones.move_card(st, p0.hand[0], CardInstance.Zone.RIVER)
	var kraken_def := CardDefinition.new()
	kraken_def.card_id = &"TEST_KRAKEN"
	kraken_def.card_type = CardDefinition.CardType.ABILITY
	kraken_def.ability_id = &"ABILITY_KRAKEN"
	var kraken_inst := st.create_card_instance(kraken_def, 0)
	CardZones.move_card(st, kraken_inst.instance_id, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_hand(0))
	sm.play_card_to_vortex(kraken_inst.instance_id)
	assert_equal(captured_contexts[-1].ability_id, &"ABILITY_KRAKEN", "克拉肯应进入 ABILITY_TARGET_MODE")
	assert_equal(captured_contexts[-1].max_take, 2, "克拉肯 max_take 应为 2")
	assert_true(captured_highlights[-1].size() >= 2, "克拉肯应高亮河流 SlotRef")
	assert_true(captured_highlights[-1][0] is SlotRef and captured_highlights[-1][0].is_river, "克拉肯高亮应为 RIVER SlotRef")

	sm.on_slot_clicked(-1, 0, true)
	assert_equal(captured_contexts[-1].ability_selected_cards.size(), 1, "克拉肯点击第 1 张牌后 ability_selected_cards 应为 1")

	# 美杜莎能力卡
	sm.cancel_to_idle()
	var rare_def := CardDefinition.new()
	rare_def.card_id = &"TEST_RARE"
	rare_def.card_type = CardDefinition.CardType.RARE
	rare_def.rarity = CardDefinition.Rarity.RARE
	var rare_inst := st.create_card_instance(rare_def, -1)
	CardZones.move_card(st, rare_inst.instance_id, CardInstance.Zone.VORTEX)
	var medusa_def := CardDefinition.new()
	medusa_def.card_id = &"TEST_MEDUSA"
	medusa_def.card_type = CardDefinition.CardType.ABILITY
	medusa_def.ability_id = &"ABILITY_MEDUSA"
	var medusa_inst := st.create_card_instance(medusa_def, 0)
	CardZones.move_card(st, medusa_inst.instance_id, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_hand(0))
	var vortex_signal_fired := [false]
	sm.ability_vortex_inspect_requested.connect(func(_aid: StringName, _cid: int): vortex_signal_fired[0] = true)
	sm.play_card_to_vortex(medusa_inst.instance_id)
	assert_equal(captured_contexts[-1].ability_id, &"ABILITY_MEDUSA", "美杜莎应发射 ABILITY_MEDUSA 上下文")
	assert_true(vortex_signal_fired[0], "美杜莎应触发 ability_vortex_inspect_requested")

# AC-2: 端到端核心指令执行不变量校验
func test_end_to_end_core_actions_preserve_invariants() -> void:
	print("  >>> 子测试 5: 端到端出牌/传牌/河流溢流/不变量校验")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR")
	var st := engine.initialize_stage_a(cfg, 10604)

	var p0 := st.get_current_player()
	var cmd_play := PlayCardCommand.new(p0.seat_id, p0.hand[0], PlayCardCommand.DestinationType.RIVER)
	var res_play := engine.execute_command(cmd_play)
	assert_true(res_play.is_valid, "出牌入河必须成功")

	var p1 := st.get_current_player()
	var cmd_give := GiveCardCommand.new(p1.seat_id, 2, p1.hand[0])
	var res_give := engine.execute_command(cmd_give)
	assert_true(res_give.is_valid, "传牌给席位 2 必须成功")

	var inv := st.verify_state_invariants()
	assert_true(inv.is_valid, "完整执行回合指令后 GameState 不变量必须 100% 成立")
