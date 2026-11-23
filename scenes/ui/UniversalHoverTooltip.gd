# 通用悬浮检视组件 (UniversalHoverTooltip)
# 严格遵循 docs/designer/Hover_Tips_Lightweight_And_Hierarchy_Refactor_Spec.md (SPEC-UX-20261123-02) 定本规范
# 核心基调：零滚动条铁律、自然包裹 (Natural Content-Fit)、纯粹 1 秒秒读体验
class_name UniversalHoverTooltip
extends PanelContainer

const TooltipData = preload("res://scripts/core/models/TooltipData.gd")

# 视觉规范色板 (极简雅致桌游印刷与深邃石板质感)
const COLOR_BG := Color(0.059, 0.090, 0.165, 0.94) # #0F172AF0 (深邃石板蓝，94% 不透明度)
const COLOR_BORDER_GOLD := Color(0.961, 0.620, 0.043, 1.0) # #F59E0B (暗金磨砂描边)
const COLOR_TITLE_DEFAULT := Color(0.961, 0.620, 0.043, 1.0) # #F59E0B
const COLOR_SUBTITLE := Color(0.580, 0.639, 0.722, 1.0) # #94A3B8
const COLOR_FOOTER := Color(0.392, 0.455, 0.545, 1.0) # #64748B
const COLOR_SEPARATOR := Color(0.961, 0.620, 0.043, 0.25) # 金色半透细线

# 尺寸 Token (规范第 3 节: 宽度硬顶 240px ~ 260px，高度自然适应，无滚动条)
const MIN_WIDTH: float = 240.0
const MAX_WIDTH: float = 260.0
const CONTENT_WIDTH: float = 244.0
const SCREEN_MARGIN: float = 10.0
const MOUSE_OFFSET_X: float = 15.0
const MOUSE_OFFSET_Y: float = 10.0

# 交互参数
const HOVER_DELAY: float = 0.20 # 0.2s 悬停防抖
const FADE_IN_TIME: float = 0.12 # 0.12s 淡入
const FADE_OUT_TIME: float = 0.12 # 0.12s 淡出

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

	# 构建 Hover 延迟定时器
	hover_timer = Timer.new()
	hover_timer.name = "HoverTimer"
	hover_timer.one_shot = true
	hover_timer.wait_time = HOVER_DELAY
	hover_timer.timeout.connect(_on_hover_timer_timeout)
	add_child(hover_timer)

	# 顶级内边距容器 (紧凑内边距 8px / 4px)
	margin_container = MarginContainer.new()
	margin_container.name = "MarginContainer"
	margin_container.add_theme_constant_override("margin_left", 8)
	margin_container.add_theme_constant_override("margin_top", 4)
	margin_container.add_theme_constant_override("margin_right", 8)
	margin_container.add_theme_constant_override("margin_bottom", 4)
	add_child(margin_container)

	# 垂直总排版 (纯 VBoxContainer 垂直堆叠，行距 1px，彻底移除 ScrollContainer)
	root_vbox = VBoxContainer.new()
	root_vbox.name = "RootVBox"
	root_vbox.add_theme_constant_override("separation", 1)
	margin_container.add_child(root_vbox)

	# 头部 HBox (标题 + Spacer + 标签徽章)
	header_hbox = HBoxContainer.new()
	header_hbox.name = "HeaderHBox"
	header_hbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	root_vbox.add_child(header_hbox)

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.text = "检视标题"
	title_label.add_theme_font_size_override("font_size", 12)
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
	tag_label.add_theme_font_size_override("font_size", 10)
	tag_label.add_theme_color_override("font_color", Color.WHITE)
	var badge_margin := MarginContainer.new()
	badge_margin.add_theme_constant_override("margin_left", 4)
	badge_margin.add_theme_constant_override("margin_top", 1)
	badge_margin.add_theme_constant_override("margin_right", 4)
	badge_margin.add_theme_constant_override("margin_bottom", 1)
	badge_margin.add_child(tag_label)
	tag_badge.add_child(badge_margin)
	header_hbox.add_child(tag_badge)

	# 副标题 (带自动折行与最大宽度约束)
	subtitle_label = Label.new()
	subtitle_label.name = "SubtitleLabel"
	subtitle_label.add_theme_font_size_override("font_size", 10)
	subtitle_label.add_theme_color_override("font_color", COLOR_SUBTITLE)
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle_label.custom_minimum_size = Vector2(MIN_WIDTH - 20, 0)
	subtitle_label.visible = false
	root_vbox.add_child(subtitle_label)

	# 分割线 1
	separator1 = HSeparator.new()
	separator1.name = "Separator1"
	root_vbox.add_child(separator1)

	# 核心分块容器：直接挂载在 root_vbox 下，自然包裹，严禁任何滚动条！
	sections_container = VBoxContainer.new()
	sections_container.name = "SectionsContainer"
	sections_container.add_theme_constant_override("separation", 1)
	sections_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(sections_container)

	# 分割线 2
	separator2 = HSeparator.new()
	separator2.name = "Separator2"
	root_vbox.add_child(separator2)

	# 底部提示
	footer_label = Label.new()
	footer_label.name = "FooterLabel"
	footer_label.add_theme_font_size_override("font_size", 9)
	footer_label.add_theme_color_override("font_color", COLOR_FOOTER)
	footer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_vbox.add_child(footer_label)

