# 核心游戏事件中心 (纯逻辑信号定义，供 UI 与测试监听)
class_name GameEvents
extends RefCounted

# 行动与卡牌移动事件
signal card_moved(instance_id: int, from_zone: int, to_zone: int, target_coord: Vector2i)
signal card_given(from_seat: int, to_seat: int, instance_id: int)

# 场域与永恒者事件
signal row_completed(row_index: int, triggering_seat: int)
signal terrain_changed(row_index: int, new_terrain: StringName, old_terrain: StringName, remaining_count: int)
signal eternal_revival_choice_requested(row_index: int, candidate_ids: Array[StringName])
signal eternal_awakened(eternal_id: StringName, row_index: int)
signal eternal_curse_activated(curse_id: StringName, eternal_id: StringName)
signal eternal_curse_appeased(curse_id: StringName)
signal camp_reward_triggered(triggering_seat: int, camp_card_id: int)
signal camp_reward_placed(seat_id: int, target_row: int, slot: int, card_id: int)

# 资源与河流事件
signal resources_changed(available_hearts: int, spent_hearts: int, jewels: int, stars: int)
signal river_bonus_triggered(triggering_seat: int, rare_card_id: int)
signal river_cleared()

# 回合与对局结果事件
signal turn_stage_changed(stage: int, seat_id: int)
signal effect_started(effect_id: StringName, owner_seat_id: int)
signal effect_finished(effect_id: StringName, owner_seat_id: int)
signal turn_started(current_seat_id: int, turn_number: int)
signal hand_replenished(seat_id: int, drawn_cards_count: int)
signal game_victory(reason: String)
signal game_defeat(seat_id: int, reason: String)

# 表现层动画阻塞同步信号
# sync_id: 本次同步批次唯一递增 ID
# context: 携带本步行动摘要，供 UI 层精准触发对应动效
signal presentation_sync_requested(sync_id: int, context: Dictionary)
signal presentation_sync_completed(sync_id: int)

# 木乃伊能力卡事件
signal mummy_draw_started(seat_id: int, total_draws: int)
signal mummy_card_drawn(seat_id: int, target_seat_id: int, card_instance_id: int, remaining_draws: int)

# 幽灵能力卡事件
signal ghost_hands_revealed(seat_id: int)
signal ghost_solo_draw_resolved(seat_id: int, drawn_by_seat: Dictionary)
