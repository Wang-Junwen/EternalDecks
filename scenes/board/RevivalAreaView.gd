# 顶部复苏恢复区 (Top Revival Area View, 实物桌布 A 分区, OPT-010)
# 横向排布 9 个神座槽位 (Slot 1~9)，承载永恒者复苏入驻、▲ 诅咒展示、宝石供奉解咒与黄金星 1/2/3 达成联动
class_name RevivalAreaView
extends PanelContainer

const TooltipData = preload("res://scripts/core/models/TooltipData.gd")

signal curse_appease_requested(et_id: StringName)
signal inspect_requested(data: TooltipData)
signal inspect_canceled()
signal shrine_slot_selected(slot_index: int, eternal_id: StringName)

@onready var slots_container: HBoxContainer = $Margin/VBox/SlotsHBox
@onready var star1_indicator: Label = $Margin/VBox/HeaderHBox/Star1Badge
@onready var star2_indicator: Label = $Margin/VBox/HeaderHBox/Star2Badge
@onready var star3_indicator: Label = $Margin/VBox/HeaderHBox/Star3Badge
@onready var shrine_count_label: Label = $Margin/VBox/HeaderHBox/ShrineCountLabel

var engine: GameEngine = null
var slot_panels: Array[PanelContainer] = []
var _craft_mode_active: bool = false
var _selected_slot_index: int = -1
var _craft_stage: int = 1

const ROMAN_NUMS: Array[String] = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"]

func _ready() -> void:
	_init_styles()
	_build_shrine_slots()

func _ensure_nodes() -> void:
	if slots_container == null:
		slots_container = $Margin/VBox/SlotsHBox
		star1_indicator = $Margin/VBox/HeaderHBox/Star1Badge
		star2_indicator = $Margin/VBox/HeaderHBox/Star2Badge
		star3_indicator = $Margin/VBox/HeaderHBox/Star3Badge
		shrine_count_label = $Margin/VBox/HeaderHBox/ShrineCountLabel

func _init_styles() -> void:
	_ensure_nodes()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.12, 0.95)
	sb.border_color = ThemeStyles.COLOR_GOLD_ACCENT
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 6
	add_theme_stylebox_override("panel", sb)

func setup(p_engine: GameEngine) -> void:
	engine = p_engine
	_ensure_nodes()
	_init_styles()
	_build_shrine_slots()
	refresh_view()

# 获取下一个可入驻神座的全局坐标（供永恒者复苏飞行动画对齐）
func get_next_shrine_slot_global_pos() -> Vector2:
	_ensure_nodes()
	var next_idx := 0
	if engine and engine.get_state():
		next_idx = mini(engine.get_state().revival_shrine.size(), 8)
	if next_idx < slot_panels.size() and slot_panels[next_idx] != null:
		return slot_panels[next_idx].global_position
	return global_position

func _build_shrine_slots() -> void:
	_ensure_nodes()
	if slots_container == null:
		return
		
	for child in slots_container.get_children():
		child.queue_free()
	slot_panels.clear()
	
	for i in range(9):
		var slot_p := PanelContainer.new()
		slot_p.custom_minimum_size = Vector2(170, 95)
		slot_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_p.mouse_filter = Control.MOUSE_FILTER_PASS
		
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 6)
		m.add_theme_constant_override("margin_top", 4)
		m.add_theme_constant_override("margin_right", 6)
		m.add_theme_constant_override("margin_bottom", 4)
		slot_p.add_child(m)
		
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		m.add_child(vb)
		
		# 顶部神座标题
		var title_lbl := Label.new()
		title_lbl.name = "SlotTitle"
		title_lbl.text = "神座 %s" % ROMAN_NUMS[i]
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_lbl.add_theme_font_size_override("font_size", 11)
		title_lbl.add_theme_color_override("font_color", Color(0.7, 0.72, 0.8))
		vb.add_child(title_lbl)
		
		# 永恒者名称
		var name_lbl := Label.new()
		name_lbl.name = "EternalName"
		name_lbl.text = "(沉睡待复苏)"
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 12)
		name_lbl.add_theme_color_override("font_color", Color(0.5, 0.52, 0.58))
		vb.add_child(name_lbl)
		
		# 诅咒说明标签
		var curse_lbl := Label.new()
		curse_lbl.name = "CurseLabel"
		curse_lbl.text = "空座"
		curse_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		curse_lbl.add_theme_font_size_override("font_size", 10)
		curse_lbl.add_theme_color_override("font_color", Color(0.45, 0.45, 0.5))
		curse_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(curse_lbl)
		
		# 供奉按钮
		var appease_btn := Button.new()
		appease_btn.name = "AppeaseBtn"
		appease_btn.text = "💎 供奉"
		appease_btn.visible = false
		appease_btn.custom_minimum_size = Vector2(0, 24)
		appease_btn.add_theme_font_size_override("font_size", 10)
		ThemeStyles.apply_button_theme(appease_btn)
		vb.add_child(appease_btn)
		
		slot_p.mouse_entered.connect(_on_shrine_slot_mouse_entered.bind(i))
		slot_p.mouse_exited.connect(_on_shrine_slot_mouse_exited.bind(i))
		slot_p.gui_input.connect(_on_shrine_slot_gui_input.bind(i))
		
		slots_container.add_child(slot_p)
		slot_panels.append(slot_p)

