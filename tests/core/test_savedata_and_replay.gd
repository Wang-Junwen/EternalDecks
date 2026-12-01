## 任务 #109：强类型 SaveData 存档、Schema 迁移与确定性回放核心测试套件
## 严格覆盖 PRD #109 全部 AC-1 ~ AC-6 验收标准（纯核心层 headless 执行）
extends "res://tests/framework/test_case.gd"


func _init() -> void:
	super._init("SaveData 存档、Schema 迁移与确定性回放测试 (#109)")


func run_tests() -> void:
	test_ac1_zero_ui_dependencies_and_64bit_rng_hex()
	test_ac2_mid_match_round_trip_fidelity()
	test_ac3_awaiting_presentation_save_guard()
	test_ac4_golden_replay_and_step_seek_and_divergence()
	test_ac5_mid_match_resume_equivalence()
	test_ac6_schema_migration_and_corruption_guards()
	_cleanup_temp_test_files()


# ==============================================================================
# AC-1：核心层零 UI / 零 Autoload 依赖门禁与 64 位 RNG 无损编解码
# ==============================================================================
func test_ac1_zero_ui_dependencies_and_64bit_rng_hex() -> void:
	print("  >>> 子测试 AC-1: 零 UI 依赖检查与 64-bit RNG hex 编解码")

	var snap := MatchSnapshot.new()
	var rec := ReplayActionRecord.new()
	var rlog := ReplayLog.new()
	var save := SaveData.new()
	var mig := SaveSchemaMigrator.new()
	var runner := ReplayRunner.new()

	assert_true(snap is Resource, "MatchSnapshot 必须继承 Resource")
	assert_true(rec is Resource, "ReplayActionRecord 必须继承 Resource")
	assert_true(rlog is Resource, "ReplayLog 必须继承 Resource")
	assert_true(save is Resource, "SaveData 必须继承 Resource")
	assert_true(mig is RefCounted, "SaveSchemaMigrator 必须继承 RefCounted")
	assert_true(runner is RefCounted, "ReplayRunner 必须继承 RefCounted")
	var snap_v: Variant = snap
	var save_v: Variant = save
	var runner_v: Variant = runner
	assert_false(snap_v is Node or save_v is Node or runner_v is Node, "新增核心类绝不能继承 Node")

	var target_scripts: Array[String] = [
		"res://scripts/core/models/MatchSnapshot.gd",
		"res://scripts/core/models/ReplayActionRecord.gd",
		"res://scripts/core/models/ReplayLog.gd",
		"res://scripts/core/models/SaveData.gd",
		"res://scripts/core/models/SaveSchemaMigrator.gd",
		"res://scripts/core/engine/ReplayRunner.gd"
	]
	var forbidden_tokens: Array[String] = ["SceneTree", "/root/", "SaveService", "GameSession", "res://scenes/"]
	for spath in target_scripts:
		var fa := FileAccess.open(spath, FileAccess.READ)
		assert_not_null(fa, "应能读取脚本源码: %s" % spath)
		if fa != null:
			var src := fa.get_as_text()
			fa.close()
			for tok in forbidden_tokens:
				assert_false(src.contains(tok), "%s 不得引用禁区符号 %s" % [spath, tok])

	# 校验 64 位整数（含超过 IEEE 754 53-bit 精度与最高符号位为 1 的值）无损编解码
	var test_u64_values: Array[int] = [
		0,
		1,
		9007199254740993,        # 2^53 + 1（JSON float 会丢失低 1 位！）
		-1,                      # 0xFFFFFFFFFFFFFFFF
		-81985529216486896,      # 高位为 1 的 64-bit 值 (0xFEDCBA9876543210)
		72623859790382856        # 0x0102030405060708
	]
	for v in test_u64_values:
		var h := MatchSnapshot.uint64_to_hex(v)
		assert_equal(h.length(), 16, "uint64_to_hex 必须输出 16 字符 hex")
		var decoded := MatchSnapshot.hex_to_uint64(h)
		assert_equal(decoded, v, "64-bit 整数经 hex 编解码后必须比特级无损: %s" % h)

	# 验证 JSON 往返会破坏 raw int 的 53-bit 以上精度，但 SaveData 通过 hex 精确还原
	var rng_test := RandomNumberGenerator.new()
	rng_test.seed = 9007199254740993
	for _i in range(5):
		rng_test.randi()
	var high_precision_state: int = rng_test.state
	var s_obj := SaveData.new()
	s_obj.rng_seed = 9007199254740993
	s_obj.rng_seed_hex = MatchSnapshot.uint64_to_hex(9007199254740993)
	s_obj.rng_state = high_precision_state
	s_obj.rng_state_hex = MatchSnapshot.uint64_to_hex(high_precision_state)
	var json_str := JSON.stringify(s_obj.to_dict())
	var parsed: Dictionary = JSON.parse_string(json_str)
	var restored_s := SaveData.from_dict(parsed)
	assert_equal(restored_s.rng_seed, 9007199254740993, "经 JSON 往返后 2^53+1 种子必须通过 hex 无损还原")
	assert_equal(restored_s.rng_state, high_precision_state, "经 JSON 往返后 64-bit rng_state 必须通过 hex 无损还原")

	# 校验 FieldState.setup_standard_mode_terrains() 无 rng 时保持确定性固定序
	var f1 := FieldState.new()
	var f2 := FieldState.new()
	f1.setup_standard_mode_terrains(null)
	f2.setup_standard_mode_terrains(null)
	assert_equal(f1.row_terrains[2], f2.row_terrains[2], "无 rng 时下层地形应保持确定性固定顺序")
	assert_equal(f1.terrain_decks[2], f2.terrain_decks[2], "无 rng 时下层地形牌堆应保持确定性固定顺序")

	# 校验 StageRunConfig.randomize_eternals 序列化往返
	var rc := StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.VETERAN)
	rc.randomize_eternals = true
	var rc_restored := StageRunConfig.from_dict(rc.to_dict())
	assert_true(rc_restored.randomize_eternals, "StageRunConfig.randomize_eternals 往返必须保持 true")
	assert_equal(rc_restored.difficulty, StageRunConfig.Difficulty.VETERAN, "StageRunConfig.difficulty 必须保持 VETERAN")
	assert_true(rc_restored.dynamic_terrain_middle, "StageRunConfig.dynamic_terrain_middle 必须保持 true")


