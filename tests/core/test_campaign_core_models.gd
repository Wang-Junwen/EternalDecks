class_name TestCampaignCoreModels
extends TestCase

## 核心数据模型与战役配置专项单元测试 (零 UI 依赖)

const StageRunConfig = preload("res://scripts/core/models/StageRunConfig.gd")
const CampaignProgress = preload("res://scripts/core/models/CampaignProgress.gd")
const GameEngine = preload("res://scripts/core/engine/GameEngine.gd")
const GameState = preload("res://scripts/core/models/GameState.gd")

func _init() -> void:
	super._init("核心数据模型与战役配置专项测试")

func run_tests() -> void:
	test_stage_run_config_difficulty()
	test_campaign_progress_lifecycle()
	test_game_engine_difficulty_initialization()

func test_stage_run_config_difficulty() -> void:
	print("  >>> 子测试: StageRunConfig 难度枚举与联合参数计算")

	# 1. 枚举与基础常态断言
	assert_equal(StageRunConfig.Difficulty.NOVICE, 0, "Difficulty.NOVICE 应为 0")
	assert_equal(StageRunConfig.Difficulty.STANDARD, 1, "Difficulty.STANDARD 应为 1")
	assert_equal(StageRunConfig.Difficulty.VETERAN, 2, "Difficulty.VETERAN 应为 2")
	assert_equal(StageRunConfig.Difficulty.EXPERT, 3, "Difficulty.EXPERT 应为 3")
	assert_equal(StageRunConfig.ADVANCED, StageRunConfig.Difficulty.VETERAN, "ADVANCED 别名应等价于 VETERAN")

	# 2. 新手难度 (NOVICE) 联合参数断言
	# 2.1 单人魔像新手
	var solo_cfg = StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	assert_equal(solo_cfg.difficulty, StageRunConfig.Difficulty.NOVICE, "单人魔像默认应为 NOVICE 难度")
	assert_equal(solo_cfg.initial_hearts, 3, "新手难度初始心心应为 3 颗")
	assert_equal(solo_cfg.max_hearts, 3, "新手难度心心上限应为 3 颗")
	assert_equal(solo_cfg.total_jewels_in_bank, 6, "单人魔像应为 6 颗稀缺宝石")
	assert_equal(solo_cfg.removed_eternals_count, 0, "新手难度不应移除永恒者")
	assert_true(solo_cfg.has_r_cards_pool, "新手难度应包含神鹿 R 牌")
	assert_false(solo_cfg.dynamic_terrain_middle, "新手难度中层应为静态地形")
	assert_false(solo_cfg.dynamic_terrain_bottom, "新手难度下层应为静态地形")

	# 2.2 本地多人合作 2人/3人/4人新手
	var mp2_cfg = StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	assert_equal(mp2_cfg.player_count, 2, "2人局人数为 2")
	assert_equal(mp2_cfg.total_jewels_in_bank, 8, "2人局工坊应配置 8 颗宝石")
	assert_equal(mp2_cfg.starting_deck_size, 7, "2人局起始牌库深度应为 7 张")
	assert_equal(mp2_cfg.initial_hearts, 3, "2人局新手难度初始心心应为 3 颗")

	var mp3_cfg = StageRunConfig.create_multiplayer(3, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	assert_equal(mp3_cfg.total_jewels_in_bank, 6, "3人局工坊应配置 6 颗宝石")
	assert_equal(mp3_cfg.initial_hearts, 3, "3人局新手难度初始心心应为 3 颗")

	var mp4_cfg = StageRunConfig.create_multiplayer(4, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	assert_equal(mp4_cfg.total_jewels_in_bank, 8, "4人局工坊应配置 8 颗宝石")
	assert_equal(mp4_cfg.initial_hearts, 3, "4人局新手难度初始心心应为 3 颗")

	# 3. 难度梯度对比 (资深/专业)
	var vet_cfg = StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.VETERAN)
	assert_equal(vet_cfg.initial_hearts, 2, "资深难度初始心心应为 2 颗")
	assert_equal(vet_cfg.max_hearts, 2, "资深难度心心上限应为 2 颗")
	assert_true(vet_cfg.dynamic_terrain_middle, "资深难度中层应为动态地形")
	assert_true(vet_cfg.dynamic_terrain_bottom, "资深难度下层应为动态地形")

	var exp_cfg = StageRunConfig.create_multiplayer(3, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.EXPERT)
	assert_equal(exp_cfg.initial_hearts, 2, "专业难度初始心心应为 2 颗")
	assert_false(exp_cfg.has_r_cards_pool, "专业难度应剔除神鹿 R 牌奖池")

	# 4. 序列化与反序列化
	var serialized = solo_cfg.to_dict()
	assert_equal(serialized["difficulty"], int(StageRunConfig.Difficulty.NOVICE), "序列化难度字段匹配")
	var deserialized = StageRunConfig.from_dict(serialized)
	assert_equal(deserialized.difficulty, StageRunConfig.Difficulty.NOVICE, "反序列化难度枚举匹配")
	assert_equal(deserialized.initial_hearts, 3, "反序列化初始心心数匹配")

func test_campaign_progress_lifecycle() -> void:
	print("  >>> 子测试: CampaignProgress 战役解锁链与记录")

	# 1. 默认出厂进度断言
	var prog = CampaignProgress.create_default()
	assert_equal(prog.unlocked_stages.size(), 1, "初始解锁关卡数量应为 1")
	assert_true(prog.is_stage_unlocked("STAGE_A"), "STAGE_A 必须默认解锁")
	assert_false(prog.is_stage_unlocked("STAGE_B"), "STAGE_B 初始必须锁定")
	assert_false(prog.is_stage_unlocked("STAGE_C"), "STAGE_C 初始必须锁定")
	assert_false(prog.is_stage_unlocked("STAGE_D"), "STAGE_D 初始必须锁定")
	assert_false(prog.is_stage_unlocked("STAGE_E"), "STAGE_E 初始必须锁定")
	assert_false(prog.is_stage_unlocked("STAGE_F"), "STAGE_F 初始必须锁定")

	# 2. 前置判定
	assert_true(prog.can_unlock_stage("STAGE_A"), "STAGE_A 无前置依赖可解锁")
	assert_false(prog.can_unlock_stage("STAGE_B"), "STAGE_A 未通关时 STAGE_B 不可解锁")

	# 3. 胜利结算与线性解锁 Stage B
	var res_a = prog.record_stage_victory("STAGE_A", StageRunConfig.Difficulty.NOVICE, 2, 16)
	assert_true(res_a["cleared"], "通关结果应为 cleared")
	assert_equal(res_a["newly_unlocked"], "STAGE_B", "通关 STAGE_A 必须自动解锁 STAGE_B")
	assert_true(prog.is_stage_cleared("STAGE_A"), "STAGE_A 应处于已通关态")
	assert_true(prog.is_stage_unlocked("STAGE_B"), "STAGE_B 应已处于解锁态")
	assert_equal(prog.get_mastery_stars("STAGE_A"), 2, "STAGE_A 星级应记录为 2 星")
	assert_equal(prog.get_best_turns("STAGE_A"), 16, "STAGE_A 最佳回合应记录为 16")
	assert_equal(prog.get_highest_difficulty_name("STAGE_A"), "NOVICE", "最高难度应为 NOVICE")

	# 4. 再次更高难度与更好成绩通关刷新
	prog.record_stage_victory("STAGE_A", StageRunConfig.Difficulty.STANDARD, 3, 12)
	assert_equal(prog.get_mastery_stars("STAGE_A"), 3, "STAGE_A 星级应刷新为更高值 3 星")
	assert_equal(prog.get_best_turns("STAGE_A"), 12, "STAGE_A 最佳回合应刷新为更优值 12")
	assert_equal(prog.get_highest_difficulty_name("STAGE_A"), "STANDARD", "最高难度应更新为 STANDARD")

	# 5. 序列化与容错反序列化
	var dict_data = prog.to_dict()
	assert_true("STAGE_B" in dict_data["unlocked_stages"], "序列化包含已解锁关卡")
	var restored = CampaignProgress.from_dict(dict_data)
	assert_true(restored.is_stage_unlocked("STAGE_B"), "反序列化恢复解锁状态")
	assert_equal(restored.get_mastery_stars("STAGE_A"), 3, "反序列化恢复星级")

	# 损坏数据回退测试
	var corrupted_restored = CampaignProgress.from_dict({})
	assert_true(corrupted_restored.is_stage_unlocked("STAGE_A"), "损坏数据必须安全回退且 STAGE_A 解锁")

func test_game_engine_difficulty_initialization() -> void:
	print("  >>> 子测试: GameEngine 难度参数装配与资源池初始化")

	var engine = GameEngine.new()

	# 1. 使用新手难度 StageRunConfig 初始化
	var novice_cfg = StageRunConfig.create_multiplayer(3, &"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.NOVICE)
	var state = engine.initialize_stage_a(novice_cfg)

	assert_true(state != null, "GameState 不应为空")
	assert_equal(state.difficulty, StageRunConfig.Difficulty.NOVICE, "GameState 难度属性应为 NOVICE")
	assert_equal(state.resources.available_hearts, 3, "新手难度初始可用心心应为 3")
	assert_equal(state.resources.max_hearts, 3, "新手难度心心上限应为 3")
	assert_equal(state.resources.jewel_count, 6, "3人局新手难度宝石数应为 6")

	# 2. 使用资深难度 StageRunConfig 初始化
	var vet_cfg = StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.VETERAN)
	var vet_state = engine.initialize_stage_a(vet_cfg)

	assert_equal(vet_state.difficulty, StageRunConfig.Difficulty.VETERAN, "GameState 难度属性应为 VETERAN")
	assert_equal(vet_state.resources.available_hearts, 2, "资深难度初始可用心心应为 2")
	assert_equal(vet_state.resources.max_hearts, 2, "资深难度心心上限应为 2")

	# 3. 字典入参向后兼容与难度解析初始化
	var dict_input = {
		"mode": 1,
		"player_count": 2,
		"difficulty": "EXPERT"
	}
	var dict_state = engine.initialize_stage_a(dict_input)
	assert_equal(dict_state.difficulty, StageRunConfig.Difficulty.EXPERT, "字典入参解析难度应为 EXPERT")
	assert_equal(dict_state.resources.available_hearts, 2, "专业难度初始可用心心应为 2")
	assert_equal(dict_state.resources.jewel_count, 8, "2人局专业难度宝石数应为 8")
