# 生命之河表现调度器 (负责河流插槽构建、R 牌错位叠放展示、溢流抽 R 牌动效与 Hover 提示)
class_name BoardRiverPresenter
extends BoardPresenterBase

signal slot_clicked(row: int, slot: int, is_river: bool)

const DEFAULT_PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")

const REF_RIVER_SLOTS_CONTAINER := &"river_slots_container"
const REF_RIVER_SLOT_NODES := &"river_slot_nodes"
const REF_RIVER_COUNT_LABEL := &"river_count_label"
const REF_RIVER_RARE_PREVIEW := &"river_rare_preview"
const REF_PREFAB_CARD_SLOT := &"prefab_card_slot"

var river_slots_container: HBoxContainer = null
var river_slot_nodes: Array[CardSlot] = []
var river_count_label: Label = null
var river_rare_preview: Label = null
var _prefab_card_slot: PackedScene = DEFAULT_PREFAB_CARD_SLOT
var _ability_selected_card_ids: Array[int] = []

func _on_setup(refs: Dictionary) -> void:
	river_slots_container = refs.get(REF_RIVER_SLOTS_CONTAINER, null) as HBoxContainer
	var ext_slots = refs.get(REF_RIVER_SLOT_NODES, null)
	if ext_slots is Array[CardSlot]:
		river_slot_nodes = ext_slots
	else:
		river_slot_nodes = []
	river_count_label = refs.get(REF_RIVER_COUNT_LABEL, null) as Label
	river_rare_preview = refs.get(REF_RIVER_RARE_PREVIEW, null) as Label
	var custom_slot := refs.get(REF_PREFAB_CARD_SLOT, null) as PackedScene
	_prefab_card_slot = custom_slot if custom_slot != null else DEFAULT_PREFAB_CARD_SLOT

	_build_river_slots()
	_bind_river_track_draw()
	_bind_hover_tips()

func _bind_river_track_draw() -> void:
	if river_slots_container == null:
		return
	if not river_slots_container.draw.is_connected(_on_river_slots_draw):
		river_slots_container.draw.connect(_on_river_slots_draw)
	river_slots_container.queue_redraw()

func _on_river_slots_draw() -> void:
	if river_slots_container == null:
		return
	var tex := ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_RIVER_TRACK)
	if tex == null or river_slots_container.size.x <= 0.0 or river_slots_container.size.y <= 0.0:
		return
	river_slots_container.draw_texture_rect(tex, Rect2(Vector2.ZERO, river_slots_container.size), false, Color(1, 1, 1, 0.34))

func _build_river_slots() -> void:
	if river_slots_container == null:
		return
	for child in river_slots_container.get_children():
		river_slots_container.remove_child(child)
		child.queue_free()
	river_slot_nodes.clear()
	for s in range(6):
		if s == 5:
			# 在 Slot 4 与 Slot 5 之间插入物理分区隔离带，防止高亮与 R 牌叠放区碰撞
			var divider := Control.new()
			divider.name = "RareDeckDivider"
			divider.custom_minimum_size = Vector2(20, 120)
			divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var divider_line := ColorRect.new()
			divider_line.name = "DividerLine"
			divider_line.color = ThemeStyles.COLOR_SEPARATOR_LINE
			divider_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			divider_line.anchor_left = 0.5
			divider_line.anchor_right = 0.5
			divider_line.anchor_top = 0.0
			divider_line.anchor_bottom = 1.0
			divider_line.offset_left = -0.5
			divider_line.offset_right = 0.5
			divider.add_child(divider_line)
			river_slots_container.add_child(divider)

		var r_slot: CardSlot = _prefab_card_slot.instantiate()
		river_slots_container.add_child(r_slot)
		r_slot.setup(-1, s, true)
		if s == 5:
			r_slot.set_as_reward_slot(true, tr(LocalizationKeys.UI_SLOT_REWARD_POOL))
		r_slot.slot_clicked.connect(_on_card_slot_clicked)
		river_slot_nodes.append(r_slot)

	# 在 Slot 5 右侧增加保护留白，确保悬停扇形展开不触碰 VSeparator 或被截断
	var right_pad := Control.new()
	right_pad.name = "RareDeckRightPad"
	right_pad.custom_minimum_size = Vector2(16, 0)
	right_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	river_slots_container.add_child(right_pad)

