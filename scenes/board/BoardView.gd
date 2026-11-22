# 牌桌总视图 (16:9 响应式实物桌布 5 大分区重构与交互表现总控)
class_name BoardView
extends Control

signal restart_game_requested()
signal return_to_stage_select_requested()

# 预制体引用
const PREFAB_NUMBER_CARD := preload("res://scenes/cards/NumberCardView.tscn")
const PREFAB_ABILITY_CARD := preload("res://scenes/cards/AbilityCardView.tscn")
const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")
const PREFAB_SEAT_PANEL := preload("res://scenes/components/PlayerSeatPanel.tscn")
const PREFAB_TOKEN := preload("res://scenes/components/ResourceToken.tscn")
const PREFAB_PAUSE_DIALOG := preload("res://scenes/ui/PauseDialog.tscn")

# 地形卡展示配置与样式映射 (对齐官方 10 大场地与进阶动态轮换规则)
const TERRAIN_DISPLAY_CONFIG: Dictionary = {
	FieldState.TERRAIN_CAMP: {
		"title": "≠【营地】",
		"desc": "颜色互斥",
		"detail": "相邻花色不同",
		"color": Color(0.3, 0.8, 0.6, 1.0),
		"bg_color": Color(0.08, 0.18, 0.14, 0.95),
		"border_color": Color(0.25, 0.68, 0.48, 0.8)
	},
	FieldState.TERRAIN_MOUNTAIN: {
		"title": "▲【山脉】",
		"desc": "严格递增",
		"detail": "1 < 2 < 3 < 4",
		"color": Color(0.85, 0.38, 0.3, 1.0),
		"bg_color": Color(0.18, 0.11, 0.09, 0.95),
		"border_color": Color(0.75, 0.35, 0.25, 0.8)
	},
	FieldState.TERRAIN_CAVE: {
		"title": "▼【洞窟】",
		"desc": "严格递减",
		"detail": "4 > 3 > 2 > 1",
		"color": Color(0.3, 0.6, 0.85, 1.0),
		"bg_color": Color(0.08, 0.14, 0.22, 0.95),
		"border_color": Color(0.25, 0.52, 0.78, 0.8)
	},
	FieldState.TERRAIN_FOREST: {
		"title": "🌲【森林】",
		"desc": "相邻非连续",
		"detail": "数值差 |Δ| ≥ 2",
		"color": Color(0.22, 0.82, 0.52, 1.0),
		"bg_color": Color(0.06, 0.19, 0.12, 0.95),
		"border_color": Color(0.2, 0.75, 0.45, 0.85)
	},
	FieldState.TERRAIN_LAKE: {
		"title": "💧【湖泊】",
		"desc": "顺时针五色环",
		"detail": "红➔蓝➔绿➔黄",
		"color": Color(0.25, 0.75, 0.98, 1.0),
		"bg_color": Color(0.06, 0.16, 0.24, 0.95),
		"border_color": Color(0.2, 0.65, 0.92, 0.85)
	},
	FieldState.TERRAIN_GRASSLAND: {
		"title": "🌾【草原】",
		"desc": "严禁 5 / 6 / 7",
		"detail": "仅限 1234 / 89",
		"color": Color(0.92, 0.78, 0.28, 1.0),
		"bg_color": Color(0.22, 0.18, 0.06, 0.95),
		"border_color": Color(0.85, 0.7, 0.22, 0.85)
	},
	FieldState.TERRAIN_RIVERSIDE: {
		"title": "🌊【河畔】",
		"desc": "仅限奇数卡牌",
		"detail": "1/3/5/7/9 (禁偶)",
		"color": Color(0.28, 0.88, 0.82, 1.0),
		"bg_color": Color(0.06, 0.18, 0.19, 0.95),
		"border_color": Color(0.25, 0.78, 0.72, 0.85)
	}
}

var engine: GameEngine
var state_machine: InputStateMachine
var pause_dialog: PauseDialog

# -------------------------------------------------------------
# 控件引用 (严格对齐 BoardView.tscn 5 大分区节点树)
# -------------------------------------------------------------
# 5 大分区兼容别名 (OPT-010 / 测试兼容)
@onready var jewel_workshop = $RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop
@onready var field_board_area = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel
@onready var stage_column_area = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel
@onready var river_container = $RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection

# 1. 顶部复苏神座区 (A 分区)
@onready var stage_title_label: Label = $RootMargin/MainVBox/TopSection/TopBar/StageTitleLabel
@onready var turn_label: Label = $RootMargin/MainVBox/TopSection/TopBar/TurnLabel
@onready var reset_button: Button = $RootMargin/MainVBox/TopSection/TopBar/ResetButton
@onready var pause_button: Button = $RootMargin/MainVBox/TopSection/TopBar/PauseButton
@onready var revival_area: RevivalAreaView = $RootMargin/MainVBox/TopSection/RevivalAreaView

# 2. 左侧 2x4 宝石工坊 (B 分区)
@onready var jewel_count_label: Label = $RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/JewelCountLabel
@onready var jewel_grid: GridContainer = $RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/JewelGrid
@onready var recipe_grid: GridContainer = $RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox/RecipeGrid
@onready var btn_recipe_basic: Button = $RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox/RecipeGrid/BtnRecipe1
@onready var btn_recipe_color: Button = $RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox/RecipeGrid/BtnRecipe4
@onready var btn_recipe_159: Button = $RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox/RecipeGrid/BtnRecipe8
@onready var btn_confirm_craft: Button = $RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox/BtnConfirmCraft
@onready var eternals_container: VBoxContainer = $RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/EternalsFallbackContainer
var recipe_buttons: Dictionary = {} # recipe_id -> Button

# 3. 中央三行场地与封印石门 (C 分区)
@onready var row_mountain_tag: Label = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row0/Tag
@onready var row_cave_tag: Label = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row1/Tag
@onready var row_camp_tag: Label = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row2/Tag
@onready var row_terrain_tags: Array[Label] = [row_mountain_tag, row_cave_tag, row_camp_tag]
@onready var row_mountain_slots: HBoxContainer = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row0/Slots
@onready var row_mountain_eternals: HBoxContainer = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row0/Eternals0
@onready var seal_bonus_0: Label = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row0/SealBonus0
@onready var row_cave_slots: HBoxContainer = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row1/Slots
@onready var row_cave_eternals: HBoxContainer = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row1/Eternals1
@onready var heart_count_label: Label = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row1/HeartTraySection/HeartLabel
@onready var heart_tray: BoxContainer = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row1/HeartTraySection/HeartBox
@onready var seal_bonus_1: Label = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row1/SealBonus1
@onready var row_camp_slots: HBoxContainer = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row2/Slots
@onready var row_camp_eternals: HBoxContainer = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row2/Eternals2
@onready var seal_bonus_2: Label = $RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row2/SealBonus2

