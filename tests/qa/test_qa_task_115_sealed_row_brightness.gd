# tests/qa/test_qa_task_115_sealed_row_brightness.gd
# Task #115 【bug】场地UI-封死后又变亮 独立异源 QA 验收套件
# 严格依据官方规则母本与 Comment #323 (RCA) 全量复现场景编写黑盒端到端、几何审计与破坏性打压用例，
# 严禁复用开发/Bugfixer 同源测试脚本。
class_name TestQATask115SealedRowBrightness
extends "res://tests/framework/test_case.gd"

const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")
const UIGeometryAuditorScript := preload("res://tests/framework/ui_geometry_auditor.gd")

const EXPECTED_SEALED_MODULATE := Color(0.45, 0.45, 0.45, 0.6)

func _init() -> void:
	super._init("【QA-115】场地封锁行跨回合选牌/拖拽/营地引导/模式切换持续暗灰不可交互独立验收套件")

func run_tests() -> void:
	await test_qa_115_1_cave_row_seal_cross_turn_select_drag_cancel_and_mode_switch()
	await test_qa_115_2_mountain_row_seal_and_camp_reward_guidance_no_washout()
	await test_qa_115_3_multi_row_seal_hover_click_drop_and_minotaur_defense()
	await test_qa_115_4_adversarial_stress_tween_kill_and_unseal_recovery()
	await test_qa_115_5_ui_geometry_and_occlusion_audit_1920x1080()

# ==============================================================================
# 通用黑盒舞台搭建与清理工具
# ==============================================================================
func _mount_in_1080p_stage(node: Control) -> Control:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	tree.root.size = Vector2i(1920, 1080)
	var stage := Control.new()
	stage.name = "QA115Stage"
	stage.custom_minimum_size = Vector2(1920, 1080)
	stage.size = Vector2(1920, 1080)
	tree.root.add_child(stage)
	stage.add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await tree.process_frame
	await tree.process_frame
	return stage

