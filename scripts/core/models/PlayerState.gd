# 魔像席位状态模型 (继承 RefCounted，持有席位独立卡牌容器与沟通圆片)
class_name PlayerState
extends RefCounted

var seat_id: int = 0                    # 席位编号 (0: Golem A, 1: Golem B, 2: Golem C)
var seat_name: String = ""              # 席位显示名称
var hand_size_limit: int = 3            # 当前席位手牌上限 (魔像 A 为 3, 魔像 B/C 为 2, 多人模式为 3)
var insight_tokens: int = 2             # 沟通圆片数量 (官方单人模式每台魔像专属 2 枚免费抽牌)
var draw_pile: Array[int] = []          # 牌库中的卡牌 instance_id 列表
var hand: Array[int] = []               # 手牌中的卡牌 instance_id 列表 (强类型 Array[int])
var hand_cards: Array:                  # 规范手牌转换与兼容门面属性
	get:
		return hand
	set(v):
		hand.clear()
		if v is Array:
			for item in v:
				hand.append(int(item))

# 规范赋值手牌方法 (支持普通 Array 与类型化 Array[int] 的安全注入)
func set_hand_cards(cards: Array) -> void:
	hand.clear()
	for item in cards:
		hand.append(int(item))
var discard_pile: Array[int] = []       # 弃牌区中的卡牌 instance_id 列表

func _init(p_seat_id: int = 0, p_name: String = "", p_hand_limit: int = 3, p_tokens: int = 2) -> void:
	seat_id = p_seat_id
	seat_name = p_name
	hand_size_limit = p_hand_limit
	insight_tokens = p_tokens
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

# 是否可以使用沟通圆片 (圆片 > 0 且牌库有牌)
func can_use_insight() -> bool:
	return insight_tokens > 0 and not draw_pile.is_empty()

# 消耗一枚沟通圆片
func use_insight() -> bool:
	if not can_use_insight():
		return false
	insight_tokens -= 1
	return true

# 序列化
func serialize() -> Dictionary:
	return {
		"seat_id": seat_id,
		"seat_name": seat_name,
		"hand_size_limit": hand_size_limit,
		"insight_tokens": insight_tokens,
		"draw_pile": draw_pile.duplicate(),
		"hand": hand.duplicate(),
		"hand_cards": hand.duplicate(),
		"discard_pile": discard_pile.duplicate()
	}

# 反序列化
func deserialize(data: Dictionary) -> void:
	seat_id = data.get("seat_id", 0)
	seat_name = data.get("seat_name", "")
	hand_size_limit = data.get("hand_size_limit", 3)
	insight_tokens = data.get("insight_tokens", 2)
	draw_pile.clear()
	for id in data.get("draw_pile", []):
		draw_pile.append(int(id))
	hand.clear()
	var hand_data: Array = data.get("hand", data.get("hand_cards", []))
	for id in hand_data:
		hand.append(int(id))
	discard_pile.clear()
	for id in data.get("discard_pile", []):
		discard_pile.append(int(id))
