# 牌桌规则反馈与营地引导横幅调度器 (右侧规则反馈文案、切回合防冲刷保护、营地悬浮横幅、能力卡播报)
class_name BoardFeedbackPresenter
extends BoardPresenterBase

const LocalizationKeys = preload("res://scripts/presentation/LocalizationKeys.gd")
const REF_RULE_EXPLANATION_LABEL := &"rule_explanation_label"

var rule_explanation_label: Label = null
var camp_guidance_banner: PanelContainer = null
var camp_guidance_label: Label = null
var pending_ability_feedback: String = ""
var _camp_banner_tween: Tween = null

func _on_setup(refs: Dictionary) -> void:
	rule_explanation_label = refs.get(REF_RULE_EXPLANATION_LABEL, null) as Label
	pending_ability_feedback = ""
	ensure_camp_guidance_banner()

func _on_render(state: GameState) -> void:
	sync_camp_reward_guidance(state)

func ensure_camp_guidance_banner() -> void:
	if camp_guidance_banner != null and is_instance_valid(camp_guidance_banner):
		return
	camp_guidance_banner = PanelContainer.new()
	camp_guidance_banner.name = "CampGuidanceBanner"
	camp_guidance_banner.visible = false
	camp_guidance_banner.z_index = 45
	camp_guidance_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	camp_guidance_banner.anchor_left = 0.5
	camp_guidance_banner.anchor_right = 0.5
	camp_guidance_banner.anchor_top = 0.0
	camp_guidance_banner.anchor_bottom = 0.0
	camp_guidance_banner.offset_left = -350.0
	camp_guidance_banner.offset_right = 350.0
	camp_guidance_banner.offset_top = 10.0
	camp_guidance_banner.offset_bottom = 64.0
	camp_guidance_banner.pivot_offset = Vector2(350.0, 27.0)

	var sb := ThemeStyles.make_flat_style(ThemeStyles.COLOR_BANNER_CAMP_BG, ThemeStyles.COLOR_CAMP_SLOT_BORDER, ThemeStyles.RADIUS_LG, 3)
	sb.shadow_color = ThemeStyles.COLOR_CAMP_SLOT_SHADOW
	sb.shadow_size = 12
	sb.content_margin_left = 20.0
	sb.content_margin_right = 20.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	camp_guidance_banner.add_theme_stylebox_override("panel", sb)

	camp_guidance_label = Label.new()
	camp_guidance_label.name = "CampGuidanceLabel"
	camp_guidance_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	camp_guidance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	camp_guidance_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	camp_guidance_label.text = tr(LocalizationKeys.UI_BOARD_CAMP_BANNER)
	camp_guidance_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_TITLE)
	camp_guidance_label.add_theme_color_override("font_color", ThemeStyles.COLOR_BANNER_CAMP_TEXT)
	camp_guidance_banner.add_child(camp_guidance_label)

	if _board_view != null and is_instance_valid(_board_view):
		_board_view.add_child(camp_guidance_banner)

func _is_turn_idle_msg(text: String) -> bool:
	var turn_prefix: String = tr(LocalizationKeys.UI_SM_IDLE_DEFAULT_FMT).get_slice("%s", 0)
	return text.begins_with("当前轮到") or (turn_prefix != "" and text.begins_with(turn_prefix))

func show_feedback(text: String, is_warning: bool, preserve_turn_guard: bool = false) -> void:
	if preserve_turn_guard:
		var is_turn_msg := _is_turn_idle_msg(text)
		if not is_warning and pending_ability_feedback != "" and is_turn_msg:
			var preserved := pending_ability_feedback
			pending_ability_feedback = ""
			show_feedback(preserved, false, false)
			return
		if is_warning or not is_turn_msg:
			pending_ability_feedback = ""
	if rule_explanation_label != null and is_instance_valid(rule_explanation_label):
		rule_explanation_label.text = text
		rule_explanation_label.add_theme_color_override("font_color", ThemeStyles.COLOR_STATUS_DANGER if is_warning else ThemeStyles.COLOR_LIGHT_TEXT)

