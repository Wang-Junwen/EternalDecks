# 交互状态机门面 (Facade)：持共享缓冲与全局守卫，调度状态对象生命周期并代理兼容属性
class_name InputStateMachine
extends RefCounted

const LocalizationKeys := preload("res://scripts/presentation/LocalizationKeys.gd")

enum State { IDLE, PLAY_MODE, CRAFT_MODE, GIVE_MODE, ABILITY_TARGET_MODE }

signal state_changed(new_state: State, context: StateChangeContext)
signal highlight_slots_requested(legal_slots: Array[SlotRef])
signal feedback_updated(text: String, is_warning: bool)
signal action_executed(cmd: GameCommand, result: ValidationResult)
signal craft_stage2_consecration_requested(recipe_id: StringName, available_eternals: Array[StringName])
signal give_target_highlight_requested(eligible_seat_ids: Array[int])
## 传牌候选席位与当前选中目标变化信号
## eligible_seat_ids: 可选接收席位列表；selected_seat_id: 当前选中目标（-1 表示未选或已退出）
signal give_target_selection_changed(eligible_seat_ids: Array[int], selected_seat_id: int)
signal hand_selection_updated(selected_cards: Array[int])
signal ability_vortex_inspect_requested(ability_id: StringName, card_id: int)

var engine: GameEngine
var is_input_locked: bool = false
var selected_hand_cards: Array[int] = []
var selected_hand_card_id: int = -1
var _state_obj: InputStateBase = IdleState.new()

# --- 兼容属性代理层（严格映射到当前激活状态对象的私有 Context，零跨状态脏数据） ---

var current_state: State:
	get: return _state_obj.get_state_id() if _state_obj != null else State.IDLE
	set(val):
		if val == current_state:
			return
		match val:
			State.IDLE: transition_to(IdleState.new(), {"preserve_selection": true})
			State.PLAY_MODE: transition_to(PlayState.new())
			State.CRAFT_MODE: transition_to(CraftState.new(), {"recipe": RuleEngine.RECIPE_BASIC_2, "candidates": selected_hand_cards.duplicate()})
			State.GIVE_MODE: transition_to(GiveState.new(), {"candidates": selected_hand_cards.duplicate()})
			State.ABILITY_TARGET_MODE: transition_to(AbilityTargetState.new(), {})
var craft_stage: int:
	get: return (_state_obj as CraftState).ctx.craft_stage if _state_obj is CraftState else 1
	set(v):
		if _state_obj is CraftState: (_state_obj as CraftState).ctx.craft_stage = v
var is_consecration_locked: bool:
	get: return (_state_obj as CraftState).ctx.is_consecration_locked if _state_obj is CraftState else false
	set(v):
		if _state_obj is CraftState: (_state_obj as CraftState).ctx.is_consecration_locked = v
var selected_craft_cards: Array[int]:
	get: return (_state_obj as CraftState).ctx.selected_craft_cards if _state_obj is CraftState else _empty_int_array()
	set(v):
		if _state_obj is CraftState: (_state_obj as CraftState).ctx.selected_craft_cards = _to_typed_int_array(v)
var selected_craft_recipe: StringName:
	get: return (_state_obj as CraftState).ctx.selected_craft_recipe if _state_obj is CraftState else RuleEngine.RECIPE_BASIC_2
	set(v):
		if _state_obj is CraftState: (_state_obj as CraftState).ctx.selected_craft_recipe = v
var selected_recipe: StringName:
	get: return selected_craft_recipe
	set(v): selected_craft_recipe = v
var selected_appease_curse: StringName:
	get: return (_state_obj as CraftState).ctx.selected_appease_curse if _state_obj is CraftState else &""
	set(v):
		if _state_obj is CraftState: (_state_obj as CraftState).ctx.selected_appease_curse = v
var selected_craft_shrine_slot: int:
	get: return (_state_obj as CraftState).ctx.selected_craft_shrine_slot if _state_obj is CraftState else -1
	set(v):
		if _state_obj is CraftState: (_state_obj as CraftState).ctx.selected_craft_shrine_slot = v
