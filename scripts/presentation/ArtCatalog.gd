## 美术资产统一注册与安全加载目录服务 (V3.0 新艺术复古塔罗体系)
## 负责集中管理 res://assets/ 贴图路径映射、内存缓存与缺失回退，避免各视图硬编码路径。
class_name ArtCatalog
extends RefCounted

# ==============================================================================
# 1. 资产路径常量注册表
# ==============================================================================

# 品牌与背景
const PATH_BRAND_ICON := "res://assets/brand/A-03.jpg"
const PATH_BG_TABLETOP := "res://assets/backgrounds/B-03.jpg"

# 版图组件
const PATH_BOARD_REVIVAL_PANEL := "res://assets/board/C-01.jpg"
const PATH_BOARD_ETERNAL_EMPTY_SHRINE := "res://assets/board/C-02.jpg"
const PATH_BOARD_ETERNAL_PURIFY_OVERLAY := "res://assets/board/C-03.png"
const PATH_BOARD_JEWEL_WORKSHOP_ASTROLABE := "res://assets/board/C-04.png"
const PATH_BOARD_MOUNTAIN_TRACK := "res://assets/board/C-08.jpg"
const PATH_BOARD_CAVE_TRACK := "res://assets/board/C-09.jpg"
const PATH_BOARD_CAMP_TRACK := "res://assets/board/C-10.jpg"
const PATH_BOARD_FIELD_SLOT := "res://assets/board/C-11.png"
const PATH_BOARD_RIVER_TRACK := "res://assets/board/C-15.jpg"
const PATH_BOARD_RIVER_REWARD_BASE := "res://assets/board/C-16.jpg"
const PATH_BOARD_VORTEX_WELL := "res://assets/board/C-17.png"
const PATH_BOARD_TERRAIN_DECK_BASE := "res://assets/board/C-18.jpg"
const PATH_BOARD_SEAT_PANEL := "res://assets/board/C-19.png"

# 卡牌系统
const PATH_CARD_BACK_COMMON := "res://assets/cards/backs/D-01.jpg"
const PATH_CARD_BASE_PAPER := "res://assets/cards/frames/D-09.jpg"
const PATH_CARD_FRAME_RED := "res://assets/cards/frames/D-10.png"
const PATH_CARD_FRAME_BLUE := "res://assets/cards/frames/D-11.png"
const PATH_CARD_FRAME_GREEN := "res://assets/cards/frames/D-12.png"
const PATH_CARD_FRAME_YELLOW := "res://assets/cards/frames/D-13.png"
const PATH_CARD_FRAME_PURPLE := "res://assets/cards/frames/D-14.png"
const PATH_CARD_FRAME_DUAL_RG := "res://assets/cards/frames/D-15.png"
const PATH_CARD_FRAME_DUAL_BY := "res://assets/cards/frames/D-16.png"
const PATH_CARD_FRAME_ABILITY := "res://assets/cards/frames/D-33.png"
const PATH_CARD_FRAME_ETERNAL := "res://assets/cards/frames/E-00.png"
const PATH_CARD_ILLUST_PHOENIX_ABILITY := "res://assets/cards/illustrations/D-34.jpg"
const PATH_CARD_ILLUST_CAMP := "res://assets/cards/illustrations/D-50.jpg"
const PATH_CARD_ILLUST_MOUNTAIN := "res://assets/cards/illustrations/D-51.jpg"
const PATH_CARD_ILLUST_CAVE := "res://assets/cards/illustrations/D-52.jpg"
const PATH_CARD_TOTEM_RED := "res://assets/cards/totems/D-17.png"
const PATH_CARD_TOTEM_BLUE := "res://assets/cards/totems/D-18.png"
const PATH_CARD_TOTEM_GREEN := "res://assets/cards/totems/D-19.png"
const PATH_CARD_TOTEM_YELLOW := "res://assets/cards/totems/D-20.png"
const PATH_CARD_TOTEM_PURPLE := "res://assets/cards/totems/D-21.png"

