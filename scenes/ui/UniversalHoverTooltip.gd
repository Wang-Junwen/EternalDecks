# 通用悬浮检视组件 (UniversalHoverTooltip)
# 严格遵循 docs/designer/PRD_Task_73_Eternal_Card_And_Tips_Redesign.md 与 SPEC-UX-20261123-02 定本规范
# 核心基调：零滚动条铁律、双模态动态自适应（轻量化常规Tips vs 420x520大版面永恒者图鉴Tips）
class_name UniversalHoverTooltip
extends PanelContainer

# 视觉规范色板 (极简雅致桌游印刷与深邃石板质感，全部收敛至 ThemeStyles 语义色)
const COLOR_BG_COMPACT := ThemeStyles.COLOR_SURFACE_DEEP
const COLOR_BG_ETERNAL := ThemeStyles.COLOR_SURFACE_OBSIDIAN
const COLOR_BORDER_GOLD := ThemeStyles.COLOR_ACCENT_AMBER
const COLOR_TITLE_DEFAULT := ThemeStyles.COLOR_ACCENT_AMBER
const COLOR_SUBTITLE := ThemeStyles.COLOR_TEXT_SECONDARY
const COLOR_FOOTER := ThemeStyles.COLOR_TEXT_MUTED
const COLOR_SEPARATOR := ThemeStyles.COLOR_SEPARATOR_GOLD

# 尺寸 Token - 常规紧凑模式
const MIN_WIDTH: float = 240.0
const MAX_WIDTH: float = 260.0
const CONTENT_WIDTH: float = 244.0

# 尺寸 Token - 永恒者大版面图鉴模式 (PRD Task #73 定本)
const ETERNAL_WIDTH: float = 420.0
const ETERNAL_MIN_HEIGHT: float = 520.0

const SCREEN_MARGIN: float = 10.0
const MOUSE_OFFSET_X: float = 15.0
const MOUSE_OFFSET_Y: float = 10.0

# 交互参数
const HOVER_DELAY: float = 0.20 # 0.2s 悬停防抖
const FADE_IN_TIME: float = 0.12
const FADE_OUT_TIME: float = 0.12

# 节点引用
var margin_container: MarginContainer
var root_vbox: VBoxContainer
var header_hbox: HBoxContainer
var title_label: Label
var tag_badge: PanelContainer
var tag_label: Label
var subtitle_label: Label
var separator1: HSeparator
var sections_container: VBoxContainer
var separator2: HSeparator
var footer_label: Label

# 定时器与动效 Tween
var hover_timer: Timer
var pending_data: TooltipData = null
var pending_mouse_pos: Vector2 = Vector2.ZERO
var fade_tween: Tween = null
var _tween_group: TweenGroup = TweenGroup.new()
var current_data: TooltipData = null
var is_eternal_mode: bool = false

func _exit_tree() -> void:
	_tween_group.kill_all()
	fade_tween = null

func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(MIN_WIDTH, 0)
	clip_contents = true
	z_index = 100

func _ready() -> void:
	_build_ui_if_needed()
	_apply_visual_styles()
	_ensure_all_mouse_filters_ignored(self)

