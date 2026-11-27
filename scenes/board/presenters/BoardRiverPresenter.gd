# 生命之河表现调度器 (负责河流插槽、R 牌错位叠放展示、溢流抽 R 牌动效与漩涡弃牌)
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

	# 1. 刷新前 5 格普通河流槽 (Slot 0 ~ 4)
	for s in range(mini(river_slot_nodes.size(), 5)):
		var r_slot: CardSlot = river_slot_nodes[s]
		if s < r_cards.size():
			var cid := r_cards[s]
			if r_slot.current_card_id != cid:
				var card: CardInstance = state.get_card(cid)
				var cv := CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.RIVER_SLOT)
				r_slot.set_card_view(cv, cid)
		else:
			if r_slot.current_card_id != -1 or r_slot.is_occupied():
				r_slot.clear_card_view()

	# 2. 刷新第 6 格 R 牌池专属展示展台 (Slot 5)
	if river_slot_nodes.size() > 5:
		var rare_slot: CardSlot = river_slot_nodes[5]
		_refresh_rare_slot(rare_slot, state)
			
	# 3. 刷新容量标签与预览提示
	if river_count_label:
		river_count_label.text = "容量: %d / 5" % mini(r_cards.size(), 5)
	if river_rare_preview:
		var rare_count := 0
		var has_game_over := false
		for cid in state.river_rare_deck:
			var card := state.get_card(cid)
			if card != null:
				if card.is_game_over_card():
					has_game_over = true
				else:
					rare_count += 1
		if rare_count > 0:
			river_rare_preview.text = "R牌池: %d张%s" % [rare_count, " (底牌: 游戏结束)" if has_game_over else ""]
		elif has_game_over:
			river_rare_preview.text = "R牌池已空 (底牌: 💀游戏结束)"
		else:
			river_rare_preview.text = "R牌池已空"

func _refresh_rare_slot(slot: CardSlot, state: GameState) -> void:
	if slot == null:
		return
	if not slot.is_special_reward_slot:
		slot.set_as_reward_slot(true, "✦ R牌池 ✦")

	var rare_cards: Array[CardInstance] = []
	var has_game_over := false
	for cid in state.river_rare_deck:
		var card := state.get_card(cid)
		if card != null:
			if card.is_game_over_card():
				has_game_over = true
			else:
				rare_cards.append(card)

	# 最多取前 3 张展示
	var display_cards: Array[CardInstance] = []
	for i in range(mini(rare_cards.size(), 3)):
		display_cards.append(rare_cards[i])

	if display_cards.is_empty():
		slot.clear_card_view()
		if has_game_over:
			slot.set_as_reward_slot(true, "💀 底牌: 终局")
		else:
			slot.set_as_reward_slot(true, "✦ 已取尽 ✦")
		return

	# 检查是否需要重新构建叠放视图
	var need_rebuild := false
	if slot.stacked_card_views.size() != display_cards.size():
		need_rebuild = true
	else:
		for i in range(display_cards.size()):
			var cv := slot.stacked_card_views[i]
			if cv.get("card_instance_id") != display_cards[i].instance_id:
				need_rebuild = true
				break

	if need_rebuild:
		var views: Array[Control] = []
		for i in range(display_cards.size()):
			var card := display_cards[i]
			var cv := CardViewFactory.create_card_view(
				card,
				CardViewFactory.DisplayContext.REWARD_STACK,
				{CardViewFactory.OPT_IS_STACKED_BOTTOM: i < display_cards.size() - 1}
			)
			if cv != null:
				views.append(cv)
		slot.set_stacked_card_views(views, Vector2(8, -4))

func on_river_bonus_triggered(_drawn_card_id: int) -> void:
	if view == null or not view.is_inside_tree():
		return
	var valid_views: Array[Control] = []
	# 仅收集前 5 格普通河流卡牌执行清空漩涡动效，严禁将 Slot 5 奖励牌吸入漩涡
	for s in range(mini(river_slot_nodes.size(), 5)):
		var slot := river_slot_nodes[s]
		if slot.current_card_view != null and slot.current_card_view.is_inside_tree():
			valid_views.append(slot.current_card_view)

	# Task #94: 河流满溢清空动画接入表现层同步票据锁
	var ticket_id: int = view.acquire_presentation_ticket("river_clear", 1.5)
	CardAnimator.animate_river_clear(valid_views, view.get_tree(), 0.35, func():
		_on_river_clear_animated()
		if view != null:
			view.release_presentation_ticket(ticket_id)
	)

func _on_river_clear_animated() -> void:
	if view != null:
		view.refresh_all()

func on_river_cleared() -> void:
	if view != null:
		view.refresh_all()
