# 【QA 独立验收与极端边界打压套件】Task #78 结算UI-文字错误与动态适配重塑
# 依据 docs/designer/SPEC_Task_78_Settlement_UI_Wording.md 规范定本进行独立验收
class_name TestQATask78SettlementWordingAcceptance
extends TestCase

const PREFAB_GAME_OVER := preload("res://scenes/ui/GameOverDialog.tscn")

func _init() -> void:
	super._init("【QA-78】结算UI文字自适应、母本目标对齐与导航流转独立验收套件")

func run_tests() -> void:
	await test_qa_78_01_mode_wording_strict_isolation_stress()
	await test_qa_78_02_stage_target_tokens_alignment_all_stages()
	await test_qa_78_03_stage_unlock_chain_and_stage_f_grand_finale()
	await test_qa_78_04_defeat_attribution_and_ui_state_isolation()
	await test_qa_78_05_mastery_rating_matrix_and_boundary_stress()
	await test_qa_78_06_navigation_buttons_and_signal_dispatch()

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

## -----------------------------------------------------------------------------
## QA-78-01: 单人魔像 vs 多人传牌语境 100% 隔离与高频混杂切换打压
## -----------------------------------------------------------------------------
func test_qa_78_01_mode_wording_strict_isolation_stress() -> void:
	print("\n>>> [QA-78-01] 模式表彰文案 100% 语境隔离与高频混杂切换打压")
	var dialog: GameOverDialog = PREFAB_GAME_OVER.instantiate()
	await _mount_scene(dialog)

	# 20 轮连续高频模式交替渲染打压，确保无状态残留与串味
	for i in range(20):
		var is_solo := (i % 2 == 0)
		if is_solo:
			# 单人魔像模式
			var cfg := StageRunConfig.create_solo_golems("STAGE_A")
			var ctx := SettlementContext.create_context(true, cfg, 15 + (i % 5), 4)
			dialog.show_victory_context(ctx)

			assert_true(dialog.desc_label.text.contains("炼金术士"), "轮次 %d: 单人模式必须包含 '炼金术士'" % i)
			assert_true(dialog.desc_label.text.contains("阿尔法、贝塔、伽马三台魔像"), "轮次 %d: 单人模式必须包含三台魔像名" % i)
			assert_false(dialog.desc_label.text.contains("探险者"), "轮次 %d: 单人模式严禁出现 '探险者'" % i)
			assert_false(dialog.desc_label.text.contains("传递生命卡牌"), "轮次 %d: 单人模式严禁出现 '传递生命卡牌'" % i)
		else:
			# 多人传牌模式 (测试 2~4 人动态人数)
			var p_count := 2 + (i % 3)
			var cfg := StageRunConfig.create_multiplayer(p_count, "STAGE_A")
			var ctx := SettlementContext.create_context(true, cfg, 18 + (i % 5), 4)
			dialog.show_victory_context(ctx)

			var expected_phrase := "%d 位探险者同心协力、默契传递生命卡牌" % p_count
			assert_true(dialog.desc_label.text.contains(expected_phrase), "轮次 %d: 多人模式必须包含 '%s'" % [i, expected_phrase])
			assert_false(dialog.desc_label.text.contains("魔像"), "轮次 %d: 多人模式严禁出现 '魔像'" % i)
			assert_false(dialog.desc_label.text.contains("炼金术士"), "轮次 %d: 多人模式严禁出现 '炼金术士'" % i)
			assert_false(dialog.desc_label.text.contains("阿尔法"), "轮次 %d: 多人模式严禁出现 '阿尔法'" % i)

	await _unmount_and_free(dialog)

