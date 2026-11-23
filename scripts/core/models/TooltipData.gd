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

## 标题及顶栏主视觉色调
var header_color: Color = Color(0.96, 0.62, 0.04) # 默认金色 #F59E0B

## 正文分块内容列表 (Array of Dictionary: {"title": String, "color": Color, "bbcode": String})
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

func set_header(p_title: String, p_subtitle: String = "", p_color: Color = Color(0.96, 0.62, 0.04)):
	title = p_title
	subtitle = p_subtitle
	header_color = p_color
	return self

func set_tag(p_text: String, p_color: Color = Color.WHITE):
	tag_text = p_text
	tag_color = p_color
	return self

func add_section(p_title: String, p_bbcode: String, p_color: Color = Color(0.96, 0.62, 0.04)):
	sections.append({
		"title": p_title,
		"color": p_color,
		"bbcode": p_bbcode
	})
	return self

func set_footer(p_hint: String):
	footer_hint = p_hint
	return self


# ==============================================================================
# 3. 静态工厂方法 - 永恒者全景透视 Tips (PRD 第 3.5 节定本)
# ==============================================================================

## 全 12 位永恒者标准定本字典
const ETERNAL_MASTER_SPECS: Dictionary = {
	"A-1": {
		"id": "A-1", "alias": "ET_PHOENIX", "name": "凤凰", "en_name": "PHOENIX",
		"group": "A", "group_name": "A 组 · 远古生灵", "color": Color(0.94, 0.27, 0.27), # #EF4444
		"jewel_need": "红宝石",
		"deck_desc": "• 纯色数字卡: 红色 1, 2, 3, 4, 5, 6, 7 (共 7 张)\n• 专属能力卡: 1 张 (【涅槃】)",
		"curse_icon": "[ 1 ✖ ]",
		"curse_rule": "全场所有玩家，严禁将数字为「1」的卡牌打出到场地上！",
		"curse_lift": "向此卡牌供奉 1 枚【红宝石】覆盖此图标，即可永久破除此诅咒！",
		"ability_name": "涅槃",
		"ability_desc": "献祭进关卡槽；第 3 张 A 组能力卡立即奖 1 星。允许从弃牌漩涡中挑选任意一张红色卡牌直接收回手牌。"
	},
	"A-2": {
		"id": "A-2", "alias": "ET_MERMAID", "name": "美人鱼", "en_name": "MERMAID",
		"group": "A", "group_name": "A 组 · 远古生灵", "color": Color(0.23, 0.51, 0.96), # #3B82F6
		"jewel_need": "蓝宝石",
		"deck_desc": "• 纯色数字卡: 蓝色 1, 2, 3, 4, 5, 6, 7 (共 7 张)\n• 专属能力卡: 1 张 (【潮汐】)",
		"curse_icon": "[ 4 ✖ ]",
		"curse_rule": "全场所有玩家，严禁将数字为「4」的卡牌打出到场地上！",
		"curse_lift": "向此卡牌供奉 1 枚【蓝宝石】覆盖此图标，即可永久破除此诅咒！",
		"ability_name": "潮汐",
		"ability_desc": "献祭进关卡槽；第 3 张 A 组能力卡立即奖 1 星。潮汐涌动，可重新调度河流或手牌资源。"
	},
	"A-3": {
		"id": "A-3", "alias": "ET_KING", "name": "国王", "en_name": "KING",
		"group": "A", "group_name": "A 组 · 远古生灵", "color": Color(0.92, 0.70, 0.03), # #EAB308
		"jewel_need": "黄宝石",
		"deck_desc": "• 纯色数字卡: 黄色 1, 2, 3, 4, 5, 6, 7 (共 7 张)\n• 专属能力卡: 1 张 (【统御】)",
		"curse_icon": "[ 6 ✖ ]",
		"curse_rule": "全场所有玩家，严禁将数字为「6」的卡牌打出到场地上！",
		"curse_lift": "向此卡牌供奉 1 枚【黄宝石】覆盖此图标，即可永久破除此诅咒！",
		"ability_name": "统御",
		"ability_desc": "献祭进关卡槽；第 3 张 A 组能力卡立即奖 1 星。王者统御，调动全场资源与手牌协同。"
	},
	"A-4": {
		"id": "A-4", "alias": "ET_FAIRY", "name": "妖精", "en_name": "FAIRY",
		"group": "A", "group_name": "A 组 · 远古生灵", "color": Color(0.06, 0.73, 0.51), # #10B981
		"jewel_need": "绿宝石",
		"deck_desc": "• 纯色数字卡: 绿色 1, 2, 3, 4, 5, 6, 7 (共 7 张)\n• 专属能力卡: 1 张 (【奇迹】)",
		"curse_icon": "[ 9 ✖ ]",
		"curse_rule": "全场所有玩家，严禁将数字为「9」的卡牌打出到场地上！",
		"curse_lift": "向此卡牌供奉 1 枚【绿宝石】覆盖此图标，即可永久破除此诅咒！",
		"ability_name": "奇迹",
		"ability_desc": "献祭进关卡槽；第 3 张 A 组能力卡立即奖 1 星。奇迹之光，创造绝处逢生的逆转契机。"
	},
	"B-1": {
		"id": "B-1", "alias": "ET_GHOST", "name": "幽灵", "en_name": "GHOST",
		"group": "B", "group_name": "B 组 · 幽暗使徒", "color": Color(0.66, 0.33, 0.97), # #A855F7
		"jewel_need": "紫宝石",
		"deck_desc": "• 纯色+双色牌: 共 7 张\n• 专属能力卡: 1 张 (【全知低语】)",
		"curse_icon": "[ 5, 7 ✖ ]",
		"curse_rule": "全场所有玩家，严禁将数字为「5」和「7」的卡牌打出到场地上！",
		"curse_lift": "向此卡牌供奉 1 枚【紫宝石】覆盖此图标，即可永久破除此诅咒！",
		"ability_name": "全知低语",
		"ability_desc": "全员公开手牌，当前回合内全队打破限制、自由交流讨论！"
	},
	"B-2": {
		"id": "B-2", "alias": "ET_SKELETON", "name": "骷髅", "en_name": "SKELETON",
		"group": "B", "group_name": "B 组 · 幽暗使徒", "color": Color(0.58, 0.64, 0.72), # #94A3B8
		"jewel_need": "灰白宝石",
		"deck_desc": "• 纯色+双色牌: 共 7 张\n• 专属能力卡: 1 张 (【亡者苏生】)",
		"curse_icon": "[ 2, 8 ✖ ]",
		"curse_rule": "全场所有玩家，严禁将数字为「2」和「8」的卡牌打出到场地上！",
		"curse_lift": "向此卡牌供奉 1 枚【灰白宝石】覆盖此图标，即可永久破除此诅咒！",
		"ability_name": "亡者苏生",
		"ability_desc": "立即恢复 1 个已消耗的心心代币，为团队续存传牌行动力。"
	},
	"B-3": {
		"id": "B-3", "alias": "ET_WITCH", "name": "女巫", "en_name": "WITCH",
		"group": "B", "group_name": "B 组 · 幽暗使徒", "color": Color(0.98, 0.45, 0.09), # #F97316
		"jewel_need": "橙宝石",
		"deck_desc": "• 纯色+双色牌: 共 7 张\n• 专属能力卡: 1 张 (【秘术炼成】)",
		"curse_icon": "[ R ✖ ]",
		"curse_rule": "全场所有玩家，严禁打出长角神鹿稀有牌 (万能 R 牌) 到场地上！",
		"curse_lift": "向此卡牌供奉 1 枚【橙宝石】覆盖此图标，即可永久破除此诅咒！",
		"ability_name": "秘术炼成",
		"ability_desc": "零消耗任意免费合成 1 颗宝石（严禁选择配方 8）。"
	},
	"B-4": {
		"id": "B-4", "alias": "ET_VAMPIRE", "name": "吸血鬼", "en_name": "VAMPIRE",
		"group": "B", "group_name": "B 组 · 幽暗使徒", "color": Color(0.53, 0.07, 0.22), # #881337
		"jewel_need": "暗红宝石",
		"deck_desc": "• 纯高阶狂暴牌库: 8 张全数字/高阶牌与 2 张万能神鹿 R 牌 (无能力卡)",
		"curse_icon": "[ 紫 ✖ ]",
		"curse_rule": "全场所有玩家，严禁打出任何包含紫色的卡牌到场地上！",
		"curse_lift": "向此卡牌供奉 1 枚【暗红宝石】覆盖此图标，即可永久破除此诅咒！",
		"ability_name": "永夜降临",
		"ability_desc": "无专属能力卡（牌库均为强力高阶数字与 2 张万能神鹿 R 牌）。"
	},
	"C-1": {
		"id": "C-1", "alias": "ET_MEDUSA", "name": "美杜莎", "en_name": "MEDUSA",
		"group": "C", "group_name": "C 组 · 深渊支配者", "color": Color(0.02, 0.59, 0.41), # #059669
		"jewel_need": "翠绿宝石",
		"deck_desc": "• 红绿双色卡等: 共 7 张\n• 专属能力卡: 1 张 (【石化逆转】)",
		"curse_icon": "[ 红/红绿 ✖ ]",
		"curse_rule": "全场所有玩家，严禁打出红色与红绿双色卡牌！",
		"curse_lift": "向此卡牌供奉 1 枚【翠绿宝石】覆盖此图标，即可永久破除此诅咒！",
		"ability_name": "石化逆转",
		"ability_desc": "从弃牌漩涡中挑选 1 张 R 牌放回河流奖励区，重置神鹿机缘。"
	},
	"C-2": {
		"id": "C-2", "alias": "ET_MINOTAUR", "name": "米诺陶", "en_name": "MINOTAUR",
		"group": "C", "group_name": "C 组 · 深渊支配者", "color": Color(0.11, 0.31, 0.85), # #1D4ED8
		"jewel_need": "深蓝宝石",
		"deck_desc": "• 蓝黄双色卡等: 共 7 张\n• 专属能力卡: 1 张 (【迷宫置换】)",
		"curse_icon": "[ 蓝/蓝黄 ✖ ]",
		"curse_rule": "全场所有玩家，严禁打出蓝色与蓝黄双色卡牌！",
		"curse_lift": "向此卡牌供奉 1 枚【深蓝宝石】覆盖此图标，即可永久破除此诅咒！",
		"ability_name": "迷宫置换",
		"ability_desc": "与场上任意已出卡牌置换位置，自身化为万能通配 R 牌永久驻场！"
	},
	"C-3": {
		"id": "C-3", "alias": "ET_KRAKEN", "name": "克拉肯", "en_name": "KRAKEN",
		"group": "C", "group_name": "C 组 · 深渊支配者", "color": Color(0.05, 0.58, 0.53), # #0D9488
		"jewel_need": "青绿宝石",
		"deck_desc": "• 绿/双色卡等: 共 7 张\n• 专属能力卡: 1 张 (【深渊触手】)",
		"curse_icon": "[ 绿/红绿 ✖ ]",
		"curse_rule": "全场所有玩家，严禁打出绿色与红绿双色卡牌！",
		"curse_lift": "向此卡牌供奉 1 枚【青绿宝石】覆盖此图标，即可永久破除此诅咒！",
		"ability_name": "深渊触手",
		"ability_desc": "从当前生命之河中直接捞取 2 张卡牌加入自己手牌！"
	},
	"C-4": {
		"id": "C-4", "alias": "ET_MUMMY", "name": "木乃伊", "en_name": "MUMMY",
		"group": "C", "group_name": "C 组 · 深渊支配者", "color": Color(0.79, 0.54, 0.02), # #CA8A04
		"jewel_need": "苍黄宝石",
		"deck_desc": "• 黄/双色卡等: 共 7 张\n• 专属能力卡: 1 张 (【古墓秘藏】)",
		"curse_icon": "[ 黄/蓝黄 ✖ ]",
		"curse_rule": "全场所有玩家，严禁打出黄色与蓝黄双色卡牌！",
		"curse_lift": "向此卡牌供奉 1 枚【苍黄宝石】覆盖此图标，即可永久破除此诅咒！",
		"ability_name": "古墓秘藏",
		"ability_desc": "从任意其他玩家牌库中累计抽取 3 张牌加入自己手牌！"
	}
}

