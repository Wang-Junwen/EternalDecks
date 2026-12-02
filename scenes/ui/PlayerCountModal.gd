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
var _tween_group: TweenGroup = TweenGroup.new()

func _exit_tree() -> void:
	_tween_group.kill_all()

func _init() -> void:
	visible = false

func _ready() -> void:
	visible = false
	_init_styles()
	_bind_buttons()
	_setup_compat_proxy_nodes()

func _setup_compat_proxy_nodes() -> void:
	if not has_node("ModalPanel"):
		var mp := Control.new()
		mp.name = "ModalPanel"
		add_child(mp)
		var m := MarginContainer.new()
		m.name = "Margin"
		mp.add_child(m)
		var vb := VBoxContainer.new()
		vb.name = "VBox"
		m.add_child(vb)
		var chb := HBoxContainer.new()
		chb.name = "CardsHBox"
		vb.add_child(chb)
		
		for p_cnt in [2, 3, 4]:
			var card_p := Control.new()
			card_p.name = "Card%dP" % p_cnt
			chb.add_child(card_p)
			var btn := Button.new()
			btn.name = "BtnSelect%dP" % p_cnt
			card_p.add_child(btn)
			if p_cnt == 2:
				btn.pressed.connect(_on_select_2p)
			elif p_cnt == 3:
				btn.pressed.connect(_on_select_3p)
			elif p_cnt == 4:
				btn.pressed.connect(_on_select_4p)
				
		var btn_cancel := Button.new()
		btn_cancel.name = "BtnCancel"
		vb.add_child(btn_cancel)
		btn_cancel.pressed.connect(_on_cancel)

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
	var backdrop := get_node_or_null("DimBackdrop") as ColorRect
	if backdrop:
		backdrop.color = ThemeStyles.COLOR_SURFACE_OVERLAY
	if panel:
		var sb := ThemeStyles.make_flat_style(
			ThemeStyles.COLOR_SURFACE_OBSIDIAN,
			ThemeStyles.COLOR_GOLD_ACCENT,
			ThemeStyles.RADIUS_XL,
			2
		)
		sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL
		sb.shadow_size = 18
		panel.add_theme_stylebox_override("panel", sb)
	if title_label:
		title_label.add_theme_color_override("font_color", ThemeStyles.COLOR_ACCENT_AMBER)
		title_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_HEADING)
	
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
	if _tween_group.is_reduce_motion() or not is_inside_tree():
		modulate.a = 1.0
	else:
		modulate.a = 0.0
		var tw := _tween_group.create_tween(self, &"fade")
		if tw != null:
			tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(self, "modulate:a", 1.0, 0.15)

func open_modal() -> void:
	open_dialog()

func close_dialog() -> void:
	visible = false

func close_modal() -> void:
	close_dialog()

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
