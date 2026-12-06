class_name StageSelectScreen
extends Control

## 战役选关大地图 (Campaign Stage Selection)
## 遵循 PRD-079 重构规约，呈现 Stage A ~ Stage F 六大关卡画卷展台，暗金扁平滚动条，一体化战备与出征指挥台单链路直通

signal stage_started(stage_id: String)
signal embark_requested(config: StageRunConfig)
signal returned_to_title()
signal settings_opened()

const PREFAB_STAGE_CARD := preload("res://scenes/stages/StageCard.tscn")
const PREFAB_STAGE_BRIEFING := preload("res://scenes/ui/StageBriefingDialog.tscn")
const PREFAB_STAGE_DETAILS := preload("res://scenes/ui/StageDetailsPanel.tscn")
const PREFAB_DIFFICULTY_DLG := preload("res://scenes/ui/DifficultyDialog.tscn")
const PREFAB_SETTINGS_DIALOG := preload("res://scenes/ui/SettingsDialog.tscn")

@onready var title_label: Label = $TopBar/TitleLabel if has_node("TopBar/TitleLabel") else null
@onready var stage_container: HBoxContainer = $StageCarousel/StageContainer if has_node("StageCarousel/StageContainer") else null
@onready var stage_carousel: ScrollContainer = $StageCarousel if has_node("StageCarousel") else null
@onready var back_btn: Button = $TopBar/BackButton if has_node("TopBar/BackButton") else null
@onready var mode_label: Label = $TopBar/ModeLabel if has_node("TopBar/ModeLabel") else null
@onready var settings_btn: Button = $TopBar/SettingsButton if has_node("TopBar/SettingsButton") else null

# 兼容性节点引用 (隐藏保留，防旧单测破损)
@onready var briefing_panel: Control = get_node_or_null("BriefingPanel") as Control
@onready var briefing_label: Label = get_node_or_null("BriefingPanel/VBoxContainer/BriefingLabel") as Label
@onready var start_btn: Button = get_node_or_null("BriefingPanel/VBoxContainer/StartButton") as Button

var router: SceneRouter = null
var current_run_config: StageRunConfig = null
var selected_stage_id: String = "STAGE_A"
var card_nodes: Dictionary = {} # stage_id -> StageCard

# 一体化战备与出征指挥台 (PRD-079 新核心)
var stage_briefing_dialog: StageBriefingDialog = null

# 兼容性弹窗引用 (向下兼容旧接口)
var stage_details_panel: StageDetailsPanel = null
var difficulty_dialog: DifficultyDialog = null
var settings_dialog: SettingsDialog = null

func _get_game_session() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/GameSession")
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("GameSession")
	return null

func _get_save_service() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/SaveService")
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("SaveService")
	return null

func _ready() -> void:
	var gs := _get_game_session()
	var ss := _get_save_service()
	if gs == null and ss == null and router == null:
		router = SceneRouter.new()
	if current_run_config == null and gs != null and gs.current_run_config != null:
		current_run_config = gs.current_run_config
	if ss != null:
		if ss.has_signal("save_loaded") and not ss.save_loaded.is_connected(_on_save_service_loaded):
			ss.save_loaded.connect(_on_save_service_loaded)
		if ss.has_signal("stage_unlocked") and not ss.stage_unlocked.is_connected(_on_save_service_stage_unlocked):
			ss.stage_unlocked.connect(_on_save_service_stage_unlocked)
	_ensure_components()
	_init_buttons()
	_init_scroll_bar()
	_build_stage_cards()
	_update_briefing(selected_stage_id)
	_update_mode_display()
	
	# PRD 明确规范：大地图不呈现割裂的常驻出征按钮
	if briefing_panel:
		briefing_panel.visible = false

