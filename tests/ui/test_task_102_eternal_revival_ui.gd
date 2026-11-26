# tests/ui/test_task_102_eternal_revival_ui.gd
# Task #102 (永恒者卡牌与复苏区 UI 统一优化：灰度未复苏 vs 全彩复苏、双区结构统一、数字+UI 诅咒徽章三态、禁色精准配色、防圆角重叠)
class_name TestTask102EternalRevivalUI
extends TestCase

const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const PREFAB_REVIVAL_AREA := preload("res://scenes/board/RevivalAreaView.tscn")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const UIGeometryAuditorScript := preload("res://tests/framework/ui_geometry_auditor.gd")

func get_suite_name() -> String:
	return "【任务 #102】永恒者卡牌与复苏区 UI 统一、灰度着色器、禁色配色与防圆角重叠专项测试"

func _mount_1080p(node: Control) -> Control:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	tree.root.size = Vector2i(1920, 1080)
	var stage := Control.new()
	stage.name = "UI102Stage1080p"
	stage.custom_minimum_size = Vector2(1920, 1080)
	stage.size = Vector2(1920, 1080)
	tree.root.add_child(stage)
	stage.add_child(node)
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

func run() -> void:
	await test_ac01_grayscale_sleeping_vs_color_revived()
	await test_ac02_unified_structure_and_craft_banner_no_overwrite()
	await test_ac03_curse_badge_three_states_glow_and_purify()
	await test_ac04_forbidden_color_and_number_badge_palette()
	await test_ac05_no_corner_overlap_and_1080p_geometry_audit()

## AC-01: 场地灰度未复苏 vs 复苏区彩色复苏，绝不误伤 2x4 牌库与诅咒徽章
func test_ac01_grayscale_sleeping_vs_color_revived() -> void:
	print("  >>> [AC-01] 验证场地 SLEEPING 仅图腾灰度着色器 vs 复苏区 AWAKENED/PURIFIED 全彩及翻面仪式切换")
	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate() as EternalCardView
	card.eternal_id = &"ET_MINOTAUR"
	card.current_status = EternalState.Status.SLEEPING
	card.display_context = EternalCardView.DisplayContext.FIELD_SLEEPING
	var stage := await _mount_1080p(card)

	# 1. SLEEPING 态：图腾启用灰度材质，2x4 牌库色块与诅咒徽章均无灰度材质
	assert_true(card.is_portrait_grayscale(), "场地 SLEEPING 态图腾必须启用灰度着色器 (desaturate >= 0.9)")
	assert_false(card.aura_backdrop.visible, "场地 SLEEPING 态光环必须隐藏")
	assert_equal(card.mini_chips_grid.get_child_count(), 8, "必须包含 8 枚专属牌库微缩点阵")
	for chip in card.mini_chips_grid.get_children():
		assert_true((chip as Control).material == null, "牌库微缩点阵绝不可挂载灰度材质")
	assert_true(card.curse_badge_panel.material == null, "SLEEPING 态诅咒徽章不可挂载灰度材质")

	# 2. 翻面觉醒仪式：90° 中点后切换为全彩无灰度材质且点亮阵营光环
	var tree := Engine.get_main_loop() as SceneTree
	var done_flag := {"done": false}
	card.play_revival_awakening_animation(Vector2(200, 120), func(): done_flag["done"] = true)
	var waited := 0
	while not done_flag["done"] and waited < 120:
		await tree.process_frame
		waited += 1
	assert_true(done_flag["done"], "翻面觉醒动画必须完成并触发回调")
	assert_false(card.is_portrait_grayscale(), "翻面觉醒后图腾必须解除灰度材质恢复全彩")
	assert_true(card.aura_backdrop.visible, "翻面觉醒后必须点亮阵营光环")

	# 3. 复苏区 AWAKENED 与 PURIFIED 态均为全彩且点亮光环
	card.set_display_context(EternalCardView.DisplayContext.REVIVAL_SHRINE)
	card.update_status(EternalState.Status.AWAKENED)
	assert_false(card.is_portrait_grayscale(), "复苏区 AWAKENED 态图腾必须为全彩")
	assert_true(card.aura_backdrop.visible, "复苏区 AWAKENED 态光环必须可见")

	card.update_status(EternalState.Status.PURIFIED)
	assert_false(card.is_portrait_grayscale(), "复苏区 PURIFIED 态图腾必须保持全彩")
	assert_true(card.aura_backdrop.visible, "复苏区 PURIFIED 态翡翠光环必须可见")

	await _unmount_stage(stage)

