# 槽位引用值对象 (替代 highlight_slots_requested 与 legal_slots 中的无类型字典)
class_name SlotRef
extends RefCounted

enum TargetKind {
	FIELD,
	RIVER,
	STAGE_ZONE,
	VORTEX
}

var row: int = -1
var slot: int = -1
var is_river: bool = false
var is_stage_zone: bool = false
var is_vortex: bool = false

func _init(
	p_row: int = -1,
	p_slot: int = -1,
	p_is_river: bool = false,
	p_is_stage_zone: bool = false,
	p_is_vortex: bool = false
) -> void:
	row = p_row
	slot = p_slot
	is_river = p_is_river
	is_stage_zone = p_is_stage_zone
	is_vortex = p_is_vortex

## 静态工厂方法：场域槽位
static func field(p_row: int, p_slot: int) -> SlotRef:
	return SlotRef.new(p_row, p_slot, false, false, false)

## 静态工厂方法：生命之河槽位
static func river(p_slot: int) -> SlotRef:
	return SlotRef.new(-1, p_slot, true, false, false)

## 静态工厂方法：关卡能力牌收集区槽位
static func stage_zone(p_slot: int = 0) -> SlotRef:
	return SlotRef.new(-2, p_slot, false, true, false)

## 静态工厂方法：弃牌区 / 漩涡槽位
static func vortex(p_slot: int = 0) -> SlotRef:
	return SlotRef.new(-3, p_slot, false, false, true)

## 获取目标区域分类
func get_target_kind() -> TargetKind:
	if is_river:
		return TargetKind.RIVER
	if is_stage_zone:
		return TargetKind.STAGE_ZONE
	if is_vortex:
		return TargetKind.VORTEX
	return TargetKind.FIELD

## 是否为普通场域槽位
func is_field() -> bool:
	return not is_river and not is_stage_zone and not is_vortex

## 等值比较
func equals(other: SlotRef) -> bool:
	if other == null:
		return false
	return (
		row == other.row
		and slot == other.slot
		and is_river == other.is_river
		and is_stage_zone == other.is_stage_zone
		and is_vortex == other.is_vortex
	)

## 从字典反序列化
static func from_dict(data: Dictionary) -> SlotRef:
	return SlotRef.new(
		int(data.get("row", -1)),
		int(data.get("slot", -1)),
		bool(data.get("is_river", false)),
		bool(data.get("is_stage_zone", false)),
		bool(data.get("is_vortex", false))
	)

## 序列化为字典
func to_dict() -> Dictionary:
	return {
		"row": row,
		"slot": slot,
		"is_river": is_river,
		"is_stage_zone": is_stage_zone,
		"is_vortex": is_vortex
	}
