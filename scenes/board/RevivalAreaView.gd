# 顶部复苏恢复区 (Top Revival Area View, 实物桌布 A 分区, OPT-010)
# 横向排布 9 个神座槽位 (Slot 1~9)，承载永恒者复苏入驻、▲ 诅咒展示、宝石供奉解咒与物理星标达成联动
class_name RevivalAreaView
extends PanelContainer

const TooltipData = preload("res://scripts/core/models/TooltipData.gd")
const EternalDatabase = preload("res://scripts/core/models/EternalDatabase.gd")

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

# Task #84: 物理星星指示器节点引用
var physical_star_nodes: Array[Control] = []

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

func _create_star_badge(star_idx: int, label_text: String) -> Control:
	var container := VBoxContainer.new()
	container.name = "PhysicalStar_%d" % star_idx
	container.alignment = BoxContainer.ALIGNMENT_CENTER
	container.custom_minimum_size = Vector2(36, 110)
	container.size_flags_vertical = Control.SIZE_FILL
	container.mouse_filter = Control.MOUSE_FILTER_PASS

	var icon_label := Label.new()
	icon_label.name = "StarIcon"
	icon_label.text = "★"
	icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_label.add_theme_font_size_override("font_size", 22)
	icon_label.add_theme_color_override("font_color", Color(0.4, 0.42, 0.48))
	container.add_child(icon_label)

	var title_lbl := Label.new()
	title_lbl.name = "StarTitle"
	title_lbl.text = label_text
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 9)
	title_lbl.add_theme_color_override("font_color", Color(0.5, 0.52, 0.58))
	container.add_child(title_lbl)

	var status_lbl := Label.new()
	status_lbl.name = "StarStatus"
	status_lbl.text = "未解锁"
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_lbl.add_theme_font_size_override("font_size", 8)
	status_lbl.add_theme_color_override("font_color", Color(0.4, 0.42, 0.48))
	container.add_child(status_lbl)

	return container

func _build_shrine_slots() -> void:
	_ensure_nodes()
	if slots_container == null:
		return
		
	for child in slots_container.get_children():
		slots_container.remove_child(child)
		child.queue_free()
	slot_panels.clear()
	physical_star_nodes.clear()
	
	# 创建物理星星：
	# 星1: 位于 slot 2 与 slot 3 之间 (净化 1-3)
	# 星2: 位于 slot 5 与 slot 6 之间 (净化 4-6)
	# 星3: 位于 slot 8 右侧 (复苏第9位)
	var star1_node := _create_star_badge(1, "星 1")
	var star2_node := _create_star_badge(2, "星 2")
	var star3_node := _create_star_badge(3, "星 3")
	physical_star_nodes = [star1_node, star2_node, star3_node]

	for i in range(9):
		var slot_p := PanelContainer.new()
		# Task #82: 调整为类似永恒者卡牌的高宽比 (宽 160, 高 112)
		slot_p.custom_minimum_size = Vector2(160, 112)
		slot_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_p.size_flags_vertical = Control.SIZE_FILL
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
		
		# 顶部栏：神座序号 + 图腾符号
		var top_hbox := HBoxContainer.new()
		top_hbox.name = "TopHBox"
		vb.add_child(top_hbox)

		var title_lbl := Label.new()
		title_lbl.name = "SlotTitle"
		title_lbl.text = "神座 %s" % ROMAN_NUMS[i]
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.add_theme_font_size_override("font_size", 10)
		title_lbl.add_theme_color_override("font_color", Color(0.7, 0.72, 0.8))
		top_hbox.add_child(title_lbl)

		var totem_lbl := Label.new()
		totem_lbl.name = "TotemIcon"
		totem_lbl.text = "✦"
		totem_lbl.add_theme_font_size_override("font_size", 12)
		totem_lbl.add_theme_color_override("font_color", Color(0.5, 0.52, 0.6))
		top_hbox.add_child(totem_lbl)
		
		# 永恒者名称 / 状态
		var name_lbl := Label.new()
		name_lbl.name = "EternalName"
		name_lbl.text = "✦ 沉睡待复苏 ✦"
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 11)
		name_lbl.add_theme_color_override("font_color", Color(0.5, 0.52, 0.58))
		vb.add_child(name_lbl)
		
		# 诅咒说明标签
		var curse_lbl := Label.new()
		curse_lbl.name = "CurseLabel"
		curse_lbl.text = "清空对应场地行复苏"
		curse_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		curse_lbl.add_theme_font_size_override("font_size", 9)
		curse_lbl.add_theme_color_override("font_color", Color(0.45, 0.45, 0.5))
		curse_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(curse_lbl)
		
		# 供奉按钮 (保持隐藏，依母本由制作宝石一体化献祭执行)
		var appease_btn := Button.new()
		appease_btn.name = "AppeaseBtn"
		appease_btn.text = "💎 供奉"
		appease_btn.visible = false
		appease_btn.custom_minimum_size = Vector2(0, 20)
		appease_btn.add_theme_font_size_override("font_size", 9)
		ThemeStyles.apply_button_theme(appease_btn)
		vb.add_child(appease_btn)
		
		slot_p.mouse_entered.connect(_on_shrine_slot_mouse_entered.bind(i))
		slot_p.mouse_exited.connect(_on_shrine_slot_mouse_exited.bind(i))
		slot_p.gui_input.connect(_on_shrine_slot_gui_input.bind(i))
		
		slots_container.add_child(slot_p)
		slot_panels.append(slot_p)

		# 插入物理星星
		if i == 2:
			slots_container.add_child(star1_node, true)
		elif i == 5:
			slots_container.add_child(star2_node, true)
		elif i == 8:
			slots_container.add_child(star3_node, true)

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