# ==============================================================================
# AC-2：中盘断点存档往返一致性（Round-Trip Fidelity）
# ==============================================================================
func test_ac2_mid_match_round_trip_fidelity() -> void:
	print("  >>> 子测试 AC-2: 中盘断点存档往返一致性 (.tres 与 .json)")

	# --- 场景 1：单人魔像模式中盘（含 is_rotated=true、CardModifier、已复苏/净化神明、已用配方） ---
	var engine1 := GameEngine.new()
	var cfg1 := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD)
	var st1 := engine1.initialize_stage_a(cfg1, 20261201)

	# 推进 2 步合法出牌
	for _step in range(2):
		var cmd := _pick_non_insight_action(engine1)
		assert_not_null(cmd, "场景 1 应有合法非免费行动")
		var res := engine1.execute_command(cmd)
		assert_true(res.is_valid, "场景 1 执行行动应成功: %s" % res.error_message)

	# 在其中一张手牌上设置双色旋转标记与临时修饰器，并设置已复苏/净化神明及已消耗配方
	var target_card_id: int = st1.players[st1.current_seat_id].hand[0]
	var target_card: CardInstance = st1.get_card(target_card_id)
	target_card.is_rotated = true
	var mod := CardModifier.new()
	mod.modifier_id = &"MOD_TEST_BUFF"
	mod.modifier_type = CardModifier.ModifierType.MODIFY_NUMBER
	mod.int_param = 2
	mod.string_param = &"TEST_SRC"
	mod.turns_remaining = 3
	target_card.modifiers.append(mod)

	var first_et_id: StringName = st1.row_eternal_stacks[0][0]
	var second_et_id: StringName = st1.row_eternal_stacks[1][0]
	st1.row_eternal_stacks[0].erase(first_et_id)
	st1.row_eternal_stacks[1].erase(second_et_id)
	st1.revival_shrine.append(first_et_id)
	st1.eternals[first_et_id].revive_into_shrine(0)
	st1.eternals[first_et_id].purify()
	st1.revival_shrine.append(second_et_id)
	st1.eternals[second_et_id].revive_into_shrine(1)
	st1.used_recipes.append(RuleEngine.RECIPE_1)
	st1.resources.spend_jewel(1)
	# 推进一次 rng 确保 rng.state 非初始
	st1.rng.randi()
	st1.rng_state = st1.rng.state

	var orig_hash1 := st1.compute_state_hash()
	var orig_rng_state1 := st1.rng.state
	var orig_rng_seq1 := _peek_rng_sequence(st1.rng, 10)
	# 恢复 rng 回存档前状态用于实际导出
	st1.rng.seed = st1.rng_seed
	st1.rng.state = orig_rng_state1

	var save1 := engine1.export_save_data({"test_tag": "solo_mid"})
	assert_not_null(save1, "单人中盘导出 SaveData 不得为 null")

	var tres_path := "user://test_109_solo.tres"
	var json_path := "user://test_109_solo.json"
	assert_equal(save1.save_to_file(tres_path), OK, "保存 .tres 应成功")
	assert_equal(save1.save_to_file(json_path), OK, "保存 .json 应成功")

	for load_path in [tres_path, json_path]:
		var load_res := SaveData.load_from_file(load_path)
		assert_true(load_res["ok"], "加载 %s 应成功: %s" % [load_path, load_res.get("message", "")])
		var restored_engine := GameEngine.new()
		var res := restored_engine.restore_from_save_data(load_res["save_data"])
		assert_true(res.is_valid, "从 %s 恢复引擎应成功: %s" % [load_path, res.error_message])
		var rst := restored_engine.state
		assert_true(rst.verify_state_invariants()["is_valid"], "%s 恢复后状态不变量必须成立" % load_path)
		assert_equal(rst.compute_state_hash(), orig_hash1, "%s 恢复后状态哈希必须 100%% 一致" % load_path)
		assert_equal(rst.rng.state, orig_rng_state1, "%s 恢复后 rng.state 必须一致" % load_path)
		var rst_seq := _peek_rng_sequence(rst.rng, 10)
		assert_equal(rst_seq, orig_rng_seq1, "%s 恢复后连续 10 次随机数必须比特级一致" % load_path)
		var rst_card := rst.get_card(target_card_id)
		assert_true(rst_card.is_rotated, "%s 恢复后 is_rotated 必须保留 true" % load_path)
		assert_equal(rst_card.modifiers.size(), 1, "%s 恢复后 modifiers 数量必须保留 1" % load_path)
		assert_equal(rst_card.modifiers[0].int_param, 2, "%s 恢复后 modifier int_param 必须一致" % load_path)
		assert_equal(rst.eternals[first_et_id].status, EternalState.Status.PURIFIED, "%s 恢复后净化状态必须一致" % load_path)
		assert_true(rst.is_recipe_used(RuleEngine.RECIPE_1), "%s 恢复后已消耗配方必须保留" % load_path)
		assert_not_null(rst.run_config, "%s 恢复后 run_config 不可为 null" % load_path)
		assert_equal(rst.run_config.difficulty, StageRunConfig.Difficulty.STANDARD, "%s run_config 难度必须一致" % load_path)

	# --- 场景 2：2 人多人合作模式 + VETERAN + randomize_eternals ---
	var cfg2 := StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.VETERAN)
	cfg2.randomize_eternals = true
	var engine2 := GameEngine.new()
	var st2 := engine2.initialize_stage_a(cfg2, 987654321)
	assert_equal(st2.players[0].get_deck_size() + st2.players[0].get_hand_size(), 7, "2 人局席位 0 应有 7 张混抽牌")

	var save2 := engine2.export_save_data()
	var json_path2 := "user://test_109_2p_vet.json"
	assert_equal(save2.save_to_file(json_path2), OK, "保存 2 人 VETERAN JSON 应成功")
	var load_res2 := SaveData.load_from_file(json_path2)
	assert_true(load_res2["ok"], "加载 2 人 VETERAN JSON 应成功")
	var eng2_b := GameEngine.new()
	assert_true(eng2_b.restore_from_save_data(load_res2["save_data"]).is_valid, "恢复 2 人 VETERAN 应成功")
	assert_equal(eng2_b.state.compute_state_hash(), st2.compute_state_hash(), "2 人 VETERAN 状态哈希必须一致")
	assert_true(eng2_b.state.run_config.randomize_eternals, "2 人局 randomize_eternals 必须还原为 true")
	assert_equal(eng2_b.state.run_config.difficulty, StageRunConfig.Difficulty.VETERAN, "2 人局 difficulty 必须为 VETERAN")
	assert_true(eng2_b.state.run_config.dynamic_terrain_middle, "2 人局 dynamic_terrain_middle 必须保留")

	# --- 场景 3：逻辑挂起态往返 (AWAITING_REVIVAL_CHOICE 与 AWAITING_CAMP_REWARD_TARGET) ---
	var eng3 := GameEngine.new()
	var st3 := eng3.initialize_stage_a(StageRunConfig.create_solo_golems(), 555666)
	st3.phase = GameState.Phase.AWAITING_REVIVAL_CHOICE
	st3.pending_revival_row = 0
	st3.pending_revival_seat = 1
	st3.pending_revival_candidates = st3.row_eternal_stacks[0].duplicate()
	var save3 := eng3.export_save_data()
	assert_not_null(save3, "AWAITING_REVIVAL_CHOICE 挂起态允许导出存档")
	var path3 := "user://test_109_pending_rev.tres"
	assert_equal(save3.save_to_file(path3), OK, "保存挂起态 .tres 应成功")
	var load3 := SaveData.load_from_file(path3)
	var eng3_b := GameEngine.new()
	assert_true(eng3_b.restore_from_save_data(load3["save_data"]).is_valid, "恢复 AWAITING_REVIVAL_CHOICE 应成功")
	assert_equal(eng3_b.state.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "挂起 phase 必须保持 AWAITING_REVIVAL_CHOICE")
	assert_equal(eng3_b.state.pending_revival_seat, 1, "pending_revival_seat 必须保持")
	assert_equal(eng3_b.state.compute_state_hash(), st3.compute_state_hash(), "挂起态状态哈希必须一致")

	# 验证 AWAITING_CAMP_REWARD_TARGET（含动态创建的营地奖励卡）从零恢复
	var eng4 := GameEngine.new()
	var st4 := eng4.initialize_stage_a(StageRunConfig.create_solo_golems(), 777888)
	var camp_def := CardFactory.get_camp_reward_definition()
	var camp_inst := st4.create_card_instance(camp_def, 0)
	st4.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
	st4.pending_camp_reward_card_id = camp_inst.instance_id
	st4.pending_camp_reward_seat = 0
	var save4 := eng4.export_save_data()
	var path4 := "user://test_109_pending_camp.json"
	assert_equal(save4.save_to_file(path4), OK, "保存营地奖励挂起态应成功")
	var load4 := SaveData.load_from_file(path4)
	var eng4_b := GameEngine.new()
	assert_true(eng4_b.restore_from_save_data(load4["save_data"]).is_valid, "从零恢复营地奖励挂起态应成功")
	assert_equal(eng4_b.state.compute_state_hash(), st4.compute_state_hash(), "营地奖励挂起态哈希必须一致")
	assert_true(eng4_b.state.get_card(camp_inst.instance_id).is_camp_reward(), "重建后的营地奖励卡类型必须正确")

	# 额外校验：ActionTransaction 回滚时能清除事务内动态新建的幽灵卡牌
	var tx := ActionTransaction.new()
	tx.begin(st4)
	var temp_card := st4.create_card_instance(camp_def, 0)
	tx.rollback()
	assert_equal(st4.get_card(temp_card.instance_id), null, "ActionTransaction 回滚后必须清理事务内新建的冗余卡牌")
	assert_true(st4.verify_state_invariants()["is_valid"], "ActionTransaction 回滚后不变量必须成立")


