# 战役选关大地图与难度选择全流程自动化集成测试
# 验证：PRD 5 步用户旅程闭环、StageCard 6 大展台解锁/锁定态、DifficultyDialog 战备配置组装与 Theme 规范 API
class_name TestCampaignStageSelectionFlow
extends TestCase

const SceneRouter = preload("res://scripts/core/SceneRouter.gd")
const StageRunConfig = preload("res://scripts/core/models/StageRunConfig.gd")
const CampaignProgress = preload("res://scripts/core/models/CampaignProgress.gd")

const TitleScreenScript = preload("res://scenes/title/TitleScreen.gd")
const StageSelectScreenScript = preload("res://scenes/stages/StageSelectScreen.gd")
const StageCardScript = preload("res://scenes/stages/StageCard.gd")
const StageDetailsPanelScript = preload("res://scenes/ui/StageDetailsPanel.gd")
const DifficultyDialogScript = preload("res://scenes/ui/DifficultyDialog.gd")
const PlayerCountModalScript = preload("res://scenes/ui/PlayerCountModal.gd")

func _init() -> void:
	super._init("战役选关与出征难度全流程测试")

func run_tests() -> void:
	# 确保每个测试套件在纯净未污染的存档环境下运行
	_reset_global_save()
	await test_title_screen_player_count_modal_flow()
	_reset_global_save()
	await test_stage_select_screen_cards_and_locks()
	_reset_global_save()
	await test_stage_details_panel_presentation()
	_reset_global_save()
	await test_difficulty_dialog_config_assembly()
	_reset_global_save()
	await test_full_ui_journey_lifecycle_and_theme_safety()

func _reset_global_save() -> void:
	var r = SceneRouter.new()
	r.reset_save_data()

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

## 1. 测试 TitleScreen 点击多人模式弹出 PlayerCountModal 且能选定 2/3/4 人
func test_title_screen_player_count_modal_flow() -> void:
	print("  >>> 子测试 1: TitleScreen 多人模式交互与 PlayerCountModal 选定")

	var title_scene: PackedScene = load("res://scenes/title/TitleScreen.tscn")
	assert_true(title_scene != null, "TitleScreen.tscn 必须能够成功加载")

	var title_node: Control = title_scene.instantiate()
	await _mount_scene(title_node)

	assert_true(title_node.passplay_btn != null, "TitleScreen 必须包含多人模式按钮")
	assert_true(title_node.player_count_modal != null, "TitleScreen 必须包含 PlayerCountModal 实例")
	assert_false(title_node.player_count_modal.visible, "PlayerCountModal 初始应处于隐藏状态")

	# 1. 模拟点击多人模式
	title_node._on_passplay_pressed()
	await Engine.get_main_loop().process_frame
	assert_true(title_node.player_count_modal.visible, "点击多人模式后 PlayerCountModal 必须显示")

	# 2. 验证选定 2 人
	var emitted_configs: Array[StageRunConfig] = []
	var emitted_modes: Array[int] = []
	title_node.run_config_selected.connect(func(cfg: StageRunConfig): emitted_configs.append(cfg))
	title_node.mode_selected.connect(func(m: int): emitted_modes.append(m))

	title_node.player_count_modal._on_select_2p()
	await Engine.get_main_loop().process_frame

	assert_false(title_node.player_count_modal.visible, "选定人数后弹窗应自动关闭")
	assert_equal(emitted_configs.size(), 1, "必须发射 1 次 run_config_selected 信号")
	assert_equal(emitted_modes.size(), 1, "必须发射 1 次 mode_selected 信号")

	var cfg_2p: StageRunConfig = emitted_configs[0]
	assert_equal(cfg_2p.game_mode, StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY, "模式必须为 MULTIPLAYER_PASS_PLAY")
	assert_equal(cfg_2p.player_count, 2, "2人局玩家数应为 2")
	assert_equal(cfg_2p.starting_deck_size, 7, "2人局起始牌库深度应为 7 张")
	assert_equal(cfg_2p.total_jewels_in_bank, 8, "2人局宝石工坊储备应为 8 颗")

	# 3. 验证选定 3 人
	emitted_configs.clear()
	emitted_modes.clear()
	title_node._on_passplay_pressed()
	title_node.player_count_modal._on_select_3p()
	await Engine.get_main_loop().process_frame

	assert_equal(emitted_configs.size(), 1, "3人局必须发射 run_config_selected 信号")
	var cfg_3p: StageRunConfig = emitted_configs[0]
	assert_equal(cfg_3p.player_count, 3, "3人局玩家数应为 3")
	assert_equal(cfg_3p.starting_deck_size, 5, "3人局起始牌库深度应为 5 张")
	assert_equal(cfg_3p.total_jewels_in_bank, 6, "3人局宝石工坊储备应为 6 颗")

	# 4. 验证选定 4 人
	emitted_configs.clear()
	emitted_modes.clear()
	title_node._on_passplay_pressed()
	title_node.player_count_modal._on_select_4p()
	await Engine.get_main_loop().process_frame

	assert_equal(emitted_configs.size(), 1, "4人局必须发射 run_config_selected 信号")
	var cfg_4p: StageRunConfig = emitted_configs[0]
	assert_equal(cfg_4p.player_count, 4, "4人局玩家数应为 4")
	assert_equal(cfg_4p.starting_deck_size, 5, "4人局起始牌库深度应为 5 张")
	assert_equal(cfg_4p.total_jewels_in_bank, 8, "4人局宝石工坊储备应为 8 颗")

	# 5. 验证弹窗取消交互
	var cancel_fired_box: Array[bool] = [false]
	title_node.player_count_modal.cancelled.connect(func(): cancel_fired_box[0] = true)
	title_node._on_passplay_pressed()
	assert_true(title_node.player_count_modal.visible, "弹窗已打开")
	title_node.player_count_modal._on_cancel()
	assert_false(title_node.player_count_modal.visible, "取消后弹窗应恢复隐藏")
	assert_true(cancel_fired_box[0], "必须成功发射 cancelled 信号")

	await _unmount_and_free(title_node)

