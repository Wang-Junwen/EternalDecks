# 出牌交互态：管理 1~3 张手牌切换、合法槽位高亮计算、规则解释及向场域/河流/关卡/漩涡出牌
class_name PlayState
extends InputStateBase

## 返回 State.PLAY_MODE 枚举值
func get_state_id() -> InputStateMachine.State:
	return InputStateMachine.State.PLAY_MODE

## 进入出牌态：刷新手牌选中与合法槽位高亮
func enter(sm: InputStateMachine, _ctx: Variant = null) -> void:
	sm.hand_selection_updated.emit(sm.selected_hand_cards)
	update_play_mode_highlights(sm)

## 在出牌态继续切换或追加选中手牌（空选自动退回 IdleState）
func handle_hand_card_clicked(sm: InputStateMachine, instance_id: int) -> void:
	if not sm.toggle_play_hand_selection(instance_id):
		return
	sm.hand_selection_updated.emit(sm.selected_hand_cards)
	update_play_mode_highlights(sm)

## 点击目标槽位，执行出牌命令
func handle_slot_clicked(sm: InputStateMachine, row: int, slot: int, is_river: bool) -> void:
	if sm.selected_hand_card_id == -1 or sm.engine == null or sm.engine.get_state() == null:
		return
	var st := sm.engine.get_state()
	var dest: PlayCardCommand.DestinationType
	if row == -2:
		dest = PlayCardCommand.DestinationType.STAGE_ZONE
	elif is_river:
		dest = PlayCardCommand.DestinationType.RIVER
	else:
		dest = PlayCardCommand.DestinationType.FIELD

	var sel_card := st.get_card(sm.selected_hand_card_id)
	var is_rot := sel_card.is_rotated if sel_card != null else false
	var cmd := PlayCardCommand.new(st.current_seat_id, sm.selected_hand_card_id, dest, row, slot, &"", is_rot)
	var res := sm.execute_command_and_emit(cmd)
	if res.is_valid:
		sm.cancel_to_idle()
	else:
		sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_PLAY_FAILED_FMT) % InputStateMachine.format_validation_error(res), true)

## 将指定卡牌打入关卡板块区（STAGE_ZONE）
static func execute_play_to_stage_zone(sm: InputStateMachine, target_card_id: int) -> void:
	var st := sm.engine.get_state()
	var cmd := PlayCardCommand.new(st.current_seat_id, target_card_id, PlayCardCommand.DestinationType.STAGE_ZONE)
	var res := sm.execute_command_and_emit(cmd)
	if res.is_valid:
		sm.cancel_to_idle()
	else:
		sm.feedback_updated.emit(TranslationServer.translate(LocalizationKeys.UI_SM_STAGE_ZONE_FAILED_FMT) % InputStateMachine.format_validation_error(res), true)

## 将指定能力卡打入弃牌区（VORTEX），多步能力切入 AbilityTargetState，其余直接结算
static func execute_play_to_vortex(sm: InputStateMachine, target_card_id: int) -> void:
	var st := sm.engine.get_state()
	var c_inst := st.get_card(target_card_id)
	var ab_id: StringName = c_inst.definition.ability_id if (c_inst and c_inst.definition) else &""

	if AbilityTargetState.is_multi_step_ability(ab_id):
		var err_msg := AbilityTargetState.validate_can_enter(st, ab_id)
		if err_msg != "":
			sm.feedback_updated.emit(err_msg, true)
			return
		sm.transition_to(AbilityTargetState.new(), {
			"ability_id": ab_id,
			"card_id": target_card_id
		})
		return

	var cmd := PlayCardCommand.new(st.current_seat_id, target_card_id, PlayCardCommand.DestinationType.VORTEX)
	var res := sm.execute_command_and_emit(cmd)
	if res.is_valid:
		sm.cancel_to_idle()
	else:
		sm.feedback_updated.emit(TranslationServer.translate(LocalizationKeys.UI_SM_VORTEX_FAILED_FMT) % InputStateMachine.format_validation_error(res), true)

## 计算当前选中主牌的合法目标槽位并更新高亮、状态变更与规则反馈
func update_play_mode_highlights(sm: InputStateMachine) -> void:
	if sm.engine == null or sm.engine.get_state() == null or sm.selected_hand_card_id == -1:
		sm.emit_empty_highlights()
		return

	var st := sm.engine.get_state()
	var matching_slots := _collect_legal_slots(sm.engine, st, sm.selected_hand_card_id)
	sm.emit_highlight_slots(matching_slots)
	sm.emit_state_changed(StateChangeContext.for_play(
		sm.selected_hand_card_id,
		sm.selected_hand_cards,
		matching_slots
	))
	_emit_play_feedback(sm, st, st.get_card(sm.selected_hand_card_id), matching_slots)