## AC-02: 双区 UI 结构统一 + 供奉选目标不覆写底部诅咒区
func test_ac02_unified_structure_and_craft_banner_no_overwrite() -> void:
	print("  >>> [AC-02] 验证复苏区神座内嵌 EternalCardView 结构统一与供奉选目标悬浮提示条不覆写底部诅咒区")
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var st := engine.get_state()
	st.revival_shrine.append(&"ET_MINOTAUR")
	st.get_eternal(&"ET_MINOTAUR").revive_into_shrine(0)

	var rev: RevivalAreaView = PREFAB_REVIVAL_AREA.instantiate() as RevivalAreaView
	var stage := await _mount_1080p(rev)
	rev.setup(engine)
	await rev.get_tree().process_frame

	# 空槽应为 null，已入驻神座 0 应内嵌 EternalCardView
	assert_true(rev.get_shrine_eternal_card(1) == null, "空槽 get_shrine_eternal_card(1) 必须返回 null")
	var embedded: EternalCardView = rev.get_shrine_eternal_card(0)
	assert_not_null(embedded, "神座 0 入驻后必须内嵌 EternalCardView")
	assert_equal(embedded.display_context, EternalCardView.DisplayContext.REVIVAL_SHRINE, "内嵌卡必须处于 REVIVAL_SHRINE 上下文")
	assert_not_null(embedded.header_hbox, "内嵌卡必须具备 HeaderHBox")
	assert_not_null(embedded.portrait_box, "内嵌卡必须具备 PortraitBox")
	assert_equal(embedded.mini_chips_grid.get_child_count(), 8, "复苏区神座必须展示 8 枚专属牌库点阵")
	assert_not_null(embedded.get_curse_slot_node(), "复苏区神座必须具备 CurseConceSlot")

	# 验证供奉选目标模式：只显示顶部 CraftHintBanner + 高亮边框，底部诅咒目标与颜色不被覆写
	rev.update_craft_selection(true, -1, 2)
	assert_true(embedded.craft_hint_banner.visible, "Stage 2 圣光呼唤态必须显示顶部 CraftHintBanner")
	assert_equal(embedded.craft_hint_label.text, "✦ 点击解咒 ✦", "CraftHintBanner 应显示 '✦ 点击解咒 ✦'")
	assert_equal(embedded.get_curse_target_text(), "蓝", "供奉选目标时绝不可覆写底部诅咒目标文本")
	assert_equal(embedded.get_curse_target_color(), Color("#38BDF8"), "供奉选目标时绝不可覆写底部诅咒目标颜色")
	assert_equal(rev.slot_panels[0].scale, Vector2(1.05, 1.05), "Stage 2 圣光呼唤神座应微放大 1.05x")

	rev.update_craft_selection(true, 0, 1)
	assert_true(embedded.craft_hint_banner.visible, "Stage 1 已选定目标必须显示 CraftHintBanner")
	assert_equal(embedded.craft_hint_label.text, "✦ 已选定 ✦", "已选定状态应显示 '✦ 已选定 ✦'")

	rev.update_craft_selection(false, -1, 1)
	assert_false(embedded.craft_hint_banner.visible, "退出供奉选目标后必须隐藏 CraftHintBanner")

	await _unmount_stage(stage)

