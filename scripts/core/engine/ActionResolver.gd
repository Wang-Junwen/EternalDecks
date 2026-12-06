# 动作总调度与级联事件消费处理器 (继承 RefCounted，事务包裹、消费 EventQueue)
class_name ActionResolver
extends RefCounted

# 调度执行命令并处理所有级联连锁反应
static func execute_command_transactional(
	state: GameState,
	cmd: GameCommand,
	events_hub: GameEvents = null,
	defer_defeat_signal: bool = false
) -> ValidationResult:
	# 1. 前置静态规则校验
	var val_res: ValidationResult = RuleEngine.validate_command(state, cmd)
	if not val_res.is_valid:
		return val_res

	# 2. 开启原子事务深度快照
	var tx: ActionTransaction = ActionTransaction.new()
	tx.begin(state)

	var event_queue: EventQueue = EventQueue.new()
	var resolve_ok: bool = false

	# 3. 路由至专职解析器
	if cmd is PlayCardCommand:
		resolve_ok = PlayResolver.resolve(state, cmd as PlayCardCommand, event_queue)
	elif cmd is CraftJewelCommand:
		resolve_ok = JewelResolver.resolve(state, cmd as CraftJewelCommand, event_queue)
	elif cmd is GiveCardCommand:
		resolve_ok = GiveResolver.resolve(state, cmd as GiveCardCommand, event_queue)
	elif cmd is UseInsightCommand:
		resolve_ok = InsightResolver.resolve(state, cmd as UseInsightCommand, event_queue)
	elif cmd is ChooseRevivalEternalCommand:
		resolve_ok = _resolve_choose_revival(state, cmd as ChooseRevivalEternalCommand, events_hub, event_queue)
	elif cmd is PlayCampRewardCommand:
		resolve_ok = _resolve_play_camp_reward(state, cmd as PlayCampRewardCommand, events_hub, event_queue)
	elif cmd is MummyDrawStepCommand:
		resolve_ok = _resolve_mummy_draw_step(state, cmd as MummyDrawStepCommand, event_queue)
	elif cmd is EndGhostDiscussionCommand:
		resolve_ok = _resolve_end_ghost_discussion(state, cmd as EndGhostDiscussionCommand)

	if not resolve_ok:
		tx.rollback()
		return ValidationResult.failure(&"ERR_RESOLVE_FAILED", "命令执行发生内部异常，状态已完整回滚")

	# 4. 消费级联事件队列 (行满清空复苏、河流满 5 张抽 R 牌、全 6 颗星判定)
	var cascade_ok: bool = _process_cascade_events(state, event_queue, events_hub, defer_defeat_signal)
	if not cascade_ok:
		tx.rollback()
		return ValidationResult.failure(&"ERR_CASCADE_FAILED", "级联事件结算异常，状态已完整回滚")

	# 5. 校验状态不变量
	var inv_check: Dictionary = state.verify_state_invariants()
	if not inv_check.get("is_valid", false):
		tx.rollback()
		return ValidationResult.failure(&"ERR_INVARIANT_VIOLATION", "状态不变量破坏，卡牌容器异常: %s" % str(inv_check))

	# 6. 实时裁定 6 颗黄金星星与大胜利
	ObjectiveTracker.evaluate_stars(state, events_hub)

	# 7. 提交事务
	tx.commit()
	return ValidationResult.success()

