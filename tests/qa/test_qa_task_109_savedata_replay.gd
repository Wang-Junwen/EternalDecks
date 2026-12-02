# Task #109 独立 QA 验收与逆向对抗测试套件
# 依据 docs/designer/PRD_109_SaveData_Deterministic_Replay.md 独立编写 (盲审黑盒原则)
class_name TestQATask109SaveDataReplay
extends TestCase

const TEST_FILES := [
	"user://qa_109_solo.tres",
	"user://qa_109_solo.json",
	"user://qa_109_coop.tres",
	"user://qa_109_coop.json",
	"user://qa_109_pending.tres",
	"user://qa_109_pending.json",
	"user://qa_109_sync_after.json",
	"user://qa_109_resume_b.tres",
	"user://qa_109_v0_campaign.json",
	"user://qa_109_v0_raw_state.json",
	"user://qa_109_v1_flat.json",
	"user://qa_109_future_999.json",
	"user://qa_109_future_999.tres",
	"user://qa_109_corrupted_truncated.json",
	"user://qa_109_cache_test.tres",
]

func _init() -> void:
	super._init("Task #109 独立 QA 验收与逆向打压套件 (SaveData & Deterministic Replay)")

func run_tests() -> void:
	_test_ac1_core_zero_ui_autoload_dependencies()
	_test_64bit_rng_lossless_encoding_and_truncation_resistance()
	_test_ac2_cross_process_rebuild_solo_and_format_equivalence()
	_test_ac2_coop_2p_veteran_and_pending_phase_roundtrip()
	_test_ac3_awaiting_presentation_save_guard_and_post_sync_save()
	_test_ac4_ac5_golden_replay_step_seek_takeover_and_resume()
	_test_ac4_replay_divergence_and_invalid_cmd_rejection()
	_test_ac6_schema_migration_future_guard_and_corruption()
	_test_all_8_command_types_replay_record_roundtrip()
	_cleanup_temp_files()

# ---------------------------------------------------------------------------
# 1. AC-1: scripts/core/** 零 UI / Node / SceneTree / Autoload 依赖门禁
# ---------------------------------------------------------------------------
func _test_ac1_core_zero_ui_autoload_dependencies() -> void:
	print("  >>> 子测试 1: AC-1 核心层零 UI/Node/SceneTree/Autoload 依赖静态审计")

	# 1.1 验证 6 个新增核心类均存在且继承 Resource 或 RefCounted（绝非 Node）
	var core_objs: Array[Variant] = [
		MatchSnapshot.new(),
		ReplayActionRecord.new(),
		ReplayLog.new(),
		SaveData.new(),
		SaveSchemaMigrator.new(),
		ReplayRunner.new(),
	]
	for obj in core_objs:
		assert_not_null(obj, "AC-1: 核心类应可无场景树独立实例化")
		assert_false(obj is Node, "AC-1: 核心类严禁继承 Node")
		assert_true(obj is Resource or obj is RefCounted, "AC-1: 核心类必须继承 Resource 或 RefCounted")

	# 1.2 全量扫描 res://scripts/core/** 所有 .gd 文件
	var scanned_files: Array[String] = []
	_collect_gd_files("res://scripts/core", scanned_files)
	assert_true(scanned_files.size() >= 50, "AC-1: 应扫描到 scripts/core/ 下至少 50 个脚本 (实际: %d)" % scanned_files.size())

	var forbidden_tokens: Array[String] = [
		"extends Node",
		"Node2D",
		"SceneTree",
		"/root/",
		"SaveService",
		"GameSession",
		"scenes/"
	]
	var violations: Array[String] = []
	for path in scanned_files:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			violations.append("无法读取: " + path)
			continue
		var content: String = f.get_as_text()
		f.close()
		var lines := content.split("\n")
		for idx in range(lines.size()):
			var line_text: String = lines[idx]
			if line_text.strip_edges().begins_with("#"):
				continue
			for tok in forbidden_tokens:
				if line_text.contains(tok):
					violations.append("%s:%d 命中禁止引用 '%s'" % [path, idx + 1, tok])

	assert_equal(violations.size(), 0, "AC-1: scripts/core/** 全量扫描禁止出现 Node/SceneTree/Autoload/scenes 引用 (违规: %s)" % str(violations))

# ---------------------------------------------------------------------------
# 2. 64 位 uint64 RNG 无损编解码与 IEEE 754 53-bit 截断对抗
# ---------------------------------------------------------------------------
func _test_64bit_rng_lossless_encoding_and_truncation_resistance() -> void:
	print("  >>> 子测试 2: 64 位 RNG 无损编解码与 53-bit 精度截断对抗")

	# 构造超越 53-bit 精度边界的典型 64 位无符号状态（含最高位为 1 的负整型表示）
	var test_u64_values: Array[int] = [
		0,
		1,
		9007199254740993,        # 2^53 + 1 (float 会丢最低位变成偶数)
		9007199254740999,        # 2^53 + 7
		1311768467463790327,     # 0x123456789ABCDEF7
		-7046029254386353131,    # 0x9E3779B97F4A7C15 (黄金比例 64-bit)
		-9223372036854775807,    # 0x8000000000000001
		-1                       # 0xFFFFFFFFFFFFFFFF
	]

	for val in test_u64_values:
		var hex_s: String = MatchSnapshot.uint64_to_hex(val)
		assert_equal(hex_s.length(), 16, "uint64_to_hex 必须输出固定 16 位十六进制字符串")
		var decoded: int = MatchSnapshot.hex_to_uint64(hex_s)
		assert_equal(decoded, val, "64 位整数 %d -> %s -> 解码必须比特级无损" % [val, hex_s])

	# 模拟 JSON 解析将大整数截断为 float 后丢失低 11 位的情况
	var rng_orig := RandomNumberGenerator.new()
	rng_orig.seed = 9007199254740995
	for _i in range(7):
		rng_orig.randi()
	var true_seed: int = rng_orig.seed
	var true_state: int = rng_orig.state
	var true_seed_hex: String = MatchSnapshot.uint64_to_hex(true_seed)
	var true_state_hex: String = MatchSnapshot.uint64_to_hex(true_state)

	# 故意将整型字段置为被截断的数值，保留真实 16 进制字符串
	var truncated_dict: Dictionary = {
		"schema_version": 2,
		"save_kind": SaveData.SaveKind.MID_MATCH,
		"rng_seed": int(float(true_seed)) ^ 0xFF,
		"rng_seed_hex": true_seed_hex,
		"rng_state": int(float(true_state)) ^ 0xFFF,
		"rng_state_hex": true_state_hex,
	}
	var restored_save := SaveData.from_dict(truncated_dict)
	assert_equal(restored_save.rng_seed, true_seed, "SaveData.from_dict 必须优先以 rng_seed_hex 无损还原 64 位种子")
	assert_equal(restored_save.rng_state, true_state, "SaveData.from_dict 必须优先以 rng_state_hex 无损还原 64 位状态")

	# 构造真实对局快照，故意损坏其中的整型 rng_state，验证 GameState.from_save 以 hex 为主真值并产生完全一致的随机数序列
	var eng := GameEngine.new()
	eng.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD), 9007199254740995)
	for _j in range(5):
		eng.state.rng.randi()
	eng.state.rng_state = eng.state.rng.state

	var snap: MatchSnapshot = eng.state.to_save()
	var saved_state_val: int = eng.state.rng.state
	var saved_seed_val: int = eng.state.rng.seed
	snap.rng_state = 12345  # 故意篡改整型备份，验证以 rng_state_hex 为准
	snap.rng_seed = 67890   # 故意篡改整型备份，验证以 rng_seed_hex 为准
	snap.state_checksum = "" # 清除校验和以专注测试 RNG 恢复优先级

	var new_state := GameState.new()
	var load_res := new_state.from_save(snap)
	assert_true(load_res.is_valid, "from_save 恢复应成功: %s" % load_res.error_message)
	assert_equal(new_state.rng.seed, saved_seed_val, "GameState.rng.seed 必须严格恢复")
	assert_equal(new_state.rng.state, saved_state_val, "GameState.rng.state 必须严格恢复")
	assert_equal(new_state.rng_state, saved_state_val, "GameState.rng_state 成员变量必须同步更新")

	# 连续比对 20 次随机数输出
	var rng_mismatch: int = 0
	for _k in range(20):
		if eng.state.rng.randi() != new_state.rng.randi():
			rng_mismatch += 1
	assert_equal(rng_mismatch, 0, "恢复后连续 20 次 randi() 必须比特级零偏差")

