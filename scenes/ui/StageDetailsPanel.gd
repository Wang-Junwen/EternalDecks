# 关卡战备详情检视浮层 (Stage Details Panel)
# 遵循 PRD 4.3 规约，呈现登场永恒者阵容、核心目标、战场机制与出征难度跳转
class_name StageDetailsPanel
extends Control

signal difficulty_requested(stage_id: String)
signal closed()

const COLOR_PANEL_BG := ThemeStyles.COLOR_SURFACE_DEEP
const COLOR_PANEL_BORDER := ThemeStyles.COLOR_BORDER_MUTED
const COLOR_GOLD_ACCENT := ThemeStyles.COLOR_ACCENT_AMBER
const COLOR_CYAN_FOCUS := ThemeStyles.COLOR_STATUS_INFO
const COLOR_CRIMSON_ALERT := ThemeStyles.COLOR_STATUS_DANGER

@export var stage_id: String = "STAGE_A"

var overlay_bg: ColorRect
var main_panel: Panel
var title_label: Label
var close_btn: Button

# 左侧永恒者神像区域
var eternals_vbox: VBoxContainer
var row0_label: Label
var row1_label: Label
var row2_label: Label

# 右侧关卡机制与目标
var objective_label: Label
var mechanics_label: Label
var alert_label: Label

# 底部按钮
var back_btn: Button
var select_diff_btn: Button
var _tween_group: TweenGroup = TweenGroup.new()

func _exit_tree() -> void:
	_tween_group.kill_all()

func _init() -> void:
	visible = false

func _ready() -> void:
	_build_ui_if_needed()
	_update_content()

func _ensure_nodes() -> void:
	_build_ui_if_needed()