func _exit_tree() -> void:
	var ss := _get_save_service()
	if ss != null:
		if ss.has_signal("save_loaded") and ss.save_loaded.is_connected(_on_save_service_loaded):
			ss.save_loaded.disconnect(_on_save_service_loaded)
		if ss.has_signal("stage_unlocked") and ss.stage_unlocked.is_connected(_on_save_service_stage_unlocked):
			ss.stage_unlocked.disconnect(_on_save_service_stage_unlocked)

	if stage_briefing_dialog != null and is_instance_valid(stage_briefing_dialog) and not stage_briefing_dialog.is_queued_for_deletion():
		stage_briefing_dialog.queue_free()
	stage_briefing_dialog = null

	if stage_details_panel != null and is_instance_valid(stage_details_panel) and not stage_details_panel.is_queued_for_deletion():
		stage_details_panel.queue_free()
	stage_details_panel = null

	if difficulty_dialog != null and is_instance_valid(difficulty_dialog) and not difficulty_dialog.is_queued_for_deletion():
		difficulty_dialog.queue_free()
	difficulty_dialog = null

	if settings_dialog != null and is_instance_valid(settings_dialog) and not settings_dialog.is_queued_for_deletion():
		settings_dialog.queue_free()
	settings_dialog = null

func _on_save_service_loaded(_progress: Variant) -> void:
	if is_inside_tree():
		_build_stage_cards()
		_update_briefing(selected_stage_id)

func _on_save_service_stage_unlocked(_stage_id: String) -> void:
	if is_inside_tree():
		_build_stage_cards()
		_update_briefing(selected_stage_id)

func _is_stage_unlocked_compat(stage_id: String) -> bool:
	var ss := _get_save_service()
	if ss != null and ss.has_method("is_stage_unlocked"):
		return ss.is_stage_unlocked(stage_id)
	if router != null:
		return router.is_stage_unlocked(stage_id)
	return CampaignProgress.normalize_stage_id(stage_id) == "STAGE_A"

func _get_stage_stars_compat(stage_id: String) -> int:
	var ss := _get_save_service()
	if ss != null and ss.has_method("get_campaign_progress"):
		var prog: CampaignProgress = ss.get_campaign_progress()
		if prog != null:
			return prog.get_mastery_stars(stage_id)
	if router != null and router.campaign_progress != null:
		return router.campaign_progress.get_mastery_stars(stage_id)
	if router != null and router.save_data != null:
		return int(router.save_data.get("stage_stars", {}).get(stage_id, 0))
	return 0

func _get_stage_best_turns_compat(stage_id: String) -> int:
	var ss := _get_save_service()
	if ss != null and ss.has_method("get_campaign_progress"):
		var prog: CampaignProgress = ss.get_campaign_progress()
		if prog != null:
			return prog.get_best_turns(stage_id)
	if router != null and router.campaign_progress != null:
		return router.campaign_progress.get_best_turns(stage_id)
	if router != null and router.save_data != null:
		return int(router.save_data.get("best_turns", {}).get(stage_id, 0))
	return 0

func _commit_stage_selection(stage_id: String, config: StageRunConfig) -> void:
	var gs := _get_game_session()
	if gs != null:
		gs.select_stage(stage_id)
		if config != null:
			gs.set_run_config(config)
	elif router != null:
		router.select_stage(stage_id)

