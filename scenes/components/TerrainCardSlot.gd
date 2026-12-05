# 实体场地卡插槽 (TerrainCardSlot)
# 严格遵循 docs/designer/Board_Hover_Tips_And_Terrain_System_PRD.md 定本规范
# 继承 Label，兼容既有 UI 节点断言与文本读取，同时具备完整的实体卡牌化层级、图腾与动效
class_name TerrainCardSlot
extends Label

signal inspect_requested(data: TooltipData)
signal inspect_canceled()
signal terrain_transition_started(row: int)
signal row_locked_animation_finished(row: int)
signal slot_clicked(row_index: int)

const CARD_SIZE := Vector2(97, 136)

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
var _art_illust_rect: TextureRect = null
var _content_margin: MarginContainer = null
var _content_vbox: VBoxContainer = null
var _shadow_panel: Panel = null

var transition_tween: Tween = null
var _tween_group: TweenGroup = TweenGroup.new()

func _exit_tree() -> void:
	_tween_group.kill_all()
	transition_tween = null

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
	add_theme_color_override("font_color", ThemeStyles.COLOR_TRANSPARENT) # 将自身的背景文字设为透明，视觉完全由子卡面渲染

	# 1. 卡背叠放厚度阴影渲染层 (自绘)
	stack_shadows = Control.new()
	stack_shadows.name = "StackShadows"
	stack_shadows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack_shadows.draw.connect(_on_stack_shadows_draw)
	add_child(stack_shadows)

	# 2. 实体卡面容器（底层柔和投影 + 微圆角裁切）
	_shadow_panel = Panel.new()
	_shadow_panel.name = "ArtTerrainShadowLayer"
	_shadow_panel.custom_minimum_size = CARD_SIZE
	_shadow_panel.size = CARD_SIZE
	_shadow_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh_sb := StyleBoxFlat.new()
	sh_sb.bg_color = Color(0, 0, 0, 0)
	sh_sb.set_corner_radius_all(5)
	sh_sb.shadow_color = Color(0, 0, 0, 0.40)
	sh_sb.shadow_size = 7
	sh_sb.shadow_offset = Vector2(0, 4)
	_shadow_panel.add_theme_stylebox_override("panel", sh_sb)
	add_child(_shadow_panel)

	card_base = PanelContainer.new()
	card_base.name = "CardBase"
	card_base.custom_minimum_size = CARD_SIZE
	card_base.size = CARD_SIZE
	card_base.clip_contents = true
	card_base.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	card_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card_base)

	_art_illust_rect = TextureRect.new()
	_art_illust_rect.name = "ArtTerrainIllustLayer"
	_art_illust_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_illust_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_art_illust_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_illust_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_art_illust_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art_illust_rect.visible = false
	card_base.add_child(_art_illust_rect)

	_content_margin = MarginContainer.new()
	_content_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_margin.add_theme_constant_override("margin_left", 6)
	_content_margin.add_theme_constant_override("margin_top", 6)
	_content_margin.add_theme_constant_override("margin_right", 6)
	_content_margin.add_theme_constant_override("margin_bottom", 6)
	card_base.add_child(_content_margin)

	_content_vbox = VBoxContainer.new()
	_content_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_content_vbox.add_theme_constant_override("separation", 3)
	_content_margin.add_child(_content_vbox)

	var vbox := _content_vbox

	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 3)
	vbox.add_child(title_row)

	terrain_title = Label.new()
	terrain_title.name = "TerrainTitle"
	terrain_title.text = tr(LocalizationKeys.UI_TERRAIN_DEFAULT_NAME)
	terrain_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	terrain_title.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	title_row.add_child(terrain_title)

	difficulty_stars = Label.new()
	difficulty_stars.name = "DifficultyStars"
	difficulty_stars.text = "✦✦✦"
	difficulty_stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	difficulty_stars.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
	difficulty_stars.add_theme_color_override("font_color", ThemeStyles.COLOR_ACCENT_AMBER)
	title_row.add_child(difficulty_stars)

	var rule_row := HBoxContainer.new()
	rule_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rule_row.add_theme_constant_override("separation", 3)
	vbox.add_child(rule_row)

	rune_icon = Label.new()
	rune_icon.name = "RuneIcon"
	rune_icon.text = "▲ 1 ↗ 9"
	rune_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rune_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rune_icon.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	rule_row.add_child(rune_icon)

	rule_short_label = Label.new()
	rule_short_label.name = "RuleShort"
	rule_short_label.text = ""
	rule_short_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rule_short_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
	rule_row.add_child(rule_short_label)

	# 牌堆角标 (直接挂在根节点，以兼容 get_node_or_null("DeckBadge"))
	deck_badge = Label.new()
	deck_badge.name = "DeckBadge"
	deck_badge.text = tr(LocalizationKeys.UI_TERRAIN_DECK_COUNT_FMT) % 0
	deck_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	deck_badge.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
	deck_badge.add_theme_color_override("font_color", ThemeStyles.COLOR_HIGHLIGHT_SELECT)
	add_child(deck_badge)

	# 3. 第 4 回封门锁定遮罩 (玄武岩石门)
	seal_overlay = PanelContainer.new()
	seal_overlay.name = "SealStoneOverlay"
	seal_overlay.custom_minimum_size = CARD_SIZE
	seal_overlay.size = CARD_SIZE
	seal_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal_overlay.visible = false

	var seal_sb := ThemeStyles.make_flat_style(ThemeStyles.COLOR_SURFACE_OBSIDIAN, ThemeStyles.COLOR_SLATE_SLEEP_BORDER, ThemeStyles.RADIUS_MD, 2)
	seal_sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL_DARK
	seal_sb.shadow_size = 8
	seal_overlay.add_theme_stylebox_override("panel", seal_sb)

	var seal_m := MarginContainer.new()
	seal_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal_m.add_theme_constant_override("margin_left", 4)
	seal_m.add_theme_constant_override("margin_right", 4)
	seal_overlay.add_child(seal_m)

	seal_label = Label.new()
	seal_label.name = "LockedLabel"
	seal_label.text = tr(LocalizationKeys.UI_TERRAIN_SEAL_OVERLAY)
	seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seal_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
	seal_label.add_theme_color_override("font_color", ThemeStyles.COLOR_STATUS_DANGER)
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
	var spec: Dictionary = TerrainDatabase.get_visual_config(key)
	if spec.is_empty():
		spec = TerrainDatabase.get_visual_config(&"camp")

	var name_str: String = spec.get("name", String(terrain_id))
	var title_str: String = spec.get("title", "【%s】" % name_str)
	var rule_str: String = spec.get("rule_short", "")
	var detail_str: String = spec.get("detail", "")
	var accent: Color = spec.get("accent_color", ThemeStyles.COLOR_ACCENT_AMBER)

	terrain_title.text = name_str
	difficulty_stars.text = spec.get("stars", "✦")
	rune_icon.text = spec.get("symbol", "")
	rule_short_label.text = rule_str

	var terrain_tex := ArtCatalog.get_terrain_illustration_texture(terrain_id)
	var base_tex := terrain_tex if terrain_tex != null else ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_TERRAIN_DECK_BASE)
	var has_art := base_tex != null

	if _art_illust_rect != null:
		_art_illust_rect.texture = base_tex
		_art_illust_rect.visible = has_art
		_art_illust_rect.modulate = Color.WHITE

	# 兼容 Label 自身的 text 属性 (满足既有单元测试 contains 判断)
	if is_sealed:
		text = tr(LocalizationKeys.UI_TERRAIN_SEALED_FMT) % [title_str, rule_str]
		tooltip_text = tr(LocalizationKeys.UI_TERRAIN_SEALED_TOOLTIP)
	elif has_dynamic_deck or remaining_deck_count > 0:
		text = "%s\n%s" % [title_str, rule_str]
		tooltip_text = detail_str
	else:
		text = "%s\n%s\n%s" % [title_str, rule_str, detail_str]
		tooltip_text = ""

	# 卡面底板样式：有插画时移除外部亮橙粗边框与压暗遮罩，原样展示 D-51 米白边框 + 微圆角裁切
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(5)
	if has_art:
		# 注意：card_base 启用了 CLIP_CHILDREN_AND_DRAW 实现圆角裁切，
		# 父节点 StyleBoxFlat 必须保留不透明底色作为裁切遮罩，否则子节点会被全部裁空。
		sb.bg_color = ThemeStyles.COLOR_MINERAL_IVORY
		sb.set_border_width_all(0)
	else:
		sb.bg_color = spec.get("bg_color", ThemeStyles.COLOR_TERRAIN_DEFAULT_BG)
		sb.border_color = accent
		sb.set_border_width_all(2)
		sb.shadow_color = ThemeStyles.COLOR_SHADOW_CARD_STRONG
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0, 2)
	card_base.add_theme_stylebox_override("panel", sb)

	# 严格遵守 D-51「上画下字」分区：有插画时全部文字收进下部 25% 象牙米白留白区
	if _content_margin != null and _content_vbox != null:
		if has_art:
			_content_margin.add_theme_constant_override("margin_left", 6)
			_content_margin.add_theme_constant_override("margin_right", 6)
			_content_margin.add_theme_constant_override("margin_top", 104)
			_content_margin.add_theme_constant_override("margin_bottom", 6)
			_content_vbox.add_theme_constant_override("separation", 0)
			terrain_title.add_theme_font_override("font", ThemeStyles.get_serif_font_cn())
			terrain_title.add_theme_font_size_override("font_size", 9)
			terrain_title.add_theme_color_override("font_color", ThemeStyles.COLOR_MINERAL_INK)
			difficulty_stars.add_theme_font_size_override("font_size", 7)
			difficulty_stars.add_theme_color_override("font_color", ThemeStyles.COLOR_MINERAL_RED)
			rune_icon.add_theme_font_override("font", ThemeStyles.get_serif_font_display())
			rune_icon.add_theme_font_size_override("font_size", 8)
			rune_icon.add_theme_color_override("font_color", ThemeStyles.COLOR_MINERAL_INK)
			rule_short_label.add_theme_font_override("font", ThemeStyles.get_serif_font_cn())
			rule_short_label.add_theme_font_size_override("font_size", 7)
			rule_short_label.add_theme_color_override("font_color", ThemeStyles.COLOR_MINERAL_INK)
		else:
			_content_margin.add_theme_constant_override("margin_left", 6)
			_content_margin.add_theme_constant_override("margin_right", 6)
			_content_margin.add_theme_constant_override("margin_top", 6)
			_content_margin.add_theme_constant_override("margin_bottom", 6)
			_content_vbox.add_theme_constant_override("separation", 3)
			terrain_title.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
			terrain_title.add_theme_color_override("font_color", accent)
			difficulty_stars.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
			difficulty_stars.add_theme_color_override("font_color", ThemeStyles.COLOR_ACCENT_AMBER)
			rune_icon.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
			rune_icon.add_theme_color_override("font_color", accent)
			rule_short_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
			rule_short_label.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)

	# 牌堆角标表现
	if deck_badge:
		if is_sealed:
			deck_badge.text = tr(LocalizationKeys.UI_TERRAIN_SEALED_BADGE)
			deck_badge.visible = true
			deck_badge.add_theme_color_override("font_color", ThemeStyles.COLOR_TERRAIN_SEAL_BADGE)
		elif has_dynamic_deck or remaining_deck_count > 0:
			deck_badge.visible = true
			if remaining_deck_count > 0:
				deck_badge.text = tr(LocalizationKeys.UI_TERRAIN_DECK_COUNT_FMT) % remaining_deck_count
				deck_badge.add_theme_color_override("font_color", ThemeStyles.COLOR_HIGHLIGHT_SELECT)
			else:
				deck_badge.text = tr(LocalizationKeys.UI_TERRAIN_FINAL_ROUND)
				deck_badge.add_theme_color_override("font_color", ThemeStyles.COLOR_TERRAIN_FINAL_BADGE)
		else:
			deck_badge.visible = false

	# 封门展示
	if is_sealed:
		seal_overlay.visible = true
		seal_label.text = tr(LocalizationKeys.UI_TERRAIN_SEAL_OVERLAY)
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
		stack_shadows.draw_rect(rect, ThemeStyles.COLOR_TERRAIN_STACK_FILL, true)
		stack_shadows.draw_rect(rect, ThemeStyles.COLOR_SEPARATOR_GOLD, false, 1.0)