# 4. 右侧关卡与星级区 (D 分区)
@onready var star_track_box: HBoxContainer = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/StarTrack
@onready var ability_slot_label: Label = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/AbilitySlotLabel
@onready var btn_mode_play: Button = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/ActionsBox/BtnPlayMode
@onready var btn_mode_craft: Button = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/ActionsBox/BtnCraftMode
@onready var btn_mode_give: Button = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/ActionsBox/BtnGiveMode
@onready var btn_cancel_action: Button = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/ActionsBox/BtnCancel
@onready var give_sub_panel: VBoxContainer = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/GiveSubPanel
@onready var give_target_label: Label = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/GiveSubPanel/TargetLabel
@onready var btn_confirm_give: Button = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/GiveSubPanel/BtnConfirmGive
@onready var rule_explanation_label: Label = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/RulePanel/Margin/RuleLabel

# 5. 底部生命之河与差异化手牌区 (E 分区)
@onready var river_slots_container: HBoxContainer = $RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection/RiverSlots
@onready var river_count_label: Label = $RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection/HeaderHBox/RiverCountLabel
@onready var river_rare_preview: Label = $RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection/HeaderHBox/RarePreviewLabel
@onready var left_seats_container: VBoxContainer = $RootMargin/MainVBox/BottomArea/Margin/HBox/HandSection/LeftSeatsBox
@onready var right_seats_container: VBoxContainer = $RootMargin/MainVBox/BottomArea/Margin/HBox/HandSection/RightSeatsBox
@onready var center_hand_area: VBoxContainer = $RootMargin/MainVBox/BottomArea/Margin/HBox/HandSection/CenterHandArea
@onready var current_player_label: Label = $RootMargin/MainVBox/BottomArea/Margin/HBox/HandSection/CenterHandArea/HandTitle
@onready var hand_container: HBoxContainer = $RootMargin/MainVBox/BottomArea/Margin/HBox/HandSection/CenterHandArea/HandCards
@onready var solo_golems_tray: HBoxContainer = $RootMargin/MainVBox/BottomArea/Margin/HBox/HandSection/SoloGolemsTray

# 缓存与数据结构
var field_slot_nodes: Array = [] # Array[Array[CardSlot]] (3x4)
var river_slot_nodes: Array[CardSlot] = []
var row_eternal_nodes: Array[Array] = [[], [], []] # Array[Array[EternalCardView]] 实体卡牌按行分组维护
var eternal_view_nodes: Dictionary = {} # et_id -> EternalCardView
var seat_panel_nodes: Dictionary = {} # seat_id -> PlayerSeatPanel
var hand_card_nodes: Dictionary = {} # card_id -> Control
var heart_token_nodes: Array[ResourceToken] = []
var jewel_token_nodes: Array[ResourceToken] = []
var star_token_nodes: Array[ResourceToken] = []

# 复苏待选交互状态
var pending_revival_row: int = -1
var pending_revival_candidates: Array[StringName] = []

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
	if not ev.turn_started.is_connected(refresh_all):
		ev.turn_started.connect(func(_seat, _turn): refresh_all())
	if not ev.resources_changed.is_connected(_on_resources_changed):
		ev.resources_changed.connect(_on_resources_changed)
	if not ev.river_bonus_triggered.is_connected(_on_river_bonus_triggered):
		ev.river_bonus_triggered.connect(_on_river_bonus_triggered)
	if not ev.river_cleared.is_connected(_on_river_cleared):
		ev.river_cleared.connect(_on_river_cleared)
	if not ev.eternal_awakened.is_connected(_on_eternal_state_changed):
		ev.eternal_awakened.connect(_on_eternal_state_changed)
	if not ev.eternal_curse_appeased.is_connected(_on_curse_appeased_event):
		ev.eternal_curse_appeased.connect(_on_curse_appeased_event)
	if not ev.eternal_revival_choice_requested.is_connected(_on_eternal_revival_choice_requested):
		ev.eternal_revival_choice_requested.connect(_on_eternal_revival_choice_requested)
	if not ev.terrain_changed.is_connected(_on_terrain_changed):
		ev.terrain_changed.connect(_on_terrain_changed)
	
	_build_board_static_structure()
	refresh_all()
	state_machine.cancel_to_idle()

func _on_resources_changed(_h, _sh, _j, _s) -> void:
	_refresh_resources()

func _on_eternal_state_changed(_id, _row) -> void:
	_refresh_eternals()

func _on_curse_appeased_event(_id) -> void:
	_refresh_eternals()

func _init_button_styles() -> void:
	ThemeStyles.apply_button_theme(reset_button)
	if pause_button:
		ThemeStyles.apply_button_theme(pause_button)
	ThemeStyles.apply_button_theme(btn_mode_play)
	ThemeStyles.apply_button_theme(btn_mode_craft)
	ThemeStyles.apply_button_theme(btn_mode_give)
	ThemeStyles.apply_button_theme(btn_cancel_action)
	ThemeStyles.apply_button_theme(btn_confirm_craft)
	ThemeStyles.apply_button_theme(btn_confirm_give)

	# 2x4 宝石工坊 8 大配方样式与提示配置
	var recipe_configs: Dictionary = {
		RuleEngine.RECIPE_1: {
			"text": "配方 1: 任意 2 张",
			"tooltip": "消耗手牌中任意 2 张卡牌打入河流，获得 1 颗宝石。"
		},
		RuleEngine.RECIPE_2: {
			"text": "配方 2: 任意 3 张",
			"tooltip": "消耗手牌中任意 3 张卡牌打入河流，获得 1 颗宝石。"
		},
		RuleEngine.RECIPE_3: {
			"text": "配方 3: 同色 3 张",
			"tooltip": "消耗手牌中 3 张相同主颜色的卡牌打入河流，获得 1 颗宝石。"
		},
		RuleEngine.RECIPE_4: {
			"text": "配方 4: 异色 3 张 (复原翻面心心)",
			"tooltip": "消耗手牌中 3 张不同颜色的卡牌打入河流，获得 1 颗宝石，并复原 1 颗已翻面的心心。\n（若当前心心均为可用状态，则仅获得宝石，不溢出心心）"
		},
		RuleEngine.RECIPE_5: {
			"text": "配方 5: 1或9 (1张)",
			"tooltip": "消耗手牌中 1 张数值为 1 或 9 的卡牌打入河流，获得 1 颗宝石。"
		},
		RuleEngine.RECIPE_6: {
			"text": "配方 6: 同数 2 张",
			"tooltip": "消耗手牌中 2 张数值相同的卡牌打入河流，获得 1 颗宝石。"
		},
		RuleEngine.RECIPE_7: {
			"text": "配方 7: 同数 3 张",
			"tooltip": "消耗手牌中 3 张数值相同的卡牌打入河流，获得 1 颗宝石。"
		},
		RuleEngine.RECIPE_8: {
			"text": "配方 8: 1・5・9 奇迹合成 (奖星4)",
			"tooltip": "消耗手牌中数值为 1、5、9 的 3 张卡牌，获得 1 颗宝石并激活黄金星 4！"
		}
	}

	for r_id in recipe_configs:
		var btn: Button = recipe_buttons.get(r_id, null)
		if btn:
			ThemeStyles.apply_button_theme(btn)
			var cfg: Dictionary = recipe_configs[r_id]
			btn.text = cfg.text
			btn.tooltip_text = cfg.tooltip

	# 保持与旧接口的文字一致性
	if btn_recipe_basic:
		btn_recipe_basic.text = "基础配方: 任意 2 张"
	if btn_recipe_color:
		btn_recipe_color.text = "三色配方: 3张异色 (复原翻面心心)"
	if btn_recipe_159:
		btn_recipe_159.text = "配方 8: 1・5・9 奇迹合成 (奖星4)"

