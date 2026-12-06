# 悬浮检视统一数据传输模型与全景静态字典工厂 (继承 RefCounted，零 UI 依赖)
# 严格依循 docs/designer/Board_Hover_Tips_And_Terrain_System_PRD.md 定本规范
class_name TooltipData
extends RefCounted

# ==============================================================================
# 1. 核心数据字段
# ==============================================================================

## 标题文本 (如 "【A-1 凤凰 PHOENIX】")
var title: String = ""

## 副标题文本 (如 "远古生灵 · 烈焰涅槃之神")
var subtitle: String = ""

## 标签文字 (如 "A 组 · 远古生灵")
var tag_text: String = ""

## 标签主题颜色
var tag_color: Color = Color.WHITE

## 标签语义颜色令牌 (可选，UI 层优先解析，为空时回退 tag_color)
var tag_color_token: StringName = &""

## 标题及顶栏主视觉色调
var header_color: Color = Color(0.96, 0.62, 0.04) # 默认金色 #F59E0B

## 标题及顶栏语义颜色令牌 (可选，UI 层优先解析，为空时回退 header_color)
var header_color_token: StringName = &""

## 正文分块内容列表 (Array of Dictionary: {"title": String, "color": Color, "color_token": StringName, "bbcode": String})
var sections: Array[Dictionary] = []

## 底部斜体提示文本 (如 "💡 提示：供奉红宝石可永久破除此诅咒")
var footer_hint: String = ""

## 图标标识或徽章提示 (如 "供奉: 红宝石", "✦✦✦")
var icon_badge: String = ""

## 触发实体节点弱引用 (仅用于 UI 层计算屏幕坐标与自适应锚点，领域模型层保持弱依赖)
var source_node: Variant = null


# ==============================================================================
# 2. 链式构建辅助方法
# ==============================================================================

func set_header(p_title: String, p_subtitle: String = "", p_color: Color = Color(0.96, 0.62, 0.04), p_color_token: StringName = &""):
	title = p_title
	subtitle = p_subtitle
	header_color = p_color
	header_color_token = p_color_token
	return self

func set_tag(p_text: String, p_color: Color = Color.WHITE, p_color_token: StringName = &""):
	tag_text = p_text
	tag_color = p_color
	tag_color_token = p_color_token
	return self

func add_section(p_title: String, p_bbcode: String, p_color: Color = Color(0.96, 0.62, 0.04), p_color_token: StringName = &""):
	sections.append({
		"title": p_title,
		"color": p_color,
		"color_token": p_color_token,
		"bbcode": p_bbcode
	})
	return self

func set_footer(p_hint: String):
	footer_hint = p_hint
	return self


# ==============================================================================
# 3. 静态工厂方法 - 永恒者全景透视 Tips (PRD 第 3.5 节定本，委托 EternalDatabase)
# ==============================================================================

## 向后兼容只读门面（数据统一委托 EternalDatabase 从 res://data/eternals/*.tres 读取）
static var ETERNAL_MASTER_SPECS: Dictionary:
	get:
		return EternalDatabase.get_all_tooltip_specs()

