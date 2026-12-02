# 难度选择弹窗 (Difficulty Dialog)
# 遵循 PRD 4.4 与 Spec 2.6 规约，四档官方难度对比，突出 M1 新手模式，实时展示出征战备参数
class_name DifficultyDialog
extends Control

signal difficulty_selected(diff: StageRunConfig.Difficulty)
signal embark_confirmed(config: StageRunConfig)
signal cancelled()

const COLOR_PANEL_BG := ThemeStyles.COLOR_SURFACE_DEEP
const COLOR_PANEL_BORDER := ThemeStyles.COLOR_BORDER_MUTED
const COLOR_GOLD_ACCENT := ThemeStyles.COLOR_ACCENT_AMBER
const COLOR_CYAN_FOCUS := ThemeStyles.COLOR_STATUS_INFO
const COLOR_CRIMSON_ALERT := ThemeStyles.COLOR_STATUS_DANGER

const PREFAB_RUN_CONFIG = preload("res://scripts/core/models/StageRunConfig.gd")

var selected_difficulty: StageRunConfig.Difficulty = StageRunConfig.Difficulty.NOVICE
var stage_id: String = "STAGE_A"
var base_config: StageRunConfig = null

# 节点引用
var overlay_bg: ColorRect
var main_panel: Panel
var title_label: Label
var cards_hbox: HBoxContainer
var diff_cards: Dictionary = {} # Difficulty -> Button

# 详情检视区
var spec_panel: PanelContainer
var terrain_label: Label
var hearts_label: Label
var river_label: Label
var readiness_label: Label

# 底部按钮
var cancel_btn: Button
var embark_btn: Button
var _tween_group: TweenGroup = TweenGroup.new()

func _exit_tree() -> void:
	_tween_group.kill_all()

func _init() -> void:
	visible = false

func _ready() -> void:
	_build_ui_if_needed()
	_update_view()

func _ensure_nodes() -> void:
	_build_ui_if_needed()

