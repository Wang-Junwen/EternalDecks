# 永恒者权威元数据提供层 (只读加载与索引薄层，零 UI 依赖)
# 统一从 res://data/eternals/*.tres 加载 EternalDefinition 资产，100% 保留向后兼容字典门面
class_name EternalDatabase
extends RefCounted

const DATA_DIR: String = "res://data/eternals"

# ==============================================================================
# 1. 三大阵营组别常量与官方色彩体系规范 (PRD 第二节)
# ==============================================================================
const GROUP_A: StringName = &"A"
const GROUP_B: StringName = &"B"
const GROUP_C: StringName = &"C"

## A 组基准主题色: 苍穹天青 (Sky Cyan)
const COLOR_GROUP_A: Color = Color("#38BDF8")

## B 组基准主题色: 幽冥紫晶 (Spectral Violet)
const COLOR_GROUP_B: Color = Color("#C084FC")

## C 组基准主题色: 熔岩琥珀 (Abyssal Coral)
const COLOR_GROUP_C: Color = Color("#FB923C")

const GROUP_INFOS: Dictionary = {
	GROUP_A: {
		"name": "天界与自然",
		"en_name": "Sky & Nature",
		"terrain": "上层山脉地貌",
		"row_index": 0,
		"theme_color": COLOR_GROUP_A,
		"theme_hex": "#38BDF8",
		"visual_keyword": "苍穹天青 / 纯洁神圣"
	},
	GROUP_B: {
		"name": "幽冥与死灵",
		"en_name": "Nether & Undead",
		"terrain": "中层洞穴地貌",
		"row_index": 1,
		"theme_color": COLOR_GROUP_B,
		"theme_hex": "#C084FC",
		"visual_keyword": "幽冥紫晶 / 神秘死寂"
	},
	GROUP_C: {
		"name": "深渊与巨兽",
		"en_name": "Abyss & Behemoths",
		"terrain": "下层营地地貌",
		"row_index": 2,
		"theme_color": COLOR_GROUP_C,
		"theme_hex": "#FB923C",
		"visual_keyword": "熔岩琥珀 / 原始威压"
	}
}

# 卡牌色相 hex 代码 (V3.0 复古矿物色板)
const SUIT_HEX_RED: String = "#D93B1C"
const SUIT_HEX_BLUE: String = "#225B9E"
const SUIT_HEX_GREEN: String = "#2D7A6E"
const SUIT_HEX_YELLOW: String = "#E2A83B"
const SUIT_HEX_PURPLE: String = "#4E3468"
const SUIT_HEX_RARE: String = "#192638"
const SUIT_HEX_ABILITY: String = "#192638"

# ==============================================================================
# 2. 惰性加载与索引缓存
# ==============================================================================
static var _database: Dictionary = {}
static var _code_to_id: Dictionary = {}
static var _defs_by_id: Dictionary = {}
static var _alias_to_id: Dictionary = {}
static var _ordered_defs: Array[EternalDefinition] = []
static var _initialized: bool = false

static func _ensure_initialized() -> void:
	if _initialized:
		return
	_load_from_resources()
	_initialized = true

static func reload() -> void:
	_initialized = false
	_ensure_initialized()

static func _load_from_resources() -> void:
	_database.clear()
	_code_to_id.clear()
	_defs_by_id.clear()
	_alias_to_id.clear()
	_ordered_defs.clear()

	var loaded := ResourceCatalogLoader.load_resources_from_dir(DATA_DIR, EternalDefinition)
	var defs: Array[EternalDefinition] = []
	for res in loaded:
		var def := res as EternalDefinition
		if def == null or def.eternal_id == &"":
			continue
		defs.append(def)

	# 按官方编号 code (A-1 ~ C-4) 确定性排序，确保抽选池顺序严格稳定
	defs.sort_custom(func(a: EternalDefinition, b: EternalDefinition) -> bool:
		return a.code < b.code
	)

	for def in defs:
		_register_eternal_resource(def)

