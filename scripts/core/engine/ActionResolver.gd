# 动作总调度与级联事件消费处理器 (继承 RefCounted，事务包裹、消费 EventQueue)
class_name ActionResolver
extends RefCounted

# 调度执行命令并处理所有级联连锁反应
static func execute_command_transactional(
	state: GameState,
	cmd: GameCommand,
	events_hub: GameEvents = null
) -> ValidationResult:
	# 1. 前置静态规则校验
	var val_res: ValidationResult = RuleEngine.validate_command(state, cmd)
	if not val_res.is_valid:
		return val_res

	# 2. 开启原子事务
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

	if not resolve_ok:
		tx.rollback()
		return ValidationResult.failure(&"ERR_RESOLVE_FAILED", "命令执行发生内部异常，状态已完整回滚")

	# 4. 消费级联事件队列 (行满唤醒、河流 Bonus 等)
	var cascade_ok: bool = _process_cascade_events(state, event_queue, events_hub)
	if not cascade_ok:
		tx.rollback()
		return ValidationResult.failure(&"ERR_CASCADE_FAILED", "级联事件结算异常，状态已完整回滚")

	# 5. 校验状态不变量
	var inv_check: Dictionary = state.verify_state_invariants()
	if not inv_check.get("is_valid", false):
		tx.rollback()
		return ValidationResult.failure(&"ERR_INVARIANT_VIOLATION", "状态不变量破坏，卡牌容器异常: %s" % str(inv_check))

	# 6. 检查胜利条件
	ObjectiveTracker.check_victory(state)

	# 7. 提交事务
	tx.commit()
	return ValidationResult.success()

# 处理级联队列中的所有事件
static func _process_cascade_events(
	state: GameState,
	event_queue: EventQueue,
	events_hub: GameEvents
) -> bool:
	var max_iterations: int = 100 # 防止极端死循环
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

			EventQueue.EventType.RIVER_BONUS_CHECK:
				var seat_id: int = event.params.get("seat_id", -1)
				_handle_river_bonus_check(state, seat_id, events_hub)

			EventQueue.EventType.CURSE_APPEASED:
				var curse_id: StringName = event.params.get("curse_id", &"")
				if events_hub:
					events_hub.eternal_curse_appeased.emit(curse_id)
				check_all_eternals_purified_milestone(state, events_hub)

	return true

# 检查所有永恒者是否均已唤醒且均已净化里程碑 (奖励第 4 颗星并裁定胜利)
static func check_all_eternals_purified_milestone(state: GameState, events_hub: GameEvents = null) -> bool:
	if state.eternals.size() < 3:
		return false
	var all_purified: bool = true
	for et_id in state.eternals:
		var et: EternalState = state.eternals[et_id]
		if et.status != EternalState.Status.PURIFIED:
			all_purified = false
			break
	# 若全部净化且尚未获得第 4 颗星
	if all_purified and state.resources.star_count == 3:
		state.resources.gain_star(1)
		ObjectiveTracker.check_victory(state)
		if events_hub:
			events_hub.resources_changed.emit(
				state.resources.available_hearts,
				state.resources.spent_hearts,
				state.resources.jewel_count,
				state.resources.star_count
			)
		return true
	return false

# 处理行填满：唤醒对应永恒者、获得专属牌库、获得星星
static func _handle_row_completed(
	state: GameState,
	row_index: int,
	triggering_seat: int,
	events_hub: GameEvents
) -> void:
	if events_hub:
		events_hub.row_completed.emit(row_index, triggering_seat)

	# 对应关系：Row 0 -> ET_PHOENIX, Row 1 -> ET_SKELETON, Row 2 -> ET_MEDUSA
	var eternal_id: StringName = &""
	match row_index:
		FieldState.ROW_MOUNTAIN:
			eternal_id = &"ET_PHOENIX"
		FieldState.ROW_CAVE:
			eternal_id = &"ET_SKELETON"
		FieldState.ROW_CAMP:
			eternal_id = &"ET_MEDUSA"

	var et: EternalState = state.get_eternal(eternal_id)
	if et and et.status == EternalState.Status.SLEEPING:
		# 1. 唤醒永恒者 (诅咒生效)
		et.awaken()
		if events_hub:
			events_hub.eternal_awakened.emit(et.eternal_id, row_index)
			events_hub.eternal_curse_activated.emit(et.curse_id, et.eternal_id)

		# 2. 获得 1 颗星星
		state.resources.gain_star(et.reward_stars)

		# 3. 将 8 张专属卡牌转移并洗入触发席位的牌库
		var exclusive_cards: Array[int] = et.exclusive_deck.duplicate()
		for card_id in exclusive_cards:
			CardZones.move_card(
				state,
				card_id,
				CardInstance.Zone.PLAYER_DECK,
				{"seat_id": triggering_seat, "at_bottom": true}
			)
		et.exclusive_deck.clear()

		# 洗牌触发席位的牌库
		var player: PlayerState = state.get_player(triggering_seat)
		if player and not player.draw_pile.is_empty():
			# 伪随机洗牌
			_shuffle_array(player.draw_pile, state.rng)

# 伪随机数组洗牌 (使用 state.rng 保证可复现)
static func _shuffle_array(arr: Array, rng: RandomNumberGenerator) -> void:
	var n: int = arr.size()
	for i in range(n - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

# 处理河流容量检测：>= 6 时触发抽稀有卡并清空河流进漩涡
static func _handle_river_bonus_check(
	state: GameState,
	triggering_seat: int,
	events_hub: GameEvents
) -> void:
	if state.river_cards.size() >= 6:
		var rare_card_id: int = -1
		# 1. 若稀有牌堆有牌，抽 1 张加入操作魔像手牌
		if not state.rare_river_deck.is_empty():
			rare_card_id = state.rare_river_deck[0]
			CardZones.move_card(
				state,
				rare_card_id,
				CardInstance.Zone.PLAYER_HAND,
				{"seat_id": triggering_seat}
			)

		# 2. 将河流所有卡牌移入全局弃牌漩涡 (Vortex)
		var cards_to_drain: Array[int] = state.river_cards.duplicate()
		CardZones.move_cards(state, cards_to_drain, CardInstance.Zone.VORTEX)

		if events_hub:
			events_hub.river_bonus_triggered.emit(triggering_seat, rare_card_id)
			events_hub.river_cleared.emit()