func _on_shrine_slot_mouse_entered(idx: int) -> void:
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	if idx < st.revival_shrine.size():
		var et_id: StringName = st.revival_shrine[idx]
		var data := TooltipData.build_eternal_tooltip_data(String(et_id), st)
		if idx < slot_panels.size() and slot_panels[idx] != null:
			data.source_node = slot_panels[idx]
		inspect_requested.emit(data)

func _on_shrine_slot_mouse_exited(_idx: int) -> void:
	inspect_canceled.emit()

func _on_shrine_slot_gui_input(event: InputEvent, idx: int) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	if idx < st.revival_shrine.size():
		var et_id: StringName = st.revival_shrine[idx]
		shrine_slot_selected.emit(idx, et_id)

func refresh_view() -> void:
	if engine == null:
		return
	var st := engine.get_state()
	if st == null:
		return
		
	_ensure_nodes()
	if slot_panels.size() < 9:
		_build_shrine_slots()
		
	var shrine: Array[StringName] = st.revival_shrine
	var purified_count: int = 0
	
	for i in range(9):
		var slot_p: PanelContainer = slot_panels[i]
		var title_lbl: Label = slot_p.find_child("SlotTitle", true, false) as Label
		var name_lbl: Label = slot_p.find_child("EternalName", true, false) as Label
		var curse_lbl: Label = slot_p.find_child("CurseLabel", true, false) as Label
		var appease_btn: Button = slot_p.find_child("AppeaseBtn", true, false) as Button
		
		if i < shrine.size():
			var et_id: StringName = shrine[i]
			var et: EternalState = st.get_eternal(et_id)
			if et != null:
				title_lbl.text = "神座 %s: %s" % [ROMAN_NUMS[i], et.eternal_name]
				title_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
				
				if et.status == EternalState.Status.PURIFIED:
					purified_count += 1
					name_lbl.text = "✦ 已供奉净化 ✦"
					name_lbl.add_theme_color_override("font_color", Color(0.2, 0.9, 0.6))
					curse_lbl.text = "宝石覆盖 · 诅咒已解除"
					curse_lbl.add_theme_color_override("font_color", Color(0.5, 0.7, 0.6))
					appease_btn.visible = false
					
					var sb := StyleBoxFlat.new()
					sb.bg_color = Color(0.08, 0.16, 0.14, 0.95)
					sb.border_color = Color(0.2, 0.85, 0.55, 0.8)
					sb.set_border_width_all(2)
					sb.set_corner_radius_all(6)
					slot_p.add_theme_stylebox_override("panel", sb)
				else:
					name_lbl.text = "▲【%s】生效中" % et.curse_name
					name_lbl.add_theme_color_override("font_color", Color(0.95, 0.35, 0.35))
					curse_lbl.text = et.curse_description
					curse_lbl.add_theme_color_override("font_color", Color(0.85, 0.75, 0.6))
					# 官方母本闭环 (BUG-017): 彻底移除独立扣宝石供奉按钮，解咒必须且只能在制作宝石行动中一体化献祭执行
					appease_btn.visible = false
					
					var sb := StyleBoxFlat.new()
					sb.bg_color = Color(0.18, 0.10, 0.10, 0.95)
					sb.border_color = Color(0.95, 0.4, 0.3, 0.9)
					sb.set_border_width_all(2)
					sb.set_corner_radius_all(6)
					slot_p.add_theme_stylebox_override("panel", sb)
		else:
			# 空神座
			title_lbl.text = "神座 %s" % ROMAN_NUMS[i]
			title_lbl.add_theme_color_override("font_color", Color(0.5, 0.52, 0.58))
			name_lbl.text = "✦ 沉睡待复苏 ✦"
			name_lbl.add_theme_color_override("font_color", Color(0.35, 0.38, 0.42))
			curse_lbl.text = "清空对应场地行复苏"
			curse_lbl.add_theme_color_override("font_color", Color(0.3, 0.32, 0.36))
			appease_btn.visible = false
			
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.06, 0.07, 0.09, 0.7)
			sb.border_color = Color(0.25, 0.28, 0.35, 0.35)
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(6)
			slot_p.add_theme_stylebox_override("panel", sb)

	# 更新顶部星星与神座统计指示器
	if shrine_count_label:
		shrine_count_label.text = "神座入驻: %d/9 | 已净化: %d/9" % [shrine.size(), purified_count]
		
	if star1_indicator:
		var has_star1: bool = st.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_1)
		star1_indicator.text = "★ 星1 (前3位供奉): " + ("【已达成】" if has_star1 else "(%d/3)" % mini(purified_count, 3))
		star1_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT if has_star1 else Color(0.5, 0.5, 0.55))
		
	if star2_indicator:
		var has_star2: bool = st.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_2)
		star2_indicator.text = "★ 星2 (中3位供奉): " + ("【已达成】" if has_star2 else "(%d/6)" % mini(purified_count, 6))
		star2_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT if has_star2 else Color(0.5, 0.5, 0.55))
		
	if star3_indicator:
		var has_star3: bool = st.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_3)
		star3_indicator.text = "★ 星3 (全9位复苏): " + ("【已达成】" if has_star3 else "(%d/9)" % shrine.size())
		star3_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT if has_star3 else Color(0.5, 0.5, 0.55))

	_update_slot_highlights()

