# 交互状态机 (方案 A 交互闭环，驱动玩家操作、高亮计算、命令组装与反馈)
class_name InputStateMachine
extends RefCounted

const PlayCampRewardCommand = preload("res://scripts/core/commands/PlayCampRewardCommand.gd")
const MummyDrawStepCommand = preload("res://scripts/core/commands/MummyDrawStepCommand.gd")
const EndGhostDiscussionCommand = preload("res://scripts/core/commands/EndGhostDiscussionCommand.gd")

enum State {
	IDLE,
	PLAY_MODE,
	CRAFT_MODE,
	GIVE_MODE,
	ABILITY_TARGET_MODE
}

signal state_changed(new_state: State, context: Dictionary)
signal highlight_slots_requested(legal_slots: Array) # Array[{row: int, slot: int, is_river: bool}]
signal feedback_updated(text: String, is_warning: bool)
signal action_executed(cmd: GameCommand, result: ValidationResult)

# PRD Task #80: 两阶段供奉与传牌增强信号
signal craft_stage2_consecration_requested(recipe_id: StringName, available_eternals: Array[StringName])
signal give_target_highlight_requested(eligible_seat_ids: Array[int])
signal hand_selection_updated(selected_cards: Array[int])
# Task #76: 美杜莎等需要打开漩涡弹窗选择目标卡牌的信号
signal ability_vortex_inspect_requested(ability_id: StringName, card_id: int)

var engine: GameEngine
var current_state: State = State.IDLE
# Task #94: 表现层动画结算期间输入锁，防止连点穿透
var is_input_locked: bool = false

## 设置交互输入锁定状态（由 PresentationSyncController 在动画阻塞期间统一驱动）
func set_input_locked(locked: bool) -> void:
	is_input_locked = locked

# PRD Task #80: 两阶段宝石供奉与手牌驻留
var craft_stage: int = 1 # 1: 炼金装配阶段; 2: 强制神殿供奉锁定阶段
var is_consecration_locked: bool = false
var selected_hand_cards: Array[int] = []

# 交互上下文数据
var selected_hand_card_id: int = -1
var selected_craft_cards: Array[int] = []
var selected_craft_recipe: StringName = RuleEngine.RECIPE_BASIC_2
var selected_recipe: StringName:
	get: return selected_craft_recipe
	set(val): selected_craft_recipe = val
var selected_appease_curse: StringName = &""
var selected_craft_shrine_slot: int = -1
var selected_craft_eternal_id: StringName = &""
var selected_give_target_seat: int = -1
var selected_give_extra_card: int = -1

# Task #76: 能力卡多步目标选择上下文
var pending_ability_id: StringName = &""
var pending_ability_card_id: int = -1
var pending_ability_recipe: StringName = &""
var pending_ability_targets: Array[int] = []
var pending_ability_shrine_slot: int = -1

func _init(p_engine: GameEngine = null) -> void:
	engine = p_engine

func set_engine(p_engine: GameEngine) -> void:
	engine = p_engine
	cancel_to_idle()

# 进入空闲状态 (重置全部，出牌或供奉完成时调用)
func cancel_to_idle() -> void:
	current_state = State.IDLE
	craft_stage = 1
	is_consecration_locked = false
	selected_hand_card_id = -1
	selected_hand_cards.clear()
	selected_craft_cards.clear()
	selected_appease_curse = &""
	selected_craft_shrine_slot = -1
	selected_craft_eternal_id = &""
	selected_give_target_seat = -1
	selected_give_extra_card = -1
	pending_ability_id = &""
	pending_ability_card_id = -1
	pending_ability_recipe = &""
	pending_ability_targets.clear()
	pending_ability_shrine_slot = -1
	
	highlight_slots_requested.emit([])
	state_changed.emit(current_state, {})
	hand_selection_updated.emit([])
	
	if engine != null and engine.get_state() != null:
		var st := engine.get_state()
		if st.phase == GameState.Phase.AWAITING_REVIVAL_CHOICE:
			feedback_updated.emit("✦ 【场地填满复苏】请点击选择你要复苏的一位永恒者！", true)
			return
		elif st.phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
			feedback_updated.emit("✦ 【营地奖励】请选择放置营地奖励卡的目标行！", true)
			return
		elif st.phase == GameState.Phase.AWAITING_MUMMY_DRAW:
			var left_cnt: int = st.pending_mummy_draws_left
			var total_cnt: int = st.pending_mummy_drawn_cards.size() + left_cnt
			feedback_updated.emit("🏺【木乃伊·法老亡魂引渡】还需抽取 %d/%d 张，请点击任意有余牌的玩家/魔像牌库（可抽自身牌库）！" % [left_cnt, total_cnt], false)
			return
		elif st.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION:
			feedback_updated.emit("👻【幽灵·摄魂洞察】全员手牌公开讨论中，请讨论完毕后点击弹窗底部按钮归还手牌并结束回合！", false)
			return
		var player := st.get_current_player()
		var pname := player.seat_name if player else "魔像"
		feedback_updated.emit("当前轮到【%s】行动。请点击手牌出牌，或选择右侧行动。" % pname, false)

