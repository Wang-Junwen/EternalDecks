## 强类型单步动作回放记录 (Resource)
## 记录一次合法提交且事务成功的 GameCommand 及其前后确定性校验锚点
class_name ReplayActionRecord
extends Resource

@export var step_index: int = 0
@export var turn_count: int = 1
@export var acting_seat_id: int = 0
@export var action_type: int = 0
@export var command_payload: Dictionary = {}
@export var rng_state_before_hex: String = ""
@export var rng_state_after_hex: String = ""
@export var post_state_hash: String = ""


## 将 Array 转规范化 Array[int]（兼容 JSON 解析后的 float 数组）
static func _to_int_array(raw: Variant) -> Array[int]:
	var result: Array[int] = []
	if raw is Array:
		for item in raw:
			result.append(int(item))
	return result


## 从强类型 GameCommand 构建回放记录
static func from_command(cmd: GameCommand, p_step: int = 0, p_turn: int = 1) -> ReplayActionRecord:
	var record := ReplayActionRecord.new()
	if cmd == null:
		return record

	record.step_index = p_step
	record.turn_count = p_turn
	record.acting_seat_id = cmd.seat_id
	record.action_type = int(cmd.action_type)

	match cmd.action_type:
		GameCommand.ActionType.PLAY_CARD:
			var play_cmd := cmd as PlayCardCommand
			if play_cmd != null:
				var t_cards: Array = []
				for cid in play_cmd.ability_target_cards:
					t_cards.append(int(cid))
				var t_seats: Array = []
				for sid in play_cmd.ability_target_seat_ids:
					t_seats.append(int(sid))
				record.command_payload = {
					"destination": int(play_cmd.destination),
					"card_instance_id": int(play_cmd.card_instance_id),
					"field_row": int(play_cmd.field_row),
					"field_slot": int(play_cmd.field_slot),
					"chosen_eternal_id": String(play_cmd.chosen_eternal_id),
					"is_rotated": bool(play_cmd.is_rotated),
					"ability_recipe_id": String(play_cmd.ability_recipe_id),
					"ability_target_shrine_slot": int(play_cmd.ability_target_shrine_slot),
					"ability_target_eternal_id": String(play_cmd.ability_target_eternal_id),
					"ability_target_cards": t_cards,
					"ability_target_seat_ids": t_seats,
					"ability_params": play_cmd.ability_params.duplicate(true)
				}
		GameCommand.ActionType.CRAFT_JEWEL:
			var craft_cmd := cmd as CraftJewelCommand
			if craft_cmd != null:
				var ing_ids: Array = []
				for cid in craft_cmd.ingredient_card_ids:
					ing_ids.append(int(cid))
				record.command_payload = {
					"recipe_id": String(craft_cmd.recipe_id),
					"ingredient_card_ids": ing_ids,
					"target_shrine_slot": int(craft_cmd.target_shrine_slot),
					"chosen_eternal_id": String(craft_cmd.chosen_eternal_id)
				}
		GameCommand.ActionType.GIVE_CARD:
			var give_cmd := cmd as GiveCardCommand
			if give_cmd != null:
				record.command_payload = {
					"from_seat_id": int(give_cmd.from_seat_id),
					"to_seat_id": int(give_cmd.to_seat_id),
					"card_instance_id": int(give_cmd.card_instance_id),
					"extra_discard_card_id": int(give_cmd.extra_discard_card_id)
				}
		GameCommand.ActionType.USE_INSIGHT:
			record.command_payload = {}
		GameCommand.ActionType.CHOOSE_REVIVAL_ETERNAL:
			var rev_cmd := cmd as ChooseRevivalEternalCommand
			if rev_cmd != null:
				record.command_payload = {
					"row_index": int(rev_cmd.row_index),
					"chosen_et_id": String(rev_cmd.chosen_et_id)
				}
		GameCommand.ActionType.PLAY_CAMP_REWARD:
			var camp_cmd := cmd as PlayCampRewardCommand
			if camp_cmd != null:
				record.command_payload = {
					"target_row": int(camp_cmd.target_row)
				}
		GameCommand.ActionType.MUMMY_DRAW_STEP:
			var mummy_cmd := cmd as MummyDrawStepCommand
			if mummy_cmd != null:
				record.command_payload = {
					"target_seat_id": int(mummy_cmd.target_seat_id)
				}
		GameCommand.ActionType.END_GHOST_DISCUSSION:
			record.command_payload = {}
		_:
			record.command_payload = {}

	return record