## 宝石合成模式下的选人高亮协同 (PRD Task #80: 支持 Stage 1 与 Stage 2 圣光呼唤)
func update_craft_selection(in_craft_mode: bool, selected_slot: int, craft_stage: int = 1) -> void:
	_craft_mode_active = in_craft_mode
	_selected_slot_index = selected_slot
	_craft_stage = craft_stage
	_update_slot_highlights()

func _update_slot_highlights() -> void:
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	var shrine: Array[StringName] = st.revival_shrine

	for i in range(slot_panels.size()):
		var slot_p: PanelContainer = slot_panels[i]
		if i >= shrine.size():
			continue
		var et_id: StringName = shrine[i]
		var et: EternalState = st.get_eternal(et_id)
		if et == null or et.status == EternalState.Status.PURIFIED:
			continue

		var name_lbl: Label = slot_p.find_child("EternalName", true, false) as Label

		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(6)

		if _craft_mode_active:
			if _craft_stage == 2:
				# PRD Task #80: Stage 2 强制神殿供奉锁定，未净化永恒者进入【圣光呼唤态】(#A7F3D0 / #6EE7B7)
				sb.bg_color = Color(0.10, 0.22, 0.16, 0.98)
				sb.border_color = Color(0.65, 0.95, 0.80, 1.0) # #A7F3D0 神圣圣光白绿
				sb.set_border_width_all(3)
				sb.shadow_color = Color(0.43, 0.91, 0.72, 0.75) # #6EE7B7 圣光光晕
				sb.shadow_size = 14
				slot_p.scale = Vector2(1.05, 1.05)
				slot_p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				if name_lbl:
					name_lbl.text = "✦ 圣光呼唤 · 点击供奉解咒 ✦"
					name_lbl.add_theme_color_override("font_color", Color(0.65, 0.95, 0.80))
			elif i == _selected_slot_index:
				# 选中的解咒目标：金光璀璨高亮
				sb.bg_color = Color(0.28, 0.18, 0.08, 0.98)
				sb.border_color = Color(1.0, 0.88, 0.25, 1.0)
				sb.set_border_width_all(3)
				sb.shadow_color = Color(1.0, 0.85, 0.2, 0.45)
				sb.shadow_size = 6
				slot_p.scale = Vector2(1.0, 1.0)
				slot_p.mouse_default_cursor_shape = Control.CURSOR_ARROW
				if name_lbl:
					name_lbl.text = "✦【已选定解咒目标】✦"
					name_lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
			else:
				# 可供奉的候选解咒目标：金橙微光边框提示
				sb.bg_color = Color(0.20, 0.11, 0.10, 0.95)
				sb.border_color = Color(0.95, 0.65, 0.25, 0.85)
				sb.set_border_width_all(2)
				sb.shadow_color = Color(0.95, 0.5, 0.1, 0.2)
				sb.shadow_size = 3
				slot_p.scale = Vector2(1.0, 1.0)
				slot_p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				if name_lbl:
					name_lbl.text = "▲【%s】(点击选择解咒)" % et.curse_name
					name_lbl.add_theme_color_override("font_color", Color(1.0, 0.6, 0.4))
		else:
			# 常态诅咒生效中样式
			sb.bg_color = Color(0.18, 0.10, 0.10, 0.95)
			sb.border_color = Color(0.95, 0.4, 0.3, 0.9)
			sb.set_border_width_all(2)
			slot_p.scale = Vector2(1.0, 1.0)
			slot_p.mouse_default_cursor_shape = Control.CURSOR_ARROW
			if name_lbl:
				name_lbl.text = "▲【%s】生效中" % et.curse_name
				name_lbl.add_theme_color_override("font_color", Color(0.95, 0.35, 0.35))

		slot_p.add_theme_stylebox_override("panel", sb)