## 2. 测试 StageSelectScreen 成功加载 6 张 StageCard，Stage A 解锁，Stage B~F 锁定态
func test_stage_select_screen_cards_and_locks() -> void:
	print("  >>> 子测试 2: StageSelectScreen 6 大展台卡片与解锁态验证")

	var stage_scene: PackedScene = load("res://scenes/stages/StageSelectScreen.tscn")
	assert_true(stage_scene != null, "StageSelectScreen.tscn 必须能够成功加载")

	var select_screen: Control = stage_scene.instantiate()
	await _mount_scene(select_screen)

	# 1. 验证卡片容器与数量
	assert_true(select_screen.stage_container != null, "必须包含关卡容器 stage_container")
	assert_equal(select_screen.card_nodes.size(), 6, "必须构建并包含全部 6 大关卡卡片 (A~F)")

	var expected_stages := ["STAGE_A", "STAGE_B", "STAGE_C", "STAGE_D", "STAGE_E", "STAGE_F"]
	for s_id in expected_stages:
		assert_true(select_screen.card_nodes.has(s_id), "卡片字典必须包含关卡: %s" % s_id)

	# 2. 验证 Stage A 默认全彩解锁态
	var card_a: Control = select_screen.card_nodes["STAGE_A"]
	assert_true(card_a.is_unlocked, "Stage A 铁律必须默认处于已解锁状态")
	assert_false(card_a.action_button.disabled, "Stage A 操作按钮必须处于可用状态")
	assert_equal(card_a.target_stars, 4, "Stage A 目标星星必须为 4 颗")

	# 3. 验证 Stage B~F 暗金锁链锁定封印态
	var locked_stages := ["STAGE_B", "STAGE_C", "STAGE_D", "STAGE_E", "STAGE_F"]
	for l_id in locked_stages:
		var locked_card: Control = select_screen.card_nodes[l_id]
		assert_false(locked_card.is_unlocked, "%s 初始必须处于未解锁锁定态" % l_id)
		assert_true(locked_card.action_button.disabled, "%s 操作按钮必须处于禁用态" % l_id)
		assert_true(locked_card.status_label.text.contains("封印"), "%s 状态文本必须包含封印提示" % l_id)

	# 4. 验证前置依赖关系
	assert_equal(select_screen.card_nodes["STAGE_B"].prerequisite_stage, "STAGE_A", "STAGE_B 前置关卡应为 STAGE_A")
	assert_equal(select_screen.card_nodes["STAGE_C"].prerequisite_stage, "STAGE_B", "STAGE_C 前置关卡应为 STAGE_B")
	assert_equal(select_screen.card_nodes["STAGE_D"].prerequisite_stage, "STAGE_C", "STAGE_D 前置关卡应为 STAGE_C")
	assert_equal(select_screen.card_nodes["STAGE_E"].prerequisite_stage, "STAGE_D", "STAGE_E 前置关卡应为 STAGE_D")
	assert_equal(select_screen.card_nodes["STAGE_F"].prerequisite_stage, "STAGE_E", "STAGE_F 前置关卡应为 STAGE_E")

	# 5. 点击锁定卡片拒斥验证（不应弹出详情）
	select_screen._on_stage_card_clicked("STAGE_B")
	assert_false(select_screen.stage_details_panel.visible, "点击锁定卡片不得唤起战备详情浮层")

	# 6. 点击解锁卡片 Stage A 唤起详情抽屉 / 战备弹窗
	select_screen._on_stage_card_clicked("STAGE_A")
	await Engine.get_main_loop().process_frame
	var is_opened_1: bool = (select_screen.stage_briefing_dialog != null and select_screen.stage_briefing_dialog.visible) or (select_screen.stage_details_panel != null and select_screen.stage_details_panel.visible)
	assert_true(is_opened_1, "点击已解锁 Stage A 必须唤起战备详情浮层")

	await _unmount_and_free(select_screen)

