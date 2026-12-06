# 牌桌总视图 (Thin Facade + Lifecycle Coordinator：统筹 9 大 Presenter 装配与信号路由)
class_name BoardView
extends Control

signal restart_game_requested()
signal return_to_stage_select_requested()
signal pause_requested()
signal settings_requested()

const PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")
const PREFAB_SEAT_PANEL := preload("res://scenes/components/PlayerSeatPanel.tscn")
const PREFAB_TOKEN := preload("res://scenes/components/ResourceToken.tscn")
const PREFAB_PAUSE_DIALOG := preload("res://scenes/ui/PauseDialog.tscn")
const PREFAB_SETTINGS_DIALOG := preload("res://scenes/ui/SettingsDialog.tscn")
const PREFAB_HOVER_TOOLTIP := preload("res://scenes/ui/UniversalHoverTooltip.tscn")

const UNIQUE_NODE_MAP := {
	&"jewel_workshop": "%LeftJewelWorkshop", &"field_board_area": "%CenterFieldPanel", &"stage_column_area": "%RightObjectivePanel", &"river_container": "%RiverSection", &"revival_area": "%RevivalAreaView",
	&"stage_title_label": "%StageTitleLabel", &"pause_button": "%PauseButton", &"settings_button": "%SettingsButton", &"jewel_count_label": "%JewelCountLabel", &"jewel_grid": "%JewelGrid", &"btn_confirm_craft": "%BtnConfirmCraft",
	&"row_mountain_eternals": "%Eternals0", &"seal_bonus_0": "%SealBonus0", &"row_cave_eternals": "%Eternals1", &"heart_count_label": "%HeartLabel", &"heart_tray": "%HeartBox",
	&"row_camp_eternals": "%Eternals2", &"stage_ability_slot": "%StageAbilitySlot", &"ability_slot_label": "%AbilitySlotLabel", &"vortex_slot": "%VortexSlot", &"vortex_slot_label": "%VortexSlotLabel",
	&"btn_mode_play": "%BtnPlayMode", &"btn_mode_craft": "%BtnCraftMode", &"btn_mode_give": "%BtnGiveMode", &"btn_cancel_action": "%BtnCancel", &"give_sub_panel": "%GiveSubPanel",
	&"give_target_label": "%TargetLabel", &"btn_confirm_give": "%BtnConfirmGive", &"rule_explanation_label": "%RuleLabel", &"river_slots_container": "%RiverSlots", &"river_count_label": "%RiverCountLabel",
	&"river_rare_preview": "%RarePreviewLabel", &"left_seats_container": "%LeftSeatsBox", &"right_seats_container": "%RightSeatsBox", &"center_hand_area": "%CenterHandArea", &"hand_container": "%HandCards",
	&"solo_golems_tray": "%SoloGolemsTray",
}

var engine: GameEngine
var state_machine: InputStateMachine
var sync_controller: PresentationSyncController = null
var anim_scheduler: BoardAnimationScheduler = null
var pause_dialog: PauseDialog
var settings_dialog: SettingsDialog = null
var vortex_inspect_dialog: VortexInspectDialog = null
var ghost_reveal_dialog: GhostRevealDialog = null
var _is_restarting: bool = false
var _last_sync_handled_purify: bool = false
var _flight_fx: BoardFlightFx = BoardFlightFx.new()
var vfx_controller: BoardVfxController = BoardVfxController.new()
var hover_3d_controller: CardHover3DController = null
var _bound_engine_signals: Array = []
var _bound_sm_signals: Array = []

# 9 大专职 Presenter / Router
var top_bar_presenter: BoardTopBarPresenter
var seat_presenter: BoardSeatPresenter
var feedback_presenter: BoardFeedbackPresenter
var input_router: BoardInputRouter
var terrain_presenter: BoardTerrainPresenter
var river_presenter: BoardRiverPresenter
var workshop_presenter: BoardWorkshopPresenter
var hand_presenter: BoardHandPresenter
var revival_coordinator: BoardRevivalCoordinator
var _presenters: Array[BoardPresenterBase] = []

