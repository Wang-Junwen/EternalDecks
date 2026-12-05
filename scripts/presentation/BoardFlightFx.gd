# 牌桌卡牌飞行特效与串行序列编排器 (严格对齐游戏流程：出牌/入河 -> 合成/净化 -> 复苏/弃牌 -> 席位轮转 -> 回合抽牌)
class_name BoardFlightFx
extends RefCounted

var card_centers: Dictionary = {} # card_id -> Vector2
var field_row_snapshots: Dictionary = {} # row_index -> Array[Dictionary]
var river_card_centers: Dictionary = {} # card_id -> Vector2
var pending_turn_draw_counts: Dictionary = {} # seat_id -> int

var _pending_cmd: GameCommand = null
var _pending_origins: Dictionary = {}
var _pending_revival_discard_row: int = -1
var _pending_river_bonus_seat: int = -1
var _pending_river_bonus_card_id: int = -1
var _pending_river_cleared: bool = false
var _pre_river_snapshot: Array[Dictionary] = []

func clear() -> void:
	card_centers.clear()
	field_row_snapshots.clear()
	river_card_centers.clear()
	pending_turn_draw_counts.clear()
	_pending_cmd = null
	_pending_origins.clear()
	_pending_revival_discard_row = -1
	clear_river_pending()

func clear_river_pending() -> void:
	_pending_river_bonus_seat = -1
	_pending_river_bonus_card_id = -1
	_pending_river_cleared = false
	_pre_river_snapshot.clear()

func mark_river_bonus_pending(seat_id: int, drawn_card_id: int) -> void:
	_pending_river_bonus_seat = seat_id
	_pending_river_bonus_card_id = drawn_card_id

func on_river_cleared(board_view: Node) -> void:
	_pending_river_cleared = true
	if board_view == null:
		return
	var sc: Variant = board_view.get("sync_controller")
	var auto_skip: bool = (sc == null or not is_instance_valid(sc) or bool(sc.should_auto_skip()))
	if auto_skip and not has_pending_command():
		var rp = board_view.get("river_presenter")
		if rp != null:
			rp.on_river_cleared()

func mark_river_cleared_pending() -> void:
	_pending_river_cleared = true

func has_pending_command() -> bool:
	return _pending_cmd != null

func has_pending_river_sequence() -> bool:
	return _pending_river_cleared or _pending_river_bonus_card_id >= 0

func capture_before_refresh(board_view: Node, state: GameState) -> void:
	if board_view == null or state == null or not board_view.is_inside_tree():
		return
	_capture_hand_centers(board_view)
	_capture_field_snapshots(board_view, state)
	_capture_river_centers(board_view, state)

func capture_after_refresh(board_view: Node, state: GameState) -> void:
	if board_view == null or state == null or not board_view.is_inside_tree():
		return
	_capture_hand_centers(board_view)
	_capture_field_snapshots(board_view, state)
	_capture_river_centers(board_view, state)

func _capture_hand_centers(board_view: Node) -> void:
	var hand_nodes = board_view.get("hand_card_nodes")
	if hand_nodes is Dictionary:
		for cid in hand_nodes:
			var cv = hand_nodes[cid]
			if cv is Control and is_instance_valid(cv) and cv.is_inside_tree():
				card_centers[int(cid)] = _get_control_center(cv)

func _capture_field_snapshots(board_view: Node, state: GameState) -> void:
	if state.field == null:
		return
	var field_slots = board_view.get("field_slot_nodes")
	if not (field_slots is Array):
		return
	for r in range(mini(FieldState.ROWS_COUNT, field_slots.size())):
		var row_arr: Array = field_slots[r]
		var snap_list: Array[Dictionary] = []
		var cap: int = state.field.get_row_capacity(r)
		for s in range(mini(cap, row_arr.size())):
			var cid: int = state.field.get_card_at(r, s)
			if cid < 0:
				continue
			var slot_ctrl := row_arr[s] as Control
			if slot_ctrl != null and is_instance_valid(slot_ctrl) and slot_ctrl.is_inside_tree():
				var card := state.get_card(cid)
				snap_list.append({
					"card_id": cid,
					"center": _get_control_center(slot_ctrl),
					"is_rotated": card.is_rotated if card != null else false
				})
		if not snap_list.is_empty():
			field_row_snapshots[r] = snap_list

func _capture_river_centers(board_view: Node, state: GameState) -> void:
	var river_slots = board_view.get("river_slot_nodes")
	if not (river_slots is Array):
		return
	for i in range(mini(state.river_cards.size(), mini(5, river_slots.size()))):
		var cid: int = state.river_cards[i]
		var slot_ctrl := river_slots[i] as Control
		if slot_ctrl != null and is_instance_valid(slot_ctrl) and slot_ctrl.is_inside_tree():
			river_card_centers[cid] = _get_control_center(slot_ctrl)

func prepare_before_command(board_view: Node, cmd: GameCommand, state: GameState) -> void:
	_pending_cmd = cmd
	_pending_origins = prepare_command_origins(board_view, cmd, state)
	_pending_revival_discard_row = -1
	clear_river_pending()
	if state != null:
		capture_before_refresh(board_view, state)
		_capture_pre_river_snapshot(board_view, state)

