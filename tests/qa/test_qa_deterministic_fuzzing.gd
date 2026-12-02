# QA 确定性 / 不变量模糊测试引擎 (PRD #112)
# 覆盖 4 档难度 × 单人/2P/3P/4P 多人 × 随机永恒者 × 64-bit 边界种子 × 全部 4 类挂起态
# 强制每步校验 INV-01 ~ INV-08、周期负向非法命令抗性、中盘存档往返一致性、以及 INV-09 ReplayRunner 比特级回放一致性
class_name TestQADeterministicFuzzing
extends TestCase

const MAX_STEPS_DEFAULT: int = 250
const MAX_STEPS_SINGLE_SEED: int = 300
const FUZZ_RNG_XOR_SALT: int = -7046029254386353131 # 0x9E3779B97F4A7C15 的有符号 64 位精确表示

const WEIGHT_FIELD: float = 0.38
const WEIGHT_CRAFT: float = 0.24
const WEIGHT_ABILITY: float = 0.18
const WEIGHT_COOP_INSIGHT: float = 0.12
const WEIGHT_RIVER: float = 0.08

class FuzzRunConfig extends RefCounted:
	var seed_val: int = 0
	var run_config: StageRunConfig = null
	var max_steps: int = MAX_STEPS_DEFAULT
	var enable_negative_probes: bool = true
	var enable_mid_match_save_check: bool = true
	var enable_replay_verification: bool = true
	var verbose_trace: bool = false

class FuzzRunResult extends RefCounted:
	var passed: bool = true
	var seed_val: int = 0
	var steps_executed: int = 0
	var is_game_over: bool = false
	var is_victory: bool = false
	var game_over_reason: String = ""
	var final_state_hash: String = ""
	var failed_invariant_id: String = ""
	var failure_detail: String = ""
	var last_command_summary: String = ""
	var elapsed_ms: int = 0

class InvariantCheckResult extends RefCounted:
	var ok: bool = true
	var invariant_id: String = ""
	var detail: String = ""

	static func pass_check() -> InvariantCheckResult:
		return InvariantCheckResult.new()

	static func fail_check(inv_id: String, msg: String) -> InvariantCheckResult:
		var r := InvariantCheckResult.new()
		r.ok = false
		r.invariant_id = inv_id
		r.detail = msg
		return r

