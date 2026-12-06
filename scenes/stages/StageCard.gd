# 关卡展台卡片组件 (纯代码自绘：已解锁微缩放流金光晕 / 未解锁交叉暗金锁链与八角挂锁，PRD-079)
class_name StageCard
extends Control

signal stage_clicked(stage_id: String)

@export var stage_id: String = "STAGE_A"
@export var stage_title: String = "自然之星"
@export var stage_subtitle: String = "Nature Star"
@export var difficulty: int = 1
@export var target_stars: int = 4
@export var is_unlocked: bool = true
@export var best_stars: int = 0
@export var best_turns: int = 0
@export var prerequisite_stage: String = ""

var is_hovered: bool = false
var hover_tween: Tween
var shake_tween: Tween
var _tween_group: TweenGroup = TweenGroup.new()

@onready var bg_panel: Panel = $BgPanel
@onready var id_label: Label = $Margin/VBox/IdLabel
@onready var title_label: Label = $Margin/VBox/TitleLabel
@onready var subtitle_label: Label = $Margin/VBox/SubtitleLabel
@onready var status_label: Label = $Margin/VBox/StatusLabel
@onready var difficulty_label: Label = $Margin/VBox/DifficultyLabel
@onready var stats_label: Label = $Margin/VBox/StatsLabel
@onready var action_button: Button = $Margin/VBox/ActionButton

# 漂浮提示标签
var hint_bubble: Label = null
var hint_tween: Tween = null

func _ready() -> void:
	custom_minimum_size = Vector2(240, 360)
	size = Vector2(240, 360)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pivot_offset = size * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP
	
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	gui_input.connect(_on_gui_input)
	
	if action_button:
		action_button.pressed.connect(_on_action_button_pressed)
		action_button.mouse_filter = Control.MOUSE_FILTER_PASS
		_apply_badge_theme(action_button)
		
	_update_view()

func _ensure_nodes() -> void:
	if bg_panel == null:
		bg_panel = get_node_or_null("BgPanel") as Panel
	if id_label == null:
		id_label = get_node_or_null("Margin/VBox/IdLabel") as Label
	if title_label == null:
		title_label = get_node_or_null("Margin/VBox/TitleLabel") as Label
	if subtitle_label == null:
		subtitle_label = get_node_or_null("Margin/VBox/SubtitleLabel") as Label
	if status_label == null:
		status_label = get_node_or_null("Margin/VBox/StatusLabel") as Label
	if difficulty_label == null:
		difficulty_label = get_node_or_null("Margin/VBox/DifficultyLabel") as Label
	if stats_label == null:
		stats_label = get_node_or_null("Margin/VBox/StatsLabel") as Label
	if action_button == null:
		action_button = get_node_or_null("Margin/VBox/ActionButton") as Button
		if action_button:
			action_button.mouse_filter = Control.MOUSE_FILTER_PASS
			_apply_badge_theme(action_button)

func setup(
	p_id: String,
	p_title: String,
	p_subtitle: String,
	p_diff: int,
	p_target_stars: int,
	p_unlocked: bool,
	p_stars: int = 0,
	p_turns: int = 0,
	p_prereq: String = ""
) -> void:
	stage_id = p_id
	stage_title = p_title
	stage_subtitle = p_subtitle
	difficulty = p_diff
	target_stars = p_target_stars
	is_unlocked = p_unlocked
	best_stars = p_stars
	best_turns = p_turns
	prerequisite_stage = p_prereq
	_ensure_nodes()
	_update_view()

