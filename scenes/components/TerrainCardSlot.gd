# 实体场地卡插槽 (TerrainCardSlot)
# 严格遵循 docs/designer/Board_Hover_Tips_And_Terrain_System_PRD.md 定本规范
# 继承 Label，兼容既有 UI 节点断言与文本读取，同时具备完整的实体卡牌化层级、图腾与动效
class_name TerrainCardSlot
extends Label

const TooltipData = preload("res://scripts/core/models/TooltipData.gd")

signal inspect_requested(data: TooltipData)
signal inspect_canceled()
signal terrain_transition_started(row: int)
signal row_locked_animation_finished(row: int)
signal slot_clicked(row_index: int)

# 10 大地形卡牌核心视觉配置
const TERRAIN_VISUALS: Dictionary = {
	"camp": {
		"name": "营地", "title": "≠【营地】", "stars": "✦", "symbol": "✦ ≠ ✦", "rule_short": "颜色互斥", "detail": "相邻花色不同",
		"bg_color": Color(0.12, 0.08, 0.04, 0.96), # 枯草棕 #78350F
		"accent_color": Color(0.96, 0.65, 0.3)
	},
	"grassland": {
		"name": "草原", "title": "🌾【草原】", "stars": "✦✦", "symbol": "🌾 1-4, 8-9", "rule_short": "严禁 5/6/7", "detail": "仅限 1234 / 89",
		"bg_color": Color(0.04, 0.16, 0.08, 0.96), # 浅草绿 #16A34A
		"accent_color": Color(0.3, 0.9, 0.45)
	},
	"mountain": {
		"name": "山脉", "title": "▲【山脉】", "stars": "✦✦✦", "symbol": "▲ 1 ↗ 9", "rule_short": "严格递增", "detail": "1 < 2 < 3 < 4",
		"bg_color": Color(0.11, 0.14, 0.18, 0.96), # 岩石灰 #475569
		"accent_color": Color(0.95, 0.45, 0.35)
	},
	"riverside": {
		"name": "河畔", "title": "🌊【河畔】", "stars": "✦✦✦", "symbol": "🌊 奇数", "rule_short": "仅限奇数卡牌", "detail": "1/3/5/7/9 (禁偶)",
		"bg_color": Color(0.04, 0.16, 0.22, 0.96), # 水波蓝 #0284C7
		"accent_color": Color(0.25, 0.85, 0.95)
	},
	"cave": {
		"name": "洞窟", "title": "▼【洞窟】", "stars": "✦✦✦", "symbol": "▼ 9 ↘ 1", "rule_short": "严格递减", "detail": "4 > 3 > 2 > 1",
		"bg_color": Color(0.14, 0.06, 0.22, 0.96), # 幽暗紫 #581C87
		"accent_color": Color(0.75, 0.45, 0.95)
	},
	"valley": {
		"name": "山谷", "title": "【山谷】", "stars": "✦✦✦✦", "symbol": "谷 偶数", "rule_short": "仅限偶数卡牌", "detail": "2/4/6/8 (禁奇)",
		"bg_color": Color(0.16, 0.10, 0.04, 0.96), # 泥土褐 #713F12
		"accent_color": Color(0.92, 0.70, 0.35)
	},
	"forest": {
		"name": "森林", "title": "🌲【森林】", "stars": "✦✦", "symbol": "🌲 |Δ| ≥ 2", "rule_short": "相邻非连续", "detail": "数值差 |Δ| ≥ 2",
		"bg_color": Color(0.04, 0.16, 0.10, 0.96), # 深林绿 #064E3B
		"accent_color": Color(0.25, 0.85, 0.55)
	},
	"desert": {
		"name": "沙漠", "title": "【沙漠】", "stars": "✦✦✦✦✦", "symbol": "🏜️ |Δ| = 1", "rule_short": "严格相邻连续", "detail": "相邻差恰好为 1",
		"bg_color": Color(0.22, 0.14, 0.04, 0.96), # 流沙金 #D97706
		"accent_color": Color(0.96, 0.75, 0.25)
	},
	"lake": {
		"name": "湖泊", "title": "💧【湖泊】", "stars": "✦✦", "symbol": "💧 色相环", "rule_short": "顺时针五色环", "detail": "红➔蓝➔绿➔黄",
		"bg_color": Color(0.04, 0.18, 0.18, 0.96), # 湛碧青 #0D9488
		"accent_color": Color(0.25, 0.92, 0.85)
	},
	"swamp": {
		"name": "沼泽", "title": "【沼泽】", "stars": "✦✦✦✦✦", "symbol": "🐊 环 + ≤5", "rule_short": "五色环且小牌", "detail": "色相环且 ≤ 5",
		"bg_color": Color(0.06, 0.16, 0.08, 0.96), # 泥泞墨绿 #14532D
		"accent_color": Color(0.45, 0.85, 0.35)
	}
}

