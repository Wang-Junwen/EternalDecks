class_name SoloGolemController
extends "res://scripts/interaction/IPlayerController.gd"

## 单人魔像控制器 (SoloGolemController)
## 遵循说明书《单人模式01~04》：
## 1 主魔像 (3手牌) + 2 次魔像 (各2手牌)，信息全局公开，沟通圆片转化为限用2次的免费抽牌

const MAX_INSIGHT_TOKENS: int = 2
var remaining_insight_tokens: int = 2

signal insight_drawn(seat: int, card_instance: CardInstance)

func _init() -> void:
	remaining_insight_tokens = MAX_INSIGHT_TOKENS

## 触发免费洞察抽牌 (沟通圆片能力)
func use_insight_token() -> bool:
	if remaining_insight_tokens <= 0:
		return false
	if game_engine == null:
		return false
	
	var player = game_engine.game_state.get_player(seat_id)
	if player == null or player.draw_pile.is_empty():
		return false
		
	# 抓取牌库顶 1 张卡牌
	var card_id = player.draw_pile[0]
	CardZones.move_card(
		game_engine.game_state,
		card_id,
		CardInstance.Zone.PLAYER_HAND,
		{"seat_id": seat_id}
	)
	remaining_insight_tokens -= 1
	
	var instance = game_engine.game_state.card_zones.get_instance(card_id)
	insight_drawn.emit(seat_id, instance)
	return true
