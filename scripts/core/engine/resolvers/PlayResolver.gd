# 打出卡牌专职解析器 (继承 RefCounted，处理打入场域、生命之河或关卡板块区)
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

	match cmd.destination:
		PlayCardCommand.DestinationType.FIELD:
			# 1. 移动至场域对应插槽
			var ok: bool = CardZones.move_card(
				state,
				cmd.card_instance_id,
				CardInstance.Zone.FIELD,
				{"row": cmd.field_row, "slot": cmd.field_slot}
			)
			if not ok:
				return false

			# 2. 若放置于当前行末槽 (紧邻永恒者左侧或第4回冲刺末槽)，触发官方清空与复苏流程
			if state.field.is_row_trigger_slot(cmd.field_row, cmd.field_slot):
				# 清空该行卡牌并移入弃牌旋涡 (Vortex)
				var cleared_cards: Array[int] = state.field.complete_and_clear_row(cmd.field_row)
				CardZones.move_cards(state, cleared_cards, CardInstance.Zone.VORTEX)

				# 派发行完成事件 (处理永恒者复苏、牌库洗入、第 4 回封门时序)
				if event_queue:
					event_queue.push_row_completed(cmd.field_row, cmd.seat_id)

			return true

		PlayCardCommand.DestinationType.RIVER:
			# 1. 移动至河流区
			var ok: bool = CardZones.move_card(
				state,
				cmd.card_instance_id,
				CardInstance.Zone.RIVER
			)
			if not ok:
				return false

			# 2. 派发河流容量检查事件 (检测满 5 张触发抽 R 牌并清空)
			if event_queue:
				event_queue.push_river_check(cmd.seat_id)

			return true

		PlayCardCommand.DestinationType.STAGE_ZONE:
			# 1. 移动至关卡板块区
			var ok: bool = CardZones.move_card(
				state,
				cmd.card_instance_id,
				CardInstance.Zone.STAGE_ZONE
			)
			if not ok:
				return false

			# 2. 派发关卡 A 能力卡集结检测事件
			if event_queue:
				event_queue.push_stage_ability_check(cmd.seat_id)

			return true

	return false