## 从记录重建对应的强类型 GameCommand 子类实例
func to_command() -> GameCommand:
	var p: Dictionary = command_payload if command_payload != null else {}
	match action_type:
		GameCommand.ActionType.PLAY_CARD:
			var cmd := PlayCardCommand.new(
				acting_seat_id,
				int(p.get("card_instance_id", 0)),
				int(p.get("destination", PlayCardCommand.DestinationType.FIELD)) as PlayCardCommand.DestinationType,
				int(p.get("field_row", -1)),
				int(p.get("field_slot", -1)),
				StringName(p.get("chosen_eternal_id", "")),
				bool(p.get("is_rotated", false)),
				_to_int_array(p.get("ability_target_cards", [])),
				StringName(p.get("ability_recipe_id", "")),
				int(p.get("ability_target_shrine_slot", -1))
			)
			cmd.ability_target_eternal_id = StringName(p.get("ability_target_eternal_id", ""))
			cmd.ability_target_seat_ids = _to_int_array(p.get("ability_target_seat_ids", []))
			var raw_params: Variant = p.get("ability_params", {})
			cmd.ability_params = (raw_params as Dictionary).duplicate(true) if raw_params is Dictionary else {}
			return cmd

		GameCommand.ActionType.CRAFT_JEWEL:
			var ing_ids: Array[int] = _to_int_array(p.get("ingredient_card_ids", []))
			var cmd := CraftJewelCommand.new(
				acting_seat_id,
				StringName(p.get("recipe_id", "")),
				ing_ids,
				int(p.get("target_shrine_slot", -1))
			)
			cmd.chosen_eternal_id = StringName(p.get("chosen_eternal_id", ""))
			return cmd

		GameCommand.ActionType.GIVE_CARD:
			var from_seat: int = int(p.get("from_seat_id", acting_seat_id))
			var cmd := GiveCardCommand.new(
				from_seat,
				int(p.get("to_seat_id", -1)),
				int(p.get("card_instance_id", 0)),
				int(p.get("extra_discard_card_id", -1))
			)
			cmd.seat_id = acting_seat_id
			return cmd

		GameCommand.ActionType.USE_INSIGHT:
			return UseInsightCommand.new(acting_seat_id)

		GameCommand.ActionType.CHOOSE_REVIVAL_ETERNAL:
			return ChooseRevivalEternalCommand.new(
				int(p.get("row_index", -1)),
				StringName(p.get("chosen_et_id", "")),
				acting_seat_id
			)

		GameCommand.ActionType.PLAY_CAMP_REWARD:
			return PlayCampRewardCommand.new(
				acting_seat_id,
				int(p.get("target_row", -1))
			)

		GameCommand.ActionType.MUMMY_DRAW_STEP:
			return MummyDrawStepCommand.new(
				acting_seat_id,
				int(p.get("target_seat_id", -1))
			)

		GameCommand.ActionType.END_GHOST_DISCUSSION:
			return EndGhostDiscussionCommand.new(acting_seat_id)

		_:
			return null


## 序列化为纯字典
func to_dict() -> Dictionary:
	return {
		"step_index": step_index,
		"turn_count": turn_count,
		"acting_seat_id": acting_seat_id,
		"action_type": action_type,
		"command_payload": command_payload.duplicate(true),
		"rng_state_before_hex": rng_state_before_hex,
		"rng_state_after_hex": rng_state_after_hex,
		"post_state_hash": post_state_hash
	}


## 从字典反序列化构造 ReplayActionRecord
static func from_dict(data: Dictionary) -> ReplayActionRecord:
	var record := ReplayActionRecord.new()
	record.step_index = int(data.get("step_index", 0))
	record.turn_count = int(data.get("turn_count", 1))
	record.acting_seat_id = int(data.get("acting_seat_id", 0))
	record.action_type = int(data.get("action_type", 0))
	var raw_payload: Variant = data.get("command_payload", {})
	record.command_payload = (raw_payload as Dictionary).duplicate(true) if raw_payload is Dictionary else {}
	record.rng_state_before_hex = String(data.get("rng_state_before_hex", ""))
	record.rng_state_after_hex = String(data.get("rng_state_after_hex", ""))
	record.post_state_hash = String(data.get("post_state_hash", ""))
	return record
