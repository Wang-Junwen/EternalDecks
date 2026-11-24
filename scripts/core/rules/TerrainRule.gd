# 地形规则校验器 (继承 RefCounted，校验山脉、洞窟、草原、河畔、森林、湖泊与营地进阶规则)
class_name TerrainRule
extends RefCounted

## 统一地形规则校验主入口
## 参数:
##   state: 全局 GameState 引用
##   row: 场域行号 (0~2)
##   slot: 放置卡槽索引 (0~5)
##   incoming_card: 即将放置的新卡牌实例
##   prev_card: 左邻已有卡牌实例 (slot == 0 时为 null)
static func validate_terrain_rule(
	state: GameState,
	row: int,
	slot: int,
	incoming_card: CardInstance,
	prev_card: CardInstance = null
) -> ValidationResult:
	if incoming_card == null:
		return ValidationResult.failure(&"ERR_INVALID_CARD", "卡牌实例为空")

	# 【核心规则突变】：若该行该槽位已处于营地卡影响区，直接豁免原地形约束！
	if state != null and state.field != null and state.field.is_slot_under_camp_rule(row, slot):
		return ValidationResult.success()

	var terrain: StringName = state.field.get_row_terrain(row) if (state and state.field) else FieldState.TERRAIN_CAMP
	var in_num: int = incoming_card.get_effective_number()
	var prev_inferred_num: int = get_inferred_number_at_slot(state, row, slot - 1) if (slot > 0 and state != null) else (prev_card.get_effective_number() if prev_card else 0)

	match terrain:
		FieldState.TERRAIN_CAMP:
			# 营地：仅通用相邻互斥，无额外地形约束
			return ValidationResult.success()

		FieldState.TERRAIN_MOUNTAIN:
			# 山脉：严格升序 (首槽不限制，非首槽必须严格单调递增；R 牌出牌瞬间免检，但落地后推导为法定数值约束后续卡牌)
			if incoming_card.is_rare_wild():
				return ValidationResult.success()
			if slot > 0 and prev_card != null:
				if in_num <= prev_inferred_num:
					return ValidationResult.failure(
						&"ERR_MOUNTAIN_NOT_ASC",
						"违反山脉地形规则（必须递增）",
						"新放置卡牌数值必须严格大于左侧卡牌（当前需大于 %d）" % prev_inferred_num
					)

		FieldState.TERRAIN_CAVE:
			# 洞穴：严格降序 (首槽不限制，非首槽必须严格单调递减；R 牌出牌瞬间免检，但落地后推导为法定数值约束后续卡牌)
			if incoming_card.is_rare_wild():
				return ValidationResult.success()
			if slot > 0 and prev_card != null:
				if in_num >= prev_inferred_num:
					return ValidationResult.failure(
						&"ERR_CAVE_NOT_DESC",
						"违反洞穴地形规则（必须递减）",
						"新放置卡牌数值必须严格小于左侧卡牌（当前需小于 %d）" % prev_inferred_num
					)

		FieldState.TERRAIN_GRASSLAND:
			# 草原：严禁打出 5/6/7 (全槽位生效：首槽与后续槽均受限，R 牌万能免检)
			if not incoming_card.is_rare_wild() and in_num in [5, 6, 7]:
				return ValidationResult.failure(
					&"ERR_GRASSLAND_FORBIDDEN_NUM",
					"违反草原地形规则（严禁打出 5/6/7）",
					"草原只能打出编号为 1/2/3/4/8/9 的卡牌"
				)

		FieldState.TERRAIN_RIVERSIDE:
			# 河畔：仅限奇数 1/3/5/7/9 (全槽位生效：首槽与后续槽均受限，严禁偶数 2/4/6/8，R 牌万能免检)
			if not incoming_card.is_rare_wild() and in_num % 2 == 0:
				return ValidationResult.failure(
					&"ERR_RIVERSIDE_NOT_ODD",
					"违反河畔地形规则（仅限奇数）",
					"河畔只能打出编号为 1/3/5/7/9 的奇数卡牌"
				)

		FieldState.TERRAIN_FOREST:
			# 森林：相邻数值绝对差不得为 1 (首槽不校验，非首槽校验)
			if slot > 0 and prev_card != null:
				if not incoming_card.is_rare_wild() and not prev_card.is_rare_wild():
					var prev_num: int = prev_card.get_effective_number()
					if abs(in_num - prev_num) == 1:
						return ValidationResult.failure(
							&"ERR_FOREST_CONSECUTIVE_NUM",
							"违反森林地形规则（不得打出连续数字）",
							"相邻卡牌数值绝对差不得为 1"
						)

		FieldState.TERRAIN_LAKE:
			# 湖泊：按红->蓝->绿->黄顺时针五色环轮转打出卡牌
			return _validate_lake_color(state, row, slot, incoming_card, prev_card)

		FieldState.TERRAIN_VALLEY:
			# 山谷 (Valley)：仅限偶数 2/4/6/8 (全槽位生效：首槽与后续槽均受限，严禁奇数 1/3/5/7/9，R 牌万能免检)
			if not incoming_card.is_rare_wild() and in_num % 2 != 0:
				return ValidationResult.failure(
					&"ERR_VALLEY_NOT_EVEN",
					"违反山谷地形规则（仅限偶数）",
					"山谷只能打出编号为 2/4/6/8 的偶数卡牌"
				)

		FieldState.TERRAIN_DESERT:
			# 沙漠 (Desert)：相邻卡牌数值差必须严格为 1 (必须连续数字，首槽不校验，非首槽校验)
			if slot > 0 and prev_card != null:
				if not incoming_card.is_rare_wild() and not prev_card.is_rare_wild():
					var prev_num: int = prev_card.get_effective_number()
					if abs(in_num - prev_num) != 1:
						return ValidationResult.failure(
							&"ERR_DESERT_NOT_CONSECUTIVE",
							"违反沙漠地形规则（必须连续差 1）",
							"沙漠相邻卡牌数值差必须严格等于 1"
						)

		FieldState.TERRAIN_SWAMP:
			# 沼泽 (Swamp)：仅限数值 <= 5 (全槽位生效：首槽与后续槽均受限，严禁 6~9，R 牌万能免检)
			if not incoming_card.is_rare_wild() and in_num > 5:
				return ValidationResult.failure(
					&"ERR_SWAMP_EXCEED_FIVE",
					"违反沼泽地形规则（仅限数值 <= 5）",
					"沼泽只能打出编号为 1~5 的卡牌"
				)

	return ValidationResult.success()