const CARD_SIZE := Vector2(100, 140)

# 状态变量
@export var row_index: int = 0
@export var terrain_id: StringName = &"mountain"
@export var remaining_deck_count: int = 0
@export var is_sealed: bool = false
@export var has_dynamic_deck: bool = false

# 内部子节点
var stack_shadows: Control
var card_base: PanelContainer
var terrain_title: Label
var difficulty_stars: Label
var rune_icon: Label
var rule_short_label: Label
var deck_badge: Label
var seal_overlay: PanelContainer
var seal_label: Label
var hover_hit_area: Control

var transition_tween: Tween = null

func _init() -> void:
	custom_minimum_size = CARD_SIZE
	size = CARD_SIZE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _ready() -> void:
	_build_ui_if_needed()
	_update_view()

func _build_ui_if_needed() -> void:
	if card_base != null:
		return

	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_color_override("font_color", Color(1, 1, 1, 0)) # 将自身的背景文字设为透明，视觉完全由子卡面渲染

	# 1. 卡背叠放厚度阴影渲染层 (自绘)
	stack_shadows = Control.new()
	stack_shadows.name = "StackShadows"
	stack_shadows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack_shadows.draw.connect(_on_stack_shadows_draw)
	add_child(stack_shadows)

	# 2. 实体卡面容器
	card_base = PanelContainer.new()
	card_base.name = "CardBase"
	card_base.custom_minimum_size = CARD_SIZE
	card_base.size = CARD_SIZE
	card_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card_base)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	card_base.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 3)
	margin.add_child(vbox)

	terrain_title = Label.new()
	terrain_title.name = "TerrainTitle"
	terrain_title.text = "山脉"
	terrain_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	terrain_title.add_theme_font_size_override("font_size", 13)
	vbox.add_child(terrain_title)

	difficulty_stars = Label.new()
	difficulty_stars.name = "DifficultyStars"
	difficulty_stars.text = "✦✦✦"
	difficulty_stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	difficulty_stars.add_theme_font_size_override("font_size", 10)
	difficulty_stars.add_theme_color_override("font_color", Color(0.96, 0.62, 0.04))
	vbox.add_child(difficulty_stars)

	rune_icon = Label.new()
	rune_icon.name = "RuneIcon"
	rune_icon.text = "▲ 1 ↗ 9"
	rune_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rune_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rune_icon.add_theme_font_size_override("font_size", 13)
	vbox.add_child(rune_icon)

	rule_short_label = Label.new()
	rule_short_label.name = "RuleShort"
	rule_short_label.text = "严格递增"
	rule_short_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rule_short_label.add_theme_font_size_override("font_size", 10)
	rule_short_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(rule_short_label)

	# 牌堆角标 (直接挂在根节点，以兼容 get_node_or_null("DeckBadge"))
	deck_badge = Label.new()
	deck_badge.name = "DeckBadge"
	deck_badge.text = "🂠 牌堆: 0张"
	deck_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	deck_badge.add_theme_font_size_override("font_size", 10)
	deck_badge.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45))
	add_child(deck_badge)

	# 3. 第 4 回封门锁定遮罩 (玄武岩石门)
	seal_overlay = PanelContainer.new()
	seal_overlay.name = "SealStoneOverlay"
	seal_overlay.custom_minimum_size = CARD_SIZE
	seal_overlay.size = CARD_SIZE
	seal_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal_overlay.visible = false

	var seal_sb := StyleBoxFlat.new()
	seal_sb.bg_color = Color(0.08, 0.09, 0.12, 0.98) # 暗黑石质纹理
	seal_sb.border_color = Color(0.4, 0.45, 0.55, 0.9)
	seal_sb.set_border_width_all(2)
	seal_sb.set_corner_radius_all(6)
	seal_sb.shadow_color = Color(0, 0, 0, 0.8)
	seal_sb.shadow_size = 8
	seal_overlay.add_theme_stylebox_override("panel", seal_sb)

	var seal_m := MarginContainer.new()
	seal_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal_m.add_theme_constant_override("margin_left", 4)
	seal_m.add_theme_constant_override("margin_right", 4)
	seal_overlay.add_child(seal_m)

	seal_label = Label.new()
	seal_label.name = "LockedLabel"
	seal_label.text = "🔒\n玄武岩石门\n已封死"
	seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seal_label.add_theme_font_size_override("font_size", 11)
	seal_label.add_theme_color_override("font_color", Color(0.95, 0.3, 0.3))
	seal_m.add_child(seal_label)

	add_child(seal_overlay)

	# 4. 悬停交互响应区 (HoverHitArea)
	hover_hit_area = Control.new()
	hover_hit_area.name = "HoverHitArea"
	hover_hit_area.custom_minimum_size = CARD_SIZE
	hover_hit_area.size = CARD_SIZE
	hover_hit_area.mouse_filter = Control.MOUSE_FILTER_PASS
	hover_hit_area.mouse_entered.connect(_on_mouse_entered)
	hover_hit_area.mouse_exited.connect(_on_mouse_exited)
	hover_hit_area.gui_input.connect(_on_gui_input)
	add_child(hover_hit_area)