class InvariantAuditor extends RefCounted:
	## 校验单步/初始化状态下的全部核心不变量 INV-01 ~ INV-08
	static func check_all(
		engine: GameEngine,
		prev_turn_count: int,
		was_game_over: bool,
		legal_actions: Array[GameCommand]
	) -> InvariantCheckResult:
		var state: GameState = engine.get_state() if engine != null else null
		if state == null:
			return InvariantCheckResult.fail_check("INV-01", "GameState 为 null")

		# INV-01: 全局卡牌单容器唯一性
		var inv_dict: Dictionary = state.verify_state_invariants()
		if not bool(inv_dict.get("is_valid", false)):
			return InvariantCheckResult.fail_check("INV-01", "全局卡牌容器唯一性破坏: %s" % str(inv_dict))

		# INV-02: 全局与席位资源非负与守恒
		var res: GameResources = state.resources
		if res == null:
			return InvariantCheckResult.fail_check("INV-02", "GameResources 为 null")
		if res.available_hearts < 0 or res.spent_hearts < 0 or res.available_hearts > res.max_hearts or (res.available_hearts + res.spent_hearts) > res.max_hearts:
			return InvariantCheckResult.fail_check(
				"INV-02",
				"心心守恒异常: avail=%d, spent=%d, max=%d" % [res.available_hearts, res.spent_hearts, res.max_hearts]
			)
		if res.jewel_count < 0 or res.jewel_count > res.max_jewels:
			return InvariantCheckResult.fail_check("INV-02", "宝石越界: jewel_count=%d, max=%d" % [res.jewel_count, res.max_jewels])
		if res.star_count < 0 or res.star_count > 6:
			return InvariantCheckResult.fail_check("INV-02", "星星越界: star_count=%d" % res.star_count)
		if state.stage_id == &"STAGE_A_NATURE_STAR":
			var achieved_true: int = 0
			for b in res.stars_achieved:
				if b:
					achieved_true += 1
			if achieved_true != res.star_count:
				return InvariantCheckResult.fail_check("INV-02", "Stage A star_count(%d) 与 stars_achieved 真值数(%d) 不一致" % [res.star_count, achieved_true])
		for p in state.players:
			if p.insight_tokens < 0:
				return InvariantCheckResult.fail_check("INV-02", "席位 %d insight_tokens 为负: %d" % [p.seat_id, p.insight_tokens])

		# INV-03: 席位索引与回合单调性
		if state.current_seat_id < 0 or state.current_seat_id >= state.players.size():
			return InvariantCheckResult.fail_check("INV-03", "current_seat_id=%d 越界 [0, %d)" % [state.current_seat_id, state.players.size()])
		if state.turn_count < 1 or state.turn_count < prev_turn_count:
			return InvariantCheckResult.fail_check("INV-03", "turn_count 单调性破坏: prev=%d, curr=%d" % [prev_turn_count, state.turn_count])

		# INV-04: 场域容量、连续性与封印一致性
		var field: FieldState = state.field
		if field == null:
			return InvariantCheckResult.fail_check("INV-04", "FieldState 为 null")
		for r in range(FieldState.ROWS_COUNT):
			var cap: int = field.get_row_capacity(r)
			var laps: int = field.get_row_laps(r)
			if cap < 4 or cap > 6:
				return InvariantCheckResult.fail_check("INV-04", "行 %d 容量越界: %d" % [r, cap])
			if laps < 0 or laps > 4:
				return InvariantCheckResult.fail_check("INV-04", "行 %d 圈数越界: %d" % [r, laps])
			var seen_empty := false
			for s in range(cap):
				var cid: int = field.get_card_at(r, s)
				if cid == -1:
					seen_empty = true
				elif seen_empty:
					return InvariantCheckResult.fail_check("INV-04", "行 %d 存在中间空洞 (slot %d 非空)" % [r, s])
			if field.is_row_sealed(r):
				if laps != 4:
					return InvariantCheckResult.fail_check("INV-04", "已封印行 %d 圈数必须为 4，实际: %d" % [r, laps])
				for cmd in legal_actions:
					if cmd is PlayCardCommand:
						var pc := cmd as PlayCardCommand
						if pc.destination == PlayCardCommand.DestinationType.FIELD and pc.field_row == r:
							return InvariantCheckResult.fail_check("INV-04", "已封印行 %d 仍被生成合法落牌动作" % r)

		# INV-05: 复苏神殿与永恒者状态机一致性
		if state.revival_shrine.size() > 9:
			return InvariantCheckResult.fail_check("INV-05", "revival_shrine 超出 9 座: %d" % state.revival_shrine.size())
		var seen_shrine: Dictionary = {}
		for et_id in state.revival_shrine:
			if seen_shrine.has(et_id):
				return InvariantCheckResult.fail_check("INV-05", "revival_shrine 存在重复永恒者: %s" % String(et_id))
			seen_shrine[et_id] = true
			var et: EternalState = state.get_eternal(et_id)
			if et == null or (et.status != EternalState.Status.REVIVED and et.status != EternalState.Status.PURIFIED):
				return InvariantCheckResult.fail_check("INV-05", "神殿中永恒者 %s 状态异常: %s" % [String(et_id), str(et.status if et != null else -1)])
			if not et.exclusive_deck.is_empty():
				return InvariantCheckResult.fail_check("INV-05", "已复苏永恒者 %s exclusive_deck 未清空 (%d)" % [String(et_id), et.exclusive_deck.size()])
		for r in range(FieldState.ROWS_COUNT):
			var stack: Array = state.row_eternal_stacks[r]
			for et_id in stack:
				var et: EternalState = state.get_eternal(et_id)
				if et == null or (et.status != EternalState.Status.UNREVIVED and et.status != EternalState.Status.SLEEPING):
					return InvariantCheckResult.fail_check("INV-05", "待复苏栈行 %d 永恒者 %s 状态异常" % [r, String(et_id)])
				if et.exclusive_deck.size() != 8:
					return InvariantCheckResult.fail_check("INV-05", "待复苏永恒者 %s 专属牌数异常: %d" % [String(et_id), et.exclusive_deck.size()])

		# INV-06: 生命之河与宝石配方边界
		if not state.is_game_over and state.river_cards.size() >= 5:
			return InvariantCheckResult.fail_check("INV-06", "未终局状态下生命之河未触发满 5 清空: size=%d" % state.river_cards.size())
		if state.used_recipes.size() > 8:
			return InvariantCheckResult.fail_check("INV-06", "used_recipes 超出 8 个: %d" % state.used_recipes.size())
		var seen_recipes: Dictionary = {}
		for r_id in state.used_recipes:
			if seen_recipes.has(r_id) or not RuleEngine.ALL_RECIPES.has(r_id):
				return InvariantCheckResult.fail_check("INV-06", "used_recipes 包含非法或重复配方: %s" % String(r_id))
			seen_recipes[r_id] = true

		# INV-07: 挂起态上下文闭合性
		if state.phase == GameState.Phase.NORMAL:
			if state.pending_revival_row != -1 or not state.pending_revival_candidates.is_empty() \
				or state.pending_camp_reward_card_id != -1 or state.pending_mummy_draws_left != 0 \
				or state.pending_ghost_seat != -1:
				return InvariantCheckResult.fail_check(
					"INV-07",
					"NORMAL 态存在残留挂起上下文: rev_row=%d camp=%d mummy=%d ghost=%d" % [
						state.pending_revival_row, state.pending_camp_reward_card_id,
						state.pending_mummy_draws_left, state.pending_ghost_seat
					]
				)
		elif not state.is_game_over and state.phase != GameState.Phase.AWAITING_PRESENTATION:
			if legal_actions.is_empty():
				return InvariantCheckResult.fail_check("INV-07", "挂起态 phase=%d 合法行动集为空" % state.phase)
			for cmd in legal_actions:
				var type_ok := false
				match state.phase:
					GameState.Phase.AWAITING_REVIVAL_CHOICE:
						type_ok = (cmd is ChooseRevivalEternalCommand)
					GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
						type_ok = (cmd is PlayCampRewardCommand)
					GameState.Phase.AWAITING_MUMMY_DRAW:
						type_ok = (cmd is MummyDrawStepCommand)
					GameState.Phase.AWAITING_GHOST_DISCUSSION:
						type_ok = (cmd is EndGhostDiscussionCommand)
				if not type_ok:
					return InvariantCheckResult.fail_check("INV-07", "挂起态 phase=%d 混入非专职命令" % state.phase)

		# INV-08: 终局不可逆与合法行动非空性
		if was_game_over and not state.is_game_over:
			return InvariantCheckResult.fail_check("INV-08", "is_game_over 从 true 逆转为 false")
		if state.is_game_over:
			if state.game_over_reason.strip_edges() == "":
				return InvariantCheckResult.fail_check("INV-08", "终局缺少 game_over_reason")
			if state.is_victory and res.star_count < res.target_stars:
				return InvariantCheckResult.fail_check("INV-08", "胜利态星星不足: %d < %d" % [res.star_count, res.target_stars])

		return InvariantCheckResult.pass_check()

