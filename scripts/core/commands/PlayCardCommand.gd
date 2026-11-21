# 打出卡牌行动命令 (可打入场域插槽或打入生命之河)
class_name PlayCardCommand
extends GameCommand

enum DestinationType {
	FIELD,
	RIVER
}

var destination: DestinationType = DestinationType.FIELD
var card_instance_id: int = 0
var field_row: int = -1
var field_slot: int = -1

func _init(
	p_seat: int = -1,
	p_card_id: int = 0,
	p_dest: DestinationType = DestinationType.FIELD,
	p_row: int = -1,
	p_slot: int = -1
) -> void:
	super._init(ActionType.PLAY_CARD, p_seat)
	card_instance_id = p_card_id
	destination = p_dest
	field_row = p_row
	field_slot = p_slot