func _update_view() -> void:
	_ensure_nodes()
	if bg_panel == null:
		return
		
	if id_label:
		id_label.text = stage_id
	if title_label:
		title_label.text = stage_title
	if subtitle_label:
		subtitle_label.text = stage_subtitle
	if difficulty_label:
		difficulty_label.text = tr(LocalizationKeys.UI_STAGE_CARD_DIFF_PREFIX) + "★".repeat(difficulty) + "☆".repeat(max(0, 5 - difficulty))
	
	if status_label:
		if is_unlocked:
			status_label.text = tr(LocalizationKeys.UI_STAGE_CARD_OPEN)
			status_label.add_theme_color_override("font_color", ThemeStyles.COLOR_STATUS_SUCCESS)
		else:
			status_label.text = tr(LocalizationKeys.UI_STAGE_CARD_SEALED)
			status_label.add_theme_color_override("font_color", ThemeStyles.COLOR_STATUS_DANGER)
			
	if stats_label:
		if is_unlocked:
			if best_stars > 0:
				stats_label.text = tr(LocalizationKeys.UI_STAGE_CARD_BEST_FMT) % ["⭐".repeat(best_stars), best_turns]
			else:
				var target_desc: String = (tr(LocalizationKeys.UI_STAGE_TARGET_STARS_FMT) % target_stars) if stage_id == "STAGE_A" else tr(LocalizationKeys.UI_STAGE_TARGET_KEYS)
				stats_label.text = tr(LocalizationKeys.UI_STAGE_CARD_TARGET_FMT) % target_desc
			stats_label.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)
		else:
			var prereq_hint: String = (tr(LocalizationKeys.UI_STAGE_CARD_PREREQ_FMT) % prerequisite_stage) if prerequisite_stage != "" else tr(LocalizationKeys.UI_STAGE_CARD_PREREQ_FALLBACK)
			stats_label.text = tr(LocalizationKeys.UI_STAGE_CARD_UNLOCK_COND_FMT) % prereq_hint
			stats_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
			
	if action_button:
		action_button.disabled = not is_unlocked
		action_button.text = tr(LocalizationKeys.UI_STAGE_CARD_INSPECT_BTN) if is_unlocked else tr(LocalizationKeys.UI_STAGE_CARD_SEALED_BTN)
		
	_update_style()
	queue_redraw()

func _apply_badge_theme(btn: Button) -> void:
	# 微光胶囊标签样式 (取代突兀的大按钮)
	var sb := ThemeStyles.make_flat_style(
		ThemeStyles.COLOR_SURFACE_DEEP,
		Color(ThemeStyles.COLOR_ACCENT_AMBER, 0.6),
		ThemeStyles.RADIUS_MD,
		1
	)
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	
	var dis_sb := ThemeStyles.make_flat_style(
		ThemeStyles.COLOR_BTN_BG_DISABLED,
		ThemeStyles.COLOR_BTN_BORDER_DISABLED,
		ThemeStyles.RADIUS_MD,
		1
	)
	dis_sb.content_margin_top = 4
	dis_sb.content_margin_bottom = 4
	btn.add_theme_stylebox_override("disabled", dis_sb)
	
	btn.add_theme_color_override("font_color", ThemeStyles.COLOR_ACCENT_AMBER)
	btn.add_theme_color_override("font_hover_color", ThemeStyles.COLOR_BTN_TEXT_HOVER)
	btn.add_theme_color_override("font_disabled_color", ThemeStyles.COLOR_TEXT_DISABLED)

func _update_style() -> void:
	if bg_panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(ThemeStyles.RADIUS_XL)
	sb.set_border_width_all(2)
	
	if is_unlocked:
		sb.bg_color = ThemeStyles.COLOR_SURFACE_DEEP
		if is_hovered:
			sb.border_color = ThemeStyles.COLOR_ACCENT_AMBER # 纯金亮芒
			sb.shadow_color = Color(ThemeStyles.COLOR_ACCENT_AMBER, 0.35) # 金色光晕
			sb.shadow_size = 16
		else:
			sb.border_color = ThemeStyles.COLOR_GOLD_ACCENT # 暗金
			sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL
			sb.shadow_size = 6
	else:
		sb.bg_color = ThemeStyles.COLOR_SURFACE_OBSIDIAN
		sb.border_color = ThemeStyles.COLOR_BORDER_SUBTLE
		sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL
		sb.shadow_size = 4
		
	bg_panel.add_theme_stylebox_override("panel", sb)