func _init() -> void:
	super._init("【QA 模糊测试】全模式确定性状态机与十大不变量高吞吐打压")

func run_tests() -> void:
	var cli := _parse_fuzz_cli_args()
	var single_seed_mode: bool = bool(cli["has_seed"])
	var fuzz_runs: int = int(cli["fuzz_runs"])
	var explicit_seed: int = int(cli["fuzz_seed"])

	var configs: Array[FuzzRunConfig] = []
	if single_seed_mode:
		var fc := FuzzRunConfig.new()
		fc.seed_val = explicit_seed
		fc.run_config = _build_run_config_for_index(0)
		fc.max_steps = MAX_STEPS_SINGLE_SEED
		fc.verbose_trace = true
		configs.append(fc)
	else:
		configs = _build_fuzz_matrix(fuzz_runs)

	var total_start_ms: int = Time.get_ticks_msec()
	var total_steps: int = 0
	var all_passed: bool = true

	for idx in range(configs.size()):
		var fc: FuzzRunConfig = configs[idx]
		var res: FuzzRunResult = _run_single_fuzz_match(fc)
		total_steps += res.steps_executed
		if not res.passed:
			all_passed = false
			var report: String = _format_failure_report(fc, res)
			print(report)
			assert_true(false, "模糊测试局 #%d (seed=%d) 失败 [%s]: %s" % [idx + 1, fc.seed_val, res.failed_invariant_id, res.failure_detail])
		else:
			var mode_tag: String = _describe_run_config(fc.run_config)
			assert_true(true, "模糊局 #%d [%s] seed=%d 通过 (%d 步, %dms, 终局=%s, 胜利=%s)" % [
				idx + 1, mode_tag, fc.seed_val, res.steps_executed, res.elapsed_ms, str(res.is_game_over), str(res.is_victory)
			])

	var total_elapsed_ms: int = Time.get_ticks_msec() - total_start_ms
	print("  >>> 模糊测试汇总: 共 %d 局 | 总步数 %d | 总耗时 %d ms | 全部通过=%s" % [
		configs.size(), total_steps, total_elapsed_ms, str(all_passed)
	])

	if not single_seed_mode and fuzz_runs == 12:
		assert_true(total_elapsed_ms <= 5000, "默认 12 局黄金矩阵耗时必须 <= 5000ms (实际: %d ms)" % total_elapsed_ms)

	# AC-4 故障包格式化自检：验证主动注入的违规可准确命中不变量并输出结构化复现包
	_test_fault_report_injection_contract()