var selected_craft_eternal_id: StringName:
	get: return (_state_obj as CraftState).ctx.selected_craft_eternal_id if _state_obj is CraftState else &""
	set(v):
		if _state_obj is CraftState: (_state_obj as CraftState).ctx.selected_craft_eternal_id = v
var selected_give_target_seat: int:
	get: return (_state_obj as GiveState).ctx.selected_give_target_seat if _state_obj is GiveState else -1
	set(v):
		if _state_obj is GiveState: (_state_obj as GiveState).ctx.selected_give_target_seat = v
var selected_give_extra_card: int:
	get: return (_state_obj as GiveState).ctx.selected_give_extra_card if _state_obj is GiveState else -1
	set(v):
		if _state_obj is GiveState: (_state_obj as GiveState).ctx.selected_give_extra_card = v
var pending_ability_id: StringName:
	get: return (_state_obj as AbilityTargetState).ctx.pending_ability_id if _state_obj is AbilityTargetState else &""
	set(v):
		if _state_obj is AbilityTargetState: (_state_obj as AbilityTargetState).ctx.pending_ability_id = v
var pending_ability_card_id: int:
	get: return (_state_obj as AbilityTargetState).ctx.pending_ability_card_id if _state_obj is AbilityTargetState else -1
	set(v):
		if _state_obj is AbilityTargetState: (_state_obj as AbilityTargetState).ctx.pending_ability_card_id = v
var pending_ability_recipe: StringName:
	get: return (_state_obj as AbilityTargetState).ctx.pending_ability_recipe if _state_obj is AbilityTargetState else &""
	set(v):
		if _state_obj is AbilityTargetState: (_state_obj as AbilityTargetState).ctx.pending_ability_recipe = v
var pending_ability_targets: Array[int]:
	get: return (_state_obj as AbilityTargetState).ctx.pending_ability_targets if _state_obj is AbilityTargetState else _empty_int_array()
	set(v):
		if _state_obj is AbilityTargetState: (_state_obj as AbilityTargetState).ctx.pending_ability_targets = _to_typed_int_array(v)
var pending_ability_shrine_slot: int:
	get: return (_state_obj as AbilityTargetState).ctx.pending_ability_shrine_slot if _state_obj is AbilityTargetState else -1
	set(v):
		if _state_obj is AbilityTargetState: (_state_obj as AbilityTargetState).ctx.pending_ability_shrine_slot = v

func _init(p_engine: GameEngine = null) -> void:
	engine = p_engine

func set_engine(p_engine: GameEngine) -> void:
	engine = p_engine
	cancel_to_idle()

## 设置交互输入锁定状态（动画阻塞期间统一驱动）
func set_input_locked(locked: bool) -> void:
	is_input_locked = locked

## 统一状态切换：退出旧态 -> 丢弃旧态及私有 Context -> 进入新态
func transition_to(next_state: InputStateBase, enter_ctx: Variant = null) -> void:
	var was_give := (_state_obj is GiveState)
	if _state_obj != null: _state_obj.exit(self)
	_state_obj = next_state
	if _state_obj != null: _state_obj.enter(self, enter_ctx)
	if was_give and not (_state_obj is GiveState):
		var empty_eligibles: Array[int] = []
		give_target_selection_changed.emit(empty_eligibles, -1)

## 彻底复位回空闲状态（出牌、供奉、传牌或能力结算完成时调用）
func cancel_to_idle() -> void:
	clear_hand_selection()
	transition_to(IdleState.new(), {"preserve_selection": false})

## 安全撤销当前行动（ESC / 右键 / 取消按钮，保留手牌选中状态）
func cancel_action() -> void:
	if is_input_locked or (_state_obj != null and not _state_obj.cancel(self)):
		return
	var st := _get_valid_state()
	if st != null:
		if st.phase == GameState.Phase.AWAITING_MUMMY_DRAW:
			feedback_updated.emit(tr(LocalizationKeys.UI_SM_LOCKED_MUMMY_CANCEL_FMT) % st.pending_mummy_draws_left, true)
			return
		if st.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION:
			feedback_updated.emit(tr(LocalizationKeys.UI_SM_LOCKED_GHOST_CANCEL), true)
			return
	var preserved := _collect_hand_candidates(true)
	selected_hand_cards = preserved
	selected_hand_card_id = preserved[-1] if not preserved.is_empty() else -1
	transition_to(IdleState.new(), {"preserve_selection": true})

