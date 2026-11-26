# 牌桌总视图 (16:9 响应式实物桌布 5 大分区重构与交互表现中枢 - 外观模式 Facade)
class_name BoardView
extends Control

signal restart_game_requested()
signal return_to_stage_select_requested()
signal pause_requested()

# 预制体引用
const PREFAB_NUMBER_CARD := preload("res://scenes/cards/NumberCardView.tscn")
const PREFAB_ABILITY_CARD := preload("res://scenes/cards/AbilityCardView.tscn")
const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")
const PREFAB_SEAT_PANEL := preload("res://scenes/components/PlayerSeatPanel.tscn")
const PREFAB_TOKEN := preload("res://scenes/components/ResourceToken.tscn")
const PREFAB_PAUSE_DIALOG := preload("res://scenes/ui/PauseDialog.tscn")
const PREFAB_HOVER_TOOLTIP := preload("res://scenes/ui/UniversalHoverTooltip.tscn")
const PREFAB_TERRAIN_SLOT := preload("res://scenes/components/TerrainCardSlot.tscn")
const UniversalHoverTooltip = preload("res://scenes/ui/UniversalHoverTooltip.gd")
const TerrainCardSlot = preload("res://scenes/components/TerrainCardSlot.gd")
const TooltipData = preload("res://scripts/core/models/TooltipData.gd")
const BoardTerrainPresenter = preload("res://scenes/board/presenters/BoardTerrainPresenter.gd")
const BoardRiverPresenter = preload("res://scenes/board/presenters/BoardRiverPresenter.gd")
const BoardWorkshopPresenter = preload("res://scenes/board/presenters/BoardWorkshopPresenter.gd")
const BoardHandPresenter = preload("res://scenes/board/presenters/BoardHandPresenter.gd")
const BoardRevivalCoordinator = preload("res://scenes/board/presenters/BoardRevivalCoordinator.gd")
const VortexInspectDialog = preload("res://scenes/ui/VortexInspectDialog.gd")
const GhostRevealDialog = preload("res://scenes/ui/GhostRevealDialog.gd")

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
var sync_controller: PresentationSyncController = null
var pause_dialog: PauseDialog
var vortex_inspect_dialog: VortexInspectDialog = null
var camp_guidance_banner: PanelContainer = null
var camp_guidance_label: Label = null
var _camp_banner_tween: Tween = null
var ghost_reveal_dialog: GhostRevealDialog = null
var _is_restarting: bool = false
var _last_sync_handled_purify: bool = false
var _last_available_hearts: int = -1
var _pending_ability_feedback: String = ""

# -------------------------------------------------------------
# 5 大专职 Presenter / Coordinator (高内聚组件化拆解)
# -------------------------------------------------------------
var terrain_presenter: RefCounted
var river_presenter: RefCounted
var workshop_presenter: RefCounted
var hand_presenter: RefCounted
var revival_coordinator: RefCounted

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
@onready var recipe_columns: Control = $RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox.get_node_or_null("RecipeColumns")
@onready var recipe_grid: Control = recipe_columns
@onready var btn_recipe_basic: Button = null
@onready var btn_recipe_color: Button = null
@onready var btn_recipe_159: Button = null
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
@onready var stage_ability_slot: PanelContainer = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/StageAbilitySlot
@onready var ability_slot_label: Label = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/StageAbilitySlot/AbilitySlotLabel
@onready var vortex_slot: PanelContainer = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/VortexSlot
@onready var vortex_slot_label: Label = $RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/VortexSlot/VortexSlotLabel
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
@onready var hover_tooltip: UniversalHoverTooltip = get_node_or_null("UniversalHoverTooltip") as UniversalHoverTooltip

# 缓存与数据结构
var field_slot_nodes: Array = [] # Array[Array[CardSlot]] (3x4)
var river_slot_nodes: Array[CardSlot] = []
var row_eternal_nodes: Array[Array] = [[], [], []] # Array[Array[EternalCardView]]
var eternal_view_nodes: Dictionary = {} # et_id -> EternalCardView
var seat_panel_nodes: Dictionary = {} # seat_id -> PlayerSeatPanel
var hand_card_nodes: Dictionary = {} # card_id -> Control
var heart_token_nodes: Array[ResourceToken] = []
var jewel_token_nodes: Array[ResourceToken] = []
var star_token_nodes: Array[ResourceToken] = []

# 复苏待选交互状态 (透传委托至 revival_coordinator)
var pending_revival_row: int:
	get: return revival_coordinator.pending_revival_row if revival_coordinator else -1
	set(v):
		if revival_coordinator: revival_coordinator.pending_revival_row = v
var pending_revival_candidates: Array[StringName]:
	get: return revival_coordinator.pending_revival_candidates if revival_coordinator else []
	set(v):
		if revival_coordinator: revival_coordinator.pending_revival_candidates = v

# -------------------------------------------------------------
# 公共门面与向后兼容契约委托 (Delegate Facades)
# -------------------------------------------------------------
## 获取指定行当前地形名称
func get_row_terrain_name(row: int) -> String:
	if terrain_presenter and terrain_presenter.has_method("get_row_terrain_name"):
		return terrain_presenter.get_row_terrain_name(row)
	if engine == null or engine.get_state() == null or engine.get_state().field == null:
		return ""
	var t_id: StringName = engine.get_state().field.get_row_terrain(row)
	var cfg: Dictionary = TERRAIN_DISPLAY_CONFIG.get(t_id, {})
	return cfg.get("title", String(t_id))

## 获取指定行地形牌堆剩余数量
func get_row_terrain_deck_count(row: int) -> int:
	if terrain_presenter and terrain_presenter.has_method("get_row_terrain_deck_count"):
		return terrain_presenter.get_row_terrain_deck_count(row)
	if engine == null or engine.get_state() == null or engine.get_state().field == null:
		return 0
	return engine.get_state().field.get_remaining_terrain_count(row)

## 获取指定行地形卡展示节点 (返回实体 TerrainCardSlot)
func get_row_terrain_card(row: int) -> Control:
	_ensure_nodes()
	if row >= 0 and row < row_terrain_tags.size():
		return row_terrain_tags[row]
	return null

## 单人模式洞察圆片免费抓牌交互
func _on_use_insight_pressed(seat_id: int) -> void:
	if hand_presenter and hand_presenter.has_method("_on_use_insight_pressed"):
		hand_presenter._on_use_insight_pressed(seat_id)
	elif hand_presenter and hand_presenter.has_method("on_use_insight_pressed"):
		hand_presenter.on_use_insight_pressed(seat_id)

func _ready() -> void:
	_sync_ui_layers()
	if engine != null and field_slot_nodes.is_empty():
		_do_setup()

func _sync_ui_layers() -> void:
	if not is_inside_tree():
		return
	if hover_tooltip != null and is_instance_valid(hover_tooltip):
		UILayers.mount_to_layer(self, hover_tooltip, UILayers.LAYER_TOOLTIP)
	if vortex_inspect_dialog != null and is_instance_valid(vortex_inspect_dialog):
		UILayers.mount_to_layer(self, vortex_inspect_dialog, UILayers.LAYER_MODAL)
	if pause_dialog != null and is_instance_valid(pause_dialog) and pause_requested.get_connections().is_empty():
		UILayers.mount_to_layer(self, pause_dialog, UILayers.LAYER_MODAL)

