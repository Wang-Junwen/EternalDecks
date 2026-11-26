# 轻量级级联被动事件队列 (继承 RefCounted，分发官方连锁结算与胜负判定)
class_name EventQueue
extends RefCounted

enum EventType {
	ROW_COMPLETED,            # 行被填满 4 张牌并清空 (第 4 回封印判定)
	REVIVAL_CHOICE_REQUESTED, # 等待玩家选择该行待复苏永恒者
	TERRAIN_CHANGED,          # 场地地形动态轮替翻牌
	RIVER_CHECK,              # 河流卡牌数检测 (>= 5 张触发抽 R 牌/判负并清空)
	STAGE_ABILITY_CHECK,      # A 组能力牌集结检测 (打入关卡板块区，满 3 张激活星 6)
	RECIPE_8_ACHIEVED,        # 1・5・9 奇迹合成达成 (激活星 4)
	CURSE_APPEASED,           # 永恒者诅咒被宝石供奉净化
	CAMP_REWARD_TRIGGERED,    # 上层山脉第4回清行触发营地奖励卡放置
	RESOURCES_CHANGED,        # 资源变更通知 (如骷髅能力卡恢复心心)
	MUMMY_DRAW_STARTED,       # 木乃伊逐张选库抽牌挂起态启动
	MUMMY_CARD_DRAWN,         # 木乃伊单步抽牌完成
	GHOST_HANDS_REVEALED,     # 多人模式幽灵公开全员手牌讨论
	GHOST_SOLO_DRAW_RESOLVED  # 单人模式幽灵全魔像各抽 1 张牌完成
}

class CascadeEvent extends RefCounted:
	var event_type: EventType
	var params: Dictionary = {}

	func _init(p_type: EventType, p_params: Dictionary = {}) -> void:
		event_type = p_type
		params = p_params

var _queue: Array[CascadeEvent] = []

# 推入普通事件
func push_event(event: CascadeEvent) -> void:
	if event == null:
		return
	if event.event_type == EventType.ROW_COMPLETED or event.event_type == EventType.REVIVAL_CHOICE_REQUESTED:
		# 行清空复苏优先处理
		var insert_idx: int = 0
		for i in range(_queue.size()):
			if _queue[i].event_type == EventType.ROW_COMPLETED or _queue[i].event_type == EventType.REVIVAL_CHOICE_REQUESTED:
				insert_idx = i + 1
			else:
				break
		_queue.insert(insert_idx, event)
	else:
		_queue.append(event)

func push_row_completed(row_index: int, seat_id: int) -> void:
	push_event(CascadeEvent.new(EventType.ROW_COMPLETED, {
		"row_index": row_index,
		"seat_id": seat_id
	}))

func push_revival_choice_requested(row_index: int, candidate_ids: Array[StringName]) -> void:
	push_event(CascadeEvent.new(EventType.REVIVAL_CHOICE_REQUESTED, {
		"row_index": row_index,
		"candidate_ids": candidate_ids
	}))

func push_terrain_changed(row_index: int, new_terrain: StringName, old_terrain: StringName, remaining_count: int) -> void:
	push_event(CascadeEvent.new(EventType.TERRAIN_CHANGED, {
		"row_index": row_index,
		"new_terrain": new_terrain,
		"old_terrain": old_terrain,
		"remaining_count": remaining_count
	}))

func push_river_check(triggering_seat_id: int) -> void:
	push_event(CascadeEvent.new(EventType.RIVER_CHECK, {
		"seat_id": triggering_seat_id
	}))

func push_river_bonus_check(triggering_seat_id: int) -> void:
	push_river_check(triggering_seat_id)

func push_stage_ability_check(seat_id: int) -> void:
	push_event(CascadeEvent.new(EventType.STAGE_ABILITY_CHECK, {
		"seat_id": seat_id
	}))

func push_recipe_8_achieved() -> void:
	push_event(CascadeEvent.new(EventType.RECIPE_8_ACHIEVED, {}))

func push_curse_appeased(eternal_id: StringName) -> void:
	push_event(CascadeEvent.new(EventType.CURSE_APPEASED, {
		"eternal_id": eternal_id
	}))

func push_camp_reward_triggered(seat_id: int, camp_card_id: int) -> void:
	push_event(CascadeEvent.new(EventType.CAMP_REWARD_TRIGGERED, {
		"seat_id": seat_id,
		"camp_card_id": camp_card_id
	}))

func push_resources_changed() -> void:
	push_event(CascadeEvent.new(EventType.RESOURCES_CHANGED, {}))

func push_mummy_draw_started(seat_id: int, total_draws: int) -> void:
	push_event(CascadeEvent.new(EventType.MUMMY_DRAW_STARTED, {
		"seat_id": seat_id,
		"total_draws": total_draws
	}))

func push_mummy_card_drawn(seat_id: int, target_seat_id: int, card_instance_id: int, remaining_draws: int) -> void:
	push_event(CascadeEvent.new(EventType.MUMMY_CARD_DRAWN, {
		"seat_id": seat_id,
		"target_seat_id": target_seat_id,
		"card_instance_id": card_instance_id,
		"remaining_draws": remaining_draws
	}))

func push_ghost_hands_revealed(seat_id: int) -> void:
	push_event(CascadeEvent.new(EventType.GHOST_HANDS_REVEALED, {
		"seat_id": seat_id
	}))

func push_ghost_solo_draw_resolved(seat_id: int, drawn_by_seat: Dictionary) -> void:
	push_event(CascadeEvent.new(EventType.GHOST_SOLO_DRAW_RESOLVED, {
		"seat_id": seat_id,
		"drawn_by_seat": drawn_by_seat.duplicate()
	}))

# 弹出下一个待处理事件
func pop_event() -> CascadeEvent:
	if _queue.is_empty():
		return null
	return _queue.pop_front()

# 是否还有未消费的事件
func has_events() -> bool:
	return not _queue.is_empty()

# 清空队列
func clear() -> void:
	_queue.clear()
