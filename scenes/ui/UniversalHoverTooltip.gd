# 通用悬浮检视组件 (UniversalHoverTooltip)
# 严格遵循 docs/designer/Board_Hover_Tips_And_Terrain_System_PRD.md 定本规范
class_name UniversalHoverTooltip
extends PanelContainer

const TooltipData = preload("res://scripts/core/models/TooltipData.gd")

# 视觉规范色板
const COLOR_BG := Color(0.059, 0.090, 0.165, 0.933) # #0F172AEE (深邃石板蓝，93% 不透明度)
const COLOR_BORDER_GOLD := Color(0.961, 0.620, 0.043, 1.0) # #F59E0B (2px 磨砂暗金描边)
const COLOR_TITLE_DEFAULT := Color(0.961, 0.620, 0.043, 1.0) # #F59E0B
const COLOR_SUBTITLE := Color(0.580, 0.639, 0.722, 1.0) # #94A3B8
const COLOR_FOOTER := Color(0.392, 0.455, 0.545, 1.0) # #64748B
const COLOR_SEPARATOR := Color(0.961, 0.620, 0.043, 0.25) # 金色半透细线

# 尺寸预设
const MIN_WIDTH: float = 380.0
const MAX_WIDTH: float = 420.0
const SCREEN_MARGIN: float = 10.0
const MOUSE_OFFSET_X: float = 15.0
const MOUSE_OFFSET_Y: float = 10.0

# 交互参数
const HOVER_DELAY: float = 0.15 # 悬停 0.15s 延迟触发
const FADE_IN_TIME: float = 0.15
const FADE_OUT_TIME: float = 0.10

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
var current_data: TooltipData = null

func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(MIN_WIDTH, 0)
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

	# 构建 Hover 延迟定时器
	hover_timer = Timer.new()
	hover_timer.name = "HoverTimer"
	hover_timer.one_shot = true
	hover_timer.wait_time = HOVER_DELAY
	hover_timer.timeout.connect(_on_hover_timer_timeout)
	add_child(hover_timer)

	# 顶级内边距容器
	margin_container = MarginContainer.new()
	margin_container.name = "MarginContainer"
	margin_container.add_theme_constant_override("margin_left", 16)
	margin_container.add_theme_constant_override("margin_top", 14)
	margin_container.add_theme_constant_override("margin_right", 16)
	margin_container.add_theme_constant_override("margin_bottom", 14)
	add_child(margin_container)

	# 垂直总排版
	root_vbox = VBoxContainer.new()
	root_vbox.name = "RootVBox"
	root_vbox.add_theme_constant_override("separation", 8)
	margin_container.add_child(root_vbox)

	# 头部 HBox (标题 + Spacer + 标签徽章)
	header_hbox = HBoxContainer.new()
	header_hbox.name = "HeaderHBox"
	header_hbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	root_vbox.add_child(header_hbox)

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.text = "检视标题"
	title_label.add_theme_font_size_override("font_size", 16)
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
	tag_label.text = "标签"
	tag_label.add_theme_font_size_override("font_size", 11)
	tag_label.add_theme_color_override("font_color", Color.WHITE)
	var badge_margin := MarginContainer.new()
	badge_margin.add_theme_constant_override("margin_left", 8)
	badge_margin.add_theme_constant_override("margin_top", 2)
	badge_margin.add_theme_constant_override("margin_right", 8)
	badge_margin.add_theme_constant_override("margin_bottom", 2)
	badge_margin.add_child(tag_label)
	tag_badge.add_child(badge_margin)
	header_hbox.add_child(tag_badge)

	# 副标题
	subtitle_label = Label.new()
	subtitle_label.name = "SubtitleLabel"
	subtitle_label.add_theme_font_size_override("font_size", 11)
	subtitle_label.add_theme_color_override("font_color", COLOR_SUBTITLE)
	subtitle_label.visible = false
	root_vbox.add_child(subtitle_label)

	# 分割线 1
	separator1 = HSeparator.new()
	separator1.name = "Separator1"
	root_vbox.add_child(separator1)

	# 多区块动态容器
	sections_container = VBoxContainer.new()
	sections_container.name = "SectionsContainer"
	sections_container.add_theme_constant_override("separation", 8)
	root_vbox.add_child(sections_container)

	# 分割线 2
	separator2 = HSeparator.new()
	separator2.name = "Separator2"
	root_vbox.add_child(separator2)

	# 底部斜体提示
	footer_label = Label.new()
	footer_label.name = "FooterLabel"
	footer_label.add_theme_font_size_override("font_size", 11)
	footer_label.add_theme_color_override("font_color", COLOR_FOOTER)
	footer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_vbox.add_child(footer_label)

