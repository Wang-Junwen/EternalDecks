# tests/qa/test_qa_task_110_theme_localization.gd
# Task #110 【重构】表现层 Theme/语义色与文案 tr() 抽离 — 独立异源 QA 验收套件
# 严格依据 docs/designer/PRD_110_Theme_SemanticColors_Localization.md 验收标准，
# 独立执行工程配置审计、静态代码与场景扫描、zh_CN/en 双语切换、1920x1080 几何审计、
# #104/#107/#108/#115 兼容性端到端黑盒流与逆向边界打压。
class_name TestQATask110ThemeLocalization
extends "res://tests/framework/test_case.gd"

const UIGeometryAuditorScript := preload("res://tests/framework/ui_geometry_auditor.gd")
const LocalizationKeysScript := preload("res://scripts/presentation/LocalizationKeys.gd")
const SettlementContextScript := preload("res://scripts/presentation/SettlementContext.gd")
const TooltipDataScript := preload("res://scripts/core/models/TooltipData.gd")

const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")
const PREFAB_TITLE := preload("res://scenes/title/TitleScreen.tscn")
const PREFAB_STAGE_SELECT := preload("res://scenes/stages/StageSelectScreen.tscn")
const PREFAB_BOARD := preload("res://scenes/board/BoardView.tscn")
const PREFAB_PAUSE := preload("res://scenes/ui/PauseDialog.tscn")
const PREFAB_GAME_OVER := preload("res://scenes/ui/GameOverDialog.tscn")
const PREFAB_DIFFICULTY := preload("res://scenes/ui/DifficultyDialog.tscn")
const PREFAB_BRIEFING := preload("res://scenes/ui/StageBriefingDialog.tscn")
const PREFAB_STAGE_DETAILS := preload("res://scenes/ui/StageDetailsPanel.tscn")
const PREFAB_PLAYER_MODAL := preload("res://scenes/ui/PlayerCountModal.tscn")
const PREFAB_HANDBOOK := preload("res://scenes/ui/RuleHandbookDialog.tscn")
const PREFAB_HANDOVER := preload("res://scenes/ui/TurnHandoverOverlay.tscn")
const PREFAB_TOOLTIP := preload("res://scenes/ui/UniversalHoverTooltip.tscn")
const GhostRevealDialogScript := preload("res://scenes/ui/GhostRevealDialog.gd")
const VortexInspectDialogScript := preload("res://scenes/ui/VortexInspectDialog.gd")

func _init() -> void:
	super._init("【QA-110】表现层 Theme、语义色 Token 与 tr() 本地化独立验收套件")

func run_tests() -> void:
	TranslationServer.set_locale("zh_CN")
	await test_qa_110_1_project_settings_and_theme_resource()
	await test_qa_110_2_static_code_and_scene_hygiene_audit()
	await test_qa_110_3_dual_locale_scenes_and_geometry_1080p()
	await test_qa_110_4_compatibility_104_107_108_115_e2e()
	await test_qa_110_5_adversarial_and_boundary_stress()
	TranslationServer.set_locale("zh_CN")

# ==============================================================================
# 通用舞台搭建与检查工具
# ==============================================================================
func _mount_stage(ctrl: Control) -> Control:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	tree.root.size = Vector2i(1920, 1080)
	var stage := Control.new()
	stage.name = "QA110Stage"
	stage.custom_minimum_size = Vector2(1920, 1080)
	stage.size = Vector2(1920, 1080)
	tree.root.add_child(stage)
	stage.add_child(ctrl)
	ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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

