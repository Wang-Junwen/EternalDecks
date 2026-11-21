# 全流程对局无头模拟与状态不变量深度压力测试 (覆盖 R-001 ~ R-025)
extends "res://tests/framework/test_case.gd"

func _init() -> void:
	super("Task 3.5 全流程对局模拟测试")

func run_tests() -> void:
	test_deterministic_full_game_simulation()
	test_multi_seed_simulation_invariants()

# 固定种子模拟完整对局
func test_deterministic_full_game_simulation() -> void:
	var seed_val: int = 2026
	var engine = GameEngine.new()
	var state = engine.initialize_stage_a(seed_val)

	assert_not_null(state, "模拟启动: Stage A 初始化状态不应为 null")
	assert_true(state.verify_state_invariants().is_valid, "模拟初始状态不变量检查必须通过")

	var step_count: int = 0
	var max_steps: int = 200 # 避免死循环防护上限

	while not state.is_game_over and step_count < max_steps:
		step_count += 1
		var current_seat: int = state.current_seat_id
		var legal_actions: Array[GameCommand] = engine.get_legal_actions()

		if legal_actions.is_empty():
			# 若无合法行动，触发回合生命周期判定
			engine.lifecycle.start_turn()
			break

		# 策略性选择行动：
		# 1. 优先选择能向场域出牌的行动 (推进唤醒与星星)
		# 2. 其次选择能合成宝石或解除诅咒的行动
		# 3. 兜底选择打入河流或传牌
		var selected_cmd: GameCommand = _select_smart_action(legal_actions)
		assert_not_null(selected_cmd, "步数 %d: 必须能够选出一条合法行动" % step_count)

		var res = engine.execute_command(selected_cmd)
		assert_true(res.is_valid, "步数 %d (Seat %d): 执行命令应成功通过: %s - %s" % [
			step_count, current_seat, res.error_code, res.error_message
		])

		# 每一步都强制验证全局卡牌唯一容器不变量
		var inv_check = state.verify_state_invariants()
		assert_true(inv_check.is_valid, "步数 %d: 状态不变量破坏! 违规信息: %s" % [step_count, str(inv_check)])

	# 验证最终对局必定正常终止且状态机终结
	assert_true(state.is_game_over, "全流程模拟结束后游戏必须处于已结束状态")
	assert_true(state.game_over_reason != "", "游戏结束时必须提供终局原因说明")
	print("  [INFO] 对局模拟在第 %d 步结束: %s (是否胜利: %s)" % [step_count, state.game_over_reason, str(state.is_victory)])

# 多种子压力回归测试 (验证不同随机初始牌序下的稳定性与不变量)
func test_multi_seed_simulation_invariants() -> void:
	var test_seeds: Array[int] = [101, 777, 8888]

	for s in test_seeds:
		var engine = GameEngine.new()
		var state = engine.initialize_stage_a(s)
		var steps: int = 0
		var limit: int = 80

		while not state.is_game_over and steps < limit:
			steps += 1
			var legals = engine.get_legal_actions()
			if legals.is_empty():
				engine.lifecycle.start_turn()
				break

			var cmd = _select_smart_action(legals)
			var res = engine.execute_command(cmd)
			assert_true(res.is_valid, "种子 %d 步数 %d 执行必须合法" % [s, steps])

			var inv = state.verify_state_invariants()
			assert_true(inv.is_valid, "种子 %d 步数 %d 不变量保持正常" % [s, steps])

		assert_true(state.verify_state_invariants().is_valid, "种子 %d 模拟退出后状态不变量必须完好" % s)

# 启发式行动选择器 (提升模拟真实性与对局深度)
func _select_smart_action(actions: Array[GameCommand]) -> GameCommand:
	if actions.is_empty():
		return null

	var field_actions: Array[PlayCardCommand] = []
	var craft_actions: Array[CraftJewelCommand] = []
	var give_actions: Array[GiveCardCommand] = []
	var river_actions: Array[PlayCardCommand] = []

	for act in actions:
		if act is PlayCardCommand:
			var p = act as PlayCardCommand
			if p.destination == PlayCardCommand.DestinationType.FIELD:
				field_actions.append(p)
			else:
				river_actions.append(p)
		elif act is CraftJewelCommand:
			craft_actions.append(act as CraftJewelCommand)
		elif act is GiveCardCommand:
			give_actions.append(act as GiveCardCommand)

	# 1. 优先场域放置
	if not field_actions.is_empty():
		return field_actions[0]

	# 2. 其次合成宝石
	if not craft_actions.is_empty():
		return craft_actions[0]

	# 3. 传牌
	if not give_actions.is_empty():
		return give_actions[0]

	# 4. 兜底河流
	if not river_actions.is_empty():
		return river_actions[0]

	return actions[0]
