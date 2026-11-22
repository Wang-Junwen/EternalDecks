# 统一卡牌区域流转管理器 (继承 RefCounted，维护全局卡牌唯一容器状态不变量)
class_name CardZones
extends RefCounted

# 原子化移动单张卡牌至目标容器
static func move_card(
	state: GameState,
	instance_id: int,
	to_zone: CardInstance.Zone,
	target_args: Dictionary = {}
) -> bool:
	var inst: CardInstance = state.get_card(instance_id)
	if inst == null:
		push_error("CardZones.move_card: 卡牌实例不存在: %d" % instance_id)
		return false

	# 1. 从当前旧容器中安全移除
	_remove_from_current_zone(state, inst)

	# 2. 插入至目标新容器并同步状态
	var insert_success: bool = _insert_into_target_zone(state, inst, to_zone, target_args)
	if not insert_success:
		push_error("CardZones.move_card: 插入新容器失败! instance_id=%d to_zone=%d" % [instance_id, int(to_zone)])
		return false

	# 3. 更新实例当前所属区域
	inst.current_zone = to_zone
	return true

# 批量原子化移动多张卡牌
static func move_cards(
	state: GameState,
	instance_ids: Array[int],
	to_zone: CardInstance.Zone,
	target_args: Dictionary = {}
) -> bool:
	for id in instance_ids:
		var ok: bool = move_card(state, id, to_zone, target_args)
		if not ok:
			return false
	return true

# 从旧容器中移除卡牌引用
static func _remove_from_current_zone(state: GameState, inst: CardInstance) -> void:
	var inst_id: int = inst.instance_id
	match inst.current_zone:
		CardInstance.Zone.PLAYER_HAND:
			var player: PlayerState = state.get_player(inst.owner_seat_id)
			if player:
				player.hand.erase(inst_id)
		CardInstance.Zone.PLAYER_DECK:
			var player: PlayerState = state.get_player(inst.owner_seat_id)
			if player:
				player.draw_pile.erase(inst_id)
		CardInstance.Zone.PLAYER_DISCARD:
			var player: PlayerState = state.get_player(inst.owner_seat_id)
			if player:
				player.discard_pile.erase(inst_id)
		CardInstance.Zone.FIELD:
			if inst.slot_coord.x >= 0 and inst.slot_coord.y >= 0:
				state.field.clear_slot(inst.slot_coord.x, inst.slot_coord.y)
			inst.slot_coord = Vector2i(-1, -1)
		CardInstance.Zone.RIVER:
			state.river_cards.erase(inst_id)
		CardInstance.Zone.VORTEX:
			state.vortex_cards.erase(inst_id)
		CardInstance.Zone.STAGE_ZONE:
			state.stage_a_abilities_played.erase(inst_id)
		CardInstance.Zone.ETERNAL_POOL:
			state.river_rare_deck.erase(inst_id)
			for et_id in state.eternals:
				var et: EternalState = state.eternals[et_id]
				et.exclusive_deck.erase(inst_id)
		CardInstance.Zone.UNKNOWN:
			pass

# 将卡牌插入目标容器
static func _insert_into_target_zone(
	state: GameState,
	inst: CardInstance,
	to_zone: CardInstance.Zone,
	target_args: Dictionary
) -> bool:
	var inst_id: int = inst.instance_id

	match to_zone:
		CardInstance.Zone.PLAYER_HAND:
			var target_seat: int = target_args.get("seat_id", inst.owner_seat_id)
			var player: PlayerState = state.get_player(target_seat)
			if player == null:
				return false
			inst.owner_seat_id = target_seat
			inst.slot_coord = Vector2i(-1, -1)
			var face_down: bool = target_args.get("is_face_down", false)
			inst.is_face_down = face_down
			player.hand.append(inst_id)
			return true

		CardInstance.Zone.PLAYER_DECK:
			var target_seat: int = target_args.get("seat_id", inst.owner_seat_id)
			var player: PlayerState = state.get_player(target_seat)
			if player == null:
				return false
			inst.owner_seat_id = target_seat
			inst.slot_coord = Vector2i(-1, -1)
			inst.is_face_down = false
			var at_bottom: bool = target_args.get("at_bottom", false)
			if at_bottom:
				player.draw_pile.append(inst_id)
			else:
				player.draw_pile.push_front(inst_id)
			return true

		CardInstance.Zone.PLAYER_DISCARD:
			var target_seat: int = target_args.get("seat_id", inst.owner_seat_id)
			var player: PlayerState = state.get_player(target_seat)
			if player == null:
				return false
			inst.owner_seat_id = target_seat
			inst.slot_coord = Vector2i(-1, -1)
			inst.is_face_down = false
			player.discard_pile.append(inst_id)
			return true

		CardInstance.Zone.FIELD:
			var row: int = target_args.get("row", -1)
			var slot: int = target_args.get("slot", -1)
			if row < 0 or row >= FieldState.ROWS_COUNT or slot < 0 or slot >= FieldState.MAX_SLOTS_PER_ROW:
				return false
			state.field.set_card_at(row, slot, inst_id)
			inst.slot_coord = Vector2i(row, slot)
			inst.is_face_down = false
			return true

		CardInstance.Zone.RIVER:
			inst.slot_coord = Vector2i(-1, -1)
			inst.is_face_down = false
			state.river_cards.append(inst_id)
			return true

		CardInstance.Zone.VORTEX:
			inst.slot_coord = Vector2i(-1, -1)
			inst.is_face_down = false
			state.vortex_cards.append(inst_id)
			return true

		CardInstance.Zone.STAGE_ZONE:
			inst.slot_coord = Vector2i(-1, -1)
			inst.is_face_down = false
			state.stage_a_abilities_played.append(inst_id)
			return true

		CardInstance.Zone.ETERNAL_POOL:
			inst.slot_coord = Vector2i(-1, -1)
			inst.is_face_down = false
			var eternal_id: StringName = StringName(target_args.get("eternal_id", ""))
			if eternal_id != &"" and state.eternals.has(eternal_id):
				state.eternals[eternal_id].exclusive_deck.append(inst_id)
			else:
				var is_rare_deck: bool = target_args.get("is_rare_deck", false)
				if is_rare_deck:
					state.river_rare_deck.append(inst_id)
			return true

	return false
