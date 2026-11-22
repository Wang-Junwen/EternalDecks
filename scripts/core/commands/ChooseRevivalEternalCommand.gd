# 玩家自由选择复苏永恒者命令 (继承 GameCommand，严格遵循官方说明书第 11.jpg 规则)
class_name ChooseRevivalEternalCommand
extends GameCommand

var row_index: int = -1
var chosen_et_id: StringName = &""

func _init(
	p_row: int = -1,
	p_chosen_id: StringName = &"",
	p_seat: int = -1
) -> void:
	super._init(ActionType.CHOOSE_REVIVAL_ETERNAL, p_seat)
	row_index = p_row
	chosen_et_id = p_chosen_id