# %UniqueName 控件引用与外部测试兼容门面属性
var jewel_workshop
var field_board_area
var stage_column_area
var river_container
var stage_title_label: Label
var pause_button: Button
var settings_button: Button
var revival_area: RevivalAreaView
var jewel_count_label: Label
var jewel_grid: GridContainer
var btn_recipe_basic: Button
var btn_recipe_color: Button
var btn_recipe_159: Button
var btn_confirm_craft: Button
var row_mountain_tag: Label
var row_cave_tag: Label
var row_camp_tag: Label
var row_terrain_tags: Array[Label] = []
var row_mountain_slots: HBoxContainer
var row_mountain_eternals: HBoxContainer
var seal_bonus_0: Label
var row_cave_slots: HBoxContainer
var row_cave_eternals: HBoxContainer
var heart_count_label: Label
var heart_tray: BoxContainer
var row_camp_slots: HBoxContainer
var row_camp_eternals: HBoxContainer
var stage_ability_slot: PanelContainer
var ability_slot_label: Label
var vortex_slot: PanelContainer
var vortex_slot_label: Label
var btn_mode_play: Button
var btn_mode_craft: Button
var btn_mode_give: Button
var btn_cancel_action: Button
var give_sub_panel: VBoxContainer
var give_target_label: Label
var btn_confirm_give: Button
var rule_explanation_label: Label
var river_slots_container: HBoxContainer
var river_count_label: Label
var river_rare_preview: Label
var left_seats_container: VBoxContainer
var right_seats_container: VBoxContainer
var center_hand_area: VBoxContainer
var hand_container: HBoxContainer
var solo_golems_tray: HBoxContainer
var hover_tooltip: UniversalHoverTooltip

# 共享容器引用 (直接传入 Presenter 读写，保证测试零拷贝兼容)
var recipe_buttons: Dictionary = {}
var field_slot_nodes: Array = []
var river_slot_nodes: Array[CardSlot] = []
var row_eternal_nodes: Array[Array] = [[], [], []]
var eternal_view_nodes: Dictionary = {}
var seat_panel_nodes: Dictionary = {}
var hand_card_nodes: Dictionary = {}
var heart_token_nodes: Array[ResourceToken] = []
var jewel_token_nodes: Array[ResourceToken] = []
var star_token_nodes: Array[ResourceToken] = []

# 兼容属性透传代理
var pending_revival_row: int:
	get: return revival_coordinator.pending_revival_row if revival_coordinator else -1
	set(v): if revival_coordinator: revival_coordinator.pending_revival_row = v
var pending_revival_candidates: Array[StringName]:
	get: return revival_coordinator.pending_revival_candidates if revival_coordinator else []
	set(v): if revival_coordinator: revival_coordinator.pending_revival_candidates = v
var camp_guidance_banner: PanelContainer:
	get: return feedback_presenter.camp_guidance_banner if feedback_presenter else null
var camp_guidance_label: Label:
	get: return feedback_presenter.camp_guidance_label if feedback_presenter else null
var _last_available_hearts: int:
	get: return seat_presenter.last_available_hearts if seat_presenter else -1
	set(v): if seat_presenter: seat_presenter.last_available_hearts = v

func _ready() -> void:
	_resolve_unique_nodes()
	ThemeStyles.apply_board_theme_and_texts(self)
	_sync_ui_layers()
	if engine != null and field_slot_nodes.is_empty(): _do_setup()

func _sync_ui_layers() -> void:
	if not is_inside_tree(): return
	if hover_tooltip and is_instance_valid(hover_tooltip): UILayers.mount_to_layer(self, hover_tooltip, UILayers.LAYER_TOOLTIP)
	if vortex_inspect_dialog and is_instance_valid(vortex_inspect_dialog): UILayers.mount_to_layer(self, vortex_inspect_dialog, UILayers.LAYER_MODAL)
	if pause_dialog and is_instance_valid(pause_dialog) and pause_requested.get_connections().is_empty(): UILayers.mount_to_layer(self, pause_dialog, UILayers.LAYER_MODAL)

func _exit_tree() -> void:
	_teardown_runtime()
	for dlg in [vortex_inspect_dialog, hover_tooltip, pause_dialog, ghost_reveal_dialog]:
		if dlg != null and is_instance_valid(dlg) and not dlg.is_queued_for_deletion(): dlg.queue_free()
	vortex_inspect_dialog = null; hover_tooltip = null; pause_dialog = null; ghost_reveal_dialog = null