func _ensure_all_mouse_filters_ignored(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ensure_all_mouse_filters_ignored(child)

func _build_ui_if_needed() -> void:
	if margin_container != null:
		return

	hover_timer = Timer.new()
	hover_timer.name = "HoverTimer"
	hover_timer.one_shot = true
	hover_timer.wait_time = HOVER_DELAY
	hover_timer.timeout.connect(_on_hover_timer_timeout)
	add_child(hover_timer)

	margin_container = MarginContainer.new()
	margin_container.name = "MarginContainer"
	margin_container.add_theme_constant_override("margin_left", 8)
	margin_container.add_theme_constant_override("margin_top", 4)
	margin_container.add_theme_constant_override("margin_right", 8)
	margin_container.add_theme_constant_override("margin_bottom", 4)
	add_child(margin_container)

	root_vbox = VBoxContainer.new()
	root_vbox.name = "RootVBox"
	root_vbox.add_theme_constant_override("separation", 1)
	margin_container.add_child(root_vbox)

	header_hbox = HBoxContainer.new()
	header_hbox.name = "HeaderHBox"
	header_hbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	root_vbox.add_child(header_hbox)

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.text = tr(LocalizationKeys.UI_TOOLTIP_DEFAULT_TITLE)
	title_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
	title_label.add_theme_color_override("font_color", COLOR_TITLE_DEFAULT)
	header_hbox.add_child(title_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_hbox.add_child(spacer)

	tag_badge = PanelContainer.new()
	tag_badge.name = "TagBadge"
	tag_label = Label.new()
	tag_label.name = "TagLabel"
	tag_label.text = tr(LocalizationKeys.UI_TOOLTIP_DEFAULT_TAG)
	tag_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
	tag_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_BADGE)
	var badge_margin := MarginContainer.new()
	badge_margin.add_theme_constant_override("margin_left", 4)
	badge_margin.add_theme_constant_override("margin_top", 1)
	badge_margin.add_theme_constant_override("margin_right", 4)
	badge_margin.add_theme_constant_override("margin_bottom", 1)
	badge_margin.add_child(tag_label)
	tag_badge.add_child(badge_margin)
	header_hbox.add_child(tag_badge)

	subtitle_label = Label.new()
	subtitle_label.name = "SubtitleLabel"
	subtitle_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
	subtitle_label.add_theme_color_override("font_color", COLOR_SUBTITLE)
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle_label.custom_minimum_size = Vector2(MIN_WIDTH - 20, 0)
	subtitle_label.visible = false
	root_vbox.add_child(subtitle_label)

	separator1 = HSeparator.new()
	separator1.name = "Separator1"
	separator1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(separator1)

	sections_container = VBoxContainer.new()
	sections_container.name = "SectionsContainer"
	sections_container.add_theme_constant_override("separation", 1)
	sections_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(sections_container)

	separator2 = HSeparator.new()
	separator2.name = "Separator2"
	separator2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	separator2.visible = false
	root_vbox.add_child(separator2)

	footer_label = Label.new()
	footer_label.name = "FooterLabel"
	footer_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
	footer_label.add_theme_color_override("font_color", COLOR_FOOTER)
	footer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer_label.custom_minimum_size = Vector2(CONTENT_WIDTH, 0)
	footer_label.visible = false
	root_vbox.add_child(footer_label)

func _apply_visual_styles(border_col: Color = COLOR_BORDER_GOLD, is_eternal: bool = false) -> void:
	var panel_sb := StyleBoxFlat.new()
	if is_eternal:
		panel_sb.bg_color = COLOR_BG_ETERNAL
		panel_sb.border_color = border_col
		panel_sb.set_border_width_all(2)
		panel_sb.set_corner_radius_all(ThemeStyles.RADIUS_LG)
		panel_sb.shadow_color = Color(border_col.r * 0.4, border_col.g * 0.4, border_col.b * 0.4, 0.45)
		panel_sb.shadow_size = 12
	else:
		panel_sb.bg_color = COLOR_BG_COMPACT
		panel_sb.border_color = border_col
		panel_sb.set_border_width_all(1)
		panel_sb.set_corner_radius_all(ThemeStyles.RADIUS_LG)
		panel_sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL
		panel_sb.shadow_size = 10

	panel_sb.shadow_offset = Vector2(0, 3)
	add_theme_stylebox_override("panel", panel_sb)

	var sep_sb := StyleBoxLine.new()
	sep_sb.color = Color(border_col.r, border_col.g, border_col.b, 0.3)
	sep_sb.thickness = 1
	if separator1:
		separator1.add_theme_stylebox_override("separator", sep_sb)
	if separator2:
		separator2.add_theme_stylebox_override("separator", sep_sb)

## 外部请求悬停提示：防抖延迟触发
func request_tooltip(data: TooltipData, mouse_pos: Vector2 = Vector2.ZERO) -> void:
	if data == null:
		cancel_tooltip()
		return
	_build_ui_if_needed()
	pending_data = data
	if mouse_pos == Vector2.ZERO:
		pending_mouse_pos = get_viewport().get_mouse_position() if get_viewport() else Vector2.ZERO
	else:
		pending_mouse_pos = mouse_pos
	
	hover_timer.start(HOVER_DELAY)

## 取消悬停提示
func cancel_tooltip(immediate: bool = false) -> void:
	if hover_timer:
		hover_timer.stop()
	pending_data = null
	hide_tooltip(immediate)

func _on_hover_timer_timeout() -> void:
	if pending_data != null:
		display(pending_data, pending_mouse_pos)

## 判断是否为永恒者数据
func _resolve_eternal_spec(data: TooltipData) -> Dictionary:
	if data == null:
		return {}
	
	if data.has_meta("is_eternal") and data.get_meta("is_eternal"):
		var et_id = data.get_meta("eternal_id")
		return EternalDatabase.get_eternal(et_id)
		
	if data.source_node != null and "eternal_id" in data.source_node:
		return EternalDatabase.get_eternal(data.source_node.eternal_id)
		
	# 检查 title 是否包含 A-1 ~ C-4 代码
	var t: String = data.title.replace("【", "").replace("】", "").strip_edges()
	for code in ["A-1", "A-2", "A-3", "A-4", "B-1", "B-2", "B-3", "B-4", "C-1", "C-2", "C-3", "C-4"]:
		if t.begins_with(code) or t.contains(" " + code) or t.contains(code + " "):
			return EternalDatabase.get_eternal(code)
			
	# 检查神明名称
	for name_key in ["凤凰", "美人鱼", "国王", "妖精", "幽灵", "骷髅", "女巫", "吸血鬼", "美杜莎", "米诺陶", "克拉肯", "木乃伊"]:
		if t.contains(name_key):
			return EternalDatabase.get_eternal(name_key)
			
	return {}

## 立即展示指定 TooltipData
func display(data: TooltipData, global_mouse_pos: Vector2 = Vector2.ZERO) -> void:
	if data == null:
		return
	_build_ui_if_needed()
	current_data = data

	var et_spec := _resolve_eternal_spec(data)
	is_eternal_mode = not et_spec.is_empty()

	if is_eternal_mode:
		_display_enhanced_eternal(data, et_spec, global_mouse_pos)
	else:
		_display_compact(data, global_mouse_pos)

## 渲染永恒者大版面图鉴 Tips (PRD Task #73 定本规范)
func _display_enhanced_eternal(data: TooltipData, et_spec: Dictionary, global_mouse_pos: Vector2) -> void:
	var group: Variant = et_spec.get("group", EternalDatabase.GROUP_A)
	var grp_color: Color = ThemeStyles.get_group_color(group)
	var grp_name: String = EternalDatabase.get_group_name(group)
	var code_str: String = et_spec.get("code", "A-1")
	var et_name: String = et_spec.get("name", "")
	var totem: String = EternalCardView.get_totem_icon(et_spec.get("id", ""))

	# 1. 内边距扩容与宽度锁定 (锁定 420px 宽度基准，防止 autowrap 垂直暴涨)
	margin_container.add_theme_constant_override("margin_left", 14)
	margin_container.add_theme_constant_override("margin_top", 12)
	margin_container.add_theme_constant_override("margin_right", 14)
	margin_container.add_theme_constant_override("margin_bottom", 12)
	root_vbox.add_theme_constant_override("separation", 8)
	root_vbox.custom_minimum_size = Vector2(ETERNAL_WIDTH - 28.0, 0)

	# 2. 顶栏标题 (22sp 阵营色 + 阴影)
	title_label.text = "%s %s" % [totem, et_name]
	title_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_HEADING)
	title_label.add_theme_color_override("font_color", grp_color)
	title_label.add_theme_color_override("font_shadow_color", Color(grp_color.r * 0.3, grp_color.g * 0.3, grp_color.b * 0.3, 0.8))
	title_label.add_theme_constant_override("shadow_offset_x", 1)
	title_label.add_theme_constant_override("shadow_offset_y", 2)

	# 3. 标签徽章 (同组同色)
	tag_label.text = tr(LocalizationKeys.UI_TOOLTIP_ETERNAL_TAG_FMT) % [String(group), grp_name, code_str]
	tag_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
	tag_label.add_theme_color_override("font_color", grp_color)
	
	var badge_sb := ThemeStyles.make_flat_style(
		Color(grp_color, 0.16),
		Color(grp_color, 0.7),
		ThemeStyles.RADIUS_MD,
		1
	)
	tag_badge.add_theme_stylebox_override("panel", badge_sb)
	tag_badge.visible = true

	# 副标题隐藏
	subtitle_label.visible = false

	# 4. 外边框应用阵营色
	_apply_visual_styles(grp_color, true)

	# 5. 清理旧区块
	for child in sections_container.get_children():
		sections_container.remove_child(child)
		child.free()

	# --------------------------------------------------------------------------
	# 模块 1: 【全场神威诅咒】
	# --------------------------------------------------------------------------
	var curse_box := VBoxContainer.new()
	curse_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	curse_box.add_theme_constant_override("separation", 3)

	var curse_header := Label.new()
	curse_header.text = tr(LocalizationKeys.UI_TOOLTIP_ETERNAL_CURSE_HEADER)
	curse_header.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_SUBTITLE)
	curse_header.add_theme_color_override("font_color", ThemeStyles.COLOR_HIGHLIGHT_SELECT)
	curse_box.add_child(curse_header)

	var curse_rule_label := Label.new()
	var rule_text: String = et_spec.get("curse_rule", tr(LocalizationKeys.UI_TOOLTIP_ETERNAL_CURSE_FALLBACK))
	curse_rule_label.text = "   ❌ %s" % rule_text
	curse_rule_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_SUBTITLE)
	curse_rule_label.add_theme_color_override("font_color", ThemeStyles.COLOR_STATUS_DANGER)
	curse_rule_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	curse_rule_label.custom_minimum_size = Vector2(ETERNAL_WIDTH - 40.0, 0)
	curse_box.add_child(curse_rule_label)

	var curse_desc_label := Label.new()
	curse_desc_label.text = "   \"%s\"" % et_spec.get("curse_description", tr(LocalizationKeys.UI_TOOLTIP_ETERNAL_CURSE_DESC_FALLBACK))
	curse_desc_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
	curse_desc_label.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)
	curse_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	curse_desc_label.custom_minimum_size = Vector2(ETERNAL_WIDTH - 40.0, 0)
	curse_box.add_child(curse_desc_label)

	sections_container.add_child(curse_box)

	# 分割线
	var mid_sep1 := HSeparator.new()
	mid_sep1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sep_sb1 := StyleBoxLine.new()
	sep_sb1.color = Color(grp_color, 0.25)
	sep_sb1.thickness = 1
	mid_sep1.add_theme_stylebox_override("separator", sep_sb1)
	sections_container.add_child(mid_sep1)

	# --------------------------------------------------------------------------
	# 模块 2: 【专属 8 张牌库清单】 (DeckGridVisualizer)
	# --------------------------------------------------------------------------
	var deck_box := VBoxContainer.new()
	deck_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deck_box.add_theme_constant_override("separation", 6)

	var deck_header := Label.new()
	deck_header.text = tr(LocalizationKeys.UI_TOOLTIP_ETERNAL_DECK_HEADER)
	deck_header.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_SUBTITLE)
	deck_header.add_theme_color_override("font_color", grp_color)
	deck_box.add_child(deck_header)

	# 2x4 网格
	var grid := GridContainer.new()
	grid.name = "DeckGridVisualizer"
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var deck_items := EternalDatabase.get_deck_spec(et_spec.get("id", ""))
	for item in deck_items:
		var cell := PanelContainer.new()
		cell.custom_minimum_size = Vector2(88, 38)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var sec_hex: String = String(item.get("secondary_color_hex", ""))
		var is_dual_cell := not sec_hex.is_empty()
		var cell_sb := StyleBoxFlat.new()
		cell_sb.bg_color = Color(item["color_hex"])
		cell_sb.set_corner_radius_all(ThemeStyles.RADIUS_SM)
		if item["is_rare"]:
			cell_sb.border_color = ThemeStyles.COLOR_ACCENT_AMBER
			cell_sb.set_border_width_all(2)
		elif item["is_ability"]:
			cell_sb.border_color = grp_color
			cell_sb.set_border_width_all(2)
		cell.add_theme_stylebox_override("panel", cell_sb)

		if is_dual_cell:
			cell.clip_contents = true
			var dual_fill := Control.new()
			dual_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var col_a := Color(item["color_hex"])
			var col_b := Color(sec_hex)
			dual_fill.draw.connect(func() -> void:
				var sz := dual_fill.size
				dual_fill.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(sz.x, 0), Vector2(0, sz.y)]), col_a)
				dual_fill.draw_colored_polygon(PackedVector2Array([Vector2(sz.x, 0), sz, Vector2(0, sz.y)]), col_b)
			)
			cell.add_child(dual_fill)

		var cell_lbl := Label.new()
		cell_lbl.text = item["label"]
		cell_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cell_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_BODY)
		if item["is_rare"]:
			cell_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_HIGHLIGHT_SELECT)
		else:
			cell_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_BADGE)
		cell_lbl.add_theme_color_override("font_shadow_color", ThemeStyles.COLOR_SHADOW_TEXT)
		cell_lbl.add_theme_constant_override("shadow_offset_x", 1)
		cell_lbl.add_theme_constant_override("shadow_offset_y", 1)
		cell.add_child(cell_lbl)

		grid.add_child(cell)

	deck_box.add_child(grid)

	# 专属能力卡解说
	var ability_name: String = et_spec.get("ability_name", "")
	var ability_desc: String = et_spec.get("ability_desc", "")
	if not ability_name.is_empty():
		var ab_lbl := Label.new()
		ab_lbl.text = tr(LocalizationKeys.UI_TOOLTIP_ETERNAL_ABILITY_FMT) % [ability_name, ability_desc]
		ab_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
		ab_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)
		ab_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ab_lbl.custom_minimum_size = Vector2(ETERNAL_WIDTH - 40.0, 0)
		deck_box.add_child(ab_lbl)

	sections_container.add_child(deck_box)

	# 底部提示
	var jewel_need: String = et_spec.get("jewel_need", tr(LocalizationKeys.UI_TOOLTIP_ETERNAL_JEWEL_FALLBACK))
	footer_label.text = tr(LocalizationKeys.UI_TOOLTIP_ETERNAL_FOOTER_FMT) % jewel_need
	footer_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
	footer_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
	footer_label.custom_minimum_size = Vector2(ETERNAL_WIDTH - 28, 0)
	footer_label.visible = true
	separator2.visible = true

	_ensure_all_mouse_filters_ignored(self)

	# 尺寸强制锁定为永恒者大版面
	custom_minimum_size = Vector2(ETERNAL_WIDTH, ETERNAL_MIN_HEIGHT)
	reset_size()
	if size.x < ETERNAL_WIDTH:
		size.x = ETERNAL_WIDTH
	if size.y < ETERNAL_MIN_HEIGHT:
		size.y = ETERNAL_MIN_HEIGHT

	_finish_display(global_mouse_pos, size)

