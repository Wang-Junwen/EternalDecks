# 单人魔像模式规则策略 (允许跨回合使用沟通圆片、主魔像3/次魔像2手牌、幽灵即时全魔像抽牌)
class_name SoloGolemsModeStrategy
extends GameModeStrategy

func get_mode_id() -> int:
	return GameState.GameMode.SOLO_GOLEMS

func can_act_outside_turn(cmd: GameCommand) -> bool:
	return cmd is UseInsightCommand

func get_hand_size_limit(seat_idx: int) -> int:
	return 3 if seat_idx == 0 else 2

func should_suspend_on_ghost() -> bool:
	return false

func allows_insight_skill() -> bool:
	return true