# ==============================================================================
# AC-3：AWAITING_PRESENTATION 存盘保护防呆
# ==============================================================================
func test_ac3_awaiting_presentation_save_guard() -> void:
	print("  >>> 子测试 AC-3: AWAITING_PRESENTATION 存盘保护防呆")

	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)

	var captured_sync_ids: Array[int] = []
	engine.events.presentation_sync_requested.connect(func(sync_id: int, _ctx: Dictionary) -> void:
		captured_sync_ids.append(sync_id)
	)

	engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 314159)
	var cmd := _pick_non_insight_action(engine)
	assert_not_null(cmd, "必须存在合法出牌命令")
	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "异步同步模式下命令应成功进入表现层等待态")
	assert_equal(engine.state.phase, GameState.Phase.AWAITING_PRESENTATION, "状态机必须进入 AWAITING_PRESENTATION")
	assert_equal(captured_sync_ids.size(), 1, "应发射 1 次 presentation_sync_requested")

	# 在等待表现层期间调用存盘，必须被坚决拦截
	assert_equal(engine.export_save_data(), null, "AWAITING_PRESENTATION 期间 export_save_data() 必须返回 null")
	assert_equal(engine.state.to_save(), null, "AWAITING_PRESENTATION 期间 GameState.to_save() 必须返回 null")
	assert_equal(engine.get_replay_log().actions.size(), 0, "未完成 presentation sync 前动作不应提前提交至 ReplayLog")

	# 完成表现层同步后，补牌、回合推进与回放记录均应就绪，此时允许存盘
	var sync_id := captured_sync_ids[0]
	assert_true(engine.complete_presentation_sync(sync_id), "complete_presentation_sync 应返回 true")
	assert_equal(engine.state.phase, GameState.Phase.NORMAL, "结算后应恢复 NORMAL 阶段")
	assert_equal(engine.state.turn_count, 2, "回合计数应推进至 2")
	assert_equal(engine.get_replay_log().actions.size(), 1, "同步完成后 ReplayLog 应写入第 1 条记录")

	var save := engine.export_save_data()
	assert_not_null(save, "同步完成后 export_save_data() 必须返回有效 SaveData")
	var path := "user://test_109_after_sync.tres"
	assert_equal(save.save_to_file(path), OK, "同步后保存 .tres 应成功")
	var loaded := SaveData.load_from_file(path)
	var eng_b := GameEngine.new()
	assert_true(eng_b.restore_from_save_data(loaded["save_data"]).is_valid, "读盘恢复应成功")
	assert_equal(eng_b.state.compute_state_hash(), engine.state.compute_state_hash(), "读盘后状态哈希与同步后完全一致")