func _exit_tree() -> void:
	# 1. 彻底断开与核心引擎全局事件总线的连接
	if engine != null and engine.get_events() != null:
		var ev := engine.get_events()
		if ev.turn_started.is_connected(_on_engine_turn_started):
			ev.turn_started.disconnect(_on_engine_turn_started)
		if ev.resources_changed.is_connected(_on_resources_changed):
			ev.resources_changed.disconnect(_on_resources_changed)
		if ev.river_bonus_triggered.is_connected(_on_river_bonus_triggered):
			ev.river_bonus_triggered.disconnect(_on_river_bonus_triggered)
		if ev.river_cleared.is_connected(_on_river_cleared):
			ev.river_cleared.disconnect(_on_river_cleared)
		if ev.eternal_awakened.is_connected(_on_eternal_state_changed):
			ev.eternal_awakened.disconnect(_on_eternal_state_changed)
		if ev.eternal_curse_appeased.is_connected(_on_curse_appeased_event):
			ev.eternal_curse_appeased.disconnect(_on_curse_appeased_event)
		if ev.eternal_revival_choice_requested.is_connected(_on_eternal_revival_choice_requested):
			ev.eternal_revival_choice_requested.disconnect(_on_eternal_revival_choice_requested)
		if ev.terrain_changed.is_connected(_on_terrain_changed):
			ev.terrain_changed.disconnect(_on_terrain_changed)
		if ev.camp_reward_triggered.is_connected(_on_camp_reward_triggered):
			ev.camp_reward_triggered.disconnect(_on_camp_reward_triggered)
		if ev.camp_reward_placed.is_connected(_on_camp_reward_placed):
			ev.camp_reward_placed.disconnect(_on_camp_reward_placed)
		if ev.presentation_sync_requested.is_connected(_on_presentation_sync_requested):
			ev.presentation_sync_requested.disconnect(_on_presentation_sync_requested)
		if ev.mummy_draw_started.is_connected(_on_mummy_draw_started):
			ev.mummy_draw_started.disconnect(_on_mummy_draw_started)
		if ev.mummy_card_drawn.is_connected(_on_mummy_card_drawn):
			ev.mummy_card_drawn.disconnect(_on_mummy_card_drawn)
		if ev.ghost_hands_revealed.is_connected(_on_ghost_hands_revealed):
			ev.ghost_hands_revealed.disconnect(_on_ghost_hands_revealed)
		if ev.ghost_solo_draw_resolved.is_connected(_on_ghost_solo_draw_resolved):
			ev.ghost_solo_draw_resolved.disconnect(_on_ghost_solo_draw_resolved)

	if _camp_banner_tween and _camp_banner_tween.is_valid():
		_camp_banner_tween.kill()
		_camp_banner_tween = null

	# 2. 断开状态机事件连接并置空
	if state_machine != null:
		if state_machine.highlight_slots_requested.is_connected(_on_highlight_slots_requested):
			state_machine.highlight_slots_requested.disconnect(_on_highlight_slots_requested)
		if state_machine.feedback_updated.is_connected(_on_feedback_updated):
			state_machine.feedback_updated.disconnect(_on_feedback_updated)
		if state_machine.state_changed.is_connected(_on_state_changed):
			state_machine.state_changed.disconnect(_on_state_changed)
		if state_machine.action_executed.is_connected(_on_action_executed):
			state_machine.action_executed.disconnect(_on_action_executed)
		state_machine = null

	# 3. 销毁并解绑 5 大 Presenter
	if terrain_presenter and terrain_presenter.has_method("dispose"):
		terrain_presenter.dispose()
	terrain_presenter = null

	if river_presenter and river_presenter.has_method("dispose"):
		river_presenter.dispose()
	river_presenter = null

	if workshop_presenter and workshop_presenter.has_method("dispose"):
		workshop_presenter.dispose()
	workshop_presenter = null

	if hand_presenter and hand_presenter.has_method("dispose"):
		hand_presenter.dispose()
	hand_presenter = null

	if revival_coordinator and revival_coordinator.has_method("dispose"):
		revival_coordinator.dispose()
	revival_coordinator = null

	# 4. 清空节点字典引用并安全释放迁移至外层 CanvasLayer 的浮层/弹窗节点
	seat_panel_nodes.clear()
	hand_card_nodes.clear()
	eternal_view_nodes.clear()

	if vortex_inspect_dialog != null and is_instance_valid(vortex_inspect_dialog) and not vortex_inspect_dialog.is_queued_for_deletion():
		vortex_inspect_dialog.queue_free()
	vortex_inspect_dialog = null

	if hover_tooltip != null and is_instance_valid(hover_tooltip) and not hover_tooltip.is_queued_for_deletion():
		hover_tooltip.queue_free()
	hover_tooltip = null

	if pause_dialog != null and is_instance_valid(pause_dialog) and not pause_dialog.is_queued_for_deletion():
		pause_dialog.queue_free()
	pause_dialog = null

func setup(p_engine: GameEngine) -> void:
	engine = p_engine
	_do_setup()

## 注入表现层动画阻塞同步控制器 (Task #94)
func set_presentation_sync_controller(controller: PresentationSyncController) -> void:
	sync_controller = controller

## 申请表现层动画阻塞票据（供自身及各 Presenter 统一调用）
func acquire_presentation_ticket(tag: String, custom_timeout_sec: float = 3.0) -> int:
	if sync_controller != null and is_instance_valid(sync_controller):
		return sync_controller.acquire_ticket(tag, custom_timeout_sec)
	return -1

## 释放表现层动画阻塞票据
func release_presentation_ticket(ticket_id: int) -> void:
	if ticket_id > 0 and sync_controller != null and is_instance_valid(sync_controller):
		sync_controller.release_ticket(ticket_id)

func _on_engine_turn_started(_seat_id: int, _turn: int = 0) -> void:
	refresh_all()

func _do_setup() -> void:
	_ensure_nodes()
	if revival_area:
		revival_area.setup(engine)
	_init_button_styles()
	_init_presenters()
	_bind_actions()
	state_machine = InputStateMachine.new(engine)
	
	# 连接状态机信号
	state_machine.highlight_slots_requested.connect(_on_highlight_slots_requested)
	state_machine.feedback_updated.connect(_on_feedback_updated)
	state_machine.state_changed.connect(_on_state_changed)
	state_machine.action_executed.connect(_on_action_executed)
	state_machine.ability_vortex_inspect_requested.connect(_on_ability_vortex_inspect_requested)
	
	# 连接核心引擎全局事件信号
	var ev := engine.get_events()
	if not ev.turn_started.is_connected(_on_engine_turn_started):
		ev.turn_started.connect(_on_engine_turn_started)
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
	if not ev.camp_reward_triggered.is_connected(_on_camp_reward_triggered):
		ev.camp_reward_triggered.connect(_on_camp_reward_triggered)
	if not ev.camp_reward_placed.is_connected(_on_camp_reward_placed):
		ev.camp_reward_placed.connect(_on_camp_reward_placed)
	if not ev.presentation_sync_requested.is_connected(_on_presentation_sync_requested):
		ev.presentation_sync_requested.connect(_on_presentation_sync_requested)
	if not ev.mummy_draw_started.is_connected(_on_mummy_draw_started):
		ev.mummy_draw_started.connect(_on_mummy_draw_started)
	if not ev.mummy_card_drawn.is_connected(_on_mummy_card_drawn):
		ev.mummy_card_drawn.connect(_on_mummy_card_drawn)
	if not ev.ghost_hands_revealed.is_connected(_on_ghost_hands_revealed):
		ev.ghost_hands_revealed.connect(_on_ghost_hands_revealed)
	if not ev.ghost_solo_draw_resolved.is_connected(_on_ghost_solo_draw_resolved):
		ev.ghost_solo_draw_resolved.connect(_on_ghost_solo_draw_resolved)

	if engine.get_state() and engine.get_state().resources:
		_last_available_hearts = engine.get_state().resources.available_hearts
	_pending_ability_feedback = ""
	
	_ensure_camp_guidance_banner()
	_build_board_static_structure()
	refresh_all()
	_setup_hover_tips()
	state_machine.cancel_to_idle()

func _init_presenters() -> void:
	terrain_presenter = BoardTerrainPresenter.new()
	terrain_presenter.setup(self, row_terrain_tags, rule_explanation_label)

	river_presenter = BoardRiverPresenter.new()
	river_presenter.setup(self, river_slot_nodes, river_count_label, river_rare_preview)

	workshop_presenter = BoardWorkshopPresenter.new()
	workshop_presenter.setup(self, recipe_buttons, heart_tray, jewel_grid, heart_count_label, jewel_count_label, heart_token_nodes, jewel_token_nodes)

	hand_presenter = BoardHandPresenter.new()
	hand_presenter.setup(self, hand_card_nodes, solo_golems_tray, center_hand_area, left_seats_container, right_seats_container, current_player_label, hand_container)

	revival_coordinator = BoardRevivalCoordinator.new()
	var row_boxes_eternals := [row_mountain_eternals, row_cave_eternals, row_camp_eternals]
	revival_coordinator.setup(self, row_eternal_nodes, eternal_view_nodes, revival_area, row_boxes_eternals)