## 渲染普通轻量紧凑 Tips
func _display_compact(data: TooltipData, global_mouse_pos: Vector2) -> void:
	# 恢复紧凑内边距与紧凑行距及宽度
	margin_container.add_theme_constant_override("margin_left", 8)
	margin_container.add_theme_constant_override("margin_top", 4)
	margin_container.add_theme_constant_override("margin_right", 8)
	margin_container.add_theme_constant_override("margin_bottom", 4)
	root_vbox.add_theme_constant_override("separation", 1)
	root_vbox.custom_minimum_size = Vector2(CONTENT_WIDTH, 0)
	sections_container.add_theme_constant_override("separation", 1)

	# 1. 填充标题与颜色 (优先使用语义 Token)
	var resolved_header_color: Color = ThemeStyles.resolve_color(data.header_color_token, data.header_color)
	title_label.text = data.title
	title_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
	title_label.add_theme_color_override("font_color", resolved_header_color)
	title_label.remove_theme_color_override("font_shadow_color")

	# 2. 填充副标题
	if not data.subtitle.is_empty():
		subtitle_label.text = data.subtitle
		subtitle_label.visible = true
	else:
		subtitle_label.visible = false

	# 3. 填充标签徽章 (优先使用语义 Token)
	if not data.tag_text.is_empty():
		var resolved_tag_color: Color = ThemeStyles.resolve_color(data.tag_color_token, data.tag_color)
		tag_label.text = data.tag_text
		tag_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
		tag_label.add_theme_color_override("font_color", resolved_tag_color)
		var badge_sb := ThemeStyles.make_flat_style(
			Color(resolved_tag_color, 0.18),
			Color(resolved_tag_color, 0.6),
			ThemeStyles.RADIUS_MD,
			1
		)
		tag_badge.add_theme_stylebox_override("panel", badge_sb)
		tag_badge.visible = true
	else:
		tag_badge.visible = false

	_apply_visual_styles(COLOR_BORDER_GOLD, false)

	# 4. 动态构建区块 (sections)
	for child in sections_container.get_children():
		sections_container.remove_child(child)
		child.free()

	for sec in data.sections:
		var sec_title: String = sec.get("title", "")
		var sec_token: StringName = sec.get("color_token", &"")
		var sec_color: Color = ThemeStyles.resolve_color(sec_token, sec.get("color", COLOR_TITLE_DEFAULT))
		var sec_bbcode: String = sec.get("bbcode", "")

		var rtl := RichTextLabel.new()
		rtl.bbcode_enabled = true
		
		var display_title: String = sec_title
		if display_title.begins_with("⚡ 场地诅咒"):
			display_title = tr(LocalizationKeys.UI_TOOLTIP_PREFIX_CURSE_ACTIVE)
		elif display_title.begins_with("✓ 场地诅咒"):
			display_title = tr(LocalizationKeys.UI_TOOLTIP_PREFIX_CURSE_PURIFIED)
		elif display_title.begins_with("📜 专属 8 张牌库分布"):
			display_title = tr(LocalizationKeys.UI_TOOLTIP_PREFIX_DECK)
		elif display_title.begins_with("✨ 专属能力卡"):
			display_title = tr(LocalizationKeys.UI_TOOLTIP_PREFIX_ABILITY)

		if not display_title.is_empty() and not sec_bbcode.is_empty():
			var color_hex: String = sec_color.to_html(false)
			rtl.text = "[color=#%s][b]%s[/b][/color] %s" % [color_hex, display_title, sec_bbcode]
		elif not display_title.is_empty():
			var color_hex: String = sec_color.to_html(false)
			rtl.text = "[color=#%s][b]%s[/b][/color]" % [color_hex, display_title]
		else:
			rtl.text = sec_bbcode

		rtl.fit_content = true
		rtl.scroll_active = false
		rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rtl.custom_minimum_size = Vector2(CONTENT_WIDTH, 0)
		rtl.add_theme_font_size_override("normal_font_size", ThemeStyles.FONT_SIZE_MICRO)
		rtl.add_theme_font_size_override("bold_font_size", ThemeStyles.FONT_SIZE_MICRO)
		rtl.add_theme_font_size_override("italics_font_size", ThemeStyles.FONT_SIZE_MICRO)
		rtl.add_theme_font_size_override("bold_italics_font_size", ThemeStyles.FONT_SIZE_MICRO)
		rtl.add_theme_color_override("default_color", ThemeStyles.COLOR_LIGHT_TEXT)
		
		sections_container.add_child(rtl)

	# 5. 填充底部提示
	if not data.footer_hint.is_empty():
		footer_label.text = data.footer_hint
		footer_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
		footer_label.add_theme_color_override("font_color", COLOR_FOOTER)
		footer_label.custom_minimum_size = Vector2(CONTENT_WIDTH, 0)
		footer_label.visible = true
		separator2.visible = true
	else:
		footer_label.visible = false
		separator2.visible = false

	_ensure_all_mouse_filters_ignored(self)

	custom_minimum_size = Vector2(MIN_WIDTH, 0)
	reset_size()
	if size.x < MIN_WIDTH:
		size.x = MIN_WIDTH
	elif size.x > MAX_WIDTH:
		size.x = MAX_WIDTH
	if size.y > 180.0:
		size.y = 180.0

	_finish_display(global_mouse_pos, size)

