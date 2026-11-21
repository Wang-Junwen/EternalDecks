# 合成宝石专职解析器 (继承 RefCounted，处理手牌入河、宝石生成、心心恢复与诅咒安抚)
class_name JewelResolver
extends RefCounted

# 执行合成宝石行动
static func resolve(
	state: GameState,
	cmd: CraftJewelCommand,
	event_queue: EventQueue
) -> bool:
	if cmd == null:
		return false

	# 1. 材料卡牌全部移入生命之河
	var move_ok: bool = CardZones.move_cards(
		state,
		cmd.ingredient_card_ids,
		CardInstance.Zone.RIVER
	)
	if not move_ok:
		return false

	# 2. 获得 1 颗宝石
	state.resources.gain_jewel(1)

	# 3. 若为三色共鸣配方 (RECIPE_COLOR_3)，额外恢复 1 颗已消耗的心心
	if cmd.recipe_id == RuleEngine.RECIPE_COLOR_3:
		state.resources.refresh_heart(1)

	# 4. 若指定了立即供奉安抚的诅咒
	if cmd.target_curse_to_appease != &"":
		for et_id in state.eternals:
			var et: EternalState = state.eternals[et_id]
			if et.curse_id == cmd.target_curse_to_appease and et.is_curse_active():
				et.purify()
				state.resources.spend_jewel(1)
				if event_queue:
					event_queue.push_curse_appeased(cmd.target_curse_to_appease)
				break

	# 5. 向 EventQueue 追加河流检查事件 (材料进入可能导致河流满 6 张)
	if event_queue:
		event_queue.push_river_bonus_check(cmd.seat_id)

	return true
