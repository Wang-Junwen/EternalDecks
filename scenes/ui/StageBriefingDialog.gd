# 一体化战备与出征指挥台 (Stage Briefing & Embarkation Console)
# 遵循 PRD-079 重构规约，集战役情报与难度选择于一体，提供单链路直通出征出口
class_name StageBriefingDialog
extends Control

signal embark_requested(config: StageRunConfig)
signal closed()

const COLOR_PANEL_BG := ThemeStyles.COLOR_SURFACE_DEEP
const COLOR_PANEL_BORDER := ThemeStyles.COLOR_BORDER_MUTED
const COLOR_GOLD_ACCENT := ThemeStyles.COLOR_ACCENT_AMBER
const COLOR_CYAN_FOCUS := ThemeStyles.COLOR_STATUS_INFO
const COLOR_MUTED_TEXT := ThemeStyles.COLOR_TEXT_SECONDARY

const COLOR_DIFF_NOVICE := ThemeStyles.COLOR_STATUS_SUCCESS   # 翠绿
const COLOR_DIFF_STANDARD := ThemeStyles.COLOR_STATUS_INFO    # 天蓝
const COLOR_DIFF_VETERAN := ThemeStyles.COLOR_ACCENT_AMBER    # 流金
const COLOR_DIFF_EXPERT := ThemeStyles.COLOR_STATUS_DANGER    # 赤红

@export var current_stage_id: String = "STAGE_A"
@export var selected_difficulty: StageRunConfig.Difficulty = StageRunConfig.Difficulty.NOVICE

var base_config: StageRunConfig = null
var is_debounced: bool = false

# UI 核心控件引用
@onready var overlay_rect: ColorRect = $Overlay if has_node("Overlay") else null
@onready var main_panel: Panel = $MainPanel if has_node("MainPanel") else null
@onready var stage_title_label: Label = $MainPanel/Margin/VBox/HeaderBar/StageTitleLabel if has_node("MainPanel/Margin/VBox/HeaderBar/StageTitleLabel") else null
@onready var close_btn: Button = $MainPanel/Margin/VBox/HeaderBar/CloseButton if has_node("MainPanel/Margin/VBox/HeaderBar/CloseButton") else null

# 左侧情报区引用
@onready var bg_lore_label: Label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/BgLoreLabel") as Label
@onready var objective_label: Label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/ObjectiveLabel") as Label
@onready var ways_to_star_panel: PanelContainer = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/WaysToStarPanel") as PanelContainer
@onready var eternals_label: Label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/EternalsLabel") as Label
@onready var mechanics_label: Label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/MechanicsLabel") as Label

# 右侧难度与参数引用
@onready var diff_cards_container: VBoxContainer = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Right_DiffPanel/Margin/VBox/DiffCardsVBox") as VBoxContainer
@onready var readiness_summary_label: Label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Right_DiffPanel/Margin/VBox/ReadinessSummaryLabel") as Label

# 底部按钮引用
@onready var return_btn: Button = get_node_or_null("MainPanel/Margin/VBox/BottomBar/ReturnButton") as Button
@onready var embark_btn: Button = get_node_or_null("MainPanel/Margin/VBox/BottomBar/EmbarkButton") as Button

var diff_buttons: Dictionary = {} # Difficulty -> Button
var _tween_group: TweenGroup = TweenGroup.new()

func _exit_tree() -> void:
	_tween_group.kill_all()

func _ready() -> void:
	_ensure_components()
	visible = false
	if close_btn and not close_btn.pressed.is_connected(close_dialog):
		close_btn.pressed.connect(close_dialog)
	if return_btn and not return_btn.pressed.is_connected(close_dialog):
		return_btn.pressed.connect(close_dialog)
	if embark_btn and not embark_btn.pressed.is_connected(_on_embark_button_pressed):
		embark_btn.pressed.connect(_on_embark_button_pressed)

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_dialog()
		get_viewport().set_input_as_handled()

