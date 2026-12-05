# 牌桌卡牌飞行特效协调器 (负责出牌、合成耗牌、复苏清行弃牌、回合抽牌与能力卡飞行动效)
class_name BoardFlightFx
extends RefCounted

var card_centers: Dictionary = {} # card_id -> Vector2
var field_row_snapshots: Dictionary = {} # row_index -> Array[Dictionary]
var river_card_centers: Dictionary = {} # card_id -> Vector2
var pending_turn_draw_counts: Dictionary = {} # seat_id -> int

func clear() -> void:
	card_centers.clear()
	field_row_snapshots.clear()
	river_card_centers.clear()
	pending_turn_draw_counts.clear()

# 在刷新 UI 之前捕获场域各行卡牌快照（供永恒者复苏清行时获取起点坐标）
func capture_before_refresh(board_view: Node, state: GameState) -> void:
	if board_view == null or state == null or not board_view.is_inside_tree():
		return
	_capture_hand_centers(board_view)
	_capture_field_snapshots(board_view, state)
	_capture_river_centers(board_view, state)

# 在刷新 UI 之后更新最新可用坐标（供后续命令直接读取）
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

# 预先捕获即将执行命令所涉卡牌的起点坐标（在 refresh_all 销毁旧手牌节点之前调用）
func prepare_command_origins(board_view: Node, cmd: GameCommand) -> Dictionary:
	var origins: Dictionary = {}
	if board_view == null or cmd == null or not board_view.is_inside_tree():
		return origins

	var hand_nodes = board_view.get("hand_card_nodes")
	if cmd is PlayCardCommand:
		var cid: int = cmd.card_instance_id
		origins[cid] = _resolve_hand_card_center(board_view, hand_nodes, cid, cmd.seat_id)
		for t_cid in cmd.ability_target_cards:
			if river_card_centers.has(t_cid):
				origins[t_cid] = river_card_centers[t_cid]
	elif cmd is CraftJewelCommand:
		for cid in cmd.ingredient_card_ids:
			origins[cid] = _resolve_hand_card_center(board_view, hand_nodes, cid, cmd.seat_id)
	elif cmd is GiveCardCommand:
		var cid: int = cmd.card_instance_id
		origins[cid] = _resolve_hand_card_center(board_view, hand_nodes, cid, cmd.from_seat_id)
	return origins

# 执行完动作并刷新牌桌后，播放对应去向飞行特效
func play_command_flights(board_view: Node, cmd: GameCommand, state: GameState, origins: Dictionary) -> void:
	if board_view == null or cmd == null or state == null or not board_view.is_inside_tree():
		return

	if cmd is PlayCardCommand:
		_play_card_command_flight(board_view, cmd as PlayCardCommand, state, origins)
	elif cmd is CraftJewelCommand:
		_play_craft_command_flights(board_view, cmd as CraftJewelCommand, state, origins)
	elif cmd is GiveCardCommand:
		_play_give_command_flight(board_view, cmd as GiveCardCommand, state, origins)

