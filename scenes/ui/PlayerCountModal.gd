# 本地多人人数选择弹窗 (2/3/4 人合作，BUG-004 前端实现)
# 纯代码自绘与排版，暗金石板质感，严格对齐官方说明书母本开局规则
class_name PlayerCountModal
extends Control

signal player_count_selected(count: int)
signal cancelled()

@onready var panel: Panel = $CenterContainer/Panel
@onready var title_label: Label = $CenterContainer/Panel/Margin/VBox/TitleLabel
@onready var card_2p_btn: Button = $CenterContainer/Panel/Margin/VBox/CardsHBox/Card2P/SelectBtn
@onready var card_3p_btn: Button = $CenterContainer/Panel/Margin/VBox/CardsHBox/Card3P/SelectBtn
@onready var card_4p_btn: Button = $CenterContainer/Panel/Margin/VBox/CardsHBox/Card4P/SelectBtn
@onready var cancel_btn: Button = $CenterContainer/Panel/Margin/VBox/CancelBtn

func _init() -> void:
	visible = false

func _ready() -> void:
	visible = false
	_init_styles()
	_bind_buttons()

func _ensure_nodes() -> void:
	if panel == null:
		panel = $CenterContainer/Panel
		title_label = $CenterContainer/Panel/Margin/VBox/TitleLabel
		card_2p_btn = $CenterContainer/Panel/Margin/VBox/CardsHBox/Card2P/SelectBtn
		card_3p_btn = $CenterContainer/Panel/Margin/VBox/CardsHBox/Card3P/SelectBtn
		card_4p_btn = $CenterContainer/Panel/Margin/VBox/CardsHBox/Card4P/SelectBtn
		cancel_btn = $CenterContainer/Panel/Margin/VBox/CancelBtn

func _init_styles() -> void:
	_ensure_nodes()
	if panel:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.10, 0.11, 0.14, 0.98)
		sb.border_color = ThemeStyles.COLOR_GOLD_ACCENT
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(12)
		sb.shadow_color = Color(0, 0, 0, 0.7)
		sb.shadow_size = 18
		panel.add_theme_stylebox_override("panel", sb)
	
	if card_2p_btn:
		ThemeStyles.apply_button_theme(card_2p_btn)
	if card_3p_btn:
		ThemeStyles.apply_button_theme(card_3p_btn)
	if card_4p_btn:
		ThemeStyles.apply_button_theme(card_4p_btn)
	if cancel_btn:
		ThemeStyles.apply_button_theme(cancel_btn)

func _bind_buttons() -> void:
	_ensure_nodes()
	if card_2p_btn and not card_2p_btn.pressed.is_connected(_on_select_2p):
		card_2p_btn.pressed.connect(_on_select_2p)
	if card_3p_btn and not card_3p_btn.pressed.is_connected(_on_select_3p):
		card_3p_btn.pressed.connect(_on_select_3p)
	if card_4p_btn and not card_4p_btn.pressed.is_connected(_on_select_4p):
		card_4p_btn.pressed.connect(_on_select_4p)
	if cancel_btn and not cancel_btn.pressed.is_connected(_on_cancel):
		cancel_btn.pressed.connect(_on_cancel)

func open_dialog() -> void:
	_ensure_nodes()
	_init_styles()
	_bind_buttons()
	visible = true
	modulate.a = 0.0
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, 0.15)

func close_dialog() -> void:
	visible = false

func _on_select_2p() -> void:
	close_dialog()
	player_count_selected.emit(2)

func _on_select_3p() -> void:
	close_dialog()
	player_count_selected.emit(3)

func _on_select_4p() -> void:
	close_dialog()
	player_count_selected.emit(4)

func _on_cancel() -> void:
	close_dialog()
	cancelled.emit()