## 永恒者别名查询映射表
static func _resolve_eternal_key(et_id: String) -> String:
	var key: String = et_id.strip_edges().to_upper()
	match key:
		"A-1", "A1", "ET_PHOENIX", "PHOENIX", "凤凰": return "A-1"
		"A-2", "A2", "ET_MERMAID", "MERMAID", "美人鱼": return "A-2"
		"A-3", "A3", "ET_KING", "KING", "国王": return "A-3"
		"A-4", "A4", "ET_FAIRY", "FAIRY", "妖精": return "A-4"
		"B-1", "B1", "ET_GHOST", "GHOST", "幽灵": return "B-1"
		"B-2", "B2", "ET_SKELETON", "SKELETON", "骷髅": return "B-2"
		"B-3", "B3", "ET_WITCH", "WITCH", "女巫": return "B-3"
		"B-4", "B4", "ET_VAMPIRE", "VAMPIRE", "吸血鬼": return "B-4"
		"C-1", "C1", "ET_MEDUSA", "MEDUSA", "美杜莎": return "C-1"
		"C-2", "C2", "ET_MINOTAUR", "MINOTAUR", "米诺陶": return "C-2"
		"C-3", "C3", "ET_KRAKEN", "KRAKEN", "克拉肯": return "C-3"
		"C-4", "C4", "ET_MUMMY", "MUMMY", "木乃伊": return "C-4"
	return "A-1"

