# 牌桌顶部与右侧目标区调度器 (关卡标题、回合席位、黄金星轨、A组能力收集槽、弃牌漩涡计数)
class_name BoardTopBarPresenter
extends BoardPresenterBase

const DEFAULT_PREFAB_TOKEN := preload("res://scenes/components/ResourceToken.tscn")

const REF_STAGE_TITLE_LABEL := &"stage_title_label"
const REF_TURN_LABEL := &"turn_label"
const REF_STAR_TRACK_BOX := &"star_track_box"
const REF_STAR_TOKEN_NODES := &"star_token_nodes"
const REF_STAGE_ABILITY_SLOT := &"stage_ability_slot"
const REF_ABILITY_SLOT_LABEL := &"ability_slot_label"
const REF_VORTEX_SLOT := &"vortex_slot"
const REF_VORTEX_SLOT_LABEL := &"vortex_slot_label"
const REF_PREFAB_TOKEN := &"prefab_token"

var stage_title_label: Label = null
var turn_label: Label = null
var star_track_box: HBoxContainer = null
var star_token_nodes: Array[ResourceToken] = []
var stage_ability_slot: PanelContainer = null
var ability_slot_label: Label = null
var vortex_slot: PanelContainer = null
var vortex_slot_label: Label = null
var _prefab_token: PackedScene = DEFAULT_PREFAB_TOKEN

func _on_setup(refs: Dictionary) -> void:
	stage_title_label = refs.get(REF_STAGE_TITLE_LABEL, null) as Label
	turn_label = refs.get(REF_TURN_LABEL, null) as Label
	star_track_box = refs.get(REF_STAR_TRACK_BOX, null) as HBoxContainer
	var ext_stars = refs.get(REF_STAR_TOKEN_NODES, null)
	if ext_stars is Array[ResourceToken]:
		star_token_nodes = ext_stars
	else:
		star_token_nodes = []
	stage_ability_slot = refs.get(REF_STAGE_ABILITY_SLOT, null) as PanelContainer
	ability_slot_label = refs.get(REF_ABILITY_SLOT_LABEL, null) as Label
	vortex_slot = refs.get(REF_VORTEX_SLOT, null) as PanelContainer
	vortex_slot_label = refs.get(REF_VORTEX_SLOT_LABEL, null) as Label
	var custom_tok := refs.get(REF_PREFAB_TOKEN, null) as PackedScene
	_prefab_token = custom_tok if custom_tok != null else DEFAULT_PREFAB_TOKEN

	_build_star_track()
	_bind_hover_tips()

func _build_star_track() -> void:
	if star_track_box == null:
		return
	for child in star_track_box.get_children():
		child.queue_free()
	star_token_nodes.clear()
	for _i in range(4):
		var tok: ResourceToken = _prefab_token.instantiate()
		tok.set_token(ResourceToken.TokenType.STAR, false)
		star_track_box.add_child(tok)
		star_token_nodes.append(tok)

func _bind_hover_tips() -> void:
	if star_track_box == null:
		return
	star_track_box.mouse_filter = Control.MOUSE_FILTER_PASS
	if not star_track_box.mouse_entered.is_connected(_on_star_hovered):
		star_track_box.mouse_entered.connect(_on_star_hovered)
	if not star_track_box.mouse_exited.is_connected(_on_star_mouse_exited):
		star_track_box.mouse_exited.connect(_on_star_mouse_exited)