func _teardown_runtime() -> void:
	_flight_fx.clear()
	if anim_scheduler and is_instance_valid(anim_scheduler):
		anim_scheduler.cancel_all(); anim_scheduler.unbind_sync_signals(_on_sync_batch_dispatched, _on_sync_batch_skipped)
	if engine and engine.get_events():
		var ev := engine.get_events()
		for pair in _bound_engine_signals: if ev.is_connected(pair[0], pair[1]): ev.disconnect(pair[0], pair[1])
	_bound_engine_signals.clear()
	if state_machine:
		for pair in _bound_sm_signals: if state_machine.is_connected(pair[0], pair[1]): state_machine.disconnect(pair[0], pair[1])
		state_machine = null
	_bound_sm_signals.clear()
	for p in _presenters: if p != null: p.dispose()
	_presenters.clear()
	if vfx_controller != null: vfx_controller.dispose()
	if hover_3d_controller != null and is_instance_valid(hover_3d_controller):
		hover_3d_controller.dispose()
		hover_3d_controller.queue_free()
	hover_3d_controller = null
	for prop in [&"top_bar_presenter", &"seat_presenter", &"feedback_presenter", &"input_router", &"terrain_presenter", &"river_presenter", &"workshop_presenter", &"hand_presenter", &"revival_coordinator"]: set(prop, null)
	for c in [field_slot_nodes, river_slot_nodes, eternal_view_nodes, seat_panel_nodes, hand_card_nodes, heart_token_nodes, jewel_token_nodes, star_token_nodes]: c.clear()
	row_eternal_nodes = [[], [], []]

func _ensure_anim_scheduler() -> void:
	if anim_scheduler == null or not is_instance_valid(anim_scheduler):
		anim_scheduler = BoardAnimationScheduler.new(); anim_scheduler.name = "BoardAnimationScheduler"; add_child(anim_scheduler)
	anim_scheduler.setup(sync_controller if is_instance_valid(sync_controller) else null, self)
	for p in _presenters: if p != null: p.set_anim_scheduler(anim_scheduler)

func setup(p_engine: GameEngine) -> void:
	_teardown_runtime(); engine = p_engine; _do_setup()
func set_presentation_sync_controller(controller: PresentationSyncController) -> void:
	sync_controller = controller; _ensure_anim_scheduler()
	anim_scheduler.bind_sync_controller(controller, engine, _on_sync_batch_dispatched, _on_sync_batch_skipped, _on_presentation_sync_requested)
func acquire_presentation_ticket(tag: String, custom_timeout_sec: float = 3.0) -> int:
	return sync_controller.acquire_ticket(tag, custom_timeout_sec) if (sync_controller != null and is_instance_valid(sync_controller)) else -1
func release_presentation_ticket(ticket_id: int) -> void:
	if ticket_id > 0 and sync_controller != null and is_instance_valid(sync_controller): sync_controller.release_ticket(ticket_id)

func _do_setup() -> void:
	_resolve_unique_nodes(); _ensure_anim_scheduler()
	for pair in [[get_node_or_null("%GmGrantRareButton"), _on_gm_grant_rare_pressed], [get_node_or_null("%ResetButton"), _on_reset_pressed], [settings_button, _on_settings_pressed], [pause_button, _on_pause_pressed]]:
		if pair[0] != null:
			ThemeStyles.apply_button_theme(pair[0])
			if not pair[0].pressed.is_connected(pair[1]): pair[0].pressed.connect(pair[1])
	state_machine = InputStateMachine.new(engine)
	_init_presenters(); _wire_runtime_signals()
	if vfx_controller != null: vfx_controller.setup(self, engine)
	if hover_3d_controller == null or not is_instance_valid(hover_3d_controller):
		hover_3d_controller = CardHover3DController.new()
		hover_3d_controller.name = "CardHover3DController"
		add_child(hover_3d_controller)
	hover_3d_controller.setup(self)
	if sync_controller != null and is_instance_valid(sync_controller): set_presentation_sync_controller(sync_controller)
	refresh_all(); state_machine.cancel_to_idle()

