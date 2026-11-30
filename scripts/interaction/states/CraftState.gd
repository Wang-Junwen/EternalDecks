# 制宝交互态（Task #80 两阶段）：负责 Stage 1 智能吸附/配方匹配/神座选择，以及 Stage 2 强制供奉锁定
class_name CraftState
extends InputStateBase

const RECIPE_NAMES: Dictionary = {
	RuleEngine.RECIPE_1: "任意 2 张",
	RuleEngine.RECIPE_2: "任意 3 张",
	RuleEngine.RECIPE_3: "同色 3 张",
	RuleEngine.RECIPE_4: "异色 3 张",
	RuleEngine.RECIPE_5: "1 或 9 (1张)",
	RuleEngine.RECIPE_6: "同数 2 张",
	RuleEngine.RECIPE_7: "同数 3 张",
	RuleEngine.RECIPE_8: "1・5・9 ★"
}

var ctx: CraftContext = CraftContext.new()

## 返回 State.CRAFT_MODE 枚举值
func get_state_id() -> InputStateMachine.State:
	return InputStateMachine.State.CRAFT_MODE

## 进入制宝模式：完成智能配方匹配、候选手牌吸附及单神明预选
func enter(sm: InputStateMachine, enter_ctx: Variant = null) -> void:
	ctx.craft_stage = 1
	ctx.is_consecration_locked = false
	ctx.selected_appease_curse = &""
	ctx.selected_craft_shrine_slot = -1
	ctx.selected_craft_eternal_id = &""

	var recipe: StringName = &""
	var candidates: Array[int] = []
	if enter_ctx is Dictionary:
		recipe = enter_ctx.get("recipe", &"")
		for cid in enter_ctx.get("candidates", []):
			candidates.append(int(cid))

	var st: GameState = sm.engine.get_state() if sm.engine != null else null
	if recipe == &"":
		var matched := _detect_matching_recipe(st, candidates) if (st != null and not candidates.is_empty()) else &""
		if matched != &"":
			ctx.selected_craft_recipe = matched
		elif st != null:
			var available_recipes := st.get_available_recipes()
			ctx.selected_craft_recipe = available_recipes[0] if not available_recipes.is_empty() else RuleEngine.RECIPE_BASIC_2
		else:
			ctx.selected_craft_recipe = RuleEngine.RECIPE_BASIC_2
	else:
		ctx.selected_craft_recipe = recipe

	var needed := InputStateMachine.get_recipe_required_card_count(ctx.selected_craft_recipe)
	ctx.selected_craft_cards.clear()
	for cid in candidates:
		if ctx.selected_craft_cards.size() < needed and not ctx.selected_craft_cards.has(cid):
			ctx.selected_craft_cards.append(cid)

	sm.selected_hand_cards = ctx.selected_craft_cards.duplicate()
	sm.selected_hand_card_id = ctx.selected_craft_cards[-1] if not ctx.selected_craft_cards.is_empty() else -1

	if st != null and st.revival_shrine.size() == 1:
		ctx.selected_craft_shrine_slot = 0
		ctx.selected_craft_eternal_id = st.revival_shrine[0]
		ctx.selected_appease_curse = ctx.selected_craft_eternal_id

	sm.emit_empty_highlights()
	sm.hand_selection_updated.emit(ctx.selected_craft_cards)
	_emit_craft_state_changed(sm)
	_update_feedback(sm)

## 处理制宝模式下的手牌点击（Stage 2 供奉锁期间阻断输入）
func handle_hand_card_clicked(sm: InputStateMachine, instance_id: int) -> void:
	if ctx.is_consecration_locked or ctx.craft_stage == 2:
		sm.feedback_updated.emit("【供奉锁定】请在神殿中点击选择一位未净化的永恒者进行供奉！", true)
		return

	if ctx.selected_craft_cards.has(instance_id):
		ctx.selected_craft_cards.erase(instance_id)
		if sm.selected_hand_cards.has(instance_id):
			sm.selected_hand_cards.erase(instance_id)
	else:
		var max_needed := InputStateMachine.get_recipe_required_card_count(ctx.selected_craft_recipe)
		if ctx.selected_craft_cards.size() >= max_needed:
			var removed: int = ctx.selected_craft_cards.pop_front()
			sm.selected_hand_cards.erase(removed)
		ctx.selected_craft_cards.append(instance_id)
		if not sm.selected_hand_cards.has(instance_id):
			sm.selected_hand_cards.append(instance_id)

	sm.selected_hand_card_id = ctx.selected_craft_cards[-1] if not ctx.selected_craft_cards.is_empty() else -1
	sm.hand_selection_updated.emit(ctx.selected_craft_cards)
	_emit_craft_state_changed(sm)
	_update_feedback(sm)

