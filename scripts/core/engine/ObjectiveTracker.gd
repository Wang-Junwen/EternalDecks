# 目标达成与对局胜负裁定器 (继承 RefCounted，严格实时追踪全 6 颗黄金星星与官方胜败仲裁)
class_name ObjectiveTracker
extends RefCounted

const STAR_INDEX_1: int = 0 # 星 1: 复苏神殿前 3 位供奉
const STAR_INDEX_2: int = 1 # 星 2: 复苏神殿中 3 位供奉
const STAR_INDEX_3: int = 2 # 星 3: 全 9 位永恒者复苏入驻神殿
const STAR_INDEX_4: int = 3 # 星 4: 1・5・9 奇迹合成 (配方 8)
const STAR_INDEX_5: int = 4 # 星 5: 营地行第 4 回封印
const STAR_INDEX_6: int = 5 # 星 6: 打出 3 张 A 组能力牌

# 实时刷新并检查所有可被状态触发的星星 (星 1, 2, 3, 5, 6)
static func evaluate_stars(state: GameState, events_hub: GameEvents = null) -> void:
	var res: GameResources = state.resources
	var purified_count: int = state.get_purified_eternals_count()
	var revived_count: int = state.get_revived_eternals_count()

	# 星 1: 复苏神殿前 3 位供奉 (神座物理槽位 0, 1, 2 全部入驻且已净化)
	var star_1_qualified: bool = false
	if state.revival_shrine.size() >= 3:
		star_1_qualified = true
		for i in range(3):
			var et: EternalState = state.get_eternal(state.revival_shrine[i])
			if et == null or et.status != EternalState.Status.PURIFIED:
				star_1_qualified = false
				break
	if star_1_qualified:
		if res.award_star(STAR_INDEX_1) and events_hub:
			events_hub.resources_changed.emit(res.available_hearts, res.spent_hearts, res.jewel_count, res.star_count)

	# 星 2: 复苏神殿中 3 位供奉 (神座物理槽位 3, 4, 5 全部入驻且已净化)
	var star_2_qualified: bool = false
	if state.revival_shrine.size() >= 6:
		star_2_qualified = true
		for i in range(3, 6):
			var et: EternalState = state.get_eternal(state.revival_shrine[i])
			if et == null or et.status != EternalState.Status.PURIFIED:
				star_2_qualified = false
				break
	if star_2_qualified:
		if res.award_star(STAR_INDEX_2) and events_hub:
			events_hub.resources_changed.emit(res.available_hearts, res.spent_hearts, res.jewel_count, res.star_count)

	# 星 3: 全 9 位永恒者复苏入驻神殿
	if revived_count >= 9:
		if res.award_star(STAR_INDEX_3) and events_hub:
			events_hub.resources_changed.emit(res.available_hearts, res.spent_hearts, res.jewel_count, res.star_count)

	# 星 5: 营地行第 4 回封印
	if state.field.get_row_laps(FieldState.ROW_CAMP) >= 4:
		if res.award_star(STAR_INDEX_5) and events_hub:
			events_hub.resources_changed.emit(res.available_hearts, res.spent_hearts, res.jewel_count, res.star_count)

	# 星 6: 打出 3 张 A 组能力牌
	if state.stage_a_abilities_played.size() >= 3:
		if res.award_star(STAR_INDEX_6) and events_hub:
			events_hub.resources_changed.emit(res.available_hearts, res.spent_hearts, res.jewel_count, res.star_count)

	# 检查大胜利 (>= 4 颗星)
	check_victory(state)

# 颁发星 4 (配方 8 奇迹合成)
static func award_star_4(state: GameState, events_hub: GameEvents = null) -> void:
	if state.resources.award_star(STAR_INDEX_4):
		if events_hub:
			events_hub.resources_changed.emit(
				state.resources.available_hearts,
				state.resources.spent_hearts,
				state.resources.jewel_count,
				state.resources.star_count
			)
		check_victory(state)

# 检查当前状态是否达成胜利 (星星 >= 4)
static func check_victory(state: GameState) -> bool:
	if state.resources.is_victory():
		state.is_game_over = true
		state.is_victory = true
		state.game_over_reason = "成功夺得 4 颗黄金自然之星，达成关卡大胜利！"
		return true
	return false

# 检查当前魔像席位是否已无任何合法行动 (即刻判负)
static func check_seat_legal_actions(state: GameState, seat_id: int) -> bool:
	# 胜利判定始终优先于失败判定
	if state.resources.is_victory():
		return true

	# 检查场上 3 行是否全被封印
	if state.field.all_rows_sealed():
		state.is_game_over = true
		state.is_victory = false
		state.game_over_reason = "场上三行石门全部永久封印且未凑齐 4 颗黄金星星，全军覆没！"
		return false

	var legal_actions: Array[GameCommand] = RuleEngine.get_legal_actions(state, seat_id)
	if legal_actions.is_empty():
		state.is_game_over = true
		state.is_victory = false
		state.game_over_reason = "魔像席位 %d 无任何合法行动可执行，全队覆没！" % seat_id
		return false

	return true
