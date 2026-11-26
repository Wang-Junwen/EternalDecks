# 多人模式幽灵结束公开讨论专职行动命令 (B-1 幽灵·摄魂洞察)
class_name EndGhostDiscussionCommand
extends GameCommand

func _init(p_seat_id: int = -1) -> void:
	super._init(ActionType.END_GHOST_DISCUSSION, p_seat_id)
