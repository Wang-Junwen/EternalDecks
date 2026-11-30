# 打出卡牌专职解析器 (继承 RefCounted，处理打入场域、生命之河或关卡板块区)
class_name PlayResolver
extends RefCounted

const AbilityResolver = preload("res://scripts/core/engine/resolvers/AbilityResolver.gd")
const CardFactory = preload("res://scripts/core/models/CardFactory.gd")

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
			var placed_card: CardInstance = state.get_card(cmd.card_instance_id)
			# 若打出的是米诺陶专属能力卡，执行官方场地卡牌置换
			if placed_card and placed_card.definition and placed_card.definition.ability_id == &"ABILITY_MINOTAUR":
				return AbilityResolver.resolve_minotaur_swap(state, cmd, event_queue)

			# 1. 移动至场域对应插槽
			var ok: bool = CardZones.move_card(
				state,
				cmd.card_instance_id,
				CardInstance.Zone.FIELD,
				ZoneMoveArgs.for_field(cmd.field_row, cmd.field_slot)
			)
			if not ok:
				return false

			# 同步记录卡牌旋转状态 (BUG-014)
			if placed_card:
				placed_card.is_rotated = cmd.is_rotated

			# 2. 若放置于当前行末槽 (紧邻永恒者左侧或第4回冲刺末槽)，触发官方清空与复苏流程
			if state.field.is_row_trigger_slot(cmd.field_row, cmd.field_slot):
				var row_idx: int = cmd.field_row
				var stack: Array = state.row_eternal_stacks[row_idx] if (row_idx >= 0 and row_idx < 3) else []

				if not stack.is_empty():
					# 尚有未复苏神明：提取当前候选神明列表
					var candidates: Array[StringName] = []
					for sid in stack:
						candidates.append(sid)

					if cmd.chosen_eternal_id != &"" and candidates.has(cmd.chosen_eternal_id):
						# 玩家提交打牌命令时已直接明确指定复苏神明，执行清行与官方复苏流程 (BUG-008)
						ActionResolver.perform_eternal_revival(state, row_idx, cmd.chosen_eternal_id, cmd.seat_id, null, event_queue)
					else:
						# 挂起状态机，等待玩家自由点选决策！(BUG-008: 严禁在玩家决策前提前清行或扩展卡槽)
						state.phase = GameState.Phase.AWAITING_REVIVAL_CHOICE
						state.pending_revival_row = row_idx
						state.pending_revival_candidates = candidates
						state.pending_revival_seat = cmd.seat_id
						if event_queue:
							event_queue.push_revival_choice_requested(row_idx, candidates)
				else:
					# 该行 3 位永恒者已全部复苏完毕，进入第 4 回封门时序 (BUG-018: 物理留存，不移入漩涡)
					state.field.complete_and_seal_row(cmd.field_row)
					if event_queue:
						event_queue.push_row_completed(row_idx, cmd.seat_id)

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

		PlayCardCommand.DestinationType.VORTEX:
			# 打入弃牌区 (漩涡) 并结算能力卡专属效果
			return AbilityResolver.resolve_ability(state, cmd, event_queue)

	return false
