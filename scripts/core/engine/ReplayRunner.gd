## 零 UI 依赖确定性回放引擎 (RefCounted)
## 强制以非阻塞同步模式 (require_presentation_sync = false) 驱动独立 GameEngine 实例
## 支持全量校验回放、逐动作单步执行、逐回合步进、任意回合/步数跳转及接管实玩
class_name ReplayRunner
extends RefCounted

var engine: GameEngine = null
var replay_log: ReplayLog = null
var current_step_index: int = 0


## 加载 ReplayLog 并初始化到开局第 0 步之前（已完成 initialize_stage_a）
func load_replay(log: ReplayLog) -> ValidationResult:
	if log == null:
		return ValidationResult.failure(&"ERR_NULL_REPLAY_LOG", "ReplayLog 为 null")

	replay_log = log.duplicate_log()
	current_step_index = 0

	engine = GameEngine.new()
	engine.set_presentation_sync_enabled(false)
	# 回放过程中由 ReplayRunner 显式校验步进，关闭引擎内部重复录制以降低开销
	engine.replay_recording_enabled = false

	var cfg: Variant = null
	if not replay_log.run_config_data.is_empty():
		cfg = StageRunConfig.from_dict(replay_log.run_config_data)
	var seed_val: int = MatchSnapshot.resolve_uint64(replay_log.initial_seed, replay_log.initial_seed_hex)
	engine.initialize_stage_a(cfg, seed_val)
	return ValidationResult.success()


## 单步重放下一条动作（逐动作恢复）
## 返回: { "ok": bool, "finished": bool, "step_index": int, "error_code": StringName, "message": String, "record": ReplayActionRecord, "state_hash": String }
func step_next(verify_step_hashes: bool = true) -> Dictionary:
	if engine == null or replay_log == null:
		return {
			"ok": false,
			"finished": true,
			"step_index": current_step_index,
			"error_code": &"ERR_REPLAY_NOT_LOADED",
			"message": "尚未加载回放日志",
			"record": null,
			"state_hash": ""
		}

	if current_step_index >= replay_log.actions.size():
		return {
			"ok": true,
			"finished": true,
			"step_index": current_step_index,
			"error_code": &"",
			"message": "回放已全部完成",
			"record": null,
			"state_hash": engine.state.compute_state_hash()
		}

	var record: ReplayActionRecord = replay_log.actions[current_step_index]
	if record == null:
		return {
			"ok": false,
			"finished": false,
			"step_index": current_step_index,
			"error_code": &"ERR_CORRUPTED_REPLAY_RECORD",
			"message": "第 %d 步回放记录为空" % current_step_index,
			"record": null,
			"state_hash": engine.state.compute_state_hash()
		}

	# 1. 校验执行前 RNG 状态是否严格一致
	if record.rng_state_before_hex != "":
		var actual_before_hex: String = MatchSnapshot.uint64_to_hex(engine.state.rng.state)
		if actual_before_hex != record.rng_state_before_hex.to_lower():
			return {
				"ok": false,
				"finished": false,
				"step_index": current_step_index,
				"error_code": &"ERR_RNG_DIVERGENCE",
				"message": "第 %d 步执行前 RNG 分歧 (期望: %s, 实际: %s)" % [current_step_index, record.rng_state_before_hex, actual_before_hex],
				"record": record,
				"state_hash": engine.state.compute_state_hash()
			}

	# 2. 重建强类型命令并执行
	var cmd: GameCommand = record.to_command()
	if cmd == null:
		return {
			"ok": false,
			"finished": false,
			"step_index": current_step_index,
			"error_code": &"ERR_REPLAY_COMMAND_INVALID",
			"message": "第 %d 步无法重建命令 (action_type=%d)" % [current_step_index, record.action_type],
			"record": record,
			"state_hash": engine.state.compute_state_hash()
		}

	var exec_res: ValidationResult = engine.execute_command(cmd)
	if not exec_res.is_valid:
		return {
			"ok": false,
			"finished": false,
			"step_index": current_step_index,
			"error_code": &"ERR_REPLAY_COMMAND_REJECTED",
			"message": "第 %d 步命令执行被拒 (%s): %s" % [current_step_index, String(exec_res.error_code), exec_res.error_message],
			"record": record,
			"state_hash": engine.state.compute_state_hash()
		}

	# 3. 校验执行后 RNG 状态是否严格一致
	if record.rng_state_after_hex != "":
		var actual_after_hex: String = MatchSnapshot.uint64_to_hex(engine.state.rng.state)
		if actual_after_hex != record.rng_state_after_hex.to_lower():
			return {
				"ok": false,
				"finished": false,
				"step_index": current_step_index,
				"error_code": &"ERR_RNG_DIVERGENCE",
				"message": "第 %d 步执行后 RNG 分歧 (期望: %s, 实际: %s)" % [current_step_index, record.rng_state_after_hex, actual_after_hex],
				"record": record,
				"state_hash": engine.state.compute_state_hash()
			}

	# 4. 校验动作后全局状态 SHA-256 哈希指纹
	var actual_hash: String = engine.state.compute_state_hash()
	if verify_step_hashes and record.post_state_hash != "" and actual_hash != record.post_state_hash:
		return {
			"ok": false,
			"finished": false,
			"step_index": current_step_index,
			"error_code": &"ERR_STATE_HASH_DIVERGENCE",
			"message": "第 %d 步状态哈希分歧 (期望: %s, 实际: %s)" % [current_step_index, record.post_state_hash, actual_hash],
			"record": record,
			"state_hash": actual_hash
		}

	current_step_index += 1
	return {
		"ok": true,
		"finished": current_step_index >= replay_log.actions.size(),
		"step_index": current_step_index,
		"error_code": &"",
		"message": "",
		"record": record,
		"state_hash": actual_hash
	}