## 构建永恒者卡牌全景透视 Tips 数据
static func build_eternal_tooltip_data(et_id: String, state = null) -> TooltipData:
	var spec_key: String = _resolve_eternal_key(et_id)
	var spec: Dictionary = ETERNAL_MASTER_SPECS.get(spec_key, ETERNAL_MASTER_SPECS["A-1"])
	
	var data: TooltipData = TooltipData.new()
	data.title = "【%s %s %s】" % [spec["id"], spec["name"], spec["en_name"]]
	data.subtitle = "%s · 专属牌库与常驻诅咒" % spec["group_name"]
	data.tag_text = spec["group_name"]
	data.tag_color = spec["color"]
	data.header_color = spec["color"]
	data.icon_badge = "供奉: %s" % spec["jewel_need"]
	
	# --------------------------------------------------------------------------
	# Section 1: 专属 8 张牌库分布与动态追踪
	# --------------------------------------------------------------------------
	var deck_bbcode: String = spec["deck_desc"]
	if state != null:
		var counts: Dictionary = _trace_eternal_card_distribution(spec["alias"], state)
		if counts["total"] > 0:
			deck_bbcode += "\n[color=#38BDF8][b][ 动态分布 ][/b][/color]: 牌库剩余 [color=#4ADE80][b]%d[/b][/color] 张 | 场上打出 [color=#FACC15][b]%d[/b][/color] 张 | 弃牌漩涡/河流 [color=#94A3B8][b]%d[/b][/color] 张 | 手牌 [color=#60A5FA][b]%d[/b][/color] 张" % [
				counts["deck"], counts["field"], counts["river_vortex"], counts["hand"]
			]
	data.add_section("📜 专属 8 张牌库分布 (Deck Breakdown)", deck_bbcode, Color(0.22, 0.74, 0.97))
	
	# --------------------------------------------------------------------------
	# Section 2: 常驻场地诅咒 (▲ Passive Field Curse) 状态呈现
	# --------------------------------------------------------------------------
	var is_purified: bool = false
	var is_revived: bool = false
	if state != null:
		var et_state = state.get_eternal(StringName(spec["alias"]))
		if et_state != null:
			if et_state.status == EternalState.Status.PURIFIED:
				is_purified = true
			elif et_state.status == EternalState.Status.REVIVED or et_state.status == EternalState.Status.AWAKENED:
				is_revived = true
	
	var curse_title: String = "⚡ 常驻场地诅咒 (▲ Passive Field Curse)"
	var curse_color: Color = Color(0.94, 0.27, 0.27)
	var curse_bbcode: String = ""
	
	if is_purified:
		curse_title = "✓ 场地诅咒 [已供奉解咒]"
		curse_color = Color(0.58, 0.64, 0.72) # #94A3B8
		curse_bbcode = "[color=#94A3B8]图标: %s\n[s]禁令: %s[/s]\n[b][color=#10B981]✓ 此诅咒已被宝石供奉彻底破除，全场所有玩家不再受此限制！[/color][/b][/color]" % [
			spec["curse_icon"], spec["curse_rule"]
		]
	elif is_revived:
		curse_title = "⚡ 常驻场地诅咒 [生效中]"
		curse_color = Color(0.94, 0.27, 0.27)
		curse_bbcode = "图标: [b][color=#EF4444]%s[/color][/b]\n[color=#F87171][b]禁令[/b]: %s[/color]\n[color=#FBBF24][b]解咒[/b]: %s[/color]" % [
			spec["curse_icon"], spec["curse_rule"], spec["curse_lift"]
		]
	else:
		curse_title = "⚡ 常驻场地诅咒 (沉睡中待激活)"
		curse_color = Color(0.96, 0.62, 0.04)
		curse_bbcode = "图标: %s\n[b]禁令[/b]: %s\n[b]解咒需求[/b]: %s" % [
			spec["curse_icon"], spec["curse_rule"], spec["curse_lift"]
		]
	data.add_section(curse_title, curse_bbcode, curse_color)
	
	# --------------------------------------------------------------------------
	# Section 3: 专属能力卡牌机制与 Stage A 献祭特性
	# --------------------------------------------------------------------------
	var ability_title: String = "✨ 专属能力卡牌: 【%s】" % spec["ability_name"]
	var ability_color: Color = Color(0.06, 0.73, 0.51)
	var ability_bbcode: String = ""
	
	if spec["group"] == "A":
		ability_bbcode = "[b]类型[/b]: 战备能力卡 (Ability) [color=#F59E0B]【Stage A 远古共鸣星组件】[/color]\n[b]特性[/b]: 打出时不入弃牌堆，而是排入关卡板块槽位；[b]全队打出第 3 张 A 组能力卡立即夺得 1 颗黄金星星 (★ 星 6)！[/b]\n[b]效果[/b]: %s" % spec["ability_desc"]
	elif spec["id"] == "B-4":
		ability_title = "✨ 专属牌库特性: 【%s】" % spec["ability_name"]
		ability_color = Color(0.53, 0.07, 0.22)
		ability_bbcode = "[b]类型[/b]: 纯高阶狂暴牌库 (无专属能力卡)\n[b]特性[/b]: 专属 8 张牌库均由强力高阶数字卡与 2 张万能神鹿 R 牌组成！"
	else:
		ability_bbcode = "[b]类型[/b]: 战备能力卡 (Ability)\n[b]效果[/b]: %s" % spec["ability_desc"]
	data.add_section(ability_title, ability_bbcode, ability_color)
	
	data.set_footer("* 官方母本溯源：基础规则 12.jpg, 18.jpg, 附录 A 定本 *")
	return data

