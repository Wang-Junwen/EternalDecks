# 组合式规则校验与合法行动决策引擎 (继承 RefCounted，无 UI 依赖，严格对齐官方说明书母本)
class_name RuleEngine
extends RefCounted

const ChooseRevivalEternalCommand = preload("res://scripts/core/commands/ChooseRevivalEternalCommand.gd")

# 官方 8 大宝石配方常量 (每配方整局限用 1 次)
const RECIPE_1: StringName = &"RECIPE_1" # 任意 2 手牌
const RECIPE_2: StringName = &"RECIPE_2" # 任意 3 手牌
const RECIPE_3: StringName = &"RECIPE_3" # 3 同色牌
const RECIPE_4: StringName = &"RECIPE_4" # 3 不同色牌
const RECIPE_5: StringName = &"RECIPE_5" # 数字为 1 或 9 (1 张)
const RECIPE_6: StringName = &"RECIPE_6" # 2 同数字牌
const RECIPE_7: StringName = &"RECIPE_7" # 3 同数字牌
const RECIPE_8: StringName = &"RECIPE_8" # 1・5・9 牌 (达成额外得星 4)

const ALL_RECIPES: Array[StringName] = [
	RECIPE_1, RECIPE_2, RECIPE_3, RECIPE_4,
	RECIPE_5, RECIPE_6, RECIPE_7, RECIPE_8
]

# 兼容别名
const RECIPE_BASIC_2: StringName = RECIPE_1
const RECIPE_COLOR_3: StringName = RECIPE_4

# 统一预校验任意 GameCommand
static func validate_command(state: GameState, cmd: GameCommand) -> ValidationResult:
	if cmd == null:
		return ValidationResult.failure(&"ERR_NULL_COMMAND", "命令不能为空")

	if cmd is PlayCardCommand:
		var play_cmd: PlayCardCommand = cmd as PlayCardCommand
		match play_cmd.destination:
			PlayCardCommand.DestinationType.FIELD:
				return validate_play_field(state, play_cmd.seat_id, play_cmd.card_instance_id, play_cmd.field_row, play_cmd.field_slot)
			PlayCardCommand.DestinationType.RIVER:
				return validate_play_river(state, play_cmd.seat_id, play_cmd.card_instance_id)
			PlayCardCommand.DestinationType.STAGE_ZONE:
				return validate_play_stage_zone(state, play_cmd.seat_id, play_cmd.card_instance_id)

	elif cmd is CraftJewelCommand:
		var craft_cmd: CraftJewelCommand = cmd as CraftJewelCommand
		var target_param: Variant = craft_cmd.target_shrine_slot if craft_cmd.target_shrine_slot >= 0 else craft_cmd.chosen_eternal_id
		return validate_craft_jewel(state, craft_cmd.seat_id, craft_cmd.recipe_id, craft_cmd.ingredient_card_ids, target_param)

	elif cmd is GiveCardCommand:
		var give_cmd: GiveCardCommand = cmd as GiveCardCommand
		return validate_give_card(state, give_cmd.from_seat_id, give_cmd.to_seat_id, give_cmd.card_instance_id)

	elif cmd is UseInsightCommand:
		return validate_use_insight(state, cmd.seat_id)

	elif cmd is ChooseRevivalEternalCommand:
		var choose_cmd: ChooseRevivalEternalCommand = cmd as ChooseRevivalEternalCommand
		return validate_choose_revival(state, choose_cmd)

	return ValidationResult.failure(&"ERR_UNKNOWN_COMMAND_TYPE", "未知的命令类型")