## AC-03: 诅咒徽章三态（静态 / 生效红光脉动 / 净化置灰）+ #98 诅咒锚点对齐
func test_ac03_curse_badge_three_states_glow_and_purify() -> void:
	print("  >>> [AC-03] 验证诅咒徽章三态动效、净化置灰、零 💎 遮挡与 #98 诅咒锚点定位")
	# 1. 场地 SLEEPING：静态，无发光脉冲
	var field_card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate() as EternalCardView
	field_card.eternal_id = &"ET_MEDUSA"
	field_card.current_status = EternalState.Status.SLEEPING
	field_card.display_context = EternalCardView.DisplayContext.FIELD_SLEEPING
	var f_stage := await _mount_1080p(field_card)
	assert_false(field_card.is_curse_glow_active(), "场地 SLEEPING 态诅咒徽章不可开启发光脉冲")
	await _unmount_stage(f_stage)

	# 2. 复苏区 AWAKENED & PURIFIED + #98 锚点与暂缓兼容
	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var st := engine.get_state()
	st.revival_shrine.append(&"ET_MEDUSA")
	var medusa := st.get_eternal(&"ET_MEDUSA")
	medusa.revive_into_shrine(0)

	var rev: RevivalAreaView = PREFAB_REVIVAL_AREA.instantiate() as RevivalAreaView
	var r_stage := await _mount_1080p(rev)
	rev.setup(engine)
	await rev.get_tree().process_frame
	await rev.get_tree().process_frame

	var shrine_card := rev.get_shrine_eternal_card(0)
	assert_true(shrine_card.is_curse_glow_active(), "复苏区 AWAKENED 态必须开启诅咒红光呼吸脉动")
	assert_equal(rev.get_curse_area_node(0), shrine_card.get_curse_slot_node(), "get_curse_area_node(0) 必须返回内嵌卡的 CurseConceSlot")

	var anchor := rev.get_curse_anchor_global_pos(0)
	var portrait_center := shrine_card.portrait_box.global_position + shrine_card.portrait_box.size * 0.5
	assert_true(anchor.y > portrait_center.y, "诅咒锚点 Y(%.1f) 必须严格位于 PortraitBox 中心 Y(%.1f) 下方" % [anchor.y, portrait_center.y])

	# 净化态：停止发光、置灰、无宝石 icon 遮挡
	rev.defer_purify_visual(&"ET_MEDUSA")
	medusa.purify()
	rev.refresh_view()
	assert_true(shrine_card.is_curse_glow_active(), "defer_purify_visual 期间应暂缓切换，仍保留生效态")

	rev.clear_deferred_purify_visual(&"ET_MEDUSA")
	rev.refresh_view()
	assert_false(shrine_card.is_curse_glow_active(), "PURIFIED 态必须停止诅咒生效发光脉动")
	assert_true(shrine_card.purged_view.visible, "PURIFIED 态必须显示柔和已破除标记")
	assert_false(shrine_card.purged_icon_label.text.contains("💎"), "PURIFIED 态严禁残留 💎 图标")
	var j_badge := rev.slot_panels[0].find_child("JewelBadge", true, false) as Label
	assert_not_null(j_badge, "兼容 JewelBadge 节点应可查询")
	assert_false(j_badge.visible, "PURIFIED 态 JewelBadge 必须隐藏零遮挡")

	await _unmount_stage(r_stage)

## AC-04: 全 12 位永恒者禁色与禁数字徽章文本 & 颜色 100% 精准匹配
func test_ac04_forbidden_color_and_number_badge_palette() -> void:
	print("  >>> [AC-04] 验证全 12 位永恒者诅咒徽章目标文字与暗底高对比配色")
	var expected := {
		&"ET_PHOENIX":  {"text": "1",   "color": Color("#F8FAFC")},
		&"ET_MERMAID":  {"text": "4",   "color": Color("#F8FAFC")},
		&"ET_KING":     {"text": "6",   "color": Color("#F8FAFC")},
		&"ET_FAIRY":    {"text": "9",   "color": Color("#F8FAFC")},
		&"ET_GHOST":    {"text": "5·7", "color": Color("#F8FAFC")},
		&"ET_SKELETON": {"text": "2·8", "color": Color("#F8FAFC")},
		&"ET_WITCH":    {"text": "R",   "color": Color("#38D9D6")},
		&"ET_VAMPIRE":  {"text": "紫",  "color": Color("#C084FC")},
		&"ET_MEDUSA":   {"text": "红",  "color": Color("#FF5A5F")},
		&"ET_MINOTAUR": {"text": "蓝",  "color": Color("#38BDF8")},
		&"ET_KRAKEN":   {"text": "绿",  "color": Color("#4ADE80")},
		&"ET_MUMMY":    {"text": "黄",  "color": Color("#FACC15")}
	}

	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate() as EternalCardView
	card.display_context = EternalCardView.DisplayContext.REVIVAL_SHRINE
	card.current_status = EternalState.Status.AWAKENED
	var stage := await _mount_1080p(card)

	for et_id in expected.keys():
		card.eternal_id = et_id
		card._update_view()
		var exp_entry: Dictionary = expected[et_id]
		assert_equal(card.get_curse_target_text(), exp_entry["text"], "%s 诅咒目标文本必须为 '%s'" % [et_id, exp_entry["text"]])
		assert_equal(card.get_curse_target_color(), exp_entry["color"], "%s 诅咒目标颜色必须匹配指定荧光色板" % et_id)
		assert_equal(card.curse_ban_label.text, "✖", "%s 禁制符号必须为 ✖" % et_id)

	await _unmount_stage(stage)

