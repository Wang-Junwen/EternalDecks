# 打出卡牌专职解析器 (继承 RefCounted，处理打入场域插槽或打入河流)
class_name PlayResolver
extends RefCounted

# 执行打牌行动
static func resolve(
	state: GameState,
	cmd: PlayCardCommand,
	event_queue: EventQueue
) -> bool:
	if cmd == null:
		return false

	if cmd.destination == PlayCardCommand.DestinationType.FIELD:
		# 1. 移动至场域对应插槽
		var ok: bool = CardZones.move_card(
			state,
			cmd.card_instance_id,
			CardInstance.Zone.FIELD,
			{"row": cmd.field_row, "slot": cmd.field_slot}
		)
		if not ok:
			return false

		# 2. 若放置于 Slot 3 (末槽)，该行填满，派发行完成事件
		if cmd.field_slot == FieldState.SLOTS_PER_ROW - 1:
			if event_queue:
				event_queue.push_row_completed(cmd.field_row, cmd.seat_id)

		return true

	elif cmd.destination == PlayCardCommand.DestinationType.RIVER:
		# 1. 移动至河流区
		var ok: bool = CardZones.move_card(
			state,
			cmd.card_instance_id,
			CardInstance.Zone.RIVER
		)
		if not ok:
			return false

		# 2. 派发河流容量检查事件 (判断是否达到 6 张触发 River Bonus)
		if event_queue:
			event_queue.push_river_bonus_check(cmd.seat_id)

		return true

	return false
