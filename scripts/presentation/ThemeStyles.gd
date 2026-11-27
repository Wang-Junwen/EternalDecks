# 程序化桌游视觉规范与样式辅助器 (纯代码 Theme / StyleBoxFlat 生成)
class_name ThemeStyles
extends RefCounted

# 标准卡牌尺寸规范 (16:9 视口下的优雅扑克比例 1:1.4)
const CARD_SIZE_NORMAL := Vector2(110, 154)
const CARD_SIZE_COMPACT := Vector2(85, 119)
const CARD_SIZE_SLOT := Vector2(114, 158)

# 雅致桌游印刷中饱和色板 (色弱友好、护眼、防视觉疲劳)
const COLOR_TABLE_BG        := Color("#1c1f24") # 哑光石板桌面
const COLOR_TABLE_PANEL     := Color("#252930") # 区域背景底板
const COLOR_IVORY_PAPER     := Color("#f6f3eb") # 羊皮纸卡牌基底
const COLOR_IVORY_MUTED     := Color("#e2ded4") # 辅纸浅灰
const COLOR_DARK_TEXT       := Color("#23201d") # 印刷墨黑文字
const COLOR_LIGHT_TEXT      := Color("#ece8e1") # 浅色高反差文字
const COLOR_GOLD_ACCENT     := Color("#d4af37") # 哑光古金描边

# 五大元素花色与几何标识
const COLOR_SUIT_RED        := Color("#c84b31") # 火 (红) - ▲
const COLOR_SUIT_BLUE       := Color("#2d6187") # 水 (蓝) - ◆
const COLOR_SUIT_GREEN      := Color("#2e7964") # 地 (绿) - ✚
const COLOR_SUIT_YELLOW     := Color("#dda15e") # 日 (黄) - ●
const COLOR_SUIT_PURPLE     := Color("#6f4a8e") # 奥 (紫) - ⬣

# 交互高亮与警示状态色
const COLOR_HIGHLIGHT_LEGAL := Color("#06d6a0") # 合法高亮光晕 (薄荷绿)
const COLOR_HIGHLIGHT_WARN  := Color("#ef476f") # 非法操作警示 (珊瑚红)
const COLOR_HIGHLIGHT_SELECT:= Color("#ffd166") # 选中光影 (暖金黄)
const COLOR_SLOT_EMPTY_BORDER:= Color(0.35, 0.38, 0.44, 0.4) # 空槽虚影框

# PRD Task #80: 五维视觉高亮层级系统专属色板
const COLOR_ACTIVE_SEAT_GOLD     := Color("#FFD700") # 1. 当前行动玩家：尊贵帝皇金 (Imperial Gold)
const COLOR_GIVE_TARGET_EMERALD  := Color("#00FF88") # 2. 传牌目标玩家：定向翡翠绿 (Emerald Pulse)
const COLOR_ACTIVE_CARD_CYAN     := Color("#38BDF8") # 3. 选中手牌：破空亮天蓝 (Sky Cyan)
const COLOR_RECIPE_FORGE_AMBER   := Color("#F97316") # 4. 激活配方槽位：炼金熔金红 (Forge Amber)
const COLOR_CONSEC_HOLY_MINT     := Color("#A7F3D0") # 5. 可供奉永恒者：神圣圣光白绿 (Holy Consec)

# 稀有万能长角神鹿 (R牌) 专属全息极光星钻色板 (彻底与红蓝绿黄紫五色区分，防视觉混淆)
const COLOR_RARE_BG            := Color("#10131c") # 深邃星夜暗晶基底 (在浅白手牌中极为醒目且尊贵)
const COLOR_RARE_DIAMOND_WHITE := Color("#f8faff") # 星钻纯白强反差主光 (中心大字 "R" 与四角)
const COLOR_RARE_AURA_CYAN     := Color("#38d9d6") # 极光冰青电光 (边框、星芒 ✦ 与外层流光)
const COLOR_RARE_AURA_MAGENTA  := Color("#c77dff") # 幻彩星晶紫 (内层微光边框与双色极光交织)

# PRD Task #102: 诅咒徽章暗底高辨识度荧光字色板
const COLOR_CURSE_TEXT_RED    := Color("#FF5A5F") # 亮绯红 (美杜莎)
const COLOR_CURSE_TEXT_BLUE   := Color("#38BDF8") # 天蔚亮蓝 (米诺陶)
const COLOR_CURSE_TEXT_GREEN  := Color("#4ADE80") # 翡翠亮绿 (克拉肯)
const COLOR_CURSE_TEXT_YELLOW := Color("#FACC15") # 明耀金黄 (木乃伊)
const COLOR_CURSE_TEXT_PURPLE := Color("#C084FC") # 霓虹亮紫 (吸血鬼)
const COLOR_CURSE_TEXT_RARE   := Color("#38D9D6") # 极光星钻青 (女巫 R 牌)
const COLOR_CURSE_TEXT_NUMBER := Color("#F8FAFC") # 亮雪白 (数字类)
const COLOR_CURSE_BAN_ICON    := Color("#FF4D4F") # 禁制符号 ✖ 亮红