## 构建永恒者卡牌全景透视 Tips 数据
static func build_eternal_tooltip_data(et_id: String, state = null) -> TooltipData:
	var def: EternalDefinition = EternalDatabase.get_eternal_def(et_id)
	if def == null:
		def = EternalDatabase.get_eternal_def(&"ET_PHOENIX")

	var data: TooltipData = TooltipData.new()
	if def == null:
		return data

	data.title = "【%s %s】" % [def.code, def.display_name]
	data.subtitle = ""
	data.tag_text = def.tooltip_group_label
	data.tag_color = def.tooltip_accent_color
	data.header_color = def.tooltip_accent_color
	var grp_token := &"group_a" if def.group == &"A" else (&"group_b" if def.group == &"B" else (&"group_c" if def.group == &"C" else &"accent_amber"))
	data.tag_color_token = grp_token
	data.header_color_token = grp_token
	data.icon_badge = "供奉: %s" % def.jewel_need
	
	# --------------------------------------------------------------------------
	# Section 1: 专属 8 张牌库构成与动态追踪 (由 EternalDatabase 动态读取)
	# --------------------------------------------------------------------------
	var deck_items: Array[Dictionary] = EternalDatabase.get_deck_spec(def.eternal_id)
	var deck_parts: Array[String] = []
	for item in deck_items:
		if item.get("is_rare", false):
			deck_parts.append("[color=#38BDF8][b]R[/b][/color]")
		elif item.get("is_ability", false):
			deck_parts.append("[color=#FACC15]✦能力[/color]")
		else:
			var col_hex: String = String(item.get("color_hex", "#E2E8F0"))
			var col_name: String = String(item.get("color_name", ""))
			var num_val: int = int(item.get("num", 0))
			if item.get("is_dual", false):
				var sec_col := int(item.get("secondary_color", 0)) as CardDefinition.CardColor
				var sec_name: String = EternalDatabase._get_color_name(sec_col, false, false)
				deck_parts.append("[color=%s]%s%s%d[/color]" % [col_hex, col_name, sec_name, num_val])
			else:
				deck_parts.append("[color=%s]%s%d[/color]" % [col_hex, col_name, num_val])
	var deck_bbcode: String = " ".join(deck_parts)
	if state != null:
		var counts: Dictionary = _trace_eternal_card_distribution(String(def.eternal_id), state)
		if counts["total"] > 0:
			var trace_line := "牌库剩余 [color=#4ADE80][b]%d[/b][/color] | 场上 [color=#FACC15][b]%d[/b][/color] | 弃牌 [color=#94A3B8][b]%d[/b][/color] | 手牌 [color=#60A5FA][b]%d[/b][/color]" % [
				counts["deck"], counts["field"], counts["river_vortex"], counts["hand"]
			]
			deck_bbcode = "%s\n%s" % [deck_bbcode, trace_line] if not deck_bbcode.is_empty() else trace_line
	if deck_bbcode.is_empty():
		if def.code == "B-4":
			deck_bbcode = "6 张数字牌 + 2 张万能神鹿 R 牌"
		else:
			deck_bbcode = "7 张数字牌 + 能力【%s】" % def.tooltip_ability_name
	data.add_section("📜 专属 8 张牌库分布", deck_bbcode, Color(0.22, 0.74, 0.97), &"info")
	
	# --------------------------------------------------------------------------
	# Section 2: 常驻场地诅咒 (▲ Passive Field Curse) 状态呈现
	# --------------------------------------------------------------------------
	var is_purified: bool = false
	var is_revived: bool = false
	if state != null:
		var et_state = state.get_eternal(def.eternal_id)
		if et_state != null:
			if et_state.status == EternalState.Status.PURIFIED:
				is_purified = true
			elif et_state.status == EternalState.Status.REVIVED or et_state.status == EternalState.Status.AWAKENED:
				is_revived = true
	
	var curse_title: String = "⚡ 场地诅咒"
	var curse_color: Color = Color(0.94, 0.27, 0.27)
	var curse_token: StringName = &"danger"
	var curse_bbcode: String = ""
	var curse_short: String = (def.tooltip_curse_rule if not def.tooltip_curse_rule.is_empty() else "禁牌").replace("全场所有玩家，严禁将数字为「", "").replace("」的卡牌打出到场地上！", "").replace("全场所有玩家，严禁打出", "")
	var curse_label_prefix := "禁出数字「%s」" % curse_short if not def.forbidden_numbers.is_empty() else curse_short
	
	if is_purified:
		curse_title = "✓ 场地诅咒 [已供奉解咒]"
		curse_color = Color(0.58, 0.64, 0.72) # #94A3B8
		curse_token = &"text_secondary"
		curse_bbcode = "[color=#10B981]✓ 诅咒 %s 已被宝石供奉彻底破除！[/color]" % def.tooltip_curse_icon
	elif is_revived:
		curse_title = "⚡ 场地诅咒 [生效中]"
		curse_color = Color(0.94, 0.27, 0.27)
		curse_token = &"danger"
		curse_bbcode = "%s [color=#EF4444]%s[/color] (供奉%s破除)" % [
			def.tooltip_curse_icon, curse_label_prefix, def.jewel_need
		]
	else:
		curse_title = "⚡ 场地诅咒 (沉睡中待激活)"
		curse_color = Color(0.96, 0.62, 0.04)
		curse_token = &"warning"
		curse_bbcode = "%s %s (供奉%s破除)" % [
			def.tooltip_curse_icon, curse_label_prefix, def.jewel_need
		]
	data.add_section(curse_title, curse_bbcode, curse_color, curse_token)
	
	# --------------------------------------------------------------------------
	# Section 3: 专属能力卡牌机制与 Stage A 献祭特性
	# --------------------------------------------------------------------------
	var ability_title: String = "✨ 专属能力卡"
	var ability_color: Color = Color(0.06, 0.73, 0.51)
	var ability_token: StringName = &"success"
	var ability_bbcode: String = ""
	
	if def.group == &"A":
		ability_bbcode = "【%s】第 3 张 A 组能力卡立即夺得 1 颗黄金星星 (Stage A 远古共鸣星组件)" % def.tooltip_ability_name
	elif def.code == "B-4":
		ability_title = "✨ 专属牌库特性 (永夜降临)"
		ability_color = Color(0.53, 0.07, 0.22)
		ability_token = &"danger"
		ability_bbcode = "【纯高阶狂暴牌库】6 张高阶数字卡 + 2 张万能神鹿 R 牌"
	else:
		ability_bbcode = "【%s】%s" % [def.tooltip_ability_name, def.tooltip_ability_desc]
	data.add_section(ability_title, ability_bbcode, ability_color, ability_token)
	
	return data

