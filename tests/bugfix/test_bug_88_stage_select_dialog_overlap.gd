# 缺陷防回归测试：Task #88 【[bug] 关卡选择-UI错误，返回大地图层叠错乱与难度重影】
class_name TestBug88StageSelectDialogOverlap
extends TestCase

const PREFAB_STAGE_SELECT := preload("res://scenes/stages/StageSelectScreen.tscn")

func _init() -> void:
	super._init("【BUG-88】关卡选择弹窗层叠错乱与难度按钮重影防回归测试")

func run_tests() -> void:
	await test_stage_briefing_dialog_difficulty_no_overlap()
	await test_stage_briefing_dialog_close_no_ghost_views()

func _mount(node: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame

func _unmount(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func test_stage_briefing_dialog_difficulty_no_overlap() -> void:
	print("  >>> 子测试 1: 验证战备弹窗 4 个难度卡片高度展开，杜绝重叠重影")
	var screen: StageSelectScreen = PREFAB_STAGE_SELECT.instantiate()
	await _mount(screen)

	screen.open_stage_briefing("STAGE_A")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame

	var dlg = screen.stage_briefing_dialog
	assert_not_null(dlg, "stage_briefing_dialog 必须有效")
	assert_true(dlg.visible, "弹窗必须处于可见展示态")

	# 验证 4 个卡片高度
	var novice_btn: Button = dlg.diff_buttons[StageRunConfig.Difficulty.NOVICE]
	var standard_btn: Button = dlg.diff_buttons[StageRunConfig.Difficulty.STANDARD]
	var veteran_btn: Button = dlg.diff_buttons[StageRunConfig.Difficulty.VETERAN]
	var expert_btn: Button = dlg.diff_buttons[StageRunConfig.Difficulty.EXPERT]

	assert_true(novice_btn.custom_minimum_size.y >= 50.0, "NoviceCard 最小高度必须 >= 50px")
	assert_true(standard_btn.custom_minimum_size.y >= 50.0, "StandardCard 最小高度必须 >= 50px")
	assert_true(veteran_btn.custom_minimum_size.y >= 50.0, "VeteranCard 最小高度必须 >= 50px")
	assert_true(expert_btn.custom_minimum_size.y >= 50.0, "ExpertCard 最小高度必须 >= 50px")

	await _unmount(screen)

func test_stage_briefing_dialog_close_no_ghost_views() -> void:
	print("  >>> 子测试 2: 验证点击返回关卡选择后，弹窗彻底隐藏，绝无旧弹窗残留与重叠")
	var screen: StageSelectScreen = PREFAB_STAGE_SELECT.instantiate()
	await _mount(screen)

	screen.open_stage_briefing("STAGE_A")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame

	var dlg = screen.stage_briefing_dialog
	assert_true(dlg.visible, "弹窗开启")

	# 验证旧的 stage_details_panel 绝不能被同时打开
	if screen.stage_details_panel:
		assert_false(screen.stage_details_panel.visible, "旧 stage_details_panel 绝不可被同时打开导致双弹窗层叠！")

	# 点击关闭并等待动画完成
	dlg.close_dialog()
	await tree.create_timer(0.25).timeout

	assert_false(dlg.visible, "关闭后 stage_briefing_dialog 必须彻底隐藏")
	assert_true(screen.visible, "大地图必须保持正常展示")

	await _unmount(screen)