static func _register_eternal_resource(def: EternalDefinition) -> void:
	var et_id: StringName = def.eternal_id
	var code: String = def.code
	var group: StringName = def.group
	var grp_info: Dictionary = GROUP_INFOS.get(group, {})

	_defs_by_id[et_id] = def
	_ordered_defs.append(def)
	_code_to_id[code] = et_id

	# 建立别名索引 (支持 A-1, A1, ET_PHOENIX, PHOENIX, 凤凰 等)
	_alias_to_id[String(et_id).to_upper()] = et_id
	if code != "":
		_alias_to_id[code.to_upper()] = et_id
		_alias_to_id[code.replace("-", "").to_upper()] = et_id
	if def.en_name != "":
		_alias_to_id[def.en_name.strip_edges().to_upper()] = et_id
	if def.display_name != "":
		_alias_to_id[def.display_name.strip_edges().to_upper()] = et_id

	# 1:1 构建向后兼容的 cards 数组与 deck_spec 字典数组
	var raw_cards: Array[Dictionary] = []
	var formatted_deck: Array[Dictionary] = []
	for i in range(def.deck_cards.size()):
		var c_def: CardDefinition = def.deck_cards[i]
		if c_def == null:
			continue
		var c_type: int = int(c_def.card_type)
		var col_enum: CardDefinition.CardColor = c_def.primary_color
		var sec_col_enum: CardDefinition.CardColor = c_def.secondary_color
		var is_dual: bool = (sec_col_enum != CardDefinition.CardColor.NONE)
		var num: int = c_def.number_value
		var is_rare: bool = c_def.is_rare()
		var is_ab: bool = (c_type == CardDefinition.CardType.ABILITY)
		var c_name: String = c_def.display_name
		var c_desc: String = c_def.description

		if is_rare:
			raw_cards.append({
				"type": CardDefinition.CardType.RARE,
				"wild": true,
				"name": c_name if c_name != "" else "万能神鹿 R 牌",
				"desc": c_desc
			})
		elif is_ab:
			raw_cards.append({
				"type": CardDefinition.CardType.ABILITY,
				"ability": c_def.ability_id,
				"name": c_name,
				"desc": c_desc
			})
		else:
			var raw_entry := {
				"color": col_enum,
				"num": num
			}
			if is_dual:
				raw_entry["secondary_color"] = sec_col_enum
			raw_cards.append(raw_entry)

		formatted_deck.append({
			"index": i,
			"card_type": c_type,
			"color": col_enum,
			"secondary_color": sec_col_enum,
			"is_dual": is_dual,
			"num": num,
			"is_rare": is_rare,
			"is_ability": is_ab,
			"ability_id": c_def.ability_id,
			"name": c_name,
			"desc": c_desc,
			"color_name": _get_color_name(col_enum, is_rare, is_ab),
			"color_hex": _get_color_hex(col_enum, is_rare, is_ab),
			"secondary_color_hex": _get_color_hex(sec_col_enum, false, false) if is_dual else "",
			"symbol": _get_color_symbol(col_enum, is_rare, is_ab),
			"label": _get_card_label(num, is_rare, is_ab),
			"full_title": _get_card_full_title(col_enum, sec_col_enum, num, is_rare, is_ab, c_name)
		})

	var data := {
		"id": et_id,
		"code": code,
		"name": def.display_name,
		"en_name": def.en_name,
		"title": def.title,
		"group": group,
		"row_index": def.row_index,
		"curse_rule": def.curse_rule,
		"curse_description": def.curse_description,
		"curse_icon": def.curse_icon,
		"forbidden_numbers": def.forbidden_numbers.duplicate(),
		"forbidden_colors": def.forbidden_colors.duplicate(),
		"forbid_rare_cards": def.forbid_rare_cards,
		"forbid_red_green_dual": def.forbid_red_green_dual,
		"forbid_blue_yellow_dual": def.forbid_blue_yellow_dual,
		"affected_zone": String(def.affected_zone),
		"revival_reward": def.revival_reward,
		"ability_id": def.ability_id,
		"ability_name": def.ability_name,
		"ability_desc": def.ability_desc,
		"cards": raw_cards,
		"group_name": grp_info.get("name", ""),
		"theme_color": def.theme_color if def.theme_color != Color.WHITE else grp_info.get("theme_color", Color.WHITE),
		"theme_hex": grp_info.get("theme_hex", "#FFFFFF"),
		"deck_spec": formatted_deck
	}
	_database[et_id] = data