func _unmount_stage(stage: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if stage != null and is_instance_valid(stage):
		if stage.get_parent() != null:
			stage.get_parent().remove_child(stage)
		stage.queue_free()
	if tree != null:
		await tree.process_frame
		await tree.process_frame

func _make_number_def(id_tag: String, num: int, col: CardDefinition.CardColor) -> CardDefinition:
	var def := CardDefinition.new()
	def.card_id = StringName("QA115_%s_%d_%d" % [id_tag, num, int(col)])
	def.card_type = CardDefinition.CardType.NUMBER
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	return def

func _make_ability_def(id_tag: String, ability_id: StringName) -> CardDefinition:
	var def := CardDefinition.new()
	def.card_id = StringName("QA115_AB_%s" % id_tag)
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = ability_id
	def.eternal_group = &"ET_MINOTAUR"
	def.description = "QA 能力测试牌"
	return def

func _inject_hand_number_card(st: GameState, seat_id: int, id_tag: String, num: int, col: CardDefinition.CardColor) -> CardInstance:
	var inst := st.create_card_instance(_make_number_def(id_tag, num, col), seat_id)
	CardZones.move_card(st, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

func _inject_hand_ability_card(st: GameState, seat_id: int, id_tag: String, ability_id: StringName) -> CardInstance:
	var inst := st.create_card_instance(_make_ability_def(id_tag, ability_id), seat_id)
	CardZones.move_card(st, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

## 将指定行推进至第 4 轮（仅留第 7 个末槽未填）
func _prepare_row_for_round4_seal(st: GameState, row: int, is_descending: bool) -> void:
	st.field.row_laps[row] = 3
	st.field.row_capacities[row] = FieldState.MAX_SLOTS_PER_ROW
	if row < st.row_eternal_stacks.size():
		st.row_eternal_stacks[row].clear()
	var colors := [
		CardDefinition.CardColor.RED,
		CardDefinition.CardColor.BLUE,
		CardDefinition.CardColor.GREEN,
		CardDefinition.CardColor.YELLOW,
		CardDefinition.CardColor.PURPLE,
		CardDefinition.CardColor.RED
	]
	for s in range(6):
		var num := (9 - s) if is_descending else (s + 1)
		var c := st.create_card_instance(_make_number_def("PRE_%d_%d" % [row, s], num, colors[s]), -1)
		CardZones.move_card(st, c.instance_id, CardInstance.Zone.FIELD, {"row": row, "slot": s})

func _dismiss_handover_if_visible(main: Main) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if main != null and main.handover_overlay != null and main.handover_overlay.visible:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		main.handover_overlay._gui_input(ev)
		# 等待 _dismiss(animated=true) 的 0.15s 淡出动画结束或直接确保隐藏
		for _i in range(15):
			await tree.create_timer(0.02).timeout
		if main.handover_overlay.visible:
			main.handover_overlay._dismiss(false)
			await tree.process_frame

func _assert_row_strictly_sealed(bv: BoardView, row: int, phase_tag: String, expect_occupied_cards: bool = true) -> void:
	assert_true(row >= 0 and row < bv.field_slot_nodes.size(), "[%s] 行 %d 节点集合必须存在" % [phase_tag, row])
	var slots: Array = bv.field_slot_nodes[row]
	assert_equal(slots.size(), 7, "[%s] 第4轮封门行 %d 应包含 7 个卡槽" % [phase_tag, row])
	for s in range(slots.size()):
		var slot_node: CardSlot = slots[s]
		assert_true(slot_node.is_sealed, "[%s] Row %d Slot %d is_sealed 必须为 true" % [phase_tag, row, s])
		assert_false(slot_node.is_legal, "[%s] Row %d Slot %d is_legal 必须为 false" % [phase_tag, row, s])
		assert_false(slot_node.is_camp_highlight, "[%s] Row %d Slot %d is_camp_highlight 必须为 false" % [phase_tag, row, s])
		assert_equal(slot_node.mouse_filter, Control.MOUSE_FILTER_IGNORE, "[%s] Row %d Slot %d mouse_filter 必须为 MOUSE_FILTER_IGNORE" % [phase_tag, row, s])
		assert_true(
			slot_node.modulate.is_equal_approx(EXPECTED_SEALED_MODULATE),
			"[%s] Row %d Slot %d modulate 必须维持暗灰半透明 (实际: %s)" % [phase_tag, row, s, str(slot_node.modulate)]
		)
		assert_equal(slot_node.mouse_default_cursor_shape, Control.CURSOR_ARROW, "[%s] Row %d Slot %d 光标形态应保持默认箭头" % [phase_tag, row, s])
		if expect_occupied_cards:
			assert_not_null(slot_node.current_card_view, "[%s] Row %d Slot %d 第4轮保留卡牌视图不得丢失" % [phase_tag, row, s])
	if bv.terrain_presenter != null and bv.terrain_presenter.has_method("get_terrain_tag_node"):
		var t_node = bv.terrain_presenter.get_terrain_tag_node(row)
		if t_node is TerrainCardSlot:
			var t_slot := t_node as TerrainCardSlot
			assert_true(t_slot.is_sealed, "[%s] 左侧 TerrainCardSlot(%d) is_sealed 必须为 true" % [phase_tag, row])
			if t_slot.seal_overlay != null:
				assert_true(t_slot.seal_overlay.visible, "[%s] 左侧 TerrainCardSlot(%d) seal_overlay 必须可见" % [phase_tag, row])

# ==============================================================================
# 用例 1：洞穴行第4轮封门 -> 跨回合 -> 点击选牌 -> 拖拽 -> 取消 -> 制宝/传牌模式切换
# ==============================================================================
func test_qa_115_1_cave_row_seal_cross_turn_select_drag_cancel_and_mode_switch() -> void:
	print("\n  >>> [QA-115-01] Main.tscn 黑盒端到端：洞穴行第4轮封门 + 跨回合选牌/拖拽/取消/制宝传牌全流程")
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = PREFAB_MAIN.instantiate()
	var stage := await _mount_in_1080p_stage(main)

	main.router.set_mode(SceneRouter.GameMode.PASS_AND_PLAY)
	main.current_run_config = StageRunConfig.create_multiplayer(2)
	main.start_gameplay("STAGE_A_NATURE_STAR", 11501)
	await tree.process_frame
	await tree.process_frame

	assert_true(main.engine.lifecycle.require_presentation_sync, "Main 对局必须开启 PresentationSync 同步")
	assert_not_null(main.presentation_sync, "Main 必须挂载 PresentationSyncController")

	var st: GameState = main.engine.get_state()
	var bv: BoardView = main.board_view
	await _dismiss_handover_if_visible(main)

	# 准备洞穴行（Row 1，严格降序 9->8->7->6->5->4）第 4 轮末槽
	_prepare_row_for_round4_seal(st, FieldState.ROW_CAVE, true)
	# 为当前席位注入一张 3 蓝（严格 < 4 且与红不同色）打入洞穴末槽，以及下一回合席位的数字/能力牌
	var seal_card := _inject_hand_number_card(st, st.current_seat_id, "CAVE_SEAL", 3, CardDefinition.CardColor.BLUE)
	var next_seat := 1 if st.current_seat_id == 0 else 0
	var next_num_card := _inject_hand_number_card(st, next_seat, "NEXT_NUM", 7, CardDefinition.CardColor.RED)
	var next_num_card2 := _inject_hand_number_card(st, next_seat, "NEXT_NUM2", 3, CardDefinition.CardColor.BLUE)
	var next_ab_card := _inject_hand_ability_card(st, next_seat, "NEXT_AB", &"ABILITY_MINOTAUR")

	# 为工坊提供 1 个已复苏的被诅咒永恒者，保证 btn_mode_craft 在 UI 中可正常点击进入 CRAFT_MODE
	var phoenix := st.get_eternal(&"ET_PHOENIX")
	if phoenix != null:
		phoenix.revive_into_shrine(0)
		st.revival_shrine = [&"ET_PHOENIX"]

	bv.refresh_all()
	await tree.process_frame

	# 1. 真实黑盒点击手牌 -> 点击洞穴行末槽 (1, 5) 封门
	var seal_cv: Control = bv.hand_card_nodes.get(seal_card.instance_id, null)
	assert_not_null(seal_cv, "洞穴封门牌视图必须存在于 hand_card_nodes")
	seal_cv.card_clicked.emit(seal_cv)
	await tree.process_frame

	var target_cave_slot: CardSlot = bv.field_slot_nodes[FieldState.ROW_CAVE][6]
	assert_true(target_cave_slot.is_legal, "封门前洞穴第7槽必须合法高亮")
	target_cave_slot.slot_clicked.emit(FieldState.ROW_CAVE, 6, false)

	# 等待 PresentationSync 帧末释放并触发 turn_started
	await tree.process_frame
	await tree.process_frame
	await tree.process_frame

	assert_true(st.field.is_row_sealed(FieldState.ROW_CAVE), "洞穴行第4轮填满后必须已封门")
	assert_equal(st.current_seat_id, next_seat, "PresentationSync 释放后必须推进到下一回合席位")
	await _dismiss_handover_if_visible(main)
	await tree.process_frame

	_assert_row_strictly_sealed(bv, FieldState.ROW_CAVE, "洞穴封门切回合初")

	# 2. 下一回合点击手牌选牌（触发 PlayState -> highlight_slots_requested）
	var next_num_cv: Control = bv.hand_card_nodes.get(next_num_card.instance_id, null)
	assert_not_null(next_num_cv, "下一回合数字牌视图必须存在")
	next_num_cv.card_clicked.emit(next_num_cv)
	await tree.process_frame

	_assert_row_strictly_sealed(bv, FieldState.ROW_CAVE, "下一回合点击手牌选牌后")
	# 正向对照：未封印的山脉行 (Row 0) 首个空槽必须正常亮起且可放牌
	var mountain_slot0: CardSlot = bv.field_slot_nodes[FieldState.ROW_MOUNTAIN][0]
	assert_false(mountain_slot0.is_sealed, "未封印山脉行槽位 is_sealed 必须为 false")
	assert_true(mountain_slot0.is_legal, "选牌后未封印山脉行空槽必须正常高亮 is_legal == true")
	assert_true(mountain_slot0.modulate.r > 0.95 and mountain_slot0.modulate.a > 0.95, "未封印高亮槽位应保持正常亮度")
	assert_equal(mountain_slot0.mouse_filter, Control.MOUSE_FILTER_STOP, "未封印槽位 mouse_filter 必须为 MOUSE_FILTER_STOP")
	assert_true(mountain_slot0._can_drop_data(Vector2.ZERO, {"type": "card", "card_id": next_num_card.instance_id}), "未封印合法槽位应允许拖放")

	# 3. 再次点击取消选牌（回退 IDLE -> highlight_slots_requested([])）
	next_num_cv.card_clicked.emit(next_num_cv)
	await tree.process_frame
	_assert_row_strictly_sealed(bv, FieldState.ROW_CAVE, "取消选牌回退 IDLE 后")

	# 4. 触发 NumberCardView._get_drag_data() 真实拖拽（未选中状态直接拖拽触发 card_clicked + 预览）
	var drag_payload1: Variant = next_num_cv._get_drag_data(Vector2(10, 10))
	assert_true(drag_payload1 is Dictionary and drag_payload1.get("card_id", -1) == next_num_card.instance_id, "NumberCardView._get_drag_data 应返回拖拽负载")
	await tree.process_frame
	_assert_row_strictly_sealed(bv, FieldState.ROW_CAVE, "NumberCardView._get_drag_data 拖拽中")

	# 触发拖拽结束通知
	target_cave_slot.notification(Control.NOTIFICATION_DRAG_END)
	await tree.process_frame
	_assert_row_strictly_sealed(bv, FieldState.ROW_CAVE, "NOTIFICATION_DRAG_END 结束拖拽后")

	# 5. 触发另一张卡 AbilityCardView._get_drag_data() 拖拽
	var next_ab_cv: Control = bv.hand_card_nodes.get(next_ab_card.instance_id, null)
	assert_not_null(next_ab_cv, "下一回合能力牌视图必须存在")
	var drag_payload2: Variant = next_ab_cv._get_drag_data(Vector2(10, 10))
	assert_true(drag_payload2 is Dictionary and drag_payload2.get("card_id", -1) == next_ab_card.instance_id, "AbilityCardView._get_drag_data 应返回拖拽负载")
	await tree.process_frame
	_assert_row_strictly_sealed(bv, FieldState.ROW_CAVE, "AbilityCardView._get_drag_data 拖拽后")

	# 6. 点击制宝按钮切换至 CRAFT_MODE，选中素材再取消退出
	assert_false(bv.btn_mode_craft.disabled, "存在受诅咒永恒者时制宝按钮必须可用")
	bv.btn_mode_craft.pressed.emit()
	await tree.process_frame
	assert_equal(bv.state_machine.current_state, InputStateMachine.State.CRAFT_MODE, "点击制宝按钮应进入 CRAFT_MODE")
	var craft_cv: Control = bv.hand_card_nodes.get(next_num_card2.instance_id, null)
	if craft_cv != null:
		craft_cv.card_clicked.emit(craft_cv)
		await tree.process_frame
	_assert_row_strictly_sealed(bv, FieldState.ROW_CAVE, "CRAFT_MODE 选材期间")
	bv.state_machine.cancel_action()
	await tree.process_frame
	_assert_row_strictly_sealed(bv, FieldState.ROW_CAVE, "CRAFT_MODE 取消退出后")

	# 7. 点击传牌按钮切换至 GIVE_MODE，选中手牌并退出
	bv.btn_mode_give.pressed.emit()
	await tree.process_frame
	assert_equal(bv.state_machine.current_state, InputStateMachine.State.GIVE_MODE, "点击传牌按钮应进入 GIVE_MODE")
	var give_cv: Control = bv.hand_card_nodes.get(next_num_card.instance_id, null)
	if give_cv != null:
		give_cv.card_clicked.emit(give_cv)
		await tree.process_frame
	_assert_row_strictly_sealed(bv, FieldState.ROW_CAVE, "GIVE_MODE 选牌期间")
	bv.state_machine.cancel_action()
	await tree.process_frame
	_assert_row_strictly_sealed(bv, FieldState.ROW_CAVE, "GIVE_MODE 取消退出后")

	await _unmount_stage(stage)

# ==============================================================================
# 用例 2：山脉行第4轮封门 -> AWAITING_CAMP_REWARD_TARGET 当帧防冲刷 -> 落营地卡 -> 跨回合拖拽
# ==============================================================================
func test_qa_115_2_mountain_row_seal_and_camp_reward_guidance_no_washout() -> void:
	print("\n  >>> [QA-115-02] 山脉行第4轮封门进入 AWAITING_CAMP_REWARD_TARGET 与跨回合交互全链路验证")
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = PREFAB_MAIN.instantiate()
	var stage := await _mount_in_1080p_stage(main)

	main.router.set_mode(SceneRouter.GameMode.SOLO_GOLEM)
	main.current_run_config = StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR")
	main.start_gameplay("STAGE_A_NATURE_STAR", 11502)
	await tree.process_frame
	await tree.process_frame

	var st: GameState = main.engine.get_state()
	var bv: BoardView = main.board_view

	# 准备山脉行（Row 0，严格升序 1->2->3->4->5->6）第4轮末槽
	_prepare_row_for_round4_seal(st, FieldState.ROW_MOUNTAIN, false)
	var seal_m_card := _inject_hand_number_card(st, st.current_seat_id, "MTN_SEAL", 7, CardDefinition.CardColor.BLUE)
	var next_seat := (st.current_seat_id + 1) % st.players.size()
	var next_turn_card := _inject_hand_number_card(st, next_seat, "MTN_NEXT", 2, CardDefinition.CardColor.GREEN)

	bv.refresh_all()
	await tree.process_frame

	# 1. 点击手牌与山脉第 7 槽完成第 4 轮封门
	var seal_cv: Control = bv.hand_card_nodes.get(seal_m_card.instance_id, null)
	assert_not_null(seal_cv, "SOLO_GOLEMS 下当前活动魔像的封门牌视图必须存在")
	seal_cv.card_clicked.emit(seal_cv)
	await tree.process_frame
	bv.field_slot_nodes[FieldState.ROW_MOUNTAIN][6].slot_clicked.emit(FieldState.ROW_MOUNTAIN, 6, false)
	await tree.process_frame
	await tree.process_frame

	# 2. 核心防冲刷验证：山脉封门后立即进入 AWAITING_CAMP_REWARD_TARGET，不得被 _sync_camp_reward_guidance 或 cancel_to_idle 冲刷变亮
	assert_equal(st.phase, GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "山脉第4轮封门后必须进入 AWAITING_CAMP_REWARD_TARGET")
	assert_true(st.field.is_row_sealed(FieldState.ROW_MOUNTAIN), "山脉行必须已封印")
	assert_not_null(bv.camp_guidance_banner, "营地横幅必须存在")
	assert_true(bv.camp_guidance_banner.visible, "AWAITING_CAMP_REWARD_TARGET 下营地横幅必须可见")

	_assert_row_strictly_sealed(bv, FieldState.ROW_MOUNTAIN, "山脉封门当帧 AWAITING_CAMP_REWARD_TARGET")

	# 手动再次触发 cancel_to_idle() 与 _sync_camp_reward_guidance() 模拟重入冲刷
	bv.state_machine.cancel_to_idle()
	bv._sync_camp_reward_guidance()
	await tree.process_frame
	_assert_row_strictly_sealed(bv, FieldState.ROW_MOUNTAIN, "AWAITING_CAMP_REWARD_TARGET 期间重入 cancel_to_idle 后")

	# 校验合法的未封印目标行 (Row 1 与 Row 2 首个空槽) 正常开启营地高亮
	var cave_slot0: CardSlot = bv.field_slot_nodes[FieldState.ROW_CAVE][0]
	var camp_slot0: CardSlot = bv.field_slot_nodes[FieldState.ROW_CAMP][0]
	assert_true(cave_slot0.is_camp_highlight and cave_slot0.is_legal, "洞穴行首个空槽必须正常亮起营地引导")
	assert_true(camp_slot0.is_camp_highlight and camp_slot0.is_legal, "营地行首个空槽必须正常亮起营地引导")
	assert_equal(cave_slot0.mouse_filter, Control.MOUSE_FILTER_STOP, "正常营地目标槽 mouse_filter 必须为 MOUSE_FILTER_STOP")

	# 3. 点击洞穴行首个空槽放置营地卡 -> 结束本轮并切入下一魔像回合
	cave_slot0.slot_clicked.emit(FieldState.ROW_CAVE, 0, false)
	await tree.process_frame
	await tree.process_frame
	await tree.process_frame

	assert_true(st.phase != GameState.Phase.AWAITING_CAMP_REWARD_TARGET, "营地卡放置后必须退出挂起态")
	assert_equal(st.current_seat_id, next_seat, "放置营地卡后必须推进至下一魔像席位")
	_assert_row_strictly_sealed(bv, FieldState.ROW_MOUNTAIN, "放置营地卡切换下一回合初")

	# 4. 下一回合在 SOLO_GOLEMS 托盘点击与拖拽手牌，山脉行必须持续维持暗灰
	var next_cv: Control = bv.hand_card_nodes.get(next_turn_card.instance_id, null)
	assert_not_null(next_cv, "下一魔像回合手牌视图必须存在")
	next_cv.card_clicked.emit(next_cv)
	await tree.process_frame
	_assert_row_strictly_sealed(bv, FieldState.ROW_MOUNTAIN, "山脉封门后下一回合点击选牌")

	var drag_data: Variant = next_cv._get_drag_data(Vector2(8, 8))
	assert_true(drag_data is Dictionary, "下一回合手牌拖拽必须正常返回牌数据")
	await tree.process_frame
	_assert_row_strictly_sealed(bv, FieldState.ROW_MOUNTAIN, "山脉封门后下一回合 _get_drag_data 拖拽")

	# 正向校验未封印行洞穴第2槽（刚放了营地卡后的下一空槽）正常高亮
	var cave_slot1: CardSlot = bv.field_slot_nodes[FieldState.ROW_CAVE][1]
	assert_false(cave_slot1.is_sealed, "洞穴行未封印槽位 is_sealed 必须为 false")
	assert_true(cave_slot1.is_legal, "选牌后洞穴行空槽 (1, 1) 必须正常高亮")

	await _unmount_stage(stage)

# ==============================================================================
# 用例 3：多行封门 + 悬停 / 点击 / 拖放 / 米诺陶置换注入拦截 + 正常行实际落牌
# ==============================================================================
func test_qa_115_3_multi_row_seal_hover_click_drop_and_minotaur_defense() -> void:
	print("\n  >>> [QA-115-03] 多行同时封门：悬停放大/点击/拖放/米诺陶置换全拦截 & 未封印行正常落牌")
	var tree := Engine.get_main_loop() as SceneTree
	var bv: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var stage := await _mount_in_1080p_stage(bv)

	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_multiplayer(2)
	cfg.dynamic_terrain_bottom = false
	var st := engine.initialize_stage_a(cfg, 11503)
	bv.setup(engine)

	# 同时封印山脉行 (Row 0) 与营地行 (Row 2)，保留洞穴行 (Row 1) 开放
	_prepare_row_for_round4_seal(st, FieldState.ROW_MOUNTAIN, false)
	var m7 := st.create_card_instance(_make_number_def("M7", 7, CardDefinition.CardColor.BLUE), -1)
	CardZones.move_card(st, m7.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_MOUNTAIN, "slot": 6})
	st.field.complete_and_seal_row(FieldState.ROW_MOUNTAIN)

	_prepare_row_for_round4_seal(st, FieldState.ROW_CAMP, false)
	var camp7 := st.create_card_instance(_make_number_def("C7", 7, CardDefinition.CardColor.BLUE), -1)
	CardZones.move_card(st, camp7.instance_id, CardInstance.Zone.FIELD, {"row": FieldState.ROW_CAMP, "slot": 6})
	st.field.complete_and_seal_row(FieldState.ROW_CAMP)

	var cur_seat := st.current_seat_id
	var hand_num := _inject_hand_number_card(st, cur_seat, "PLAY_CAVE", 5, CardDefinition.CardColor.GREEN)
	var hand_mino := _inject_hand_ability_card(st, cur_seat, "MINO_SEALED", &"ABILITY_MINOTAUR")

	bv.refresh_all()
	await tree.process_frame

	_assert_row_strictly_sealed(bv, FieldState.ROW_MOUNTAIN, "多行封印-山脉")
	_assert_row_strictly_sealed(bv, FieldState.ROW_CAMP, "多行封印-营地")

	# 1. 对已封印槽位强行注入悬停、鼠标点击信号与各类拖放测试
	var sealed_slot: CardSlot = bv.field_slot_nodes[FieldState.ROW_MOUNTAIN][2]
	var slot_clicked_spy := {"count": 0}
	sealed_slot.slot_clicked.connect(func(_r: int, _s: int, _ir: bool): slot_clicked_spy["count"] += 1)

	sealed_slot._on_mouse_entered()
	await tree.process_frame
	assert_equal(sealed_slot.scale, Vector2.ONE, "已封印槽位触发 mouse_entered 时不得产生悬停放大动效")
	sealed_slot._on_mouse_exited()
	await tree.process_frame

	var click_ev := InputEventMouseButton.new()
	click_ev.button_index = MOUSE_BUTTON_LEFT
	click_ev.pressed = true
	sealed_slot._on_gui_input(click_ev)
	assert_equal(slot_clicked_spy["count"], 0, "已封印槽位 _on_gui_input 左键必须被阻断，严禁发射 slot_clicked")

	# 校验普通数字牌与米诺陶置换能力牌的 _can_drop_data 与 _drop_data 拦截
	assert_false(sealed_slot._can_drop_data(Vector2.ZERO, {"type": "card", "card_id": hand_num.instance_id}), "已封印槽位必须拒绝普通数字牌拖放")
	assert_false(sealed_slot._can_drop_data(Vector2.ZERO, {"type": "card", "card_id": hand_mino.instance_id}), "已封印槽位必须拒绝米诺陶置换能力牌拖放")
	sealed_slot._drop_data(Vector2.ZERO, {"type": "card", "card_id": hand_mino.instance_id})
	assert_equal(slot_clicked_spy["count"], 0, "已封印槽位调用 _drop_data 不得穿透触发 slot_clicked")

	# 2. 选中米诺陶能力卡后，再次核实封印行全部槽位依然保持暗灰与 is_legal == false
	bv.state_machine.on_hand_card_clicked(hand_mino.instance_id)
	await tree.process_frame
	_assert_row_strictly_sealed(bv, FieldState.ROW_MOUNTAIN, "选中米诺陶后-山脉")
	_assert_row_strictly_sealed(bv, FieldState.ROW_CAMP, "选中米诺陶后-营地")
	# 未封印洞穴空槽无牌，若有其它占用则测高亮；取消再改选普通牌实际落入洞穴行
	bv.state_machine.cancel_action()
	await tree.process_frame

	# 3. 黑盒点击普通手牌落入未封印洞穴行 (Row 1, Slot 0)
	var hand_before := st.get_player(cur_seat).hand.size()
	bv.state_machine.on_hand_card_clicked(hand_num.instance_id)
	await tree.process_frame
	var open_cave_slot0: CardSlot = bv.field_slot_nodes[FieldState.ROW_CAVE][0]
	assert_true(open_cave_slot0.is_legal, "未封印洞穴空槽必须正常高亮")
	open_cave_slot0.slot_clicked.emit(FieldState.ROW_CAVE, 0, false)
	await tree.process_frame

	assert_equal(st.field.get_card_at(FieldState.ROW_CAVE, 0), hand_num.instance_id, "未封印洞穴行必须正常完成落牌")
	assert_equal(st.get_player(cur_seat).hand.size(), hand_before - 1, "正常落牌后原席位手牌必须减 1")
	_assert_row_strictly_sealed(bv, FieldState.ROW_MOUNTAIN, "未封印行落牌后-山脉")
	_assert_row_strictly_sealed(bv, FieldState.ROW_CAMP, "未封印行落牌后-营地")

	await _unmount_stage(stage)

# ==============================================================================
# 用例 4：逆向破坏打压（高频交互/先高亮后瞬间封印杀脉冲/恶意清槽重设/解封恢复）
# ==============================================================================
func test_qa_115_4_adversarial_stress_tween_kill_and_unseal_recovery() -> void:
	print("\n  >>> [QA-115-04] 逆向破坏打压：脉冲 Tween 强杀、高频重入轰炸、槽内插卡保护与解封恢复")
	var tree := Engine.get_main_loop() as SceneTree
	var slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
	var stage := await _mount_in_1080p_stage(slot)
	slot.setup(0, 2, false)

	# 1. 先激活高亮脉冲 Tween（每 0.38s/0.40s 修改 self.modulate），再立刻切换为封印态
	slot.set_camp_highlight(true)
	await tree.process_frame
	assert_true(slot.pulse_tween != null and slot.pulse_tween.is_valid(), "营地高亮必须启动了活跃的 pulse_tween")

	slot.set_sealed(true)
	# 等待多帧（跨过 0.45s）确认被杀死的 pulse_tween 不会偷改 modulate
	for _i in range(6):
		await tree.create_timer(0.08).timeout
	assert_true(slot.pulse_tween == null or not slot.pulse_tween.is_valid(), "set_sealed(true) 后 pulse_tween 必须已被彻底 kill")
	assert_true(slot.modulate.is_equal_approx(EXPECTED_SEALED_MODULATE), "封印并跨越多帧后 modulate 必须保持暗灰 (0.45,0.45,0.45,0.6)")

	# 2. 高频恶意 API 轰炸（交替 set_legal / set_camp_highlight / clear_card_view / set_card_view / _update_style）
	var dummy_card := Panel.new()
	dummy_card.custom_minimum_size = Vector2(90, 120)
	for i in range(20):
		slot.set_legal(true)
		slot.set_camp_highlight(true)
		slot.set_legal(false)
		slot._update_style()
	slot.set_card_view(dummy_card, 9999)
	await tree.process_frame
	assert_true(slot.is_sealed, "高频轰炸后 is_sealed 仍须为 true")
	assert_false(slot.is_legal, "高频轰炸后 is_legal 仍须为 false")
	assert_false(slot.is_camp_highlight, "高频轰炸后 is_camp_highlight 仍须为 false")
	assert_equal(slot.mouse_filter, Control.MOUSE_FILTER_IGNORE, "高频轰炸及 set_card_view 后 mouse_filter 仍须为 MOUSE_FILTER_IGNORE")
	assert_true(slot.modulate.is_equal_approx(EXPECTED_SEALED_MODULATE), "高频轰炸及 set_card_view 后 modulate 仍须为暗灰")

	slot.clear_card_view()
	await tree.process_frame
	assert_true(slot.modulate.is_equal_approx(EXPECTED_SEALED_MODULATE), "clear_card_view 后已封印槽位仍须保持暗灰")

	# 3. 解封恢复（如重开一局 refresh_all 调用 set_sealed(false)）
	slot.set_sealed(false)
	await tree.process_frame
	assert_false(slot.is_sealed, "set_sealed(false) 后 is_sealed 必须复位为 false")
	assert_equal(slot.mouse_filter, Control.MOUSE_FILTER_STOP, "解封后 mouse_filter 必须恢复为 MOUSE_FILTER_STOP")
	assert_true(slot.modulate.is_equal_approx(Color.WHITE), "解封后 modulate 必须恢复为 Color.WHITE")

	slot.set_legal(true)
	await tree.process_frame
	assert_true(slot.is_legal, "解封后应能正常激活 is_legal")

	await _unmount_stage(stage)

# ==============================================================================
# 用例 5：UI 几何与遮挡自动审计 (1920x1080 标准视口)
# ==============================================================================
func test_qa_115_5_ui_geometry_and_occlusion_audit_1920x1080() -> void:
	print("\n  >>> [QA-115-05] 1920x1080 视口下封印行 + 营地引导横幅 UI 几何与遮挡审计")
	var tree := Engine.get_main_loop() as SceneTree
	var bv: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var stage := await _mount_in_1080p_stage(bv)

	var engine := GameEngine.new()
	var st := engine.initialize_stage_a(StageRunConfig.create_multiplayer(2), 11505)
	bv.setup(engine)

	# 构造山脉行封门并进入营地奖励引导，同时让洞穴行第 1 个空槽亮起
	_prepare_row_for_round4_seal(st, FieldState.ROW_MOUNTAIN, false)
	var m7 := _inject_hand_number_card(st, st.current_seat_id, "GEO_M7", 7, CardDefinition.CardColor.BLUE)
	bv.refresh_all()
	await tree.process_frame

	bv.state_machine.on_hand_card_clicked(m7.instance_id)
	await tree.process_frame
	bv.field_slot_nodes[FieldState.ROW_MOUNTAIN][6].slot_clicked.emit(FieldState.ROW_MOUNTAIN, 6, false)
	await tree.process_frame
	await tree.process_frame

	var audit_camp := UIGeometryAuditorScript.audit_tree(bv, true)
	if not audit_camp.passed:
		for issue in audit_camp.issues:
			print("  [几何审计异常] %s" % issue)
	assert_true(audit_camp.passed, "山脉封门 + 营地横幅激活状态下 1920x1080 UI 几何审计必须 100% 通过")

	# 放置营地卡并切入下一回合选牌态再次审计
	bv.field_slot_nodes[FieldState.ROW_CAVE][0].slot_clicked.emit(FieldState.ROW_CAVE, 0, false)
	await tree.process_frame
	var next_p := st.get_current_player()
	if not next_p.hand.is_empty():
		bv.state_machine.on_hand_card_clicked(next_p.hand[0])
		await tree.process_frame

	var audit_select := UIGeometryAuditorScript.audit_tree(bv, true)
	if not audit_select.passed:
		for issue in audit_select.issues:
			print("  [几何审计异常] %s" % issue)
	assert_true(audit_select.passed, "封门后下一回合选牌高亮状态下 1920x1080 UI 几何审计必须 100% 通过")

	await _unmount_stage(stage)