func _test_fault_report_injection_contract() -> void:
	var eng := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems()
	eng.initialize_stage_a(cfg, 12345)
	# 在隔离状态注入负心心违规（不污染任何正常对局）
	eng.state.resources.available_hearts = -1
	var inv_res: InvariantCheckResult = InvariantAuditor.check_all(eng, 1, false, eng.get_legal_actions())
	assert_false(inv_res.ok, "注入负心心后 InvariantAuditor 必须检出违规")
	assert_equal(inv_res.invariant_id, "INV-02", "负心心违规必须准确归因至 INV-02")

	var fc := FuzzRunConfig.new()
	fc.seed_val = 12345
	fc.run_config = cfg
	var fr := FuzzRunResult.new()
	fr.passed = false
	fr.seed_val = 12345
	fr.steps_executed = 7
	fr.failed_invariant_id = inv_res.invariant_id
	fr.failure_detail = inv_res.detail
	fr.last_command_summary = "PlayCardCommand(seat=0, dest=FIELD)"
	var formatted: String = _format_failure_report(fc, fr)
	assert_true(formatted.contains("seed_val=12345"), "故障复现包必须包含 seed_val")
	assert_true(formatted.contains("step_index=7"), "故障复现包必须包含 step_index")
	assert_true(formatted.contains("invariant_id=INV-02"), "故障复现包必须包含 invariant_id")
	assert_true(formatted.contains("--fuzz-seed=12345"), "故障复现包必须包含一键复现 CLI 指令")