func _build_ui_if_needed() -> void:
	if main_panel != null:
		return
		
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	
	# 半透明全屏蒙版
	overlay_bg = ColorRect.new()
	overlay_bg.anchor_right = 1.0
	overlay_bg.anchor_bottom = 1.0
	overlay_bg.color = ThemeStyles.COLOR_SURFACE_OVERLAY
	add_child(overlay_bg)
	
	# 居中对话框 (1260x720)
	main_panel = Panel.new()
	main_panel.custom_minimum_size = Vector2(1260, 720)
	main_panel.size = Vector2(1260, 720)
	main_panel.anchor_left = 0.5
	main_panel.anchor_top = 0.5
	main_panel.anchor_right = 0.5
	main_panel.anchor_bottom = 0.5
	main_panel.offset_left = -630
	main_panel.offset_top = -360
	main_panel.offset_right = 630
	main_panel.offset_bottom = 360
	
	var sb := ThemeStyles.make_flat_style(COLOR_PANEL_BG, COLOR_GOLD_ACCENT, ThemeStyles.RADIUS_XL, 2)
	sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL
	sb.shadow_size = 22
	main_panel.add_theme_stylebox_override("panel", sb)
	add_child(main_panel)
	
	var root_margin := MarginContainer.new()
	root_margin.anchor_right = 1.0
	root_margin.anchor_bottom = 1.0
	root_margin.add_theme_constant_override("margin_left", 36)
	root_margin.add_theme_constant_override("margin_top", 24)
	root_margin.add_theme_constant_override("margin_right", 36)
	root_margin.add_theme_constant_override("margin_bottom", 24)
	main_panel.add_child(root_margin)
	
	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 20)
	root_margin.add_child(root_vbox)
	
	# 顶部标题栏
	title_label = Label.new()
	title_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_TITLE)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_HEADING)
	title_label.add_theme_color_override("font_color", COLOR_GOLD_ACCENT)
	root_vbox.add_child(title_label)
	
	# 四大难度卡片并列
	cards_hbox = HBoxContainer.new()
	cards_hbox.add_theme_constant_override("separation", 18)
	cards_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_hbox.custom_minimum_size = Vector2(0, 200)
	root_vbox.add_child(cards_hbox)
	
	_create_diff_card(StageRunConfig.Difficulty.NOVICE, tr(LocalizationKeys.UI_STAGE_DIFF_NOVICE), tr(LocalizationKeys.UI_STAGE_DIFF_NOVICE_DESC), tr(LocalizationKeys.UI_STAGE_DIFF_NOVICE_TAG), ThemeStyles.COLOR_STATUS_SUCCESS)
	_create_diff_card(StageRunConfig.Difficulty.STANDARD, tr(LocalizationKeys.UI_STAGE_DIFF_STANDARD), tr(LocalizationKeys.UI_STAGE_DIFF_STANDARD_DESC), tr(LocalizationKeys.UI_STAGE_DIFF_STANDARD_TAG), ThemeStyles.COLOR_STATUS_INFO)
	_create_diff_card(StageRunConfig.Difficulty.VETERAN, tr(LocalizationKeys.UI_STAGE_DIFF_VETERAN), tr(LocalizationKeys.UI_STAGE_DIFF_VETERAN_DESC), tr(LocalizationKeys.UI_STAGE_DIFF_VETERAN_TAG), ThemeStyles.COLOR_ACCENT_AMBER)
	_create_diff_card(StageRunConfig.Difficulty.EXPERT, tr(LocalizationKeys.UI_STAGE_DIFF_EXPERT), tr(LocalizationKeys.UI_STAGE_DIFF_EXPERT_DESC), tr(LocalizationKeys.UI_STAGE_DIFF_EXPERT_TAG), ThemeStyles.COLOR_STATUS_DANGER)
	
	# 下方实效对照明细面板
	spec_panel = PanelContainer.new()
	spec_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spec_panel.add_theme_stylebox_override("panel", ThemeStyles.make_flat_style(ThemeStyles.COLOR_SURFACE_OBSIDIAN, COLOR_PANEL_BORDER, ThemeStyles.RADIUS_LG, 1))
	root_vbox.add_child(spec_panel)
	
	var spec_margin := MarginContainer.new()
	spec_margin.add_theme_constant_override("margin_left", 24)
	spec_margin.add_theme_constant_override("margin_top", 16)
	spec_margin.add_theme_constant_override("margin_right", 24)
	spec_margin.add_theme_constant_override("margin_bottom", 16)
	spec_panel.add_child(spec_margin)
	
	var spec_vbox := VBoxContainer.new()
	spec_vbox.add_theme_constant_override("separation", 10)
	spec_margin.add_child(spec_vbox)
	
	var spec_header := Label.new()
	spec_header.text = tr(LocalizationKeys.UI_STAGE_DIFF_SPEC_HEADER)
	spec_header.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_SUBTITLE)
	spec_header.add_theme_color_override("font_color", COLOR_CYAN_FOCUS)
	spec_vbox.add_child(spec_header)
	
	terrain_label = Label.new()
	terrain_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	spec_vbox.add_child(terrain_label)
	
	hearts_label = Label.new()
	hearts_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	spec_vbox.add_child(hearts_label)
	
	river_label = Label.new()
	river_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	spec_vbox.add_child(river_label)
	
	readiness_label = Label.new()
	readiness_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	readiness_label.add_theme_color_override("font_color", COLOR_GOLD_ACCENT)
	spec_vbox.add_child(readiness_label)
	
	# 底部按钮栏
	var bottom_bar := HBoxContainer.new()
	bottom_bar.add_theme_constant_override("separation", 32)
	bottom_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(bottom_bar)
	
	cancel_btn = Button.new()
	cancel_btn.text = tr(LocalizationKeys.UI_STAGE_DIFF_BACK)
	cancel_btn.custom_minimum_size = Vector2(200, 52)
	ThemeStyles.apply_button_theme(cancel_btn)
	cancel_btn.pressed.connect(close_dialog)
	bottom_bar.add_child(cancel_btn)
	
	embark_btn = Button.new()
	embark_btn.text = tr(LocalizationKeys.UI_STAGE_DIFF_CONFIRM)
	embark_btn.custom_minimum_size = Vector2(300, 56)
	ThemeStyles.apply_button_theme(embark_btn)
	embark_btn.add_theme_color_override("font_color", COLOR_GOLD_ACCENT)
	embark_btn.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_TITLE)
	embark_btn.pressed.connect(_on_embark_pressed)
	bottom_bar.add_child(embark_btn)