func set_pending_ability_feedback(msg: String) -> void:
	pending_ability_feedback = msg

func sync_camp_reward_guidance(state: GameState) -> void:
	if state == null:
		return
	ensure_camp_guidance_banner()
	if state.phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
		if camp_guidance_banner != null and is_instance_valid(camp_guidance_banner):
			var was_hidden := not camp_guidance_banner.visible
			camp_guidance_banner.visible = true
			if camp_guidance_label != null:
				camp_guidance_label.text = tr(LocalizationKeys.UI_BOARD_CAMP_BANNER)
			if was_hidden and _is_tree_ready():
				_kill_camp_banner_tween()
				camp_guidance_banner.modulate = Color.WHITE
				var reduce := _tween_group.is_reduce_motion()
				if reduce:
					camp_guidance_banner.scale = Vector2.ONE
				else:
					camp_guidance_banner.scale = Vector2(0.88, 0.88)
					var pop_tween := _create_tween(&"camp_banner_pop", camp_guidance_banner)
					if pop_tween != null:
						pop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
						pop_tween.tween_property(camp_guidance_banner, "scale", Vector2.ONE, 0.24)
					_camp_banner_tween = _create_tween(&"camp_banner_pulse", camp_guidance_banner)
					if _camp_banner_tween != null:
						_camp_banner_tween.set_loops()
						_camp_banner_tween.tween_property(camp_guidance_banner, "modulate", ThemeStyles.COLOR_PULSE_BANNER, 0.55)
						_camp_banner_tween.tween_property(camp_guidance_banner, "modulate", Color.WHITE, 0.55)
		show_feedback(tr(LocalizationKeys.UI_BOARD_CAMP_FEEDBACK), false)
	else:
		_kill_camp_banner_tween()
		if camp_guidance_banner != null and is_instance_valid(camp_guidance_banner):
			camp_guidance_banner.visible = false
			camp_guidance_banner.scale = Vector2.ONE
			camp_guidance_banner.modulate = Color.WHITE

func report_heart_restored(msg: String) -> void:
	if pending_ability_feedback == "":
		pending_ability_feedback = msg
	show_feedback(msg, false)

func report_mummy_draw_started(total_draws: int) -> void:
	var msg := tr(LocalizationKeys.UI_SM_IDLE_MUMMY_DRAW_FMT) % [total_draws, total_draws]
	pending_ability_feedback = msg
	show_feedback(msg, false)

func report_mummy_card_drawn(state: GameState, target_seat_id: int, card_instance_id: int, remaining_draws: int) -> void:
	if state == null:
		return
	var target_p: PlayerState = state.get_player(target_seat_id)
	var t_name: String = target_p.seat_name if target_p != null else (tr(LocalizationKeys.UI_BOARD_SEAT_FALLBACK_FMT) % target_seat_id)
	var card_name: String = _format_card_brief(state.get_card(card_instance_id))
	if remaining_draws > 0:
		var total_cnt: int = state.pending_mummy_drawn_cards.size() + remaining_draws
		var msg := tr(LocalizationKeys.UI_BOARD_MUMMY_STEP_FMT) % [t_name, card_name, remaining_draws, total_cnt]
		pending_ability_feedback = msg
		show_feedback(msg, false)
	else:
		var msg := tr(LocalizationKeys.UI_BOARD_MUMMY_DONE_FMT) % [t_name, card_name]
		pending_ability_feedback = msg
		show_feedback(msg, false)

func report_ghost_hands_revealed() -> void:
	var msg := tr(LocalizationKeys.UI_BOARD_GHOST_REVEALED_MSG)
	pending_ability_feedback = msg
	show_feedback(msg, false)