func _run_single_fuzz_match(fc: FuzzRunConfig) -> FuzzRunResult:
	var start_ms: int = Time.get_ticks_msec()
	var res := FuzzRunResult.new()
	res.seed_val = fc.seed_val

	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(false)
	var state: GameState = engine.initialize_stage_a(fc.run_config, fc.seed_val)

	# 双随机源隔离：模糊器使用独立 RNG，绝不触碰 state.rng 或全局 randi/randf
	var fuzz_rng := RandomNumberGenerator.new()
	fuzz_rng.seed = fc.seed_val ^ FUZZ_RNG_XOR_SALT

	var prev_turn_count: int = state.turn_count
	var was_game_over: bool = state.is_game_over
	var shadow_engine: GameEngine = null
	var mid_save_step: int = 10 + (absi(fc.seed_val) % 11) # [10..20] 确定性步数执行中盘存档往返校验
	var neg_probe_steps: Array[int] = [3, 7, 11, 15, 25, 55, 95, 145]

	var initial_legals: Array[GameCommand] = engine.get_legal_actions()
	var init_inv := InvariantAuditor.check_all(engine, prev_turn_count, was_game_over, initial_legals)
	if not init_inv.ok:
		return _fail_result(res, start_ms, 0, init_inv.invariant_id, init_inv.detail, "INITIALIZE")

	var step_idx: int = 0
	var probe_cursor: int = 0
	while not state.is_game_over and step_idx < fc.max_steps:
		step_idx += 1

		# 周期性负向抗性探针（验证非法命令绝不脏写状态）
		if fc.enable_negative_probes and neg_probe_steps.has(step_idx):
			var probe_err: String = _run_negative_probe(engine, state, probe_cursor)
			probe_cursor += 1
			if probe_err != "":
				return _fail_result(res, start_ms, step_idx, "INV-10", probe_err, "NEGATIVE_PROBE")

		# 中盘存档往返穿插校验
		if fc.enable_mid_match_save_check and shadow_engine == null and step_idx == mid_save_step and state.phase != GameState.Phase.AWAITING_PRESENTATION:
			var save_data: SaveData = engine.export_save_data()
			if save_data == null:
				return _fail_result(res, start_ms, step_idx, "INV-09", "中盘 export_save_data 返回 null", "MID_SAVE_EXPORT")
			shadow_engine = GameEngine.new()
			shadow_engine.set_presentation_sync_enabled(false)
			var restore_res: ValidationResult = shadow_engine.restore_from_save_data(save_data)
			if not restore_res.is_valid:
				return _fail_result(res, start_ms, step_idx, "INV-09", "中盘 restore_from_save_data 失败: %s" % restore_res.error_message, "MID_SAVE_RESTORE")
			if shadow_engine.state.compute_state_hash() != state.compute_state_hash():
				return _fail_result(res, start_ms, step_idx, "INV-09", "中盘读档后瞬时状态哈希不一致", "MID_SAVE_HASH")

		var legals: Array[GameCommand] = engine.get_legal_actions()
		if legals.is_empty():
			# 若未终局且合法行动为空，调用 start_turn() 验证正确判负（绝不静默僵死）
			engine.lifecycle.start_turn()
			if not state.is_game_over:
				return _fail_result(res, start_ms, step_idx, "INV-08", "合法行动为空且 start_turn() 未触发终局判负（静默死锁）", "START_TURN_DEADLOCK")
			var post_deadlock_inv := InvariantAuditor.check_all(engine, prev_turn_count, was_game_over, [])
			if not post_deadlock_inv.ok:
				return _fail_result(res, start_ms, step_idx, post_deadlock_inv.invariant_id, post_deadlock_inv.detail, "DEADLOCK_CHECK")
			break

		var chosen_cmd: GameCommand = _pick_weighted_command(state, legals, fuzz_rng)
		var cmd_summary: String = _summarize_command(chosen_cmd)
		res.last_command_summary = cmd_summary

		# 为中盘影子引擎同步复制独立命令实例
		var shadow_cmd: GameCommand = null
		if shadow_engine != null:
			shadow_cmd = ReplayActionRecord.from_command(chosen_cmd, 0, state.turn_count).to_command()

		if fc.verbose_trace:
			print("  [Trace seed=%d step=%d turn=%d seat=%d phase=%d] %s" % [
				fc.seed_val, step_idx, state.turn_count, state.current_seat_id, state.phase, cmd_summary
			])

		var exec_res: ValidationResult = engine.execute_command(chosen_cmd)
		if not exec_res.is_valid:
			return _fail_result(res, start_ms, step_idx, "INV-10", "合法命令执行失败 (%s): %s" % [String(exec_res.error_code), exec_res.error_message], cmd_summary)

		if shadow_engine != null and shadow_cmd != null:
			var sh_res: ValidationResult = shadow_engine.execute_command(shadow_cmd)
			if not sh_res.is_valid:
				return _fail_result(res, start_ms, step_idx, "INV-09", "中盘影子引擎执行相同命令失败: %s" % sh_res.error_message, cmd_summary)

		var next_legals: Array[GameCommand] = []
		if not state.is_game_over:
			next_legals = engine.get_legal_actions()
		var inv_res: InvariantCheckResult = InvariantAuditor.check_all(engine, prev_turn_count, was_game_over, next_legals)
		if not inv_res.ok:
			return _fail_result(res, start_ms, step_idx, inv_res.invariant_id, inv_res.detail, cmd_summary)

		prev_turn_count = state.turn_count
		was_game_over = state.is_game_over

	# 校验中盘存档往返终局哈希一致性
	if shadow_engine != null:
		var orig_hash: String = state.compute_state_hash()
		var shadow_hash: String = shadow_engine.state.compute_state_hash()
		if orig_hash != shadow_hash:
			return _fail_result(res, start_ms, step_idx, "INV-09", "中盘存档分叉后终局哈希不一致 (orig=%s, shadow=%s)" % [orig_hash, shadow_hash], res.last_command_summary)

	# INV-09: ReplayRunner 确定性全量回放校验
	if fc.enable_replay_verification:
		var log: ReplayLog = engine.get_replay_log()
		var replay_res: Dictionary = ReplayRunner.replay_all(log, true)
		if not bool(replay_res.get("ok", false)):
			return _fail_result(
				res, start_ms, step_idx, "INV-09",
				"ReplayRunner 回放失败 (step=%s, code=%s): %s" % [
					str(replay_res.get("diverged_step_index", -1)),
					String(replay_res.get("error_code", &"")),
					String(replay_res.get("message", ""))
				],
				res.last_command_summary
			)
		if String(replay_res.get("final_state_hash", "")) != state.compute_state_hash():
			return _fail_result(res, start_ms, step_idx, "INV-09", "ReplayRunner 终局哈希与原对局不一致", res.last_command_summary)

	res.passed = true
	res.steps_executed = step_idx
	res.is_game_over = state.is_game_over
	res.is_victory = state.is_victory
	res.game_over_reason = state.game_over_reason
	res.final_state_hash = state.compute_state_hash()
	res.elapsed_ms = Time.get_ticks_msec() - start_ms
	return res

