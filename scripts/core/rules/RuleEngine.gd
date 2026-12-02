# 组合式规则校验与合法行动决策引擎 (继承 RefCounted，无 UI 依赖，严格对齐官方说明书母本)
class_name RuleEngine
extends RefCounted

const ChooseRevivalEternalCommand = preload("res://scripts/core/commands/ChooseRevivalEternalCommand.gd")
const PlayCampRewardCommand = preload("res://scripts/core/commands/PlayCampRewardCommand.gd")
const MummyDrawStepCommand = preload("res://scripts/core/commands/MummyDrawStepCommand.gd")
const EndGhostDiscussionCommand = preload("res://scripts/core/commands/EndGhostDiscussionCommand.gd")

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

	if state != null and state.phase == GameState.Phase.AWAITING_PRESENTATION:
		return ValidationResult.failure(&"ERR_AWAITING_PRESENTATION", "动画结算中，请稍候")

	# 挂起态强约束：所有 AWAITING_* 挂起态只受理对应的专职命令
	if state != null and state.phase == GameState.Phase.AWAITING_REVIVAL_CHOICE and not (cmd is ChooseRevivalEternalCommand):
		return ValidationResult.failure(&"ERR_AWAITING_REVIVAL_CHOICE", "复苏神明选择中，请先选择要复苏的永恒者")
	if state != null and state.phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET and not (cmd is PlayCampRewardCommand):
		return ValidationResult.failure(&"ERR_AWAITING_CAMP_REWARD_TARGET", "营地奖励卡待放置中，请先选择目标行")
	if state != null and state.phase == GameState.Phase.AWAITING_MUMMY_DRAW and not (cmd is MummyDrawStepCommand):
		return ValidationResult.failure(&"ERR_AWAITING_MUMMY_DRAW", "木乃伊亡魂引渡抽牌中，请完成剩余抽牌操作")
	if state != null and state.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION and not (cmd is EndGhostDiscussionCommand):
		return ValidationResult.failure(&"ERR_AWAITING_GHOST_DISCUSSION", "幽灵全员手牌公开讨论中，请先结束讨论")

	if cmd is PlayCardCommand:
		var play_cmd: PlayCardCommand = cmd as PlayCardCommand
		match play_cmd.destination:
			PlayCardCommand.DestinationType.FIELD:
				return validate_play_field(state, play_cmd.seat_id, play_cmd.card_instance_id, play_cmd.field_row, play_cmd.field_slot)
			PlayCardCommand.DestinationType.RIVER:
				return validate_play_river(state, play_cmd.seat_id, play_cmd.card_instance_id)
			PlayCardCommand.DestinationType.STAGE_ZONE:
				return validate_play_stage_zone(state, play_cmd.seat_id, play_cmd.card_instance_id)
			PlayCardCommand.DestinationType.VORTEX:
				return validate_play_vortex(state, play_cmd)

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

	elif cmd is PlayCampRewardCommand:
		var camp_cmd: PlayCampRewardCommand = cmd as PlayCampRewardCommand
		return PlacementValidator.validate_camp_reward_placement(state, camp_cmd.seat_id, camp_cmd.target_row)

	elif cmd is MummyDrawStepCommand:
		return validate_mummy_draw_step(state, cmd as MummyDrawStepCommand)

	elif cmd is EndGhostDiscussionCommand:
		return validate_end_ghost_discussion(state, cmd as EndGhostDiscussionCommand)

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

	# 必须处于关卡 A
	if state.stage_id != &"STAGE_A_NATURE_STAR":
		return ValidationResult.failure(
			&"ERR_STAGE_ZONE_ONLY_STAGE_A",
			"当前非关卡 A，无法将能力卡打入关卡板块区",
			"非关卡 A 期间请将 A 组能力卡打入右侧弃牌区"
		)

	# 必须是 A 组能力卡牌
	if inst.definition.eternal_group != &"A" or inst.definition.card_type != CardDefinition.CardType.ABILITY:
		return ValidationResult.failure(
			&"ERR_NOT_STAGE_A_ABILITY",
			"该卡牌不是 A 组专属能力牌，无法打入关卡板块区",
			"仅凤凰、美人鱼、国王、妖精专属能力牌可在关卡 A 打入关卡区集星"
		)

	return ValidationResult.success()

