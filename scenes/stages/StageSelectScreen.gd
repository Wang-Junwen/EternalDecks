class_name StageSelectScreen
extends Control

## 战役选关大地图 (Campaign Stage Selection)
## 遵循 DOC-DESIGN-2026-STAGEA-FLOW-V1 规格

signal stage_started(stage_id: String)
signal returned_to_title()

@onready var title_label: Label = $TopBar/TitleLabel
@onready var stage_container: HBoxContainer = $StageCarousel/StageContainer
@onready var briefing_label: Label = $BriefingPanel/VBoxContainer/BriefingLabel
@onready var start_btn: Button = $BriefingPanel/VBoxContainer/StartButton
@onready var back_btn: Button = $TopBar/BackButton

var router: SceneRouter = null
var selected_stage_id: String = "STAGE_A"

func _ready() -> void:
	if router == null:
		router = SceneRouter.new()
	if back_btn:
		back_btn.pressed.connect(_on_back_pressed)
	if start_btn:
		start_btn.pressed.connect(_on_start_pressed)
	_build_stage_cards()
	_update_briefing(selected_stage_id)

func _build_stage_cards() -> void:
	if stage_container == null:
		return
	for child in stage_container.get_children():
		child.queue_free()

	for stage_id in SceneRouter.STAGE_CONFIGS.keys():
		var cfg = SceneRouter.STAGE_CONFIGS[stage_id]
		var is_unlocked = router.is_stage_unlocked(stage_id)
		var stars = router.save_data.get("stage_stars", {}).get(stage_id, 0)
		
		var panel = PanelContainer.new()
		panel.custom_minimum_size = Vector2(240, 360)
		
		var vbox = VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.theme_override_constants.separation = 12
		
		var id_lbl = Label.new()
		id_lbl.text = stage_id
		id_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		id_lbl.theme_override_font_sizes.font_size = 22
		vbox.add_child(id_lbl)
		
		var name_lbl = Label.new()
		name_lbl.text = cfg["title"]
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(name_lbl)
		
		var status_lbl = Label.new()
		if is_unlocked:
			status_lbl.text = "【已开放】\n最佳星级: %s" % ("⭐".repeat(stars) if stars > 0 else "无")
			status_lbl.modulate = Color(0.4, 0.9, 0.5)
		else:
			status_lbl.text = "【封印中】\n⛓ 暗金锁链"
			status_lbl.modulate = Color(0.8, 0.4, 0.4)
		status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(status_lbl)
		
		var select_btn = Button.new()
		select_btn.text = "选择本关"
		select_btn.pressed.connect(func(): _on_stage_selected(stage_id))
		vbox.add_child(select_btn)
		
		panel.add_child(vbox)
		stage_container.add_child(panel)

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
			cfg["title"],
			cfg["description"],
			cfg["target_stars"],
			"★".repeat(cfg["difficulty"])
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