func _capture_pre_river_snapshot(board_view: Node, state: GameState) -> void:
	_pre_river_snapshot.clear()
	if board_view == null or state == null or not board_view.is_inside_tree():
		return
	var river_slots = board_view.get("river_slot_nodes")
	for i in range(mini(state.river_cards.size(), 5)):
		var cid: int = state.river_cards[i]
		var card := state.get_card(cid)
		var pos := _get_river_slot_center(board_view, i)
		if river_slots is Array and i < river_slots.size():
			var slot_ctrl := river_slots[i] as Control
			if slot_ctrl != null and is_instance_valid(slot_ctrl) and slot_ctrl.is_inside_tree():
				pos = _get_control_center(slot_ctrl)
		_pre_river_snapshot.append({
			"card_id": cid,
			"slot_idx": i,
			"center": pos,
			"is_rotated": card.is_rotated if card != null else false
		})

func prepare_command_origins(board_view: Node, cmd: GameCommand, state: GameState = null) -> Dictionary:
	var origins: Dictionary = {}
	if board_view == null or cmd == null or not board_view.is_inside_tree():
		return origins
	var hand_nodes = board_view.get("hand_card_nodes")
	if cmd is PlayCardCommand:
		var p_cmd := cmd as PlayCardCommand
		origins[p_cmd.card_instance_id] = _resolve_hand_card_center(board_view, hand_nodes, p_cmd.card_instance_id, p_cmd.seat_id)
		for t_cid in p_cmd.ability_target_cards:
			if river_card_centers.has(t_cid):
				origins[t_cid] = river_card_centers[t_cid]
		if state != null and state.field != null and p_cmd.destination == PlayCardCommand.DestinationType.FIELD:
			var swapped_cid := state.field.get_card_at(p_cmd.field_row, p_cmd.field_slot)
			if swapped_cid >= 0:
				origins["_swapped_cid"] = swapped_cid
				var field_slots = board_view.get("field_slot_nodes")
				if field_slots is Array and p_cmd.field_row >= 0 and p_cmd.field_row < field_slots.size():
					var row_arr: Array = field_slots[p_cmd.field_row]
					if p_cmd.field_slot >= 0 and p_cmd.field_slot < row_arr.size() and is_instance_valid(row_arr[p_cmd.field_slot]):
						origins["_swapped_pos"] = _get_control_center(row_arr[p_cmd.field_slot] as Control)
	elif cmd is CraftJewelCommand:
		for cid in cmd.ingredient_card_ids:
			origins[cid] = _resolve_hand_card_center(board_view, hand_nodes, cid, cmd.seat_id)
	elif cmd is GiveCardCommand:
		origins[cmd.card_instance_id] = _resolve_hand_card_center(board_view, hand_nodes, cmd.card_instance_id, cmd.from_seat_id)
	return origins

func mark_revival_discard_pending(row_index: int) -> void:
	_pending_revival_discard_row = row_index

func consume_pending_command() -> Dictionary:
	var res := {"cmd": _pending_cmd, "origins": _pending_origins.duplicate()}
	_pending_cmd = null
	_pending_origins.clear()
	return res

# 同步批次总调度入口：严格按“手牌入场/入河 -> 合成/净化 -> 复苏弃牌”串行执行，完成后才释放票据进入轮转
func dispatch_sync_sequence(board_view: Node, engine: GameEngine, context: Dictionary) -> bool:
	if board_view == null or engine == null or engine.get_state() == null:
		return false
	var st := engine.get_state()
	var sched = board_view.get("anim_scheduler")
	var pending := consume_pending_command()
	var cmd := pending["cmd"] as GameCommand
	var origins := pending["origins"] as Dictionary
	var et_id: StringName = context.get("purified_eternal_id", &"")
	var revival_row: int = _pending_revival_discard_row
	_pending_revival_discard_row = -1

	if et_id != &"":
		var recipe_id: StringName = context.get("used_recipe_id", &"")
		var shrine_slot: int = int(context.get("purified_shrine_slot", -1))
		_run_purify_sequence(board_view, engine, cmd, origins, recipe_id, shrine_slot, et_id)
		return true

	if has_pending_river_sequence() and cmd != null:
		_dispatch_river_overflow_sequence(board_view, engine, cmd, origins)
		return true

	if revival_row >= 0 and sched != null:
		sched.play_blocking(&"revival_discard", func(step_done: Callable, task_ctx: Dictionary) -> void:
			board_view.call("refresh_all")
			run_revival_discard_step(board_view, revival_row, st, step_done, task_ctx)
		, 2.5)
		return true

	if cmd != null and (cmd is PlayCardCommand or cmd is GiveCardCommand) and sched != null:
		sched.play_blocking(&"command_flight", func(step_done: Callable, task_ctx: Dictionary) -> void:
			board_view.call("refresh_all")
			run_command_flight_step(board_view, cmd, st, origins, step_done, task_ctx)
		, 2.5)
		return true

	if revival_row >= 0:
		play_revival_discard_flight(board_view, revival_row, st)
	return false