## 动态追踪永恒者卡牌分布统计
static func _trace_eternal_card_distribution(et_alias: String, state) -> Dictionary:
	var result: Dictionary = {"deck": 0, "field": 0, "river_vortex": 0, "hand": 0, "total": 0}
	if state == null:
		return result
	
	var et_state = state.get_eternal(StringName(et_alias))
	if et_state == null or et_state.exclusive_deck.is_empty():
		return result
	
	for inst_id in et_state.exclusive_deck:
		var inst = state.get_card(inst_id)
		if inst == null:
			continue
		result["total"] += 1
		match inst.current_zone:
			CardInstance.Zone.PLAYER_DECK:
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
# 4. 静态工厂方法 - 全 10 大地形卡牌视觉与规则 Tips (PRD 第 4.2 节定本)
# ==============================================================================

const TERRAIN_MASTER_SPECS: Dictionary = {
	"camp": {
		"id": "camp", "name": "营地", "en_name": "CAMP",
		"color": Color(0.47, 0.21, 0.06), # 枯草棕 #78350F
		"symbol": "✦ ≠ ✦", "stars": "✦",
		"rule": "仅受通用规则限制：[b]相邻卡牌不得同颜色、不得同数字[/b]。无任何排序与数值约束！",
		"example": "自由摆放，保证左邻右舍不重色、不重数即可。"
	},
	"grassland": {
		"id": "grassland", "name": "草原", "en_name": "GRASSLAND",
		"color": Color(0.09, 0.64, 0.29), # 浅草绿 #16A34A
		"symbol": "1-4, 8-9", "stars": "✦✦",
		"rule": "[b]严禁打出 5、6、7 号卡牌！[/b] 只能打出 1、2、3、4、8、9。",
		"example": "3(红) ➔ 4(绿) ➔ 1(褐) ➔ 9(黄)"
	},
	"mountain": {
		"id": "mountain", "name": "山脉", "en_name": "MOUNTAIN",
		"color": Color(0.28, 0.33, 0.41), # 岩石灰 #475569
		"symbol": "1 ↗ 9", "stars": "✦✦✦",
		"rule": "[b]严格升序打出[/b]。下一张卡牌数字必须严格大于上一张（必须单调递增）。",
		"example": "1(红) ➔ 2(蓝) ➔ 5(绿) ➔ 8(黄) ➔ 9(紫)"
	},
	"riverside": {
		"id": "riverside", "name": "河畔", "en_name": "RIVERSIDE",
		"color": Color(0.01, 0.52, 0.78), # 水波蓝 #0284C7
		"symbol": "1, 3, 5, 7, 9", "stars": "✦✦✦",
		"rule": "[b]仅限奇数！[/b] 严禁打出任何偶数卡牌（2/4/6/8）。",
		"example": "3(绿) ➔ 5(褐) ➔ 1(蓝) ➔ 9(黄) ➔ 7(红)"
	},
	"cave": {
		"id": "cave", "name": "洞穴", "en_name": "CAVE",
		"color": Color(0.35, 0.11, 0.53), # 幽暗紫 #581C87
		"symbol": "9 ↘ 1", "stars": "✦✦✦",
		"rule": "[b]严格降序打出[/b]。下一张卡牌数字必须严格小于上一张（必须单调递减）。",
		"example": "8(褐) ➔ 7(红) ➔ 6(蓝) ➔ 3(紫) ➔ 1(绿)"
	},
	"valley": {
		"id": "valley", "name": "山谷", "en_name": "VALLEY",
		"color": Color(0.44, 0.25, 0.07), # 泥土褐 #713F12
		"symbol": "2, 4, 6, 8", "stars": "✦✦✦✦",
		"rule": "[b]仅限偶数！[/b] 严禁打出任何奇数卡牌（1/3/5/7/9）。",
		"example": "2(绿) ➔ 6(蓝) ➔ 2(红) ➔ 8(褐) ➔ 4(红)"
	},
	"forest": {
		"id": "forest", "name": "森林", "en_name": "FOREST",
		"color": Color(0.02, 0.31, 0.23), # 深林绿 #064E3B
		"symbol": "|A - B| ≥ 2", "stars": "✦✦",
		"rule": "[b]禁止连续数字！[/b] 相邻卡牌数值绝对差必须 ≥ 2（例如数字 4 旁严禁放置 3 和 5）。",
		"example": "4(红) ➔ 2(绿) ➔ 9(褐) ➔ 3(黄) ➔ 1(红)"
	},
	"desert": {
		"id": "desert", "name": "沙漠", "en_name": "DESERT",
		"color": Color(0.85, 0.47, 0.02), # 流沙金 #D97706
		"symbol": "|A - B| = 1", "stars": "✦✦✦✦✦",
		"rule": "[b]严格连续数字！[/b] 相邻卡牌数值差必须恰好为 1（注意：1 与 9 之间不视为连续！）。",
		"example": "2(红) ➔ 3(蓝) ➔ 4(褐) ➔ 3(红) ➔ 4(绿)"
	},
	"lake": {
		"id": "lake", "name": "湖泊", "en_name": "LAKE",
		"color": Color(0.05, 0.58, 0.53), # 湛碧青 #0D9488
		"symbol": "红➔蓝➔绿➔黄", "stars": "✦✦",
		"rule": "[b]严格顺时针五色环[/b]！红➔蓝➔绿➔黄➔红……循环轮替（紫色万能色可替代任意颜色但相邻不得同色）。",
		"example": "颜色严格按色相环单向顺推，起始卡牌颜色自由指定。"
	},
	"swamp": {
		"id": "swamp", "name": "沼泽", "en_name": "SWAMP",
		"color": Color(0.08, 0.33, 0.18), # 泥泞墨绿 #14532D
		"symbol": "环 + (≤5)", "stars": "✦✦✦✦✦",
		"rule": "[b]双重极限枷锁[/b]：卡牌颜色必须按顺时针色相环流动，[b]且卡牌数字只能是 1、2、3、4、5 号小牌[/b]！",
		"example": "既锁死严格顺时针颜色流动，又严禁出现 6~9 号高阶大牌。"
	}
}