func _play_card_command_flight(board_view: Node, cmd: PlayCardCommand, state: GameState, origins: Dictionary) -> void:
	var start_pos: Vector2 = origins.get(cmd.card_instance_id, _get_seat_hand_center(board_view, cmd.seat_id))
	var card_inst: CardInstance = state.get_card(cmd.card_instance_id)
	var target_pos := start_pos

	match cmd.destination:
		PlayCardCommand.DestinationType.FIELD:
			var field_slots = board_view.get("field_slot_nodes")
			if field_slots is Array and cmd.field_row >= 0 and cmd.field_row < field_slots.size():
				var row_arr: Array = field_slots[cmd.field_row]
				if cmd.field_slot >= 0 and cmd.field_slot < row_arr.size():
					var slot_ctrl := row_arr[cmd.field_slot] as Control
					if slot_ctrl != null and is_instance_valid(slot_ctrl):
						target_pos = _get_control_center(slot_ctrl)
		PlayCardCommand.DestinationType.RIVER:
			target_pos = _get_river_card_target_pos(board_view, state, cmd.card_instance_id, 0)
		PlayCardCommand.DestinationType.STAGE_ZONE:
			var stage_slot := board_view.get("stage_ability_slot") as Control
			if stage_slot != null and is_instance_valid(stage_slot):
				target_pos = _get_control_center(stage_slot)
		PlayCardCommand.DestinationType.VORTEX:
			target_pos = _get_vortex_center(board_view)

	_launch_flight(board_view, start_pos, target_pos, card_inst, 0.24, 0.0, cmd.is_rotated)

	# 能力卡联动回收飞行（克拉肯从河流捞牌入手牌 / 美杜莎从漩涡捞 R 牌回河流奖励池）
	if cmd.destination == PlayCardCommand.DestinationType.VORTEX and card_inst != null and card_inst.definition != null:
		var ab_id: StringName = card_inst.definition.ability_id
		if ab_id == &"ABILITY_KRAKEN":
			var hand_target := _get_seat_hand_center(board_view, cmd.seat_id)
			for i in range(cmd.ability_target_cards.size()):
				var t_cid: int = cmd.ability_target_cards[i]
				var r_start: Vector2 = origins.get(t_cid, _get_river_slot_center(board_view, mini(i, 4)))
				_launch_flight(board_view, r_start, hand_target, state.get_card(t_cid), 0.28, 0.10 + float(i) * 0.06, false)
		elif ab_id == &"ABILITY_MEDUSA":
			var r_pool_pos := _get_river_slot_center(board_view, 5)
			var v_start := _get_vortex_center(board_view)
			for i in range(cmd.ability_target_cards.size()):
				var t_cid: int = cmd.ability_target_cards[i]
				_launch_flight(board_view, v_start, r_pool_pos, state.get_card(t_cid), 0.30, 0.12 + float(i) * 0.05, false)

func _play_craft_command_flights(board_view: Node, cmd: CraftJewelCommand, state: GameState, origins: Dictionary) -> void:
	for i in range(cmd.ingredient_card_ids.size()):
		var cid: int = cmd.ingredient_card_ids[i]
		var start_pos: Vector2 = origins.get(cid, _get_seat_hand_center(board_view, cmd.seat_id))
		var target_pos: Vector2 = _get_river_card_target_pos(board_view, state, cid, i)
		_launch_flight(board_view, start_pos, target_pos, state.get_card(cid), 0.25, float(i) * 0.05, false)

func _play_give_command_flight(board_view: Node, cmd: GiveCardCommand, state: GameState, origins: Dictionary) -> void:
	var start_pos: Vector2 = origins.get(cmd.card_instance_id, _get_seat_hand_center(board_view, cmd.from_seat_id))
	var target_pos: Vector2 = _get_seat_hand_center(board_view, cmd.to_seat_id)
	_launch_flight(board_view, start_pos, target_pos, state.get_card(cmd.card_instance_id), 0.28, 0.0, false)

# 永恒者复苏清行：将原场地该行所有卡牌飞向漩涡弃牌区
func play_revival_discard_flight(board_view: Node, row_index: int, state: GameState) -> void:
	if board_view == null or state == null or not board_view.is_inside_tree():
		return
	var row_snaps: Array = field_row_snapshots.get(row_index, [])
	if row_snaps.is_empty():
		return
	var target_pos := _get_vortex_center(board_view)
	for i in range(row_snaps.size()):
		var item: Dictionary = row_snaps[i]
		var cid: int = int(item.get("card_id", -1))
		var start_pos: Vector2 = item.get("center", target_pos)
		var is_rot: bool = bool(item.get("is_rotated", false))
		_launch_flight(board_view, start_pos, target_pos, state.get_card(cid), 0.28, float(i) * 0.04, is_rot)
	field_row_snapshots.erase(row_index)

# 补牌事件：单人魔像直接飞向对应魔像手牌区；多人模式飞向席位并排队到该玩家回合开始时飞入主手牌区
func on_hand_replenished(board_view: Node, seat_id: int, drawn_count: int, state: GameState) -> void:
	if board_view == null or state == null or drawn_count <= 0 or not board_view.is_inside_tree():
		return
	if state.game_mode == GameState.GameMode.SOLO_GOLEMS or seat_id == state.current_seat_id:
		play_draw_flight_to_hand(board_view, seat_id, drawn_count, state)
	else:
		# 多人模式：刚行动完的玩家在切回合前补牌，先飞向其侧翼席位并登记待下次轮到他时展示主手牌抽牌
		var start_pos := _get_seat_deck_center(board_view, seat_id)
		var target_pos := _get_seat_hand_center(board_view, seat_id)
		for i in range(drawn_count):
			_launch_flight(board_view, start_pos, target_pos, null, 0.24, float(i) * 0.06, false, Vector2(68, 96))
		pending_turn_draw_counts[seat_id] = int(pending_turn_draw_counts.get(seat_id, 0)) + drawn_count