# 回合开始严格串行序列：1. 席位滚轮轮转 -> 2. 轮转结束后抽牌飞行
func dispatch_turn_started_sequence(board_view: Node, engine: GameEngine, seat_id: int) -> void:
	if board_view == null or engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	var sched = board_view.get("anim_scheduler")
	var seat_presenter = board_view.get("seat_presenter")
	var pending_cnt := int(pending_turn_draw_counts.get(seat_id, 0))
	if pending_cnt > 0 and sched != null and board_view.is_inside_tree():
		_hide_drawn_hand_cards(board_view, seat_id, pending_cnt, st)
	if sched == null or not board_view.is_inside_tree():
		if seat_presenter != null:
			seat_presenter.run_wheel_spin_step(st, Callable(), {"instant": true})
		on_turn_started(board_view, seat_id, st)
		return

	var step_wheel := func(step_done: Callable, task_ctx: Dictionary) -> void:
		if seat_presenter != null:
			seat_presenter.run_wheel_spin_step(st, step_done, task_ctx)
		else:
			step_done.call()

	var step_draw := func(step_done: Callable, task_ctx: Dictionary) -> void:
		run_turn_draw_step(board_view, seat_id, st, step_done, task_ctx)

	sched.play_sequence(&"turn_start_sequence", [step_wheel, step_draw], 3.0)

# 合成宝石严格 3 步串行：1. 素材牌入河 -> 2. 宝石飞向与净化诅咒 -> 3. 弹出新星星
func _run_purify_sequence(
	board_view: Node,
	engine: GameEngine,
	cmd: GameCommand,
	origins: Dictionary,
	recipe_id: StringName,
	shrine_slot: int,
	eternal_id: StringName
) -> void:
	var st := engine.get_state()
	var sched = board_view.get("anim_scheduler")
	var workshop = board_view.get("workshop_presenter")
	var revival = board_view.get("revival_coordinator")
	var top_bar = board_view.get("top_bar_presenter")
	var terrain = board_view.get("terrain_presenter")
	var river = board_view.get("river_presenter")
	var hand = board_view.get("hand_presenter")
	var start_pos: Vector2 = workshop.get_recipe_jewel_start_pos(recipe_id) if workshop != null else board_view.global_position

	var has_river_overflow := has_pending_river_sequence()
	var bonus_seat := _pending_river_bonus_seat
	var bonus_cid := _pending_river_bonus_card_id
	var drain_cards: Array[Dictionary] = []
	if has_river_overflow:
		drain_cards = _build_river_drain_snapshot(board_view, cmd, st)
		clear_river_pending()

	var step_cards := func(step_done: Callable, task_ctx: Dictionary) -> void:
		if hand != null:
			hand.render(st)
			if bonus_cid >= 0:
				_hide_specific_hand_card(board_view, bonus_cid)
		if river != null and not has_river_overflow:
			river.render(st)
		if terrain != null: terrain.refresh_field(st)
		if cmd != null:
			run_command_flight_step(board_view, cmd, st, origins, step_done, task_ctx)
		else:
			step_done.call()

	var step_jewel := func(step_done: Callable, task_ctx: Dictionary) -> void:
		if workshop != null: workshop.render(st)
		if revival != null:
			revival.run_jewel_purify_step(start_pos, shrine_slot, eternal_id, step_done, task_ctx)
		else:
			step_done.call()

	var step_stars := func(step_done: Callable, task_ctx: Dictionary) -> void:
		board_view.call("refresh_all")
		if top_bar != null:
			top_bar.run_pop_newly_earned_stars_step(st, step_done, task_ctx)
		else:
			step_done.call()

	var steps: Array[Callable] = [step_cards, step_jewel]
	if has_river_overflow:
		if bonus_cid >= 0:
			steps.append(func(step_done: Callable, task_ctx: Dictionary) -> void:
				_run_river_bonus_to_hand_step(board_view, bonus_seat, bonus_cid, st, step_done, task_ctx)
			)
		steps.append(func(step_done: Callable, task_ctx: Dictionary) -> void:
			_run_river_drain_to_vortex_step(board_view, drain_cards, st, step_done, task_ctx)
		)
	steps.append(step_stars)

	if sched != null:
		sched.play_sequence(&"jewel_purify_sequence", steps, 5.5 if has_river_overflow else 4.5)
	else:
		_run_callables_chain(steps)

func dispatch_river_overflow_fallback(board_view: Node, engine: GameEngine, cmd: GameCommand, origins: Dictionary) -> bool:
	if not has_pending_river_sequence() or board_view == null or engine == null or engine.get_state() == null:
		return false
	_dispatch_river_overflow_sequence(board_view, engine, cmd, origins)
	return true