func _finish_display(global_mouse_pos: Vector2, target_size: Vector2) -> void:
	var vp_size := Vector2(1920, 1080)
	if get_viewport():
		vp_size = get_viewport().get_visible_rect().size
		if global_mouse_pos == Vector2.ZERO:
			global_mouse_pos = get_viewport().get_mouse_position()

	var avoid_rect := _resolve_card_avoid_rect(vp_size)
	var target_pos: Vector2
	if avoid_rect.size.x > 1.0 and avoid_rect.size.y > 1.0:
		target_pos = calculate_avoiding_rect_position(avoid_rect, target_size, vp_size, 18.0)
	else:
		target_pos = calculate_smart_quadrant_position(global_mouse_pos, target_size, vp_size)
	global_position = target_pos

	_tween_group.kill_tag(&"fade")
	fade_tween = null

	visible = true
	if not is_inside_tree() or _tween_group.is_reduce_motion():
		modulate.a = 1.0
		scale = Vector2.ONE
		return

	scale = Vector2(0.96, 0.96)
	modulate.a = 0.0
	fade_tween = _tween_group.create_tween(self, &"fade")
	if fade_tween != null:
		fade_tween.set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		fade_tween.tween_property(self, "scale", Vector2.ONE, FADE_IN_TIME)
		fade_tween.tween_property(self, "modulate:a", 1.0, FADE_IN_TIME)