func refresh_all() -> void:
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	
	# 顶部信息与星级
	turn_label.text = "回合 %d  |  当前席位: 【%s】" % [st.turn_count, st.get_current_player().seat_name]
	if stage_title_label:
		var diff_str := ""
		if st.run_config != null:
			diff_str = " (%s)" % StageRunConfig.get_difficulty_display_name(st.run_config.difficulty)
		stage_title_label.text = "【STAGE A - 自然之星】" + diff_str
	
	var stars_collected := st.resources.star_count
	for i in range(star_token_nodes.size()):
		var tok: ResourceToken = star_token_nodes[i]
		if tok:
			var prev_active := tok.is_active
			var now_active := (i < stars_collected)
			tok.set_token(ResourceToken.TokenType.STAR, now_active)
			if not prev_active and now_active and is_inside_tree():
				var star_ticket := acquire_presentation_ticket("star_pop", 1.5)
				CardAnimator.pop_star(tok, get_tree(), func():
					release_presentation_ticket(star_ticket)
				)

	# 刷新关卡专属能力卡收集进度 (星 6) 及已集结永恒者名牌 (PRD #95)
	var collected_a_names: Array[String] = []
	for ab_cid in st.stage_a_abilities_played:
		var ab_card := st.get_card(ab_cid)
		if ab_card and ab_card.definition:
			collected_a_names.append(InputStateMachine.get_ability_short_name(ab_card.definition.ability_id))
	if ability_slot_label:
		var ability_count: int = st.stage_a_abilities_played.size()
		if ability_count >= 3:
			ability_slot_label.text = "★ A组能力牌收集: 3/3 (已获星 6)"
			ability_slot_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
		else:
			ability_slot_label.text = "★ A组能力牌收集 (星6): %d/3 张" % ability_count
			ability_slot_label.add_theme_color_override("font_color", Color(0.75, 0.8, 0.9))
		if stage_ability_slot and stage_ability_slot.has_method("update_progress"):
			stage_ability_slot.update_progress(ability_count, 3, collected_a_names)

	# 刷新弃牌区 / 漩涡卡牌数量与 R 牌提示 (Task #76 / #91)
	if vortex_slot_label:
		var vortex_count: int = st.vortex_cards.size()
		var has_rare := false
		for cid in st.vortex_cards:
			var c := st.get_card(cid)
			if c and c.is_rare_wild():
				has_rare = true
				break
		if has_rare:
			vortex_slot_label.text = "🌀 弃牌区: %d 张 (含万能R牌!)" % vortex_count
			vortex_slot_label.add_theme_color_override("font_color", Color(1.0, 0.7, 1.0))
		else:
			vortex_slot_label.text = "🌀 弃牌区 / 能力生效槽: %d 张" % vortex_count
			vortex_slot_label.add_theme_color_override("font_color", Color(0.85, 0.75, 0.95))
			
	if terrain_presenter:
		terrain_presenter.refresh_terrains(st)
	if revival_coordinator:
		revival_coordinator.refresh_eternals(st)
	_refresh_field()
	if river_presenter:
		river_presenter.refresh_river(st)
	if hand_presenter:
		hand_presenter.refresh_hand(st)
	if workshop_presenter:
		workshop_presenter.refresh_resources(st)
	if st.resources:
		_last_available_hearts = st.resources.available_hearts
	_refresh_seats()

	# PRD Task #80 & #98: 校验制作宝石主按钮可用性前置守卫 (无未解咒神明时置灰并提示)
	if btn_mode_craft:
		var has_unpurified := st.has_unpurified_eternal()
		if not has_unpurified:
			btn_mode_craft.disabled = true
			btn_mode_craft.tooltip_text = "【无法合成 💎】神殿中没有需要供奉解除诅咒的永恒者。"
		else:
			btn_mode_craft.disabled = false
			btn_mode_craft.tooltip_text = "【💎 制作宝石】消耗手牌素材打入河流合成 💎，并飞向神殿净化神明诅咒。"

# -------------------------------------------------------------
# 场域插槽与石门圈数刷新
# -------------------------------------------------------------
func _refresh_field() -> void:
	var st := engine.get_state()
	var row_boxes := [row_mountain_slots, row_cave_slots, row_camp_slots]

	for r in range(FieldState.ROWS_COUNT):
		var laps: int = st.field.get_row_laps(r)
		var cap: int = maxi(st.field.get_row_capacity(r), clampi(FieldState.MIN_SLOTS_PER_ROW + laps, FieldState.MIN_SLOTS_PER_ROW, FieldState.MAX_SLOTS_PER_ROW))
		if st.phase == GameState.Phase.AWAITING_REVIVAL_CHOICE and r == st.pending_revival_row:
			cap = FieldState.MIN_SLOTS_PER_ROW + laps
		var is_sealed: bool = st.field.is_row_sealed(r)
		var target_box: HBoxContainer = row_boxes[r] if r < row_boxes.size() else null

		# 动态卡槽扩展
		if r < field_slot_nodes.size() and target_box != null:
			while field_slot_nodes[r].size() < cap:
				var new_s: int = field_slot_nodes[r].size()
				var new_slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
				target_box.add_child(new_slot)
				new_slot.setup(r, new_s, false)
				new_slot.slot_clicked.connect(_on_slot_clicked)
				field_slot_nodes[r].append(new_slot)

		# 渲染当前开放卡槽中的卡牌 (差异化比对更新)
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
					if slot_node.current_card_id != -1 or slot_node.is_occupied():
						slot_node.clear_card_view()
				else:
					if slot_node.current_card_id != cid:
						var card: CardInstance = st.get_card(cid)
						var cv := create_card_view_for_instance(card)
						slot_node.set_card_view(cv, cid)

	_sync_field_slots_width()

	# 刷新右侧石门封印圈数纯净展示
	var laps_0: int = st.field.row_laps[0] if st.field.row_laps.size() > 0 else 0
	var laps_1: int = st.field.row_laps[1] if st.field.row_laps.size() > 1 else 0
	var laps_2: int = st.field.row_laps[2] if st.field.row_laps.size() > 2 else 0

	if seal_bonus_0:
		if st.field.is_row_sealed(0):
			seal_bonus_0.text = "⛺ 营地卡已派出\n(山脉已封印)"
		elif st.phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
			seal_bonus_0.text = "⛺ 【营地卡就绪】\n请点选放置目标行！"
		else:
			seal_bonus_0.text = "第4回石门: %d/4\n奖励: ⛺ 营地卡" % laps_0
	if seal_bonus_1:
		seal_bonus_1.text = "第4回石门: %d/4\n奖励: 恢复心心" % laps_1
	if seal_bonus_2:
		seal_bonus_2.text = "第4回石门: %d/4\n奖励: ★黄金星5" % laps_2

	# Task #81: 统一同步营地奖励卡放置引导横幅与目标行空槽位高亮
	_sync_camp_reward_guidance()

func _refresh_seats() -> void:
	var st := engine.get_state()
	var is_mummy_phase: bool = (st.phase == GameState.Phase.AWAITING_MUMMY_DRAW)
	for p in st.players:
		if seat_panel_nodes.has(p.seat_id):
			var sp: PlayerSeatPanel = seat_panel_nodes[p.seat_id]
			sp.update_data(p.hand.size(), p.draw_pile.size(), p.seat_id == st.current_seat_id)
			if is_mummy_phase:
				if not p.draw_pile.is_empty():
					sp.set_targetable(true, "▼ 抽取 1 张 (余 %d)" % p.draw_pile.size())
				else:
					sp.set_targetable(false)
			elif state_machine != null and state_machine.current_state == InputStateMachine.State.GIVE_MODE and p.seat_id != st.current_seat_id:
				sp.set_targetable(true)
			else:
				sp.set_targetable(false)

func create_card_view_for_instance(card: CardInstance) -> Control:
	return _create_card_view(card)

func _create_card_view(card: CardInstance) -> Control:
	if card == null or card.definition == null:
		return null
	var def := card.definition
	if def.card_type == CardDefinition.CardType.ABILITY:
		var av: AbilityCardView = PREFAB_ABILITY_CARD.instantiate()
		av.setup_from_instance(card)
		return av
	else:
		var nv: NumberCardView = PREFAB_NUMBER_CARD.instantiate()
		nv.setup_from_instance(card)
		return nv

# -------------------------------------------------------------
# 事件转发与 Presenter 委托
# -------------------------------------------------------------
func _on_resources_changed(avail_hearts: int, _spent_hearts: int, _jewels: int, _stars: int) -> void:
	if workshop_presenter and engine:
		workshop_presenter.refresh_resources(engine.get_state())
	# PRD #95: 响应心心恢复事件（如骷髅回心 / 石门回心），播放恢复心心代币脉冲动效
	if _last_available_hearts >= 0 and avail_hearts > _last_available_hearts:
		var restored_idx: int = avail_hearts - 1
		if restored_idx >= 0 and restored_idx < heart_token_nodes.size():
			var tok: ResourceToken = heart_token_nodes[restored_idx]
			if tok and tok.has_method("pulse_restore"):
				tok.pulse_restore()
		if engine and engine.get_state() and engine.get_state().resources:
			var r := engine.get_state().resources
			var msg := "💀 心心恢复成功！（当前可用 %d/%d）" % [r.available_hearts, r.max_hearts]
			if _pending_ability_feedback == "":
				_pending_ability_feedback = msg
			on_feedback_updated(msg, false)
	_last_available_hearts = avail_hearts

# PRD #95: C-4 木乃伊逐张选库抽牌开始
func _on_mummy_draw_started(_seat_id: int, total_draws: int) -> void:
	refresh_all()
	var msg := "🏺【木乃伊·法老亡魂引渡】还需抽取 %d/%d 张，请点击任意有余牌的玩家/魔像牌库（可抽自身牌库）！" % [total_draws, total_draws]
	_pending_ability_feedback = msg
	on_feedback_updated(msg, false)

# PRD #95: C-4 木乃伊单张抽牌完成
func _on_mummy_card_drawn(_seat_id: int, target_seat_id: int, card_instance_id: int, remaining_draws: int) -> void:
	refresh_all()
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	var target_p: PlayerState = st.get_player(target_seat_id)
	var t_name: String = target_p.seat_name if target_p else ("席位 %d" % target_seat_id)
	var card_name: String = _format_card_brief(st.get_card(card_instance_id))

	if hand_presenter and hand_presenter.has_method("highlight_drawn_card"):
		hand_presenter.highlight_drawn_card(card_instance_id)

	if remaining_draws > 0:
		var total_cnt: int = st.pending_mummy_drawn_cards.size() + remaining_draws
		var msg := "🏺 已从【%s】牌库抽得【%s】加入手牌！还需继续选择抽取 %d/%d 张。" % [t_name, card_name, remaining_draws, total_cnt]
		_pending_ability_feedback = msg
		on_feedback_updated(msg, false)
	else:
		var msg := "🏺 木乃伊【法老亡魂引渡】完成：最后从【%s】抽得【%s】加入手牌！" % [t_name, card_name]
		_pending_ability_feedback = msg
		on_feedback_updated(msg, false)

