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

	# 6. 若不是首槽 (slot > 0)，验证与左邻卡牌的数值互斥、颜色互斥及地形规则
	if slot > 0:
		var prev_card_id: int = state.field.get_card_at(row, slot - 1)
		var prev_card: CardInstance = state.get_card(prev_card_id)
		if prev_card != null:
			# 6.1 相邻数值不可相同
			if incoming_card.get_effective_number() == prev_card.get_effective_number():
				return ValidationResult.failure(
					&"ERR_SAME_NUMBER_ADJACENT",
					"与左邻卡牌数字相同",
					"相邻卡牌数值不可重复，请更换其他数值卡牌"
				)

			# 6.2 相邻花色不可重叠 (交集不为空)
			if has_color_conflict(prev_card, incoming_card):
				return ValidationResult.failure(
					&"ERR_SAME_COLOR_ADJACENT",
					"与左邻卡牌颜色相同",
					"相邻卡牌花色不可相同，请更换其他颜色卡牌"
				)

			# 6.3 地形单调性 (山脉递增 / 洞穴递减)
			var terrain_res: ValidationResult = TerrainRule.validate_terrain_monotonicity(row, prev_card, incoming_card)
			if not terrain_res.is_valid:
				return terrain_res

	return ValidationResult.success()

# 判断两张卡牌是否存在颜色冲突 (花色集合是否有交集)
static func has_color_conflict(card_a: CardInstance, card_b: CardInstance) -> bool:
	if card_a == null or card_b == null or card_a.definition == null or card_b.definition == null:
		return false

	var colors_a: Array[CardDefinition.CardColor] = _get_card_colors(card_a)
	var colors_b: Array[CardDefinition.CardColor] = _get_card_colors(card_b)

	for c in colors_a:
		if c != CardDefinition.CardColor.NONE and colors_b.has(c):
			return true
	return false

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