# 校验玩家自由选择复苏永恒者命令 (严格落实官方规则第 11.jpg：打出末张卡牌的玩家自由指定待复苏神明)
static func validate_choose_revival(
	state: GameState,
	cmd: ChooseRevivalEternalCommand
) -> ValidationResult:
	if cmd == null:
		return ValidationResult.failure(&"ERR_INVALID_CMD", "选择复苏命令为空")

	# 1. 状态机必须处于等待复苏选择挂起态
	if state.phase != GameState.Phase.AWAITING_REVIVAL_CHOICE:
		return ValidationResult.failure(&"ERR_NOT_IN_REVIVAL_PHASE", "当前非等待复苏选择阶段")

	# 2. 校验行索引
	if cmd.row_index != state.pending_revival_row:
		return ValidationResult.failure(
			&"ERR_ROW_MISMATCH",
			"复苏行不匹配: 期望第 %d 行, 实际提交第 %d 行" % [state.pending_revival_row, cmd.row_index]
		)

	# 3. 校验席位 (若指定了 seat_id >= 0，必须与 pending_revival_seat 匹配)
	if cmd.seat_id >= 0 and state.pending_revival_seat >= 0 and cmd.seat_id != state.pending_revival_seat:
		return ValidationResult.failure(
			&"ERR_WRONG_SEAT",
			"非触发清行的玩家无法执行复苏选择: 期望席位 %d, 实际提交席位 %d" % [state.pending_revival_seat, cmd.seat_id]
		)

	# 4. 校验 chosen_et_id 必须属于当前行待复苏候选列表
	if not state.pending_revival_candidates.has(cmd.chosen_et_id):
		return ValidationResult.failure(
			&"ERR_INVALID_ETERNAL_CHOICE",
			"选中的永恒者 %s 不属于当前行待复苏候选列表: %s" % [String(cmd.chosen_et_id), str(state.pending_revival_candidates)]
		)

	return ValidationResult.success()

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

# 3. 校验将 A 组能力牌打入关卡板块区 (集齐 3 张得星 6)
static func validate_play_stage_zone(
	state: GameState,
	seat_id: int,
	card_instance_id: int
) -> ValidationResult:
	var player: PlayerState = state.get_player(seat_id)
	if player == null:
		return ValidationResult.failure(&"ERR_INVALID_SEAT", "魔像席位无效: %d" % seat_id)

	if not player.has_card_in_hand(card_instance_id):
		return ValidationResult.failure(&"ERR_CARD_NOT_IN_HAND", "所选卡牌不在手牌中")

	var inst: CardInstance = state.get_card(card_instance_id)
	if inst == null or inst.definition == null:
		return ValidationResult.failure(&"ERR_INVALID_CARD", "卡牌不存在")

	# 必须是 A 组能力卡牌
	if inst.definition.eternal_group != &"A" or inst.definition.card_type != CardDefinition.CardType.ABILITY:
		return ValidationResult.failure(
			&"ERR_NOT_STAGE_A_ABILITY",
			"该卡牌不是 A 组专属能力牌，无法打入关卡板块区",
			"仅凤凰、美人鱼、国王专属能力牌可打入关卡区集星"
		)

	return ValidationResult.success()

