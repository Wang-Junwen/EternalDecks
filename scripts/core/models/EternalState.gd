# 永恒者与对应诅咒模型 (继承 RefCounted，管理唤醒、诅咒与专属牌库)
class_name EternalState
extends RefCounted

enum Status {
	SLEEPING,  # 沉睡中：诅咒未激活，专属牌库封存
	AWAKENED,  # 已唤醒：诅咒生效中，获得星星与专属牌
	PURIFIED   # 已净化：使用宝石供奉安抚，诅咒失效
}

var eternal_id: StringName = &""
var eternal_name: String = ""
var row_index: int = 0
var status: Status = Status.SLEEPING

var curse_id: StringName = &""
var curse_name: String = ""
var curse_description: String = ""

# 8 张专属卡牌的 instance_id 列表
var exclusive_deck: Array[int] = []

var reward_stars: int = 1
var appease_cost_jewels: int = 1

func _init(p_id: StringName = &"", p_name: String = "", p_row: int = 0) -> void:
	eternal_id = p_id
	eternal_name = p_name
	row_index = p_row
	status = Status.SLEEPING
	exclusive_deck = []

# 诅咒是否处于激活生效状态
func is_curse_active() -> bool:
	return status == Status.AWAKENED

# 唤醒永恒者 (激活诅咒)
func awaken() -> void:
	if status == Status.SLEEPING:
		status = Status.AWAKENED

# 净化/安抚诅咒
func purify() -> void:
	if status == Status.AWAKENED:
		status = Status.PURIFIED

# 序列化
func serialize() -> Dictionary:
	return {
		"eternal_id": String(eternal_id),
		"eternal_name": eternal_name,
		"row_index": row_index,
		"status": int(status),
		"curse_id": String(curse_id),
		"curse_name": curse_name,
		"curse_description": curse_description,
		"exclusive_deck": exclusive_deck.duplicate(),
		"reward_stars": reward_stars,
		"appease_cost_jewels": appease_cost_jewels
	}

# 反序列化
func deserialize(data: Dictionary) -> void:
	eternal_id = StringName(data.get("eternal_id", ""))
	eternal_name = data.get("eternal_name", "")
	row_index = data.get("row_index", 0)
	status = data.get("status", Status.SLEEPING) as Status
	curse_id = StringName(data.get("curse_id", ""))
	curse_name = data.get("curse_name", "")
	curse_description = data.get("curse_description", "")
	reward_stars = data.get("reward_stars", 1)
	appease_cost_jewels = data.get("appease_cost_jewels", 1)
	exclusive_deck.clear()
	for id in data.get("exclusive_deck", []):
		exclusive_deck.append(int(id))
