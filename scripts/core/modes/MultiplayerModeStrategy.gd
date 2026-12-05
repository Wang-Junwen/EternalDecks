# 多人合作模式规则策略 (严格轮流行动、固定 3 手牌上限、幽灵进入能力执行态公开讨论)
class_name MultiplayerModeStrategy
extends GameModeStrategy

func get_mode_id() -> int:
	return GameState.GameMode.PASS_AND_PLAY

func can_act_outside_turn(_cmd: GameCommand) -> bool:
	return false

func get_hand_size_limit(_seat_idx: int) -> int:
	return 3

func should_suspend_on_ghost() -> bool:
	return true

func allows_insight_skill() -> bool:
	return false