# ---------------------------------------------------------------------------
# 3. AC-2: 跨进程/空 GameState 重建、is_rotated/modifiers/动态定义 & .tres/.json 等价性
# ---------------------------------------------------------------------------
func _test_ac2_cross_process_rebuild_solo_and_format_equivalence() -> void:
	print("  >>> 子测试 3: AC-2 跨进程空 GameState 重建与 .tres/.json 双向等价性")

	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.VETERAN)
	cfg.randomize_eternals = true
	var engine := GameEngine.new()
	engine.initialize_stage_a(cfg, 8888777766665555)

	# 3.1 执行真实出牌动作（找一张手牌打入场域或河流）
	_execute_one_safe_play(engine)

	# 3.2 显式注入双色卡 is_rotated = true 与 CardModifier（测试核心状态保真）
	var rotated_card_id: int = -1
	var modified_card_id: int = -1
	for cid in engine.state.card_instances.keys():
		var inst: CardInstance = engine.state.card_instances[cid]
		if inst == null or inst.definition == null:
			continue
		if rotated_card_id < 0 and inst.definition.is_dual_color():
			inst.is_rotated = true
			rotated_card_id = inst.instance_id
		if modified_card_id < 0 and inst.definition.card_type == CardDefinition.CardType.NUMBER:
			var mod := CardModifier.new()
			mod.modifier_id = &"QA_BOOST"
			mod.modifier_type = CardModifier.ModifierType.MODIFY_NUMBER
			mod.int_param = 2
			mod.string_param = &"QA_NOTE"
			mod.turns_remaining = 3
			inst.modifiers.append(mod)
			modified_card_id = inst.instance_id
		if rotated_card_id >= 0 and modified_card_id >= 0:
			break

	# 若本种子起始卡池恰无双色卡，动态创建一张注册到容器（如公共漩涡/手牌）以验证动态 CardDefinition + is_rotated
	if rotated_card_id < 0:
		var dual_def := CardDefinition.new()
		dual_def.card_id = &"QA_DYNAMIC_DUAL"
		dual_def.card_type = CardDefinition.CardType.DUAL_COLOR
		dual_def.number_value = 6
		dual_def.primary_color = CardDefinition.CardColor.RED
		dual_def.secondary_color = CardDefinition.CardColor.BLUE
		dual_def.rarity = CardDefinition.Rarity.COMMON
		dual_def.display_name = "QA双色测试卡"
		var dyn_inst := engine.state.create_card_instance(dual_def, 0)
		dyn_inst.is_rotated = true
		CardZones.move_card(engine.state, dyn_inst.instance_id, CardInstance.Zone.VORTEX)
		rotated_card_id = dyn_inst.instance_id

	assert_true(rotated_card_id > 0, "前置: 应存在 is_rotated=true 测试卡")
	assert_true(modified_card_id > 0, "前置: 应存在带 CardModifier 测试卡")

	# 标记一个已使用宝石配方和一个永恒者状态，检验完整恢复
	engine.state.used_recipes.append(&"RECIPE_1")
	var et_keys := engine.state.eternals.keys()
	var target_et_key: Variant = null
	if et_keys.size() >= 2:
		target_et_key = et_keys[0]
		var et0: EternalState = engine.state.eternals[target_et_key]
		et0.status = EternalState.Status.PURIFIED
		et0.shrine_slot = 0
		if not engine.state.revival_shrine.has(et0.eternal_id):
			engine.state.revival_shrine.append(et0.eternal_id)

	var orig_hash: String = engine.state.compute_state_hash()
	var orig_rng_state: int = engine.state.rng.state

	# 3.3 验证 GameState.serialize() -> 空 GameState.new().deserialize() 也能从零重建全部卡牌与 run_config
	var raw_serialized: Dictionary = engine.state.serialize()
	var blank_state := GameState.new()
	blank_state.deserialize(raw_serialized)
	assert_equal(blank_state.card_instances.size(), engine.state.card_instances.size(), "空 GameState.deserialize 必须完整重建全部卡牌实例")
	assert_not_null(blank_state.run_config, "空 GameState.deserialize 必须还原 run_config")
	assert_equal(blank_state.run_config.difficulty, StageRunConfig.Difficulty.VETERAN, "run_config.difficulty 必须还原")
	assert_true(blank_state.run_config.randomize_eternals, "run_config.randomize_eternals 必须还原")
	assert_true(blank_state.get_card(rotated_card_id).is_rotated, "deserialize 必须保留 is_rotated = true")
	assert_equal(blank_state.get_card(modified_card_id).modifiers.size(), 1, "deserialize 必须保留 modifiers")
	assert_equal(blank_state.rng_state, orig_rng_state, "deserialize 必须同步更新 rng_state 成员变量")

	# 3.4 导出 SaveData 并分别落盘 .tres 与 .json
	var save_obj: SaveData = engine.export_save_data({"unlocked_stages": ["STAGE_A_NATURE_STAR"], "qa_tag": 109})
	assert_not_null(save_obj, "NORMAL 状态下 export_save_data 不得返回 null")

	var path_tres := "user://qa_109_solo.tres"
	var path_json := "user://qa_109_solo.json"
	assert_equal(save_obj.save_to_file(path_tres), OK, "保存 .tres 存档应返回 OK")
	assert_equal(save_obj.save_to_file(path_json), OK, "保存 .json 存档应返回 OK")

	# 3.5 从零构建两个新 GameEngine 分别加载 .tres 和 .json
	var res_tres := SaveData.load_from_file(path_tres)
	var res_json := SaveData.load_from_file(path_json)
	assert_true(res_tres["ok"], ".tres 加载必须成功: %s" % res_tres.get("message", ""))
	assert_true(res_json["ok"], ".json 加载必须成功: %s" % res_json.get("message", ""))

	var eng_tres := GameEngine.new()
	var eng_json := GameEngine.new()
	var r1 := eng_tres.restore_from_save_data(res_tres["save_data"])
	var r2 := eng_json.restore_from_save_data(res_json["save_data"])
	assert_true(r1.is_valid, ".tres 恢复至空 GameEngine 必须成功: %s" % r1.error_message)
	assert_true(r2.is_valid, ".json 恢复至空 GameEngine 必须成功: %s" % r2.error_message)

	assert_true(eng_tres.state.verify_state_invariants()["is_valid"], ".tres 恢复态必须满足唯一容器不变量")
	assert_true(eng_json.state.verify_state_invariants()["is_valid"], ".json 恢复态必须满足唯一容器不变量")
	assert_equal(eng_tres.state.compute_state_hash(), orig_hash, ".tres 恢复后 state_hash 必须与原局 100% 一致")
	assert_equal(eng_json.state.compute_state_hash(), orig_hash, ".json 恢复后 state_hash 必须与原局 100% 一致")
	assert_equal(eng_tres.state.rng.state, orig_rng_state, ".tres 恢复后 rng.state 一致")
	assert_equal(eng_json.state.rng.state, orig_rng_state, ".json 恢复后 rng.state 一致")

	# 验证修饰器、旋转、动态 CardDefinition、run_config 字段无损
	var json_rot_card: CardInstance = eng_json.state.get_card(rotated_card_id)
	assert_not_null(json_rot_card, ".json 恢复后旋转卡牌必须存在")
	assert_true(json_rot_card.is_rotated, ".json 恢复后 is_rotated 必须仍为 true")
	assert_not_null(json_rot_card.definition, ".json 恢复后动态/常规 CardDefinition 不可为空")

	var json_mod_card: CardInstance = eng_json.state.get_card(modified_card_id)
	assert_equal(json_mod_card.modifiers.size(), 1, ".json 恢复后 modifiers 数量必须为 1")
	assert_equal(json_mod_card.modifiers[0].modifier_id, &"QA_BOOST", "modifier_id 必须一致")
	assert_equal(json_mod_card.modifiers[0].int_param, 2, "modifier.int_param 必须一致")
	assert_equal(json_mod_card.modifiers[0].turns_remaining, 3, "modifier.turns_remaining 必须一致")
	assert_equal(eng_json.state.run_config.difficulty, StageRunConfig.Difficulty.VETERAN, ".json 恢复后 run_config.difficulty 一致")
	assert_true(eng_json.state.run_config.randomize_eternals, ".json 恢复后 run_config.randomize_eternals 一致")
	assert_true(eng_json.state.used_recipes.has(&"RECIPE_1"), ".json 恢复后 used_recipes 一致")
	if target_et_key != null:
		assert_equal(eng_json.state.eternals[target_et_key].status, EternalState.Status.PURIFIED, ".json 恢复后永恒者 PURIFIED 状态一致")
		assert_equal(eng_json.state.eternals[target_et_key].shrine_slot, 0, ".json 恢复后永恒者 shrine_slot 一致")

	# 3.6 CACHE_MODE_IGNORE 校验：同路径覆盖写入不同 turn_count，再读必须拿到新值而非旧缓存
	var cache_path := "user://qa_109_cache_test.tres"
	save_obj.save_to_file(cache_path)
	var load_a := SaveData.load_from_file(cache_path)
	assert_true(load_a["ok"], "首次加载 cache_test.tres 应成功")
	var modified_save := SaveData.from_dict(save_obj.to_dict())
	modified_save.saved_at_unix = save_obj.saved_at_unix + 777
	modified_save.campaign_data["cache_marker"] = "NEW_VALUE"
	modified_save.save_to_file(cache_path)
	var load_b := SaveData.load_from_file(cache_path)
	assert_true(load_b["ok"], "覆盖后二次加载 cache_test.tres 应成功")
	var loaded_b_save: SaveData = load_b["save_data"]
	assert_equal(loaded_b_save.campaign_data.get("cache_marker", ""), "NEW_VALUE", "CACHE_MODE_IGNORE 必须防止读到旧资源缓存")