# PRD Task #80: 安全撤销当前行动 (ESC / 右键 / 取消按钮，保留手牌浮起选中状态)
func cancel_action() -> void:
	if is_input_locked:
		return
	if is_consecration_locked:
		feedback_updated.emit("【供奉锁定】宝石已诞生，必须选择神明供奉，不可撤销！", true)
		return
	if engine != null and engine.get_state() != null:
		var st_lock := engine.get_state()
		if st_lock.phase == GameState.Phase.AWAITING_MUMMY_DRAW:
			feedback_updated.emit("【木乃伊抽牌锁定】亡魂引渡已开启，请完成剩余 %d 次抽牌，不可撤销！" % st_lock.pending_mummy_draws_left, true)
			return
		if st_lock.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION:
			feedback_updated.emit("【幽灵讨论锁定】全员手牌已揭示，请点击弹窗底部【讨论完毕，归还手牌并结束回合】按钮，不可撤销！", true)
			return
		
	var preserved_cards: Array[int] = []
	if not selected_craft_cards.is_empty():
		preserved_cards = selected_craft_cards.duplicate()
	elif not selected_hand_cards.is_empty():
		preserved_cards = selected_hand_cards.duplicate()
	elif selected_hand_card_id != -1:
		preserved_cards = [selected_hand_card_id]
		
	current_state = State.IDLE
	craft_stage = 1
	is_consecration_locked = false
	selected_craft_cards.clear()
	selected_give_target_seat = -1
	selected_give_extra_card = -1
	pending_ability_id = &""
	pending_ability_card_id = -1
	pending_ability_recipe = &""
	pending_ability_targets.clear()
	pending_ability_shrine_slot = -1
	selected_craft_shrine_slot = -1
	selected_craft_eternal_id = &""
	selected_appease_curse = &""
	
	selected_hand_cards = preserved_cards
	selected_hand_card_id = preserved_cards[-1] if not preserved_cards.is_empty() else -1
	
	highlight_slots_requested.emit([])
	state_changed.emit(current_state, {
		"selected_cards": selected_hand_cards,
		"selected_card_id": selected_hand_card_id
	})
	hand_selection_updated.emit(selected_hand_cards)
	
	if engine != null and engine.get_state() != null:
		var st := engine.get_state()
		var player := st.get_current_player()
		var pname := player.seat_name if player else "魔像"
		feedback_updated.emit("已撤销行动。手牌保持选中，请选择出牌位置或重新选择操作。", false)

# 玩家点击了手牌
func on_hand_card_clicked(instance_id: int) -> void:
	if is_input_locked:
		return
	if engine == null or engine.get_state() == null:
		return
		
	var st := engine.get_state()
	if st.is_game_over:
		feedback_updated.emit("对局已结束，无法进行操作。", true)
		return
	if st.phase == GameState.Phase.AWAITING_MUMMY_DRAW:
		feedback_updated.emit("【木乃伊抽牌中】请先点击任意有余牌的玩家/魔像牌库完成剩余 %d 次抽牌！" % st.pending_mummy_draws_left, true)
		return
	if st.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION:
		feedback_updated.emit("【幽灵讨论中】请先在公开讨论弹窗中点击【讨论完毕，归还手牌并结束回合】！", true)
		return
		
	match current_state:
		State.IDLE, State.PLAY_MODE:
			# 支持单选与多选手牌（防冲刷与灵活出牌）
			if selected_hand_cards.has(instance_id):
				selected_hand_cards.erase(instance_id)
				if selected_hand_card_id == instance_id:
					selected_hand_card_id = selected_hand_cards[-1] if not selected_hand_cards.is_empty() else -1
			else:
				# 最多允许选中 3 张手牌素材
				if selected_hand_cards.size() >= 3:
					selected_hand_cards.pop_front()
				selected_hand_cards.append(instance_id)
				selected_hand_card_id = instance_id
				
			if selected_hand_cards.is_empty():
				cancel_to_idle()
				return
				
			current_state = State.PLAY_MODE
			hand_selection_updated.emit(selected_hand_cards)
			_update_play_mode_highlights()
			
		State.CRAFT_MODE:
			# 阶段二神殿锁定期间：阻断手牌点击输入！
			if is_consecration_locked or craft_stage == 2:
				feedback_updated.emit("【供奉锁定】请在神殿中点击选择一位未净化的永恒者进行供奉！", true)
				return
				
			# 阶段一：在制宝模式下选择/反选材料手牌
			if selected_craft_cards.has(instance_id):
				selected_craft_cards.erase(instance_id)
				if selected_hand_cards.has(instance_id):
					selected_hand_cards.erase(instance_id)
			else:
				var max_needed := get_recipe_required_card_count(selected_craft_recipe)
				if selected_craft_cards.size() >= max_needed:
					var removed = selected_craft_cards.pop_front()
					selected_hand_cards.erase(removed)
				selected_craft_cards.append(instance_id)
				if not selected_hand_cards.has(instance_id):
					selected_hand_cards.append(instance_id)
					
			selected_hand_card_id = selected_craft_cards[-1] if not selected_craft_cards.is_empty() else -1
			hand_selection_updated.emit(selected_craft_cards)
			
			state_changed.emit(current_state, {
				"selected_cards": selected_craft_cards,
				"recipe": selected_craft_recipe,
				"appease": selected_appease_curse,
				"target_slot": selected_craft_shrine_slot,
				"target_eternal": selected_craft_eternal_id,
				"craft_stage": craft_stage,
				"is_locked": is_consecration_locked
			})
			_update_craft_mode_feedback()
			
		State.GIVE_MODE:
			# 在传牌模式下，首选目标牌，或骷髅税的额外弃牌
			var has_skel_curse: bool = st.is_curse_active(CurseFilter.CURSE_SKELETON_GIVE_TAX)
			if selected_hand_card_id == -1 or selected_hand_card_id == instance_id:
				selected_hand_card_id = instance_id
				selected_hand_cards = [selected_hand_card_id]
			elif has_skel_curse:
				selected_give_extra_card = instance_id
			else:
				# 切换选中的待传卡牌
				selected_hand_card_id = instance_id
				selected_hand_cards = [selected_hand_card_id]
				
			hand_selection_updated.emit(selected_hand_cards)
			state_changed.emit(current_state, {
				"give_card_id": selected_hand_card_id,
				"target_seat": selected_give_target_seat,
				"extra_discard": selected_give_extra_card
			})
			_update_give_mode_feedback()
			_emit_give_target_highlights()