# 4. 校验合成宝石行动 (含官方 8 大配方及 C-02 供奉前置硬约束)
static func validate_craft_jewel(
	state: GameState,
	seat_id: int,
	recipe_id: StringName,
	ingredient_card_ids: Array[int],
	target_shrine_slot_or_curse: Variant = -1
) -> ValidationResult:
	var player: PlayerState = state.get_player(seat_id)
	if player == null:
		return ValidationResult.failure(&"ERR_INVALID_SEAT", "魔像席位无效: %d" % seat_id)

	# 1. 配方整局限用 1 次检查
	if state.used_recipes.has(recipe_id):
		return ValidationResult.failure(
			&"ERR_RECIPE_ALREADY_USED",
			"该宝石配方本局已使用过，无法重复合成",
			"8 大配方每种限用 1 次，请选用其他可用配方"
		)

	# 2. 前置硬约束 C-02: 神殿中必须存在至少 1 位未解咒供奉的永恒者
	if not state.has_unpurified_eternal():
		return ValidationResult.failure(
			&"ERR_NO_UNPURIFIED_ETERNAL",
			"神殿中无任何未供奉的复苏神明，工坊所有配方暂时锁定",
			"必须先复苏永恒者入驻神殿，方可使用宝石供奉"
		)

	# 工坊储备宝石池检查 (必须 > 0)
	if state.resources.jewel_count <= 0:
		return ValidationResult.failure(
			&"ERR_NO_JEWELS_LEFT",
			"工坊 8 颗宝石储备已全部耗尽",
			"无法继续合成新宝石"
		)

	# 检查材料卡牌是否均在手牌中，且材料无重复
	var seen: Dictionary = {}
	for id in ingredient_card_ids:
		if seen.has(id):
			return ValidationResult.failure(&"ERR_DUPLICATE_INGREDIENT", "宝石合成材料包含重复卡牌")
		seen[id] = true
		if not player.has_card_in_hand(id):
			return ValidationResult.failure(&"ERR_CARDS_NOT_IN_HAND", "部分材料卡牌不在当前魔像手牌中")

	# 提取卡牌对象用于具体配方判断
	var cards: Array[CardInstance] = []
	for id in ingredient_card_ids:
		cards.append(state.get_card(id))

	# 校验 8 大官方配方
	match recipe_id:
		RECIPE_1: # 任意 2 手牌
			if cards.size() != 2:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 1 需要恰好 2 张手牌")

		RECIPE_2: # 任意 3 手牌
			if cards.size() != 3:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 2 需要恰好 3 张手牌")

		RECIPE_3: # 3 同色牌
			if cards.size() != 3:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 3 需要恰好 3 张手牌")
			var c0: CardDefinition.CardColor = cards[0].definition.primary_color
			var c1: CardDefinition.CardColor = cards[1].definition.primary_color
			var c2: CardDefinition.CardColor = cards[2].definition.primary_color
			if c0 == CardDefinition.CardColor.NONE or c0 != c1 or c1 != c2:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 3 要求 3 张卡牌的主颜色完全相同")

		RECIPE_4: # 3 不同色牌
			if cards.size() != 3:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 4 需要恰好 3 张手牌")
			var c0: CardDefinition.CardColor = cards[0].definition.primary_color
			var c1: CardDefinition.CardColor = cards[1].definition.primary_color
			var c2: CardDefinition.CardColor = cards[2].definition.primary_color
			if c0 == CardDefinition.CardColor.NONE or c1 == CardDefinition.CardColor.NONE or c2 == CardDefinition.CardColor.NONE:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 4 卡牌必须具备明确主颜色")
			if c0 == c1 or c1 == c2 or c0 == c2:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 4 要求 3 张卡牌的主颜色两两不同")

		RECIPE_5: # 数字为 1 或 9 (1 张)
			if cards.size() != 1:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 5 需要恰好 1 张手牌")
			var n: int = cards[0].get_effective_number()
			if n != 1 and n != 9:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 5 要求卡牌数值为 1 或 9")

		RECIPE_6: # 2 同数字牌
			if cards.size() != 2:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 6 需要恰好 2 张手牌")
			var n0: int = cards[0].get_effective_number()
			var n1: int = cards[1].get_effective_number()
			if n0 <= 0 or n0 != n1:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 6 要求 2 张卡牌的数值必须相同")

		RECIPE_7: # 3 同数字牌
			if cards.size() != 3:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 7 需要恰好 3 张手牌")
			var n0: int = cards[0].get_effective_number()
			var n1: int = cards[1].get_effective_number()
			var n2: int = cards[2].get_effective_number()
			if n0 <= 0 or n0 != n1 or n1 != n2:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 7 要求 3 张卡牌的数值必须完全相同")

		RECIPE_8: # 1・5・9 牌 (达成同时得星 4)
			if cards.size() != 3:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 8 需要恰好 3 张手牌")
			var nums: Array[int] = [
				cards[0].get_effective_number(),
				cards[1].get_effective_number(),
				cards[2].get_effective_number()
			]
			nums.sort()
			if nums[0] != 1 or nums[1] != 5 or nums[2] != 9:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 8 要求卡牌数值恰好为 1、5、9")

		_:
			return ValidationResult.failure(&"ERR_UNKNOWN_RECIPE", "未知的宝石配方")

	# 检查指定供奉神座的合法性 (BUG-010: 彻底杜绝暗箱操作，必须由玩家明确指定供奉目标，严禁任何自动代选)
	var target_shrine_slot: int = -1
	if target_shrine_slot_or_curse is int:
		target_shrine_slot = target_shrine_slot_or_curse
	elif target_shrine_slot_or_curse is StringName or target_shrine_slot_or_curse is String:
		var target_name := StringName(target_shrine_slot_or_curse)
		for i in range(state.revival_shrine.size()):
			if state.revival_shrine[i] == target_name:
				target_shrine_slot = i
				break

	# 统计神殿中所有处于 REVIVED 态尚未解咒的神座索引
	var unpurified_slots: Array[int] = []
	for i in range(state.revival_shrine.size()):
		var et_id: StringName = state.revival_shrine[i]
		var et: EternalState = state.get_eternal(et_id)
		if et and et.status == EternalState.Status.REVIVED:
			unpurified_slots.append(i)

	if target_shrine_slot < 0:
		if unpurified_slots.size() > 1:
			return ValidationResult.failure(
				&"ERR_AMBIGUOUS_SHRINE_TARGET",
				"神殿中存在多位未解咒永恒者，必须由玩家明确指定供奉目标神座索引，杜绝默认替代"
			)
		return ValidationResult.failure(
			&"ERR_MANDATORY_SHRINE_TARGET",
			"制作宝石必须由玩家显式指定供奉解咒的目标永恒者，严禁自动代选"
		)

	if target_shrine_slot >= state.revival_shrine.size():
		return ValidationResult.failure(&"ERR_INVALID_SHRINE_TARGET", "目标神座尚未有永恒者入驻")
	var target_et_id: StringName = state.revival_shrine[target_shrine_slot]
	var target_et: EternalState = state.get_eternal(target_et_id)
	if target_et == null or target_et.status != EternalState.Status.REVIVED:
		return ValidationResult.failure(&"ERR_ALREADY_PURIFIED", "目标神座上的永恒者诅咒已被覆盖净化")

	return ValidationResult.success()