# ==============================================================================
# AC-4：同种子 + 同命令序列 ➔ 同终局确定性回放 (Golden Replay Test)
# ==============================================================================
func test_ac4_golden_replay_and_step_seek_and_divergence() -> void:
	print("  >>> 子测试 AC-4: Golden Replay、逐动作/逐回合步进与分歧检测")

	# 1. 验证全部 8 类 GameCommand 的 ReplayActionRecord 双向保真
	var cmd_play := PlayCardCommand.new(0, 12, PlayCardCommand.DestinationType.FIELD, 1, 2, &"ET_GHOST", true, [21, 22], &"RECIPE_2", 3)
	cmd_play.ability_target_eternal_id = &"ET_MUMMY"
	cmd_play.ability_target_seat_ids = [0, 1]
	cmd_play.ability_params = {"extra_flag": true, "mode": "test"}
	var rec_play := ReplayActionRecord.from_command(cmd_play, 0, 1)
	var rec_play_rt := ReplayActionRecord.from_dict(rec_play.to_dict())
	var cmd_play_rt := rec_play_rt.to_command() as PlayCardCommand
	assert_not_null(cmd_play_rt, "PlayCardCommand 应能重建")
	assert_true(cmd_play_rt.is_rotated, "PlayCardCommand.is_rotated 必须保留")
	assert_equal(cmd_play_rt.ability_target_cards.size(), 2, "ability_target_cards 必须保留")
	assert_equal(cmd_play_rt.ability_target_seat_ids.size(), 2, "ability_target_seat_ids 必须保留")
	assert_equal(cmd_play_rt.ability_target_eternal_id, &"ET_MUMMY", "ability_target_eternal_id 必须保留")

	var cmd_craft := CraftJewelCommand.new(1, &"RECIPE_1", [5, 6] as Array[int], 0)
	cmd_craft.chosen_eternal_id = &"ET_PHOENIX"
	var cmd_craft_rt := ReplayActionRecord.from_dict(ReplayActionRecord.from_command(cmd_craft, 1, 2).to_dict()).to_command() as CraftJewelCommand
	assert_equal(cmd_craft_rt.recipe_id, &"RECIPE_1", "CraftJewelCommand.recipe_id 必须保留")
	assert_equal(cmd_craft_rt.ingredient_card_ids, [5, 6] as Array[int], "CraftJewelCommand.ingredient_card_ids 必须保留")
	assert_equal(cmd_craft_rt.chosen_eternal_id, &"ET_PHOENIX", "CraftJewelCommand.chosen_eternal_id 必须保留")

	var cmd_give := GiveCardCommand.new(0, 2, 33, 44)
	var cmd_give_rt := ReplayActionRecord.from_dict(ReplayActionRecord.from_command(cmd_give, 2, 2).to_dict()).to_command() as GiveCardCommand
	assert_equal(cmd_give_rt.to_seat_id, 2, "GiveCardCommand.to_seat_id 必须保留")
	assert_equal(cmd_give_rt.extra_discard_card_id, 44, "GiveCardCommand.extra_discard_card_id 必须保留")

	assert_true(ReplayActionRecord.from_command(UseInsightCommand.new(1), 3, 2).to_command() is UseInsightCommand, "UseInsightCommand 必须还原")
	var cmd_rev_rt := ReplayActionRecord.from_command(ChooseRevivalEternalCommand.new(2, &"ET_DRAGON", 1), 4, 3).to_command() as ChooseRevivalEternalCommand
	assert_equal(cmd_rev_rt.chosen_et_id, &"ET_DRAGON", "ChooseRevivalEternalCommand.chosen_et_id 必须还原")
	var cmd_camp_rt := ReplayActionRecord.from_command(PlayCampRewardCommand.new(0, 1), 5, 4).to_command() as PlayCampRewardCommand
	assert_equal(cmd_camp_rt.target_row, 1, "PlayCampRewardCommand.target_row 必须还原")
	var cmd_mummy_rt := ReplayActionRecord.from_command(MummyDrawStepCommand.new(0, 2), 6, 4).to_command() as MummyDrawStepCommand
	assert_equal(cmd_mummy_rt.target_seat_id, 2, "MummyDrawStepCommand.target_seat_id 必须还原")
	assert_true(ReplayActionRecord.from_command(EndGhostDiscussionCommand.new(1), 7, 5).to_command() is EndGhostDiscussionCommand, "EndGhostDiscussionCommand 必须还原")

	# 2. 运行固定种子的完整自动化对局（驱动至终局或执行多轮包含清行/合成/出牌）
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD)
	engine.initialize_stage_a(cfg, 42424242)

	var step_hashes: Array[String] = []
	var turn_start_hashes: Dictionary = {1: engine.state.compute_state_hash()}
	var max_steps: int = 80
	var steps_done: int = 0
	while not engine.state.is_game_over and steps_done < max_steps:
		var prev_turn := engine.state.turn_count
		var chosen_cmd := _pick_smart_action(engine)
		if chosen_cmd == null:
			break
		var res := engine.execute_command(chosen_cmd)
		assert_true(res.is_valid, "自动化对局第 %d 步命令应合法执行: %s" % [steps_done, res.error_message])
		steps_done += 1
		step_hashes.append(engine.state.compute_state_hash())
		if engine.state.turn_count != prev_turn and not turn_start_hashes.has(engine.state.turn_count):
			turn_start_hashes[engine.state.turn_count] = engine.state.compute_state_hash()

	assert_true(steps_done >= 5, "完整对局至少应成功推进 5 步动作 (实际: %d)" % steps_done)
	var replay_log := engine.get_replay_log()
	assert_not_null(replay_log, "ReplayLog 不可为 null")
	assert_equal(replay_log.actions.size(), steps_done, "ReplayLog 记录动作数必须等于实际合法执行步数")

	# 验证通过 .json 与 .tres 保存再加载后的 ReplayLog 也能 100% 确定性重放
	var r_save := SaveData.new()
	r_save.save_kind = SaveData.SaveKind.REPLAY_ARCHIVE
	r_save.stage_id = replay_log.stage_id
	r_save.rng_seed = replay_log.initial_seed
	r_save.rng_seed_hex = replay_log.initial_seed_hex
	r_save.replay_log = replay_log
	var r_path := "user://test_109_replay_archive.json"
	assert_equal(r_save.save_to_file(r_path), OK, "保存回放归档 JSON 应成功")
	var r_loaded := SaveData.load_from_file(r_path)
	assert_true(r_loaded["ok"], "加载回放归档 JSON 应成功")
	var loaded_log: ReplayLog = (r_loaded["save_data"] as SaveData).replay_log

	var golden_res := ReplayRunner.replay_all(loaded_log, true)
	assert_true(golden_res["ok"], "Golden Replay 全量重放必须 100%% PASS: %s" % golden_res.get("message", ""))
	assert_equal(golden_res["steps_executed"], steps_done, "重放步数必须与原局一致")
	assert_equal(golden_res["diverged_step_index"], -1, "绝不允许存在分歧步")
	assert_equal(golden_res["final_state_hash"], engine.state.compute_state_hash(), "终局/末态哈希必须 100% 一致")
	assert_equal(golden_res["is_victory"], engine.state.is_victory, "is_victory 必须一致")
	assert_equal(golden_res["turn_count"], engine.state.turn_count, "turn_count 必须一致")
	assert_equal(golden_res["stars_collected"], engine.state.resources.star_count, "stars_collected 必须一致")

	# 3. 逐动作 step_next、逐回合 step_turn、seek_to_step 与 seek_to_turn 校验
	var runner := ReplayRunner.new()
	assert_true(runner.load_replay(loaded_log).is_valid, "ReplayRunner.load_replay 应成功")
	for i in range(steps_done):
		var s_res := runner.step_next(true)
		assert_true(s_res["ok"], "step_next(%d) 应成功" % i)
		assert_equal(s_res["state_hash"], step_hashes[i], "step_next(%d) 状态哈希必须与原局逐拍匹配" % i)

	if engine.state.turn_count >= 3:
		var seek_res := runner.seek_to_turn(3, true)
		assert_true(seek_res["ok"], "seek_to_turn(3) 应成功")
		assert_equal(runner.engine.state.turn_count, 3, "seek_to_turn(3) 后 turn_count 应为 3")
		assert_equal(seek_res["state_hash"], turn_start_hashes[3], "seek_to_turn(3) 节点状态哈希必须与原局第 3 回合起始相等")

		var runner_turn := ReplayRunner.new()
		runner_turn.load_replay(loaded_log)
		var t_res := runner_turn.step_turn(true)
		assert_true(t_res["ok"], "step_turn 应成功")
		assert_equal(runner_turn.engine.state.turn_count, 2, "从回合 1 step_turn 应停在回合 2")
		if turn_start_hashes.has(2):
			assert_equal(t_res["state_hash"], turn_start_hashes[2], "step_turn 状态哈希应匹配第 2 回合起始")

	# 4. 分歧检测铁律验证
	var bad_hash_log := loaded_log.duplicate_log()
	bad_hash_log.actions[0].post_state_hash = "0000badhash"
	var bad_hash_res := ReplayRunner.replay_all(bad_hash_log, true)
	assert_false(bad_hash_res["ok"], "篡改 post_state_hash 必须触发分歧报错")
	assert_equal(bad_hash_res["error_code"], &"ERR_STATE_HASH_DIVERGENCE", "分歧错误码必须为 ERR_STATE_HASH_DIVERGENCE")

	var bad_rng_log := loaded_log.duplicate_log()
	bad_rng_log.actions[0].rng_state_before_hex = "ffffffffffffffff"
	var bad_rng_res := ReplayRunner.replay_all(bad_rng_log, true)
	assert_false(bad_rng_res["ok"], "篡改 rng_state_before_hex 必须触发 RNG 分歧报错")
	assert_equal(bad_rng_res["error_code"], &"ERR_RNG_DIVERGENCE", "分歧错误码必须为 ERR_RNG_DIVERGENCE")


