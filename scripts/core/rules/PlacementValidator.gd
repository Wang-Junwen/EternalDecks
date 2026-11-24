# 场域卡牌放置验证器 (继承 RefCounted，检查石门封印、最左空位、相邻数值与花色互斥、地形单调性与诅咒)
class_name PlacementValidator
extends RefCounted

# 验证向场域放置卡牌的全部官方规则
static func validate_placement(
	state: GameState,
	seat_id: int,
	card_instance_id: int,
	row: int,
	slot: int
) -> ValidationResult:
	var player: PlayerState = state.get_player(seat_id)
	if player == null:
		return ValidationResult.failure(&"ERR_INVALID_SEAT", "魔像席位无效: %d" % seat_id)

	# 1. 验证卡牌是否在当前席位手牌中
	if not player.has_card_in_hand(card_instance_id):
		return ValidationResult.failure(
			&"ERR_CARD_NOT_IN_HAND",
			"所选卡牌不在当前魔像手牌中",
			"请从当前激活席位的高亮手牌中选择"
		)

	var incoming_card: CardInstance = state.get_card(card_instance_id)
	if incoming_card == null:
		return ValidationResult.failure(&"ERR_INVALID_CARD", "卡牌实例不存在")

	# 1.4 若为米诺陶专属能力卡，官方母本允许与场上已有卡牌置换 (留场视为 Wild R 牌)
	if incoming_card.definition and incoming_card.definition.ability_id == &"ABILITY_MINOTAUR":
		return validate_minotaur_swap(state, seat_id, card_instance_id, row, slot)

	# 1.5 验证卡牌类型 (官方规则 6.1: 只有数字牌、双色牌或稀有牌可打入场地，能力牌严禁放入场地卡槽)
	if incoming_card.definition == null \
		or (incoming_card.definition.card_type != CardDefinition.CardType.NUMBER \
		and incoming_card.definition.card_type != CardDefinition.CardType.DUAL_COLOR \
		and not incoming_card.is_rare_wild()):
		return ValidationResult.failure(
			&"ERR_INVALID_CARD_TYPE",
			"只有数字牌、双色牌或稀有牌可打入场地，能力牌严禁放入场地卡槽！",
			"能力牌请打入关卡板块区或弃置区"
		)

	# 2. 验证行与插槽边界
	if row < 0 or row >= FieldState.ROWS_COUNT:
		return ValidationResult.failure(&"ERR_INVALID_ROW", "无效的场域行号: %d" % row)

	var capacity: int = state.field.get_row_capacity(row)
	if slot < 0 or slot >= capacity:
		return ValidationResult.failure(
			&"ERR_INVALID_SLOT",
			"无效的插槽序号: %d (当前行可用卡槽为 %d 格)" % [slot, capacity],
			"请放置在当前行开放的有效插槽范围内"
		)

	# 3. 验证该行是否已被永久封印 (第 4 回封门时序 C-03)
	if state.field.is_row_sealed(row):
		return ValidationResult.failure(
			&"ERR_ROW_SEALED",
			"该行已被玄武岩石门永久封印锁死，无法继续放置卡牌",
			"请选择其他未封印的行放置"
		)

	# 4. 验证是否为当前行最左侧的空位 (不可跳格)
	var expected_slot: int = state.field.get_first_empty_slot(row)
	if expected_slot == -1:
		return ValidationResult.failure(&"ERR_ROW_FULL", "当前行已完全放满，无法继续放置")

	if slot != expected_slot:
		return ValidationResult.failure(
			&"ERR_NOT_LEFTMOST",
			"未放置于当前行最左侧的空位",
			"必须紧随左侧已有卡牌后方连续放置，不可跳格"
		)

	# 5. 验证神殿激活诅咒约束
	var curse_res: ValidationResult = CurseFilter.validate_field_card(state, incoming_card)
	if not curse_res.is_valid:
		return curse_res

	# 6. 地形规则校验 (全槽位生效：草原禁 5/6/7、河畔仅限奇数；非首槽校验山脉升序、洞穴降序、森林非连续、湖泊顺时针轮转)
	var prev_card: CardInstance = null
	if slot > 0:
		var prev_card_id: int = state.field.get_card_at(row, slot - 1)
		prev_card = state.get_card(prev_card_id)

	var terrain_res: ValidationResult = TerrainRule.validate_terrain_rule(state, row, slot, incoming_card, prev_card)
	if not terrain_res.is_valid:
		return terrain_res

	# 7. 若不是首槽 (slot > 0)，验证与左邻卡牌的数值互斥与颜色互斥铁律
	if slot > 0 and prev_card != null:
		# 7.1 相邻数值不可相同 (万能 R 牌或营地卡豁免)
		if not incoming_card.is_rare_wild() and not prev_card.is_rare_wild() and not prev_card.is_camp_reward() and not incoming_card.is_camp_reward():
			if incoming_card.get_effective_number() == prev_card.get_effective_number():
				return ValidationResult.failure(
					&"ERR_SAME_NUMBER_ADJACENT",
					"与左邻卡牌数字相同",
					"相邻卡牌数值不可重复，请更换其他数值卡牌"
				)

		# 7.2 相邻花色不可重叠 (接触边缘颜色不可相同，支持双色卡旋转边缘对调与 R 牌通配)
		if has_color_conflict(prev_card, incoming_card):
			return ValidationResult.failure(
				&"ERR_SAME_COLOR_ADJACENT",
				"与左邻卡牌颜色相同",
				"相邻卡牌接触边缘花色不可相同，请更换其他颜色卡牌或旋转卡牌"
			)

	return ValidationResult.success()