func _dispatch_river_overflow_sequence(board_view: Node, engine: GameEngine, cmd: GameCommand, origins: Dictionary) -> void:
	var st := engine.get_state()
	var sched = board_view.get("anim_scheduler")
	var hand = board_view.get("hand_presenter")
	var bonus_seat := _pending_river_bonus_seat
	var bonus_cid := _pending_river_bonus_card_id
	var drain_cards := _build_river_drain_snapshot(board_view, cmd, st)
	clear_river_pending()

	var step_play := func(step_done: Callable, task_ctx: Dictionary) -> void:
		if hand != null:
			hand.render(st)
		if bonus_cid >= 0:
			_hide_specific_hand_card(board_view, bonus_cid)
		if cmd != null:
			run_command_flight_step(board_view, cmd, st, origins, step_done, task_ctx)
		else:
			step_done.call()

	var steps: Array[Callable] = [step_play]
	if bonus_cid >= 0:
		steps.append(func(step_done: Callable, task_ctx: Dictionary) -> void:
			_run_river_bonus_to_hand_step(board_view, bonus_seat, bonus_cid, st, step_done, task_ctx)
		)
	steps.append(func(step_done: Callable, task_ctx: Dictionary) -> void:
		_run_river_drain_to_vortex_step(board_view, drain_cards, st, step_done, task_ctx)
	)

	if sched != null:
		sched.play_sequence(&"river_overflow_sequence", steps, 4.5)
	else:
		_run_callables_chain(steps)

func _run_callables_chain(steps: Array[Callable], idx: int = 0) -> void:
	if idx >= steps.size():
		return
	steps[idx].call(func(): _run_callables_chain(steps, idx + 1), {})

func _build_river_drain_snapshot(board_view: Node, cmd: GameCommand, state: GameState) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in _pre_river_snapshot:
		result.append(item.duplicate())
	var base_idx := result.size()
	if cmd is PlayCardCommand:
		var p_cmd := cmd as PlayCardCommand
		if p_cmd.destination == PlayCardCommand.DestinationType.RIVER:
			var slot_idx := clampi(base_idx, 0, 4)
			result.append({
				"card_id": p_cmd.card_instance_id,
				"slot_idx": slot_idx,
				"center": _get_river_slot_center(board_view, slot_idx),
				"is_rotated": p_cmd.is_rotated
			})
	elif cmd is CraftJewelCommand:
		var c_cmd := cmd as CraftJewelCommand
		for i in range(c_cmd.ingredient_card_ids.size()):
			var cid := c_cmd.ingredient_card_ids[i]
			var slot_idx := clampi(base_idx + i, 0, 4)
			var card := state.get_card(cid) if state != null else null
			result.append({
				"card_id": cid,
				"slot_idx": slot_idx,
				"center": _get_river_slot_center(board_view, slot_idx),
				"is_rotated": card.is_rotated if card != null else false
			})
	return result

func _hide_specific_hand_card(board_view: Node, cid: int) -> void:
	if board_view == null or cid < 0:
		return
	var hand_nodes = board_view.get("hand_card_nodes")
	if hand_nodes is Dictionary and hand_nodes.has(cid):
		var cv = hand_nodes[cid]
		if cv is Control and is_instance_valid(cv):
			cv.modulate.a = 0.0

func _run_river_bonus_to_hand_step(
	board_view: Node,
	seat_id: int,
	drawn_card_id: int,
	state: GameState,
	on_all_done: Callable,
	task_ctx: Dictionary = {}
) -> void:
	if board_view == null or state == null or drawn_card_id < 0 or not board_view.is_inside_tree():
		if on_all_done.is_valid():
			on_all_done.call()
		return
	var start_pos := _get_river_slot_center(board_view, 5)
	var target_pos := _get_seat_hand_center(board_view, seat_id)
	var reveal_ctrl: Control = null
	var hand_nodes = board_view.get("hand_card_nodes")
	if hand_nodes is Dictionary and hand_nodes.has(drawn_card_id):
		var cv = hand_nodes[drawn_card_id]
		if cv is Control and is_instance_valid(cv) and cv.is_inside_tree():
			target_pos = _get_control_center(cv)
			reveal_ctrl = cv
	var card_inst := state.get_card(drawn_card_id)
	_play_flight_batch(board_view, [{
		"start": start_pos,
		"target": target_pos,
		"card": card_inst,
		"dur": 0.34,
		"delay": 0.0,
		"rot": false,
		"reveal": reveal_ctrl
	}], on_all_done, task_ctx)

func _run_river_drain_to_vortex_step(
	board_view: Node,
	drain_cards: Array[Dictionary],
	state: GameState,
	on_all_done: Callable,
	task_ctx: Dictionary = {}
) -> void:
	if board_view == null or state == null or not board_view.is_inside_tree():
		if on_all_done.is_valid():
			on_all_done.call()
		return
	var river = board_view.get("river_presenter")
	if river != null:
		river.render(state)
	var target_pos := _get_vortex_center(board_view)
	var flights: Array[Dictionary] = []
	for i in range(drain_cards.size()):
		var item: Dictionary = drain_cards[i]
		var cid: int = int(item.get("card_id", -1))
		flights.append({
			"start": item.get("center", _get_river_slot_center(board_view, mini(i, 4))),
			"target": target_pos,
			"card": state.get_card(cid),
			"dur": 0.30,
			"delay": float(i) * 0.05,
			"rot": bool(item.get("is_rotated", false))
		})
	var done_cb := func() -> void:
		board_view.call("refresh_all")
		if on_all_done.is_valid():
			on_all_done.call()
	_play_flight_batch(board_view, flights, done_cb, task_ctx)