# 5. 校验传递卡牌行动
static func validate_give_card(
	state: GameState,
	from_seat_id: int,
	to_seat_id: int,
	card_instance_id: int,
	_extra_discard: int = -1
) -> ValidationResult:
	var from_player: PlayerState = state.get_player(from_seat_id)
	if from_player == null:
		return ValidationResult.failure(&"ERR_INVALID_SEAT", "源魔像席位无效: %d" % from_seat_id)

	if to_seat_id < 0 or to_seat_id >= state.players.size() or to_seat_id == from_seat_id:
		return ValidationResult.failure(&"ERR_INVALID_TARGET_SEAT", "目标席位无效或为自身")

	if not state.resources.can_spend_heart(1):
		return ValidationResult.failure(&"ERR_NO_HEART_AVAILABLE", "可用心心不足，传牌需消耗 1 颗心心")

	if not from_player.has_card_in_hand(card_instance_id):
		return ValidationResult.failure(&"ERR_CARD_NOT_IN_HAND", "所选卡牌不在手牌中")

	return ValidationResult.success()

# 6. 校验使用沟通圆片行动
static func validate_use_insight(state: GameState, seat_id: int) -> ValidationResult:
	var player: PlayerState = state.get_player(seat_id)
	if player == null:
		return ValidationResult.failure(&"ERR_INVALID_SEAT", "魔像席位无效: %d" % seat_id)

	if not player.can_use_insight():
		return ValidationResult.failure(&"ERR_NO_INSIGHT_AVAILABLE", "该魔像沟通圆片已用尽或牌库已空")

	return ValidationResult.success()