# PRD #95: B-1 多人模式幽灵全员明牌公开讨论
func _on_ghost_hands_revealed(_seat_id: int) -> void:
	refresh_all()
	open_ghost_reveal_dialog()
	var msg := "👻【幽灵·摄魂洞察】全员手牌已揭示！讨论完毕后请点击弹窗底部按钮归还手牌并结束本回合。"
	_pending_ability_feedback = msg
	on_feedback_updated(msg, false)

func open_ghost_reveal_dialog() -> void:
	if ghost_reveal_dialog == null:
		ghost_reveal_dialog = GhostRevealDialog.new()
		add_child(ghost_reveal_dialog)
		ghost_reveal_dialog.discussion_finished.connect(_on_ghost_discussion_finished)
	ghost_reveal_dialog.open_dialog(engine)

func _on_ghost_discussion_finished() -> void:
	if state_machine:
		state_machine.confirm_end_ghost_discussion()
	refresh_all()

# PRD #95: B-1 单人模式幽灵全魔像各抽 1 张播报
func _on_ghost_solo_draw_resolved(_seat_id: int, drawn_by_seat: Dictionary) -> void:
	refresh_all()
	if engine == null or engine.get_state() == null:
		return
	var st := engine.get_state()
	var parts: Array[String] = []
	var any_drawn := false
	for p in st.players:
		var drawn_cid: int = int(drawn_by_seat.get(p.seat_id, -1))
		if drawn_cid >= 0:
			any_drawn = true
			parts.append("%s(+1)" % p.seat_name)
		else:
			parts.append("%s(牌库已空)" % p.seat_name)
	var msg: String
	if any_drawn:
		msg = "👻 幽灵【摄魂洞察】生效：%s，各魔像已分别从自身牌库免费抽 1 张手牌！" % "、".join(parts)
	else:
		msg = "👻 幽灵【摄魂洞察】已生效，但所有魔像牌库均已枯竭，未抽到新牌。"
	_pending_ability_feedback = msg
	on_feedback_updated(msg, false)

func _format_card_brief(card: CardInstance) -> String:
	if card == null or card.definition == null:
		return "未知卡牌"
	if card.is_rare_wild():
		return "稀有神鹿 R"
	if card.definition.card_type == CardDefinition.CardType.ABILITY:
		return InputStateMachine.get_ability_short_name(card.definition.ability_id) + "能力卡"
	var cname := ThemeStyles.get_suit_name_cn(card.definition.primary_color)
	return "%s %d" % [cname, card.get_effective_number()]

func _on_eternal_state_changed(_id, _row) -> void:
	if revival_coordinator and engine:
		revival_coordinator.refresh_eternals(engine.get_state())

func _on_curse_appeased_event(et_id) -> void:
	# Task #98: 启用表现层同步且非 headless 自动跳过时，暂缓神座视觉跳变，待 💎 飞抵诅咒锚点瞬间再刷新净化态
	if (
		sync_controller != null
		and is_instance_valid(sync_controller)
		and not sync_controller.should_auto_skip()
		and engine != null
		and engine.lifecycle != null
		and engine.lifecycle.require_presentation_sync
	):
		if revival_area != null:
			revival_area.defer_purify_visual(StringName(et_id))
		return
	if revival_coordinator and engine:
		revival_coordinator.refresh_eternals(engine.get_state())

## 响应核心引擎表现层同步请求 (Task #94 & #98)
func _on_presentation_sync_requested(_sync_id: int, context: Dictionary) -> void:
	_last_sync_handled_purify = false
	var purified_et_id: StringName = context.get("purified_eternal_id", &"")
	if purified_et_id != &"":
		_last_sync_handled_purify = true
		var recipe_id: StringName = context.get("used_recipe_id", &"")
		var shrine_slot: int = int(context.get("purified_shrine_slot", -1))
		_play_jewel_purify_vfx(recipe_id, shrine_slot, purified_et_id)
		return

	# 非宝石净化路径：若本步行动点亮了新黄金星（如达成 A 组能力卡星 6 / 封印石门星 5），触发星标弹出票据
	if engine != null and engine.get_state() != null and is_inside_tree():
		var st := engine.get_state()
		var stars_collected := st.resources.star_count
		for i in range(star_token_nodes.size()):
			var tok: ResourceToken = star_token_nodes[i]
			if tok != null and not tok.is_active and i < stars_collected:
				tok.set_token(ResourceToken.TokenType.STAR, true)
				var star_ticket := acquire_presentation_ticket("star_pop", 1.5)
				CardAnimator.pop_star(tok, get_tree(), func():
					release_presentation_ticket(star_ticket)
				)

func _on_terrain_changed(row_index: int, new_terrain: StringName, old_terrain: StringName, remaining_count: int) -> void:
	if terrain_presenter:
		terrain_presenter.on_terrain_changed(row_index, new_terrain, old_terrain, remaining_count)

func _on_river_bonus_triggered(_seat: int, _card_id: int) -> void:
	_on_feedback_updated("✦ 河流满溢！Seat %d 获得专属稀有奖励牌，河流已被洗入弃牌旋涡！" % _seat, false)
	if river_presenter:
		river_presenter.on_river_bonus_triggered(_card_id)

func _on_river_cleared() -> void:
	if river_presenter:
		river_presenter.on_river_cleared()

func _on_eternal_revival_choice_requested(row_index: int, candidate_ids: Array[StringName]) -> void:
	if revival_coordinator:
		revival_coordinator.on_eternal_revival_choice_requested(row_index, candidate_ids)

func _on_camp_reward_triggered(_triggering_seat: int, _camp_card_id: int) -> void:
	_sync_camp_reward_guidance()

func _on_camp_reward_placed(_seat_id: int, _target_row: int, _slot: int, _card_id: int) -> void:
	_sync_camp_reward_guidance()

# Task #81: 创建顶部高辨识度营地卡获得与放置引导悬浮横幅 (零遮挡、不修改 .tscn 节点树)
func _ensure_camp_guidance_banner() -> void:
	if camp_guidance_banner != null and is_instance_valid(camp_guidance_banner):
		return
	camp_guidance_banner = PanelContainer.new()
	camp_guidance_banner.name = "CampGuidanceBanner"
	camp_guidance_banner.visible = false
	camp_guidance_banner.z_index = 45
	camp_guidance_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	camp_guidance_banner.anchor_left = 0.5
	camp_guidance_banner.anchor_right = 0.5
	camp_guidance_banner.anchor_top = 0.0
	camp_guidance_banner.anchor_bottom = 0.0
	camp_guidance_banner.offset_left = -350.0
	camp_guidance_banner.offset_right = 350.0
	camp_guidance_banner.offset_top = 10.0
	camp_guidance_banner.offset_bottom = 64.0
	camp_guidance_banner.pivot_offset = Vector2(350.0, 27.0)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.22, 0.16, 0.96)
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(3)
	sb.border_color = Color(1.0, 0.86, 0.26, 1.0)
	sb.shadow_color = Color(0.22, 0.94, 0.58, 0.65)
	sb.shadow_size = 12
	sb.content_margin_left = 20.0
	sb.content_margin_right = 20.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	camp_guidance_banner.add_theme_stylebox_override("panel", sb)

	camp_guidance_label = Label.new()
	camp_guidance_label.name = "CampGuidanceLabel"
	camp_guidance_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	camp_guidance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	camp_guidance_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	camp_guidance_label.text = "⛺ 获得营地卡！请点击下方高亮的空槽位放置营地卡"
	camp_guidance_label.add_theme_font_size_override("font_size", 18)
	camp_guidance_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.72, 1.0))
	camp_guidance_banner.add_child(camp_guidance_label)

	add_child(camp_guidance_banner)

