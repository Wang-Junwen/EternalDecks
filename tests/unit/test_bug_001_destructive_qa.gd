# BUG-001 独立 QA 审计：极限与破坏性回归测试套件 (Destructive Testing)
# 针对 BUG-001 修复后的各种极端临界、非法逆向操作与安全防御机制进行全方位穿透测试
extends "res://tests/framework/test_case.gd"

func _init() -> void:
	super("QA-BUG-001 极限与破坏性边界压力审计")

func run_tests() -> void:
	test_destructive_partial_purify_never_grants_star()
	test_destructive_sleeping_eternal_immune_to_appease()
	test_destructive_re_purify_already_purified_eternal_blocked()
	test_destructive_zero_jewel_appease_rejected()
	test_destructive_milestone_idempotency_no_duplicate_stars()
	test_destructive_game_over_strictly_locks_all_subsequent_actions()

func _setup_engine(seed_val: int = 54321) -> GameEngine:
	var engine = GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, seed_val)
	return engine

# 破坏性测试 1：部分净化（1位或2位永恒者已净化）绝对不会误发第 4 颗星
func test_destructive_partial_purify_never_grants_star() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()

	var phoenix = state.get_eternal(&"ET_PHOENIX")
	var skeleton = state.get_eternal(&"ET_SKELETON")
	var medusa = state.get_eternal(&"ET_MEDUSA")

	phoenix.status = EternalState.Status.REVIVED
	skeleton.status = EternalState.Status.REVIVED
	medusa.status = EternalState.Status.REVIVED
	state.revival_shrine = [&"ET_PHOENIX", &"ET_SKELETON", &"ET_MEDUSA"]

	state.resources.award_star(ObjectiveTracker.STAR_INDEX_4)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_5)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_6)
	state.resources.jewel_count = 3

	# 仅净化 Phoenix (1/3 净化)
	var ok1 = engine.appease_curse(&"ET_PHOENIX")
	assert_true(ok1, "QA-01: 净化凤凰应成功")
	assert_equal(state.resources.star_count, 3, "QA-01: 仅净化 1 位永恒者绝不能获得第 4 颗星")
	assert_false(state.is_victory, "QA-01: 仅净化 1 位永恒者绝不能判定胜利")

	# 仅净化 Skeleton (2/3 净化)
	var ok2 = engine.appease_curse(&"ET_SKELETON")
	assert_true(ok2, "QA-01: 净化骷髅应成功")
	assert_equal(state.resources.star_count, 3, "QA-01: 净化 2 位永恒者依然未达成前3供奉，星星保持 3 颗")
	assert_false(state.is_victory, "QA-01: 净化 2 位永恒者绝不能触发胜利")
	assert_false(state.is_game_over, "QA-01: 对局必须继续进行")

# 破坏性测试 2：处于 UNREVIVED (沉睡/未复苏) 状态的永恒者免疫供奉，不能被越权净化
func test_destructive_sleeping_eternal_immune_to_appease() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()

	var phoenix = state.get_eternal(&"ET_PHOENIX")
	assert_equal(phoenix.status, EternalState.Status.UNREVIVED, "QA-02: 前置确认凤凰处于 UNREVIVED 状态")
	state.resources.jewel_count = 2

	# 试图供奉沉睡中的永恒者
	var ok = engine.appease_curse(&"ET_PHOENIX")
	assert_false(ok, "QA-02: 尝试供奉沉睡中的永恒者必须被拦截拒绝 (返回 false)")
	assert_equal(phoenix.status, EternalState.Status.UNREVIVED, "QA-02: 永恒者状态必须保持 UNREVIVED")
	assert_equal(state.resources.jewel_count, 2, "QA-02: 宝石资源严禁被非法扣除")

# 破坏性测试 3：防重复供奉（对已 PURIFIED 的永恒者再次供奉必须被拒绝且不扣宝石）
func test_destructive_re_purify_already_purified_eternal_blocked() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()

	var phoenix = state.get_eternal(&"ET_PHOENIX")
	phoenix.status = EternalState.Status.REVIVED
	state.revival_shrine = [&"ET_PHOENIX"]
	state.resources.jewel_count = 3

	# 第一次正常净化
	var ok1 = engine.appease_curse(&"ET_PHOENIX")
	assert_true(ok1, "QA-03: 首次净化凤凰应成功")
	assert_equal(state.resources.jewel_count, 2, "QA-03: 消耗 1 颗宝石剩余 2 颗")
	assert_equal(phoenix.status, EternalState.Status.PURIFIED, "QA-03: 凤凰变为 PURIFIED")

	# 第二次试图再次供奉已被净化的凤凰
	var ok2 = engine.appease_curse(&"ET_PHOENIX")
	assert_false(ok2, "QA-03: 对已净化的永恒者再次供奉必须坚决拒绝 (返回 false)")
	assert_equal(state.resources.jewel_count, 2, "QA-03: 重复供奉失败严禁扣除宝石")