func _bind_actions() -> void:
	reset_button.pressed.connect(func(): restart_game_requested.emit())
	if pause_button:
		pause_button.pressed.connect(func():
			if pause_dialog:
				pause_dialog.open_dialog()
		)
	
	if pause_dialog == null:
		pause_dialog = PREFAB_PAUSE_DIALOG.instantiate()
		add_child(pause_dialog)
		pause_dialog.restart_requested.connect(func(): restart_game_requested.emit())
		pause_dialog.return_to_stage_select_requested.connect(func(): return_to_stage_select_requested.emit())

	btn_mode_play.pressed.connect(func(): state_machine.cancel_to_idle())
	btn_mode_craft.pressed.connect(func(): state_machine.start_craft_mode(RuleEngine.RECIPE_BASIC_2))
	btn_mode_give.pressed.connect(func(): state_machine.start_give_mode())
	btn_cancel_action.pressed.connect(func(): state_machine.cancel_to_idle())
	
	# 绑定 2x4 宝石工坊中所有配方按钮的点击切换
	for r_id in recipe_buttons:
		var btn: Button = recipe_buttons[r_id]
		if btn:
			btn.pressed.connect(func():
				state_machine.start_craft_mode(r_id)
				_highlight_active_recipe(r_id)
			)

	btn_confirm_craft.pressed.connect(func(): state_machine.confirm_craft_jewel())
	btn_confirm_give.pressed.connect(func(): state_machine.confirm_give_card())

	# 连接顶部神座区供奉安抚请求
	if revival_area and not revival_area.curse_appease_requested.is_connected(_on_curse_appease_requested):
		revival_area.curse_appease_requested.connect(_on_curse_appease_requested)

func _on_curse_appease_requested(et_id: StringName) -> void:
	if state_machine:
		if state_machine.current_state == InputStateMachine.State.CRAFT_MODE:
			var shrine_idx := -1
			var st := engine.get_state() if engine else null
			if st:
				for idx in range(st.revival_shrine.size()):
					if st.revival_shrine[idx] == et_id:
						shrine_idx = idx
						break
			state_machine.select_craft_target_eternal(shrine_idx, et_id)
		else:
			state_machine.request_appease_curse(et_id)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if pause_dialog:
			if pause_dialog.visible:
				pause_dialog.visible = false
			else:
				pause_dialog.open_dialog()
			get_viewport().set_input_as_handled()

# 构建静态桌面槽位与节点体系
func _build_board_static_structure() -> void:
	field_slot_nodes.clear()
	river_slot_nodes.clear()
	eternal_view_nodes.clear()
	seat_panel_nodes.clear()
	heart_token_nodes.clear()
	jewel_token_nodes.clear()
	star_token_nodes.clear()
	
	var st := engine.get_state()
	
	# 1. 顶部复苏区 (A 分区)
	if revival_area:
		revival_area.setup(engine)
	elif eternals_container:
		for child in eternals_container.get_children():
			child.queue_free()
		for et_id in [&"ET_PHOENIX", &"ET_SKELETON", &"ET_MEDUSA"]:
			if st.eternals.has(et_id):
				var ev: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
				eternals_container.add_child(ev)
				ev.setup_from_state(st.eternals[et_id])
				ev.appease_requested.connect(func(eid): state_machine.request_appease_curse(eid))
				eternal_view_nodes[et_id] = ev
			
	# 2. 核心场域 3 行动态阶梯插槽与实体永恒者牌 (C 分区: 4 ➔ 5 ➔ 6 格动态变长，右侧常驻 3 ➔ 2 ➔ 1 实体牌)
	var row_boxes := [row_mountain_slots, row_cave_slots, row_camp_slots]
	var row_boxes_eternals := [row_mountain_eternals, row_cave_eternals, row_camp_eternals]
	row_eternal_nodes = [[], [], []]
	
	for r in range(3):
		var row_array: Array[CardSlot] = []
		var target_box: HBoxContainer = row_boxes[r]
		if target_box:
			for child in target_box.get_children():
				child.queue_free()
			var init_cap: int = FieldState.MIN_SLOTS_PER_ROW
			if st and st.field:
				init_cap = maxi(st.field.get_row_capacity(r), clampi(FieldState.MIN_SLOTS_PER_ROW + st.field.get_row_laps(r), FieldState.MIN_SLOTS_PER_ROW, FieldState.MAX_SLOTS_PER_ROW))
			for s in range(init_cap):
				var slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
				target_box.add_child(slot)
				slot.setup(r, s, false)
				slot.slot_clicked.connect(_on_slot_clicked)
				row_array.append(slot)
		field_slot_nodes.append(row_array)
		
		# 构建该行右侧实体永恒者牌
		var target_et_box: HBoxContainer = row_boxes_eternals[r]
		if target_et_box:
			for child in target_et_box.get_children():
				child.queue_free()
			if st and r < st.row_eternal_stacks.size():
				for et_id in st.row_eternal_stacks[r]:
					var et_state: EternalState = st.get_eternal(et_id)
					var ev: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
					target_et_box.add_child(ev)
					ev.setup_from_state(et_state)
					var bound_r := r
					ev.eternal_clicked.connect(func(card_view): _on_eternal_card_clicked(bound_r, card_view))
					row_eternal_nodes[r].append(ev)
					eternal_view_nodes[et_id] = ev

	_sync_field_slots_width()
		
	# 3. 生命之河 6 插槽 (E 分区)
	if river_slots_container:
		for child in river_slots_container.get_children():
			child.queue_free()
		for s in range(6):
			var r_slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
			river_slots_container.add_child(r_slot)
			r_slot.setup(-1, s, true)
			r_slot.slot_clicked.connect(_on_slot_clicked)
			river_slot_nodes.append(r_slot)
		
	# 4. 星星轨迹指示物 (D 分区)
	if star_track_box:
		for child in star_track_box.get_children():
			child.queue_free()
		for i in range(4):
			var star_tok: ResourceToken = PREFAB_TOKEN.instantiate()
			star_tok.set_token(ResourceToken.TokenType.STAR, false)
			star_track_box.add_child(star_tok)
			star_token_nodes.append(star_tok)
		
	# 5. 魔像席位面板 (多人模式托盘挂载)
	if left_seats_container and right_seats_container:
		for child in left_seats_container.get_children():
			child.queue_free()
		for child in right_seats_container.get_children():
			child.queue_free()
			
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
	if stage_title_label:
		var diff_str := ""
		if st.run_config != null:
			diff_str = " (%s)" % StageRunConfig.get_difficulty_display_name(st.run_config.difficulty)
		stage_title_label.text = "【STAGE A - 自然之星】" + diff_str
	
	# 刷新星星
	var stars_collected := st.resources.star_count
	for i in range(star_token_nodes.size()):
		var tok: ResourceToken = star_token_nodes[i]
		if tok:
			var prev_active := tok.is_active
			var now_active := (i < stars_collected)
			tok.set_token(ResourceToken.TokenType.STAR, now_active)
			if not prev_active and now_active and is_inside_tree():
				CardAnimator.pop_star(tok, get_tree())
			
	_refresh_terrains()
	_refresh_eternals()
	_refresh_field()
	_refresh_river()
	_refresh_hand()
	_refresh_resources()
	_refresh_seats()