func _get_eternal_totem(et_id: StringName) -> String:
	var sid: String = str(et_id).to_upper()
	if sid.contains("PHOENIX"): return "🔥"
	if sid.contains("MERMAID"): return "🧜"
	if sid.contains("KING"): return "👑"
	if sid.contains("FAIRY"): return "🧚"
	if sid.contains("GHOST"): return "👻"
	if sid.contains("SKELETON"): return "💀"
	if sid.contains("WITCH"): return "🧙"
	if sid.contains("VAMPIRE"): return "🧛"
	if sid.contains("MEDUSA"): return "🐍"
	if sid.contains("MINOTAUR"): return "🐂"
	if sid.contains("KRAKEN"): return "🐙"
	if sid.contains("MUMMY"): return "🧟"
	return "✦"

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
		var totem_lbl: Label = slot_p.find_child("TotemIcon", true, false) as Label
		var appease_btn: Button = slot_p.find_child("AppeaseBtn", true, false) as Button
		
		if i < shrine.size():
			var et_id: StringName = shrine[i]
			var et: EternalState = st.get_eternal(et_id)
			if et != null:
				var totem_icon := _get_eternal_totem(et_id)
				if totem_lbl:
					totem_lbl.text = totem_icon
					
				title_lbl.text = "神座 %s: %s" % [ROMAN_NUMS[i], et.eternal_name]
				title_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
				
				if et.status == EternalState.Status.PURIFIED:
					purified_count += 1
					name_lbl.text = "✦ 已供奉净化 ✦"
					name_lbl.add_theme_color_override("font_color", Color(0.2, 0.9, 0.6))
					curse_lbl.text = "宝石覆盖 · 诅咒已解除"
					curse_lbl.add_theme_color_override("font_color", Color(0.5, 0.7, 0.6))
					if totem_lbl:
						totem_lbl.add_theme_color_override("font_color", Color(0.2, 0.95, 0.6))
					appease_btn.visible = false
					
					# Task #82: 正面净化解咒圣光质感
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
					if totem_lbl:
						totem_lbl.add_theme_color_override("font_color", Color(0.95, 0.45, 0.35))
					appease_btn.visible = false
					
					# Task #82: 正面觉醒彩色卡面与神威诅咒炽烈暗红
					var sb := StyleBoxFlat.new()
					sb.bg_color = Color(0.18, 0.10, 0.10, 0.95)
					sb.border_color = Color(0.95, 0.4, 0.3, 0.9)
					sb.set_border_width_all(2)
					sb.set_corner_radius_all(6)
					slot_p.add_theme_stylebox_override("panel", sb)
		else:
			# 空神座 (Task #82: 背面沉睡石雕冷暗质感)
			title_lbl.text = "神座 %s" % ROMAN_NUMS[i]
			title_lbl.add_theme_color_override("font_color", Color(0.5, 0.52, 0.58))
			name_lbl.text = "✦ 沉睡待复苏 ✦"
			name_lbl.add_theme_color_override("font_color", Color(0.35, 0.38, 0.42))
			curse_lbl.text = "清空对应场地行复苏"
			curse_lbl.add_theme_color_override("font_color", Color(0.3, 0.32, 0.36))
			if totem_lbl:
				totem_lbl.text = "✦"
				totem_lbl.add_theme_color_override("font_color", Color(0.3, 0.32, 0.36))
			appease_btn.visible = false
			
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.06, 0.07, 0.09, 0.7)
			sb.border_color = Color(0.25, 0.28, 0.35, 0.35)
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(6)
			slot_p.add_theme_stylebox_override("panel", sb)

	# 更新顶部统计指示器
	if shrine_count_label:
		shrine_count_label.text = "神座入驻: %d/9 | 已净化: %d/9" % [shrine.size(), purified_count]
		
	var has_star1: bool = st.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_1)
	var has_star2: bool = st.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_2)
	var has_star3: bool = st.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_3)

	if star1_indicator:
		star1_indicator.text = "★ 星1: " + ("【已达成】" if has_star1 else "(%d/3)" % mini(purified_count, 3))
		star1_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT if has_star1 else Color(0.5, 0.5, 0.55))
		
	if star2_indicator:
		star2_indicator.text = "★ 星2: " + ("【已达成】" if has_star2 else "(%d/6)" % mini(purified_count, 6))
		star2_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT if has_star2 else Color(0.5, 0.5, 0.55))
		
	if star3_indicator:
		star3_indicator.text = "★ 星3: " + ("【已达成】" if has_star3 else "(%d/9)" % shrine.size())
		star3_indicator.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT if has_star3 else Color(0.5, 0.5, 0.55))

	# Task #84: 刷新槽位间的物理星星状态
	_update_physical_stars(has_star1, has_star2, has_star3, purified_count, shrine.size())
	_update_slot_highlights()

