# 牌桌总视图 (16:9 响应式布局，五大核心分区与交互表现总控)
class_name BoardView
extends Control

signal restart_game_requested()

# 预制体引用
const PREFAB_NUMBER_CARD := preload("res://scenes/cards/NumberCardView.tscn")
const PREFAB_ABILITY_CARD := preload("res://scenes/cards/AbilityCardView.tscn")
const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")
const PREFAB_SEAT_PANEL := preload("res://scenes/components/PlayerSeatPanel.tscn")
const PREFAB_TOKEN := preload("res://scenes/components/ResourceToken.tscn")

var engine: GameEngine
var state_machine: InputStateMachine

# 控件引用
# 顶部栏
@onready var stage_title_label: Label = $RootMargin/MainVBox/TopBar/StageTitleLabel
@onready var turn_label: Label = $RootMargin/MainVBox/TopBar/TurnLabel
@onready var star_track_box: HBoxContainer = $RootMargin/MainVBox/TopBar/StarTrack
@onready var reset_button: Button = $RootMargin/MainVBox/TopBar/ResetButton

# 左侧永恒者殿堂
@onready var eternals_container: VBoxContainer = $RootMargin/MainVBox/BodyHBox/LeftPanel/Margin/VBox/EternalsContainer

# 中央场域与河流
@onready var row_mountain_slots: HBoxContainer = $RootMargin/MainVBox/BodyHBox/CenterPanel/VBox/FieldPanel/Margin/VBox/Row0/Slots
@onready var row_cave_slots: HBoxContainer = $RootMargin/MainVBox/BodyHBox/CenterPanel/VBox/FieldPanel/Margin/VBox/Row1/Slots
@onready var row_camp_slots: HBoxContainer = $RootMargin/MainVBox/BodyHBox/CenterPanel/VBox/FieldPanel/Margin/VBox/Row2/Slots
@onready var river_slots_container: HBoxContainer = $RootMargin/MainVBox/BodyHBox/CenterPanel/VBox/RiverPanel/Margin/HBox/RiverSlots
@onready var river_count_label: Label = $RootMargin/MainVBox/BodyHBox/CenterPanel/VBox/RiverPanel/Margin/HBox/RiverBonusBox/RiverCountLabel
@onready var river_rare_preview: Label = $RootMargin/MainVBox/BodyHBox/CenterPanel/VBox/RiverPanel/Margin/HBox/RiverBonusBox/RarePreviewLabel

# 底部手牌与资源托盘
@onready var current_player_label: Label = $RootMargin/MainVBox/BottomArea/Margin/HBox/CenterHandArea/HandTitle
@onready var hand_container: HBoxContainer = $RootMargin/MainVBox/BottomArea/Margin/HBox/CenterHandArea/HandCards
@onready var left_seats_container: VBoxContainer = $RootMargin/MainVBox/BottomArea/Margin/HBox/LeftSeatsBox
@onready var right_seats_container: VBoxContainer = $RootMargin/MainVBox/BottomArea/Margin/HBox/RightSeatsBox
@onready var heart_tray: HBoxContainer = $RootMargin/MainVBox/BottomArea/Margin/HBox/LeftResources/HeartBox
@onready var jewel_tray: HBoxContainer = $RootMargin/MainVBox/BottomArea/Margin/HBox/RightResources/JewelBox
@onready var heart_count_label: Label = $RootMargin/MainVBox/BottomArea/Margin/HBox/LeftResources/HeartLabel
@onready var jewel_count_label: Label = $RootMargin/MainVBox/BottomArea/Margin/HBox/RightResources/JewelLabel