## -----------------------------------------------------------------------------
## QA-78-02: 全关卡 (Stage A~F) 母本目标代币 (星星 vs 钥匙) 100% 对齐打压
## -----------------------------------------------------------------------------
func test_qa_78_02_stage_target_tokens_alignment_all_stages() -> void:
	print("\n>>> [QA-78-02] 全关卡 (Stage A~F) 目标代币与母本严格对齐打压")
	var dialog: GameOverDialog = PREFAB_GAME_OVER.instantiate()
	await _mount_scene(dialog)

	var stages: Array[String] = ["STAGE_A", "STAGE_B", "STAGE_C", "STAGE_D", "STAGE_E", "STAGE_F"]
	for st_id in stages:
		var cfg := StageRunConfig.create_solo_golems(st_id)
		var ctx := SettlementContext.create_context(true, cfg, 16, 4)
		dialog.show_victory_context(ctx)

		if st_id == "STAGE_A":
			# Stage A 必须是黄金星星
			assert_true(dialog.stats_label.text.contains("黄金星星 4/4"), "Stage A 描述必须为 '黄金星星 4/4'")
			assert_false(dialog.stats_label.text.contains("古老钥匙"), "Stage A 绝对严禁出现 '古老钥匙'")
			if dialog.matrix_target_val:
				assert_true(dialog.matrix_target_val.text.contains("★ 4/4"), "Stage A 战绩矩阵必须显示 '★ 4/4'")
				assert_false(dialog.matrix_target_val.text.contains("🗝"), "Stage A 战绩矩阵严禁显示钥匙图标")
		else:
			# Stage B ~ F 必须是古老钥匙
			assert_true(dialog.stats_label.text.contains("古老钥匙 4/4"), "%s 描述必须为 '古老钥匙 4/4'" % st_id)
			assert_false(dialog.stats_label.text.contains("黄金星星"), "%s 绝对严禁出现 '黄金星星'" % st_id)
			if dialog.matrix_target_val:
				assert_true(dialog.matrix_target_val.text.contains("🗝 4/4"), "%s 战绩矩阵必须显示 '🗝 4/4'" % st_id)
				assert_false(dialog.matrix_target_val.text.contains("★"), "%s 战绩矩阵严禁显示星星图标" % st_id)

	await _unmount_and_free(dialog)

## -----------------------------------------------------------------------------
## QA-78-03: 关卡链式解锁横幅与 Stage F 终局伟业达成闭环打压
## -----------------------------------------------------------------------------
func test_qa_78_03_stage_unlock_chain_and_stage_f_grand_finale() -> void:
	print("\n>>> [QA-78-03] 关卡链式解锁横幅与 Stage F 终局伟业达成闭环打压")
	var dialog: GameOverDialog = PREFAB_GAME_OVER.instantiate()
	await _mount_scene(dialog)

	var stages_info: Array[Dictionary] = [
		{"current": "STAGE_A", "next_expected": "STAGE_B", "next_code": "Stage B", "next_title": "幽灵镇", "is_final": false},
		{"current": "STAGE_B", "next_expected": "STAGE_C", "next_code": "Stage C", "next_title": "迷宫", "is_final": false},
		{"current": "STAGE_C", "next_expected": "STAGE_D", "next_code": "Stage D", "next_title": "守门人", "is_final": false},
		{"current": "STAGE_D", "next_expected": "STAGE_E", "next_code": "Stage E", "next_title": "寂静", "is_final": false},
		{"current": "STAGE_E", "next_expected": "STAGE_F", "next_code": "Stage F", "next_title": "龙之复苏", "is_final": false},
		{"current": "STAGE_F", "next_expected": "", "next_code": "", "next_title": "", "is_final": true}
	]

	for item in stages_info:
		var st_id: String = item["current"]
		var cfg := StageRunConfig.create_solo_golems(st_id)
		var ctx := SettlementContext.create_context(true, cfg, 20, 4)
		dialog.show_victory_context(ctx)

		if not item["is_final"]:
			# 中间关卡：必须显示解锁提示与前往下一关按钮
			assert_true(dialog.unlock_notice_label.visible, "%s 通关解锁横幅必须可见" % st_id)
			assert_true(dialog.unlock_notice_label.text.contains(item["next_title"]), "%s 解锁横幅必须包含 '%s'" % [st_id, item["next_title"]])
			assert_true(dialog.unlock_notice_label.text.contains("暗金锁链已粉碎"), "%s 解锁横幅必须包含暗金锁链粉碎" % st_id)
			assert_true(dialog.next_stage_btn.visible, "%s 通关后 '前往下一关' 按钮必须可见" % st_id)
			assert_true(dialog.next_stage_btn.text.contains(item["next_code"]), "%s 下一关按钮必须标明 '%s'" % [st_id, item["next_code"]])
			assert_equal(dialog.current_next_stage_id, item["next_expected"], "%s 下一关 ID 必须为 '%s'" % [st_id, item["next_expected"]])
		else:
			# 终局关卡 Stage F：全章节通关，必须展示传奇伟业并隐藏下一关按钮
			assert_true(dialog.unlock_notice_label.visible, "Stage F 通关解锁横幅必须可见")
			assert_true(dialog.unlock_notice_label.text.contains("👑 传奇伟业达成：永恒战役全章节通关！"), "Stage F 必须展示传奇伟业达成文案")
			assert_true(dialog.unlock_notice_label.text.contains("传奇守护者"), "Stage F 必须赞誉传奇守护者")
			assert_false(dialog.next_stage_btn.visible, "全章节通关后 '前往下一关' 按钮必须绝对隐藏！")
			assert_equal(dialog.current_next_stage_id, "", "Stage F 下一关 ID 必须为空")

	await _unmount_and_free(dialog)

