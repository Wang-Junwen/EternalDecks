# 回合生命周期状态机管理器 (继承 RefCounted，管理席位轮流回合与手牌补足时序)
class_name TurnLifecycleManager
extends RefCounted

var state: GameState
var events_hub: GameEvents

## 是否启用表现层动画阻塞同步屏障（默认 false，纯引擎/headless 测试保持全同步）
var require_presentation_sync: bool = false

## 单调递增的同步批次 ID 生成器
var _pending_sync_id: int = 0
## 当前正在等待回执的同步批次 ID（-1 表示空闲）
var _active_sync_id: int = -1
## 暂存的后置推进上下文（待表现层回执后执行）
var _pending_post_action: Dictionary = {}

func _init(p_state: GameState, p_events: GameEvents = null) -> void:
	state = p_state
	events_hub = p_events

# 查询当前是否处于等待表现层动画挂起态
func is_awaiting_presentation() -> bool:
	return state != null and state.phase == GameState.Phase.AWAITING_PRESENTATION and _active_sync_id > 0

# 由表现层在所有注册动画播完（或超时兜底）后回调，恢复推进状态机
# 返回 true 表示成功匹配 sync_id 并完成推进；返回 false 表示 sync_id 过期或非等待态（幂等忽略）
func complete_presentation_sync(sync_id: int) -> bool:
	if state == null:
		return false
	if state.phase != GameState.Phase.AWAITING_PRESENTATION:
		return false
	if _active_sync_id <= 0 or sync_id != _active_sync_id:
		return false

	var post_action: Dictionary = _pending_post_action.duplicate(true)
	_pending_post_action.clear()
	_active_sync_id = -1

	# 恢复目标阶段
	var target_phase: int = int(post_action.get("next_phase", GameState.Phase.NORMAL))
	state.phase = target_phase as GameState.Phase

	if events_hub:
		events_hub.presentation_sync_completed.emit(sync_id)

	_commit_post_action(post_action, true)
	return true

# 启动新回合（入口：先进入回合开始前前置检查，再进入回合开始）
func start_turn() -> bool:
	return enter_pre_turn()

# 阶段 1：回合开始前（PRE_TURN）— 前置胜负与合法行动死局检查
func enter_pre_turn() -> bool:
	if state.is_game_over:
		state.turn_stage = GameState.TurnStage.GAME_OVER
		return false
	state.turn_stage = GameState.TurnStage.PRE_TURN
	var seat_id: int = state.current_seat_id
	if events_hub:
		events_hub.turn_stage_changed.emit(int(state.turn_stage), seat_id)

	var has_legals: bool = ObjectiveTracker.check_seat_legal_actions(state, seat_id)
	if not has_legals:
		state.turn_stage = GameState.TurnStage.GAME_OVER
		if events_hub:
			events_hub.game_defeat.emit(seat_id, state.game_over_reason)
		return false

	return enter_turn_start()

# 阶段 2：回合开始（TURN_START）— 发射回合开始信号并切换至回合中（IN_TURN）
func enter_turn_start() -> bool:
	var seat_id: int = state.current_seat_id
	state.turn_stage = GameState.TurnStage.TURN_START
	if events_hub:
		events_hub.turn_stage_changed.emit(int(state.turn_stage), seat_id)
		events_hub.turn_started.emit(seat_id, state.turn_count)

	state.sync_turn_stage_from_state()
	if events_hub:
		events_hub.turn_stage_changed.emit(int(state.turn_stage), seat_id)
	return true