# 右侧行动与规则反馈
@onready var rule_explanation_label: Label = $RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/RulePanel/Margin/RuleLabel
@onready var btn_mode_play: Button = $RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/ActionsBox/BtnPlayMode
@onready var btn_mode_craft: Button = $RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/ActionsBox/BtnCraftMode
@onready var btn_mode_give: Button = $RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/ActionsBox/BtnGiveMode
@onready var btn_cancel_action: Button = $RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/ActionsBox/BtnCancel
@onready var craft_sub_panel: VBoxContainer = $RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/CraftSubPanel
@onready var btn_recipe_basic: Button = $RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/CraftSubPanel/BtnRecipe1
@onready var btn_recipe_color: Button = $RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/CraftSubPanel/BtnRecipe2
@onready var btn_confirm_craft: Button = $RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/CraftSubPanel/BtnConfirmCraft
@onready var give_sub_panel: VBoxContainer = $RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/GiveSubPanel
@onready var give_target_label: Label = $RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/GiveSubPanel/TargetLabel
@onready var btn_confirm_give: Button = $RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/GiveSubPanel/BtnConfirmGive

# 缓存插槽引用 (3x4) 与 河流插槽 (6)
var field_slot_nodes: Array = [] # Array[Array[CardSlot]]
var river_slot_nodes: Array[CardSlot] = []
var eternal_view_nodes: Dictionary = {} # et_id -> EternalCardView
var seat_panel_nodes: Dictionary = {} # seat_id -> PlayerSeatPanel
var hand_card_nodes: Dictionary = {} # card_id -> Control
var heart_token_nodes: Array[ResourceToken] = []
var jewel_token_nodes: Array[ResourceToken] = []
var star_token_nodes: Array[ResourceToken] = []

func _ready() -> void:
	if engine != null and field_slot_nodes.is_empty():
		_do_setup()

func setup(p_engine: GameEngine) -> void:
	engine = p_engine
	_do_setup()

func _do_setup() -> void:
	_ensure_nodes()
	_init_button_styles()
	_bind_actions()
	state_machine = InputStateMachine.new(engine)
	
	# 连接状态机信号
	state_machine.highlight_slots_requested.connect(_on_highlight_slots_requested)
	state_machine.feedback_updated.connect(_on_feedback_updated)
	state_machine.state_changed.connect(_on_state_changed)
	state_machine.action_executed.connect(_on_action_executed)
	
	# 连接核心引擎全局事件信号
	var ev := engine.get_events()
	ev.turn_started.connect(func(_seat, _turn): refresh_all())
	ev.resources_changed.connect(func(_h, _sh, _j, _s): _refresh_resources())
	ev.river_bonus_triggered.connect(_on_river_bonus_triggered)
	ev.river_cleared.connect(_on_river_cleared)
	ev.eternal_awakened.connect(func(_id, _row): _refresh_eternals())
	ev.eternal_curse_appeased.connect(func(_id): _refresh_eternals())
	
	_build_board_static_structure()
	refresh_all()
	state_machine.cancel_to_idle()

func _init_button_styles() -> void:
	ThemeStyles.apply_button_theme(reset_button)
	ThemeStyles.apply_button_theme(btn_mode_play)
	ThemeStyles.apply_button_theme(btn_mode_craft)
	ThemeStyles.apply_button_theme(btn_mode_give)
	ThemeStyles.apply_button_theme(btn_cancel_action)
	ThemeStyles.apply_button_theme(btn_recipe_basic)
	ThemeStyles.apply_button_theme(btn_recipe_color)
	ThemeStyles.apply_button_theme(btn_confirm_craft)
	ThemeStyles.apply_button_theme(btn_confirm_give)

	btn_recipe_basic.text = "基础配方: 任意 2 张"
	btn_recipe_basic.tooltip_text = "消耗手牌中任意 2 张卡牌打入河流，获得 1 颗宝石。"
	btn_recipe_color.text = "三色配方: 3张异色 (复原翻面心心)"
	btn_recipe_color.tooltip_text = "消耗手牌中 3 张不同颜色的卡牌打入河流，获得 1 颗宝石，并复原 1 颗已翻面的心心。\n（若当前心心均为可用状态，则仅获得宝石，不溢出心心）"

