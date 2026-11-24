# 永恒者与官方诅咒数据模型 (继承 RefCounted，管理复苏神殿神座、诅咒条款与专属牌库)
class_name EternalState
extends RefCounted

enum Status {
	UNREVIVED,  # 未复苏：沉睡在行末牌叠中，诅咒未激活
	REVIVED,    # 已复苏：入驻顶部复苏神殿，常驻 ▲ 诅咒生效中
	PURIFIED,   # 已净化：被工坊供奉宝石覆盖，诅咒解除生效
	SLEEPING,   # 兼容旧代码别名
	AWAKENED    # 兼容旧代码别名
}

var eternal_id: StringName = &""
var id: StringName:
	get:
		return eternal_id
	set(v):
		eternal_id = StringName(v)
var eternal_name: String = ""
var code: String = ""                   # 阵营代码 (如 "A-1", "B-2")
var title: String = ""                  # 神圣尊号 (如 "烈焰涅槃之神")
var en_name: String = ""                # 英文名称 (如 "Phoenix")
var group: StringName = &""             # 组别: &"A", &"B", &"C"
var row_index: int = 0
var theme_color: Color = Color.WHITE    # 阵营统一基准主题色
var curse_icon: String = ""             # 诅咒简标 (如 "[ 1 ❌ ]")
var revival_reward: String = ""         # 复苏达成奖励说明 (如 "★ 1 星")
var status: Status = Status.UNREVIVED
var shrine_slot: int = -1               # 入驻复苏神殿的神座索引 (0~8 对应 Slot 1~9)，未入驻为 -1

# 官方诅咒详细条款 (`▲` 场地区域生效)
var _curse_name: String = ""
var curse_name: String:
	get:
		if _curse_name != "":
			return _curse_name
		if eternal_name != "":
			return eternal_name + " 之诅"
		if eternal_id != &"":
			return String(eternal_id) + " 之诅"
		return "未知诅咒"
	set(v):
		_curse_name = v

var curse: String:
	get:
		return curse_name
	set(v):
		curse_name = v

var curse_id: StringName = &""           # 兼容字段
var _forbidden_numbers: Array[int] = []
var forbidden_numbers: Array:
	get:
		return _forbidden_numbers
	set(v):
		_forbidden_numbers.clear()
		if v is Array:
			for item in v:
				_forbidden_numbers.append(int(item))

var _forbidden_colors: Array[CardDefinition.CardColor] = []
var forbidden_colors: Array:
	get:
		return _forbidden_colors
	set(v):
		_forbidden_colors.clear()
		if v is Array:
			for item in v:
				if item is int:
					_forbidden_colors.append(item as CardDefinition.CardColor)
				elif item is String or item is StringName:
					match str(item).to_lower():
						"red": _forbidden_colors.append(CardDefinition.CardColor.RED)
						"blue": _forbidden_colors.append(CardDefinition.CardColor.BLUE)
						"green": _forbidden_colors.append(CardDefinition.CardColor.GREEN)
						"yellow": _forbidden_colors.append(CardDefinition.CardColor.YELLOW)
						"purple": _forbidden_colors.append(CardDefinition.CardColor.PURPLE)
var forbid_rare_cards: bool = false     # 是否禁止打出稀有卡牌 (女巫诅咒)
var forbid_red_green_dual: bool = false # 是否禁止打出红绿双色卡 (美杜莎/克拉肯诅咒)
var forbid_blue_yellow_dual: bool = false # 是否禁止打出蓝黄双色卡 (米诺陶诅咒)
var curse_description: String = ""

# 8 张专属卡牌的 instance_id 列表
var exclusive_deck: Array[int] = []

func _init(p_id: StringName = &"", p_name: String = "", p_group_or_row = &"", p_row: int = 0) -> void:
	eternal_id = p_id
	eternal_name = p_name
	if p_group_or_row is int:
		group = &""
		row_index = p_group_or_row
	else:
		group = StringName(p_group_or_row)
		row_index = p_row
	status = Status.UNREVIVED
	shrine_slot = -1
	_curse_name = p_name + " 之诅" if p_name != "" else ""
	forbidden_numbers = []
	forbidden_colors = []
	forbid_rare_cards = false
	forbid_red_green_dual = false
	forbid_blue_yellow_dual = false
	exclusive_deck = []
	sync_from_database()

