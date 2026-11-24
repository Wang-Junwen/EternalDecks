# 【任务 #78】结算UI-文字错误与动态适配重塑专属测试
# 验证模式文案隔离、关卡母本目标与解锁适配、严谨失败归因、四维战绩矩阵与快捷关卡跃迁
extends "res://tests/framework/test_case.gd"

const PREFAB_GAME_OVER := preload("res://scenes/ui/GameOverDialog.tscn")

func _init() -> void:
	super("【任务 #78】结算UI-文字错误与动态适配重塑专属测试")

func run_tests() -> void:
	await test_mode_adaptive_victory_wording()
	await test_stage_objective_tokens_and_unlock_banner()
	await test_mode_adaptive_defeat_attribution()
	await test_mastery_rating_matrix()
	await test_action_navigation_and_signals()
	await test_backward_compatibility()

func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame
	return node

func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

# ------------------------------------------------------------------------------
# 1. 验证模式动态表彰文案引擎 (单人魔像 vs 多人传牌)
# ------------------------------------------------------------------------------
func test_mode_adaptive_victory_wording() -> void:
	print("  >>> 子测试 1: 模式动态表彰文案引擎（单人魔像与多人传牌语境彻底隔离）")
	var dialog: GameOverDialog = PREFAB_GAME_OVER.instantiate()
	await _mount_scene(dialog)

	# 1.1 单人模式通关 Stage A
	var solo_cfg := StageRunConfig.create_solo_golems("STAGE_A")
	var solo_ctx := SettlementContext.create_context(true, solo_cfg, 16, 4)
	dialog.show_victory_context(solo_ctx)

	assert_true(dialog.visible, "弹窗必须显示")
	assert_true(dialog.desc_label.text.contains("炼金术士"), "单人模式通关评语必须包含 '炼金术士'")
	assert_true(dialog.desc_label.text.contains("阿尔法、贝塔、伽马三台魔像"), "单人模式必须包含三台魔像名称")
	assert_false(dialog.desc_label.text.contains("探险者"), "单人模式严禁出现 '探险者' 字样")
	assert_true(dialog.banner_label.text.contains("自然之星"), "Banner 必须包含关卡中文名")
	assert_true(dialog.banner_label.text.contains("Stage A"), "Banner 必须包含 Stage A")

	# 1.2 多人 4 人传牌模式通关 Stage A
	var multi_cfg := StageRunConfig.create_multiplayer(4, "STAGE_A")
	var multi_ctx := SettlementContext.create_context(true, multi_cfg, 18, 4)
	dialog.show_victory_context(multi_ctx)

	assert_true(dialog.desc_label.text.contains("4 位探险者同心协力、默契传递生命卡牌"), "4 人模式必须明确指出 '4 位探险者同心协力、默契传递生命卡牌'")
	assert_false(dialog.desc_label.text.contains("三位魔像默契协同"), "多人模式绝对严禁出现 '三位魔像默契协同' 旧文案！")
	assert_false(dialog.desc_label.text.contains("魔像席位"), "多人模式绝对严禁出现 '魔像席位'")

	# 1.3 多人 2 人模式通关 Stage B
	var multi2_cfg := StageRunConfig.create_multiplayer(2, "STAGE_B")
	var multi2_ctx := SettlementContext.create_context(true, multi2_cfg, 22, 4)
	dialog.show_victory_context(multi2_ctx)

	assert_true(dialog.desc_label.text.contains("2 位探险者"), "2 人模式必须明确指出 '2 位探险者'")
	assert_true(dialog.desc_label.text.contains("幽灵钥匙"), "Stage B 多人通关评语必须包含 '幽灵钥匙'")

	await _unmount_and_free(dialog)

