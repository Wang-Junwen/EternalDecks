# 轻量级级联被动事件队列 (继承 RefCounted，按优先级分发连锁反应)
class_name EventQueue
extends RefCounted

enum EventType {
	ROW_COMPLETED,     # 场域某行被第 4 张牌填满 (触发永恒者唤醒、牌库注入、星星获得)
	RIVER_BONUS_CHECK, # 河流卡牌数检查 (>= 6 时触发抽稀有牌并清空河流进漩涡)
	CURSE_APPEASED     # 诅咒被安抚净化
}

class CascadeEvent extends RefCounted:
	var event_type: EventType
	var params: Dictionary = {}

	func _init(p_type: EventType, p_params: Dictionary = {}) -> void:
		event_type = p_type
		params = p_params

var _queue: Array[CascadeEvent] = []

# 推入普通事件 (按 FIFO 追加)
func push_event(event: CascadeEvent) -> void:
	if event == null:
		return
	# 若为 ROW_COMPLETED 赋予更高优先级，插在队列前部但保持同类先后
	if event.event_type == EventType.ROW_COMPLETED:
		# 插入到最后一个 ROW_COMPLETED 之后、其他事件之前
		var insert_idx: int = 0
		for i in range(_queue.size()):
			if _queue[i].event_type == EventType.ROW_COMPLETED:
				insert_idx = i + 1
			else:
				break
		_queue.insert(insert_idx, event)
	else:
		_queue.append(event)

# 快捷推入行填满事件
func push_row_completed(row_index: int, seat_id: int) -> void:
	push_event(CascadeEvent.new(EventType.ROW_COMPLETED, {
		"row_index": row_index,
		"seat_id": seat_id
	}))

# 快捷推入河流检查事件
func push_river_bonus_check(triggering_seat_id: int) -> void:
	push_event(CascadeEvent.new(EventType.RIVER_BONUS_CHECK, {
		"seat_id": triggering_seat_id
	}))

# 快捷推入诅咒安抚事件
func push_curse_appeased(curse_id: StringName) -> void:
	push_event(CascadeEvent.new(EventType.CURSE_APPEASED, {
		"curse_id": curse_id
	}))

# 弹出下一个待处理事件
func pop_event() -> CascadeEvent:
	if _queue.is_empty():
		return null
	return _queue.pop_front()

# 是否还有未消费的事件
func has_events() -> bool:
	return not _queue.is_empty()

# 获取当前队列中事件数量
func get_count() -> int:
	return _queue.size()

# 清空队列
func clear() -> void:
	_queue.clear()
