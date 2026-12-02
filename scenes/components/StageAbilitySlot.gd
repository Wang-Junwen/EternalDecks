# 关卡专属能力卡落牌插槽 (支持进度条展示、高亮光晕脉冲、点击与原生拖拽接收, Task #85)
class_name StageAbilitySlot
extends PanelContainer

const LocalizationKeys = preload("res://scripts/presentation/LocalizationKeys.gd")

signal slot_clicked(card_id: int)

@export var is_legal: bool = false

var pulse_tween: Tween
var style_normal: StyleBoxFlat
var style_legal: StyleBoxFlat
var _tween_group: TweenGroup = TweenGroup.new()

func _exit_tree() -> void:
	_tween_group.kill_all()
	pulse_tween = null

@onready var ability_slot_label: Label = get_node_or_null("AbilitySlotLabel")
var progress_bar: ProgressBar = null
var progress_label: Label = null
var collected_names_label: Label = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(0, 48)
	pivot_offset = size * 0.5
	
	_setup_styles()
	_update_style()
	_ensure_progress_bar()
	gui_input.connect(_on_gui_input)

func _setup_styles() -> void:
	style_normal = ThemeStyles.make_flat_style(ThemeStyles.COLOR_ABILITY_SLOT_BG, ThemeStyles.COLOR_SLATE_SLEEP_BORDER, ThemeStyles.RADIUS_MD, 1)
	
	style_legal = ThemeStyles.make_flat_style(ThemeStyles.COLOR_ABILITY_SLOT_LEGAL_BG, ThemeStyles.COLOR_GOLD_ACCENT, ThemeStyles.RADIUS_MD, 2)
	style_legal.shadow_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_GOLD_ACCENT, 0.4)
	style_legal.shadow_size = 6

func _ensure_progress_bar() -> void:
	if progress_bar != null:
		return
		
	# 检查内部是否已有 VBoxContainer，没有则重构内部排布以承载进度条
	var existing_label := get_node_or_null("AbilitySlotLabel") as Label
	var vbox := get_node_or_null("SlotVBox") as VBoxContainer
	if vbox == null:
		vbox = VBoxContainer.new()
		vbox.name = "SlotVBox"
		vbox.mouse_filter = Control.MOUSE_FILTER_PASS
		vbox.add_theme_constant_override("separation", 4)
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		
		var m := MarginContainer.new()
		m.name = "SlotMargin"
		m.mouse_filter = Control.MOUSE_FILTER_PASS
		m.add_theme_constant_override("margin_left", 8)
		m.add_theme_constant_override("margin_top", 4)
		m.add_theme_constant_override("margin_right", 8)
		m.add_theme_constant_override("margin_bottom", 4)
		m.add_child(vbox)
		add_child(m)
		
		# 标题行 (精简文字)
		var top_hbox := HBoxContainer.new()
		top_hbox.mouse_filter = Control.MOUSE_FILTER_PASS
		vbox.add_child(top_hbox)
		
		var title_lbl := Label.new()
		title_lbl.name = "TitleLabel"
		title_lbl.text = tr(LocalizationKeys.UI_STAGE_ABILITY_SLOT_TITLE)
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
		title_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)
		top_hbox.add_child(title_lbl)
		
		progress_label = Label.new()
		progress_label.name = "ProgressLabel"
		progress_label.text = tr(LocalizationKeys.UI_STAGE_ABILITY_PROGRESS_FMT) % [0, 3]
		progress_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
		progress_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
		top_hbox.add_child(progress_label)
		
		# 进度条 (Task #85: 每收集一张涨 1/3)
		progress_bar = ProgressBar.new()
		progress_bar.name = "AbilityProgressBar"
		progress_bar.custom_minimum_size = Vector2(0, 8)
		progress_bar.mouse_filter = Control.MOUSE_FILTER_PASS
		progress_bar.show_percentage = false
		progress_bar.max_value = 100.0
		progress_bar.value = 0.0
		
		# 进度条样式
		var bg_sb := StyleBoxFlat.new()
		bg_sb.bg_color = ThemeStyles.COLOR_SURFACE_OBSIDIAN
		bg_sb.set_corner_radius_all(ThemeStyles.RADIUS_SM)
		progress_bar.add_theme_stylebox_override("background", bg_sb)
		
		var fill_sb := StyleBoxFlat.new()
		fill_sb.bg_color = ThemeStyles.COLOR_ABILITY_BAR_FILL # 清新翡翠绿
		fill_sb.set_corner_radius_all(ThemeStyles.RADIUS_SM)
		progress_bar.add_theme_stylebox_override("fill", fill_sb)
		
		vbox.add_child(progress_bar)

		# 已集结的 A 组永恒者名称列表标签 (PRD #95)
		collected_names_label = Label.new()
		collected_names_label.name = "CollectedNamesLabel"
		collected_names_label.text = ""
		collected_names_label.visible = false
		collected_names_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		collected_names_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
		collected_names_label.add_theme_color_override("font_color", ThemeStyles.COLOR_HIGHLIGHT_SELECT)
		vbox.add_child(collected_names_label)
		
		if existing_label != null:
			# 将既有标签隐藏并保留在树中，确保外部查找不破坏
			existing_label.visible = false