## 动态追踪永恒者卡牌分布统计（兼容未复苏 exclusive_deck 与已复苏洗入玩家牌库后的实时去向）
static func _trace_eternal_card_distribution(et_alias: String, state) -> Dictionary:
	var result: Dictionary = {"deck": 0, "field": 0, "river_vortex": 0, "hand": 0, "total": 0}
	if state == null:
		return result

	var resolved_def: EternalDefinition = EternalDatabase.get_eternal_def(et_alias)
	var et_id: StringName = resolved_def.eternal_id if resolved_def != null else StringName(et_alias)
	var et_state = state.get_eternal(et_id)
	var tracked_ids: Array[int] = []

	if et_state != null and not et_state.exclusive_deck.is_empty():
		for inst_id in et_state.exclusive_deck:
			tracked_ids.append(int(inst_id))
	elif "card_instances" in state and state.card_instances is Dictionary:
		# 永恒者复苏后 exclusive_deck 已清空并洗入玩家牌库，按 card_id 前缀精准追踪其 8 张真实卡牌
		var prefix: String = String(et_id) + "_CARD_"
		for inst_id in state.card_instances:
			var inst = state.card_instances[inst_id]
			if inst != null and inst.definition != null and String(inst.definition.card_id).begins_with(prefix):
				tracked_ids.append(int(inst_id))

	if tracked_ids.is_empty():
		return result

	for inst_id in tracked_ids:
		var inst = state.get_card(inst_id)
		if inst == null:
			continue
		result["total"] += 1
		match inst.current_zone:
			CardInstance.Zone.PLAYER_DECK, CardInstance.Zone.ETERNAL_POOL:
				result["deck"] += 1
			CardInstance.Zone.FIELD:
				result["field"] += 1
			CardInstance.Zone.RIVER, CardInstance.Zone.VORTEX, CardInstance.Zone.PLAYER_DISCARD:
				result["river_vortex"] += 1
			CardInstance.Zone.PLAYER_HAND:
				result["hand"] += 1
			_:
				result["river_vortex"] += 1
	return result


# ==============================================================================
# 4. 静态工厂方法 - 全 10 大地形卡牌视觉与规则 Tips (PRD 第 4.2 节定本，委托 TerrainDatabase)
# ==============================================================================

## 向后兼容只读门面（数据统一委托 TerrainDatabase 从 res://data/terrains/*.tres 读取）
static var TERRAIN_MASTER_SPECS: Dictionary:
	get:
		return TerrainDatabase.get_all_tooltip_specs()

