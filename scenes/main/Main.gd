class_name Main
extends Control

## 《永恒牌》主程序生命周期总调度 (Main Root Controller)
## 遵循 DOC-DESIGN-2026-STAGEA-FLOW-V1 全景流转架构与 PRD #99 五级 CanvasLayer 层级治理规范

const PREFAB_TITLE := preload("res://scenes/title/TitleScreen.tscn")
const PREFAB_STAGE_SELECT := preload("res://scenes/stages/StageSelectScreen.tscn")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_GAME_OVER := preload("res://scenes/ui/GameOverDialog.tscn")
const PREFAB_PAUSE := preload("res://scenes/ui/PauseDialog.tscn")
const PREFAB_SETTINGS := preload("res://scenes/ui/SettingsDialog.tscn")
const PREFAB_HANDOVER := preload("res://scenes/ui/TurnHandoverOverlay.tscn")
const PREFAB_HANDBOOK := preload("res://scenes/ui/RuleHandbookDialog.tscn")
const PREFAB_ART_SANDBOX := preload("res://scenes/tools/ArtTestSandbox.tscn")

var router: SceneRouter
var engine: GameEngine
var board_view: BoardView
var presentation_sync: PresentationSyncController = null
var game_over_dialog: GameOverDialog
var pause_dialog: PauseDialog
var settings_dialog: SettingsDialog = null
var handover_overlay: TurnHandoverOverlay
var rule_handbook_dialog: Control = null

var title_screen: TitleScreen
var stage_select_screen: StageSelectScreen
var _fallback_run_config: StageRunConfig = null
var _last_synced_router_mode: SceneRouter.GameMode = SceneRouter.GameMode.SOLO_GOLEM

var current_run_config: StageRunConfig:
	get:
		var gs := _get_game_session()
		if gs != null:
			return gs.current_run_config
		return _fallback_run_config
	set(value):
		_fallback_run_config = value
		var gs := _get_game_session()
		if gs != null:
			gs.set_run_config(value)

## 五级常驻 CanvasLayer 容器映射 (layer_id -> CanvasLayer)
var _ui_layers: Dictionary = {}

func _get_game_session() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/GameSession")
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameSession")
	return null

func _ready() -> void:
	TranslationServer.set_locale("zh_CN")
	router = SceneRouter.new()
	_last_synced_router_mode = router.current_mode
	if not router.mode_changed.is_connected(_on_router_mode_changed):
		router.mode_changed.connect(_on_router_mode_changed)
	var gs := _get_game_session()
	if gs != null and gs.has_signal("mode_changed"):
		if not gs.mode_changed.is_connected(_on_session_mode_changed):
			gs.mode_changed.connect(_on_session_mode_changed)
	_ensure_ui_layers()
	show_title_screen()

func _exit_tree() -> void:
	var gs := _get_game_session()
	if gs != null and gs.has_signal("mode_changed") and gs.mode_changed.is_connected(_on_session_mode_changed):
		gs.mode_changed.disconnect(_on_session_mode_changed)
	if router != null and router.mode_changed.is_connected(_on_router_mode_changed):
		router.mode_changed.disconnect(_on_router_mode_changed)

func _on_router_mode_changed(new_mode: SceneRouter.GameMode) -> void:
	_last_synced_router_mode = new_mode
	var gs := _get_game_session()
	if gs != null and int(gs.current_mode) != int(new_mode):
		gs.set_mode(new_mode as int)

func _on_session_mode_changed(new_mode: int) -> void:
	if router != null:
		router.current_mode = new_mode as SceneRouter.GameMode
		router.active_controller_type = "SoloGolemController" if new_mode == 0 else "PassAndPlayController"
		_last_synced_router_mode = router.current_mode

## 初始化并确保 5 个常驻 CanvasLayer 容器就绪
func _ensure_ui_layers() -> void:
	for layer_id in UILayers.ORDERED_LAYERS:
		var layer_name: StringName = UILayers.LAYER_NODE_NAMES[layer_id]
		var existing := get_node_or_null(NodePath(layer_name))
		var canvas_layer: CanvasLayer = null
		if existing is CanvasLayer and is_instance_valid(existing):
			canvas_layer = existing as CanvasLayer
			canvas_layer.layer = layer_id
			canvas_layer.follow_viewport_enabled = false
			canvas_layer.offset = Vector2.ZERO
			canvas_layer.scale = Vector2.ONE
			canvas_layer.rotation = 0.0
		else:
			canvas_layer = UILayers.create_canvas_layer(layer_name, layer_id)
			add_child(canvas_layer)
		_ui_layers[layer_id] = canvas_layer

## 对外暴露的统一渲染层查询接口 (供 UILayers.resolve_layer 向上追溯使用)
func get_ui_layer(layer_id: int) -> CanvasLayer:
	_ensure_ui_layers()
	return _ui_layers.get(layer_id, null) as CanvasLayer