func _bind_actions() -> void:
	reset_button.pressed.connect(func(): restart_game_requested.emit())
	btn_mode_play.pressed.connect(func(): state_machine.cancel_to_idle())
	btn_mode_craft.pressed.connect(func(): state_machine.start_craft_mode(RuleEngine.RECIPE_BASIC_2))
	btn_mode_give.pressed.connect(func(): state_machine.start_give_mode())
	btn_cancel_action.pressed.connect(func(): state_machine.cancel_to_idle())
	
	btn_recipe_basic.pressed.connect(func(): state_machine.set_craft_parameters(RuleEngine.RECIPE_BASIC_2))
	btn_recipe_color.pressed.connect(func(): state_machine.set_craft_parameters(RuleEngine.RECIPE_COLOR_3))
	btn_confirm_craft.pressed.connect(func(): state_machine.confirm_craft_jewel())
	btn_confirm_give.pressed.connect(func(): state_machine.confirm_give_card())

# 构建静态桌面槽位与节点体系
func _build_board_static_structure() -> void:
	field_slot_nodes.clear()
	river_slot_nodes.clear()
	eternal_view_nodes.clear()
	seat_panel_nodes.clear()
	heart_token_nodes.clear()
	jewel_token_nodes.clear()
	star_token_nodes.clear()
	
	# 1. 永恒者槽位
	for child in eternals_container.get_children():
		child.queue_free()
		
	var st := engine.get_state()
	for et_id in [&"ET_PHOENIX", &"ET_SKELETON", &"ET_MEDUSA"]:
		if st.eternals.has(et_id):
			var ev: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
			eternals_container.add_child(ev)
			ev.setup_from_state(st.eternals[et_id])
			ev.appease_requested.connect(func(eid): state_machine.request_appease_curse(eid))
			eternal_view_nodes[et_id] = ev
			
	# 2. 核心场域 3x4 插槽
	var row_boxes := [row_mountain_slots, row_cave_slots, row_camp_slots]
	for r in range(3):
		var row_array: Array[CardSlot] = []
		var target_box: HBoxContainer = row_boxes[r]
		for child in target_box.get_children():
			child.queue_free()
		for s in range(4):
			var slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
			target_box.add_child(slot)
			slot.setup(r, s, false)
			slot.slot_clicked.connect(_on_slot_clicked)
			row_array.append(slot)
		field_slot_nodes.append(row_array)
		
	# 3. 生命之河 6 插槽
	for child in river_slots_container.get_children():
		child.queue_free()
	for s in range(6):
		var r_slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
		river_slots_container.add_child(r_slot)
		r_slot.setup(-1, s, true)
		r_slot.slot_clicked.connect(_on_slot_clicked)
		river_slot_nodes.append(r_slot)
		
	# 4. 星星轨迹指示物
	for child in star_track_box.get_children():
		child.queue_free()
	for i in range(4):
		var star_tok: ResourceToken = PREFAB_TOKEN.instantiate()
		star_tok.set_token(ResourceToken.TokenType.STAR, false)
		star_track_box.add_child(star_tok)
		star_token_nodes.append(star_tok)
		
	# 5. 魔像席位面板
	for child in left_seats_container.get_children():
		child.queue_free()
	for child in right_seats_container.get_children():
		child.queue_free()
		
	# 席位 0 放入左侧，席位 1 与 2 放入两侧
	for p in st.players:
		var sp: PlayerSeatPanel = PREFAB_SEAT_PANEL.instantiate()
		sp.setup(p.seat_id, p.seat_name)
		sp.seat_clicked.connect(func(sid):
			if state_machine.current_state == InputStateMachine.State.GIVE_MODE:
				state_machine.set_give_target_seat(sid)
		)
		seat_panel_nodes[p.seat_id] = sp
		if p.seat_id == 0:
			left_seats_container.add_child(sp)
		else:
			right_seats_container.add_child(sp)

# 刷新全局所有界面元素
func refresh_all() -> void:
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	
	# 顶部信息
	turn_label.text = "回合 %d  |  当前席位: 【%s】" % [st.turn_count, st.get_current_player().seat_name]
	
	# 刷新星星
	var stars_collected := st.resources.star_count
	var star_tokens := star_track_box.get_children()
	for i in range(star_tokens.size()):
		var tok: ResourceToken = star_tokens[i] as ResourceToken
		if tok:
			tok.set_token(ResourceToken.TokenType.STAR, i < stars_collected)
			
	# 刷新永恒者
	_refresh_eternals()
	# 刷新场域
	_refresh_field()
	# 刷新河流
	_refresh_river()
	# 刷新手牌
	_refresh_hand()
	# 刷新资源托盘
	_refresh_resources()
	# 刷新魔像席位
	_refresh_seats()

