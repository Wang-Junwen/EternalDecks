# 目标达成与对局胜负裁定器 (继承 RefCounted，仲裁 4 颗星胜利与无路可走失败)
class_name ObjectiveTracker
extends RefCounted

# 检查当前状态是否达成胜利 (星星 >= 4)
static func check_victory(state: GameState) -> bool:
	if state.resources.is_victory():
		state.is_game_over = true
		state.is_victory = true
		state.game_over_reason = "成功收集 4 颗自然之星，赢得对局胜利！"
		return true
	return false

# 检查当前魔像席位是否已无任何合法行动 (即刻判负)
static func check_seat_legal_actions(state: GameState, seat_id: int) -> bool:
	# 胜利判定始终优先于失败判定
	if state.resources.is_victory():
		return true

	var legal_actions: Array[GameCommand] = RuleEngine.get_legal_actions(state, seat_id)
	if legal_actions.is_empty():
		state.is_game_over = true
		state.is_victory = false
		state.game_over_reason = "魔像席位 %d 无任何合法行动可执行，全队覆没失败！" % seat_id
		return false

	return true
