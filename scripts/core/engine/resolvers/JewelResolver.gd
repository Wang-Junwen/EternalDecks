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
	elif cmd.recipe_id == &"RECIPE_1_5_9":
		# 配方 8: 1・5・9 奇迹合成，直接获得一颗黄金星星 (★星 4)
		state.resources.gain_star(1)

	# 4. 供奉安抚诅咒 (消歧机制: 指定目标或自动按神座从左至右选择首个未解咒永恒者)
	var target_curse: StringName = cmd.target_curse_to_appease
	if target_curse == &"":
		# 自动消歧: 寻找第一个处于诅咒激活状态的永恒者
		for et_id in state.eternals:
			var et: EternalState = state.eternals[et_id]
			if et.is_curse_active():
				target_curse = et.curse_id
				break

	if target_curse != &"":
		for et_id in state.eternals:
			var et: EternalState = state.eternals[et_id]
			if et.curse_id == target_curse and et.is_curse_active():
				et.purify()
				state.resources.spend_jewel(1)
				if event_queue:
					event_queue.push_curse_appeased(target_curse)
				break

	# 5. 向 EventQueue 追加河流检查事件 (材料进入可能导致河流满 6 张)
	if event_queue:
		event_queue.push_river_bonus_check(cmd.seat_id)

	return true
