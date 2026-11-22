class_name StageSelectScreen
extends Control

## 战役选关大地图 (Campaign Stage Selection)
## 遵循 DOC-DESIGN-2026-STAGEA-FLOW-V1 规格，集成 StageCard 展台卡片与暗金锁链 (OPT-008)

signal stage_started(stage_id: String)
signal returned_to_title()

const PREFAB_STAGE_CARD := preload("res://scenes/stages/StageCard.tscn")

@onready var title_label: Label = $TopBar/TitleLabel
@onready var stage_container: HBoxContainer = $StageCarousel/StageContainer
@onready var briefing_label: Label = $BriefingPanel/VBoxContainer/BriefingLabel
@onready var start_btn: Button = $BriefingPanel/VBoxContainer/StartButton
@onready var back_btn: Button = $TopBar/BackButton

var router: SceneRouter = null
var selected_stage_id: String = "STAGE_A"
var card_nodes: Dictionary = {}

func _ready() -> void:
	if router == null:
		router = SceneRouter.new()
	if back_btn:
		back_btn.pressed.connect(_on_back_pressed)
		ThemeStyles.apply_button_theme(back_btn)
	if start_btn:
		start_btn.pressed.connect(_on_start_pressed)
		ThemeStyles.apply_button_theme(start_btn)
	_build_stage_cards()
	_update_briefing(selected_stage_id)

func _build_stage_cards() -> void:
	if stage_container == null:
		return
	for child in stage_container.get_children():
		child.queue_free()
	card_nodes.clear()

	for stage_id in SceneRouter.STAGE_CONFIGS.keys():
		var cfg = SceneRouter.STAGE_CONFIGS[stage_id]
		var is_unlocked = router.is_stage_unlocked(stage_id)
		var stars = router.save_data.get("stage_stars", {}).get(stage_id, 0)
		var turns = router.save_data.get("best_turns", {}).get(stage_id, 0)
		
		var card: StageCard = PREFAB_STAGE_CARD.instantiate()
		stage_container.add_child(card)
		card.setup(
			stage_id,
			cfg.get("title", stage_id),
			cfg.get("subtitle", "(Campaign)"),
			cfg.get("difficulty", 1),
			cfg.get("target_stars", 4),
			is_unlocked,
			stars,
			turns
		)
		card.stage_clicked.connect(_on_stage_selected)
		card_nodes[stage_id] = card

func _on_stage_selected(stage_id: String) -> void:
	selected_stage_id = stage_id
	_update_briefing(stage_id)

func _update_briefing(stage_id: String) -> void:
	if not SceneRouter.STAGE_CONFIGS.has(stage_id):
		return
	var cfg = SceneRouter.STAGE_CONFIGS[stage_id]
	var is_unlocked = router.is_stage_unlocked(stage_id)
	
	if briefing_label:
		briefing_label.text = "【%s - %s】\n%s\n• 目标: 夺取 %d 颗黄金星星 | 难度: %s" % [
			stage_id,
			cfg.get("title", stage_id),
			cfg.get("description", ""),
			cfg.get("target_stars", 4),
			"★".repeat(cfg.get("difficulty", 1))
		]
	if start_btn:
		start_btn.disabled = not is_unlocked
		start_btn.text = "⚔ 立即出征 (START)" if is_unlocked else "🔒 关卡封印中"

func _on_start_pressed() -> void:
	if router.is_stage_unlocked(selected_stage_id):
		router.select_stage(selected_stage_id)
		stage_started.emit(selected_stage_id)

func _on_back_pressed() -> void:
	returned_to_title.emit()
