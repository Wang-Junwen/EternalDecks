# 游戏胜负结算对话框 (GameOverDialog)
# 遵循 SPEC_Task_78_Settlement_UI_Wording 规范定本
# 具备模式自适应表彰引擎、母本关卡目标闭环、失败精准归因、四维战绩矩阵与快捷关卡跃迁
class_name GameOverDialog
extends Control

signal restart_requested()
signal stage_select_requested()
signal next_stage_requested(next_stage_id: String)

@onready var backdrop: ColorRect = $DimBackdrop
@onready var panel: Panel = $CenterContainer/Panel
@onready var title_label: Label = $CenterContainer/Panel/Margin/VBox/TitleLabel
@onready var banner_label: Label = $CenterContainer/Panel/Margin/VBox/BannerLabel
@onready var desc_label: Label = $CenterContainer/Panel/Margin/VBox/AchievementPanel/DescLabel
@onready var stats_label: Label = $CenterContainer/Panel/Margin/VBox/StatsLabel
@onready var unlock_notice_label: Label = $CenterContainer/Panel/Margin/VBox/UnlockNoticeLabel
@onready var restart_btn: Button = $CenterContainer/Panel/Margin/VBox/ButtonHBox/RestartBtn
@onready var stage_select_btn: Button = $CenterContainer/Panel/Margin/VBox/ButtonHBox/StageSelectBtn
@onready var next_stage_btn: Button = $CenterContainer/Panel/Margin/VBox/ButtonHBox/NextStageBtn

# 四列战绩矩阵标签
@onready var matrix_target_val: Label = get_node_or_null("CenterContainer/Panel/Margin/VBox/StatsMatrix/TargetBox/ValLabel") as Label
@onready var matrix_turns_val: Label = get_node_or_null("CenterContainer/Panel/Margin/VBox/StatsMatrix/TurnsBox/ValLabel") as Label
@onready var matrix_diff_val: Label = get_node_or_null("CenterContainer/Panel/Margin/VBox/StatsMatrix/DiffBox/ValLabel") as Label
@onready var matrix_rank_val: Label = get_node_or_null("CenterContainer/Panel/Margin/VBox/StatsMatrix/RankBox/ValLabel") as Label
@onready var stats_matrix: Control = get_node_or_null("CenterContainer/Panel/Margin/VBox/StatsMatrix") as Control

var current_context: SettlementContext = null
var current_next_stage_id: String = ""
var _tween_group: TweenGroup = TweenGroup.new()

func _exit_tree() -> void:
	_tween_group.kill_all()

func _init() -> void:
	visible = false

