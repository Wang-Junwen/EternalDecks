# 传牌交互态：负责候选手牌智能降级保留、目标接收席位校验、骷髅税额外弃牌与 GiveCardCommand 提交
class_name GiveState
extends InputStateBase

var ctx: GiveContext = GiveContext.new()

## 返回 State.GIVE_MODE 枚举值
func get_state_id() -> InputStateMachine.State:
	return InputStateMachine.State.GIVE_MODE

## 进入传牌模式：单卡直接吸附，多卡优雅降级保留最后 1 张
func enter(sm: InputStateMachine, enter_ctx: Variant = null) -> void:
	ctx.selected_give_target_seat = -1
	ctx.selected_give_extra_card = -1

	var candidates: Array[int] = []
	if enter_ctx is Dictionary and enter_ctx.has("candidates"):
		for cid in enter_ctx["candidates"]:
			candidates.append(int(cid))

	if candidates.size() == 1:
		sm.selected_hand_card_id = candidates[0]
		sm.selected_hand_cards = [sm.selected_hand_card_id]
	elif candidates.size() > 1:
		sm.selected_hand_card_id = candidates[-1]
		sm.selected_hand_cards = [sm.selected_hand_card_id]
		sm.feedback_updated.emit("已为您选定待传递手牌，请指定接收队友席位。", false)
	else:
		sm.selected_hand_card_id = -1
		sm.selected_hand_cards = []

	sm.emit_empty_highlights()
	sm.hand_selection_updated.emit(sm.selected_hand_cards)
	_emit_give_state_changed(sm)
	_update_feedback(sm)
	_emit_give_target_highlights(sm)

## 处理传牌模式下的手牌点击（选定主传牌或骷髅税额外弃牌）
func handle_hand_card_clicked(sm: InputStateMachine, instance_id: int) -> void:
	if sm.engine == null or sm.engine.get_state() == null:
		return
	var st := sm.engine.get_state()
	var has_skel_curse: bool = st.is_curse_active(CurseFilter.CURSE_SKELETON_GIVE_TAX)
	if sm.selected_hand_card_id == -1 or sm.selected_hand_card_id == instance_id:
		sm.selected_hand_card_id = instance_id
		sm.selected_hand_cards = [sm.selected_hand_card_id]
	elif has_skel_curse:
		ctx.selected_give_extra_card = instance_id
	else:
		sm.selected_hand_card_id = instance_id
		sm.selected_hand_cards = [sm.selected_hand_card_id]

	sm.hand_selection_updated.emit(sm.selected_hand_cards)
	_emit_give_state_changed(sm)
	_update_feedback(sm)
	_emit_give_target_highlights(sm)

## 选定接收传牌的目标队友席位（禁止传给当前行动者自身）
func set_target_seat(sm: InputStateMachine, seat_id: int) -> void:
	if sm.engine == null or sm.engine.get_state() == null:
		return
	var st := sm.engine.get_state()
	if seat_id == st.current_seat_id:
		sm.feedback_updated.emit("不能向自身传递卡牌，请选择其他魔像席位。", true)
		return
	ctx.selected_give_target_seat = seat_id
	_emit_give_state_changed(sm)
	_update_feedback(sm)

## 提交传牌命令，成功则复位回 IdleState
func confirm(sm: InputStateMachine) -> void:
	if sm.engine == null or sm.engine.get_state() == null:
		return
	var st := sm.engine.get_state()
	var cmd := GiveCardCommand.new(
		st.current_seat_id,
		ctx.selected_give_target_seat,
		sm.selected_hand_card_id
	)
	var res := sm.execute_command_and_emit(cmd)
	if res.is_valid:
		sm.cancel_to_idle()
	else:
		sm.feedback_updated.emit("传牌失败: %s" % res.error_message, true)

## 发射传牌模式状态变更上下文
func _emit_give_state_changed(sm: InputStateMachine) -> void:
	sm.emit_state_changed(StateChangeContext.for_give(
		sm.selected_hand_card_id,
		ctx.selected_give_target_seat,
		ctx.selected_give_extra_card
	))

## 刷新传牌规则与步骤引导提示
func _update_feedback(sm: InputStateMachine) -> void:
	if sm.engine == null or sm.engine.get_state() == null:
		return
	var st := sm.engine.get_state()
	var has_skel_curse := st.is_curse_active(CurseFilter.CURSE_SKELETON_GIVE_TAX)

	if sm.selected_hand_card_id == -1:
		sm.feedback_updated.emit("【传牌模式】消耗 1 颗心心：请先在手牌中选择要传递的卡牌。", false)
	elif ctx.selected_give_target_seat == -1:
		sm.feedback_updated.emit("【传牌模式】已选传递牌，请点击绿色指示箭头的目标队友席位（▼ 点击传牌给TA）。", false)
	elif has_skel_curse and ctx.selected_give_extra_card == -1:
		sm.feedback_updated.emit("【传牌模式】Skeleton 骨冢重压生效：必须额外选择 1 张手牌弃入河流！", true)
	else:
		sm.feedback_updated.emit("【传牌模式】已就绪，点击【确认传牌】将卡牌转交给目标席位。", false)

## 计算并高亮除自身外的可接收队友席位
func _emit_give_target_highlights(sm: InputStateMachine) -> void:
	if sm.engine == null or sm.engine.get_state() == null:
		return
	var st := sm.engine.get_state()
	var cur_seat := st.current_seat_id
	var eligibles: Array[int] = []
	for p in st.players:
		if p.seat_id != cur_seat:
			eligibles.append(p.seat_id)
	sm.give_target_highlight_requested.emit(eligibles)
