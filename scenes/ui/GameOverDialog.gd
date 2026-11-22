# 游戏胜负结算弹窗 (胜利金色大捷 / 失败沉重石板，纯代码自绘与排版，双按钮双路径导航，OPT-009)
class_name GameOverDialog
extends Control

signal restart_requested()
signal stage_select_requested()

@onready var title_label: Label = $CenterContainer/Panel/Margin/VBox/TitleLabel
@onready var banner_label: Label = $CenterContainer/Panel/Margin/VBox/BannerLabel
@onready var desc_label: Label = $CenterContainer/Panel/Margin/VBox/DescLabel
@onready var stats_label: Label = $CenterContainer/Panel/Margin/VBox/StatsLabel
@onready var restart_btn: Button = $CenterContainer/Panel/Margin/VBox/ButtonHBox/RestartBtn
@onready var stage_select_btn: Button = $CenterContainer/Panel/Margin/VBox/ButtonHBox/StageSelectBtn
@onready var panel: Panel = $CenterContainer/Panel

func _init() -> void:
	visible = false

func _ensure_nodes() -> void:
	if title_label == null:
		title_label = $CenterContainer/Panel/Margin/VBox/TitleLabel
		banner_label = $CenterContainer/Panel/Margin/VBox/BannerLabel
		desc_label = $CenterContainer/Panel/Margin/VBox/DescLabel
		stats_label = $CenterContainer/Panel/Margin/VBox/StatsLabel
		restart_btn = $CenterContainer/Panel/Margin/VBox/ButtonHBox/RestartBtn
		stage_select_btn = $CenterContainer/Panel/Margin/VBox/ButtonHBox/StageSelectBtn
		panel = $CenterContainer/Panel

func _ready() -> void:
	_ensure_nodes()
	if restart_btn:
		ThemeStyles.apply_button_theme(restart_btn)
		restart_btn.pressed.connect(func(): restart_requested.emit())
	if stage_select_btn:
		ThemeStyles.apply_button_theme(stage_select_btn)
		stage_select_btn.pressed.connect(func(): stage_select_requested.emit())
	visible = false

func show_victory(turn_count: int, stars: int) -> void:
	_ensure_nodes()
	visible = true
	title_label.text = "★ 永恒辉映 · 战役胜利 ★"
	title_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	banner_label.text = "✦ Nature Star 封印解除 ✦"
	banner_label.add_theme_color_override("font_color", Color(0.1, 0.9, 0.6))
	desc_label.text = "三位魔像默契协同，成功收集全部 4 颗自然之星！永恒大陆重归宁静！下一关卡（幽灵镇）已解锁！"
	stats_label.text = "共历经 %d 个决策回合  |  收集星星: %d/4" % [turn_count, stars]
	restart_btn.text = "再战一局"
	stage_select_btn.text = "返回关卡选择 🗺"
	
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.14, 0.18, 0.98)
	sb.border_color = ThemeStyles.COLOR_GOLD_ACCENT
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.shadow_color = Color(1.0, 0.8, 0.2, 0.5)
	sb.shadow_size = 16
	panel.add_theme_stylebox_override("panel", sb)

func show_defeat(reason: String, turn_count: int) -> void:
	_ensure_nodes()
	visible = true
	title_label.text = "☠ 阵线崩溃 · 挑战失败 ☠"
	title_label.add_theme_color_override("font_color", Color(0.95, 0.3, 0.3))
	banner_label.text = "✦ 无法进行任何合法行动 ✦"
	banner_label.add_theme_color_override("font_color", Color(0.8, 0.4, 0.4))
	desc_label.text = "原因: " + (reason if reason != "" else "魔像席位手牌无法打出或传递，魔力枯竭。")
	stats_label.text = "陨落于第 %d 回合" % turn_count
	restart_btn.text = "重新挑战"
	stage_select_btn.text = "返回关卡选择 🗺"
	
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.10, 0.10, 0.98)
	sb.border_color = Color(0.8, 0.25, 0.25, 0.9)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.shadow_color = Color(0, 0, 0, 0.7)
	sb.shadow_size = 14
	panel.add_theme_stylebox_override("panel", sb)