# ==============================================================================
# AC-5：断点续局无缝接续等价性（Mid-Match Resume Equivalence）
# ==============================================================================
func test_ac5_mid_match_resume_equivalence() -> void:
	print("  >>> 子测试 AC-5: 断点续局无缝接续等价性")

	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD)
	var eng_a := GameEngine.new()
	eng_a.initialize_stage_a(cfg, 888999111)

	# 对局 A 运行前 N=4 步
	for _i in range(4):
		var cmd := _pick_smart_action(eng_a)
		if cmd == null:
			break
		assert_true(eng_a.execute_command(cmd).is_valid, "前 N 步执行应成功")

	var mid_save := eng_a.export_save_data()
	var mid_path := "user://test_109_mid_resume.tres"
	assert_equal(mid_save.save_to_file(mid_path), OK, "保存中盘续局存档应成功")

	var loaded_mid := SaveData.load_from_file(mid_path)
	var eng_b := GameEngine.new()
	assert_true(eng_b.restore_from_save_data(loaded_mid["save_data"]).is_valid, "独立引擎 B 读档恢复应成功")
	assert_equal(eng_b.state.compute_state_hash(), eng_a.state.compute_state_hash(), "断点节点状态哈希必须严格相等")

	# 对 A 与 B 施加完全相同的后续 K 步命令
	for _k in range(6):
		if eng_a.state.is_game_over:
			break
		var cmd_a := _pick_smart_action(eng_a)
		if cmd_a == null:
			break
		# 通过 ReplayActionRecord 克隆完全相同的命令给 B
		var cmd_b := ReplayActionRecord.from_command(cmd_a, 0, eng_a.state.turn_count).to_command()
		var res_a := eng_a.execute_command(cmd_a)
		var res_b := eng_b.execute_command(cmd_b)
		assert_true(res_a.is_valid and res_b.is_valid, "A 与 B 后续同命令均应成功执行")
		assert_equal(eng_b.state.compute_state_hash(), eng_a.state.compute_state_hash(), "每一步接续后 A 与 B 哈希必须完全相等")

	# 验证 B 导出的合并后完整 ReplayLog 可从第 0 步无分歧重放至同一状态
	var merged_log := eng_b.get_replay_log()
	assert_not_null(merged_log, "B 导出的合并 ReplayLog 不可为 null")
	for idx in range(merged_log.actions.size()):
		assert_equal(merged_log.actions[idx].step_index, idx, "合并后 step_index 必须严格连续递增")

	var replay_res := ReplayRunner.replay_all(merged_log, true)
	assert_true(replay_res["ok"], "合并后完整 ReplayLog 从第 0 步重放必须 100%% 无分歧通过: %s" % replay_res.get("message", ""))
	assert_equal(replay_res["final_state_hash"], eng_a.state.compute_state_hash(), "重放终态哈希必须与原局 A 完全一致")

	# 额外验证 ReplayRunner.take_over_engine() 断点切入接管
	var runner := ReplayRunner.new()
	runner.load_replay(merged_log)
	runner.seek_to_step(4, true)
	var eng_c := runner.take_over_engine()
	assert_not_null(eng_c, "take_over_engine() 应返回可用 GameEngine")
	assert_equal(eng_c.get_replay_log().actions.size(), 4, "接管后引擎的累计 ReplayLog 应包含前 4 步")


