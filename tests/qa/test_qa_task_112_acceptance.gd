# tests/qa/test_qa_task_112_acceptance.gd
# QA 独立黑盒验收套件：验证任务 #112 底层边界修复、双随机源隔离、哈希一致性与测试目录清理
class_name TestQATask112Acceptance
extends TestCase

const FuzzSuite = preload("res://tests/qa/test_qa_deterministic_fuzzing.gd")

func _init() -> void:
	super._init("【QA-112】底层边界无副作用、双随机源隔离与遗留清理独立验收")

func run_tests() -> void:
	_test_rule_engine_pending_phase_guards()
	_test_field_state_lake_float_deserialization_and_checksum_consistency()
	_test_dual_rng_isolation_and_bitwise_determinism()
	_test_legacy_directory_removed_and_no_dangling_assets()

func _test_rule_engine_pending_phase_guards() -> void:
	print("  >>> [QA-112-01] 验证 RuleEngine 对 AWAITING_REVIVAL_CHOICE / AWAITING_CAMP_REWARD_TARGET 强守卫及哈希零脏写")
	var eng := GameEngine.new()
	eng.set_presentation_sync_enabled(false)
	var st: GameState = eng.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD), 112001)
	var cur_seat: int = st.current_seat_id
	var hand_cid: int = st.get_player(cur_seat).hand[0]

	# 1. 构造 AWAITING_REVIVAL_CHOICE 挂起态
	st.phase = GameState.Phase.AWAITING_REVIVAL_CHOICE
	st.pending_revival_row = 0
	st.pending_revival_seat = cur_seat
	var row0_et: StringName = st.row_eternal_stacks[0][0]
	st.pending_revival_candidates = [row0_et]
	var hash_rev_before: String = st.compute_state_hash()

	var bad_river := PlayCardCommand.new(cur_seat, hand_cid, PlayCardCommand.DestinationType.RIVER)
	var res_bad1: ValidationResult = eng.execute_command(bad_river)
	assert_false(res_bad1.is_valid, "AWAITING_REVIVAL_CHOICE 下必须拦截 PlayCardCommand")
	assert_equal(res_bad1.error_code, &"ERR_AWAITING_REVIVAL_CHOICE", "错误码必须为 ERR_AWAITING_REVIVAL_CHOICE")
	assert_equal(st.compute_state_hash(), hash_rev_before, "被拒后状态哈希必须比特级不变")

	var bad_insight := UseInsightCommand.new(cur_seat)
	var res_bad2: ValidationResult = eng.execute_command(bad_insight)
	assert_false(res_bad2.is_valid, "AWAITING_REVIVAL_CHOICE 下必须拦截 UseInsightCommand")
	assert_equal(res_bad2.error_code, &"ERR_AWAITING_REVIVAL_CHOICE", "错误码必须为 ERR_AWAITING_REVIVAL_CHOICE")
	assert_equal(st.compute_state_hash(), hash_rev_before, "被拒后状态哈希必须比特级不变")

	var good_rev := ChooseRevivalEternalCommand.new(0, row0_et, cur_seat)
	var res_good_rev: ValidationResult = eng.execute_command(good_rev)
	assert_true(res_good_rev.is_valid, "合法 ChooseRevivalEternalCommand 必须放行: %s" % res_good_rev.error_message)
	assert_equal(st.phase, GameState.Phase.NORMAL, "选择复苏完成后应退回 NORMAL 阶段")

	# 2. 构造 AWAITING_CAMP_REWARD_TARGET 挂起态
	st.field.row_laps[FieldState.ROW_MOUNTAIN] = 3
	st.field.complete_and_seal_row(FieldState.ROW_MOUNTAIN)
	ActionResolver._handle_row_completed(st, FieldState.ROW_MOUNTAIN, st.current_seat_id, eng.get_events())
	assert_equal(st.phase, GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "必须进入 AWAITING_CAMP_REWARD_TARGET 挂起态")
	var hash_camp_before: String = st.compute_state_hash()

	var cur2: int = st.current_seat_id
	var cid2: int = st.get_player(cur2).hand[0]
	var bad_camp := PlayCardCommand.new(cur2, cid2, PlayCardCommand.DestinationType.RIVER)
	var res_bad_camp: ValidationResult = eng.execute_command(bad_camp)
	assert_false(res_bad_camp.is_valid, "AWAITING_CAMP_REWARD_TARGET 下必须拦截 PlayCardCommand")
	assert_equal(res_bad_camp.error_code, &"ERR_AWAITING_CAMP_REWARD_TARGET", "错误码必须为 ERR_AWAITING_CAMP_REWARD_TARGET")
	assert_equal(st.compute_state_hash(), hash_camp_before, "营地挂起态拦截后状态哈希必须比特级不变")

	var good_camp := PlayCampRewardCommand.new(cur2, FieldState.ROW_CAMP)
	var res_good_camp: ValidationResult = eng.execute_command(good_camp)
	assert_true(res_good_camp.is_valid, "合法 PlayCampRewardCommand 必须放行: %s" % res_good_camp.error_message)
	assert_equal(st.phase, GameState.Phase.NORMAL, "营地奖励落位完成后应退回 NORMAL 阶段")