static func _resolve_terrain_key(terrain_id: String) -> String:
	var key: String = terrain_id.strip_edges().to_lower()
	match key:
		"camp", "营地": return "camp"
		"grassland", "草原": return "grassland"
		"mountain", "山脉": return "mountain"
		"riverside", "河畔": return "riverside"
		"cave", "洞穴", "洞窟": return "cave"
		"valley", "山谷": return "valley"
		"forest", "森林": return "forest"
		"desert", "沙漠": return "desert"
		"lake", "湖泊": return "lake"
		"swamp", "沼泽": return "swamp"
	return "camp"

## 构建全 10 大地形卡牌 Tips
static func build_terrain_tooltip_data(terrain_id: String, remaining_deck_count: int = 0, is_sealed: bool = false) -> TooltipData:
	var key: String = _resolve_terrain_key(terrain_id)
	var spec: Dictionary = TERRAIN_MASTER_SPECS.get(key, TERRAIN_MASTER_SPECS["camp"])
	
	var data: TooltipData = TooltipData.new()
	data.title = "【%s %s】" % [spec["name"], spec["en_name"]]
	data.subtitle = "核心图腾: %s | 难度: %s" % [spec["symbol"], spec["stars"]]
	data.header_color = spec["color"]
	data.icon_badge = spec["symbol"]
	
	if is_sealed:
		data.tag_text = "🔒 已封印"
		data.tag_color = Color(0.94, 0.27, 0.27)
	else:
		data.tag_text = "难度: %s" % spec["stars"]
		data.tag_color = spec["color"]
	
	# Section 1: 放置规则与禁令
	var rule_bbcode: String = spec["rule"]
	if is_sealed:
		rule_bbcode += "\n\n[color=#EF4444][b]⚠️ 该行已完成第 4 回清空，玄武岩石门已永久降下锁死！严禁向该行打出任何卡牌！[/b][/color]"
	data.add_section("📜 严苛放置规则与禁令", rule_bbcode, Color(0.96, 0.62, 0.04))
	
	# Section 2: 官方正例说明
	data.add_section("💡 官方母本图解正例说明", spec["example"], Color(0.06, 0.73, 0.51))
	
	# Section 3: 动态卡堆轮换（如有）
	if remaining_deck_count > 0:
		var deck_hint: String = "当前行备选动态卡堆剩余: [color=#F59E0B][b]%d 张[/b][/color]\n每次该行打满 4 张卡牌触发清行时，旧场地卡将旋转飞入弃牌漩涡，并翻开全新场地卡！" % remaining_deck_count
		data.add_section("🔄 动态场地卡堆 (Terrain Deck)", deck_hint, Color(0.22, 0.74, 0.97))
	
	data.set_footer("* 官方母本溯源：母本第七节定本《全 10 大地形法则》 *")
	return data


# ==============================================================================
# 5. 静态工厂方法 - 智能宝石工坊 8 大配方 Tips (PRD 第 5.1 节定本)
# ==============================================================================

