# 卡牌静态工厂 (统一生成特殊规则卡牌定义)
class_name CardFactory
extends RefCounted

static var _camp_reward_def: CardDefinition = null

## 获取山脉第 4 回专属营地奖励卡定义（优先加载真实 .tres 资产）
static func get_camp_reward_definition() -> CardDefinition:
	var loaded := CardDatabase.get_card_def(CardDefinition.CAMP_REWARD_DEF_ID)
	if loaded != null:
		return loaded
	if _camp_reward_def == null:
		_camp_reward_def = CardDefinition.new()
		_camp_reward_def.card_id = CardDefinition.CAMP_REWARD_DEF_ID
		_camp_reward_def.card_type = CardDefinition.CardType.CAMP_REWARD
		_camp_reward_def.rarity = CardDefinition.Rarity.SPECIAL
		_camp_reward_def.number_value = 0
		_camp_reward_def.primary_color = CardDefinition.CardColor.NONE
		_camp_reward_def.secondary_color = CardDefinition.CardColor.NONE
		_camp_reward_def.description = "山脉第4回封印营地奖励卡：临时将所在行后续卡槽改造为营地规则（相邻异色异数）"
	return _camp_reward_def