func _fail_result(
	res: FuzzRunResult,
	start_ms: int,
	step_idx: int,
	inv_id: String,
	detail: String,
	cmd_summary: String
) -> FuzzRunResult:
	res.passed = false
	res.steps_executed = step_idx
	res.failed_invariant_id = inv_id
	res.failure_detail = detail
	res.last_command_summary = cmd_summary
	res.elapsed_ms = Time.get_ticks_msec() - start_ms
	return res

## 分层加权动作采样（常规态按 38/24/18/12/8 分桶权重；挂起态在专职命令中均匀采样）
func _pick_weighted_command(state: GameState, legals: Array[GameCommand], fuzz_rng: RandomNumberGenerator) -> GameCommand:
	if state.phase != GameState.Phase.NORMAL:
		return legals[fuzz_rng.randi_range(0, legals.size() - 1)]

	var bucket_field: Array[GameCommand] = []
	var bucket_craft: Array[GameCommand] = []
	var bucket_ability: Array[GameCommand] = []
	var bucket_coop: Array[GameCommand] = []
	var bucket_river: Array[GameCommand] = []

	for cmd in legals:
		if cmd is CraftJewelCommand:
			bucket_craft.append(cmd)
		elif cmd is GiveCardCommand or cmd is UseInsightCommand:
			bucket_coop.append(cmd)
		elif cmd is PlayCardCommand:
			var pc := cmd as PlayCardCommand
			match pc.destination:
				PlayCardCommand.DestinationType.FIELD:
					bucket_field.append(cmd)
				PlayCardCommand.DestinationType.STAGE_ZONE, PlayCardCommand.DestinationType.VORTEX:
					bucket_ability.append(cmd)
				PlayCardCommand.DestinationType.RIVER:
					bucket_river.append(cmd)
				_:
					bucket_river.append(cmd)
		else:
			bucket_coop.append(cmd)

	var candidates: Array[Dictionary] = []
	var total_weight: float = 0.0
	for pair in [
		[bucket_field, WEIGHT_FIELD],
		[bucket_craft, WEIGHT_CRAFT],
		[bucket_ability, WEIGHT_ABILITY],
		[bucket_coop, WEIGHT_COOP_INSIGHT],
		[bucket_river, WEIGHT_RIVER],
	]:
		var arr: Array[GameCommand] = pair[0]
		var w: float = float(pair[1])
		if not arr.is_empty():
			candidates.append({"cmds": arr, "weight": w})
			total_weight += w

	if candidates.is_empty() or total_weight <= 0.0:
		return legals[fuzz_rng.randi_range(0, legals.size() - 1)]

	var roll: float = fuzz_rng.randf() * total_weight
	var acc: float = 0.0
	var chosen_bucket: Array[GameCommand] = candidates[-1]["cmds"]
	for entry in candidates:
		acc += float(entry["weight"])
		if roll <= acc:
			chosen_bucket = entry["cmds"]
			break

	return chosen_bucket[fuzz_rng.randi_range(0, chosen_bucket.size() - 1)]

## 周期性构造必然非法的畸形命令，验证拒斥且状态哈希比特级零变化
func _run_negative_probe(engine: GameEngine, state: GameState, probe_cursor: int = 0) -> String:
	var probes: Array[GameCommand] = []
	var cur_p: PlayerState = state.get_player(state.current_seat_id)
	var own_cid: int = cur_p.hand[0] if (cur_p != null and not cur_p.hand.is_empty()) else 1

	# 1. 非法越权席位
	var wrong_seat: int = (state.current_seat_id + 1) % maxi(2, state.players.size())
	probes.append(PlayCardCommand.new(wrong_seat, own_cid, PlayCardCommand.DestinationType.RIVER))
	# 2. 不存在的卡牌 ID
	probes.append(PlayCardCommand.new(state.current_seat_id, 999999, PlayCardCommand.DestinationType.RIVER))
	# 3. 属于其他玩家手牌的卡牌
	for p in state.players:
		if p.seat_id != state.current_seat_id and not p.hand.is_empty():
			probes.append(PlayCardCommand.new(state.current_seat_id, p.hand[0], PlayCardCommand.DestinationType.RIVER))
			break
	# 4. 向已封印行落牌
	for r in range(FieldState.ROWS_COUNT):
		if state.field.is_row_sealed(r):
			probes.append(PlayCardCommand.new(state.current_seat_id, own_cid, PlayCardCommand.DestinationType.FIELD, r, 0))
			break
	# 5. 挂起态强行发送常规出牌
	if state.phase != GameState.Phase.NORMAL:
		probes.append(PlayCardCommand.new(state.current_seat_id, own_cid, PlayCardCommand.DestinationType.RIVER))

	var bad_cmd: GameCommand = probes[probe_cursor % probes.size()]
	var pre_hash: String = state.compute_state_hash()
	var bad_res: ValidationResult = engine.execute_command(bad_cmd)
	if bad_res.is_valid:
		return "负向探针命令被错误放行: %s" % _summarize_command(bad_cmd)
	var post_hash: String = state.compute_state_hash()
	if post_hash != pre_hash:
		return "负向探针被拒后状态哈希发生脏写 (%s != %s): %s" % [pre_hash, post_hash, _summarize_command(bad_cmd)]

	return ""