# 获取花色对应的颜色
static func get_suit_color(color_enum: CardDefinition.CardColor) -> Color:
	match color_enum:
		CardDefinition.CardColor.RED: return COLOR_SUIT_RED
		CardDefinition.CardColor.BLUE: return COLOR_SUIT_BLUE
		CardDefinition.CardColor.GREEN: return COLOR_SUIT_GREEN
		CardDefinition.CardColor.YELLOW: return COLOR_SUIT_YELLOW
		CardDefinition.CardColor.PURPLE: return COLOR_SUIT_PURPLE
		_: return Color(0.5, 0.5, 0.5, 1.0)

# 获取诅咒徽章目标文字的暗底高对比荧光配色 (PRD #102)
static func get_curse_target_color(color_enum: CardDefinition.CardColor, is_rare: bool = false) -> Color:
	if is_rare:
		return COLOR_CURSE_TEXT_RARE
	match color_enum:
		CardDefinition.CardColor.RED: return COLOR_CURSE_TEXT_RED
		CardDefinition.CardColor.BLUE: return COLOR_CURSE_TEXT_BLUE
		CardDefinition.CardColor.GREEN: return COLOR_CURSE_TEXT_GREEN
		CardDefinition.CardColor.YELLOW: return COLOR_CURSE_TEXT_YELLOW
		CardDefinition.CardColor.PURPLE: return COLOR_CURSE_TEXT_PURPLE
		_: return COLOR_CURSE_TEXT_NUMBER

# 获取花色对应的几何辅助符号 (色弱辅助)
static func get_suit_symbol(color_enum: CardDefinition.CardColor) -> String:
	match color_enum:
		CardDefinition.CardColor.RED: return "▲"
		CardDefinition.CardColor.BLUE: return "◆"
		CardDefinition.CardColor.GREEN: return "✚"
		CardDefinition.CardColor.YELLOW: return "●"
		CardDefinition.CardColor.PURPLE: return "⬣"
		_: return "•"

# 获取花色中文名称
static func get_suit_name_cn(color_enum: CardDefinition.CardColor) -> String:
	match color_enum:
		CardDefinition.CardColor.RED: return "红"
		CardDefinition.CardColor.BLUE: return "蓝"
		CardDefinition.CardColor.GREEN: return "绿"
		CardDefinition.CardColor.YELLOW: return "黄"
		CardDefinition.CardColor.PURPLE: return "紫"
		_: return "无"

# 创建实体卡牌的圆角带投影 StyleBoxFlat
static func create_card_base_style(bg_color: Color = COLOR_IVORY_PAPER, border_color: Color = Color(0, 0, 0, 0.15), radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(1)
	sb.border_color = border_color
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 3)
	return sb

# 创建万能长角神鹿 R 牌专属极光星钻 StyleBoxFlat (黑晶全息质感)
static func create_rare_card_base_style(border_color: Color = COLOR_RARE_AURA_CYAN, radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_RARE_BG
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(2)
	sb.border_color = border_color
	sb.shadow_color = Color(0.22, 0.85, 0.84, 0.45)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 3)
	return sb