func _init_presenters() -> void:
	top_bar_presenter = BoardTopBarPresenter.new(); terrain_presenter = BoardTerrainPresenter.new()
	revival_coordinator = BoardRevivalCoordinator.new(); river_presenter = BoardRiverPresenter.new()
	workshop_presenter = BoardWorkshopPresenter.new(); hand_presenter = BoardHandPresenter.new()
	seat_presenter = BoardSeatPresenter.new(); feedback_presenter = BoardFeedbackPresenter.new()
	input_router = BoardInputRouter.new()
	var refs := {
		BoardPresenterBase.REF_BOARD_VIEW: self, BoardPresenterBase.REF_ANIM_SCHEDULER: anim_scheduler,
		BoardTopBarPresenter.REF_PREFAB_TOKEN: PREFAB_TOKEN,
		BoardTerrainPresenter.REF_PREFAB_CARD_SLOT: PREFAB_CARD_SLOT, BoardSeatPresenter.REF_PREFAB_SEAT_PANEL: PREFAB_SEAT_PANEL,
		BoardTopBarPresenter.REF_TURN_LABEL: get_node_or_null("%TurnLabel"), BoardTopBarPresenter.REF_STAR_TRACK_BOX: get_node_or_null("%StarTrack"),
		BoardHandPresenter.REF_CURRENT_PLAYER_LABEL: get_node_or_null("%HandTitle"),
		BoardTerrainPresenter.REF_ROW_SLOT_BOXES: [row_mountain_slots, row_cave_slots, row_camp_slots],
		BoardTerrainPresenter.REF_SEAL_BONUS_LABELS: [seal_bonus_0, get_node_or_null("%SealBonus1"), get_node_or_null("%SealBonus2")],
		BoardRevivalCoordinator.REF_ROW_BOXES_ETERNALS: [row_mountain_eternals, row_cave_eternals, row_camp_eternals],
	}
	for k: StringName in UNIQUE_NODE_MAP: refs[k] = get(k)
	for k: StringName in [&"engine", &"state_machine", &"star_token_nodes", &"row_terrain_tags", &"field_slot_nodes", &"row_eternal_nodes", &"eternal_view_nodes", &"river_slot_nodes", &"recipe_buttons", &"heart_token_nodes", &"jewel_token_nodes", &"hand_card_nodes", &"seat_panel_nodes"]: refs[k] = get(k)
	_presenters = [top_bar_presenter, terrain_presenter, revival_coordinator, river_presenter, hand_presenter, workshop_presenter, seat_presenter, feedback_presenter, input_router]
	for p in _presenters: p.setup(refs); p.feedback_requested.connect(on_feedback_updated); p.tooltip_requested.connect(show_tooltip); p.tooltip_canceled.connect(hide_tooltip); p.refresh_requested.connect(refresh_all)
	for pair in [
		[terrain_presenter.slot_clicked, input_router.on_slot_clicked], [river_presenter.slot_clicked, input_router.on_slot_clicked], [seat_presenter.seat_panel_clicked, input_router.on_seat_panel_clicked],
		[seat_presenter.heart_restored_notified, feedback_presenter.report_heart_restored], [hand_presenter.active_card_clicked, input_router.on_active_hand_card_clicked], [hand_presenter.active_card_rotated, input_router.on_active_hand_card_rotated], [hand_presenter.inactive_card_clicked, input_router.on_inactive_hand_card_clicked],
		[hand_presenter.golem_panel_mummy_clicked, input_router.on_golem_panel_mummy_clicked], [input_router.vortex_inspect_requested, open_vortex_inspect], [input_router.craft_button_blocked, func(msg: String): _on_feedback_updated(msg, true)],
		[input_router.state_visual_sync_requested, _on_state_visual_sync_requested],
	]: pair[0].connect(pair[1])

func refresh_all() -> void:
	if engine == null or engine.get_state() == null: return
	if hover_3d_controller != null and is_instance_valid(hover_3d_controller): hover_3d_controller.clear_hover()
	var st := engine.get_state()
	_flight_fx.capture_before_refresh(self, st)
	for p in _presenters:
		if p != null: p.render(st)
	_sync_all_seat_highlights(state_machine.current_state if state_machine else InputStateMachine.State.IDLE, state_machine.selected_give_target_seat if state_machine else -1)
	_flight_fx.capture_after_refresh(self, st)