func _refresh_eternals() -> void:
	var st := engine.get_state()
	for et_id in st.eternals:
		var et: EternalState = st.eternals[et_id]
		if eternal_view_nodes.has(et_id):
			var ev: EternalCardView = eternal_view_nodes[et_id]
			ev.setup_from_state(et)

func _refresh_field() -> void:
	var st := engine.get_state()
	for r in range(FieldState.ROWS_COUNT):
		for s in range(FieldState.SLOTS_PER_ROW):
			var slot_node: CardSlot = field_slot_nodes[r][s]
			var cid: int = st.field.get_card_at(r, s)
			if cid == -1:
				slot_node.clear_card_view()
			else:
				var card: CardInstance = st.get_card(cid)
				var cv := _create_card_view(card)
				slot_node.set_card_view(cv)

func _refresh_river() -> void:
	var st := engine.get_state()
	var r_cards := st.river_cards
	for s in range(6):
		var r_slot: CardSlot = river_slot_nodes[s]
		if s < r_cards.size():
			var cid := r_cards[s]
			var card: CardInstance = st.get_card(cid)
			var cv := _create_card_view(card)
			r_slot.set_card_view(cv)
		else:
			r_slot.clear_card_view()
			
	river_count_label.text = "河流容量: %d / 6" % r_cards.size()
	river_rare_preview.text = "稀有牌堆剩余: %d 张" % st.rare_river_deck.size()

func _refresh_hand() -> void:
	var st := engine.get_state()
	var player := st.get_current_player()
	current_player_label.text = "【%s】专属手牌 (共 %d 张)" % [player.seat_name, player.hand.size()]
	
	for child in hand_container.get_children():
		child.queue_free()
	hand_card_nodes.clear()
	
	for cid in player.hand:
		var card: CardInstance = st.get_card(cid)
		var cv := _create_card_view(card)
		cv.card_clicked.connect(func(_view): state_machine.on_hand_card_clicked(cid))
		hand_container.add_child(cv)
		hand_card_nodes[cid] = cv

func _refresh_resources() -> void:
	var st := engine.get_state()
	var res := st.resources
	
	# 心心托盘 (实体代币缓存与平滑 180° 水平翻面动效)
	if heart_token_nodes.size() != res.max_hearts:
		for child in heart_tray.get_children():
			child.queue_free()
		heart_token_nodes.clear()
		for i in range(res.max_hearts):
			var tok: ResourceToken = PREFAB_TOKEN.instantiate()
			tok.set_token(ResourceToken.TokenType.HEART, i < res.available_hearts)
			heart_tray.add_child(tok)
			heart_token_nodes.append(tok)
	else:
		for i in range(res.max_hearts):
			var tok: ResourceToken = heart_token_nodes[i]
			var is_avail := (i < res.available_hearts)
			tok.flip_to(is_avail, true)
	heart_count_label.text = "心心 %d/%d (已翻面 %d)" % [res.available_hearts, res.max_hearts, res.spent_hearts]
	
	# 宝石托盘
	if jewel_token_nodes.size() != res.max_jewels:
		for child in jewel_tray.get_children():
			child.queue_free()
		jewel_token_nodes.clear()
		for i in range(res.max_jewels):
			var tok: ResourceToken = PREFAB_TOKEN.instantiate()
			tok.set_token(ResourceToken.TokenType.JEWEL, i < res.jewel_count)
			jewel_tray.add_child(tok)
			jewel_token_nodes.append(tok)
	else:
		for i in range(res.max_jewels):
			var tok: ResourceToken = jewel_token_nodes[i]
			var has_jewel := (i < res.jewel_count)
			tok.flip_to(has_jewel, false)
	jewel_count_label.text = "宝石 %d/%d" % [res.jewel_count, res.max_jewels]

func _refresh_seats() -> void:
	var st := engine.get_state()
	for p in st.players:
		if seat_panel_nodes.has(p.seat_id):
			var sp: PlayerSeatPanel = seat_panel_nodes[p.seat_id]
			sp.update_data(p.hand.size(), p.draw_pile.size(), p.seat_id == st.current_seat_id)