# ==============================================================================
# 3. 辅助格式化方法
# ==============================================================================
static func _get_color_name(col: CardDefinition.CardColor, is_rare: bool, is_ab: bool) -> String:
	if is_rare:
		return "稀有"
	if is_ab:
		return "专属"
	match col:
		CardDefinition.CardColor.RED: return "红"
		CardDefinition.CardColor.BLUE: return "蓝"
		CardDefinition.CardColor.GREEN: return "绿"
		CardDefinition.CardColor.YELLOW: return "黄"
		CardDefinition.CardColor.PURPLE: return "紫"
		_: return "无"

static func _get_color_hex(col: CardDefinition.CardColor, is_rare: bool, is_ab: bool) -> String:
	if is_rare:
		return SUIT_HEX_RARE
	if is_ab:
		return SUIT_HEX_ABILITY
	match col:
		CardDefinition.CardColor.RED: return SUIT_HEX_RED
		CardDefinition.CardColor.BLUE: return SUIT_HEX_BLUE
		CardDefinition.CardColor.GREEN: return SUIT_HEX_GREEN
		CardDefinition.CardColor.YELLOW: return SUIT_HEX_YELLOW
		CardDefinition.CardColor.PURPLE: return SUIT_HEX_PURPLE
		_: return "#6B7280"

static func _get_color_symbol(col: CardDefinition.CardColor, is_rare: bool, is_ab: bool) -> String:
	if is_rare:
		return "💎"
	if is_ab:
		return "✦"
	match col:
		CardDefinition.CardColor.RED: return "▲"
		CardDefinition.CardColor.BLUE: return "◆"
		CardDefinition.CardColor.GREEN: return "✚"
		CardDefinition.CardColor.YELLOW: return "●"
		CardDefinition.CardColor.PURPLE: return "⬣"
		_: return "•"

static func _get_card_label(num: int, is_rare: bool, is_ab: bool) -> String:
	if is_rare:
		return "R"
	if is_ab:
		return "专属"
	return str(num)

static func _get_card_full_title(col: CardDefinition.CardColor, sec_col: CardDefinition.CardColor, num: int, is_rare: bool, is_ab: bool, ab_name: String) -> String:
	if is_rare:
		return "万能神灵鹿 R 牌"
	if is_ab:
		return "专属能力: " + (ab_name if ab_name != "" else "专属能力卡")
	var c_name = _get_color_name(col, false, false)
	if sec_col != CardDefinition.CardColor.NONE:
		var s_name = _get_color_name(sec_col, false, false)
		return "%s%s %d" % [c_name, s_name, num]
	return "%s色 %d" % [c_name, num]

# ==============================================================================
# 4. 强类型 Resource 查询 API (PRD 第 5.2 节新增)
# ==============================================================================
static func _resolve_eternal_id(id_or_code: Variant) -> StringName:
	_ensure_initialized()
	if id_or_code is StringName:
		if _defs_by_id.has(id_or_code):
			return id_or_code
		var sn_key := String(id_or_code).strip_edges().to_upper()
		if _alias_to_id.has(sn_key):
			return _alias_to_id[sn_key]
		return &""
	elif id_or_code is String:
		var s: String = (id_or_code as String).strip_edges()
		if _database.has(StringName(s)):
			return StringName(s)
		var up: String = s.to_upper()
		if _alias_to_id.has(up):
			return _alias_to_id[up]
	return &""

## 依据 eternal_id、code 或别名查询强类型 EternalDefinition 资源
static func get_eternal_def(id_or_code: Variant) -> EternalDefinition:
	var et_id := _resolve_eternal_id(id_or_code)
	if et_id == &"":
		return null
	return _defs_by_id.get(et_id, null)

## 获取全部 12 位永恒者强类型 EternalDefinition 列表（按 code 排序）
static func get_all_eternal_defs() -> Array[EternalDefinition]:
	_ensure_initialized()
	return _ordered_defs.duplicate()

## 依据组别 (A / B / C) 获取该组 4 位强类型 EternalDefinition 列表
static func get_eternal_defs_by_group(group: Variant) -> Array[EternalDefinition]:
	_ensure_initialized()
	var g_name := StringName(group)
	var list: Array[EternalDefinition] = []
	for def in _ordered_defs:
		if def.group == g_name:
			list.append(def)
	return list