func run_command_flight_step(board_view: Node, cmd: GameCommand, state: GameState, origins: Dictionary, on_all_done: Callable, task_ctx: Dictionary = {}) -> void:
	if bool(task_ctx.get("instant", false)) or board_view == null or cmd == null or state == null or not board_view.is_inside_tree():
		if on_all_done.is_valid():
			on_all_done.call()
		return
	var flights: Array[Dictionary] = _collect_command_flights(board_view, cmd, state, origins)
	_play_flight_batch(board_view, flights, on_all_done, task_ctx)

func play_command_flights(board_view: Node, cmd: GameCommand, state: GameState, origins: Dictionary) -> void:
	run_command_flight_step(board_view, cmd, state, origins, Callable(), {})

func _collect_command_flights(board_view: Node, cmd: GameCommand, state: GameState, origins: Dictionary) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if cmd is PlayCardCommand:
		var p_cmd := cmd as PlayCardCommand
		var start_pos: Vector2 = origins.get(p_cmd.card_instance_id, _get_seat_hand_center(board_view, p_cmd.seat_id))
		var card_inst: CardInstance = state.get_card(p_cmd.card_instance_id)
		var target_pos := start_pos
		var reveal_ctrl: Control = null
		match p_cmd.destination:
			PlayCardCommand.DestinationType.FIELD:
				var field_slots = board_view.get("field_slot_nodes")
				if field_slots is Array and p_cmd.field_row >= 0 and p_cmd.field_row < field_slots.size():
					var row_arr: Array = field_slots[p_cmd.field_row]
					if p_cmd.field_slot >= 0 and p_cmd.field_slot < row_arr.size() and is_instance_valid(row_arr[p_cmd.field_slot]):
						var slot_ctrl := row_arr[p_cmd.field_slot] as Control
						target_pos = _get_control_center(slot_ctrl)
						reveal_ctrl = slot_ctrl.get("current_card_view") as Control
			PlayCardCommand.DestinationType.RIVER:
				target_pos = _get_river_card_target_pos(board_view, state, p_cmd.card_instance_id, 0)
				reveal_ctrl = _get_river_card_view(board_view, state, p_cmd.card_instance_id)
			PlayCardCommand.DestinationType.STAGE_ZONE:
				var stage_slot := board_view.get("stage_ability_slot") as Control
				if stage_slot != null and is_instance_valid(stage_slot):
					target_pos = _get_control_center(stage_slot)
			PlayCardCommand.DestinationType.VORTEX:
				target_pos = _get_vortex_center(board_view)
		list.append({"start": start_pos, "target": target_pos, "card": card_inst, "dur": 0.26, "delay": 0.0, "rot": p_cmd.is_rotated, "reveal": reveal_ctrl})

		# 米诺陶换牌：场地原卡牌与手牌互相飞到对应位置
		if origins.has("_swapped_cid"):
			var swapped_cid := int(origins["_swapped_cid"])
			var swapped_start: Vector2 = origins.get("_swapped_pos", target_pos)
			var hand_nodes = board_view.get("hand_card_nodes")
			var swapped_reveal: Control = hand_nodes.get(swapped_cid, null) as Control if hand_nodes is Dictionary else null
			var swapped_target := _get_control_center(swapped_reveal) if (swapped_reveal != null and is_instance_valid(swapped_reveal) and swapped_reveal.is_inside_tree()) else _get_seat_hand_center(board_view, p_cmd.seat_id)
			list.append({"start": swapped_start, "target": swapped_target, "card": state.get_card(swapped_cid), "dur": 0.28, "delay": 0.04, "rot": false, "reveal": swapped_reveal})

		if p_cmd.destination == PlayCardCommand.DestinationType.VORTEX and card_inst != null and card_inst.definition != null:
			var ab_id: StringName = card_inst.definition.ability_id
			if ab_id == &"ABILITY_KRAKEN":
				var hand_nodes = board_view.get("hand_card_nodes")
				for i in range(p_cmd.ability_target_cards.size()):
					var t_cid: int = p_cmd.ability_target_cards[i]
					var r_start: Vector2 = origins.get(t_cid, _get_river_slot_center(board_view, mini(i, 4)))
					var t_reveal: Control = hand_nodes.get(t_cid, null) as Control if hand_nodes is Dictionary else null
					var hand_target := _get_control_center(t_reveal) if (t_reveal != null and is_instance_valid(t_reveal) and t_reveal.is_inside_tree()) else _get_seat_hand_center(board_view, p_cmd.seat_id)
					list.append({"start": r_start, "target": hand_target, "card": state.get_card(t_cid), "dur": 0.28, "delay": 0.28 + float(i) * 0.08, "rot": false, "reveal": t_reveal})
			elif ab_id == &"ABILITY_MEDUSA":
				var r_pool_pos := _get_river_slot_center(board_view, 5)
				var v_start := _get_vortex_center(board_view)
				for i in range(p_cmd.ability_target_cards.size()):
					var t_cid: int = p_cmd.ability_target_cards[i]
					list.append({"start": v_start, "target": r_pool_pos, "card": state.get_card(t_cid), "dur": 0.30, "delay": 0.28 + float(i) * 0.06, "rot": false})
	elif cmd is CraftJewelCommand:
		var c_cmd := cmd as CraftJewelCommand
		for i in range(c_cmd.ingredient_card_ids.size()):
			var cid: int = c_cmd.ingredient_card_ids[i]
			var start_pos: Vector2 = origins.get(cid, _get_seat_hand_center(board_view, c_cmd.seat_id))
			var target_pos: Vector2 = _get_river_card_target_pos(board_view, state, cid, i)
			list.append({"start": start_pos, "target": target_pos, "card": state.get_card(cid), "dur": 0.28, "delay": float(i) * 0.06, "rot": false})
	elif cmd is GiveCardCommand:
		var g_cmd := cmd as GiveCardCommand
		var start_pos: Vector2 = origins.get(g_cmd.card_instance_id, _get_seat_hand_center(board_view, g_cmd.from_seat_id))
		var target_pos: Vector2 = _get_seat_hand_center(board_view, g_cmd.to_seat_id)
		list.append({"start": start_pos, "target": target_pos, "card": state.get_card(g_cmd.card_instance_id), "dur": 0.30, "delay": 0.0, "rot": false})
	return list

