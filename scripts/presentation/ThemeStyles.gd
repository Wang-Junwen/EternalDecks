# 程序化桌游视觉规范与样式辅助器 (Theme 语义色 / 字号 / 圆角 Token 与 StyleBoxFlat 生成)
class_name ThemeStyles
extends RefCounted

# ==============================================================================
# 1. 标准卡牌尺寸规范 (16:9 视口下的优雅扑克比例 1:1.4)
# ==============================================================================
const CARD_SIZE_NORMAL := Vector2(110, 154)
const CARD_SIZE_COMPACT := Vector2(85, 119)
const CARD_SIZE_SLOT := Vector2(114, 158)

# ==============================================================================
# 2. 字号阶梯 (Font Size Scale: 8 档语义阶梯)
# ==============================================================================
const FONT_SIZE_MICRO: int = 10    # 迷你卡面角标、小牌组缩略图数字
const FONT_SIZE_CAPTION: int = 12  # 次要说明、牌堆计数徽章、Tooltip 脚注、辅助标签
const FONT_SIZE_BODY: int = 14     # 全局默认正文、按钮文本、规则提示条、Tooltip 正文
const FONT_SIZE_SUBTITLE: int = 16 # 卡片名字、区块副标题、选项名称
const FONT_SIZE_TITLE: int = 18    # 面板标题、区域抬头、关卡名称
const FONT_SIZE_HEADING: int = 22  # 弹窗主标题、模式选择标题
const FONT_SIZE_DISPLAY: int = 32  # 卡牌中心大数字、评级大字、状态大标
const FONT_SIZE_HERO: int = 44     # 主标题 Logo、结算特大图标

# ==============================================================================
# 3. 圆角阶梯 (Corner Radius Scale: 5 档语义阶梯)
# ==============================================================================
const RADIUS_SM: int = 4   # 小标签、徽章、进度槽、滚动条
const RADIUS_MD: int = 6   # 标准卡牌、插槽、常规按钮
const RADIUS_LG: int = 8   # 区域底板、Tooltip 弹窗、子面板
const RADIUS_XL: int = 12  # 模态主弹窗、战役大地图卡片
const RADIUS_PILL: int = 32 # 圆形徽章、环形图腾框

# ==============================================================================
# 4. 语义色板 (Semantic Colors)
# ==============================================================================

# 4.1 背景与表面
const COLOR_TABLE_BG         := Color("#1c1f24") # 哑光石板桌面
const COLOR_TABLE_PANEL      := Color("#252930") # 区域背景底板
const COLOR_SURFACE_DEEP     := Color(0.059, 0.090, 0.165, 0.94) # 弹窗/Tooltip 深石板蓝基底
const COLOR_SURFACE_MODAL    := Color("#0F172AF5") # 模态弹窗深蓝黑基底
const COLOR_SURFACE_SUBTLE   := Color("#1C1F24CC") # 子区/信息卡极浅石板底
const COLOR_SURFACE_OBSIDIAN := Color(0.08, 0.09, 0.12, 0.96) # 永恒者图鉴/重型面板暗黑磨砂底
const COLOR_SURFACE_OVERLAY  := Color(0.03, 0.04, 0.06, 0.82) # 全屏模态遮罩暗幕
const COLOR_BORDER_SUBTLE    := Color(0.32, 0.36, 0.44, 0.45) # 常规面板细边框
const COLOR_BORDER_MUTED     := Color("#334155") # 信息卡片弱边框
const COLOR_SEPARATOR_GOLD   := Color(0.961, 0.620, 0.043, 0.25) # 分割线淡金
const COLOR_SEPARATOR_LINE   := Color(0.83, 0.69, 0.22, 0.25) # 主题默认分割线古金

# 4.2 卡纸与文本层级
const COLOR_IVORY_PAPER      := Color("#f6f3eb") # 羊皮纸卡牌基底
const COLOR_IVORY_MUTED      := Color("#e2ded4") # 辅纸浅灰
const COLOR_DARK_TEXT        := Color("#23201d") # 印刷墨黑文字
const COLOR_LIGHT_TEXT       := Color("#ece8e1") # 主阅读浅色高反差文字
const COLOR_TEXT_PRIMARY     := COLOR_LIGHT_TEXT # 主文本语义别名
const COLOR_TEXT_SECONDARY   := Color("#94A3B8") # 副标题、统计辅助文字
const COLOR_TEXT_MUTED       := Color("#64748B") # 脚注、弱提示、禁用态说明
const COLOR_TEXT_DISABLED    := Color("#808080") # 禁用按钮文字
const COLOR_TEXT_BADGE       := Color("#F8FAFC") # 徽章计数、角标高亮白

# 4.3 品牌与状态
const COLOR_GOLD_ACCENT      := Color("#d4af37") # 哑光古金描边
const COLOR_ACCENT_AMBER     := Color("#F59E0B") # 高亮琥珀金
const COLOR_STATUS_SUCCESS   := Color("#10B981") # 胜利/解锁/就绪/正向状态
const COLOR_STATUS_INFO      := Color("#38BDF8") # 信息提示/选中态
const COLOR_STATUS_WARNING   := Color("#F59E0B") # 警告提示/待确认
const COLOR_STATUS_DANGER    := Color("#EF476F") # 错误/失败/非法警示
const COLOR_DANGER_BG        := Color("#3B1822") # 危险操作暗绯红底

# 4.4 按钮与滚动条交互色
const COLOR_BTN_BG              := Color(0.18, 0.21, 0.26)
const COLOR_BTN_BG_HOVER        := Color(0.24, 0.28, 0.35)
const COLOR_BTN_BG_PRESSED      := Color(0.14, 0.16, 0.20)
const COLOR_BTN_BG_DISABLED     := Color(0.15, 0.16, 0.18, 0.5)
const COLOR_BTN_BORDER          := Color(0.83, 0.69, 0.22, 0.7)
const COLOR_BTN_BORDER_HOVER    := Color(1.0, 0.82, 0.4)
const COLOR_BTN_BORDER_PRESSED  := Color(0.9, 0.7, 0.2)
const COLOR_BTN_BORDER_DISABLED := Color(0.3, 0.3, 0.3, 0.4)
const COLOR_BTN_TEXT_HOVER      := Color(1.0, 0.9, 0.6)
const COLOR_BTN_HOVER_SHADOW    := Color(1.0, 0.82, 0.4, 0.3)

