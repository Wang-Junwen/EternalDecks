class_name Main
extends Control

## 《永恒牌》主程序生命周期总调度 (Main Root Controller)
## 遵循 DOC-DESIGN-2026-STAGEA-FLOW-V1 全景流转架构

const PREFAB_TITLE := preload("res://scenes/title/TitleScreen.tscn")
const PREFAB_STAGE_SELECT := preload("res://scenes/stages/StageSelectScreen.tscn")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_GAME_OVER := preload("res://scenes/ui/GameOverDialog.tscn")
const PREFAB_PAUSE := preload("res://scenes/ui/PauseDialog.tscn")
const PREFAB_HANDOVER := preload("res://scenes/ui/TurnHandoverOverlay.tscn")
const PREFAB_HANDBOOK := preload("res://scenes/ui/RuleHandbookDialog.tscn")

var router: SceneRouter
var engine: GameEngine
var board_view: BoardView
var presentation_sync: PresentationSyncController = null
var game_over_dialog: GameOverDialog
var pause_dialog: PauseDialog
var handover_overlay: TurnHandoverOverlay
var rule_handbook_dialog: Control = null

var title_screen: TitleScreen
var stage_select_screen: StageSelectScreen
var current_run_config: StageRunConfig = null

func _ready() -> void:
	router = SceneRouter.new()
	show_title_screen()

## 清除所有动态视窗
func _clear_screens() -> void:
	# 切屏/重开前强制清理表现层同步器，防止旧局残留回调污染新局 (Task #94)
	if presentation_sync != null and is_instance_valid(presentation_sync):
		presentation_sync.force_flush()
		presentation_sync.setup(null, null)
	presentation_sync = null
	for child in get_children():
		child.queue_free()

## 显示主菜单/标题界面
func show_title_screen() -> void:
	_clear_screens()
	title_screen = PREFAB_TITLE.instantiate()
	title_screen.router = router
	add_child(title_screen)
	title_screen.mode_selected.connect(_on_mode_selected)
	title_screen.run_config_selected.connect(func(cfg): current_run_config = cfg)
	title_screen.handbook_opened.connect(_on_handbook_opened)
	title_screen.exit_game_requested.connect(func(): get_tree().quit())

## 打开诸神图鉴与规则手册
func _on_handbook_opened() -> void:
	if rule_handbook_dialog == null or not is_instance_valid(rule_handbook_dialog):
		rule_handbook_dialog = PREFAB_HANDBOOK.instantiate()
		add_child(rule_handbook_dialog)
	rule_handbook_dialog.open_dialog()

## 选定模式后进入战役大地图
func _on_mode_selected(_mode: SceneRouter.GameMode) -> void:
	show_stage_select_screen()

## 显示关卡选择大地图
func show_stage_select_screen() -> void:
	_clear_screens()
	stage_select_screen = PREFAB_STAGE_SELECT.instantiate()
	stage_select_screen.router = router
	if current_run_config != null:
		stage_select_screen.set_run_config(current_run_config)
	add_child(stage_select_screen)
	stage_select_screen.stage_started.connect(_on_stage_started)
	stage_select_screen.embark_requested.connect(_on_embark_requested)
	stage_select_screen.returned_to_title.connect(show_title_screen)

func _on_embark_requested(config: StageRunConfig) -> void:
	current_run_config = config
	start_gameplay(String(config.stage_id))

## 开启对局
func _on_stage_started(stage_id: String) -> void:
	start_gameplay(stage_id)

func start_gameplay(stage_id: String, seed_val: int = 0) -> void:
	_clear_screens()
	
	if current_run_config == null:
		current_run_config = StageRunConfig.create_solo_golems(stage_id)
		
	# 1. 实例化纯逻辑引擎并开启表现层动画阻塞同步屏障 (Task #94)
	engine = GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	var _state := engine.initialize_stage_a(current_run_config, seed_val)
	
	# 连接核心事件
	var ev := engine.get_events()
	ev.game_victory.connect(_on_game_victory)
	ev.game_defeat.connect(_on_game_defeat)
	
	# 2. 创建桌面总视图与表现层同步控制器
	presentation_sync = PresentationSyncController.new()
	presentation_sync.name = "PresentationSyncController"
	add_child(presentation_sync)

	board_view = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	add_child(board_view)
	presentation_sync.setup(engine, board_view.state_machine)
	board_view.set_presentation_sync_controller(presentation_sync)
	board_view.restart_game_requested.connect(func(): start_gameplay(stage_id, randi()))
	board_view.return_to_stage_select_requested.connect(show_stage_select_screen)
	
	# 3. 挂载本地多人 Pass-and-Play 换人遮罩
	handover_overlay = PREFAB_HANDOVER.instantiate()
	add_child(handover_overlay)
	if router.current_mode == SceneRouter.GameMode.PASS_AND_PLAY:
		ev.turn_started.connect(func(seat_id: int, _turn_number: int = 0):
			handover_overlay.display_handover(seat_id)
		)
	
	# 4. 创建暂停菜单
	pause_dialog = PREFAB_PAUSE.instantiate()
	add_child(pause_dialog)
	pause_dialog.restart_requested.connect(func(): start_gameplay(stage_id, randi()))
	pause_dialog.return_to_stage_select_requested.connect(show_stage_select_screen)
	
	# 5. 创建胜负结算对话框
	game_over_dialog = PREFAB_GAME_OVER.instantiate()
	add_child(game_over_dialog)
	game_over_dialog.restart_requested.connect(func(): start_gameplay(stage_id, randi()))
	game_over_dialog.stage_select_requested.connect(show_stage_select_screen)
	game_over_dialog.next_stage_requested.connect(func(nxt_id: String):
		if current_run_config != null:
			current_run_config.stage_id = StringName(nxt_id)
		start_gameplay(nxt_id, randi())
	)

func _on_game_victory(_reason: String) -> void:
	if engine:
		var st := engine.get_state()
		var stars: int = st.resources.star_count
		var turns: int = st.turn_count
		# 持久化存档
		router.record_stage_victory(router.current_stage_id, stars, turns)
		if game_over_dialog:
			var ctx := SettlementContext.create_context(true, current_run_config, turns, stars)
			game_over_dialog.show_victory_context(ctx)

func _on_game_defeat(_seat: int, reason: String) -> void:
	if game_over_dialog and engine:
		var st := engine.get_state()
		var ctx := SettlementContext.create_context(false, current_run_config, st.turn_count, 0, reason)
		game_over_dialog.show_defeat_context(ctx)
