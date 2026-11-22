# 打出卡牌行动命令 (可打入场域插槽、生命之河或右上角关卡板块区)
class_name PlayCardCommand
extends GameCommand

enum DestinationType {
	FIELD,       # 打入场域插槽
	RIVER,       # 打入生命之河
	STAGE_ZONE   # 打入右上角关卡板块区 (A 组能力牌激活星 6)
}

var destination: DestinationType = DestinationType.FIELD
var card_instance_id: int = 0
var field_row: int = -1
var field_slot: int = -1
var chosen_eternal_id: StringName = &""
var is_rotated: bool = false

func _init(
	p_seat: int = -1,
	p_card_id: int = 0,
	p_dest: DestinationType = DestinationType.FIELD,
	p_row: int = -1,
	p_slot: int = -1,
	p_chosen_eternal: StringName = &"",
	p_is_rotated: bool = false
) -> void:
	super._init(ActionType.PLAY_CARD, p_seat)
	card_instance_id = p_card_id
	destination = p_dest
	field_row = p_row
	field_slot = p_slot
	chosen_eternal_id = p_chosen_eternal
	is_rotated = p_is_rotated