# 验证即时营地卡放置 (Task #81)
static func validate_camp_reward_placement(
	state: GameState,
	seat_id: int,
	target_row: int
) -> ValidationResult:
	if state.pending_camp_reward_card_id == -1:
		return ValidationResult.failure(&"ERR_NO_PENDING_CAMP", "当前没有待放置的营地奖励卡")
	if seat_id != -1 and state.pending_camp_reward_seat != -1 and seat_id != state.pending_camp_reward_seat:
		return ValidationResult.failure(&"ERR_NOT_ACTIVE_SEAT", "非当前营地卡获得者操作")
	if target_row < 0 or target_row >= FieldState.ROWS_COUNT:
		return ValidationResult.failure(&"ERR_INVALID_ROW", "无效的场域行号")
	if target_row == FieldState.ROW_MOUNTAIN:
		return ValidationResult.failure(&"ERR_CANNOT_PLACE_MOUNTAIN", "营地卡只能打入另外两行之一")
	if state.field.is_row_sealed(target_row):
		return ValidationResult.failure(&"ERR_ROW_SEALED", "目标行已封印，无法设立营地")
	if state.field.is_row_full(target_row):
		return ValidationResult.failure(&"ERR_ROW_FULL", "目标行已满，无法打入营地卡")
	return ValidationResult.success()

# 判断两张水平相邻卡牌是否存在接触边缘颜色冲突 (左卡右边缘 vs 右卡左边缘)
static func has_color_conflict(left_card: CardInstance, right_card: CardInstance) -> bool:
	if left_card == null or right_card == null or left_card.definition == null or right_card.definition == null:
		return false

	# 万能稀有神鹿卡 (R 牌) 与营地卡通配一切颜色，绝不产生边缘颜色冲突
	if left_card.is_rare_wild() or right_card.is_rare_wild() or left_card.is_camp_reward() or right_card.is_camp_reward():
		return false

	var left_edge: CardDefinition.CardColor = left_card.get_right_color()
	var right_edge: CardDefinition.CardColor = right_card.get_left_color()

	if left_edge == CardDefinition.CardColor.NONE or right_edge == CardDefinition.CardColor.NONE:
		return false

	return left_edge == right_edge

# 提取卡牌包含的所有颜色集合
static func _get_card_colors(card: CardInstance) -> Array[CardDefinition.CardColor]:
	var result: Array[CardDefinition.CardColor] = []
	if card.definition.primary_color != CardDefinition.CardColor.NONE:
		result.append(card.definition.primary_color)
	if card.definition.secondary_color != CardDefinition.CardColor.NONE and not result.has(card.definition.secondary_color):
		result.append(card.definition.secondary_color)
	for mod in card.modifiers:
		if mod.modifier_type == CardModifier.ModifierType.ADD_COLOR:
			var col: CardDefinition.CardColor = mod.int_param as CardDefinition.CardColor
			if not result.has(col):
				result.append(col)
	return result

# 验证米诺陶专属能力卡与场上已有卡牌置换 (母本规则：置换后米诺陶留场视作 Wild R 牌，原卡回手)
static func validate_minotaur_swap(
	state: GameState,
	seat_id: int,
	card_instance_id: int,
	row: int,
	slot: int
) -> ValidationResult:
	var player: PlayerState = state.get_player(seat_id)
	if player == null:
		return ValidationResult.failure(&"ERR_INVALID_SEAT", "魔像席位无效: %d" % seat_id)

	if not player.has_card_in_hand(card_instance_id):
		return ValidationResult.failure(&"ERR_CARD_NOT_IN_HAND", "所选卡牌不在当前魔像手牌中")

	var incoming_card: CardInstance = state.get_card(card_instance_id)
	if incoming_card == null or incoming_card.definition == null or incoming_card.definition.ability_id != &"ABILITY_MINOTAUR":
		return ValidationResult.failure(&"ERR_NOT_MINOTAUR_ABILITY", "仅米诺陶专属能力卡可与场上卡牌交换")

	if row < 0 or row >= FieldState.ROWS_COUNT:
		return ValidationResult.failure(&"ERR_INVALID_ROW", "无效的场域行号: %d" % row)

	if state.field.is_row_sealed(row):
		return ValidationResult.failure(&"ERR_ROW_SEALED", "该行已被玄武岩石门永久封印锁死，无法置换卡牌")

	var capacity: int = state.field.get_row_capacity(row)
	if slot < 0 or slot >= capacity:
		return ValidationResult.failure(&"ERR_INVALID_SLOT", "无效的插槽序号: %d" % slot)

	var target_card_id: int = state.field.get_card_at(row, slot)
	if target_card_id == -1:
		return ValidationResult.failure(&"ERR_NO_CARD_TO_SWAP", "目标插槽为空，米诺陶能力卡只能与已有卡牌置换")

	var target_card: CardInstance = state.get_card(target_card_id)
	if target_card != null and target_card.is_camp_reward():
		return ValidationResult.failure(&"ERR_MINOTAUR_CANNOT_SWAP_CAMP", "米诺陶能力卡严禁与营地奖励卡进行置换！")

	return ValidationResult.success()
