# 能力卡多步目标交互态（Task #76）：承载女巫两步选座、克拉肯河流捞牌与美杜莎漩涡选稀有 R 牌三套子流程
class_name AbilityTargetState
extends InputStateBase

const MULTI_STEP_ABILITIES: Array[StringName] = [
	&"ABILITY_WITCH",
	&"ABILITY_KRAKEN",
	&"ABILITY_MEDUSA"
]

var ctx: AbilityContext = AbilityContext.new()

## 返回 State.ABILITY_TARGET_MODE 枚举值
func get_state_id() -> InputStateMachine.State:
	return InputStateMachine.State.ABILITY_TARGET_MODE

## 判断能力 ID 是否属于需要进入多步目标选择态的能力卡
static func is_multi_step_ability(ability_id: StringName) -> bool:
	return MULTI_STEP_ABILITIES.has(ability_id)

## 进入前前置条件预检：返回空串表示允许进入，返回非空文本表示拦截警告
static func validate_can_enter(st: GameState, ability_id: StringName) -> String:
	match ability_id:
		&"ABILITY_WITCH":
			if st.resources.jewel_count <= 0:
				return TranslationServer.translate(LocalizationKeys.UI_SM_ABILITY_WITCH_NO_JEWEL)
			if not st.has_unpurified_eternal():
				return TranslationServer.translate(LocalizationKeys.UI_SM_ABILITY_WITCH_NO_ETERNAL)
			for r in [RuleEngine.RECIPE_1, RuleEngine.RECIPE_2, RuleEngine.RECIPE_3, RuleEngine.RECIPE_4, RuleEngine.RECIPE_5, RuleEngine.RECIPE_6, RuleEngine.RECIPE_7]:
				if not st.is_recipe_used(r):
					return ""
			return TranslationServer.translate(LocalizationKeys.UI_SM_ABILITY_WITCH_NO_RECIPES)
		&"ABILITY_KRAKEN":
			if st.river_cards.is_empty():
				return TranslationServer.translate(LocalizationKeys.UI_SM_ABILITY_KRAKEN_EMPTY_RIVER)
			return ""
		&"ABILITY_MEDUSA":
			for cid in st.vortex_cards:
				var vc := st.get_card(cid)
				if vc and vc.is_rare_wild():
					return ""
			return TranslationServer.translate(LocalizationKeys.UI_SM_ABILITY_MEDUSA_NO_RARE)
		_:
			return ""

## 进入能力目标选择模式：按 ability_id 分发初始化上下文与提示信号
func enter(sm: InputStateMachine, enter_ctx: Variant = null) -> void:
	ctx.pending_ability_id = &""
	ctx.pending_ability_card_id = -1
	ctx.pending_ability_recipe = &""
	ctx.pending_ability_targets.clear()
	ctx.pending_ability_shrine_slot = -1

	if enter_ctx is Dictionary:
		ctx.pending_ability_id = enter_ctx.get("ability_id", &"")
		ctx.pending_ability_card_id = int(enter_ctx.get("card_id", -1))

	var st: GameState = sm.engine.get_state() if sm.engine != null else null
	match ctx.pending_ability_id:
		&"ABILITY_WITCH":
			sm.emit_empty_highlights()
			sm.emit_state_changed(StateChangeContext.for_ability(&"ABILITY_WITCH", &"SELECT_RECIPE"))
			sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_ABILITY_WITCH_ENTER), false)
		&"ABILITY_KRAKEN":
			if st == null:
				return
			var max_take := mini(2, st.river_cards.size())
			_emit_kraken_river_highlights(sm, st)
			sm.emit_state_changed(StateChangeContext.for_ability(&"ABILITY_KRAKEN", &"", &"", 1, max_take))
			sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_ABILITY_KRAKEN_ENTER_FMT) % [max_take, max_take], false)
		&"ABILITY_MEDUSA":
			sm.emit_empty_highlights()
			sm.emit_state_changed(StateChangeContext.for_ability(&"ABILITY_MEDUSA"))
			sm.ability_vortex_inspect_requested.emit(&"ABILITY_MEDUSA", ctx.pending_ability_card_id)
			sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_ABILITY_MEDUSA_ENTER), false)

## 处理槽位点击：仅克拉肯模式响应生命之河点选
func handle_slot_clicked(sm: InputStateMachine, _row: int, slot: int, is_river: bool) -> void:
	if ctx.pending_ability_id == &"ABILITY_KRAKEN" and is_river:
		_handle_kraken_river_slot_click(sm, slot)

## 女巫第一步：选择配方 1~7（禁止 RECIPE_8 与已耗配方）
func select_witch_recipe(sm: InputStateMachine, recipe_id: StringName) -> void:
	if ctx.pending_ability_id != &"ABILITY_WITCH":
		return
	if sm.engine == null or sm.engine.get_state() == null:
		return
	var st := sm.engine.get_state()
	if recipe_id == RuleEngine.RECIPE_8:
		sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_ABILITY_WITCH_RECIPE8_BAN), true)
		return
	if st.is_recipe_used(recipe_id):
		sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_ABILITY_WITCH_RECIPE_USED), true)
		return
	ctx.pending_ability_recipe = recipe_id
	sm.emit_state_changed(StateChangeContext.for_ability(&"ABILITY_WITCH", &"SELECT_ETERNAL", recipe_id, 2))
	sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_ABILITY_WITCH_SELECT_ETERNAL), false)

