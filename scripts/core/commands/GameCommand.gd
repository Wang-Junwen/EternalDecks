# 基础行动命令基类
class_name GameCommand
extends RefCounted

enum ActionType {
	PLAY_CARD,
	CRAFT_JEWEL,
	GIVE_CARD
}

var action_type: ActionType
var seat_id: int = -1

func _init(p_type: ActionType = ActionType.PLAY_CARD, p_seat: int = -1) -> void:
	action_type = p_type
	seat_id = p_seat