# 7. 生成当前席位的所有合法行动 (用于 UI 高亮及即刻判负裁定)
static func get_legal_actions(state: GameState, seat_id: int) -> Array[GameCommand]:
	var legal_actions: Array[GameCommand] = []

	# 若当前处于等待复苏神明选择挂起态，唯一合法的行动为 ChooseRevivalEternalCommand
	if state.phase == GameState.Phase.AWAITING_REVIVAL_CHOICE:
		if state.pending_revival_seat < 0 or state.pending_revival_seat == seat_id:
			for et_id in state.pending_revival_candidates:
				legal_actions.append(ChooseRevivalEternalCommand.new(state.pending_revival_row, et_id, seat_id))
		return legal_actions

	var player: PlayerState = state.get_player(seat_id)
	if player == null or player.hand.is_empty():
		return legal_actions

	var hand_cards: Array[int] = player.hand.duplicate()
	var hand_size: int = hand_cards.size()

	# --- 1. 枚举打出到场域行动 ---
	for card_id in hand_cards:
		for r in range(FieldState.ROWS_COUNT):
			if state.field.is_row_sealed(r):
				continue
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

	# --- 3. 枚举打出 A 组能力牌到关卡板块区 ---
	for card_id in hand_cards:
		var res_stage: ValidationResult = validate_play_stage_zone(state, seat_id, card_id)
		if res_stage.is_valid:
			legal_actions.append(PlayCardCommand.new(seat_id, card_id, PlayCardCommand.DestinationType.STAGE_ZONE))

	# --- 4. 枚举合成宝石行动 (若神殿有未解咒神明且有未用配方) ---
	if state.has_unpurified_eternal() and state.resources.jewel_count > 0:
		var target_slots: Array[int] = []
		for i in range(state.revival_shrine.size()):
			var et: EternalState = state.get_eternal(state.revival_shrine[i])
			if et and et.status == EternalState.Status.REVIVED:
				target_slots.append(i)

		for recipe_id in ALL_RECIPES:
			if state.used_recipes.has(recipe_id):
				continue

			# 根据配方需求数量枚举手牌组合并绑定目标神座
			for t_slot in target_slots:
				match recipe_id:
					RECIPE_5: # 1 张牌 (1 或 9)
						for i in range(hand_size):
							var ing: Array[int] = [hand_cards[i]]
							if validate_craft_jewel(state, seat_id, recipe_id, ing, t_slot).is_valid:
								legal_actions.append(CraftJewelCommand.new(seat_id, recipe_id, ing, t_slot))
					RECIPE_1, RECIPE_6: # 2 张牌
						if hand_size >= 2:
							for i in range(hand_size):
								for j in range(i + 1, hand_size):
									var ing: Array[int] = [hand_cards[i], hand_cards[j]]
									if validate_craft_jewel(state, seat_id, recipe_id, ing, t_slot).is_valid:
										legal_actions.append(CraftJewelCommand.new(seat_id, recipe_id, ing, t_slot))
					RECIPE_2, RECIPE_3, RECIPE_4, RECIPE_7, RECIPE_8: # 3 张牌
						if hand_size >= 3:
							for i in range(hand_size):
								for j in range(i + 1, hand_size):
									for k in range(j + 1, hand_size):
										var ing: Array[int] = [hand_cards[i], hand_cards[j], hand_cards[k]]
										if validate_craft_jewel(state, seat_id, recipe_id, ing, t_slot).is_valid:
											legal_actions.append(CraftJewelCommand.new(seat_id, recipe_id, ing, t_slot))

	# --- 5. 枚举传牌行动 ---
	if state.resources.can_spend_heart(1):
		for target_p in state.players:
			if target_p.seat_id != seat_id:
				for card_id in hand_cards:
					if validate_give_card(state, seat_id, target_p.seat_id, card_id).is_valid:
						legal_actions.append(GiveCardCommand.new(seat_id, target_p.seat_id, card_id))

	# --- 6. 枚举使用沟通圆片行动 (单人模式免费抽牌) ---
	if player.can_use_insight():
		legal_actions.append(UseInsightCommand.new(seat_id))

	return legal_actions