# ---------------------------------------------------------------------------
# 4. AC-2: 2人合作模式 + 逻辑挂起态 (AWAITING_REVIVAL_CHOICE) 中盘存读档
# ---------------------------------------------------------------------------
func _test_ac2_coop_2p_veteran_and_pending_phase_roundtrip() -> void:
	print("  >>> 子测试 4: AC-2 2人合作模式 (7张牌库/VETERAN/随机永恒者) 与逻辑挂起态中盘存读档")

	var cfg := StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.VETERAN)
	cfg.randomize_eternals = true
	var engine := GameEngine.new()
	engine.initialize_stage_a(cfg, 42424242424242)

	assert_equal(engine.state.players.size(), 2, "2人局席位数应为 2")
	assert_equal(engine.state.run_config.starting_deck_size, 7, "2人局起始牌库深度应为 7")
	assert_true(engine.state.run_config.has_r_cards_pool, "VETERAN 难度应包含 R 牌池")

	# 执行两步合法出牌
	_execute_one_safe_play(engine)
	_execute_one_safe_play(engine)

	var save_coop := engine.export_save_data()
	assert_not_null(save_coop, "2人局中盘存档应成功")
	assert_equal(save_coop.save_to_file("user://qa_109_coop.json"), OK, "2人局 .json 保存应成功")
	var loaded_coop := SaveData.load_from_file("user://qa_109_coop.json")
	assert_true(loaded_coop["ok"], "2人局 .json 加载应成功")
	var eng_coop_restored := GameEngine.new()
	var r_coop := eng_coop_restored.restore_from_save_data(loaded_coop["save_data"])
	assert_true(r_coop.is_valid, "2人局恢复应成功: %s" % r_coop.error_message)
	assert_equal(eng_coop_restored.state.compute_state_hash(), engine.state.compute_state_hash(), "2人局恢复哈希 100% 一致")
	assert_equal(eng_coop_restored.state.run_config.starting_deck_size, 7, "2人局 starting_deck_size 保持 7")
	assert_true(eng_coop_restored.state.run_config.randomize_eternals, "2人局 randomize_eternals 保持 true")

	# 4.2 真实构造并触发 Phase.AWAITING_REVIVAL_CHOICE 挂起态
	var eng_pend := GameEngine.new()
	eng_pend.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE), 135792468)
	# 将第 0 行前 capacity-1 个槽填满符合规则的卡牌，留最后一个槽通过合法 PlayCardCommand 触发清行复苏选择
	var row0_slots: int = eng_pend.state.field.get_row_capacity(0)
	var seat_id: int = eng_pend.state.current_seat_id
	var p_hand: Array[int] = eng_pend.state.get_player(seat_id).hand
	assert_true(p_hand.size() > 0, "当前玩家应有手牌")

	# 为行 0 槽 0..row0_slots-2 准备合法递增牌，并给当前手牌放一张 R 牌打入最后一个槽确保 100% 合法清行
	for s_idx in range(row0_slots - 1):
		var num_def := CardDefinition.new()
		num_def.card_id = StringName("QA_FILL_%d" % s_idx)
		num_def.card_type = CardDefinition.CardType.NUMBER
		num_def.number_value = s_idx + 1
		num_def.primary_color = CardDefinition.CardColor.RED
		var f_inst := eng_pend.state.create_card_instance(num_def, -1)
		CardZones.move_card(eng_pend.state, f_inst.instance_id, CardInstance.Zone.FIELD, ZoneMoveArgs.for_field(0, s_idx))

	var rare_def := CardDefinition.new()
	rare_def.card_id = &"RARE_WILD_DEER_QA"
	rare_def.card_type = CardDefinition.CardType.RARE
	rare_def.rarity = CardDefinition.Rarity.RARE
	rare_def.display_name = "QA神鹿"
	var rare_inst := eng_pend.state.create_card_instance(rare_def, seat_id)
	CardZones.move_card(eng_pend.state, rare_inst.instance_id, CardInstance.Zone.PLAYER_HAND, ZoneMoveArgs.for_hand(seat_id))

	var finish_row_cmd := PlayCardCommand.new(seat_id, rare_inst.instance_id, PlayCardCommand.DestinationType.FIELD, 0, row0_slots - 1)
	var exec_row_res := eng_pend.execute_command(finish_row_cmd)
	assert_true(exec_row_res.is_valid, "打入第0行末槽触发清行应合法: %s" % exec_row_res.error_message)

	if eng_pend.state.phase == GameState.Phase.AWAITING_REVIVAL_CHOICE:
		var pend_hash: String = eng_pend.state.compute_state_hash()
		var pend_save := eng_pend.export_save_data()
		assert_not_null(pend_save, "逻辑挂起态 AWAITING_REVIVAL_CHOICE 允许正常导出存档")
		assert_equal(pend_save.save_to_file("user://qa_109_pending.tres"), OK, "挂起态 .tres 保存应成功")
		assert_equal(pend_save.save_to_file("user://qa_109_pending.json"), OK, "挂起态 .json 保存应成功")

		var loaded_pend := SaveData.load_from_file("user://qa_109_pending.json")
		assert_true(loaded_pend["ok"], "挂起态 .json 加载应成功")
		var eng_pend_2 := GameEngine.new()
		var res_pend_2 := eng_pend_2.restore_from_save_data(loaded_pend["save_data"])
		assert_true(res_pend_2.is_valid, "挂起态恢复必须成功: %s" % res_pend_2.error_message)
		assert_equal(eng_pend_2.state.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "恢复后必须保持 AWAITING_REVIVAL_CHOICE")
		assert_equal(eng_pend_2.state.pending_revival_row, eng_pend.state.pending_revival_row, "pending_revival_row 必须保留")
		assert_equal(eng_pend_2.state.pending_revival_candidates, eng_pend.state.pending_revival_candidates, "pending_revival_candidates 必须保留")
		assert_equal(eng_pend_2.state.compute_state_hash(), pend_hash, "挂起态恢复哈希 100% 一致")

		# 恢复后在两个引擎上同步选择同一候选永恒者，验证恢复后可无缝解除挂起
		if not eng_pend.state.pending_revival_candidates.is_empty():
			var chosen_et: StringName = eng_pend.state.pending_revival_candidates[0]
			var rev_cmd1 := ChooseRevivalEternalCommand.new(eng_pend.state.pending_revival_row, chosen_et, eng_pend.state.pending_revival_seat)
			var rev_cmd2 := ChooseRevivalEternalCommand.new(eng_pend_2.state.pending_revival_row, chosen_et, eng_pend_2.state.pending_revival_seat)
			assert_true(eng_pend.execute_command(rev_cmd1).is_valid, "原引擎选择复苏永恒者应成功")
			assert_true(eng_pend_2.execute_command(rev_cmd2).is_valid, "读档引擎选择复苏永恒者应成功")
			assert_equal(eng_pend_2.state.compute_state_hash(), eng_pend.state.compute_state_hash(), "解除挂起后双方状态哈希仍 100% 一致")
	else:
		assert_true(false, "前置构局未能触发 AWAITING_REVIVAL_CHOICE (当前 phase=%d)" % eng_pend.state.phase)

