# 顶部复苏恢复区 (Top Revival Area View, 实物桌布 A 分区)
# 横向排布 9 个竖向卡牌比例神座 (112x148)：沉睡灰背 -> 翻面觉醒彩色立绘 -> 宝石覆盖净化，嵌入 3 枚物理星标
class_name RevivalAreaView
extends PanelContainer

const TooltipData = preload("res://scripts/core/models/TooltipData.gd")
const EternalDatabase = preload("res://scripts/core/models/EternalDatabase.gd")
const EternalCardView = preload("res://scenes/cards/EternalCardView.gd")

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
var physical_star_nodes: Array[Control] = []

var _craft_mode_active: bool = false
var _selected_slot_index: int = -1
var _craft_stage: int = 1
var _known_shrine_ids: Array[StringName] = [] # 记录已入驻神明以触发首次翻面动效
var _deferred_purify_eternal_ids: Dictionary = {} # Task #98: 宝石飞行命中前暂缓渲染为净化态的永恒者集合

const ROMAN_NUMS: Array[String] = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"]
const CARD_SLOT_SIZE := Vector2(112, 148)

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
	_known_shrine_ids.clear()
	_deferred_purify_eternal_ids.clear()
	_ensure_nodes()
	_init_styles()
	_build_shrine_slots()
	refresh_view()

## Task #98: 在宝石飞抵诅咒位置前暂缓将指定永恒者渲染为已净化态，防止提前跳变
func defer_purify_visual(eternal_id: StringName) -> void:
	if eternal_id != &"":
		_deferred_purify_eternal_ids[eternal_id] = true

## Task #98: 宝石命中诅咒位置瞬间清除暂缓标记（配合 refresh_view 切换为净化态）
func clear_deferred_purify_visual(eternal_id: StringName) -> void:
	if eternal_id != &"":
		_deferred_purify_eternal_ids.erase(eternal_id)

## Task #98: 获取指定神座的诅咒区域显示控件节点（用于命中净化爆光与单测断言）
func get_curse_area_node(slot_index: int) -> Control:
	_ensure_nodes()
	if slot_index < 0 or slot_index >= slot_panels.size():
		return null
	var slot_p: PanelContainer = slot_panels[slot_index]
	if slot_p == null or not is_instance_valid(slot_p):
		return null
	var curse_lbl: Control = slot_p.find_child("CurseLabel", true, false) as Control
	if curse_lbl != null:
		return curse_lbl
	var name_lbl: Control = slot_p.find_child("EternalName", true, false) as Control
	if name_lbl != null:
		return name_lbl
	return slot_p