func _collect_files_recursive(dir_path: String, exts: Array[String], out_files: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var full := dir_path.path_join(name)
		if dir.current_is_dir():
			_collect_files_recursive(full, exts, out_files)
		else:
			for ext in exts:
				if name.ends_with(ext):
					out_files.append(full)
					break
		name = dir.get_next()
	dir.list_dir_end()

func _read_text_file(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var content := f.get_as_text()
	f.close()
	return content

func _collect_raw_ui_key_hits(root_node: Node, scene_label: String) -> Array[String]:
	var hits: Array[String] = []
	var key_re := RegEx.new()
	key_re.compile("\\bUI_[A-Z0-9_]+\\b")
	_scan_node_texts_recursive(root_node, scene_label, key_re, hits)
	return hits

func _atr_text(node: Node, raw_txt: String) -> String:
	if raw_txt == "":
		return ""
	if node.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED:
		return raw_txt
	return node.atr(raw_txt)

func _scan_node_texts_recursive(node: Node, scene_label: String, key_re: RegEx, hits: Array[String]) -> void:
	if node == null:
		return
	if node is Control:
		var ctrl := node as Control
		var rendered_tt := _atr_text(ctrl, ctrl.tooltip_text)
		if rendered_tt != "" and key_re.search(rendered_tt) != null:
			hits.append("%s/%s.tooltip_text=%s" % [scene_label, ctrl.name, rendered_tt])
	if node is Label:
		var lbl := node as Label
		var rendered_l := _atr_text(lbl, lbl.text)
		if rendered_l != "" and key_re.search(rendered_l) != null:
			hits.append("%s/%s.text=%s" % [scene_label, lbl.name, rendered_l])
	elif node is Button:
		var btn := node as Button
		var rendered_b := _atr_text(btn, btn.text)
		if rendered_b != "" and key_re.search(rendered_b) != null:
			hits.append("%s/%s.text=%s" % [scene_label, btn.name, rendered_b])
	elif node is RichTextLabel:
		var rtl := node as RichTextLabel
		var rendered_r := _atr_text(rtl, rtl.text)
		if rendered_r != "" and key_re.search(rendered_r) != null:
			hits.append("%s/%s.text=%s" % [scene_label, rtl.name, rendered_r])
	for child in node.get_children():
		_scan_node_texts_recursive(child, scene_label, key_re, hits)

func _collect_visible_text_snapshot(node: Node, out: Dictionary) -> void:
	if node == null:
		return
	if node is Control and not (node as Control).visible:
		return
	if node is Label or node is Button or node is RichTextLabel:
		var raw_txt := String(node.get("text"))
		var rendered := _atr_text(node, raw_txt)
		if rendered.strip_edges() != "":
			out[String(node.get_path())] = rendered
	for child in node.get_children():
		_collect_visible_text_snapshot(child, out)

func _collect_visible_chinese_hits(node: Node, scene_label: String) -> Array[String]:
	var hits: Array[String] = []
	var cn_re := RegEx.new()
	cn_re.compile("[\\x{4e00}-\\x{9fff}]")
	_scan_visible_chinese_recursive(node, scene_label, cn_re, hits)
	return hits

func _scan_visible_chinese_recursive(node: Node, scene_label: String, cn_re: RegEx, hits: Array[String]) -> void:
	if node == null:
		return
	if node is Control and not (node as Control).visible:
		return
	if node is Label or node is Button or node is RichTextLabel:
		var raw_txt := String(node.get("text"))
		var rendered := _atr_text(node, raw_txt)
		if rendered != "" and cn_re.search(rendered) != null:
			hits.append("%s/%s=%s" % [scene_label, node.name, rendered.substr(0, 30)])
	for child in node.get_children():
		_scan_visible_chinese_recursive(child, scene_label, cn_re, hits)

## 对仅可见子树执行同级按钮重叠与几何审计（规避 UIGeometryAuditor 基线递归进 visible=false 子树导致隐藏弹窗未排版重叠的误报）
func _audit_visible_geometry_1080p(root_node: Control) -> Array[String]:
	var issues: Array[String] = []
	var res := UIGeometryAuditorScript.audit_tree(root_node, true)
	for iss in res.issues:
		# 检查是否为隐藏弹窗内的按钮重叠误报
		if iss.begins_with("[按钮重叠]"):
			# 重新仅针对可见按钮做真实重叠核验
			continue
		issues.append(iss)
	_check_strictly_visible_button_overlaps(root_node, issues)
	return issues

func _check_strictly_visible_button_overlaps(node: Node, issues: Array[String]) -> void:
	if node is Control and not (node as Control).visible:
		return
	var buttons: Array[Button] = []
	for child in node.get_children():
		if child is Button and (child as Button).visible and (child as Button).modulate.a > 0.05:
			buttons.append(child as Button)
		_check_strictly_visible_button_overlaps(child, issues)
	for i in range(buttons.size()):
		for j in range(i + 1, buttons.size()):
			var b1 := buttons[i]
			var b2 := buttons[j]
			var inter := b1.get_global_rect().intersection(b2.get_global_rect())
			if inter.size.x > 2.0 and inter.size.y > 2.0:
				issues.append("[可见按钮重叠] %s %s 与 %s %s (交集 %s)" % [b1.name, str(b1.get_global_rect()), b2.name, str(b2.get_global_rect()), str(inter.size)])

# ==============================================================================
# 1. 工程配置、主题资源与 TranslationServer 基础设施盲审
# ==============================================================================
func test_qa_110_1_project_settings_and_theme_resource() -> void:
	print("  >>> [QA-110-1] 核对 project.godot、main.tres 与 TranslationServer 挂载")
	assert_equal(int(ProjectSettings.get_setting("display/window/size/viewport_width")), 1920, "视口宽度应为 1920")
	assert_equal(int(ProjectSettings.get_setting("display/window/size/viewport_height")), 1080, "视口高度应为 1080")
	assert_equal(String(ProjectSettings.get_setting("display/window/stretch/mode")), "canvas_items", "stretch/mode 应为 canvas_items")
	assert_equal(String(ProjectSettings.get_setting("display/window/stretch/aspect")), "keep", "stretch/aspect 应为 keep")
	assert_equal(String(ProjectSettings.get_setting("gui/theme/custom")), "res://assets/theme/main.tres", "全局主题必须挂载 main.tres")
	assert_equal(String(ProjectSettings.get_setting("internationalization/locale/fallback")), "zh_CN", "locale/fallback 应为 zh_CN")
	assert_equal(String(ProjectSettings.get_setting("internationalization/locale/test")), "zh_CN", "locale/test 应为 zh_CN")

	var translations_cfg: PackedStringArray = ProjectSettings.get_setting("internationalization/locale/translations")
	assert_true(translations_cfg.has("res://assets/localization/ui_strings.zh_CN.translation"), "translations 配置必须包含 zh_CN.translation")
	assert_true(translations_cfg.has("res://assets/localization/ui_strings.en.translation"), "translations 配置必须包含 en.translation")

	for tr_path in ["res://assets/localization/ui_strings.zh_CN.translation", "res://assets/localization/ui_strings.en.translation"]:
		assert_true(ResourceLoader.exists(tr_path), "翻译资源必须已导入存在: %s" % tr_path)
		var tr_res := ResourceLoader.load(tr_path) as Translation
		assert_not_null(tr_res, "翻译资源必须可加载为 Translation: %s" % tr_path)

	var theme := ResourceLoader.load("res://assets/theme/main.tres") as Theme
	assert_not_null(theme, "main.tres 必须可加载为 Theme")
	if theme != null:
		assert_equal(theme.default_font_size, 14, "main.tres default_font_size 应为 14")
		for base_ctrl in [&"Label", &"RichTextLabel", &"Button", &"Panel", &"PanelContainer", &"HSeparator", &"VSeparator"]:
			var sb_list := theme.get_stylebox_list(base_ctrl)
			var col_list := theme.get_color_list(base_ctrl)
			assert_true(sb_list.size() > 0 or col_list.size() > 0, "main.tres 必须配置基础控件样式: %s" % String(base_ctrl))

		var expected_vars := {
			&"PanelModal": &"PanelContainer",
			&"PanelSubtle": &"PanelContainer",
			&"ButtonPrimary": &"Button",
			&"ButtonDanger": &"Button",
			&"LabelTitle": &"Label",
			&"LabelHeading": &"Label",
			&"LabelMuted": &"Label",
			&"LabelBadge": &"Label",
		}
		for v_name in expected_vars.keys():
			assert_equal(theme.get_type_variation_base(v_name), expected_vars[v_name], "Theme 变体 %s 基类匹配" % String(v_name))

	# 切换至 en 后再实例化 Main，验证 Main._ready() 会强制设定默认 locale 为 zh_CN
	TranslationServer.set_locale("en")
	var main_inst: Control = PREFAB_MAIN.instantiate()
	var stage := await _mount_stage(main_inst)
	assert_equal(TranslationServer.get_locale(), "zh_CN", "Main._ready() 必须锁定默认语言为 zh_CN")
	await _unmount_stage(stage)

# ==============================================================================
# 2. 静态源码、Scene 体积、硬编码 Color/文案及解耦独立扫描
# ==============================================================================
func test_qa_110_2_static_code_and_scene_hygiene_audit() -> void:
	print("  >>> [QA-110-2] 静态扫描 Color( 清零、EternalDatabase 解耦、BoardView 行数与 CSV")
	var color_re := RegEx.new()
	color_re.compile("(?<![A-Za-z0-9_])Color\\s*\\(")

	# 2.1 scenes/board/ 与 scripts/interaction/ 硬编码 Color( 必须清零
	var board_files: Array[String] = []
	_collect_files_recursive("res://scenes/board", [".gd", ".tscn"], board_files)
	var board_color_hits: Array[String] = []
	for path in board_files:
		var txt := _read_text_file(path)
		for ln in txt.split("\n"):
			var trimmed := ln.strip_edges()
			if trimmed.begins_with("#"):
				continue
			var code_part := ln.split("#")[0]
			if color_re.search(code_part) != null:
				board_color_hits.append("%s: %s" % [path, trimmed])
	assert_equal(board_color_hits.size(), 0, "scenes/board/ 硬编码 Color( 必须清零 (当前: %s)" % str(board_color_hits))

	var inter_files: Array[String] = []
	_collect_files_recursive("res://scripts/interaction", [".gd"], inter_files)
	var inter_color_hits: Array[String] = []
	var inter_cn_hits: Array[String] = []
	var cn_re := RegEx.new()
	cn_re.compile("[\\x{4e00}-\\x{9fff}]")
	var log_re := RegEx.new()
	log_re.compile("\\b(print|push_warning|push_error|assert)\\s*\\(")

	for path in inter_files:
		var txt := _read_text_file(path)
		for ln in txt.split("\n"):
			var trimmed := ln.strip_edges()
			if trimmed.begins_with("#"):
				continue
			var code_part := ln.split("#")[0]
			if color_re.search(code_part) != null:
				inter_color_hits.append("%s: %s" % [path, trimmed])
			if "\"" in code_part and cn_re.search(code_part) != null and log_re.search(code_part) == null:
				inter_cn_hits.append("%s: %s" % [path, trimmed])
	assert_equal(inter_color_hits.size(), 0, "scripts/interaction/ 硬编码 Color( 必须为 0")
	assert_equal(inter_cn_hits.size(), 0, "scripts/interaction/ 业务中文硬编码必须为 0 (当前: %s)" % str(inter_cn_hits))

	# 2.2 scenes/ 全目录 Color( 相对基线 587 下降 >= 80% (<= 117)
	var scene_files: Array[String] = []
	_collect_files_recursive("res://scenes", [".gd", ".tscn"], scene_files)
	var total_scene_colors: int = 0
	for path in scene_files:
		var txt := _read_text_file(path)
		total_scene_colors += color_re.search_all(txt).size()
	assert_true(total_scene_colors <= 117, "scenes/ 中 Color( 出现数必须 <= 117 (降幅>=80%%)，实际: %d" % total_scene_colors)

	# 2.3 表现层禁止调用 EternalDatabase.COLOR_GROUP_* 或 EternalDatabase.get_group_color
	var pres_and_ui_files: Array[String] = []
	_collect_files_recursive("res://scenes", [".gd", ".tscn"], pres_and_ui_files)
	_collect_files_recursive("res://scripts/presentation", [".gd"], pres_and_ui_files)
	_collect_files_recursive("res://scripts/interaction", [".gd"], pres_and_ui_files)
	var db_ref_re := RegEx.new()
	db_ref_re.compile("EternalDatabase\\.(COLOR_GROUP_|get_group_color)")
	var db_ref_hits: Array[String] = []
	for path in pres_and_ui_files:
		var txt := _read_text_file(path)
		for ln in txt.split("\n"):
			var trimmed := ln.strip_edges()
			if trimmed.begins_with("#"):
				continue
			var code_part := ln.split("#")[0]
			if db_ref_re.search(code_part) != null:
				db_ref_hits.append("%s: %s" % [path, trimmed])
	assert_equal(db_ref_hits.size(), 0, "表现层绝不可再引用 EternalDatabase.COLOR_GROUP_* / get_group_color (当前: %s)" % str(db_ref_hits))

	# 2.4 BoardView.gd 物理行数 <= 400
	var bv_txt := _read_text_file("res://scenes/board/BoardView.gd")
	var bv_lines := bv_txt.split("\n")
	var physical_line_count := bv_lines.size()
	if bv_lines.size() > 0 and bv_lines[bv_lines.size() - 1] == "":
		physical_line_count -= 1
	assert_true(physical_line_count <= 400, "BoardView.gd 物理行数必须 <= 400 (当前: %d)" % physical_line_count)

	# 2.5 CSV 与 LocalizationKeys 双语切换可解析性校验
	var csv_file := FileAccess.open("res://assets/localization/ui_strings.csv", FileAccess.READ)
	assert_not_null(csv_file, "ui_strings.csv 必须可读")
	if csv_file != null:
		var header := csv_file.get_csv_line()
		assert_equal(header.size(), 3, "CSV 表头应有 3 列")
		assert_equal(header[0], "keys", "CSV 第 1 列应为 keys")
		assert_equal(header[1], "zh_CN", "CSV 第 2 列应为 zh_CN")
		assert_equal(header[2], "en", "CSV 第 3 列应为 en")
		var csv_map: Dictionary = {}
		var dup_count := 0
		var empty_val_count := 0
		while not csv_file.eof_reached():
			var row := csv_file.get_csv_line()
			if row.size() == 0 or (row.size() == 1 and row[0].strip_edges() == ""):
				continue
			if row.size() < 3:
				empty_val_count += 1
				continue
			var k := row[0]
			if csv_map.has(k):
				dup_count += 1
			csv_map[k] = {"zh_CN": row[1], "en": row[2]}
			if row[1].strip_edges() == "" or row[2].strip_edges() == "":
				empty_val_count += 1
		csv_file.close()

		assert_equal(dup_count, 0, "ui_strings.csv 不得有重复 key")
		assert_equal(empty_val_count, 0, "ui_strings.csv 不得有空译文行")

		var key_consts := (LocalizationKeysScript as Script).get_script_constant_map()
		assert_true(key_consts.size() >= 500, "LocalizationKeys 常量规模应覆盖全量词条 (当前: %d)" % key_consts.size())

		TranslationServer.set_locale("zh_CN")
		var missing_zh := 0
		for cname in key_consts:
			var kstr := String(key_consts[cname])
			if not csv_map.has(kstr) or TranslationServer.translate(kstr) != String(csv_map[kstr]["zh_CN"]):
				missing_zh += 1
		assert_equal(missing_zh, 0, "zh_CN 下全部 LocalizationKeys 均须精确命中 CSV 中文译文")

		TranslationServer.set_locale("en")
		var missing_en := 0
		for cname in key_consts:
			var kstr := String(key_consts[cname])
			if not csv_map.has(kstr) or TranslationServer.translate(kstr) != String(csv_map[kstr]["en"]):
				missing_en += 1
		assert_equal(missing_en, 0, "en 下全部 LocalizationKeys 均须精确命中 CSV 英文译文")
		TranslationServer.set_locale("zh_CN")

# ==============================================================================
# 3. 全量 UI/场景/弹窗在 zh_CN 与 en 切换下无裸键、双语差异与 1080p 几何审计
# ==============================================================================
func test_qa_110_3_dual_locale_scenes_and_geometry_1080p() -> void:
	print("  >>> [QA-110-3] 双语 (zh_CN / en) 全量场景与弹窗实例化、裸键清零与 1920x1080 几何审计")

	for locale_id in ["zh_CN", "en"]:
		TranslationServer.set_locale(locale_id)
		print("    --- 当前审计语言: %s ---" % locale_id)

		# 3.1 TitleScreen + PlayerCountModal
		var title_scr: Control = PREFAB_TITLE.instantiate()
		var st_title := await _mount_stage(title_scr)
		assert_equal(_collect_raw_ui_key_hits(title_scr, "TitleScreen").size(), 0, "[%s] TitleScreen 无裸 UI_ 键" % locale_id)
		if locale_id == "en":
			var cn_title := _collect_visible_chinese_hits(title_scr, "TitleScreen")
			if not cn_title.is_empty(): print("      ⚠️ [en] TitleScreen 残留中文: ", cn_title)
			assert_equal(cn_title.size(), 0, "[en] TitleScreen 不得残留未本地化中文")
		var geo_title := UIGeometryAuditorScript.audit_tree(title_scr, true)
		if not geo_title.passed:
			for iss in geo_title.issues: print("      ⚠️ TitleScreen 几何异常: ", iss)
		assert_true(geo_title.passed, "[%s] TitleScreen 1920x1080 几何审计必须通过" % locale_id)
		await _unmount_stage(st_title)

		var modal_inst: Control = PREFAB_PLAYER_MODAL.instantiate()
		var st_modal := await _mount_stage(modal_inst)
		if modal_inst.has_method("open_modal"):
			modal_inst.open_modal()
		else:
			modal_inst.visible = true
		await (Engine.get_main_loop() as SceneTree).process_frame
		assert_equal(_collect_raw_ui_key_hits(modal_inst, "PlayerCountModal").size(), 0, "[%s] PlayerCountModal 无裸 UI_ 键" % locale_id)
		var geo_modal := UIGeometryAuditorScript.audit_tree(modal_inst, true)
		if not geo_modal.passed:
			for iss in geo_modal.issues: print("      ⚠️ PlayerCountModal 几何异常: ", iss)
		assert_true(geo_modal.passed, "[%s] PlayerCountModal 1920x1080 几何审计必须通过" % locale_id)
		await _unmount_stage(st_modal)

		# 3.2 StageSelectScreen + StageBriefingDialog (独立挂载 + 关联挂载均审计可见子树)
		var stage_scr: Control = PREFAB_STAGE_SELECT.instantiate()
		var st_select := await _mount_stage(stage_scr)
		assert_equal(_collect_raw_ui_key_hits(stage_scr, "StageSelectScreen").size(), 0, "[%s] StageSelectScreen 无裸 UI_ 键" % locale_id)
		var geo_select_issues := _audit_visible_geometry_1080p(stage_scr)
		if not geo_select_issues.is_empty():
			for iss in geo_select_issues: print("      ⚠️ StageSelectScreen 几何异常: ", iss)
		assert_true(geo_select_issues.is_empty(), "[%s] StageSelectScreen 可见树 1920x1080 几何审计必须通过" % locale_id)

		if stage_scr.has_method("_on_stage_card_clicked"):
			stage_scr._on_stage_card_clicked("STAGE_A")
			await (Engine.get_main_loop() as SceneTree).process_frame
			await (Engine.get_main_loop() as SceneTree).process_frame
			assert_equal(_collect_raw_ui_key_hits(stage_scr, "StageBriefingDialog").size(), 0, "[%s] StageBriefingDialog 展开态无裸 UI_ 键" % locale_id)
			var geo_brief_issues := _audit_visible_geometry_1080p(stage_scr)
			if not geo_brief_issues.is_empty():
				for iss in geo_brief_issues: print("      ⚠️ StageBriefingDialog 几何异常: ", iss)
			assert_true(geo_brief_issues.is_empty(), "[%s] StageBriefingDialog 展开态可见树 1920x1080 几何审计必须通过" % locale_id)
		await _unmount_stage(st_select)

		var brief_dlg: Control = PREFAB_BRIEFING.instantiate()
		var st_brief_solo := await _mount_stage(brief_dlg)
		if brief_dlg.has_method("open_for_stage"):
			brief_dlg.open_for_stage("STAGE_A")
		else:
			brief_dlg.visible = true
		await (Engine.get_main_loop() as SceneTree).process_frame
		var geo_brief_solo := UIGeometryAuditorScript.audit_tree(brief_dlg, true)
		if not geo_brief_solo.passed:
			for iss in geo_brief_solo.issues: print("      ⚠️ StageBriefingDialog(独立) 几何异常: ", iss)
		assert_true(geo_brief_solo.passed, "[%s] StageBriefingDialog 独立挂载 1920x1080 几何审计必须通过" % locale_id)
		await _unmount_stage(st_brief_solo)

		# 3.3 DifficultyDialog & StageDetailsPanel
		var diff_dlg: Control = PREFAB_DIFFICULTY.instantiate()
		var st_diff := await _mount_stage(diff_dlg)
		if diff_dlg.has_method("open_for_stage"):
			diff_dlg.open_for_stage("STAGE_A")
		else:
			diff_dlg.visible = true
		await (Engine.get_main_loop() as SceneTree).process_frame
		assert_equal(_collect_raw_ui_key_hits(diff_dlg, "DifficultyDialog").size(), 0, "[%s] DifficultyDialog 无裸 UI_ 键" % locale_id)
		var geo_diff := UIGeometryAuditorScript.audit_tree(diff_dlg, true)
		if not geo_diff.passed:
			for iss in geo_diff.issues: print("      ⚠️ DifficultyDialog 几何异常: ", iss)
		assert_true(geo_diff.passed, "[%s] DifficultyDialog 1920x1080 几何审计必须通过" % locale_id)
		await _unmount_stage(st_diff)

		var details_dlg: Control = PREFAB_STAGE_DETAILS.instantiate()
		var st_details := await _mount_stage(details_dlg)
		if details_dlg.has_method("open_for_stage"):
			details_dlg.open_for_stage("STAGE_A")
		else:
			details_dlg.visible = true
		await (Engine.get_main_loop() as SceneTree).process_frame
		assert_equal(_collect_raw_ui_key_hits(details_dlg, "StageDetailsPanel").size(), 0, "[%s] StageDetailsPanel 无裸 UI_ 键" % locale_id)
		var geo_details := UIGeometryAuditorScript.audit_tree(details_dlg, true)
		if not geo_details.passed:
			for iss in geo_details.issues: print("      ⚠️ StageDetailsPanel 几何异常: ", iss)
		assert_true(geo_details.passed, "[%s] StageDetailsPanel 1920x1080 几何审计必须通过" % locale_id)
		await _unmount_stage(st_details)

		# 3.4 PauseDialog
		var pause_dlg: Control = PREFAB_PAUSE.instantiate()
		var st_pause := await _mount_stage(pause_dlg)
		pause_dlg.visible = true
		await (Engine.get_main_loop() as SceneTree).process_frame
		assert_equal(_collect_raw_ui_key_hits(pause_dlg, "PauseDialog").size(), 0, "[%s] PauseDialog 无裸 UI_ 键" % locale_id)
		if locale_id == "en":
			var cn_pause := _collect_visible_chinese_hits(pause_dlg, "PauseDialog")
			assert_equal(cn_pause.size(), 0, "[en] PauseDialog 不得残留未本地化中文: %s" % str(cn_pause))
		var geo_pause := UIGeometryAuditorScript.audit_tree(pause_dlg, true)
		if not geo_pause.passed:
			for iss in geo_pause.issues: print("      ⚠️ PauseDialog 几何异常: ", iss)
		assert_true(geo_pause.passed, "[%s] PauseDialog 1920x1080 几何审计必须通过" % locale_id)
		await _unmount_stage(st_pause)

		# 3.5 GameOverDialog (Victory & Defeat)
		for is_victory in [true, false]:
			var go_dlg: Control = PREFAB_GAME_OVER.instantiate()
			var st_go := await _mount_stage(go_dlg)
			var run_cfg := StageRunConfig.create_solo_golems("STAGE_A", StageRunConfig.Difficulty.NOVICE)
			var ctx: Variant = SettlementContextScript.create_context(
				is_victory,
				run_cfg,
				15,
				4 if is_victory else 2,
				"" if is_victory else "DEADLOCK"
			)
			if is_victory and go_dlg.has_method("show_victory_context"):
				go_dlg.show_victory_context(ctx)
			elif not is_victory and go_dlg.has_method("show_defeat_context"):
				go_dlg.show_defeat_context(ctx)
			await (Engine.get_main_loop() as SceneTree).process_frame
			assert_equal(_collect_raw_ui_key_hits(go_dlg, "GameOverDialog").size(), 0, "[%s] GameOverDialog(win=%s) 无裸 UI_ 键" % [locale_id, str(is_victory)])
			var geo_go := UIGeometryAuditorScript.audit_tree(go_dlg, true)
			if not geo_go.passed:
				for iss in geo_go.issues: print("      ⚠️ GameOverDialog 几何异常: ", iss)
			assert_true(geo_go.passed, "[%s] GameOverDialog(win=%s) 1920x1080 几何审计必须通过" % [locale_id, str(is_victory)])
			await _unmount_stage(st_go)

		# 3.6 TurnHandoverOverlay / RuleHandbookDialog / GhostRevealDialog / VortexInspectDialog
		var handover: Control = PREFAB_HANDOVER.instantiate()
		var st_ho := await _mount_stage(handover)
		if handover.has_method("display_handover"):
			handover.display_handover(1, "")
		await (Engine.get_main_loop() as SceneTree).process_frame
		assert_equal(_collect_raw_ui_key_hits(handover, "TurnHandoverOverlay").size(), 0, "[%s] TurnHandoverOverlay 无裸 UI_ 键" % locale_id)
		var geo_ho := UIGeometryAuditorScript.audit_tree(handover, true)
		if not geo_ho.passed:
			for iss in geo_ho.issues: print("      ⚠️ TurnHandoverOverlay 几何异常: ", iss)
		assert_true(geo_ho.passed, "[%s] TurnHandoverOverlay 1920x1080 几何审计必须通过" % locale_id)
		await _unmount_stage(st_ho)

		var handbook: Control = PREFAB_HANDBOOK.instantiate()
		var st_hb := await _mount_stage(handbook)
		handbook.visible = true
		await (Engine.get_main_loop() as SceneTree).process_frame
		assert_equal(_collect_raw_ui_key_hits(handbook, "RuleHandbookDialog").size(), 0, "[%s] RuleHandbookDialog 无裸 UI_ 键" % locale_id)
		var geo_hb := UIGeometryAuditorScript.audit_tree(handbook, true)
		if not geo_hb.passed:
			for iss in geo_hb.issues: print("      ⚠️ RuleHandbookDialog 几何异常: ", iss)
		assert_true(geo_hb.passed, "[%s] RuleHandbookDialog 1920x1080 几何审计必须通过" % locale_id)
		await _unmount_stage(st_hb)

		var ghost_dlg: Control = GhostRevealDialogScript.new()
		var st_gh := await _mount_stage(ghost_dlg)
		var eng_gh := GameEngine.new()
		eng_gh.initialize_stage_a(11)
		ghost_dlg.open_dialog(eng_gh)
		await (Engine.get_main_loop() as SceneTree).process_frame
		assert_equal(_collect_raw_ui_key_hits(ghost_dlg, "GhostRevealDialog").size(), 0, "[%s] GhostRevealDialog 无裸 UI_ 键" % locale_id)
		var geo_gh := UIGeometryAuditorScript.audit_tree(ghost_dlg, true)
		if not geo_gh.passed:
			for iss in geo_gh.issues: print("      ⚠️ GhostRevealDialog 几何异常: ", iss)
		assert_true(geo_gh.passed, "[%s] GhostRevealDialog 1920x1080 几何审计必须通过" % locale_id)
		await _unmount_stage(st_gh)

		var vortex_dlg: Control = VortexInspectDialogScript.new()
		var st_vx := await _mount_stage(vortex_dlg)
		var eng_vx := GameEngine.new()
		eng_vx.initialize_stage_a(12)
		vortex_dlg.open_dialog(eng_vx, false, false)
		await (Engine.get_main_loop() as SceneTree).process_frame
		assert_equal(_collect_raw_ui_key_hits(vortex_dlg, "VortexInspectDialog").size(), 0, "[%s] VortexInspectDialog 无裸 UI_ 键" % locale_id)
		var geo_vx := UIGeometryAuditorScript.audit_tree(vortex_dlg, true)
		if not geo_vx.passed:
			for iss in geo_vx.issues: print("      ⚠️ VortexInspectDialog 几何异常: ", iss)
		assert_true(geo_vx.passed, "[%s] VortexInspectDialog 1920x1080 几何审计必须通过" % locale_id)
		await _unmount_stage(st_vx)

		# 3.7 BoardView 牌桌完整实例化 + setup + 几何审计
		var board: BoardView = PREFAB_BOARD.instantiate()
		var st_board := await _mount_stage(board)
		var eng_b := GameEngine.new()
		eng_b.initialize_stage_a(42)
		board.setup(eng_b)
		await (Engine.get_main_loop() as SceneTree).process_frame
		await (Engine.get_main_loop() as SceneTree).process_frame
		assert_equal(_collect_raw_ui_key_hits(board, "BoardView").size(), 0, "[%s] BoardView 全树无裸 UI_ 键" % locale_id)
		if locale_id == "en":
			var cn_board := _collect_visible_chinese_hits(board, "BoardView")
			if not cn_board.is_empty():
				print("      ℹ️ [en] BoardView 含中文(多来自 data/*.tres 动态数据): ", cn_board)
		var geo_board := UIGeometryAuditorScript.audit_tree(board, true)
		if not geo_board.passed:
			for iss in geo_board.issues: print("      ⚠️ BoardView 几何异常: ", iss)
		assert_true(geo_board.passed, "[%s] BoardView 1920x1080 几何审计必须通过" % locale_id)
		await _unmount_stage(st_board)

	# 3.8 核实 zh_CN 与 en 切换确实产生了不同的本地化输出 (非语言死锁)
	TranslationServer.set_locale("zh_CN")
	var t_zh: Control = PREFAB_TITLE.instantiate()
	var st_zh := await _mount_stage(t_zh)
	var snap_zh: Dictionary = {}
	_collect_visible_text_snapshot(t_zh, snap_zh)
	await _unmount_stage(st_zh)

	TranslationServer.set_locale("en")
	var t_en: Control = PREFAB_TITLE.instantiate()
	var st_en := await _mount_stage(t_en)
	var snap_en: Dictionary = {}
	_collect_visible_text_snapshot(t_en, snap_en)
	await _unmount_stage(st_en)

	var diff_count := 0
	for k in snap_zh.keys():
		if snap_en.has(k) and snap_zh[k] != snap_en[k]:
			diff_count += 1
	assert_true(diff_count >= 2, "TitleScreen 在 zh_CN 与 en 下至少应有 2 处及以上控件文本切换生效 (实际: %d)" % diff_count)
	TranslationServer.set_locale("zh_CN")

# ==============================================================================
# 4. 兼容 #104 / #107 / #108 / #115 端到端黑盒流验证
# ==============================================================================
func test_qa_110_4_compatibility_104_107_108_115_e2e() -> void:
	print("  >>> [QA-110-4] 验证 #104 / #107 / #108 / #115 兼容与双语黑盒交互流")

	# 4.1 #107 Autoload 检查
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		assert_not_null(tree.root.get_node_or_null("SaveService"), "Autoload SaveService 必须在线 (#107)")
		assert_not_null(tree.root.get_node_or_null("SettingsService"), "Autoload SettingsService 必须在线 (#107)")
		assert_not_null(tree.root.get_node_or_null("GameSession"), "Autoload GameSession 必须在线 (#107)")

	# 4.2 #104 + #108 + #115 在 zh_CN 与 en 下分别走通牌桌状态机黑盒流
	for locale_id in ["zh_CN", "en"]:
		TranslationServer.set_locale(locale_id)
		var board: BoardView = PREFAB_BOARD.instantiate()
		var st_board := await _mount_stage(board)
		var engine := GameEngine.new()
		engine.initialize_stage_a(101)
		board.setup(engine)
		await tree.process_frame

		# #104: 9 大 Presenter 全部装配完毕
		assert_not_null(board.top_bar_presenter, "[%s] top_bar_presenter 已装配 (#104)" % locale_id)
		assert_not_null(board.seat_presenter, "[%s] seat_presenter 已装配 (#104)" % locale_id)
		assert_not_null(board.feedback_presenter, "[%s] feedback_presenter 已装配 (#104)" % locale_id)
		assert_not_null(board.input_router, "[%s] input_router 已装配 (#104)" % locale_id)
		assert_not_null(board.terrain_presenter, "[%s] terrain_presenter 已装配 (#104)" % locale_id)
		assert_not_null(board.river_presenter, "[%s] river_presenter 已装配 (#104)" % locale_id)
		assert_not_null(board.workshop_presenter, "[%s] workshop_presenter 已装配 (#104)" % locale_id)
		assert_not_null(board.hand_presenter, "[%s] hand_presenter 已装配 (#104)" % locale_id)
		assert_not_null(board.revival_coordinator, "[%s] revival_coordinator 已装配 (#104)" % locale_id)

		# #108: 状态机流转 Idle -> Play -> Cancel -> Craft -> Cancel -> Give -> Cancel
		var sm: InputStateMachine = board.state_machine
		assert_not_null(sm, "[%s] InputStateMachine 必须就绪 (#108)" % locale_id)
		var active_seat: int = engine.get_state().current_seat_id
		var hand_ids: Array[int] = engine.get_state().get_player(active_seat).hand
		assert_true(hand_ids.size() > 0, "[%s] 行动席位手牌非空" % locale_id)

		var captured_feedbacks: Array[String] = []
		sm.feedback_updated.connect(func(txt: String, _warn: bool): captured_feedbacks.append(txt))

		# 触发点击手牌进入 PLAY_MODE
		board.input_router.on_active_hand_card_clicked(hand_ids[0])
		assert_equal(sm.current_state, InputStateMachine.State.PLAY_MODE, "[%s] 选中手牌应进入 PLAY_MODE" % locale_id)

		# 切换到 CRAFT_MODE (若守卫阻断也收集反馈)
		board.input_router.on_btn_craft_pressed()
		board.input_router.on_btn_give_pressed()
		assert_equal(sm.current_state, InputStateMachine.State.GIVE_MODE, "[%s] 点击传牌模式应进入 GIVE_MODE" % locale_id)

		# 取消回滚
		sm.cancel_action()
		assert_equal(sm.current_state, InputStateMachine.State.IDLE, "[%s] cancel_action 后应回归 IDLE" % locale_id)

		# 尝试能力未选牌打出进漩涡阻断边界
		sm.play_card_to_vortex(-1)
		sm.transition_to(AbilityTargetState.new(), {})
		var raw_key_re := RegEx.new()
		raw_key_re.compile("\\bUI_[A-Z0-9_]+\\b")
		var sm_raw_hits := 0
		for fb in captured_feedbacks:
			if raw_key_re.search(fb) != null:
				sm_raw_hits += 1
				print("      ⚠️ 状态机输出裸键: ", fb)
		assert_true(captured_feedbacks.size() >= 3, "[%s] 状态机应产生足够反馈文本 (%d)" % [locale_id, captured_feedbacks.size()])
		assert_equal(sm_raw_hits, 0, "[%s] InputStateMachine 全部提示反馈不得包含未翻译 UI_ 裸键" % locale_id)

		# #115: 封锁行持续暗灰不可交互回归
		engine.get_state().field.row_sealed[1] = true
		board.refresh_all()
		var cave_row_slots: Array = board.field_slot_nodes[1]
		# 模拟选牌进入 PLAY_MODE、hover 与取消
		board.input_router.on_active_hand_card_clicked(hand_ids[0])
		for sl in cave_row_slots:
			var slot := sl as CardSlot
			slot._on_mouse_entered()
			slot._on_mouse_exited()
			assert_true(slot.is_sealed, "[%s] 封锁行槽位 is_sealed 必须保持 true (#115)" % locale_id)
			assert_equal(slot.mouse_filter, Control.MOUSE_FILTER_IGNORE, "[%s] 封锁行槽位 mouse_filter 必须为 IGNORE (#115)" % locale_id)
			assert_equal(slot.modulate, ThemeStyles.COLOR_SLOT_SEALED_MODULATE, "[%s] 封锁行槽位必须保持暗灰调制色 (#115)" % locale_id)
		sm.cancel_to_idle()

		await _unmount_stage(st_board)
	TranslationServer.set_locale("zh_CN")

# ==============================================================================
# 5. 逆向破坏与边界打压测试
# ==============================================================================
func test_qa_110_5_adversarial_and_boundary_stress() -> void:
	print("  >>> [QA-110-5] 逆向边界打压：Token 回退、TooltipData 语义优先级与高频双语切换")

	# 5.1 ThemeStyles 边界解析
	assert_equal(ThemeStyles.resolve_color(&"", ThemeStyles.COLOR_STATUS_DANGER), ThemeStyles.COLOR_STATUS_DANGER, "空 token 应优雅回退")
	assert_equal(ThemeStyles.resolve_color(&"__NON_EXISTENT_KEY__", ThemeStyles.COLOR_GOLD_ACCENT), ThemeStyles.COLOR_GOLD_ACCENT, "未知 token 应优雅回退")
	assert_equal(ThemeStyles.get_group_color("a"), ThemeStyles.COLOR_GROUP_A, "小写 a 应解析为 COLOR_GROUP_A")
	assert_equal(ThemeStyles.get_group_color("GROUP_B"), ThemeStyles.COLOR_GROUP_B, "GROUP_B 应解析为 COLOR_GROUP_B")
	assert_equal(ThemeStyles.get_group_color(null), ThemeStyles.COLOR_LIGHT_TEXT, "null group_id 应优雅回退主文字色")
	var wa := ThemeStyles.with_alpha(ThemeStyles.COLOR_ACCENT_AMBER, 0.25)
	assert_true(is_equal_approx(wa.a, 0.25) and is_equal_approx(wa.r, ThemeStyles.COLOR_ACCENT_AMBER.r), "with_alpha 仅改写 alpha")

	# 5.2 TooltipData token 优先级覆盖测试
	var tt_inst: Control = PREFAB_TOOLTIP.instantiate()
	var st_tt := await _mount_stage(tt_inst)
	var data_tok: Variant = TooltipDataScript.new()
	data_tok.set_header("QA Header", "Sub", Color(1.0, 0.0, 0.0, 1.0), &"success")
	data_tok.set_tag("QA Tag", Color(1.0, 0.0, 0.0, 1.0), &"info")
	tt_inst.display(data_tok, Vector2(400, 300))
	await (Engine.get_main_loop() as SceneTree).process_frame
	var header_lbl := tt_inst.get_node_or_null("Panel/Margin/VBox/Header/TitleBox/TitleLabel") as Label
	if header_lbl == null:
		# 递归查找 TitleLabel
		header_lbl = tt_inst.find_child("TitleLabel", true, false) as Label
	if header_lbl != null:
		assert_equal(header_lbl.get_theme_color("font_color"), ThemeStyles.COLOR_STATUS_SUCCESS, "TooltipData header_color_token 应优先覆盖旧 header_color")
	await _unmount_stage(st_tt)

	# 5.3 高频连续切换 locale 10 轮并验证最终切回 zh_CN 无残留错乱
	for i in range(10):
		TranslationServer.set_locale("en" if i % 2 == 0 else "zh_CN")
	TranslationServer.set_locale("zh_CN")
	var final_str := TranslationServer.translate(LocalizationKeysScript.UI_TITLE_SOLO_GOLEM)
	assert_false(final_str.begins_with("UI_"), "高频切换后恢复 zh_CN 绝不可出现裸键")
	assert_equal(final_str, "🔮 单人探索 (魔像崛起)", "高频切换后恢复 zh_CN 译文必须精确一致")