# 回合开始时检查是否有待表现的抽牌，轮到该玩家时从牌库飞出所需数量的牌到手牌里
func on_turn_started(board_view: Node, current_seat_id: int, state: GameState) -> void:
	if board_view == null or state == null or not board_view.is_inside_tree():
		return
	var pending: int = int(pending_turn_draw_counts.get(current_seat_id, 0))
	if pending <= 0:
		return
	pending_turn_draw_counts.erase(current_seat_id)
	play_draw_flight_to_hand(board_view, current_seat_id, pending, state)

func play_draw_flight_to_hand(board_view: Node, seat_id: int, drawn_count: int, state: GameState) -> void:
	if board_view == null or state == null or drawn_count <= 0 or not board_view.is_inside_tree():
		return
	var player := state.get_player(seat_id)
	if player == null:
		return
	var start_pos := _get_seat_deck_center(board_view, seat_id)
	var total_hand := player.hand.size()
	var start_idx := maxi(0, total_hand - drawn_count)
	var hand_nodes = board_view.get("hand_card_nodes")

	for i in range(drawn_count):
		var hand_idx := start_idx + i
		var cid: int = player.hand[hand_idx] if hand_idx < total_hand else -1
		var card_inst: CardInstance = state.get_card(cid) if cid >= 0 else null
		var target_pos := _get_seat_hand_center(board_view, seat_id)
		if hand_nodes is Dictionary and cid >= 0 and hand_nodes.has(cid):
			var cv = hand_nodes[cid]
			if cv is Control and is_instance_valid(cv) and cv.is_inside_tree():
				target_pos = _get_control_center(cv)
		# 多人底部手牌可见正面，魔像/侧翼同样展示卡牌实体
		_launch_flight(board_view, start_pos, target_pos, card_inst, 0.28, float(i) * 0.07, false)

# 木乃伊能力卡逐张抽牌飞行
func play_mummy_draw_flight(board_view: Node, drawer_seat_id: int, target_deck_seat_id: int, card_instance_id: int, state: GameState) -> void:
	if board_view == null or state == null or not board_view.is_inside_tree():
		return
	var start_pos := _get_seat_deck_center(board_view, target_deck_seat_id)
	var target_pos := _get_seat_hand_center(board_view, drawer_seat_id)
	var hand_nodes = board_view.get("hand_card_nodes")
	if hand_nodes is Dictionary and hand_nodes.has(card_instance_id):
		var cv = hand_nodes[card_instance_id]
		if cv is Control and is_instance_valid(cv) and cv.is_inside_tree():
			target_pos = _get_control_center(cv)
	_launch_flight(board_view, start_pos, target_pos, state.get_card(card_instance_id), 0.28, 0.0, false)

# 幽灵单人模式全魔像抽牌飞行
func play_ghost_solo_draw_flights(board_view: Node, drawn_by_seat: Dictionary, state: GameState) -> void:
	if board_view == null or state == null or not board_view.is_inside_tree():
		return
	var delay_idx := 0
	for sid_key in drawn_by_seat:
		var sid := int(sid_key)
		var cnt := int(drawn_by_seat[sid_key])
		if cnt <= 0:
			continue
		var start_pos := _get_seat_deck_center(board_view, sid)
		var target_pos := _get_seat_hand_center(board_view, sid)
		for i in range(cnt):
			_launch_flight(board_view, start_pos, target_pos, null, 0.26, float(delay_idx) * 0.06, false)
			delay_idx += 1

func _launch_flight(
	board_view: Node,
	start_pos: Vector2,
	target_pos: Vector2,
	card_inst: CardInstance,
	duration: float,
	delay: float,
	is_rotated: bool,
	card_size: Vector2 = Vector2(88, 124)
) -> void:
	if board_view == null or not board_view.is_inside_tree():
		return
	var tree := board_view.get_tree()
	if tree == null:
		return
	var sched = board_view.get("anim_scheduler")
	var group: TweenGroup = sched.get_tween_group() if (sched != null and sched.has_method("get_tween_group")) else null
	CardAnimator.animate_card_flight(
		board_view,
		start_pos,
		target_pos,
		card_inst,
		tree,
		duration,
		Callable(),
		group,
		-1.0,
		null,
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
				# 魔像面板左上角牌库计数徽标附近作为牌库发牌点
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