# 玩家点击了插槽 (场域或生命之河)
func on_slot_clicked(row: int, slot: int, is_river: bool) -> void:
	if is_input_locked:
		return
	if engine != null and engine.get_state() != null:
		var st_check := engine.get_state()
		if st_check.phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
			if row >= 0 and row < FieldState.ROWS_COUNT:
				var camp_cmd := PlayCampRewardCommand.new(st_check.pending_camp_reward_seat, row)
				var camp_res := engine.execute_command(camp_cmd)
				action_executed.emit(camp_cmd, camp_res)
				if camp_res.is_valid:
					cancel_to_idle()
				else:
					var err_msg: String = camp_res.error_message
					if camp_res.hint_message != "":
						err_msg += " (" + camp_res.hint_message + ")"
					feedback_updated.emit("放置营地奖励卡失败: " + err_msg, true)
				return

	# Task #76: 克拉肯能力卡在 ABILITY_TARGET_MODE 下点击生命之河卡牌进行选择
	if current_state == State.ABILITY_TARGET_MODE and pending_ability_id == &"ABILITY_KRAKEN" and is_river:
		_handle_kraken_river_slot_click(slot)
		return

	if current_state != State.PLAY_MODE or selected_hand_card_id == -1:
		return
	if engine == null:
		return
		
	var st := engine.get_state()
	var dest: PlayCardCommand.DestinationType
	if row == -2:
		dest = PlayCardCommand.DestinationType.STAGE_ZONE
	elif is_river:
		dest = PlayCardCommand.DestinationType.RIVER
	else:
		dest = PlayCardCommand.DestinationType.FIELD

	var cmd := PlayCardCommand.new(st.current_seat_id, selected_hand_card_id, dest, row, slot)
	var res := engine.execute_command(cmd)
	action_executed.emit(cmd, res)
	
	if res.is_valid:
		cancel_to_idle()
	else:
		var err_msg: String = res.error_message
		if res.hint_message != "":
			err_msg += " (" + res.hint_message + ")"
		feedback_updated.emit("出牌失败: " + err_msg, true)

# 玩家将卡牌打入关卡板块区 (STAGE_ZONE，集结 A 组专属能力牌)
func play_card_to_stage_zone(card_id: int = -1) -> void:
	if is_input_locked:
		return
	if engine == null or engine.get_state() == null:
		return
	var target_card_id := card_id if card_id != -1 else selected_hand_card_id
	if target_card_id == -1:
		feedback_updated.emit("请先选中手牌中的专属能力卡！", true)
		return

	var st := engine.get_state()
	var cmd := PlayCardCommand.new(st.current_seat_id, target_card_id, PlayCardCommand.DestinationType.STAGE_ZONE)
	var res := engine.execute_command(cmd)
	action_executed.emit(cmd, res)

	if res.is_valid:
		cancel_to_idle()
	else:
		var err_msg: String = res.error_message
		if res.hint_message != "":
			err_msg += " (" + res.hint_message + ")"
		feedback_updated.emit("打入关卡区失败: " + err_msg, true)

# 玩家将能力卡打入弃牌区 (VORTEX / 漩涡) —— 按能力卡类型引导多步选目标或即刻执行 (Task #76)
func play_card_to_vortex(card_id: int = -1) -> void:
	if is_input_locked:
		return
	if engine == null or engine.get_state() == null:
		return
	var target_card_id := card_id if card_id != -1 else selected_hand_card_id
	if target_card_id == -1:
		feedback_updated.emit("请先选中手牌中的专属能力卡！", true)
		return

	var st := engine.get_state()
	var c_inst := st.get_card(target_card_id)
	var ab_id: StringName = c_inst.definition.ability_id if (c_inst and c_inst.definition) else &""

	# 1. 女巫专属能力卡：进入“选配方 + 选神殿永恒者”交互模式
	if ab_id == &"ABILITY_WITCH":
		if st.resources.jewel_count <= 0:
			feedback_updated.emit("女巫能力卡不可用：宝石工坊储备宝石不足！", true)
			return
		if not st.has_unpurified_eternal():
			feedback_updated.emit("女巫能力卡不可用：神殿中没有需要解咒的永恒者！", true)
			return
		var has_avail_recipe := false
		for r in [RuleEngine.RECIPE_1, RuleEngine.RECIPE_2, RuleEngine.RECIPE_3, RuleEngine.RECIPE_4, RuleEngine.RECIPE_5, RuleEngine.RECIPE_6, RuleEngine.RECIPE_7]:
			if not st.is_recipe_used(r):
				has_avail_recipe = true
				break
		if not has_avail_recipe:
			feedback_updated.emit("女巫能力卡不可用：配方 1~7 已全部消耗（女巫不能使用配方 8）！", true)
			return

		current_state = State.ABILITY_TARGET_MODE
		pending_ability_id = &"ABILITY_WITCH"
		pending_ability_card_id = target_card_id
		pending_ability_recipe = &""
		pending_ability_shrine_slot = -1
		highlight_slots_requested.emit([])
		state_changed.emit(current_state, {"ability_id": &"ABILITY_WITCH", "step": "SELECT_RECIPE"})
		feedback_updated.emit("【女巫炼金秘药】请先在左侧宝石工坊点击选择 1 个未用配方（配方 1~7）！", false)
		return

	# 2. 克拉肯专属能力卡：进入“从生命之河点击选择至多 2 张牌”交互模式
	if ab_id == &"ABILITY_KRAKEN":
		if st.river_cards.is_empty():
			feedback_updated.emit("克拉肯能力卡不可用：生命之河当前没有卡牌！", true)
			return
		var max_take := mini(2, st.river_cards.size())
		current_state = State.ABILITY_TARGET_MODE
		pending_ability_id = &"ABILITY_KRAKEN"
		pending_ability_card_id = target_card_id
		pending_ability_targets.clear()
		_emit_kraken_river_highlights(st)
		state_changed.emit(current_state, {"ability_id": &"ABILITY_KRAKEN", "max_take": max_take, "selected": []})
		feedback_updated.emit("【克拉肯深渊捞取】请点击生命之河中的卡牌进行选择（需选 %d 张，已选 0/%d）" % [max_take, max_take], false)
		return

	# 3. 美杜莎专属能力卡：打开弃牌区漩涡视窗让玩家挑选 1 张稀有 R 牌
	if ab_id == &"ABILITY_MEDUSA":
		var has_rare := false
		for cid in st.vortex_cards:
			var vc := st.get_card(cid)
			if vc and vc.is_rare_wild():
				has_rare = true
				break
		if not has_rare:
			feedback_updated.emit("美杜莎能力卡不可用：弃牌区（漩涡）中没有稀有神鹿 R 牌！", true)
			return
		current_state = State.ABILITY_TARGET_MODE
		pending_ability_id = &"ABILITY_MEDUSA"
		pending_ability_card_id = target_card_id
		highlight_slots_requested.emit([])
		state_changed.emit(current_state, {"ability_id": &"ABILITY_MEDUSA"})
		ability_vortex_inspect_requested.emit(&"ABILITY_MEDUSA", target_card_id)
		feedback_updated.emit("【美杜莎石化之眸】请在弃牌区视窗中点选 1 张要放回河流的稀有 R 牌！", false)
		return

	# 4. 其余即时生效能力卡（如骷髅回心、幽灵、木乃伊、A 组非阶段A等）直接打入漩涡执行
	var cmd := PlayCardCommand.new(st.current_seat_id, target_card_id, PlayCardCommand.DestinationType.VORTEX)
	var res := engine.execute_command(cmd)
	action_executed.emit(cmd, res)

	if res.is_valid:
		cancel_to_idle()
	else:
		var err_msg: String = res.error_message
		if res.hint_message != "":
			err_msg += " (" + res.hint_message + ")"
		feedback_updated.emit("打入弃牌区失败: " + err_msg, true)