## 清除各层内的动态视窗与弹窗节点，严禁销毁 5 个常驻 CanvasLayer 容器本身
func _clear_screens() -> void:
	# 切屏/重开前按严格三步清理：1. 中止调度器动画与FX -> 2. 刷新同步控制器 -> 3. 销毁视图节点
	if board_view != null and is_instance_valid(board_view) and board_view.anim_scheduler != null and is_instance_valid(board_view.anim_scheduler):
		board_view.anim_scheduler.cancel_all()
	if presentation_sync != null and is_instance_valid(presentation_sync):
		presentation_sync.force_flush()
		presentation_sync.setup(null, null)
	presentation_sync = null

	_ensure_ui_layers()
	var protected_layers: Array = _ui_layers.values()
	for layer in protected_layers:
		if layer is CanvasLayer and is_instance_valid(layer):
			for child in layer.get_children():
				child.queue_free()
	for child in get_children():
		if not (child in protected_layers):
			child.queue_free()

	title_screen = null
	stage_select_screen = null
	board_view = null
	handover_overlay = null
	pause_dialog = null
	settings_dialog = null
	game_over_dialog = null
	rule_handbook_dialog = null

## 显示主菜单/标题界面
func show_title_screen() -> void:
	_clear_screens()
	var gs := _get_game_session()
	if gs != null:
		gs.clear_engine()
		gs.set_screen(gs.ScreenId.TITLE)
	title_screen = PREFAB_TITLE.instantiate()
	UILayers.mount_to_layer(self, title_screen, UILayers.LAYER_SCREEN)
	title_screen.mode_selected.connect(_on_mode_selected)
	title_screen.run_config_selected.connect(func(cfg): current_run_config = cfg)
	title_screen.handbook_opened.connect(_on_handbook_opened)
	title_screen.settings_opened.connect(_on_settings_opened)
	title_screen.art_sandbox_opened.connect(show_art_sandbox)
	title_screen.exit_game_requested.connect(func(): get_tree().quit())

## 打开美术测试沙盒场景
func show_art_sandbox() -> void:
	_clear_screens()
	var sandbox: ArtTestSandbox = PREFAB_ART_SANDBOX.instantiate()
	UILayers.mount_to_layer(self, sandbox, UILayers.LAYER_SCREEN)
	sandbox.exit_requested.connect(show_title_screen)

## 打开诸神图鉴与规则手册
func _on_handbook_opened() -> void:
	if board_view and is_instance_valid(board_view):
		board_view.hide_tooltip(true)
	if rule_handbook_dialog == null or not is_instance_valid(rule_handbook_dialog):
		rule_handbook_dialog = PREFAB_HANDBOOK.instantiate()
	UILayers.mount_to_layer(self, rule_handbook_dialog, UILayers.LAYER_MODAL)
	rule_handbook_dialog.open_dialog()

## 打开全局音频与系统设置弹窗（局内与局外通用）
func _on_settings_opened() -> void:
	if board_view and is_instance_valid(board_view):
		board_view.hide_tooltip(true)
	if settings_dialog == null or not is_instance_valid(settings_dialog):
		settings_dialog = PREFAB_SETTINGS.instantiate() as SettingsDialog
	UILayers.mount_to_layer(self, settings_dialog, UILayers.LAYER_MODAL)
	settings_dialog.open_dialog()

## 选定模式后进入战役大地图
func _on_mode_selected(_mode: SceneRouter.GameMode) -> void:
	show_stage_select_screen()

## 显示关卡选择大地图
func show_stage_select_screen() -> void:
	_clear_screens()
	var gs := _get_game_session()
	if gs != null:
		if _fallback_run_config != null and gs.current_run_config == null:
			gs.set_run_config(_fallback_run_config)
		gs.set_screen(gs.ScreenId.STAGE_SELECT)
	stage_select_screen = PREFAB_STAGE_SELECT.instantiate()
	if current_run_config != null:
		stage_select_screen.set_run_config(current_run_config)
	UILayers.mount_to_layer(self, stage_select_screen, UILayers.LAYER_SCREEN)
	stage_select_screen.stage_started.connect(_on_stage_started)
	stage_select_screen.embark_requested.connect(_on_embark_requested)
	stage_select_screen.returned_to_title.connect(show_title_screen)
	stage_select_screen.settings_opened.connect(_on_settings_opened)

func _on_embark_requested(config: StageRunConfig) -> void:
	current_run_config = config
	start_gameplay(String(config.stage_id))

## 开启对局
func _on_stage_started(stage_id: String) -> void:
	start_gameplay(stage_id)

