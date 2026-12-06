# 牌桌输入与动作路由控制器 (操作模式按钮、配方按钮、快捷键与各类点击事件路由至 InputStateMachine)
class_name BoardInputRouter
extends BoardPresenterBase

signal vortex_inspect_requested()
signal craft_button_blocked(err_msg: String)
signal state_visual_sync_requested(new_state: InputStateMachine.State, context: StateChangeContext)

const SUPPRESSED_TOOLTIP_BTN := preload("res://scenes/ui/SuppressedTooltipButton.gd")

const REF_BTN_MODE_PLAY := &"btn_mode_play"
const REF_BTN_MODE_CRAFT := &"btn_mode_craft"
const REF_BTN_MODE_GIVE := &"btn_mode_give"
const REF_BTN_CANCEL_ACTION := &"btn_cancel_action"
const REF_BTN_CONFIRM_CRAFT := &"btn_confirm_craft"
const REF_BTN_CONFIRM_GIVE := &"btn_confirm_give"
const REF_GIVE_SUB_PANEL := &"give_sub_panel"
const REF_RECIPE_BUTTONS := &"recipe_buttons"
const REF_STAGE_ABILITY_SLOT := &"stage_ability_slot"
const REF_VORTEX_SLOT := &"vortex_slot"
const REF_REVIVAL_AREA := &"revival_area"

const RECIPE_CONFIGS: Dictionary = {
	RuleEngine.RECIPE_1: {"text_key": LocalizationKeys.UI_RECIPE_1_SHORT, "tooltip_key": LocalizationKeys.UI_RECIPE_1_TOOLTIP},
	RuleEngine.RECIPE_2: {"text_key": LocalizationKeys.UI_RECIPE_2_SHORT, "tooltip_key": LocalizationKeys.UI_RECIPE_2_TOOLTIP},
	RuleEngine.RECIPE_3: {"text_key": LocalizationKeys.UI_RECIPE_3_SHORT, "tooltip_key": LocalizationKeys.UI_RECIPE_3_TOOLTIP},
	RuleEngine.RECIPE_4: {"text_key": LocalizationKeys.UI_RECIPE_4_SHORT, "tooltip_key": LocalizationKeys.UI_RECIPE_4_TOOLTIP},
	RuleEngine.RECIPE_5: {"text_key": LocalizationKeys.UI_RECIPE_5_SHORT, "tooltip_key": LocalizationKeys.UI_RECIPE_5_TOOLTIP},
	RuleEngine.RECIPE_6: {"text_key": LocalizationKeys.UI_RECIPE_6_SHORT, "tooltip_key": LocalizationKeys.UI_RECIPE_6_TOOLTIP},
	RuleEngine.RECIPE_7: {"text_key": LocalizationKeys.UI_RECIPE_7_SHORT, "tooltip_key": LocalizationKeys.UI_RECIPE_7_TOOLTIP},
	RuleEngine.RECIPE_8: {"text_key": LocalizationKeys.UI_RECIPE_8_SHORT, "tooltip_key": LocalizationKeys.UI_RECIPE_8_TOOLTIP}
}

var _state_machine: InputStateMachine = null
var btn_mode_play: Button = null
var btn_mode_craft: Button = null
var btn_mode_give: Button = null
var btn_cancel_action: Button = null
var btn_confirm_craft: Button = null
var btn_confirm_give: Button = null
var give_sub_panel: VBoxContainer = null
var recipe_buttons: Dictionary = {}
var stage_ability_slot: PanelContainer = null
var vortex_slot: PanelContainer = null
var revival_area: RevivalAreaView = null