func _emit_kraken_river_highlights(st: GameState) -> void:
	var slots: Array[Dictionary] = []
	for i in range(mini(st.river_cards.size(), 5)):
		var cid := st.river_cards[i]
		if not pending_ability_targets.has(cid):
			slots.append({"row": -1, "slot": i, "is_river": true, "is_stage_zone": false})
	highlight_slots_requested.emit(slots)

func _handle_kraken_river_slot_click(slot_idx: int) -> void:
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	if slot_idx < 0 or slot_idx >= st.river_cards.size():
		return
	var chosen_cid := st.river_cards[slot_idx]
	if pending_ability_targets.has(chosen_cid):
		return
	pending_ability_targets.append(chosen_cid)
	var max_take := mini(2, st.river_cards.size())
	if pending_ability_targets.size() >= max_take:
		var cmd := PlayCardCommand.new(st.current_seat_id, pending_ability_card_id, PlayCardCommand.DestinationType.VORTEX)
		cmd.ability_target_cards = pending_ability_targets.duplicate()
		var res := engine.execute_command(cmd)
		action_executed.emit(cmd, res)
		if res.is_valid:
			cancel_to_idle()
		else:
			feedback_updated.emit("克拉肯捞取失败: " + res.error_message, true)
			cancel_to_idle()
	else:
		_emit_kraken_river_highlights(st)
		state_changed.emit(current_state, {"ability_id": &"ABILITY_KRAKEN", "max_take": max_take, "selected": pending_ability_targets})
		feedback_updated.emit("【克拉肯深渊捞取】已选 %d/%d 张，请继续点击生命之河中的下一张牌！" % [pending_ability_targets.size(), max_take], false)

func select_witch_recipe(recipe_id: StringName) -> void:
	if is_input_locked:
		return
	if current_state != State.ABILITY_TARGET_MODE or pending_ability_id != &"ABILITY_WITCH":
		return
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	if recipe_id == RuleEngine.RECIPE_8:
		feedback_updated.emit("女巫能力不可使用配方 8（奇迹星配方）！请选择配方 1~7。", true)
		return
	if st.is_recipe_used(recipe_id):
		feedback_updated.emit("该配方本局已消耗，请选择其他可用配方（1~7）！", true)
		return
	pending_ability_recipe = recipe_id
	state_changed.emit(current_state, {
		"ability_id": &"ABILITY_WITCH",
		"step": "SELECT_ETERNAL",
		"recipe": recipe_id,
		"craft_stage": 2
	})
	feedback_updated.emit("【女巫炼金】已选定配方！请点击顶部神殿选择 1 位被诅咒的永恒者完成免费解咒！", false)

func select_witch_target_eternal(slot_index: int, eternal_id: StringName) -> void:
	if is_input_locked:
		return
	if current_state != State.ABILITY_TARGET_MODE or pending_ability_id != &"ABILITY_WITCH":
		return
	if pending_ability_recipe == &"":
		feedback_updated.emit("请先在左侧宝石工坊选择 1 个配方（1~7），再选择要供奉的永恒者！", true)
		return
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	var cmd := PlayCardCommand.new(st.current_seat_id, pending_ability_card_id, PlayCardCommand.DestinationType.VORTEX)
	cmd.ability_recipe_id = pending_ability_recipe
	cmd.ability_target_shrine_slot = slot_index
	cmd.ability_target_eternal_id = eternal_id
	var res := engine.execute_command(cmd)
	action_executed.emit(cmd, res)
	if res.is_valid:
		cancel_to_idle()
	else:
		feedback_updated.emit("女巫炼金解咒失败: " + res.error_message, true)

func select_medusa_vortex_card(vortex_card_id: int) -> void:
	if is_input_locked:
		return
	if current_state != State.ABILITY_TARGET_MODE or pending_ability_id != &"ABILITY_MEDUSA":
		return
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	var cmd := PlayCardCommand.new(st.current_seat_id, pending_ability_card_id, PlayCardCommand.DestinationType.VORTEX)
	cmd.ability_target_cards = [vortex_card_id]
	var res := engine.execute_command(cmd)
	action_executed.emit(cmd, res)
	if res.is_valid:
		cancel_to_idle()
	else:
		feedback_updated.emit("美杜莎回收稀有牌失败: " + res.error_message, true)
		cancel_to_idle()

# PRD #95: 木乃伊逐张选库抽牌提交入口 (C-4 木乃伊)
func submit_mummy_draw_seat(target_seat_id: int) -> void:
	if is_input_locked:
		return
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	if st.phase != GameState.Phase.AWAITING_MUMMY_DRAW:
		return
	var target_player: PlayerState = st.get_player(target_seat_id)
	if target_player == null or target_player.draw_pile.is_empty():
		feedback_updated.emit("【木乃伊抽牌】该席位牌库已空，请选择其他有余牌的玩家/魔像牌库！", true)
		return

	var cmd := MummyDrawStepCommand.new(st.pending_mummy_seat, target_seat_id)
	var res := engine.execute_command(cmd)
	action_executed.emit(cmd, res)
	if res.is_valid:
		if engine.get_state().phase == GameState.Phase.NORMAL:
			cancel_to_idle()
	else:
		feedback_updated.emit("木乃伊抽牌失败: %s" % res.error_message, true)