func run_revival_discard_step(board_view: Node, row_index: int, state: GameState, on_all_done: Callable, task_ctx: Dictionary = {}) -> void:
	if bool(task_ctx.get("instant", false)) or board_view == null or state == null or not board_view.is_inside_tree():
		if on_all_done.is_valid():
			on_all_done.call()
		return
	var row_snaps: Array = field_row_snapshots.get(row_index, [])
	field_row_snapshots.erase(row_index)
	if row_snaps.is_empty():
		if on_all_done.is_valid():
			on_all_done.call()
		return
	var target_pos := _get_vortex_center(board_view)
	var flights: Array[Dictionary] = []
	for i in range(row_snaps.size()):
		var item: Dictionary = row_snaps[i]
		var cid: int = int(item.get("card_id", -1))
		flights.append({"start": item.get("center", target_pos), "target": target_pos, "card": state.get_card(cid), "dur": 0.30, "delay": float(i) * 0.06, "rot": bool(item.get("is_rotated", false))})
	_play_flight_batch(board_view, flights, on_all_done, task_ctx)

func play_revival_discard_flight(board_view: Node, row_index: int, state: GameState) -> void:
	run_revival_discard_step(board_view, row_index, state, Callable(), {})

func on_hand_replenished(board_view: Node, seat_id: int, drawn_count: int, state: GameState) -> void:
	if board_view == null or state == null or drawn_count <= 0 or not board_view.is_inside_tree():
		return
	if state.game_mode == GameState.GameMode.SOLO_GOLEMS or seat_id == state.current_seat_id:
		play_draw_flight_to_hand(board_view, seat_id, drawn_count, state)
	else:
		# 多人模式：登记到下一次该玩家回合开始（席位轮转结束后）在主手牌区播放抽牌动画
		pending_turn_draw_counts[seat_id] = int(pending_turn_draw_counts.get(seat_id, 0)) + drawn_count

func on_turn_started(board_view: Node, current_seat_id: int, state: GameState) -> void:
	run_turn_draw_step(board_view, current_seat_id, state, Callable(), {})

func run_turn_draw_step(board_view: Node, current_seat_id: int, state: GameState, on_all_done: Callable, task_ctx: Dictionary = {}) -> void:
	if bool(task_ctx.get("instant", false)) or board_view == null or state == null or not board_view.is_inside_tree():
		pending_turn_draw_counts.erase(current_seat_id)
		if on_all_done.is_valid():
			on_all_done.call()
		return
	var pending: int = int(pending_turn_draw_counts.get(current_seat_id, 0))
	if pending <= 0:
		if on_all_done.is_valid():
			on_all_done.call()
		return
	pending_turn_draw_counts.erase(current_seat_id)
	play_draw_flight_to_hand(board_view, current_seat_id, pending, state, on_all_done, task_ctx)