## 构建全 10 大地形卡牌 Tips
static func build_terrain_tooltip_data(terrain_id: String, remaining_deck_count: int = 0, is_sealed: bool = false) -> TooltipData:
	var def: TerrainDefinition = TerrainDatabase.get_terrain(terrain_id)
	if def == null:
		def = TerrainDatabase.get_terrain(&"camp")

	var data: TooltipData = TooltipData.new()
	if def == null:
		return data

	data.title = "【%s %s】" % [def.display_name, def.en_name]
	data.subtitle = "核心图腾: %s | 难度: %s" % [def.tooltip_symbol, def.difficulty_stars]
	data.header_color = def.tooltip_header_color
	data.icon_badge = def.tooltip_symbol
	
	if is_sealed:
		data.tag_text = "🔒 已封印"
		data.tag_color = Color(0.94, 0.27, 0.27)
		data.tag_color_token = &"danger"
	else:
		data.tag_text = "难度: %s" % def.difficulty_stars
		data.tag_color = def.tooltip_header_color
	
	# Section 1: 放置规则与禁令
	var rule_bbcode: String = def.tooltip_rule_bbcode
	if is_sealed:
		rule_bbcode += "\n[color=#EF4444][b]⚠️ 严禁向该行打出任何卡牌！[/b][/color]"
	data.add_section("📜 核心放置法则", rule_bbcode, Color(0.96, 0.62, 0.04), &"accent_amber")
	
	# Section 2: 官方图解正例说明
	data.add_section("💡 官方图解正例说明", def.tooltip_example, Color(0.06, 0.73, 0.51), &"success")
	
	# Section 3: 动态卡堆轮换（如有）
	if remaining_deck_count > 0:
		var deck_hint: String = "备选卡堆剩余: [color=#F59E0B][b]%d 张[/b][/color] (清行后轮换)" % remaining_deck_count
		data.add_section("🔄 动态卡堆", deck_hint, Color(0.22, 0.74, 0.97), &"info")
	
	return data


# ==============================================================================
# 5. 静态工厂方法 - 智能宝石工坊 8 大配方 Tips (PRD 第 5.1 节定本，委托 RecipeDatabase)
# ==============================================================================

## 向后兼容只读门面（数据统一委托 RecipeDatabase 从 res://data/recipes/*.tres 读取）
static var RECIPE_MASTER_SPECS: Dictionary:
	get:
		return RecipeDatabase.get_all_specs()

static func _parse_recipe_number(recipe_id: Variant) -> int:
	if recipe_id is int:
		return clampi(recipe_id, 1, 8)
	var s: String = str(recipe_id).to_upper().strip_edges()
	for i in range(1, 9):
		if s == "RECIPE_%d" % i or s == str(i):
			return i
	return 1

## 构建智能宝石工坊配方 Tips
static func build_recipe_tooltip_data(recipe_id: Variant, player_hand: Array = [], is_used: bool = false) -> TooltipData:
	var r_num: int = _parse_recipe_number(recipe_id)
	var def: RecipeDefinition = RecipeDatabase.get_recipe(r_num)
	if def == null:
		def = RecipeDatabase.get_recipe(1)

	var data: TooltipData = TooltipData.new()
	if def == null:
		return data

	data.title = "【%s】" % def.recipe_name
	data.subtitle = "产出: 宝石 + ★ 黄金星 4" if def.is_star_recipe else ("需求: %s | 产出: %s" % [def.requirement_text, def.reward_text])
	data.icon_badge = "配方 %d" % r_num
	
	# 透视手牌匹配度
	var match_eval: Dictionary = _evaluate_recipe_hand_match(r_num, player_hand)
	var can_craft: bool = match_eval["can_craft"]
	
	if is_used:
		data.tag_text = "[已使用 (本局已封印)]"
		data.tag_color = Color(0.58, 0.64, 0.72) # 灰色 #94A3B8
		data.header_color = Color(0.58, 0.64, 0.72)
		data.tag_color_token = &"text_secondary"
		data.header_color_token = &"text_secondary"
	elif can_craft:
		data.tag_text = "[可合成]"
		data.tag_color = Color(0.06, 0.73, 0.51) # 绿色 #10B981
		data.header_color = Color(0.06, 0.73, 0.51)
		data.tag_color_token = &"success"
		data.header_color_token = &"success"
	else:
		data.tag_text = "[素材不足]"
		data.tag_color = Color(0.96, 0.62, 0.04) # 橙黄色 #F59E0B
		data.header_color = Color(0.96, 0.62, 0.04)
		data.tag_color_token = &"warning"
		data.header_color_token = &"warning"
	
	# Section 1: 配方要求与产出
	var req_str: String = def.short_req_text if not def.short_req_text.is_empty() else def.requirement_text
	var rew_str: String = def.short_reward_text if not def.short_reward_text.is_empty() else def.reward_text
	var spec_bbcode: String = "材料: %s ➔ 产出: %s" % [req_str, rew_str]
	data.add_section("💎 规约", spec_bbcode, Color(0.22, 0.74, 0.97), &"info")
	
	# Section 2: 当前手牌匹配度透视
	var match_bbcode: String = match_eval["summary"]
	data.add_section("🔍 透视", match_bbcode, data.header_color, data.header_color_token)
	
	# Section 3: 素材流向警示
	var flow_bbcode: String = "打入生命之河蓄水 (支持神鹿通配)"
	data.add_section("⚠️ 归宿", flow_bbcode, Color(0.94, 0.27, 0.27), &"danger")
	
	return data