## 隐藏并快速淡出（模态弹窗/隐私遮罩激活时支持 immediate = true 立即清场）
func hide_tooltip(immediate: bool = false) -> void:
	_tween_group.kill_tag(&"fade")
	fade_tween = null

	if immediate or not is_inside_tree() or _tween_group.is_reduce_motion():
		visible = false
		modulate.a = 0.0
		current_data = null
		return

	if not visible:
		return

	fade_tween = _tween_group.create_tween(self, &"fade")
	if fade_tween != null:
		fade_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fade_tween.tween_property(self, "modulate:a", 0.0, FADE_OUT_TIME)
		fade_tween.tween_callback(_on_hide_tween_finished)

func _on_hide_tween_finished() -> void:
	visible = false
	current_data = null

# ==============================================================================
# 边缘自适应翻转防越界核心纯数学算法 (Edge Clamping & Flip Algorithm)
# ==============================================================================
static func calculate_clamped_position(
	mouse_pos: Vector2,
	tooltip_size: Vector2,
	viewport_size: Vector2 = Vector2(1920, 1080)
) -> Vector2:
	var res := Vector2.ZERO

	if mouse_pos.x + tooltip_size.x + MOUSE_OFFSET_X > viewport_size.x:
		res.x = mouse_pos.x - tooltip_size.x - MOUSE_OFFSET_X
	else:
		res.x = mouse_pos.x + MOUSE_OFFSET_X

	if res.x < SCREEN_MARGIN:
		res.x = SCREEN_MARGIN

	if mouse_pos.y + tooltip_size.y + MOUSE_OFFSET_Y > viewport_size.y:
		res.y = mouse_pos.y - tooltip_size.y - MOUSE_OFFSET_Y
	else:
		res.y = mouse_pos.y + MOUSE_OFFSET_Y

	if res.y < SCREEN_MARGIN:
		res.y = SCREEN_MARGIN

	return res