# Task #81: 统一驱动营地卡待放置阶段的醒目引导横幅与合法空槽位高亮
func _sync_camp_reward_guidance() -> void:
	if engine == null or engine.get_state() == null:
		return
	_ensure_camp_guidance_banner()
	var st := engine.get_state()

	if st.phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
		# 1. 清空所有非合法目标的残余高亮
		for r in range(field_slot_nodes.size()):
			for s in range(field_slot_nodes[r].size()):
				field_slot_nodes[r][s].set_legal(false)
		for r_slot in river_slot_nodes:
			r_slot.set_legal(false)
		if stage_ability_slot:
			stage_ability_slot.set_legal(false)
		if vortex_slot:
			vortex_slot.set_legal(false)

		# 2. 严格依据核心 PlacementValidator 高亮所有合法目标行的首个空槽位
		for r in range(FieldState.ROWS_COUNT):
			var check := PlacementValidator.validate_camp_reward_placement(st, st.pending_camp_reward_seat, r)
			if not check.is_valid:
				continue
			var empty_s := st.field.get_first_empty_slot(r)
			if empty_s >= 0 and r < field_slot_nodes.size() and empty_s < field_slot_nodes[r].size():
				field_slot_nodes[r][empty_s].set_camp_highlight(true)

		# 3. 展示顶部高辨识度醒目横幅并启动脉动反馈
		if camp_guidance_banner != null and is_instance_valid(camp_guidance_banner):
			var was_hidden := not camp_guidance_banner.visible
			camp_guidance_banner.visible = true
			if camp_guidance_label != null:
				camp_guidance_label.text = "⛺ 获得营地卡！请点击下方高亮的空槽位放置营地卡"
			if was_hidden and is_inside_tree():
				if _camp_banner_tween and _camp_banner_tween.is_valid():
					_camp_banner_tween.kill()
				camp_guidance_banner.scale = Vector2(0.88, 0.88)
				camp_guidance_banner.modulate = Color.WHITE
				var pop_tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				pop_tween.tween_property(camp_guidance_banner, "scale", Vector2.ONE, 0.24)
				_camp_banner_tween = create_tween().set_loops()
				_camp_banner_tween.tween_property(camp_guidance_banner, "modulate", Color(1.12, 1.12, 1.04, 1.0), 0.55)
				_camp_banner_tween.tween_property(camp_guidance_banner, "modulate", Color.WHITE, 0.55)

		on_feedback_updated("🏕️ 【营地奖励触发】上层山脉第 4 轮已通关！请直接点击中层或下层高亮空槽打出【⛺ 营地奖励卡】！", false)
	else:
		# 退出营地卡待放置态：立即隐藏顶部横幅并彻底清除营地专属高亮
		if _camp_banner_tween and _camp_banner_tween.is_valid():
			_camp_banner_tween.kill()
			_camp_banner_tween = null
		if camp_guidance_banner != null and is_instance_valid(camp_guidance_banner):
			camp_guidance_banner.visible = false
			camp_guidance_banner.scale = Vector2.ONE
			camp_guidance_banner.modulate = Color.WHITE
		for r in range(field_slot_nodes.size()):
			for s in range(field_slot_nodes[r].size()):
				var slot_node: CardSlot = field_slot_nodes[r][s]
				if slot_node.is_camp_highlight:
					slot_node.set_legal(false)

# -------------------------------------------------------------
# 状态机信号响应
# -------------------------------------------------------------
func _on_highlight_slots_requested(legal_slots: Array) -> void:
	# Task #81 防冲刷守卫：处于营地奖励卡待放置阶段时，阻断 cancel_to_idle() 等空高亮信号抹除营地目标槽高亮
	if engine != null and engine.get_state() != null and engine.get_state().phase == GameState.Phase.AWAITING_CAMP_REWARD_TARGET:
		_sync_camp_reward_guidance()
		return

	for r in range(field_slot_nodes.size()):
		for s in range(field_slot_nodes[r].size()):
			field_slot_nodes[r][s].set_legal(false)
	for r_slot in river_slot_nodes:
		r_slot.set_legal(false)
		
	var stage_legal := false
	var vortex_legal := false
	for slot_info in legal_slots:
		if slot_info is Dictionary:
			if slot_info.get("is_stage_zone", false) == true:
				stage_legal = true
			if slot_info.get("is_vortex", false) == true:
				vortex_legal = true
			var is_riv: bool = slot_info.get("is_river", false)
			var r: int = slot_info.get("row", -1)
			var s: int = slot_info.get("slot", -1)
			if is_riv:
				if s >= 0 and s < river_slot_nodes.size() and s < 5:
					river_slot_nodes[s].set_legal(true)
			elif not slot_info.get("is_stage_zone", false) and not slot_info.get("is_vortex", false):
				if r >= 0 and r < field_slot_nodes.size() and s >= 0 and s < field_slot_nodes[r].size():
					field_slot_nodes[r][s].set_legal(true)

	if stage_ability_slot:
		stage_ability_slot.set_legal(stage_legal)
	if vortex_slot:
		vortex_slot.set_legal(vortex_legal)

func _on_stage_ability_slot_clicked(card_id: int) -> void:
	if state_machine:
		state_machine.play_card_to_stage_zone(card_id)

func _on_vortex_slot_clicked(card_id: int) -> void:
	if state_machine:
		state_machine.play_card_to_vortex(card_id)

func _on_vortex_inspect_requested() -> void:
	open_vortex_inspect()

func _on_ability_vortex_inspect_requested(_ability_id: StringName, _card_id: int) -> void:
	open_vortex_inspect(true, true)

func open_vortex_inspect(p_select_mode: bool = false, p_filter_rare_only: bool = false) -> void:
	hide_tooltip(true)
	if vortex_inspect_dialog == null or not is_instance_valid(vortex_inspect_dialog):
		vortex_inspect_dialog = VortexInspectDialog.new()
		vortex_inspect_dialog.card_selected.connect(_on_vortex_dialog_card_selected)
	if is_inside_tree():
		UILayers.mount_to_layer(self, vortex_inspect_dialog, UILayers.LAYER_MODAL)
	elif vortex_inspect_dialog.get_parent() == null:
		add_child(vortex_inspect_dialog)
	vortex_inspect_dialog.open_dialog(engine, p_select_mode, p_filter_rare_only)

func _on_vortex_dialog_card_selected(card_id: int) -> void:
	if state_machine and state_machine.current_state == InputStateMachine.State.ABILITY_TARGET_MODE:
		if state_machine.pending_ability_id == &"ABILITY_MEDUSA":
			state_machine.select_medusa_vortex_card(card_id)

func _on_feedback_updated(text: String, is_warning: bool) -> void:
	if not is_warning and _pending_ability_feedback != "" and text.begins_with("当前轮到"):
		var preserved := _pending_ability_feedback
		_pending_ability_feedback = ""
		on_feedback_updated(preserved, false)
		return
	if is_warning or not text.begins_with("当前轮到"):
		_pending_ability_feedback = ""
	on_feedback_updated(text, is_warning)

func on_feedback_updated(text: String, is_warning: bool) -> void:
	if rule_explanation_label:
		rule_explanation_label.text = text
		rule_explanation_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4) if is_warning else Color(0.9, 0.9, 0.9))

func _on_state_changed(new_state: InputStateMachine.State, context: Dictionary) -> void:
	if btn_mode_play:
		btn_mode_play.modulate = Color(1.2, 1.2, 1.0) if new_state == InputStateMachine.State.PLAY_MODE else Color.WHITE
	if btn_mode_craft:
		btn_mode_craft.modulate = Color(1.2, 1.2, 1.0) if new_state == InputStateMachine.State.CRAFT_MODE else Color.WHITE
	if btn_mode_give:
		btn_mode_give.modulate = Color(1.2, 1.2, 1.0) if new_state == InputStateMachine.State.GIVE_MODE else Color.WHITE
	if btn_cancel_action:
		btn_cancel_action.visible = (new_state != InputStateMachine.State.IDLE)
	if give_sub_panel:
		give_sub_panel.visible = (new_state == InputStateMachine.State.GIVE_MODE)
	if btn_confirm_craft:
		btn_confirm_craft.visible = (new_state == InputStateMachine.State.CRAFT_MODE)

	var selected_card_id: int = context.get("selected_card_id", -1)
	var selected_cards: Array = context.get("selected_cards", [])
	var craft_cards: Array = context.get("selected_cards", [])
	var give_card_id: int = context.get("give_card_id", -1)
	var extra_card_id: int = context.get("extra_discard", -1)
	var active_recipe: StringName = context.get("recipe", &"")
	var target_seat: int = context.get("target_seat", -1)
	var craft_stage: int = context.get("craft_stage", 1)

	for cid in hand_card_nodes:
		var node = hand_card_nodes[cid]
		if is_instance_valid(node) and node.has_method("set_selected"):
			var is_sel: bool = (cid == selected_card_id) or selected_cards.has(cid) or craft_cards.has(cid) or (cid == give_card_id) or (cid == extra_card_id)
			node.set_selected(is_sel)
		
	if workshop_presenter and engine:
		workshop_presenter.highlight_active_recipe(active_recipe, engine.get_state())
	
	var st_phase: int = engine.get_state().phase if (engine and engine.get_state()) else GameState.Phase.NORMAL
	var is_mummy_phase: bool = (st_phase == GameState.Phase.AWAITING_MUMMY_DRAW)
	for sid in seat_panel_nodes:
		var sp: PlayerSeatPanel = seat_panel_nodes[sid]
		if is_mummy_phase:
			var p_mummy := engine.get_state().get_player(sid)
			if p_mummy and not p_mummy.draw_pile.is_empty():
				sp.set_targetable(true, "▼ 抽取 1 张 (余 %d)" % p_mummy.draw_pile.size())
			else:
				sp.set_targetable(false)
		elif new_state == InputStateMachine.State.GIVE_MODE and sid != engine.get_state().current_seat_id:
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

	var target_slot: int = context.get("target_slot", -1)
	if revival_area and is_instance_valid(revival_area):
		var is_craft: bool = (new_state == InputStateMachine.State.CRAFT_MODE)
		var is_witch_eternal: bool = (new_state == InputStateMachine.State.ABILITY_TARGET_MODE and context.get("ability_id", &"") == &"ABILITY_WITCH" and context.get("step", "") == "SELECT_ETERNAL")
		revival_area.update_craft_selection(is_craft or is_witch_eternal, target_slot, 2 if is_witch_eternal else craft_stage)

func _on_slot_clicked(row: int, slot: int, is_river: bool) -> void:
	state_machine.on_slot_clicked(row, slot, is_river)

