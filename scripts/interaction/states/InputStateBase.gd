# 交互状态抽象基类：定义状态机各具体状态对象的标准生命周期与输入处理契约
class_name InputStateBase
extends RefCounted

## 返回当前状态对应的对外 State 枚举值
func get_state_id() -> InputStateMachine.State:
	return InputStateMachine.State.IDLE

## 进入状态：初始化私有上下文、发射高亮、状态变更与规则反馈信号
func enter(_sm: InputStateMachine, _ctx: Variant = null) -> void:
	pass

## 退出状态：执行离开本状态的轻量清理（不发射冗余 UI 信号）
func exit(_sm: InputStateMachine) -> void:
	pass

## 处理玩家点击手牌
func handle_hand_card_clicked(_sm: InputStateMachine, _instance_id: int) -> void:
	pass

## 处理玩家点击场域 / 生命之河 / 关卡槽位
func handle_slot_clicked(_sm: InputStateMachine, _row: int, _slot: int, _is_river: bool) -> void:
	pass

## 统一确认当前状态对应的行动（对应 InputStateMachine.confirm_action）
func confirm(_sm: InputStateMachine) -> void:
	pass

## 统一撤销当前行动（对应 InputStateMachine.cancel_action）
## 返回 true 允许门面回退到 IdleState（保留手牌选中）；返回 false 表示状态锁定拒绝撤销
func cancel(_sm: InputStateMachine) -> bool:
	return true