const RECIPE_MASTER_SPECS: Dictionary = {
	1: {
		"id": 1, "name": "配方 1: 基础转化", "req": "任意 2 张手牌", "cards_count": 2,
		"reward": "产出 1 颗宝石", "is_star_recipe": false,
		"rule_desc": "将手牌中任意 2 张卡牌送入河流，合成 1 颗供奉宝石。"
	},
	2: {
		"id": 2, "name": "配方 2: 三才炼化", "req": "任意 3 张手牌", "cards_count": 3,
		"reward": "产出 1 颗宝石", "is_star_recipe": false,
		"rule_desc": "将手牌中任意 3 张卡牌送入河流，合成 1 颗供奉宝石。"
	},
	3: {
		"id": 3, "name": "配方 3: 同色共鸣", "req": "3 张相同颜色的卡牌", "cards_count": 3,
		"reward": "产出 1 颗宝石", "is_star_recipe": false,
		"rule_desc": "消耗 3 张能匹配同一种颜色的卡牌（支持万能 R 牌与双色卡）。"
	},
	4: {
		"id": 4, "name": "配方 4: 三色辉映", "req": "3 张两两不同颜色的卡牌", "cards_count": 3,
		"reward": "产出 1 颗宝石", "is_star_recipe": false,
		"rule_desc": "消耗 3 张颜色两两互不相同的卡牌（支持万能 R 牌与双色卡）。"
	},
	5: {
		"id": 5, "name": "配方 5: 极值献祭", "req": "1 张数值为 1 或 9 的卡牌", "cards_count": 1,
		"reward": "产出 1 颗宝石", "is_star_recipe": false,
		"rule_desc": "仅需消耗 1 张端点极值卡（数字 1 或 9，万能 R 牌亦可通配替代）。"
	},
	6: {
		"id": 6, "name": "配方 6: 双子齐聚", "req": "2 张相同数值的卡牌", "cards_count": 2,
		"reward": "产出 1 颗宝石", "is_star_recipe": false,
		"rule_desc": "消耗 2 张数字完全相同的卡牌（对子，万能 R 牌可通配替代）。"
	},
	7: {
		"id": 7, "name": "配方 7: 三连聚顶", "req": "3 张相同数值的卡牌", "cards_count": 3,
		"reward": "产出 1 颗宝石", "is_star_recipe": false,
		"rule_desc": "消耗 3 张数字完全相同的卡牌（豹子，万能 R 牌可通配替代）。"
	},
	8: {
		"id": 8, "name": "配方 8: 1・5・9 奇迹合成", "req": "各 1 张数值为 1、5、9 的卡牌", "cards_count": 3,
		"reward": "产出 1 颗宝石 + 额外斩获 1 颗黄金星星 (★ 星 4)！", "is_star_recipe": true,
		"rule_desc": "必须由数值恰好为 1、5、9 的 3 张卡牌合成（允许万能神鹿 R 牌通配替代）。[b]达成时直接点亮第 4 颗黄金星星 (★ 星 4)！[/b]"
	}
}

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
	var spec: Dictionary = RECIPE_MASTER_SPECS.get(r_num, RECIPE_MASTER_SPECS[1])
	
	var data: TooltipData = TooltipData.new()
	data.title = "【%s】" % spec["name"]
	data.subtitle = "需求: %s | 产出: %s" % [spec["req"], spec["reward"]]
	data.icon_badge = "配方 %d" % r_num
	
	# 透视手牌匹配度
	var match_eval: Dictionary = _evaluate_recipe_hand_match(r_num, player_hand)
	var can_craft: bool = match_eval["can_craft"]
	
	if is_used:
		data.tag_text = "[已使用 (本局已封印)]"
		data.tag_color = Color(0.58, 0.64, 0.72) # 灰色 #94A3B8
		data.header_color = Color(0.58, 0.64, 0.72)
	elif can_craft:
		data.tag_text = "[可合成]"
		data.tag_color = Color(0.06, 0.73, 0.51) # 绿色 #10B981
		data.header_color = Color(0.06, 0.73, 0.51)
	else:
		data.tag_text = "[素材不足]"
		data.tag_color = Color(0.96, 0.62, 0.04) # 橙黄色 #F59E0B
		data.header_color = Color(0.96, 0.62, 0.04)
	
	# Section 1: 配方要求与产出
	var spec_bbcode: String = "• [b]材料需求[/b]: %s\n• [b]合成产出[/b]: %s\n• [b]规则说明[/b]: %s" % [
		spec["req"], spec["reward"], spec["rule_desc"]
	]
	data.add_section("💎 配方规约 (Recipe Specs)", spec_bbcode, Color(0.22, 0.74, 0.97))
	
	# Section 2: 当前手牌匹配度透视
	var match_bbcode: String = match_eval["summary"]
	data.add_section("🔍 当前手牌匹配度透视 (Hand Insight)", match_bbcode, data.header_color)
	
	# Section 3: 素材流向警示
	var flow_bbcode: String = "用于合成的素材卡牌将[b]立即被打入生命之河[/b]（触发河流波浪蓄水与抽 R 牌流转）！\n双色卡只能作为一种颜色参与匹配；万能长角神鹿 R 牌可通配任意数字或颜色。"
	data.add_section("⚠️ 法定消耗与河流归宿", flow_bbcode, Color(0.94, 0.27, 0.27))
	
	data.set_footer("* 官方母本溯源：第六章第 6.3 节 智能宝石工坊定本 *")
	return data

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
			summary = "你当前持有手牌 [b]%d[/b] 张。\n" % hand_size
			summary += "状态: [color=#10B981]满足任意 2 张条件，可直接选牌合成！[/color]" if can_craft else "[color=#EF4444]手牌不足 2 张，尚缺 %d 张。[/color]" % (2 - hand_size)
		2:
			can_craft = hand_size >= 3
			summary = "你当前持有手牌 [b]%d[/b] 张。\n" % hand_size
			summary += "状态: [color=#10B981]满足任意 3 张条件，可直接选牌合成！[/color]" if can_craft else "[color=#EF4444]手牌不足 3 张，尚缺 %d 张。[/color]" % (3 - hand_size)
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
			summary = "当前持有卡牌: %s\n" % _format_hand_desc(hand_cards)
			summary += "状态: [color=#10B981]已具备凑齐 3 张同色牌的能力，可合成！[/color]" if can_craft else "[color=#F59E0B]当前手牌无法凑齐 3 张同色卡牌。[/color]"
		4:
			# 3 不同色
			can_craft = hand_size >= 3 # 基础检测
			summary = "当前持有卡牌: %s\n" % _format_hand_desc(hand_cards)
			summary += "状态: [color=#10B981]手牌充裕，可挑选 3 张不同色卡牌合成！[/color]" if (hand_size >= 3) else "[color=#EF4444]手牌不足 3 张，无法合成。[/color]"
		5:
			# 1 或 9
			var has_1_or_9: bool = false
			var match_names: Array[String] = []
			for c in hand_cards:
				if c["wild"] or c["num"] == 1 or c["num"] == 9:
					has_1_or_9 = true
					match_names.append(c["label"])
			can_craft = has_1_or_9
			summary = "手牌中符合 1/9 条件: %s\n" % (", ".join(match_names) if not match_names.is_empty() else "无")
			summary += "状态: [color=#10B981]拥有符合条件的端点牌，可立即合成！[/color]" if can_craft else "[color=#EF4444]手牌中暂缺数字 1 或 9 的卡牌。[/color]"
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
			summary = "当前持有卡牌: %s\n" % _format_hand_desc(hand_cards)
			summary += "状态: [color=#10B981]已具备相同数字对子，可直接合成！[/color]" if can_craft else "[color=#F59E0B]尚无 2 张相同数字卡牌。[/color]"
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
			summary = "当前持有卡牌: %s\n" % _format_hand_desc(hand_cards)
			summary += "状态: [color=#10B981]已凑齐 3 张相同数字，可直接合成！[/color]" if can_craft else "[color=#F59E0B]尚无 3 张相同数字卡牌。[/color]"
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
			summary = "手牌匹配: 已拥有 [color=#FACC15]%s[/color]\n" % (", ".join(owned_list) if not owned_list.is_empty() else "无")
			if can_craft:
				summary += "状态: [color=#10B981][b]1・5・9 奇迹素材齐全，合成将立即斩获黄金星 4！[/b][/color]"
			else:
				summary += "状态: [color=#EF4444]缺少 %s，暂无法合成奇迹。[/color]" % ("、".join(missing))
	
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
	data.header_color = Color(0.01, 0.52, 0.78)
	data.icon_badge = "波浪槽 %d/5" % river_card_count
	
	# Section 1: 波浪槽蓄水规则
	var river_bbcode: String = "当前蓄水卡牌: [color=#38BDF8][b]%d / 5 张[/b][/color]\n" % river_card_count
	river_bbcode += "• [b]蓄水机制[/b]: 每当有卡牌被打入河流（包括行动 1 打入河流与行动 2 宝石工坊素材），波浪槽逐步蓄水。\n"
	river_bbcode += "• [b]河流泛滥奖赏[/b]: 当河流填满 5 张牌时，将[b]自动清空全部卡牌移入弃牌漩涡[/b]，并奖励当前玩家 1 张河流稀有神鹿牌（万能 R 牌）！"
	data.add_section("🌊 波浪槽蓄水情况 (Wave Reservoir)", river_bbcode, Color(0.22, 0.74, 0.97))
	
	# Section 2: 稀有长角神鹿牌堆
	var rare_bbcode: String = "剩余神鹿 R 牌: [color=#F59E0B][b]%d / 3 张[/b][/color]\n" % rare_remaining
	rare_bbcode += "• [b]神鹿特性[/b]: 长角神鹿卡牌为万能通配牌，可替代任意颜色与 1~9 任意数字，并在山脉（9 右侧）与洞穴（1 右侧）拥有极值破限免检权！"
	data.add_section("🦌 长角神鹿稀有牌堆 (Rare River Deck)", rare_bbcode, Color(0.96, 0.62, 0.04))
	
	# Section 3: 致命游戏结束牌警示
	var fatal_bbcode: String = "[color=#EF4444][b]⚠️ 极度致命警告[/b]:\n河流奖励堆由 3 张神鹿 R 牌和最底层的 1 张【游戏结束牌】构成！\n当 3 张神鹿牌被全部领光后，底层的游戏结束牌将彻底暴露。\n[b]此后任何导致再次从河流奖励堆抽牌的行为，将直接判定全队溃败、输掉整场游戏！[/b][/color]"
	data.add_section("💀 败北深渊警告 (Defeat Inevitability)", fatal_bbcode, Color(0.94, 0.27, 0.27))
	
	data.set_footer("* 官方母本溯源：第一章第 1.2 节、第六章第 6.4 节 *")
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
	data.icon_badge = "💖 %d" % current_hearts
	
	var cost_bbcode: String = "当前可用心心: [color=#EF4444][b]%d / %d 颗[/b][/color]\n" % [current_hearts, max_hearts]
	cost_bbcode += "• [b]消耗行动[/b]: 执行行动 3【向队友传牌 (Give Card)】必须消耗 1 颗心心。\n"
	cost_bbcode += "• [b]力竭警报[/b]: 当心心归零 (0 颗) 时，全队禁止执行传牌行动，团队卡牌调配通道将彻底中断！"
	data.add_section("💖 心心消耗与团队传牌", cost_bbcode, Color(0.94, 0.27, 0.27))
	
	var rec_bbcode: String = "• [b]途径 1[/b]: 中层行（洞穴）被累计清空 4 次触发第 4 回封印时，全队立即恢复所有已消耗的心心！\n"
	rec_bbcode += "• [b]途径 2[/b]: 打出 B-2 骷髅专属能力卡【亡者苏生】，立即恢复 1 个已消耗的心心代币。"
	data.add_section("🔄 心心恢复途径 (Heart Recovery)", rec_bbcode, Color(0.06, 0.73, 0.51))
	
	data.set_footer("* 官方母本溯源：第六章第 6.5 节 行动 3 传牌与心心恢复 *")
	return data

