# 专属能力卡专职解析器 (继承 RefCounted，无 UI 依赖，严格对齐官方说明书母本第八章)
class_name AbilityResolver
extends RefCounted

const RECIPES_WITHOUT_STAR: Array[StringName] = [
	RuleEngine.RECIPE_1,
	RuleEngine.RECIPE_2,
	RuleEngine.RECIPE_3,
	RuleEngine.RECIPE_4,
	RuleEngine.RECIPE_5,
	RuleEngine.RECIPE_6,
	RuleEngine.RECIPE_7
]

# 执行能力卡打出到弃牌区 (VORTEX) 的官方效果解算
static func resolve_ability(
	state: GameState,
	cmd: PlayCardCommand,
	event_queue: EventQueue
) -> bool:
	if cmd == null or state == null:
		return false

	var inst: CardInstance = state.get_card(cmd.card_instance_id)
	if inst == null or inst.definition == null:
		return false

	# 1. 官方母本核心规则：打出能力卡首先直接进入弃牌区 (漩涡)
	var move_ok: bool = CardZones.move_card(
		state,
		cmd.card_instance_id,
		CardInstance.Zone.VORTEX
	)
	if not move_ok:
		return false

	var ability_id: StringName = inst.definition.ability_id

	# 2. 依据能力卡具体 ID 分流结算官方效果
	match ability_id:
		# --- B-2 骷髅专属能力卡：恢复 1 个已花费的心 ---
		&"ABILITY_SKELETON":
			var restored: int = state.resources.restore_heart(1)
			if restored > 0 and event_queue:
				event_queue.push_resources_changed()
			return true

		# --- B-3 女巫专属能力卡：免素材直接合成任意 1 颗宝石 (除配方 8 奇迹星以外) ---
		&"ABILITY_WITCH":
			return _resolve_witch_ability(state, cmd, event_queue)

		# --- C-3 克拉肯专属能力卡：从生命之河捞取最多 2 张卡牌加入打出者手牌 ---
		&"ABILITY_KRAKEN":
			return _resolve_kraken_ability(state, cmd)

		# --- C-1 美杜莎专属能力卡：从弃牌区 (漩涡) 挑选 1 张 R 牌回收至河流奖励区 ---
		&"ABILITY_MEDUSA":
			return _resolve_medusa_ability(state, cmd)

		# --- B-1 幽灵专属能力卡：多人模式公开手牌讨论 / 单人模式全魔像各抽 1 张牌 ---
		&"ABILITY_GHOST":
			return _resolve_ghost_ability(state, cmd, event_queue)

		# --- C-4 木乃伊专属能力卡：从玩家牌库逐张选库抽取最多 3 张卡牌加入自己手牌 ---
		&"ABILITY_MUMMY":
			return _resolve_mummy_ability(state, cmd, event_queue)

		# --- A 组专属能力卡 (凤凰、美人鱼、国王、妖精)：打入弃牌区奖励 1 颗黄金星 ---
		&"ABILITY_PHOENIX", &"ABILITY_MERMAID", &"ABILITY_KING", &"ABILITY_FAIRY":
			# 母本 18.jpg / 第八章第 2 节：在非关卡 A 或作为弃牌结算时，打出 A 组能力卡立即获得一次星星奖励！
			state.resources.gain_star(1)
			if event_queue:
				event_queue.push_stage_ability_check(cmd.seat_id)
			return true

		_:
			# 默认兜底：卡牌已成功移入漩涡，返回成功
			return true

# 解析女巫免素材合成宝石
static func _resolve_witch_ability(
	state: GameState,
	cmd: PlayCardCommand,
	event_queue: EventQueue
) -> bool:
	if state.resources.jewel_count <= 0:
		return false

	# 1. 确定使用的配方 (不能为 RECIPE_8 奇迹配方)
	var chosen_recipe: StringName = &""
	if cmd.ability_recipe_id != &"" and cmd.ability_recipe_id != RuleEngine.RECIPE_8:
		if not state.used_recipes.has(cmd.ability_recipe_id):
			chosen_recipe = cmd.ability_recipe_id

	if chosen_recipe == &"":
		for r in RECIPES_WITHOUT_STAR:
			if not state.used_recipes.has(r):
				chosen_recipe = r
				break

	if chosen_recipe == &"":
		return false

	# 2. 消耗工坊储备宝石 1 颗并标记配方已用
	if not state.resources.spend_jewel(1):
		return false
	state.used_recipes.append(chosen_recipe)

	# 3. 寻找神殿中待解咒的已复苏永恒者
	var target_et: EternalState = null
	if cmd.ability_target_eternal_id != &"":
		var cand: EternalState = state.get_eternal(cmd.ability_target_eternal_id)
		if cand and cand.status == EternalState.Status.REVIVED:
			target_et = cand

	if target_et == null and cmd.ability_target_shrine_slot >= 0 and cmd.ability_target_shrine_slot < state.revival_shrine.size():
		var slot_et_id: StringName = state.revival_shrine[cmd.ability_target_shrine_slot]
		var cand: EternalState = state.get_eternal(slot_et_id)
		if cand and cand.status == EternalState.Status.REVIVED:
			target_et = cand

	if target_et == null:
		# 默认选择神殿中第一个未解咒的已复苏永恒者
		for et_id in state.revival_shrine:
			var cand: EternalState = state.get_eternal(et_id)
			if cand and cand.status == EternalState.Status.REVIVED:
				target_et = cand
				break

	# 4. 执行净化解咒并级联通知
	if target_et != null:
		target_et.purify()
		if event_queue:
			event_queue.push_curse_appeased(target_et.eternal_id)

	return true