const COLOR_SCROLL_TRACK           := Color(0.04, 0.05, 0.09, 0.6)
const COLOR_SCROLL_GRABBER         := Color(0.47, 0.36, 0.16, 0.8)
const COLOR_SCROLL_GRABBER_HOVER   := Color(0.96, 0.62, 0.04, 0.95)
const COLOR_SCROLL_GRABBER_PRESSED := Color(0.71, 0.33, 0.04, 1.0)

# 4.5 阴影与描边细节
const COLOR_SHADOW_CARD        := Color(0, 0, 0, 0.35)
const COLOR_SHADOW_PANEL       := Color(0, 0, 0, 0.4)
const COLOR_SHADOW_TEXT        := Color(0, 0, 0, 0.5)
const COLOR_CARD_BORDER_SUBTLE := Color(0, 0, 0, 0.15)
const COLOR_SUIT_FALLBACK      := Color(0.5, 0.5, 0.5, 1.0)

# 4.6 五大元素花色与几何标识
const COLOR_SUIT_RED    := Color("#c84b31") # 火 (红) - ▲
const COLOR_SUIT_BLUE   := Color("#2d6187") # 水 (蓝) - ◆
const COLOR_SUIT_GREEN  := Color("#2e7964") # 地 (绿) - ✚
const COLOR_SUIT_YELLOW := Color("#dda15e") # 日 (黄) - ●
const COLOR_SUIT_PURPLE := Color("#6f4a8e") # 奥 (紫) - ⬣

# 4.6b V3.0 复古矿物印刷色板 (新艺术塔罗与版画体系)
const COLOR_MINERAL_RED      := Color("#D93B1C") # 朱砂炽红
const COLOR_MINERAL_BLUE     := Color("#225B9E") # 钴青深蓝
const COLOR_MINERAL_GREEN    := Color("#2D7A6E") # 松石森绿
const COLOR_MINERAL_YELLOW   := Color("#E2A83B") # 日轮赭金
const COLOR_MINERAL_PURPLE   := Color("#4E3468") # 星夜幽紫
const COLOR_MINERAL_INK      := Color("#141418") # 炭墨黑
const COLOR_MINERAL_IVORY    := Color("#F3EAD8") # 象牙米白
const COLOR_MINERAL_GOLD     := Color("#D8B15E") # 复古哑金
const COLOR_MINERAL_CURSE_BG := Color("#8C2414") # 暗朱砂诅咒底

static var _serif_font_cn: SystemFont = null
static var _serif_font_display: SystemFont = null

## 获取复古中文宋体/明朝体（SystemFont 自动按序匹配系统字体）
static func get_serif_font_cn() -> SystemFont:
	if _serif_font_cn == null:
		_serif_font_cn = SystemFont.new()
		_serif_font_cn.font_names = PackedStringArray([
			"Source Han Serif SC",
			"Noto Serif CJK SC",
			"SimSun",
			"NSimSun",
			"Songti SC",
			"STSong"
		])
		_serif_font_cn.antialiasing = TextServer.FONT_ANTIALIASING_LCD
	return _serif_font_cn

## 获取古典衬线英文/数字字体（SystemFont 自动按序匹配系统字体）
static func get_serif_font_display() -> SystemFont:
	if _serif_font_display == null:
		_serif_font_display = SystemFont.new()
		_serif_font_display.font_names = PackedStringArray([
			"Cinzel",
			"EB Garamond",
			"Georgia",
			"Times New Roman",
			"Noto Serif"
		])
		_serif_font_display.antialiasing = TextServer.FONT_ANTIALIASING_LCD
	return _serif_font_display

## 将旧版或数据表中的色块 HEX 校准为 V3.0 复古矿物色板
static func resolve_mineral_chip_color(raw_hex: String, is_rare: bool = false, is_ability: bool = false) -> Color:
	if is_rare:
		return COLOR_RARE_BG
	if is_ability:
		return COLOR_MINERAL_PURPLE
	var col := Color(raw_hex)
	# 按 RGB 主分量映射至五大复古矿物色
	if col.r > 0.6 and col.g < 0.35 and col.b < 0.35:
		return COLOR_MINERAL_RED
	if col.b > 0.45 and col.r < 0.35 and col.g < 0.45:
		return COLOR_MINERAL_BLUE
	if col.g > 0.38 and col.r < 0.35:
		return COLOR_MINERAL_GREEN
	if col.r > 0.6 and col.g > 0.35 and col.b < 0.35:
		return COLOR_MINERAL_YELLOW
	if col.r > 0.25 and col.b > 0.35 and col.g < 0.35:
		return COLOR_MINERAL_PURPLE
	return col

# 4.7 交互高亮与警示状态色
const COLOR_HIGHLIGHT_LEGAL  := Color("#06d6a0") # 合法高亮光晕 (薄荷绿)
const COLOR_HIGHLIGHT_WARN   := Color("#ef476f") # 非法操作警示 (珊瑚红)
const COLOR_HIGHLIGHT_SELECT := Color("#ffd166") # 选中光影 (暖金黄)
const COLOR_SLOT_EMPTY_BORDER    := Color(0.35, 0.38, 0.44, 0.4) # 空槽虚影框
const COLOR_SLOT_EMPTY_BG        := Color(0.12, 0.14, 0.18, 0.4)
const COLOR_SLOT_LEGAL_BG        := Color(0.02, 0.84, 0.63, 0.12)
const COLOR_SLOT_LEGAL_SHADOW    := Color(0.02, 0.84, 0.63, 0.4)
const COLOR_SLOT_OCCUPIED_BG     := Color(0.1, 0.1, 0.1, 0.2)
const COLOR_SLOT_OCCUPIED_BORDER := Color(0.2, 0.2, 0.2, 0.3)

