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
		title_label.text = "★ 永恒辉映 · 战役大捷 (胜利) ★"
		title_label.add_theme_color_override("font_color", Color("#F59E0B")) # 尊贵金
	if banner_label:
		banner_label.text = "✦ %s (%s) · 战役大捷 ✦" % [ctx.stage_title, ctx.stage_code]
		banner_label.add_theme_color_override("font_color", Color("#10B981")) # 翡翠绿

	# 2. 核心成就评语 (依据模式分流)
	var praise_text := _generate_victory_praise(ctx)
	if desc_label:
		desc_label.text = praise_text
		desc_label.add_theme_color_override("font_color", Color("#F3F4F6"))

	# 3. 战绩四列矩阵与兼容单行 StatsLabel
	var target_token_name := "黄金星星" if ctx.stage_id == "STAGE_A" else "古老钥匙"
	var target_icon := "★" if ctx.stage_id == "STAGE_A" else "🗝"
	var diff_name := SettlementContext.get_difficulty_name(ctx.difficulty)

	if stats_label:
		stats_label.text = "%s 战役目标: 收集%s %d/%d | 耗费回合: %d 回合 | 战役难度: %s" % [
			target_icon, target_token_name, ctx.target_collected, ctx.target_total, ctx.turn_count, diff_name
		]
		stats_label.add_theme_color_override("font_color", Color("#94A3B8"))

	if matrix_target_val:
		matrix_target_val.text = "%s %d/%d" % [target_icon, ctx.target_collected, ctx.target_total]
	if matrix_turns_val:
		matrix_turns_val.text = "%d 回合" % ctx.turn_count
	if matrix_diff_val:
		matrix_diff_val.text = diff_name
	if matrix_rank_val:
		matrix_rank_val.text = "RANK %s\n%s" % [ctx.rank_letter, ctx.rank_title]
		var rank_color := Color("#F59E0B") if ctx.rank_letter == "S" else (Color("#10B981") if ctx.rank_letter == "A" else Color("#38BDF8"))
		matrix_rank_val.add_theme_color_override("font_color", rank_color)

	if stats_matrix:
		stats_matrix.visible = true

	# 4. 下一战役解锁通知
	if unlock_notice_label:
		unlock_notice_label.visible = true
		if ctx.is_all_stages_completed or ctx.stage_id == "STAGE_F":
			unlock_notice_label.text = "👑 传奇伟业达成：永恒战役全章节通关！你已成为永恒世界当之无愧的传奇守护者！"
			unlock_notice_label.add_theme_color_override("font_color", Color("#F59E0B"))
		else:
			unlock_notice_label.text = "🔓 新战役解锁：【%s - %s】暗金锁链已粉碎，可随时前往挑战！" % [ctx.next_stage_code, ctx.next_stage_title]
			unlock_notice_label.add_theme_color_override("font_color", Color("#38BDF8"))

	# 5. 按钮状态与文案
	if restart_btn:
		restart_btn.text = "↺ 再战一局"
	if stage_select_btn:
		stage_select_btn.text = "🗺 关卡大地图"

	if next_stage_btn:
		if ctx.next_stage_id != "" and not ctx.is_all_stages_completed:
			next_stage_btn.visible = true
			next_stage_btn.text = "⚔ 前往下一关卡 (%s)" % ctx.next_stage_code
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
		title_label.text = "☠ 阵线崩溃 · 战役告负 (失败) ☠"
		title_label.add_theme_color_override("font_color", Color("#EF4444"))
	if banner_label:
		banner_label.text = "✦ 生命能量流失 · 阵线瓦解 ✦"
		banner_label.add_theme_color_override("font_color", Color("#F87171"))

	# 2. 失败归因
	var defeat_text := _generate_defeat_reason(ctx)
	if desc_label:
		desc_label.text = defeat_text
		desc_label.add_theme_color_override("font_color", Color("#E2E8F0"))

	# 3. 统计说明
	if stats_label:
		stats_label.text = "阵线崩溃于第 %d 回合  |  战役难度: %s" % [ctx.turn_count, SettlementContext.get_difficulty_name(ctx.difficulty)]
		stats_label.add_theme_color_override("font_color", Color("#94A3B8"))

	if stats_matrix:
		stats_matrix.visible = false

	# 4. 隐藏解锁提示与下一关按钮
	if unlock_notice_label:
		unlock_notice_label.visible = false
	if next_stage_btn:
		next_stage_btn.visible = false

	# 5. 按钮文案
	if restart_btn:
		restart_btn.text = "↺ 重新挑战"
	if stage_select_btn:
		stage_select_btn.text = "🗺 关卡大地图"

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
	ctx.stage_title = "自然之星"
	ctx.game_mode = StageRunConfig.GameMode.SOLO_GOLEMS
	ctx.player_count = 3
	ctx.difficulty = StageRunConfig.Difficulty.NOVICE
	ctx.turn_count = turn_count
	ctx.target_collected = stars
	ctx.target_total = 4
	ctx.next_stage_id = "STAGE_B"
	ctx.next_stage_code = "Stage B"
	ctx.next_stage_title = "幽灵镇"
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
	ctx.stage_title = "自然之星"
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
				return "在炼金术士的精密指引下，阿尔法、贝塔、伽马三台魔像默契共鸣，成功收集全部 4 颗黄金自然之星！沉睡的森林重新焕发生机！"
			"STAGE_B":
				return "三台魔像穿透古镇浓雾，成功寻获 4 把幽灵钥匙！受困的幽灵与心爱的黑猫重获自由！"
			"STAGE_C":
				return "三台魔像精密运算步调一致，逐一破解 4 组古老迷宫谜题，夺得迷宫钥匙逃出生天！"
			"STAGE_D":
				return "三台魔像合力打破禁断神殿的灵压压制，成功削减守门人生命至零，夺取神殿钥匙！"
			"STAGE_E":
				return "三台魔像在无声的静默中达成各自的专属秘令，克服寂静试炼并集齐 4 把虚空钥匙！"
			"STAGE_F":
				return "三台魔像汇聚五色至纯生命能量喂养龙蛋，神龙涅槃破壳复苏！炼金术士彻底解开了生命的永恒奥秘！"
			_:
				return "在炼金术士的精密指引下，阿尔法、贝塔、伽马三台魔像默契共鸣，成功解开永恒封印！"
	else:
		var n := ctx.player_count
		match stage:
			"STAGE_A":
				return "%d 位探险者同心协力、默契传递生命卡牌，成功点亮全部 4 颗自然之星！永恒大陆与古老生灵重归宁静！" % n
			"STAGE_B":
				return "%d 位探险者并肩穿过迷雾废镇，解开古老封印并集齐 4 把幽灵钥匙，拯救了受困的生灵！" % n
			"STAGE_C":
				return "%d 位探险者沉着推演、通力合作，成功攻克 4 组错综复杂的地下迷宫谜题！" % n
			"STAGE_D":
				return "%d 位探险者结成坚不可摧的防线，正面击溃禁断守门人，赢得通往圣域的大门钥匙！" % n
			"STAGE_E":
				return "%d 位探险者心有灵犀，在完全隔绝言语的极端试炼中全员达成个人使命，斩获 4 把钥匙！" % n
			"STAGE_F":
				return "%d 位探险者完成生命的至高轮回，守护龙蛋见证神龙涅槃！全人类的寿命诅咒彻底解开！" % n
			_:
				return "%d 位探险者同心协力、默契传递生命卡牌，成功解除危机！" % n