func _build_fuzz_matrix(fuzz_runs: int) -> Array[FuzzRunConfig]:
	var golden_specs: Array[Dictionary] = [
		# G1-单人全难度 (4 局)
		{"seed": 100001, "mode": StageRunConfig.GameMode.SOLO_GOLEMS, "count": 3, "diff": StageRunConfig.Difficulty.NOVICE, "rand_et": false},
		{"seed": 20261201, "mode": StageRunConfig.GameMode.SOLO_GOLEMS, "count": 3, "diff": StageRunConfig.Difficulty.STANDARD, "rand_et": true},
		{"seed": 9007199254740993, "mode": StageRunConfig.GameMode.SOLO_GOLEMS, "count": 3, "diff": StageRunConfig.Difficulty.VETERAN, "rand_et": false},
		{"seed": 777777, "mode": StageRunConfig.GameMode.SOLO_GOLEMS, "count": 3, "diff": StageRunConfig.Difficulty.EXPERT, "rand_et": true},
		# G2-2人合作 (2 局)
		{"seed": 200001, "mode": StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY, "count": 2, "diff": StageRunConfig.Difficulty.STANDARD, "rand_et": true},
		{"seed": 200002, "mode": StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY, "count": 2, "diff": StageRunConfig.Difficulty.VETERAN, "rand_et": true},
		# G3-3人合作 (3 局)
		{"seed": 300001, "mode": StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY, "count": 3, "diff": StageRunConfig.Difficulty.NOVICE, "rand_et": false},
		{"seed": 300002, "mode": StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY, "count": 3, "diff": StageRunConfig.Difficulty.STANDARD, "rand_et": true},
		{"seed": 300003, "mode": StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY, "count": 3, "diff": StageRunConfig.Difficulty.EXPERT, "rand_et": true},
		# G4-4人合作 (3 局)
		{"seed": 400001, "mode": StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY, "count": 4, "diff": StageRunConfig.Difficulty.NOVICE, "rand_et": true},
		{"seed": 400002, "mode": StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY, "count": 4, "diff": StageRunConfig.Difficulty.VETERAN, "rand_et": true},
		{"seed": 400003, "mode": StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY, "count": 4, "diff": StageRunConfig.Difficulty.EXPERT, "rand_et": true},
	]

	var list: Array[FuzzRunConfig] = []
	for i in range(maxi(1, fuzz_runs)):
		var fc := FuzzRunConfig.new()
		if i < golden_specs.size():
			var spec: Dictionary = golden_specs[i]
			fc.seed_val = int(spec["seed"])
			fc.run_config = _create_stage_config(spec["mode"], int(spec["count"]), spec["diff"], bool(spec["rand_et"]))
			fc.max_steps = MAX_STEPS_DEFAULT
		else:
			fc.seed_val = 1000000 + i * 7919
			fc.run_config = _build_run_config_for_index(i)
			fc.max_steps = MAX_STEPS_SINGLE_SEED if fuzz_runs >= 30 else MAX_STEPS_DEFAULT
		list.append(fc)
	return list

func _build_run_config_for_index(idx: int) -> StageRunConfig:
	var mode_slot: int = idx % 4
	var diffs: Array[StageRunConfig.Difficulty] = [
		StageRunConfig.Difficulty.NOVICE,
		StageRunConfig.Difficulty.STANDARD,
		StageRunConfig.Difficulty.VETERAN,
		StageRunConfig.Difficulty.EXPERT
	]
	var diff: StageRunConfig.Difficulty = diffs[(idx / 4) % diffs.size()]
	var rand_et: bool = (idx % 2 == 1)
	if mode_slot == 0:
		return _create_stage_config(StageRunConfig.GameMode.SOLO_GOLEMS, 3, diff, rand_et)
	return _create_stage_config(StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY, mode_slot + 1, diff, rand_et)