func _on_setup(refs: Dictionary) -> void:
	_state_machine = refs.get(REF_STATE_MACHINE, null) as InputStateMachine
	btn_mode_play = refs.get(REF_BTN_MODE_PLAY, null) as Button
	btn_mode_craft = refs.get(REF_BTN_MODE_CRAFT, null) as Button
	btn_mode_give = refs.get(REF_BTN_MODE_GIVE, null) as Button
	btn_cancel_action = refs.get(REF_BTN_CANCEL_ACTION, null) as Button
	btn_confirm_craft = refs.get(REF_BTN_CONFIRM_CRAFT, null) as Button
	btn_confirm_give = refs.get(REF_BTN_CONFIRM_GIVE, null) as Button
	give_sub_panel = refs.get(REF_GIVE_SUB_PANEL, null) as VBoxContainer
	var ext_recipes = refs.get(REF_RECIPE_BUTTONS, null)
	recipe_buttons = ext_recipes if ext_recipes is Dictionary else {}
	stage_ability_slot = refs.get(REF_STAGE_ABILITY_SLOT, null) as PanelContainer
	vortex_slot = refs.get(REF_VORTEX_SLOT, null) as PanelContainer
	revival_area = refs.get(REF_REVIVAL_AREA, null) as RevivalAreaView

	_init_button_styles()
	_bind_actions()

func set_state_machine(sm: InputStateMachine) -> void:
	_state_machine = sm

func _init_button_styles() -> void:
	for btn in [btn_mode_play, btn_mode_craft, btn_mode_give, btn_cancel_action, btn_confirm_give]:
		if btn != null:
			ThemeStyles.apply_button_theme(btn)
	if btn_mode_play != null:
		btn_mode_play.visible = false
	if btn_mode_craft != null:
		btn_mode_craft.visible = false
	for r_id in recipe_buttons:
		var btn: Button = recipe_buttons[r_id]
		if btn != null:
			ThemeStyles.apply_button_theme(btn)
			var cfg: Dictionary = RECIPE_CONFIGS.get(r_id, {})
			if not cfg.is_empty():
				btn.text = tr(cfg.get("text_key", &""))
				btn.tooltip_text = tr(cfg.get("tooltip_key", &""))
				if not btn.has_method("_make_custom_tooltip"):
					btn.set_script(SUPPRESSED_TOOLTIP_BTN)

func _bind_actions() -> void:
	var btn_pairs := [
		[btn_mode_play, on_btn_play_pressed],
		[btn_mode_craft, on_btn_craft_pressed],
		[btn_mode_give, on_btn_give_pressed],
		[btn_cancel_action, on_btn_cancel_pressed],
		[btn_confirm_craft, on_btn_confirm_craft_pressed],
		[btn_confirm_give, on_btn_confirm_give_pressed],
	]
	for pair in btn_pairs:
		var b: Button = pair[0]
		var cb: Callable = pair[1]
		if b != null and not b.pressed.is_connected(cb):
			b.pressed.connect(cb)

	if stage_ability_slot != null and not stage_ability_slot.slot_clicked.is_connected(_on_stage_ability_slot_clicked):
		stage_ability_slot.slot_clicked.connect(_on_stage_ability_slot_clicked)
	if vortex_slot != null:
		if not vortex_slot.slot_clicked.is_connected(_on_vortex_slot_clicked):
			vortex_slot.slot_clicked.connect(_on_vortex_slot_clicked)
		if not vortex_slot.inspect_requested.is_connected(_on_vortex_inspect_requested):
			vortex_slot.inspect_requested.connect(_on_vortex_inspect_requested)
	if revival_area != null and not revival_area.shrine_slot_selected.is_connected(_on_shrine_slot_selected):
		revival_area.shrine_slot_selected.connect(_on_shrine_slot_selected)

	for r_id in recipe_buttons:
		var btn: Button = recipe_buttons[r_id]
		if btn != null:
			btn.set_meta("recipe_id", r_id)
			for conn in btn.pressed.get_connections():
				if conn.callable.get_method() == "_on_recipe_action_button_pressed":
					btn.pressed.disconnect(conn.callable)
			btn.pressed.connect(_on_recipe_action_button_pressed.bind(btn))

func _on_render(state: GameState) -> void:
	if btn_mode_craft != null:
		var has_unpurified := state.has_unpurified_eternal()
		if not has_unpurified:
			btn_mode_craft.disabled = true
			btn_mode_craft.tooltip_text = tr(LocalizationKeys.UI_BOARD_CRAFT_DISABLED_TIP)
		else:
			btn_mode_craft.disabled = false
			btn_mode_craft.tooltip_text = tr(LocalizationKeys.UI_BOARD_CRAFT_ENABLED_TIP)