# ---------------------------------------------------------------------------
# 5. AC-3: AWAITING_PRESENTATION 存盘拦截与同步完成后正常导出
# ---------------------------------------------------------------------------
func _test_ac3_awaiting_presentation_save_guard_and_post_sync_save() -> void:
	print("  >>> 子测试 5: AC-3 AWAITING_PRESENTATION 存盘保护防呆与同步后落盘")

	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	var captured_sync_ids: Array[int] = []
	engine.events.presentation_sync_requested.connect(func(sync_id: int, _ctx: Dictionary) -> void:
		captured_sync_ids.append(sync_id)
	)
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE), 99887766)

	var pre_turn: int = engine.state.turn_count
	var play_ok: bool = _execute_one_safe_play(engine)
	assert_true(play_ok, "AC-3 前置出牌应成功")
	assert_equal(engine.state.phase, GameState.Phase.AWAITING_PRESENTATION, "开启同步后出牌应进入 AWAITING_PRESENTATION")
	assert_true(engine.is_awaiting_presentation(), "is_awaiting_presentation() 应返回 true")
	assert_true(captured_sync_ids.size() >= 1, "应发射 presentation_sync_requested 获取 sync_id")

	# 5.1 在 AWAITING_PRESENTATION 期间严禁导出存档或快照
	var blocked_save: SaveData = engine.export_save_data()
	assert_equal(blocked_save, null, "AC-3: AWAITING_PRESENTATION 期间 export_save_data() 必须拦截返回 null")
	var blocked_snap: MatchSnapshot = engine.state.to_save()
	assert_equal(blocked_snap, null, "AC-3: AWAITING_PRESENTATION 期间 state.to_save() 必须拦截返回 null")

	# 5.2 确认悬而未决期间 ReplayLog 尚未提前追加该步记录
	var mid_log: ReplayLog = engine.get_replay_log()
	assert_equal(mid_log.actions.size(), 0, "AC-3: AWAITING_PRESENTATION 未同步完成前不得提前写入 ReplayLog")

	# 5.3 逆向测试：伪造一个 phase=AWAITING_PRESENTATION 的 MatchSnapshot 喂给 from_save，必须拦截
	var fake_snap := MatchSnapshot.new()
	fake_snap.phase = GameState.Phase.AWAITING_PRESENTATION
	var fake_state := GameState.new()
	var fake_res := fake_state.from_save(fake_snap)
	assert_false(fake_res.is_valid, "AC-3: 强行恢复 AWAITING_PRESENTATION 快照必须被拦截")
	assert_equal(fake_res.error_code, &"ERR_AWAITING_PRESENTATION", "AC-3: 错误码应为 ERR_AWAITING_PRESENTATION")

	# 5.4 逆向测试：传入过期/错误的 sync_id 必须返回 false 且不推进状态
	assert_false(engine.complete_presentation_sync(99999999), "AC-3: 错误 sync_id 必须被幂等忽略返回 false")
	assert_equal(engine.state.phase, GameState.Phase.AWAITING_PRESENTATION, "错误 sync_id 后仍应保持 AWAITING_PRESENTATION")

	# 5.5 提交正确 sync_id 后：后置补牌、回合推进、ReplayLog 提交且允许正常存读档
	var sync_id: int = captured_sync_ids[-1]
	assert_true(engine.complete_presentation_sync(sync_id), "AC-3: 正确 sync_id 应完成表现同步")
	assert_not_equal(engine.state.phase, GameState.Phase.AWAITING_PRESENTATION, "同步完成后应脱离 AWAITING_PRESENTATION")
	assert_equal(engine.state.turn_count, pre_turn + 1, "同步完成后 turn_count 应推进至下一回合")
	assert_equal(engine.get_replay_log().actions.size(), 1, "同步完成后 ReplayLog 应正式提交第 1 步动作")

	var valid_save := engine.export_save_data()
	assert_not_null(valid_save, "AC-3: 同步完成后 export_save_data() 必须正常导出")
	assert_equal(valid_save.save_to_file("user://qa_109_sync_after.json"), OK, "同步后保存 .json 应成功")

	var loaded := SaveData.load_from_file("user://qa_109_sync_after.json")
	assert_true(loaded["ok"], "同步后读取 .json 应成功")
	var eng_restored := GameEngine.new()
	var res_restored := eng_restored.restore_from_save_data(loaded["save_data"])
	assert_true(res_restored.is_valid, "同步后恢复应成功")
	assert_equal(eng_restored.state.compute_state_hash(), engine.state.compute_state_hash(), "AC-3: 同步后存读档状态哈希 100% 一致")
	assert_equal(eng_restored.state.turn_count, pre_turn + 1, "读档后 turn_count 应保持推进后回合")

