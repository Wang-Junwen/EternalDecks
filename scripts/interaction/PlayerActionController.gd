# 玩家行动控制器交互契约与模式流转控制器 (PRD Task #80)
class_name PlayerActionController
extends Node

## 手牌变动信号 (绝不因进入行动模式而清空)
signal hand_selection_updated(selected_cards: Array[CardInstance])

## 行动模式切换信号
signal action_mode_changed(previous_mode: int, new_mode: int)

## 宝石合成两阶段核心信号
signal craft_phase1_materials_ready(recipe_id: StringName, materials: Array[CardInstance])
signal craft_phase2_consecration_requested(recipe_id: StringName, available_eternals: Array[StringName])
signal jewel_consecrated(eternal_id: StringName, recipe_id: StringName)

## 传牌交互信号
signal give_card_target_prompted(card: CardInstance, eligible_seat_ids: Array[int])
signal give_card_completed(card: CardInstance, from_seat: int, to_seat: int)

## 行动模式枚举 (对齐 PRD 规范)
enum ActionMode {
	IDLE = 0,               ## 自由选牌/看盘
	PLAY_TO_FIELD = 1,      ## 行动1：向场地打出卡牌
	CRAFT_JEWEL_STAGE1 = 2, ## 行动2：宝石配方装配阶段
	CRAFT_JEWEL_STAGE2 = 3, ## 行动2：神殿宝石供奉锁定阶段
	GIVE_CARD = 4           ## 行动3：向同伴传递卡牌
}

var current_mode: ActionMode = ActionMode.IDLE
var selected_card_ids: Array[int] = []

## 切换行动模式 (防冲刷守卫实现范式)
func switch_action_mode(target_mode: ActionMode) -> void:
	if current_mode == target_mode:
		return
		
	var previous_mode := current_mode
	current_mode = target_mode
	
	action_mode_changed.emit(previous_mode, target_mode)