# 处理级联队列中的所有事件
static func _process_cascade_events(
	state: GameState,
	event_queue: EventQueue,
	events_hub: GameEvents,
	defer_defeat_signal: bool = false
) -> bool:
	var max_iterations: int = 100
	var iteration: int = 0

	while event_queue.has_events():
		iteration += 1
		if iteration > max_iterations:
			push_error("ActionResolver: 级联事件队列超出最大处理步数，终止以防死循环")
			return false

		var event: EventQueue.CascadeEvent = event_queue.pop_event()
		if event == null:
			continue

		match event.event_type:
			EventQueue.EventType.ROW_COMPLETED:
				var row: int = event.params.get("row_index", -1)
				var seat_id: int = event.params.get("seat_id", -1)
				_handle_row_completed(state, row, seat_id, events_hub)

			EventQueue.EventType.REVIVAL_CHOICE_REQUESTED:
				var row: int = event.params.get("row_index", -1)
				var candidates: Array[StringName] = event.params.get("candidate_ids", [])
				if events_hub:
					events_hub.eternal_revival_choice_requested.emit(row, candidates)

			EventQueue.EventType.RIVER_CHECK:
				var seat_id: int = event.params.get("seat_id", -1)
				_handle_river_check(state, seat_id, events_hub, defer_defeat_signal)

			EventQueue.EventType.STAGE_ABILITY_CHECK:
				ObjectiveTracker.evaluate_stars(state, events_hub)

			EventQueue.EventType.RECIPE_8_ACHIEVED:
				ObjectiveTracker.award_star_4(state, events_hub)

			EventQueue.EventType.CURSE_APPEASED:
				var eternal_id: StringName = event.params.get("eternal_id", &"")
				if events_hub:
					events_hub.eternal_curse_appeased.emit(eternal_id)
				ObjectiveTracker.evaluate_stars(state, events_hub)

			EventQueue.EventType.TERRAIN_CHANGED:
				var row: int = event.params.get("row_index", -1)
				var new_t: StringName = event.params.get("new_terrain", &"")
				var old_t: StringName = event.params.get("old_terrain", &"")
				var remaining: int = event.params.get("remaining_count", 0)
				if events_hub:
					events_hub.terrain_changed.emit(row, new_t, old_t, remaining)

			EventQueue.EventType.CAMP_REWARD_TRIGGERED:
				var seat: int = event.params.get("seat_id", -1)
				var camp_id: int = event.params.get("camp_card_id", -1)
				if events_hub:
					events_hub.camp_reward_triggered.emit(seat, camp_id)

			EventQueue.EventType.RESOURCES_CHANGED:
				if events_hub and state.resources != null:
					events_hub.resources_changed.emit(
						state.resources.available_hearts,
						state.resources.spent_hearts,
						state.resources.jewel_count,
						state.resources.star_count
					)

			EventQueue.EventType.MUMMY_DRAW_STARTED:
				var m_seat: int = int(event.params.get("seat_id", -1))
				var total_draws: int = int(event.params.get("total_draws", 0))
				if events_hub:
					events_hub.mummy_draw_started.emit(m_seat, total_draws)

			EventQueue.EventType.MUMMY_CARD_DRAWN:
				var d_seat: int = int(event.params.get("seat_id", -1))
				var t_seat: int = int(event.params.get("target_seat_id", -1))
				var c_id: int = int(event.params.get("card_instance_id", -1))
				var rem: int = int(event.params.get("remaining_draws", 0))
				if events_hub:
					events_hub.mummy_card_drawn.emit(d_seat, t_seat, c_id, rem)

			EventQueue.EventType.GHOST_HANDS_REVEALED:
				var g_seat: int = int(event.params.get("seat_id", -1))
				if events_hub:
					events_hub.ghost_hands_revealed.emit(g_seat)

			EventQueue.EventType.GHOST_SOLO_DRAW_RESOLVED:
				var gs_seat: int = int(event.params.get("seat_id", -1))
				var drawn_map: Dictionary = event.params.get("drawn_by_seat", {})
				if events_hub:
					events_hub.ghost_solo_draw_resolved.emit(gs_seat, drawn_map)

		# 胜利判定优先
		if state.is_victory:
			break

	return true