## -----------------------------------------------------------------------------
## QA-78-04: 严谨失败归因与多模式状态分流打压
## -----------------------------------------------------------------------------
func test_qa_78_04_defeat_attribution_and_ui_state_isolation() -> void:
	print("\n>>> [QA-78-04] 严谨失败归因与多模式状态分流打压")
	var dialog: GameOverDialog = PREFAB_GAME_OVER.instantiate()
	await _mount_scene(dialog)

	# 4.1 单人死锁
	var solo_cfg := StageRunConfig.create_solo_golems("STAGE_A")
	var solo_lock := SettlementContext.create_context(false, solo_cfg, 14, 1, "NO_VALID_PLAY")
	dialog.show_defeat_context(solo_lock)

	assert_true(dialog.title_label.text.contains("阵线崩溃"), "失败标题必须为 '阵线崩溃'")
	assert_true(dialog.banner_label.text.contains("阵线瓦解"), "失败副标必须包含 '阵线瓦解'")
	assert_true(dialog.desc_label.text.contains("魔像席位手牌陷入规则死锁"), "单人死锁归因必须明确指向魔像席位")
	assert_false(dialog.desc_label.text.contains("探险者"), "单人失败严禁出现 '探险者'")
	assert_false(dialog.next_stage_btn.visible, "失败状态严禁显示 '前往下一关' 按钮")
	assert_false(dialog.unlock_notice_label.visible, "失败状态严禁显示解锁提示")
	assert_equal(dialog.restart_btn.text, "↺ 重新挑战", "失败状态重启按钮必须为 '重新挑战'")

	# 4.2 多人死锁
	var multi_cfg := StageRunConfig.create_multiplayer(3, "STAGE_A")
	var multi_lock := SettlementContext.create_context(false, multi_cfg, 14, 1, "NO_VALID_PLAY")
	dialog.show_defeat_context(multi_lock)

	assert_true(dialog.desc_label.text.contains("探险者手中无任何合法卡牌可打入场地"), "多人死锁归因必须指向探险者")
	assert_false(dialog.desc_label.text.contains("魔像"), "多人死锁绝对严禁出现 '魔像'")

	# 4.3 单人河流摸空
	var solo_empty := SettlementContext.create_context(false, solo_cfg, 12, 2, "RIVER_EXHAUSTED")
	dialog.show_defeat_context(solo_empty)
	assert_true(dialog.desc_label.text.contains("生命之河"), "单人摸空归因必须包含生命之河牌库")
	assert_true(dialog.desc_label.text.contains("终结卡牌"), "单人摸空归因必须包含终结卡牌")
	assert_false(dialog.desc_label.text.contains("探险者"), "单人摸空严禁出现探险者")

	# 4.4 多人河流摸空
	var multi_empty := SettlementContext.create_context(false, multi_cfg, 12, 2, "RIVER_EXHAUSTED")
	dialog.show_defeat_context(multi_empty)
	assert_true(dialog.desc_label.text.contains("终结之蚀"), "多人摸空归因必须包含终结之蚀")
	assert_true(dialog.desc_label.text.contains("反噬"), "多人摸空归因必须包含反噬")
	assert_false(dialog.desc_label.text.contains("魔像"), "多人摸空严禁出现魔像")

	# 4.5 单人心心耗尽
	var solo_hearts := SettlementContext.create_context(false, solo_cfg, 10, 0, "PASS_LIMIT_EXCEEDED")
	dialog.show_defeat_context(solo_hearts)
	assert_true(dialog.desc_label.text.contains("公共心心代币全部耗尽"), "单人心心耗尽必须明确说明公共心心代币耗尽")
	assert_false(dialog.desc_label.text.contains("探险者"), "单人心心耗尽严禁出现探险者")

	# 4.6 多人心心耗尽
	var multi_hearts := SettlementContext.create_context(false, multi_cfg, 10, 0, "PASS_LIMIT_EXCEEDED")
	dialog.show_defeat_context(multi_hearts)
	assert_true(dialog.desc_label.text.contains("团队公共心心代币归零"), "多人心心耗尽必须包含团队公共心心代币归零")
	assert_false(dialog.desc_label.text.contains("魔像"), "多人心心耗尽严禁出现魔像")

	await _unmount_and_free(dialog)

