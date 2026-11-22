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

	if not resolve_ok:
		tx.rollback()
		return ValidationResult.failure(&"ERR_RESOLVE_FAILED", "命令执行发生内部异常，状态已完整回滚")

	# 4. 消费级联事件队列 (行满清空复苏、河流满 5 张抽 R 牌、全 6 颗星判定)
	var cascade_ok: bool = _process_cascade_events(state, event_queue, events_hub)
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
	events_hub: GameEvents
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

			EventQueue.EventType.RIVER_CHECK:
				var seat_id: int = event.params.get("seat_id", -1)
				_handle_river_check(state, seat_id, events_hub)

			EventQueue.EventType.STAGE_ABILITY_CHECK:
				ObjectiveTracker.evaluate_stars(state, events_hub)

			EventQueue.EventType.RECIPE_8_ACHIEVED:
				ObjectiveTracker.award_star_4(state, events_hub)

			EventQueue.EventType.CURSE_APPEASED:
				var eternal_id: StringName = event.params.get("eternal_id", &"")
				if events_hub:
					events_hub.eternal_curse_appeased.emit(eternal_id)
				ObjectiveTracker.evaluate_stars(state, events_hub)

		# 胜利判定优先
		if state.is_victory:
			break

	return true

# 处理行填满：清空行、复苏永恒者、8 张专属牌洗入牌库底、第 4 回封门奖励
static func _handle_row_completed(
	state: GameState,
	row_index: int,
	triggering_seat: int,
	events_hub: GameEvents
) -> void:
	if events_hub:
		events_hub.row_completed.emit(row_index, triggering_seat)

	# 1. 永恒者复苏入驻神殿：从该行待复苏牌叠中按序取出首位神明
	if row_index >= 0 and row_index < 3:
		var stack: Array = state.row_eternal_stacks[row_index]
		if not stack.is_empty():
			var et_id: StringName = stack.pop_front()
			var et: EternalState = state.get_eternal(et_id)
			if et:
				var shrine_slot: int = state.revival_shrine.size()
				state.revival_shrine.append(et_id)
				et.revive_into_shrine(shrine_slot)

				if events_hub:
					events_hub.eternal_awakened.emit(et_id, row_index)
					events_hub.eternal_curse_activated.emit(et_id, et_id)

				# 将 8 张专属卡牌原子化移入触发席位的牌库底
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
					_shuffle_array(player.draw_pile, state.rng)

	# 2. 检查第 4 回封门时序 (C-03)
	var current_laps: int = state.field.get_row_laps(row_index)
	if current_laps >= FieldState.MAX_LAPS_BEFORE_SEAL and not state.field.is_row_sealed(row_index):
		state.field.seal_row(row_index)

		# 发放第 4 回封印专属奖励
		match row_index:
			FieldState.ROW_MOUNTAIN:
				# 上层行封印奖励: 全队获得 1 张营地卡 (生成 1 张营地万能牌放入牌库)
				_grant_camp_bonus_card(state, triggering_seat)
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

# 给予山脉第 4 回奖励营地卡
static func _grant_camp_bonus_card(state: GameState, target_seat: int) -> void:
	var def: CardDefinition = CardDefinition.new()
	def.card_id = &"REWARD_CAMP_BONUS"
	def.card_type = CardDefinition.CardType.NUMBER
	def.number_value = 5
	def.primary_color = CardDefinition.CardColor.YELLOW
	def.rarity = CardDefinition.Rarity.SPECIAL
	def.description = "山脉第 4 回封印奖励：营地探索卡"

	var inst: CardInstance = state.create_card_instance(def, target_seat)
	CardZones.move_card(
		state,
		inst.instance_id,
		CardInstance.Zone.PLAYER_DECK,
		{"seat_id": target_seat, "at_bottom": true}
	)

# 处理河流容量检测：满 5 张立即触发抽 R 牌/判负，并将河流 5 张牌移入弃牌漩涡 (C-01)
static func _handle_river_check(
	state: GameState,
	triggering_seat: int,
	events_hub: GameEvents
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
				if events_hub:
					events_hub.game_defeat.emit(triggering_seat, state.game_over_reason)
				return
			else:
				# 正常抽取 R 牌发放给当前主动触发席位个人手牌
				CardZones.move_card(
					state,
					drawn_card_id,
					CardInstance.Zone.PLAYER_HAND,
					{"seat_id": triggering_seat}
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

# 兼容旧测试辅助方法
static func check_all_eternals_purified_milestone(state: GameState) -> bool:
	if state == null or state.eternals.is_empty():
		return false
	for et_id in state.eternals:
		var et: EternalState = state.eternals[et_id]
		if et.status != EternalState.Status.PURIFIED:
			return false
	return true