# ---------------------------------------------------------------------------
# 6. AC-4 & AC-5: 同种子同指令序列确定性回放、逐动作/逐回合/seek/takeover 与断点续局
# ---------------------------------------------------------------------------
func _test_ac4_ac5_golden_replay_step_seek_takeover_and_resume() -> void:
	print("  >>> 子测试 6: AC-4 & AC-5 Golden Replay、逐动作/逐回合/跳转/接管与断点续局等价性")

	var fixed_seed: int = 687194767361234567
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD)

	# 6.1 跑一局真实对局（使用独立黑盒贪心策略，尽量走完至少 15 步或到终局）
	var engine_a := GameEngine.new()
	engine_a.initialize_stage_a(cfg, fixed_seed)

	var recorded_commands: Array[GameCommand] = []
	var step_hashes: Array[String] = []
	var max_steps: int = 24
	var split_step: int = 6
	var saved_at_split: SaveData = null
	var hash_at_split: String = ""

	for step_i in range(max_steps):
		if engine_a.state.is_game_over:
			break
		var chosen_cmd: GameCommand = _pick_deterministic_legal_command(engine_a)
		if chosen_cmd == null:
			break
		var res := engine_a.execute_command(chosen_cmd)
		assert_true(res.is_valid, "对局 A 第 %d 步合法命令执行失败: %s" % [step_i, res.error_message])
		recorded_commands.append(chosen_cmd)
		var h: String = engine_a.state.compute_state_hash()
		step_hashes.append(h)

		if step_i + 1 == split_step:
			saved_at_split = engine_a.export_save_data()
			hash_at_split = h

	assert_true(recorded_commands.size() >= 10, "对局 A 应至少稳定运行 10 步动作 (实际: %d)" % recorded_commands.size())
	assert_not_null(saved_at_split, "分叉点第 %d 步存档不应为 null" % split_step)

	var full_log: ReplayLog = engine_a.get_replay_log()
	assert_not_null(full_log, "应产出 ReplayLog")
	assert_equal(full_log.actions.size(), recorded_commands.size(), "ReplayLog 动作数必须等于成功执行步数")
	var final_hash_a: String = engine_a.state.compute_state_hash()

	# 6.2 AC-4: 一键全量重放 ReplayRunner.replay_all(log, true)
	var replay_res := ReplayRunner.replay_all(full_log, true)
	assert_true(replay_res["ok"], "AC-4: ReplayRunner.replay_all 必须零分歧通过: %s" % replay_res.get("message", ""))
	assert_equal(replay_res["steps_executed"], full_log.actions.size(), "AC-4: 执行步数必须等于总步数")
	assert_equal(replay_res["diverged_step_index"], -1, "AC-4: diverged_step_index 必须为 -1")
	assert_equal(replay_res["final_state_hash"], final_hash_a, "AC-4: 重放终局哈希必须与原局完全相等")
	assert_equal(replay_res["is_victory"], engine_a.state.is_victory, "AC-4: is_victory 一致")
	assert_equal(replay_res["turn_count"], engine_a.state.turn_count, "AC-4: turn_count 一致")
	assert_equal(replay_res["stars_collected"], engine_a.state.resources.star_count, "AC-4: star_count 一致")

	# 6.3 AC-4: 逐动作 step_next() 精确比对每一步哈希
	var runner_step := ReplayRunner.new()
	assert_true(runner_step.load_replay(full_log).is_valid, "load_replay 应成功")
	for idx in range(step_hashes.size()):
		var sr := runner_step.step_next(true)
		assert_true(sr["ok"], "step_next(%d) 必须成功: %s" % [idx, sr.get("message", "")])
		assert_equal(sr["state_hash"], step_hashes[idx], "step_next(%d) 状态哈希必须与原局逐步一致" % idx)
	var over_sr := runner_step.step_next(true)
	assert_true(over_sr["ok"] and over_sr["finished"], "动作耗尽后再调 step_next 应返回 ok=true, finished=true")

	# 6.4 AC-4: 逐回合 step_turn() 与 seek_to_turn() / seek_to_step()
	var runner_turn := ReplayRunner.new()
	runner_turn.load_replay(full_log)
	var prev_turn: int = runner_turn.engine.state.turn_count
	var turn_Guard: int = 0
	while turn_Guard < 50:
		turn_Guard += 1
		var tr := runner_turn.step_turn(true)
		assert_true(tr["ok"], "step_turn 第 %d 次调用应成功: %s" % [turn_Guard, tr.get("message", "")])
		if tr["finished"]:
			break
		assert_true(tr["turn_count"] >= prev_turn, "step_turn 后回合数单调不减")
		prev_turn = tr["turn_count"]
	assert_equal(runner_turn.engine.state.compute_state_hash(), final_hash_a, "step_turn 走完全程哈希应等于原局终局哈希")

	# seek_to_step(split_step) 校验
	var runner_seek := ReplayRunner.new()
	runner_seek.load_replay(full_log)
	var seek_res := runner_seek.seek_to_step(split_step, true)
	assert_true(seek_res["ok"], "seek_to_step(%d) 应成功" % split_step)
	assert_equal(seek_res["state_hash"], hash_at_split, "seek_to_step(%d) 哈希应精确等于原局第 %d 步哈希" % [split_step, split_step])

	# seek_to_turn(3) 校验
	var target_turn: int = mini(3, engine_a.state.turn_count)
	var seek_turn_res := runner_seek.seek_to_turn(target_turn, true)
	assert_true(seek_turn_res["ok"], "seek_to_turn(%d) 应成功" % target_turn)
	assert_true(runner_seek.engine.state.turn_count >= target_turn or seek_turn_res["finished"], "seek_to_turn 应到达目标回合或终局")

	# 6.5 take_over_engine() 接管测试：在 split_step 接管后跑完剩余相同命令，确认状态哈希一致
	var runner_take := ReplayRunner.new()
	runner_take.load_replay(full_log)
	runner_take.seek_to_step(split_step, true)
	var taken_engine: GameEngine = runner_take.take_over_engine()
	assert_not_null(taken_engine, "take_over_engine() 不应返回 null")
	assert_true(taken_engine.replay_recording_enabled, "接管后引擎应自动开启 replay_recording_enabled")
	for k in range(split_step, recorded_commands.size()):
		var cmd_copy := ReplayActionRecord.from_command(recorded_commands[k], k, 1).to_command()
		var take_exec := taken_engine.execute_command(cmd_copy)
		assert_true(take_exec.is_valid, "接管引擎续跑第 %d 步应合法" % k)
	assert_equal(taken_engine.state.compute_state_hash(), final_hash_a, "take_over_engine 接管跑完后续步骤应与原局 100% 一致")
	var taken_replay_check := ReplayRunner.replay_all(taken_engine.get_replay_log(), true)
	assert_true(taken_replay_check["ok"], "接管后导出的合并 ReplayLog 必须也能 100% 从头无分歧回放")

	# 6.6 AC-5: 断点续局等价性（独立新引擎 B 通过 .tres 落盘再加载，续打剩余命令）
	assert_equal(saved_at_split.save_to_file("user://qa_109_resume_b.tres"), OK, "AC-5 保存分叉点存档应成功")
	var loaded_b := SaveData.load_from_file("user://qa_109_resume_b.tres")
	assert_true(loaded_b["ok"], "AC-5 读取分叉点存档应成功")
	var engine_b := GameEngine.new()
	var res_b := engine_b.restore_from_save_data(loaded_b["save_data"])
	assert_true(res_b.is_valid, "AC-5 独立引擎 B 恢复应成功")
	assert_equal(engine_b.state.compute_state_hash(), hash_at_split, "AC-5 恢复点哈希应与原局一致")

	for k in range(split_step, recorded_commands.size()):
		var cmd_b := ReplayActionRecord.from_command(recorded_commands[k], k, 1).to_command()
		var exec_b := engine_b.execute_command(cmd_b)
		assert_true(exec_b.is_valid, "AC-5 引擎 B 续打第 %d 步应合法" % k)

	assert_equal(engine_b.state.compute_state_hash(), final_hash_a, "AC-5: 引擎 B 续打终局哈希必须与引擎 A 100% 一致")
	var merged_log_b := engine_b.get_replay_log()
	var golden_b := ReplayRunner.replay_all(merged_log_b, true)
	assert_true(golden_b["ok"], "AC-5: 引擎 B 合并后的完整 ReplayLog 必须从第 0 步无分歧重放至同一终局")
	assert_equal(golden_b["final_state_hash"], final_hash_a, "AC-5: 合并 ReplayLog 重放终局哈希一致")