func _ensure_components() -> void:
	if title_label == null and has_node("TopBar/TitleLabel"):
		title_label = $TopBar/TitleLabel
	if stage_container == null and has_node("StageCarousel/StageContainer"):
		stage_container = $StageCarousel/StageContainer
	if stage_carousel == null and has_node("StageCarousel"):
		stage_carousel = $StageCarousel
	if briefing_panel == null and has_node("BriefingPanel"):
		briefing_panel = $BriefingPanel
	if briefing_label == null and has_node("BriefingPanel/VBoxContainer/BriefingLabel"):
		briefing_label = $BriefingPanel/VBoxContainer/BriefingLabel
	if start_btn == null and has_node("BriefingPanel/VBoxContainer/StartButton"):
		start_btn = $BriefingPanel/VBoxContainer/StartButton
	if back_btn == null and has_node("TopBar/BackButton"):
		back_btn = $TopBar/BackButton
	if mode_label == null and has_node("TopBar/ModeLabel"):
		mode_label = $TopBar/ModeLabel
	if settings_btn == null and has_node("TopBar/SettingsButton"):
		settings_btn = $TopBar/SettingsButton

	# 确保一体化战备与出征指挥台
	if stage_briefing_dialog == null or not is_instance_valid(stage_briefing_dialog):
		stage_briefing_dialog = get_node_or_null("StageBriefingDialog") as StageBriefingDialog
		if stage_briefing_dialog == null:
			stage_briefing_dialog = PREFAB_STAGE_BRIEFING.instantiate()
	if stage_briefing_dialog != null and is_instance_valid(stage_briefing_dialog):
		if is_inside_tree():
			UILayers.mount_to_layer(self, stage_briefing_dialog, UILayers.LAYER_MODAL)
		elif stage_briefing_dialog.get_parent() == null:
			add_child(stage_briefing_dialog)
		if not stage_briefing_dialog.embark_requested.is_connected(_on_briefing_embark_requested):
			stage_briefing_dialog.embark_requested.connect(_on_briefing_embark_requested)

	# 确保兼容性战备详情浮层
	if stage_details_panel == null or not is_instance_valid(stage_details_panel):
		stage_details_panel = get_node_or_null("StageDetailsPanel") as StageDetailsPanel
		if stage_details_panel == null:
			stage_details_panel = PREFAB_STAGE_DETAILS.instantiate()
	if stage_details_panel != null and is_instance_valid(stage_details_panel):
		if is_inside_tree():
			UILayers.mount_to_layer(self, stage_details_panel, UILayers.LAYER_MODAL)
		elif stage_details_panel.get_parent() == null:
			add_child(stage_details_panel)
		if not stage_details_panel.difficulty_requested.is_connected(_on_details_difficulty_requested):
			stage_details_panel.difficulty_requested.connect(_on_details_difficulty_requested)

	# 确保兼容性难度选择弹窗
	if difficulty_dialog == null or not is_instance_valid(difficulty_dialog):
		difficulty_dialog = get_node_or_null("DifficultyDialog") as DifficultyDialog
		if difficulty_dialog == null:
			difficulty_dialog = PREFAB_DIFFICULTY_DLG.instantiate()
	if difficulty_dialog != null and is_instance_valid(difficulty_dialog):
		if is_inside_tree():
			UILayers.mount_to_layer(self, difficulty_dialog, UILayers.LAYER_MODAL)
		elif difficulty_dialog.get_parent() == null:
			add_child(difficulty_dialog)
		if not difficulty_dialog.embark_confirmed.is_connected(_on_difficulty_embark_confirmed):
			difficulty_dialog.embark_confirmed.connect(_on_difficulty_embark_confirmed)

func _init_buttons() -> void:
	if back_btn and not back_btn.pressed.is_connected(_on_back_pressed):
		back_btn.pressed.connect(_on_back_pressed)
		ThemeStyles.apply_button_theme(back_btn)
	if start_btn and not start_btn.pressed.is_connected(_on_start_pressed):
		start_btn.pressed.connect(_on_start_pressed)
		ThemeStyles.apply_button_theme(start_btn)
	if settings_btn and not settings_btn.pressed.is_connected(_on_settings_pressed):
		settings_btn.pressed.connect(_on_settings_pressed)
		ThemeStyles.apply_button_theme(settings_btn)

