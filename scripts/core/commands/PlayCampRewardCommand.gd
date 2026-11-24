# 放置营地奖励卡命令 (继承 GameCommand，严格遵循官方说明书第 13 页第 4 回奖励)
class_name PlayCampRewardCommand
extends GameCommand

var target_row: int = -1

func _init(p_seat_id: int = -1, p_target_row: int = -1) -> void:
	super._init(ActionType.PLAY_CAMP_REWARD, p_seat_id)
	target_row = p_target_row