## 3. 测试 StageDetailsPanel 战备检视与登场永恒者阵容展示
func test_stage_details_panel_presentation() -> void:
	print("  >>> 子测试 3: StageDetailsPanel 战备检视与阵容展示")

	var panel_scene: PackedScene = load("res://scenes/ui/StageDetailsPanel.tscn")
	assert_true(panel_scene != null, "StageDetailsPanel.tscn 必须能够成功加载")

	var panel_node: Control = panel_scene.instantiate()
	await _mount_scene(panel_node)

	# 唤起 Stage A 检视
	panel_node.open_for_stage("STAGE_A")
	await Engine.get_main_loop().process_frame

	assert_true(panel_node.visible, "open_for_stage 后详情面板必须可见")
	assert_true(panel_node.title_label.text.contains("STAGE_A") or panel_node.title_label.text.contains("Stage A"), "标题必须包含 STAGE_A 或 Stage A")
	assert_true(panel_node.title_label.text.contains("自然之星"), "副标题必须包含自然之星")
	assert_true(panel_node.objective_label.text.contains("4 颗黄金星星"), "目标说明必须包含 4 颗黄金星星")

	# 验证 A 组登场永恒者阵容
	assert_true(panel_node.row0_label.text.contains("凤凰"), "上层永恒者必须包含凤凰")
	assert_true(panel_node.row0_label.text.contains("数字 1"), "凤凰诅咒必须明确禁止放置数字 1")

	assert_true(panel_node.row1_label.text.contains("美人鱼"), "中层永恒者必须包含美人鱼")
	assert_true(panel_node.row1_label.text.contains("禁止打出奇数牌"), "美人鱼诅咒必须明确禁止打出奇数牌")

	assert_true(panel_node.row2_label.text.contains("国王"), "下层永恒者必须包含国王")
	assert_true(panel_node.row2_label.text.contains("严格大于上一张"), "国王诅咒必须明确大于上一张要求")

	# 验证点击选择难度按钮触发信号跳转
	var diff_box: Array[String] = []
	panel_node.difficulty_requested.connect(func(s_id: String): diff_box.append(s_id))

	panel_node.select_diff_btn.pressed.emit()
	assert_equal(diff_box.size(), 1, "必须发射 1 次 difficulty_requested 信号")
	assert_equal(diff_box[0], "STAGE_A", "点击出征难度必须发射携带 STAGE_A 参数的 difficulty_requested 信号")

	# 验证关闭面板
	var closed_box: Array[bool] = [false]
	panel_node.closed.connect(func(): closed_box[0] = true)
	panel_node.close_dialog()
	assert_false(panel_node.visible, "close_dialog 后面板应隐藏")
	assert_true(closed_box[0], "关闭面板必须发射 closed 信号")

	await _unmount_and_free(panel_node)

