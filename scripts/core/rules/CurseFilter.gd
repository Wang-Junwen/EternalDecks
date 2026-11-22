# 诅咒限制过滤器 (继承 RefCounted，根据神殿中当前激活的 ▲ 诅咒过滤非法出牌)
class_name CurseFilter
extends RefCounted

# 兼容常量
const CURSE_PHOENIX_EVEN: StringName = &"CURSE_PHOENIX_EVEN"
const CURSE_MEDUSA_GREEN: StringName = &"CURSE_MEDUSA_GREEN"
const CURSE_SKELETON_GIVE_TAX: StringName = &"CURSE_SKELETON_GIVE_TAX"

# 校验向场域放置卡牌是否受神殿中任意已激活的永恒者诅咒限制
static func validate_field_card(state: GameState, incoming_card: CardInstance) -> ValidationResult:
	if incoming_card == null or incoming_card.definition == null:
		return ValidationResult.failure(&"ERR_INVALID_CARD", "卡牌实例不存在")

	var def: CardDefinition = incoming_card.definition
	var eff_num: int = incoming_card.get_effective_number()

	# 遍历所有永恒者，检测已复苏 (REVIVED) 且尚未被宝石覆盖供奉的诅咒
	for et_id in state.eternals:
		var et: EternalState = state.eternals[et_id]
		if not et.is_curse_active():
			continue

		# 1. 检查禁止数字 (如 凤凰 1, 美人鱼 4, 国王 6, 幽灵 5/7, 骷髅 2/8)
		if not et.forbidden_numbers.is_empty() and et.forbidden_numbers.has(eff_num):
			return ValidationResult.failure(
				&"ERR_CURSE_FORBIDDEN_NUMBER",
				"受到 %s 的诅咒限制（禁止在场域出数字 %d）" % [et.eternal_name, eff_num],
				"当前禁止向场域放置该数字，请使用宝石供奉解咒"
			)

		# 2. 检查女巫诅咒：禁止打出稀有卡牌 (R 牌)
		if et.forbid_rare_cards and incoming_card.is_rare():
			return ValidationResult.failure(
				&"ERR_CURSE_FORBIDDEN_RARE",
				"受到女巫的诅咒限制（场地区域禁止打出稀有卡牌）",
				"请先使用宝石供奉女巫神座解除限制"
			)

		# 3. 检查美杜莎诅咒：禁止打出红色与红绿双色卡
		if et.eternal_id == &"ET_MEDUSA":
			if def.primary_color == CardDefinition.CardColor.RED or def.is_red_green_dual():
				return ValidationResult.failure(
					&"ERR_CURSE_FORBIDDEN_COLOR",
					"受到美杜莎的诅咒限制（禁止打出红色与红绿双色卡）",
					"请先使用宝石供奉美杜莎神座解除限制"
				)

		# 4. 检查米诺陶诅咒：禁止打出蓝色与蓝黄双色卡
		if et.eternal_id == &"ET_MINOTAUR":
			if def.primary_color == CardDefinition.CardColor.BLUE or def.is_blue_yellow_dual():
				return ValidationResult.failure(
					&"ERR_CURSE_FORBIDDEN_COLOR",
					"受到米诺陶的诅咒限制（禁止打出蓝色与蓝黄双色卡）",
					"请先使用宝石供奉米诺陶神座解除限制"
				)

		# 5. 检查克拉肯诅咒：禁止打出绿色与红绿双色卡
		if et.eternal_id == &"ET_KRAKEN":
			if def.primary_color == CardDefinition.CardColor.GREEN or def.is_red_green_dual():
				return ValidationResult.failure(
					&"ERR_CURSE_FORBIDDEN_COLOR",
					"受到克拉肯的诅咒限制（禁止打出绿色与红绿双色卡）",
					"请先使用宝石供奉克拉肯神座解除限制"
				)

		# 6. 检查木乃伊诅咒：禁止打出黄色与蓝黄双色卡 (BUG-021)
		if et.eternal_id == &"ET_MUMMY" or et.eternal_id == &"C-4":
			if def.primary_color == CardDefinition.CardColor.YELLOW or def.is_blue_yellow_dual():
				return ValidationResult.failure(
					&"ERR_CURSE_FORBIDDEN_COLOR",
					"受到木乃伊的诅咒限制（禁止打出黄色与蓝黄双色卡）",
					"请先使用宝石供奉木乃伊神座解除限制"
				)

		# 7. 检查吸血鬼诅咒：禁止打出紫色卡牌 (BUG-021)
		if et.eternal_id == &"ET_VAMPIRE" or et.eternal_id == &"B-4":
			if def.primary_color == CardDefinition.CardColor.PURPLE:
				return ValidationResult.failure(
					&"ERR_CURSE_FORBIDDEN_COLOR",
					"受到吸血鬼的诅咒限制（禁止打出紫色卡牌）",
					"请先使用宝石供奉吸血鬼神座解除限制"
				)

		# 8. 通用 forbidden_colors 属性防御
		if not et.forbidden_colors.is_empty():
			for fc in et.forbidden_colors:
				var fc_str: String = str(fc).to_lower()
				if fc_str == "yellow" and (def.primary_color == CardDefinition.CardColor.YELLOW or def.is_blue_yellow_dual()):
					return ValidationResult.failure(
						&"ERR_CURSE_FORBIDDEN_COLOR",
						"受到 %s 的诅咒限制（禁止打出黄色与蓝黄双色卡）" % et.eternal_name,
						"请先使用宝石供奉解咒"
					)
				elif fc_str == "purple" and def.primary_color == CardDefinition.CardColor.PURPLE:
					return ValidationResult.failure(
						&"ERR_CURSE_FORBIDDEN_COLOR",
						"受到 %s 的诅咒限制（禁止打出紫色卡牌）" % et.eternal_name,
						"请先使用宝石供奉解咒"
					)

	return ValidationResult.success()
