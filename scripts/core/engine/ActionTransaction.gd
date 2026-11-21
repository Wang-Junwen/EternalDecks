# 游戏行动原子事务容器 (继承 RefCounted，支持状态完整快照与原子回滚)
class_name ActionTransaction
extends RefCounted

var game_state: GameState
var backup_state: Dictionary = {}
var is_active: bool = false

# 启动事务并建立全局状态深度快照
func begin(state: GameState) -> void:
	game_state = state
	backup_state = state.serialize()
	is_active = true

# 事务成功提交，清空备份
func commit() -> void:
	backup_state.clear()
	is_active = false

# 事务发生异常或校验失败，完全回滚至初始状态
func rollback() -> void:
	if is_active and not backup_state.is_empty():
		game_state.deserialize(backup_state)
		backup_state.clear()
	is_active = false