## 构建关卡黄金星星进度 Tips
static func build_star_tooltip_data(current_stars: int, target_stars: int, completed_routes: Array = []) -> TooltipData:
	var data: TooltipData = TooltipData.new()
	data.title = "【关卡黄金星星进度 (Stars Goal)】"
	data.subtitle = "关卡 A (自然之星) 决胜仲裁"
	data.tag_text = "%d / %d 星" % [current_stars, target_stars]
	data.tag_color = Color(0.96, 0.62, 0.04)
	data.header_color = Color(0.96, 0.62, 0.04)
	data.icon_badge = "★ %d/%d" % [current_stars, target_stars]
	
	var routes_bbcode: String = "当前战果: [color=#F59E0B][b]%d / %d 颗[/b][/color] (达到 %d 颗直接夺得大胜利！)\n\n" % [current_stars, target_stars, target_stars]
	var route_defs: Array[Dictionary] = [
		{"idx": 0, "name": "星 1: 复苏神殿前 3 位供奉", "desc": "神座 1~3 永恒者全部入驻并供奉宝石净化"},
		{"idx": 1, "name": "星 2: 复苏神殿中 3 位供奉", "desc": "神座 4~6 永恒者全部入驻并供奉宝石净化"},
		{"idx": 2, "name": "星 3: 全 9 位神明复苏", "desc": "复苏神殿 9 个神座全部被永恒者成功入驻"},
		{"idx": 3, "name": "星 4: 1・5・9 奇迹合成", "desc": "在宝石工坊使用配方 8 成功合成宝石"},
		{"idx": 4, "name": "星 5: 营地行第 4 回封印", "desc": "下层营地行累计打满清空 4 次触发石门封印"},
		{"idx": 5, "name": "星 6: 打出 3 张 A 组能力牌", "desc": "打出 3 张远古生灵专属能力卡进驻关卡板块"}
	]
	
	for r in route_defs:
		var is_done: bool = completed_routes.has(r["idx"])
		if is_done:
			routes_bbcode += "[color=#10B981]✓ [b]%s[/b]: %s [已达成][/color]\n" % [r["name"], r["desc"]]
		else:
			routes_bbcode += "[color=#94A3B8]○ %s: %s[/color]\n" % [r["name"], r["desc"]]
			
	data.add_section("🌟 全 6 大夺星途径透视", routes_bbcode, Color(0.96, 0.62, 0.04))
	data.set_footer("* 官方母本溯源：第九章第 9.1/9.2 节 黄金星星仲裁定本 *")
	return data