func _test_field_state_lake_float_deserialization_and_checksum_consistency() -> void:
	print("  >>> [QA-112-02] 验证 FieldState.deserialize lake_states 浮点强转与 compute_state_hash/checksum 一致性")
	var eng := GameEngine.new()
	eng.set_presentation_sync_enabled(false)
	var st: GameState = eng.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.VETERAN), 112002)
	# 模拟湖泊状态被更新，并通过 JSON 往返引入浮点数 (如 1.0 / -1.0)
	st.field.lake_states[0] = {"pending": false, "last_color": 2}
	st.field.lake_states[1] = {"pending": true, "last_color": -1}

	var serialized_field: Dictionary = st.field.serialize()
	# 模拟 JSON.parse_string 将整数解析为 float
	var json_str: String = JSON.stringify(serialized_field)
	var parsed_field: Dictionary = JSON.parse_string(json_str)
	var restored_field := FieldState.new()
	restored_field.deserialize(parsed_field)
	assert_true(restored_field.lake_states[0]["last_color"] is int, "反序列化后 last_color 必须强转为 int 而非 float")
	assert_true(restored_field.lake_states[0]["pending"] is bool, "反序列化后 pending 必须强转为 bool")
	assert_equal(int(restored_field.lake_states[0]["last_color"]), 2, "last_color 值必须准确还原为 2")
	assert_equal(bool(restored_field.lake_states[0]["pending"]), false, "pending 值必须准确还原为 false")

	# 检验 GameState.compute_state_hash() 与 to_save().state_checksum 的一致性及 JSON 落盘读档恢复
	var expected_hash: String = st.compute_state_hash()
	var snap: MatchSnapshot = st.to_save()
	assert_not_null(snap, "NORMAL 状态下 to_save() 不得返回 null")
	assert_equal(snap.state_checksum, expected_hash, "to_save().state_checksum 必须与 compute_state_hash() 完全一致")

	var save_obj: SaveData = eng.export_save_data()
	var json_path := "user://qa_112_lake_roundtrip.json"
	assert_equal(save_obj.save_to_file(json_path), OK, "JSON 存档写入必须成功")
	var loaded := SaveData.load_from_file(json_path)
	assert_true(bool(loaded.get("ok", false)), "JSON 存档加载必须成功")
	var eng2 := GameEngine.new()
	eng2.set_presentation_sync_enabled(false)
	var r2: ValidationResult = eng2.restore_from_save_data(loaded["save_data"])
	assert_true(r2.is_valid, "带 lake_states 的 JSON 存档恢复必须成功: %s" % r2.error_message)
	assert_equal(eng2.state.compute_state_hash(), expected_hash, "恢复后状态哈希必须与原局 100% 比特级一致")
	if FileAccess.file_exists(json_path):
		DirAccess.remove_absolute(json_path)

func _test_dual_rng_isolation_and_bitwise_determinism() -> void:
	print("  >>> [QA-112-03] 验证双随机源严格隔离与同种子多次模糊对局比特级确定性")
	var bare_eng := GameEngine.new()
	bare_eng.set_presentation_sync_enabled(false)
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.VETERAN)
	var bare_state: GameState = bare_eng.initialize_stage_a(cfg, 9007199254740993)
	var expected_init_rng_state: int = bare_state.rng.state
	var expected_init_hash: String = bare_state.compute_state_hash()

	# 实例化模糊测试器并运行同一 64-bit 种子两次，校验结果哈希完全相等
	var fuzzer := FuzzSuite.new()
	var fc := FuzzSuite.FuzzRunConfig.new()
	fc.seed_val = 9007199254740993
	fc.run_config = cfg
	fc.max_steps = 250
	fc.verbose_trace = false

	# 确认独立初始化引擎不受 fuzz_rng 构造/随机抽取干扰
	var probe_rng := RandomNumberGenerator.new()
	probe_rng.seed = 9007199254740993 ^ FuzzSuite.FUZZ_RNG_XOR_SALT
	for _i in range(20):
		probe_rng.randf()
		probe_rng.randi_range(0, 10)
	var iso_eng := GameEngine.new()
	iso_eng.set_presentation_sync_enabled(false)
	var iso_state: GameState = iso_eng.initialize_stage_a(cfg, 9007199254740993)
	assert_equal(iso_state.rng.state, expected_init_rng_state, "独立 fuzz_rng 采样绝不可污染引擎 state.rng.state")
	assert_equal(iso_state.compute_state_hash(), expected_init_hash, "独立 fuzz_rng 采样绝不可污染初始状态哈希")

	var res_a = fuzzer._run_single_fuzz_match(fc)
	var res_b = fuzzer._run_single_fuzz_match(fc)
	assert_true(res_a.passed, "64-bit 边界种子首次模糊对局必须通过")
	assert_true(res_b.passed, "64-bit 边界种子二次模糊对局必须通过")
	assert_equal(res_a.steps_executed, res_b.steps_executed, "同种子两次运行步数必须完全一致")
	assert_equal(res_a.final_state_hash, res_b.final_state_hash, "同种子两次运行终局哈希必须比特级一致")

func _test_legacy_directory_removed_and_no_dangling_assets() -> void:
	print("  >>> [QA-112-04] 验证 tests/legacy/ 已彻底清理且核心模糊与调度脚本完整")
	assert_false(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://tests/legacy")), "tests/legacy 目录必须已被物理清理")
	assert_true(ResourceLoader.exists("res://tests/qa/test_qa_deterministic_fuzzing.gd"), "模糊测试脚本必须存在")
	assert_true(ResourceLoader.exists("res://tests/run_all_tests.gd"), "统一调度器必须存在")