## Task #98: 获取指定神座的“诅咒区域”全局中心坐标（用于宝石飞行净化终点）
func get_curse_anchor_global_pos(slot_index: int) -> Vector2:
	_ensure_nodes()
	if slot_index < 0 or slot_index >= slot_panels.size():
		return global_position + size * 0.5
	var slot_p: PanelContainer = slot_panels[slot_index]
	if slot_p == null or not is_instance_valid(slot_p):
		return global_position + size * 0.5

	var name_lbl: Control = slot_p.find_child("EternalName", true, false) as Control
	var curse_lbl: Control = slot_p.find_child("CurseLabel", true, false) as Control
	if name_lbl != null and curse_lbl != null and name_lbl.is_inside_tree() and curse_lbl.is_inside_tree():
		var name_center := name_lbl.global_position + name_lbl.size * 0.5
		var curse_center := curse_lbl.global_position + curse_lbl.size * 0.5
		# 若布局已完成（尺寸非零），取两行诅咒区的联合中心
		if name_lbl.size.y > 0.0 and curse_lbl.size.y > 0.0:
			return (name_center + curse_center) * 0.5
	if curse_lbl != null and curse_lbl.is_inside_tree() and curse_lbl.size.y > 0.0:
		return curse_lbl.global_position + curse_lbl.size * 0.5

	# 兜底取卡片下四分之一诅咒区中心
	var eff_size := slot_p.size if slot_p.size.y > 0.0 else CARD_SLOT_SIZE
	return slot_p.global_position + Vector2(eff_size.x * 0.5, eff_size.y * 0.78)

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
	container.custom_minimum_size = Vector2(36, 148)
	container.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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

	var star1_node := _create_star_badge(1, "星 1")
	var star2_node := _create_star_badge(2, "星 2")
	var star3_node := _create_star_badge(3, "星 3")
	physical_star_nodes = [star1_node, star2_node, star3_node]

	for i in range(9):
		var slot_p := PanelContainer.new()
		slot_p.name = "ShrineCard_%d" % (i + 1)
		slot_p.custom_minimum_size = CARD_SLOT_SIZE
		slot_p.size = CARD_SLOT_SIZE
		slot_p.pivot_offset = CARD_SLOT_SIZE * 0.5
		slot_p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		slot_p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slot_p.mouse_filter = Control.MOUSE_FILTER_PASS

		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 5)
		m.add_theme_constant_override("margin_top", 5)
		m.add_theme_constant_override("margin_right", 5)
		m.add_theme_constant_override("margin_bottom", 5)
		m.mouse_filter = Control.MOUSE_FILTER_PASS
		slot_p.add_child(m)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 3)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_PASS
		m.add_child(vb)

		# 1. 顶部卡头：神座序号 / 卡牌名称
		var title_lbl := Label.new()
		title_lbl.name = "SlotTitle"
		title_lbl.text = "神座 %s" % ROMAN_NUMS[i]
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_lbl.clip_text = true
		title_lbl.add_theme_font_size_override("font_size", 11)
		title_lbl.add_theme_color_override("font_color", Color(0.65, 0.68, 0.75))
		vb.add_child(title_lbl)

		# 2. 中央卡牌立绘舞台：圆形彩色光环 + 巨幅图腾 + 宝石覆盖印记
		var portrait_center := CenterContainer.new()
		portrait_center.name = "PortraitCenter"
		portrait_center.custom_minimum_size = Vector2(0, 64)
		portrait_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
		portrait_center.mouse_filter = Control.MOUSE_FILTER_PASS
		vb.add_child(portrait_center)

		var aura_panel := Panel.new()
		aura_panel.name = "AuraBackdrop"
		aura_panel.custom_minimum_size = Vector2(58, 58)
		aura_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait_center.add_child(aura_panel)

		var totem_lbl := Label.new()
		totem_lbl.name = "TotemIcon"
		totem_lbl.text = "🗿"
		totem_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		totem_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		totem_lbl.add_theme_font_size_override("font_size", 34)
		portrait_center.add_child(totem_lbl)

		var jewel_badge := Label.new()
		jewel_badge.name = "JewelBadge"
		jewel_badge.text = "💎"
		jewel_badge.visible = false
		jewel_badge.add_theme_font_size_override("font_size", 20)
		portrait_center.add_child(jewel_badge)

		# 3. 状态徽标条 (诅咒生效 / 净化解咒 / 沉睡卡背)
		var name_lbl := Label.new()
		name_lbl.name = "EternalName"
		name_lbl.text = "沉睡卡背"
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.clip_text = true
		name_lbl.add_theme_font_size_override("font_size", 10)
		name_lbl.add_theme_color_override("font_color", Color(0.5, 0.52, 0.58))
		vb.add_child(name_lbl)

		# 4. 诅咒摘要 / 提示短语
		var curse_lbl := Label.new()
		curse_lbl.name = "CurseLabel"
		curse_lbl.text = "清行翻面复苏"
		curse_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		curse_lbl.clip_text = true
		curse_lbl.add_theme_font_size_override("font_size", 9)
		curse_lbl.add_theme_color_override("font_color", Color(0.45, 0.46, 0.52))
		vb.add_child(curse_lbl)

		# 5. 保留兼容隐藏供奉按钮
		var appease_btn := Button.new()
		appease_btn.name = "AppeaseBtn"
		appease_btn.text = "💎 供奉"
		appease_btn.visible = false
		appease_btn.custom_minimum_size = Vector2(0, 18)
		vb.add_child(appease_btn)

		slot_p.mouse_entered.connect(_on_shrine_slot_mouse_entered.bind(i))
		slot_p.mouse_exited.connect(_on_shrine_slot_mouse_exited.bind(i))
		slot_p.gui_input.connect(_on_shrine_slot_gui_input.bind(i))

		slots_container.add_child(slot_p, true)
		slot_panels.append(slot_p)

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

func _get_eternal_group_color(et_id: StringName) -> Color:
	var spec := EternalDatabase.get_eternal(et_id)
	if not spec.is_empty():
		return EternalDatabase.get_group_color(spec.get("group", EternalDatabase.GROUP_A))
	return Color(0.9, 0.72, 0.3)

