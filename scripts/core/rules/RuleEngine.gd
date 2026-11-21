# 组合式规则校验与合法行动决策引擎 (继承 RefCounted，无 UI 依赖)
class_name RuleEngine
extends RefCounted

const RECIPE_BASIC_2: StringName = &"RECIPE_BASIC_2"
const RECIPE_COLOR_3: StringName = &"RECIPE_COLOR_3"

# 统一预校验任意 GameCommand
static func validate_command(state: GameState, cmd: GameCommand) -> ValidationResult:
	if cmd == null:
		return ValidationResult.failure(&"ERR_NULL_COMMAND", "命令不能为空")

	if cmd is PlayCardCommand:
		var play_cmd: PlayCardCommand = cmd as PlayCardCommand
		if play_cmd.destination == PlayCardCommand.DestinationType.FIELD:
			return validate_play_field(state, play_cmd.seat_id, play_cmd.card_instance_id, play_cmd.field_row, play_cmd.field_slot)
		else:
			return validate_play_river(state, play_cmd.seat_id, play_cmd.card_instance_id)

	elif cmd is CraftJewelCommand:
		var craft_cmd: CraftJewelCommand = cmd as CraftJewelCommand
		return validate_craft_jewel(state, craft_cmd.seat_id, craft_cmd.recipe_id, craft_cmd.ingredient_card_ids, craft_cmd.target_curse_to_appease)

	elif cmd is GiveCardCommand:
		var give_cmd: GiveCardCommand = cmd as GiveCardCommand
		return validate_give_card(state, give_cmd.from_seat_id, give_cmd.to_seat_id, give_cmd.card_instance_id, give_cmd.extra_discard_card_id)

	return ValidationResult.failure(&"ERR_UNKNOWN_COMMAND_TYPE", "未知的命令类型")

# 1. 校验向场域打出卡牌
static func validate_play_field(
	state: GameState,
	seat_id: int,
	card_instance_id: int,
	row: int,
	slot: int
) -> ValidationResult:
	return PlacementValidator.validate_placement(state, seat_id, card_instance_id, row, slot)

# 2. 校验向生命之河打出卡牌
static func validate_play_river(
	state: GameState,
	seat_id: int,
	card_instance_id: int
) -> ValidationResult:
	var player: PlayerState = state.get_player(seat_id)
	if player == null:
		return ValidationResult.failure(&"ERR_INVALID_SEAT", "魔像席位无效: %d" % seat_id)

	if not player.has_card_in_hand(card_instance_id):
		return ValidationResult.failure(
			&"ERR_CARD_NOT_IN_HAND",
			"所选卡牌不在当前魔像手牌中",
			"请从当前激活席位的高亮手牌中选择"
		)

	return ValidationResult.success()

