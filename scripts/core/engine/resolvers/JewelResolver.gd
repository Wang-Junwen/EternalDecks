# 合成宝石专职解析器 (继承 RefCounted，处理手牌入河、宝石供奉解咒、配方 8 得星 4)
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

	# 0. 确认 8 个配方使用状态锁定 (每种配方限用 1 次)
	if state.is_recipe_used(cmd.recipe_id):
		return false

	# 1. 寻找供奉目标永恒者 (BUG-010: 彻底杜绝暗箱操作，必须由玩家明确指定供奉神座或永恒者，严禁自动代选)
	var target_et_id: StringName = &""
	if cmd.target_shrine_slot >= 0 and cmd.target_shrine_slot < state.revival_shrine.size():
		target_et_id = state.revival_shrine[cmd.target_shrine_slot]
	elif cmd.chosen_eternal_id != &"":
		target_et_id = cmd.chosen_eternal_id
	else:
		return false

	var target_et: EternalState = state.get_eternal(target_et_id)
	if target_et == null or target_et.status != EternalState.Status.REVIVED:
		return false

	# 2. 材料卡牌全部平滑移入生命之河
	var move_ok: bool = CardZones.move_cards(
		state,
		cmd.ingredient_card_ids,
		CardInstance.Zone.RIVER
	)
	if not move_ok:
		return false

	# 3. 扣除工坊储备宝石 1 颗
	state.resources.spend_jewel(1)

	# 4. 记录该配方本局已被使用 (每种配方限用 1 次)
	state.used_recipes.append(cmd.recipe_id)

	# 5. 执行神明净化解咒
	target_et.purify()
	if event_queue:
		event_queue.push_curse_appeased(target_et_id)

	# 5. 若为配方 8 (1・5・9 奇迹合成)，触发获得黄金星 4
	if cmd.recipe_id == RuleEngine.RECIPE_8:
		if event_queue:
			event_queue.push_recipe_8_achieved()

	# 6. 材料进入可能导致河流满 5 张，派发河流容量检查事件
	if event_queue:
		event_queue.push_river_check(cmd.seat_id)

	return true