func _ensure_nodes() -> void:
	if backdrop == null:
		backdrop = get_node_or_null("DimBackdrop") as ColorRect
	if panel == null:
		panel = get_node_or_null("CenterContainer/Panel") as Panel
	if title_label == null:
		title_label = get_node_or_null("CenterContainer/Panel/Margin/VBox/TitleLabel") as Label
	if banner_label == null:
		banner_label = get_node_or_null("CenterContainer/Panel/Margin/VBox/BannerLabel") as Label
	if desc_label == null:
		desc_label = get_node_or_null("CenterContainer/Panel/Margin/VBox/AchievementPanel/DescLabel") as Label
		if desc_label == null:
			desc_label = get_node_or_null("CenterContainer/Panel/Margin/VBox/DescLabel") as Label
	if stats_label == null:
		stats_label = get_node_or_null("CenterContainer/Panel/Margin/VBox/StatsLabel") as Label
	if unlock_notice_label == null:
		unlock_notice_label = get_node_or_null("CenterContainer/Panel/Margin/VBox/UnlockNoticeLabel") as Label
	if restart_btn == null:
		restart_btn = get_node_or_null("CenterContainer/Panel/Margin/VBox/ButtonHBox/RestartBtn") as Button
	if stage_select_btn == null:
		stage_select_btn = get_node_or_null("CenterContainer/Panel/Margin/VBox/ButtonHBox/StageSelectBtn") as Button
	if next_stage_btn == null:
		next_stage_btn = get_node_or_null("CenterContainer/Panel/Margin/VBox/ButtonHBox/NextStageBtn") as Button
		
	if stats_matrix == null:
		stats_matrix = get_node_or_null("CenterContainer/Panel/Margin/VBox/StatsMatrix") as Control
	if matrix_target_val == null:
		matrix_target_val = get_node_or_null("CenterContainer/Panel/Margin/VBox/StatsMatrix/TargetBox/ValLabel") as Label
	if matrix_turns_val == null:
		matrix_turns_val = get_node_or_null("CenterContainer/Panel/Margin/VBox/StatsMatrix/TurnsBox/ValLabel") as Label
	if matrix_diff_val == null:
		matrix_diff_val = get_node_or_null("CenterContainer/Panel/Margin/VBox/StatsMatrix/DiffBox/ValLabel") as Label
	if matrix_rank_val == null:
		matrix_rank_val = get_node_or_null("CenterContainer/Panel/Margin/VBox/StatsMatrix/RankBox/ValLabel") as Label

	# 确保按钮信号坚固连接
	if restart_btn and not restart_btn.pressed.is_connected(_on_restart_pressed):
		ThemeStyles.apply_button_theme(restart_btn)
		restart_btn.pressed.connect(_on_restart_pressed)
	if stage_select_btn and not stage_select_btn.pressed.is_connected(_on_stage_select_pressed):
		ThemeStyles.apply_button_theme(stage_select_btn)
		stage_select_btn.pressed.connect(_on_stage_select_pressed)
	if next_stage_btn and not next_stage_btn.pressed.is_connected(_on_next_stage_pressed):
		next_stage_btn.pressed.connect(_on_next_stage_pressed)

func _ready() -> void:
	_ensure_nodes()
	visible = false

func _on_restart_pressed() -> void:
	restart_requested.emit()

func _on_stage_select_pressed() -> void:
	stage_select_requested.emit()

func _on_next_stage_pressed() -> void:
	if current_next_stage_id != "":
		next_stage_requested.emit(current_next_stage_id)