# =============================================================
# 动态地形展示与轮换动效体系
# =============================================================

## 监听核心引擎派发的地形更迭信号
func _on_terrain_changed(row_index: int, new_terrain: StringName, _old_terrain: StringName, remaining_count: int) -> void:
	var tag_node: Label = _get_terrain_tag_node(row_index)
	var cfg: Dictionary = TERRAIN_DISPLAY_CONFIG.get(new_terrain, {})
	var title: String = cfg.get("title", String(new_terrain))
	var desc: String = cfg.get("desc", "")
	
	# 右侧规则说明面板同步更新说明
	if rule_explanation_label:
		rule_explanation_label.text = "✦【场地更迭】✦\n第 %d 行翻开全新进阶地形 %s！\n规则约束: %s" % [row_index + 1, title, desc]
	
	# 权威同步更新文本与卡牌样式
	_update_terrain_tag_display(row_index, new_terrain, remaining_count, false, true)

	# 播放地形卡翻牌与高亮微光动效
	if tag_node and is_inside_tree():
		CardAnimator.animate_terrain_card_flip(
			tag_node,
			get_tree(),
			Callable(),
			Callable()
		)

## 全场地形展示状态全量刷新
func _refresh_terrains() -> void:
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	if st.field == null:
		return
		
	for r in range(FieldState.ROWS_COUNT):
		var terrain_id: StringName = st.field.get_row_terrain(r)
		var remaining_count: int = st.field.get_remaining_terrain_count(r)
		var is_sealed: bool = st.field.is_row_sealed(r)
		var has_dynamic_deck: bool = st.field.terrain_decks[r].size() > 0 or (st.run_config != null and st.run_config.dynamic_terrain_bottom and r == FieldState.ROW_CAMP)
		_update_terrain_tag_display(r, terrain_id, remaining_count, is_sealed, has_dynamic_deck)

## 更新单行地形标签与牌堆剩余角标展示
func _update_terrain_tag_display(row: int, terrain_id: StringName, remaining_count: int, is_sealed: bool, has_dynamic_deck: bool) -> void:
	var tag_node: Label = _get_terrain_tag_node(row)
	if tag_node == null:
		return
		
	var cfg: Dictionary = TERRAIN_DISPLAY_CONFIG.get(terrain_id, {
		"title": "【%s】" % String(terrain_id),
		"desc": "特殊场地",
		"detail": "",
		"color": Color(0.8, 0.85, 0.95),
		"bg_color": Color(0.12, 0.14, 0.18, 0.95),
		"border_color": Color(0.4, 0.45, 0.55, 0.8)
	})
	
	var title_str: String = cfg.get("title", "")
	var desc_str: String = cfg.get("desc", "")
	var detail_str: String = cfg.get("detail", "")
	var accent_color: Color = cfg.get("color", Color.WHITE)
	
	# 处理可能挂载的 DeckBadge
	var badge: Label = tag_node.get_node_or_null("DeckBadge") as Label
	var show_badge: bool = false
	if badge:
		if is_sealed:
			badge.text = "🔒 已封印"
			badge.visible = true
			show_badge = true
			badge.add_theme_color_override("font_color", Color(0.7, 0.4, 0.4))
		elif has_dynamic_deck:
			badge.visible = true
			show_badge = true
			if remaining_count > 0:
				badge.text = "🂠 牌堆: %d张" % remaining_count
				badge.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45, 1))
			else:
				badge.text = "🂠 最终回"
				badge.add_theme_color_override("font_color", Color(0.9, 0.5, 0.3, 1))
		else:
			badge.visible = false

	if is_sealed:
		tag_node.text = "%s (封印)\n%s" % [title_str, desc_str]
		tag_node.tooltip_text = "🔒 玄武岩石门已封死"
		tag_node.add_theme_color_override("font_color", Color(0.65, 0.65, 0.7, 0.8))
	elif show_badge:
		# BUG-025: 当角标可见时，仅显示前两行，第 3 行通过悬停 Tooltip 展示，彻底消除绝对位置与角标文字重叠
		tag_node.text = "%s\n%s" % [title_str, desc_str]
		tag_node.tooltip_text = detail_str
		tag_node.add_theme_color_override("font_color", accent_color)
	else:
		tag_node.text = "%s\n%s\n%s" % [title_str, desc_str, detail_str]
		tag_node.tooltip_text = ""
		tag_node.add_theme_color_override("font_color", accent_color)

	# 动态卡面 StyleBoxFlat 定制
	var sb := StyleBoxFlat.new()
	sb.content_margin_left = 6.0
	sb.content_margin_top = 4.0
	sb.content_margin_right = 6.0
	sb.content_margin_bottom = 4.0
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(1)
	if is_sealed:
		sb.bg_color = Color(0.08, 0.09, 0.11, 0.95)
		sb.border_color = Color(0.3, 0.35, 0.4, 0.5)
	else:
		sb.bg_color = cfg.get("bg_color", Color(0.12, 0.14, 0.18, 0.95))
		sb.border_color = cfg.get("border_color", Color(0.4, 0.45, 0.55, 0.8))
	tag_node.add_theme_stylebox_override("normal", sb)

## 获取指定行当前地形名称 (如 【森林】)
func get_row_terrain_name(row: int) -> String:
	if engine == null or engine.get_state() == null or engine.get_state().field == null:
		return ""
	var t_id: StringName = engine.get_state().field.get_row_terrain(row)
	var cfg: Dictionary = TERRAIN_DISPLAY_CONFIG.get(t_id, {})
	return cfg.get("title", String(t_id))

## 获取指定行地形牌堆剩余数量
func get_row_terrain_deck_count(row: int) -> int:
	if engine == null or engine.get_state() == null or engine.get_state().field == null:
		return 0
	return engine.get_state().field.get_remaining_terrain_count(row)

## 获取指定行地形卡展示节点
func get_row_terrain_card(row: int) -> Control:
	return _get_terrain_tag_node(row)

func _get_terrain_tag_node(row: int) -> Label:
	_ensure_nodes()
	if row >= 0 and row < row_terrain_tags.size():
		return row_terrain_tags[row]
	return null

func _refresh_eternals() -> void:
	var st := engine.get_state()
	if revival_area and is_instance_valid(revival_area):
		revival_area.refresh_view()
	for et_id in st.eternals:
		var et: EternalState = st.eternals[et_id]
		if eternal_view_nodes.has(et_id):
			var node = eternal_view_nodes[et_id]
			if is_instance_valid(node) and not node.is_queued_for_deletion():
				var ev: EternalCardView = node
				ev.setup_from_state(et)
			else:
				eternal_view_nodes.erase(et_id)