## 智能九宫格动态避让核心算法 (Smart Clamping & Screen Quadrants)
static func calculate_smart_quadrant_position(
	mouse_pos: Vector2,
	tooltip_size: Vector2,
	viewport_size: Vector2 = Vector2(1920, 1080)
) -> Vector2:
	var res := Vector2.ZERO
	var vp_w := viewport_size.x
	var vp_h := viewport_size.y

	# 象限 A: 左侧工坊配方区 (x < 22% 视口，约 420px) -> 右偏上弹出，避让手牌
	if mouse_pos.x < vp_w * 0.22:
		res.x = mouse_pos.x + MOUSE_OFFSET_X + 10.0
		res.y = mouse_pos.y - tooltip_size.y * 0.35
		if res.y + tooltip_size.y > vp_h * 0.68:
			res.y = (vp_h * 0.68) - tooltip_size.y

	# 象限 B: 顶部永恒者神座区 (y < 24% 视口，约 260px) -> 正下方或侧翼弹出，避让顶部出界
	elif mouse_pos.y < vp_h * 0.24:
		if mouse_pos.y - tooltip_size.y - MOUSE_OFFSET_Y >= SCREEN_MARGIN:
			res.y = mouse_pos.y - tooltip_size.y - MOUSE_OFFSET_Y
			res.x = mouse_pos.x - tooltip_size.x * 0.5
		else:
			# 空间不足时向下或侧边弹出
			res.y = mouse_pos.y + MOUSE_OFFSET_Y + 16.0
			if mouse_pos.x + tooltip_size.x + MOUSE_OFFSET_X <= vp_w - SCREEN_MARGIN:
				res.x = mouse_pos.x + MOUSE_OFFSET_X
			else:
				res.x = mouse_pos.x - tooltip_size.x - MOUSE_OFFSET_X

	# 象限 C: 底部手牌与资源区 (y > 68% 视口，约 734px) -> 必须向上弹出
	elif mouse_pos.y > vp_h * 0.68:
		res.y = mouse_pos.y - tooltip_size.y - MOUSE_OFFSET_Y
		if mouse_pos.x + tooltip_size.x + MOUSE_OFFSET_X > vp_w:
			res.x = mouse_pos.x - tooltip_size.x - MOUSE_OFFSET_X
		else:
			res.x = mouse_pos.x + MOUSE_OFFSET_X

	# 象限 D: 屏幕常规位置 -> 走标准边缘防越界算法
	else:
		return calculate_clamped_position(mouse_pos, tooltip_size, viewport_size)

	res.x = clampf(res.x, SCREEN_MARGIN, vp_w - tooltip_size.x - SCREEN_MARGIN)
	res.y = clampf(res.y, SCREEN_MARGIN, vp_h - tooltip_size.y - SCREEN_MARGIN)
	return res

