# 任务 #105 数据驱动 Resource (UI 侧收口) 集成自动化测试套件
# 验证 TerrainCardSlot / BoardTerrainPresenter / BoardView / StageSelectScreen / StageBriefingDialog / StageDetailsPanel
# 均已由 TerrainDatabase / StageDatabase / CampaignProgress API 统一驱动
class_name TestUIDataResourcesIntegration
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_TERRAIN_SLOT := preload("res://scenes/components/TerrainCardSlot.tscn")
const PREFAB_STAGE_SELECT := preload("res://scenes/stages/StageSelectScreen.tscn")
const PREFAB_STAGE_BRIEFING := preload("res://scenes/ui/StageBriefingDialog.tscn")
const PREFAB_STAGE_DETAILS := preload("res://scenes/ui/StageDetailsPanel.tscn")

func _init() -> void:
	super._init("【#105-UI】TerrainDatabase 与 StageDatabase UI 集成验证")

func run_tests() -> void:
	await test_terrain_card_slot_all_ten_resources()
	await test_board_terrain_presenter_and_board_view_integration()
	await test_stage_select_briefing_and_details_integration()

func _mount(node: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame

func _unmount_and_free(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

# ==============================================================================
# 1. TerrainCardSlot 对 TerrainDatabase 全 10 大官方地形集成校验
# ==============================================================================
func test_terrain_card_slot_all_ten_resources() -> void:
	print("  >>> 子测试 1: TerrainCardSlot 渲染全部 10 种 TerrainDatabase 资源")
	var all_terrains: Array[TerrainDefinition] = TerrainDatabase.get_all_terrains()
	assert_equal(all_terrains.size(), 10, "TerrainDatabase 应加载全部 10 种地形资源")

	var slot: TerrainCardSlot = PREFAB_TERRAIN_SLOT.instantiate()
	await _mount(slot)

	for def in all_terrains:
		slot.setup(0, def.terrain_id, 2, false, true)
		assert_equal(slot.terrain_title.text, def.display_name, "TerrainCardSlot 标题应匹配 %s" % def.terrain_id)
		assert_equal(slot.difficulty_stars.text, def.difficulty_stars, "TerrainCardSlot 星级应匹配 %s" % def.terrain_id)
		assert_equal(slot.rune_icon.text, def.symbol_text, "TerrainCardSlot 图腾应匹配 %s" % def.terrain_id)
		assert_equal(slot.rule_short_label.text, def.rule_short, "TerrainCardSlot 短规则应匹配 %s" % def.terrain_id)
		assert_true(slot.text.contains(def.title_badge), "兼容 Label.text 应包含 title_badge: %s" % def.title_badge)

	# 验证带 terrain_ 前缀兼容键查询
	slot.setup(2, &"terrain_swamp", 1, false, true)
	var swamp_def := TerrainDatabase.get_terrain(&"swamp")
	assert_not_null(swamp_def, "swamp 地形定义必须存在")
	assert_equal(slot.terrain_title.text, swamp_def.display_name, "带 terrain_ 前缀键也应正确映射到沼泽资源")

	await _unmount_and_free(slot)

# ==============================================================================
# 2. BoardTerrainPresenter & BoardView 对 TerrainDatabase 集成校验
# ==============================================================================
func test_board_terrain_presenter_and_board_view_integration() -> void:
	print("  >>> 子测试 2: BoardTerrainPresenter 与 BoardView 动态地形切牌集成")
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	await _mount(board)

	var engine := GameEngine.new()
	var state: GameState = engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 42)
	board.setup(engine)

	for r in range(FieldState.ROWS_COUNT):
		var tid: StringName = state.field.get_row_terrain(r)
		var expected_title: String = TerrainDatabase.get_display_config(tid).get("title", "")
		assert_equal(board.get_row_terrain_name(r), expected_title, "Row %d 地形标题应与 TerrainDatabase 一致" % r)

	# 验证此前未硬编码在 7 地形字典中的扩展地形（valley / desert / swamp）均能由 presenter 正常响应
	for ext_tid in [&"valley", &"desert", &"swamp"]:
		board.terrain_presenter.on_terrain_changed(2, ext_tid, &"camp", 1)
		var cfg := TerrainDatabase.get_display_config(ext_tid)
		assert_true(
			board.terrain_presenter.rule_explanation_label.text.contains(cfg.get("title", "")),
			"地形更迭播报必须包含 %s 的 TerrainDatabase 标题" % ext_tid
		)
		assert_true(
			board.terrain_presenter.rule_explanation_label.text.contains(cfg.get("desc", "")),
			"地形更迭播报必须包含 %s 的 TerrainDatabase 短规则" % ext_tid
		)

	await _unmount_and_free(board)

# ==============================================================================
# 3. 选关界面 / 战备指挥台 / 详情面板对 StageDatabase 集成校验
# ==============================================================================
func test_stage_select_briefing_and_details_integration() -> void:
	print("  >>> 子测试 3: StageSelectScreen / StageBriefingDialog / StageDetailsPanel 关卡数据集成")
	var stage_select: StageSelectScreen = PREFAB_STAGE_SELECT.instantiate()
	await _mount(stage_select)

	var expected_order: Array[String] = StageDatabase.get_stage_order()
	assert_equal(expected_order.size(), 6, "StageDatabase 应包含 6 个标准关卡")
	assert_equal(stage_select.card_nodes.size(), 6, "StageSelectScreen 应构建 6 张关卡卡片")

	for s_id in expected_order:
		var stage_def := StageDatabase.get_stage(s_id)
		assert_not_null(stage_def, "关卡定义 %s 不得为空" % s_id)
		var card: StageCard = stage_select.card_nodes.get(s_id, null)
		assert_not_null(card, "关卡卡片 %s 必须存在" % s_id)
		assert_equal(card.stage_title, stage_def.title, "%s 卡片标题应来自 StageDatabase" % s_id)
		assert_equal(card.difficulty, stage_def.difficulty_stars, "%s 卡片难度星数应来自 StageDatabase" % s_id)

	await _unmount_and_free(stage_select)

	var briefing: StageBriefingDialog = PREFAB_STAGE_BRIEFING.instantiate()
	await _mount(briefing)
	for s_id in expected_order:
		var stage_def := StageDatabase.get_stage(s_id)
		briefing.open_for_stage(s_id)
		assert_true(briefing.stage_title_label.text.contains(stage_def.title), "Briefing 标题应包含 %s" % stage_def.title)
		assert_true(briefing.bg_lore_label.text.contains(stage_def.lore), "Briefing 背景应匹配 %s 资源" % s_id)
		assert_true(briefing.objective_label.text.contains(stage_def.objective_desc), "Briefing 目标应匹配 %s 资源" % s_id)
		assert_true(briefing.eternals_label.text.contains(stage_def.eternals_briefing), "Briefing 永恒者应匹配 %s 资源" % s_id)
		assert_true(briefing.mechanics_label.text.contains(stage_def.mechanics_briefing), "Briefing 机制应匹配 %s 资源" % s_id)
	await _unmount_and_free(briefing)

	var details: StageDetailsPanel = PREFAB_STAGE_DETAILS.instantiate()
	await _mount(details)
	var stage_b_meta := CampaignProgress.get_stage_metadata("STAGE_B")
	details.open_for_stage("STAGE_B")
	assert_true(
		details.title_label.text.contains(stage_b_meta.get("title", "")),
		"StageDetailsPanel 标题应读取 CampaignProgress.get_stage_metadata()"
	)
	assert_true(
		details.objective_label.text.contains(stage_b_meta.get("description", "")),
		"StageDetailsPanel 目标应包含 STAGE_B 描述"
	)
	await _unmount_and_free(details)