## 构造兼容原 GameEngine.ETERNAL_DECK_SPECS 的字典视图
static func get_engine_deck_specs() -> Dictionary:
	_ensure_initialized()
	var specs := {}
	for def in _ordered_defs:
		var data: Dictionary = _database.get(def.eternal_id, {})
		specs[def.eternal_id] = data.get("cards", [])
	return specs

## 构造兼容原 TooltipData.ETERNAL_MASTER_SPECS 的字典视图
static func get_all_tooltip_specs() -> Dictionary:
	_ensure_initialized()
	var specs := {}
	for def in _ordered_defs:
		specs[def.code] = def.to_tooltip_spec_dict()
	return specs

# ==============================================================================
# 5. 核心查询 API (100% 保留原有静态签名与返回结构)
# ==============================================================================

## 依据 eternal_id (如 &"ET_PHOENIX") 或编号代码 (如 "A-1") 查询完整神明数据
static func get_eternal(id_or_code: Variant) -> Dictionary:
	_ensure_initialized()
	if id_or_code is StringName:
		return _database.get(id_or_code, {})
	elif id_or_code is String:
		var s: String = id_or_code
		if s.begins_with("ET_"):
			return _database.get(StringName(s), {})
		var matched_id: StringName = _code_to_id.get(s.to_upper(), &"")
		if matched_id != &"":
			return _database.get(matched_id, {})
		return _database.get(StringName(s), {})
	return {}

## 判断是否存在指定永恒者
static func has_eternal(id_or_code: Variant) -> bool:
	_ensure_initialized()
	return not get_eternal(id_or_code).is_empty()

## 获取全部 12 位永恒者完整元数据列表
static func get_all_eternals() -> Array[Dictionary]:
	_ensure_initialized()
	var list: Array[Dictionary] = []
	for def in _ordered_defs:
		list.append(_database[def.eternal_id])
	return list

## 获取全部永恒者 ID 列表 (共 12 个 StringName)
static func get_all_ids() -> Array[StringName]:
	_ensure_initialized()
	var ids: Array[StringName] = []
	for def in _ordered_defs:
		ids.append(def.eternal_id)
	return ids

## 获取全部永恒者编号代码列表 (A-1 ~ C-4)
static func get_all_codes() -> Array[String]:
	_ensure_initialized()
	var codes: Array[String] = []
	for c in _code_to_id.keys():
		codes.append(c)
	codes.sort()
	return codes

## 依据组别 (A / B / C) 获取该组 4 位永恒者列表
static func get_eternals_by_group(group: Variant) -> Array[Dictionary]:
	_ensure_initialized()
	var g_name := StringName(group)
	var list: Array[Dictionary] = []
	for def in _ordered_defs:
		var data: Dictionary = _database[def.eternal_id]
		if data.get("group") == g_name:
			list.append(data)
	return list

## 获取指定组别的基准主题色 (Sky Cyan / Spectral Violet / Abyssal Coral)
static func get_group_color(group: Variant) -> Color:
	var g_name := StringName(group)
	match g_name:
		GROUP_A: return COLOR_GROUP_A
		GROUP_B: return COLOR_GROUP_B
		GROUP_C: return COLOR_GROUP_C
		_: return Color.WHITE

## 获取指定组别的中文名称
static func get_group_name(group: Variant) -> String:
	var g_name := StringName(group)
	var info: Dictionary = GROUP_INFOS.get(g_name, {})
	return info.get("name", "未知阵营")

## 获取指定永恒者 8 张牌库清单 (结构化数组，直接供 UI DeckGridVisualizer 渲染)
static func get_deck_spec(id_or_code: Variant) -> Array[Dictionary]:
	var data := get_eternal(id_or_code)
	var res: Array[Dictionary] = []
	var raw = data.get("deck_spec", [])
	for item in raw:
		res.append(item)
	return res

## 获取卡牌本体下半部 2x4 微缩色块点阵所需轻量数据 (8 个字典)
static func get_deck_chips_data(id_or_code: Variant) -> Array[Dictionary]:
	var deck := get_deck_spec(id_or_code)
	var chips: Array[Dictionary] = []
	for c in deck:
		chips.append({
			"color_hex": c["color_hex"],
			"secondary_color_hex": c.get("secondary_color_hex", ""),
			"label": c["label"],
			"is_rare": c["is_rare"],
			"is_ability": c["is_ability"]
		})
	return chips