## 金属震颤动画与解锁阻断提示 (PRD 3.1 规范: X轴摆动 ±4px, 耗时 0.2s)
func play_shake() -> void:
	_tween_group.kill_tag(&"shake")
	shake_tween = null
	if not _tween_group.is_reduce_motion() and is_inside_tree():
		var orig_x = position.x
		shake_tween = _tween_group.create_tween(self, &"shake")
		if shake_tween != null:
			shake_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			shake_tween.tween_property(self, "position:x", orig_x - 4.0, 0.04)
			shake_tween.tween_property(self, "position:x", orig_x + 4.0, 0.04)
			shake_tween.tween_property(self, "position:x", orig_x - 2.0, 0.04)
			shake_tween.tween_property(self, "position:x", orig_x + 2.0, 0.04)
			shake_tween.tween_property(self, "position:x", orig_x, 0.04)
	
	_show_lock_hint()

## 弹出未解锁浮层提示
func _show_lock_hint() -> void:
	if hint_bubble == null:
		hint_bubble = Label.new()
		hint_bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint_bubble.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hint_bubble.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
		hint_bubble.add_theme_color_override("font_color", ThemeStyles.COLOR_ACCENT_AMBER)
		var h_sb := ThemeStyles.make_flat_style(
			ThemeStyles.COLOR_SURFACE_OBSIDIAN,
			ThemeStyles.COLOR_GOLD_ACCENT,
			ThemeStyles.RADIUS_SM,
			1
		)
		h_sb.content_margin_left = 10
		h_sb.content_margin_right = 10
		h_sb.content_margin_top = 4
		h_sb.content_margin_bottom = 4
		hint_bubble.add_theme_stylebox_override("panel", h_sb)
		add_child(hint_bubble)
		hint_bubble.position = Vector2(10, 160)
		hint_bubble.size = Vector2(220, 36)
	
	var prereq_name: String = prerequisite_stage if prerequisite_stage != "" else tr(LocalizationKeys.UI_STAGE_CARD_PREREQ_FALLBACK)
	hint_bubble.text = tr(LocalizationKeys.UI_STAGE_CARD_LOCK_HINT_FMT) % prereq_name
	hint_bubble.modulate = Color.WHITE
	hint_bubble.visible = true
	
	_tween_group.kill_tag(&"hint")
	hint_tween = _tween_group.create_tween(self, &"hint")
	if hint_tween != null:
		hint_tween.tween_interval(1.2)
		hint_tween.tween_property(hint_bubble, "modulate:a", 0.0, 0.05 if _tween_group.is_reduce_motion() else 0.3)
		hint_tween.tween_callback(func(): hint_bubble.visible = false)

func _draw() -> void:
	# 若未解锁，纯代码自绘双交叉暗金粗锁链与中央八角形几何挂锁 (OPT-008)
	if not is_unlocked:
		var chain_color := ThemeStyles.COLOR_GOLD_ACCENT
		var chain_dark := Color(ThemeStyles.COLOR_GOLD_ACCENT, 0.45)
		var center := size * 0.5
		
		# 绘制左上到右下的粗斜交叉链条
		_draw_chain_line(Vector2(20, 20), Vector2(size.x - 20, size.y - 20), chain_color, chain_dark)
		# 绘制右上到左下的粗斜交叉链条
		_draw_chain_line(Vector2(size.x - 20, 20), Vector2(20, size.y - 20), chain_color, chain_dark)
		
		# 中央八角形古金挂锁主体
		var lock_size := 36.0
		var lock_rect := Rect2(center.x - lock_size * 0.5, center.y - lock_size * 0.3, lock_size, lock_size * 0.9)
		draw_rect(lock_rect, ThemeStyles.COLOR_SURFACE_OBSIDIAN, true)
		draw_rect(lock_rect, chain_color, false, 2.5)
		
		# 挂锁圆环 (锁梁)
		var ring_center := Vector2(center.x, center.y - lock_size * 0.3)
		var ring_radius := lock_size * 0.38
		draw_arc(ring_center, ring_radius, PI, TAU, 16, chain_color, 3.0, true)
		
		# 钥匙孔
		draw_circle(Vector2(center.x, center.y + 4), 3.5, chain_color)
		draw_line(Vector2(center.x, center.y + 4), Vector2(center.x, center.y + 14), chain_color, 2.5)

