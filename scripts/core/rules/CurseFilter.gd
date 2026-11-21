# 诅咒限制过滤器 (继承 RefCounted，根据当前激活的 Curse 过滤非法行动)
class_name CurseFilter
extends RefCounted

const CURSE_PHOENIX_EVEN: StringName = &"CURSE_PHOENIX_EVEN"
const CURSE_SKELETON_GIVE_TAX: StringName = &"CURSE_SKELETON_GIVE_TAX"
const CURSE_MEDUSA_GREEN: StringName = &"CURSE_MEDUSA_GREEN"

# 校验向场域放置卡牌是否受当前诅咒限制
static func validate_field_card(state: GameState, incoming_card: CardInstance) -> ValidationResult:
	if incoming_card == null:
		return ValidationResult.failure(&"ERR_INVALID_CARD", "卡牌实例不存在")

	# 1. 检查凤凰诅咒：禁止向场域放置偶数卡牌
	if state.is_curse_active(CURSE_PHOENIX_EVEN):
		var eff_num: int = incoming_card.get_effective_number()
		# 0 为能力牌等特殊牌，非正奇数；如果数值 > 0 且为偶数，则触发限制
		if eff_num > 0 and (eff_num % 2 == 0):
			return ValidationResult.failure(
				&"ERR_CURSE_PHOENIX_EVEN",
				"受到凤凰诅咒（灰烬禁制）限制",
				"当前禁止向场域放置任何偶数卡牌，请使用宝石安抚诅咒"
			)

	# 2. 检查美杜莎诅咒：禁止向场域放置绿色卡牌
	if state.is_curse_active(CURSE_MEDUSA_GREEN):
		if incoming_card.has_color(CardDefinition.CardColor.GREEN):
			return ValidationResult.failure(
				&"ERR_CURSE_MEDUSA_GREEN",
				"受到美杜莎诅咒（石化凝视）限制",
				"当前禁止向场域放置任何绿色卡牌，请使用宝石安抚诅咒"
			)

	return ValidationResult.success()

# 校验传牌行动是否满足骷髅诅咒额外弃牌要求
static func validate_give_action(
	state: GameState,
	extra_discard_id: int,
	hand_cards: Array[int],
	given_card_id: int
) -> ValidationResult:
	if not state.is_curse_active(CURSE_SKELETON_GIVE_TAX):
		return ValidationResult.success()

	# 激活骨冢重压：必须指定额外 1 张手牌弃入河流
	if extra_discard_id == -1:
		return ValidationResult.failure(
			&"ERR_CURSE_SKELETON_TAX_MISSING",
			"受到骷髅诅咒（骨冢重压）限制",
			"传牌必须额外指定 1 张手牌弃入河流"
		)

	if extra_discard_id == given_card_id:
		return ValidationResult.failure(
			&"ERR_CURSE_SKELETON_TAX_INVALID",
			"额外弃牌不能是被传递的同一张卡牌",
			"请选择手牌中不同的卡牌作为额外弃牌"
		)

	if not hand_cards.has(extra_discard_id):
		return ValidationResult.failure(
			&"ERR_CARD_NOT_IN_HAND",
			"额外弃置的卡牌不在当前席位手牌中",
			"请从当前手牌中选择用于支付诅咒的卡牌"
		)

	return ValidationResult.success()
