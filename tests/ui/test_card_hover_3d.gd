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
	await test_faithful_eternal_snapshot_preserves_real_deck_and_dual_draw()
	await test_king_revived_portrait_3d_depth_and_normal_effect()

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

		# 验证放大后悬停范围扩大：鼠标移出原始小卡矩形、但仍在放大卡面内时必须保持悬停不中断
		var enlarged_rect: Rect2 = ctrl.get_active_enlarged_rect()
		assert_true(enlarged_rect.size.x > rect.size.x * 1.2, "放大后的悬停保活范围必须显著大于原始卡牌尺寸")
		var outside_base_but_inside_enlarged := Vector2(rect.end.x + 8.0, enlarged_rect.get_center().y)
		assert_false(rect.has_point(outside_base_but_inside_enlarged), "测试点应位于原始卡牌之外")
		assert_true(enlarged_rect.has_point(outside_base_but_inside_enlarged), "测试点应位于放大卡面之内")
		assert_equal(ctrl._pick_hoverable_card(outside_base_but_inside_enlarged), terrain_card, "鼠标在放大卡面范围内时必须保持当前卡牌悬停")
		var far_outside := enlarged_rect.end + Vector2(60.0, 60.0)
		assert_true(ctrl._pick_hoverable_card(far_outside) != terrain_card, "鼠标移出放大卡面边界后必须结束当前悬停")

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

func test_faithful_eternal_snapshot_preserves_real_deck_and_dual_draw() -> void:
	var eng := GameEngine.new()
	eng.set_presentation_sync_enabled(false)
	eng.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A"), 2026)

	var board: BoardView = PREFAB_BOARD.instantiate() as BoardView
	_get_tree().root.add_child(board)
	board.setup(eng)
	await _get_tree().process_frame

	var ctrl: CardHover3DController = board.hover_3d_controller
	assert_not_null(ctrl, "BoardView 必须挂载 CardHover3DController")
	ctrl._ensure_overlay_nodes()

	# 1. 构造含 5 张黄+蓝双色牌的 C-1 美杜莎作为源卡，校验快照完全保留真实牌库与双色自绘信号
	var src_medusa: EternalCardView = CardHover3DController.PREFAB_ETERNAL_CARD.instantiate() as EternalCardView
	board.add_child(src_medusa)
	await _get_tree().process_frame
	src_medusa.eternal_id = &"ET_MEDUSA"
	src_medusa._update_view()

	var snap: Control = ctrl._build_faithful_card_snapshot(src_medusa, src_medusa.size)
	assert_true(snap is EternalCardView, "永恒者高保真快照必须是真实 EternalCardView 实例")
	var snap_ev := snap as EternalCardView
	assert_equal(snap_ev.eternal_id, &"ET_MEDUSA", "快照永恒者 ID 必须与源卡严格一致")
	assert_not_null(snap_ev.mini_chips_grid, "快照必须包含 MiniChipsGrid 牌库网格")
	assert_equal(snap_ev.mini_chips_grid.get_child_count(), 8, "美杜莎快照必须精确显示 8 张专属牌库芯片")

	var dual_draw_connected_count: int = 0
	for chip in snap_ev.mini_chips_grid.get_children():
		for sub in chip.get_children():
			if not (sub is Label) and sub is Control and (sub as Control).draw.get_connections().size() > 0:
				dual_draw_connected_count += 1
	assert_equal(dual_draw_connected_count, 5, "美杜莎快照必须完整保留全部 5 张双色牌库芯片的自绘信号（不再被 duplicate(0) 破坏）")

	# 2. 切换悬停另一位永恒者前调用 _clear_hover_immediate()，验证旧快照立即移除（无残影/串牌）
	ctrl._clear_hover_immediate()
	assert_equal(ctrl._vp_scale_holder.get_child_count(), 0, "清理悬停后 _vp_scale_holder 必须立即清空为 0，杜绝串牌重叠")

	# 3. 验证复苏清空 exclusive_deck 后，TooltipData 仍能精准追踪 8 张真实卡牌分布
	var st := eng.get_state()
	var any_et_id: StringName = st.eternals.keys()[0]
	var et_state: EternalState = st.get_eternal(any_et_id)
	et_state.exclusive_deck.clear()
	var counts: Dictionary = TooltipData._trace_eternal_card_distribution(String(any_et_id), st)
	assert_equal(int(counts["total"]), 8, "永恒者复苏清空 exclusive_deck 后仍须追踪到全部 8 张真实专属牌库卡牌")

	src_medusa.queue_free()
	board.queue_free()
	await _get_tree().process_frame

