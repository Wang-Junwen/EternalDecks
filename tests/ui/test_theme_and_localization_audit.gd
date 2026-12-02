# 表现层 Theme / 语义色与本地化 tr() 完整性审计套件 (Task #110 AC-1 ~ AC-3)
class_name TestThemeAndLocalizationAudit
extends TestCase

const LocalizationKeysScript := preload("res://scripts/presentation/LocalizationKeys.gd")

func _init() -> void:
	super._init("【任务 #110】表现层 Theme、语义色 Token 与 tr() 本地化完整性审计")

func run_tests() -> void:
	TranslationServer.set_locale("zh_CN")
	await test_step1_project_config_and_theme_resource()
	await test_step1_themestyles_tokens_and_methods()
	await test_step1_localization_keys_and_csv_integrity()
	await test_step2_ui_scenes_no_raw_translation_keys()
	await test_step2c_presentation_decoupling_and_geometry()

func test_step1_project_config_and_theme_resource() -> void:
	print("  >>> [110-AUDIT-01] 校验 project.godot 与 res://assets/theme/main.tres 基础设施")
	assert_equal(ProjectSettings.get_setting("display/window/stretch/aspect"), "keep", "project.godot 必须配置 stretch/aspect = keep")
	assert_equal(ProjectSettings.get_setting("gui/theme/custom"), "res://assets/theme/main.tres", "project.godot 必须挂载全局主题 main.tres")
	assert_equal(ProjectSettings.get_setting("internationalization/locale/fallback"), "zh_CN", "locale/fallback 必须为 zh_CN")

	var main_theme := ResourceLoader.load("res://assets/theme/main.tres") as Theme
	assert_not_null(main_theme, "res://assets/theme/main.tres 必须可加载为 Theme")
	if main_theme == null:
		return

	assert_equal(main_theme.default_font_size, ThemeStyles.FONT_SIZE_BODY, "main.tres default_font_size 必须为 14")
	var expected_variations := [
		&"PanelModal", &"PanelSubtle", &"ButtonPrimary", &"ButtonDanger",
		&"LabelTitle", &"LabelHeading", &"LabelMuted", &"LabelBadge"
	]
	for var_name in expected_variations:
		var base_type: StringName = main_theme.get_type_variation_base(var_name)
		assert_not_equal(base_type, &"", "Theme 必须注册类型变体: %s" % String(var_name))

func test_step1_themestyles_tokens_and_methods() -> void:
	print("  >>> [110-AUDIT-02] 校验 ThemeStyles 语义色、8 档字号与 5 档圆角阶梯")
	assert_equal(ThemeStyles.FONT_SIZE_MICRO, 10, "FONT_SIZE_MICRO = 10")
	assert_equal(ThemeStyles.FONT_SIZE_CAPTION, 12, "FONT_SIZE_CAPTION = 12")
	assert_equal(ThemeStyles.FONT_SIZE_BODY, 14, "FONT_SIZE_BODY = 14")
	assert_equal(ThemeStyles.FONT_SIZE_SUBTITLE, 16, "FONT_SIZE_SUBTITLE = 16")
	assert_equal(ThemeStyles.FONT_SIZE_TITLE, 18, "FONT_SIZE_TITLE = 18")
	assert_equal(ThemeStyles.FONT_SIZE_HEADING, 22, "FONT_SIZE_HEADING = 22")
	assert_equal(ThemeStyles.FONT_SIZE_DISPLAY, 32, "FONT_SIZE_DISPLAY = 32")
	assert_equal(ThemeStyles.FONT_SIZE_HERO, 44, "FONT_SIZE_HERO = 44")

	assert_equal(ThemeStyles.RADIUS_SM, 4, "RADIUS_SM = 4")
	assert_equal(ThemeStyles.RADIUS_MD, 6, "RADIUS_MD = 6")
	assert_equal(ThemeStyles.RADIUS_LG, 8, "RADIUS_LG = 8")
	assert_equal(ThemeStyles.RADIUS_XL, 12, "RADIUS_XL = 12")
	assert_equal(ThemeStyles.RADIUS_PILL, 32, "RADIUS_PILL = 32")

	assert_equal(ThemeStyles.get_group_color(&"A"), ThemeStyles.COLOR_GROUP_A, "get_group_color(A) 必须返回 COLOR_GROUP_A")
	assert_equal(ThemeStyles.get_group_color(&"B"), ThemeStyles.COLOR_GROUP_B, "get_group_color(B) 必须返回 COLOR_GROUP_B")
	assert_equal(ThemeStyles.get_group_color(&"C"), ThemeStyles.COLOR_GROUP_C, "get_group_color(C) 必须返回 COLOR_GROUP_C")
	assert_equal(ThemeStyles.get_group_color(null), ThemeStyles.COLOR_LIGHT_TEXT, "get_group_color(null) 必须安全回退 COLOR_LIGHT_TEXT")
	assert_equal(ThemeStyles.resolve_color(&"accent_amber"), ThemeStyles.COLOR_ACCENT_AMBER, "resolve_color(accent_amber) 必须匹配")
	assert_equal(ThemeStyles.resolve_color(&"nonexistent_token", ThemeStyles.COLOR_GOLD_ACCENT), ThemeStyles.COLOR_GOLD_ACCENT, "resolve_color 未命中必须回退")

	var sb := ThemeStyles.make_flat_style(ThemeStyles.COLOR_SURFACE_DEEP, ThemeStyles.COLOR_GOLD_ACCENT, ThemeStyles.RADIUS_XL, 2)
	assert_equal(sb.bg_color, ThemeStyles.COLOR_SURFACE_DEEP, "make_flat_style 背景色正确")
	assert_equal(sb.corner_radius_top_left, ThemeStyles.RADIUS_XL, "make_flat_style 圆角正确")

	assert_equal(ThemeStyles.get_suit_name_cn(CardDefinition.CardColor.RED), "红", "红色本地化花色名称应为 红")
	assert_equal(ThemeStyles.get_suit_name_cn(CardDefinition.CardColor.BLUE), "蓝", "蓝色本地化花色名称应为 蓝")