# 4.8 五维视觉高亮层级系统专属色板 (PRD #80 / #114)
const COLOR_ACTIVE_SEAT_GOLD     := Color("#FFD700") # 1. 当前行动玩家：尊贵帝皇金
const COLOR_GIVE_TARGET_EMERALD  := Color("#00FF88") # 2. 传牌目标玩家：定向翡翠绿
const COLOR_GIVE_SELECTED_BORDER := Color("#7CFFC4") # 2a. 传牌已选中目标高光亮翠边框
const COLOR_GIVE_SELECTED_BG     := Color(0.07, 0.34, 0.23, 0.98) # 2b. 传牌已选中目标深翠底衬
const COLOR_GIVE_SELECTED_BADGE  := Color("#059669") # 2c. 传牌已选中胶囊徽章实心绿底
const COLOR_GIVE_SELECTED_TEXT   := Color("#A7F3D0") # 2d. 传牌已选中辅助高亮字色
const COLOR_GIVE_SELECTED_SHADOW := Color(0.0, 1.0, 0.53, 0.85) # 2e. 传牌已选中目标常亮强光晕
const COLOR_GIVE_DIM_BORDER      := Color(0.24, 0.42, 0.34, 0.55) # 2f. 传牌未选中候选退隐边框
const COLOR_GIVE_DIM_BG          := Color(0.10, 0.13, 0.14, 0.74) # 2g. 传牌未选中候选退隐底色
const COLOR_GIVE_DIM_MODULATE    := Color(0.76, 0.80, 0.82, 0.85) # 2h. 传牌未选中候选退隐调暗
const COLOR_GIVE_DIM_TEXT        := Color(0.52, 0.65, 0.58, 1.0)  # 2i. 传牌未选中候选提示字色
const COLOR_GIVE_DIM_NAME_TEXT   := Color(0.72, 0.76, 0.80, 1.0)  # 2j. 传牌未选中候选名称字色
const COLOR_GIVE_HOVER_BORDER    := Color(0.0, 0.88, 0.48, 0.85)  # 2k. 传牌退隐候选悬停临时亮边
const COLOR_ACTIVE_CARD_CYAN     := Color("#38BDF8") # 3. 选中手牌：破空亮天蓝
const COLOR_RECIPE_FORGE_AMBER   := Color("#F97316") # 4. 激活配方槽位：炼金熔金红
const COLOR_CONSEC_HOLY_MINT     := Color("#A7F3D0") # 5. 可供奉永恒者：神圣圣光白绿

# 4.9 阵营色（表现层主权，替代直接依赖 EternalDatabase.COLOR_GROUP_*）
const COLOR_GROUP_A := Color("#38BDF8") # A 组：苍穹天青
const COLOR_GROUP_B := Color("#C084FC") # B 组：幽冥紫晶
const COLOR_GROUP_C := Color("#FB923C") # C 组：熔岩琥珀

# 4.10 星轨与评分星级
const COLOR_STAR_ACTIVE := Color("#FFD700")
const COLOR_STAR_EMPTY  := Color(0.25, 0.28, 0.35, 0.6)

# 4.11 稀有万能长角神鹿 (R 牌) 专属全息极光星钻色板
const COLOR_RARE_BG            := Color("#10131c")
const COLOR_RARE_DIAMOND_WHITE := Color("#f8faff")
const COLOR_RARE_AURA_CYAN     := Color("#38d9d6")
const COLOR_RARE_AURA_MAGENTA  := Color("#c77dff")
const COLOR_RARE_SHADOW        := Color(0.22, 0.85, 0.84, 0.45)

# 4.12 诅咒徽章暗底高辨识度荧光字色板 (PRD #102)
const COLOR_CURSE_TEXT_RED    := Color("#FF5A5F") # 美杜莎
const COLOR_CURSE_TEXT_BLUE   := Color("#38BDF8") # 米诺陶
const COLOR_CURSE_TEXT_GREEN  := Color("#4ADE80") # 克拉肯
const COLOR_CURSE_TEXT_YELLOW := Color("#FACC15") # 木乃伊
const COLOR_CURSE_TEXT_PURPLE := Color("#C084FC") # 吸血鬼
const COLOR_CURSE_TEXT_RARE   := Color("#38D9D6") # 女巫 R 牌
const COLOR_CURSE_TEXT_NUMBER := Color("#F8FAFC") # 数字类
const COLOR_CURSE_BAN_ICON    := Color("#FF4D4F") # 禁制符号 ✖

