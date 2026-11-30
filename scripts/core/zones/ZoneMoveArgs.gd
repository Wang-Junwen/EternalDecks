# 区域流转目标参数对象 (替代 CardZones.move_card / move_cards 中的 target_args 字典)
class_name ZoneMoveArgs
extends RefCounted

var seat_id: int = -1
var at_bottom: bool = false
var is_face_down: bool = false
var row: int = -1
var slot: int = -1
var eternal_id: StringName = &""
var is_rare_deck: bool = false

## 构造空参数对象
static func empty() -> ZoneMoveArgs:
	return ZoneMoveArgs.new()

## 构造移入玩家手牌的参数
static func for_hand(p_seat_id: int, p_face_down: bool = false) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.seat_id = p_seat_id
	args.is_face_down = p_face_down
	return args

## 构造移入玩家牌库的参数
static func for_deck(p_seat_id: int, p_at_bottom: bool = false) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.seat_id = p_seat_id
	args.at_bottom = p_at_bottom
	return args

## 构造移入玩家弃牌堆的参数
static func for_discard(p_seat_id: int) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.seat_id = p_seat_id
	return args

## 构造通用席位目标参数
static func for_seat(p_seat_id: int, p_at_bottom: bool = false, p_face_down: bool = false) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.seat_id = p_seat_id
	args.at_bottom = p_at_bottom
	args.is_face_down = p_face_down
	return args

## 构造移入场域坐标的参数
static func for_field(p_row: int, p_slot: int) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.row = p_row
	args.slot = p_slot
	return args

## 构造移入永恒者专属牌堆的参数
static func for_eternal(p_eternal_id: StringName) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.eternal_id = p_eternal_id
	return args

## 构造移入河流稀有奖励牌堆的参数
static func for_rare_deck() -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.is_rare_deck = true
	return args

## 向后兼容字典适配器（仅供兼容过渡期与反序列化使用）
static func from_dict(data: Dictionary) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	if data.is_empty():
		return args
	args.seat_id = int(data.get("seat_id", -1))
	args.at_bottom = bool(data.get("at_bottom", false))
	args.is_face_down = bool(data.get("is_face_down", false))
	args.row = int(data.get("row", -1))
	args.slot = int(data.get("slot", -1))
	args.eternal_id = StringName(data.get("eternal_id", ""))
	args.is_rare_deck = bool(data.get("is_rare_deck", false))
	return args