func test_step1_localization_keys_and_csv_integrity() -> void:
	print("  >>> [110-AUDIT-03] 校验 LocalizationKeys 与 ui_strings.csv 键全量对齐及占位符一致性")
	var csv_rows := _parse_ui_strings_csv("res://assets/localization/ui_strings.csv")
	assert_true(not csv_rows.is_empty(), "ui_strings.csv 必须成功解析且非空")

	var key_constants := (LocalizationKeysScript as Script).get_script_constant_map()
	assert_true(key_constants.size() > 0, "LocalizationKeys 必须声明翻译键常量")

	for const_name in key_constants.keys():
		var val: Variant = key_constants[const_name]
		var key_str := String(val)
		assert_true(csv_rows.has(key_str), "LocalizationKeys.%s (%s) 必须存在于 ui_strings.csv" % [const_name, key_str])
		if not csv_rows.has(key_str):
			continue
		var entry: Dictionary = csv_rows[key_str]
		var zh_text: String = entry.get("zh_CN", "")
		var en_text: String = entry.get("en", "")
		assert_true(zh_text.strip_edges() != "", "键 %s 的 zh_CN 译文不得为空" % key_str)
		assert_true(en_text.strip_edges() != "", "键 %s 的 en 译文不得为空" % key_str)

		# 验证 TranslationServer 实际解析值
		var translated: String = TranslationServer.translate(key_str)
		assert_equal(translated, zh_text, "zh_CN 下 TranslationServer.translate(%s) 必须等于 CSV 中文原值" % key_str)

		# 验证格式化占位符数量一致
		var zh_placeholders := _count_format_placeholders(zh_text)
		var en_placeholders := _count_format_placeholders(en_text)
		assert_equal(en_placeholders, zh_placeholders, "键 %s 的 en 与 zh_CN 占位符数量必须一致" % key_str)

