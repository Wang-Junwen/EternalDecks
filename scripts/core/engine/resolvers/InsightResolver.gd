# 沟通圆片免费行动解析器 (继承 RefCounted，单人模式消耗圆片免费抽取私有牌库 1 张牌)
class_name InsightResolver
extends RefCounted

static func resolve(
	state: GameState,
	cmd: UseInsightCommand,
	_event_queue: EventQueue
) -> bool:
	if cmd == null:
		return false

	var player: PlayerState = state.get_player(cmd.seat_id)
	if player == null or not player.can_use_insight():
		return false

	# 1. 消耗 1 枚圆片
	var used: bool = player.use_insight()
	if not used:
		return false

	# 2. 从私有牌库抽取 1 张牌加入手牌
	var card_id: int = player.draw_pile[0]
	var ok: bool = CardZones.move_card(
		state,
		card_id,
		CardInstance.Zone.PLAYER_HAND,
		ZoneMoveArgs.for_hand(cmd.seat_id)
	)

	return ok