## 播放翻牌/滑出动效 (清行地貌突变转场)
func play_flip_transition(new_terrain_id: StringName, new_count: int) -> void:
	_tween_group.kill_tag(&"transition")
	transition_tween = null

	terrain_transition_started.emit(row_index)

	pivot_offset = CARD_SIZE * 0.5
	if not is_inside_tree() or _tween_group.is_reduce_motion():
		terrain_id = new_terrain_id
		remaining_deck_count = new_count
		_update_view()
		scale = Vector2.ONE
		return

	transition_tween = _tween_group.create_tween(self, &"transition")
	if transition_tween == null:
		terrain_id = new_terrain_id
		remaining_deck_count = new_count
		_update_view()
		return
	transition_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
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
	_tween_group.kill_tag(&"transition")
	transition_tween = null

	if not is_inside_tree() or _tween_group.is_reduce_motion():
		seal_overlay.position = Vector2.ZERO
		_update_view()
		row_locked_animation_finished.emit(row_index)
		return

	seal_overlay.position = Vector2(0, -CARD_SIZE.y)
	transition_tween = _tween_group.create_tween(self, &"transition")
	if transition_tween == null:
		seal_overlay.position = Vector2.ZERO
		_update_view()
		row_locked_animation_finished.emit(row_index)
		return
	transition_tween.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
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