func test_step2_ui_scenes_no_raw_translation_keys() -> void:
	print("  >>> [110-AUDIT-04] 校验全部 Phase 1 UI/卡牌/组件场景实例化后在 zh_CN 下无未翻译 UI_ 裸键名与几何塌陷")
	var scene_paths := [
		"res://scenes/title/TitleScreen.tscn",
		"res://scenes/stages/StageSelectScreen.tscn",
		"res://scenes/stages/StageCard.tscn",
		"res://scenes/ui/PauseDialog.tscn",
		"res://scenes/ui/GameOverDialog.tscn",
		"res://scenes/ui/DifficultyDialog.tscn",
		"res://scenes/ui/StageBriefingDialog.tscn",
		"res://scenes/ui/StageDetailsPanel.tscn",
		"res://scenes/ui/PlayerCountModal.tscn",
		"res://scenes/ui/RuleHandbookDialog.tscn",
		"res://scenes/ui/TurnHandoverOverlay.tscn",
		"res://scenes/ui/UniversalHoverTooltip.tscn",
		"res://scenes/cards/NumberCardView.tscn",
		"res://scenes/cards/AbilityCardView.tscn",
		"res://scenes/cards/EternalCardView.tscn",
		"res://scenes/components/PlayerSeatPanel.tscn",
		"res://scenes/components/TerrainCardSlot.tscn",
		"res://scenes/components/ResourceToken.tscn",
		"res://scenes/components/CardSlot.tscn",
		"res://scenes/board/RevivalAreaView.tscn",
		"res://scenes/board/BoardView.tscn"
	]

	var tree := Engine.get_main_loop() as SceneTree
	for path in scene_paths:
		var ps := load(path) as PackedScene
		assert_not_null(ps, "场景 %s 必须可加载" % path)
		if ps == null:
			continue
		var inst := ps.instantiate()
		if tree != null and tree.root != null:
			tree.root.add_child(inst)
			await tree.process_frame
		var raw_keys := _find_untranslated_ui_keys(inst)
		assert_true(raw_keys.is_empty(), "%s 实例化后不得残留未翻译的 UI_ 裸键名: %s" % [path, ", ".join(raw_keys)])
		var collapsed := _find_collapsed_visible_controls(inst)
		assert_true(collapsed.is_empty(), "%s 可见文本/根控件不得发生几何塌陷: %s" % [path, ", ".join(collapsed)])
		if tree != null and tree.root != null and inst.get_parent() == tree.root:
			tree.root.remove_child(inst)
		inst.free()

func test_step2c_presentation_decoupling_and_geometry() -> void:
	print("  >>> [110-AUDIT-05] 校验表现层阵营色与 EternalDatabase 解耦、英文切换及组件实例化")
	var legacy_refs := _scan_for_legacy_group_color_refs("res://scenes")
	legacy_refs.append_array(_scan_for_legacy_group_color_refs("res://scripts/presentation"))
	assert_true(legacy_refs.is_empty(), "表现层不得再直接调用 EternalDatabase 阵营色常量或方法: %s" % ", ".join(legacy_refs))

	# 切换英文 locale 抽检后再恢复 zh_CN
	TranslationServer.set_locale("en")
	assert_equal(TranslationServer.translate(LocalizationKeysScript.UI_TITLE_GAME_TITLE), "Eternal Decks", "en 下标题应翻译为 Eternal Decks")
	assert_equal(TranslationServer.translate(LocalizationKeysScript.UI_SUIT_RED), "Red", "en 下红色花色名应翻译为 Red")
	assert_equal(InputStateMachine.get_ability_short_name(&"ABILITY_PHOENIX"), "Phoenix", "en 下能力简称应翻译为 Phoenix")
	assert_equal(TranslationServer.translate(LocalizationKeysScript.UI_BOARD_BTN_CRAFT_MODE), "2. Craft Jewel", "en 下牌桌按钮文案应翻译为 2. Craft Jewel")
	TranslationServer.set_locale("zh_CN")
	assert_equal(TranslationServer.translate(LocalizationKeysScript.UI_TITLE_GAME_TITLE), "永恒牌 · 轮回契约", "切回 zh_CN 后标题应恢复中文")
	assert_equal(InputStateMachine.get_ability_short_name(&"ABILITY_PHOENIX"), "凤凰", "切回 zh_CN 后能力简称应恢复凤凰")

	# 校验纯脚本组件与弹窗实例化无报错且无裸键/塌陷
	var tree := Engine.get_main_loop() as SceneTree
	var slot_ability := StageAbilitySlot.new()
	var vortex_slot := VortexSlot.new()
	var vortex_dlg := VortexInspectDialog.new()
	var ghost_dlg := GhostRevealDialog.new()
	if tree != null and tree.root != null:
		tree.root.add_child(slot_ability)
		tree.root.add_child(vortex_slot)
		tree.root.add_child(vortex_dlg)
		tree.root.add_child(ghost_dlg)
		await tree.process_frame
		slot_ability.update_progress(2, 3, ["凤凰", "国王"])
		assert_true(slot_ability.size.y >= 48.0, "StageAbilitySlot 高度应 >= 48")
		assert_true(vortex_slot.size.y >= 44.0, "VortexSlot 高度应 >= 44")
		assert_true(_find_untranslated_ui_keys(vortex_dlg).is_empty(), "VortexInspectDialog 不得有未翻译 UI_ 裸键")
		assert_true(_find_untranslated_ui_keys(ghost_dlg).is_empty(), "GhostRevealDialog 不得有未翻译 UI_ 裸键")
		tree.root.remove_child(slot_ability)
		tree.root.remove_child(vortex_slot)
		tree.root.remove_child(vortex_dlg)
		tree.root.remove_child(ghost_dlg)
	slot_ability.free()
	vortex_slot.free()
	vortex_dlg.free()
	ghost_dlg.free()