## 玩家点击手牌
func on_hand_card_clicked(instance_id: int) -> void:
	if _guard_interaction_phase(true) != null and _state_obj != null:
		_state_obj.handle_hand_card_clicked(self, instance_id)

## 玩家点击场域、生命之河或关卡槽位
func on_slot_clicked(row: int, slot: int, is_river: bool) -> void:
	if is_input_locked: return
	var st := _get_valid_state()
	if st != null and st.phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
		if row >= 0 and row < FieldState.ROWS_COUNT:
			var camp_res := execute_command_and_emit(PlayCampRewardCommand.new(st.pending_camp_reward_seat, row))
			if camp_res.is_valid: cancel_to_idle()
			else: feedback_updated.emit(tr(LocalizationKeys.UI_SM_CAMP_REWARD_FAILED_FMT) % format_validation_error(camp_res), true)
			return
	if _state_obj != null:
		_state_obj.handle_slot_clicked(self, row, slot, is_river)

## 将卡牌打入关卡板块区（STAGE_ZONE）
func play_card_to_stage_zone(card_id: int = -1) -> void:
	var target_card_id := _resolve_target_card(card_id)
	if target_card_id != -1: PlayState.execute_play_to_stage_zone(self, target_card_id)

## 将能力卡打入弃牌区（VORTEX）
func play_card_to_vortex(card_id: int = -1) -> void:
	var target_card_id := _resolve_target_card(card_id)
	if target_card_id != -1: PlayState.execute_play_to_vortex(self, target_card_id)

func select_witch_recipe(recipe_id: StringName) -> void:
	if not is_input_locked and _state_obj is AbilityTargetState: (_state_obj as AbilityTargetState).select_witch_recipe(self, recipe_id)

func select_witch_target_eternal(slot_index: int, eternal_id: StringName) -> void:
	if not is_input_locked and _state_obj is AbilityTargetState: (_state_obj as AbilityTargetState).select_witch_target_eternal(self, slot_index, eternal_id)

func select_medusa_vortex_card(vortex_card_id: int) -> void:
	if not is_input_locked and _state_obj is AbilityTargetState: (_state_obj as AbilityTargetState).select_medusa_vortex_card(self, vortex_card_id)

## 木乃伊逐张选库抽牌提交入口
func submit_mummy_draw_seat(target_seat_id: int) -> void:
	var st := _get_valid_state()
	if is_input_locked or st == null or st.phase != GameState.Phase.AWAITING_MUMMY_DRAW:
		return
	var target_player: PlayerState = st.get_player(target_seat_id)
	if target_player == null or target_player.draw_pile.is_empty():
		feedback_updated.emit(tr(LocalizationKeys.UI_SM_MUMMY_EMPTY_DECK), true)
		return
	var res := execute_command_and_emit(MummyDrawStepCommand.new(st.pending_mummy_seat, target_seat_id))
	if res.is_valid:
		if _get_valid_state() != null and _get_valid_state().phase == GameState.Phase.NORMAL:
			cancel_to_idle()
	else:
		feedback_updated.emit(tr(LocalizationKeys.UI_SM_MUMMY_DRAW_FAILED_FMT) % res.error_message, true)

## 多人模式幽灵结束公开讨论提交入口
func confirm_end_ghost_discussion() -> void:
	var st := _get_valid_state()
	if is_input_locked or st == null or st.phase != GameState.Phase.AWAITING_GHOST_DISCUSSION:
		return
	var res := execute_command_and_emit(EndGhostDiscussionCommand.new(st.pending_ghost_seat))
	if res.is_valid:
		cancel_to_idle()
	else:
		feedback_updated.emit(tr(LocalizationKeys.UI_SM_GHOST_END_FAILED_FMT) % res.error_message, true)