# ==============================================================================
# AC-6：Schema 版本迁移与异常损坏容错
# ==============================================================================
func test_ac6_schema_migration_and_corruption_guards() -> void:
	print("  >>> 子测试 AC-6: Schema 版本迁移 (v0/v1 -> v2) 与未来版本/损坏拦截")

	# 1. v0 旧 SceneRouter 字典迁移
	var v0_campaign := {
		"unlocked_stages": ["STAGE_A", "STAGE_B"],
		"stage_stars": {"STAGE_A": 3},
		"best_turns": {"STAGE_A": 12},
		"audio_volume": 0.65
	}
	var mig_v0_camp := SaveSchemaMigrator.migrate_dict_to_latest(v0_campaign)
	assert_true(mig_v0_camp["ok"], "v0 旧战役字典迁移必须成功")
	assert_equal(mig_v0_camp["migrated_from_version"], 0, "迁移来源版本应记录为 0")
	var v2_camp := SaveData.from_dict(mig_v0_camp["data"])
	assert_equal(v2_camp.schema_version, 2, "迁移后 schema_version 必须为 2")
	assert_equal(v2_camp.save_kind, SaveData.SaveKind.CAMPAIGN_ONLY, "save_kind 必须为 CAMPAIGN_ONLY")
	assert_true(v2_camp.campaign_data.get("unlocked_stages", []).has("STAGE_B"), "战役解锁进度必须保留")

	# 2. v0 裸 GameState.serialize() 字典（剥离新字段模拟老版本存档）迁移
	var raw_eng := GameEngine.new()
	var raw_st := raw_eng.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD), 112233)
	var legacy_state_dict := raw_st.serialize()
	legacy_state_dict.erase("run_config")
	legacy_state_dict.erase("rng_seed_hex")
	legacy_state_dict.erase("rng_state_hex")
	for c in legacy_state_dict["card_instances"]:
		(c as Dictionary).erase("is_rotated")
		(c as Dictionary).erase("modifiers")
		(c as Dictionary).erase("definition_data")

	var mig_v0_match := SaveSchemaMigrator.migrate_dict_to_latest(legacy_state_dict)
	assert_true(mig_v0_match["ok"], "v0 裸 GameState 快照迁移必须成功: %s" % mig_v0_match.get("message", ""))
	assert_equal(mig_v0_match["migrated_from_version"], 0, "裸 GameState 迁移来源版本应为 0")
	var v2_from_v0 := SaveData.from_dict(mig_v0_match["data"])
	var restored_from_v0 := GameEngine.new()
	var r_v0 := restored_from_v0.restore_from_save_data(v2_from_v0)
	assert_true(r_v0.is_valid, "迁移后的 v0 对局快照必须能完整恢复 GameEngine: %s" % r_v0.error_message)
	assert_true(restored_from_v0.state.verify_state_invariants()["is_valid"], "v0 迁移恢复后不变量必须成立")
	assert_not_null(restored_from_v0.state.run_config, "v0 迁移必须自动推导补齐 run_config")

	# 3. v1 扁平格式（含各类缺失 definition_data 的卡牌 ID 模式）迁移
	var v1_flat := {
		"schema_version": 1,
		"stage_id": "STAGE_A_NATURE_STAR",
		"game_mode": 0,
		"turn_count": 3,
		"current_seat_id": 1,
		"rng_seed": 778899,
		"rng_state": 998877,
		"players_data": legacy_state_dict["players"],
		"field_data": legacy_state_dict["field"],
		"resources_data": legacy_state_dict["resources"],
		"eternals_data": legacy_state_dict["eternals"],
		"revival_shrine": [],
		"row_eternal_stacks": legacy_state_dict["row_eternal_stacks"],
		"used_recipes": [],
		"river_cards": [],
		"vortex_cards": [],
		"river_rare_deck": legacy_state_dict["river_rare_deck"],
		"stage_a_abilities_played": [],
		"card_instances_data": legacy_state_dict["card_instances"]
	}
	var mig_v1 := SaveSchemaMigrator.migrate_dict_to_latest(v1_flat)
	assert_true(mig_v1["ok"], "v1 扁平格式迁移必须成功: %s" % mig_v1.get("message", ""))
	assert_equal(mig_v1["migrated_from_version"], 1, "迁移来源版本应记录为 1")
	var v2_from_v1 := SaveData.from_dict(mig_v1["data"])
	var restored_from_v1 := GameEngine.new()
	assert_true(restored_from_v1.restore_from_save_data(v2_from_v1).is_valid, "v1 迁移恢复必须成功")

	# 单独验证 v1 卡牌 ID 模式推导覆盖 (CAMP_REWARD / GAME_OVER / RARE / EXPERT_STAR / STARTER_SEC)
	var def_camp := SaveSchemaMigrator.infer_definition_data_from_card_id("card_camp_reward")
	assert_equal(int(def_camp["card_type"]), int(CardDefinition.CardType.CAMP_REWARD), "camp reward 推导类型正确")
	var def_go := SaveSchemaMigrator.infer_definition_data_from_card_id("CARD_GAME_OVER")
	assert_equal(int(def_go["card_type"]), int(CardDefinition.CardType.GAME_OVER_CARD), "game over 推导类型正确")
	var def_rare := SaveSchemaMigrator.infer_definition_data_from_card_id("RARE_WILD_DEER_2")
	assert_equal(int(def_rare["card_type"]), int(CardDefinition.CardType.RARE), "RARE 牌推导类型正确")
	var def_exp := SaveSchemaMigrator.infer_definition_data_from_card_id("EXPERT_STAR_PURPLE_5")
	assert_equal(int(def_exp["number_value"]), 5, "EXPERT 紫色星星牌推导数值正确")
	assert_equal(int(def_exp["primary_color"]), int(CardDefinition.CardColor.PURPLE), "EXPERT 紫色星星牌推导颜色正确")
	var def_sec := SaveSchemaMigrator.infer_definition_data_from_card_id("STARTER_SEC_YELLOW_4")
	assert_equal(int(def_sec["number_value"]), 4, "2人局副色牌推导数值正确")
	assert_equal(int(def_sec["primary_color"]), int(CardDefinition.CardColor.YELLOW), "2人局副色牌推导颜色正确")

	# 4. 未来版本 (schema_version = 999) 硬拦截测试（分别测 JSON 与 .tres 且验证磁盘文件不被覆盖）
	var future_json_path := "user://test_109_future.json"
	var future_json_text := JSON.stringify({"schema_version": 999, "save_kind": 1, "marker": "DO_NOT_OVERWRITE"})
	var f_out := FileAccess.open(future_json_path, FileAccess.WRITE)
	f_out.store_string(future_json_text)
	f_out.close()
	var future_json_res := SaveData.load_from_file(future_json_path)
	assert_false(future_json_res["ok"], "未来版本 JSON 必须拒绝加载")
	assert_equal(future_json_res["error_code"], &"ERR_FUTURE_SCHEMA_VERSION", "错误码必须为 ERR_FUTURE_SCHEMA_VERSION")
	var f_check := FileAccess.open(future_json_path, FileAccess.READ)
	assert_equal(f_check.get_as_text(), future_json_text, "拒绝加载后绝不能修改或覆盖磁盘原文件")
	f_check.close()

	var future_tres := SaveData.new()
	future_tres.schema_version = 999
	var future_tres_path := "user://test_109_future.tres"
	ResourceSaver.save(future_tres, future_tres_path)
	var future_tres_res := SaveData.load_from_file(future_tres_path)
	assert_false(future_tres_res["ok"], "未来版本 .tres 必须拒绝加载")
	assert_equal(future_tres_res["error_code"], &"ERR_FUTURE_SCHEMA_VERSION", ".tres 未来版本错误码必须为 ERR_FUTURE_SCHEMA_VERSION")

	# 5. 截断 JSON 与违反容器唯一不变量的损坏存档拦截
	var corrupt_json_path := "user://test_109_corrupt.json"
	var fc := FileAccess.open(corrupt_json_path, FileAccess.WRITE)
	fc.store_string("{\"schema_version\": 2, \"save_kind\": 1, \"match_snapshot\": {\"players_data\": [")
	fc.close()
	var corrupt_res := SaveData.load_from_file(corrupt_json_path)
	assert_false(corrupt_res["ok"], "截断 JSON 必须安全拦截")
	assert_equal(corrupt_res["error_code"], &"ERR_CORRUPTED_SAVE_DATA", "截断 JSON 错误码必须为 ERR_CORRUPTED_SAVE_DATA")

	# 违反唯一容器不变量（将 1 张卡同时塞入两处容器）
	var bad_inv_save := raw_eng.export_save_data()
	var dup_card_id: int = bad_inv_save.match_snapshot.players_data[0]["hand"][0]
	bad_inv_save.match_snapshot.river_cards.append(dup_card_id)
	bad_inv_save.match_snapshot.state_checksum = ""
	var bad_inv_eng := GameEngine.new()
	var bad_inv_res := bad_inv_eng.restore_from_save_data(bad_inv_save)
	assert_false(bad_inv_res.is_valid, "违反唯一容器不变量的损坏存档必须被拒绝恢复")
	assert_equal(bad_inv_res.error_code, &"ERR_STATE_INVARIANT_VIOLATION", "不变量损坏错误码必须为 ERR_STATE_INVARIANT_VIOLATION")