# 永恒者
const PATH_ETERNAL_PORTRAIT_PHOENIX := "res://assets/eternals/portraits/E-01.jpg"
const PATH_ETERNAL_PORTRAIT_MERMAID := "res://assets/eternals/portraits/E-02.jpg"
const PATH_ETERNAL_PORTRAIT_KING := "res://assets/eternals/portraits/E-03.jpg"
const PATH_ETERNAL_PORTRAIT_GHOST := "res://assets/eternals/portraits/E-05.jpg"
const PATH_ETERNAL_PORTRAIT_SKELETON := "res://assets/eternals/portraits/E-06.jpg"
const PATH_ETERNAL_PORTRAIT_WITCH := "res://assets/eternals/portraits/E-07.jpg"
const PATH_ETERNAL_PORTRAIT_MEDUSA := "res://assets/eternals/portraits/E-09.jpg"
const PATH_ETERNAL_PORTRAIT_MINOTAUR := "res://assets/eternals/portraits/E-10.jpg"
const PATH_ETERNAL_PORTRAIT_KRAKEN := "res://assets/eternals/portraits/E-11.jpg"
const PATH_ETERNAL_SEAL_PHOENIX := "res://assets/eternals/seals/E-01-S.png"

# 角色与魔像
const PATH_CHAR_GOLEM_ALPHA := "res://assets/characters/F-01.jpg"

# 代币与图标
const PATH_ICON_RUBY := "res://assets/icons/G-05.png"
const PATH_ICON_RED_NUMBER := "res://assets/icons/G-20.png"
const PATH_ICON_CURSE_BAN := "res://assets/icons/G-30.png"

# UI 组件与特效
const PATH_UI_PANEL_SMALL := "res://assets/ui/H-02.jpg"
const PATH_UI_BUTTON_PRIMARY := "res://assets/ui/H-04.png"
const PATH_VFX_CARD_SELECT := "res://assets/vfx/I-10.png"

# ==============================================================================
# 2. 缓存与安全加载器
# ==============================================================================

static var _texture_cache: Dictionary = {}