func _get_recipe_jewel_start_pos(recipe_id: StringName) -> Vector2:
	if recipe_id != &"" and recipe_buttons.has(recipe_id):
		var btn: Button = recipe_buttons[recipe_id]
		if btn != null and is_instance_valid(btn) and btn.is_inside_tree():
			var j_tok: Control = btn.get_node_or_null("JewelToken") as Control
			if j_tok != null and j_tok.is_inside_tree():
				return j_tok.global_position + j_tok.size * 0.5
			return btn.global_position + btn.size * 0.5
	if btn_confirm_craft != null and is_instance_valid(btn_confirm_craft) and btn_confirm_craft.is_inside_tree():
		return btn_confirm_craft.global_position + btn_confirm_craft.size * 0.5
	if jewel_workshop != null and is_instance_valid(jewel_workshop) and jewel_workshop.is_inside_tree():
		return jewel_workshop.global_position + jewel_workshop.size * 0.5
	return global_position

func _play_jewel_purify_vfx(recipe_id: StringName, slot_idx: int, eternal_id: StringName) -> void:
	var resolved_slot: int = slot_idx
	if resolved_slot < 0 and eternal_id != &"" and engine != null and engine.get_state() != null:
		resolved_slot = engine.get_state().revival_shrine.find(eternal_id)

	var target_node: Control = null
	var curse_anchor: Vector2 = Vector2.INF
	if resolved_slot >= 0 and revival_area != null and resolved_slot < revival_area.slot_panels.size():
		target_node = revival_area.slot_panels[resolved_slot]
		curse_anchor = revival_area.get_curse_anchor_global_pos(resolved_slot)

	var start_pos: Vector2 = _get_recipe_jewel_start_pos(recipe_id)
	var ticket_id: int = acquire_presentation_ticket("jewel_purify", 2.5)

	# 飞行命中前暂缓该神座切换为已净化，先刷新工坊（让配方上的 💎 立刻变为已取走暗态）
	if revival_area != null and eternal_id != &"" and ticket_id > 0:
		revival_area.defer_purify_visual(eternal_id)
	if workshop_presenter != null and engine != null and engine.get_state() != null:
		workshop_presenter.refresh_resources(engine.get_state())

	CardAnimator.animate_jewel_fly_and_purify(
		start_pos,
		target_node,
		self,
		get_tree(),
		0.48,
		func():
			if revival_area != null and is_instance_valid(revival_area) and eternal_id != &"":
				revival_area.clear_deferred_purify_visual(eternal_id)
			refresh_all()
			release_presentation_ticket(ticket_id),
		curse_anchor,
		func():
			if revival_area != null and is_instance_valid(revival_area):
				if eternal_id != &"":
					revival_area.clear_deferred_purify_visual(eternal_id)
				revival_area.refresh_view()
	)

func _on_action_executed(cmd: GameCommand, result: ValidationResult) -> void:
	if result.is_valid:
		if _last_sync_handled_purify:
			_last_sync_handled_purify = false
			_refresh_field()
			return

		if cmd is CraftJewelCommand:
			_play_jewel_purify_vfx(cmd.recipe_id, cmd.target_shrine_slot, cmd.chosen_eternal_id)
			_refresh_field()
			return
		elif cmd is PlayCardCommand and cmd.ability_target_eternal_id != &"":
			_play_jewel_purify_vfx(cmd.ability_recipe_id, cmd.ability_target_shrine_slot, cmd.ability_target_eternal_id)
			_refresh_field()
			return

		if cmd is PlayCardCommand and engine and engine.get_state():
			var st_after := engine.get_state()
			var played_card := st_after.get_card(cmd.card_instance_id)
			var ab_id: StringName = played_card.definition.ability_id if (played_card and played_card.definition) else &""
			if cmd.destination == PlayCardCommand.DestinationType.VORTEX and ab_id == &"ABILITY_SKELETON":
				var r := st_after.resources
				if _pending_ability_feedback.contains("心心恢复成功"):
					var msg := "💀 骷髅【亡者复苏之骨】生效：成功恢复 1 颗心心！（当前可用 %d/%d）" % [r.available_hearts, r.max_hearts]
					_pending_ability_feedback = msg
					on_feedback_updated(msg, false)
				else:
					var msg := "💀 骷髅【亡者复苏之骨】已打入弃牌区（心心已满，未产生恢复效果）。"
					_pending_ability_feedback = msg
					on_feedback_updated(msg, false)
			elif cmd.destination == PlayCardCommand.DestinationType.STAGE_ZONE:
				var et_short := InputStateMachine.get_ability_short_name(ab_id)
				var cnt: int = st_after.stage_a_abilities_played.size()
				var msg: String
				if cnt >= 3:
					msg = "★ 远古传承共鸣达成！集齐 3 张 A 组能力卡（含【%s】），获得【黄金星 6】！" % et_short
				else:
					msg = "✦ 【%s】已供奉至关卡板块区！（A 组能力卡收集进度：%d/3）" % [et_short, cnt]
				_pending_ability_feedback = msg
				on_feedback_updated(msg, false)

		refresh_all()
	else:
		_on_feedback_updated("操作失败: %s" % result.error_message, true)

func _sync_field_slots_width() -> void:
	var row_boxes := [row_mountain_slots, row_cave_slots, row_camp_slots]
	if terrain_presenter:
		terrain_presenter.sync_field_slots_width(row_boxes, field_slot_nodes)
	else:
		for r in range(FieldState.ROWS_COUNT):
			var target_box: HBoxContainer = row_boxes[r] if r < row_boxes.size() else null
			if target_box:
				var slot_count: int = field_slot_nodes[r].size() if r < field_slot_nodes.size() else FieldState.MIN_SLOTS_PER_ROW
				target_box.custom_minimum_size.x = float(114 * slot_count + 10 * (slot_count - 1))

# -------------------------------------------------------------
# 节点装配与静态结构构建
# -------------------------------------------------------------
func _build_board_static_structure() -> void:
	# 1. 构建场域 3x4 初始插槽
	var row_boxes := [row_mountain_slots, row_cave_slots, row_camp_slots]
	for r in range(FieldState.ROWS_COUNT):
		var target_box: HBoxContainer = row_boxes[r] if r < row_boxes.size() else null
		if target_box:
			for child in target_box.get_children():
				child.queue_free()
		var row_slots: Array[CardSlot] = []
		for s in range(FieldState.MIN_SLOTS_PER_ROW):
			var slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
			if target_box:
				target_box.add_child(slot)
			slot.setup(r, s, false)
			slot.slot_clicked.connect(_on_slot_clicked)
			row_slots.append(slot)
		field_slot_nodes.append(row_slots)
	
	_sync_field_slots_width()
		
	# 2. 构建生命之河 6 插槽 (前 5 格 Slot 0~4 为普通河流卡槽，物理分隔后接第 6 格 Slot 5 独立 R 牌展台)
	if river_slots_container:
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
				divider_line.color = Color(0.83, 0.69, 0.22, 0.25)
				divider_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
				divider_line.anchor_left = 0.5
				divider_line.anchor_right = 0.5
				divider_line.anchor_top = 0.0
				divider_line.anchor_bottom = 1.0
				divider_line.offset_left = -0.5
				divider_line.offset_right = 0.5
				divider.add_child(divider_line)
				river_slots_container.add_child(divider)

			var r_slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
			river_slots_container.add_child(r_slot)
			r_slot.setup(-1, s, true)
			if s == 5:
				r_slot.set_as_reward_slot(true, "✦ R牌池 ✦")
			r_slot.slot_clicked.connect(_on_slot_clicked)
			river_slot_nodes.append(r_slot)

		# 在 Slot 5 右侧增加保护留白，确保悬停扇形展开不触碰 VSeparator 或被截断
		var right_pad := Control.new()
		right_pad.name = "RareDeckRightPad"
		right_pad.custom_minimum_size = Vector2(16, 0)
		right_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		river_slots_container.add_child(right_pad)
			
	# 3. 黄金星级轨道 (4 颗星代币)
	if star_track_box:
		for child in star_track_box.get_children():
			child.queue_free()
		star_token_nodes.clear()
		for i in range(4):
			var tok: ResourceToken = PREFAB_TOKEN.instantiate()
			tok.set_token(ResourceToken.TokenType.STAR, false)
			star_track_box.add_child(tok)
			star_token_nodes.append(tok)
			
	# 4. 构建两翼魔像席位（从左上起手按顺时针闭环排布）
	if left_seats_container and right_seats_container:
		for child in left_seats_container.get_children():
			child.queue_free()
		for child in right_seats_container.get_children():
			child.queue_free()
		seat_panel_nodes.clear()
		var players: Array = engine.get_state().players
		var total_players: int = players.size()
		var left_indices: Array[int] = []
		var right_indices: Array[int] = []
		match total_players:
			2:
				left_indices = [0]
				right_indices = [1]
			3:
				left_indices = [0, 2]
				right_indices = [1]
			4:
				left_indices = [0, 3]
				right_indices = [1, 2]
			_:
				# 1 人或 >4 人兜底分支：安全分栏且防止索引越界
				var split_idx: int = ceili(total_players / 2.0)
				for i in range(split_idx):
					left_indices.append(i)
				for i in range(split_idx, total_players):
					right_indices.append(i)
		var wings := [
			{"container": left_seats_container, "indices": left_indices},
			{"container": right_seats_container, "indices": right_indices}
		]
		for wing in wings:
			var container: VBoxContainer = wing["container"]
			var indices: Array[int] = wing["indices"]
			for idx in indices:
				if idx >= 0 and idx < total_players:
					var p: PlayerState = players[idx]
					var sp: PlayerSeatPanel = PREFAB_SEAT_PANEL.instantiate()
					sp.setup(p.seat_id, p.seat_name)
					sp.seat_clicked.connect(_on_seat_panel_clicked)
					container.add_child(sp)
					seat_panel_nodes[p.seat_id] = sp