## 判断指定手牌是否满足目标配方的合成条件
static func can_craft_recipe(recipe_id: Variant, player_hand: Array) -> bool:
	var r_num: int = _parse_recipe_number(recipe_id)
	var res: Dictionary = _evaluate_recipe_hand_match(r_num, player_hand)
	return bool(res.get("can_craft", false))

## 计算手牌与配方的匹配度透视
static func _evaluate_recipe_hand_match(recipe_num: int, player_hand: Array) -> Dictionary:
	var hand_cards: Array = []
	for item in player_hand:
		var c_info: Dictionary = _extract_card_info(item)
		if not c_info.is_empty():
			hand_cards.append(c_info)
	
	var can_craft: bool = false
	var summary: String = ""
	var hand_size: int = hand_cards.size()
	
	match recipe_num:
		1:
			can_craft = hand_size >= 2
			summary = "手牌匹配: 已有 %d 张手牌 | 状态: " % hand_size
			summary += "[color=#10B981]满足任意 2 张条件，可直接选牌合成！[/color]" if can_craft else "[color=#EF4444]手牌不足 2 张，尚缺 %d 张。[/color]" % (2 - hand_size)
		2:
			can_craft = hand_size >= 3
			summary = "手牌匹配: 已有 %d 张手牌 | 状态: " % hand_size
			summary += "[color=#10B981]满足任意 3 张条件，可直接选牌合成！[/color]" if can_craft else "[color=#EF4444]手牌不足 3 张，尚缺 %d 张。[/color]" % (3 - hand_size)
		3:
			# 3 同色
			var color_counts: Dictionary = {1: 0, 2: 0, 3: 0, 4: 0, 5: 0}
			var wilds: int = 0
			for c in hand_cards:
				if c["wild"]:
					wilds += 1
				else:
					for col in c["colors"]:
						color_counts[col] = color_counts.get(col, 0) + 1
			var max_col_cnt: int = 0
			for col in color_counts:
				max_col_cnt = maxi(max_col_cnt, color_counts[col])
			can_craft = (max_col_cnt + wilds >= 3) and (hand_size >= 3)
			summary = "手牌匹配: %s | 状态: " % _format_hand_desc(hand_cards)
			summary += "[color=#10B981]已具备 3 张同色牌，可直接选牌合成！[/color]" if can_craft else "[color=#EF4444]手牌无法凑齐 3 张同色卡牌。[/color]"
		4:
			# 3 不同色
			var match_found: bool = false
			if hand_size >= 3:
				for i in range(hand_size):
					var c0 = hand_cards[i]
					var c0_colors = [1, 2, 3, 4, 5] if c0["wild"] else c0["colors"]
					for j in range(i + 1, hand_size):
						var c1 = hand_cards[j]
						var c1_colors = [1, 2, 3, 4, 5] if c1["wild"] else c1["colors"]
						for k in range(j + 1, hand_size):
							var c2 = hand_cards[k]
							var c2_colors = [1, 2, 3, 4, 5] if c2["wild"] else c2["colors"]
							for col0 in c0_colors:
								for col1 in c1_colors:
									if col1 == col0:
										continue
									for col2 in c2_colors:
										if col2 != col0 and col2 != col1:
											match_found = true
											break
									if match_found: break
								if match_found: break
							if match_found: break
						if match_found: break
					if match_found: break
			can_craft = match_found
			summary = "手牌匹配: %s | 状态: " % _format_hand_desc(hand_cards)
			if can_craft:
				summary += "[color=#10B981]已包含 3 种不同颜色，可直接选牌合成！[/color]"
			else:
				if hand_size < 3:
					summary += "[color=#EF4444]手牌不足 3 张，无法合成。[/color]"
				else:
					summary += "[color=#EF4444]手牌颜色种类不足 3 种，无法合成。[/color]"
		5:
			# 1 或 9
			var has_1_or_9: bool = false
			var match_names: Array[String] = []
			for c in hand_cards:
				if c["wild"] or c["num"] == 1 or c["num"] == 9:
					has_1_or_9 = true
					match_names.append(c["label"])
			can_craft = has_1_or_9
			summary = "手牌匹配: %s | 状态: " % (", ".join(match_names) if not match_names.is_empty() else "无")
			summary += "[color=#10B981]拥有符合条件的端点牌，可立即合成！[/color]" if can_craft else "[color=#EF4444]手牌中暂缺数字 1 或 9 的卡牌。[/color]"
		6:
			# 2 同数字
			var num_counts: Dictionary = {}
			var wilds_6: int = 0
			for c in hand_cards:
				if c["wild"]:
					wilds_6 += 1
				elif c["num"] > 0:
					num_counts[c["num"]] = num_counts.get(c["num"], 0) + 1
			var has_pair: bool = false
			for n in num_counts:
				if num_counts[n] + wilds_6 >= 2:
					has_pair = true
					break
			if wilds_6 >= 2:
				has_pair = true
			can_craft = has_pair and (hand_size >= 2)
			summary = "手牌匹配: %s | 状态: " % _format_hand_desc(hand_cards)
			summary += "[color=#10B981]已具备相同数字对子，可直接合成！[/color]" if can_craft else "[color=#EF4444]尚无 2 张相同数字卡牌。[/color]"
		7:
			# 3 同数字
			var num_counts_7: Dictionary = {}
			var wilds_7: int = 0
			for c in hand_cards:
				if c["wild"]:
					wilds_7 += 1
				elif c["num"] > 0:
					num_counts_7[c["num"]] = num_counts_7.get(c["num"], 0) + 1
			var has_triplet: bool = false
			for n in num_counts_7:
				if num_counts_7[n] + wilds_7 >= 3:
					has_triplet = true
					break
			if wilds_7 >= 3:
				has_triplet = true
			can_craft = has_triplet and (hand_size >= 3)
			summary = "手牌匹配: %s | 状态: " % _format_hand_desc(hand_cards)
			summary += "[color=#10B981]已凑齐 3 张相同数字，可直接合成！[/color]" if can_craft else "[color=#EF4444]尚无 3 张相同数字卡牌。[/color]"
		8:
			# 1・5・9 牌
			var has_1: bool = false
			var has_5: bool = false
			var has_9: bool = false
			var wild_8: int = 0
			var owned_list: Array[String] = []
			for c in hand_cards:
				if c["wild"]:
					wild_8 += 1
					owned_list.append("万能R牌")
				else:
					if c["num"] == 1:
						has_1 = true
						owned_list.append(c["label"])
					elif c["num"] == 5:
						has_5 = true
						owned_list.append(c["label"])
					elif c["num"] == 9:
						has_9 = true
						owned_list.append(c["label"])
			var missing: Array[String] = []
			if not has_1: missing.append("数字 1")
			if not has_5: missing.append("数字 5")
			if not has_9: missing.append("数字 9")
			
			can_craft = (missing.size() <= wild_8) and (hand_size >= 3)
			if can_craft:
				summary = "手牌齐全 | [color=#10B981]奇迹素材齐全，奖星 4！[/color]"
			else:
				var owned_str: String = "已持有 " + ("、".join(owned_list)) if not owned_list.is_empty() else "无"
				if owned_list.is_empty():
					summary = "无手牌 | [color=#EF4444]缺少 数字 9 等素材[/color]"
				else:
					summary = "%s | [color=#EF4444]缺少 %s[/color]" % [owned_str, "、".join(missing)]
	
	return {"can_craft": can_craft, "summary": summary}

