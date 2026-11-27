# QA 独立异源黑盒验收套件：Task #102（永恒者卡牌与复苏区 UI 统一优化）
# 严格依据 docs/designer/PRD_102_Eternal_Card_Revival_UI_Unification.md 与官方规则母本编写
# 严禁复用或照搬 tests/ui/ 自测代码
extends "res://tests/framework/test_case.gd"

const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_REVIVAL_AREA := preload("res://scenes/board/RevivalAreaView.tscn")
const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const GRAYSCALE_SHADER := preload("res://assets/shaders/grayscale_desaturate.gdshader")
const EternalDatabase := preload("res://scripts/core/models/EternalDatabase.gd")
const UIGeometryAuditorScript := preload("res://tests/framework/ui_geometry_auditor.gd")

const ALL_12_ETERNAL_EXPECTED := [
	{"id": &"ET_PHOENIX",  "code": "A-1", "name": "凤凰",   "totem": "🔥", "target": "1",   "hex": "#F8FAFC"},
	{"id": &"ET_MERMAID",  "code": "A-2", "name": "美人鱼", "totem": "🧜", "target": "4",   "hex": "#F8FAFC"},
	{"id": &"ET_KING",     "code": "A-3", "name": "国王",   "totem": "👑", "target": "6",   "hex": "#F8FAFC"},
	{"id": &"ET_FAIRY",    "code": "A-4", "name": "妖精",   "totem": "🧚", "target": "9",   "hex": "#F8FAFC"},
	{"id": &"ET_GHOST",    "code": "B-1", "name": "幽灵",   "totem": "👻", "target": "5·7", "hex": "#F8FAFC"},
	{"id": &"ET_SKELETON", "code": "B-2", "name": "骷髅",   "totem": "💀", "target": "2·8", "hex": "#F8FAFC"},
	{"id": &"ET_WITCH",    "code": "B-3", "name": "女巫",   "totem": "🧙", "target": "R",   "hex": "#38D9D6"},
	{"id": &"ET_VAMPIRE",  "code": "B-4", "name": "吸血鬼", "totem": "🧛", "target": "紫",  "hex": "#C084FC"},
	{"id": &"ET_MEDUSA",   "code": "C-1", "name": "美杜莎", "totem": "🐍", "target": "红",  "hex": "#FF5A5F"},
	{"id": &"ET_MINOTAUR", "code": "C-2", "name": "米诺陶", "totem": "🐂", "target": "蓝",  "hex": "#38BDF8"},
	{"id": &"ET_KRAKEN",   "code": "C-3", "name": "克拉肯", "totem": "🐙", "target": "绿",  "hex": "#4ADE80"},
	{"id": &"ET_MUMMY",    "code": "C-4", "name": "木乃伊", "totem": "🧟", "target": "黄",  "hex": "#FACC15"}
]

func _init() -> void:
	super("【QA-102】永恒者卡牌与复苏区 UI 统一、灰度着色、数字诅咒与几何防重叠独立验收套件")

func run_tests() -> void:
	await test_qa_102_01_grayscale_shader_isolation_and_awakening_color_restore()
	await test_qa_102_02_unified_shrine_structure_and_12_eternals_deck_curse_fidelity()
	await test_qa_102_03_e2e_revival_craft_highlight_banner_cancel_and_98_purify_vfx()
	await test_qa_102_04_corner_clearance_typography_and_1920x1080_geometry_audit()
	await test_qa_102_05_stress_rapid_context_switch_and_purified_guard()

# ==============================================================================
# 通用 1080p 挂载与事件构造工具
# ==============================================================================
func _mount_in_1080p(node: Control, full_rect: bool = true) -> Control:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	tree.root.size = Vector2i(1920, 1080)
	var stage := Control.new()
	stage.name = "QA102Stage"
	stage.custom_minimum_size = Vector2(1920, 1080)
	stage.size = Vector2(1920, 1080)
	tree.root.add_child(stage)
	stage.add_child(node)
	if full_rect:
		node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await tree.process_frame
	await tree.process_frame
	return stage