# ---------------------------------------------------------------------------
# 7. 逆向打压：ReplayRunner 分歧检测 + 引擎非法命令拒绝入日志
# ---------------------------------------------------------------------------
func _test_ac4_replay_divergence_and_invalid_cmd_rejection() -> void:
	print("  >>> 子测试 7: 逆向打压 - ReplayRunner 分歧拦截与非法命令不入日志")

	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE), 777666555)
	assert_true(_execute_one_safe_play(engine), "前置: 应执行 1 步合法动作")
	assert_true(_execute_one_safe_play(engine), "前置: 应执行第 2 步合法动作")

	# 提交一个必然失败的非法命令（例如非法槽位 -999、无主卡 ID 999999）
	var bad_cmd := PlayCardCommand.new(engine.state.current_seat_id, 999999, PlayCardCommand.DestinationType.FIELD, 99, 99)
	var bad_res := engine.execute_command(bad_cmd)
	assert_false(bad_res.is_valid, "非法命令必须被引擎拒绝")
	var log_ok: ReplayLog = engine.get_replay_log()
	assert_equal(log_ok.actions.size(), 2, "被拒绝的非法命令绝不能写入 _replay_log (仍应为 2 步)")

	# 7.1 篡改 rng_state_before_hex -> 报 ERR_RNG_DIVERGENCE
	var log_bad_rng := log_ok.duplicate_log()
	log_bad_rng.actions[0].rng_state_before_hex = "deadbeefcafebabe"
	var res_bad_rng := ReplayRunner.replay_all(log_bad_rng, true)
	assert_false(res_bad_rng["ok"], "篡改 rng_state_before_hex 必须拦截失败")
	assert_equal(res_bad_rng["error_code"], &"ERR_RNG_DIVERGENCE", "错误码应为 ERR_RNG_DIVERGENCE")
	assert_equal(res_bad_rng["diverged_step_index"], 0, "分歧步索引应为 0")

	# 7.2 篡改 post_state_hash -> 报 ERR_STATE_HASH_DIVERGENCE
	var log_bad_hash := log_ok.duplicate_log()
	log_bad_hash.actions[1].post_state_hash = "0000000000000000000000000000000000000000000000000000000000000000"
	var res_bad_hash := ReplayRunner.replay_all(log_bad_hash, true)
	assert_false(res_bad_hash["ok"], "篡改 post_state_hash 必须拦截失败")
	assert_equal(res_bad_hash["error_code"], &"ERR_STATE_HASH_DIVERGENCE", "错误码应为 ERR_STATE_HASH_DIVERGENCE")
	assert_equal(res_bad_hash["diverged_step_index"], 1, "分歧步索引应为 1")

	# 7.3 篡改命令负载为非法参数 -> 报 ERR_REPLAY_COMMAND_REJECTED
	var log_bad_cmd := log_ok.duplicate_log()
	log_bad_cmd.actions[0].command_payload["card_instance_id"] = 999999
	var res_bad_cmd := ReplayRunner.replay_all(log_bad_cmd, true)
	assert_false(res_bad_cmd["ok"], "篡改命令卡牌 ID 必须被拒绝")
	assert_equal(res_bad_cmd["error_code"], &"ERR_REPLAY_COMMAND_REJECTED", "错误码应为 ERR_REPLAY_COMMAND_REJECTED")