## 构建第 4 回封印专属奖励 Tips
static func build_tier4_reward_tooltip_data(row_index: int) -> TooltipData:
	var data: TooltipData = TooltipData.new()
	data.title = "【第 4 回封印专属奖励】"
	data.header_color = Color(0.96, 0.62, 0.04)
	
	match row_index:
		0: # FieldState.ROW_MOUNTAIN
			data.subtitle = "上层行 (山脉) 累计清空 4 次奖励"
			data.tag_text = "奖励: 营地场地卡"
			data.tag_color = Color(0.47, 0.21, 0.06)
			data.icon_badge = "营地卡"
			var r_bbcode: String = "• [b]专属奖励[/b]: 获得一张【营地】场地卡，将中层洞穴行（Row 1）替换为营地，彻底解除严格降序死局！\n"
			r_bbcode += "• [b]封印演出[/b]: 触发第 4 回奖励后，上层行落下玄武岩石门永久封锁，后续严禁再向该行打出卡牌。"
			data.add_section("📜 封印奖励规约", r_bbcode, Color(0.96, 0.62, 0.04))
		1: # FieldState.ROW_CAVE
			data.subtitle = "中层行 (洞穴) 累计清空 4 次奖励"
			data.tag_text = "奖励: 全满心心"
			data.tag_color = Color(0.94, 0.27, 0.27)
			data.icon_badge = "全满心心"
			var r_bbcode: String = "• [b]专属奖励[/b]: 触发【全满心心】效果，全队立即恢复所有已消耗的心心代币（满血复活），重新获得充足的传牌行动力！\n"
			r_bbcode += "• [b]封印演出[/b]: 触发第 4 回奖励后，中层行落下玄武岩石门永久封锁，后续严禁再向该行打出卡牌。"
			data.add_section("📜 封印奖励规约", r_bbcode, Color(0.94, 0.27, 0.27))
		2: # FieldState.ROW_CAMP
			data.subtitle = "下层行 (营地) 累计清空 4 次奖励"
			data.tag_text = "奖励: ★ 黄金星 5"
			data.tag_color = Color(0.96, 0.62, 0.04)
			data.icon_badge = "★ 星 5"
			var r_bbcode: String = "• [b]专属奖励[/b]: 全队直接斩获第 5 颗黄金星星 (★ 星 5)，大幅加速推进大胜利达成！\n"
			r_bbcode += "• [b]封印演出[/b]: 触发第 4 回奖励后，下层行落下玄武岩石门永久封锁，后续严禁再向该行打出卡牌。"
			data.add_section("📜 封印奖励规约", r_bbcode, Color(0.96, 0.62, 0.04))
		_:
			data.subtitle = "未知行封印奖励"
			data.tag_text = "未定义"
			data.add_section("提示", "未定义的行索引封印奖励。")
	
	data.set_footer("* 官方母本溯源：第六章第 6.2 节、第九章第 9.1 节 *")
	return data