# 官方原子复苏永恒者：神明入驻神座、专属 8 张卡牌垫入牌库底（严禁混洗！）、剩余神明向右靠齐、可用卡槽容量 +1、动态地形轮换
static func perform_eternal_revival(
	state: GameState,
	row_index: int,
	chosen_et_id: StringName,
	triggering_seat: int,
	events_hub: GameEvents = null,
	event_queue: EventQueue = null
) -> bool:
	if row_index < 0 or row_index >= 3:
		return false

	var stack: Array = state.row_eternal_stacks[row_index]
	if not stack.has(chosen_et_id):
		return false

	# 0. 官方母本清行：清空该行所有卡牌移入弃牌旋涡 (Vortex)，圈数 +1 (BUG-008: 决策完成时正式清行)
	var cleared_cards: Array[int] = state.field.complete_and_clear_row(row_index)
	CardZones.move_cards(state, cleared_cards, CardInstance.Zone.VORTEX)

	# 1. 从待复苏队列中移除被选中的永恒者 (剩余永恒者保持顺序并在物理上整体向右靠齐)
	stack.erase(chosen_et_id)

	# 2. 永恒者入驻神殿神座
	var et: EternalState = state.get_eternal(chosen_et_id)
	if et:
		var shrine_slot: int = state.revival_shrine.size()
		state.revival_shrine.append(chosen_et_id)
		et.revive_into_shrine(shrine_slot)

		if events_hub:
			events_hub.eternal_awakened.emit(chosen_et_id, row_index)
			events_hub.eternal_curse_activated.emit(chosen_et_id, chosen_et_id)

		# 3. 将 8 张专属卡牌正面朝下直接垫入触发席位牌库底 (严格对齐官方规则第 11.jpg：绝不混洗！)
		var exclusive_cards: Array[int] = et.exclusive_deck.duplicate()
		for card_id in exclusive_cards:
			CardZones.move_card(
				state,
				card_id,
				CardInstance.Zone.PLAYER_DECK,
				ZoneMoveArgs.for_deck(triggering_seat, true)
			)
		et.exclusive_deck.clear()

	# 4. 该行左侧可用卡槽正式扩展 +1 (通过 FieldState.row_capacities 记录，最大 7 格)
	state.field.expand_row_capacity(row_index)

	# 4.1 动态地形轮换检查 (清行翻开新地形并派发 terrain_changed)
	_try_cycle_terrain(state, row_index, events_hub, event_queue)

	# 5. 恢复状态机为正常阶段并弹出复苏效果上下文
	if state.is_executing_effect(&"REVIVAL_CHOICE"):
		state.pop_active_effect()
	state.phase = GameState.Phase.NORMAL
	state.pending_revival_row = -1
	state.pending_revival_candidates.clear()
	state.pending_revival_seat = -1
	state.sync_turn_stage_from_state()

	return true

# 动态地形轮替判定与信号发射
static func _try_cycle_terrain(
	state: GameState,
	row_index: int,
	events_hub: GameEvents = null,
	event_queue: EventQueue = null
) -> void:
	if state == null or state.field == null:
		return
	if state.field.has_next_terrain(row_index):
		var cycle_res: Dictionary = state.field.cycle_row_terrain(row_index)
		if cycle_res.get("cycled", false):
			var old_t: StringName = cycle_res.get("old_terrain", &"")
			var new_t: StringName = cycle_res.get("new_terrain", &"")
			var remaining: int = cycle_res.get("remaining_count", 0)
			if events_hub:
				events_hub.terrain_changed.emit(row_index, new_t, old_t, remaining)
			elif event_queue:
				event_queue.push_terrain_changed(row_index, new_t, old_t, remaining)

# 解析玩家选择复苏永恒者命令
static func _resolve_choose_revival(
	state: GameState,
	cmd: ChooseRevivalEternalCommand,
	events_hub: GameEvents,
	event_queue: EventQueue
) -> bool:
	if cmd == null:
		return false

	var seat: int = cmd.seat_id
	if seat < 0:
		seat = state.pending_revival_seat if state.pending_revival_seat >= 0 else state.current_seat_id

	return perform_eternal_revival(state, cmd.row_index, cmd.chosen_et_id, seat, events_hub, event_queue)

# 处理第 4 回封门时序 (C-03)
static func _handle_row_completed(
	state: GameState,
	row_index: int,
	triggering_seat: int,
	events_hub: GameEvents
) -> void:
	if events_hub:
		events_hub.row_completed.emit(row_index, triggering_seat)

	# 检查第 4 回封门时序 (C-03)
	var current_laps: int = state.field.get_row_laps(row_index)
	if current_laps >= FieldState.MAX_LAPS_BEFORE_SEAL:
		if not state.field.is_row_sealed(row_index):
			state.field.seal_row(row_index)

		# 发放第 4 回封印专属奖励
		match row_index:
			FieldState.ROW_MOUNTAIN:
				# 官方母本定本 (Task #81): 生成营地卡实体并挂起状态机进入强制选行交互
				var camp_def: CardDefinition = CardFactory.get_camp_reward_definition()
				var camp_inst: CardInstance = state.create_card_instance(camp_def)

				# 检查是否有未封印且未满的可用行 (EDGE-02 / EDGE-03)
				var has_valid_row: bool = false
				for r in range(FieldState.ROWS_COUNT):
					if r != FieldState.ROW_MOUNTAIN and not state.field.is_row_sealed(r) and not state.field.is_row_full(r):
						has_valid_row = true
						break

				if has_valid_row:
					state.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
					state.pending_camp_reward_card_id = camp_inst.instance_id
					state.pending_camp_reward_seat = triggering_seat
					state.push_pending_effect(PendingEffectContext.new(&"CAMP_REWARD_PLACE", camp_inst.instance_id, triggering_seat, 1))
					if events_hub:
						events_hub.camp_reward_triggered.emit(triggering_seat, camp_inst.instance_id)
				else:
					# EDGE-03 极限兜底：无可落位行，营地卡直接移入弃牌漩涡销毁，解除挂起
					CardZones.move_card(state, camp_inst.instance_id, CardInstance.Zone.VORTEX)
			FieldState.ROW_CAVE:
				# 中层行封印奖励: 恢复全队所有已消耗的心心
				state.resources.restore_all_hearts()
				if events_hub:
					events_hub.resources_changed.emit(
						state.resources.available_hearts,
						state.resources.spent_hearts,
						state.resources.jewel_count,
						state.resources.star_count
					)
			FieldState.ROW_CAMP:
				# 下层行封印奖励: 直接获得 ★ 星 5
				ObjectiveTracker.evaluate_stars(state, events_hub)