func _apply_visual_styles() -> void:
	# 主底板 StyleBoxFlat: 深邃石板蓝底板（#0F172AEE）、2px 磨砂暗金描边（#F59E0B）、圆角 8px、阴影 12px
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = COLOR_BG
	panel_sb.border_color = COLOR_BORDER_GOLD
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(8)
	panel_sb.shadow_color = Color(0, 0, 0, 0.55)
	panel_sb.shadow_size = 12
	panel_sb.shadow_offset = Vector2(0, 4)
	add_theme_stylebox_override("panel", panel_sb)

	# 分割线样式
	var sep_sb := StyleBoxLine.new()
	sep_sb.color = COLOR_SEPARATOR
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
func cancel_tooltip() -> void:
	if hover_timer:
		hover_timer.stop()
	pending_data = null
	hide_tooltip()

func _on_hover_timer_timeout() -> void:
	if pending_data != null:
		display(pending_data, pending_mouse_pos)

## 立即展示指定 TooltipData
func display(data: TooltipData, global_mouse_pos: Vector2 = Vector2.ZERO) -> void:
	if data == null:
		return
	_build_ui_if_needed()
	current_data = data

	# 1. 填充标题与颜色
	title_label.text = data.title
	title_label.add_theme_color_override("font_color", data.header_color)

	# 2. 填充副标题
	if not data.subtitle.is_empty():
		subtitle_label.text = data.subtitle
		subtitle_label.visible = true
	else:
		subtitle_label.visible = false

	# 3. 填充标签徽章
	if not data.tag_text.is_empty():
		tag_label.text = data.tag_text
		tag_label.add_theme_color_override("font_color", data.tag_color)
		var badge_sb := StyleBoxFlat.new()
		badge_sb.bg_color = Color(data.tag_color.r, data.tag_color.g, data.tag_color.b, 0.18)
		badge_sb.border_color = Color(data.tag_color.r, data.tag_color.g, data.tag_color.b, 0.6)
		badge_sb.set_border_width_all(1)
		badge_sb.set_corner_radius_all(6)
		tag_badge.add_theme_stylebox_override("panel", badge_sb)
		tag_badge.visible = true
	else:
		tag_badge.visible = false

	# 4. 动态构建区块 (sections)
	for child in sections_container.get_children():
		child.queue_free()

	for sec in data.sections:
		var sec_title: String = sec.get("title", "")
		var sec_color: Color = sec.get("color", COLOR_TITLE_DEFAULT)
		var sec_bbcode: String = sec.get("bbcode", "")

		var sec_box := VBoxContainer.new()
		sec_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sec_box.add_theme_constant_override("separation", 2)

		if not sec_title.is_empty():
			var st_lbl := Label.new()
			st_lbl.text = sec_title
			st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			st_lbl.add_theme_font_size_override("font_size", 12)
			st_lbl.add_theme_color_override("font_color", sec_color)
			sec_box.add_child(st_lbl)

		if not sec_bbcode.is_empty():
			var rtl := RichTextLabel.new()
			rtl.bbcode_enabled = true
			rtl.text = sec_bbcode
			rtl.fit_content = true
			rtl.scroll_active = false
			rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rtl.custom_minimum_size = Vector2(MIN_WIDTH - 32, 0)
			rtl.add_theme_font_size_override("normal_font_size", 12)
			rtl.add_theme_color_override("default_color", Color(0.85, 0.88, 0.95))
			sec_box.add_child(rtl)

		sections_container.add_child(sec_box)

	# 5. 填充底部提示
	if not data.footer_hint.is_empty():
		footer_label.text = data.footer_hint
		footer_label.visible = true
		separator2.visible = true
	else:
		footer_label.visible = false
		separator2.visible = false

	_ensure_all_mouse_filters_ignored(self)

	# 6. 计算尺寸与自适应坐标
	reset_size()
	var vp_size := Vector2(1920, 1080)
	if get_viewport():
		vp_size = get_viewport().get_visible_rect().size
		if global_mouse_pos == Vector2.ZERO:
			global_mouse_pos = get_viewport().get_mouse_position()

	# 预估真实尺寸
	var actual_size := size
	if actual_size.x < MIN_WIDTH:
		actual_size.x = MIN_WIDTH

	var target_pos := calculate_clamped_position(global_mouse_pos, actual_size, vp_size)
	global_position = target_pos

	# 7. 播放淡入与微缩放动效 (Scale 0.95 -> 1.0, Alpha 0 -> 1.0)
	if fade_tween and fade_tween.is_valid():
		fade_tween.kill()

	visible = true
	scale = Vector2(0.95, 0.95)
	modulate.a = 0.0

	if not is_inside_tree():
		modulate.a = 1.0
		scale = Vector2.ONE
		return

	fade_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade_tween.tween_property(self, "scale", Vector2.ONE, FADE_IN_TIME)
	fade_tween.tween_property(self, "modulate:a", 1.0, FADE_IN_TIME)