# 3. 校验合成宝石行动
static func validate_craft_jewel(
	state: GameState,
	seat_id: int,
	recipe_id: StringName,
	ingredient_card_ids: Array[int],
	target_curse_to_appease: StringName = &""
) -> ValidationResult:
	var player: PlayerState = state.get_player(seat_id)
	if player == null:
		return ValidationResult.failure(&"ERR_INVALID_SEAT", "魔像席位无效: %d" % seat_id)

	# 检查材料卡牌是否均在手牌中，且材料无重复
	var seen: Dictionary = {}
	for id in ingredient_card_ids:
		if seen.has(id):
			return ValidationResult.failure(&"ERR_DUPLICATE_INGREDIENT", "宝石合成材料包含重复卡牌")
		seen[id] = true
		if not player.has_card_in_hand(id):
			return ValidationResult.failure(
				&"ERR_CARDS_NOT_IN_HAND",
				"部分材料卡牌不在当前魔像手牌中",
				"请从当前手牌中选择材料"
			)

	# 检查安抚诅咒合法性
	var is_appeasing: bool = (target_curse_to_appease != &"")
	if is_appeasing:
		if not state.is_curse_active(target_curse_to_appease):
			return ValidationResult.failure(
				&"ERR_CURSE_NOT_ACTIVE",
				"指定安抚的诅咒并未处于激活状态",
				"只能安抚当前已激活的永恒者诅咒"
			)

	# 检查宝石池上限：若当前持有 3 颗宝石且无法在本行动立即安抚消耗，则禁止合成
	if state.resources.jewel_count >= state.resources.max_jewels and not is_appeasing:
		return ValidationResult.failure(
			&"ERR_JEWEL_CAP_REACHED",
			"宝石池已满（上限 3 颗）且未指定立即消耗",
			"宝石持有已达上限，请先供奉解除诅咒"
		)

	# 校验配方具体规则
	match recipe_id:
		RECIPE_BASIC_2:
			if ingredient_card_ids.size() != 2:
				return ValidationResult.failure(
					&"ERR_RECIPE_MISMATCH",
					"基础宝石配方需要恰好 2 张手牌",
					"请选择 2 张任意手牌"
				)
		RECIPE_COLOR_3:
			if ingredient_card_ids.size() != 3:
				return ValidationResult.failure(
					&"ERR_RECIPE_MISMATCH",
					"三色宝石配方需要恰好 3 张手牌",
					"请选择 3 张手牌"
				)
			var card_a: CardInstance = state.get_card(ingredient_card_ids[0])
			var card_b: CardInstance = state.get_card(ingredient_card_ids[1])
			var card_c: CardInstance = state.get_card(ingredient_card_ids[2])
			if card_a == null or card_b == null or card_c == null:
				return ValidationResult.failure(&"ERR_INVALID_CARD", "材料卡牌实例不存在")

			var color_a: CardDefinition.CardColor = card_a.definition.primary_color
			var color_b: CardDefinition.CardColor = card_b.definition.primary_color
			var color_c: CardDefinition.CardColor = card_c.definition.primary_color

			if color_a == CardDefinition.CardColor.NONE or color_b == CardDefinition.CardColor.NONE or color_c == CardDefinition.CardColor.NONE:
				return ValidationResult.failure(
					&"ERR_RECIPE_MISMATCH",
					"三色宝石配方的卡牌必须具备有效主花色",
					"请确保 3 张卡牌均有明确颜色"
				)
			if color_a == color_b or color_b == color_c or color_a == color_c:
				return ValidationResult.failure(
					&"ERR_RECIPE_MISMATCH",
					"所选卡牌不满足 3 种不同颜色",
					"三色合成要求 3 张卡牌的主颜色完全两两不同"
				)
		_:
			return ValidationResult.failure(&"ERR_UNKNOWN_RECIPE", "未知的宝石配方: %s" % String(recipe_id))

	return ValidationResult.success()

# 4. 校验传递卡牌行动
static func validate_give_card(
	state: GameState,
	from_seat_id: int,
	to_seat_id: int,
	card_instance_id: int,
	extra_discard_id: int = -1
) -> ValidationResult:
	var from_player: PlayerState = state.get_player(from_seat_id)
	if from_player == null:
		return ValidationResult.failure(&"ERR_INVALID_SEAT", "源魔像席位无效: %d" % from_seat_id)

	# 检查目标席位
	if to_seat_id < 0 or to_seat_id >= state.players.size() or to_seat_id == from_seat_id:
		return ValidationResult.failure(
			&"ERR_INVALID_TARGET_SEAT",
			"目标魔像席位无效或为自身",
			"传牌目标必须是其他合法的魔像席位"
		)

	# 检查可用心心
	if not state.resources.can_spend_heart(1):
		return ValidationResult.failure(
			&"ERR_NO_HEART_AVAILABLE",
			"可用心心（Heart）不足",
			"传牌需要消耗 1 颗 Heart，请先通过配方或行奖励恢复"
		)

	# 检查被传递卡牌是否在手牌中
	if not from_player.has_card_in_hand(card_instance_id):
		return ValidationResult.failure(
			&"ERR_CARD_NOT_IN_HAND",
			"所选卡牌不在当前魔像手牌中",
			"请从当前手牌中选择要传递的卡牌"
		)

	# 检查骷髅诅咒额外弃牌
	var curse_res: ValidationResult = CurseFilter.validate_give_action(
		state,
		extra_discard_id,
		from_player.hand,
		card_instance_id
	)
	if not curse_res.is_valid:
		return curse_res

	return ValidationResult.success()