# ------------------------------------------------------------------------------
# 2. 验证关卡母本目标与解锁适配 (Stage A 星星 vs Stage B~F 钥匙)
# ------------------------------------------------------------------------------
func test_stage_objective_tokens_and_unlock_banner() -> void:
	print("  >>> 子测试 2: 关卡母本目标代币（星星 vs 钥匙）与下一关解锁横幅")
	var dialog: GameOverDialog = PREFAB_GAME_OVER.instantiate()
	await _mount_scene(dialog)

	# 2.1 Stage A 目标统计为黄金星星
	var cfg_a := StageRunConfig.create_solo_golems("STAGE_A")
	var ctx_a := SettlementContext.create_context(true, cfg_a, 15, 4)
	dialog.show_victory_context(ctx_a)

	assert_true(dialog.stats_label.text.contains("黄金星星 4/4"), "Stage A 目标必须明确为 '黄金星星 4/4'")
	assert_true(dialog.unlock_notice_label.text.contains("【Stage B - 幽灵镇】"), "Stage A 通关必须提示解锁 Stage B - 幽灵镇")
	assert_true(dialog.next_stage_btn.visible, "通关 Stage A 后 '前往下一关' 按钮必须可见")
	assert_true(dialog.next_stage_btn.text.contains("Stage B"), "前往下一关按钮应标明 Stage B")

	# 2.2 Stage B 目标统计为古老钥匙
	var cfg_b := StageRunConfig.create_solo_golems("STAGE_B")
	var ctx_b := SettlementContext.create_context(true, cfg_b, 20, 4)
	dialog.show_victory_context(ctx_b)

	assert_true(dialog.stats_label.text.contains("古老钥匙 4/4"), "Stage B 目标必须严格为 '古老钥匙 4/4'，严禁误显星星！")
	assert_false(dialog.stats_label.text.contains("黄金星星"), "Stage B 严禁出现黄金星星")
	assert_true(dialog.unlock_notice_label.text.contains("【Stage C - 迷宫】"), "Stage B 通关必须提示解锁 Stage C - 迷宫")

	# 2.3 Stage F 通关终局伟业达成
	var cfg_f := StageRunConfig.create_solo_golems("STAGE_F")
	var ctx_f := SettlementContext.create_context(true, cfg_f, 28, 4)
	dialog.show_victory_context(ctx_f)

	assert_true(dialog.unlock_notice_label.text.contains("传奇伟业达成"), "Stage F 通关必须展示 '传奇伟业达成' 终极大捷文案")
	assert_true(dialog.unlock_notice_label.text.contains("全章节通关"), "必须提示全章节通关")
	assert_false(dialog.next_stage_btn.visible, "全章节通关后 '前往下一关' 按钮必须自动隐藏")

	await _unmount_and_free(dialog)

# ------------------------------------------------------------------------------
# 3. 验证严谨失败归因动态分流 (死锁/河流摸空/心心耗尽)
# ------------------------------------------------------------------------------
func test_mode_adaptive_defeat_attribution() -> void:
	print("  >>> 子测试 3: 严谨失败归因动态分流（死锁/河流枯竭/传牌断裂）")
	var dialog: GameOverDialog = PREFAB_GAME_OVER.instantiate()
	await _mount_scene(dialog)

	# 3.1 单人模式死锁
	var solo_cfg := StageRunConfig.create_solo_golems("STAGE_A")
	var solo_ctx := SettlementContext.create_context(false, solo_cfg, 12, 0, "NO_VALID_PLAY")
	dialog.show_defeat_context(solo_ctx)

	assert_true(dialog.title_label.text.contains("阵线崩溃"), "失败标题必须为阵线崩溃")
	assert_true(dialog.desc_label.text.contains("魔像席位手牌陷入规则死锁"), "单人死锁归因必须指出魔像席位规则死锁")
	assert_false(dialog.desc_label.text.contains("探险者"), "单人失败不可出现探险者")

	# 3.2 多人模式死锁
	var multi_cfg := StageRunConfig.create_multiplayer(3, "STAGE_A")
	var multi_ctx := SettlementContext.create_context(false, multi_cfg, 14, 0, "NO_VALID_PLAY")
	dialog.show_defeat_context(multi_ctx)

	assert_true(dialog.desc_label.text.contains("探险者手中无任何合法卡牌可打入场地"), "多人死锁归因必须指出探险者手中无合法卡牌")
	assert_false(dialog.desc_label.text.contains("魔像"), "多人失败绝对严禁出现魔像字眼")

	# 3.3 河流摸空见底
	var river_ctx := SettlementContext.create_context(false, multi_cfg, 10, 0, "RIVER_EXHAUSTED")
	dialog.show_defeat_context(river_ctx)
	assert_true(dialog.desc_label.text.contains("终结之蚀"), "多人河流摸空归因必须包含终结之蚀反噬")

	# 3.4 失败状态下按钮与解锁横幅隐藏
	assert_false(dialog.next_stage_btn.visible, "失败状态下绝不可显示前往下一关按钮")
	assert_false(dialog.unlock_notice_label.visible, "失败状态下绝不可显示解锁提示")
	assert_equal(dialog.restart_btn.text, "↺ 重新挑战", "失败状态下重启按钮文案应为 '重新挑战'")

	await _unmount_and_free(dialog)