## 切换至制作宝石模式（保留已选手牌候选防冲刷）
func start_craft_mode(recipe: StringName = &"") -> void:
	if _guard_mode_switch(tr(LocalizationKeys.UI_SM_MODE_CRAFT_NAME)) == null:
		return
	transition_to(CraftState.new(), {"recipe": recipe, "candidates": _collect_hand_candidates(true)})

func select_craft_target_eternal(slot_index: int, eternal_id: StringName) -> void:
	if not is_input_locked and _state_obj is CraftState: (_state_obj as CraftState).select_target_eternal(self, slot_index, eternal_id)

func set_craft_parameters(recipe: StringName, appease_curse: StringName = &"") -> void:
	if not is_input_locked and _state_obj is CraftState: (_state_obj as CraftState).set_parameters(self, recipe, appease_curse)

func confirm_action() -> void:
	if not is_input_locked and _state_obj != null: _state_obj.confirm(self)

func confirm_craft_jewel() -> void:
	if not is_input_locked and _state_obj is CraftState: (_state_obj as CraftState).confirm(self)

## 切换至传递卡牌模式
func start_give_mode() -> void:
	var st := _guard_mode_switch(tr(LocalizationKeys.UI_SM_MODE_GIVE_NAME))
	if st == null:
		return
	if not st.resources.can_spend_heart(1):
		feedback_updated.emit(tr(LocalizationKeys.UI_SM_GIVE_NO_HEARTS), true)
		return
	transition_to(GiveState.new(), {"candidates": _collect_hand_candidates(false)})

func set_give_target_seat(seat_id: int) -> void:
	if not is_input_locked and _state_obj is GiveState: (_state_obj as GiveState).set_target_seat(self, seat_id)

func confirm_give_card() -> void:
	if not is_input_locked and _state_obj is GiveState: (_state_obj as GiveState).confirm(self)

## 直接消耗 1 宝石安抚诅咒
func request_appease_curse(curse_or_et_id: StringName) -> void:
	var st := _guard_interaction_phase(true)
	if st == null:
		return
	if st.resources.jewel_count <= 0:
		feedback_updated.emit(tr(LocalizationKeys.UI_SM_APPEASE_NO_JEWEL), true)
		return
	if engine.appease_curse(curse_or_et_id):
		feedback_updated.emit(tr(LocalizationKeys.UI_SM_APPEASE_SUCCESS), false)
		cancel_to_idle()
	else:
		feedback_updated.emit(tr(LocalizationKeys.UI_SM_APPEASE_FAILED), true)

# --- 门面出口与状态共享工具方法 ---

func clear_hand_selection() -> void:
	selected_hand_card_id = -1
	selected_hand_cards.clear()

func toggle_play_hand_selection(instance_id: int) -> bool:
	if selected_hand_cards.has(instance_id):
		selected_hand_cards.erase(instance_id)
		if selected_hand_card_id == instance_id:
			selected_hand_card_id = selected_hand_cards[-1] if not selected_hand_cards.is_empty() else -1
	else:
		if selected_hand_cards.size() >= 3:
			selected_hand_cards.pop_front()
		selected_hand_cards.append(instance_id)
		selected_hand_card_id = instance_id
	if selected_hand_cards.is_empty():
		cancel_to_idle()
		return false
	return true

func execute_command_and_emit(cmd: GameCommand) -> ValidationResult:
	var res := engine.execute_command(cmd)
	action_executed.emit(cmd, res)
	return res

func emit_state_changed(context: Variant, state_override: int = -1) -> void:
	var target_state: State = current_state if state_override < 0 else (state_override as State)
	state_changed.emit(target_state, context if context is StateChangeContext else StateChangeContext.empty())

func emit_highlight_slots(slots: Array) -> void:
	var typed_slots: Array[SlotRef] = []
	for item in slots:
		if item is SlotRef: typed_slots.append(item)
		elif item is Dictionary: typed_slots.append(SlotRef.from_dict(item))
	highlight_slots_requested.emit(typed_slots)

func emit_empty_highlights() -> void:
	var empty: Array[SlotRef] = []
	highlight_slots_requested.emit(empty)