# 3.5 校验将能力卡打入弃牌区 (VORTEX)
static func validate_play_vortex(
	state: GameState,
	cmd: PlayCardCommand
) -> ValidationResult:
	if cmd == null:
		return ValidationResult.failure(&"ERR_NULL_COMMAND", "命令不能为空")

	var player: PlayerState = state.get_player(cmd.seat_id)
	if player == null:
		return ValidationResult.failure(&"ERR_INVALID_SEAT", "魔像席位无效: %d" % cmd.seat_id)

	if not player.has_card_in_hand(cmd.card_instance_id):
		return ValidationResult.failure(&"ERR_CARD_NOT_IN_HAND", "所选卡牌不在当前魔像手牌中")

	var inst: CardInstance = state.get_card(cmd.card_instance_id)
	if inst == null or inst.definition == null:
		return ValidationResult.failure(&"ERR_INVALID_CARD", "卡牌不存在")

	if inst.definition.card_type != CardDefinition.CardType.ABILITY:
		return ValidationResult.failure(
			&"ERR_NOT_ABILITY_CARD",
			"只有专属能力卡可通过弃牌区通道生效",
			"普通数字卡或稀有卡请打入场地或河流"
		)

	# 关卡 A 期间严禁将 A 组能力卡打入弃牌区（必须打入关卡板块区集齐 3 张得星 6）
	if inst.definition.eternal_group == &"A" and state.stage_id == &"STAGE_A_NATURE_STAR":
		return ValidationResult.failure(
			&"ERR_STAGE_A_MUST_USE_STAGE_ZONE",
			"关卡 A 期间，A 组能力卡必须打入关卡板块区集星，不可打入弃牌区",
			"请点击右侧金色【★ 能力牌收集】槽位，或打入底部生命之河"
		)

	# 针对具体能力卡的规则合法性检验
	match inst.definition.ability_id:
		&"ABILITY_KRAKEN":
			if state.river_cards.is_empty():
				return ValidationResult.failure(
					&"ERR_RIVER_EMPTY",
					"生命之河当前无任何卡牌，克拉肯专属能力无法使用",
					"必须河流中至少有 1 张卡牌时方可发动捞牌"
				)
			if not cmd.ability_target_cards.is_empty():
				for cid in cmd.ability_target_cards:
					if not state.river_cards.has(cid):
						return ValidationResult.failure(&"ERR_TARGET_CARD_NOT_IN_RIVER", "选取的卡牌不在当前河流中")

		&"ABILITY_WITCH":
			if not state.has_unpurified_eternal():
				return ValidationResult.failure(
					&"ERR_NO_UNPURIFIED_ETERNAL",
					"神殿中无任何未供奉的复苏神明，女巫秘术炼成无法使用",
					"必须先复苏永恒者入驻神殿，方可使用免素材炼宝供奉"
				)
			if state.resources.jewel_count <= 0:
				return ValidationResult.failure(
					&"ERR_NO_JEWELS_LEFT",
					"工坊宝石储备已空，无法免费生成宝石"
				)
			if cmd.ability_recipe_id != &"":
				if cmd.ability_recipe_id == RECIPE_8:
					return ValidationResult.failure(
						&"ERR_RECIPE_FORBIDDEN",
						"女巫专属能力严禁选择配方 8 (1・5・9 奇迹合成)！"
					)
				if state.used_recipes.has(cmd.ability_recipe_id):
					return ValidationResult.failure(
						&"ERR_RECIPE_ALREADY_USED",
						"所选宝石配方已被使用过"
					)
			else:
				var avail := _get_available_witch_recipes(state)
				if avail.is_empty():
					return ValidationResult.failure(
						&"ERR_NO_AVAILABLE_RECIPES",
						"配方 1~7 已全部被使用完毕，女巫能力无法继续炼成"
					)

		&"ABILITY_MEDUSA":
			if not cmd.ability_target_cards.is_empty():
				for cid in cmd.ability_target_cards:
					if cid == cmd.card_instance_id or not state.vortex_cards.has(cid):
						return ValidationResult.failure(&"ERR_TARGET_NOT_IN_VORTEX", "选取的卡牌不在弃牌漩涡中")
					var cand_inst := state.get_card(cid)
					if cand_inst == null or not cand_inst.is_rare_wild():
						return ValidationResult.failure(&"ERR_TARGET_NOT_RARE_WILD", "美杜莎只能回收万能稀有神鹿卡 (R 牌)")

	return ValidationResult.success()