## 女巫第二步：选择神殿中未解咒永恒者并提交打入漩涡命令（失败时停留在当前态供重选）
func select_witch_target_eternal(sm: InputStateMachine, slot_index: int, eternal_id: StringName) -> void:
	if ctx.pending_ability_id != &"ABILITY_WITCH":
		return
	if ctx.pending_ability_recipe == &"":
		sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_ABILITY_WITCH_NEED_RECIPE), true)
		return
	if sm.engine == null or sm.engine.get_state() == null:
		return
	var st := sm.engine.get_state()
	var cmd := PlayCardCommand.new(st.current_seat_id, ctx.pending_ability_card_id, PlayCardCommand.DestinationType.VORTEX)
	cmd.ability_recipe_id = ctx.pending_ability_recipe
	cmd.ability_target_shrine_slot = slot_index
	cmd.ability_target_eternal_id = eternal_id
	var res := sm.execute_command_and_emit(cmd)
	if res.is_valid:
		sm.cancel_to_idle()
	else:
		sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_ABILITY_WITCH_FAILED_FMT) % res.error_message, true)

## 美杜莎：在弃牌区视窗点选稀有 R 牌并提交命令（无论成功或失败均复位回 IdleState）
func select_medusa_vortex_card(sm: InputStateMachine, vortex_card_id: int) -> void:
	if ctx.pending_ability_id != &"ABILITY_MEDUSA":
		return
	if sm.engine == null or sm.engine.get_state() == null:
		return
	var st := sm.engine.get_state()
	var cmd := PlayCardCommand.new(st.current_seat_id, ctx.pending_ability_card_id, PlayCardCommand.DestinationType.VORTEX)
	cmd.ability_target_cards = [vortex_card_id]
	var res := sm.execute_command_and_emit(cmd)
	if not res.is_valid:
		sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_ABILITY_MEDUSA_FAILED_FMT) % res.error_message, true)
	sm.cancel_to_idle()

## 克拉肯：逐张点选生命之河卡牌（至多 2 张），再次点击已选卡牌可取消选中，选满后提交命令并复位回 IdleState
func _handle_kraken_river_slot_click(sm: InputStateMachine, slot_idx: int) -> void:
	if sm.engine == null or sm.engine.get_state() == null:
		return
	var st := sm.engine.get_state()
	if slot_idx < 0 or slot_idx >= st.river_cards.size():
		return
	var chosen_cid := st.river_cards[slot_idx]
	var max_take := mini(2, st.river_cards.size())
	if ctx.pending_ability_targets.has(chosen_cid):
		ctx.pending_ability_targets.erase(chosen_cid)
		_emit_kraken_river_highlights(sm, st)
		sm.emit_state_changed(StateChangeContext.for_ability(&"ABILITY_KRAKEN", &"", &"", 1, max_take, ctx.pending_ability_targets))
		if ctx.pending_ability_targets.is_empty():
			sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_ABILITY_KRAKEN_ENTER_FMT) % [max_take, max_take], false)
		else:
			sm.feedback_updated.emit(
				tr(LocalizationKeys.UI_SM_ABILITY_KRAKEN_NEXT_FMT) % [ctx.pending_ability_targets.size(), max_take],
				false
			)
		return
	ctx.pending_ability_targets.append(chosen_cid)
	if ctx.pending_ability_targets.size() >= max_take:
		var cmd := PlayCardCommand.new(st.current_seat_id, ctx.pending_ability_card_id, PlayCardCommand.DestinationType.VORTEX)
		cmd.ability_target_cards = ctx.pending_ability_targets.duplicate()
		var res := sm.execute_command_and_emit(cmd)
		if not res.is_valid:
			sm.feedback_updated.emit(tr(LocalizationKeys.UI_SM_ABILITY_KRAKEN_FAILED_FMT) % res.error_message, true)
		sm.cancel_to_idle()
	else:
		_emit_kraken_river_highlights(sm, st)
		sm.emit_state_changed(StateChangeContext.for_ability(&"ABILITY_KRAKEN", &"", &"", 1, max_take, ctx.pending_ability_targets))
		sm.feedback_updated.emit(
			tr(LocalizationKeys.UI_SM_ABILITY_KRAKEN_NEXT_FMT) % [ctx.pending_ability_targets.size(), max_take],
			false
		)

## 高亮生命之河中尚未被克拉肯选中的槽位
func _emit_kraken_river_highlights(sm: InputStateMachine, st: GameState) -> void:
	var slots: Array[SlotRef] = []
	for i in range(mini(st.river_cards.size(), 5)):
		var cid := st.river_cards[i]
		if not ctx.pending_ability_targets.has(cid):
			slots.append(SlotRef.river(i))
	sm.emit_highlight_slots(slots)