func _create_diff_card(
	diff: StageRunConfig.Difficulty,
	title_text: String,
	sub_text: String,
	tag_text: String,
	accent_color: Color
) -> void:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(260, 180)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeStyles.apply_button_theme(btn)
	
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	btn.add_child(margin)
	
	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 8)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(vbox)
	
	var t_lbl := Label.new()
	t_lbl.text = title_text
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_TITLE)
	t_lbl.add_theme_color_override("font_color", accent_color)
	vbox.add_child(t_lbl)
	
	var s_lbl := Label.new()
	s_lbl.text = sub_text
	s_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
	s_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)
	vbox.add_child(s_lbl)
	
	var tag_lbl := Label.new()
	tag_lbl.text = "【%s】" % tag_text
	tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
	tag_lbl.add_theme_color_override("font_color", accent_color)
	vbox.add_child(tag_lbl)
	
	btn.pressed.connect(func(): select_difficulty(diff))
	cards_hbox.add_child(btn)
	diff_cards[diff] = btn

func open_for_stage(p_stage_id: String, p_base_config: StageRunConfig = null) -> void:
	stage_id = p_stage_id
	base_config = p_base_config
	_build_ui_if_needed()
	select_difficulty(StageRunConfig.Difficulty.NOVICE)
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
	cancelled.emit()

func select_difficulty(diff: StageRunConfig.Difficulty) -> void:
	selected_difficulty = diff
	_update_view()
	difficulty_selected.emit(diff)

func _update_view() -> void:
	if terrain_label == null:
		return
		
	# 更新卡片高亮选中态
	for diff_key in diff_cards.keys():
		var btn: Button = diff_cards[diff_key]
		var is_sel = (diff_key == selected_difficulty)
		var sb := ThemeStyles.make_flat_style(
			ThemeStyles.COLOR_BTN_BG_HOVER if is_sel else ThemeStyles.COLOR_BTN_BG,
			COLOR_GOLD_ACCENT if is_sel else COLOR_PANEL_BORDER,
			ThemeStyles.RADIUS_LG,
			3 if is_sel else 1
		)
		if is_sel:
			sb.shadow_color = ThemeStyles.COLOR_BTN_HOVER_SHADOW
			sb.shadow_size = 12
		else:
			sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL
			sb.shadow_size = 4
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		
	# 详情明细更新
	match selected_difficulty:
		StageRunConfig.Difficulty.NOVICE:
			terrain_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_NOVICE_TERRAIN)
			hearts_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_NOVICE_HEARTS)
			river_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_NOVICE_RIVER)
			river_label.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)
		StageRunConfig.Difficulty.STANDARD:
			terrain_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_STANDARD_TERRAIN)
			hearts_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_STANDARD_HEARTS)
			river_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_STANDARD_RIVER)
			river_label.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)
		StageRunConfig.Difficulty.VETERAN:
			terrain_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_VETERAN_TERRAIN)
			hearts_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_VETERAN_HEARTS)
			river_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_VETERAN_RIVER)
			river_label.add_theme_color_override("font_color", COLOR_GOLD_ACCENT)
		StageRunConfig.Difficulty.EXPERT:
			terrain_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_EXPERT_TERRAIN)
			hearts_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_EXPERT_HEARTS)
			river_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_EXPERT_RIVER)
			river_label.add_theme_color_override("font_color", COLOR_CRIMSON_ALERT)
			
	# 出征战备统计
	var p_count = 3
	var mode_name: String = tr(LocalizationKeys.UI_STAGE_DIFF_MODE_SOLO)
	var jewels = 6
	var deck_sz = 5
	if base_config != null:
		p_count = base_config.player_count
		if base_config.game_mode == StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY:
			mode_name = tr(LocalizationKeys.UI_STAGE_DIFF_MODE_MULTI_FMT) % p_count
			jewels = 8 if (p_count == 2 or p_count == 4) else 6
			deck_sz = 7 if p_count == 2 else 5
	readiness_label.text = tr(LocalizationKeys.UI_STAGE_DIFF_READINESS_FMT) % [
		mode_name,
		2 if (selected_difficulty >= StageRunConfig.Difficulty.VETERAN) else 3,
		jewels,
		deck_sz
	]

func _on_embark_pressed() -> void:
	# 组装完整的 StageRunConfig
	var final_cfg: StageRunConfig
	if base_config != null and base_config.game_mode == StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY:
		final_cfg = StageRunConfig.create_multiplayer(base_config.player_count, stage_id, selected_difficulty)
	else:
		final_cfg = StageRunConfig.create_solo_golems(stage_id, selected_difficulty)
		
	# 防抖处理
	embark_btn.disabled = true
	var tw := _tween_group.create_tween(self, &"debounce", true, true)
	if tw != null:
		tw.tween_interval(0.5)
		tw.tween_callback(func(): if is_instance_valid(embark_btn): embark_btn.disabled = false)
	else:
		embark_btn.disabled = false
	
	close_dialog()
	embark_confirmed.emit(final_cfg)
