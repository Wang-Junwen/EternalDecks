extends Node

## 全局运行态会话枢纽服务 (GameSession Autoload)
## 管理游戏模式、当前关卡、StageRunConfig、GameEngine 生命周期与切屏状态，协调 SaveService
## 注意：严禁声明 class_name，避免遮蔽 project.godot 注册的 Autoload 单例名

enum GameMode {
	SOLO_GOLEM,     ## 单人魔像模式 (Rise of the Golems)
	PASS_AND_PLAY   ## 本地多人同机轮换 (Pass-and-Play)
}

enum ScreenId {
	NONE,
	TITLE,
	STAGE_SELECT,
	GAMEPLAY
}

signal mode_changed(new_mode: GameMode)
signal run_config_changed(config: StageRunConfig)
signal stage_selected(stage_id: String)
signal engine_started(engine: GameEngine, config: StageRunConfig)
signal engine_cleared()
signal screen_changed(screen_id: ScreenId)
signal stage_unlocked(stage_id: String)

var current_mode: GameMode = GameMode.SOLO_GOLEM
var current_stage_id: String = "STAGE_A"
var active_controller_type: String = "SoloGolemController"
var current_run_config: StageRunConfig = null
var current_engine: GameEngine = null
var current_screen: ScreenId = ScreenId.NONE

func _get_save_service() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/SaveService")
	var parent_node := get_parent()
	if parent_node != null:
		return parent_node.get_node_or_null("SaveService")
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("SaveService")
	return null

func _ready() -> void:
	var save_service := _get_save_service()
	if save_service != null and save_service.has_signal("stage_unlocked"):
		if not save_service.stage_unlocked.is_connected(_on_save_service_stage_unlocked):
			save_service.stage_unlocked.connect(_on_save_service_stage_unlocked)

func _exit_tree() -> void:
	var save_service := _get_save_service()
	if save_service != null and save_service.has_signal("stage_unlocked"):
		if save_service.stage_unlocked.is_connected(_on_save_service_stage_unlocked):
			save_service.stage_unlocked.disconnect(_on_save_service_stage_unlocked)

func _on_save_service_stage_unlocked(unlocked_stage_id: String) -> void:
	stage_unlocked.emit(unlocked_stage_id)

## 设置全局游玩模式与对应控制器描述
func set_mode(mode: GameMode) -> void:
	current_mode = mode
	active_controller_type = "SoloGolemController" if mode == GameMode.SOLO_GOLEM else "PassAndPlayController"
	mode_changed.emit(mode)

## 绑定当前对局配置并同步模式与规范化关卡 ID
func set_run_config(config: StageRunConfig) -> void:
	current_run_config = config
	if config != null:
		var target_mode: GameMode = GameMode.PASS_AND_PLAY if config.game_mode == StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY else GameMode.SOLO_GOLEM
		current_mode = target_mode
		active_controller_type = "SoloGolemController" if target_mode == GameMode.SOLO_GOLEM else "PassAndPlayController"
		if String(config.stage_id) != "":
			current_stage_id = CampaignProgress.normalize_stage_id(config.stage_id)
	run_config_changed.emit(config)

## 选择关卡（校验解锁状态并同步 current_run_config.stage_id）
func select_stage(stage_id: String) -> bool:
	if not is_stage_unlocked(stage_id):
		return false
	current_stage_id = CampaignProgress.normalize_stage_id(stage_id)
	if current_run_config != null:
		current_run_config.stage_id = StringName(current_stage_id)
	stage_selected.emit(current_stage_id)
	return true

## 委托 SaveService 获取战役进度；无 SaveService 时兜底返回默认进度
func get_campaign_progress() -> CampaignProgress:
	var save_service := _get_save_service()
	if save_service != null and save_service.has_method("get_campaign_progress"):
		return save_service.get_campaign_progress()
	return CampaignProgress.create_default()

## 委托 SaveService 校验关卡是否已解锁
func is_stage_unlocked(stage_id: String) -> bool:
	var save_service := _get_save_service()
	if save_service != null and save_service.has_method("is_stage_unlocked"):
		return save_service.is_stage_unlocked(stage_id)
	return CampaignProgress.normalize_stage_id(stage_id) == "STAGE_A"

## 实例化并初始化新的纯逻辑对局引擎
func start_new_engine(
	config: StageRunConfig = null,
	seed_val: int = 0,
	sync_enabled: bool = true
) -> GameEngine:
	if config != null:
		set_run_config(config)
	if current_run_config == null:
		set_run_config(StageRunConfig.create_solo_golems(StringName(current_stage_id)))

	current_engine = GameEngine.new()
	current_engine.set_presentation_sync_enabled(sync_enabled)
	current_engine.initialize_stage_a(current_run_config, seed_val)
	engine_started.emit(current_engine, current_run_config)
	return current_engine

## 清理当前引擎实例
func clear_engine() -> void:
	if current_engine != null:
		current_engine = null
		engine_cleared.emit()

## 结算当前或指定关卡胜利并委托 SaveService 持久化
func record_stage_victory(
	stars: int,
	turns: int,
	stage_id: String = "",
	difficulty: Variant = null
) -> Dictionary:
	var target_stage: String = stage_id
	if target_stage == "":
		if current_run_config != null and String(current_run_config.stage_id) != "":
			target_stage = String(current_run_config.stage_id)
		else:
			target_stage = current_stage_id

	var target_diff: Variant = difficulty
	if target_diff == null:
		target_diff = current_run_config.difficulty if current_run_config != null else StageRunConfig.Difficulty.NOVICE

	var save_service := _get_save_service()
	if save_service != null and save_service.has_method("record_stage_victory"):
		return save_service.record_stage_victory(target_stage, stars, turns, target_diff)
	return {}

## 更新当前屏幕标识
func set_screen(screen_id: ScreenId) -> void:
	current_screen = screen_id
	screen_changed.emit(screen_id)

## 重置会话状态（仅供自动化测试夹具使用）
func reset_session_for_test() -> void:
	clear_engine()
	current_run_config = null
	current_stage_id = "STAGE_A"
	current_mode = GameMode.SOLO_GOLEM
	active_controller_type = "SoloGolemController"
	current_screen = ScreenId.NONE