# 兼容旧单测入口：校验指定行两张相邻卡牌的地形单调性
static func validate_terrain_monotonicity(
	row: int,
	prev_card: CardInstance,
	incoming_card: CardInstance
) -> ValidationResult:
	if prev_card == null or incoming_card == null:
		return ValidationResult.success()

	var prev_num: int = prev_card.get_effective_number()
	var in_num: int = incoming_card.get_effective_number()

	match row:
		FieldState.ROW_MOUNTAIN:
			if in_num <= prev_num:
				return ValidationResult.failure(
					&"ERR_MOUNTAIN_NOT_ASC",
					"违反山脉地形规则（必须递增）",
					"新放置卡牌的数值必须严格大于左侧卡牌"
				)
		FieldState.ROW_CAVE:
			if in_num >= prev_num:
				return ValidationResult.failure(
					&"ERR_CAVE_NOT_DESC",
					"违反洞穴地形规则（必须递减）",
					"新放置卡牌的数值必须严格小于左侧卡牌"
				)
		FieldState.ROW_CAMP:
			pass

	return ValidationResult.success()

# ==========================================
# 湖泊五色环顺时针轮转内部判定
# ==========================================

# 顺时针顺序有向转移：RED -> BLUE -> GREEN -> YELLOW -> RED
static func get_next_lake_color(c: CardDefinition.CardColor) -> CardDefinition.CardColor:
	match c:
		CardDefinition.CardColor.RED:
			return CardDefinition.CardColor.BLUE
		CardDefinition.CardColor.BLUE:
			return CardDefinition.CardColor.GREEN
		CardDefinition.CardColor.GREEN:
			return CardDefinition.CardColor.YELLOW
		CardDefinition.CardColor.YELLOW:
			return CardDefinition.CardColor.RED
		_:
			return CardDefinition.CardColor.NONE

# 判断卡牌是否具备万能通配属性 (紫色卡牌或稀有卡牌)
static func _card_matches_any_lake_color(card: CardInstance) -> bool:
	if card == null or card.definition == null:
		return false
	if card.definition.primary_color == CardDefinition.CardColor.PURPLE:
		return true
	if card.is_rare():
		return true
	return false