func _unmount_stage(stage: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if stage != null and is_instance_valid(stage):
		if stage.get_parent() != null:
			stage.get_parent().remove_child(stage)
		stage.free()
	if tree != null:
		await tree.process_frame
		await tree.process_frame

func _make_left_click_event() -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	return ev

func _make_number_def(p_id: StringName, p_num: int, p_color: CardDefinition.CardColor) -> CardDefinition:
	var def := CardDefinition.new()
	def.card_id = p_id
	def.card_type = CardDefinition.CardType.NUMBER
	def.number_value = p_num
	def.primary_color = p_color
	return def

# ==============================================================================
# 用例 1：灰度 Shader 精准作用于未复苏图腾、严禁误伤牌库色块与诅咒、觉醒全彩恢复
# ==============================================================================
func test_qa_102_01_grayscale_shader_isolation_and_awakening_color_restore() -> void:
	print("\n  >>> [QA-102-01] 验证灰度着色器精准隔离与三态渲染切换")
	var tree := Engine.get_main_loop() as SceneTree

	# 1A. 验证灰度着色器资源可加载与参数契约
	assert_not_null(GRAYSCALE_SHADER, "grayscale_desaturate.gdshader 必须成功加载")

	# 1B. 从完整 BoardView 场景验证场地未复苏 EternalCardView
	var bv: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var eng := GameEngine.new()
	var st := eng.initialize_stage_a(StageRunConfig.create_multiplayer(3), 10201)
	bv.setup(eng)
	var stage := await _mount_in_1080p(bv)

	var checked_field_cards := 0
	for r in range(FieldState.ROWS_COUNT):
		var row_cards: Array = bv.row_eternal_nodes[r]
		for ev in row_cards:
			var card := ev as EternalCardView
			assert_not_null(card, "场地第 %d 行必须挂载 EternalCardView" % r)
			assert_equal(card.display_context, EternalCardView.DisplayContext.FIELD_SLEEPING, "场地卡必须处于 FIELD_SLEEPING 上下文")
			assert_true(card.is_portrait_grayscale(), "场地沉睡态图腾 %s 必须启用灰度去饱和" % card.eternal_id)
			assert_null_or_no_shader(card, "场地卡根节点 %s 严禁挂载灰度材质" % card.eternal_id)
			assert_false(card.aura_backdrop.visible, "场地沉睡态光环 AuraBackdrop 必须隐藏")
			assert_false(card.is_curse_glow_active(), "场地沉睡态诅咒徽章不得开启生效脉冲")

			# 精准隔离验证：PortraitIcon 启用 grayscale_desaturate.gdshader，但牌库与诅咒完全不受影响
			var p_mat := card.portrait_icon.material as ShaderMaterial
			assert_not_null(p_mat, "PortraitIcon 必须挂载 ShaderMaterial")
			if p_mat != null:
				assert_equal(p_mat.shader, GRAYSCALE_SHADER, "PortraitIcon 必须使用 grayscale_desaturate.gdshader")
				var desat: float = float(p_mat.get_shader_parameter("desaturate"))
				assert_true(desat >= 0.9, "沉睡态 desaturate 必须 >= 0.9 (实际 %.2f)" % desat)

			assert_true(card.rule_footer_panel.material == null, "RuleFooterPanel 严禁挂载灰度材质")
			assert_true(card.mini_chips_grid.material == null, "MiniChipsGrid 严禁挂载灰度材质")
			assert_true(card.curse_badge_panel.material == null, "沉睡态 CurseBadgePanel 严禁被误置灰")
			assert_equal(card.mini_chips_grid.get_child_count(), 8, "场地卡必须展示完整 8 枚牌库色块")

			var chips_data := EternalDatabase.get_deck_chips_data(card.eternal_id)
			for ci in range(8):
				var chip_panel := card.mini_chips_grid.get_child(ci) as Panel
				assert_true(chip_panel.material == null, "第 %d 枚牌库色块不得挂载灰度材质" % ci)
				var sb := chip_panel.get_theme_stylebox("panel") as StyleBoxFlat
				assert_not_null(sb, "第 %d 枚牌库色块必须具备 StyleBoxFlat" % ci)
				if sb != null:
					assert_true(sb.bg_color.is_equal_approx(Color(chips_data[ci]["color_hex"])), "牌库色块 %d 必须保持原始全彩花色 %s" % [ci, chips_data[ci]["color_hex"]])
			checked_field_cards += 1

	assert_true(checked_field_cards >= 9, "Stage A 场地至少应存在 9 张未复苏永恒者 (实际 %d)" % checked_field_cards)

	# 1C. 觉醒后入驻复苏区：全彩恢复 + 阵营光环点亮 + 诅咒脉冲激活
	var phoenix_id: StringName = st.row_eternal_stacks[0][0]
	var phoenix_et := st.get_eternal(phoenix_id)
	phoenix_et.revive_into_shrine(0)
	st.revival_shrine.append(phoenix_id)
	bv.refresh_all()
	await tree.process_frame

	var shrine_card := bv.revival_area.get_shrine_eternal_card(0)
	assert_not_null(shrine_card, "复苏区神座 0 入驻后必须内嵌 EternalCardView")
	if shrine_card != null:
		assert_equal(shrine_card.display_context, EternalCardView.DisplayContext.REVIVAL_SHRINE, "神座内嵌卡必须处于 REVIVAL_SHRINE 上下文")
		assert_false(shrine_card.is_portrait_grayscale(), "复苏区觉醒态必须解除图腾灰度，恢复彩色")
		assert_true(shrine_card.portrait_icon.material == null, "复苏区觉醒态 PortraitIcon.material 必须为 null")
		assert_true(shrine_card.aura_backdrop.visible, "复苏区觉醒态必须显示阵营主题色光环")
		assert_equal(shrine_card.modulate, Color.WHITE, "复苏区觉醒态卡面 modulate 必须为 Color.WHITE")
		assert_true(shrine_card.is_curse_glow_active(), "复苏区觉醒态诅咒徽章必须开启生效脉冲发光")

	# 1D. 独立校验 3D 翻面动画中点去除灰度材质
	var flip_card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	flip_card.eternal_id = &"ET_MEDUSA"
	flip_card.current_status = EternalState.Status.SLEEPING
	var flip_stage := await _mount_in_1080p(flip_card, false)
	assert_true(flip_card.is_portrait_grayscale(), "翻面动画前必须为灰度")
	var flip_done := {"ok": false}
	flip_card.play_revival_awakening_animation(Vector2(240, 120), func(): flip_done["ok"] = true)
	if flip_card.flip_tween != null and flip_card.flip_tween.is_valid():
		await flip_card.flip_tween.finished
	await tree.process_frame
	assert_true(flip_done["ok"], "翻面动画必须正常结束回调")
	assert_false(flip_card.is_portrait_grayscale(), "翻面动画完成后图腾必须彻底解除灰度变为全彩")
	assert_true(flip_card.portrait_icon.material == null, "翻面动画完成后 PortraitIcon.material 必须为 null")
	await _unmount_stage(flip_stage)

	await _unmount_stage(stage)

func assert_null_or_no_shader(ctrl: Control, msg: String) -> void:
	assert_true(ctrl.material == null, msg)

# ==============================================================================
# 用例 2：双区结构统一、空槽卡背与全 12 位永恒者诅咒徽章/禁色字色母本核验
# ==============================================================================
func test_qa_102_02_unified_shrine_structure_and_12_eternals_deck_curse_fidelity() -> void:
	print("\n  >>> [QA-102-02] 验证双区结构统一与全 12 位永恒者母本牌库/禁色诅咒文字色")
	var tree := Engine.get_main_loop() as SceneTree

	# 2A. 全 12 位永恒者按 REVIVAL_SHRINE 与 FIELD_SLEEPING 分别验证母本一致性
	for spec_exp in ALL_12_ETERNAL_EXPECTED:
		var et_id: StringName = spec_exp["id"]
		var db_spec := EternalDatabase.get_eternal(et_id)
		assert_false(db_spec.is_empty(), "母本数据库必须包含 %s" % et_id)

		var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
		card.display_context = EternalCardView.DisplayContext.REVIVAL_SHRINE
		var card_stage := await _mount_in_1080p(card, false)

		var st_awakened := EternalState.new(et_id, spec_exp["name"], StringName(db_spec["group"]), int(db_spec["row_index"]))
		st_awakened.curse_name = db_spec.get("curse_rule", st_awakened.curse_name)
		st_awakened.curse_description = db_spec["curse_description"]
		st_awakened.revive_into_shrine(0)
		card.setup_from_state(st_awakened)
		await tree.process_frame

		assert_equal(card.name_label.text, spec_exp["name"], "%s 名称必须一致" % et_id)
		assert_equal(card.code_badge.text, spec_exp["code"], "%s 代号必须一致" % et_id)
		assert_equal(card.portrait_icon.text, spec_exp["totem"], "%s 图腾必须一致" % et_id)
		assert_false(card.is_portrait_grayscale(), "%s 在复苏区必须全彩" % et_id)
		assert_equal(card.mini_chips_grid.columns, 4, "%s 牌库点阵必须为 4 列" % et_id)
		assert_equal(card.mini_chips_grid.get_child_count(), 8, "%s 牌库点阵必须为 8 枚" % et_id)

		# 验证 8 枚点阵逐个对应母本牌库颜色与数字
		var db_chips := EternalDatabase.get_deck_chips_data(et_id)
		for ci in range(8):
			var chip_p := card.mini_chips_grid.get_child(ci) as Panel
			var chip_lbl := chip_p.get_child(0) as Label
			var sb := chip_p.get_theme_stylebox("panel") as StyleBoxFlat
			assert_true(sb.bg_color.is_equal_approx(Color(db_chips[ci]["color_hex"])), "%s 牌库第 %d 张颜色必须匹配母本" % [et_id, ci])
			var exp_lbl: String = "R" if db_chips[ci]["is_rare"] else ("✦" if db_chips[ci]["is_ability"] else str(db_chips[ci]["label"]))
			assert_equal(chip_lbl.text, exp_lbl, "%s 牌库第 %d 张标签必须匹配母本" % [et_id, ci])

		# 验证数字/禁色诅咒 UI 徽章文字与荧光颜色
		var exp_color := Color(spec_exp["hex"])
		assert_equal(card.get_curse_target_text(), spec_exp["target"], "%s 诅咒目标文本必须为 '%s'" % [et_id, spec_exp["target"]])
		assert_true(card.get_curse_target_color().is_equal_approx(exp_color), "%s 禁制文字颜色必须匹配 %s (实际 %s)" % [et_id, spec_exp["hex"], card.get_curse_target_color().to_html()])
		assert_equal(card.curse_ban_label.text, "✖", "%s 禁制符号必须为 ✖" % et_id)
		assert_true(card.curse_ban_label.get_theme_color("font_color").is_equal_approx(Color("#FF4D4F")), "%s ✖ 符号颜色必须为 #FF4D4F" % et_id)
		assert_true(card.is_curse_glow_active(), "%s 觉醒态诅咒徽章必须开启呼吸发光" % et_id)

		# 验证旧版长段文字容器绝不在屏幕上可见渲染
		var compat_node := card.get_node_or_null("CompatHidden") as Control
		assert_not_null(compat_node, "CompatHidden 节点应存在")
		assert_false(compat_node.visible, "CompatHidden 旧版纯文字兼容节点必须保持隐藏，不得显示长段文字")
		assert_false(card.curse_summary_label.is_visible_in_tree(), "旧版 CurseSummaryLabel 不得在屏幕上可见")

		await _unmount_stage(card_stage)

	# 2B. 验证 RevivalAreaView 空槽与已入驻槽混排结构
	var rev_view: RevivalAreaView = PREFAB_REVIVAL_AREA.instantiate()
	var eng := GameEngine.new()
	var st := eng.initialize_stage_a(StageRunConfig.create_solo_golems(), 10202)
	st.eternals[&"ET_MINOTAUR"].revive_into_shrine(0)
	st.eternals[&"ET_MEDUSA"].revive_into_shrine(1)
	st.revival_shrine = [&"ET_MINOTAUR", &"ET_MEDUSA"]
	var rev_stage := await _mount_in_1080p(rev_view, false)
	rev_view.setup(eng)
	await tree.process_frame

	assert_not_null(rev_view.get_shrine_eternal_card(0), "神座 0 入驻后必须内嵌 EternalCardView")
	assert_not_null(rev_view.get_shrine_eternal_card(1), "神座 1 入驻后必须内嵌 EternalCardView")
	for empty_idx in range(2, 9):
		assert_true(rev_view.get_shrine_eternal_card(empty_idx) == null, "空神座 %d get_shrine_eternal_card 必须返回 null" % empty_idx)
		var empty_totem := rev_view.slot_panels[empty_idx].find_child("TotemIcon", true, false) as Label
		assert_not_null(empty_totem, "空神座 %d 必须保留石雕卡背 TotemIcon" % empty_idx)
		assert_equal(empty_totem.text, "🗿", "空神座 %d 必须显示 🗿" % empty_idx)

	# 验证神座尺寸与标准卡牌尺寸完全统一 (114x158)
	var card0 := rev_view.get_shrine_eternal_card(0)
	assert_equal(card0.size, Vector2(114, 158), "复苏区神座内嵌 EternalCardView 尺寸必须严格为 114x158")
	await _unmount_stage(rev_stage)

# ==============================================================================
# 用例 3：端到端黑盒点击流：满行复苏、供奉选目标悬浮条、取消回滚、#98 宝石飞散置灰
# ==============================================================================
func test_qa_102_03_e2e_revival_craft_highlight_banner_cancel_and_98_purify_vfx() -> void:
	print("\n  >>> [QA-102-03] 端到端黑盒流：清行唤醒 -> 供奉选目标悬浮条/取消回滚 -> #98 飞宝石净化置灰")
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = PREFAB_MAIN.instantiate()
	var stage := await _mount_in_1080p(main)

	main.router.set_mode(SceneRouter.GameMode.PASS_AND_PLAY)
	main.current_run_config = StageRunConfig.create_multiplayer(3)
	main.start_gameplay("STAGE_A_NATURE_STAR", 10203)
	await tree.process_frame
	await tree.process_frame

	main.presentation_sync.auto_skip_in_headless = false
	main.handover_overlay.hide()

	var st := main.engine.get_state()
	var bv := main.board_view
	var ra := bv.revival_area

	# 3A. 真实对局：给行 0 填入前 3 张合法牌（递增且相邻异色），由玩家 0 通过 UI 点击打出第 4 张触发满行复苏
	var filler_colors := [CardDefinition.CardColor.RED, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.GREEN]
	for col in range(3):
		var filler := st.create_card_instance(_make_number_def(StringName("qa102_f_%d" % col), col + 2, filler_colors[col]), 0)
		CardZones.move_card(st, filler.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": col})
	var last_card := st.create_card_instance(_make_number_def(&"qa102_f_3", 5, CardDefinition.CardColor.YELLOW), 0)
	CardZones.move_card(st, last_card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})
	bv.refresh_all()
	await tree.process_frame

	bv.state_machine.on_hand_card_clicked(last_card.instance_id)
	bv.state_machine.on_slot_clicked(0, 3, false)
	await tree.process_frame

	assert_equal(st.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "打满行 0 第 4 格后必须进入 AWAITING_REVIVAL_CHOICE")
	var row0_cards: Array = bv.row_eternal_nodes[0]
	assert_true(row0_cards.size() > 0, "行 0 必须有待复苏的候选永恒者")
	var chosen_field_card: EternalCardView = row0_cards[0]
	var chosen_id: StringName = chosen_field_card.eternal_id
	assert_true(chosen_field_card.is_revival_candidate, "候选永恒者必须进入高亮候选态")

	# 黑盒模拟鼠标点击场地候选永恒者，触发飞往复苏区神座动画（0.42s + 0.21s = 0.63s）
	chosen_field_card.gui_input.emit(_make_left_click_event())
	await tree.create_timer(0.80).timeout
	await tree.process_frame

	assert_true(st.revival_shrine.has(chosen_id), "点击场地候选永恒者后必须升入复苏区神座")
	var shrine_c0 := ra.get_shrine_eternal_card(0)
	assert_not_null(shrine_c0, "神座 0 必须出现内嵌 EternalCardView")
	assert_equal(shrine_c0.eternal_id, chosen_id, "神座 0 内嵌永恒者必须为所选永恒者")
	assert_false(shrine_c0.is_portrait_grayscale(), "升入复苏区后图腾必须解除灰度呈全彩")
	assert_true(shrine_c0.is_curse_glow_active(), "升入复苏区后诅咒徽章必须闪烁激活")

	# 再额外入驻 1 位禁色神明 ET_MINOTAUR (蓝✖) 到神座 1，便于验证多目标选择与禁色在选目标时不被覆写
	if not st.eternals.has(&"ET_MINOTAUR"):
		var mino_spec := EternalDatabase.get_eternal(&"ET_MINOTAUR")
		var mino_st := EternalState.new(&"ET_MINOTAUR", mino_spec["name"], StringName(mino_spec["group"]), int(mino_spec["row_index"]))
		mino_st.curse_name = mino_spec.get("curse_rule", mino_st.curse_name)
		mino_st.curse_description = mino_spec["curse_description"]
		st.eternals[&"ET_MINOTAUR"] = mino_st
	st.eternals[&"ET_MINOTAUR"].revive_into_shrine(1)
	st.revival_shrine.append(&"ET_MINOTAUR")
	main.handover_overlay.hide()
	bv.refresh_all()
	await tree.process_frame

	var shrine_c1 := ra.get_shrine_eternal_card(1)
	assert_not_null(shrine_c1, "神座 1 (米诺陶) 必须就绪")

	# 3B. 黑盒点击进入宝石工坊选目标模式 -> 检验顶部悬浮条 + 底部诅咒区完整保留
	var cur_seat := st.current_seat_id
	var cur_p := st.get_player(cur_seat)
	while cur_p.hand.size() < 2:
		var extra := st.create_card_instance(_make_number_def(StringName("qa102_ex_%d" % cur_p.hand.size()), 3, CardDefinition.CardColor.GREEN), cur_seat)
		CardZones.move_card(st, extra.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": cur_seat})
	bv.refresh_all()
	await tree.process_frame

	var recipe1_btn: Button = bv.recipe_buttons[RuleEngine.RECIPE_1]
	recipe1_btn.pressed.emit()
	await tree.process_frame

	assert_equal(bv.state_machine.current_state, InputStateMachine.State.CRAFT_MODE, "点击配方 1 按钮必须进入 CRAFT_MODE")
	assert_true(shrine_c1.craft_hint_banner.visible, "选目标模式 Stage 1 必须展示顶部 CraftHintBanner")
	assert_equal(shrine_c1.craft_hint_banner.mouse_filter, Control.MOUSE_FILTER_IGNORE, "CraftHintBanner 不可拦截鼠标点击")
	assert_true(shrine_c1.craft_hint_banner.global_position.y + shrine_c1.craft_hint_banner.size.y < shrine_c1.rule_footer_panel.global_position.y, "顶部悬浮条严禁下压遮挡底部 RuleFooterPanel")
	assert_equal(shrine_c1.get_curse_target_text(), "蓝", "供奉选目标期间底部诅咒文字必须保持 '蓝'，严禁被覆写")
	assert_true(shrine_c1.get_curse_target_color().is_equal_approx(Color("#38BDF8")), "供奉选目标期间禁色文字色必须保持 #38BDF8")
	assert_equal(shrine_c1.mini_chips_grid.get_child_count(), 8, "供奉选目标期间 2x4 牌库色块必须完整保留")

	# 选中 2 张手牌素材并在 Stage 1 预选神座 1
	bv.state_machine.on_hand_card_clicked(cur_p.hand[0])
	bv.state_machine.on_hand_card_clicked(cur_p.hand[1])
	await tree.process_frame
	assert_true(shrine_c1.craft_hint_banner.visible, "Stage 1 必须显示 CraftHintBanner")
	assert_equal(shrine_c1.craft_hint_label.text, "点击选定", "Stage 1 候选悬浮条文案必须为 '点击选定'")

	# 点击神座 1 (米诺陶) 选定目标
	ra.slot_panels[1].gui_input.emit(_make_left_click_event())
	await tree.process_frame
	assert_equal(shrine_c1.craft_hint_label.text, "✦ 已选定 ✦", "点击神座 1 选定后悬浮条必须更新为 '✦ 已选定 ✦'")
	assert_equal(shrine_c1.get_curse_target_text(), "蓝", "已选定态底部诅咒依然完整可见 '蓝'")

	# 逆向打压：中途点击【取消】回滚状态
	bv.btn_cancel_action.pressed.emit()
	await tree.process_frame
	assert_equal(bv.state_machine.current_state, InputStateMachine.State.IDLE, "点击取消按钮必须回滚至 IDLE")
	assert_false(shrine_c0.craft_hint_banner.visible, "取消后神座 0 CraftHintBanner 必须隐藏")
	assert_false(shrine_c1.craft_hint_banner.visible, "取消后神座 1 CraftHintBanner 必须隐藏")
	assert_true(st.get_eternal(&"ET_MINOTAUR").is_curse_active(), "取消后米诺陶必须维持未净化激活态 (REVIVED/AWAKENED)")

	# 3C. 再次进入正式供奉确认：先进入 Stage 2 (圣光呼唤 '✦ 点击解咒 ✦')，再点神座 1 触发 #98 宝石飞抵 CurseConceSlot 净化置灰
	var curse_area_1 := ra.get_curse_area_node(1)
	assert_equal(curse_area_1, shrine_c1.get_curse_slot_node(), "RevivalAreaView.get_curse_area_node(1) 必须严格返回内嵌卡的 CurseConceSlot")
	var expected_anchor := curse_area_1.global_position + curse_area_1.size * 0.5
	var actual_anchor := ra.get_curse_anchor_global_pos(1)
	assert_true(actual_anchor.distance_to(expected_anchor) < 0.5, "get_curse_anchor_global_pos(1) 必须精准指向 CurseConceSlot 中心")
	var portrait_center_y := shrine_c1.portrait_center.global_position.y + shrine_c1.portrait_center.size.y * 0.5
	assert_true(actual_anchor.y > portrait_center_y, "诅咒锚点 Y 必须位于立绘中心下方")

	recipe1_btn.pressed.emit()
	await tree.process_frame
	if bv.state_machine.selected_craft_cards.size() < 2:
		for cid in cur_p.hand:
			if not bv.state_machine.selected_craft_cards.has(cid):
				bv.state_machine.on_hand_card_clicked(cid)
			if bv.state_machine.selected_craft_cards.size() >= 2:
				break
	# 未预选目标时确认，推进到 Stage 2 强制供奉圣光呼唤
	bv.btn_confirm_craft.pressed.emit()
	await tree.process_frame
	assert_true(shrine_c1.craft_hint_banner.visible, "Stage 2 必须显示 CraftHintBanner")
	assert_equal(shrine_c1.craft_hint_label.text, "✦ 点击解咒 ✦", "Stage 2 悬浮条文案必须为 '✦ 点击解咒 ✦'")

	# Stage 2 点击神座 1 立即触发供奉确认与 #98 宝石飞行净化
	ra.slot_panels[1].gui_input.emit(_make_left_click_event())
	await tree.process_frame

	assert_true(main.engine.is_awaiting_presentation(), "宝石飞行净化期间引擎必须阻塞同步")
	assert_not_null(main.find_child("FlyingJewelPurifyFX", true, false), "必须产生 💎 飞行特效")

	await tree.create_timer(1.20).timeout
	await tree.process_frame

	assert_false(main.engine.is_awaiting_presentation(), "净化动效完成后阻塞必须释放")
	assert_equal(st.get_eternal(&"ET_MINOTAUR").status, EternalState.Status.PURIFIED, "米诺陶必须进入 PURIFIED 状态")
	assert_false(shrine_c1.is_curse_glow_active(), "净化后诅咒发光脉动必须停止销毁")
	assert_not_null(shrine_c1.curse_badge_panel.material, "净化后 CurseBadgePanel 必须启用灰度去饱和材质置灰")
	assert_true(shrine_c1.curse_badge_panel.modulate.a < 0.6, "净化后 CurseBadgePanel 必须呈现失活半透明置灰 (alpha < 0.6)")
	assert_true(shrine_c1.purged_view.visible, "净化后 PurgedView 必须可见")
	assert_equal(shrine_c1.purged_icon_label.text, "✦✔", "净化后标识必须为 '✦✔'，严禁出现 '💎'")
	assert_false(shrine_c1.jewel_badge_compat.visible, "#98 兼容：PURIFIED 态 JewelBadge 必须保持隐藏无立绘遮挡")
	assert_false(shrine_c1.is_portrait_grayscale(), "PURIFIED 态图腾立绘必须维持 100% 彩色无灰度")

	await _unmount_stage(stage)

# ==============================================================================
# 用例 4：防圆角重叠精确几何断言（全 12 位含长名称）+ 1920x1080 UIGeometryAuditor 审计
# ==============================================================================
func test_qa_102_04_corner_clearance_typography_and_1920x1080_geometry_audit() -> void:
	print("\n  >>> [QA-102-04] 验证全 12 位永恒者防圆角重叠与 1920x1080 视口全场景几何审计")
	var tree := Engine.get_main_loop() as SceneTree

	# 4A. 全 12 位永恒者在两种 DisplayContext 下的圆角净距与无重叠/无截断断言
	for ctx in [EternalCardView.DisplayContext.FIELD_SLEEPING, EternalCardView.DisplayContext.REVIVAL_SHRINE]:
		for spec_exp in ALL_12_ETERNAL_EXPECTED:
			var et_id: StringName = spec_exp["id"]
			var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
			card.display_context = ctx
			card.eternal_id = et_id
			card.current_status = EternalState.Status.SLEEPING if ctx == EternalCardView.DisplayContext.FIELD_SLEEPING else EternalState.Status.AWAKENED
			var card_stage := await _mount_in_1080p(card, false)

			var name_rect := Rect2(card.name_label.global_position - card.global_position, card.name_label.size)
			var code_rect := Rect2(card.code_badge.global_position - card.global_position, card.code_badge.size)

			# 圆角 R=6, border=2~3 安全边距断言
			assert_true(name_rect.position.x >= 6.0, "%s NameLabel 左边距 %.1f >= 6.0 防左上圆角重叠" % [et_id, name_rect.position.x])
			assert_true(name_rect.position.y >= 5.0, "%s NameLabel 上边距 %.1f >= 5.0 防左上圆角重叠" % [et_id, name_rect.position.y])
			assert_true(code_rect.end.x <= card.size.x - 6.0 + 0.1, "%s CodeBadge 右边界 %.1f <= %.1f 防右上圆角重叠" % [et_id, code_rect.end.x, card.size.x - 6.0])
			assert_true(code_rect.position.y >= 5.0, "%s CodeBadge 上边距 %.1f >= 5.0 防右上圆角重叠" % [et_id, code_rect.position.y])
			assert_true(name_rect.end.x <= code_rect.position.x + 0.5, "%s NameLabel 与 CodeBadge 水平不重叠" % et_id)

			# 验证 3 字名称（如美人鱼/吸血鬼/美杜莎/米诺陶/克拉肯/木乃伊）在 NameLabel 内完整呈现不被截断
			var font := card.name_label.get_theme_font("font")
			var fs := card.name_label.get_theme_font_size("font_size")
			var rendered_w := font.get_string_size(card.name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			assert_true(rendered_w <= name_rect.size.x + 0.5, "%s 名称 '%s' 所需宽度 %.1f <= 可用宽度 %.1f (零截断)" % [et_id, card.name_label.text, rendered_w, name_rect.size.x])

			# 验证诅咒徽章子标签在 CurseBadgePanel 内无溢出与重叠
			var target_rect := card.curse_target_label.get_global_rect()
			var ban_rect := card.curse_ban_label.get_global_rect()
			var badge_rect := card.curse_badge_panel.get_global_rect()
			assert_true(target_rect.end.x <= ban_rect.position.x + 0.5, "%s 诅咒目标与 ✖ 互不重叠" % et_id)
			assert_true(target_rect.position.x >= badge_rect.position.x - 0.5 and ban_rect.end.x <= badge_rect.end.x + 0.5, "%s 诅咒文字与 ✖ 完整收容在 CurseBadgePanel 内" % et_id)

			await _unmount_stage(card_stage)

	# 4B. RevivalAreaView 9 卡槽满驻（混合觉醒与净化）+ 供奉模式 1920x1080 审计
	var rev_view: RevivalAreaView = PREFAB_REVIVAL_AREA.instantiate()
	var eng_r := GameEngine.new()
	var st_r := eng_r.initialize_stage_a(StageRunConfig.create_solo_golems(), 10204)
	var sample_9 := st_r.eternals.keys()
	for i in range(mini(9, sample_9.size())):
		var eid: StringName = sample_9[i]
		st_r.eternals[eid].revive_into_shrine(i)
		if i % 2 == 1:
			st_r.eternals[eid].purify()
		st_r.revival_shrine.append(eid)

	var rev_stage := await _mount_in_1080p(rev_view, true)
	rev_view.setup(eng_r)
	rev_view.update_craft_selection(true, 0, 2)
	await tree.process_frame
	await tree.process_frame

	var geo_rev := UIGeometryAuditorScript.audit_tree(rev_view, true)
	if not geo_rev.passed:
		for iss in geo_rev.issues:
			print("    ⚠️ RevivalAreaView 几何问题: ", iss)
	assert_true(geo_rev.passed, "满驻 9 神座含供奉态的 RevivalAreaView 必须 100% 通过 1920x1080 UIGeometryAuditor 审计")
	await _unmount_stage(rev_stage)

	# 4C. 完整 BoardView 在 1920x1080 下包含场地未复苏 + 复苏区多神座满驻审计
	var bv: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var eng_b := GameEngine.new()
	var st_b := eng_b.initialize_stage_a(StageRunConfig.create_multiplayer(3), 10205)
	var sample_6 := st_b.eternals.keys()
	for i in range(mini(6, sample_6.size())):
		var eid: StringName = sample_6[i]
		st_b.eternals[eid].revive_into_shrine(i)
		if i < 2:
			st_b.eternals[eid].purify()
		st_b.revival_shrine.append(eid)

	var bv_stage := await _mount_in_1080p(bv, true)
	bv.setup(eng_b)
	await tree.process_frame
	await tree.process_frame

	var geo_bv := UIGeometryAuditorScript.audit_tree(bv, true)
	if not geo_bv.passed:
		for iss in geo_bv.issues:
			print("    ⚠️ BoardView 几何问题: ", iss)
	assert_true(geo_bv.passed, "完整 BoardView (场地未复苏 + 复苏区多神座) 必须 100% 通过 1920x1080 UIGeometryAuditor 审计")
	await _unmount_stage(bv_stage)

# ==============================================================================
# 用例 5：逆向破坏与边界打压（高频状态/上下文切换、重复点击已净化神座、清空与重置）
# ==============================================================================
func test_qa_102_05_stress_rapid_context_switch_and_purified_guard() -> void:
	print("\n  >>> [QA-102-05] 逆向打压：高频上下文与状态切换、重复点击已净化神座防御")
	var tree := Engine.get_main_loop() as SceneTree

	# 5A. 高频切换 DisplayContext 与三态并穿插 play_curse_purify_transition()
	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	card.eternal_id = &"ET_KRAKEN"
	var stage := await _mount_in_1080p(card, false)

	for step in range(30):
		var ctx := EternalCardView.DisplayContext.FIELD_SLEEPING if (step % 2 == 0) else EternalCardView.DisplayContext.REVIVAL_SHRINE
		card.set_display_context(ctx)
		var st_enum := EternalState.Status.SLEEPING
		if step % 3 == 1:
			st_enum = EternalState.Status.AWAKENED
		elif step % 3 == 2:
			st_enum = EternalState.Status.PURIFIED
		card.update_status(st_enum)
		if step % 5 == 0:
			card.play_curse_purify_transition()
		if step % 4 == 0:
			card.set_craft_highlight("call")
		else:
			card.set_craft_highlight("")
		await tree.process_frame

	# 稳定态校验
	card.set_display_context(EternalCardView.DisplayContext.REVIVAL_SHRINE)
	card.update_status(EternalState.Status.AWAKENED)
	card.set_craft_highlight("")
	await tree.process_frame
	assert_false(card.is_portrait_grayscale(), "高频切换后觉醒态图腾必须为全彩")
	assert_true(card.is_curse_glow_active(), "高频切换后觉醒态诅咒发光必须有效恢复")
	assert_false(card.craft_hint_banner.visible, "清空高光后 CraftHintBanner 必须隐藏")
	await _unmount_stage(stage)

	# 5B. 重复点击已净化神座 & 空神座边界点击打压
	var bv: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var eng := GameEngine.new()
	var st := eng.initialize_stage_a(StageRunConfig.create_multiplayer(3), 10206)
	var et_keys := st.eternals.keys()
	var eid0: StringName = et_keys[0]
	var eid1: StringName = et_keys[1]
	st.eternals[eid0].revive_into_shrine(0)
	st.eternals[eid0].purify()
	st.eternals[eid1].revive_into_shrine(1)
	st.revival_shrine = [eid0, eid1]

	var bv_stage := await _mount_in_1080p(bv, true)
	bv.setup(eng)
	await tree.process_frame

	bv.recipe_buttons[RuleEngine.RECIPE_1].pressed.emit()
	await tree.process_frame

	# 连续点击已净化神座 0（5 次）与空神座 8（5 次），状态机不得将已净化神座设为 target_slot
	for _k in range(5):
		bv.revival_area.slot_panels[0].gui_input.emit(_make_left_click_event())
		bv.revival_area.slot_panels[8].gui_input.emit(_make_left_click_event())
	await tree.process_frame

	assert_not_equal(bv.state_machine.selected_craft_eternal_id, eid0, "已净化神座 0 严禁被重复选为供奉目标")
	assert_equal(bv.state_machine.selected_craft_shrine_slot, -1, "已净化神座与空神座不得修改 selected_craft_shrine_slot")
	assert_equal(bv.revival_area.get_shrine_eternal_card(0).craft_hint_banner.visible, false, "已净化神座 0 严禁亮起供奉提示条")

	await _unmount_stage(bv_stage)
