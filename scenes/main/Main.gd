# 游戏主入口总控 (连接 GameEngine、BoardView 与结算弹窗)
extends Control

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_GAME_OVER := preload("res://scenes/ui/GameOverDialog.tscn")

var engine: GameEngine
var board_view: BoardView
var game_over_dialog: GameOverDialog

func _ready() -> void:
	_start_game()

func _start_game(seed_val: int = 0) -> void:
	# 清理旧视图
	for child in get_children():
		child.queue_free()
		
	# 实例化核心纯逻辑引擎
	engine = GameEngine.new()
	var _state := engine.initialize_stage_a(seed_val)
	
	# 连接全局胜负事件
	var ev := engine.get_events()
	ev.game_victory.connect(_on_game_victory)
	ev.game_defeat.connect(_on_game_defeat)
	
	# 创建桌面总视图
	board_view = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	add_child(board_view)
	board_view.restart_game_requested.connect(func(): _start_game(randi()))
	
	# 创建胜负结算对话框
	game_over_dialog = PREFAB_GAME_OVER.instantiate()
	add_child(game_over_dialog)
	game_over_dialog.restart_requested.connect(func(): _start_game(randi()))

func _on_game_victory(_reason: String) -> void:
	if game_over_dialog and engine:
		var st := engine.get_state()
		game_over_dialog.show_victory(st.turn_count, st.resources.star_count)

func _on_game_defeat(_seat: int, reason: String) -> void:
	if game_over_dialog and engine:
		var st := engine.get_state()
		game_over_dialog.show_defeat(reason, st.turn_count)
