# 传递卡牌专职解析器 (继承 RefCounted，处理心心消耗、手牌转移与骷髅诅咒弃牌)
class_name GiveResolver
extends RefCounted

# 执行传牌行动
static func resolve(
	state: GameState,
	cmd: GiveCardCommand,
	event_queue: EventQueue
) -> bool:
	if cmd == null:
		return false

	# 1. 消耗 1 颗心心 (available -> spent)
	var heart_spent: bool = state.resources.spend_heart(1)
	if not heart_spent:
		return false

	# 2. 目标卡牌转移至目标席位手牌中
	var move_ok: bool = CardZones.move_card(
		state,
		cmd.card_instance_id,
		CardInstance.Zone.PLAYER_HAND,
		{"seat_id": cmd.to_seat_id}
	)
	if not move_ok:
		return false

	# 3. 若存在骷髅诅咒额外弃牌，将其移入生命之河
	if cmd.extra_discard_card_id != -1:
		var discard_ok: bool = CardZones.move_card(
			state,
			cmd.extra_discard_card_id,
			CardInstance.Zone.RIVER
		)
		if not discard_ok:
			return false

		if event_queue:
			event_queue.push_river_bonus_check(cmd.from_seat_id)

	return true