# 处理河流容量检测：满 5 张立即触发抽 R 牌/判负，并将河流 5 张牌移入弃牌漩涡 (C-01)
static func _handle_river_check(
	state: GameState,
	triggering_seat: int,
	events_hub: GameEvents,
	defer_defeat_signal: bool = false
) -> void:
	if state.river_cards.size() >= 5:
		var drawn_card_id: int = -1
		if not state.river_rare_deck.is_empty():
			drawn_card_id = state.river_rare_deck[0]
			var drawn_card: CardInstance = state.get_card(drawn_card_id)

			# 检查是否摸到底层【💀 游戏结束卡】
			if drawn_card != null and drawn_card.is_game_over_card():
				state.is_game_over = true
				state.is_victory = false
				state.game_over_reason = "3 张稀有牌已耗尽，河流再次溢流翻出【💀 游戏结束牌】，全队失败！"
				if events_hub and not defer_defeat_signal:
					events_hub.game_defeat.emit(triggering_seat, state.game_over_reason)
				return
			else:
				# 正常抽取 R 牌发放给当前主动触发席位个人手牌
				CardZones.move_card(
					state,
					drawn_card_id,
					CardInstance.Zone.PLAYER_HAND,
					ZoneMoveArgs.for_hand(triggering_seat)
				)
				if events_hub:
					events_hub.river_bonus_triggered.emit(triggering_seat, drawn_card_id)

		# 清空河流中的 5 张卡牌进入弃牌旋涡 (Vortex)
		var cards_to_drain: Array[int] = state.river_cards.duplicate()
		CardZones.move_cards(state, cards_to_drain, CardInstance.Zone.VORTEX)

		if events_hub:
			events_hub.river_cleared.emit()

