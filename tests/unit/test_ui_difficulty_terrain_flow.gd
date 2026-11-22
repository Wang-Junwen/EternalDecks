class_name TestUIDifficultyTerrainFlow
extends TestCase

## 【Milestone 2·B 方向】UI 表现层与关卡加载全流程专项测试
## 验证从 TitleScreen ➔ StageSelectScreen ➔ DifficultyDialog 选定标准模式并驱动 BoardView 动态地形与动效

const PREFAB_TITLE := preload("res://scenes/title/TitleScreen.tscn")
const PREFAB_STAGE_SELECT := preload("res://scenes/stages/StageSelectScreen.tscn")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_DIFFICULTY_DIALOG := preload("res://scenes/ui/DifficultyDialog.tscn")
const StageRunConfig := preload("res://scripts/core/models/StageRunConfig.gd")
const GameEngine := preload("res://scripts/core/engine/GameEngine.gd")
const FieldState := preload("res://scripts/core/models/FieldState.gd")
const CardAnimator := preload("res://scripts/presentation/CardAnimator.gd")

func _init() -> void:
	super._init("UI 难度选择与动态地形呈现专项测试")

func run_tests() -> void:
	await test_title_to_difficulty_dialog_flow()
	await test_board_view_standard_terrain_presentation()
	await test_board_view_terrain_changed_animation_and_text()
	await test_board_view_sealed_terrain_presentation()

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

## 1. 验证从选单大地图到难度选择弹窗选定标准模式的参数闭环
func test_title_to_difficulty_dialog_flow() -> void:
	print("  >>> 子测试 1: 验证选关与难度弹窗选定标准模式完整配置流转")
	
	# 实例化难度弹窗
	var diff_dlg: DifficultyDialog = PREFAB_DIFFICULTY_DIALOG.instantiate()
	await _mount_scene(diff_dlg)
	
	var base_cfg := StageRunConfig.create_solo_golems("STAGE_A")
	diff_dlg.open_for_stage("STAGE_A", base_cfg)
	assert_true(diff_dlg.visible, "难度弹窗打开后必须处于可见状态")
	
	# 选定标准模式
	diff_dlg.select_difficulty(StageRunConfig.Difficulty.STANDARD)
	assert_equal(diff_dlg.selected_difficulty, StageRunConfig.Difficulty.STANDARD, "当前选中难度应为 STANDARD")
	assert_true(diff_dlg.terrain_label.text.contains("动态场地卡堆"), "标准模式下地形说明应提及动态场地卡堆")
	
	# 捕获出征确认信号
	var confirmed_config_holder: Array[StageRunConfig] = []
	diff_dlg.embark_confirmed.connect(func(cfg: StageRunConfig): confirmed_config_holder.append(cfg))
	diff_dlg._on_embark_pressed()
	
	assert_equal(confirmed_config_holder.size(), 1, "必须发出且仅发出 1 次 embark_confirmed 信号")
	var final_cfg: StageRunConfig = confirmed_config_holder[0]
	assert_equal(final_cfg.difficulty, StageRunConfig.Difficulty.STANDARD, "出征配置难度必须为 STANDARD")
	assert_true(final_cfg.dynamic_terrain_bottom, "标准模式 dynamic_terrain_bottom 必须为 true")
	assert_equal(final_cfg.initial_hearts, 3, "标准模式心心上限必须为 3")
	
	await _unmount_and_free(diff_dlg)

## 2. 验证 BoardView 载入标准模式后下层动态地形卡的初始展示与牌堆徽章
func test_board_view_standard_terrain_presentation() -> void:
	print("  >>> 子测试 2: 验证 BoardView 标准模式下层动态地形名称、说明与牌堆徽标")
	
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD)
	var state := engine.initialize_stage_a(cfg, 42)
	board.setup(engine)
	
	# 验证标题展示
	assert_true(board.stage_title_label.text.contains("标准"), "标题栏应包含标准模式标识")
	
	# 验证下层行当前地形卡展示
	var current_t: StringName = state.field.get_row_terrain(FieldState.ROW_CAMP)
	var camp_tag: Label = board.row_camp_tag
	assert_not_null(camp_tag, "下层行 Tag 控件必须存在")
	
	var t_name: String = board.get_row_terrain_name(FieldState.ROW_CAMP)
	assert_true(camp_tag.text.contains(t_name), "Tag 文本中必须包含当前动态地形名称 (%s)" % t_name)
	
	# 验证牌堆剩余卡数徽标
	var deck_badge: Label = camp_tag.get_node_or_null("DeckBadge") as Label
	assert_not_null(deck_badge, "Row2 Tag 下必须存在 DeckBadge 控件")
	assert_true(deck_badge.visible, "标准模式下牌堆徽标必须处于可见状态")
	assert_true(deck_badge.text.contains("3张"), "开局下层牌堆徽标应显示剩余 3 张 (实际: %s)" % deck_badge.text)
	assert_equal(board.get_row_terrain_deck_count(FieldState.ROW_CAMP), 3, "API 返回剩余牌堆数必须为 3")
	
	# 验证上层与中层固有场地
	assert_true(board.row_mountain_tag.text.contains("山脉"), "Row0 应为山脉")
	assert_true(board.row_cave_tag.text.contains("洞窟"), "Row1 应为洞窟")
	
	await _unmount_and_free(board)