# ---------------------------------------------------------------------------
# 8. AC-6: Schema 版本迁移 (v0/v1 -> v2) 与未来高版本/损坏文件拦截
# ---------------------------------------------------------------------------
func _test_ac6_schema_migration_future_guard_and_corruption() -> void:
	print("  >>> 子测试 8: AC-6 Schema 版本迁移 (v0/v1 -> v2) 与高版本/损坏拦截")

	# 8.1 v0 旧 SceneRouter 战役字典迁移 (.json 落盘测试)
	var v0_campaign: Dictionary = {
		"unlocked_stages": ["STAGE_A_NATURE_STAR", "STAGE_B_DESERT"],
		"stage_records": {
			"STAGE_A_NATURE_STAR": {"cleared": true, "best_stars": 5}
		}
	}
	var f_v0c := FileAccess.open("user://qa_109_v0_campaign.json", FileAccess.WRITE)
	f_v0c.store_string(JSON.stringify(v0_campaign))
	f_v0c.close()

	var load_v0c := SaveData.load_from_file("user://qa_109_v0_campaign.json")
	assert_true(load_v0c["ok"], "AC-6: v0 战役字典文件加载迁移应成功: %s" % load_v0c.get("message", ""))
	assert_equal(load_v0c["migrated_from_version"], 0, "migrated_from_version 应为 0")
	var sd_v0c: SaveData = load_v0c["save_data"]
	assert_equal(sd_v0c.schema_version, 2, "迁移后 schema_version 应为 2")
	assert_equal(sd_v0c.save_kind, SaveData.SaveKind.CAMPAIGN_ONLY, "v0 战役档案 save_kind 应为 CAMPAIGN_ONLY")
	assert_true(sd_v0c.campaign_data.has("unlocked_stages"), "迁移后 campaign_data 应完整保留 unlocked_stages")

	# 8.2 v0 裸 GameState.serialize() 字典迁移并恢复对局
	var eng_base := GameEngine.new()
	eng_base.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE), 11223344)
	_execute_one_safe_play(eng_base)
	var v0_raw_state: Dictionary = eng_base.state.serialize()
	# 移除新字段以模拟早期无 schema_version 的裸状态字典
	v0_raw_state.erase("schema_version")
	v0_raw_state.erase("rng_seed_hex")
	v0_raw_state.erase("rng_state_hex")
	v0_raw_state.erase("run_config")
	var f_v0s := FileAccess.open("user://qa_109_v0_raw_state.json", FileAccess.WRITE)
	f_v0s.store_string(JSON.stringify(v0_raw_state))
	f_v0s.close()

	var load_v0s := SaveData.load_from_file("user://qa_109_v0_raw_state.json")
	assert_true(load_v0s["ok"], "AC-6: v0 裸 GameState 快照迁移应成功: %s" % load_v0s.get("message", ""))
	assert_equal(load_v0s["migrated_from_version"], 0, "裸快照 migrated_from_version 应为 0")
	var eng_from_v0 := GameEngine.new()
	var res_from_v0 := eng_from_v0.restore_from_save_data(load_v0s["save_data"])
	assert_true(res_from_v0.is_valid, "AC-6: 迁移后的 v0 裸状态必须能成功重建 GameEngine: %s" % res_from_v0.error_message)
	assert_true(eng_from_v0.state.verify_state_invariants()["is_valid"], "迁移重建后唯一容器不变量必须成立")

	# 8.3 v1 扁平 SaveData 格式迁移（缺少 is_rotated / modifiers / definition_data / rng_state_hex）
	var v1_flat: Dictionary = {
		"schema_version": 1,
		"stage_id": "STAGE_A_NATURE_STAR",
		"game_mode": eng_base.state.game_mode,
		"turn_count": eng_base.state.turn_count,
		"current_seat_id": eng_base.state.current_seat_id,
		"rng_seed": 11223344,
		"rng_state": 987654321,
		"players_data": v0_raw_state["players"],
		"field_data": v0_raw_state["field"],
		"resources_data": v0_raw_state["resources"],
		"eternals_data": v0_raw_state["eternals"],
		"revival_shrine": v0_raw_state["revival_shrine"],
		"row_eternal_stacks": v0_raw_state["row_eternal_stacks"],
		"used_recipes": v0_raw_state["used_recipes"],
		"river_cards": v0_raw_state["river_cards"],
		"vortex_cards": v0_raw_state["vortex_cards"],
		"river_rare_deck": v0_raw_state["river_rare_deck"],
		"stage_a_abilities_played": v0_raw_state["stage_a_abilities_played"],
		"next_instance_id": v0_raw_state["next_instance_id"],
		"card_instances_data": []
	}
	# 构造缺失 is_rotated / modifiers / definition_data 的旧卡牌条目
	for c_dict in v0_raw_state["card_instances"]:
		var legacy_card: Dictionary = {
			"instance_id": c_dict["instance_id"],
			"card_id": c_dict["card_id"],
			"owner_seat_id": c_dict["owner_seat_id"],
			"current_zone": c_dict["current_zone"],
			"slot_coord_x": c_dict["slot_coord_x"],
			"slot_coord_y": c_dict["slot_coord_y"],
			"is_face_down": c_dict["is_face_down"]
		}
		v1_flat["card_instances_data"].append(legacy_card)

	var f_v1 := FileAccess.open("user://qa_109_v1_flat.json", FileAccess.WRITE)
	f_v1.store_string(JSON.stringify(v1_flat))
	f_v1.close()

	var load_v1 := SaveData.load_from_file("user://qa_109_v1_flat.json")
	assert_true(load_v1["ok"], "AC-6: v1 扁平存档迁移应成功: %s" % load_v1.get("message", ""))
	assert_equal(load_v1["migrated_from_version"], 1, "v1 存档 migrated_from_version 应为 1")
	var sd_v1: SaveData = load_v1["save_data"]
	assert_equal(sd_v1.schema_version, 2, "v1 迁移后应为 v2")
	assert_not_null(sd_v1.match_snapshot, "v1 迁移后必须生成 MatchSnapshot")
	assert_true(MatchSnapshot.is_valid_hex64(sd_v1.rng_state_hex), "v1 迁移后应自动补齐 16 位 rng_state_hex")
	var eng_from_v1 := GameEngine.new()
	var res_from_v1 := eng_from_v1.restore_from_save_data(sd_v1)
	assert_true(res_from_v1.is_valid, "AC-6: v1 迁移后恢复 GameEngine 必须成功: %s" % res_from_v1.error_message)
	assert_true(eng_from_v1.state.card_instances.size() > 0, "v1 迁移后必须按 card_id 自动补齐 definition_data 并重建卡牌实例")

	# 8.4 未来版本 schema_version = 999 硬拦截（.json 与 .tres 且不覆盖磁盘原文件）
	var future_json_path := "user://qa_109_future_999.json"
	var future_payload: String = JSON.stringify({"schema_version": 999, "custom_future_field": "preserve_me"})
	var f_fut := FileAccess.open(future_json_path, FileAccess.WRITE)
	f_fut.store_string(future_payload)
	f_fut.close()

	var load_fut_json := SaveData.load_from_file(future_json_path)
	assert_false(load_fut_json["ok"], "AC-6: schema_version=999 .json 必须被拒绝加载")
	assert_equal(load_fut_json["error_code"], &"ERR_FUTURE_SCHEMA_VERSION", "AC-6: 错误码必须为 ERR_FUTURE_SCHEMA_VERSION")

	# 确认磁盘文件未被修改或删除
	assert_true(FileAccess.file_exists(future_json_path), "高版本拦截后磁盘文件必须保留")
	var f_fut_read := FileAccess.open(future_json_path, FileAccess.READ)
	assert_equal(f_fut_read.get_as_text(), future_payload, "高版本拦截后磁盘文件原始内容严禁被覆盖")
	f_fut_read.close()

	# .tres 未来版本测试
	var future_tres := SaveData.new()
	future_tres.schema_version = 999
	future_tres.save_to_file("user://qa_109_future_999.tres")
	var load_fut_tres := SaveData.load_from_file("user://qa_109_future_999.tres")
	assert_false(load_fut_tres["ok"], "AC-6: schema_version=999 .tres 必须被拒绝加载")
	assert_equal(load_fut_tres["error_code"], &"ERR_FUTURE_SCHEMA_VERSION", ".tres 高版本错误码必须为 ERR_FUTURE_SCHEMA_VERSION")

	# 8.5 损坏输入与不变量违反拦截
	var corrupt_path := "user://qa_109_corrupted_truncated.json"
	var f_cor := FileAccess.open(corrupt_path, FileAccess.WRITE)
	f_cor.store_string("{\"schema_version\": 2, \"match_snapshot\": { \"broken_truncated")
	f_cor.close()
	var load_cor := SaveData.load_from_file(corrupt_path)
	assert_false(load_cor["ok"], "AC-6: 截断损坏 JSON 必须安全拦截")
	assert_equal(load_cor["error_code"], &"ERR_CORRUPTED_SAVE_DATA", "截断 JSON 错误码应为 ERR_CORRUPTED_SAVE_DATA")

	var missing_res := SaveData.load_from_file("user://qa_109_does_not_exist.json")
	assert_false(missing_res["ok"], "不存在文件应返回失败")
	assert_equal(missing_res["error_code"], &"ERR_FILE_NOT_FOUND", "不存在文件错误码应为 ERR_FILE_NOT_FOUND")

	var neg_mig := SaveSchemaMigrator.migrate_dict_to_latest({"schema_version": -3})
	assert_false(neg_mig["ok"], "负版本号必须被拦截")
	assert_equal(neg_mig["error_code"], &"ERR_CORRUPTED_SAVE_DATA", "负版本号错误码应为 ERR_CORRUPTED_SAVE_DATA")

	# 篡改 state_checksum 校验拦截
	var tampered_save := eng_base.export_save_data()
	tampered_save.match_snapshot.state_checksum = "badchecksum1234567890"
	var eng_tampered := GameEngine.new()
	var res_tampered := eng_tampered.restore_from_save_data(tampered_save)
	assert_false(res_tampered.is_valid, "篡改 state_checksum 的快照必须被拦截")
	assert_equal(res_tampered.error_code, &"ERR_CHECKSUM_MISMATCH", "篡改校验和错误码应为 ERR_CHECKSUM_MISMATCH")

	# 构造违反卡牌唯一容器不变量的损坏快照（让某张卡在 hand 里又出现在 river_cards 中）
	var bad_inv_save := eng_base.export_save_data()
	var dup_card_id: int = eng_base.state.players[0].hand[0]
	bad_inv_save.match_snapshot.river_cards.append(dup_card_id)
	bad_inv_save.match_snapshot.state_checksum = "" # 绕过校验和，直击容器唯一不变量校验
	var eng_bad_inv := GameEngine.new()
	var res_bad_inv := eng_bad_inv.restore_from_save_data(bad_inv_save)
	assert_false(res_bad_inv.is_valid, "AC-6: 违反容器唯一不变量的损坏快照必须被拦截")
	assert_equal(res_bad_inv.error_code, &"ERR_STATE_INVARIANT_VIOLATION", "不变量破坏错误码应为 ERR_STATE_INVARIANT_VIOLATION")

# ---------------------------------------------------------------------------
# 辅助工具函数 (纯黑盒合法指令选择与文件清理)
# ---------------------------------------------------------------------------
func _execute_one_safe_play(engine: GameEngine) -> bool:
	var cmd := _pick_deterministic_legal_command(engine)
	if cmd == null:
		return false
	var res := engine.execute_command(cmd)
	return res.is_valid