# 执行席位提交的行动 (步骤 2~4: 事务执行、连锁处理与补牌轮转)
func execute_action(cmd: GameCommand) -> ValidationResult:
	# 表现层动画等待态重入保护：严禁在动画结算期间受理任何新命令
	if state.phase == GameState.Phase.AWAITING_PRESENTATION:
		return ValidationResult.failure(&"ERR_AWAITING_PRESENTATION", "动画结算中，请稍候")

	if state.is_game_over:
		return ValidationResult.failure(&"ERR_GAME_OVER", "游戏已经结束: %s" % state.game_over_reason)

	# 若为复苏选择命令且未显式指定席位，默认匹配挂起触发席位或当前席位
	if cmd is ChooseRevivalEternalCommand and cmd.seat_id < 0:
		cmd.seat_id = state.pending_revival_seat if state.pending_revival_seat >= 0 else state.current_seat_id

	# 若为营地奖励卡命令且未显式指定席位，默认匹配挂起触发席位或当前席位
	if cmd is PlayCampRewardCommand and cmd.seat_id < 0:
		cmd.seat_id = state.pending_camp_reward_seat if state.pending_camp_reward_seat >= 0 else state.current_seat_id

	# 若为木乃伊单步抽牌命令且未显式指定席位，默认匹配挂起触发席位或当前席位
	if cmd is MummyDrawStepCommand and cmd.seat_id < 0:
		cmd.seat_id = state.pending_mummy_seat if state.pending_mummy_seat >= 0 else state.current_seat_id

	# 若为结束幽灵讨论命令且未显式指定席位，默认匹配挂起触发席位或当前席位
	if cmd is EndGhostDiscussionCommand and cmd.seat_id < 0:
		cmd.seat_id = state.pending_ghost_seat if state.pending_ghost_seat >= 0 else state.current_seat_id

	# 按模式策略校验回合外行动权限（多人模式严格禁止跨席位操作；单人魔像模式允许跨回合使用沟通圆片）
	if state.get_mode_strategy().can_act_outside_turn(cmd):
		pass
	elif (
		(cmd is ChooseRevivalEternalCommand and cmd.seat_id == state.pending_revival_seat)
		or (cmd is PlayCampRewardCommand and cmd.seat_id == state.pending_camp_reward_seat)
		or (cmd is MummyDrawStepCommand and cmd.seat_id == state.pending_mummy_seat)
		or (cmd is EndGhostDiscussionCommand and cmd.seat_id == state.pending_ghost_seat)
	):
		pass
	elif cmd.seat_id != state.current_seat_id:
		return ValidationResult.failure(&"ERR_WRONG_SEAT", "非当前行动席位提交的命令")

	# 事务前轻量快照，用于提取表现层同步 context（新净化神明、新消耗配方）
	var prev_used_recipes: Array = state.used_recipes.duplicate()
	var prev_purified_ids: Dictionary = {}
	for et_id in state.eternals.keys():
		var et: EternalState = state.eternals[et_id]
		if et != null and et.status == EternalState.Status.PURIFIED:
			prev_purified_ids[et_id] = true

	# 事务执行（开启表现层同步时延迟 game_defeat 信号，待动画播完后由后置提交统一发射）
	var res: ValidationResult = ActionResolver.execute_command_transactional(
		state,
		cmd,
		events_hub,
		require_presentation_sync
	)
	if not res.is_valid:
		return res

	# 提取本步行动的表现摘要信息
	var acting_seat_id: int = cmd.seat_id if cmd.seat_id >= 0 else state.current_seat_id
	var purified_eternal_id: StringName = &""
	var purified_shrine_slot: int = -1
	for et_id in state.eternals.keys():
		var et: EternalState = state.eternals[et_id]
		if et != null and et.status == EternalState.Status.PURIFIED and not prev_purified_ids.has(et_id):
			purified_eternal_id = et_id
			purified_shrine_slot = state.revival_shrine.find(et_id)
			break

	var used_recipe_id: StringName = &""
	for r_id in state.used_recipes:
		if not prev_used_recipes.has(r_id):
			used_recipe_id = r_id
			break

	state.sync_turn_stage_from_state()
	if events_hub:
		events_hub.turn_stage_changed.emit(int(state.turn_stage), acting_seat_id)

	# 构造后置推进上下文
	var trigger_victory: bool = state.is_victory
	var trigger_defeat: bool = state.is_game_over and not state.is_victory
	var is_free_action: bool = (cmd is UseInsightCommand)
	var next_phase: GameState.Phase = state.phase
	var should_replenish_and_advance: bool = (
		not trigger_victory
		and not trigger_defeat
		and not is_free_action
		and next_phase == GameState.Phase.NORMAL
	)

	var post_action: Dictionary = {
		"next_phase": int(next_phase),
		"should_replenish_and_advance": should_replenish_and_advance,
		"trigger_victory": trigger_victory,
		"trigger_defeat": trigger_defeat,
		"defeat_seat_id": acting_seat_id,
		"defeat_reason": state.game_over_reason,
		"is_free_action": is_free_action
	}

	# 若开启表现层动画同步屏障，则暂存后置动作并挂起等待表现层回执
	if require_presentation_sync:
		_pending_sync_id += 1
		var sync_id: int = _pending_sync_id
		_active_sync_id = sync_id
		_pending_post_action = post_action
		state.phase = GameState.Phase.AWAITING_PRESENTATION

		var context: Dictionary = {
			"sync_id": sync_id,
			"command_type": _get_command_type_name(cmd),
			"acting_seat_id": acting_seat_id,
			"purified_eternal_id": purified_eternal_id,
			"purified_shrine_slot": purified_shrine_slot,
			"used_recipe_id": used_recipe_id,
			"will_trigger_victory": trigger_victory,
			"will_trigger_defeat": trigger_defeat,
			"will_advance_turn": should_replenish_and_advance,
			"next_phase": int(next_phase)
		}

		if events_hub:
			events_hub.presentation_sync_requested.emit(sync_id, context)

		return res

	# 默认全同步快路径（require_presentation_sync == false）
	_commit_post_action(post_action, false)
	return res