# 解析克拉肯从生命之河捞取卡牌
static func _resolve_kraken_ability(
	state: GameState,
	cmd: PlayCardCommand
) -> bool:
	if state.river_cards.is_empty():
		return false

	var to_take: Array[int] = []

	# 若指定了目标卡牌，且在当前河流中
	if not cmd.ability_target_cards.is_empty():
		for cid in cmd.ability_target_cards:
			if state.river_cards.has(cid) and not to_take.has(cid):
				to_take.append(cid)
				if to_take.size() >= 2:
					break

	# 若未指定或不足，默认从河流中顺序获取最多 2 张
	if to_take.is_empty():
		var take_max: int = mini(2, state.river_cards.size())
		for i in range(take_max):
			to_take.append(state.river_cards[i])

	# 逐张移入打出者手牌
	for cid in to_take:
		CardZones.move_card(
			state,
			cid,
			CardInstance.Zone.PLAYER_HAND,
			ZoneMoveArgs.for_hand(cmd.seat_id)
		)

	return true

# 解析美杜莎从弃牌区回收 R 牌至河流奖励区
static func _resolve_medusa_ability(
	state: GameState,
	cmd: PlayCardCommand
) -> bool:
	var target_r_card: int = -1

	# 若指定了目标卡且在漩涡中且是 R 牌 (排除刚打出的美杜莎卡本身)
	if not cmd.ability_target_cards.is_empty():
		for cid in cmd.ability_target_cards:
			if cid != cmd.card_instance_id and state.vortex_cards.has(cid):
				var cand_inst: CardInstance = state.get_card(cid)
				if cand_inst and cand_inst.is_rare_wild():
					target_r_card = cid
					break

	# 若未显式指定，默认在漩涡中检索第一张 R 牌
	if target_r_card == -1:
		for cid in state.vortex_cards:
			if cid != cmd.card_instance_id:
				var cand_inst: CardInstance = state.get_card(cid)
				if cand_inst and cand_inst.is_rare_wild():
					target_r_card = cid
					break

	# 若找到了 R 牌，放回河流奖励区
	if target_r_card != -1:
		CardZones.move_card(
			state,
			target_r_card,
			CardInstance.Zone.ETERNAL_POOL,
			ZoneMoveArgs.for_rare_deck()
		)

	return true

# 解析幽灵能力卡（严格按游戏模式分流：单人模式全魔像各抽 1 张；多人模式绝不抽牌，进入手牌公开讨论挂起态）
static func _resolve_ghost_ability(
	state: GameState,
	cmd: PlayCardCommand,
	event_queue: EventQueue
) -> bool:
	# 按模式策略分流：单人模式即时抽牌，多人模式进入能力执行态（ABILITY_EXECUTING）公开手牌讨论
	if not state.get_mode_strategy().should_suspend_on_ghost():
		var drawn_by_seat: Dictionary = {}
		for p in state.players:
			if not p.draw_pile.is_empty():
				var cid: int = p.draw_pile[0]
				CardZones.move_card(
					state,
					cid,
					CardInstance.Zone.PLAYER_HAND,
					ZoneMoveArgs.for_hand(p.seat_id)
				)
				drawn_by_seat[p.seat_id] = cid
			else:
				drawn_by_seat[p.seat_id] = -1
		if event_queue:
			event_queue.push_ghost_solo_draw_resolved(cmd.seat_id, drawn_by_seat)
		return true

	# 多人模式 (PASS_AND_PLAY)：绝不抽牌！进入能力执行态进行公开讨论
	state.phase = GameState.Phase.AWAITING_GHOST_DISCUSSION
	state.pending_ghost_seat = cmd.seat_id
	state.push_pending_effect(PendingEffectContext.new(&"ABILITY_GHOST", cmd.card_instance_id, cmd.seat_id, 1))
	if event_queue:
		event_queue.push_ghost_hands_revealed(cmd.seat_id)
	return true