# ==============================================================================
# 辅助方法：挑选非免费行动、智能行动、RNG 序列采样及临时文件清理
# ==============================================================================
func _pick_non_insight_action(engine: GameEngine) -> GameCommand:
	var legals := engine.get_legal_actions()
	for cmd in legals:
		if not (cmd is UseInsightCommand):
			return cmd
	return legals[0] if not legals.is_empty() else null


func _pick_smart_action(engine: GameEngine) -> GameCommand:
	var st := engine.state
	# 处理逻辑挂起态命令
	if st.phase == GameState.Phase.AWAITING_REVIVAL_CHOICE:
		if not st.pending_revival_candidates.is_empty():
			return ChooseRevivalEternalCommand.new(st.pending_revival_row, st.pending_revival_candidates[0], st.pending_revival_seat)
	elif st.phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
		return PlayCampRewardCommand.new(st.pending_camp_reward_seat, 0)
	elif st.phase == GameState.Phase.AWAITING_MUMMY_DRAW:
		return MummyDrawStepCommand.new(st.pending_mummy_seat, st.pending_mummy_seat)
	elif st.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION:
		return EndGhostDiscussionCommand.new(st.pending_ghost_seat)

	var legals := engine.get_legal_actions()
	if legals.is_empty():
		return null

	# 优先级：合成宝石净化 > 打入场域 > 打入关卡板块区 > 打入弃牌区 > 打入生命之河 > 其他
	for cmd in legals:
		if cmd is CraftJewelCommand:
			return cmd
	for cmd in legals:
		if cmd is PlayCardCommand and (cmd as PlayCardCommand).destination == PlayCardCommand.DestinationType.FIELD:
			return cmd
	for cmd in legals:
		if cmd is PlayCardCommand and (cmd as PlayCardCommand).destination == PlayCardCommand.DestinationType.STAGE_ZONE:
			return cmd
	for cmd in legals:
		if cmd is PlayCardCommand and (cmd as PlayCardCommand).destination == PlayCardCommand.DestinationType.VORTEX:
			return cmd
	for cmd in legals:
		if cmd is PlayCardCommand and (cmd as PlayCardCommand).destination == PlayCardCommand.DestinationType.RIVER:
			return cmd
	for cmd in legals:
		if not (cmd is UseInsightCommand):
			return cmd
	return legals[0]


func _peek_rng_sequence(rng_obj: RandomNumberGenerator, count: int) -> Array[int]:
	var seq: Array[int] = []
	for _i in range(count):
		seq.append(rng_obj.randi())
	return seq


func _cleanup_temp_test_files() -> void:
	var temp_files: Array[String] = [
		"user://test_109_solo.tres",
		"user://test_109_solo.json",
		"user://test_109_2p_vet.json",
		"user://test_109_pending_rev.tres",
		"user://test_109_pending_camp.json",
		"user://test_109_after_sync.tres",
		"user://test_109_replay_archive.json",
		"user://test_109_mid_resume.tres",
		"user://test_109_future.json",
		"user://test_109_future.tres",
		"user://test_109_corrupt.json"
	]
	for p in temp_files:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