func _ensure_components() -> void:
	if main_panel == null and has_node("MainPanel"):
		main_panel = $MainPanel
	if stage_title_label == null and has_node("MainPanel/Margin/VBox/HeaderBar/StageTitleLabel"):
		stage_title_label = $MainPanel/Margin/VBox/HeaderBar/StageTitleLabel
	if close_btn == null and has_node("MainPanel/Margin/VBox/HeaderBar/CloseButton"):
		close_btn = $MainPanel/Margin/VBox/HeaderBar/CloseButton
	if bg_lore_label == null:
		bg_lore_label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/BgLoreLabel") as Label
	if objective_label == null:
		objective_label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/ObjectiveLabel") as Label
	if ways_to_star_panel == null:
		ways_to_star_panel = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/WaysToStarPanel") as PanelContainer
	if eternals_label == null:
		eternals_label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/EternalsLabel") as Label
	if mechanics_label == null:
		mechanics_label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/MechanicsLabel") as Label
	if diff_cards_container == null:
		diff_cards_container = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Right_DiffPanel/Margin/VBox/DiffCardsVBox") as VBoxContainer
	if readiness_summary_label == null:
		readiness_summary_label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Right_DiffPanel/Margin/VBox/ReadinessSummaryLabel") as Label
	if return_btn == null:
		return_btn = get_node_or_null("MainPanel/Margin/VBox/BottomBar/ReturnButton") as Button
	if embark_btn == null:
		embark_btn = get_node_or_null("MainPanel/Margin/VBox/BottomBar/EmbarkButton") as Button

	_bind_diff_buttons()

func _bind_diff_buttons() -> void:
	if diff_cards_container == null:
		return
	var diff_map := {
		StageRunConfig.Difficulty.NOVICE: "NoviceCard",
		StageRunConfig.Difficulty.STANDARD: "StandardCard",
		StageRunConfig.Difficulty.VETERAN: "VeteranCard",
		StageRunConfig.Difficulty.EXPERT: "ExpertCard"
	}
	for d in diff_map.keys():
		var node_name: String = diff_map[d]
		var btn = diff_cards_container.get_node_or_null(node_name) as Button
		if btn:
			diff_buttons[d] = btn
			if not btn.pressed.is_connected(func(): select_difficulty(d)):
				btn.pressed.connect(func(): select_difficulty(d))

## 打开指定关卡的战备指挥台
func open_for_stage(stage_id: String, p_base_config: StageRunConfig = null) -> void:
	_ensure_components()
	current_stage_id = stage_id
	if p_base_config != null:
		base_config = p_base_config
		selected_difficulty = p_base_config.difficulty
	else:
		selected_difficulty = StageRunConfig.Difficulty.NOVICE
	
	is_debounced = false
	if embark_btn:
		embark_btn.disabled = false
		
	_populate_stage_intel(current_stage_id)
	select_difficulty(selected_difficulty)
	
	# 平滑渐入动效
	visible = true
	if _tween_group.is_reduce_motion() or not is_inside_tree():
		modulate.a = 1.0
	else:
		modulate.a = 0.0
		var tw := _tween_group.create_tween(self, &"fade")
		if tw != null:
			tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(self, "modulate:a", 1.0, 0.18)

## 填充 Stage A~F 真实官方母本数据
func _populate_stage_intel(stage_id: String) -> void:
	var stage_def: StageDefinition = StageDatabase.get_stage(stage_id)
	var info: Dictionary = stage_def.to_briefing_dict() if stage_def != null else {
		"title": stage_id,
		"lore": tr(LocalizationKeys.UI_STAGE_BRIEFING_FALLBACK_LORE),
		"objective": tr(LocalizationKeys.UI_STAGE_BRIEFING_FALLBACK_OBJ),
		"eternals": tr(LocalizationKeys.UI_STAGE_BRIEFING_FALLBACK_ETERNALS),
		"mechanics": tr(LocalizationKeys.UI_STAGE_BRIEFING_FALLBACK_MECH)
	}
	
	if stage_title_label:
		stage_title_label.text = tr(LocalizationKeys.UI_STAGE_BRIEFING_TITLE_FMT) % [stage_id, info.get("title", "")]
	if bg_lore_label:
		bg_lore_label.text = tr(LocalizationKeys.UI_STAGE_BRIEFING_LORE_FMT) % info.get("lore", "")
	if objective_label:
		objective_label.text = tr(LocalizationKeys.UI_STAGE_BRIEFING_OBJ_FMT) % info.get("objective", "")
	
	# Stage A 特有：6 大夺星途径精炼清单展示
	if ways_to_star_panel:
		ways_to_star_panel.visible = (stage_id == "STAGE_A")
		
	if eternals_label:
		eternals_label.text = tr(LocalizationKeys.UI_STAGE_BRIEFING_ETERNALS_FMT) % info.get("eternals", "")
	if mechanics_label:
		mechanics_label.text = tr(LocalizationKeys.UI_STAGE_BRIEFING_MECHANICS_FMT) % info.get("mechanics", "")

## 选中指定难度并动态更新战备参数摘要
func select_difficulty(diff: StageRunConfig.Difficulty) -> void:
	selected_difficulty = diff
	
	# 更新各难度卡片的激活高亮态
	for d in diff_buttons.keys():
		var btn: Button = diff_buttons[d]
		if btn:
			_update_diff_card_style(btn, d == selected_difficulty, d)
			
	# 更新出征战备参数动态摘要
	_update_readiness_summary()