func _create_card_view(card: CardInstance) -> Control:
	if card == null or card.definition == null:
		return null
	var def := card.definition
	if def.card_type == CardDefinition.CardType.ABILITY or (def.card_type == CardDefinition.CardType.DUAL_COLOR and def.rarity == CardDefinition.Rarity.RARE):
		var av: AbilityCardView = PREFAB_ABILITY_CARD.instantiate()
		av.setup_from_instance(card)
		return av
	else:
		var nv: NumberCardView = PREFAB_NUMBER_CARD.instantiate()
		nv.setup_from_instance(card)
		return nv

# --- 状态机信号响应 ---

func _on_highlight_slots_requested(legal_slots: Array) -> void:
	# 先清除所有插槽的高亮
	for r in range(3):
		for s in range(4):
			field_slot_nodes[r][s].set_legal(false)
	for r_slot in river_slot_nodes:
		r_slot.set_legal(false)
		
	# 应用新的高亮
	for slot_info in legal_slots:
		if slot_info.get("is_river", false):
			var s: int = slot_info.get("slot", 0)
			if s >= 0 and s < river_slot_nodes.size():
				river_slot_nodes[s].set_legal(true)
		else:
			var r: int = slot_info.get("row", -1)
			var s: int = slot_info.get("slot", -1)
			if r >= 0 and r < 3 and s >= 0 and s < 4:
				field_slot_nodes[r][s].set_legal(true)

func _on_feedback_updated(text: String, is_warning: bool) -> void:
	rule_explanation_label.text = text
	if is_warning:
		rule_explanation_label.add_theme_color_override("font_color", ThemeStyles.COLOR_HIGHLIGHT_WARN)
		CardAnimator.shake_control(rule_explanation_label, get_tree())
	else:
		rule_explanation_label.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)

func _on_state_changed(new_state: InputStateMachine.State, context: Dictionary) -> void:
	# 更新右侧行动子面板显隐
	craft_sub_panel.visible = (new_state == InputStateMachine.State.CRAFT_MODE)
	give_sub_panel.visible = (new_state == InputStateMachine.State.GIVE_MODE)
	
	# 重置手牌高亮选中态
	var selected_card_id: int = context.get("selected_card_id", -1)
	var craft_cards: Array = context.get("selected_cards", [])
	var give_card_id: int = context.get("give_card_id", -1)
	var extra_card_id: int = context.get("extra_discard", -1)
	
	for cid in hand_card_nodes:
		var node = hand_card_nodes[cid]
		if node.has_method("set_selected"):
			var is_sel: bool = (cid == selected_card_id) or craft_cards.has(cid) or (cid == give_card_id) or (cid == extra_card_id)
			node.set_selected(is_sel)
			
	# 更新魔像席位可传牌高亮态
	var target_seat: int = context.get("target_seat", -1)
	for sid in seat_panel_nodes:
		var sp: PlayerSeatPanel = seat_panel_nodes[sid]
		if new_state == InputStateMachine.State.GIVE_MODE and sid != engine.get_state().current_seat_id:
			sp.set_targetable(true)
		else:
			sp.set_targetable(false)
			
	if new_state == InputStateMachine.State.GIVE_MODE:
		var tname := "未选择"
		if target_seat != -1:
			var target_player := engine.get_state().get_player(target_seat)
			if target_player:
				tname = target_player.seat_name
		give_target_label.text = "接收席位: %s" % tname

func _on_slot_clicked(row: int, slot: int, is_river: bool) -> void:
	state_machine.on_slot_clicked(row, slot, is_river)

func _on_action_executed(cmd: GameCommand, result: ValidationResult) -> void:
	if result.is_valid:
		refresh_all()
	else:
		_on_feedback_updated("操作失败: %s" % result.error_message, true)

func _on_river_bonus_triggered(triggering_seat: int, rare_card_id: int) -> void:
	_on_feedback_updated("✦ 河流满溢！Seat %d 获得专属稀有奖励牌，河流已被洗入弃牌旋涡！" % triggering_seat, false)
	refresh_all()

