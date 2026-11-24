# 回合生命周期状态机管理器 (继承 RefCounted，管理席位轮流回合与手牌补足时序)
class_name TurnLifecycleManager
extends RefCounted

const ChooseRevivalEternalCommand = preload("res://scripts/core/commands/ChooseRevivalEternalCommand.gd")
const PlayCampRewardCommand = preload("res://scripts/core/commands/PlayCampRewardCommand.gd")

var state: GameState
var events_hub: GameEvents

func _init(p_state: GameState, p_events: GameEvents = null) -> void:
	state = p_state
	events_hub = p_events

# 启动新回合 (步骤 1: 检查合法行动，若无路可走即刻裁定全队失败)
func start_turn() -> bool:
	if state.is_game_over:
		return false

	var seat_id: int = state.current_seat_id

	# 1. 检查是否存在合法行动
	var has_legals: bool = ObjectiveTracker.check_seat_legal_actions(state, seat_id)
	if not has_legals:
		if events_hub:
			events_hub.game_defeat.emit(seat_id, state.game_over_reason)
		return false

	# 2. 触发回合开始事件
	if events_hub:
		events_hub.turn_started.emit(seat_id, state.turn_count)

	return true

# 执行席位提交的行动 (步骤 2~4: 事务执行、连锁处理与补牌轮转)
func execute_action(cmd: GameCommand) -> ValidationResult:
	if state.is_game_over:
		return ValidationResult.failure(&"ERR_GAME_OVER", "游戏已经结束: %s" % state.game_over_reason)

	# 若为复苏选择命令且未显式指定席位，默认匹配挂起触发席位或当前席位
	if cmd is ChooseRevivalEternalCommand and cmd.seat_id < 0:
		cmd.seat_id = state.pending_revival_seat if state.pending_revival_seat >= 0 else state.current_seat_id

	# 若为营地奖励卡命令且未显式指定席位，默认匹配挂起触发席位或当前席位
	if cmd is PlayCampRewardCommand and cmd.seat_id < 0:
		cmd.seat_id = state.pending_camp_reward_seat if state.pending_camp_reward_seat >= 0 else state.current_seat_id

	# 单人魔像模式下：沟通圆片为各魔像的即时免费技能，允许任何魔像在任何时候跨回合使用 (BUG-023)
	if cmd is UseInsightCommand and state.game_mode == GameState.GameMode.SOLO_GOLEMS:
		pass
	elif (cmd is ChooseRevivalEternalCommand and cmd.seat_id == state.pending_revival_seat) or (cmd is PlayCampRewardCommand and cmd.seat_id == state.pending_camp_reward_seat):
		pass
	elif cmd.seat_id != state.current_seat_id:
		return ValidationResult.failure(&"ERR_WRONG_SEAT", "非当前行动席位提交的命令")

	# 事务执行
	var res: ValidationResult = ActionResolver.execute_command_transactional(state, cmd, events_hub)
	if not res.is_valid:
		return res

	# 检查是否达成大胜利
	if state.is_victory:
		if events_hub:
			events_hub.game_victory.emit(state.game_over_reason)
		return res

	# 检查是否在行动中触发了失败 (如摸到底层游戏结束牌)
	if state.is_game_over:
		return res

	# 若为免费行动 (如使用沟通圆片)，不结束当前回合，不推进席位
	if cmd is UseInsightCommand:
		return res

	# 若状态机进入等待玩家选择复苏挂起态，暂停后续手牌补足与席位轮转，等待玩家提交 ChooseRevivalEternalCommand
	if state.phase == GameState.Phase.AWAITING_REVIVAL_CHOICE:
		return res

	# 若状态机进入等待放置营地奖励卡挂起态，暂停后续手牌补足与席位轮转，等待玩家提交 PlayCampRewardCommand
	if state.phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
		return res

	# 步骤 5: 补足手牌至当前席位专属上限 (魔像 A 补至 3, 魔像 B/C 补至 2; 多人模式补至 3)
	_replenish_hand(state.current_seat_id)

	# 步骤 6: 推进至下一席位
	_advance_turn()

	# 步骤 7: 启动新席位的回合 (自动前置检查下一席位合法性)
	start_turn()

	return res

# 补足手牌至当前席位专属上限 (牌库不足时有多少补多少，不直接判负)
func _replenish_hand(seat_id: int) -> void:
	var player: PlayerState = state.get_player(seat_id)
	if player == null:
		return

	var target_limit: int = player.hand_size_limit
	var needed: int = target_limit - player.get_hand_size()
	var drawn_count: int = 0

	while needed > 0 and not player.draw_pile.is_empty():
		var card_id: int = player.draw_pile[0]
		CardZones.move_card(
			state,
			card_id,
			CardInstance.Zone.PLAYER_HAND,
			{"seat_id": seat_id}
		)
		drawn_count += 1
		needed -= 1

	if drawn_count > 0 and events_hub:
		events_hub.hand_replenished.emit(seat_id, drawn_count)

# 推进轮转至下一个席位
func _advance_turn() -> void:
	var seats_count: int = state.players.size()
	if seats_count > 0:
		state.current_seat_id = (state.current_seat_id + 1) % seats_count
	state.turn_count += 1