func play_draw_flight_to_hand(board_view: Node, seat_id: int, drawn_count: int, state: GameState, on_all_done: Callable = Callable(), task_ctx: Dictionary = {}) -> void:
	if board_view == null or state == null or drawn_count <= 0 or not board_view.is_inside_tree():
		if on_all_done.is_valid():
			on_all_done.call()
		return
	var player := state.get_player(seat_id)
	if player == null:
		if on_all_done.is_valid():
			on_all_done.call()
		return
	var start_pos := _get_seat_deck_center(board_view, seat_id)
	var total_hand := player.hand.size()
	var start_idx := maxi(0, total_hand - drawn_count)
	var hand_nodes = board_view.get("hand_card_nodes")
	var flights: Array[Dictionary] = []
	for i in range(drawn_count):
		var hand_idx := start_idx + i
		var cid: int = player.hand[hand_idx] if hand_idx < total_hand else -1
		var card_inst: CardInstance = state.get_card(cid) if cid >= 0 else null
		var target_pos := _get_seat_hand_center(board_view, seat_id)
		var reveal_ctrl: Control = null
		if hand_nodes is Dictionary and cid >= 0 and hand_nodes.has(cid):
			var cv = hand_nodes[cid]
			if cv is Control and is_instance_valid(cv) and cv.is_inside_tree():
				target_pos = _get_control_center(cv)
				reveal_ctrl = cv
		flights.append({"start": start_pos, "target": target_pos, "card": card_inst, "dur": 0.30, "delay": float(i) * 0.09, "rot": false, "reveal": reveal_ctrl})
	_play_flight_batch(board_view, flights, on_all_done, task_ctx)

func play_mummy_draw_flight(board_view: Node, drawer_seat_id: int, target_deck_seat_id: int, card_instance_id: int, state: GameState) -> void:
	if board_view == null or state == null or not board_view.is_inside_tree():
		return
	var start_pos := _get_seat_deck_center(board_view, target_deck_seat_id)
	var target_pos := _get_seat_hand_center(board_view, drawer_seat_id)
	var reveal_ctrl: Control = null
	var hand_nodes = board_view.get("hand_card_nodes")
	if hand_nodes is Dictionary and hand_nodes.has(card_instance_id):
		var cv = hand_nodes[card_instance_id]
		if cv is Control and is_instance_valid(cv) and cv.is_inside_tree():
			target_pos = _get_control_center(cv)
			reveal_ctrl = cv
	_play_flight_batch(board_view, [{"start": start_pos, "target": target_pos, "card": state.get_card(card_instance_id), "dur": 0.28, "delay": 0.0, "rot": false, "reveal": reveal_ctrl}], Callable(), {})

func _hide_drawn_hand_cards(board_view: Node, seat_id: int, drawn_count: int, state: GameState) -> void:
	var player := state.get_player(seat_id)
	if player == null:
		return
	var hand_nodes = board_view.get("hand_card_nodes")
	if not (hand_nodes is Dictionary):
		return
	var total := player.hand.size()
	var start_idx := maxi(0, total - drawn_count)
	for i in range(drawn_count):
		var idx := start_idx + i
		if idx < total:
			var cid := player.hand[idx]
			if hand_nodes.has(cid):
				var cv = hand_nodes[cid]
				if cv is Control and is_instance_valid(cv):
					cv.modulate.a = 0.0

func _get_river_card_view(board_view: Node, state: GameState, cid: int) -> Control:
	var idx := state.river_cards.find(cid)
	var river_slots = board_view.get("river_slot_nodes")
	if river_slots is Array and idx >= 0 and idx < river_slots.size():
		var slot: Variant = river_slots[idx]
		if slot is Object and is_instance_valid(slot):
			return slot.get("current_card_view") as Control
	return null

func play_ghost_solo_draw_flights(board_view: Node, drawn_by_seat: Dictionary, state: GameState) -> void:
	if board_view == null or state == null or not board_view.is_inside_tree():
		return
	var flights: Array[Dictionary] = []
	var delay_idx := 0
	for sid_key in drawn_by_seat:
		var sid := int(sid_key)
		var cnt := int(drawn_by_seat[sid_key])
		if cnt <= 0:
			continue
		var start_pos := _get_seat_deck_center(board_view, sid)
		var target_pos := _get_seat_hand_center(board_view, sid)
		for i in range(cnt):
			flights.append({"start": start_pos, "target": target_pos, "card": null, "dur": 0.28, "delay": float(delay_idx) * 0.08, "rot": false})
			delay_idx += 1
	_play_flight_batch(board_view, flights, Callable(), {})

func _play_flight_batch(board_view: Node, flights: Array[Dictionary], on_all_done: Callable, task_ctx: Dictionary) -> void:
	if flights.is_empty():
		if on_all_done.is_valid():
			on_all_done.call()
		return
	var is_instant := bool(task_ctx.get("instant", false))
	for f in flights:
		var rev = f.get("reveal", null)
		if rev is Control and is_instance_valid(rev):
			rev.modulate.a = 1.0 if is_instant else 0.0
	if is_instant:
		if on_all_done.is_valid():
			on_all_done.call()
		return
	var remaining := [flights.size()]
	for f in flights:
		var reveal_node: Control = f.get("reveal", null) as Control
		var item_done := func() -> void:
			if reveal_node != null and is_instance_valid(reveal_node):
				reveal_node.modulate.a = 1.0
			remaining[0] -= 1
			if remaining[0] <= 0 and on_all_done.is_valid():
				on_all_done.call()
		_launch_flight(
			board_view,
			f["start"],
			f["target"],
			f["card"],
			float(f["dur"]),
			float(f["delay"]),
			bool(f["rot"]),
			item_done,
			task_ctx
		)