# 4.12b 卡牌/组件语义扩展色板 (Step 2c 抽离)
const COLOR_TRANSPARENT            := Color(0, 0, 0, 0)
const COLOR_PAPER_WARM             := Color("#f5f0e6")
const COLOR_INK_SOFT               := Color(0.2, 0.2, 0.2, 1.0)
const COLOR_SHADOW_CARD_STRONG     := Color(0, 0, 0, 0.45)
const COLOR_SHADOW_PANEL_DARK      := Color(0, 0, 0, 0.6)
const COLOR_FLASH_GOLD             := Color(1.4, 1.3, 0.8, 1.0)
const COLOR_FLASH_PURIFY           := Color(1.6, 2.0, 1.6, 1.0)
const COLOR_FLASH_REJECT           := Color(1.3, 0.5, 0.5, 1.0)
const COLOR_FLASH_BADGE_PURIFY     := Color(1.5, 2.0, 1.6, 1.0)
const COLOR_FLASH_RESTORE          := Color(1.35, 1.15, 1.15, 1.0)
const COLOR_PULSE_LEGAL            := Color(1.15, 1.15, 1.15, 1.0)
const COLOR_PULSE_CAMP             := Color(1.25, 1.25, 1.08, 1.0)
const COLOR_PULSE_HOVER_BRIGHT     := Color(1.2, 1.2, 1.2, 1.0)
const COLOR_PULSE_VORTEX           := Color(1.2, 1.1, 1.3, 1.0)
const COLOR_PULSE_ABILITY          := Color(1.2, 1.2, 1.0, 1.0)
const COLOR_MODULATE_CURSE_PEAK    := Color(1.38, 1.12, 1.12, 1.0)
const COLOR_CAMP_CARD_TEXT         := Color(0.25, 0.90, 0.58, 1.0)
const COLOR_CAMP_SLOT_BG           := Color(0.12, 0.38, 0.24, 0.55)
const COLOR_CAMP_SLOT_BORDER       := Color(1.0, 0.86, 0.26, 1.0)
const COLOR_CAMP_SLOT_SHADOW       := Color(0.25, 0.96, 0.60, 0.75)
const COLOR_CAMP_SLOT_TEXT         := Color(1.0, 0.92, 0.45, 1.0)
const COLOR_RARE_BORDER_SELECTED   := Color(1.0, 1.0, 1.0, 0.95)
const COLOR_RARE_SHADOW_SELECTED   := Color(0.35, 0.95, 1.0, 0.8)
const COLOR_RARE_BORDER_MUTED      := Color(0.22, 0.85, 0.84, 0.45)
const COLOR_SELECTED_CARD_SHADOW   := Color(0.22, 0.74, 0.97, 0.75)
const COLOR_ABILITY_SELECT_SHADOW  := Color(1.0, 0.82, 0.4, 0.7)
const COLOR_SLOT_REWARD_BG         := Color(0.10, 0.12, 0.18, 0.45)
const COLOR_SLOT_OCCUPIED_BORDER_L := Color(1.0, 0.85, 0.2, 1.0)
const COLOR_SLOT_OCCUPIED_SHADOW_L := Color(1.0, 0.85, 0.2, 0.55)
const COLOR_SLATE_SLEEP_BG         := Color(0.15, 0.16, 0.18, 0.90)
const COLOR_SLATE_SLEEP_BORDER     := Color(0.35, 0.37, 0.42, 0.80)
const COLOR_SLATE_DIM_TEXT         := Color(0.50, 0.52, 0.58, 1.0)
const COLOR_SLATE_MUTED_ICON       := Color(0.45, 0.47, 0.52, 0.75)
const COLOR_SLATE_BADGE_DIM        := Color(0.45, 0.47, 0.50, 0.42)
const COLOR_ETERNAL_DARK_PANEL     := Color(0.10, 0.11, 0.14, 0.96)
const COLOR_ETERNAL_SLEEP_MODULATE := Color(0.92, 0.94, 0.98, 1.0)
const COLOR_ETERNAL_PURIFIED_BG    := Color(0.07, 0.15, 0.13, 0.96)
const COLOR_ETERNAL_PURIFIED_BDR   := Color(0.22, 0.88, 0.58, 0.95)
const COLOR_ETERNAL_PURIFIED_SHD   := Color(0.20, 0.88, 0.58, 0.35)
const COLOR_ETERNAL_CURSE_ACTIVE_BDR := Color("#FF3B30")
const COLOR_ETERNAL_CURSE_ACTIVE_BG  := Color(0.30, 0.06, 0.08, 0.96)
const COLOR_ETERNAL_CURSE_ACTIVE_SHD := Color(1.0, 0.18, 0.18, 0.85)
const COLOR_ETERNAL_CURSE_CARD_BDR := Color(0.95, 0.30, 0.30, 0.92)
const COLOR_ETERNAL_CURSE_CARD_SHD := Color(0.8, 0.1, 0.1, 0.45)
const COLOR_CRAFT_CALL_BG          := Color(0.06, 0.20, 0.14, 0.92)
const COLOR_CRAFT_CALL_CARD_BG     := Color(0.08, 0.18, 0.14, 0.98)
const COLOR_CRAFT_SEL_BG           := Color(0.24, 0.16, 0.04, 0.94)
const COLOR_CRAFT_SEL_CARD_BG      := Color(0.22, 0.15, 0.07, 0.98)
const COLOR_CRAFT_CAND_BG          := Color(0.20, 0.11, 0.07, 0.90)
const COLOR_CRAFT_CAND_CARD_BG     := Color(0.18, 0.10, 0.09, 0.96)
const COLOR_CRAFT_CAND_BORDER      := Color(0.95, 0.65, 0.25, 0.95)
const COLOR_CRAFT_CAND_TEXT        := Color(1.0, 0.78, 0.45, 1.0)
const COLOR_SEAT_IDLE_BG           := Color(0.12, 0.14, 0.17, 0.85)
const COLOR_SEAT_IDLE_BORDER       := Color(0.25, 0.28, 0.35, 0.5)
const COLOR_SEAT_ACTIVE_BG         := Color(0.18, 0.16, 0.12, 0.98)
const COLOR_SEAT_ACTIVE_SHADOW     := Color(1.0, 0.75, 0.0, 0.6)
const COLOR_SEAT_GIVE_BG           := Color(0.08, 0.20, 0.16, 0.95)
const COLOR_SEAT_GIVE_SHADOW       := Color(0.0, 1.0, 0.53, 0.6)
const COLOR_SEAT_MUMMY_BG          := Color(0.22, 0.17, 0.10, 0.96)
const COLOR_SEAT_MUMMY_BG_INACTIVE := Color(0.18, 0.14, 0.09, 0.95)
const COLOR_SEAT_MUMMY_BORDER      := Color(1.0, 0.82, 0.25, 1.0)
const COLOR_SEAT_MUMMY_SHADOW      := Color(1.0, 0.78, 0.2, 0.65)
const COLOR_TERRAIN_DEFAULT_BG     := Color(0.12, 0.08, 0.04, 0.96)
const COLOR_TERRAIN_STACK_FILL     := Color(0.04, 0.05, 0.07, 0.65)
const COLOR_TERRAIN_SEAL_BG        := Color(0.08, 0.06, 0.06, 0.85)
const COLOR_TERRAIN_SEAL_BORDER    := Color(0.75, 0.22, 0.22, 1.0)
const COLOR_TERRAIN_SEAL_TEXT      := Color(0.95, 0.65, 0.65, 1.0)
const COLOR_TERRAIN_SEAL_BADGE     := Color(0.7, 0.4, 0.4, 1.0)
const COLOR_TERRAIN_FINAL_BADGE    := Color(0.95, 0.5, 0.3, 1.0)
const COLOR_VORTEX_BG              := Color(0.12, 0.11, 0.18, 0.75)
const COLOR_VORTEX_BORDER          := Color(0.35, 0.28, 0.45, 0.8)
const COLOR_VORTEX_LEGAL_BG        := Color(0.24, 0.16, 0.32, 0.9)
const COLOR_VORTEX_LEGAL_BORDER    := Color(0.85, 0.45, 1.0, 1.0)
const COLOR_VORTEX_LEGAL_SHADOW    := Color(0.85, 0.45, 1.0, 0.45)
const COLOR_ABILITY_SLOT_BG        := Color(0.12, 0.14, 0.18, 0.75)
const COLOR_ABILITY_SLOT_LEGAL_BG  := Color(0.18, 0.22, 0.16, 0.9)
const COLOR_ABILITY_BAR_FILL       := Color(0.2, 0.85, 0.6, 1.0)
const COLOR_ABILITY_BAR_FULL       := Color(1.0, 0.85, 0.3, 1.0)
const COLOR_TOKEN_HEART_HALO       := Color(0.9, 0.25, 0.3, 0.15)
const COLOR_TOKEN_HEART_BRASS_DARK := Color("#8c6818")
const COLOR_TOKEN_HEART_CORE_DARK  := Color("#3a0813")
const COLOR_TOKEN_HEART_FILL       := Color("#e63946")
const COLOR_TOKEN_HEART_RIM        := Color("#ff8fa3")
const COLOR_TOKEN_SPENT_RING_OUTER := Color("#1e2126")
const COLOR_TOKEN_SPENT_RING_INNER := Color("#2f343d")
const COLOR_TOKEN_SPENT_SLATE      := Color("#16181b")
const COLOR_TOKEN_STAR_EMPTY_FILL  := Color(0.22, 0.24, 0.28, 0.4)
const COLOR_TOKEN_STAR_EMPTY_LINE  := Color(0.45, 0.42, 0.35, 0.5)
const COLOR_WHITE_BRIGHT           := Color(1.0, 1.0, 1.0, 0.75)
const COLOR_WHITE_SOFT             := Color(1.0, 1.0, 1.0, 0.4)
const COLOR_WHITE_CORE             := Color(1.0, 1.0, 1.0, 0.65)