# PRD #95: 多人模式幽灵结束公开讨论提交入口 (B-1 幽灵)
func confirm_end_ghost_discussion() -> void:
	if is_input_locked:
		return
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	if st.phase != GameState.Phase.AWAITING_GHOST_DISCUSSION:
		return

	var cmd := EndGhostDiscussionCommand.new(st.pending_ghost_seat)
	var res := engine.execute_command(cmd)
	action_executed.emit(cmd, res)
	if res.is_valid:
		cancel_to_idle()
	else:
		feedback_updated.emit("结束幽灵讨论失败: %s" % res.error_message, true)

# 玩家点击了切换到“制作宝石”模式 (PRD Task #80: 两阶段装配向导与手牌防冲刷)
# recipe == &"" 表示未显式指定配方（允许自动匹配可用配方）；显式传入任意非空配方 ID 时严格保留该配方
func start_craft_mode(recipe: StringName = &"") -> void:
	if is_input_locked:
		return
	if engine == null:
		return
	var st := engine.get_state()
	if st == null or st.is_game_over:
		return
	if is_consecration_locked:
		return
	if st.phase == GameState.Phase.AWAITING_MUMMY_DRAW or st.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION:
		feedback_updated.emit("当前能力卡结算尚未完成，无法切换至制作宝石模式！", true)
		return

	current_state = State.CRAFT_MODE
	craft_stage = 1
	is_consecration_locked = false
	selected_craft_recipe = recipe
	selected_appease_curse = &""
	selected_craft_shrine_slot = -1
	selected_craft_eternal_id = &""

	# PRD Task #80: 智能手牌吸附与防冲刷 (保留已选手牌作为素材候选)
	var candidates: Array[int] = []
	if not selected_craft_cards.is_empty():
		candidates = selected_craft_cards.duplicate()
	elif not selected_hand_cards.is_empty():
		candidates = selected_hand_cards.duplicate()
	elif selected_hand_card_id != -1:
		candidates = [selected_hand_card_id]

	# 智能配方匹配：仅当未指定配方 (&"") 时，检测已选手牌是否契合可用配方；无匹配则回退首个可用配方
	if recipe == &"":
		var matched_recipe := _detect_matching_recipe(candidates) if not candidates.is_empty() else &""
		if matched_recipe != &"":
			selected_craft_recipe = matched_recipe
		else:
			var available_recipes := st.get_available_recipes()
			selected_craft_recipe = available_recipes[0] if not available_recipes.is_empty() else RuleEngine.RECIPE_BASIC_2

	var needed := get_recipe_required_card_count(selected_craft_recipe)
	selected_craft_cards.clear()
	for cid in candidates:
		if selected_craft_cards.size() < needed and not selected_craft_cards.has(cid):
			selected_craft_cards.append(cid)
			
	selected_hand_cards = selected_craft_cards.duplicate()
	selected_hand_card_id = selected_craft_cards[-1] if not selected_craft_cards.is_empty() else -1

	# 若神殿中恰好仅有 1 位神明，UI 界面自动预选该神座，方便玩家操作
	if st and st.revival_shrine.size() == 1:
		selected_craft_shrine_slot = 0
		selected_craft_eternal_id = st.revival_shrine[0]
		selected_appease_curse = selected_craft_eternal_id
	
	highlight_slots_requested.emit([])
	hand_selection_updated.emit(selected_craft_cards)
	state_changed.emit(current_state, {
		"selected_cards": selected_craft_cards,
		"recipe": selected_craft_recipe,
		"appease": selected_appease_curse,
		"target_slot": selected_craft_shrine_slot,
		"target_eternal": selected_craft_eternal_id,
		"craft_stage": craft_stage,
		"is_locked": is_consecration_locked
	})
	_update_craft_mode_feedback()

# 玩家在制宝模式下显式选择/点击供奉解咒目标神座 (支持 Stage 1 与 Stage 2 闭环)
func select_craft_target_eternal(slot_index: int, eternal_id: StringName) -> void:
	if is_input_locked:
		return
	selected_craft_shrine_slot = slot_index
	selected_craft_eternal_id = eternal_id
	selected_appease_curse = eternal_id
	
	state_changed.emit(current_state, {
		"selected_cards": selected_craft_cards,
		"recipe": selected_craft_recipe,
		"target_slot": selected_craft_shrine_slot,
		"target_eternal": selected_craft_eternal_id,
		"appease": selected_appease_curse,
		"craft_stage": craft_stage,
		"is_locked": is_consecration_locked
	})
	_update_craft_mode_feedback()
	
	# PRD Task #80: 若已在 Stage 2 锁定态，玩家点击神明即完成供奉解咒！
	if is_consecration_locked or craft_stage == 2:
		confirm_craft_jewel()

# 玩家切换配方或安抚目标
func set_craft_parameters(recipe: StringName, appease_curse: StringName = &"") -> void:
	if is_input_locked:
		return
	if is_consecration_locked:
		return
	selected_craft_recipe = recipe
	selected_appease_curse = appease_curse
	
	# 根据新配方调整素材容量
	var needed := get_recipe_required_card_count(selected_craft_recipe)
	while selected_craft_cards.size() > needed:
		var removed = selected_craft_cards.pop_back()
		selected_hand_cards.erase(removed)
		
	state_changed.emit(current_state, {
		"selected_cards": selected_craft_cards,
		"recipe": selected_craft_recipe,
		"target_slot": selected_craft_shrine_slot,
		"target_eternal": selected_craft_eternal_id,
		"appease": selected_appease_curse,
		"craft_stage": craft_stage,
		"is_locked": is_consecration_locked
	})
	_update_craft_mode_feedback()