## AC-05: 全 12 位永恒者名称/代号与卡牌圆角边框零重叠几何断言 + 1920x1080 UIGeometryAuditor
func test_ac05_no_corner_overlap_and_1080p_geometry_audit() -> void:
	print("  >>> [AC-05] 验证全部 12 位永恒者名称/代号防圆角重叠边距与 1920x1080 全量几何审计")
	var all_ids := EternalDatabase.get_all_ids()
	var card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate() as EternalCardView
	var card_stage := await _mount_1080p(card)

	for et_id in all_ids:
		card.eternal_id = et_id
		card.current_status = EternalState.Status.AWAKENED
		card.set_display_context(EternalCardView.DisplayContext.REVIVAL_SHRINE)
		await card.get_tree().process_frame

		var card_origin := card.global_position
		var name_rect := Rect2(card.name_label.global_position - card_origin, card.name_label.size)
		var code_rect := Rect2(card.code_badge.global_position - card_origin, card.code_badge.size)

		assert_true(name_rect.position.x >= 6.0, "%s NameLabel 左边距 (%.1f) 必须 >= 6.0 防圆角重叠" % [et_id, name_rect.position.x])
		assert_true(name_rect.position.y >= 5.0, "%s NameLabel 上边距 (%.1f) 必须 >= 5.0 防圆角重叠" % [et_id, name_rect.position.y])
		assert_true(code_rect.end.x <= card.size.x - 6.0, "%s CodeBadge 右边界 (%.1f) 必须 <= %.1f 防圆角重叠" % [et_id, code_rect.end.x, card.size.x - 6.0])
		assert_true(code_rect.position.y >= 5.0, "%s CodeBadge 上边距 (%.1f) 必须 >= 5.0 防圆角重叠" % [et_id, code_rect.position.y])
		assert_true(name_rect.end.x <= code_rect.position.x, "%s NameLabel 与 CodeBadge 不可水平重叠" % et_id)

	await _unmount_stage(card_stage)

	# 1920x1080 RevivalAreaView (9 神座全满含觉醒+净化+空槽混合) 与完整 BoardView 审计
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_multiplayer(3), 88)
	var st := engine.get_state()
	var available_ids := st.eternals.keys()
	for idx in range(mini(9, available_ids.size())):
		var eid: StringName = available_ids[idx]
		st.revival_shrine.append(eid)
		st.get_eternal(eid).revive_into_shrine(idx)
		if idx % 2 == 1:
			st.get_eternal(eid).purify()

	var bv: BoardView = PREFAB_BOARD_VIEW.instantiate() as BoardView
	bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bv_stage := await _mount_1080p(bv)
	bv.setup(engine)
	await bv.get_tree().process_frame
	await bv.get_tree().process_frame

	var geo := UIGeometryAuditorScript.audit_tree(bv, true)
	if not geo.passed:
		for iss in geo.issues:
			print("    ⚠️ 几何审计问题: ", iss)
	assert_true(geo.passed, "1920x1080 视口下 9 神座全满 BoardView + RevivalAreaView 必须 100% 通过 UIGeometryAuditor 审计")

	await _unmount_stage(bv_stage)