func _wire_runtime_signals() -> void:
	var ev := engine.get_events()
	_bound_engine_signals = [
		[&"turn_started", func(s: int, _t = 0): refresh_all(); _flight_fx.call_deferred("dispatch_turn_started_sequence", self, engine, s)],
		[&"hand_replenished", func(s: int, cnt: int): if engine and engine.get_state(): _flight_fx.call_deferred("on_hand_replenished", self, s, cnt, engine.get_state())],
		[&"resources_changed", func(avail_h: int, _sp: int, _j: int, _st: int): if workshop_presenter and engine: workshop_presenter.render(engine.get_state()); if seat_presenter and engine: seat_presenter.handle_resources_changed(avail_h, engine.get_state())],
		[&"river_bonus_triggered", func(s: int, cid: int): _on_feedback_updated(tr(LocalizationKeys.UI_BOARD_RIVER_BONUS_FMT) % s, false); _flight_fx.mark_river_bonus_pending(s, cid)],
		[&"river_cleared", func(): _flight_fx.on_river_cleared(self)],
		[&"eternal_awakened", func(_i, r: int): if revival_coordinator and engine: revival_coordinator.render(engine.get_state()); _flight_fx.mark_revival_discard_pending(r)],
		[&"eternal_curse_appeased", _on_curse_appeased_event],
		[&"eternal_revival_choice_requested", revival_coordinator.on_eternal_revival_choice_requested],
		[&"terrain_changed", terrain_presenter.on_terrain_changed],
		[&"camp_reward_triggered", func(_s, _c): if terrain_presenter and engine: terrain_presenter.refresh_field(engine.get_state()); _sync_camp_reward_guidance()],
		[&"camp_reward_placed", func(_s, _r, _sl, _c): _sync_camp_reward_guidance()],
		[&"mummy_draw_started", func(_s, total: int): refresh_all(); if feedback_presenter: feedback_presenter.report_mummy_draw_started(total)],
		[&"mummy_card_drawn", func(s: int, ts: int, cid: int, rem: int): refresh_all(); if hand_presenter: hand_presenter.highlight_drawn_card(cid); if engine and engine.get_state(): _flight_fx.call_deferred("play_mummy_draw_flight", self, s, ts, cid, engine.get_state()); if feedback_presenter and engine: feedback_presenter.report_mummy_card_drawn(engine.get_state(), ts, cid, rem)],
		[&"ghost_hands_revealed", func(_s): refresh_all(); open_ghost_reveal_dialog(); if feedback_presenter: feedback_presenter.report_ghost_hands_revealed()],
		[&"ghost_solo_draw_resolved", func(_s, d: Dictionary): refresh_all(); if engine and engine.get_state(): _flight_fx.call_deferred("play_ghost_solo_draw_flights", self, d, engine.get_state()); if feedback_presenter and engine: feedback_presenter.report_ghost_solo_draw_resolved(engine.get_state(), d)],
	]
	if sync_controller == null or not is_instance_valid(sync_controller):
		_bound_engine_signals.append([&"presentation_sync_requested", _on_presentation_sync_requested])
	for pair in _bound_engine_signals:
		if not ev.is_connected(pair[0], pair[1]): ev.connect(pair[0], pair[1])
	_bound_sm_signals = [
		[&"command_about_to_execute", func(c): if engine: _flight_fx.prepare_before_command(self, c, engine.get_state())],
		[&"highlight_slots_requested", _on_highlight_slots_requested], [&"feedback_updated", _on_feedback_updated],
		[&"state_changed", _on_state_changed], [&"action_executed", _on_action_executed],
		[&"ability_vortex_inspect_requested", func(_a, _c): open_vortex_inspect(true, true)],
	]
	for pair in _bound_sm_signals:
		if not state_machine.is_connected(pair[0], pair[1]): state_machine.connect(pair[0], pair[1])

func _on_curse_appeased_event(et_id) -> void:
	if sync_controller != null and is_instance_valid(sync_controller) and not sync_controller.should_auto_skip() and engine != null and engine.lifecycle != null and engine.lifecycle.require_presentation_sync:
		if revival_coordinator: revival_coordinator.defer_purify_visual(StringName(et_id))
		return
	if revival_coordinator and engine: revival_coordinator.render(engine.get_state())

func _on_presentation_sync_requested(sync_id: int, context: Dictionary) -> void:
	_on_sync_batch_dispatched(sync_id, context)
func _on_sync_batch_skipped(_sync_id: int, context: Dictionary) -> void:
	_flight_fx.clear_river_pending(); var et_id: StringName = context.get("purified_eternal_id", &"")
	_last_sync_handled_purify = (et_id != &"")
	if et_id != &"" and revival_coordinator and revival_coordinator.revival_area and is_instance_valid(revival_coordinator.revival_area):
		revival_coordinator.revival_area.clear_deferred_purify_visual(et_id)
	refresh_all()