func _on_seat_panel_clicked(sid: int) -> void:
	if engine and engine.get_state() and engine.get_state().phase == GameState.Phase.AWAITING_MUMMY_DRAW:
		if state_machine:
			state_machine.submit_mummy_draw_seat(sid)
		return
	if state_machine and state_machine.current_state == InputStateMachine.State.GIVE_MODE:
		state_machine.set_give_target_seat(sid)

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

	var recipe_configs: Dictionary = {
		RuleEngine.RECIPE_1: {"text": "任意 2 张", "tooltip": "消耗手牌中任意 2 张卡牌打入河流，获得 1 颗宝石。"},
		RuleEngine.RECIPE_2: {"text": "任意 3 张", "tooltip": "消耗手牌中任意 3 张卡牌打入河流，获得 1 颗宝石。"},
		RuleEngine.RECIPE_3: {"text": "同色 3 张", "tooltip": "消耗手牌中 3 张相同颜色的卡牌打入河流，获得 1 颗宝石。"},
		RuleEngine.RECIPE_4: {"text": "异色 3 张", "tooltip": "消耗手牌中 3 张不同颜色的卡牌打入河流，获得 1 颗宝石。"},
		RuleEngine.RECIPE_5: {"text": "1 或 9 (1张)", "tooltip": "消耗手牌中 1 张数值为 1 或 9 的卡牌打入河流，获得 1 颗宝石。"},
		RuleEngine.RECIPE_6: {"text": "同数 2 张", "tooltip": "消耗手牌中 2 张相同数字的卡牌打入河流，获得 1 颗宝石。"},
		RuleEngine.RECIPE_7: {"text": "同数 3 张", "tooltip": "消耗手牌中 3 张相同数字的卡牌打入河流，获得 1 颗宝石。"},
		RuleEngine.RECIPE_8: {"text": "1・5・9 ★", "tooltip": "消耗手牌中数字严格为 1、5、9 的 3 张卡牌打入河流，获得 1 颗宝石并激活黄金星 4！"}
	}

	for r_id in recipe_buttons:
		var btn: Button = recipe_buttons[r_id]
		if btn:
			ThemeStyles.apply_button_theme(btn)
			var cfg: Dictionary = recipe_configs.get(r_id, {})
			if not cfg.is_empty():
				btn.text = cfg.get("text", btn.text)
				btn.tooltip_text = cfg.get("tooltip", btn.tooltip_text)
				# 挂载抑制脚本，满足 _make_custom_tooltip 规避原生黑框，同时保留 tooltip_text 供逻辑与测试断言
				if not btn.has_method("_make_custom_tooltip"):
					btn.set_script(preload("res://scenes/ui/SuppressedTooltipButton.gd"))

func _bind_actions() -> void:
	if btn_mode_play and not btn_mode_play.pressed.is_connected(_on_btn_play_pressed):
		btn_mode_play.pressed.connect(_on_btn_play_pressed)
	if btn_mode_craft and not btn_mode_craft.pressed.is_connected(_on_btn_craft_pressed):
		btn_mode_craft.pressed.connect(_on_btn_craft_pressed)
	if btn_mode_give and not btn_mode_give.pressed.is_connected(_on_btn_give_pressed):
		btn_mode_give.pressed.connect(_on_btn_give_pressed)
	if btn_cancel_action and not btn_cancel_action.pressed.is_connected(_on_btn_cancel_pressed):
		btn_cancel_action.pressed.connect(_on_btn_cancel_pressed)
	if btn_confirm_craft and not btn_confirm_craft.pressed.is_connected(_on_btn_confirm_craft_pressed):
		btn_confirm_craft.pressed.connect(_on_btn_confirm_craft_pressed)
	if btn_confirm_give and not btn_confirm_give.pressed.is_connected(_on_btn_confirm_give_pressed):
		btn_confirm_give.pressed.connect(_on_btn_confirm_give_pressed)
	if reset_button and not reset_button.pressed.is_connected(_on_reset_pressed):
		reset_button.pressed.connect(_on_reset_pressed)
	if pause_button and not pause_button.pressed.is_connected(_on_pause_pressed):
		pause_button.pressed.connect(_on_pause_pressed)
	if stage_ability_slot and not stage_ability_slot.slot_clicked.is_connected(_on_stage_ability_slot_clicked):
		stage_ability_slot.slot_clicked.connect(_on_stage_ability_slot_clicked)
	if vortex_slot and not vortex_slot.slot_clicked.is_connected(_on_vortex_slot_clicked):
		vortex_slot.slot_clicked.connect(_on_vortex_slot_clicked)
	if vortex_slot and not vortex_slot.inspect_requested.is_connected(_on_vortex_inspect_requested):
		vortex_slot.inspect_requested.connect(_on_vortex_inspect_requested)
	if revival_area and not revival_area.shrine_slot_selected.is_connected(_on_shrine_slot_selected):
		revival_area.shrine_slot_selected.connect(_on_shrine_slot_selected)
		
	for r_id in recipe_buttons:
		var btn: Button = recipe_buttons[r_id]
		if btn:
			btn.set_meta("recipe_id", r_id)
			for conn in btn.pressed.get_connections():
				if conn.callable.get_method() == "_on_recipe_action_button_pressed":
					btn.pressed.disconnect(conn.callable)
			btn.pressed.connect(_on_recipe_action_button_pressed.bind(btn))

func _on_recipe_action_button_pressed(btn: Button) -> void:
	var r_id = btn.get_meta("recipe_id", &"")
	if r_id != &"":
		_on_recipe_button_pressed(r_id)

func _unhandled_input(event: InputEvent) -> void:
	if ghost_reveal_dialog != null and ghost_reveal_dialog.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
		return
	var is_locked_phase: bool = false
	if engine and engine.get_state():
		var ph := engine.get_state().phase
		is_locked_phase = (ph == GameState.Phase.AWAITING_MUMMY_DRAW or ph == GameState.Phase.AWAITING_GHOST_DISCUSSION)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if state_machine and (state_machine.current_state != InputStateMachine.State.IDLE or is_locked_phase):
				state_machine.cancel_action()
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if state_machine and (state_machine.current_state != InputStateMachine.State.IDLE or is_locked_phase):
			state_machine.cancel_action()
			get_viewport().set_input_as_handled()

func _on_btn_play_pressed() -> void:
	state_machine.cancel_to_idle()

func _on_btn_craft_pressed() -> void:
	if engine and engine.get_state() and not engine.get_state().has_unpurified_eternal():
		var err_msg := "【无法合成】神殿中没有需要供奉解除诅咒的永恒者。"
		_on_feedback_updated(err_msg, true)
		if state_machine:
			state_machine.feedback_updated.emit(err_msg, true)
		return
	state_machine.start_craft_mode(&"")

func _on_btn_give_pressed() -> void:
	state_machine.start_give_mode()

func _on_btn_cancel_pressed() -> void:
	state_machine.cancel_action()

func _on_recipe_button_pressed(r_id: StringName) -> void:
	if state_machine and state_machine.current_state == InputStateMachine.State.ABILITY_TARGET_MODE and state_machine.pending_ability_id == &"ABILITY_WITCH":
		state_machine.select_witch_recipe(r_id)
		return
	state_machine.start_craft_mode(r_id)

func _on_btn_confirm_craft_pressed() -> void:
	state_machine.confirm_action()

func _on_btn_confirm_give_pressed() -> void:
	state_machine.confirm_action()

func _on_shrine_slot_selected(slot_index: int, eternal_id: StringName) -> void:
	if state_machine and state_machine.current_state == InputStateMachine.State.ABILITY_TARGET_MODE and state_machine.pending_ability_id == &"ABILITY_WITCH":
		var st_w := engine.get_state() if engine else null
		if st_w:
			var et_w: EternalState = st_w.get_eternal(eternal_id)
			if et_w and et_w.status == EternalState.Status.PURIFIED:
				_on_feedback_updated("该永恒者此前已被净化解咒，请选择仍在诅咒中的永恒者！", true)
				return
		state_machine.select_witch_target_eternal(slot_index, eternal_id)
		return

	if state_machine and state_machine.current_state == InputStateMachine.State.CRAFT_MODE:
		var st := engine.get_state() if engine else null
		if st:
			var et: EternalState = st.get_eternal(eternal_id)
			if et and et.status == EternalState.Status.PURIFIED:
				_on_feedback_updated("该永恒者此前已被净化解咒，无需重复选择。请选择仍在诅咒中的永恒者！", true)
				return
		state_machine.select_craft_target_eternal(slot_index, eternal_id)

func _on_reset_pressed() -> void:
	if _is_restarting:
		return
	_is_restarting = true
	restart_game_requested.emit()