func _init_scroll_bar() -> void:
	if stage_carousel:
		# 彻底隐藏丑陋的滚动条：遵循游戏大作沉浸式规范，严禁任何桌面级滚动条露出
		stage_carousel.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		stage_carousel.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		var h_bar := stage_carousel.get_h_scroll_bar()
		if h_bar:
			h_bar.visible = false
			h_bar.modulate.a = 0.0
			h_bar.custom_minimum_size = Vector2.ZERO
		var v_bar := stage_carousel.get_v_scroll_bar()
		if v_bar:
			v_bar.visible = false
			v_bar.modulate.a = 0.0
			v_bar.custom_minimum_size = Vector2.ZERO
			
		if not stage_carousel.gui_input.is_connected(_on_stage_carousel_gui_input):
			stage_carousel.gui_input.connect(_on_stage_carousel_gui_input)

## 支持鼠标滚轮在画卷上平滑横向漫游 (PRD 3.2 规范)
func _on_stage_carousel_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			stage_carousel.scroll_horizontal = max(0, stage_carousel.scroll_horizontal - 70)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			stage_carousel.scroll_horizontal += 70
			get_viewport().set_input_as_handled()

## 外部传入当前运行配置 (单人/多人模式与人数)
func set_run_config(config: StageRunConfig) -> void:
	current_run_config = config
	_ensure_components()
	_update_mode_display()

func _update_mode_display() -> void:
	if mode_label:
		if current_run_config != null:
			if current_run_config.game_mode == StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY:
				mode_label.text = tr(LocalizationKeys.UI_STAGE_MODE_MULTI_FMT) % current_run_config.player_count
			else:
				mode_label.text = tr(LocalizationKeys.UI_STAGE_MODE_SOLO_TAG)
		else:
			mode_label.text = tr(LocalizationKeys.UI_STAGE_MODE_DEFAULT)

## 构建全量 Stage A ~ Stage F 展台卡片
func _build_stage_cards() -> void:
	_ensure_components()
	if stage_container == null:
		return
		
	for child in stage_container.get_children():
		child.queue_free()
	card_nodes.clear()

	# 严格按照官方 6 大关卡标准顺序 A~F 构建
	var stage_order: Array[String] = StageDatabase.get_stage_order()
	var meta_dict: Dictionary = CampaignProgress.get_all_stage_metadata()

	# 左侧安全缓冲留白 (防止第一张卡片 Hover 放大 1.03x + 16px 光晕贴边被 ScrollContainer 截断)
	var left_pad := Control.new()
	left_pad.custom_minimum_size = Vector2(24, 1)
	left_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_container.add_child(left_pad)

	for s_id in stage_order:
		var meta: Dictionary = meta_dict.get(s_id, {})
		var is_unlocked: bool = _is_stage_unlocked_compat(s_id)
		var stars: int = _get_stage_stars_compat(s_id)
		var turns: int = _get_stage_best_turns_compat(s_id)
			
		var stage_def: StageDefinition = StageDatabase.get_stage(s_id)
		var diff_stars: int = stage_def.difficulty_stars if stage_def != null else 1
		var card: StageCard = PREFAB_STAGE_CARD.instantiate()
		stage_container.add_child(card)
		card.setup(
			s_id,
			meta.get("title", s_id),
			meta.get("subtitle", "(Campaign)"),
			diff_stars,
			meta.get("target_stars", 4),
			is_unlocked,
			stars,
			turns,
			meta.get("prerequisite_stage", "")
		)
		card.stage_clicked.connect(_on_stage_card_clicked)
		card_nodes[s_id] = card

	var right_pad := Control.new()
	right_pad.custom_minimum_size = Vector2(24, 1)
	right_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_container.add_child(right_pad)

## 点击关卡卡片交互 (单链路选关流: 点击卡片全域直通 StageBriefingDialog)
func _on_stage_card_clicked(stage_id: String) -> void:
	selected_stage_id = stage_id
	_update_briefing(stage_id)
	
	if _is_stage_unlocked_compat(stage_id):
		open_stage_briefing(stage_id)

## 打开一体化战备与出征指挥台
func open_stage_briefing(stage_id: String) -> void:
	_ensure_components()
	if stage_briefing_dialog:
		stage_briefing_dialog.open_for_stage(stage_id, current_run_config)

