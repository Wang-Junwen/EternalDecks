class_name StageSelectScreen
extends Control

## 战役选关大地图 (Campaign Stage Selection)
## 遵循 PRD 与工程设计规约，呈现 Stage A ~ Stage F 六大关卡展台卡片，暗金锁链封印拦截，战备检视与难度选择闭环

signal stage_started(stage_id: String)
signal embark_requested(config: StageRunConfig)
signal returned_to_title()

const PREFAB_STAGE_CARD := preload("res://scenes/stages/StageCard.tscn")
const PREFAB_STAGE_DETAILS := preload("res://scenes/ui/StageDetailsPanel.tscn")
const PREFAB_DIFFICULTY_DLG := preload("res://scenes/ui/DifficultyDialog.tscn")
const StageDetailsPanelScript := preload("res://scenes/ui/StageDetailsPanel.gd")
const DifficultyDialogScript := preload("res://scenes/ui/DifficultyDialog.gd")

@onready var title_label: Label = $TopBar/TitleLabel
@onready var stage_container: HBoxContainer = $StageCarousel/StageContainer
@onready var briefing_label: Label = $BriefingPanel/VBoxContainer/BriefingLabel
@onready var start_btn: Button = $BriefingPanel/VBoxContainer/StartButton
@onready var back_btn: Button = $TopBar/BackButton
@onready var mode_label: Label = $TopBar/ModeLabel if has_node("TopBar/ModeLabel") else null

var router: SceneRouter = null
var current_run_config: StageRunConfig = null
var selected_stage_id: String = "STAGE_A"
var card_nodes: Dictionary = {} # stage_id -> StageCard

# 弹窗与抽屉引用
var stage_details_panel: Control = null
var difficulty_dialog: Control = null

func _ready() -> void:
	if router == null:
		router = SceneRouter.new()
	_ensure_components()
	_init_buttons()
	_build_stage_cards()
	_update_briefing(selected_stage_id)
	_update_mode_display()

func _ensure_components() -> void:
	if title_label == null and has_node("TopBar/TitleLabel"):
		title_label = $TopBar/TitleLabel
	if stage_container == null and has_node("StageCarousel/StageContainer"):
		stage_container = $StageCarousel/StageContainer
	if briefing_label == null and has_node("BriefingPanel/VBoxContainer/BriefingLabel"):
		briefing_label = $BriefingPanel/VBoxContainer/BriefingLabel
	if start_btn == null and has_node("BriefingPanel/VBoxContainer/StartButton"):
		start_btn = $BriefingPanel/VBoxContainer/StartButton
	if back_btn == null and has_node("TopBar/BackButton"):
		back_btn = $TopBar/BackButton

	# 确保战备详情浮层
	if stage_details_panel == null:
		stage_details_panel = get_node_or_null("StageDetailsPanel") as Control
		if stage_details_panel == null:
			stage_details_panel = PREFAB_STAGE_DETAILS.instantiate()
			add_child(stage_details_panel)
		if not stage_details_panel.difficulty_requested.is_connected(_on_details_difficulty_requested):
			stage_details_panel.difficulty_requested.connect(_on_details_difficulty_requested)

	# 确保难度选择弹窗
	if difficulty_dialog == null:
		difficulty_dialog = get_node_or_null("DifficultyDialog") as Control
		if difficulty_dialog == null:
			difficulty_dialog = PREFAB_DIFFICULTY_DLG.instantiate()
			add_child(difficulty_dialog)
		if not difficulty_dialog.embark_confirmed.is_connected(_on_difficulty_embark_confirmed):
			difficulty_dialog.embark_confirmed.connect(_on_difficulty_embark_confirmed)

	# 确保模式指示文本
	if mode_label == null:
		mode_label = get_node_or_null("TopBar/ModeLabel") as Label
		if mode_label == null and has_node("TopBar"):
			mode_label = Label.new()
			mode_label.name = "ModeLabel"
			mode_label.add_theme_font_size_override("font_size", 14)
			mode_label.add_theme_color_override("font_color", Color(0.8, 0.85, 0.95))
			$TopBar.add_child(mode_label)

func _init_buttons() -> void:
	if back_btn and not back_btn.pressed.is_connected(_on_back_pressed):
		back_btn.pressed.connect(_on_back_pressed)
		ThemeStyles.apply_button_theme(back_btn)
	if start_btn and not start_btn.pressed.is_connected(_on_start_pressed):
		start_btn.pressed.connect(_on_start_pressed)
		ThemeStyles.apply_button_theme(start_btn)

## 外部传入当前运行配置 (单人/多人模式与人数)
func set_run_config(config: StageRunConfig) -> void:
	current_run_config = config
	_ensure_components()
	_update_mode_display()

func _update_mode_display() -> void:
	if mode_label:
		if current_run_config != null:
			if current_run_config.game_mode == StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY:
				mode_label.text = "👥 本地多人 (%d人局)" % current_run_config.player_count
			else:
				mode_label.text = "🔮 单人探索 (3魔像)"
		else:
			mode_label.text = "⚔ 标准战役"

