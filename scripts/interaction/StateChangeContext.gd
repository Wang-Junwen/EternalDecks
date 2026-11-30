# 状态机状态变更上下文 (替代 InputStateMachine.state_changed 的无类型 Dictionary)
class_name StateChangeContext
extends RefCounted

var selected_card_id: int = -1
var selected_cards: Array[int] = []
var legal_slots: Array[SlotRef] = []

var give_card_id: int = -1
var target_seat: int = -1
var extra_discard: int = -1

var recipe: StringName = &""
var appease: StringName = &""
var target_slot: int = -1
var target_eternal: StringName = &""
var craft_stage: int = 1
var is_locked: bool = false
var available_eternals: Array[StringName] = []

var ability_id: StringName = &""
var ability_step: StringName = &""
var max_take: int = 0
var ability_selected_cards: Array[int] = []

## 空上下文工厂（用于 cancel_to_idle）
static func empty() -> StateChangeContext:
	return StateChangeContext.new()

## 构造撤销行动后保留选中手牌的空闲上下文
static func for_idle_preserved(p_selected_cards: Array[int], p_selected_card_id: int) -> StateChangeContext:
	var ctx := StateChangeContext.new()
	ctx.selected_cards = p_selected_cards.duplicate()
	ctx.selected_card_id = p_selected_card_id
	return ctx

## 构造出牌模式上下文
static func for_play(
	p_selected_card_id: int,
	p_selected_cards: Array[int],
	p_legal_slots: Array[SlotRef]
) -> StateChangeContext:
	var ctx := StateChangeContext.new()
	ctx.selected_card_id = p_selected_card_id
	ctx.selected_cards = p_selected_cards.duplicate()
	ctx.legal_slots = p_legal_slots.duplicate()
	return ctx

## 构造制作宝石模式上下文
static func for_craft(
	p_selected_cards: Array[int],
	p_recipe: StringName,
	p_appease: StringName,
	p_target_slot: int,
	p_target_eternal: StringName,
	p_craft_stage: int,
	p_is_locked: bool,
	p_available_eternals: Array[StringName] = []
) -> StateChangeContext:
	var ctx := StateChangeContext.new()
	ctx.selected_cards = p_selected_cards.duplicate()
	ctx.recipe = p_recipe
	ctx.appease = p_appease
	ctx.target_slot = p_target_slot
	ctx.target_eternal = p_target_eternal
	ctx.craft_stage = p_craft_stage
	ctx.is_locked = p_is_locked
	ctx.available_eternals = p_available_eternals.duplicate()
	return ctx

## 构造传递卡牌模式上下文
static func for_give(
	p_give_card_id: int,
	p_target_seat: int,
	p_extra_discard: int
) -> StateChangeContext:
	var ctx := StateChangeContext.new()
	ctx.give_card_id = p_give_card_id
	ctx.target_seat = p_target_seat
	ctx.extra_discard = p_extra_discard
	return ctx

## 构造能力卡目标选择模式上下文
static func for_ability(
	p_ability_id: StringName,
	p_step: StringName = &"",
	p_recipe: StringName = &"",
	p_craft_stage: int = 1,
	p_max_take: int = 0,
	p_selected: Array[int] = []
) -> StateChangeContext:
	var ctx := StateChangeContext.new()
	ctx.ability_id = p_ability_id
	ctx.ability_step = p_step
	ctx.recipe = p_recipe
	ctx.craft_stage = p_craft_stage
	ctx.max_take = p_max_take
	ctx.ability_selected_cards = p_selected.duplicate()
	return ctx