func _sync_field_slots_width() -> void:
	var row_boxes := [row_mountain_slots, row_cave_slots, row_camp_slots]
	var max_cap: int = FieldState.MIN_SLOTS_PER_ROW
	for r in range(FieldState.ROWS_COUNT):
		if r < field_slot_nodes.size():
			max_cap = maxi(max_cap, field_slot_nodes[r].size())
	# BUG-009 & BUG-025: 动态根据三行当前最大卡槽数同步统一固定列宽，确保右侧永恒者严格对齐且不超出视口
	var unified_width: float = float(114 * max_cap + 10 * (max_cap - 1))
	for r in range(FieldState.ROWS_COUNT):
		var target_box: HBoxContainer = row_boxes[r] if r < row_boxes.size() else null
		if target_box:
			target_box.custom_minimum_size.x = unified_width

func _refresh_field() -> void:
	var st := engine.get_state()
	var row_boxes := [row_mountain_slots, row_cave_slots, row_camp_slots]

	for r in range(FieldState.ROWS_COUNT):
		var laps: int = st.field.get_row_laps(r)
		var cap: int = maxi(st.field.get_row_capacity(r), clampi(FieldState.MIN_SLOTS_PER_ROW + laps, FieldState.MIN_SLOTS_PER_ROW, FieldState.MAX_SLOTS_PER_ROW))
		# BUG-008: 挂起选择复苏永恒者态下，有效卡槽严格锁定为复苏前容量，严禁提前生成第5个卡槽
		if st.phase == GameState.Phase.AWAITING_REVIVAL_CHOICE and r == st.pending_revival_row:
			cap = FieldState.MIN_SLOTS_PER_ROW + laps
		var is_sealed: bool = st.field.is_row_sealed(r)
		var target_box: HBoxContainer = row_boxes[r] if r < row_boxes.size() else null

		# 动态卡槽扩展：若当前行已达成复苏导致容量由 4 ➔ 5 或 5 ➔ 6 变长，动态追加新卡槽节点
		if r < field_slot_nodes.size() and target_box != null:
			while field_slot_nodes[r].size() < cap:
				var new_s: int = field_slot_nodes[r].size()
				var new_slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
				target_box.add_child(new_slot)
				new_slot.setup(r, new_s, false)
				new_slot.slot_clicked.connect(_on_slot_clicked)
				field_slot_nodes[r].append(new_slot)

		# 渲染当前开放卡槽中的卡牌
		if r < field_slot_nodes.size():
			for s in range(field_slot_nodes[r].size()):
				var slot_node: CardSlot = field_slot_nodes[r][s]
				if is_sealed:
					slot_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
					slot_node.modulate = Color(0.45, 0.45, 0.45, 0.6)
				else:
					slot_node.mouse_filter = Control.MOUSE_FILTER_PASS
					slot_node.modulate = Color.WHITE

				var cid: int = st.field.get_card_at(r, s)
				if cid == -1:
					slot_node.clear_card_view()
				else:
					var card: CardInstance = st.get_card(cid)
					var cv := _create_card_view(card)
					slot_node.set_card_view(cv)

	_sync_field_slots_width()

	# 刷新右侧石门封印圈数纯净展示（彻底剔除 Label 文本伪造永恒者代码）
	var laps_0: int = st.field.row_laps[0] if st.field.row_laps.size() > 0 else 0
	var laps_1: int = st.field.row_laps[1] if st.field.row_laps.size() > 1 else 0
	var laps_2: int = st.field.row_laps[2] if st.field.row_laps.size() > 2 else 0

	if seal_bonus_0:
		seal_bonus_0.text = "第4回石门: %d/4\n奖励: 营地卡" % laps_0
	if seal_bonus_1:
		seal_bonus_1.text = "第4回石门: %d/4\n奖励: 恢复心心" % laps_1
	if seal_bonus_2:
		seal_bonus_2.text = "第4回石门: %d/4\n奖励: ★黄金星5" % laps_2

	# 刷新三行中央右侧真实实体永恒者牌（靠右对齐与动态更新）
	var row_boxes_eternals := [row_mountain_eternals, row_cave_eternals, row_camp_eternals]
	for r in range(FieldState.ROWS_COUNT):
		var target_et_box: HBoxContainer = row_boxes_eternals[r] if r < row_boxes_eternals.size() else null
		if target_et_box == null:
			continue
		var stack_ids: Array = st.row_eternal_stacks[r] if r < st.row_eternal_stacks.size() else []
		
		# 检查当前行挂载的永恒者实体视图
		var current_views: Array = row_eternal_nodes[r] if r < row_eternal_nodes.size() else []
		var existing_ids: Array[StringName] = []
		for view in current_views:
			if is_instance_valid(view):
				existing_ids.append(view.eternal_id)
				
		if existing_ids != stack_ids:
			for child in target_et_box.get_children():
				if child is EternalCardView:
					eternal_view_nodes.erase(child.eternal_id)
				child.queue_free()
			current_views.clear()
			for et_id in stack_ids:
				var et_state: EternalState = st.get_eternal(et_id)
				var ev: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
				target_et_box.add_child(ev)
				ev.setup_from_state(et_state)
				var bound_r := r
				ev.eternal_clicked.connect(func(card_view): _on_eternal_card_clicked(bound_r, card_view))
				current_views.append(ev)
				eternal_view_nodes[et_id] = ev
		else:
			for view in current_views:
				if is_instance_valid(view):
					var et_state: EternalState = st.get_eternal(view.eternal_id)
					view.setup_from_state(et_state)

# 监听引擎派发的永恒者自由复苏请求事件
func _on_eternal_revival_choice_requested(row_index: int, candidate_ids: Array[StringName]) -> void:
	pending_revival_row = row_index
	pending_revival_candidates = candidate_ids.duplicate()
	
	# 该行候选实体牌泛出金色高亮流光
	if row_index >= 0 and row_index < row_eternal_nodes.size():
		for ev in row_eternal_nodes[row_index]:
			if is_instance_valid(ev) and ev.eternal_id in pending_revival_candidates:
				ev.set_revival_candidate(true)
				
	_on_feedback_updated("✦ 【场地填满复苏】请点击选择你要复苏的一位永恒者！", true)