## 逐回合重放：连续执行动作直到 state.turn_count 离开起始回合或触发终局/动作耗尽
func step_turn(verify_step_hashes: bool = true) -> Dictionary:
	if engine == null or replay_log == null:
		return {
			"ok": false,
			"finished": true,
			"step_index": current_step_index,
			"turn_count": 1,
			"error_code": &"ERR_REPLAY_NOT_LOADED",
			"message": "尚未加载回放日志",
			"state_hash": ""
		}

	if current_step_index >= replay_log.actions.size() or engine.state.is_game_over:
		return {
			"ok": true,
			"finished": true,
			"step_index": current_step_index,
			"turn_count": engine.state.turn_count,
			"error_code": &"",
			"message": "回放已达终点",
			"state_hash": engine.state.compute_state_hash()
		}

	var start_turn: int = engine.state.turn_count
	var last_res: Dictionary = {}
	while current_step_index < replay_log.actions.size() and not engine.state.is_game_over:
		last_res = step_next(verify_step_hashes)
		if not last_res["ok"]:
			last_res["turn_count"] = engine.state.turn_count
			return last_res
		if engine.state.turn_count != start_turn or last_res["finished"]:
			break

	return {
		"ok": true,
		"finished": current_step_index >= replay_log.actions.size() or engine.state.is_game_over,
		"step_index": current_step_index,
		"turn_count": engine.state.turn_count,
		"error_code": &"",
		"message": "",
		"state_hash": engine.state.compute_state_hash()
	}


## 跳转到指定步数（从头重放到 target_step 之前）
func seek_to_step(target_step: int, verify_step_hashes: bool = true) -> Dictionary:
	if replay_log == null:
		return {
			"ok": false,
			"finished": true,
			"step_index": 0,
			"turn_count": 1,
			"error_code": &"ERR_REPLAY_NOT_LOADED",
			"message": "尚未加载回放日志",
			"state_hash": ""
		}

	var load_res := load_replay(replay_log)
	if not load_res.is_valid:
		return {
			"ok": false,
			"finished": true,
			"step_index": 0,
			"turn_count": 1,
			"error_code": load_res.error_code,
			"message": load_res.error_message,
			"state_hash": ""
		}

	var clamped_target: int = clampi(target_step, 0, replay_log.actions.size())
	while current_step_index < clamped_target:
		var step_res := step_next(verify_step_hashes)
		if not step_res["ok"]:
			step_res["turn_count"] = engine.state.turn_count
			return step_res

	return {
		"ok": true,
		"finished": current_step_index >= replay_log.actions.size(),
		"step_index": current_step_index,
		"turn_count": engine.state.turn_count,
		"error_code": &"",
		"message": "",
		"state_hash": engine.state.compute_state_hash()
	}