func _generate_defeat_reason(ctx: SettlementContext) -> String:
	var is_solo := (ctx.game_mode == StageRunConfig.GameMode.SOLO_GOLEMS)
	var raw := ctx.defeat_reason.to_upper()
	
	if raw.contains("NO_VALID_PLAY") or raw.contains("死锁") or raw.contains("无牌可出") or raw.contains("无法出牌"):
		if is_solo:
			return "魔像席位手牌陷入规则死锁，无法打出任何合法卡牌，魔力回路中断。"
		else:
			return "探险者手中无任何合法卡牌可打入场地，团队生命能量循环中断。"
			
	elif raw.contains("RIVER_EXHAUSTED") or raw.contains("摸空") or raw.contains("游戏结束牌") or raw.contains("底牌") or raw.contains("终局"):
		if is_solo:
			return "生命之河奖励牌库消耗殆尽，魔像被迫摸起终结卡牌，对局立即判负。"
		else:
			return "生命之河奖励牌库枯竭，探险队员被迫触碰终结之蚀，全队遭到反噬。"
			
	elif raw.contains("PASS_LIMIT") or raw.contains("心心") or raw.contains("传牌限制"):
		if is_solo:
			return "公共心心代币全部耗尽，魔像无法再执行卡牌传递，行动链断裂。"
		else:
			return "团队公共心心代币归零，探险者无法再给予队友支援，战术配合崩溃。"
			
	else:
		if is_solo:
			return "生命能量流失，魔像动力源熄灭。" + (" (%s)" % ctx.defeat_reason if ctx.defeat_reason != "" else "")
		else:
			return "生命能量循环遭到永久阻断，探险阵线瓦解。" + (" (%s)" % ctx.defeat_reason if ctx.defeat_reason != "" else "")

