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

var router: SceneRouter
var engine: GameEngine
var board_view: BoardView
var game_over_dialog: GameOverDialog
var pause_dialog: PauseDialog
var handover_overlay: TurnHandoverOverlay

var title_screen: TitleScreen
var stage_select_screen: StageSelectScreen

func _ready() -> void:
	router = SceneRouter.new()
	show_title_screen()

## 清除所有动态视窗
func _clear_screens() -> void:
	for child in get_children():
		child.queue_free()

## 显示主菜单/标题界面
func show_title_screen() -> void:
	_clear_screens()
	title_screen = PREFAB_TITLE.instantiate()
	title_screen.router = router
	add_child(title_screen)
	title_screen.mode_selected.connect(_on_mode_selected)
	title_screen.exit_game_requested.connect(func(): get_tree().quit())

## 选定模式后进入战役大地图
func _on_mode_selected(_mode: SceneRouter.GameMode) -> void:
	show_stage_select_screen()

## 显示关卡选择大地图
func show_stage_select_screen() -> void:
	_clear_screens()
	stage_select_screen = PREFAB_STAGE_SELECT.instantiate()
	stage_select_screen.router = router
	add_child(stage_select_screen)
	stage_select_screen.stage_started.connect(_on_stage_started)
	stage_select_screen.returned_to_title.connect(show_title_screen)

## 开启对局
func _on_stage_started(stage_id: String) -> void:
	start_gameplay(stage_id)

func start_gameplay(stage_id: String, seed_val: int = 0) -> void:
	_clear_screens()
	
	# 1. 实例化纯逻辑引擎
	engine = GameEngine.new()
	var _state := engine.initialize_stage_a(seed_val)
	
	# 连接核心事件
	var ev := engine.get_events()
	ev.game_victory.connect(_on_game_victory)
	ev.game_defeat.connect(_on_game_defeat)
	
	# 2. 创建桌面总视图
	board_view = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	add_child(board_view)
	board_view.restart_game_requested.connect(func(): start_gameplay(stage_id, randi()))
	
	# 3. 挂载本地多人 Pass-and-Play 换人遮罩
	handover_overlay = PREFAB_HANDOVER.instantiate()
	add_child(handover_overlay)
	if router.current_mode == SceneRouter.GameMode.PASS_AND_PLAY:
		ev.turn_started.connect(func(seat_id: int):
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

func _on_game_victory(_reason: String) -> void:
	if engine:
		var st := engine.get_state()
		var stars: int = st.resources.star_count
		var turns: int = st.turn_count
		# 持久化存档
		router.record_stage_victory(router.current_stage_id, stars, turns)
		if game_over_dialog:
			game_over_dialog.show_victory(turns, stars)

func _on_game_defeat(_seat: int, reason: String) -> void:
	if game_over_dialog and engine:
		var st := engine.get_state()
		game_over_dialog.show_defeat(reason, st.turn_count)