func _on_render(state: GameState) -> void:
	if turn_label != null and state.get_current_player() != null:
		turn_label.text = tr(LocalizationKeys.UI_BOARD_TURN_HEADER_FMT) % [state.turn_count, state.get_current_player().seat_name]

	if stage_title_label != null:
		var diff_str := ""
		if state.run_config != null:
			diff_str = " (%s)" % StageRunConfig.get_difficulty_display_name(state.run_config.difficulty)
		stage_title_label.text = tr(LocalizationKeys.UI_BOARD_STAGE_HEADER_FMT) % diff_str

	var stars_collected: int = state.resources.star_count if state.resources != null else 0
	var in_jewel_seq := _is_in_jewel_purify_sequence()
	var newly_lit_tokens: Array[ResourceToken] = []
	for i in range(star_token_nodes.size()):
		var tok: ResourceToken = star_token_nodes[i]
		if tok != null and is_instance_valid(tok):
			var prev_active := tok.is_active
			var now_active := (i < stars_collected)
			if not prev_active and now_active:
				# 若正处于宝石净化+星标串联序列内，留给 Sequence Step 2 点亮并接力播放 pop_star，防止单独申请游离票据
				if not in_jewel_seq:
					tok.set_token(ResourceToken.TokenType.STAR, true)
					if _is_tree_ready():
						newly_lit_tokens.append(tok)
			else:
				tok.set_token(ResourceToken.TokenType.STAR, now_active)
	if not newly_lit_tokens.is_empty():
		_schedule_star_pops(newly_lit_tokens)

	# 刷新关卡专属能力卡收集进度 (星 6) 及已集结永恒者名牌
	var collected_a_names: Array[String] = []
	for ab_cid in state.stage_a_abilities_played:
		var ab_card := state.get_card(ab_cid)
		if ab_card != null and ab_card.definition != null:
			collected_a_names.append(InputStateMachine.get_ability_short_name(ab_card.definition.ability_id))
	if ability_slot_label != null:
		var ability_count: int = state.stage_a_abilities_played.size()
		if ability_count >= 3:
			ability_slot_label.text = tr(LocalizationKeys.UI_BOARD_ABILITY_SLOT_DONE)
			ability_slot_label.add_theme_color_override("font_color", ThemeStyles.COLOR_ABILITY_BAR_FULL)
		else:
			ability_slot_label.text = tr(LocalizationKeys.UI_BOARD_ABILITY_SLOT_FMT) % ability_count
			ability_slot_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
		if stage_ability_slot != null and stage_ability_slot.has_method("update_progress"):
			stage_ability_slot.update_progress(ability_count, 3, collected_a_names)

	# 刷新弃牌区 / 漩涡卡牌数量与 R 牌提示
	if vortex_slot_label != null:
		var vortex_count: int = state.vortex_cards.size()
		var has_rare := false
		for cid in state.vortex_cards:
			var c := state.get_card(cid)
			if c != null and c.is_rare_wild():
				has_rare = true
				break
		if has_rare:
			vortex_slot_label.text = tr(LocalizationKeys.UI_BOARD_VORTEX_RARE_FMT) % vortex_count
			vortex_slot_label.add_theme_color_override("font_color", ThemeStyles.COLOR_VORTEX_RARE_TEXT)
		else:
			vortex_slot_label.text = tr(LocalizationKeys.UI_BOARD_VORTEX_NORMAL_FMT) % vortex_count
			vortex_slot_label.add_theme_color_override("font_color", ThemeStyles.COLOR_VORTEX_NORMAL_TEXT)
	if vortex_slot != null and vortex_slot.has_method("refresh_vortex_cards"):
		vortex_slot.refresh_vortex_cards(state)

## 更新能力收集槽与弃牌漩涡槽的合法高亮态
func set_zone_highlights(stage_legal: bool, vortex_legal: bool) -> void:
	if stage_ability_slot != null and stage_ability_slot.has_method("set_legal"):
		stage_ability_slot.set_legal(stage_legal)
	if vortex_slot != null and vortex_slot.has_method("set_legal"):
		vortex_slot.set_legal(vortex_legal)

## 从合法槽位列表解析并更新区域槽位高亮态
func highlight_zones_from_slots(legal_slots: Array[SlotRef]) -> void:
	var stage_legal := false
	var vortex_legal := false
	for slot_info: SlotRef in legal_slots:
		if slot_info != null:
			if slot_info.is_stage_zone:
				stage_legal = true
			if slot_info.is_vortex:
				vortex_legal = true
	set_zone_highlights(stage_legal, vortex_legal)

func _is_in_jewel_purify_sequence() -> bool:
	var sched := _get_scheduler()
	return sched != null and sched.has_active_task(&"jewel_purify_sequence")

