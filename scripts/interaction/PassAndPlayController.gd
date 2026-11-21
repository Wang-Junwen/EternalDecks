class_name PassAndPlayController
extends "res://scripts/interaction/IPlayerController.gd"

## 本地同机多人轮替控制器 (PassAndPlayController)
## 支持 Pass-and-Play 防窥交接屏调度与心心传牌暗置保护

var is_privacy_locked: bool = false
var pending_incoming_cards: Array[int] = []

signal privacy_handover_started(next_seat: int)
signal privacy_handover_completed(current_seat: int)

func notify_turn_started(context: Dictionary) -> void:
	super.notify_turn_started(context)
	# 启动隐私遮罩锁定，等待当前玩家确认就位
	is_privacy_locked = true
	privacy_handover_started.emit(seat_id)

## 玩家点击遮罩屏幕确认接管设备
func confirm_handover_ready() -> void:
	is_privacy_locked = false
	# 揭示暗置接收的卡牌
	pending_incoming_cards.clear()
	privacy_handover_completed.emit(seat_id)

## 接收队友传递的暗置手牌
func receive_face_down_card(card_instance_id: int) -> void:
	pending_incoming_cards.append(card_instance_id)

func submit_action(cmd: GameCommand) -> bool:
	if is_privacy_locked:
		return false
	return super.submit_action(cmd)