## 切换制宝配方或安抚目标（Stage 2 锁定期间阻断修改，超容量时自动截断尾部素材）
func set_parameters(sm: InputStateMachine, recipe: StringName, appease_curse: StringName = &"") -> void:
	if ctx.is_consecration_locked:
		return
	ctx.selected_craft_recipe = recipe
	ctx.selected_appease_curse = appease_curse

	var needed := InputStateMachine.get_recipe_required_card_count(ctx.selected_craft_recipe)
	while ctx.selected_craft_cards.size() > needed:
		var removed: int = ctx.selected_craft_cards.pop_back()
		sm.selected_hand_cards.erase(removed)

	_emit_craft_state_changed(sm)
	_update_feedback(sm)

## 选择神殿供奉目标神座（Stage 2 下点选即立即完成供奉提交）
func select_target_eternal(sm: InputStateMachine, slot_index: int, eternal_id: StringName) -> void:
	ctx.selected_craft_shrine_slot = slot_index
	ctx.selected_craft_eternal_id = eternal_id
	ctx.selected_appease_curse = eternal_id

	_emit_craft_state_changed(sm)
	_update_feedback(sm)

	if ctx.is_consecration_locked or ctx.craft_stage == 2:
		confirm(sm)

## 提交制作宝石：未指定目标神明时推进至 Stage 2 强制供奉锁定；已指定时执行 CraftJewelCommand
func confirm(sm: InputStateMachine) -> void:
	if sm.engine == null or sm.engine.get_state() == null:
		return
	var st := sm.engine.get_state()
	var needed := InputStateMachine.get_recipe_required_card_count(ctx.selected_craft_recipe)
	if ctx.selected_craft_cards.size() < needed:
		sm.feedback_updated.emit(
			"素材不足: 当前配方需要选定 %d 张素材手牌（当前仅选 %d 张）。" % [needed, ctx.selected_craft_cards.size()],
			true
		)
		return
	if not st.has_unpurified_eternal():
		sm.feedback_updated.emit("合成失败: 神殿中没有需要供奉解除诅咒的永恒者！", true)
		return

	var has_target := (ctx.selected_craft_shrine_slot >= 0 or ctx.selected_craft_eternal_id != &"")
	if not has_target and st.revival_shrine.size() == 1:
		ctx.selected_craft_shrine_slot = 0
		ctx.selected_craft_eternal_id = st.revival_shrine[0]
		ctx.selected_appease_curse = ctx.selected_craft_eternal_id
		has_target = true

	if not has_target:
		ctx.craft_stage = 2
		ctx.is_consecration_locked = true
		var available_eternals: Array[StringName] = []
		for et_id in st.revival_shrine:
			var et: EternalState = st.get_eternal(et_id)
			if et and et.status != EternalState.Status.PURIFIED:
				available_eternals.append(et_id)
		sm.craft_stage2_consecration_requested.emit(ctx.selected_craft_recipe, available_eternals)
		_emit_craft_state_changed(sm, available_eternals)
		sm.feedback_updated.emit("【供奉宝石】请先在顶部神殿中点击选择要解除诅咒的永恒者！", false)
		return

	var target_param: Variant = 0
	if ctx.selected_craft_shrine_slot >= 0:
		target_param = ctx.selected_craft_shrine_slot
	elif ctx.selected_craft_eternal_id != &"":
		target_param = ctx.selected_craft_eternal_id

	var cmd := CraftJewelCommand.new(
		st.current_seat_id,
		ctx.selected_craft_recipe,
		ctx.selected_craft_cards,
		target_param
	)
	var res := sm.execute_command_and_emit(cmd)
	if res.is_valid:
		sm.cancel_to_idle()
	else:
		sm.feedback_updated.emit("合成失败: %s" % res.error_message, true)