func _on_sync_batch_dispatched(_sync_id: int, context: Dictionary) -> void:
	_last_sync_handled_purify = _flight_fx.dispatch_sync_sequence(self, engine, context)
	if not _last_sync_handled_purify and top_bar_presenter and engine: top_bar_presenter.pop_newly_earned_stars(engine.get_state())
func _play_jewel_purify_vfx(recipe_id: StringName, slot_idx: int, eternal_id: StringName) -> void:
	var start_pos := workshop_presenter.get_recipe_jewel_start_pos(recipe_id) if workshop_presenter else global_position
	if workshop_presenter and engine: workshop_presenter.render(engine.get_state())
	if revival_coordinator:
		revival_coordinator.play_jewel_purify_sequence(start_pos, slot_idx, eternal_id, func(step_done: Callable, task_ctx: Dictionary):
			refresh_all()
			if top_bar_presenter and engine: top_bar_presenter.run_pop_newly_earned_stars_step(engine.get_state(), step_done, task_ctx)
			else: step_done.call())
func _sync_camp_reward_guidance() -> void:
	if engine == null or engine.get_state() == null: return
	var st := engine.get_state()
	if st.phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
		if top_bar_presenter: top_bar_presenter.set_zone_highlights(false, false)
		if river_presenter: river_presenter.clear_highlights()
	if terrain_presenter: terrain_presenter.sync_camp_slot_highlights(st)
	if feedback_presenter: feedback_presenter.sync_camp_reward_guidance(st)
func _on_highlight_slots_requested(legal_slots: Array[SlotRef]) -> void:
	if engine and engine.get_state() and engine.get_state().phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
		_sync_camp_reward_guidance(); return
	if terrain_presenter: terrain_presenter.highlight_field_slots(legal_slots)
	if river_presenter: river_presenter.highlight_river_slots(legal_slots)
	if top_bar_presenter: top_bar_presenter.highlight_zones_from_slots(legal_slots)
func _on_feedback_updated(text: String, is_warning: bool) -> void:
	if feedback_presenter: feedback_presenter.show_feedback(text, is_warning, true)
func on_feedback_updated(text: String, is_warning: bool) -> void:
	if feedback_presenter: feedback_presenter.show_feedback(text, is_warning, false)
func _on_state_changed(new_state: InputStateMachine.State, context: StateChangeContext) -> void:
	if input_router: input_router.on_state_changed(new_state, context)
func _on_state_visual_sync_requested(new_state: InputStateMachine.State, ctx: StateChangeContext) -> void:
	if hand_presenter: hand_presenter.set_selected_cards(ctx)
	if river_presenter: river_presenter.sync_ability_selection(new_state, ctx)
	if workshop_presenter and engine: workshop_presenter.highlight_active_recipe(ctx.recipe, engine.get_state(), new_state, ctx)
	_sync_all_seat_highlights(new_state, ctx.target_seat)
	if revival_coordinator: revival_coordinator.sync_craft_selection(new_state, ctx); revival_coordinator.sync_curse_triggered_alerts(new_state, ctx)
func _sync_all_seat_highlights(new_state: InputStateMachine.State, target_seat: int = -1) -> void:
	var st := engine.get_state() if engine != null else null
	if st != null and seat_presenter: seat_presenter.sync_target_highlights(st, new_state, target_seat)
	if st != null and hand_presenter and st.game_mode == GameState.GameMode.SOLO_GOLEMS: hand_presenter.refresh_give_target_highlights(st, new_state == InputStateMachine.State.GIVE_MODE, target_seat)