## 从引擎合法行动集合中筛选当前选中卡牌的可用目标槽位
func _collect_legal_slots(engine: GameEngine, st: GameState, card_id: int) -> Array[SlotRef]:
	var matching_slots: Array[SlotRef] = []
	for cmd in engine.get_legal_actions():
		if cmd is PlayCardCommand and cmd.card_instance_id == card_id:
			match cmd.destination:
				PlayCardCommand.DestinationType.FIELD:
					matching_slots.append(SlotRef.field(cmd.field_row, cmd.field_slot))
				PlayCardCommand.DestinationType.RIVER:
					matching_slots.append(SlotRef.river(mini(st.river_cards.size(), 4)))
				PlayCardCommand.DestinationType.STAGE_ZONE:
					matching_slots.append(SlotRef.stage_zone(st.stage_a_abilities_played.size()))
				PlayCardCommand.DestinationType.VORTEX:
					matching_slots.append(SlotRef.vortex(0))
	return matching_slots

## 根据合法目标区域与生效诅咒生成详细规则引导提示
func _emit_play_feedback(sm: InputStateMachine, st: GameState, card: CardInstance, matching_slots: Array[SlotRef]) -> void:
	var card_info := _format_card_info(card)
	if matching_slots.is_empty():
		var reason: String = tr(LocalizationKeys.UI_SM_PLAY_NO_SLOTS_FALLBACK)
		var active_curses := st.get_active_curses()
		if active_curses.has(CurseFilter.CURSE_PHOENIX_EVEN) and card and card.get_effective_number() % 2 == 0:
			reason = tr(LocalizationKeys.UI_SM_PLAY_CURSE_PHOENIX_EVEN)
		elif active_curses.has(CurseFilter.CURSE_MEDUSA_GREEN) and card and card.has_color(CardDefinition.CardColor.GREEN):
			reason = tr(LocalizationKeys.UI_SM_PLAY_CURSE_MEDUSA_GREEN)
		sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_PLAY_NO_SLOTS_FMT) % [card_info, reason], true)
		return

	var has_field := false
	var has_stage_zone := false
	var has_vortex := false
	for ms in matching_slots:
		if ms.is_field:
			has_field = true
		if ms.is_stage_zone:
			has_stage_zone = true
		if ms.is_vortex:
			has_vortex = true

	var ab_id: StringName = card.definition.ability_id if (card and card.definition) else &""
	if has_stage_zone:
		var et_short := InputStateMachine.get_ability_short_name(ab_id)
		var collected_cnt: int = st.stage_a_abilities_played.size()
		sm.feedback_updated.emit(
			tr(LocalizationKeys.UI_SM_PLAY_STAGE_ZONE_HINT_FMT) % [et_short, collected_cnt],
			false
		)
	elif has_vortex:
		_emit_vortex_ability_feedback(sm, st, ab_id, card_info)
	elif not has_field and card != null:
		var curse_res := CurseFilter.validate_field_card(st, card)
		if not curse_res.is_valid:
			sm.feedback_updated.emit("%s %s（仅可打入生命之河）" % [card_info, curse_res.error_message], true)
		else:
			sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_PLAY_NORMAL_HINT_FMT) % card_info, false)
	else:
		sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_PLAY_NORMAL_HINT_FMT) % card_info, false)

## 生成打入弃牌区（VORTEX）能力卡的专属规则提示
func _emit_vortex_ability_feedback(sm: InputStateMachine, st: GameState, ab_id: StringName, card_info: String) -> void:
	match ab_id:
		&"ABILITY_SKELETON":
			if st.resources.spent_hearts > 0:
				sm.feedback_updated.emit(
					tr(LocalizationKeys.UI_SM_PLAY_VORTEX_SKELETON_HINT_FMT) % [st.resources.available_hearts, st.resources.max_hearts],
					false
				)
			else:
				sm.feedback_updated.emit(
					tr(LocalizationKeys.UI_SM_PLAY_VORTEX_SKELETON_FULL_FMT) % [st.resources.available_hearts, st.resources.max_hearts],
					true
				)
		&"ABILITY_GHOST":
			if st.game_mode == GameState.GameMode.SOLO_GOLEMS:
				sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_PLAY_VORTEX_GHOST_SOLO), false)
			else:
				sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_PLAY_VORTEX_GHOST_MULTI), false)
		&"ABILITY_MUMMY":
			var total_decks := 0
			for p in st.players:
				total_decks += p.draw_pile.size()
			if total_decks > 0:
				sm.feedback_updated.emit(
					tr(LocalizationKeys.UI_SM_PLAY_VORTEX_MUMMY_HINT_FMT) % mini(3, total_decks),
					false
				)
			else:
				sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_PLAY_VORTEX_MUMMY_EMPTY), true)
		_:
			sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_PLAY_VORTEX_GENERIC_FMT) % card_info, false)

## 格式化卡牌展示描述文本
func _format_card_info(card: CardInstance) -> String:
	if card == null or card.definition == null:
		return ""
	if card.definition.card_type == CardDefinition.CardType.ABILITY or card.definition.card_type == CardDefinition.CardType.ETERNAL_SKILL:
		return "【%s】" % card.definition.description
	var cname := ThemeStyles.get_suit_name_cn(card.definition.primary_color)
	var csym := ThemeStyles.get_suit_symbol(card.definition.primary_color)
	return tr(LocalizationKeys.UI_SM_PLAY_CARD_INFO_FMT) % [cname, csym, card.get_effective_number()]