func _build_ui_if_needed() -> void:
	if main_panel != null:
		return

	# 全屏半透明遮罩
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_STOP

	overlay_bg = ColorRect.new()
	overlay_bg.anchor_right = 1.0
	overlay_bg.anchor_bottom = 1.0
	overlay_bg.color = ThemeStyles.COLOR_SURFACE_OVERLAY
	add_child(overlay_bg)

	# 中央主面板 (1200x720)
	main_panel = Panel.new()
	main_panel.custom_minimum_size = Vector2(1200, 720)
	main_panel.size = Vector2(1200, 720)
	main_panel.anchor_left = 0.5
	main_panel.anchor_top = 0.5
	main_panel.anchor_right = 0.5
	main_panel.anchor_bottom = 0.5
	main_panel.offset_left = -600
	main_panel.offset_top = -360
	main_panel.offset_right = 600
	main_panel.offset_bottom = 360

	var sb := ThemeStyles.make_flat_style(COLOR_PANEL_BG, COLOR_GOLD_ACCENT, ThemeStyles.RADIUS_XL, 2)
	sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL
	sb.shadow_size = 20
	main_panel.add_theme_stylebox_override("panel", sb)
	add_child(main_panel)

	var root_margin := MarginContainer.new()
	root_margin.anchor_right = 1.0
	root_margin.anchor_bottom = 1.0
	root_margin.add_theme_constant_override("margin_left", 32)
	root_margin.add_theme_constant_override("margin_top", 24)
	root_margin.add_theme_constant_override("margin_right", 32)
	root_margin.add_theme_constant_override("margin_bottom", 24)
	main_panel.add_child(root_margin)

	var content_vbox := VBoxContainer.new()
	content_vbox.add_theme_constant_override("separation", 18)
	root_margin.add_child(content_vbox)

	# 顶部标题栏
	var top_bar := HBoxContainer.new()
	content_vbox.add_child(top_bar)

	title_label = Label.new()
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_HEADING)
	title_label.add_theme_color_override("font_color", COLOR_GOLD_ACCENT)
	title_label.text = ""
	top_bar.add_child(title_label)

	close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.custom_minimum_size = Vector2(40, 36)
	ThemeStyles.apply_button_theme(close_btn)
	close_btn.pressed.connect(close_dialog)
	top_bar.add_child(close_btn)

	# 主体左右分栏
	var body_hbox := HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override("separation", 28)
	content_vbox.add_child(body_hbox)

	# 左侧：永恒者神像阵容
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.1
	left_panel.add_theme_stylebox_override("panel", ThemeStyles.make_flat_style(ThemeStyles.COLOR_SURFACE_OBSIDIAN, COLOR_PANEL_BORDER, ThemeStyles.RADIUS_LG, 1))
	body_hbox.add_child(left_panel)

	var left_margin := MarginContainer.new()
	left_margin.add_theme_constant_override("margin_left", 20)
	left_margin.add_theme_constant_override("margin_top", 16)
	left_margin.add_theme_constant_override("margin_right", 20)
	left_margin.add_theme_constant_override("margin_bottom", 16)
	left_panel.add_child(left_margin)

	eternals_vbox = VBoxContainer.new()
	eternals_vbox.add_theme_constant_override("separation", 14)
	left_margin.add_child(eternals_vbox)

	var eternals_title := Label.new()
	eternals_title.text = tr(LocalizationKeys.UI_STAGE_DETAILS_ETERNALS_HEADER)
	eternals_title.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_TITLE)
	eternals_title.add_theme_color_override("font_color", COLOR_CYAN_FOCUS)
	eternals_vbox.add_child(eternals_title)

	row0_label = Label.new()
	row0_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row0_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	row0_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_ROW0_A)
	eternals_vbox.add_child(row0_label)

	row1_label = Label.new()
	row1_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row1_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	row1_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_ROW1_A)
	eternals_vbox.add_child(row1_label)

	row2_label = Label.new()
	row2_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row2_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	row2_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_ROW2_A)
	eternals_vbox.add_child(row2_label)

	var eternal_tip := Label.new()
	eternal_tip.text = tr(LocalizationKeys.UI_STAGE_DETAILS_ETERNAL_TIP)
	eternal_tip.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
	eternal_tip.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
	eternals_vbox.add_child(eternal_tip)

	# 右侧：关卡核心机制与目标
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 1.1
	right_panel.add_theme_stylebox_override("panel", ThemeStyles.make_flat_style(ThemeStyles.COLOR_SURFACE_OBSIDIAN, COLOR_PANEL_BORDER, ThemeStyles.RADIUS_LG, 1))
	body_hbox.add_child(right_panel)

	var right_margin := MarginContainer.new()
	right_margin.add_theme_constant_override("margin_left", 20)
	right_margin.add_theme_constant_override("margin_top", 16)
	right_margin.add_theme_constant_override("margin_right", 20)
	right_margin.add_theme_constant_override("margin_bottom", 16)
	right_panel.add_child(right_margin)

	var right_vbox := VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 14)
	right_margin.add_child(right_vbox)

	var right_title := Label.new()
	right_title.text = tr(LocalizationKeys.UI_STAGE_DETAILS_RIGHT_TITLE)
	right_title.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_TITLE)
	right_title.add_theme_color_override("font_color", COLOR_GOLD_ACCENT)
	right_vbox.add_child(right_title)

	objective_label = Label.new()
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	objective_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_OBJ_A)
	right_vbox.add_child(objective_label)

	mechanics_label = Label.new()
	mechanics_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mechanics_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	mechanics_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_MECH_A)
	right_vbox.add_child(mechanics_label)

	alert_label = Label.new()
	alert_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	alert_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
	alert_label.add_theme_color_override("font_color", COLOR_CRIMSON_ALERT)
	alert_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_ALERT)
	right_vbox.add_child(alert_label)

	# 底部按钮栏
	var bottom_bar := HBoxContainer.new()
	bottom_bar.add_theme_constant_override("separation", 24)
	bottom_bar.alignment = BoxContainer.ALIGNMENT_END
	content_vbox.add_child(bottom_bar)

	back_btn = Button.new()
	back_btn.text = tr(LocalizationKeys.UI_STAGE_DETAILS_BACK_BTN)
	back_btn.custom_minimum_size = Vector2(180, 52)
	ThemeStyles.apply_button_theme(back_btn)
	back_btn.pressed.connect(close_dialog)
	bottom_bar.add_child(back_btn)

	select_diff_btn = Button.new()
	select_diff_btn.text = tr(LocalizationKeys.UI_STAGE_DETAILS_SELECT_DIFF_BTN)
	select_diff_btn.custom_minimum_size = Vector2(260, 52)
	ThemeStyles.apply_button_theme(select_diff_btn)
	select_diff_btn.add_theme_color_override("font_color", COLOR_GOLD_ACCENT)
	select_diff_btn.pressed.connect(_on_select_diff_pressed)
	bottom_bar.add_child(select_diff_btn)

func open_for_stage(p_stage_id: String) -> void:
	stage_id = p_stage_id
	_build_ui_if_needed()
	_update_content()
	visible = true
	if _tween_group.is_reduce_motion() or not is_inside_tree():
		modulate.a = 1.0
	else:
		modulate.a = 0.0
		var tw := _tween_group.create_tween(self, &"fade")
		if tw != null:
			tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(self, "modulate:a", 1.0, 0.16)

func close_dialog() -> void:
	visible = false
	closed.emit()

func _update_content() -> void:
	if title_label == null:
		return
	var meta: Dictionary = CampaignProgress.get_stage_metadata(stage_id)
	var title_str = meta.get("title", stage_id)
	title_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_TITLE_FMT) % [stage_id, title_str]

	if stage_id == "STAGE_A":
		row0_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_ROW0_A)
		row1_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_ROW1_A)
		row2_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_ROW2_A)
		objective_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_OBJ_A)
		mechanics_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_MECH_A)
	else:
		var desc = meta.get("description", tr(LocalizationKeys.UI_STAGE_DETAILS_DEFAULT_DESC))
		var target_str: String = (tr(LocalizationKeys.UI_STAGE_TARGET_STARS_FMT) % meta.get("target_stars", 4)) if stage_id == "STAGE_A" else tr(LocalizationKeys.UI_STAGE_TARGET_KEYS)
		objective_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_OBJ_OTHER_FMT) % [target_str, desc]
		mechanics_label.text = tr(LocalizationKeys.UI_STAGE_DETAILS_MECH_OTHER)

func _on_select_diff_pressed() -> void:
	difficulty_requested.emit(stage_id)
