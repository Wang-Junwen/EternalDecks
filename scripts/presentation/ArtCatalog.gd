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
const PATH_BOARD_MOUNTAIN_TRACK := "res://assets/board/C-08.jpg"
const PATH_BOARD_FIELD_SLOT := "res://assets/board/C-11.png"
const PATH_BOARD_SEAT_PANEL := "res://assets/board/C-19.png"

# 卡牌系统
const PATH_CARD_BACK_COMMON := "res://assets/cards/backs/D-01.jpg"
const PATH_CARD_BASE_PAPER := "res://assets/cards/frames/D-09.jpg"
const PATH_CARD_FRAME_RED := "res://assets/cards/frames/D-10.png"
const PATH_CARD_FRAME_ABILITY := "res://assets/cards/frames/D-33.png"
const PATH_CARD_FRAME_ETERNAL := "res://assets/cards/frames/E-00.png"
const PATH_CARD_ILLUST_PHOENIX_ABILITY := "res://assets/cards/illustrations/D-34.jpg"
const PATH_CARD_ILLUST_MOUNTAIN := "res://assets/cards/illustrations/D-51.jpg"
const PATH_CARD_TOTEM_RED := "res://assets/cards/totems/D-17.png"

# 永恒者
const PATH_ETERNAL_PORTRAIT_PHOENIX := "res://assets/eternals/portraits/E-01.jpg"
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

## 按花色获取数字卡卡框贴图（当前最小素材包提供朱砂红 D-10，其余花色返回 null 回退）
static func get_card_frame_texture(
	primary: CardDefinition.CardColor,
	secondary: CardDefinition.CardColor = CardDefinition.CardColor.NONE,
	is_rare_wild: bool = false
) -> Texture2D:
	if is_rare_wild or secondary != CardDefinition.CardColor.NONE:
		return null
	match primary:
		CardDefinition.CardColor.RED:
			return load_texture(PATH_CARD_FRAME_RED)
		_:
			return null

## 按花色获取数字卡图腾装饰贴图（当前提供朱砂红 D-17，其余返回 null 回退）
static func get_card_totem_texture(primary: CardDefinition.CardColor) -> Texture2D:
	match primary:
		CardDefinition.CardColor.RED:
			return load_texture(PATH_CARD_TOTEM_RED)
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

## 按永恒者 ID 获取复苏态立绘贴图（当前提供凤凰 E-01）
static func get_eternal_portrait_texture(eternal_id: StringName) -> Texture2D:
	match eternal_id:
		&"ET_PHOENIX":
			return load_texture(PATH_ETERNAL_PORTRAIT_PHOENIX)
		_:
			return null

## 按永恒者 ID 获取印章剪影贴图（当前提供凤凰 E-01-S）
static func get_eternal_seal_texture(eternal_id: StringName) -> Texture2D:
	match eternal_id:
		&"ET_PHOENIX":
			return load_texture(PATH_ETERNAL_SEAL_PHOENIX)
		_:
			return null

## 按地形 ID 获取地形插画贴图（当前提供山脉 D-51）
static func get_terrain_illustration_texture(terrain_id: StringName) -> Texture2D:
	var id_str := String(terrain_id).to_upper()
	if id_str.contains("MOUNTAIN"):
		return load_texture(PATH_CARD_ILLUST_MOUNTAIN)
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