# 5. 生成当前席位的所有合法行动 (用于 UI 高亮及即刻判负裁定)
static func get_legal_actions(state: GameState, seat_id: int) -> Array[GameCommand]:
	var legal_actions: Array[GameCommand] = []
	var player: PlayerState = state.get_player(seat_id)
	if player == null or player.hand.is_empty():
		return legal_actions

	var hand_cards: Array[int] = player.hand.duplicate()
	var hand_size: int = hand_cards.size()

	# --- 1. 枚举打出到场域行动 ---
	for card_id in hand_cards:
		for r in range(FieldState.ROWS_COUNT):
			var slot: int = state.field.get_first_empty_slot(r)
			if slot != -1:
				var res: ValidationResult = validate_play_field(state, seat_id, card_id, r, slot)
				if res.is_valid:
					legal_actions.append(PlayCardCommand.new(seat_id, card_id, PlayCardCommand.DestinationType.FIELD, r, slot))

	# --- 2. 枚举打出到河流行动 ---
	for card_id in hand_cards:
		var res_river: ValidationResult = validate_play_river(state, seat_id, card_id)
		if res_river.is_valid:
			legal_actions.append(PlayCardCommand.new(seat_id, card_id, PlayCardCommand.DestinationType.RIVER))

	# --- 3. 枚举合成宝石行动 ---
	var active_curses: Array[StringName] = state.get_active_curses()
	var appease_options: Array[StringName] = [&""]
	for c in active_curses:
		appease_options.append(c)

	# 3.1 配方 1: 基础 2 张
	if hand_size >= 2:
		for i in range(hand_size):
			for j in range(i + 1, hand_size):
				var ingredients: Array[int] = [hand_cards[i], hand_cards[j]]
				for appease in appease_options:
					var res_craft: ValidationResult = validate_craft_jewel(state, seat_id, RECIPE_BASIC_2, ingredients, appease)
					if res_craft.is_valid:
						legal_actions.append(CraftJewelCommand.new(seat_id, RECIPE_BASIC_2, ingredients, appease))

	# 3.2 配方 2: 三色 3 张
	if hand_size >= 3:
		for i in range(hand_size):
			for j in range(i + 1, hand_size):
				for k in range(j + 1, hand_size):
					var ingredients: Array[int] = [hand_cards[i], hand_cards[j], hand_cards[k]]
					for appease in appease_options:
						var res_craft: ValidationResult = validate_craft_jewel(state, seat_id, RECIPE_COLOR_3, ingredients, appease)
						if res_craft.is_valid:
							legal_actions.append(CraftJewelCommand.new(seat_id, RECIPE_COLOR_3, ingredients, appease))

	# --- 4. 枚举传递卡牌行动 ---
	if state.resources.can_spend_heart(1):
		var other_seats: Array[int] = []
		for p in state.players:
			if p.seat_id != seat_id:
				other_seats.append(p.seat_id)

		var has_skeleton_curse: bool = state.is_curse_active(CurseFilter.CURSE_SKELETON_GIVE_TAX)

		for card_id in hand_cards:
			for target_seat in other_seats:
				if has_skeleton_curse:
					# 需要从剩余手牌中选 1 张作为额外弃牌
					for extra_id in hand_cards:
						if extra_id != card_id:
							var res_give: ValidationResult = validate_give_card(state, seat_id, target_seat, card_id, extra_id)
							if res_give.is_valid:
								legal_actions.append(GiveCardCommand.new(seat_id, target_seat, card_id, extra_id))
				else:
					var res_give: ValidationResult = validate_give_card(state, seat_id, target_seat, card_id, -1)
					if res_give.is_valid:
						legal_actions.append(GiveCardCommand.new(seat_id, target_seat, card_id, -1))

	return legal_actions
