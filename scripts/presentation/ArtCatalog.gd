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
const PATH_ETERNAL_PORTRAIT_PHOENIX_DEPTH := "res://assets/eternals/portraits/E-01-depth.jpg"
const PATH_ETERNAL_PORTRAIT_MERMAID := "res://assets/eternals/portraits/E-02.jpg"
const PATH_ETERNAL_PORTRAIT_MERMAID_DEPTH := "res://assets/eternals/portraits/E-02-depth.jpg"
const PATH_ETERNAL_PORTRAIT_KING := "res://assets/eternals/portraits/E-03.jpg"
const PATH_ETERNAL_PORTRAIT_KING_DEPTH := "res://assets/eternals/portraits/E-03-depth.jpg"
const PATH_ETERNAL_PORTRAIT_GHOST := "res://assets/eternals/portraits/E-05.jpg"
const PATH_ETERNAL_PORTRAIT_GHOST_DEPTH := "res://assets/eternals/portraits/E-05-depth.jpg"
const PATH_ETERNAL_PORTRAIT_SKELETON := "res://assets/eternals/portraits/E-06.jpg"
const PATH_ETERNAL_PORTRAIT_SKELETON_DEPTH := "res://assets/eternals/portraits/E-06-depth.jpg"
const PATH_ETERNAL_PORTRAIT_WITCH := "res://assets/eternals/portraits/E-07.jpg"
const PATH_ETERNAL_PORTRAIT_WITCH_DEPTH := "res://assets/eternals/portraits/E-07-depth.jpg"
const PATH_ETERNAL_PORTRAIT_MEDUSA := "res://assets/eternals/portraits/E-09.jpg"
const PATH_ETERNAL_PORTRAIT_MEDUSA_DEPTH := "res://assets/eternals/portraits/E-09-depth.jpg"
const PATH_ETERNAL_PORTRAIT_MINOTAUR := "res://assets/eternals/portraits/E-10.jpg"
const PATH_ETERNAL_PORTRAIT_MINOTAUR_DEPTH := "res://assets/eternals/portraits/E-10-depth.jpg"
const PATH_ETERNAL_PORTRAIT_KRAKEN := "res://assets/eternals/portraits/E-11.jpg"
const PATH_ETERNAL_PORTRAIT_KRAKEN_DEPTH := "res://assets/eternals/portraits/E-11-depth.jpg"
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
static var _scaled_slice_cache: Dictionary = {}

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
	_scaled_slice_cache.clear()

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

## 按永恒者 ID 获取复苏态立绘深度图（白近黑远，供 2.5D 立体景深窗悬停使用）
static func get_eternal_portrait_depth_texture(eternal_id: StringName) -> Texture2D:
	match eternal_id:
		&"ET_PHOENIX":
			return load_texture(PATH_ETERNAL_PORTRAIT_PHOENIX_DEPTH)
		&"ET_MERMAID":
			return load_texture(PATH_ETERNAL_PORTRAIT_MERMAID_DEPTH)
		&"ET_KING":
			return load_texture(PATH_ETERNAL_PORTRAIT_KING_DEPTH)
		&"ET_GHOST":
			return load_texture(PATH_ETERNAL_PORTRAIT_GHOST_DEPTH)
		&"ET_SKELETON":
			return load_texture(PATH_ETERNAL_PORTRAIT_SKELETON_DEPTH)
		&"ET_WITCH":
			return load_texture(PATH_ETERNAL_PORTRAIT_WITCH_DEPTH)
		&"ET_MEDUSA":
			return load_texture(PATH_ETERNAL_PORTRAIT_MEDUSA_DEPTH)
		&"ET_MINOTAUR":
			return load_texture(PATH_ETERNAL_PORTRAIT_MINOTAUR_DEPTH)
		&"ET_KRAKEN":
			return load_texture(PATH_ETERNAL_PORTRAIT_KRAKEN_DEPTH)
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