static func get_ability_short_name(ability_id: StringName) -> String:
	const SHORT_NAME_KEYS := {
		&"ABILITY_PHOENIX": LocalizationKeys.UI_ABILITY_SHORT_PHOENIX,
		&"ABILITY_MERMAID": LocalizationKeys.UI_ABILITY_SHORT_MERMAID,
		&"ABILITY_KING": LocalizationKeys.UI_ABILITY_SHORT_KING,
		&"ABILITY_FAIRY": LocalizationKeys.UI_ABILITY_SHORT_FAIRY,
		&"ABILITY_GHOST": LocalizationKeys.UI_ABILITY_SHORT_GHOST,
		&"ABILITY_SKELETON": LocalizationKeys.UI_ABILITY_SHORT_SKELETON,
		&"ABILITY_MUMMY": LocalizationKeys.UI_ABILITY_SHORT_MUMMY,
		&"ABILITY_WITCH": LocalizationKeys.UI_ABILITY_SHORT_WITCH,
		&"ABILITY_KRAKEN": LocalizationKeys.UI_ABILITY_SHORT_KRAKEN,
		&"ABILITY_MEDUSA": LocalizationKeys.UI_ABILITY_SHORT_MEDUSA,
		&"ABILITY_MINOTAUR": LocalizationKeys.UI_ABILITY_SHORT_MINOTAUR,
	}
	if SHORT_NAME_KEYS.has(ability_id):
		return TranslationServer.translate(SHORT_NAME_KEYS[ability_id])
	return String(ability_id)

static func get_recipe_required_card_count(recipe_id: StringName) -> int:
	match recipe_id:
		RuleEngine.RECIPE_5: return 1
		RuleEngine.RECIPE_1, RuleEngine.RECIPE_6: return 2
		_: return 3

static func format_validation_error(res: ValidationResult) -> String:
	var err_msg: String = res.error_message
	if res.hint_message != "":
		err_msg += " (" + res.hint_message + ")"
	return err_msg

func _get_valid_state() -> GameState:
	return engine.get_state() if engine != null else null

func _resolve_target_card(card_id: int) -> int:
	if is_input_locked or _get_valid_state() == null:
		return -1
	var target_card_id := card_id if card_id != -1 else selected_hand_card_id
	if target_card_id == -1:
		feedback_updated.emit(tr(LocalizationKeys.UI_SM_SELECT_ABILITY_FIRST), true)
	return target_card_id

func _guard_mode_switch(mode_name: String) -> GameState:
	if is_input_locked or is_consecration_locked:
		return null
	var st := _get_valid_state()
	if st == null or st.is_game_over:
		return null
	if st.phase == GameState.Phase.AWAITING_MUMMY_DRAW or st.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION:
		feedback_updated.emit(tr(LocalizationKeys.UI_SM_MODE_SWITCH_BLOCK_FMT) % mode_name, true)
		return null
	return st

func _guard_interaction_phase(warn_on_block: bool) -> GameState:
	if is_input_locked:
		return null
	var st := _get_valid_state()
	if st == null:
		return null
	if st.is_game_over:
		if warn_on_block: feedback_updated.emit(tr(LocalizationKeys.UI_SM_GAME_OVER_BLOCK), true)
		return null
	if st.phase == GameState.Phase.AWAITING_MUMMY_DRAW:
		if warn_on_block: feedback_updated.emit(tr(LocalizationKeys.UI_SM_LOCKED_MUMMY_GUARD_FMT) % st.pending_mummy_draws_left, true)
		return null
	if st.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION:
		if warn_on_block: feedback_updated.emit(tr(LocalizationKeys.UI_SM_LOCKED_GHOST_GUARD), true)
		return null
	return st

func _collect_hand_candidates(include_craft: bool) -> Array[int]:
	if include_craft and not selected_craft_cards.is_empty():
		return selected_craft_cards.duplicate()
	if not selected_hand_cards.is_empty():
		return selected_hand_cards.duplicate()
	if selected_hand_card_id != -1:
		return [selected_hand_card_id]
	return []

func _empty_int_array() -> Array[int]:
	var empty: Array[int] = []
	return empty

func _to_typed_int_array(val: Array) -> Array[int]:
	var arr: Array[int] = []
	arr.assign(val)
	return arr