func _update_physical_stars(has_star1: bool, has_star2: bool, has_star3: bool, purified_count: int, shrine_count: int) -> void:
	if physical_star_nodes.size() < 3:
		return
		
	# 星1: 净化前3位 (0/3)
	var s1 := physical_star_nodes[0]
	var s1_icon := s1.get_node_or_null("StarIcon") as Label
	var s1_stat := s1.get_node_or_null("StarStatus") as Label
	if s1_icon and s1_stat:
		if has_star1:
			s1_icon.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
			s1_stat.text = "已达成"
			s1_stat.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
		else:
			s1_icon.add_theme_color_override("font_color", Color(0.4, 0.42, 0.48))
			s1_stat.text = "%d/3" % mini(purified_count, 3)
			s1_stat.add_theme_color_override("font_color", Color(0.5, 0.52, 0.58))

	# 星2: 净化中3位 (0/6)
	var s2 := physical_star_nodes[1]
	var s2_icon := s2.get_node_or_null("StarIcon") as Label
	var s2_stat := s2.get_node_or_null("StarStatus") as Label
	if s2_icon and s2_stat:
		if has_star2:
			s2_icon.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
			s2_stat.text = "已达成"
			s2_stat.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
		else:
			s2_icon.add_theme_color_override("font_color", Color(0.4, 0.42, 0.48))
			s2_stat.text = "%d/6" % mini(purified_count, 6)
			s2_stat.add_theme_color_override("font_color", Color(0.5, 0.52, 0.58))

	# 星3: 复苏全9位 (0/9)
	var s3 := physical_star_nodes[2]
	var s3_icon := s3.get_node_or_null("StarIcon") as Label
	var s3_stat := s3.get_node_or_null("StarStatus") as Label
	if s3_icon and s3_stat:
		if has_star3:
			s3_icon.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
			s3_stat.text = "已达成"
			s3_stat.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
		else:
			s3_icon.add_theme_color_override("font_color", Color(0.4, 0.42, 0.48))
			s3_stat.text = "%d/9" % shrine_count
			s3_stat.add_theme_color_override("font_color", Color(0.5, 0.52, 0.58))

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