# 处理玩家点击实体永恒者牌事件
func _on_eternal_card_clicked(row_index: int, card_view: EternalCardView) -> void:
	if card_view == null or not is_instance_valid(card_view):
		return
		
	# 若正处于挂起的复苏待选状态
	if pending_revival_row == row_index and card_view.eternal_id in pending_revival_candidates:
		var chosen_id: StringName = card_view.eternal_id
		
		# 关闭该行所有实体牌的金色流光
		if pending_revival_row >= 0 and pending_revival_row < row_eternal_nodes.size():
			for ev in row_eternal_nodes[pending_revival_row]:
				if is_instance_valid(ev):
					ev.set_revival_candidate(false)
					
		# 播放飞向顶部复苏神座的动画，动画完成后发送 ChooseRevivalEternalCommand
		_animate_eternal_revival_flight(card_view, func():
			var cmd := ChooseRevivalEternalCommand.new(pending_revival_row, chosen_id)
			var res := engine.execute_command(cmd)
			pending_revival_row = -1
			pending_revival_candidates.clear()
			if res.is_valid:
				_on_feedback_updated("✦ 永恒者【%s】已成功复苏升入神座！诅咒降临，可用卡槽扩展！" % card_view.eternal_name, false)
				refresh_all()
			else:
				_on_feedback_updated("复苏选择失败: %s" % res.error_message, true)
				refresh_all()
		)
		return
		
	# 非待选状态点击查看卡牌与诅咒信息
	_on_feedback_updated("永恒者【%s】: %s (专属牌 %d 张)" % [card_view.eternal_name, card_view.curse_desc, card_view.remaining_deck_count], false)

# 永恒者实体牌飞向顶部复苏神座动画
func _animate_eternal_revival_flight(card_view: EternalCardView, on_complete: Callable) -> void:
	if not is_inside_tree() or revival_area == null:
		if on_complete.is_valid():
			on_complete.call()
		return
		
	var start_pos := card_view.global_position
	var target_pos := revival_area.get_next_shrine_slot_global_pos()
	
	# 创建飞行代理卡牌以保持视效流畅无卡顿
	var flying_card: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
	add_child(flying_card)
	flying_card.global_position = start_pos
	flying_card.size = card_view.size
	flying_card.custom_minimum_size = card_view.custom_minimum_size
	flying_card.z_index = 100
	flying_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if engine and engine.get_state():
		flying_card.setup_from_state(engine.get_state().get_eternal(card_view.eternal_id))
		
	card_view.modulate.a = 0.0 # 隐藏原地卡牌
	
	var tw := create_tween().set_parallel(true)
	tw.tween_property(flying_card, "global_position", target_pos, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(flying_card, "scale", Vector2(1.15, 1.15), 0.21).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(flying_card, "scale", Vector2(1.0, 1.0), 0.21).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	
	tw.finished.connect(func():
		if is_instance_valid(flying_card):
			flying_card.queue_free()
		if on_complete.is_valid():
			on_complete.call()
	)

func _refresh_river() -> void:
	var st := engine.get_state()
	var r_cards := st.river_cards
	for s in range(river_slot_nodes.size()):
		var r_slot: CardSlot = river_slot_nodes[s]
		if s < r_cards.size():
			var cid := r_cards[s]
			var card: CardInstance = st.get_card(cid)
			var cv := _create_card_view(card)
			r_slot.set_card_view(cv)
		else:
			r_slot.clear_card_view()
			
	if river_count_label:
		river_count_label.text = "容量: %d / 5" % r_cards.size()
	if river_rare_preview:
		river_rare_preview.text = "R牌池: %d张 (底牌: 游戏结束)" % st.river_rare_deck.size()

# 手牌与魔像交互差异化渲染
func _refresh_hand() -> void:
	var st := engine.get_state()
	var cur_player := st.get_current_player()
	hand_card_nodes.clear()

	# 判断对局模式
	if st.game_mode == GameState.GameMode.SOLO_GOLEMS:
		# 单人 3 魔像全平铺推演
		if center_hand_area:
			center_hand_area.visible = false
		if left_seats_container:
			left_seats_container.visible = false
		if right_seats_container:
			right_seats_container.visible = false
		if solo_golems_tray:
			solo_golems_tray.visible = true
			_render_solo_golems_tray(st)
	else:
		# 多人传手机模式 (PASS_AND_PLAY)
		if solo_golems_tray:
			solo_golems_tray.visible = false
		if left_seats_container:
			left_seats_container.visible = true
		if right_seats_container:
			right_seats_container.visible = true
		if center_hand_area:
			center_hand_area.visible = true
			if current_player_label:
				current_player_label.text = "【%s】专属手牌 (共 %d 张)" % [cur_player.seat_name, cur_player.hand.size()]
			for child in hand_container.get_children():
				child.queue_free()
			for cid in cur_player.hand:
				var card: CardInstance = st.get_card(cid)
				var cv := _create_card_view(card)
				cv.card_clicked.connect(func(_view): state_machine.on_hand_card_clicked(cid))
				hand_container.add_child(cv)
				hand_card_nodes[cid] = cv

# 单人 3 台魔像平铺托盘渲染
func _render_solo_golems_tray(st: GameState) -> void:
	for child in solo_golems_tray.get_children():
		child.queue_free()

	var cur_seat := st.current_seat_id

	for p in st.players:
		var is_active_seat := (p.seat_id == cur_seat)

		# 单台魔像面板卡片容器 (BUG-025: 严格控制在 340px 内，为底部预留充足视口安全边距)
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(340, 185)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var sb := StyleBoxFlat.new()
		if is_active_seat:
			sb.bg_color = Color(0.16, 0.18, 0.24, 0.95)
			sb.border_color = Color(0.95, 0.82, 0.45, 1.0)
			sb.set_border_width_all(2)
		else:
			sb.bg_color = Color(0.10, 0.11, 0.14, 0.85)
			sb.border_color = Color(0.28, 0.32, 0.40, 0.5)
			sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		panel.add_theme_stylebox_override("panel", sb)

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_right", 8)
		margin.add_theme_constant_override("margin_bottom", 6)
		panel.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 4)
		margin.add_child(vbox)

		# 顶部信息行：魔像名 + 牌库剩余 + 免费抓牌按钮
		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 6)
		vbox.add_child(top_row)

		var title_lbl := Label.new()
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if is_active_seat:
			title_lbl.text = "▶ %s (%d张)" % [p.seat_name, p.hand.size()]
			title_lbl.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45, 1))
		else:
			title_lbl.text = "%s (%d张)" % [p.seat_name, p.hand.size()]
			title_lbl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.88, 1))
		title_lbl.add_theme_font_size_override("font_size", 12)
		top_row.add_child(title_lbl)

		# 免费抓牌技能按钮 (消耗洞察圆片)
		var btn_insight := Button.new()
		btn_insight.custom_minimum_size = Vector2(110, 24)
		btn_insight.text = "免费抓牌 (%d)" % p.insight_tokens
		btn_insight.tooltip_text = "【洞察沟通】消耗 1 枚圆片，从该魔像个人牌库免费抽取 1 张手牌（不推进回合、不消耗行动）。"
		btn_insight.add_theme_font_size_override("font_size", 11)
		ThemeStyles.apply_button_theme(btn_insight)
		
		# 当圆片耗尽或牌库为空时置灰
		if p.insight_tokens <= 0 or p.draw_pile.is_empty():
			btn_insight.disabled = true
		else:
			var sid := p.seat_id
			btn_insight.pressed.connect(func():
				_on_use_insight_pressed(sid)
			)
		top_row.add_child(btn_insight)

		# 手牌横向陈列 (BUG-025: 超过3张牌时自适应动态重叠，确保物理宽度紧凑不突破魔像面板)
		var cards_row := HBoxContainer.new()
		cards_row.custom_minimum_size = Vector2(0, 140)
		cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
		var card_sep := 6
		if p.hand.size() > 3:
			card_sep = int((300.0 - 110.0 * p.hand.size()) / max(1, p.hand.size() - 1))
		cards_row.add_theme_constant_override("separation", card_sep)
		vbox.add_child(cards_row)

		for cid in p.hand:
			var card: CardInstance = st.get_card(cid)
			var cv := _create_card_view(card)
			
			if is_active_seat:
				cv.card_clicked.connect(func(_view): state_machine.on_hand_card_clicked(cid))
				hand_card_nodes[cid] = cv
			else:
				# 非行动席位仅供点击查看/反馈
				cv.card_clicked.connect(func(_view):
					_on_feedback_updated("当前为【%s】的回合，请操作其高亮手牌。" % st.get_current_player().seat_name, false)
				)
			cards_row.add_child(cv)

		solo_golems_tray.add_child(panel)