# 获取女巫可用的配方列表 (排除配方 8)
static func _get_available_witch_recipes(state: GameState) -> Array[StringName]:
	var list: Array[StringName] = []
	var candidates: Array[StringName] = [
		RECIPE_1, RECIPE_2, RECIPE_3, RECIPE_4,
		RECIPE_5, RECIPE_6, RECIPE_7
	]
	for r in candidates:
		if not state.used_recipes.has(r):
			list.append(r)
	return list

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

		RECIPE_3: # 3 同色牌 (支持 R 牌与双色卡)
			if cards.size() != 3:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 3 需要恰好 3 张手牌")
			var c0_list = _get_recipe_candidate_colors(cards[0])
			var c1_list = _get_recipe_candidate_colors(cards[1])
			var c2_list = _get_recipe_candidate_colors(cards[2])
			var match_found: bool = false
			for col in c0_list:
				if c1_list.has(col) and c2_list.has(col):
					match_found = true
					break
			if not match_found:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 3 要求 3 张卡牌能够匹配同一种颜色")

		RECIPE_4: # 3 不同色牌 (支持 R 牌与双色卡)
			if cards.size() != 3:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 4 需要恰好 3 张手牌")
			var c0_list = _get_recipe_candidate_colors(cards[0])
			var c1_list = _get_recipe_candidate_colors(cards[1])
			var c2_list = _get_recipe_candidate_colors(cards[2])
			var match_found: bool = false
			for col0 in c0_list:
				for col1 in c1_list:
					if col1 == col0:
						continue
					for col2 in c2_list:
						if col2 != col0 and col2 != col1:
							match_found = true
							break
					if match_found:
						break
				if match_found:
					break
			if not match_found:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 4 要求 3 张卡牌的颜色两两不同")

		RECIPE_5: # 数字为 1 或 9 (1 张，R 牌万能匹配)
			if cards.size() != 1:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 5 需要恰好 1 张手牌")
			if not cards[0].is_rare_wild():
				var n: int = cards[0].get_effective_number()
				if n != 1 and n != 9:
					return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 5 要求卡牌数值为 1 或 9")

		RECIPE_6: # 2 同数字牌 (支持 R 牌)
			if cards.size() != 2:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 6 需要恰好 2 张手牌")
			var wild_count_6: int = 0
			var normal_nums_6: Array[int] = []
			for c in cards:
				if c.is_rare_wild():
					wild_count_6 += 1
				else:
					normal_nums_6.append(c.get_effective_number())
			if wild_count_6 == 0 and normal_nums_6[0] != normal_nums_6[1]:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 6 要求 2 张卡牌的数值必须相同")

		RECIPE_7: # 3 同数字牌 (支持 R 牌)
			if cards.size() != 3:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 7 需要恰好 3 张手牌")
			var wild_count_7: int = 0
			var normal_nums_7: Array[int] = []
			for c in cards:
				if c.is_rare_wild():
					wild_count_7 += 1
				else:
					normal_nums_7.append(c.get_effective_number())
			if normal_nums_7.size() >= 2:
				var base_num: int = normal_nums_7[0]
				for num in normal_nums_7:
					if num != base_num:
						return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 7 要求 3 张卡牌的数值必须完全相同")

		RECIPE_8: # 1・5・9 牌 (达成同时得星 4，支持 R 牌万能通配)
			if cards.size() != 3:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 8 需要恰好 3 张手牌")
			var needed: Array[int] = [1, 5, 9]
			var wild_count_8: int = 0
			var mismatch_8: bool = false
			for c in cards:
				if c.is_rare_wild():
					wild_count_8 += 1
				else:
					var n: int = c.get_effective_number()
					if needed.has(n):
						needed.erase(n)
					else:
						mismatch_8 = true
						break
			if mismatch_8 or needed.size() != wild_count_8:
				return ValidationResult.failure(&"ERR_RECIPE_MISMATCH", "配方 8 要求卡牌数值恰好为 1、5、9 (允许 R 牌万能替代)")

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