func handle_unhandled_input(event: InputEvent, viewport: Viewport, is_ghost_dialog_visible: bool) -> void:
	if is_ghost_dialog_visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			if viewport != null:
				viewport.set_input_as_handled()
		return
	var is_locked_phase := false
	var st := _get_state()
	if st != null:
		is_locked_phase = (st.phase == GameState.Phase.AWAITING_MUMMY_DRAW or st.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if _state_machine != null and (_state_machine.current_state != InputStateMachine.State.IDLE or is_locked_phase):
				_state_machine.cancel_action()
				if viewport != null:
					viewport.set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if _state_machine != null and (_state_machine.current_state != InputStateMachine.State.IDLE or is_locked_phase):
			_state_machine.cancel_action()
			if viewport != null:
				viewport.set_input_as_handled()

func on_slot_clicked(row: int, slot: int, is_river: bool) -> void:
	if _state_machine != null:
		_state_machine.on_slot_clicked(row, slot, is_river)

func on_seat_panel_clicked(sid: int) -> void:
	var st := _get_state()
	if st != null and st.phase == GameState.Phase.AWAITING_MUMMY_DRAW:
		if _state_machine != null:
			_state_machine.submit_mummy_draw_seat(sid)
		return
	if _state_machine != null and _state_machine.current_state == InputStateMachine.State.GIVE_MODE:
		_state_machine.set_give_target_seat(sid)

func on_active_hand_card_rotated(cid: int, is_rotated: bool) -> void:
	var st := _get_state()
	if st == null:
		return
	var card := st.get_card(cid)
	if card != null:
		card.is_rotated = is_rotated
		ThemeStyles.play_ui_sfx(&"C-05", 0.03)
	if _state_machine != null and _state_machine.current_state == InputStateMachine.State.PLAY_MODE and _state_machine.selected_hand_card_id == cid:
		_state_machine.refresh_play_mode_highlights()

func on_active_hand_card_clicked(cid: int) -> void:
	var st := _get_state()
	if st != null and st.phase == GameState.Phase.AWAITING_MUMMY_DRAW and _state_machine != null:
		var card := st.get_card(cid)
		if card != null and card.owner_seat_id >= 0:
			_state_machine.submit_mummy_draw_seat(card.owner_seat_id)
		return
	if _state_machine != null:
		ThemeStyles.play_ui_sfx(&"C-02", 0.04)
		_state_machine.on_hand_card_clicked(cid)

func on_inactive_hand_card_clicked(seat_id: int) -> void:
	var st := _get_state()
	if st == null:
		return
	if st.phase == GameState.Phase.AWAITING_MUMMY_DRAW and seat_id >= 0 and _state_machine != null:
		_state_machine.submit_mummy_draw_seat(seat_id)
		return
	if _state_machine != null and _state_machine.current_state == InputStateMachine.State.GIVE_MODE and seat_id >= 0:
		_state_machine.set_give_target_seat(seat_id)
		return
	_emit_feedback(tr(LocalizationKeys.UI_BOARD_INACTIVE_HAND_HINT_FMT) % st.get_current_player().seat_name, false)

func on_golem_panel_mummy_clicked(seat_id: int) -> void:
	var st := _get_state()
	if st != null and st.phase == GameState.Phase.AWAITING_MUMMY_DRAW and _state_machine != null and seat_id >= 0:
		_state_machine.submit_mummy_draw_seat(seat_id)

func on_btn_play_pressed() -> void:
	if _state_machine != null:
		_state_machine.cancel_to_idle()

func on_btn_craft_pressed() -> void:
	var st := _get_state()
	if st != null and not st.has_unpurified_eternal():
		var err_msg := tr(LocalizationKeys.UI_BOARD_CRAFT_BLOCKED_MSG)
		craft_button_blocked.emit(err_msg)
		if _state_machine != null:
			_state_machine.feedback_updated.emit(err_msg, true)
		return
	if _state_machine != null:
		_state_machine.start_craft_mode(&"")

func on_btn_give_pressed() -> void:
	if _state_machine != null:
		_state_machine.start_give_mode()

func on_btn_cancel_pressed() -> void:
	if _state_machine != null:
		_state_machine.cancel_action()

func on_recipe_button_pressed(r_id: StringName) -> void:
	if _state_machine != null and _state_machine.current_state == InputStateMachine.State.ABILITY_TARGET_MODE and _state_machine.pending_ability_id == &"ABILITY_WITCH":
		_state_machine.select_witch_recipe(r_id)
		return
	if _state_machine != null:
		if _state_machine.current_state == InputStateMachine.State.CRAFT_MODE and _state_machine.selected_craft_recipe == r_id:
			_state_machine.cancel_action()
			return
		_state_machine.start_craft_mode(r_id)

func on_btn_confirm_craft_pressed() -> void:
	if _state_machine != null:
		_state_machine.confirm_action()

func on_btn_confirm_give_pressed() -> void:
	if _state_machine != null:
		_state_machine.confirm_action()

func on_state_changed(new_state: InputStateMachine.State, context: StateChangeContext) -> void:
	if btn_mode_play != null:
		btn_mode_play.visible = false
	if btn_mode_craft != null:
		btn_mode_craft.visible = false
	if btn_mode_give != null:
		btn_mode_give.modulate = ThemeStyles.COLOR_PULSE_ABILITY if new_state == InputStateMachine.State.GIVE_MODE else Color.WHITE
	if btn_cancel_action != null:
		btn_cancel_action.visible = (new_state != InputStateMachine.State.IDLE)
	if give_sub_panel != null:
		give_sub_panel.visible = (new_state == InputStateMachine.State.GIVE_MODE)
	if btn_confirm_craft != null:
		btn_confirm_craft.visible = (new_state == InputStateMachine.State.CRAFT_MODE)

	var ctx: StateChangeContext = _parse_state_context(context)
	_update_give_confirm_button_state(new_state, ctx)
	state_visual_sync_requested.emit(new_state, ctx)

func _update_give_confirm_button_state(new_state: InputStateMachine.State, ctx: StateChangeContext) -> void:
	if btn_confirm_give == null:
		return
	if new_state != InputStateMachine.State.GIVE_MODE:
		btn_confirm_give.disabled = true
		btn_confirm_give.modulate = Color.WHITE
		btn_confirm_give.tooltip_text = ""
		return
	var st := _get_state()
	var has_skel := (st != null and st.is_curse_active(CurseFilter.CURSE_SKELETON_GIVE_TAX))
	var has_card := (ctx.give_card_id != -1)
	var has_target := (ctx.target_seat != -1)
	var has_extra := (not has_skel) or (ctx.extra_discard != -1)
	var is_ready := has_card and has_target and has_extra
	btn_confirm_give.disabled = not is_ready
	if is_ready:
		btn_confirm_give.modulate = Color.WHITE
		btn_confirm_give.add_theme_color_override("font_color", ThemeStyles.COLOR_GIVE_TARGET_EMERALD)
		btn_confirm_give.tooltip_text = tr(LocalizationKeys.UI_BOARD_GIVE_CONFIRM_READY_TIP)
	else:
		btn_confirm_give.modulate = ThemeStyles.COLOR_BTN_NO_TARGET_DIM
		btn_confirm_give.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_DISABLED)
		if has_skel and has_card and has_target and not has_extra:
			btn_confirm_give.tooltip_text = tr(LocalizationKeys.UI_BOARD_GIVE_CONFIRM_SKELETON_TIP)
		else:
			btn_confirm_give.tooltip_text = tr(LocalizationKeys.UI_BOARD_GIVE_CONFIRM_DISABLED_TIP)