func _on_action_executed(cmd: GameCommand, result: ValidationResult) -> void:
	if not result.is_valid: _flight_fx.consume_pending_command(); _on_feedback_updated(tr(LocalizationKeys.UI_BOARD_ACTION_FAILED_FMT) % result.error_message, true); return
	var handled_seq := _last_sync_handled_purify
	_last_sync_handled_purify = false
	if handled_seq:
		if feedback_presenter and engine and not (cmd is CraftJewelCommand): feedback_presenter.report_action_executed_feedback(cmd, engine.get_state())
		return
	var pending := _flight_fx.consume_pending_command()
	var origins: Dictionary = pending["origins"] if pending.has("origins") and not (pending["origins"] as Dictionary).is_empty() else _flight_fx.prepare_command_origins(self, cmd)
	if cmd is CraftJewelCommand or (cmd is PlayCardCommand and cmd.ability_target_eternal_id != &""):
		var r_id: StringName = (cmd as CraftJewelCommand).recipe_id if cmd is CraftJewelCommand else (cmd as PlayCardCommand).ability_recipe_id
		var s_slot: int = (cmd as CraftJewelCommand).target_shrine_slot if cmd is CraftJewelCommand else (cmd as PlayCardCommand).ability_target_shrine_slot
		var et_id: StringName = (cmd as CraftJewelCommand).chosen_eternal_id if cmd is CraftJewelCommand else (cmd as PlayCardCommand).ability_target_eternal_id
		_play_jewel_purify_vfx(r_id, s_slot, et_id)
		if terrain_presenter and engine: terrain_presenter.refresh_field(engine.get_state())
	else:
		if feedback_presenter and engine: feedback_presenter.report_action_executed_feedback(cmd, engine.get_state())
		if engine and engine.get_state() and _flight_fx.dispatch_river_overflow_fallback(self, engine, cmd, origins): return
		refresh_all()
		if engine and engine.get_state(): _flight_fx.play_command_flights(self, cmd, engine.get_state(), origins)
func _unhandled_input(event: InputEvent) -> void:
	if input_router: input_router.handle_unhandled_input(event, get_viewport(), ghost_reveal_dialog != null and ghost_reveal_dialog.visible)
func _mount_modal(dlg: Node) -> void:
	if is_inside_tree(): UILayers.mount_to_layer(self, dlg, UILayers.LAYER_MODAL)
	elif dlg.get_parent() == null: add_child(dlg)
func open_vortex_inspect(p_select_mode: bool = false, p_filter_rare_only: bool = false) -> void:
	hide_tooltip(true)
	if vortex_inspect_dialog == null or not is_instance_valid(vortex_inspect_dialog):
		vortex_inspect_dialog = VortexInspectDialog.new()
		vortex_inspect_dialog.card_selected.connect(func(cid: int): if state_machine and state_machine.current_state == InputStateMachine.State.ABILITY_TARGET_MODE and state_machine.pending_ability_id == &"ABILITY_MEDUSA": state_machine.select_medusa_vortex_card(cid))
	_mount_modal(vortex_inspect_dialog); vortex_inspect_dialog.open_dialog(engine, p_select_mode, p_filter_rare_only)
func open_ghost_reveal_dialog() -> void:
	if ghost_reveal_dialog == null:
		ghost_reveal_dialog = GhostRevealDialog.new(); add_child(ghost_reveal_dialog)
		ghost_reveal_dialog.discussion_finished.connect(func(): if state_machine: state_machine.confirm_end_ghost_discussion(); refresh_all())
	ghost_reveal_dialog.open_dialog(engine)
func show_tooltip(data: TooltipData, pos: Vector2 = Vector2.ZERO) -> void: _resolve_unique_nodes(); if hover_tooltip != null: hover_tooltip.request_tooltip(data, pos)
func hide_tooltip(immediate: bool = false) -> void: if hover_tooltip != null and is_instance_valid(hover_tooltip): hover_tooltip.cancel_tooltip(immediate)
func get_row_terrain_name(row: int) -> String:
	if terrain_presenter: return terrain_presenter.get_row_terrain_name(row)
	var t_id: StringName = engine.get_state().field.get_row_terrain(row) if (engine and engine.get_state() and engine.get_state().field) else &""
	return TerrainDatabase.get_display_config(t_id).get("title", String(t_id)) if t_id != &"" else ""