# 更新进度 (count: 0~3，可选传入已集结的永恒者名称列表)
func update_progress(count: int, max_count: int = 3, collected_names: Array[String] = []) -> void:
	_ensure_progress_bar()
	var pct: float = clampf(float(count) / float(max_count) * 100.0, 0.0, 100.0)
	
	if progress_bar:
		# 直接设值防断言抖动，若在场景树中附加平滑微弹动效
		progress_bar.value = pct
		var fill_sb = progress_bar.get_theme_stylebox("fill") as StyleBoxFlat
		if fill_sb:
			if count >= max_count:
				fill_sb.bg_color = ThemeStyles.COLOR_ABILITY_BAR_FULL # 达成后金色
			else:
				fill_sb.bg_color = ThemeStyles.COLOR_ABILITY_BAR_FILL # 推进中翡翠绿
				
	if progress_label:
		if count >= max_count:
			progress_label.text = tr(LocalizationKeys.UI_STAGE_ABILITY_COMPLETE)
			progress_label.add_theme_color_override("font_color", ThemeStyles.COLOR_ABILITY_BAR_FULL)
		else:
			progress_label.text = tr(LocalizationKeys.UI_STAGE_ABILITY_PROGRESS_FMT) % [count, max_count]
			progress_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)

	if collected_names_label:
		if not collected_names.is_empty():
			collected_names_label.text = tr(LocalizationKeys.UI_STAGE_ABILITY_COLLECTED_PREFIX) + " · ".join(collected_names)
			collected_names_label.visible = true
		else:
			collected_names_label.text = ""
			collected_names_label.visible = false

func set_legal(legal: bool) -> void:
	if is_legal == legal:
		return
	is_legal = legal
	_update_style()

func _update_style() -> void:
	_tween_group.kill_tag(&"pulse")
	pulse_tween = null
		
	if is_legal:
		add_theme_stylebox_override("panel", style_legal)
		modulate = ThemeStyles.COLOR_PULSE_ABILITY
		if is_inside_tree() and not _tween_group.is_reduce_motion():
			pulse_tween = _tween_group.create_tween(self, &"pulse")
			if pulse_tween != null:
				pulse_tween.set_loops()
				pulse_tween.tween_property(self, "modulate:a", 0.75, 0.6).set_trans(Tween.TRANS_SINE)
				pulse_tween.tween_property(self, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	else:
		add_theme_stylebox_override("panel", style_normal)
		modulate = Color.WHITE

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if is_legal:
			accept_event()
			if not _tween_group.is_reduce_motion() and is_inside_tree():
				scale = Vector2(0.96, 0.96)
				var tw := _tween_group.create_tween(self, &"press_scale")
				if tw != null:
					tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
					tw.tween_property(self, "scale", Vector2.ONE, 0.15)
			else:
				scale = Vector2.ONE
			slot_clicked.emit(-1)

# 原生拖放支持
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.get("type", "") == "card"):
		return false
	return is_legal

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if _can_drop_data(_at_position, data):
		var card_id: int = data.get("card_id", -1)
		if not _tween_group.is_reduce_motion() and is_inside_tree():
			scale = Vector2(1.06, 1.06)
			var drop_tween := _tween_group.create_tween(self, &"drop_scale")
			if drop_tween != null:
				drop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				drop_tween.tween_property(self, "scale", Vector2.ONE, 0.16)
		else:
			scale = Vector2.ONE
		slot_clicked.emit(card_id)