# 4.12c 牌桌与 Presenter 语义扩展色板 (Phase 2 收口)
const COLOR_SLOT_SEALED_MODULATE   := Color(0.45, 0.45, 0.45, 0.6)
const COLOR_BANNER_CAMP_BG         := Color(0.06, 0.22, 0.16, 0.96)
const COLOR_BANNER_CAMP_TEXT       := Color(1.0, 0.95, 0.72, 1.0)
const COLOR_PULSE_BANNER           := Color(1.12, 1.12, 1.04, 1.0)
const COLOR_PANEL_BG_DARK          := Color(0.12, 0.13, 0.16, 0.95)
const COLOR_PANEL_BORDER_SLATE     := Color(0.35, 0.40, 0.48, 0.45)
const COLOR_HAND_PANEL_ACTIVE_BG   := Color(0.16, 0.18, 0.24, 0.95)
const COLOR_HAND_PANEL_IDLE_BG     := Color(0.10, 0.11, 0.14, 0.85)
const COLOR_HAND_PANEL_IDLE_BDR    := Color(0.28, 0.32, 0.40, 0.5)
const COLOR_HAND_DIM_MODULATE      := Color(0.65, 0.65, 0.68, 0.85)
const COLOR_HAND_EMPTY_MUMMY_BG    := Color(0.08, 0.08, 0.10, 0.75)
const COLOR_HAND_MUMMY_BANNER      := Color(1.0, 0.86, 0.35, 1.0)
const COLOR_HAND_MUMMY_SHADOW      := Color(1.0, 0.78, 0.2, 0.55)
const COLOR_HAND_DRAW_FLASH        := Color(1.35, 1.25, 0.85, 1.0)
const COLOR_TERRAIN_FALLBACK_BG    := Color(0.12, 0.14, 0.18, 0.95)
const COLOR_TERRAIN_FALLBACK_BDR   := Color(0.4, 0.45, 0.55, 0.8)
const COLOR_TERRAIN_SEALED_MOD     := Color(0.5, 0.5, 0.5, 0.8)
const COLOR_TERRAIN_BADGE_BG       := Color(0.18, 0.12, 0.05, 0.95)
const COLOR_TERRAIN_BADGE_BDR      := Color(0.95, 0.75, 0.25, 0.9)
const COLOR_TERRAIN_BADGE_TEXT     := Color(1.0, 0.92, 0.65, 1.0)
const COLOR_VORTEX_RARE_TEXT       := Color(1.0, 0.7, 1.0, 1.0)
const COLOR_VORTEX_NORMAL_TEXT     := Color(0.85, 0.75, 0.95, 1.0)
const COLOR_BTN_USED_DIM           := Color(0.4, 0.4, 0.4, 0.5)
const COLOR_BTN_NO_TARGET_DIM      := Color(0.7, 0.7, 0.7, 0.7)
const COLOR_BOARD_RIVER_TITLE      := Color(0.3, 0.7, 0.95, 1.0)
const COLOR_BOARD_GIVE_ACCENT      := Color(0.9, 0.4, 0.5, 1.0)
const COLOR_BOARD_HEART_LABEL      := Color(0.95, 0.4, 0.4, 1.0)
const COLOR_BOARD_RECIPE_LABEL     := Color(0.95, 0.82, 0.45, 1.0)

# 4.13 语义色 Token 映射表 (供 TooltipData / 数据驱动表现层按语义解析)
const COLOR_TOKENS: Dictionary = {
	&"table_bg": COLOR_TABLE_BG,
	&"surface_deep": COLOR_SURFACE_DEEP,
	&"surface_obsidian": COLOR_SURFACE_OBSIDIAN,
	&"surface_overlay": COLOR_SURFACE_OVERLAY,
	&"text_primary": COLOR_LIGHT_TEXT,
	&"text_secondary": COLOR_TEXT_SECONDARY,
	&"text_muted": COLOR_TEXT_MUTED,
	&"accent_gold": COLOR_GOLD_ACCENT,
	&"accent_amber": COLOR_ACCENT_AMBER,
	&"success": COLOR_STATUS_SUCCESS,
	&"info": COLOR_STATUS_INFO,
	&"warning": COLOR_STATUS_WARNING,
	&"danger": COLOR_STATUS_DANGER,
	&"group_a": COLOR_GROUP_A,
	&"group_b": COLOR_GROUP_B,
	&"group_c": COLOR_GROUP_C,
}

# ==============================================================================
# 5. 语义解析与视觉工厂方法
# ==============================================================================

## 按语义令牌名称解析颜色，未命中时返回回退色
static func resolve_color(token: StringName, fallback: Color = COLOR_LIGHT_TEXT) -> Color:
	if token == &"":
		return fallback
	return COLOR_TOKENS.get(token, fallback)

## 返回替换透明度后的新颜色，避免表现层散落 Color(c.r, c.g, c.b, a) 硬编码
static func with_alpha(c: Color, alpha: float) -> Color:
	return Color(c.r, c.g, c.b, alpha)

## 获取阵营组别 (A / B / C) 专属表现层颜色
static func get_group_color(group_id: Variant) -> Color:
	if group_id == null:
		return COLOR_LIGHT_TEXT
	var g := str(group_id).strip_edges().to_upper()
	match g:
		"A", "GROUP_A":
			return COLOR_GROUP_A
		"B", "GROUP_B":
			return COLOR_GROUP_B
		"C", "GROUP_C":
			return COLOR_GROUP_C
		_:
			return COLOR_LIGHT_TEXT

## 通用纯平/微边框 StyleBoxFlat 工厂
static func make_flat_style(
	bg_color: Color,
	border_color: Color = COLOR_BORDER_SUBTLE,
	radius: int = RADIUS_LG,
	border_width: int = 1
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border_width)
	sb.border_color = border_color
	return sb