func _on_use_insight_pressed(seat_id: int) -> void:
	if engine == null:
		return
	var cmd := UseInsightCommand.new(seat_id)
	var res := engine.execute_command(cmd)
	if res.is_valid:
		_on_feedback_updated("✦ 魔像 Seat %d 成功使用洞察沟通，免费抽得 1 张手牌！" % seat_id, false)
		refresh_all()
	else:
		_on_feedback_updated("操作失败: %s" % res.error_message, true)

func _refresh_resources() -> void:
	var st := engine.get_state()
	var res := st.resources
	
	# 心心托盘 (实体代币缓存与平滑 180° 水平翻面动效)
	if heart_tray:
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
				
	if heart_count_label:
		heart_count_label.text = "心心 %d/%d (已翻面 %d)" % [res.available_hearts, res.max_hearts, res.spent_hearts]
	
	# 宝石工坊托盘与网格 (BUG-010: 8大配方各具1颗宝石代币，即造即献)
	if jewel_grid:
		if jewel_token_nodes.size() != res.max_jewels:
			for child in jewel_grid.get_children():
				child.queue_free()
			jewel_token_nodes.clear()
			for i in range(res.max_jewels):
				var tok: ResourceToken = PREFAB_TOKEN.instantiate()
				tok.set_token(ResourceToken.TokenType.JEWEL, i < res.jewel_count)
				jewel_grid.add_child(tok)
				jewel_token_nodes.append(tok)
		else:
			for i in range(res.max_jewels):
				var tok: ResourceToken = jewel_token_nodes[i]
				var has_jewel := (i < res.jewel_count)
				tok.flip_to(has_jewel, false)
				
	if jewel_count_label:
		jewel_count_label.text = "宝石工坊: %d/%d 宝石 (即造即献)" % [res.jewel_count, res.max_jewels]

	# 刷新 2x4 宝石工坊 8 大配方单次消耗状态
	_refresh_workshop_recipes()

# 刷新 2x4 宝石工坊 8 大配方独立单次消耗状态 (OPT-001 & BUG-010)
func _refresh_workshop_recipes() -> void:
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	var res := st.resources
	var has_unpurified := st.has_unpurified_eternal()
	for r_id in RuleEngine.ALL_RECIPES:
		var btn: Button = recipe_buttons.get(r_id, null)
		if btn:
			var is_used: bool = st.is_recipe_used(r_id)
			if is_used:
				btn.disabled = true
				btn.modulate = Color(0.4, 0.4, 0.4, 0.5)
			else:
				btn.disabled = not has_unpurified
				btn.modulate = Color.WHITE if has_unpurified else Color(0.7, 0.7, 0.7, 0.7)

func _highlight_active_recipe(active_recipe_id: StringName) -> void:
	for r_id in recipe_buttons:
		var btn: Button = recipe_buttons[r_id]
		if btn:
			if r_id == active_recipe_id:
				btn.modulate = Color(1.2, 1.2, 1.0, 1.0)
			elif not engine.get_state().is_recipe_used(r_id):
				btn.modulate = Color.WHITE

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
	for r in range(field_slot_nodes.size()):
		for s in range(field_slot_nodes[r].size()):
			field_slot_nodes[r][s].set_legal(false)
	for r_slot in river_slot_nodes:
		r_slot.set_legal(false)
		
	for slot_info in legal_slots:
		if slot_info.get("is_river", false):
			var s: int = slot_info.get("slot", 0)
			if s >= 0 and s < river_slot_nodes.size():
				river_slot_nodes[s].set_legal(true)
		else:
			var r: int = slot_info.get("row", -1)
			var s: int = slot_info.get("slot", -1)
			if r >= 0 and r < field_slot_nodes.size() and s >= 0 and s < field_slot_nodes[r].size():
				field_slot_nodes[r][s].set_legal(true)

func _on_feedback_updated(text: String, is_warning: bool) -> void:
	if rule_explanation_label == null:
		return
	rule_explanation_label.text = text
	if is_warning:
		rule_explanation_label.add_theme_color_override("font_color", ThemeStyles.COLOR_HIGHLIGHT_WARN)
		CardAnimator.shake_control(rule_explanation_label, get_tree())
	else:
		rule_explanation_label.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)

func _on_state_changed(new_state: InputStateMachine.State, context: Dictionary) -> void:
	if give_sub_panel:
		give_sub_panel.visible = (new_state == InputStateMachine.State.GIVE_MODE)
	
	var selected_card_id: int = context.get("selected_card_id", -1)
	var craft_cards: Array = context.get("selected_cards", [])
	var give_card_id: int = context.get("give_card_id", -1)
	var extra_card_id: int = context.get("extra_discard", -1)
	
	for cid in hand_card_nodes:
		var node = hand_card_nodes[cid]
		if is_instance_valid(node) and node.has_method("set_selected"):
			var is_sel: bool = (cid == selected_card_id) or craft_cards.has(cid) or (cid == give_card_id) or (cid == extra_card_id)
			node.set_selected(is_sel)
			
	var target_seat: int = context.get("target_seat", -1)
	for sid in seat_panel_nodes:
		var sp: PlayerSeatPanel = seat_panel_nodes[sid]
		if new_state == InputStateMachine.State.GIVE_MODE and sid != engine.get_state().current_seat_id:
			sp.set_targetable(true)
		else:
			sp.set_targetable(false)
			
	if new_state == InputStateMachine.State.GIVE_MODE and give_target_label:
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

func _on_river_bonus_triggered(triggering_seat: int, _rare_card_id: int) -> void:
	_on_feedback_updated("✦ 河流满溢！Seat %d 获得专属稀有奖励牌，河流已被洗入弃牌旋涡！" % triggering_seat, false)
	var active_river_views: Array[Control] = []
	for r_slot in river_slot_nodes:
		if r_slot.current_card_view != null:
			active_river_views.append(r_slot.current_card_view)
	if not active_river_views.is_empty() and is_inside_tree():
		CardAnimator.animate_river_clear(active_river_views, get_tree(), 0.28, func():
			refresh_all()
		)
	else:
		refresh_all()

