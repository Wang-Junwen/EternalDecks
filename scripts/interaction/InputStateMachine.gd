# 交互状态机 (方案 A 交互闭环，驱动玩家操作、高亮计算、命令组装与反馈)
class_name InputStateMachine
extends RefCounted

enum State {
	IDLE,
	PLAY_MODE,
	CRAFT_MODE,
	GIVE_MODE
}

signal state_changed(new_state: State, context: Dictionary)
signal highlight_slots_requested(legal_slots: Array) # Array[{row: int, slot: int, is_river: bool}]
signal feedback_updated(text: String, is_warning: bool)
signal action_executed(cmd: GameCommand, result: ValidationResult)

var engine: GameEngine
var current_state: State = State.IDLE

# 交互上下文数据
var selected_hand_card_id: int = -1
var selected_craft_cards: Array[int] = []
var selected_craft_recipe: StringName = RuleEngine.RECIPE_BASIC_2
var selected_appease_curse: StringName = &""
var selected_give_target_seat: int = -1
var selected_give_extra_card: int = -1

func _init(p_engine: GameEngine = null) -> void:
	engine = p_engine

func set_engine(p_engine: GameEngine) -> void:
	engine = p_engine
	cancel_to_idle()

# 进入空闲状态
func cancel_to_idle() -> void:
	current_state = State.IDLE
	selected_hand_card_id = -1
	selected_craft_cards.clear()
	selected_appease_curse = &""
	selected_give_target_seat = -1
	selected_give_extra_card = -1
	
	highlight_slots_requested.emit([])
	state_changed.emit(current_state, {})
	
	if engine != null and engine.get_state() != null:
		var st := engine.get_state()
		var player := st.get_current_player()
		var pname := player.seat_name if player else "魔像"
		feedback_updated.emit("当前轮到【%s】行动。请点击手牌出牌，或选择右侧行动。" % pname, false)

# 玩家点击了手牌
func on_hand_card_clicked(instance_id: int) -> void:
	if engine == null or engine.get_state() == null:
		return
		
	var st := engine.get_state()
	if st.is_game_over:
		feedback_updated.emit("对局已结束，无法进行操作。", true)
		return
		
	match current_state:
		State.IDLE, State.PLAY_MODE:
			# 如果点击同一张牌，取消选择
			if selected_hand_card_id == instance_id and current_state == State.PLAY_MODE:
				cancel_to_idle()
				return
				
			selected_hand_card_id = instance_id
			current_state = State.PLAY_MODE
			_update_play_mode_highlights()
			
		State.CRAFT_MODE:
			# 在制宝模式下选择/反选材料手牌
			if selected_craft_cards.has(instance_id):
				selected_craft_cards.erase(instance_id)
			else:
				var max_needed := get_recipe_required_card_count(selected_craft_recipe)
				if selected_craft_cards.size() >= max_needed:
					selected_craft_cards.pop_front()
				selected_craft_cards.append(instance_id)
				
			state_changed.emit(current_state, {
				"selected_cards": selected_craft_cards,
				"recipe": selected_craft_recipe,
				"appease": selected_appease_curse
			})
			_update_craft_mode_feedback()
			
		State.GIVE_MODE:
			# 在传牌模式下，首选目标牌，或骷髅税的额外弃牌
			var has_skel_curse: bool = st.is_curse_active(CurseFilter.CURSE_SKELETON_GIVE_TAX)
			if selected_hand_card_id == -1 or selected_hand_card_id == instance_id:
				selected_hand_card_id = instance_id
			elif has_skel_curse:
				selected_give_extra_card = instance_id
				
			state_changed.emit(current_state, {
				"give_card_id": selected_hand_card_id,
				"target_seat": selected_give_target_seat,
				"extra_discard": selected_give_extra_card
			})
			_update_give_mode_feedback()

# 玩家点击了插槽 (场域或生命之河)
func on_slot_clicked(row: int, slot: int, is_river: bool) -> void:
	if current_state != State.PLAY_MODE or selected_hand_card_id == -1:
		return
	if engine == null:
		return
		
	var st := engine.get_state()
	var dest := PlayCardCommand.DestinationType.RIVER if is_river else PlayCardCommand.DestinationType.FIELD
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

# 玩家点击了切换到“制作宝石”模式
func start_craft_mode(recipe: StringName = RuleEngine.RECIPE_BASIC_2) -> void:
	if engine == null:
		return
	var st := engine.get_state()
	if st.is_game_over:
		return
		
	current_state = State.CRAFT_MODE
	selected_hand_card_id = -1
	selected_craft_cards.clear()
	selected_craft_recipe = recipe
	selected_appease_curse = &""
	
	highlight_slots_requested.emit([])
	state_changed.emit(current_state, {
		"selected_cards": selected_craft_cards,
		"recipe": selected_craft_recipe,
		"appease": selected_appease_curse
	})
	_update_craft_mode_feedback()

# 玩家切换配方或安抚目标
func set_craft_parameters(recipe: StringName, appease_curse: StringName = &"") -> void:
	selected_craft_recipe = recipe
	selected_appease_curse = appease_curse
	state_changed.emit(current_state, {
		"selected_cards": selected_craft_cards,
		"recipe": selected_craft_recipe,
		"appease": selected_appease_curse
	})
	_update_craft_mode_feedback()

