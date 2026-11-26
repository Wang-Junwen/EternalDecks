# 传递卡牌专职解析器 (继承 RefCounted，处理心心消耗、手牌转移与隐私暗置状态)
class_name GiveResolver
extends RefCounted

# 执行传牌行动
static func resolve(
	state: GameState,
	cmd: GiveCardCommand,
	_event_queue: EventQueue
) -> bool:
	if cmd == null:
		return false

	# 1. 消耗 1 颗心心 (available -> spent)
	var heart_spent: bool = state.resources.spend_heart(1)
	if not heart_spent:
		return false
	if _event_queue != null:
		_event_queue.push_resources_changed()

	# 2. 目标卡牌转移至目标席位手牌中 (若为多人同机模式则保持暗置)
	var face_down: bool = (state.game_mode == GameState.GameMode.PASS_AND_PLAY)
	var move_ok: bool = CardZones.move_card(
		state,
		cmd.card_instance_id,
		CardInstance.Zone.PLAYER_HAND,
		{"seat_id": cmd.to_seat_id, "is_face_down": face_down}
	)
	if not move_ok:
		return false

	return true
