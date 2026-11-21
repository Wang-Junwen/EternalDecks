# 传递卡牌行动命令 (消耗心心将手牌转交给其他魔像席位，若有骷髅诅咒需额外弃牌入河)
class_name GiveCardCommand
extends GameCommand

var from_seat_id: int = -1
var to_seat_id: int = -1
var card_instance_id: int = 0
var extra_discard_card_id: int = -1

func _init(
	p_from_seat: int = -1,
	p_to_seat: int = -1,
	p_card_id: int = 0,
	p_extra_discard: int = -1
) -> void:
	super._init(ActionType.GIVE_CARD, p_from_seat)
	from_seat_id = p_from_seat
	to_seat_id = p_to_seat
	card_instance_id = p_card_id
	extra_discard_card_id = p_extra_discard