## -----------------------------------------------------------------------------
## QA-78-05: 四维战绩矩阵与评级阶梯极限边界打压
## -----------------------------------------------------------------------------
func test_qa_78_05_mastery_rating_matrix_and_boundary_stress() -> void:
	print("\n>>> [QA-78-05] 四维战绩矩阵与评级阶梯极限边界打压")
	var dialog: GameOverDialog = PREFAB_GAME_OVER.instantiate()
	await _mount_scene(dialog)

	var cfg := StageRunConfig.create_solo_golems("STAGE_A")

	# 边界回合验证：1, 18, 19, 25, 26, 35, 36, 100
	var boundary_test_cases: Array[Dictionary] = [
		{"turns": 1, "expected_rank": "S", "expected_title": "至臻神契"},
		{"turns": 18, "expected_rank": "S", "expected_title": "至臻神契"},
		{"turns": 19, "expected_rank": "A", "expected_title": "超卓协同"},
		{"turns": 25, "expected_rank": "A", "expected_title": "超卓协同"},
		{"turns": 26, "expected_rank": "B", "expected_title": "坚韧探求"},
		{"turns": 35, "expected_rank": "B", "expected_title": "坚韧探求"},
		{"turns": 36, "expected_rank": "C", "expected_title": "险象环生"},
		{"turns": 100, "expected_rank": "C", "expected_title": "险象环生"}
	]

	for tc in boundary_test_cases:
		var turns: int = tc["turns"]
		var ctx := SettlementContext.create_context(true, cfg, turns, 4)
		dialog.show_victory_context(ctx)

		assert_equal(ctx.rank_letter, tc["expected_rank"], "回合 %d 评级必须为 %s" % [turns, tc["expected_rank"]])
		assert_equal(ctx.rank_title, tc["expected_title"], "回合 %d 称号必须为 %s" % [turns, tc["expected_title"]])
		if dialog.matrix_turns_val:
			assert_true(dialog.matrix_turns_val.text.contains("%d 回合" % turns), "矩阵回合数必须显示 '%d 回合'" % turns)
		if dialog.matrix_rank_val:
			assert_true(dialog.matrix_rank_val.text.contains("RANK %s" % tc["expected_rank"]), "矩阵 Rank 必须显示 'RANK %s'" % tc["expected_rank"])

	# 难度全覆盖验证 (NOVICE, STANDARD, VETERAN, EXPERT)
	var diff_map: Dictionary = {
		StageRunConfig.Difficulty.NOVICE: "新手",
		StageRunConfig.Difficulty.STANDARD: "标准",
		StageRunConfig.Difficulty.VETERAN: "资深",
		StageRunConfig.Difficulty.EXPERT: "专业"
	}
	for diff in diff_map.keys():
		var d_cfg := StageRunConfig.create_solo_golems("STAGE_A")
		d_cfg.difficulty = diff
		# 如果是 EXPERT，即使 50 回合也必须保底 Rank S
		var turns_val: int = 50 if diff == StageRunConfig.Difficulty.EXPERT else 20
		var d_ctx := SettlementContext.create_context(true, d_cfg, turns_val, 4)
		dialog.show_victory_context(d_ctx)

		var expected_diff_str: String = diff_map[diff]
		if dialog.matrix_diff_val:
			assert_true(dialog.matrix_diff_val.text.contains(expected_diff_str), "难度展示必须包含 '%s'" % expected_diff_str)
		if diff == StageRunConfig.Difficulty.EXPERT:
			assert_equal(d_ctx.rank_letter, "S", "EXPERT 难度下 50 回合仍必须保底 Rank S")

	await _unmount_and_free(dialog)