func _parse_state_context(context: StateChangeContext) -> StateChangeContext:
	return context if context != null else StateChangeContext.empty()

func _on_recipe_action_button_pressed(btn: Button) -> void:
	var r_id = btn.get_meta("recipe_id", &"")
	if r_id != &"":
		on_recipe_button_pressed(r_id)

func _on_stage_ability_slot_clicked(card_id: int) -> void:
	if _state_machine != null:
		_state_machine.play_card_to_stage_zone(card_id)

func _on_vortex_slot_clicked(card_id: int) -> void:
	if _state_machine != null:
		_state_machine.play_card_to_vortex(card_id)

func _on_vortex_inspect_requested() -> void:
	vortex_inspect_requested.emit()

func _on_shrine_slot_selected(slot_index: int, eternal_id: StringName) -> void:
	on_shrine_slot_selected(slot_index, eternal_id)

func on_shrine_slot_selected(slot_index: int, eternal_id: StringName) -> void:
	if _state_machine != null and _state_machine.current_state == InputStateMachine.State.ABILITY_TARGET_MODE and _state_machine.pending_ability_id == &"ABILITY_WITCH":
		var st_w := _get_state()
		if st_w != null:
			var et_w: EternalState = st_w.get_eternal(eternal_id)
			if et_w != null and et_w.status == EternalState.Status.PURIFIED:
				_emit_feedback(tr(LocalizationKeys.UI_BOARD_WITCH_PURIFIED_ERR), true)
				return
		_state_machine.select_witch_target_eternal(slot_index, eternal_id)
		return

	if _state_machine != null and _state_machine.current_state == InputStateMachine.State.CRAFT_MODE:
		var st := _get_state()
		if st != null:
			var et: EternalState = st.get_eternal(eternal_id)
			if et != null and et.status == EternalState.Status.PURIFIED:
				_emit_feedback(tr(LocalizationKeys.UI_BOARD_CRAFT_PURIFIED_ERR), true)
				return
		_state_machine.select_craft_target_eternal(slot_index, eternal_id)

