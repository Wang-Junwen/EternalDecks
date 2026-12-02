# 空闲交互态：承载默认等待与撤销保留态的入口信号发射、阶段提示及向出牌态切换
class_name IdleState
extends InputStateBase

const LocalizationKeys := preload("res://scripts/presentation/LocalizationKeys.gd")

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
			sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_IDLE_UNDO_PRESERVED), false)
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
			sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_IDLE_REVIVAL_CHOICE), true)
		GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
			sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_IDLE_CAMP_REWARD_TARGET), true)
		GameState.Phase.AWAITING_MUMMY_DRAW:
			var left_cnt: int = st.pending_mummy_draws_left
			var total_cnt: int = st.pending_mummy_drawn_cards.size() + left_cnt
			sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_IDLE_MUMMY_DRAW_FMT) % [left_cnt, total_cnt], false)
		GameState.Phase.AWAITING_GHOST_DISCUSSION:
			sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_IDLE_GHOST_DISCUSSION), false)
		_:
			var player := st.get_current_player()
			var pname: String = player.seat_name if player else tr(LocalizationKeys.UI_SM_DEFAULT_GOLEM_NAME)
			sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_IDLE_DEFAULT_FMT) % pname, false)