static func _extract_card_info(item: Variant) -> Dictionary:
	var info: Dictionary = {"num": 0, "colors": [], "wild": false, "label": ""}
	if item == null:
		return {}
	
	if item is CardInstance:
		var inst: CardInstance = item as CardInstance
		info["num"] = inst.get_effective_number()
		info["wild"] = inst.is_rare_wild()
		if inst.definition:
			if inst.definition.primary_color != CardDefinition.CardColor.NONE:
				info["colors"].append(int(inst.definition.primary_color))
			if inst.definition.secondary_color != CardDefinition.CardColor.NONE:
				info["colors"].append(int(inst.definition.secondary_color))
		info["label"] = ("R牌" if info["wild"] else str(info["num"]))
		return info
	
	if item is Dictionary:
		info["num"] = int(item.get("num", item.get("number_value", 0)))
		info["wild"] = bool(item.get("wild", item.get("is_wild", false)))
		var col = item.get("color", item.get("primary_color", 0))
		if col is int and col > 0:
			info["colors"].append(col)
		info["label"] = str(item.get("label", ("R牌" if info["wild"] else str(info["num"]))))
		return info
	
	if item is int:
		var c_inst: CardInstance = CardInstance.get_instance_by_id(item)
		if c_inst != null:
			return _extract_card_info(c_inst)
		info["num"] = item
		info["label"] = str(item)
		return info
		
	return {}