# 6.1 校验木乃伊单步选库抽牌命令
static func validate_mummy_draw_step(state: GameState, cmd: MummyDrawStepCommand) -> ValidationResult:
	if cmd == null:
		return ValidationResult.failure(&"ERR_NULL_COMMAND", "木乃伊抽牌命令不能为空")

	if state.phase != GameState.Phase.AWAITING_MUMMY_DRAW:
		return ValidationResult.failure(&"ERR_NOT_IN_MUMMY_DRAW_PHASE", "当前非木乃伊逐张选库抽牌阶段")

	if cmd.seat_id != state.pending_mummy_seat:
		return ValidationResult.failure(
			&"ERR_WRONG_SEAT",
			"非触发木乃伊能力卡的玩家无法执行抽牌: 期望席位 %d, 实际提交席位 %d" % [state.pending_mummy_seat, cmd.seat_id]
		)

	var target_player: PlayerState = state.get_player(cmd.target_seat_id)
	if target_player == null or target_player.draw_pile.is_empty():
		return ValidationResult.failure(&"ERR_TARGET_DECK_EMPTY", "目标席位牌库已空或无效，请选择其他有余牌的席位")

	return ValidationResult.success()

# 6.2 校验多人模式幽灵结束公开讨论命令
static func validate_end_ghost_discussion(state: GameState, cmd: EndGhostDiscussionCommand) -> ValidationResult:
	if cmd == null:
		return ValidationResult.failure(&"ERR_NULL_COMMAND", "结束幽灵讨论命令不能为空")

	if state.phase != GameState.Phase.AWAITING_GHOST_DISCUSSION:
		return ValidationResult.failure(&"ERR_NOT_IN_GHOST_DISCUSSION_PHASE", "当前非幽灵全员手牌公开讨论阶段")

	if cmd.seat_id != state.pending_ghost_seat:
		return ValidationResult.failure(
			&"ERR_WRONG_SEAT",
			"非触发幽灵能力卡的玩家无法结束讨论: 期望席位 %d, 实际提交席位 %d" % [state.pending_ghost_seat, cmd.seat_id]
		)

	return ValidationResult.success()