# 湖泊顺时针轮换校验
static func _validate_lake_color(
	state: GameState,
	row: int,
	slot: int,
	incoming_card: CardInstance,
	_prev_card: CardInstance
) -> ValidationResult:
	# 首槽打出任意合法颜色
	if slot == 0:
		return ValidationResult.success()

	# 紫色卡可通配替代任意颜色，R 牌具备万能花色
	if _card_matches_any_lake_color(incoming_card):
		return ValidationResult.success()

	# 计算当前 slot 所有允许的四主色目标集合
	var expected_colors: Array[CardDefinition.CardColor] = _get_expected_lake_colors(state, row, slot)
	if expected_colors.is_empty():
		return ValidationResult.success()

	# 检查 incoming_card 的颜色是否与 expected_colors 有交集
	var incoming_colors: Array[CardDefinition.CardColor] = PlacementValidator._get_card_colors(incoming_card)
	for col in incoming_colors:
		if expected_colors.has(col):
			return ValidationResult.success()

	return ValidationResult.failure(
		&"ERR_LAKE_COLOR_MISMATCH",
		"违反湖泊地形规则（必须按红➔蓝➔绿➔黄顺时针打出卡牌）",
		"所选卡牌颜色不符合当前顺时针轮换要求"
	)

# 根据场上已有卡牌推导当前槽位所有合法的四主色期望集合
static func _get_expected_lake_colors(
	state: GameState,
	row: int,
	target_slot: int
) -> Array[CardDefinition.CardColor]:
	if state == null or state.field == null or target_slot <= 0:
		return []

	var candidate_last_colors: Array[CardDefinition.CardColor] = []

	# 处理 slot 0
	var card_0_id: int = state.field.get_card_at(row, 0)
	var card_0: CardInstance = state.get_card(card_0_id)
	if card_0 == null:
		return []

	if _card_matches_any_lake_color(card_0):
		# slot 0 是紫卡或 R 牌，顺序未锁死，四个主色皆有可能作为有效起点
		candidate_last_colors = [
			CardDefinition.CardColor.RED,
			CardDefinition.CardColor.BLUE,
			CardDefinition.CardColor.GREEN,
			CardDefinition.CardColor.YELLOW
		]
	else:
		var c0_colors: Array[CardDefinition.CardColor] = PlacementValidator._get_card_colors(card_0)
		for c in c0_colors:
			if c in [CardDefinition.CardColor.RED, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.GREEN, CardDefinition.CardColor.YELLOW]:
				if not candidate_last_colors.has(c):
					candidate_last_colors.append(c)

	# 逐步推进到 target_slot - 1
	for s in range(1, target_slot):
		var cid: int = state.field.get_card_at(row, s)
		var cs: CardInstance = state.get_card(cid)
		if cs == null:
			break

		var next_candidates: Array[CardDefinition.CardColor] = []
		var cs_is_wild: bool = _card_matches_any_lake_color(cs)
		var cs_colors: Array[CardDefinition.CardColor] = PlacementValidator._get_card_colors(cs)

		for prev_c in candidate_last_colors:
			var expected_next: CardDefinition.CardColor = get_next_lake_color(prev_c)
			if expected_next == CardDefinition.CardColor.NONE:
				continue
			if cs_is_wild or cs_colors.has(expected_next):
				if not next_candidates.has(expected_next):
					next_candidates.append(expected_next)

		candidate_last_colors = next_candidates

	# 到达 target_slot，期望颜色为所有存活分支的 next_lake_color
	var expected_results: Array[CardDefinition.CardColor] = []
	for lc in candidate_last_colors:
		var nxt: CardDefinition.CardColor = get_next_lake_color(lc)
		if nxt != CardDefinition.CardColor.NONE and not expected_results.has(nxt):
			expected_results.append(nxt)

	return expected_results

## 推导指定插槽上卡牌落地后的法定代表数值 (R 牌万能推导)
static func get_inferred_number_at_slot(state: GameState, row: int, slot: int) -> int:
	if state == null or state.field == null or slot < 0:
		return 0
	var card_id: int = state.field.get_card_at(row, slot)
	if card_id == -1:
		return 0
	var card: CardInstance = state.get_card(card_id)
	if card == null:
		return 0
	if not card.is_rare_wild():
		return card.get_effective_number()

	# 卡牌是 R 牌，根据地形和前序上下文推导其落地数值
	var terrain: StringName = state.field.get_row_terrain(row)
	if terrain == FieldState.TERRAIN_MOUNTAIN:
		if slot == 0:
			return 1
		else:
			var prev_val: int = get_inferred_number_at_slot(state, row, slot - 1)
			return mini(prev_val + 1, 9)
	elif terrain == FieldState.TERRAIN_CAVE:
		if slot == 0:
			return 9
		else:
			var prev_val: int = get_inferred_number_at_slot(state, row, slot - 1)
			return maxi(prev_val - 1, 1)
	elif terrain == FieldState.TERRAIN_DESERT:
		if slot == 0:
			return 1
		else:
			var prev_val: int = get_inferred_number_at_slot(state, row, slot - 1)
			return prev_val + 1
	else:
		return card.get_effective_number()