# 破坏性测试 4：零宝石状态下尝试供奉防御
func test_destructive_zero_jewel_appease_rejected() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()

	var skeleton = state.get_eternal(&"ET_SKELETON")
	skeleton.status = EternalState.Status.REVIVED
	state.revival_shrine = [&"ET_SKELETON"]
	state.resources.jewel_count = 0

	var ok = engine.appease_curse(&"ET_SKELETON")
	assert_false(ok, "QA-04: 宝石数量为 0 时供奉必须被拦截 (返回 false)")
	assert_equal(skeleton.status, EternalState.Status.REVIVED, "QA-04: 永恒者诅咒必须保持激活状态")
	assert_equal(state.resources.jewel_count, 0, "QA-04: 宝石数保持 0")

# 破坏性测试 5：里程碑结算幂等性测试（防止重复调用 evaluate_stars 刷星）
func test_destructive_milestone_idempotency_no_duplicate_stars() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()

	var phoenix = state.get_eternal(&"ET_PHOENIX")
	var skeleton = state.get_eternal(&"ET_SKELETON")
	var medusa = state.get_eternal(&"ET_MEDUSA")

	phoenix.status = EternalState.Status.REVIVED
	skeleton.status = EternalState.Status.REVIVED
	medusa.status = EternalState.Status.REVIVED
	state.revival_shrine = [&"ET_PHOENIX", &"ET_SKELETON", &"ET_MEDUSA"]

	state.resources.award_star(ObjectiveTracker.STAR_INDEX_4)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_5)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_6)
	state.resources.jewel_count = 3

	# 依次净化达成 4 星 (获得星 1)
	engine.appease_curse(&"ET_PHOENIX")
	engine.appease_curse(&"ET_SKELETON")
	engine.appease_curse(&"ET_MEDUSA")

	assert_equal(state.resources.star_count, 4, "QA-05: 达成 4 颗星")
	assert_true(state.is_victory, "QA-05: 达成胜利")

	# 极端破坏性操作：多次手动调用星星评估，验证幂等防御
	ObjectiveTracker.evaluate_stars(state)
	assert_equal(state.resources.star_count, 4, "QA-05: 重复结算绝不能产生第 5 颗星")

	ObjectiveTracker.evaluate_stars(state)
	assert_equal(state.resources.star_count, 4, "QA-05: 星星总数严防溢出，必须严格维持 4 颗")

# 破坏性测试 6：对局达成全净化胜利后，所有后续行动必须被坚决拦截 (ERR_GAME_OVER)
func test_destructive_game_over_strictly_locks_all_subsequent_actions() -> void:
	var engine = _setup_engine()
	var state = engine.get_state()

	var phoenix = state.get_eternal(&"ET_PHOENIX")
	var skeleton = state.get_eternal(&"ET_SKELETON")
	var medusa = state.get_eternal(&"ET_MEDUSA")

	phoenix.status = EternalState.Status.REVIVED
	skeleton.status = EternalState.Status.REVIVED
	medusa.status = EternalState.Status.REVIVED
	state.revival_shrine = [&"ET_PHOENIX", &"ET_SKELETON", &"ET_MEDUSA"]

	state.resources.award_star(ObjectiveTracker.STAR_INDEX_4)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_5)
	state.resources.award_star(ObjectiveTracker.STAR_INDEX_6)
	state.resources.jewel_count = 4

	# 全净化胜利
	engine.appease_curse(&"ET_PHOENIX")
	engine.appease_curse(&"ET_SKELETON")
	engine.appease_curse(&"ET_MEDUSA")

	assert_true(state.is_victory, "QA-06: 游戏已宣布胜利")
	assert_true(state.is_game_over, "QA-06: 游戏已结束锁定")

	var active_seat = state.current_seat_id
	var player = state.get_player(active_seat)

	# 1. 尝试再次调用 appease_curse
	var ok_appease = engine.appease_curse(&"ET_PHOENIX")
	assert_false(ok_appease, "QA-06: 游戏结束后 appease_curse 必须被直接拒绝")

	# 2. 尝试执行出牌命令 (PlayCardCommand)
	var play_cmd = PlayCardCommand.new(active_seat, player.hand[0], PlayCardCommand.DestinationType.RIVER)
	var play_res = engine.execute_command(play_cmd)
	assert_false(play_res.is_valid, "QA-06: 游戏结束后出牌命令必须被拦截")
	assert_equal(play_res.error_code, &"ERR_GAME_OVER", "QA-06: 出牌拦截错误码必须为 ERR_GAME_OVER")

	# 3. 尝试执行合成宝石命令 (CraftJewelCommand)
	var craft_cmd = CraftJewelCommand.new(active_seat, RuleEngine.RECIPE_BASIC_2, [player.hand[0], player.hand[1]])
	var craft_res = engine.execute_command(craft_cmd)
	assert_false(craft_res.is_valid, "QA-06: 游戏结束后合成宝石命令必须被拦截")
	assert_equal(craft_res.error_code, &"ERR_GAME_OVER", "QA-06: 合成宝石拦截错误码必须为 ERR_GAME_OVER")

	# 4. 尝试执行传牌命令 (GiveCardCommand)
	var target_seat = (active_seat + 1) % 3
	var give_cmd = GiveCardCommand.new(active_seat, target_seat, player.hand[0])
	var give_res = engine.execute_command(give_cmd)
	assert_false(give_res.is_valid, "QA-06: 游戏结束后传牌命令必须被拦截")
	assert_equal(give_res.error_code, &"ERR_GAME_OVER", "QA-06: 传牌拦截错误码必须为 ERR_GAME_OVER")