## -----------------------------------------------------------------------------
## QA-78-06: 导航按钮操作与信号发射生命周期打压
## -----------------------------------------------------------------------------
func test_qa_78_06_navigation_buttons_and_signal_dispatch() -> void:
	print("\n>>> [QA-78-06] 导航按钮交互与信号发射生命周期打压")
	var dialog: GameOverDialog = PREFAB_GAME_OVER.instantiate()
	await _mount_scene(dialog)

	var flags := {
		"next_stage_received": "",
		"restart_received": false,
		"stage_select_received": false,
		"stress_count": 0
	}

	dialog.next_stage_requested.connect(func(id: String): 
		flags["next_stage_received"] = id
		flags["stress_count"] += 1
	)
	dialog.restart_requested.connect(func(): flags["restart_received"] = true)
	dialog.stage_select_requested.connect(func(): flags["stage_select_received"] = true)

	# 6.1 验证前往下一关按钮信号与参数
	var cfg := StageRunConfig.create_solo_golems("STAGE_A")
	var ctx := SettlementContext.create_context(true, cfg, 16, 4)
	dialog.show_victory_context(ctx)

	assert_true(dialog.next_stage_btn.visible, "下一关按钮必须可见")
	dialog.next_stage_btn.pressed.emit()
	assert_equal(flags["next_stage_received"], "STAGE_B", "点击下一关按钮必须发射 next_stage_requested 并携带 'STAGE_B'")

	# 6.2 验证再战一局信号
	dialog.restart_btn.pressed.emit()
	assert_true(flags["restart_received"], "点击再战一局必须发射 restart_requested")

	# 6.3 验证返回大地图信号
	dialog.stage_select_btn.pressed.emit()
	assert_true(flags["stage_select_received"], "点击返回大地图必须发射 stage_select_requested")

	# 6.4 快速连续点击 10 次防重入打压
	flags["stress_count"] = 0
	for i in range(10):
		dialog.next_stage_btn.pressed.emit()
	assert_equal(flags["stress_count"], 10, "连续 10 次点击平稳触发，无野指针或空引用")

	await _unmount_and_free(dialog)