# 统一提交当前激活状态对应的行动 (BUG-031)
func confirm_action() -> void:
	if is_input_locked:
		return
	match current_state:
		State.CRAFT_MODE:
			confirm_craft_jewel()
		State.GIVE_MODE:
			confirm_give_card()
		_:
			pass

# 提交制作宝石 (PRD Task #80: 两阶段神殿供奉向导)
func confirm_craft_jewel() -> void:
	if is_input_locked:
		return
	if current_state != State.CRAFT_MODE or engine == null:
		return
	var st := engine.get_state()
	if st == null:
		return
		
	var needed := get_recipe_required_card_count(selected_craft_recipe)
	if selected_craft_cards.size() < needed:
		feedback_updated.emit("素材不足: 当前配方需要选定 %d 张素材手牌（当前仅选 %d 张）。" % [needed, selected_craft_cards.size()], true)
		return
		
	if not st.has_unpurified_eternal():
		feedback_updated.emit("合成失败: 神殿中没有需要供奉解除诅咒的永恒者！", true)
		return
		
	# 检查供奉目标：若尚未指定解咒神明，推进进入 Stage 2 强制神殿供奉锁定
	var has_target := (selected_craft_shrine_slot >= 0 or selected_craft_eternal_id != &"")
	if not has_target and st.revival_shrine.size() == 1:
		selected_craft_shrine_slot = 0
		selected_craft_eternal_id = st.revival_shrine[0]
		selected_appease_curse = selected_craft_eternal_id
		has_target = true
		
	if not has_target:
		# PRD Task #80: 进入阶段二：强制神殿供奉锁定 (不可逆)
		craft_stage = 2
		is_consecration_locked = true
		
		# 收集所有未净化的永恒者
		var available_eternals: Array[StringName] = []
		for et_id in st.revival_shrine:
			var et: EternalState = st.get_eternal(et_id)
			if et and et.status != EternalState.Status.PURIFIED:
				available_eternals.append(et_id)
				
		craft_stage2_consecration_requested.emit(selected_craft_recipe, available_eternals)
		state_changed.emit(current_state, {
			"selected_cards": selected_craft_cards,
			"recipe": selected_craft_recipe,
			"craft_stage": craft_stage,
			"is_locked": true,
			"available_eternals": available_eternals
		})
		feedback_updated.emit("【供奉宝石】请先在顶部神殿中点击选择要解除诅咒的永恒者！", false)
		return
		
	# 已指定解咒神明，正式提交执行核心命令
	var target_param: Variant = -1
	if selected_craft_shrine_slot >= 0:
		target_param = selected_craft_shrine_slot
	elif selected_craft_eternal_id != &"":
		target_param = selected_craft_eternal_id
	else:
		target_param = 0
		
	var cmd := CraftJewelCommand.new(
		st.current_seat_id,
		selected_craft_recipe,
		selected_craft_cards,
		target_param
	)
	var res := engine.execute_command(cmd)
	action_executed.emit(cmd, res)
	if res.is_valid:
		cancel_to_idle()
	else:
		feedback_updated.emit("合成失败: %s" % res.error_message, true)

# 玩家点击了切换到“传递卡牌”模式 (PRD Task #80: 手牌防冲刷与顺滑流转)
func start_give_mode() -> void:
	if is_input_locked:
		return
	if engine == null:
		return
	var st := engine.get_state()
	if st.is_game_over:
		return
	if st.phase == GameState.Phase.AWAITING_MUMMY_DRAW or st.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION:
		feedback_updated.emit("当前能力卡结算尚未完成，无法切换至传牌模式！", true)
		return
	if not st.resources.can_spend_heart(1):
		feedback_updated.emit("心心不足！传牌需要消耗 1 颗可用心心。", true)
		return
		
	current_state = State.GIVE_MODE
	selected_give_target_seat = -1
	selected_give_extra_card = -1
	pending_ability_id = &""
	pending_ability_card_id = -1
	pending_ability_recipe = &""
	pending_ability_targets.clear()
	pending_ability_shrine_slot = -1
	
	# PRD Task #80: 智能手牌吸附与防冲刷
	var candidates: Array[int] = []
	if not selected_hand_cards.is_empty():
		candidates = selected_hand_cards.duplicate()
	elif selected_hand_card_id != -1:
		candidates = [selected_hand_card_id]
		
	if candidates.size() == 1:
		selected_hand_card_id = candidates[0]
		selected_hand_cards = [selected_hand_card_id]
	elif candidates.size() > 1:
		# 若选了多张，优雅降级保留最后选中的那 1 张，其余手牌平滑落回
		selected_hand_card_id = candidates[-1]
		selected_hand_cards = [selected_hand_card_id]
		feedback_updated.emit("已为您选定待传递手牌，请指定接收队友席位。", false)
	else:
		selected_hand_card_id = -1
		selected_hand_cards = []
		
	highlight_slots_requested.emit([])
	hand_selection_updated.emit(selected_hand_cards)
	state_changed.emit(current_state, {
		"give_card_id": selected_hand_card_id,
		"target_seat": selected_give_target_seat,
		"extra_discard": selected_give_extra_card
	})
	_update_give_mode_feedback()
	_emit_give_target_highlights()

# 玩家在传牌模式下选择了目标席位
func set_give_target_seat(seat_id: int) -> void:
	if is_input_locked:
		return
	if current_state != State.GIVE_MODE or engine == null:
		return
	var st := engine.get_state()
	if seat_id == st.current_seat_id:
		feedback_updated.emit("不能向自身传递卡牌，请选择其他魔像席位。", true)
		return
	selected_give_target_seat = seat_id
	state_changed.emit(current_state, {
		"give_card_id": selected_hand_card_id,
		"target_seat": selected_give_target_seat,
		"extra_discard": selected_give_extra_card
	})
	_update_give_mode_feedback()

# 提交传递卡牌
func confirm_give_card() -> void:
	if is_input_locked:
		return
	if current_state != State.GIVE_MODE or engine == null:
		return
	var st := engine.get_state()
	var cmd := GiveCardCommand.new(
		st.current_seat_id,
		selected_give_target_seat,
		selected_hand_card_id
	)
	var res := engine.execute_command(cmd)
	action_executed.emit(cmd, res)
	if res.is_valid:
		cancel_to_idle()
	else:
		feedback_updated.emit("传牌失败: %s" % res.error_message, true)