func _update_diff_card_style(btn: Button, is_selected: bool, diff: StageRunConfig.Difficulty) -> void:
	var accent_color: Color = _get_difficulty_color(diff)
	var sb := ThemeStyles.make_flat_style(
		ThemeStyles.COLOR_BTN_BG_HOVER if is_selected else ThemeStyles.COLOR_BTN_BG,
		accent_color if is_selected else ThemeStyles.COLOR_BORDER_SUBTLE,
		ThemeStyles.RADIUS_LG,
		2 if is_selected else 1
	)
	if is_selected:
		sb.shadow_color = Color(accent_color, 0.35)
		sb.shadow_size = 8
	else:
		sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL
		sb.shadow_size = 3
		
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)

func _get_difficulty_color(diff: StageRunConfig.Difficulty) -> Color:
	match diff:
		StageRunConfig.Difficulty.NOVICE: return COLOR_DIFF_NOVICE
		StageRunConfig.Difficulty.STANDARD: return COLOR_DIFF_STANDARD
		StageRunConfig.Difficulty.VETERAN: return COLOR_DIFF_VETERAN
		StageRunConfig.Difficulty.EXPERT: return COLOR_DIFF_EXPERT
		_: return COLOR_DIFF_NOVICE

## 动态生成战备参数摘要
func _update_readiness_summary() -> void:
	if readiness_summary_label == null:
		return
		
	var test_cfg := StageRunConfig.new()
	if base_config != null:
		test_cfg.game_mode = base_config.game_mode
		test_cfg.player_count = base_config.player_count
	else:
		test_cfg.game_mode = StageRunConfig.GameMode.SOLO_GOLEMS
		test_cfg.player_count = 3
		
	test_cfg.difficulty = selected_difficulty
	test_cfg.recalculate_parameters()
	
	var mode_str := tr(LocalizationKeys.UI_STAGE_MODE_SOLO_TAG) if test_cfg.game_mode == StageRunConfig.GameMode.SOLO_GOLEMS else (tr(LocalizationKeys.UI_STAGE_MODE_MULTI_FMT) % test_cfg.player_count)
	var r_str := tr(LocalizationKeys.UI_STAGE_BRIEFING_R_FULL) if test_cfg.has_r_cards_pool else tr(LocalizationKeys.UI_STAGE_BRIEFING_R_NONE)
	var terrain_str := tr(LocalizationKeys.UI_STAGE_BRIEFING_TERRAIN_STATIC)
	if test_cfg.dynamic_terrain_middle and test_cfg.dynamic_terrain_bottom:
		terrain_str = tr(LocalizationKeys.UI_STAGE_BRIEFING_TERRAIN_DUAL_DYN)
	elif test_cfg.dynamic_terrain_bottom:
		terrain_str = tr(LocalizationKeys.UI_STAGE_BRIEFING_TERRAIN_BOT_DYN)
		
	readiness_summary_label.text = tr(LocalizationKeys.UI_STAGE_BRIEFING_SUMMARY_FMT) % [
		mode_str,
		test_cfg.initial_hearts,
		test_cfg.max_hearts,
		test_cfg.total_jewels_in_bank,
		r_str,
		terrain_str
	]

## 确认立即出征 (防抖 0.5s 锁定)
func _on_embark_button_pressed() -> void:
	if is_debounced:
		return
	is_debounced = true
	
	if embark_btn:
		embark_btn.disabled = true
		
	var final_config: StageRunConfig = null
	if base_config != null:
		final_config = base_config
	else:
		final_config = StageRunConfig.create_solo_golems(current_stage_id, selected_difficulty)
		
	final_config.stage_id = current_stage_id
	final_config.apply_difficulty(selected_difficulty)
	
	embark_requested.emit(final_config)
	
	# 平滑淡出后关闭
	if _tween_group.is_reduce_motion() or not is_inside_tree():
		visible = false
		closed.emit()
		return
	var tw := _tween_group.create_tween(self, &"fade")
	if tw == null:
		visible = false
		closed.emit()
		return
	tw.tween_property(self, "modulate:a", 0.0, 0.15)
	tw.tween_callback(func():
		visible = false
		closed.emit()
	)

func close_dialog() -> void:
	if _tween_group.is_reduce_motion() or not is_inside_tree():
		visible = false
		closed.emit()
		return
	var tw := _tween_group.create_tween(self, &"fade")
	if tw == null:
		visible = false
		closed.emit()
		return
	tw.tween_property(self, "modulate:a", 0.0, 0.15)
	tw.tween_callback(func():
		visible = false
		closed.emit()
	)