## 获取当前悬停卡牌（含 3D 放大后）的避让包围盒，防止 Tips 遮挡变大卡面
func _resolve_card_avoid_rect(vp_size: Vector2) -> Rect2:
	if current_data == null or current_data.source_node == null or not is_instance_valid(current_data.source_node):
		return Rect2()
	var src: Variant = current_data.source_node
	if not (src is Control) or not src.is_inside_tree():
		return Rect2()
	# 若关联的节点是卡牌类（或带 is_eternal 标记的复苏区神座槽位），按 3D 放大后的安全包围盒避让
	var is_eternal_meta: bool = current_data.has_meta("is_eternal") and bool(current_data.get_meta("is_eternal"))
	var is_card_node: bool = (
		is_eternal_meta
		or src is EternalCardView
		or src is TerrainCardSlot
		or src is NumberCardView
		or src is AbilityCardView
	)
	if not is_card_node:
		return Rect2()
	var base_rect := (src as Control).get_global_rect()
	if base_rect.size.x <= 1.0 or base_rect.size.y <= 1.0:
		return Rect2()
	var scale_mult: float = 1.12 if _tween_group.is_reduce_motion() else CardHover3DController.HOVER_SCALE
	var half_w: float = base_rect.size.x * scale_mult * 0.5 + 16.0
	var half_h: float = base_rect.size.y * scale_mult * 0.5 + 16.0
	var center := base_rect.get_center() + Vector2(0.0, -CardHover3DController.HOVER_LIFT_Y)
	center.x = clampf(center.x, half_w, vp_size.x - half_w)
	center.y = clampf(center.y, half_h, vp_size.y - half_h)
	var avoid_size := Vector2(half_w * 2.0, half_h * 2.0)
	return Rect2(center - avoid_size * 0.5, avoid_size)