# 提交制作宝石
func confirm_craft_jewel() -> void:
	if current_state != State.CRAFT_MODE or engine == null:
		return
	var st := engine.get_state()
	var cmd := CraftJewelCommand.new(
		st.current_seat_id,
		selected_craft_recipe,
		selected_craft_cards,
		selected_appease_curse
	)
	var res := engine.execute_command(cmd)
	action_executed.emit(cmd, res)
	if res.is_valid:
		cancel_to_idle()
	else:
		feedback_updated.emit("合成失败: %s" % res.error_message, true)

# 玩家点击了切换到“传递卡牌”模式
func start_give_mode() -> void:
	if engine == null:
		return
	var st := engine.get_state()
	if st.is_game_over:
		return
	if not st.resources.can_spend_heart(1):
		feedback_updated.emit("心心不足！传牌需要消耗 1 颗可用心心。", true)
		return
		
	current_state = State.GIVE_MODE
	selected_hand_card_id = -1
	selected_give_target_seat = -1
	selected_give_extra_card = -1
	
	highlight_slots_requested.emit([])
	state_changed.emit(current_state, {
		"give_card_id": selected_hand_card_id,
		"target_seat": selected_give_target_seat,
		"extra_discard": selected_give_extra_card
	})
	_update_give_mode_feedback()

# 玩家在传牌模式下选择了目标席位
func set_give_target_seat(seat_id: int) -> void:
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
	if engine == null:
		return
	var st := engine.get_state()
	if st.is_game_over:
		feedback_updated.emit("对局已结束，无法进行操作。", true)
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
					"is_river": false
				})
			elif cmd.destination == PlayCardCommand.DestinationType.RIVER:
				# 找到河流的放置槽位
				matching_slots.append({
					"row": -1,
					"slot": st.river_cards.size(),
					"is_river": true
				})
				
	highlight_slots_requested.emit(matching_slots)
	
	state_changed.emit(current_state, {
		"selected_card_id": selected_hand_card_id,
		"legal_slots": matching_slots
	})
	
	# 生成详细规则解释反馈
	var card_info := ""
	if card and card.definition:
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
		feedback_updated.emit("已选中手牌 %s，青色光晕槽位为合法放置位置，点击即可出牌。" % card_info, false)

func _update_craft_mode_feedback() -> void:
	if engine == null:
		return
	var st := engine.get_state()
	var needed := get_recipe_required_card_count(selected_craft_recipe)
	var current := selected_craft_cards.size()
	
	if selected_craft_recipe == RuleEngine.RECIPE_COLOR_3 or selected_craft_recipe == RuleEngine.RECIPE_4:
		var spent := st.resources.spent_hearts if (st and st.resources) else 0
		var heart_hint := ""
		if spent == 0:
			heart_hint = "（提示：当前心心均处于可用状态，合成将正常获得宝石，但不会溢出额外心心）"
		else:
			heart_hint = "（合成后将额外复原 1 颗已翻面的心心）"
			
		if current < needed:
			feedback_updated.emit("【三色共鸣配方】需 3 张不同颜色手牌打入河流%s。请在手牌中选择（已选 %d/3）。" % [heart_hint, current], false)
		else:
			feedback_updated.emit("【三色共鸣配方】已选定 3 张材料手牌%s。点击下方【确认合成】打入河流并制宝。" % heart_hint, false)
		return
	
	var recipe_names := {
		RuleEngine.RECIPE_1: "配方 1: 任意 2 张",
		RuleEngine.RECIPE_2: "配方 2: 任意 3 张",
		RuleEngine.RECIPE_3: "配方 3: 同色 3 张",
		RuleEngine.RECIPE_4: "配方 4: 异色 3 张",
		RuleEngine.RECIPE_5: "配方 5: 1 或 9 (1张)",
		RuleEngine.RECIPE_6: "配方 6: 同数 2 张",
		RuleEngine.RECIPE_7: "配方 7: 同数 3 张",
		RuleEngine.RECIPE_8: "配方 8: 1・5・9 奇迹合成"
	}
	var r_name: String = recipe_names.get(selected_craft_recipe, String(selected_craft_recipe))
	
	if current < needed:
		var extra_hint := ""
		if selected_craft_recipe == RuleEngine.RECIPE_8:
			extra_hint = "（合成可同时获得 1 宝石与 ★黄金星 4）"
		feedback_updated.emit("【%s】需选定 %d 张素材手牌打入河流%s（已选 %d/%d）。" % [r_name, needed, extra_hint, current, needed], false)
	else:
		feedback_updated.emit("【%s】素材已就绪（%d/%d），点击下方【确认合成】打入河流并制宝。" % [r_name, current, needed], false)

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
		feedback_updated.emit("【传牌模式】已选传递牌，请点击要传递的目标魔像席位（Golem A/B/C）。", false)
	elif has_skel_curse and selected_give_extra_card == -1:
		feedback_updated.emit("【传牌模式】Skeleton 骨冢重压生效：必须额外选择 1 张手牌弃入河流！", true)
	else:
		feedback_updated.emit("【传牌模式】已就绪，点击【确认传牌】将卡牌转交给目标席位。", false)