func test_king_revived_portrait_3d_depth_and_normal_effect() -> void:
	var depth_tex := ArtCatalog.get_eternal_portrait_depth_texture(&"ET_KING")
	var normal_tex := ArtCatalog.get_eternal_portrait_normal_texture(&"ET_KING")
	var phoenix_depth_tex := ArtCatalog.get_eternal_portrait_depth_texture(&"ET_PHOENIX")
	ArtCatalog.medusa_depth_variant = &"a"
	var medusa_depth_a := ArtCatalog.get_eternal_portrait_depth_texture(&"ET_MEDUSA")
	ArtCatalog.toggle_medusa_depth_variant()
	var medusa_depth_b := ArtCatalog.get_eternal_portrait_depth_texture(&"ET_MEDUSA")
	ArtCatalog.medusa_depth_variant = &"a"
	assert_not_null(depth_tex, "国王 E-03-depth.jpg 深度图必须可加载")
	assert_not_null(normal_tex, "国王 E-03-normal.jpg 法线贴图必须可加载")
	assert_not_null(phoenix_depth_tex, "凤凰 E-01-depth.jpg 深度图必须可加载")
	assert_not_null(medusa_depth_a, "美杜莎 A 版深度图 E-09-depth-a.jpg 必须可加载")
	assert_not_null(medusa_depth_b, "美杜莎 B 版深度图 E-09-depth-b.jpg 必须可加载")
	assert_true(medusa_depth_a != medusa_depth_b, "美杜莎 A/B 两张深度图必须为不同贴图资产")

	var depth_sh := load("res://assets/shaders/eternal_portrait_3d_depth.gdshader") as Shader
	assert_not_null(depth_sh, "eternal_portrait_3d_depth.gdshader 必须可加载")
	if depth_sh != null:
		assert_true(depth_sh.code.contains("uniform sampler2D depth_tex"), "方案 A 着色器必须声明 depth_tex")
		assert_true(depth_sh.code.contains("uniform vec2 tilt_offset"), "着色器必须声明 tilt_offset")
		assert_true(depth_sh.code.contains("varying vec4 v_modulate"), "必须通过 vertex varying 传递 modulate 防止 COLOR 平方发黑")

	var king_card: EternalCardView = CardHover3DController.PREFAB_ETERNAL_CARD.instantiate() as EternalCardView
	_get_tree().root.add_child(king_card)
	await _get_tree().process_frame
	king_card.eternal_id = &"ET_KING"
	king_card.current_status = EternalState.Status.SLEEPING
	king_card.set_display_context(EternalCardView.DisplayContext.FIELD_SLEEPING)

	assert_false(king_card.apply_hover_3d_depth_material(true, Vector2(0.5, -0.3)), "未复苏沉睡态国王不应启用 3D 深度立体材质")

	king_card.current_status = EternalState.Status.AWAKENED
	king_card.set_display_context(EternalCardView.DisplayContext.REVIVAL_SHRINE)
	assert_true(king_card.apply_hover_3d_depth_material(true, Vector2(0.6, -0.4)), "复苏态国王悬停时必须启用 2.5D 深度+法线立体材质")
	var mat := king_card._art_portrait_rect.material as ShaderMaterial
	assert_not_null(mat, "复苏态国王立绘必须绑定 ShaderMaterial")
	if mat != null:
		assert_equal(mat.get_shader_parameter("tilt_offset"), Vector2(0.6, -0.4), "Shader tilt_offset 必须实时同步")

	king_card.queue_free()
	await _get_tree().process_frame

	# 验证复苏区神座槽位（Panel + is_eternal meta）触发的 Tooltip 必须返回有效避让包围盒且 0 重叠
	var tip := UniversalHoverTooltip.new()
	_get_tree().root.add_child(tip)
	var shrine_slot := Panel.new()
	shrine_slot.position = Vector2(520.0, 24.0)
	shrine_slot.size = Vector2(114.0, 158.0)
	_get_tree().root.add_child(shrine_slot)
	await _get_tree().process_frame

	var td := TooltipData.build_eternal_tooltip_data("ET_KING")
	td.source_node = shrine_slot
	td.set_meta("is_eternal", true)
	td.set_meta("eternal_id", &"ET_KING")
	tip.current_data = td

	var avoid_rect: Rect2 = tip._resolve_card_avoid_rect(Vector2(1920.0, 1080.0))
	assert_true(avoid_rect.size.x > shrine_slot.size.x, "复苏区神座槽位必须生成 3D 放大避让包围盒")
	var tip_pos := UniversalHoverTooltip.calculate_avoiding_rect_position(avoid_rect, Vector2(420.0, 360.0), Vector2(1920.0, 1080.0), 18.0)
	assert_false(Rect2(tip_pos, Vector2(420.0, 360.0)).intersects(avoid_rect), "复苏区 Tips 必须与放大后的神座永恒者卡牌 0 重叠")

	shrine_slot.queue_free()
	tip.queue_free()
	await _get_tree().process_frame