# ------------------------------------------------------------------------------
# 核心接口 1: 结构化胜利结算展示 (show_victory_context)
# ------------------------------------------------------------------------------
func show_victory_context(ctx: SettlementContext) -> void:
	_ensure_nodes()
	current_context = ctx
	current_next_stage_id = ctx.next_stage_id
	visible = true

	# 1. 顶部标牌
	if title_label:
		title_label.text = tr(LocalizationKeys.UI_DIALOG_VICTORY_TITLE)
		title_label.add_theme_color_override("font_color", ThemeStyles.COLOR_ACCENT_AMBER) # 尊贵金
	if banner_label:
		banner_label.text = tr(LocalizationKeys.UI_DIALOG_VICTORY_BANNER_FMT) % [ctx.stage_title, ctx.stage_code]
		banner_label.add_theme_color_override("font_color", ThemeStyles.COLOR_STATUS_SUCCESS) # 翡翠绿

	# 2. 核心成就评语 (依据模式分流)
	var praise_text := _generate_victory_praise(ctx)
	if desc_label:
		desc_label.text = praise_text
		desc_label.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)

	# 3. 战绩四列矩阵与兼容单行 StatsLabel
	var target_token_name := tr(LocalizationKeys.UI_DIALOG_STAR_TARGET) if ctx.stage_id == "STAGE_A" else tr(LocalizationKeys.UI_DIALOG_KEY_TARGET)
	var target_icon := "★" if ctx.stage_id == "STAGE_A" else "🗝"
	var diff_name := SettlementContext.get_difficulty_name(ctx.difficulty)

	if stats_label:
		stats_label.text = tr(LocalizationKeys.UI_DIALOG_VICTORY_STATS_FMT) % [
			target_icon, target_token_name, ctx.target_collected, ctx.target_total, ctx.turn_count, diff_name
		]
		stats_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)

	if matrix_target_val:
		matrix_target_val.text = "%s %d/%d" % [target_icon, ctx.target_collected, ctx.target_total]
	if matrix_turns_val:
		matrix_turns_val.text = tr(LocalizationKeys.UI_DIALOG_TURNS_FMT) % ctx.turn_count
	if matrix_diff_val:
		matrix_diff_val.text = diff_name
	if matrix_rank_val:
		matrix_rank_val.text = "RANK %s\n%s" % [ctx.rank_letter, ctx.rank_title]
		var rank_color := ThemeStyles.COLOR_ACCENT_AMBER if ctx.rank_letter == "S" else (ThemeStyles.COLOR_STATUS_SUCCESS if ctx.rank_letter == "A" else ThemeStyles.COLOR_STATUS_INFO)
		matrix_rank_val.add_theme_color_override("font_color", rank_color)

	if stats_matrix:
		stats_matrix.visible = true

	# 4. 下一战役解锁通知
	if unlock_notice_label:
		unlock_notice_label.visible = true
		if ctx.is_all_stages_completed or ctx.stage_id == "STAGE_F":
			unlock_notice_label.text = tr(LocalizationKeys.UI_DIALOG_UNLOCK_ALL_STAGES)
			unlock_notice_label.add_theme_color_override("font_color", ThemeStyles.COLOR_ACCENT_AMBER)
		else:
			unlock_notice_label.text = tr(LocalizationKeys.UI_DIALOG_UNLOCK_NEXT_FMT) % [ctx.next_stage_code, ctx.next_stage_title]
			unlock_notice_label.add_theme_color_override("font_color", ThemeStyles.COLOR_STATUS_INFO)

	# 5. 按钮状态与文案
	if restart_btn:
		restart_btn.text = tr(LocalizationKeys.UI_DIALOG_RETRY_BTN)
	if stage_select_btn:
		stage_select_btn.text = tr(LocalizationKeys.UI_DIALOG_BACK_STAGES_BTN)

	if next_stage_btn:
		if ctx.next_stage_id != "" and not ctx.is_all_stages_completed:
			next_stage_btn.visible = true
			next_stage_btn.text = tr(LocalizationKeys.UI_DIALOG_NEXT_STAGE_BTN_FMT) % ctx.next_stage_code
			_apply_highlight_button_theme(next_stage_btn)
		else:
			next_stage_btn.visible = false

	# 6. 面板金珀辉映样式
	_apply_victory_panel_style()
	_animate_entrance(true)

# ------------------------------------------------------------------------------
# 核心接口 2: 结构化失败结算展示 (show_defeat_context)
# ------------------------------------------------------------------------------
func show_defeat_context(ctx: SettlementContext) -> void:
	_ensure_nodes()
	current_context = ctx
	current_next_stage_id = ""
	visible = true

	# 1. 顶部标牌
	if title_label:
		title_label.text = tr(LocalizationKeys.UI_DIALOG_DEFEAT_TITLE)
		title_label.add_theme_color_override("font_color", ThemeStyles.COLOR_STATUS_DANGER)
	if banner_label:
		banner_label.text = tr(LocalizationKeys.UI_DIALOG_DEFEAT_BANNER)
		banner_label.add_theme_color_override("font_color", ThemeStyles.COLOR_STATUS_DANGER)

	# 2. 失败归因
	var defeat_text := _generate_defeat_reason(ctx)
	if desc_label:
		desc_label.text = defeat_text
		desc_label.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)

	# 3. 统计说明
	if stats_label:
		stats_label.text = tr(LocalizationKeys.UI_DIALOG_DEFEAT_STATS_FMT) % [ctx.turn_count, SettlementContext.get_difficulty_name(ctx.difficulty)]
		stats_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)

	if stats_matrix:
		stats_matrix.visible = false

	# 4. 隐藏解锁提示与下一关按钮
	if unlock_notice_label:
		unlock_notice_label.visible = false
	if next_stage_btn:
		next_stage_btn.visible = false

	# 5. 按钮文案
	if restart_btn:
		restart_btn.text = tr(LocalizationKeys.UI_DIALOG_RETRY_DEFEAT_BTN)
	if stage_select_btn:
		stage_select_btn.text = tr(LocalizationKeys.UI_DIALOG_BACK_STAGES_BTN)

	# 6. 面板暗夜陨落样式
	_apply_defeat_panel_style()
	_animate_entrance(false)