func _bind_hover_tips() -> void:
	if river_slots_container != null:
		river_slots_container.mouse_filter = Control.MOUSE_FILTER_PASS
		if not river_slots_container.mouse_entered.is_connected(_on_river_hovered):
			river_slots_container.mouse_entered.connect(_on_river_hovered)
		if not river_slots_container.mouse_exited.is_connected(_on_river_mouse_exited):
			river_slots_container.mouse_exited.connect(_on_river_mouse_exited)
	if river_rare_preview != null:
		river_rare_preview.mouse_filter = Control.MOUSE_FILTER_PASS
		if not river_rare_preview.mouse_entered.is_connected(_on_river_hovered):
			river_rare_preview.mouse_entered.connect(_on_river_hovered)
		if not river_rare_preview.mouse_exited.is_connected(_on_river_mouse_exited):
			river_rare_preview.mouse_exited.connect(_on_river_mouse_exited)

func _on_card_slot_clicked(row: int, slot: int, is_river: bool) -> void:
	slot_clicked.emit(row, slot, is_river)

func _on_river_hovered() -> void:
	var r_count: int = 0
	var rare_rem: int = 3
	var st := _get_state()
	if st != null:
		r_count = st.river_cards.size()
		rare_rem = 0
		for cid in st.river_rare_deck:
			var card := st.get_card(cid)
			if card != null and not card.is_game_over_card():
				rare_rem += 1
	var data := TooltipData.build_river_tooltip_data(r_count, rare_rem)
	data.source_node = river_slots_container
	_emit_tooltip(data)

func _on_river_mouse_exited() -> void:
	_emit_tooltip_canceled(false)

func _on_render(state: GameState) -> void:
	refresh_river(state)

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

	# 2.5 同步能力选牌选中态（如克拉肯河流捞牌）
	_apply_ability_selection()

	# 3. 刷新容量标签与预览提示
	if river_count_label != null:
		river_count_label.text = tr(LocalizationKeys.UI_BOARD_RIVER_CAPACITY_FMT) % mini(r_cards.size(), 5)
	if river_rare_preview != null:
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
			var suffix := tr(LocalizationKeys.UI_BOARD_RARE_POOL_GAMEOVER_SUFFIX) if has_game_over else ""
			river_rare_preview.text = tr(LocalizationKeys.UI_BOARD_RARE_POOL_FMT) % [rare_count, suffix]
		elif has_game_over:
			river_rare_preview.text = tr(LocalizationKeys.UI_BOARD_RARE_POOL_EMPTY_GAMEOVER)
		else:
			river_rare_preview.text = tr(LocalizationKeys.UI_BOARD_RARE_POOL_EMPTY)

func highlight_river_slots(legal_slots: Array[SlotRef]) -> void:
	clear_highlights()
	for slot_info: SlotRef in legal_slots:
		if slot_info == null:
			continue
		if slot_info.is_river:
			var s: int = slot_info.slot
			if s >= 0 and s < river_slot_nodes.size() and s < 5:
				river_slot_nodes[s].set_legal(true)

func clear_highlights() -> void:
	for r_slot in river_slot_nodes:
		if r_slot != null and is_instance_valid(r_slot):
			r_slot.set_legal(false)

func sync_ability_selection(new_state: InputStateMachine.State, ctx: StateChangeContext) -> void:
	_ability_selected_card_ids.clear()
	if new_state == InputStateMachine.State.ABILITY_TARGET_MODE and ctx != null and ctx.ability_id == &"ABILITY_KRAKEN":
		_ability_selected_card_ids = ctx.ability_selected_cards.duplicate()
	_apply_ability_selection()