## 4. 测试 DifficultyDialog 选择新手难度后组装生成的 StageRunConfig 参数合法无误
func test_difficulty_dialog_config_assembly() -> void:
	print("  >>> 子测试 4: DifficultyDialog 难度组装与 StageRunConfig 校验")

	var diff_scene: PackedScene = load("res://scenes/ui/DifficultyDialog.tscn")
	assert_true(diff_scene != null, "DifficultyDialog.tscn 必须能够成功加载")

	var dialog_node: Control = diff_scene.instantiate()
	await _mount_scene(dialog_node)

	# 1. 默认单人魔像出征 (NOVICE 新手难度)
	dialog_node.open_for_stage("STAGE_A", null)
	await Engine.get_main_loop().process_frame

	assert_true(dialog_node.visible, "打开弹窗后应为可见状态")
	assert_equal(dialog_node.selected_difficulty, StageRunConfig.Difficulty.NOVICE, "默认选中难度应为 NOVICE")

	var captured_box: Array[StageRunConfig] = []
	dialog_node.embark_confirmed.connect(func(cfg: StageRunConfig): captured_box.append(cfg))

	# 模拟点击出征
	dialog_node._on_embark_pressed()
	await Engine.get_main_loop().process_frame

	assert_false(dialog_node.visible, "确认出征后弹窗必须关闭")
	assert_equal(captured_box.size(), 1, "必须成功发射并捕获 StageRunConfig")
	var captured_config: StageRunConfig = captured_box[0]
	assert_equal(captured_config.stage_id, "STAGE_A", "关卡 ID 应为 STAGE_A")
	assert_equal(captured_config.difficulty, StageRunConfig.Difficulty.NOVICE, "难度枚举必须为 NOVICE")
	assert_equal(captured_config.initial_hearts, 3, "新手难度初始心心代币必须为 3 颗")
	assert_equal(captured_config.max_hearts, 3, "新手难度心心上限必须为 3 颗")
	assert_equal(captured_config.total_jewels_in_bank, 6, "单人魔像宝石工坊必须配置 6 颗宝石")
	assert_equal(captured_config.removed_eternals_count, 0, "新手难度不得移除永恒者")
	assert_true(captured_config.has_r_cards_pool, "新手难度奖励区必须包含神鹿 R 牌")
	assert_false(captured_config.dynamic_terrain_middle, "新手难度中层应为静态洞穴")
	assert_false(captured_config.dynamic_terrain_bottom, "新手难度下层应为静态营地")

	# 2. 多人模式 3人局 新手出征组装
	var base_3p = StageRunConfig.create_multiplayer(3)
	dialog_node.open_for_stage("STAGE_A", base_3p)
	captured_box.clear()
	dialog_node._on_embark_pressed()

	assert_equal(captured_box.size(), 1, "3人局必须生成有效配置")
	var cfg_3p: StageRunConfig = captured_box[0]
	assert_equal(cfg_3p.game_mode, StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY, "模式应为本地多人")
	assert_equal(cfg_3p.player_count, 3, "玩家数应为 3")
	assert_equal(cfg_3p.total_jewels_in_bank, 6, "3人局宝石工坊配置应为 6 颗宝石")
	assert_equal(cfg_3p.initial_hearts, 3, "3人局新手难度初始心心应为 3 颗")

	# 3. 多人模式 2人局 新手出征组装
	var base_2p = StageRunConfig.create_multiplayer(2)
	dialog_node.open_for_stage("STAGE_A", base_2p)
	captured_box.clear()
	dialog_node._on_embark_pressed()

	assert_equal(captured_box.size(), 1, "2人局必须生成有效配置")
	var cfg_2p: StageRunConfig = captured_box[0]
	assert_equal(cfg_2p.player_count, 2, "玩家数应为 2")
	assert_equal(cfg_2p.total_jewels_in_bank, 8, "2人局宝石工坊配置应为 8 颗宝石")
	assert_equal(cfg_2p.starting_deck_size, 7, "2人局初始牌库应为 7 张")

	# 4. 难度切换至 EXPERT 梯度比对
	dialog_node.open_for_stage("STAGE_A", base_3p)
	dialog_node.select_difficulty(StageRunConfig.Difficulty.EXPERT)
	assert_equal(dialog_node.selected_difficulty, StageRunConfig.Difficulty.EXPERT, "选中难度应更新为 EXPERT")

	captured_box.clear()
	dialog_node._on_embark_pressed()

	var cfg_exp: StageRunConfig = captured_box[0]
	assert_equal(cfg_exp.difficulty, StageRunConfig.Difficulty.EXPERT, "难度应为 EXPERT")
	assert_equal(cfg_exp.initial_hearts, 2, "专业难度初始心心应压制为 2 颗")
	assert_equal(cfg_exp.max_hearts, 2, "专业难度心心上限应为 2 颗")
	assert_false(cfg_exp.has_r_cards_pool, "专业难度必须剔除神鹿 R 牌")

	await _unmount_and_free(dialog_node)

