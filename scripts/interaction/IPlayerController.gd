class_name IPlayerController
extends RefCounted

## 玩家控制器抽象接口基类 (IPlayerController)
## 支持单人魔像 (Solo)、本地同机轮换 (Pass-and-Play) 与未来网络 RPC (NetworkRPC)

signal action_submitted(cmd: GameCommand)
signal handover_requested(from_seat: int, to_seat: int)

var seat_id: int = 0
var game_engine: GameEngine = null
var is_active_turn: bool = false

func setup(p_seat_id: int, p_engine: GameEngine) -> void:
	seat_id = p_seat_id
	game_engine = p_engine

func notify_turn_started(context: Dictionary) -> void:
	is_active_turn = true

func notify_turn_ended() -> void:
	is_active_turn = false

func submit_action(cmd: GameCommand) -> bool:
	if not is_active_turn:
		return false
	action_submitted.emit(cmd)
	return true