## 从权威元数据库同步补齐元数据
func sync_from_database() -> void:
	if eternal_id == &"":
		return
	var meta: Dictionary = EternalDatabase.get_eternal(eternal_id)
	if meta.is_empty():
		return
	if code == "":
		code = meta.get("code", "")
	if title == "":
		title = meta.get("title", "")
	if en_name == "":
		en_name = meta.get("en_name", "")
	if eternal_name == "":
		eternal_name = meta.get("name", "")
	if group == &"":
		group = meta.get("group", &"")
	theme_color = meta.get("theme_color", Color.WHITE)
	if curse_icon == "":
		curse_icon = meta.get("curse_icon", "")
	if revival_reward == "":
		revival_reward = meta.get("revival_reward", "")
	if curse_description == "":
		curse_description = meta.get("curse_description", "")

# 诅咒是否处于激活生效状态 (已入驻神殿且未被宝石供奉)
func is_curse_active() -> bool:
	return status == Status.REVIVED or status == Status.AWAKENED

# 复苏永恒者并入驻神殿指定神座
func revive_into_shrine(slot: int) -> void:
	status = Status.REVIVED
	shrine_slot = slot

# 兼容旧接口
func awaken() -> void:
	revive_into_shrine(0)

# 供奉宝石净化解咒
func purify() -> void:
	if status == Status.REVIVED or status == Status.AWAKENED:
		status = Status.PURIFIED

# 序列化
func serialize() -> Dictionary:
	var nums: Array = []
	for n in forbidden_numbers:
		nums.append(int(n))

	var cols: Array = []
	for c in forbidden_colors:
		cols.append(int(c))

	return {
		"eternal_id": String(eternal_id),
		"code": code,
		"title": title,
		"en_name": en_name,
		"eternal_name": eternal_name,
		"curse_name": curse_name,
		"curse": curse_name,
		"curse_id": String(curse_id),
		"curse_icon": curse_icon,
		"revival_reward": revival_reward,
		"group": String(group),
		"row_index": row_index,
		"status": int(status),
		"shrine_slot": shrine_slot,
		"forbidden_numbers": nums,
		"forbidden_colors": cols,
		"forbid_rare_cards": forbid_rare_cards,
		"forbid_red_green_dual": forbid_red_green_dual,
		"forbid_blue_yellow_dual": forbid_blue_yellow_dual,
		"curse_description": curse_description,
		"exclusive_deck": exclusive_deck.duplicate()
	}

# 反序列化
func deserialize(data: Dictionary) -> void:
	eternal_id = StringName(data.get("eternal_id", ""))
	code = data.get("code", "")
	title = data.get("title", "")
	en_name = data.get("en_name", "")
	eternal_name = data.get("eternal_name", "")
	curse_name = data.get("curse_name", data.get("curse", eternal_name + " 之诅"))
	curse_id = StringName(data.get("curse_id", ""))
	curse_icon = data.get("curse_icon", "")
	revival_reward = data.get("revival_reward", "")
	group = StringName(data.get("group", ""))
	row_index = data.get("row_index", 0)
	status = data.get("status", Status.UNREVIVED) as Status
	shrine_slot = data.get("shrine_slot", -1)
	curse_description = data.get("curse_description", "")
	forbid_rare_cards = data.get("forbid_rare_cards", false)
	forbid_red_green_dual = data.get("forbid_red_green_dual", false)
	forbid_blue_yellow_dual = data.get("forbid_blue_yellow_dual", false)

	forbidden_numbers.clear()
	for n in data.get("forbidden_numbers", []):
		forbidden_numbers.append(int(n))

	forbidden_colors.clear()
	for c in data.get("forbidden_colors", []):
		forbidden_colors.append(int(c) as CardDefinition.CardColor)

	exclusive_deck.clear()
	for id in data.get("exclusive_deck", []):
		exclusive_deck.append(int(id))
	
	sync_from_database()