func get_row_terrain_deck_count(row: int) -> int: return terrain_presenter.get_row_terrain_deck_count(row) if terrain_presenter else 0
func get_row_terrain_card(row: int) -> Control: _resolve_unique_nodes(); return row_terrain_tags[row] if (row >= 0 and row < row_terrain_tags.size()) else null
func create_card_view_for_instance(card: CardInstance) -> Control: return CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.INTERACTIVE_HAND)
func _on_use_insight_pressed(seat_id: int) -> void: if hand_presenter: hand_presenter.on_use_insight_pressed(seat_id)
func _on_recipe_button_pressed(r_id: StringName) -> void: if input_router: input_router.on_recipe_button_pressed(r_id)
func _on_btn_craft_pressed() -> void: if input_router: input_router.on_btn_craft_pressed()
func _on_btn_give_pressed() -> void: if input_router: input_router.on_btn_give_pressed()
func _on_btn_confirm_craft_pressed() -> void: if input_router: input_router.on_btn_confirm_craft_pressed()
func _on_shrine_slot_selected(slot_index: int, eternal_id: StringName) -> void: if input_router: input_router.on_shrine_slot_selected(slot_index, eternal_id)
func _on_heart_hovered() -> void: if workshop_presenter: workshop_presenter._on_heart_hovered()
func _on_gm_grant_rare_pressed() -> void:
	if engine == null or engine.get_state() == null: return
	var sid := engine.get_state().current_seat_id; var ok := engine.gm_grant_rare_card_to_current_player() != null
	if ok: refresh_all()
	_on_feedback_updated("[GM] 已为 Player %d 发放 1 张万能神鹿 R 牌" % (sid + 1) if ok else "[GM] 发牌失败", not ok)
func _on_reset_pressed() -> void: if not _is_restarting: _is_restarting = true; restart_game_requested.emit()
func _on_pause_restarted() -> void: if not _is_restarting: _is_restarting = true; restart_game_requested.emit()
func _on_settings_pressed() -> void:
	hide_tooltip(true)
	if not settings_requested.get_connections().is_empty(): settings_requested.emit(); return
	if settings_dialog == null or not is_instance_valid(settings_dialog):
		settings_dialog = PREFAB_SETTINGS_DIALOG.instantiate() as SettingsDialog
	_mount_modal(settings_dialog)
	settings_dialog.open_dialog()
func _on_pause_pressed() -> void:
	hide_tooltip(true)
	if not pause_requested.get_connections().is_empty(): pause_requested.emit(); return
	if pause_dialog == null or not is_instance_valid(pause_dialog):
		pause_dialog = PREFAB_PAUSE_DIALOG.instantiate() as PauseDialog
		pause_dialog.resume_requested.connect(func(): pass)
		pause_dialog.restart_requested.connect(_on_pause_restarted)
		pause_dialog.return_to_stage_select_requested.connect(func(): return_to_stage_select_requested.emit())
	_mount_modal(pause_dialog)
	pause_dialog.open_dialog()

func _resolve_unique_nodes() -> void:
	for prop_name: StringName in UNIQUE_NODE_MAP:
		if get(prop_name) == null: set(prop_name, get_node_or_null(UNIQUE_NODE_MAP[prop_name]))
	var row_props := [[&"row_mountain_slots", &"row_mountain_tag"], [&"row_cave_slots", &"row_cave_tag"], [&"row_camp_slots", &"row_camp_tag"]]
	for r in range(3):
		var rn := get_node_or_null("%Row" + str(r))
		if rn != null:
			if get(row_props[r][0]) == null: set(row_props[r][0], rn.get_node_or_null("Slots") as HBoxContainer)
			if get(row_props[r][1]) == null: set(row_props[r][1], rn.get_node_or_null("Tag") as Label)
	if row_terrain_tags.is_empty() or row_terrain_tags[0] == null: row_terrain_tags = [row_mountain_tag, row_cave_tag, row_camp_tag]
	recipe_buttons.clear()
	for i in range(RuleEngine.ALL_RECIPES.size()):
		var bn := get_node_or_null("%BtnRecipe" + str(i + 1)) as Button
		if bn != null: recipe_buttons[RuleEngine.ALL_RECIPES[i]] = bn
	btn_recipe_basic = recipe_buttons.get(RuleEngine.RECIPE_1, btn_recipe_basic); btn_recipe_color = recipe_buttons.get(RuleEngine.RECIPE_4, btn_recipe_color); btn_recipe_159 = recipe_buttons.get(RuleEngine.RECIPE_8, btn_recipe_159)
	if hover_tooltip == null or not is_instance_valid(hover_tooltip):
		hover_tooltip = get_node_or_null("%UniversalHoverTooltip") as UniversalHoverTooltip
		if hover_tooltip == null and is_inside_tree(): hover_tooltip = PREFAB_HOVER_TOOLTIP.instantiate()
	if hover_tooltip != null and is_instance_valid(hover_tooltip) and is_inside_tree(): UILayers.mount_to_layer(self, hover_tooltip, UILayers.LAYER_TOOLTIP)
