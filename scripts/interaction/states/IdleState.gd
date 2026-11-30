# 空闲交互态：承载默认等待与撤销保留态的入口信号发射、阶段提示及向出牌态切换
class_name IdleState
extends InputStateBase

## 返回 State.IDLE 枚举值
func get_state_id() -> InputStateMachine.State:
	return InputStateMachine.State.IDLE

## 进入空闲态：支持彻底清空复位与撤销保留手牌两种路径
func enter(sm: InputStateMachine, ctx: Variant = null) -> void:
	var preserve_selection := false
	if ctx is Dictionary:
		preserve_selection = bool(ctx.get("preserve_selection", false))

	if preserve_selection:
		sm.emit_empty_highlights()
		sm.emit_state_changed(StateChangeContext.for_idle_preserved(sm.selected_hand_cards, sm.selected_hand_card_id))
		sm.hand_selection_updated.emit(sm.selected_hand_cards)
		if sm.engine != null and sm.engine.get_state() != null:
			sm.feedback_updated.emit("已撤销行动。手牌保持选中，请选择出牌位置或重新选择操作。", false)
		return

	sm.clear_hand_selection()
	sm.emit_empty_highlights()
	sm.emit_state_changed(StateChangeContext.empty())
	sm.hand_selection_updated.emit([])
	_emit_phase_feedback(sm)

## 点击手牌后更新选中缓冲并切入出牌模式
func handle_hand_card_clicked(sm: InputStateMachine, instance_id: int) -> void:
	if sm.toggle_play_hand_selection(instance_id):
		sm.transition_to(PlayState.new())

## 根据当前游戏阶段输出默认空闲提示文案
func _emit_phase_feedback(sm: InputStateMachine) -> void:
	if sm.engine == null or sm.engine.get_state() == null:
		return
	var st := sm.engine.get_state()
	match st.phase:
		GameState.Phase.AWAITING_REVIVAL_CHOICE:
			sm.feedback_updated.emit("✦ 【场地填满复苏】请点击选择你要复苏的一位永恒者！", true)
		GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
			sm.feedback_updated.emit("✦ 【营地奖励】请选择放置营地奖励卡的目标行！", true)
		GameState.Phase.AWAITING_MUMMY_DRAW:
			var left_cnt: int = st.pending_mummy_draws_left
			var total_cnt: int = st.pending_mummy_drawn_cards.size() + left_cnt
			sm.feedback_updated.emit("🏺【木乃伊·法老亡魂引渡】还需抽取 %d/%d 张，请点击任意有余牌的玩家/魔像牌库（可抽自身牌库）！" % [left_cnt, total_cnt], false)
		GameState.Phase.AWAITING_GHOST_DISCUSSION:
			sm.feedback_updated.emit("👻【幽灵·摄魂洞察】全员手牌公开讨论中，请讨论完毕后点击弹窗底部按钮归还手牌并结束回合！", false)
		_:
			var player := st.get_current_player()
			var pname := player.seat_name if player else "魔像"
			sm.feedback_updated.emit("当前轮到【%s】行动。请点击手牌出牌，或选择右侧行动。" % pname, false)