func _pick_deterministic_legal_command(engine: GameEngine) -> GameCommand:
	var legals: Array[GameCommand] = engine.get_legal_actions()
	if legals.is_empty():
		return null

	# 1. 优先响应挂起态指令（复苏选择/营地奖励/木乃伊/幽灵）
	for cmd in legals:
		if cmd.action_type == GameCommand.ActionType.CHOOSE_REVIVAL_ETERNAL \
		or cmd.action_type == GameCommand.ActionType.PLAY_CAMP_REWARD \
		or cmd.action_type == GameCommand.ActionType.MUMMY_DRAW_STEP \
		or cmd.action_type == GameCommand.ActionType.END_GHOST_DISCUSSION:
			return cmd

	# 2. 优先合成宝石推进星数/解咒
	for cmd in legals:
		if cmd.action_type == GameCommand.ActionType.CRAFT_JEWEL:
			return cmd

	# 3. 优先打出到场域插槽（按固定确定性顺序选取）
	for cmd in legals:
		if cmd.action_type == GameCommand.ActionType.PLAY_CARD:
			var pc := cmd as PlayCardCommand
			if pc != null and pc.destination == PlayCardCommand.DestinationType.FIELD:
				return cmd

	# 4. 其次打入河流或关卡区或传牌等合法动作
	return legals[0]

func _collect_gd_files(dir_path: String, out_files: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var full_path := dir_path + "/" + entry
			if dir.current_is_dir():
				_collect_gd_files(full_path, out_files)
			elif entry.ends_with(".gd"):
				out_files.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()

func _cleanup_temp_files() -> void:
	for p in TEST_FILES:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

# ---------------------------------------------------------------------------
# 9. 全部 8 类 GameCommand 子类 ReplayActionRecord JSON 往返全覆盖
# ---------------------------------------------------------------------------
func _test_all_8_command_types_replay_record_roundtrip() -> void:
	print("  >>> 子测试 9: 全部 8 类 GameCommand 子类 ReplayActionRecord 往返无损校验")

	var play_cmd := PlayCardCommand.new(1, 42, PlayCardCommand.DestinationType.FIELD, 2, 3, &"ET_PHOENIX", true, [11, 12], &"RECIPE_2", 4)
	play_cmd.ability_target_eternal_id = &"ET_WITCH"
	play_cmd.ability_target_seat_ids.assign([0, 2])
	play_cmd.ability_params = {"extra_flag": true, "mode": "qa"}

	var craft_cmd := CraftJewelCommand.new(0, &"RECIPE_8", [5, 6, 7] as Array[int], &"ET_KRAKEN")
	craft_cmd.target_shrine_slot = 5

	var give_cmd := GiveCardCommand.new(0, 2, 18, 99)
	var insight_cmd := UseInsightCommand.new(1)
	var revival_cmd := ChooseRevivalEternalCommand.new(1, &"ET_MUMMY", 2)
	var camp_cmd := PlayCampRewardCommand.new(0, 2)
	var mummy_cmd := MummyDrawStepCommand.new(1, 2)
	var ghost_cmd := EndGhostDiscussionCommand.new(2)

	var all_cmds: Array[GameCommand] = [
		play_cmd, craft_cmd, give_cmd, insight_cmd,
		revival_cmd, camp_cmd, mummy_cmd, ghost_cmd
	]

	for i in range(all_cmds.size()):
		var rec := ReplayActionRecord.from_command(all_cmds[i], i, i + 1)
		var json_str := JSON.stringify(rec.to_dict())
		var parsed: Dictionary = JSON.parse_string(json_str)
		var rec_rt := ReplayActionRecord.from_dict(parsed)
		var rebuilt := rec_rt.to_command()
		assert_not_null(rebuilt, "第 %d 类命令重建不得为 null" % i)
		assert_equal(rebuilt.action_type, all_cmds[i].action_type, "第 %d 类命令 action_type 一致" % i)
		assert_equal(rebuilt.seat_id, all_cmds[i].seat_id, "第 %d 类命令 seat_id 一致" % i)

		match all_cmds[i].action_type:
			GameCommand.ActionType.PLAY_CARD:
				var p_out := rebuilt as PlayCardCommand
				assert_not_null(p_out, "PLAY_CARD 必须还原为 PlayCardCommand")
				assert_equal(p_out.card_instance_id, 42, "PLAY_CARD.card_instance_id 一致")
				assert_equal(p_out.field_row, 2, "PLAY_CARD.field_row 一致")
				assert_equal(p_out.field_slot, 3, "PLAY_CARD.field_slot 一致")
				assert_true(p_out.is_rotated, "PLAY_CARD.is_rotated 一致")
				assert_equal(p_out.ability_target_cards, [11, 12] as Array[int], "PLAY_CARD.ability_target_cards 一致")
				assert_equal(p_out.ability_target_seat_ids, [0, 2] as Array[int], "PLAY_CARD.ability_target_seat_ids 一致")
				assert_equal(p_out.ability_target_eternal_id, &"ET_WITCH", "PLAY_CARD.ability_target_eternal_id 一致")
			GameCommand.ActionType.CRAFT_JEWEL:
				var c_out := rebuilt as CraftJewelCommand
				assert_not_null(c_out, "CRAFT_JEWEL 必须还原为 CraftJewelCommand")
				assert_equal(c_out.recipe_id, &"RECIPE_8", "CRAFT_JEWEL.recipe_id 一致")
				assert_equal(c_out.ingredient_card_ids, [5, 6, 7] as Array[int], "CRAFT_JEWEL.ingredient_card_ids 一致")
				assert_equal(c_out.chosen_eternal_id, &"ET_KRAKEN", "CRAFT_JEWEL.chosen_eternal_id 一致")
			GameCommand.ActionType.GIVE_CARD:
				var g_out := rebuilt as GiveCardCommand
				assert_not_null(g_out, "GIVE_CARD 必须还原为 GiveCardCommand")
				assert_equal(g_out.from_seat_id, 0, "GIVE_CARD.from_seat_id 一致")
				assert_equal(g_out.to_seat_id, 2, "GIVE_CARD.to_seat_id 一致")
				assert_equal(g_out.card_instance_id, 18, "GIVE_CARD.card_instance_id 一致")
				assert_equal(g_out.extra_discard_card_id, 99, "GIVE_CARD.extra_discard_card_id 一致")
			GameCommand.ActionType.USE_INSIGHT:
				assert_true(rebuilt is UseInsightCommand, "USE_INSIGHT 必须还原为 UseInsightCommand")
			GameCommand.ActionType.CHOOSE_REVIVAL_ETERNAL:
				var r_out := rebuilt as ChooseRevivalEternalCommand
				assert_not_null(r_out, "CHOOSE_REVIVAL_ETERNAL 必须还原为 ChooseRevivalEternalCommand")
				assert_equal(r_out.row_index, 1, "CHOOSE_REVIVAL_ETERNAL.row_index 一致")
				assert_equal(r_out.chosen_et_id, &"ET_MUMMY", "CHOOSE_REVIVAL_ETERNAL.chosen_et_id 一致")
			GameCommand.ActionType.PLAY_CAMP_REWARD:
				var cp_out := rebuilt as PlayCampRewardCommand
				assert_not_null(cp_out, "PLAY_CAMP_REWARD 必须还原为 PlayCampRewardCommand")
				assert_equal(cp_out.target_row, 2, "PLAY_CAMP_REWARD.target_row 一致")
			GameCommand.ActionType.MUMMY_DRAW_STEP:
				var m_out := rebuilt as MummyDrawStepCommand
				assert_not_null(m_out, "MUMMY_DRAW_STEP 必须还原为 MummyDrawStepCommand")
				assert_equal(m_out.target_seat_id, 2, "MUMMY_DRAW_STEP.target_seat_id 一致")
			GameCommand.ActionType.END_GHOST_DISCUSSION:
				assert_true(rebuilt is EndGhostDiscussionCommand, "END_GHOST_DISCUSSION 必须还原为 EndGhostDiscussionCommand")