# 解析木乃伊能力卡（未指定席位序列时进入 AWAITING_MUMMY_DRAW 逐张选库挂起态；指定序列时保持批量抽取兼容）
static func _resolve_mummy_ability(
	state: GameState,
	cmd: PlayCardCommand,
	event_queue: EventQueue
) -> bool:
	var total_to_draw: int = 3

	# 1. 向后兼容模式：若外部显式指定了目标席位序列，则一次性抽取完毕，不进入挂起态
	if not cmd.ability_target_seat_ids.is_empty():
		var drawn_count: int = 0
		for s_id in cmd.ability_target_seat_ids:
			var target_p: PlayerState = state.get_player(s_id)
			if target_p and not target_p.draw_pile.is_empty():
				var cid: int = target_p.draw_pile[0]
				CardZones.move_card(
					state,
					cid,
					CardInstance.Zone.PLAYER_HAND,
					ZoneMoveArgs.for_hand(cmd.seat_id)
				)
				drawn_count += 1
				if drawn_count >= total_to_draw:
					break
		# 若指定序列未满 3 张且牌库仍有余牌，按打出者优先顺移补齐（兼容旧单测）
		if drawn_count < total_to_draw:
			var seat_order: Array[int] = [cmd.seat_id]
			for p in state.players:
				if p.seat_id != cmd.seat_id:
					seat_order.append(p.seat_id)
			for s_id in seat_order:
				var target_p: PlayerState = state.get_player(s_id)
				while target_p and not target_p.draw_pile.is_empty() and drawn_count < total_to_draw:
					var cid: int = target_p.draw_pile[0]
					CardZones.move_card(
						state,
						cid,
						CardInstance.Zone.PLAYER_HAND,
						ZoneMoveArgs.for_hand(cmd.seat_id)
					)
					drawn_count += 1
		return true

	# 2. 官方母本渐进式决策模式：统计全场所有玩家牌库余牌总数
	var total_decks: int = 0
	for p in state.players:
		total_decks += p.draw_pile.size()

	# 全场总余牌 == 0：直接抽 0 张结束，不进入挂起态
	if total_decks <= 0:
		return true

	# 进入能力执行态：逐张选库抽牌（抽 1 看 1 再选下一张，不可撤销）
	var total_draws: int = mini(total_to_draw, total_decks)
	state.phase = GameState.Phase.AWAITING_MUMMY_DRAW
	state.pending_mummy_seat = cmd.seat_id
	state.pending_mummy_draws_left = total_draws
	state.pending_mummy_drawn_cards = []
	state.push_pending_effect(PendingEffectContext.new(&"ABILITY_MUMMY", cmd.card_instance_id, cmd.seat_id, total_draws))

	if event_queue:
		event_queue.push_mummy_draw_started(cmd.seat_id, total_draws)

	return true

# 解析米诺陶与场地卡牌置换 (米诺陶留场视为 Wild R 牌，原卡回手)
static func resolve_minotaur_swap(
	state: GameState,
	cmd: PlayCardCommand,
	event_queue: EventQueue
) -> bool:
	if state == null or cmd == null:
		return false

	var row: int = cmd.field_row
	var slot: int = cmd.field_slot
	if row < 0 or row >= FieldState.ROWS_COUNT:
		return false

	var target_card_id: int = state.field.get_card_at(row, slot)
	if target_card_id == -1:
		return false

	# 1. 将原插槽上的卡牌移回打出者手牌
	var take_back_ok: bool = CardZones.move_card(
		state,
		target_card_id,
		CardInstance.Zone.PLAYER_HAND,
		ZoneMoveArgs.for_hand(cmd.seat_id)
	)
	if not take_back_ok:
		return false

	# 2. 将米诺陶专属能力卡放入该插槽 (留在场上被 is_rare_wild() 视作 Wild R 牌)
	var place_mino_ok: bool = CardZones.move_card(
		state,
		cmd.card_instance_id,
		CardInstance.Zone.FIELD,
		ZoneMoveArgs.for_field(row, slot)
	)
	if not place_mino_ok:
		return false

	# 3. 检查是否放置于该行末槽并触发清行复苏
	if state.field.is_row_trigger_slot(row, slot):
		var stack: Array = state.row_eternal_stacks[row] if (row >= 0 and row < 3) else []
		if not stack.is_empty():
			var candidates: Array[StringName] = []
			for sid in stack:
				candidates.append(sid)

			if cmd.chosen_eternal_id != &"" and candidates.has(cmd.chosen_eternal_id):
				ActionResolver.perform_eternal_revival(state, row, cmd.chosen_eternal_id, cmd.seat_id, null, event_queue)
			else:
				state.phase = GameState.Phase.AWAITING_REVIVAL_CHOICE
				state.pending_revival_row = row
				state.pending_revival_candidates = candidates
				state.pending_revival_seat = cmd.seat_id
				state.push_pending_effect(PendingEffectContext.new(&"REVIVAL_CHOICE", cmd.card_instance_id, cmd.seat_id, 1, {"row": row, "candidates": candidates}))
				if event_queue:
					event_queue.push_revival_choice_requested(row, candidates)
		else:
			state.field.complete_and_seal_row(row)
			if event_queue:
				event_queue.push_row_completed(row, cmd.seat_id)

	return true