func _apply_ability_selection() -> void:
	for s in range(mini(river_slot_nodes.size(), 5)):
		var r_slot: CardSlot = river_slot_nodes[s]
		if r_slot != null and is_instance_valid(r_slot):
			var is_sel := (r_slot.current_card_id != -1 and _ability_selected_card_ids.has(r_slot.current_card_id))
			r_slot.set_ability_selected(is_sel)

func _refresh_rare_slot(slot: CardSlot, state: GameState) -> void:
	if slot == null:
		return
	if not slot.is_special_reward_slot:
		slot.set_as_reward_slot(true, tr(LocalizationKeys.UI_SLOT_REWARD_POOL))

	var rare_cards: Array[CardInstance] = []
	var has_game_over := false
	for cid in state.river_rare_deck:
		var card := state.get_card(cid)
		if card != null:
			if card.is_game_over_card():
				has_game_over = true
			else:
				rare_cards.append(card)

	var display_cards: Array[CardInstance] = []
	for i in range(mini(rare_cards.size(), 3)):
		display_cards.append(rare_cards[i])

	if display_cards.is_empty():
		slot.clear_card_view()
		if has_game_over:
			slot.set_as_reward_slot(true, tr(LocalizationKeys.UI_BOARD_RIVER_END_SLOT_GAMEOVER))
		else:
			slot.set_as_reward_slot(true, tr(LocalizationKeys.UI_BOARD_RIVER_END_SLOT_EMPTY))
		return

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
	if not _is_tree_ready():
		return
	var valid_views: Array[Control] = []
	# 仅收集前 5 格普通河流卡牌执行清空漩涡动效，严禁将 Slot 5 奖励牌吸入漩涡
	for s in range(mini(river_slot_nodes.size(), 5)):
		var slot := river_slot_nodes[s]
		if slot.current_card_view != null and slot.current_card_view.is_inside_tree():
			valid_views.append(slot.current_card_view)

	var sched := _get_scheduler()
	if sched != null:
		sched.play_blocking(&"river_clear", func(step_done: Callable, ctx: Dictionary) -> void:
			if bool(ctx.get("instant", false)) or valid_views.is_empty() or not _is_tree_ready():
				if step_done.is_valid():
					step_done.call()
				return
			CardAnimator.animate_river_clear(
				valid_views,
				_get_tree(),
				0.35,
				step_done,
				ctx.get("group", _tween_group) as TweenGroup,
				float(ctx.get("speed_scale", -1.0)),
				ctx.get("reduce_motion", null)
			)
		, 1.5, _on_river_clear_animated)
	else:
		var ticket_id: int = _acquire_ticket("river_clear", 1.5)
		CardAnimator.animate_river_clear(valid_views, _get_tree(), 0.35, func():
			_on_river_clear_animated()
			_release_ticket(ticket_id)
		, _tween_group)

func _on_river_clear_animated() -> void:
	_emit_refresh()

func on_river_cleared() -> void:
	_emit_refresh()

func _on_dispose() -> void:
	if river_slots_container != null and is_instance_valid(river_slots_container):
		if river_slots_container.mouse_entered.is_connected(_on_river_hovered):
			river_slots_container.mouse_entered.disconnect(_on_river_hovered)
		if river_slots_container.mouse_exited.is_connected(_on_river_mouse_exited):
			river_slots_container.mouse_exited.disconnect(_on_river_mouse_exited)
	if river_rare_preview != null and is_instance_valid(river_rare_preview):
		if river_rare_preview.mouse_entered.is_connected(_on_river_hovered):
			river_rare_preview.mouse_entered.disconnect(_on_river_hovered)
		if river_rare_preview.mouse_exited.is_connected(_on_river_mouse_exited):
			river_rare_preview.mouse_exited.disconnect(_on_river_mouse_exited)
	for r_slot in river_slot_nodes:
		if r_slot != null and is_instance_valid(r_slot) and r_slot.slot_clicked.is_connected(_on_card_slot_clicked):
			r_slot.slot_clicked.disconnect(_on_card_slot_clicked)
	river_slots_container = null
	river_slot_nodes.clear()
	river_count_label = null
	river_rare_preview = null
