# 传递手牌目标玩家选择弹窗 (在多人模式下弹出其余全部玩家供直接点选)
class_name GiveTargetDialog
extends Control

signal target_selected(seat_id: int)
signal canceled()

const PREFAB_SEAT_PANEL := preload("res://scenes/components/PlayerSeatPanel.tscn")

var _dim_bg: ColorRect = null
var _panel: PanelContainer = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _seats_box: HBoxContainer = null
var _cancel_btn: Button = null
var _built: bool = false

func _ready() -> void:
	_ensure_built()
	visible = false

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	name = "GiveTargetDialog"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	_dim_bg = ColorRect.new()
	_dim_bg.color = Color(0.02, 0.03, 0.06, 0.74)
	_dim_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim_bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(560, 260)
	var sb := ThemeStyles.make_flat_style(Color(0.08, 0.10, 0.15, 0.98), ThemeStyles.COLOR_GOLD_ACCENT, ThemeStyles.RADIUS_LG, 2)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.72)
	sb.shadow_size = 24
	_panel.add_theme_stylebox_override("panel", sb)
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	_title_label = Label.new()
	_title_label.text = "选择传递手牌的目标玩家"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_HEADING)
	_title_label.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
	vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.text = "点击下方任意队友即可选定传递目标"
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	_subtitle_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
	vbox.add_child(_subtitle_label)

	_seats_box = HBoxContainer.new()
	_seats_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_seats_box.add_theme_constant_override("separation", 18)
	_seats_box.custom_minimum_size = Vector2(0, 120)
	vbox.add_child(_seats_box)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(btn_row)

	_cancel_btn = Button.new()
	_cancel_btn.text = "取消传递"
	_cancel_btn.custom_minimum_size = Vector2(140, 40)
	ThemeStyles.apply_button_theme(_cancel_btn)
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	btn_row.add_child(_cancel_btn)

func open_dialog(state: GameState, selected_card_id: int = -1) -> void:
	_ensure_built()
	if state == null:
		return

	if selected_card_id >= 0:
		var card := state.get_card(selected_card_id)
		if card != null and card.definition != null:
			_subtitle_label.text = "已选中手牌【%s】，请选择接收该牌的队友" % ThemeStyles.format_card_brief(card)
		else:
			_subtitle_label.text = "请选择接收该手牌的队友"
	else:
		_subtitle_label.text = "请先选择接收手牌的队友，再点选要传递的手牌"

	for child in _seats_box.get_children():
		_seats_box.remove_child(child)
		child.queue_free()

	for p in state.players:
		if p.seat_id == state.current_seat_id:
			continue
		var holder := CenterContainer.new()
		holder.custom_minimum_size = Vector2(252, 118)
		var sp: PlayerSeatPanel = PREFAB_SEAT_PANEL.instantiate()
		sp.setup(p.seat_id, p.seat_name)
		sp.update_data(p.hand.size(), p.draw_pile.size(), false)
		sp.set_give_state(PlayerSeatPanel.GiveHighlightRole.CANDIDATE, false)
		sp.seat_clicked.connect(_on_seat_picked)
		holder.add_child(sp)
		_seats_box.add_child(holder)

	visible = true

func close_dialog() -> void:
	visible = false

func _on_seat_picked(seat_id: int) -> void:
	close_dialog()
	target_selected.emit(seat_id)

func _on_cancel_pressed() -> void:
	close_dialog()
	canceled.emit()