## 安全加载 Texture2D；若路径不存在或加载失败则返回 null（触发调用方纯色/符号回退）。
static func load_texture(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if _texture_cache.has(res_path):
		return _texture_cache[res_path] as Texture2D
	if not ResourceLoader.exists(res_path):
		_texture_cache[res_path] = null
		return null
	var res := ResourceLoader.load(res_path)
	var tex := res as Texture2D
	_texture_cache[res_path] = tex
	return tex

## 清空贴图缓存（供测试或热重载使用）。
static func clear_cache() -> void:
	_texture_cache.clear()

# ==============================================================================
# 3. 语义化资产查询接口（缺失时返回 null，交由视图优雅回退）
# ==============================================================================

## 获取数字卡通用浅色纸纹底板 (D-09)
static func get_card_base_texture() -> Texture2D:
	return load_texture(PATH_CARD_BASE_PAPER)

## 获取通用卡背贴图 (D-01)
static func get_card_back_texture() -> Texture2D:
	return load_texture(PATH_CARD_BACK_COMMON)

## 按花色获取数字卡卡框贴图（支持五色单色卡框与红绿/蓝黄双色卡框）
static func get_card_frame_texture(
	primary: CardDefinition.CardColor,
	secondary: CardDefinition.CardColor = CardDefinition.CardColor.NONE,
	is_rare_wild: bool = false
) -> Texture2D:
	if is_rare_wild:
		return null
	if secondary != CardDefinition.CardColor.NONE:
		var has_rg := (primary == CardDefinition.CardColor.RED and secondary == CardDefinition.CardColor.GREEN) or (primary == CardDefinition.CardColor.GREEN and secondary == CardDefinition.CardColor.RED)
		if has_rg:
			return load_texture(PATH_CARD_FRAME_DUAL_RG)
		var has_by := (primary == CardDefinition.CardColor.BLUE and secondary == CardDefinition.CardColor.YELLOW) or (primary == CardDefinition.CardColor.YELLOW and secondary == CardDefinition.CardColor.BLUE)
		if has_by:
			return load_texture(PATH_CARD_FRAME_DUAL_BY)
		return null
	match primary:
		CardDefinition.CardColor.RED:
			return load_texture(PATH_CARD_FRAME_RED)
		CardDefinition.CardColor.BLUE:
			return load_texture(PATH_CARD_FRAME_BLUE)
		CardDefinition.CardColor.GREEN:
			return load_texture(PATH_CARD_FRAME_GREEN)
		CardDefinition.CardColor.YELLOW:
			return load_texture(PATH_CARD_FRAME_YELLOW)
		CardDefinition.CardColor.PURPLE:
			return load_texture(PATH_CARD_FRAME_PURPLE)
		_:
			return null

## 按花色获取数字卡图腾装饰贴图（红 D-17 / 蓝 D-18 / 绿 D-19 / 黄 D-20 / 紫 D-21）
static func get_card_totem_texture(primary: CardDefinition.CardColor) -> Texture2D:
	match primary:
		CardDefinition.CardColor.RED:
			return load_texture(PATH_CARD_TOTEM_RED)
		CardDefinition.CardColor.BLUE:
			return load_texture(PATH_CARD_TOTEM_BLUE)
		CardDefinition.CardColor.GREEN:
			return load_texture(PATH_CARD_TOTEM_GREEN)
		CardDefinition.CardColor.YELLOW:
			return load_texture(PATH_CARD_TOTEM_YELLOW)
		CardDefinition.CardColor.PURPLE:
			return load_texture(PATH_CARD_TOTEM_PURPLE)
		_:
			return null

## 获取能力卡通用卡框贴图 (D-33)
static func get_ability_frame_texture() -> Texture2D:
	return load_texture(PATH_CARD_FRAME_ABILITY)

## 按能力 ID 获取能力卡插画贴图（当前提供凤凰能力卡 D-34）
static func get_ability_illustration_texture(ability_id: StringName) -> Texture2D:
	match ability_id:
		&"ABILITY_PHOENIX", &"ABILITY_REFRESH_HEART":
			return load_texture(PATH_CARD_ILLUST_PHOENIX_ABILITY)
		_:
			return null

## 获取永恒者通用卡框贴图 (E-00)
static func get_eternal_frame_texture() -> Texture2D:
	return load_texture(PATH_CARD_FRAME_ETERNAL)

## 按永恒者 ID 获取复苏态立绘贴图
static func get_eternal_portrait_texture(eternal_id: StringName) -> Texture2D:
	match eternal_id:
		&"ET_PHOENIX":
			return load_texture(PATH_ETERNAL_PORTRAIT_PHOENIX)
		&"ET_MERMAID":
			return load_texture(PATH_ETERNAL_PORTRAIT_MERMAID)
		&"ET_KING":
			return load_texture(PATH_ETERNAL_PORTRAIT_KING)
		&"ET_GHOST":
			return load_texture(PATH_ETERNAL_PORTRAIT_GHOST)
		&"ET_SKELETON":
			return load_texture(PATH_ETERNAL_PORTRAIT_SKELETON)
		&"ET_WITCH":
			return load_texture(PATH_ETERNAL_PORTRAIT_WITCH)
		&"ET_MEDUSA":
			return load_texture(PATH_ETERNAL_PORTRAIT_MEDUSA)
		&"ET_MINOTAUR":
			return load_texture(PATH_ETERNAL_PORTRAIT_MINOTAUR)
		&"ET_KRAKEN":
			return load_texture(PATH_ETERNAL_PORTRAIT_KRAKEN)
		_:
			return null

## 按永恒者 ID 获取印章剪影贴图（当前提供凤凰 E-01-S）
static func get_eternal_seal_texture(eternal_id: StringName) -> Texture2D:
	match eternal_id:
		&"ET_PHOENIX":
			return load_texture(PATH_ETERNAL_SEAL_PHOENIX)
		_:
			return null

## 按地形 ID 获取地形插画贴图（营地 D-50 / 山脉 D-51 / 洞穴 D-52）
static func get_terrain_illustration_texture(terrain_id: StringName) -> Texture2D:
	var id_str := String(terrain_id).to_upper()
	if id_str.contains("CAMP"):
		return load_texture(PATH_CARD_ILLUST_CAMP)
	if id_str.contains("MOUNTAIN"):
		return load_texture(PATH_CARD_ILLUST_MOUNTAIN)
	if id_str.contains("CAVE"):
		return load_texture(PATH_CARD_ILLUST_CAVE)
	return null

# ==============================================================================
# 4. StyleBoxTexture 构造辅助器
# ==============================================================================

## 基于 Texture2D 创建 StyleBoxTexture，可选九宫格边距与整体染色。
static func make_texture_stylebox(
	tex: Texture2D,
	margin_px: int = 0,
	modulate: Color = Color.WHITE
) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.modulate_color = modulate
	if margin_px > 0:
		sb.texture_margin_left = margin_px
		sb.texture_margin_top = margin_px
		sb.texture_margin_right = margin_px
		sb.texture_margin_bottom = margin_px
	return sb