# 创建插槽的虚线/边框 StyleBoxFlat
static func create_slot_style(is_legal: bool = false, is_occupied: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(2)
	if is_legal:
		sb.bg_color = Color(0.02, 0.84, 0.63, 0.12)
		sb.border_color = COLOR_HIGHLIGHT_LEGAL
		sb.shadow_color = Color(0.02, 0.84, 0.63, 0.4)
		sb.shadow_size = 6
	elif is_occupied:
		sb.bg_color = Color(0.1, 0.1, 0.1, 0.2)
		sb.border_color = Color(0.2, 0.2, 0.2, 0.3)
	else:
		sb.bg_color = Color(0.12, 0.14, 0.18, 0.4)
		sb.border_color = COLOR_SLOT_EMPTY_BORDER
	return sb

# 创建深色桌游区域底板 StyleBoxFlat
static func create_panel_style(bg_color: Color = COLOR_TABLE_PANEL, border_color: Color = Color(0.32, 0.36, 0.44, 0.45), radius: int = 8, border_width: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border_width)
	sb.border_color = border_color
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	return sb

# 创建精致桌游按钮常规样式
static func create_button_style(bg_color: Color = Color(0.18, 0.21, 0.26), border_color: Color = Color(0.83, 0.69, 0.22, 0.7), radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(1)
	sb.border_color = border_color
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

# 创建按钮悬停高亮样式
static func create_button_hover_style(bg_color: Color = Color(0.24, 0.28, 0.35), border_color: Color = Color(1.0, 0.82, 0.4), radius: int = 6) -> StyleBoxFlat:
	var sb := create_button_style(bg_color, border_color, radius)
	sb.shadow_color = Color(1.0, 0.82, 0.4, 0.3)
	sb.shadow_size = 4
	return sb

# 创建按钮按下样式
static func create_button_pressed_style(bg_color: Color = Color(0.14, 0.16, 0.20), border_color: Color = Color(0.9, 0.7, 0.2), radius: int = 6) -> StyleBoxFlat:
	return create_button_style(bg_color, border_color, radius)

# 创建按钮禁用样式
static func create_button_disabled_style() -> StyleBoxFlat:
	var sb := create_button_style(Color(0.15, 0.16, 0.18, 0.5), Color(0.3, 0.3, 0.3, 0.4), 6)
	return sb

# 为任意 Button 一键应用印刷风古金质感 Theme
static func apply_button_theme(btn: Button) -> void:
	if btn == null:
		return
	btn.add_theme_stylebox_override("normal", create_button_style())
	btn.add_theme_stylebox_override("hover", create_button_hover_style())
	btn.add_theme_stylebox_override("pressed", create_button_pressed_style())
	btn.add_theme_stylebox_override("disabled", create_button_disabled_style())
	btn.add_theme_color_override("font_color", COLOR_LIGHT_TEXT)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.6))
	btn.add_theme_color_override("font_disabled_color", Color(0.5, 0.5, 0.5))
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

# 为 ScrollContainer 应用 6px 扁平暗金轨与胶囊滑块主题 (PRD 3.2 规范)
static func apply_gold_scroll_container_theme(scroll_container: ScrollContainer) -> void:
	if scroll_container == null:
		return
	var h_bar := scroll_container.get_h_scroll_bar()
	if h_bar:
		apply_gold_h_scrollbar_theme(h_bar)

# 为 HScrollBar 应用 6px 扁平暗金样式 (PRD 3.2 规范)
static func apply_gold_h_scrollbar_theme(h_bar: HScrollBar) -> void:
	if h_bar == null:
		return
	h_bar.custom_minimum_size.y = 6
	
	# 轨道 (Scroll Track): 暗夜曜石深蓝 Color("#0A0E17", 0.6)，圆角 3px，无边框
	var track_sb := StyleBoxFlat.new()
	track_sb.bg_color = Color(0.04, 0.05, 0.09, 0.6) # #0A0E17, 0.6
	track_sb.set_corner_radius_all(3)
	track_sb.content_margin_top = 0
	track_sb.content_margin_bottom = 0
	track_sb.content_margin_left = 0
	track_sb.content_margin_right = 0
	
	# 滑块默认态 (Grabber): 扁平古金胶囊块 Color("#785B28", 0.8)，圆角 3px
	var grabber_sb := StyleBoxFlat.new()
	grabber_sb.bg_color = Color(0.47, 0.36, 0.16, 0.8) # #785B28, 0.8
	grabber_sb.set_corner_radius_all(3)
	
	# 滑块 Hover态: 高亮流金 Color("#F59E0B", 0.95)，圆角 3px
	var grabber_hl_sb := StyleBoxFlat.new()
	grabber_hl_sb.bg_color = Color(0.96, 0.62, 0.04, 0.95) # #F59E0B, 0.95
	grabber_hl_sb.set_corner_radius_all(3)
	
	# 滑块按下态: 暗金琥珀 Color("#B45309", 1.0)，圆角 3px
	var grabber_press_sb := StyleBoxFlat.new()
	grabber_press_sb.bg_color = Color(0.71, 0.33, 0.04, 1.0) # #B45309, 1.0
	grabber_press_sb.set_corner_radius_all(3)
	
	h_bar.add_theme_stylebox_override("scroll", track_sb)
	h_bar.add_theme_stylebox_override("scroll_focus", track_sb)
	h_bar.add_theme_stylebox_override("grabber", grabber_sb)
	h_bar.add_theme_stylebox_override("grabber_highlight", grabber_hl_sb)
	h_bar.add_theme_stylebox_override("grabber_pressed", grabber_press_sb)
	
	# 两端步进箭头完全隐藏 (设为空图像，尺寸为 0)
	var empty_img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	empty_img.fill(Color(0, 0, 0, 0))
	var empty_tex := ImageTexture.create_from_image(empty_img)
	h_bar.add_theme_icon_override("decrement", empty_tex)
	h_bar.add_theme_icon_override("decrement_highlight", empty_tex)
	h_bar.add_theme_icon_override("decrement_pressed", empty_tex)
	h_bar.add_theme_icon_override("increment", empty_tex)
	h_bar.add_theme_icon_override("increment_highlight", empty_tex)
	h_bar.add_theme_icon_override("increment_pressed", empty_tex)