func _apply_aura_style(aura_panel: Panel, base_color: Color, is_sleeping: bool, is_purified: bool) -> void:
	if aura_panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(30)
	if is_sleeping:
		sb.bg_color = Color(0.16, 0.17, 0.20, 0.7)
		sb.border_color = Color(0.32, 0.34, 0.38, 0.6)
		sb.set_border_width_all(1)
	elif is_purified:
		sb.bg_color = Color(base_color.r, base_color.g, base_color.b, 0.30)
		sb.border_color = Color(0.25, 0.92, 0.62, 0.95)
		sb.set_border_width_all(2)
		sb.shadow_color = Color(0.2, 0.9, 0.6, 0.35)
		sb.shadow_size = 8
	else:
		sb.bg_color = Color(base_color.r, base_color.g, base_color.b, 0.28)
		sb.border_color = base_color
		sb.set_border_width_all(2)
		sb.shadow_color = Color(base_color.r, base_color.g, base_color.b, 0.35)
		sb.shadow_size = 6
	aura_panel.add_theme_stylebox_override("panel", sb)

func _play_card_flip_reveal(slot_p: PanelContainer) -> void:
	if slot_p == null or not slot_p.is_inside_tree():
		return
	slot_p.pivot_offset = slot_p.size * 0.5
	var tw := slot_p.create_tween()
	tw.tween_property(slot_p, "scale:x", 0.05, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(slot_p, "scale:x", 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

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
		var aura_panel: Panel = slot_p.find_child("AuraBackdrop", true, false) as Panel
		var jewel_badge: Label = slot_p.find_child("JewelBadge", true, false) as Label
		var appease_btn: Button = slot_p.find_child("AppeaseBtn", true, false) as Button

		if i < shrine.size():
			var et_id: StringName = shrine[i]
			var et: EternalState = st.get_eternal(et_id)
			if et != null:
				var grp_col := _get_eternal_group_color(et_id)
				var totem_icon := EternalCardView.get_totem_icon(et_id)
				if totem_lbl:
					totem_lbl.text = totem_icon
					totem_lbl.modulate = Color.WHITE

				title_lbl.text = "%s · %s" % [ROMAN_NUMS[i], et.eternal_name]
				title_lbl.add_theme_color_override("font_color", grp_col.lightened(0.25))

				var is_newly_awakened := not _known_shrine_ids.has(et_id)
				if is_newly_awakened:
					_known_shrine_ids.append(et_id)
					_play_card_flip_reveal(slot_p)

				var is_visually_purified: bool = (et.status == EternalState.Status.PURIFIED) and not _deferred_purify_eternal_ids.has(et_id)
				if is_visually_purified:
					purified_count += 1
					_apply_aura_style(aura_panel, grp_col, false, true)
					# Task #98: 净化后严禁在立绘上方常驻显示宝石图标覆盖
					if jewel_badge:
						jewel_badge.visible = false
					name_lbl.text = "✦ 已净化 ✦"
					name_lbl.add_theme_color_override("font_color", Color(0.2, 0.95, 0.65))
					curse_lbl.text = "✔ 诅咒已解除"
					curse_lbl.add_theme_color_override("font_color", Color(0.55, 0.88, 0.72))
					appease_btn.visible = false

					var sb := StyleBoxFlat.new()
					sb.bg_color = Color(0.07, 0.16, 0.14, 0.96)
					sb.border_color = Color(0.22, 0.88, 0.58, 0.95)
					sb.set_border_width_all(2)
					sb.set_corner_radius_all(8)
					sb.shadow_color = Color(0.2, 0.88, 0.58, 0.25)
					sb.shadow_size = 6
					slot_p.add_theme_stylebox_override("panel", sb)
				else:
					_apply_aura_style(aura_panel, grp_col, false, false)
					if jewel_badge:
						jewel_badge.visible = false
					name_lbl.text = "▲ %s" % et.curse_name
					name_lbl.add_theme_color_override("font_color", Color(1.0, 0.42, 0.38))
					curse_lbl.text = et.curse_description
					curse_lbl.add_theme_color_override("font_color", Color(0.88, 0.78, 0.68))
					appease_btn.visible = false

					# 正面彩色绚丽卡面（组别色底晕 + 诅咒炽红边界）
					var sb := StyleBoxFlat.new()
					sb.bg_color = Color(grp_col.r * 0.22 + 0.08, grp_col.g * 0.14 + 0.06, grp_col.b * 0.22 + 0.08, 0.97)
					sb.border_color = Color(0.95, 0.38, 0.32, 0.95)
					sb.set_border_width_all(2)
					sb.set_corner_radius_all(8)
					sb.shadow_color = Color(grp_col.r, grp_col.g, grp_col.b, 0.25)
					sb.shadow_size = 5
					slot_p.add_theme_stylebox_override("panel", sb)
		else:
			# 沉睡灰色卡背（石雕暗纹）
			title_lbl.text = "神座 %s" % ROMAN_NUMS[i]
			title_lbl.add_theme_color_override("font_color", Color(0.55, 0.57, 0.62))
			if totem_lbl:
				totem_lbl.text = "🗿"
				totem_lbl.modulate = Color(0.45, 0.47, 0.52, 0.75)
			if jewel_badge:
				jewel_badge.visible = false
			_apply_aura_style(aura_panel, Color.GRAY, true, false)

			name_lbl.text = "沉睡卡背"
			name_lbl.add_theme_color_override("font_color", Color(0.48, 0.50, 0.55))
			curse_lbl.text = "清行翻面复苏"
			curse_lbl.add_theme_color_override("font_color", Color(0.38, 0.40, 0.45))
			appease_btn.visible = false

			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.15, 0.16, 0.18, 0.90) # 灰色卡牌背面底色
			sb.border_color = Color(0.35, 0.37, 0.42, 0.75)
			sb.set_border_width_all(2)
			sb.set_corner_radius_all(8)
			slot_p.add_theme_stylebox_override("panel", sb)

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

	_update_physical_stars(has_star1, has_star2, has_star3, purified_count, shrine.size())
	_update_slot_highlights()

func _update_physical_stars(has_star1: bool, has_star2: bool, has_star3: bool, purified_count: int, shrine_count: int) -> void:
	if physical_star_nodes.size() < 3:
		return

	var configs := [
		[physical_star_nodes[0], has_star1, "%d/3" % mini(purified_count, 3)],
		[physical_star_nodes[1], has_star2, "%d/6" % mini(purified_count, 6)],
		[physical_star_nodes[2], has_star3, "%d/9" % shrine_count]
	]
	for cfg in configs:
		var node: Control = cfg[0]
		var achieved: bool = cfg[1]
		var txt: String = cfg[2]
		var icon := node.get_node_or_null("StarIcon") as Label
		var stat := node.get_node_or_null("StarStatus") as Label
		if icon and stat:
			if achieved:
				icon.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
				stat.text = "已达成"
				stat.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
			else:
				icon.add_theme_color_override("font_color", Color(0.4, 0.42, 0.48))
				stat.text = txt
				stat.add_theme_color_override("font_color", Color(0.5, 0.52, 0.58))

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
		var grp_col := _get_eternal_group_color(et_id)
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(8)

		if _craft_mode_active:
			if _craft_stage == 2:
				sb.bg_color = Color(0.10, 0.22, 0.16, 0.98)
				sb.border_color = Color(0.65, 0.95, 0.80, 1.0)
				sb.set_border_width_all(3)
				sb.shadow_color = Color(0.43, 0.91, 0.72, 0.75)
				sb.shadow_size = 12
				slot_p.scale = Vector2(1.05, 1.05)
				slot_p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				if name_lbl:
					name_lbl.text = "✦ 点击供奉解咒 ✦"
					name_lbl.add_theme_color_override("font_color", Color(0.65, 0.95, 0.80))
			elif i == _selected_slot_index:
				sb.bg_color = Color(0.28, 0.18, 0.08, 0.98)
				sb.border_color = Color(1.0, 0.88, 0.25, 1.0)
				sb.set_border_width_all(3)
				sb.shadow_color = Color(1.0, 0.85, 0.2, 0.45)
				sb.shadow_size = 6
				slot_p.scale = Vector2.ONE
				slot_p.mouse_default_cursor_shape = Control.CURSOR_ARROW
				if name_lbl:
					name_lbl.text = "✦ 已选定目标 ✦"
					name_lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
			else:
				sb.bg_color = Color(0.20, 0.11, 0.10, 0.95)
				sb.border_color = Color(0.95, 0.65, 0.25, 0.85)
				sb.set_border_width_all(2)
				sb.shadow_color = Color(0.95, 0.5, 0.1, 0.2)
				sb.shadow_size = 3
				slot_p.scale = Vector2.ONE
				slot_p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				if name_lbl:
					name_lbl.text = "▲ 点击选择解咒"
					name_lbl.add_theme_color_override("font_color", Color(1.0, 0.6, 0.4))
		else:
			sb.bg_color = Color(grp_col.r * 0.22 + 0.08, grp_col.g * 0.14 + 0.06, grp_col.b * 0.22 + 0.08, 0.97)
			sb.border_color = Color(0.95, 0.38, 0.32, 0.95)
			sb.set_border_width_all(2)
			slot_p.scale = Vector2.ONE
			slot_p.mouse_default_cursor_shape = Control.CURSOR_ARROW
			if name_lbl:
				name_lbl.text = "▲ %s" % et.curse_name
				name_lbl.add_theme_color_override("font_color", Color(1.0, 0.42, 0.38))

		slot_p.add_theme_stylebox_override("panel", sb)