## 外部初始化与配置
func setup(
	p_row: int,
	p_terrain_id: StringName,
	p_deck_count: int = 0,
	p_is_sealed: bool = false,
	p_has_dynamic: bool = false
) -> void:
	row_index = p_row
	terrain_id = p_terrain_id
	remaining_deck_count = p_deck_count
	is_sealed = p_is_sealed
	has_dynamic_deck = p_has_dynamic
	_build_ui_if_needed()
	_update_view()

## 动态设置牌堆剩余数量
func set_deck_count(count: int) -> void:
	remaining_deck_count = count
	_build_ui_if_needed()
	_update_view()

## 设置封门锁定状态
func set_sealed(sealed: bool, animate: bool = false) -> void:
	is_sealed = sealed
	_build_ui_if_needed()
	if animate and sealed:
		play_seal_gate_animation()
	else:
		_update_view()

## 更新地貌信息
func update_terrain(p_terrain_id: StringName, p_deck_count: int, animate: bool = false) -> void:
	if animate:
		play_flip_transition(p_terrain_id, p_deck_count)
	else:
		terrain_id = p_terrain_id
		remaining_deck_count = p_deck_count
		_build_ui_if_needed()
		_update_view()

## 动态刷新视图与兼容文本
func _update_view() -> void:
	_build_ui_if_needed()
	if card_base == null:
		return

	var key: String = _resolve_key(terrain_id)
	var spec: Dictionary = TERRAIN_VISUALS.get(key, TERRAIN_VISUALS["camp"])

	var title_str: String = spec.get("title", "【%s】" % spec["name"])
	var rule_str: String = spec["rule_short"]
	var detail_str: String = spec.get("detail", "")
	var accent: Color = spec["accent_color"]

	terrain_title.text = spec["name"]
	difficulty_stars.text = spec["stars"]
	rune_icon.text = spec["symbol"]
	rule_short_label.text = rule_str

	terrain_title.add_theme_color_override("font_color", accent)
	rune_icon.add_theme_color_override("font_color", accent)
	rule_short_label.add_theme_color_override("font_color", Color(0.85, 0.88, 0.95))

	# 兼容 Label 自身的 text 属性 (满足既有单元测试 contains 判断)
	if is_sealed:
		text = "%s (封印)\n%s" % [title_str, rule_str]
		tooltip_text = "🔒 玄武岩石门已封死"
	elif has_dynamic_deck or remaining_deck_count > 0:
		text = "%s\n%s" % [title_str, rule_str]
		tooltip_text = detail_str
	else:
		text = "%s\n%s\n%s" % [title_str, rule_str, detail_str]
		tooltip_text = ""

	# 卡面底板样式
	var sb := StyleBoxFlat.new()
	sb.bg_color = spec["bg_color"]
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 2)
	card_base.add_theme_stylebox_override("panel", sb)

	# 牌堆角标表现
	if deck_badge:
		if is_sealed:
			deck_badge.text = "🔒 已封印"
			deck_badge.visible = true
			deck_badge.add_theme_color_override("font_color", Color(0.7, 0.4, 0.4))
		elif has_dynamic_deck or remaining_deck_count > 0:
			deck_badge.visible = true
			if remaining_deck_count > 0:
				deck_badge.text = "🂠 牌堆: %d张" % remaining_deck_count
				deck_badge.add_theme_color_override("font_color", Color(0.96, 0.82, 0.35))
			else:
				deck_badge.text = "🂠 最终回"
				deck_badge.add_theme_color_override("font_color", Color(0.95, 0.5, 0.3))
		else:
			deck_badge.visible = false

	# 封门展示
	if is_sealed:
		seal_overlay.visible = true
		seal_label.text = "🔒\n玄武岩石门\n已封死"
	else:
		seal_overlay.visible = false

	if stack_shadows:
		stack_shadows.queue_redraw()