func _find_collapsed_visible_controls(root_node: Node) -> Array[String]:
	var bad: Array[String] = []
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Control and (cur as Control).visible:
			var ctrl := cur as Control
			if ctrl is Label and (ctrl as Label).text.strip_edges() != "":
				if ctrl.size.x <= 0.0 or ctrl.size.y <= 0.0:
					bad.append("%s(%s)" % [ctrl.name, str(ctrl.size)])
			elif ctrl is Button and (ctrl as Button).text.strip_edges() != "":
				if ctrl.size.x <= 0.0 or ctrl.size.y <= 0.0:
					bad.append("%s(%s)" % [ctrl.name, str(ctrl.size)])
		# 仅在节点自身可见时向下遍历可见子树
		if cur is CanvasItem and not (cur as CanvasItem).visible:
			continue
		for child in cur.get_children():
			stack.append(child)
	return bad

func _scan_for_legacy_group_color_refs(dir_path: String) -> Array[String]:
	var hits: Array[String] = []
	var d := DirAccess.open(dir_path)
	if d == null:
		return hits
	d.list_dir_begin()
	var name := d.get_next()
	while name != "":
		if not name.begins_with("."):
			var full := dir_path.path_join(name)
			if d.current_is_dir():
				hits.append_array(_scan_for_legacy_group_color_refs(full))
			elif name.ends_with(".gd"):
				var f := FileAccess.open(full, FileAccess.READ)
				if f != null:
					var line_no := 0
					while not f.eof_reached():
						line_no += 1
						var line := f.get_line()
						var stripped := line.strip_edges()
						if stripped.begins_with("#"):
							continue
						if "EternalDatabase.COLOR_GROUP_" in line or "EternalDatabase.get_group_color" in line:
							hits.append("%s:%d" % [full, line_no])
		name = d.get_next()
	d.list_dir_end()
	return hits

func _parse_ui_strings_csv(res_path: String) -> Dictionary:
	var result: Dictionary = {}
	var f := FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return result
	var is_header := true
	while not f.eof_reached():
		var row := f.get_csv_line(",")
		if row.is_empty() or (row.size() == 1 and row[0].strip_edges() == ""):
			continue
		if is_header:
			is_header = false
			continue
		if row.size() >= 3:
			result[row[0]] = {"zh_CN": row[1], "en": row[2]}
	return result

func _count_format_placeholders(text: String) -> int:
	var rx := RegEx.new()
	rx.compile("%[sd]")
	return rx.search_all(text).size()

func _find_untranslated_ui_keys(root_node: Node) -> Array[String]:
	var bad: Array[String] = []
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Label:
			var t := (cur as Label).text
			var rendered := cur.atr(t)
			if rendered.begins_with("UI_") or rendered.begins_with("ui_"):
				bad.append("%s:%s" % [cur.name, rendered])
		elif cur is Button:
			var bt := (cur as Button).text
			var rendered_b := cur.atr(bt)
			if rendered_b.begins_with("UI_") or rendered_b.begins_with("ui_"):
				bad.append("%s:%s" % [cur.name, rendered_b])
		elif cur is RichTextLabel:
			var rt := (cur as RichTextLabel).text
			var rendered_r := cur.atr(rt)
			if rendered_r.begins_with("UI_") or rendered_r.begins_with("ui_"):
				bad.append("%s:%s" % [cur.name, rendered_r])
		for child in cur.get_children():
			stack.append(child)
	return bad