# 直接安抚诅咒 (消耗 1 宝石)
func request_appease_curse(curse_or_et_id: StringName) -> void:
	if is_input_locked:
		return
	if engine == null:
		return
	var st := engine.get_state()
	if st.is_game_over:
		feedback_updated.emit("对局已结束，无法进行操作。", true)
		return
	if st.phase == GameState.Phase.AWAITING_MUMMY_DRAW:
		feedback_updated.emit("【木乃伊抽牌中】请先点击任意有余牌的玩家/魔像牌库完成剩余 %d 次抽牌！" % st.pending_mummy_draws_left, true)
		return
	if st.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION:
		feedback_updated.emit("【幽灵讨论中】请先在公开讨论弹窗中点击【讨论完毕，归还手牌并结束回合】！", true)
		return
	if st.resources.jewel_count <= 0:
		feedback_updated.emit("当前没有可用宝石进行供奉！", true)
		return
		
	var ok: bool = engine.appease_curse(curse_or_et_id)
	if ok:
		feedback_updated.emit("已供奉 1 宝石，成功净化安抚目标永恒者！", false)
		cancel_to_idle()
	else:
		feedback_updated.emit("目标诅咒未处于激活状态或供奉失败。", true)

# --- 内部辅助与高亮计算 ---

func _emit_give_target_highlights() -> void:
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	var cur_seat := st.current_seat_id
	var eligibles: Array[int] = []
	for p in st.players:
		if p.seat_id != cur_seat:
			eligibles.append(p.seat_id)
	give_target_highlight_requested.emit(eligibles)

func _detect_matching_recipe(cards: Array[int]) -> StringName:
	if engine == null or engine.get_state() == null:
		return &""
	var st := engine.get_state()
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

func _update_play_mode_highlights() -> void:
	if engine == null or selected_hand_card_id == -1:
		highlight_slots_requested.emit([])
		return
		
	var st := engine.get_state()
	var legals := engine.get_legal_actions()
	var matching_slots: Array[Dictionary] = []
	var card: CardInstance = st.get_card(selected_hand_card_id)
	
	for cmd in legals:
		if cmd is PlayCardCommand and cmd.card_instance_id == selected_hand_card_id:
			if cmd.destination == PlayCardCommand.DestinationType.FIELD:
				matching_slots.append({
					"row": cmd.field_row,
					"slot": cmd.field_slot,
					"is_river": false,
					"is_stage_zone": false
				})
			elif cmd.destination == PlayCardCommand.DestinationType.RIVER:
				# 找到河流的放置槽位 (前 5 格 Slot 0~4 为普通河流槽，Slot 5 为 R 牌奖励专用展台)
				matching_slots.append({
					"row": -1,
					"slot": mini(st.river_cards.size(), 4),
					"is_river": true,
					"is_stage_zone": false
				})
			elif cmd.destination == PlayCardCommand.DestinationType.STAGE_ZONE:
				# 关卡板块区 (STAGE_ZONE) 槽位
				matching_slots.append({
					"row": -2,
					"slot": st.stage_a_abilities_played.size(),
					"is_river": false,
					"is_stage_zone": true
				})
			elif cmd.destination == PlayCardCommand.DestinationType.VORTEX:
				# 弃牌区 / 漩涡 (VORTEX) 槽位
				matching_slots.append({
					"row": -3,
					"slot": 0,
					"is_river": false,
					"is_stage_zone": false,
					"is_vortex": true
				})
				
	highlight_slots_requested.emit(matching_slots)
	
	state_changed.emit(current_state, {
		"selected_card_id": selected_hand_card_id,
		"selected_cards": selected_hand_cards,
		"legal_slots": matching_slots
	})
	
	# 生成详细规则解释反馈
	var card_info := ""
	if card and card.definition:
		if card.definition.card_type == CardDefinition.CardType.ABILITY or card.definition.card_type == CardDefinition.CardType.ETERNAL_SKILL:
			card_info = "【%s】" % card.definition.description
		else:
			var cname := ThemeStyles.get_suit_name_cn(card.definition.primary_color)
			var csym := ThemeStyles.get_suit_symbol(card.definition.primary_color)
			card_info = "【%s%s 数值 %d】" % [cname, csym, card.get_effective_number()]
		
	if matching_slots.is_empty():
		# 分析为何不可出牌
		var reason := "该卡牌当前无法打入任何场域槽位"
		var active_curses := st.get_active_curses()
		if active_curses.has(CurseFilter.CURSE_PHOENIX_EVEN) and card and card.get_effective_number() % 2 == 0:
			reason = "Phoenix 灰烬禁制生效中：禁止放置偶数数值卡牌！"
		elif active_curses.has(CurseFilter.CURSE_MEDUSA_GREEN) and card and card.has_color(CardDefinition.CardColor.GREEN):
			reason = "Medusa 石化凝视生效中：禁止放置绿色卡牌！"
		feedback_updated.emit("%s %s (可打入河流弃置)" % [card_info, reason], true)
	else:
		var has_stage_zone := false
		var has_vortex := false
		for ms in matching_slots:
			if ms.get("is_stage_zone", false):
				has_stage_zone = true
			if ms.get("is_vortex", false):
				has_vortex = true
		var ab_id: StringName = card.definition.ability_id if (card and card.definition) else &""
		if has_stage_zone:
			var et_short := get_ability_short_name(ab_id)
			var collected_cnt: int = st.stage_a_abilities_played.size()
			feedback_updated.emit(
				"已选中 A 组能力卡【%s】，点击或拖拽至右侧金色【★ 能力牌收集】槽位（当前进度 %d/3，集齐 3 张获星 6）！" % [et_short, collected_cnt],
				false
			)
		elif has_vortex:
			if ab_id == &"ABILITY_SKELETON":
				if st.resources.spent_hearts > 0:
					feedback_updated.emit(
						"已选中能力卡【亡者复苏之骨】，点击右侧紫色弃牌区可立即恢复 1 颗已消耗的心心（当前可用 %d/%d）。" % [st.resources.available_hearts, st.resources.max_hearts],
						false
					)
				else:
					feedback_updated.emit(
						"【满心提示】当前心心已满（%d/%d），将【亡者复苏之骨】打入弃牌区将无法额外回复（仍可空放消耗回合，或打入河流占位）。" % [st.resources.available_hearts, st.resources.max_hearts],
						true
					)
			elif ab_id == &"ABILITY_GHOST":
				if st.game_mode == GameState.GameMode.SOLO_GOLEMS:
					feedback_updated.emit(
						"已选中能力卡【摄魂洞察】（单人模式）：打入弃牌区，所有魔像将从各自牌库免费抽取 1 张牌！",
						false
					)
				else:
					feedback_updated.emit(
						"已选中能力卡【摄魂洞察】：打入弃牌区后将公开展示全员手牌，供大家自由讨论至本回合结束！",
						false
					)
			elif ab_id == &"ABILITY_MUMMY":
				var total_decks: int = 0
				for p in st.players:
					total_decks += p.draw_pile.size()
				if total_decks > 0:
					feedback_updated.emit(
						"已选中能力卡【法老亡魂引渡】，打入右侧紫色弃牌区后，可逐张选择从任意玩家牌库抽取共 %d 张牌（抽 1 看 1 再选下 1 张）。" % mini(3, total_decks),
						false
					)
				else:
					feedback_updated.emit(
						"【注意】当前所有玩家牌库均已耗尽，打入弃牌区将无法抽到任何卡牌（可作为空过打出或打入河流）。",
						true
					)
			else:
				feedback_updated.emit("已选中能力卡 %s，点击右侧紫色【弃牌区 / 生效槽】即可触发能力！" % card_info, false)
		else:
			feedback_updated.emit("已选中手牌 %s，青色光晕槽位为合法放置位置，点击即可出牌。" % card_info, false)

