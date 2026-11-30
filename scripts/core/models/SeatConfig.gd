# 对局席位配置对象 (替代 StageRunConfig.seat_configs 中的弱类型字典元素)
class_name SeatConfig
extends RefCounted

var seat_id: int = 0
var seat_name: String = ""
var hand_limit: int = 3
var insight_tokens: int = 0
var primary_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE
var secondary_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE

## 创建席位配置对象
static func create(
	p_seat_id: int,
	p_seat_name: String,
	p_hand_limit: int = 3,
	p_insight_tokens: int = 0,
	p_primary_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE,
	p_secondary_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE
) -> SeatConfig:
	var cfg := SeatConfig.new()
	cfg.seat_id = p_seat_id
	cfg.seat_name = p_seat_name
	cfg.hand_limit = p_hand_limit
	cfg.insight_tokens = p_insight_tokens
	cfg.primary_color = p_primary_color
	cfg.secondary_color = p_secondary_color
	return cfg

## 克隆席位配置对象
func duplicate_config() -> SeatConfig:
	return SeatConfig.create(
		seat_id,
		seat_name,
		hand_limit,
		insight_tokens,
		primary_color,
		secondary_color
	)

## 序列化为字典（保持外部 JSON/Dict 格式完全兼容）
func to_dict() -> Dictionary:
	var d: Dictionary = {
		"seat_id": seat_id,
		"name": seat_name,
		"hand_limit": hand_limit,
		"insight_tokens": insight_tokens,
		"color": int(primary_color)
	}
	if secondary_color != CardDefinition.CardColor.NONE:
		d["secondary_color"] = int(secondary_color)
	return d

## 从字典反序列化（兼容 "color"/"primary_color" 与 "name"/"seat_name"）
static func from_dict(data: Dictionary) -> SeatConfig:
	var p_color: int = int(data.get("color", data.get("primary_color", CardDefinition.CardColor.NONE)))
	var s_color: int = int(data.get("secondary_color", CardDefinition.CardColor.NONE))
	return SeatConfig.create(
		int(data.get("seat_id", 0)),
		String(data.get("name", data.get("seat_name", ""))),
		int(data.get("hand_limit", 3)),
		int(data.get("insight_tokens", 0)),
		p_color as CardDefinition.CardColor,
		s_color as CardDefinition.CardColor
	)
