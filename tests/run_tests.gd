# 核心逻辑自动化快速验收入口 (Headless 运行)
extends SceneTree

func _init() -> void:
	print("==================================================")
	print("【永恒牌 Eternal Decks】核心引擎自动化验收测试启动")
	print("==================================================")

	var total_tests: int = 0
	var passed_tests: int = 0

	# 1. 测试 GameEngine 初始化
	total_tests += 1
	var engine: GameEngine = GameEngine.new()
	var state: GameState = engine.initialize_stage_a(12345)
	if state != null:
		print("  [PASS] GameEngine 初始化 Stage A 成功")
		passed_tests += 1
	else:
		print("  [FAIL] GameEngine 初始化失败")

	# 2. 检查席位手牌与牌库
	total_tests += 1
	var hands_ok: bool = true
	for p in state.players:
		if p.hand.size() != 3 or p.draw_pile.size() != 2:
			hands_ok = false
			print("    席位 %d 异常: 手牌数=%d, 牌库数=%d" % [p.seat_id, p.hand.size(), p.draw_pile.size()])
	if hands_ok:
		print("  [PASS] 3 个魔像席位手牌(3张)与牌库(2张)初始化符合规约")
		passed_tests += 1
	else:
		print("  [FAIL] 魔像席位手牌或牌库数量不符合规约")

	# 3. 检查状态不变量 (核心完整性验证)
	total_tests += 1
	var inv_result: Dictionary = state.verify_state_invariants()
	if inv_result.get("is_valid", false):
		print("  [PASS] 状态不变量自检通过: 全局每张卡牌必须且只能存在于一个有效容器")
		passed_tests += 1
	else:
		print("  [FAIL] 状态不变量自检失败: 违规卡牌数=%d" % inv_result.get("violated_count", 0))

	# 4. 检查初始合法行动查询
	total_tests += 1
	var legal_actions: Array[GameCommand] = engine.get_legal_actions()
	if not legal_actions.is_empty():
		print("  [PASS] 初始合法行动集查询成功: 可行行动总数=%d" % legal_actions.size())
		passed_tests += 1
	else:
		print("  [FAIL] 初始合法行动集为空 (不应无牌可出)")

	# 5. 执行第一步合法行动 (出牌测试)
	total_tests += 1
	var first_action: GameCommand = legal_actions[0]
	var res: ValidationResult = engine.execute_command(first_action)
	if res.is_valid:
		print("  [PASS] 执行第一步合法行动成功")
		passed_tests += 1
	else:
		print("  [FAIL] 执行合法行动失败: %s - %s" % [res.error_code, res.error_message])

	# 6. 行动后再次检查状态不变量与席位推进
	total_tests += 1
	var inv_after: Dictionary = state.verify_state_invariants()
	if inv_after.get("is_valid", false):
		print("  [PASS] 行动后状态不变量保持完整，无重复与遗漏")
		passed_tests += 1
	else:
		print("  [FAIL] 行动后卡牌容器发生冲突或遗漏")

	print("==================================================")
	print("验收结果: %d / %d 测试通过 (通过率: %.1f%%)" % [passed_tests, total_tests, float(passed_tests) / float(total_tests) * 100.0])
	print("==================================================")

	quit(0 if passed_tests == total_tests else 1)