func _collect_and_activate_new_stars(state: GameState) -> Array[ResourceToken]:
	var newly_lit: Array[ResourceToken] = []
	if state == null or state.resources == null:
		return newly_lit
	var stars_collected: int = state.resources.star_count
	for i in range(star_token_nodes.size()):
		var tok: ResourceToken = star_token_nodes[i]
		if tok != null and is_instance_valid(tok) and not tok.is_active and i < stars_collected:
			tok.set_token(ResourceToken.TokenType.STAR, true)
			newly_lit.append(tok)
	return newly_lit

func _schedule_star_pops(tokens: Array[ResourceToken]) -> void:
	if tokens.is_empty() or not _is_tree_ready():
		return
	var sched := _get_scheduler()
	if sched != null:
		sched.play_blocking(&"star_pop", func(step_done: Callable, ctx: Dictionary) -> void:
			_run_star_pop_tokens(tokens, step_done, ctx)
		, 1.5)
	else:
		for tok in tokens:
			var star_ticket := _acquire_ticket("star_pop", 1.5)
			CardAnimator.pop_star(tok, _get_tree(), func():
				_release_ticket(star_ticket)
			, _tween_group)

func _run_star_pop_tokens(tokens: Array[ResourceToken], step_done: Callable, ctx: Dictionary) -> void:
	if tokens.is_empty() or bool(ctx.get("instant", false)) or not _is_tree_ready():
		for tok in tokens:
			if tok != null and is_instance_valid(tok):
				tok.scale = Vector2.ONE
		if step_done.is_valid():
			step_done.call()
		return
	var remaining := [tokens.size()]
	var grp := ctx.get("group", _tween_group) as TweenGroup
	var spd := float(ctx.get("speed_scale", -1.0))
	var red: Variant = ctx.get("reduce_motion", null)
	var vfx_ctrl = _board_view.get("vfx_controller") if (_board_view != null and is_instance_valid(_board_view)) else null
	for tok in tokens:
		if vfx_ctrl != null and vfx_ctrl.has_method("play_star_pop_vfx") and tok != null and is_instance_valid(tok) and tok.is_inside_tree():
			vfx_ctrl.play_star_pop_vfx(tok.get_global_rect().get_center())
		CardAnimator.pop_star(tok, _get_tree(), func():
			remaining[0] -= 1
			if remaining[0] <= 0 and step_done.is_valid():
				step_done.call()
		, grp, spd, red)

## 供 BoardView jewel_purify_sequence Step 2 串联点亮并弹出新获黄金星
func run_pop_newly_earned_stars_step(state: GameState, step_done: Callable, ctx: Dictionary) -> void:
	if _is_disposed or state == null or state.resources == null or not _is_tree_ready():
		if step_done.is_valid():
			step_done.call()
		return
	var newly_lit := _collect_and_activate_new_stars(state)
	_run_star_pop_tokens(newly_lit, step_done, ctx)

## 非宝石净化路径：点亮新黄金星时触发星标弹出票据动效
func pop_newly_earned_stars(state: GameState) -> void:
	if _is_disposed or state == null or state.resources == null or not _is_tree_ready():
		return
	var newly_lit := _collect_and_activate_new_stars(state)
	if not newly_lit.is_empty():
		_schedule_star_pops(newly_lit)

func _on_star_hovered() -> void:
	var cur_s: int = 0
	var tgt_s: int = 4
	var routes: Array = []
	var st := _get_state()
	if st != null and st.resources != null:
		cur_s = st.resources.star_count
	var data := TooltipData.build_star_tooltip_data(cur_s, tgt_s, routes)
	data.source_node = star_track_box
	_emit_tooltip(data)

func _on_star_mouse_exited() -> void:
	_emit_tooltip_canceled(false)

func _on_dispose() -> void:
	if star_track_box != null and is_instance_valid(star_track_box):
		if star_track_box.mouse_entered.is_connected(_on_star_hovered):
			star_track_box.mouse_entered.disconnect(_on_star_hovered)
		if star_track_box.mouse_exited.is_connected(_on_star_mouse_exited):
			star_track_box.mouse_exited.disconnect(_on_star_mouse_exited)
	stage_title_label = null
	turn_label = null
	star_track_box = null
	star_token_nodes.clear()
	stage_ability_slot = null
	ability_slot_label = null
	vortex_slot = null
	vortex_slot_label = null
