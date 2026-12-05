# 游戏模式规则策略基类 (纯逻辑，彻底隔离多人合作模式与单人魔像模式的规则分支)
class_name GameModeStrategy
extends RefCounted

func get_mode_id() -> int:
	return 0

func can_act_outside_turn(_cmd: GameCommand) -> bool:
	return false

func get_hand_size_limit(_seat_idx: int) -> int:
	return 3

func should_suspend_on_ghost() -> bool:
	return true

func allows_insight_skill() -> bool:
	return false

static func create_for_mode(mode: int) -> GameModeStrategy:
	if mode == GameState.GameMode.SOLO_GOLEMS:
		return SoloGolemsModeStrategy.new()
	return MultiplayerModeStrategy.new()
