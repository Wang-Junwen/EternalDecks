# 木乃伊逐张选库抽牌专职行动命令 (C-4 木乃伊·法老亡魂引渡)
class_name MummyDrawStepCommand
extends GameCommand

## 要从中抽牌的目标玩家/魔像席位 ID（允许等于 seat_id 自身）
var target_seat_id: int = -1

func _init(p_seat_id: int = -1, p_target_seat_id: int = -1) -> void:
	super._init(ActionType.MUMMY_DRAW_STEP, p_seat_id)
	target_seat_id = p_target_seat_id
