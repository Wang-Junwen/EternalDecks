# 地形规则校验器 (继承 RefCounted，校验山脉递增、洞窟递减与营地基础规则)
class_name TerrainRule
extends RefCounted

# 校验指定行两张相邻卡牌的地形单调性
# 参数:
#   row: 场域行号 (0: Mountain, 1: Cave, 2: Camp)
#   prev_card: 左邻已有卡牌实例
#   incoming_card: 即将放置的新卡牌实例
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
			# 山脉：严格递增 (in_num > prev_num)
			if in_num <= prev_num:
				return ValidationResult.failure(
					&"ERR_MOUNTAIN_NOT_ASC",
					"违反山脉地形规则（必须递增）",
					"新放置卡牌的数值必须严格大于左侧卡牌"
				)
		FieldState.ROW_CAVE:
			# 洞窟：严格递减 (in_num < prev_num)
			if in_num >= prev_num:
				return ValidationResult.failure(
					&"ERR_CAVE_NOT_DESC",
					"违反洞窟地形规则（必须递减）",
					"新放置卡牌的数值必须严格小于左侧卡牌"
				)
		FieldState.ROW_CAMP:
			# 营地：无单调性要求
			pass

	return ValidationResult.success()