## 获取花色对应的颜色
static func get_suit_color(color_enum: CardDefinition.CardColor) -> Color:
	match color_enum:
		CardDefinition.CardColor.RED: return COLOR_SUIT_RED
		CardDefinition.CardColor.BLUE: return COLOR_SUIT_BLUE
		CardDefinition.CardColor.GREEN: return COLOR_SUIT_GREEN
		CardDefinition.CardColor.YELLOW: return COLOR_SUIT_YELLOW
		CardDefinition.CardColor.PURPLE: return COLOR_SUIT_PURPLE
		_: return COLOR_SUIT_FALLBACK

## 获取诅咒徽章目标文字的暗底高对比荧光配色 (PRD #102)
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

## 获取花色对应的几何辅助符号 (色弱辅助)
static func get_suit_symbol(color_enum: CardDefinition.CardColor) -> String:
	match color_enum:
		CardDefinition.CardColor.RED: return "▲"
		CardDefinition.CardColor.BLUE: return "◆"
		CardDefinition.CardColor.GREEN: return "✚"
		CardDefinition.CardColor.YELLOW: return "●"
		CardDefinition.CardColor.PURPLE: return "⬣"
		_: return "•"

## 获取花色本地化名称
static func get_suit_name_cn(color_enum: CardDefinition.CardColor) -> String:
	match color_enum:
		CardDefinition.CardColor.RED: return TranslationServer.translate(LocalizationKeys.UI_SUIT_RED)
		CardDefinition.CardColor.BLUE: return TranslationServer.translate(LocalizationKeys.UI_SUIT_BLUE)
		CardDefinition.CardColor.GREEN: return TranslationServer.translate(LocalizationKeys.UI_SUIT_GREEN)
		CardDefinition.CardColor.YELLOW: return TranslationServer.translate(LocalizationKeys.UI_SUIT_YELLOW)
		CardDefinition.CardColor.PURPLE: return TranslationServer.translate(LocalizationKeys.UI_SUIT_PURPLE)
		_: return TranslationServer.translate(LocalizationKeys.UI_SUIT_NONE)

## 统一格式化卡牌简称（兼容数字牌、双色牌、能力牌、稀有 R 牌）
static func format_card_brief(card: CardInstance) -> String:
	if card == null or card.definition == null:
		return TranslationServer.translate(LocalizationKeys.UI_BOARD_BRIEF_UNKNOWN_CARD)
	if card.is_rare_wild():
		return TranslationServer.translate(LocalizationKeys.UI_BOARD_BRIEF_RARE_CARD)
	if card.definition.card_type == CardDefinition.CardType.ABILITY:
		return InputStateMachine.get_ability_short_name(card.definition.ability_id) + TranslationServer.translate(LocalizationKeys.UI_BOARD_BRIEF_ABILITY_SUFFIX)
	if card.definition.is_dual_color():
		return "%s/%s %d" % [
			get_suit_name_cn(card.definition.primary_color),
			get_suit_name_cn(card.definition.secondary_color),
			card.get_effective_number()
		]
	var cname := get_suit_name_cn(card.definition.primary_color)
	return "%s %d" % [cname, card.get_effective_number()]

## 创建实体卡牌的圆角带投影 StyleBoxFlat
static func create_card_base_style(
	bg_color: Color = COLOR_IVORY_PAPER,
	border_color: Color = COLOR_CARD_BORDER_SUBTLE,
	radius: int = RADIUS_MD
) -> StyleBoxFlat:
	var sb := make_flat_style(bg_color, border_color, radius, 1)
	sb.shadow_color = COLOR_SHADOW_CARD
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 3)
	return sb

## 创建万能长角神鹿 R 牌专属极光星钻 StyleBoxFlat (黑晶全息质感)
static func create_rare_card_base_style(
	border_color: Color = COLOR_RARE_AURA_CYAN,
	radius: int = RADIUS_MD
) -> StyleBoxFlat:
	var sb := make_flat_style(COLOR_RARE_BG, border_color, radius, 2)
	sb.shadow_color = COLOR_RARE_SHADOW
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 3)
	return sb