## 3. 验证 BoardView 响应 terrain_changed 信号后的翻牌、说明更新与牌堆扣减
func test_board_view_terrain_changed_animation_and_text() -> void:
	print("  >>> 子测试 3: 验证 terrain_changed 信号触发动态换卡、说明更新与牌堆剩余递减")
	
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD)
	var state := engine.initialize_stage_a(cfg, 999)
	board.setup(engine)
	
	var ev := engine.get_events()
	
	# 模拟第 1 回清行换卡: 切换至森林 (forest), 牌堆余 2 张
	state.field.set_row_terrain(FieldState.ROW_CAMP, FieldState.TERRAIN_FOREST)
	ev.terrain_changed.emit(FieldState.ROW_CAMP, FieldState.TERRAIN_FOREST, FieldState.TERRAIN_GRASSLAND, 2)
	
	# 检查展示同步更新
	var camp_tag: Label = board.row_camp_tag
	assert_true(camp_tag.text.contains("森林"), "Tag 文本应更新为【森林】")
	assert_true(camp_tag.text.contains("非连续"), "Tag 文本应包含森林规则描述 (非连续)")
	var deck_badge: Label = camp_tag.get_node_or_null("DeckBadge") as Label
	assert_true(deck_badge.text.contains("2张"), "牌堆徽标应更新为剩余 2 张 (实际: %s)" % deck_badge.text)
	assert_true(board.rule_explanation_label.text.contains("森林"), "右侧规则面板应同步提示森林地形更迭")
	
	# 模拟第 2 回清行换卡: 切换至河畔 (riverside), 牌堆余 1 张
	state.field.set_row_terrain(FieldState.ROW_CAMP, FieldState.TERRAIN_RIVERSIDE)
	ev.terrain_changed.emit(FieldState.ROW_CAMP, FieldState.TERRAIN_RIVERSIDE, FieldState.TERRAIN_FOREST, 1)
	assert_true(camp_tag.text.contains("河畔"), "Tag 文本应更新为【河畔】")
	assert_true(camp_tag.text.contains("奇数"), "Tag 文本应包含河畔奇数规则")
	assert_true(deck_badge.text.contains("1张"), "牌堆徽标应更新为剩余 1 张")
	
	# 模拟第 3 回清行换卡: 切换至湖泊 (lake), 牌堆余 0 张 (最终回)
	state.field.set_row_terrain(FieldState.ROW_CAMP, FieldState.TERRAIN_LAKE)
	ev.terrain_changed.emit(FieldState.ROW_CAMP, FieldState.TERRAIN_LAKE, FieldState.TERRAIN_RIVERSIDE, 0)
	assert_true(camp_tag.text.contains("湖泊"), "Tag 文本应更新为【湖泊】")
	assert_true(camp_tag.text.contains("顺时针"), "Tag 文本应包含湖泊顺时针规则")
	assert_true(deck_badge.text.contains("最终回"), "牌堆为 0 时徽标应显示最终回 (实际: %s)" % deck_badge.text)
	
	await _unmount_and_free(board)

## 4. 验证玄武岩石门封印后地形卡的封印视觉状态
func test_board_view_sealed_terrain_presentation() -> void:
	print("  >>> 子测试 4: 验证下层行石门封印后地形卡展示状态")
	
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount_scene(board)
	
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems(&"STAGE_A_NATURE_STAR", StageRunConfig.Difficulty.STANDARD)
	var state := engine.initialize_stage_a(cfg, 101)
	board.setup(engine)
	
	# 模拟下层行第 4 回封门
	state.field.seal_row(FieldState.ROW_CAMP)
	board.refresh_all()
	
	var camp_tag: Label = board.row_camp_tag
	assert_true(camp_tag.text.contains("封印"), "已封印行 Tag 应标明封印状态")
	var deck_badge: Label = camp_tag.get_node_or_null("DeckBadge") as Label
	assert_true(deck_badge.text.contains("已封印"), "已封印行牌堆徽标应显示已封印")
	
	await _unmount_and_free(board)