func _on_pause_pressed() -> void:
	hide_tooltip(true)
	if not pause_requested.get_connections().is_empty():
		pause_requested.emit()
		return
	if pause_dialog == null or not is_instance_valid(pause_dialog):
		pause_dialog = PREFAB_PAUSE_DIALOG.instantiate() as PauseDialog
		pause_dialog.resume_requested.connect(_on_pause_resumed)
		pause_dialog.restart_requested.connect(_on_pause_restarted)
		pause_dialog.return_to_stage_select_requested.connect(_on_pause_return_stage_select)
	if is_inside_tree():
		UILayers.mount_to_layer(self, pause_dialog, UILayers.LAYER_MODAL)
	elif pause_dialog.get_parent() == null:
		add_child(pause_dialog)
	pause_dialog.open_dialog()

func _on_pause_resumed() -> void:
	pass

func _on_pause_restarted() -> void:
	if _is_restarting:
		return
	_is_restarting = true
	restart_game_requested.emit()

func _on_pause_return_stage_select() -> void:
	return_to_stage_select_requested.emit()

# -------------------------------------------------------------
# 悬浮提示支持与装配
# -------------------------------------------------------------
func show_tooltip(data: TooltipData, pos: Vector2 = Vector2.ZERO) -> void:
	_ensure_nodes()
	if hover_tooltip != null:
		hover_tooltip.request_tooltip(data, pos)

func hide_tooltip(immediate: bool = false) -> void:
	if hover_tooltip != null and is_instance_valid(hover_tooltip):
		hover_tooltip.cancel_tooltip(immediate)

func _setup_hover_tips() -> void:
	_ensure_nodes()
	for slot in row_terrain_tags:
		if slot is TerrainCardSlot:
			if not slot.inspect_requested.is_connected(show_tooltip):
				slot.inspect_requested.connect(show_tooltip)
			if not slot.inspect_canceled.is_connected(hide_tooltip):
				slot.inspect_canceled.connect(hide_tooltip)

	if revival_area:
		if not revival_area.inspect_requested.is_connected(show_tooltip):
			revival_area.inspect_requested.connect(show_tooltip)
		if not revival_area.inspect_canceled.is_connected(hide_tooltip):
			revival_area.inspect_canceled.connect(hide_tooltip)

	for r_id in recipe_buttons:
		var btn: Button = recipe_buttons[r_id]
		if btn:
			btn.set_meta("recipe_id", r_id)
			for conn in btn.mouse_entered.get_connections():
				if conn.callable.get_method() == "_on_recipe_button_mouse_entered":
					btn.mouse_entered.disconnect(conn.callable)
			btn.mouse_entered.connect(_on_recipe_button_mouse_entered.bind(btn))
			if not btn.mouse_exited.is_connected(hide_tooltip):
				btn.mouse_exited.connect(hide_tooltip)

func _on_recipe_button_mouse_entered(btn: Button) -> void:
	var r_id = btn.get_meta("recipe_id", null)
	if r_id != null:
		_on_recipe_btn_hovered(r_id, btn)

	if river_slots_container:
		river_slots_container.mouse_filter = Control.MOUSE_FILTER_PASS
		if not river_slots_container.mouse_entered.is_connected(_on_river_hovered):
			river_slots_container.mouse_entered.connect(_on_river_hovered)
		if not river_slots_container.mouse_exited.is_connected(hide_tooltip):
			river_slots_container.mouse_exited.connect(hide_tooltip)

	if river_rare_preview:
		river_rare_preview.mouse_filter = Control.MOUSE_FILTER_PASS
		if not river_rare_preview.mouse_entered.is_connected(_on_river_hovered):
			river_rare_preview.mouse_entered.connect(_on_river_hovered)
		if not river_rare_preview.mouse_exited.is_connected(hide_tooltip):
			river_rare_preview.mouse_exited.connect(hide_tooltip)

	if heart_count_label:
		heart_count_label.mouse_filter = Control.MOUSE_FILTER_PASS
		if not heart_count_label.mouse_entered.is_connected(_on_heart_hovered):
			heart_count_label.mouse_entered.connect(_on_heart_hovered)
		if not heart_count_label.mouse_exited.is_connected(hide_tooltip):
			heart_count_label.mouse_exited.connect(hide_tooltip)

	if star_track_box:
		star_track_box.mouse_filter = Control.MOUSE_FILTER_PASS
		if not star_track_box.mouse_entered.is_connected(_on_star_hovered):
			star_track_box.mouse_entered.connect(_on_star_hovered)
		if not star_track_box.mouse_exited.is_connected(hide_tooltip):
			star_track_box.mouse_exited.connect(hide_tooltip)

func _on_recipe_btn_hovered(r_id: Variant, btn: Button) -> void:
	var hand := []
	var is_used: bool = false
	if engine and engine.get_state():
		var cur_seat: int = engine.get_state().current_seat_id
		var p_state: PlayerState = engine.get_state().get_player(cur_seat)
		if p_state:
			hand = p_state.hand
		if engine.get_state().resources:
			is_used = engine.get_state().is_recipe_used(r_id)
	var data := TooltipData.build_recipe_tooltip_data(r_id, hand, is_used)
	data.source_node = btn
	show_tooltip(data)

func _on_river_hovered() -> void:
	var r_count: int = 0
	var rare_rem: int = 3
	if engine and engine.get_state():
		r_count = engine.get_state().river_cards.size()
		var deck: Array = engine.get_state().river_rare_deck
		rare_rem = 0
		for cid in deck:
			var card := engine.get_state().get_card(cid)
			if card and not card.is_game_over_card():
				rare_rem += 1
	var data := TooltipData.build_river_tooltip_data(r_count, rare_rem)
	data.source_node = river_slots_container
	show_tooltip(data)

func _on_heart_hovered() -> void:
	var cur_h: int = 3
	var max_h: int = 3
	if engine and engine.get_state() and engine.get_state().resources:
		cur_h = engine.get_state().resources.available_hearts
		max_h = engine.get_state().resources.max_hearts
	var data := TooltipData.build_heart_tooltip_data(cur_h, max_h)
	data.source_node = heart_count_label
	show_tooltip(data)

func _on_star_hovered() -> void:
	var cur_s: int = 0
	var tgt_s: int = 4
	var routes: Array = []
	if engine and engine.get_state() and engine.get_state().resources:
		cur_s = engine.get_state().resources.star_count
		tgt_s = 4
	var data := TooltipData.build_star_tooltip_data(cur_s, tgt_s, routes)
	data.source_node = star_track_box
	show_tooltip(data)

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
	if recipe_columns == null:
		recipe_columns = get_node_or_null("RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox/RecipeColumns") as Control
	if recipe_grid == null:
		recipe_grid = recipe_columns if recipe_columns != null else (get_node_or_null("RootMargin/MainVBox/BodyHBox/LeftJewelWorkshop/Margin/VBox/RecipeBox/RecipeGrid") as Control)

	recipe_buttons.clear()
	var recipe_ids := [
		RuleEngine.RECIPE_1, RuleEngine.RECIPE_2, RuleEngine.RECIPE_3, RuleEngine.RECIPE_4,
		RuleEngine.RECIPE_5, RuleEngine.RECIPE_6, RuleEngine.RECIPE_7, RuleEngine.RECIPE_8
	]
	for i in range(8):
		var btn_node: Button = find_child("BtnRecipe%d" % (i + 1), true, false) as Button
		if btn_node:
			recipe_buttons[recipe_ids[i]] = btn_node

	if btn_recipe_basic == null:
		btn_recipe_basic = recipe_buttons.get(RuleEngine.RECIPE_1, null)
	if btn_recipe_color == null:
		btn_recipe_color = recipe_buttons.get(RuleEngine.RECIPE_4, null)
	if btn_recipe_159 == null:
		btn_recipe_159 = recipe_buttons.get(RuleEngine.RECIPE_8, null)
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
	if stage_ability_slot == null:
		stage_ability_slot = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/StageAbilitySlot") as PanelContainer
	if ability_slot_label == null:
		if stage_ability_slot != null:
			ability_slot_label = stage_ability_slot.get_node_or_null("AbilitySlotLabel") as Label
		else:
			ability_slot_label = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/AbilitySlotLabel") as Label
	if vortex_slot == null:
		vortex_slot = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/VortexSlot") as PanelContainer
	if vortex_slot_label == null:
		if vortex_slot != null:
			vortex_slot_label = vortex_slot.get_node_or_null("VortexSlotLabel") as Label
		else:
			vortex_slot_label = get_node_or_null("RootMargin/MainVBox/BodyHBox/RightObjectivePanel/Margin/VBox/VortexSlotLabel") as Label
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
	if hover_tooltip == null or not is_instance_valid(hover_tooltip):
		hover_tooltip = get_node_or_null("UniversalHoverTooltip") as UniversalHoverTooltip
		if hover_tooltip == null and is_inside_tree():
			hover_tooltip = PREFAB_HOVER_TOOLTIP.instantiate()
	if hover_tooltip != null and is_instance_valid(hover_tooltip) and is_inside_tree():
		UILayers.mount_to_layer(self, hover_tooltip, UILayers.LAYER_TOOLTIP)