## 创建插槽的虚线/边框 StyleBoxFlat
static func create_slot_style(is_legal: bool = false, is_occupied: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(RADIUS_MD)
	sb.set_border_width_all(2)
	if is_legal:
		sb.bg_color = COLOR_SLOT_LEGAL_BG
		sb.border_color = COLOR_HIGHLIGHT_LEGAL
		sb.shadow_color = COLOR_SLOT_LEGAL_SHADOW
		sb.shadow_size = 6
	elif is_occupied:
		sb.bg_color = COLOR_SLOT_OCCUPIED_BG
		sb.border_color = COLOR_SLOT_OCCUPIED_BORDER
	else:
		sb.bg_color = COLOR_SLOT_EMPTY_BG
		sb.border_color = COLOR_SLOT_EMPTY_BORDER
	return sb

## 创建深色桌游区域底板 StyleBoxFlat
static func create_panel_style(
	bg_color: Color = COLOR_TABLE_PANEL,
	border_color: Color = COLOR_BORDER_SUBTLE,
	radius: int = RADIUS_LG,
	border_width: int = 1
) -> StyleBoxFlat:
	var sb := make_flat_style(bg_color, border_color, radius, border_width)
	sb.shadow_color = COLOR_SHADOW_PANEL
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	return sb

## 创建精致桌游按钮常规样式
static func create_button_style(
	bg_color: Color = COLOR_BTN_BG,
	border_color: Color = COLOR_BTN_BORDER,
	radius: int = RADIUS_MD
) -> StyleBoxFlat:
	var sb := make_flat_style(bg_color, border_color, radius, 1)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

## 创建按钮悬停高亮样式
static func create_button_hover_style(
	bg_color: Color = COLOR_BTN_BG_HOVER,
	border_color: Color = COLOR_BTN_BORDER_HOVER,
	radius: int = RADIUS_MD
) -> StyleBoxFlat:
	var sb := create_button_style(bg_color, border_color, radius)
	sb.shadow_color = COLOR_BTN_HOVER_SHADOW
	sb.shadow_size = 4
	return sb

## 创建按钮按下样式
static func create_button_pressed_style(
	bg_color: Color = COLOR_BTN_BG_PRESSED,
	border_color: Color = COLOR_BTN_BORDER_PRESSED,
	radius: int = RADIUS_MD
) -> StyleBoxFlat:
	return create_button_style(bg_color, border_color, radius)

## 创建按钮禁用样式
static func create_button_disabled_style() -> StyleBoxFlat:
	return create_button_style(COLOR_BTN_BG_DISABLED, COLOR_BTN_BORDER_DISABLED, RADIUS_MD)

## 为任意 Button 一键应用印刷风古金质感 Theme
static func apply_button_theme(btn: Button) -> void:
	if btn == null:
		return
	btn.add_theme_stylebox_override("normal", create_button_style())
	btn.add_theme_stylebox_override("hover", create_button_hover_style())
	btn.add_theme_stylebox_override("pressed", create_button_pressed_style())
	btn.add_theme_stylebox_override("disabled", create_button_disabled_style())
	btn.add_theme_color_override("font_color", COLOR_LIGHT_TEXT)
	btn.add_theme_color_override("font_hover_color", COLOR_BTN_TEXT_HOVER)
	btn.add_theme_color_override("font_disabled_color", COLOR_TEXT_DISABLED)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	bind_button_click_sfx(btn)

## 统一安全触发 AudioManager 音效（无 Autoload 时静默忽略）
static func play_ui_sfx(sfx_id: StringName, pitch_jitter: float = 0.0) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var am := tree.root.get_node_or_null("AudioManager")
	if am != null and am.has_method("play_sfx_by_id"):
		am.play_sfx_by_id(sfx_id, pitch_jitter)

## 幂等为按钮绑定统一点击音效（全局统一使用 U-01，与 AudioManager node_added 共用标记防双响）
static func bind_button_click_sfx(btn: Button) -> void:
	if btn == null or btn.get_meta("_audio_sfx_bound", false) or btn.get_meta("_suppress_click_sfx", false):
		return
	btn.set_meta("_audio_sfx_bound", true)
	btn.pressed.connect(func() -> void:
		play_ui_sfx(&"U-01", 0.025)
	)

## 为主按钮应用 V3.0 新艺术扁平版画贴图样式（贴图缺失时自动回退至 apply_button_theme）
static func apply_primary_art_button_theme(btn: Button) -> void:
	if btn == null:
		return
	var btn_tex := ArtCatalog.load_texture(ArtCatalog.PATH_UI_BUTTON_PRIMARY)
	if btn_tex == null:
		apply_button_theme(btn)
		return
	btn.add_theme_stylebox_override("normal", ArtCatalog.make_scaled_h3_stylebox(btn_tex, 0.145, 0.145, 38, Color.WHITE))
	btn.add_theme_stylebox_override("hover", ArtCatalog.make_scaled_h3_stylebox(btn_tex, 0.145, 0.145, 38, Color(1.08, 1.05, 0.96, 1.0)))
	btn.add_theme_stylebox_override("pressed", ArtCatalog.make_scaled_h3_stylebox(btn_tex, 0.145, 0.145, 38, Color(0.86, 0.84, 0.80, 1.0)))
	btn.add_theme_stylebox_override("disabled", ArtCatalog.make_scaled_h3_stylebox(btn_tex, 0.145, 0.145, 38, Color(0.55, 0.55, 0.55, 0.6)))
	btn.add_theme_color_override("font_color", COLOR_LIGHT_TEXT)
	btn.add_theme_color_override("font_hover_color", COLOR_BTN_TEXT_HOVER)
	btn.add_theme_color_override("font_disabled_color", COLOR_TEXT_DISABLED)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	bind_button_click_sfx(btn)

## 为小面板应用 V3.0 新艺术纸纹细框贴图样式（贴图缺失时自动回退）
static func apply_small_art_panel_theme(panel: Control) -> void:
	if panel == null:
		return
	var panel_tex := ArtCatalog.load_texture(ArtCatalog.PATH_UI_PANEL_SMALL)
	if panel_tex == null:
		return
	panel.add_theme_stylebox_override("panel", ArtCatalog.make_scaled_9slice_stylebox(panel_tex, 0.115, 16, Color(1, 1, 1, 0.95)))

## 为 ScrollContainer 应用 6px 扁平暗金轨与胶囊滑块主题 (PRD 3.2 规范)
static func apply_gold_scroll_container_theme(scroll_container: ScrollContainer) -> void:
	if scroll_container == null:
		return
	var h_bar := scroll_container.get_h_scroll_bar()
	if h_bar:
		apply_gold_h_scrollbar_theme(h_bar)

## 为 HScrollBar 应用 6px 扁平暗金样式 (PRD 3.2 规范)
static func apply_gold_h_scrollbar_theme(h_bar: HScrollBar) -> void:
	if h_bar == null:
		return
	h_bar.custom_minimum_size.y = 6

	var track_sb := StyleBoxFlat.new()
	track_sb.bg_color = COLOR_SCROLL_TRACK
	track_sb.set_corner_radius_all(3)
	track_sb.content_margin_top = 0
	track_sb.content_margin_bottom = 0
	track_sb.content_margin_left = 0
	track_sb.content_margin_right = 0

	var grabber_sb := StyleBoxFlat.new()
	grabber_sb.bg_color = COLOR_SCROLL_GRABBER
	grabber_sb.set_corner_radius_all(3)

	var grabber_hl_sb := StyleBoxFlat.new()
	grabber_hl_sb.bg_color = COLOR_SCROLL_GRABBER_HOVER
	grabber_hl_sb.set_corner_radius_all(3)

	var grabber_press_sb := StyleBoxFlat.new()
	grabber_press_sb.bg_color = COLOR_SCROLL_GRABBER_PRESSED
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

## 统一为 BoardView 牌桌静态容器与初始标签应用语义色 Token、圆角边框与本地化默认文案
static func apply_board_theme_and_texts(board: Control) -> void:
	if board == null:
		return
	var table_bg := board.get_node_or_null("TableBg") as ColorRect
	if table_bg != null:
		table_bg.color = COLOR_TABLE_BG
		if table_bg.get_node_or_null("ArtTabletopBgLayer") == null:
			var bg_tex := ArtCatalog.load_texture(ArtCatalog.PATH_BG_TABLETOP)
			if bg_tex != null:
				var tr := TextureRect.new()
				tr.name = "ArtTabletopBgLayer"
				tr.texture = bg_tex
				tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
				tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				tr.modulate = Color(1, 1, 1, 0.35)
				table_bg.add_child(tr)
	var row_tracks := {
		"%Row0": ArtCatalog.PATH_BOARD_MOUNTAIN_TRACK,
		"%Row1": ArtCatalog.PATH_BOARD_CAVE_TRACK,
		"%Row2": ArtCatalog.PATH_BOARD_CAMP_TRACK,
	}
	for row_path in row_tracks:
		var row_ctrl := board.get_node_or_null(row_path) as Control
		if row_ctrl != null:
			row_ctrl.custom_minimum_size.y = 176
			var track_tex := ArtCatalog.load_texture(row_tracks[row_path])
			if track_tex != null and not row_ctrl.draw.is_connected(ThemeStyles._on_row0_draw_track):
				row_ctrl.draw.connect(ThemeStyles._on_row0_draw_track.bind(row_ctrl, track_tex))
	var center_field := board.get_node_or_null("%CenterFieldPanel") as PanelContainer
	if center_field != null:
		var clean_sb := make_flat_style(Color(0.11, 0.13, 0.17, 0.45), Color(0, 0, 0, 0), RADIUS_LG, 0)
		center_field.add_theme_stylebox_override("panel", clean_sb)
	var panel_sb := make_flat_style(COLOR_PANEL_BG_DARK, COLOR_PANEL_BORDER_SLATE, RADIUS_LG, 1)
	panel_sb.shadow_color = COLOR_SHADOW_CARD
	panel_sb.shadow_size = 6
	for panel_path in ["%LeftJewelWorkshop", "%CenterFieldPanel", "%RightObjectivePanel", "%BottomArea"]:
		var panel := board.get_node_or_null(panel_path) as PanelContainer
		if panel != null:
			panel.add_theme_stylebox_override("panel", panel_sb)
	var color_map := {
		"%HeaderLabel": COLOR_STATUS_SUCCESS,
		"%RecipeBox/Label": COLOR_BOARD_RECIPE_LABEL,
		"%ObjectiveTitle": COLOR_BOARD_RECIPE_LABEL,
		"%RiverTitle": COLOR_BOARD_RIVER_TITLE,
		"%StageTitleLabel": COLOR_BOARD_RECIPE_LABEL,
		"%TurnLabel": COLOR_LIGHT_TEXT,
		"%JewelCountLabel": COLOR_LIGHT_TEXT,
		"%BtnConfirmCraft": COLOR_HIGHLIGHT_LEGAL,
		"%HeartLabel": COLOR_BOARD_HEART_LABEL,
		"%AbilitySlotLabel": COLOR_TEXT_SECONDARY,
		"%VortexSlotLabel": COLOR_VORTEX_NORMAL_TEXT,
		"%TargetLabel": COLOR_STATUS_WARNING,
		"%BtnConfirmGive": COLOR_GIVE_TARGET_EMERALD,
		"%RuleLabel": COLOR_LIGHT_TEXT,
		"%RiverCountLabel": COLOR_TEXT_SECONDARY,
		"%RarePreviewLabel": COLOR_BOARD_RECIPE_LABEL,
		"%HandTitle": COLOR_HIGHLIGHT_SELECT,
		"%SealBonus0": COLOR_MINERAL_IVORY,
		"%SealBonus1": COLOR_MINERAL_IVORY,
		"%SealBonus2": COLOR_MINERAL_YELLOW,
	}
	for node_path in color_map:
		var ctrl := board.get_node_or_null(node_path) as Control
		if ctrl != null:
			ctrl.add_theme_color_override("font_color", color_map[node_path])
	var seal_panel_sb := make_flat_style(Color(0.055, 0.086, 0.141, 0.62), with_alpha(COLOR_MINERAL_GOLD, 0.45), RADIUS_SM, 1)
	seal_panel_sb.content_margin_left = 8
	seal_panel_sb.content_margin_right = 8
	seal_panel_sb.content_margin_top = 6
	seal_panel_sb.content_margin_bottom = 6
	for seal_path in ["%SealBonus0", "%SealBonus1", "%SealBonus2"]:
		var seal_lbl := board.get_node_or_null(seal_path) as Label
		if seal_lbl != null:
			seal_lbl.custom_minimum_size.x = 156
			seal_lbl.add_theme_font_override("font", get_serif_font_cn())
			seal_lbl.add_theme_stylebox_override("normal", seal_panel_sb)
	var default_texts := {
		"%TurnLabel": TranslationServer.translate(LocalizationKeys.UI_BOARD_TURN_HEADER_FMT) % [1, "Golem A"],
		"%JewelCountLabel": TranslationServer.translate(LocalizationKeys.UI_BOARD_JEWEL_COUNT_FMT) % [8, 8],
		"%HeartLabel": TranslationServer.translate(LocalizationKeys.UI_BOARD_HEART_COUNT_FMT) % [3, 3, 0],
		"%AbilitySlotLabel": TranslationServer.translate(LocalizationKeys.UI_BOARD_ABILITY_SLOT_FMT) % 0,
		"%VortexSlotLabel": TranslationServer.translate(LocalizationKeys.UI_BOARD_VORTEX_NORMAL_FMT) % 0,
		"%TargetLabel": TranslationServer.translate(LocalizationKeys.UI_BOARD_GIVE_TARGET_FMT) % TranslationServer.translate(LocalizationKeys.UI_BOARD_GIVE_TARGET_UNSELECTED_HINT),
		"%RiverCountLabel": TranslationServer.translate(LocalizationKeys.UI_BOARD_RIVER_CAPACITY_FMT) % 0,
		"%RarePreviewLabel": TranslationServer.translate(LocalizationKeys.UI_BOARD_RARE_POOL_FMT) % [3, TranslationServer.translate(LocalizationKeys.UI_BOARD_RARE_POOL_GAMEOVER_SUFFIX)],
		"%HandTitle": TranslationServer.translate(LocalizationKeys.UI_BOARD_HAND_TITLE_FMT) % ["Golem A", 3],
		"%SealBonus0": TranslationServer.translate(LocalizationKeys.UI_BOARD_SEAL_ROW0_PROGRESS_FMT) % 0,
		"%SealBonus1": TranslationServer.translate(LocalizationKeys.UI_BOARD_SEAL_ROW1_PROGRESS_FMT) % 0,
		"%SealBonus2": TranslationServer.translate(LocalizationKeys.UI_BOARD_SEAL_ROW2_PROGRESS_FMT) % 0,
	}
	for node_path in default_texts:
		var lbl := board.get_node_or_null(node_path) as Label
		if lbl != null:
			lbl.text = default_texts[node_path]

static func _on_row0_draw_track(row0: Control, track_tex: Texture2D) -> void:
	if row0 != null and track_tex != null:
		row0.draw_texture_rect(track_tex, Rect2(Vector2.ZERO, row0.size), false, Color(0.82, 0.85, 0.90, 0.50))
		row0.draw_rect(Rect2(Vector2.ZERO, row0.size), Color(0.055, 0.086, 0.141, 0.22), true)