## 隐藏并快速淡出
func hide_tooltip() -> void:
	if not visible:
		return
	if fade_tween and fade_tween.is_valid():
		fade_tween.kill()

	if not is_inside_tree():
		visible = false
		current_data = null
		return

	fade_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fade_tween.tween_property(self, "modulate:a", 0.0, FADE_OUT_TIME)
	fade_tween.tween_callback(_on_hide_tween_finished)

func _on_hide_tween_finished() -> void:
	visible = false
	current_data = null

# ==============================================================================
# 边缘自适应翻转防越界核心纯数学算法 (Edge Clamping & Flip Algorithm)
# ==============================================================================
## 计算根据视口边界自适应翻转与抬升的绝对坐标
static func calculate_clamped_position(
	mouse_pos: Vector2,
	tooltip_size: Vector2,
	viewport_size: Vector2 = Vector2(1920, 1080)
) -> Vector2:
	var res := Vector2.ZERO

	# 水平防溢出判断：若在右侧展示会越界（> viewport_size.x），则自动翻转至鼠标左侧
	if mouse_pos.x + tooltip_size.x + MOUSE_OFFSET_X > viewport_size.x:
		res.x = mouse_pos.x - tooltip_size.x - MOUSE_OFFSET_X
	else:
		res.x = mouse_pos.x + MOUSE_OFFSET_X

	# 左侧越界兜底
	if res.x < SCREEN_MARGIN:
		res.x = SCREEN_MARGIN

	# 垂直防溢出判断：若底部越界（> viewport_size.y），则向上抬升，底对齐鼠标
	if mouse_pos.y + tooltip_size.y + MOUSE_OFFSET_Y > viewport_size.y:
		res.y = mouse_pos.y - tooltip_size.y - MOUSE_OFFSET_Y
	else:
		res.y = mouse_pos.y + MOUSE_OFFSET_Y

	# 顶部越界兜底
	if res.y < SCREEN_MARGIN:
		res.y = SCREEN_MARGIN

	return res