## 撤销制宝：Stage 2 供奉锁期间拒绝回退，Stage 1 允许门面保留选中素材回到 IdleState
func cancel(sm: InputStateMachine) -> bool:
	if ctx.is_consecration_locked or ctx.craft_stage == 2:
		sm.feedback_updated.emit("【供奉锁定】宝石已诞生，必须选择神明供奉，不可撤销！", true)
		return false
	return true

## 发射制宝状态变更上下文
func _emit_craft_state_changed(sm: InputStateMachine, available_eternals: Array[StringName] = []) -> void:
	sm.emit_state_changed(StateChangeContext.for_craft(
		ctx.selected_craft_cards,
		ctx.selected_craft_recipe,
		ctx.selected_appease_curse,
		ctx.selected_craft_shrine_slot,
		ctx.selected_craft_eternal_id,
		ctx.craft_stage,
		ctx.is_consecration_locked,
		available_eternals
	))

## 刷新制宝阶段规则提示文案
func _update_feedback(sm: InputStateMachine) -> void:
	if sm.engine == null:
		return
	var needed := InputStateMachine.get_recipe_required_card_count(ctx.selected_craft_recipe)
	var current := ctx.selected_craft_cards.size()
	var r_name: String = RECIPE_NAMES.get(ctx.selected_craft_recipe, String(ctx.selected_craft_recipe))

	var target_hint := ""
	if ctx.selected_craft_shrine_slot < 0 and ctx.selected_craft_eternal_id == &"":
		target_hint = "【待指定解咒目标：请点击顶部神殿中未解咒的神明】"
	else:
		var target_label := String(ctx.selected_craft_eternal_id) if ctx.selected_craft_eternal_id != &"" else ("神座 %d" % ctx.selected_craft_shrine_slot)
		target_hint = "【已指定解咒目标: %s】" % target_label

	if ctx.craft_stage == 2 or ctx.is_consecration_locked:
		sm.feedback_updated.emit("【Stage 2 神殿供奉锁定】宝石已诞生！请在神殿中点击选择一位未净化的永恒者供奉解咒！", false)
	elif current < needed:
		var extra_hint := "（合成可同时获得 1 宝石与 ★黄金星 4）" if ctx.selected_craft_recipe == RuleEngine.RECIPE_8 else ""
		sm.feedback_updated.emit("【%s】需选定 %d 张素材手牌打入河流%s（已选 %d/%d）。%s" % [r_name, needed, extra_hint, current, needed, target_hint], false)
	else:
		sm.feedback_updated.emit("【%s】素材已就绪（%d/%d）。%s 点击下方【确认合成】打入河流并制宝。" % [r_name, current, needed, target_hint], false)

## 根据候选手牌特征自动匹配可用配方
func _detect_matching_recipe(st: GameState, cards: Array[int]) -> StringName:
	if st == null:
		return &""
	if cards.size() == 1:
		var c := st.get_card(cards[0])
		if c and (c.get_effective_number() == 1 or c.get_effective_number() == 9) and not st.is_recipe_used(RuleEngine.RECIPE_5):
			return RuleEngine.RECIPE_5
	elif cards.size() == 2:
		var c1 := st.get_card(cards[0])
		var c2 := st.get_card(cards[1])
		if c1 and c2 and c1.get_effective_number() == c2.get_effective_number() and not st.is_recipe_used(RuleEngine.RECIPE_6):
			return RuleEngine.RECIPE_6
		if not st.is_recipe_used(RuleEngine.RECIPE_1):
			return RuleEngine.RECIPE_1
	elif cards.size() == 3:
		var c1 := st.get_card(cards[0])
		var c2 := st.get_card(cards[1])
		var c3 := st.get_card(cards[2])
		if c1 and c2 and c3:
			var nums := [c1.get_effective_number(), c2.get_effective_number(), c3.get_effective_number()]
			nums.sort()
			if nums == [1, 5, 9] and not st.is_recipe_used(RuleEngine.RECIPE_8):
				return RuleEngine.RECIPE_8
			if nums[0] == nums[1] and nums[1] == nums[2] and not st.is_recipe_used(RuleEngine.RECIPE_7):
				return RuleEngine.RECIPE_7
	return &""