# ------------------------------------------------------------------------------
# 兼容旧代码签名的便捷接口
# ------------------------------------------------------------------------------
func show_victory(turn_count: int, stars: int) -> void:
	var ctx := SettlementContext.new()
	ctx.is_victory = true
	ctx.stage_id = "STAGE_A"
	ctx.stage_code = "Stage A"
	ctx.stage_title = SettlementContext.get_localized_stage_title("STAGE_A", "自然之星")
	ctx.game_mode = StageRunConfig.GameMode.SOLO_GOLEMS
	ctx.player_count = 3
	ctx.difficulty = StageRunConfig.Difficulty.NOVICE
	ctx.turn_count = turn_count
	ctx.target_collected = stars
	ctx.target_total = 4
	ctx.next_stage_id = "STAGE_B"
	ctx.next_stage_code = "Stage B"
	ctx.next_stage_title = SettlementContext.get_localized_stage_title("STAGE_B", "幽灵镇")
	ctx.is_all_stages_completed = false
	var rank_info := SettlementContext.calculate_rank(turn_count, ctx.difficulty)
	ctx.rank_letter = rank_info["letter"]
	ctx.rank_title = rank_info["title"]
	show_victory_context(ctx)

func show_defeat(reason: String, turn_count: int) -> void:
	var ctx := SettlementContext.new()
	ctx.is_victory = false
	ctx.stage_id = "STAGE_A"
	ctx.stage_code = "Stage A"
	ctx.stage_title = SettlementContext.get_localized_stage_title("STAGE_A", "自然之星")
	ctx.game_mode = StageRunConfig.GameMode.SOLO_GOLEMS
	ctx.player_count = 3
	ctx.difficulty = StageRunConfig.Difficulty.NOVICE
	ctx.turn_count = turn_count
	ctx.defeat_reason = reason
	show_defeat_context(ctx)

# ------------------------------------------------------------------------------
# 模式动态文案引擎 (Mode-Adaptive Copywriting Engine)
# ------------------------------------------------------------------------------
func _generate_victory_praise(ctx: SettlementContext) -> String:
	var is_solo := (ctx.game_mode == StageRunConfig.GameMode.SOLO_GOLEMS)
	var stage := ctx.stage_id

	if is_solo:
		match stage:
			"STAGE_A":
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_SOLO_A)
			"STAGE_B":
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_SOLO_B)
			"STAGE_C":
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_SOLO_C)
			"STAGE_D":
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_SOLO_D)
			"STAGE_E":
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_SOLO_E)
			"STAGE_F":
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_SOLO_F)
			_:
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_SOLO_DEFAULT)
	else:
		var n := ctx.player_count
		match stage:
			"STAGE_A":
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_MULTI_A_FMT) % n
			"STAGE_B":
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_MULTI_B_FMT) % n
			"STAGE_C":
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_MULTI_C_FMT) % n
			"STAGE_D":
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_MULTI_D_FMT) % n
			"STAGE_E":
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_MULTI_E_FMT) % n
			"STAGE_F":
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_MULTI_F_FMT) % n
			_:
				return tr(LocalizationKeys.UI_DIALOG_PRAISE_MULTI_DEFAULT_FMT) % n