## 跳转到指定回合（从头重放到 target_turn 开始前）
func seek_to_turn(target_turn: int, verify_step_hashes: bool = true) -> Dictionary:
	if replay_log == null:
		return {
			"ok": false,
			"finished": true,
			"step_index": 0,
			"turn_count": 1,
			"error_code": &"ERR_REPLAY_NOT_LOADED",
			"message": "尚未加载回放日志",
			"state_hash": ""
		}

	var load_res := load_replay(replay_log)
	if not load_res.is_valid:
		return {
			"ok": false,
			"finished": true,
			"step_index": 0,
			"turn_count": 1,
			"error_code": load_res.error_code,
			"message": load_res.error_message,
			"state_hash": ""
		}

	while engine.state.turn_count < target_turn and current_step_index < replay_log.actions.size() and not engine.state.is_game_over:
		var step_res := step_next(verify_step_hashes)
		if not step_res["ok"]:
			step_res["turn_count"] = engine.state.turn_count
			return step_res

	return {
		"ok": true,
		"finished": current_step_index >= replay_log.actions.size() or engine.state.is_game_over,
		"step_index": current_step_index,
		"turn_count": engine.state.turn_count,
		"error_code": &"",
		"message": "",
		"state_hash": engine.state.compute_state_hash()
	}


## 一键全量重放并校验终局及每步 RNG/状态一致性（Golden Replay Test 核心入口）
static func replay_all(log: ReplayLog, verify_step_hashes: bool = true) -> Dictionary:
	var runner := ReplayRunner.new()
	var load_res := runner.load_replay(log)
	if not load_res.is_valid:
		return {
			"ok": false,
			"steps_executed": 0,
			"diverged_step_index": 0,
			"error_code": load_res.error_code,
			"message": load_res.error_message,
			"final_state_hash": "",
			"expected_final_hash": log.final_state_hash if log != null else "",
			"is_victory": false,
			"turn_count": 1,
			"stars_collected": 0
		}

	var total_steps: int = runner.replay_log.actions.size()
	while runner.current_step_index < total_steps:
		var step_res := runner.step_next(verify_step_hashes)
		if not step_res["ok"]:
			return {
				"ok": false,
				"steps_executed": runner.current_step_index,
				"diverged_step_index": int(step_res["step_index"]),
				"error_code": step_res["error_code"],
				"message": step_res["message"],
				"final_state_hash": step_res.get("state_hash", ""),
				"expected_final_hash": runner.replay_log.final_state_hash,
				"is_victory": runner.engine.state.is_victory,
				"turn_count": runner.engine.state.turn_count,
				"stars_collected": runner.engine.state.resources.star_count
			}

	var final_hash: String = runner.engine.state.compute_state_hash()
	if runner.replay_log.final_state_hash != "" and final_hash != runner.replay_log.final_state_hash:
		return {
			"ok": false,
			"steps_executed": runner.current_step_index,
			"diverged_step_index": runner.current_step_index,
			"error_code": &"ERR_FINAL_HASH_DIVERGENCE",
			"message": "终局状态哈希不一致 (期望: %s, 实际: %s)" % [runner.replay_log.final_state_hash, final_hash],
			"final_state_hash": final_hash,
			"expected_final_hash": runner.replay_log.final_state_hash,
			"is_victory": runner.engine.state.is_victory,
			"turn_count": runner.engine.state.turn_count,
			"stars_collected": runner.engine.state.resources.star_count
		}

	return {
		"ok": true,
		"steps_executed": runner.current_step_index,
		"diverged_step_index": -1,
		"error_code": &"",
		"message": "",
		"final_state_hash": final_hash,
		"expected_final_hash": runner.replay_log.final_state_hash,
		"is_victory": runner.engine.state.is_victory,
		"turn_count": runner.engine.state.turn_count,
		"stars_collected": runner.engine.state.resources.star_count
	}


## 在任意回放节点接管当前 GameEngine 实例继续实玩（断点切入）
func take_over_engine() -> GameEngine:
	if engine == null:
		return null
	if replay_log != null:
		var sliced := replay_log.duplicate_log()
		sliced.actions.resize(mini(current_step_index, sliced.actions.size()))
		engine._replay_log = sliced
		engine._sync_replay_log_summary()
	engine.replay_recording_enabled = true
	return engine