# 获取能力卡对应永恒者中文简称（用于 A 组引导与 StageAbilitySlot 名牌展示）
static func get_ability_short_name(ability_id: StringName) -> String:
	match ability_id:
		&"ABILITY_PHOENIX":
			return "凤凰"
		&"ABILITY_MERMAID":
			return "美人鱼"
		&"ABILITY_KING":
			return "国王"
		&"ABILITY_FAIRY":
			return "妖精"
		&"ABILITY_GHOST":
			return "幽灵"
		&"ABILITY_SKELETON":
			return "骷髅"
		&"ABILITY_MUMMY":
			return "木乃伊"
		&"ABILITY_WITCH":
			return "女巫"
		&"ABILITY_KRAKEN":
			return "克拉肯"
		&"ABILITY_MEDUSA":
			return "美杜莎"
		&"ABILITY_MINOTAUR":
			return "米诺陶"
		_:
			return String(ability_id)

func _update_craft_mode_feedback() -> void:
	if engine == null:
		return
	var st := engine.get_state()
	var needed := get_recipe_required_card_count(selected_craft_recipe)
	var current := selected_craft_cards.size()
	
	var recipe_names := {
		RuleEngine.RECIPE_1: "任意 2 张",
		RuleEngine.RECIPE_2: "任意 3 张",
		RuleEngine.RECIPE_3: "同色 3 张",
		RuleEngine.RECIPE_4: "异色 3 张",
		RuleEngine.RECIPE_5: "1 或 9 (1张)",
		RuleEngine.RECIPE_6: "同数 2 张",
		RuleEngine.RECIPE_7: "同数 3 张",
		RuleEngine.RECIPE_8: "1・5・9 ★"
	}
	var r_name: String = recipe_names.get(selected_craft_recipe, String(selected_craft_recipe))
	
	var target_hint := ""
	if selected_craft_shrine_slot < 0 and selected_craft_eternal_id == &"":
		target_hint = "【待指定解咒目标：请点击顶部神殿中未解咒的神明】"
	else:
		target_hint = "【已指定解咒目标: %s】" % (selected_craft_eternal_id if selected_craft_eternal_id != &"" else ("神座 %d" % selected_craft_shrine_slot))

	if craft_stage == 2 or is_consecration_locked:
		feedback_updated.emit("【Stage 2 神殿供奉锁定】宝石已诞生！请在神殿中点击选择一位未净化的永恒者供奉解咒！", false)
	elif current < needed:
		var extra_hint := ""
		if selected_craft_recipe == RuleEngine.RECIPE_8:
			extra_hint = "（合成可同时获得 1 宝石与 ★黄金星 4）"
		feedback_updated.emit("【%s】需选定 %d 张素材手牌打入河流%s（已选 %d/%d）。%s" % [r_name, needed, extra_hint, current, needed, target_hint], false)
	else:
		feedback_updated.emit("【%s】素材已就绪（%d/%d）。%s 点击下方【确认合成】打入河流并制宝。" % [r_name, current, needed, target_hint], false)

# 获取指定配方所需的卡牌数量
static func get_recipe_required_card_count(recipe_id: StringName) -> int:
	match recipe_id:
		RuleEngine.RECIPE_5:
			return 1
		RuleEngine.RECIPE_1, RuleEngine.RECIPE_6:
			return 2
		_:
			return 3

func _update_give_mode_feedback() -> void:
	if engine == null:
		return
	var st := engine.get_state()
	var has_skel_curse := st.is_curse_active(CurseFilter.CURSE_SKELETON_GIVE_TAX)
	
	if selected_hand_card_id == -1:
		feedback_updated.emit("【传牌模式】消耗 1 颗心心：请先在手牌中选择要传递的卡牌。", false)
	elif selected_give_target_seat == -1:
		feedback_updated.emit("【传牌模式】已选传递牌，请点击绿色指示箭头的目标队友席位（▼ 点击传牌给TA）。", false)
	elif has_skel_curse and selected_give_extra_card == -1:
		feedback_updated.emit("【传牌模式】Skeleton 骨冢重压生效：必须额外选择 1 张手牌弃入河流！", true)
	else:
		feedback_updated.emit("【传牌模式】已就绪，点击【确认传牌】将卡牌转交给目标席位。", false)