func _on_dispose() -> void:
	var btn_pairs := [
		[btn_mode_play, on_btn_play_pressed],
		[btn_mode_craft, on_btn_craft_pressed],
		[btn_mode_give, on_btn_give_pressed],
		[btn_cancel_action, on_btn_cancel_pressed],
		[btn_confirm_craft, on_btn_confirm_craft_pressed],
		[btn_confirm_give, on_btn_confirm_give_pressed],
	]
	for pair in btn_pairs:
		var b: Button = pair[0]
		var cb: Callable = pair[1]
		if b != null and is_instance_valid(b) and b.pressed.is_connected(cb):
			b.pressed.disconnect(cb)

	if stage_ability_slot != null and is_instance_valid(stage_ability_slot) and stage_ability_slot.slot_clicked.is_connected(_on_stage_ability_slot_clicked):
		stage_ability_slot.slot_clicked.disconnect(_on_stage_ability_slot_clicked)
	if vortex_slot != null and is_instance_valid(vortex_slot):
		if vortex_slot.slot_clicked.is_connected(_on_vortex_slot_clicked):
			vortex_slot.slot_clicked.disconnect(_on_vortex_slot_clicked)
		if vortex_slot.inspect_requested.is_connected(_on_vortex_inspect_requested):
			vortex_slot.inspect_requested.disconnect(_on_vortex_inspect_requested)
	if revival_area != null and is_instance_valid(revival_area) and revival_area.shrine_slot_selected.is_connected(_on_shrine_slot_selected):
		revival_area.shrine_slot_selected.disconnect(_on_shrine_slot_selected)
	for r_id in recipe_buttons:
		var btn: Button = recipe_buttons[r_id]
		if btn != null and is_instance_valid(btn):
			for conn in btn.pressed.get_connections():
				if conn.callable.get_method() == "_on_recipe_action_button_pressed":
					btn.pressed.disconnect(conn.callable)

	_state_machine = null
	btn_mode_play = null
	btn_mode_craft = null
	btn_mode_give = null
	btn_cancel_action = null
	btn_confirm_craft = null
	btn_confirm_give = null
	give_sub_panel = null
	recipe_buttons.clear()
	stage_ability_slot = null
	vortex_slot = null
	revival_area = null