# 伪随机洗牌 (使用 state.rng 保证读档与重放序列完全一致)
static func _shuffle_array(arr: Array, rng: RandomNumberGenerator) -> void:
	var n: int = arr.size()
	for i in range(n - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

# 解析玩家放置营地奖励卡命令 (Task #81)
static func _resolve_play_camp_reward(
	state: GameState,
	cmd: PlayCampRewardCommand,
	events_hub: GameEvents,
	event_queue: EventQueue
) -> bool:
	if cmd == null:
		return false

	var camp_card_id: int = state.pending_camp_reward_card_id
	if camp_card_id <= 0:
		return false

	var target_row: int = cmd.target_row
	var empty_slot: int = state.field.get_first_empty_slot(target_row)
	if empty_slot == -1:
		return false

	# 1. 移动至场域目标槽位
	var ok: bool = CardZones.move_card(
		state,
		camp_card_id,
		CardInstance.Zone.FIELD,
		ZoneMoveArgs.for_field(target_row, empty_slot)
	)
	if not ok:
		return false

	# 2. 标记该行的营地突变槽位
	state.field.set_row_camp_slot(target_row, empty_slot)

	# 3. 清理待决营地卡状态
	state.pending_camp_reward_card_id = -1
	state.pending_camp_reward_seat = -1

	# 4. 派发营地卡落位事件
	if events_hub:
		events_hub.camp_reward_placed.emit(cmd.seat_id, target_row, empty_slot, camp_card_id)

	# 5. 检查是否恰好占满行末槽 (触发清行/复苏)
	if state.field.is_row_trigger_slot(target_row, empty_slot):
		var stack: Array = state.row_eternal_stacks[target_row] if (target_row >= 0 and target_row < 3) else []
		if not stack.is_empty():
			# 尚有未复苏神明：提取候选
			var candidates: Array[StringName] = []
			for sid in stack:
				candidates.append(sid)

			# 挂起进入等待选择复苏神明状态
			state.phase = GameState.Phase.AWAITING_REVIVAL_CHOICE
			state.pending_revival_row = target_row
			state.pending_revival_candidates = candidates
			state.pending_revival_seat = cmd.seat_id
			if state.is_executing_effect(&"CAMP_REWARD_PLACE"):
				state.pop_active_effect()
			state.push_pending_effect(PendingEffectContext.new(&"REVIVAL_CHOICE", camp_card_id, cmd.seat_id, 1, {"row": target_row, "candidates": candidates}))
			if event_queue:
				event_queue.push_revival_choice_requested(target_row, candidates)
		else:
			# 该行 3 位永恒者已全部复苏完毕，进入第 4 回封门时序
			state.field.complete_and_seal_row(target_row)
			if event_queue:
				event_queue.push_row_completed(target_row, cmd.seat_id)
			if state.is_executing_effect(&"CAMP_REWARD_PLACE"):
				state.pop_active_effect()
			state.phase = GameState.Phase.NORMAL
			state.sync_turn_stage_from_state()
	else:
		if state.is_executing_effect(&"CAMP_REWARD_PLACE"):
			state.pop_active_effect()
		state.phase = GameState.Phase.NORMAL
		state.sync_turn_stage_from_state()

	return true

# 解析木乃伊单步选库抽牌命令 (C-4 木乃伊·法老亡魂引渡)
static func _resolve_mummy_draw_step(
	state: GameState,
	cmd: MummyDrawStepCommand,
	event_queue: EventQueue
) -> bool:
	if state == null or cmd == null:
		return false

	var target_player: PlayerState = state.get_player(cmd.target_seat_id)
	if target_player == null or target_player.draw_pile.is_empty():
		return false

	var drawn_card_id: int = target_player.draw_pile[0]
	var move_ok: bool = CardZones.move_card(
		state,
		drawn_card_id,
		CardInstance.Zone.PLAYER_HAND,
		ZoneMoveArgs.for_hand(state.pending_mummy_seat)
	)
	if not move_ok:
		return false

	state.pending_mummy_drawn_cards.append(drawn_card_id)
	state.pending_mummy_draws_left = maxi(0, state.pending_mummy_draws_left - 1)

	# 检查全场牌库是否已全部耗尽
	var any_deck_left: bool = false
	for p in state.players:
		if not p.draw_pile.is_empty():
			any_deck_left = true
			break

	var acting_seat: int = state.pending_mummy_seat
	var remaining_draws: int = state.pending_mummy_draws_left if any_deck_left else 0
	if state.is_executing_effect(&"ABILITY_MUMMY"):
		var eff := state.get_active_effect()
		if eff != null:
			eff.remaining_steps = remaining_draws

	if remaining_draws <= 0:
		if state.is_executing_effect(&"ABILITY_MUMMY"):
			state.pop_active_effect()
		state.phase = GameState.Phase.NORMAL
		state.pending_mummy_seat = -1
		state.pending_mummy_draws_left = 0
		state.pending_mummy_drawn_cards.clear()
		state.sync_turn_stage_from_state()

	if event_queue:
		event_queue.push_mummy_card_drawn(acting_seat, cmd.target_seat_id, drawn_card_id, remaining_draws)

	return true

# 解析多人模式幽灵结束公开讨论命令 (B-1 幽灵·摄魂洞察)
static func _resolve_end_ghost_discussion(
	state: GameState,
	cmd: EndGhostDiscussionCommand
) -> bool:
	if state == null or cmd == null:
		return false
	if state.is_executing_effect(&"ABILITY_GHOST"):
		state.pop_active_effect()
	state.pending_ghost_seat = -1
	state.phase = GameState.Phase.NORMAL
	state.sync_turn_stage_from_state()
	return true

# 兼容旧测试辅助方法
static func check_all_eternals_purified_milestone(state: GameState) -> bool:
	if state == null or state.eternals.is_empty():
		return false
	for et_id in state.eternals:
		var et: EternalState = state.eternals[et_id]
		if et.status != EternalState.Status.PURIFIED:
			return false
	return true