func _generate_defeat_reason(ctx: SettlementContext) -> String:
	var is_solo := (ctx.game_mode == StageRunConfig.GameMode.SOLO_GOLEMS)
	var raw := ctx.defeat_reason.to_upper()
	
	if raw.contains("NO_VALID_PLAY") or raw.contains("死锁") or raw.contains("无牌可出") or raw.contains("无法出牌"):
		if is_solo:
			return tr(LocalizationKeys.UI_DIALOG_DEFEAT_NO_PLAY_SOLO)
		else:
			return tr(LocalizationKeys.UI_DIALOG_DEFEAT_NO_PLAY_MULTI)
			
	elif raw.contains("RIVER_EXHAUSTED") or raw.contains("摸空") or raw.contains("游戏结束牌") or raw.contains("底牌") or raw.contains("终局"):
		if is_solo:
			return tr(LocalizationKeys.UI_DIALOG_DEFEAT_RIVER_SOLO)
		else:
			return tr(LocalizationKeys.UI_DIALOG_DEFEAT_RIVER_MULTI)
			
	elif raw.contains("PASS_LIMIT") or raw.contains("心心") or raw.contains("传牌限制"):
		if is_solo:
			return tr(LocalizationKeys.UI_DIALOG_DEFEAT_HEARTS_SOLO)
		else:
			return tr(LocalizationKeys.UI_DIALOG_DEFEAT_HEARTS_MULTI)
			
	else:
		if is_solo:
			return tr(LocalizationKeys.UI_DIALOG_DEFEAT_OTHER_SOLO) + (" (%s)" % ctx.defeat_reason if ctx.defeat_reason != "" else "")
		else:
			return tr(LocalizationKeys.UI_DIALOG_DEFEAT_OTHER_MULTI) + (" (%s)" % ctx.defeat_reason if ctx.defeat_reason != "" else "")

# ------------------------------------------------------------------------------
# 样式与微动效
# ------------------------------------------------------------------------------
func _apply_victory_panel_style() -> void:
	if panel == null:
		return
	var sb := ThemeStyles.make_flat_style(
		ThemeStyles.COLOR_SURFACE_OBSIDIAN,
		ThemeStyles.COLOR_ACCENT_AMBER,
		ThemeStyles.RADIUS_XL,
		3
	)
	sb.shadow_color = Color(ThemeStyles.COLOR_ACCENT_AMBER, 0.45)
	sb.shadow_size = 24
	panel.add_theme_stylebox_override("panel", sb)

func _apply_defeat_panel_style() -> void:
	if panel == null:
		return
	var sb := ThemeStyles.make_flat_style(
		ThemeStyles.COLOR_DANGER_BG,
		ThemeStyles.COLOR_STATUS_DANGER,
		ThemeStyles.RADIUS_XL,
		2
	)
	sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL
	sb.shadow_size = 18
	panel.add_theme_stylebox_override("panel", sb)

func _apply_highlight_button_theme(btn: Button) -> void:
	if btn == null:
		return
	var normal_sb := ThemeStyles.create_button_style(
		ThemeStyles.COLOR_ACCENT_AMBER,
		ThemeStyles.COLOR_BTN_BORDER_HOVER,
		ThemeStyles.RADIUS_LG
	)
	normal_sb.set_border_width_all(2)
	normal_sb.shadow_color = ThemeStyles.COLOR_BTN_HOVER_SHADOW
	normal_sb.shadow_size = 8
	btn.add_theme_stylebox_override("normal", normal_sb)
	
	var hover_sb := ThemeStyles.create_button_hover_style(
		ThemeStyles.COLOR_ACCENT_AMBER,
		ThemeStyles.COLOR_TEXT_BADGE,
		ThemeStyles.RADIUS_LG
	)
	hover_sb.set_border_width_all(2)
	hover_sb.shadow_size = 12
	btn.add_theme_stylebox_override("hover", hover_sb)
	
	btn.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_BADGE)
	btn.add_theme_color_override("font_hover_color", ThemeStyles.COLOR_BTN_TEXT_HOVER)

func _animate_entrance(is_victory_entrance: bool) -> void:
	if panel == null:
		return
	if _tween_group.is_reduce_motion() or not is_inside_tree():
		panel.scale = Vector2.ONE
		panel.modulate.a = 1.0
		return
	panel.scale = Vector2(0.92, 0.92)
	panel.modulate.a = 0.0
	var t := _tween_group.create_tween(panel, &"entrance")
	if t == null:
		panel.scale = Vector2.ONE
		panel.modulate.a = 1.0
		return
	t.set_parallel(true)
	t.set_trans(Tween.TRANS_BACK if is_victory_entrance else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(panel, "scale", Vector2.ONE, 0.28)
	t.tween_property(panel, "modulate:a", 1.0, 0.24)
