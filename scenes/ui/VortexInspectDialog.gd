# 战场弃牌区（漩涡）视窗与卡牌查看检索弹窗 (Task #91)
# 纯代码自适应石板紫金质感，支持卡牌列表检视与美杜莎等能力卡检索回收交互
class_name VortexInspectDialog
extends Control

signal closed()
signal card_selected(card_id: int)

var engine: GameEngine = null
var is_select_mode: bool = false
var filter_rare_only: bool = false

var panel: PanelContainer
var title_label: Label
var subtitle_label: Label
var cards_grid: GridContainer
var close_btn: Button
var empty_hint_label: Label

func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	_build_ui()
	visible = false

func _build_ui() -> void:
	# 全屏暗色磨砂遮罩
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.04, 0.04, 0.06, 0.75)
	backdrop.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			close_dialog()
	)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)

	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(720, 520)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.08, 0.13, 0.98) # 深邃秘境紫黑
	sb.border_color = Color(0.75, 0.5, 0.95, 0.9) # 秘境紫金流光边框
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.shadow_color = Color(0.45, 0.2, 0.7, 0.35)
	sb.shadow_size = 16
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	# 顶部标题栏
	var header_hbox := HBoxContainer.new()
	vbox.add_child(header_hbox)

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.text = "🌀 战场弃牌区（漩涡）视窗"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_font_size_override("font_size", 16)
	title_label.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45))
	header_hbox.add_child(title_label)

	close_btn = Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = " ✕ "
	close_btn.add_theme_font_size_override("font_size", 14)
	ThemeStyles.apply_button_theme(close_btn)
	close_btn.pressed.connect(close_dialog)
	header_hbox.add_child(close_btn)

	subtitle_label = Label.new()
	subtitle_label.name = "SubtitleLabel"
	subtitle_label.text = "共 0 张弃牌"
	subtitle_label.add_theme_font_size_override("font_size", 11)
	subtitle_label.add_theme_color_override("font_color", Color(0.75, 0.78, 0.88))
	vbox.add_child(subtitle_label)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	# 滚动卡牌网格
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	cards_grid = GridContainer.new()
	cards_grid.name = "CardsGrid"
	cards_grid.columns = 6
	cards_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_grid.add_theme_constant_override("h_separation", 10)
	cards_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(cards_grid)

	empty_hint_label = Label.new()
	empty_hint_label.name = "EmptyHint"
	empty_hint_label.text = "【弃牌区当前空空如也】\n所有被清空弃置或生效打出的卡牌将在此汇聚。"
	empty_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	empty_hint_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	empty_hint_label.add_theme_font_size_override("font_size", 13)
	empty_hint_label.add_theme_color_override("font_color", Color(0.5, 0.52, 0.58))
	vbox.add_child(empty_hint_label)

func open_dialog(p_engine: GameEngine, p_select_mode: bool = false, p_filter_rare_only: bool = false) -> void:
	engine = p_engine
	is_select_mode = p_select_mode
	filter_rare_only = p_filter_rare_only
	
	if panel == null:
		_build_ui()
		
	_refresh_content()
	visible = true
	
	# 打开弹窗弹性缓动动画
	panel.scale = Vector2(0.9, 0.9)
	panel.pivot_offset = panel.custom_minimum_size * 0.5
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.18)

func close_dialog() -> void:
	if not visible:
		return
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(panel, "scale", Vector2(0.92, 0.92), 0.12)
	tw.tween_callback(func():
		visible = false
		closed.emit()
	)

func _refresh_content() -> void:
	if cards_grid == null:
		return
		
	for child in cards_grid.get_children():
		cards_grid.remove_child(child)
		child.queue_free()
		
	if engine == null or engine.get_state() == null:
		empty_hint_label.visible = true
		subtitle_label.text = "共 0 张弃牌"
		return

	var st := engine.get_state()
	var vortex: Array[int] = st.vortex_cards
	var total_count := vortex.size()
	var rare_count := 0
	
	for cid in vortex:
		var c := st.get_card(cid)
		if c and c.is_rare_wild():
			rare_count += 1
			
	subtitle_label.text = "共 %d 张弃牌 (其中稀有神鹿 R 牌: %d 张, 普通牌: %d 张)" % [total_count, rare_count, total_count - rare_count]
	
	if is_select_mode:
		title_label.text = "🌀 选择要从漩涡回收的卡牌"
		if filter_rare_only:
			subtitle_label.text += "【请选择 1 张稀有 R 牌】"
	else:
		title_label.text = "🌀 战场弃牌区（漩涡）视窗"

	var displayed_count := 0
	for cid in vortex:
		var c := st.get_card(cid)
		if c == null:
			continue
		if filter_rare_only and not c.is_rare_wild():
			continue

		displayed_count += 1
		var card_widget := _create_mini_card_widget(c, cid)
		cards_grid.add_child(card_widget)

	empty_hint_label.visible = (displayed_count == 0)

func _create_mini_card_widget(c: CardInstance, cid: int) -> Control:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(96, 128)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.focus_mode = Control.FOCUS_NONE
	
	var is_r := c.is_rare_wild()
	
	var sb := StyleBoxFlat.new()
	if is_r:
		sb.bg_color = Color(0.12, 0.18, 0.28, 0.95)
		sb.border_color = Color(0.2, 0.85, 0.95, 1.0) # 天青闪耀蓝光
		sb.shadow_color = Color(0.2, 0.85, 0.95, 0.4)
		sb.shadow_size = 6
	else:
		sb.bg_color = Color(0.15, 0.16, 0.20, 0.95)
		sb.border_color = Color(0.4, 0.45, 0.55, 0.8)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	btn.add_theme_stylebox_override("normal", sb)
	
	var hover_sb := sb.duplicate() as StyleBoxFlat
	hover_sb.border_color = Color(1.0, 0.85, 0.3, 1.0) # Hover 金色
	btn.add_theme_stylebox_override("hover", hover_sb)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vb)

	var num_lbl := Label.new()
	num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num_lbl.add_theme_font_size_override("font_size", 20)
	if is_r:
		num_lbl.text = "R"
		num_lbl.add_theme_color_override("font_color", Color(0.3, 0.9, 1.0))
	else:
		num_lbl.text = str(c.get_effective_number())
		num_lbl.add_theme_color_override("font_color", Color.WHITE)
	vb.add_child(num_lbl)

	var sub_lbl := Label.new()
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 9)
	if is_r:
		sub_lbl.text = "神鹿·万能"
		sub_lbl.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
	else:
		sub_lbl.text = "普通牌"
		sub_lbl.add_theme_color_override("font_color", Color(0.6, 0.65, 0.7))
	vb.add_child(sub_lbl)

	btn.pressed.connect(func():
		card_selected.emit(cid)
		if is_select_mode:
			close_dialog()
	)

	return btn
