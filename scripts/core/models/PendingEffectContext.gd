# 通用挂起效果上下文 (替代具体能力牌/事件的硬编码挂起字段，支持顺序连锁入队执行)
class_name PendingEffectContext
extends RefCounted

var effect_id: StringName = &""
var source_card_id: int = -1
var owner_seat_id: int = -1
var remaining_steps: int = 1
var payload: Dictionary = {}

func _init(
	p_effect_id: StringName = &"",
	p_source_card_id: int = -1,
	p_owner_seat_id: int = -1,
	p_remaining_steps: int = 1,
	p_payload: Dictionary = {}
) -> void:
	effect_id = p_effect_id
	source_card_id = p_source_card_id
	owner_seat_id = p_owner_seat_id
	remaining_steps = p_remaining_steps
	payload = p_payload.duplicate(true)

func clone() -> PendingEffectContext:
	return PendingEffectContext.new(effect_id, source_card_id, owner_seat_id, remaining_steps, payload)

func to_dict() -> Dictionary:
	return {
		"effect_id": String(effect_id),
		"source_card_id": source_card_id,
		"owner_seat_id": owner_seat_id,
		"remaining_steps": remaining_steps,
		"payload": payload.duplicate(true)
	}

static func from_dict(data: Dictionary) -> PendingEffectContext:
	return PendingEffectContext.new(
		StringName(String(data.get("effect_id", ""))),
		int(data.get("source_card_id", -1)),
		int(data.get("owner_seat_id", -1)),
		int(data.get("remaining_steps", 1)),
		data.get("payload", {})
	)