static func _format_hand_desc(hand_cards: Array) -> String:
	if hand_cards.is_empty():
		return "空手牌"
	var list: Array[String] = []
	for c in hand_cards:
		list.append(c["label"])
	return ", ".join(list)


# ==============================================================================
# 6. 静态工厂方法 - 生命之河 5 波浪槽与河流奖励区 Tips (PRD 第 5.2 节定本)
# ==============================================================================

static func build_river_tooltip_data(river_card_count: int, rare_remaining: int) -> TooltipData:
	var data: TooltipData = TooltipData.new()
	data.title = "【生命之河与神鹿奖励区】"
	data.subtitle = "波浪槽容量: 5 格 | 稀有奖赏: 万能长角神鹿 R 牌"
	data.tag_text = "蓄水: %d / 5 张" % river_card_count
	data.tag_color = Color(0.22, 0.74, 0.97) # #38BDF8
	data.tag_color_token = &"info"
	data.header_color = Color(0.01, 0.52, 0.78)
	data.header_color_token = &"info"
	data.icon_badge = "波浪槽 %d/5" % river_card_count
	
	# Section 1: 波浪槽蓄水规则
	var river_bbcode: String = "当前蓄水: %d / 5 张 (满 5 张清空全部卡牌移入弃牌漩涡，奖 1 张 R 牌)" % river_card_count
	data.add_section("🌊 波浪槽蓄水", river_bbcode, Color(0.22, 0.74, 0.97), &"info")
	
	# Section 2: 稀有长角神鹿牌堆
	var rare_bbcode: String = "剩余神鹿 R 牌: %d / 3 张 (万能通配，极值破限)" % rare_remaining
	data.add_section("🦌 神鹿奖池", rare_bbcode, Color(0.96, 0.62, 0.04), &"accent_amber")
	
	# Section 3: 致命游戏结束牌警示
	var fatal_bbcode: String = "⚠️ 极度致命警告: 3 张神鹿领空后暴露底层的【游戏结束牌】！此后再抽牌直接判定全队溃败！"
	data.add_section("💀 败北深渊警告", fatal_bbcode, Color(0.94, 0.27, 0.27), &"danger")
	
	return data


# ==============================================================================
# 7. 静态工厂方法 - 生命心心、黄金星星与第 4 回封印奖励 Tips (PRD 第 5.3 节定本)
# ==============================================================================

## 构建公共生命心心 Tips
static func build_heart_tooltip_data(current_hearts: int, max_hearts: int) -> TooltipData:
	var data: TooltipData = TooltipData.new()
	data.title = "【公共生命心心 (Life Hearts)】"
	data.subtitle = "团队协作传牌动力源"
	data.tag_text = "%d / %d 颗" % [current_hearts, max_hearts]
	data.tag_color = Color(0.94, 0.27, 0.27)
	data.header_color = Color(0.94, 0.27, 0.27)
	data.tag_color_token = &"danger"
	data.header_color_token = &"danger"
	data.icon_badge = "💖 %d" % current_hearts
	
	var cost_bbcode: String = "可用心心: [color=#EF4444][b]%d / %d 颗[/b][/color] | 行动 3 [b]向队友传牌[/b]每次消耗 1 颗心心" % [current_hearts, max_hearts]
	data.add_section("💖 心心消耗", cost_bbcode, Color(0.94, 0.27, 0.27), &"danger")
	
	var rec_bbcode: String = "洞穴第 4 回清空全满 / 骷髅【[b]亡者苏生[/b]】复原 1 颗"
	data.add_section("🔄 恢复途径", rec_bbcode, Color(0.06, 0.73, 0.51), &"success")
	
	return data