## 构建全量 Stage A ~ Stage F 展台卡片
func _build_stage_cards() -> void:
	_ensure_components()
	if stage_container == null:
		return
		
	for child in stage_container.get_children():
		child.queue_free()
	card_nodes.clear()

	# 严格按照官方 6 大关卡标准顺序 A~F 构建
	var stage_order = CampaignProgress.STAGE_ORDER
	var meta_dict = CampaignProgress.STAGE_METADATA

	for s_id in stage_order:
		var meta: Dictionary = meta_dict.get(s_id, {})
		var is_unlocked: bool = false
		if router != null:
			is_unlocked = router.is_stage_unlocked(s_id)
		else:
			is_unlocked = (s_id == "STAGE_A")
			
		var stars: int = 0
		var turns: int = 0
		if router != null and router.campaign_progress != null:
			stars = router.campaign_progress.get_mastery_stars(s_id)
			turns = router.campaign_progress.get_best_turns(s_id)
		elif router != null and router.save_data != null:
			stars = router.save_data.get("stage_stars", {}).get(s_id, 0)
			turns = router.save_data.get("best_turns", {}).get(s_id, 0)
			
		var card: StageCard = PREFAB_STAGE_CARD.instantiate()
		stage_container.add_child(card)
		card.setup(
			s_id,
			meta.get("title", s_id),
			meta.get("subtitle", "(Campaign)"),
			_get_stage_difficulty_stars(s_id),
			meta.get("target_stars", 4),
			is_unlocked,
			stars,
			turns,
			meta.get("prerequisite_stage", "")
		)
		card.stage_clicked.connect(_on_stage_card_clicked)
		card_nodes[s_id] = card

func _get_stage_difficulty_stars(stage_id: String) -> int:
	match stage_id:
		"STAGE_A": return 1
		"STAGE_B": return 2
		"STAGE_C": return 3
		"STAGE_D": return 4
		"STAGE_E": return 4
		"STAGE_F": return 5
		_: return 1

## 点击关卡卡片交互
func _on_stage_card_clicked(stage_id: String) -> void:
	selected_stage_id = stage_id
	_update_briefing(stage_id)
	
	# 如果已解锁，直接唤起右侧战备详情侧边栏/浮层
	var is_unlocked := false
	if router != null:
		is_unlocked = router.is_stage_unlocked(stage_id)
	else:
		is_unlocked = (stage_id == "STAGE_A")
		
	if is_unlocked:
		open_stage_details(stage_id)

func _update_briefing(stage_id: String) -> void:
	var meta: Dictionary = CampaignProgress.STAGE_METADATA.get(stage_id, {})
	var is_unlocked := false
	if router != null:
		is_unlocked = router.is_stage_unlocked(stage_id)
	else:
		is_unlocked = (stage_id == "STAGE_A")
	
	if briefing_label:
		briefing_label.text = "【%s - %s】\n%s\n• 核心目标: 夺取 %d 颗黄金星星 | 阶梯难度: %s" % [
			stage_id,
			meta.get("title", stage_id),
			meta.get("description", ""),
			meta.get("target_stars", 4),
			"★".repeat(_get_stage_difficulty_stars(stage_id))
		]
	if start_btn:
		start_btn.disabled = not is_unlocked
		start_btn.text = "⚔ 立即出征 (START)" if is_unlocked else "🔒 关卡封印中"

## 打开战备详情检视浮层
func open_stage_details(stage_id: String) -> void:
	_ensure_components()
	if stage_details_panel:
		stage_details_panel.open_for_stage(stage_id)

## 从战备详情跳转至难度选择弹窗
func _on_details_difficulty_requested(stage_id: String) -> void:
	if stage_details_panel:
		stage_details_panel.close_dialog()
	open_difficulty_dialog(stage_id)

## 打开难度选择弹窗
func open_difficulty_dialog(stage_id: String) -> void:
	_ensure_components()
	if difficulty_dialog:
		difficulty_dialog.open_for_stage(stage_id, current_run_config)

## 底部按钮点击：直接出征转场并进入对局
func _on_start_pressed() -> void:
	var is_unlocked := false
	if router != null:
		is_unlocked = router.is_stage_unlocked(selected_stage_id)
	else:
		is_unlocked = (selected_stage_id == "STAGE_A")
		
	if is_unlocked:
		if router != null:
			router.select_stage(selected_stage_id)
		var cfg = current_run_config
		if cfg == null:
			cfg = StageRunConfig.create_solo_golems(selected_stage_id, StageRunConfig.Difficulty.NOVICE)
		embark_requested.emit(cfg)
		stage_started.emit(selected_stage_id)

## 难度选择完成并确认立即出征
func _on_difficulty_embark_confirmed(config: StageRunConfig) -> void:
	current_run_config = config
	if router != null:
		router.select_stage(config.stage_id if config.stage_id != "" else selected_stage_id)
	embark_requested.emit(config)
	stage_started.emit(selected_stage_id)

func _on_back_pressed() -> void:
	returned_to_title.emit()