static func _get_scaled_texture(tex: Texture2D, target_w: int, target_h: int) -> Texture2D:
	if tex == null:
		return null
	var cache_key := "%s_%dx%d" % [tex.resource_path if not tex.resource_path.is_empty() else str(tex.get_rid()), target_w, target_h]
	if _scaled_slice_cache.has(cache_key):
		return _scaled_slice_cache[cache_key] as Texture2D
	var img := tex.get_image()
	if img == null or img.is_empty():
		return tex
	var resized := img.duplicate() as Image
	resized.resize(maxi(4, target_w), maxi(4, target_h), Image.INTERPOLATE_LANCZOS)
	var out_tex := ImageTexture.create_from_image(resized)
	_scaled_slice_cache[cache_key] = out_tex
	return out_tex

## 基于按目标边角尺寸预缩放的 Texture2D 创建原生九宫格 StyleBoxTexture（保证高分素材切线对齐且角部不放大变形）
static func make_scaled_9slice_stylebox(
	tex: Texture2D,
	uv_margin: float,
	target_corner_px: int,
	modulate: Color = Color.WHITE
) -> StyleBoxTexture:
	if tex == null or uv_margin <= 0.0:
		return make_texture_stylebox(tex, target_corner_px, modulate)
	var tex_size := tex.get_size()
	var scale_ratio := float(target_corner_px) / maxf(1.0, minf(tex_size.x, tex_size.y) * uv_margin)
	var scaled_w := int(round(tex_size.x * scale_ratio))
	var scaled_h := int(round(tex_size.y * scale_ratio))
	var scaled_tex := _get_scaled_texture(tex, scaled_w, scaled_h)
	return make_texture_stylebox(scaled_tex, target_corner_px, modulate)

## 基于按目标高度等比预缩放的 Texture2D 创建水平三宫格 StyleBoxTexture（仅左右固定端头，上下 margin=0）
static func make_scaled_h3_stylebox(
	tex: Texture2D,
	uv_left: float,
	uv_right: float,
	target_height_px: int,
	modulate: Color = Color.WHITE
) -> StyleBoxTexture:
	if tex == null:
		return make_texture_stylebox(tex, 0, modulate)
	var tex_size := tex.get_size()
	if tex_size.y <= 0.0:
		return make_texture_stylebox(tex, 0, modulate)
	var scale_ratio := float(target_height_px) / tex_size.y
	var scaled_w := int(round(tex_size.x * scale_ratio))
	var scaled_tex := _get_scaled_texture(tex, scaled_w, target_height_px)
	var sb := StyleBoxTexture.new()
	sb.texture = scaled_tex
	sb.modulate_color = modulate
	sb.texture_margin_left = round(float(scaled_w) * uv_left)
	sb.texture_margin_right = round(float(scaled_w) * uv_right)
	sb.texture_margin_top = 0.0
	sb.texture_margin_bottom = 0.0
	return sb

## 在 CanvasItem 上按比例绘制九宫格贴图（四角按目标尺寸锁定比例，四边单向拉伸、中心双向填充）
static func draw_nine_slice(
	ci: CanvasItem,
	tex: Texture2D,
	dest_rect: Rect2,
	uv_l: float,
	uv_t: float,
	uv_r: float,
	uv_b: float,
	corner_w: float,
	corner_h: float,
	modulate: Color = Color.WHITE
) -> void:
	if ci == null or tex == null or dest_rect.size.x <= 0.0 or dest_rect.size.y <= 0.0:
		return
	var ts := tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return
	var sl := ts.x * uv_l
	var sr := ts.x * uv_r
	var st := ts.y * uv_t
	var sb := ts.y * uv_b
	var sm_x := maxf(0.0, ts.x - sl - sr)
	var sm_y := maxf(0.0, ts.y - st - sb)

	var dl := minf(corner_w, dest_rect.size.x * 0.48)
	var dr := minf(corner_w, dest_rect.size.x * 0.48)
	var dt := minf(corner_h, dest_rect.size.y * 0.48)
	var db := minf(corner_h, dest_rect.size.y * 0.48)
	var dm_x := maxf(0.0, dest_rect.size.x - dl - dr)
	var dm_y := maxf(0.0, dest_rect.size.y - dt - db)

	var x0 := dest_rect.position.x
	var y0 := dest_rect.position.y
	var xs := [x0, x0 + dl, x0 + dl + dm_x]
	var ys := [y0, y0 + dt, y0 + dt + dm_y]
	var dws := [dl, dm_x, dr]
	var dhs := [dt, dm_y, db]
	var sxs := [0.0, sl, ts.x - sr]
	var sys := [0.0, st, ts.y - sb]
	var sws := [sl, sm_x, sr]
	var shs := [st, sm_y, sb]

	for row in range(3):
		if dhs[row] <= 0.0 or shs[row] <= 0.0:
			continue
		for col in range(3):
			if dws[col] <= 0.0 or sws[col] <= 0.0:
				continue
			ci.draw_texture_rect_region(
				tex,
				Rect2(xs[col], ys[row], dws[col], dhs[row]),
				Rect2(sxs[col], sys[row], sws[col], shs[row]),
				modulate
			)