# ------------------------------------------------------------------------------
# 4. 验证四维战绩评价系统 (Rank S / A / B / C)
# ------------------------------------------------------------------------------
func test_mastery_rating_matrix() -> void:
	print("  >>> 子测试 4: 四维战绩评价矩阵与 Rank 梯度计算")
	var dialog: GameOverDialog = PREFAB_GAME_OVER.instantiate()
	await _mount_scene(dialog)

	var cfg := StageRunConfig.create_solo_golems("STAGE_A")

	# 4.1 Rank S: 回合 <= 18
	var ctx_s := SettlementContext.create_context(true, cfg, 16, 4)
	dialog.show_victory_context(ctx_s)
	assert_equal(ctx_s.rank_letter, "S", "16 回合应评定为 Rank S")
	assert_equal(ctx_s.rank_title, "至臻神契", "Rank S 称号应为至臻神契")
	if dialog.matrix_rank_val:
		assert_true(dialog.matrix_rank_val.text.contains("RANK S"), "四列矩阵应显示 RANK S")

	# 4.2 Rank A: 回合 19 ~ 25
	var ctx_a := SettlementContext.create_context(true, cfg, 22, 4)
	assert_equal(ctx_a.rank_letter, "A", "22 回合应评定为 Rank A")
	assert_equal(ctx_a.rank_title, "超卓协同", "Rank A 称号应为超卓协同")

	# 4.3 Rank B: 回合 26 ~ 35
	var ctx_b := SettlementContext.create_context(true, cfg, 30, 4)
	assert_equal(ctx_b.rank_letter, "B", "30 回合应评定为 Rank B")
	assert_equal(ctx_b.rank_title, "坚韧探求", "Rank B 称号应为坚韧探求")

	# 4.4 Rank C: 回合 > 35
	var ctx_c := SettlementContext.create_context(true, cfg, 38, 4)
	assert_equal(ctx_c.rank_letter, "C", "38 回合应评定为 Rank C")
	assert_equal(ctx_c.rank_title, "险象环生", "Rank C 称号应为险象环生")

	# 4.5 专业模式 Expert 即使回合多也保底 Rank S
	var exp_cfg := StageRunConfig.create_solo_golems("STAGE_A")
	exp_cfg.difficulty = StageRunConfig.Difficulty.EXPERT
	var ctx_exp := SettlementContext.create_context(true, exp_cfg, 25, 4)
	assert_equal(ctx_exp.rank_letter, "S", "Expert 模式通关保底评定为 Rank S")

	await _unmount_and_free(dialog)

# ------------------------------------------------------------------------------
# 5. 验证导航按钮操作与信号发射
# ------------------------------------------------------------------------------
func test_action_navigation_and_signals() -> void:
	print("  >>> 子测试 5: 导航按钮操作与信号发射闭环")
	var dialog: GameOverDialog = PREFAB_GAME_OVER.instantiate()
	await _mount_scene(dialog)

	var cfg := StageRunConfig.create_solo_golems("STAGE_A")
	var ctx := SettlementContext.create_context(true, cfg, 15, 4)
	dialog.show_victory_context(ctx)

	var flags := {
		"restarted": false,
		"stage_selected": false,
		"next_stage_id": ""
	}

	dialog.restart_requested.connect(func(): flags["restarted"] = true)
	dialog.stage_select_requested.connect(func(): flags["stage_selected"] = true)
	dialog.next_stage_requested.connect(func(id: String): flags["next_stage_id"] = id)

	# 触发再战一局
	dialog.restart_btn.pressed.emit()
	assert_true(flags["restarted"], "点击 restart_btn 必须发射 restart_requested 信号")

	# 触发关卡大地图
	dialog.stage_select_btn.pressed.emit()
	assert_true(flags["stage_selected"], "点击 stage_select_btn 必须发射 stage_select_requested 信号")

	# 触发下一关卡
	dialog.next_stage_btn.pressed.emit()
	assert_equal(flags["next_stage_id"], "STAGE_B", "点击 next_stage_btn 必须发射 next_stage_requested 且附带 'STAGE_B'")

	await _unmount_and_free(dialog)

# ------------------------------------------------------------------------------
# 6. 验证向后兼容旧代码签名
# ------------------------------------------------------------------------------
func test_backward_compatibility() -> void:
	print("  >>> 子测试 6: 向后兼容性验证（旧版 show_victory 与 show_defeat 正常运作）")
	var dialog: GameOverDialog = PREFAB_GAME_OVER.instantiate()
	await _mount_scene(dialog)

	# 旧签名调用
	dialog.show_victory(12, 4)
	assert_true(dialog.visible, "旧接口 show_victory 调用后必须可见")
	assert_true(dialog.title_label.text.contains("战役"), "必须更新标题")
	assert_true(dialog.stats_label.text.contains("4/4"), "必须更新战绩文本")

	dialog.show_defeat("自定义失败原因测试", 10)
	assert_true(dialog.visible, "旧接口 show_defeat 调用后必须可见")
	assert_true(dialog.desc_label.text.contains("自定义失败原因测试"), "必须包含传入的失败原因")

	await _unmount_and_free(dialog)