func _on_river_cleared() -> void:
	refresh_all()

func _ensure_nodes() -> void:
	if jewel_workshop == null:
		jewel_workshop = get_node_or_null("RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop")
	if field_board_area == null:
		field_board_area = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel")
	if stage_column_area == null:
		stage_column_area = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel")
	if river_container == null:
		river_container = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection")
	if revival_area == null:
		revival_area = get_node_or_null("RootMargin/MainVBox/TopSection/RevivalAreaView") as RevivalAreaView
	if stage_title_label == null:
		stage_title_label = get_node_or_null("RootMargin/MainVBox/TopSection/TopBar/StageTitleLabel") as Label
	if turn_label == null:
		turn_label = get_node_or_null("RootMargin/MainVBox/TopSection/TopBar/TurnLabel") as Label
	if reset_button == null:
		reset_button = get_node_or_null("RootMargin/MainVBox/TopSection/TopBar/ResetButton") as Button
	if pause_button == null:
		pause_button = get_node_or_null("RootMargin/MainVBox/TopSection/TopBar/PauseButton") as Button

	if jewel_count_label == null:
		jewel_count_label = get_node_or_null("RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/JewelCountLabel") as Label
	if jewel_grid == null:
		jewel_grid = get_node_or_null("RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/JewelGrid") as GridContainer
	if recipe_grid == null:
		recipe_grid = get_node_or_null("RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox/RecipeGrid") as GridContainer

	# 获取 2x4 宝石工坊 8 个配方按钮
	recipe_buttons.clear()
	var recipe_ids := [
		RuleEngine.RECIPE_1, RuleEngine.RECIPE_2, RuleEngine.RECIPE_3, RuleEngine.RECIPE_4,
		RuleEngine.RECIPE_5, RuleEngine.RECIPE_6, RuleEngine.RECIPE_7, RuleEngine.RECIPE_8
	]
	for i in range(8):
		var btn_node: Button = null
		if recipe_grid:
			btn_node = recipe_grid.get_node_or_null("BtnRecipe%d" % (i + 1)) as Button
		if btn_node == null:
			btn_node = get_node_or_null("RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox/BtnRecipe%d" % (i + 1)) as Button
		if btn_node:
			recipe_buttons[recipe_ids[i]] = btn_node

	if btn_recipe_basic == null:
		btn_recipe_basic = recipe_buttons.get(RuleEngine.RECIPE_1, null)
		if btn_recipe_basic == null:
			btn_recipe_basic = get_node_or_null("RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox/BtnRecipe1") as Button
	if btn_recipe_color == null:
		btn_recipe_color = recipe_buttons.get(RuleEngine.RECIPE_4, null)
		if btn_recipe_color == null:
			btn_recipe_color = get_node_or_null("RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox/BtnRecipe2") as Button
	if btn_recipe_159 == null:
		btn_recipe_159 = recipe_buttons.get(RuleEngine.RECIPE_8, null)
		if btn_recipe_159 == null:
			btn_recipe_159 = get_node_or_null("RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox/BtnRecipe159") as Button
	if btn_confirm_craft == null:
		btn_confirm_craft = get_node_or_null("RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox/BtnConfirmCraft") as Button
	if eternals_container == null:
		eternals_container = get_node_or_null("RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/EternalsFallbackContainer") as VBoxContainer

	if row_mountain_slots == null:
		row_mountain_slots = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row0/Slots") as HBoxContainer
	if row_mountain_tag == null:
		row_mountain_tag = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row0/Tag") as Label
	if row_mountain_eternals == null:
		row_mountain_eternals = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row0/Eternals0") as HBoxContainer
	if seal_bonus_0 == null:
		seal_bonus_0 = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row0/SealBonus0") as Label
	if row_cave_slots == null:
		row_cave_slots = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row1/Slots") as HBoxContainer
	if row_cave_tag == null:
		row_cave_tag = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row1/Tag") as Label
	if row_cave_eternals == null:
		row_cave_eternals = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row1/Eternals1") as HBoxContainer
	if heart_count_label == null:
		heart_count_label = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row1/HeartTraySection/HeartLabel") as Label
	if heart_tray == null:
		heart_tray = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row1/HeartTraySection/HeartBox") as BoxContainer
	if seal_bonus_1 == null:
		seal_bonus_1 = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row1/SealBonus1") as Label
	if row_camp_slots == null:
		row_camp_slots = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row2/Slots") as HBoxContainer
	if row_camp_tag == null:
		row_camp_tag = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row2/Tag") as Label
	if row_camp_eternals == null:
		row_camp_eternals = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row2/Eternals2") as HBoxContainer
	if seal_bonus_2 == null:
		seal_bonus_2 = get_node_or_null("RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/Row2/SealBonus2") as Label
	if row_terrain_tags.is_empty() or row_terrain_tags[0] == null:
		row_terrain_tags = [row_mountain_tag, row_cave_tag, row_camp_tag]

	if star_track_box == null:
		star_track_box = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/StarTrack") as HBoxContainer
	if ability_slot_label == null:
		ability_slot_label = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/AbilitySlotLabel") as Label
	if btn_mode_play == null:
		btn_mode_play = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/ActionsBox/BtnPlayMode") as Button
	if btn_mode_craft == null:
		btn_mode_craft = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/ActionsBox/BtnCraftMode") as Button
	if btn_mode_give == null:
		btn_mode_give = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/ActionsBox/BtnGiveMode") as Button
	if btn_cancel_action == null:
		btn_cancel_action = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/ActionsBox/BtnCancel") as Button
	if give_sub_panel == null:
		give_sub_panel = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/GiveSubPanel") as VBoxContainer
	if give_target_label == null:
		give_target_label = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/GiveSubPanel/TargetLabel") as Label
	if btn_confirm_give == null:
		btn_confirm_give = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/GiveSubPanel/BtnConfirmGive") as Button
	if rule_explanation_label == null:
		rule_explanation_label = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/RulePanel/Margin/RuleLabel") as Label

	if river_slots_container == null:
		river_slots_container = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection/RiverSlots") as HBoxContainer
	if river_count_label == null:
		river_count_label = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection/HeaderHBox/RiverCountLabel") as Label
	if river_rare_preview == null:
		river_rare_preview = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection/HeaderHBox/RarePreviewLabel") as Label
	if left_seats_container == null:
		left_seats_container = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/HandSection/LeftSeatsBox") as VBoxContainer
	if right_seats_container == null:
		right_seats_container = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/HandSection/RightSeatsBox") as VBoxContainer
	if center_hand_area == null:
		center_hand_area = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/HandSection/CenterHandArea") as VBoxContainer
	if current_player_label == null:
		current_player_label = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/HandSection/CenterHandArea/HandTitle") as Label
	if hand_container == null:
		hand_container = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/HandSection/CenterHandArea/HandCards") as HBoxContainer
	if solo_golems_tray == null:
		solo_golems_tray = get_node_or_null("RootMargin/MainVBox/BottomArea/Margin/HBox/HandSection/SoloGolemsTray") as HBoxContainer
