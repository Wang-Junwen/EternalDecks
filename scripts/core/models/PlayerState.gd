# 魔像席位状态模型 (继承 RefCounted，持有席位独立卡牌容器)
class_name PlayerState
extends RefCounted

var seat_id: int = 0                    # 席位编号 (0: Golem A, 1: Golem B, 2: Golem C)
var seat_name: String = ""              # 席位显示名称
var draw_pile: Array[int] = []          # 牌库中的卡牌 instance_id 列表 (顶部为 index 0 或 依抽取逻辑)
var hand: Array[int] = []               # 手牌中的卡牌 instance_id 列表
var discard_pile: Array[int] = []       # 弃牌区中的卡牌 instance_id 列表

func _init(p_seat_id: int = 0, p_name: String = "") -> void:
	seat_id = p_seat_id
	seat_name = p_name
	draw_pile = []
	hand = []
	discard_pile = []

# 获取手牌数量
func get_hand_size() -> int:
	return hand.size()

# 获取牌库剩余数量
func get_deck_size() -> int:
	return draw_pile.size()

# 获取弃牌区数量
func get_discard_size() -> int:
	return discard_pile.size()

# 检查特定卡牌是否在手牌中
func has_card_in_hand(instance_id: int) -> bool:
	return hand.has(instance_id)

# 序列化
func serialize() -> Dictionary:
	return {
		"seat_id": seat_id,
		"seat_name": seat_name,
		"draw_pile": draw_pile.duplicate(),
		"hand": hand.duplicate(),
		"discard_pile": discard_pile.duplicate()
	}

# 反序列化
func deserialize(data: Dictionary) -> void:
	seat_id = data.get("seat_id", 0)
	seat_name = data.get("seat_name", "")
	draw_pile.clear()
	for id in data.get("draw_pile", []):
		draw_pile.append(int(id))
	hand.clear()
	for id in data.get("hand", []):
		hand.append(int(id))
	discard_pile.clear()
	for id in data.get("discard_pile", []):
		discard_pile.append(int(id))