func start_gameplay(stage_id: String, seed_val: int = 0) -> void:
	_clear_screens()

	var gs := _get_game_session()
	var explicit_router_mode_changed: bool = (router != null and router.current_mode != _last_synced_router_mode)
	var preserved_router_mode: SceneRouter.GameMode = router.current_mode if router != null else SceneRouter.GameMode.SOLO_GOLEM

	var cfg: StageRunConfig = current_run_config
	if cfg == null:
		cfg = StageRunConfig.create_solo_golems(StringName(stage_id))
	elif stage_id != "":
		cfg.stage_id = StringName(stage_id)

	if gs != null:
		gs.set_screen(gs.ScreenId.GAMEPLAY)
		engine = gs.start_new_engine(cfg, seed_val, true)
		if explicit_router_mode_changed:
			gs.set_mode(preserved_router_mode as int)
		if stage_id != "":
			gs.current_stage_id = CampaignProgress.normalize_stage_id(stage_id)
		if router != null:
			router.current_stage_id = gs.current_stage_id
	else:
		_fallback_run_config = cfg
		engine = GameEngine.new()
		engine.set_presentation_sync_enabled(true)
		var _state := engine.initialize_stage_a(cfg, seed_val)

	# 连接核心事件
	var ev := engine.get_events()
	ev.game_victory.connect(_on_game_victory)
	ev.game_defeat.connect(_on_game_defeat)
	# 2. 创建桌面总视图（先挂载至 ScreenLayer 再 setup，确保内部 Tooltip 精准归层）与表现层同步控制器 (Task #94 & #99)
	presentation_sync = PresentationSyncController.new()
	presentation_sync.name = "PresentationSyncController"
	add_child(presentation_sync)

	board_view = PREFAB_BOARD_VIEW.instantiate()
	UILayers.mount_to_layer(self, board_view, UILayers.LAYER_SCREEN)
	board_view.setup(engine)
	presentation_sync.setup(engine, board_view.state_machine)
	board_view.set_presentation_sync_controller(presentation_sync)
	board_view.restart_game_requested.connect(func(): start_gameplay(stage_id, randi()))
	board_view.return_to_stage_select_requested.connect(show_stage_select_screen)
	board_view.pause_requested.connect(_on_pause_requested)
	board_view.settings_requested.connect(_on_settings_opened)

	# 3. 挂载本地多人换人遮罩至 HandoverLayer (70)（默认保持隐藏，不阻塞席位轮转视觉演示）
	handover_overlay = PREFAB_HANDOVER.instantiate()
	UILayers.mount_to_layer(self, handover_overlay, UILayers.LAYER_HANDOVER)
	handover_overlay.hide()
	var is_pass_and_play: bool = (gs.current_mode == gs.GameMode.PASS_AND_PLAY) if gs != null else (router != null and router.current_mode == SceneRouter.GameMode.PASS_AND_PLAY)
	if is_pass_and_play:
		ev.turn_started.connect(func(_seat_id: int, _turn_number: int = 0):
			if board_view and is_instance_valid(board_view):
				board_view.hide_tooltip(true)
		)

	# 4. 创建单一暂停菜单并挂载至 ModalLayer (50)
	pause_dialog = PREFAB_PAUSE.instantiate()
	UILayers.mount_to_layer(self, pause_dialog, UILayers.LAYER_MODAL)
	board_view.pause_dialog = pause_dialog
	pause_dialog.settings_requested.connect(_on_settings_opened)
	pause_dialog.restart_requested.connect(func(): start_gameplay(stage_id, randi()))
	pause_dialog.return_to_stage_select_requested.connect(show_stage_select_screen)

	# 5. 创建胜负结算对话框并挂载至 ModalLayer (50)
	game_over_dialog = PREFAB_GAME_OVER.instantiate()
	UILayers.mount_to_layer(self, game_over_dialog, UILayers.LAYER_MODAL)
	game_over_dialog.restart_requested.connect(func(): start_gameplay(stage_id, randi()))
	game_over_dialog.stage_select_requested.connect(show_stage_select_screen)
	game_over_dialog.next_stage_requested.connect(func(nxt_id: String):
		var gs_nxt := _get_game_session()
		if gs_nxt != null:
			gs_nxt.select_stage(nxt_id)
		var next_cfg := current_run_config
		if next_cfg != null:
			next_cfg.stage_id = StringName(nxt_id)
			if gs_nxt != null:
				gs_nxt.set_run_config(next_cfg)
		if router != null:
			router.current_stage_id = CampaignProgress.normalize_stage_id(nxt_id)
		start_gameplay(nxt_id, randi())
	)

func _on_pause_requested() -> void:
	if board_view and is_instance_valid(board_view):
		board_view.hide_tooltip(true)
	if pause_dialog and is_instance_valid(pause_dialog):
		pause_dialog.open_dialog()

func _on_game_victory(_reason: String) -> void:
	if board_view and is_instance_valid(board_view):
		board_view.hide_tooltip(true)
	if engine:
		var st := engine.get_state()
		var stars: int = st.resources.star_count
		var turns: int = st.turn_count
		# 持久化存档（由 GameSession + SaveService 统一规范化关卡 ID 与难度）
		var gs := _get_game_session()
		if gs != null:
			gs.record_stage_victory(stars, turns)
			if router != null:
				router.load_save_data()
		elif router != null:
			router.record_stage_victory(router.current_stage_id, stars, turns)
		if game_over_dialog:
			var ctx := SettlementContext.create_context(true, current_run_config, turns, stars)
			game_over_dialog.show_victory_context(ctx)

func _on_game_defeat(_seat: int, reason: String) -> void:
	if board_view and is_instance_valid(board_view):
		board_view.hide_tooltip(true)
	if game_over_dialog and engine:
		var st := engine.get_state()
		var ctx := SettlementContext.create_context(false, current_run_config, st.turn_count, 0, reason)
		game_over_dialog.show_defeat_context(ctx)