func _create_stage_config(
	mode: StageRunConfig.GameMode,
	player_count: int,
	diff: StageRunConfig.Difficulty,
	rand_et: bool
) -> StageRunConfig:
	var cfg: StageRunConfig
	if mode == StageRunConfig.GameMode.SOLO_GOLEMS:
		cfg = StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", diff)
	else:
		cfg = StageRunConfig.create_multiplayer(player_count, &"STAGE_A_NATURE_STAR", diff)
	cfg.randomize_eternals = rand_et
	return cfg

func _parse_fuzz_cli_args() -> Dictionary:
	var result := {
		"fuzz_runs": 12,
		"has_seed": false,
		"fuzz_seed": 0
	}
	var all_args: PackedStringArray = PackedStringArray()
	for a in OS.get_cmdline_user_args():
		all_args.append(a)
	for a in OS.get_cmdline_args():
		if not all_args.has(a):
			all_args.append(a)

	for arg in all_args:
		if arg.begins_with("--fuzz-runs="):
			var val_str: String = arg.substr("--fuzz-runs=".length()).strip_edges()
			if val_str.is_valid_int():
				result["fuzz_runs"] = maxi(1, int(val_str))
		elif arg.begins_with("--fuzz-seed="):
			var seed_str: String = arg.substr("--fuzz-seed=".length()).strip_edges()
			if seed_str.is_valid_int():
				result["has_seed"] = true
				result["fuzz_seed"] = int(seed_str)
	return result

func _describe_run_config(cfg: StageRunConfig) -> String:
	if cfg == null:
		return "DEFAULT"
	var mode_str: String = "SOLO" if cfg.game_mode == StageRunConfig.GameMode.SOLO_GOLEMS else ("%dP" % cfg.player_count)
	var diff_str: String = StageRunConfig.Difficulty.keys()[cfg.difficulty]
	return "%s/%s/randEt=%s" % [mode_str, diff_str, str(cfg.randomize_eternals)]

func _summarize_command(cmd: GameCommand) -> String:
	if cmd == null:
		return "null"
	if cmd is PlayCardCommand:
		var pc := cmd as PlayCardCommand
		return "PlayCardCommand(seat=%d, cid=%d, dest=%d, row=%d, slot=%d)" % [pc.seat_id, pc.card_instance_id, pc.destination, pc.field_row, pc.field_slot]
	if cmd is CraftJewelCommand:
		var cc := cmd as CraftJewelCommand
		return "CraftJewelCommand(seat=%d, recipe=%s, slot=%d, ings=%s)" % [cc.seat_id, String(cc.recipe_id), cc.target_shrine_slot, str(cc.ingredient_card_ids)]
	if cmd is GiveCardCommand:
		var gc := cmd as GiveCardCommand
		return "GiveCardCommand(from=%d, to=%d, cid=%d)" % [gc.from_seat_id, gc.to_seat_id, gc.card_instance_id]
	if cmd is UseInsightCommand:
		return "UseInsightCommand(seat=%d)" % cmd.seat_id
	if cmd is ChooseRevivalEternalCommand:
		var rc := cmd as ChooseRevivalEternalCommand
		return "ChooseRevivalEternalCommand(seat=%d, row=%d, et=%s)" % [rc.seat_id, rc.row_index, String(rc.chosen_et_id)]
	if cmd is PlayCampRewardCommand:
		var crc := cmd as PlayCampRewardCommand
		return "PlayCampRewardCommand(seat=%d, row=%d)" % [crc.seat_id, crc.target_row]
	if cmd is MummyDrawStepCommand:
		var mc := cmd as MummyDrawStepCommand
		return "MummyDrawStepCommand(seat=%d, target=%d)" % [mc.seat_id, mc.target_seat_id]
	if cmd is EndGhostDiscussionCommand:
		return "EndGhostDiscussionCommand(seat=%d)" % cmd.seat_id
	return str(cmd)

func _format_failure_report(fc: FuzzRunConfig, res: FuzzRunResult) -> String:
	var cfg_desc: String = _describe_run_config(fc.run_config)
	return "\n".join([
		"================ [FUZZ INVARIANT FAILURE] ================",
		"seed_val=%d" % fc.seed_val,
		"config=%s" % cfg_desc,
		"step_index=%d" % res.steps_executed,
		"invariant_id=%s" % res.failed_invariant_id,
		"last_cmd=%s" % res.last_command_summary,
		"error_detail=%s" % res.failure_detail,
		"reproduce_cmd=Godot --headless --path . -s res://tests/run_all_tests.gd -- --file=res://tests/qa/test_qa_deterministic_fuzzing.gd --fuzz-seed=%d" % fc.seed_val,
		"=========================================================="
	])