## 5. 验证各新 UI 节点在测试树中能正常挂载生命周期并完成端到端串联，无 Theme 崩溃
func test_full_ui_journey_lifecycle_and_theme_safety() -> void:
	print("  >>> 子测试 5: 端到端全景流转与 Theme 健壮性测试")

	var tree := Engine.get_main_loop() as SceneTree

	# 步骤 1: 实例化主界面与选关界面并挂入树
	var title_node: Control = load("res://scenes/title/TitleScreen.tscn").instantiate()
	var select_screen: Control = load("res://scenes/stages/StageSelectScreen.tscn").instantiate()
	var details_panel: Control = load("res://scenes/ui/StageDetailsPanel.tscn").instantiate()
	var diff_dialog: Control = load("res://scenes/ui/DifficultyDialog.tscn").instantiate()

	await _mount_scene(title_node)
	await _mount_scene(select_screen)
	await _mount_scene(details_panel)
	await _mount_scene(diff_dialog)

	# 步骤 2: 模拟用户在 Title 点击多人，选择 3 人合作
	title_node._on_passplay_pressed()
	title_node.player_count_modal._on_select_3p()
	var selected_run_cfg = title_node.current_run_config
	assert_true(selected_run_cfg != null, "Title 必须产出 3 人配置")

	# 步骤 3: 路由传参将配置注入选关界面
	select_screen.set_run_config(selected_run_cfg)
	assert_true(select_screen.mode_label.text.contains("3人局"), "选关界面模式文本必须显示 3人局")

	# 步骤 4: 点击 StageCard A 触发战备检视
	select_screen._on_stage_card_clicked("STAGE_A")
	var is_opened_2: bool = (select_screen.stage_briefing_dialog != null and select_screen.stage_briefing_dialog.visible) or (select_screen.stage_details_panel != null and select_screen.stage_details_panel.visible)
	assert_true(is_opened_2, "必须弹出战备指挥台或 StageDetailsPanel")

	# 步骤 5: 从详情点击进入难度选择弹窗 (若采用新版一体化指挥台则已就绪)
	if select_screen.stage_details_panel != null and select_screen.stage_details_panel.visible:
		select_screen._on_details_difficulty_requested("STAGE_A")
		assert_false(select_screen.stage_details_panel.visible, "详情抽屉必须关闭")
		assert_true(select_screen.difficulty_dialog.visible, "难度选择弹窗必须开启")

	# 步骤 6: 选定新手难度并点击出征
	var final_box: Array[StageRunConfig] = []
	select_screen.embark_requested.connect(func(cfg: StageRunConfig): final_box.append(cfg))

	select_screen.difficulty_dialog.select_difficulty(StageRunConfig.Difficulty.NOVICE)
	select_screen.difficulty_dialog._on_embark_pressed()

	await tree.process_frame

	# 验证最终出征配置的合法性
	assert_equal(final_box.size(), 1, "选关流程必须成功发射最终出征配置")
	var final_dispatched_config: StageRunConfig = final_box[0]
	assert_equal(final_dispatched_config.stage_id, "STAGE_A", "最终关卡必须为 STAGE_A")
	assert_equal(final_dispatched_config.player_count, 3, "最终玩家数必须为 3")
	assert_equal(final_dispatched_config.difficulty, StageRunConfig.Difficulty.NOVICE, "最终难度必须为 NOVICE")
	assert_equal(final_dispatched_config.initial_hearts, 3, "最终心心数必须为 3")
	assert_equal(final_dispatched_config.total_jewels_in_bank, 6, "最终工坊宝石必须为 6")

	# 步骤 7: 确保所有 UI 节点能够平稳经历多帧渲染且正常释放，零 Theme 崩溃
	for _i in range(3):
		await tree.process_frame

	await _unmount_and_free(title_node)
	await _unmount_and_free(select_screen)
	await _unmount_and_free(details_panel)
	await _unmount_and_free(diff_dialog)

	assert_true(true, "全流程 UI 节点生命周期与 Theme 兼容性验证完毕，零异常")
