# 多人模式幽灵能力卡：全员手牌公开讨论弹窗 (PRD #95 - B-1 幽灵·摄魂洞察)
# 复用标准卡牌视图（NumberCardView / AbilityCardView）清晰展示所有玩家当前手牌，
# 严禁点击外部遮罩或按 ESC 误关，必须点击底部主按钮归还手牌并结束本回合。
class_name GhostRevealDialog
extends Control

signal discussion_finished()

const PREFAB_NUMBER_CARD := preload("res://scenes/cards/NumberCardView.tscn")
const PREFAB_ABILITY_CARD := preload("res://scenes/cards/AbilityCardView.tscn")

var engine: GameEngine = null

var backdrop: ColorRect = null
var panel: PanelContainer = null
var title_label: Label = null
var subtitle_label: Label = null
var seats_container: VBoxContainer = null
var finish_btn: Button = null

func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 90

func _ready() -> void:
	_build_ui()
	visible = false

func _build_ui() -> void:
	if panel != null:
		return

	# 全屏深色磨砂遮罩（点击遮罩绝不关闭，防误触结束讨论）
	backdrop = ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.03, 0.06, 0.82)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)

	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(820, 560)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.13, 0.98) # 深邃秘境紫黑
	sb.border_color = Color(0.68, 0.52, 0.96, 0.95) # 幽灵秘境紫金边框
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.shadow_color = Color(0.38, 0.18, 0.68, 0.45)
	sb.shadow_size = 20
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	# 顶部标题与说明
	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.text = "👻 幽灵·摄魂洞察 — 全员手牌公开讨论"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 18)
	title_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.52))
	vbox.add_child(title_label)

	subtitle_label = Label.new()
	subtitle_label.name = "SubtitleLabel"
	subtitle_label.text = "全员手牌已揭示！请队友们围观讨论后续战术，讨论完毕后点击下方按钮归还手牌并结束本回合。"
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle_label.add_theme_font_size_override("font_size", 12)
	subtitle_label.add_theme_color_override("font_color", Color(0.78, 0.82, 0.92))
	vbox.add_child(subtitle_label)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	# 主体滚动容器：按席位顺序明牌展示所有玩家手牌
	var scroll := ScrollContainer.new()
	scroll.name = "SeatsScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	seats_container = VBoxContainer.new()
	seats_container.name = "SeatsContainer"
	seats_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seats_container.add_theme_constant_override("separation", 12)
	scroll.add_child(seats_container)

	var bottom_sep := HSeparator.new()
	vbox.add_child(bottom_sep)

	# 底部唯一主按钮
	var footer := CenterContainer.new()
	vbox.add_child(footer)

	finish_btn = Button.new()
	finish_btn.name = "FinishDiscussionButton"
	finish_btn.text = "讨论完毕，归还手牌并结束回合"
	finish_btn.custom_minimum_size = Vector2(320, 42)
	finish_btn.add_theme_font_size_override("font_size", 14)
	ThemeStyles.apply_button_theme(finish_btn)
	finish_btn.pressed.connect(_on_finish_btn_pressed)
	footer.add_child(finish_btn)

func _unhandled_input(event: InputEvent) -> void:
	# 严禁通过 ESC 误关弹窗，吃掉按键事件防止下层触发取消
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()

func open_dialog(p_engine: GameEngine) -> void:
	engine = p_engine
	if panel == null:
		_build_ui()

	_refresh_hands()
	visible = true

	if is_inside_tree():
		panel.scale = Vector2(0.92, 0.92)
		panel.pivot_offset = panel.custom_minimum_size * 0.5
		var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(panel, "scale", Vector2.ONE, 0.18)

func close_dialog() -> void:
	if not visible:
		return
	visible = false

func _on_finish_btn_pressed() -> void:
	close_dialog()
	discussion_finished.emit()

func _refresh_hands() -> void:
	if seats_container == null:
		return

	for child in seats_container.get_children():
		seats_container.remove_child(child)
		child.queue_free()

	if engine == null or engine.get_state() == null:
		return

	var st := engine.get_state()
	for p in st.players:
		var seat_box := _create_seat_hand_section(st, p)
		seats_container.add_child(seat_box)

func _create_seat_hand_section(st: GameState, p: PlayerState) -> PanelContainer:
	var is_caster: bool = (p.seat_id == st.pending_ghost_seat or p.seat_id == st.current_seat_id)

	var section := PanelContainer.new()
	section.name = "SeatSection_%d" % p.seat_id
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.13, 0.21, 0.92) if is_caster else Color(0.11, 0.12, 0.17, 0.88)
	sb.border_color = Color(0.95, 0.82, 0.42, 0.85) if is_caster else Color(0.35, 0.38, 0.50, 0.65)
	sb.set_border_width_all(2 if is_caster else 1)
	sb.set_corner_radius_all(8)
	section.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	section.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	margin.add_child(vb)

	var header := Label.new()
	header.name = "SeatHeader"
	var role_tag := " 【当前行动】" if is_caster else ""
	header.text = "%s%s  —  当前手牌: %d 张  |  牌库余牌: %d 张" % [p.seat_name, role_tag, p.hand.size(), p.draw_pile.size()]
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color(0.98, 0.86, 0.48) if is_caster else Color(0.84, 0.88, 0.96))
	vb.add_child(header)

	var cards_row := HBoxContainer.new()
	cards_row.name = "CardsRow"
	cards_row.add_theme_constant_override("separation", 10)
	cards_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	vb.add_child(cards_row)

	if p.hand.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.name = "EmptyHandLabel"
		empty_lbl.text = "（当前无手牌）"
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", Color(0.55, 0.58, 0.66))
		cards_row.add_child(empty_lbl)
	else:
		for cid in p.hand:
			var card: CardInstance = st.get_card(cid)
			if card == null or card.definition == null:
				continue
			var cv := _create_readonly_card_view(card)
			if cv != null:
				cards_row.add_child(cv)

	return section

func _create_readonly_card_view(card: CardInstance) -> Control:
	var def := card.definition
	var cv: Control = null
	if def.card_type == CardDefinition.CardType.ABILITY:
		var av: AbilityCardView = PREFAB_ABILITY_CARD.instantiate()
		av.setup_from_instance(card)
		cv = av
	else:
		var nv: NumberCardView = PREFAB_NUMBER_CARD.instantiate()
		nv.setup_from_instance(card)
		cv = nv
	# 仅作明牌展示，禁止误触发手牌点击/拖拽
	if cv != null:
		cv.mouse_filter = Control.MOUSE_FILTER_PASS
	return cv