## 在 CanvasItem 上绘制水平三宫格贴图（左右两端按目标高度等比锁定不拉伸，中间段横向延展填充）
static func draw_h3_slice(
	ci: CanvasItem,
	tex: Texture2D,
	dest_rect: Rect2,
	uv_left: float,
	uv_right: float,
	modulate: Color = Color.WHITE
) -> void:
	if ci == null or tex == null or dest_rect.size.x <= 0.0 or dest_rect.size.y <= 0.0:
		return
	var ts := tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return
	var sl := ts.x * uv_left
	var sr := ts.x * uv_right
	var sm := maxf(0.0, ts.x - sl - sr)
	var scale_y := dest_rect.size.y / ts.y
	var dl := sl * scale_y
	var dr := sr * scale_y
	if dl + dr > dest_rect.size.x and (dl + dr) > 0.0:
		var shrink := dest_rect.size.x / (dl + dr)
		dl *= shrink
		dr *= shrink
	var dm := maxf(0.0, dest_rect.size.x - dl - dr)
	var x0 := dest_rect.position.x
	var y0 := dest_rect.position.y
	var h := dest_rect.size.y
	if dl > 0.0 and sl > 0.0:
		ci.draw_texture_rect_region(tex, Rect2(x0, y0, dl, h), Rect2(0.0, 0.0, sl, ts.y), modulate)
	if dm > 0.0 and sm > 0.0:
		ci.draw_texture_rect_region(tex, Rect2(x0 + dl, y0, dm, h), Rect2(sl, 0.0, sm, ts.y), modulate)
	if dr > 0.0 and sr > 0.0:
		ci.draw_texture_rect_region(tex, Rect2(x0 + dl + dm, y0, dr, h), Rect2(ts.x - sr, 0.0, sr, ts.y), modulate)

## 在卡牌最外侧绘制高亮九宫格选中特效与金色光晕 (I-10)
static func draw_card_select_vfx(ci: CanvasItem, tex: Texture2D, total_size: Vector2, inset_px: float = 16.0) -> void:
	if ci == null or tex == null or total_size.x <= 0.0 or total_size.y <= 0.0:
		return
	var card_rect := Rect2(Vector2(inset_px, inset_px), total_size - Vector2(inset_px * 2.0, inset_px * 2.0))
	if card_rect.size.x > 0.0 and card_rect.size.y > 0.0:
		# 多层柔和金色外发光光晕，环绕卡牌最外侧
		var glow_layers := [
			[10.0, Color(1.0, 0.80, 0.14, 0.14)],
			[6.0, Color(1.0, 0.85, 0.22, 0.24)],
			[3.0, Color(1.0, 0.90, 0.38, 0.42)],
		]
		for layer in glow_layers:
			var pad: float = float(layer[0])
			var col: Color = layer[1]
			var r := Rect2(card_rect.position - Vector2(pad, pad), card_rect.size + Vector2(pad * 2.0, pad * 2.0))
			ci.draw_rect(r, col, false, 4.0)
	var cw := minf(total_size.x * 0.28, 36.0)
	var ch := cw * (182.0 / 170.0)
	draw_nine_slice(ci, tex, Rect2(Vector2.ZERO, total_size), 0.24, 0.20, 0.24, 0.20, cw, ch, Color(1.22, 1.15, 0.92, 1.0))