func _draw_chain_line(from: Vector2, to: Vector2, col: Color, dark_col: Color) -> void:
	var total_dist := from.distance_to(to)
	var dir := (to - from).normalized()
	var step := 24.0
	var count := int(total_dist / step)
	
	for i in range(count):
		var pos := from + dir * (i * step + step * 0.5)
		# 绘制交替椭圆链环
		var r_major := 10.0
		var r_minor := 6.0
		draw_line(pos - dir * r_major * 0.5, pos + dir * r_major * 0.5, col, 4.0)
		draw_circle(pos - dir * r_major * 0.5, r_minor * 0.5, dark_col)
		draw_circle(pos + dir * r_major * 0.5, r_minor * 0.5, dark_col)

func _exit_tree() -> void:
	_tween_group.kill_all()
	hover_tween = null
	shake_tween = null
	hint_tween = null

## 鼠标悬停进入 (PRD 3.1 规范: 禁止 position:y 晃动，使用 scale 1.03x + 纯金光晕 + 抬高 z_index 防兄弟遮挡)
func _on_mouse_entered() -> void:
	is_hovered = true
	z_index = 10
	_update_style()
	if is_unlocked:
		pivot_offset = size * 0.5
		_tween_group.kill_tag(&"hover")
		hover_tween = null
		if _tween_group.is_reduce_motion():
			scale = Vector2(1.03, 1.03)
		else:
			hover_tween = _tween_group.create_tween(self, &"hover")
			if hover_tween != null:
				hover_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				hover_tween.tween_property(self, "scale", Vector2(1.03, 1.03), 0.18)

## 鼠标离开 (恢复 1.0x 缩放、z_index 归零与暗金边框)
func _on_mouse_exited() -> void:
	is_hovered = false
	z_index = 0
	_update_style()
	if is_unlocked:
		pivot_offset = size * 0.5
		_tween_group.kill_tag(&"hover")
		hover_tween = null
		if _tween_group.is_reduce_motion():
			scale = Vector2.ONE
		else:
			hover_tween = _tween_group.create_tween(self, &"hover")
			if hover_tween != null:
				hover_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				hover_tween.tween_property(self, "scale", Vector2.ONE, 0.18)

func _on_action_button_pressed() -> void:
	_activate_card()

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if not _tween_group.is_reduce_motion():
				var tw := _tween_group.create_tween(self, &"press")
				if tw != null:
					tw.set_trans(Tween.TRANS_SINE)
					tw.tween_property(self, "scale", Vector2(0.98, 0.98), 0.06)
		else:
			var target_scale = Vector2(1.03, 1.03) if (is_hovered and is_unlocked) else Vector2.ONE
			if _tween_group.is_reduce_motion():
				scale = target_scale
			else:
				var tw := _tween_group.create_tween(self, &"press")
				if tw != null:
					tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
					tw.tween_property(self, "scale", target_scale, 0.1)
			_activate_card()

func _activate_card() -> void:
	if is_unlocked:
		ThemeStyles.play_ui_sfx(&"U-01", 0.025)
		stage_clicked.emit(stage_id)
	else:
		ThemeStyles.play_ui_sfx(&"C-11", 0.02)
		play_shake()