# ------------------------------------------------------------------------------
# 样式与微动效
# ------------------------------------------------------------------------------
func _apply_victory_panel_style() -> void:
	if panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.14, 0.96)
	sb.border_color = Color("#F59E0B") # 金琥珀描边
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	sb.shadow_color = Color(0.96, 0.62, 0.04, 0.45)
	sb.shadow_size = 24
	panel.add_theme_stylebox_override("panel", sb)

func _apply_defeat_panel_style() -> void:
	if panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.08, 0.08, 0.96)
	sb.border_color = Color("#EF4444") # 暗红陨铁描边
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.shadow_color = Color(0, 0, 0, 0.8)
	sb.shadow_size = 18
	panel.add_theme_stylebox_override("panel", sb)

func _apply_highlight_button_theme(btn: Button) -> void:
	if btn == null:
		return
	var normal_sb := StyleBoxFlat.new()
	normal_sb.bg_color = Color("#D97706") # 暖金金琥珀
	normal_sb.border_color = Color("#FDE68A")
	normal_sb.set_border_width_all(2)
	normal_sb.set_corner_radius_all(8)
	normal_sb.shadow_color = Color(0.96, 0.62, 0.04, 0.4)
	normal_sb.shadow_size = 8
	btn.add_theme_stylebox_override("normal", normal_sb)
	
	var hover_sb := StyleBoxFlat.new()
	hover_sb.bg_color = Color("#F59E0B") # 亮金
	hover_sb.border_color = Color("#FFFFFF")
	hover_sb.set_border_width_all(2)
	hover_sb.set_corner_radius_all(8)
	hover_sb.shadow_color = Color(0.96, 0.62, 0.04, 0.6)
	hover_sb.shadow_size = 12
	btn.add_theme_stylebox_override("hover", hover_sb)
	
	btn.add_theme_color_override("font_color", Color("#FFFFFF"))
	btn.add_theme_color_override("font_hover_color", Color("#FFFBEB"))

func _animate_entrance(is_victory_entrance: bool) -> void:
	if panel == null:
		return
	panel.scale = Vector2(0.92, 0.92)
	panel.modulate.a = 0.0
	var t := create_tween().set_parallel(true)
	t.set_trans(Tween.TRANS_BACK if is_victory_entrance else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(panel, "scale", Vector2.ONE, 0.28)
	t.tween_property(panel, "modulate:a", 1.0, 0.24)
