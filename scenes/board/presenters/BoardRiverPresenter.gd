# 生命之河表现调度器 (负责河流插槽、溢流抽 R 牌动效与漩涡弃牌)
class_name BoardRiverPresenter
extends RefCounted

const CardSlot = preload("res://scenes/components/CardSlot.gd")

var view: BoardView
var river_slot_nodes: Array[CardSlot] = []
var river_count_label: Label = null
var river_rare_preview: Label = null

func setup(p_view: BoardView, p_slots: Array[CardSlot], p_count_lbl: Label, p_preview_lbl: Label) -> void:
	view = p_view
	river_slot_nodes = p_slots
	river_count_label = p_count_lbl
	river_rare_preview = p_preview_lbl

func dispose() -> void:
	view = null
	river_slot_nodes.clear()
	river_count_label = null
	river_rare_preview = null

func refresh_river(state: GameState) -> void:
	if state == null:
		return
	var r_cards := state.river_cards
	for s in range(river_slot_nodes.size()):
		var r_slot: CardSlot = river_slot_nodes[s]
		if s < r_cards.size():
			var cid := r_cards[s]
			if r_slot.current_card_id != cid:
				var card: CardInstance = state.get_card(cid)
				var cv := view.create_card_view_for_instance(card)
				r_slot.set_card_view(cv, cid)
		else:
			if r_slot.current_card_id != -1 or r_slot.is_occupied():
				r_slot.clear_card_view()
			
	if river_count_label:
		river_count_label.text = "容量: %d / 5" % r_cards.size()
	if river_rare_preview:
		river_rare_preview.text = "R牌池: %d张 (底牌: 游戏结束)" % state.river_rare_deck.size()

func on_river_bonus_triggered(drawn_card_id: int) -> void:
	if view == null or not view.is_inside_tree():
		return
	var valid_views: Array[Control] = []
	for slot in river_slot_nodes:
		if slot.current_card_view != null and slot.current_card_view.is_inside_tree():
			valid_views.append(slot.current_card_view)
			
	CardAnimator.animate_river_clear(valid_views, view.get_tree(), 0.35, _on_river_clear_animated)

func _on_river_clear_animated() -> void:
	if view != null:
		view.refresh_all()

func on_river_cleared() -> void:
	if view != null:
		view.refresh_all()
