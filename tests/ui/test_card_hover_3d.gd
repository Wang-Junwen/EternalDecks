# 卡牌 2D 透视射线伪 3D 悬停展示 (card_3d_tilt.gdshader + CardHover3DController) 单元测试
class_name TestCardHover3D
extends TestCase

const PREFAB_BOARD := preload("res://scenes/board/BoardView.tscn")
const SHADER_PATH := "res://assets/shaders/card_3d_tilt.gdshader"

func _init() -> void:
	super._init("卡牌 2D 透视伪 3D 悬停效果 (CardHover3DController) 单元测试")

func run_tests() -> void:
	test_tilt_shader_valid()
	await test_hover_3d_controller_tilt_and_reset()

func _get_tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

func test_tilt_shader_valid() -> void:
	assert_true(ResourceLoader.exists(SHADER_PATH), "card_3d_tilt.gdshader 必须存在")
	var sh := ResourceLoader.load(SHADER_PATH) as Shader
	assert_not_null(sh, "card_3d_tilt.gdshader 必须可加载为 Shader")
	if sh != null:
		assert_true(sh.code.contains("uniform float fov"), "Shader 必须包含 fov 透视视场角参数")
		assert_true(sh.code.contains("uniform float x_rot"), "Shader 必须包含 x_rot 俯仰角参数")
		assert_true(sh.code.contains("uniform float y_rot"), "Shader 必须包含 y_rot 偏航角参数")

func test_hover_3d_controller_tilt_and_reset() -> void:
	var eng := GameEngine.new()
	eng.set_presentation_sync_enabled(false)
	eng.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A"), 2026)

	var board: BoardView = PREFAB_BOARD.instantiate() as BoardView
	_get_tree().root.add_child(board)
	board.setup(eng)
	await _get_tree().process_frame

	var ctrl: CardHover3DController = board.hover_3d_controller
	assert_not_null(ctrl, "BoardView 必须挂载 CardHover3DController")
	if ctrl == null:
		board.queue_free()
		return

	# 找一张可见地形卡进行模拟悬停测试
	var terrain_card: Control = board.get_row_terrain_card(0)
	assert_not_null(terrain_card, "第 0 行地形卡必须存在")
	if terrain_card != null:
		var rect := terrain_card.get_global_rect()
		# 鼠标在右下角：nx > 0 -> y_rot > 0；ny > 0 -> x_rot < 0
		var br_pos := rect.position + rect.size * 0.9
		for _i in range(10):
			ctrl.update_hover_for_card(terrain_card, br_pos, 0.03)
		assert_true(ctrl.is_hover_active, "悬停地形卡时必须激活 3D 展示")
		assert_equal(ctrl.active_source_card, terrain_card, "active_source_card 必须指向当前悬停卡牌")
		assert_true(ctrl.current_tilt_deg.y > 1.0, "鼠标在右侧时 y_rot 必须为正 (实际: %.2f)" % ctrl.current_tilt_deg.y)
		assert_true(ctrl.current_tilt_deg.x < -1.0, "鼠标在底部时 x_rot 必须为负 (实际: %.2f)" % ctrl.current_tilt_deg.x)

		# 鼠标移至左上角：y_rot 转为负、x_rot 转为正
		var tl_pos := rect.position + rect.size * 0.1
		for _i in range(25):
			ctrl.update_hover_for_card(terrain_card, tl_pos, 0.03)
		assert_true(ctrl.current_tilt_deg.y < -1.0, "鼠标在左侧时 y_rot 必须为负 (实际: %.2f)" % ctrl.current_tilt_deg.y)
		assert_true(ctrl.current_tilt_deg.x > 1.0, "鼠标在顶部时 x_rot 必须为正 (实际: %.2f)" % ctrl.current_tilt_deg.x)

		# 鼠标移出后立即清理复位
		ctrl.update_hover_for_card(null, Vector2.ZERO, 0.016)
		assert_false(ctrl.is_hover_active, "鼠标移出后必须退出 3D 悬停态")
		assert_equal(ctrl.active_source_card, null, "退出悬停后 active_source_card 必须清空")

	# 校验 Tooltip 避让算法与放大卡牌 0 重叠（左侧、右侧、边缘场景）
	var tip_size := Vector2(260.0, 140.0)
	var vp := Vector2(1920.0, 1080.0)
	var mid_card := Rect2(800.0, 200.0, 150.0, 210.0)
	var pos_mid := UniversalHoverTooltip.calculate_avoiding_rect_position(mid_card, tip_size, vp, 18.0)
	assert_false(Rect2(pos_mid, tip_size).intersects(mid_card), "中间卡牌的 Tooltip 不得与放大卡面重叠")
	assert_true(pos_mid.x >= mid_card.end.x + 17.0, "右侧有空间时应优先贴于卡面右侧")

	var right_edge_card := Rect2(1740.0, 200.0, 150.0, 210.0)
	var pos_edge := UniversalHoverTooltip.calculate_avoiding_rect_position(right_edge_card, tip_size, vp, 18.0)
	assert_false(Rect2(pos_edge, tip_size).intersects(right_edge_card), "靠右卡牌的 Tooltip 必须自动翻至左侧且不重叠")
	assert_true(pos_edge.x + tip_size.x <= right_edge_card.position.x - 17.0, "右侧空间不足时应自动翻至卡面左侧")

	board.queue_free()
	await _get_tree().process_frame