# 7. 生成当前席位的所有合法行动 (用于 UI 高亮及即刻判负裁定)
static func get_legal_actions(state: GameState, seat_id: int) -> Array[GameCommand]:
	var legal_actions: Array[GameCommand] = []

	# 若当前处于等待表现层动画挂起态，不允许任何新操作
	if state.phase == GameState.Phase.AWAITING_PRESENTATION:
		return legal_actions

	# 若当前处于等待复苏神明选择挂起态，唯一合法的行动为 ChooseRevivalEternalCommand
	if state.phase == GameState.Phase.AWAITING_REVIVAL_CHOICE:
		if state.pending_revival_seat < 0 or state.pending_revival_seat == seat_id:
			for et_id in state.pending_revival_candidates:
				legal_actions.append(ChooseRevivalEternalCommand.new(state.pending_revival_row, et_id, seat_id))
		return legal_actions

	# 若当前处于等待营地奖励卡放置挂起态，唯一合法的行动为 PlayCampRewardCommand
	if state.phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
		if state.pending_camp_reward_seat < 0 or state.pending_camp_reward_seat == seat_id:
			for r in range(FieldState.ROWS_COUNT):
				if PlacementValidator.validate_camp_reward_placement(state, seat_id, r).is_valid:
					legal_actions.append(PlayCampRewardCommand.new(seat_id, r))
		return legal_actions

	# 若当前处于木乃伊逐张选库抽牌挂起态，仅返回所有牌库非空席位对应的 MummyDrawStepCommand
	if state.phase == GameState.Phase.AWAITING_MUMMY_DRAW:
		if state.pending_mummy_seat < 0 or state.pending_mummy_seat == seat_id:
			for p in state.players:
				if not p.draw_pile.is_empty():
					legal_actions.append(MummyDrawStepCommand.new(seat_id, p.seat_id))
		return legal_actions

	# 若当前处于多人模式幽灵公开讨论挂起态，唯一合法的行动为 EndGhostDiscussionCommand
	if state.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION:
		if state.pending_ghost_seat < 0 or state.pending_ghost_seat == seat_id:
			legal_actions.append(EndGhostDiscussionCommand.new(state.pending_ghost_seat))
		return legal_actions

	var player: PlayerState = state.get_player(seat_id)
	if player == null or player.hand.is_empty():
		return legal_actions

	var hand_cards: Array[int] = player.hand.duplicate()
	var hand_size: int = hand_cards.size()

	# --- 1. 枚举打出到场域行动 ---
	for card_id in hand_cards:
		var c_inst: CardInstance = state.get_card(card_id)
		if c_inst and c_inst.definition and c_inst.definition.ability_id == &"ABILITY_MINOTAUR":
			for r in range(FieldState.ROWS_COUNT):
				if state.field.is_row_sealed(r):
					continue
				var cap: int = state.field.get_row_capacity(r)
				for slot in range(cap):
					if state.field.get_card_at(r, slot) != -1:
						var res_mino: ValidationResult = validate_play_field(state, seat_id, card_id, r, slot)
						if res_mino.is_valid:
							legal_actions.append(PlayCardCommand.new(seat_id, card_id, PlayCardCommand.DestinationType.FIELD, r, slot))
		else:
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

	# --- 3.5 枚举打出能力牌到弃牌区 (VORTEX) ---
	for card_id in hand_cards:
		var inst: CardInstance = state.get_card(card_id)
		if inst and inst.definition and inst.definition.card_type == CardDefinition.CardType.ABILITY:
			# 米诺陶打场地置换，不在弃牌区枚举
			if inst.definition.ability_id == &"ABILITY_MINOTAUR":
				continue

			# A 组能力牌在关卡 A 期间已优先枚举到 STAGE_ZONE，非关卡 A 期间枚举到 VORTEX
			if inst.definition.eternal_group == &"A":
				if state.stage_id != &"STAGE_A_NATURE_STAR":
					var cmd_ab = PlayCardCommand.new(seat_id, card_id, PlayCardCommand.DestinationType.VORTEX)
					if validate_play_vortex(state, cmd_ab).is_valid:
						legal_actions.append(cmd_ab)
				continue

			# B / C 组能力卡打出到弃牌区
			var cmd_vortex = PlayCardCommand.new(seat_id, card_id, PlayCardCommand.DestinationType.VORTEX)
			if inst.definition.ability_id == &"ABILITY_WITCH":
				var avail_recipes = _get_available_witch_recipes(state)
				if not avail_recipes.is_empty():
					cmd_vortex.ability_recipe_id = avail_recipes[0]
			elif inst.definition.ability_id == &"ABILITY_KRAKEN":
				var take_count: int = mini(2, state.river_cards.size())
				for i in range(take_count):
					cmd_vortex.ability_target_cards.append(state.river_cards[i])

			var res_vortex: ValidationResult = validate_play_vortex(state, cmd_vortex)
			if res_vortex.is_valid:
				legal_actions.append(cmd_vortex)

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

# 获取卡牌在配方合成中所有可用候选颜色 (支持 R 牌五色通配与双色卡双候选)
static func _get_recipe_candidate_colors(card: CardInstance) -> Array[CardDefinition.CardColor]:
	if card == null or card.definition == null:
		return []
	if card.is_rare_wild():
		return [
			CardDefinition.CardColor.RED,
			CardDefinition.CardColor.BLUE,
			CardDefinition.CardColor.GREEN,
			CardDefinition.CardColor.YELLOW,
			CardDefinition.CardColor.PURPLE
		]
	var res: Array[CardDefinition.CardColor] = []
	if card.definition.primary_color != CardDefinition.CardColor.NONE:
		res.append(card.definition.primary_color)
	if card.definition.secondary_color != CardDefinition.CardColor.NONE and not res.has(card.definition.secondary_color):
		res.append(card.definition.secondary_color)
	for mod in card.modifiers:
		if mod.modifier_type == CardModifier.ModifierType.ADD_COLOR:
			var col: CardDefinition.CardColor = mod.int_param as CardDefinition.CardColor
			if not res.has(col):
				res.append(col)
	return res