## 战备指挥台确认出征
func _on_briefing_embark_requested(config: StageRunConfig) -> void:
	current_run_config = config
	var cfg_stage: String = String(config.stage_id) if config != null else ""
	selected_stage_id = cfg_stage if cfg_stage != "" else selected_stage_id
	_commit_stage_selection(selected_stage_id, config)
	embark_requested.emit(config)
	stage_started.emit(selected_stage_id)

func _update_briefing(stage_id: String) -> void:
	var meta: Dictionary = CampaignProgress.get_stage_metadata(stage_id)
	var stage_def: StageDefinition = StageDatabase.get_stage(stage_id)
	var diff_stars: int = stage_def.difficulty_stars if stage_def != null else 1
	var is_unlocked := _is_stage_unlocked_compat(stage_id)
	
	if briefing_label:
		var target_desc: String = (tr(LocalizationKeys.UI_STAGE_TARGET_STARS_FMT) % meta.get("target_stars", 4)) if stage_id == "STAGE_A" else tr(LocalizationKeys.UI_STAGE_TARGET_KEYS)
		briefing_label.text = tr(LocalizationKeys.UI_STAGE_BRIEFING_BAR_FMT) % [
			stage_id,
			meta.get("title", stage_id),
			meta.get("description", ""),
			target_desc,
			"★".repeat(diff_stars)
		]
	if start_btn:
		start_btn.disabled = not is_unlocked
		start_btn.text = tr(LocalizationKeys.UI_STAGE_START_EXPEDITION) if is_unlocked else tr(LocalizationKeys.UI_STAGE_LOCKED_BTN)

## 兼容性：打开战备详情检视浮层
func open_stage_details(stage_id: String) -> void:
	_ensure_components()
	if stage_details_panel:
		stage_details_panel.open_for_stage(stage_id)

## 兼容性：从战备详情跳转至难度选择弹窗
func _on_details_difficulty_requested(stage_id: String) -> void:
	if stage_details_panel:
		stage_details_panel.close_dialog()
	open_difficulty_dialog(stage_id)

## 兼容性：打开难度选择弹窗
func open_difficulty_dialog(stage_id: String) -> void:
	_ensure_components()
	if difficulty_dialog:
		difficulty_dialog.open_for_stage(stage_id, current_run_config)

## 兼容性：底部按钮点击 (直接出征转场并进入对局)
func _on_start_pressed() -> void:
	if _is_stage_unlocked_compat(selected_stage_id):
		var cfg = current_run_config
		if cfg == null:
			cfg = StageRunConfig.create_solo_golems(StringName(selected_stage_id), StageRunConfig.Difficulty.NOVICE)
		_commit_stage_selection(selected_stage_id, cfg)
		embark_requested.emit(cfg)
		stage_started.emit(selected_stage_id)

## 兼容性：难度选择完成并确认立即出征
func _on_difficulty_embark_confirmed(config: StageRunConfig) -> void:
	current_run_config = config
	var cfg_stage: String = String(config.stage_id) if config != null else ""
	var target_stage: String = cfg_stage if cfg_stage != "" else selected_stage_id
	_commit_stage_selection(target_stage, config)
	embark_requested.emit(config)
	stage_started.emit(selected_stage_id)

func _on_back_pressed() -> void:
	returned_to_title.emit()

func _on_settings_pressed() -> void:
	if not settings_opened.get_connections().is_empty():
		settings_opened.emit()
		return
	if settings_dialog == null or not is_instance_valid(settings_dialog):
		settings_dialog = PREFAB_SETTINGS_DIALOG.instantiate() as SettingsDialog
		if is_inside_tree():
			UILayers.mount_to_layer(self, settings_dialog, UILayers.LAYER_MODAL)
		else:
			add_child(settings_dialog)
	if settings_dialog != null:
		settings_dialog.open_dialog()