func _launch_flight(
	board_view: Node,
	start_pos: Vector2,
	target_pos: Vector2,
	card_inst: CardInstance,
	duration: float,
	delay: float,
	is_rotated: bool,
	on_finished: Callable,
	task_ctx: Dictionary,
	card_size: Vector2 = Vector2(88, 124)
) -> void:
	if board_view == null or not board_view.is_inside_tree():
		if on_finished.is_valid():
			on_finished.call()
		return
	var tree := board_view.get_tree()
	if tree == null:
		if on_finished.is_valid():
			on_finished.call()
		return
	var sched = board_view.get("anim_scheduler")
	var group: TweenGroup = task_ctx.get("group", sched.get_tween_group() if (sched != null and sched.has_method("get_tween_group")) else null) as TweenGroup
	var speed_scale := float(task_ctx.get("speed_scale", -1.0))
	var reduce_motion: Variant = task_ctx.get("reduce_motion", null)
	CardAnimator.animate_card_flight(
		board_view,
		start_pos,
		target_pos,
		card_inst,
		tree,
		duration,
		on_finished,
		group,
		speed_scale,
		reduce_motion,
		delay,
		card_size,
		is_rotated
	)

func _resolve_hand_card_center(board_view: Node, hand_nodes: Variant, cid: int, fallback_seat: int) -> Vector2:
	if hand_nodes is Dictionary and hand_nodes.has(cid):
		var cv = hand_nodes[cid]
		if cv is Control and is_instance_valid(cv) and cv.is_inside_tree():
			return _get_control_center(cv)
	if card_centers.has(cid):
		return card_centers[cid]
	return _get_seat_hand_center(board_view, fallback_seat)

func _get_river_card_target_pos(board_view: Node, state: GameState, cid: int, fallback_idx: int) -> Vector2:
	var idx := state.river_cards.find(cid)
	if idx < 0:
		if not _pre_river_snapshot.is_empty():
			idx = clampi(_pre_river_snapshot.size() + fallback_idx, 0, 4)
		else:
			idx = clampi(fallback_idx, 0, 4)
	return _get_river_slot_center(board_view, idx)

func _get_river_slot_center(board_view: Node, idx: int) -> Vector2:
	var river_slots = board_view.get("river_slot_nodes")
	if river_slots is Array and idx >= 0 and idx < river_slots.size():
		var slot := river_slots[idx] as Control
		if slot != null and is_instance_valid(slot):
			return _get_control_center(slot)
	var river_container := board_view.get("river_container") as Control
	if river_container != null and is_instance_valid(river_container):
		return _get_control_center(river_container)
	return Vector2(640, 540)

func _get_vortex_center(board_view: Node) -> Vector2:
	var vortex_slot := board_view.get("vortex_slot") as Control
	if vortex_slot != null and is_instance_valid(vortex_slot):
		return _get_control_center(vortex_slot)
	return Vector2(220, 560)

func _get_seat_hand_center(board_view: Node, seat_id: int) -> Vector2:
	var hand_presenter = board_view.get("hand_presenter")
	if hand_presenter != null:
		var golem_nodes = hand_presenter.get("golem_panel_nodes")
		if golem_nodes is Dictionary and golem_nodes.has(seat_id):
			var gp := golem_nodes[seat_id] as Control
			if gp != null and is_instance_valid(gp) and gp.visible:
				return _get_control_center(gp)
	var hand_area := board_view.get("center_hand_area") as Control
	if hand_area != null and is_instance_valid(hand_area) and hand_area.visible:
		return _get_control_center(hand_area)
	var seat_nodes = board_view.get("seat_panel_nodes")
	if seat_nodes is Dictionary and seat_nodes.has(seat_id):
		var sp := seat_nodes[seat_id] as Control
		if sp != null and is_instance_valid(sp):
			return _get_control_center(sp)
	return Vector2(960, 880)

func _get_seat_deck_center(board_view: Node, seat_id: int) -> Vector2:
	var hand_presenter = board_view.get("hand_presenter")
	if hand_presenter != null:
		var golem_nodes = hand_presenter.get("golem_panel_nodes")
		if golem_nodes is Dictionary and golem_nodes.has(seat_id):
			var gp := golem_nodes[seat_id] as Control
			if gp != null and is_instance_valid(gp) and gp.visible:
				return gp.global_position + Vector2(36.0, 28.0)
	var right_deck := board_view.get("right_seats_container") as Control
	if right_deck != null and is_instance_valid(right_deck) and right_deck.visible:
		return _get_control_center(right_deck)
	var seat_nodes = board_view.get("seat_panel_nodes")
	if seat_nodes is Dictionary and seat_nodes.has(seat_id):
		var sp := seat_nodes[seat_id] as Control
		if sp != null and is_instance_valid(sp) and sp.visible:
			return _get_control_center(sp)
	var hand_area := board_view.get("center_hand_area") as Control
	if hand_area != null and is_instance_valid(hand_area):
		return hand_area.global_position + Vector2(48.0, hand_area.size.y * 0.5)
	return Vector2(420, 880)

func _get_control_center(ctrl: Control) -> Vector2:
	return ctrl.global_position + ctrl.size * 0.5