func _on_river_cleared() -> void:
	refresh_all()

func _ensure_nodes() -> void:
	if eternals_container == null:
		eternals_container = get_node_or_null("RootMargin/MainVBox/BodyHBox/LeftPanel/Margin/VBox/EternalsContainer") as VBoxContainer
	if row_mountain_slots == null:
		row_mountain_slots = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterPanel/VBox/FieldPanel/Margin/VBox/Row0/Slots") as HBoxContainer
	if row_cave_slots == null:
		row_cave_slots = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterPanel/VBox/FieldPanel/Margin/VBox/Row1/Slots") as HBoxContainer
	if row_camp_slots == null:
		row_camp_slots = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterPanel/VBox/FieldPanel/Margin/VBox/Row2/Slots") as HBoxContainer
	if river_slots_container == null:
		river_slots_container = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterPanel/VBox/RiverPanel/Margin/HBox/RiverSlots") as HBoxContainer
	if star_track_box == null:
		star_track_box = get_node_or_null("RootMargin/MainVBox/TopBar/StarTrack") as HBoxContainer
	if hand_container == null:
		hand_container = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/CenterHandArea/HandCards") as HBoxContainer
	if left_seats_container == null:
		left_seats_container = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/LeftSeatsBox") as VBoxContainer
	if right_seats_container == null:
		right_seats_container = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/RightSeatsBox") as VBoxContainer
	if heart_tray == null:
		heart_tray = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/LeftResources/HeartBox") as HBoxContainer
	if jewel_tray == null:
		jewel_tray = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/RightResources/JewelBox") as HBoxContainer
	if stage_title_label == null:
		stage_title_label = get_node_or_null("RootMargin/MainVBox/TopBar/StageTitleLabel") as Label
	if turn_label == null:
		turn_label = get_node_or_null("RootMargin/MainVBox/TopBar/TurnLabel") as Label
	if reset_button == null:
		reset_button = get_node_or_null("RootMargin/MainVBox/TopBar/ResetButton") as Button
	if river_count_label == null:
		river_count_label = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterPanel/VBox/RiverPanel/Margin/HBox/RiverBonusBox/RiverCountLabel") as Label
	if river_rare_preview == null:
		river_rare_preview = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterPanel/VBox/RiverPanel/Margin/HBox/RiverBonusBox/RarePreviewLabel") as Label
	if current_player_label == null:
		current_player_label = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/CenterHandArea/HandTitle") as Label
	if heart_count_label == null:
		heart_count_label = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/LeftResources/HeartLabel") as Label
	if jewel_count_label == null:
		jewel_count_label = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/RightResources/JewelLabel") as Label
	if rule_explanation_label == null:
		rule_explanation_label = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/RulePanel/Margin/RuleLabel") as Label
	if btn_mode_play == null:
		btn_mode_play = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/ActionsBox/BtnPlayMode") as Button
	if btn_mode_craft == null:
		btn_mode_craft = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/ActionsBox/BtnCraftMode") as Button
	if btn_mode_give == null:
		btn_mode_give = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/ActionsBox/BtnGiveMode") as Button
	if btn_cancel_action == null:
		btn_cancel_action = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/ActionsBox/BtnCancel") as Button
	if craft_sub_panel == null:
		craft_sub_panel = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/CraftSubPanel") as VBoxContainer
	if btn_recipe_basic == null:
		btn_recipe_basic = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/CraftSubPanel/BtnRecipe1") as Button
	if btn_recipe_color == null:
		btn_recipe_color = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/CraftSubPanel/BtnRecipe2") as Button
	if btn_confirm_craft == null:
		btn_confirm_craft = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/CraftSubPanel/BtnConfirmCraft") as Button
	if give_sub_panel == null:
		give_sub_panel = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/GiveSubPanel") as VBoxContainer
	if give_target_label == null:
		give_target_label = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/GiveSubPanel/TargetLabel") as Label
	if btn_confirm_give == null:
		btn_confirm_give = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightPanel/Margin/VBox/GiveSubPanel/BtnConfirmGive") as Button