## 构建关卡黄金星星进度 Tips
static func build_star_tooltip_data(current_stars: int, target_stars: int, completed_routes: Array = []) -> TooltipData:
	var data: TooltipData = TooltipData.new()
	data.title = "【黄金星星目标】"
	data.subtitle = ""
	data.tag_text = "%d / %d 星" % [current_stars, target_stars]
	data.tag_color = Color(0.96, 0.62, 0.04)
	data.header_color = Color(0.96, 0.62, 0.04)
	data.tag_color_token = &"accent_amber"
	data.header_color_token = &"accent_amber"
	data.icon_badge = "★ %d/%d" % [current_stars, target_stars]
	
	var lines: Array[String] = []
	
	# 神殿前中后 3 星 (星 1~3)
	var shrine_done_count: int = 0
	if completed_routes.has(0): shrine_done_count += 1
	if completed_routes.has(1): shrine_done_count += 1
	if completed_routes.has(2): shrine_done_count += 1
	
	if shrine_done_count == 3:
		lines.append("[color=#10B981]✓ [b]星 1~3: 神殿供奉 9 位神明[/b] [已达成][/color]")
	elif shrine_done_count > 0:
		lines.append("[color=#F59E0B]● 星 1~3: 神殿供奉 (已完成 %d/3 阶)[/color]" % shrine_done_count)
	else:
		lines.append("[color=#94A3B8]○ 星 1~3: 神座供奉 3/6/9 位神明[/color]")
	
	# 星 4: 1・5・9 奇迹合成
	if completed_routes.has(3):
		lines.append("[color=#10B981]✓ [b]星 4: 1・5・9 奇迹合成[/b] [已达成][/color]")
	else:
		lines.append("[color=#94A3B8]○ 星 4: 1・5・9 奇迹合成[/color]")
		
	# 星 5: 营地行封印
	if completed_routes.has(4):
		lines.append("[color=#10B981]✓ [b]星 5: 营地行第 4 回封印[/b] [已达成][/color]")
	else:
		lines.append("[color=#94A3B8]○ 星 5: 营地行第 4 回封印[/color]")
		
	# 星 6: A 组能力卡
	if completed_routes.has(5):
		lines.append("[color=#10B981]✓ [b]星 6: 供奉 3 张 A 组能力卡[/b] [已达成][/color]")
	else:
		lines.append("[color=#94A3B8]○ 星 6: 供奉 3 张 A 组能力卡[/color]")
		
	data.add_section("🌟 夺星途径", "\n".join(lines), Color(0.96, 0.62, 0.04), &"accent_amber")
	return data

## 构建第 4 回封印专属奖励 Tips
static func build_tier4_reward_tooltip_data(row_index: int) -> TooltipData:
	var data: TooltipData = TooltipData.new()
	data.title = "【第 4 回封印专属奖励】"
	data.header_color = Color(0.96, 0.62, 0.04)
	data.header_color_token = &"accent_amber"
	
	match row_index:
		0: # FieldState.ROW_MOUNTAIN
			data.subtitle = "上层行 (山脉) 累计清空 4 次奖励"
			data.tag_text = "奖励: 营地场地卡"
			data.tag_color = Color(0.47, 0.21, 0.06)
			data.tag_color_token = &"warning"
			data.icon_badge = "营地卡"
			var r_bbcode: String = "专属奖励: 获得【营地】卡替换中层洞穴行，石门永久降下封锁"
			data.add_section("📜 封印奖励规约", r_bbcode, Color(0.96, 0.62, 0.04), &"accent_amber")
		1: # FieldState.ROW_CAVE
			data.subtitle = "中层行 (洞穴) 累计清空 4 次奖励"
			data.tag_text = "奖励: 全满心心"
			data.tag_color = Color(0.94, 0.27, 0.27)
			data.tag_color_token = &"danger"
			data.icon_badge = "全满心心"
			var r_bbcode: String = "专属奖励: 触发【全满心心】恢复所有已消耗心心，石门永久降下封锁"
			data.add_section("📜 封印奖励规约", r_bbcode, Color(0.94, 0.27, 0.27), &"danger")
		2: # FieldState.ROW_CAMP
			data.subtitle = "下层行 (营地) 累计清空 4 次奖励"
			data.tag_text = "奖励: ★ 黄金星 5"
			data.tag_color = Color(0.96, 0.62, 0.04)
			data.tag_color_token = &"accent_amber"
			data.icon_badge = "★ 星 5"
			var r_bbcode: String = "专属奖励: 直接斩获第 5 颗黄金星星 (★ 星 5)，石门永久降下封锁"
			data.add_section("📜 封印奖励规约", r_bbcode, Color(0.96, 0.62, 0.04), &"accent_amber")
		_:
			data.subtitle = "未知行封印奖励"
			data.tag_text = "未定义"
			data.add_section("提示", "未定义的行索引封印奖励。", Color(0.96, 0.62, 0.04), &"text_secondary")
	
	return data