func report_ghost_solo_draw_resolved(state: GameState, drawn_by_seat: Dictionary) -> void:
	if state == null:
		return
	var parts: Array[String] = []
	var any_drawn := false
	for p in state.players:
		var drawn_cid: int = int(drawn_by_seat.get(p.seat_id, -1))
		if drawn_cid >= 0:
			any_drawn = true
			parts.append("%s(+1)" % p.seat_name)
		else:
			parts.append(tr(LocalizationKeys.UI_BOARD_GHOST_DECK_EMPTY_PART_FMT) % p.seat_name)
	var msg: String
	if any_drawn:
		msg = tr(LocalizationKeys.UI_BOARD_GHOST_SOLO_DRAW_FMT) % "、".join(parts)
	else:
		msg = tr(LocalizationKeys.UI_BOARD_GHOST_SOLO_EMPTY)
	pending_ability_feedback = msg
	show_feedback(msg, false)

func report_action_executed_feedback(cmd: GameCommand, state_after: GameState) -> void:
	if not (cmd is PlayCardCommand) or state_after == null:
		return
	var play_cmd := cmd as PlayCardCommand
	var played_card := state_after.get_card(play_cmd.card_instance_id)
	var ab_id: StringName = played_card.definition.ability_id if (played_card != null and played_card.definition != null) else &""
	if play_cmd.destination == PlayCardCommand.DestinationType.VORTEX and ab_id == &"ABILITY_SKELETON":
		var r := state_after.resources
		var restored_prefix: String = tr(LocalizationKeys.UI_BOARD_HEART_RESTORED_FMT).get_slice("%d", 0)
		if pending_ability_feedback.contains("心心恢复成功") or (restored_prefix != "" and pending_ability_feedback.begins_with(restored_prefix)):
			var msg := tr(LocalizationKeys.UI_BOARD_SKELETON_RESTORE_FMT) % [r.available_hearts, r.max_hearts]
			pending_ability_feedback = msg
			show_feedback(msg, false)
		else:
			var msg := tr(LocalizationKeys.UI_BOARD_SKELETON_FULL_MSG)
			pending_ability_feedback = msg
			show_feedback(msg, false)
	elif play_cmd.destination == PlayCardCommand.DestinationType.STAGE_ZONE:
		var et_short := InputStateMachine.get_ability_short_name(ab_id)
		var cnt: int = state_after.stage_a_abilities_played.size()
		var msg: String
		if cnt >= 3:
			msg = tr(LocalizationKeys.UI_BOARD_STAGE_A_STAR6_FMT) % et_short
		else:
			msg = tr(LocalizationKeys.UI_BOARD_STAGE_A_PROGRESS_FMT) % [et_short, cnt]
		pending_ability_feedback = msg
		show_feedback(msg, false)

func _format_card_brief(card: CardInstance) -> String:
	if card == null or card.definition == null:
		return tr(LocalizationKeys.UI_BOARD_BRIEF_UNKNOWN_CARD)
	if card.is_rare_wild():
		return tr(LocalizationKeys.UI_BOARD_BRIEF_RARE_CARD)
	if card.definition.card_type == CardDefinition.CardType.ABILITY:
		return InputStateMachine.get_ability_short_name(card.definition.ability_id) + tr(LocalizationKeys.UI_BOARD_BRIEF_ABILITY_SUFFIX)
	var cname := ThemeStyles.get_suit_name_cn(card.definition.primary_color)
	return "%s %d" % [cname, card.get_effective_number()]

func _kill_camp_banner_tween() -> void:
	_tween_group.kill_tag(&"camp_banner_pop")
	_tween_group.kill_tag(&"camp_banner_pulse")
	_camp_banner_tween = null

func _on_dispose() -> void:
	_kill_camp_banner_tween()
	if camp_guidance_banner != null and is_instance_valid(camp_guidance_banner) and not camp_guidance_banner.is_queued_for_deletion():
		camp_guidance_banner.queue_free()
	camp_guidance_banner = null
	camp_guidance_label = null
	rule_explanation_label = null
	pending_ability_feedback = ""