# 统一执行后置状态推进 -> 进入回合结束（TURN_END）阶段
func _commit_post_action(post_action: Dictionary, emit_deferred_defeat: bool) -> void:
	enter_turn_end(post_action, emit_deferred_defeat)

# 阶段 4：回合结束（TURN_END）— 终局裁定、补足手牌并轮转至下一席位 PRE_TURN
func enter_turn_end(post_action: Dictionary, emit_deferred_defeat: bool) -> void:
	# 1. 胜利判定优先
	if post_action.get("trigger_victory", false):
		state.turn_stage = GameState.TurnStage.GAME_OVER
		if events_hub:
			events_hub.game_victory.emit(state.game_over_reason)
		return

	# 2. 行动中触发失败 (如摸到底层游戏结束牌)
	if post_action.get("trigger_defeat", false):
		state.turn_stage = GameState.TurnStage.GAME_OVER
		if emit_deferred_defeat and events_hub:
			var d_seat: int = int(post_action.get("defeat_seat_id", state.current_seat_id))
			var d_reason: String = String(post_action.get("defeat_reason", state.game_over_reason))
			events_hub.game_defeat.emit(d_seat, d_reason)
		return

	# 3. 免费行动或处于能力执行挂起态（ABILITY_EXECUTING），不补牌不轮转席位
	if not post_action.get("should_replenish_and_advance", false):
		state.sync_turn_stage_from_state()
		return

	state.turn_stage = GameState.TurnStage.TURN_END
	if events_hub:
		events_hub.turn_stage_changed.emit(int(state.turn_stage), state.current_seat_id)

	# 步骤 5: 补足手牌至当前席位专属上限 (多人模式固定 3 张; 魔像模式 A 补至 3, B/C 补至 2)
	_replenish_hand(state.current_seat_id)

	# 步骤 6: 推进至下一席位
	_advance_turn()

	# 步骤 7: 进入下一席位的 PRE_TURN 前置检查与 TURN_START
	enter_pre_turn()

# 获取命令对象的标准类名标识 (供表现层同步 context 使用)
func _get_command_type_name(cmd: GameCommand) -> StringName:
	if cmd is CraftJewelCommand:
		return &"CraftJewelCommand"
	elif cmd is PlayCardCommand:
		return &"PlayCardCommand"
	elif cmd is GiveCardCommand:
		return &"GiveCardCommand"
	elif cmd is UseInsightCommand:
		return &"UseInsightCommand"
	elif cmd is ChooseRevivalEternalCommand:
		return &"ChooseRevivalEternalCommand"
	elif cmd is PlayCampRewardCommand:
		return &"PlayCampRewardCommand"
	elif cmd is MummyDrawStepCommand:
		return &"MummyDrawStepCommand"
	elif cmd is EndGhostDiscussionCommand:
		return &"EndGhostDiscussionCommand"
	return &"GameCommand"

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
			ZoneMoveArgs.for_hand(seat_id)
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