## 精准避让放大卡牌包围盒算法（优先右侧 -> 左侧 -> 下方 -> 上方，确保与卡面 0 重叠）
static func calculate_avoiding_rect_position(
	avoid_rect: Rect2,
	tooltip_size: Vector2,
	viewport_size: Vector2 = Vector2(1920, 1080),
	gap: float = 18.0
) -> Vector2:
	var vp_w := viewport_size.x
	var vp_h := viewport_size.y
	var centered_y: float = clampf(
		avoid_rect.get_center().y - tooltip_size.y * 0.5,
		SCREEN_MARGIN,
		maxf(SCREEN_MARGIN, vp_h - tooltip_size.y - SCREEN_MARGIN)
	)
	var centered_x: float = clampf(
		avoid_rect.get_center().x - tooltip_size.x * 0.5,
		SCREEN_MARGIN,
		maxf(SCREEN_MARGIN, vp_w - tooltip_size.x - SCREEN_MARGIN)
	)

	# 1. 优先右侧
	var right_x: float = avoid_rect.end.x + gap
	if right_x + tooltip_size.x <= vp_w - SCREEN_MARGIN:
		return Vector2(right_x, centered_y)

	# 2. 次选左侧
	var left_x: float = avoid_rect.position.x - tooltip_size.x - gap
	if left_x >= SCREEN_MARGIN:
		return Vector2(left_x, centered_y)

	# 3. 再选下方
	var bottom_y: float = avoid_rect.end.y + gap
	if bottom_y + tooltip_size.y <= vp_h - SCREEN_MARGIN:
		return Vector2(centered_x, bottom_y)

	# 4. 兜底上方
	var top_y: float = maxf(SCREEN_MARGIN, avoid_rect.position.y - tooltip_size.y - gap)
	return Vector2(centered_x, top_y)