func _apply_visual_styles() -> void:
	# 主底板 StyleBoxFlat: 深邃石板蓝底板（#0F172AF0）、1.5px 磨砂暗金描边（#F59E0B）、圆角 8px、柔和阴影
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = COLOR_BG
	panel_sb.border_color = COLOR_BORDER_GOLD
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(8)
	panel_sb.shadow_color = Color(0, 0, 0, 0.55)
	panel_sb.shadow_size = 10
	panel_sb.shadow_offset = Vector2(0, 3)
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

	# 4. 动态构建区块 (sections) - 纯 VBoxContainer 自然包裹，零滚动条！
	for child in sections_container.get_children():
		sections_container.remove_child(child)
		child.free()

	for sec in data.sections:
		var sec_title: String = sec.get("title", "")
		var sec_color: Color = sec.get("color", COLOR_TITLE_DEFAULT)
		var sec_bbcode: String = sec.get("bbcode", "")

		var rtl := RichTextLabel.new()
		rtl.bbcode_enabled = true
		
		# 精简前缀呈现，消除冗余长词（如重复的“(沉睡中待激活)”），单行优雅秒读
		var display_title: String = sec_title
		if display_title.begins_with("⚡ 场地诅咒"):
			display_title = "⚡ 禁令:"
		elif display_title.begins_with("✓ 场地诅咒"):
			display_title = "✓ 禁令:"
		elif display_title.begins_with("📜 专属 8 张牌库分布"):
			display_title = "📜 牌库:"
		elif display_title.begins_with("✨ 专属能力卡"):
			display_title = "✨ 能力:"

		if not display_title.is_empty() and not sec_bbcode.is_empty():
			var color_hex: String = sec_color.to_html(false)
			rtl.text = "[color=#%s][b]%s[/b][/color] %s" % [color_hex, display_title, sec_bbcode]
		elif not display_title.is_empty():
			var color_hex: String = sec_color.to_html(false)
			rtl.text = "[color=#%s][b]%s[/b][/color]" % [color_hex, display_title]
		else:
			rtl.text = sec_bbcode

		rtl.fit_content = true        # 自然撑开高度
		rtl.scroll_active = false      # 严禁任何内嵌滚动条
		rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rtl.custom_minimum_size = Vector2(CONTENT_WIDTH, 0)
		rtl.add_theme_font_size_override("normal_font_size", 10)
		rtl.add_theme_font_size_override("bold_font_size", 10)
		rtl.add_theme_font_size_override("italics_font_size", 10)
		rtl.add_theme_font_size_override("bold_italics_font_size", 10)
		rtl.add_theme_color_override("default_color", Color(0.85, 0.88, 0.95))
		
		sections_container.add_child(rtl)

	# 5. 填充底部提示
	if not data.footer_hint.is_empty():
		footer_label.text = data.footer_hint
		footer_label.visible = true
		separator2.visible = true
	else:
		footer_label.visible = false
		separator2.visible = false

	_ensure_all_mouse_filters_ignored(self)

	# 6. 计算尺寸与自然包裹布局 (锁定宽度在 240px ~ 260px，高度自然适应)
	reset_size()
	if size.x < MIN_WIDTH:
		size.x = MIN_WIDTH
	elif size.x > MAX_WIDTH:
		size.x = MAX_WIDTH
	if size.y > 180.0:
		size.y = 180.0

	var vp_size := Vector2(1920, 1080)
	if get_viewport():
		vp_size = get_viewport().get_visible_rect().size
		if global_mouse_pos == Vector2.ZERO:
			global_mouse_pos = get_viewport().get_mouse_position()

	# 预估真实尺寸 (自然包裹)
	var actual_size := size
	if actual_size.x < MIN_WIDTH:
		actual_size.x = MIN_WIDTH
	elif actual_size.x > MAX_WIDTH:
		actual_size.x = MAX_WIDTH

	var target_pos := calculate_smart_quadrant_position(global_mouse_pos, actual_size, vp_size)
	global_position = target_pos

	# 7. 播放淡入动效 (Scale 0.96 -> 1.0, Alpha 0 -> 1.0)
	if fade_tween and fade_tween.is_valid():
		fade_tween.kill()

	visible = true
	scale = Vector2(0.96, 0.96)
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

	# 象限 B: 顶部永恒者神座区 (y < 24% 视口，约 260px) -> 正上方或侧翼弹出，避让打牌槽
	elif mouse_pos.y < vp_h * 0.24:
		if mouse_pos.y - tooltip_size.y - MOUSE_OFFSET_Y >= SCREEN_MARGIN:
			res.y = mouse_pos.y - tooltip_size.y - MOUSE_OFFSET_Y
			res.x = mouse_pos.x - tooltip_size.x * 0.5
		else:
			res.y = clampf(mouse_pos.y - 10.0, SCREEN_MARGIN, vp_h * 0.22)
			if mouse_pos.x + tooltip_size.x + MOUSE_OFFSET_X + 30.0 <= vp_w - SCREEN_MARGIN:
				res.x = mouse_pos.x + MOUSE_OFFSET_X + 24.0
			else:
				res.x = mouse_pos.x - tooltip_size.x - MOUSE_OFFSET_X - 10.0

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