func _resolve_key(id_val: Variant) -> String:
	var s := String(id_val).to_lower().strip_edges()
	if s.begins_with("terrain_"):
		s = s.substr(8)
	return s

## 卡背偏移阴影自绘 (动态渲染 1~3 层卡背偏移阴影)
func _on_stack_shadows_draw() -> void:
	if not has_dynamic_deck or remaining_deck_count <= 0 or is_sealed:
		return

	var layers: int = clampi(remaining_deck_count, 1, 3)
	for i in range(layers, 0, -1):
		var offset := Vector2(i * 3.0, i * 3.0)
		var rect := Rect2(offset, CARD_SIZE)
		stack_shadows.draw_rect(rect, Color(0.04, 0.05, 0.07, 0.65), true)
		stack_shadows.draw_rect(rect, Color(0.96, 0.62, 0.04, 0.25), false, 1.0)

## 播放翻牌/滑出动效 (清行地貌突变转场)
func play_flip_transition(new_terrain_id: StringName, new_count: int) -> void:
	if transition_tween and transition_tween.is_valid():
		transition_tween.kill()

	terrain_transition_started.emit(row_index)

	pivot_offset = CARD_SIZE * 0.5
	transition_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	transition_tween.tween_property(self, "scale:x", 0.0, 0.15)
	
	transition_tween.tween_callback(func():
		terrain_id = new_terrain_id
		remaining_deck_count = new_count
		_update_view()
	)

	transition_tween.chain().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	transition_tween.tween_property(self, "scale:x", 1.0, 0.18)

## 播放石门落下演出
func play_seal_gate_animation() -> void:
	seal_overlay.visible = true
	seal_overlay.position = Vector2(0, -CARD_SIZE.y)
	
	if transition_tween and transition_tween.is_valid():
		transition_tween.kill()

	transition_tween = create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	transition_tween.tween_property(seal_overlay, "position", Vector2.ZERO, 0.25)
	transition_tween.tween_callback(func():
		_update_view()
		row_locked_animation_finished.emit(row_index)
	)

## 构建当前场地的 TooltipData
func build_tooltip_data() -> TooltipData:
	var data := TooltipData.build_terrain_tooltip_data(
		String(terrain_id),
		remaining_deck_count,
		is_sealed
	)
	data.source_node = self
	return data

func _on_mouse_entered() -> void:
	inspect_requested.emit(build_tooltip_data())

func _on_mouse_exited() -> void:
	inspect_canceled.emit()

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		slot_clicked.emit(row_index)

func _make_custom_tooltip(_for_text: String) -> Object:
	# 抑制 Godot 原生黑底小框，交由 UniversalHoverTooltip 统管，杜绝双重提示叠罗汉
	var dummy := Control.new()
	dummy.visible = false
	dummy.custom_minimum_size = Vector2.ZERO
	return dummy
