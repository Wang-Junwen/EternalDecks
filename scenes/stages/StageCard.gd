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
		difficulty_label.text = "难度: " + "★".repeat(difficulty) + "☆".repeat(max(0, 5 - difficulty))
	
	if status_label:
		if is_unlocked:
			status_label.text = "【已开放】"
			status_label.add_theme_color_override("font_color", Color(0.2, 0.9, 0.5))
		else:
			status_label.text = "【暗金锁链封印】"
			status_label.add_theme_color_override("font_color", Color(0.85, 0.35, 0.35))
			
	if stats_label:
		if is_unlocked:
			if best_stars > 0:
				stats_label.text = "最佳星级: %s\n最佳回合: %d" % ["⭐".repeat(best_stars), best_turns]
			else:
				var target_desc = "夺取 %d 颗黄金星星" % target_stars if stage_id == "STAGE_A" else "收集 4 把钥匙"
				stats_label.text = "目标: %s\n尚未通关" % target_desc
			stats_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
		else:
			var prereq_hint = "需通关 %s 解锁" % prerequisite_stage if prerequisite_stage != "" else "通关前置关卡"
			stats_label.text = "解锁条件:\n" + prereq_hint
			stats_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))
			
	if action_button:
		action_button.disabled = not is_unlocked
		action_button.text = "【点击检视战备】" if is_unlocked else "🔒 暗金锁链封印"
		
	_update_style()
	queue_redraw()

func _apply_badge_theme(btn: Button) -> void:
	# 微光胶囊标签样式 (取代突兀的大按钮)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.16, 0.24, 0.7)
	sb.set_border_width_all(1)
	sb.border_color = Color(0.96, 0.62, 0.04, 0.6)
	sb.set_corner_radius_all(6)
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	
	var dis_sb := StyleBoxFlat.new()
	dis_sb.bg_color = Color(0.1, 0.1, 0.12, 0.4)
	dis_sb.set_border_width_all(1)
	dis_sb.border_color = Color(0.4, 0.35, 0.3, 0.3)
	dis_sb.set_corner_radius_all(6)
	dis_sb.content_margin_top = 4
	dis_sb.content_margin_bottom = 4
	btn.add_theme_stylebox_override("disabled", dis_sb)
	
	btn.add_theme_color_override("font_color", Color("#F59E0B"))
	btn.add_theme_color_override("font_hover_color", Color("#FBBF24"))
	btn.add_theme_color_override("font_disabled_color", Color(0.55, 0.55, 0.55))

func _update_style() -> void:
	if bg_panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(2)
	
	if is_unlocked:
		sb.bg_color = Color(0.12, 0.15, 0.20, 0.95)
		if is_hovered:
			sb.border_color = Color("#F59E0B") # 纯金亮芒
			sb.shadow_color = Color(0.96, 0.62, 0.04, 0.35) # 金色光晕
			sb.shadow_size = 16
		else:
			sb.border_color = Color("#8D6E63") # 暗金
			sb.shadow_color = Color(0, 0, 0, 0.5)
			sb.shadow_size = 6
	else:
		sb.bg_color = Color(0.08, 0.09, 0.11, 0.92)
		sb.border_color = Color(0.35, 0.32, 0.28, 0.6)
		sb.shadow_color = Color(0, 0, 0, 0.6)
		sb.shadow_size = 4
		
	bg_panel.add_theme_stylebox_override("panel", sb)

## 金属震颤动画与解锁阻断提示 (PRD 3.1 规范: X轴摆动 ±4px, 耗时 0.2s)
func play_shake() -> void:
	if shake_tween and shake_tween.is_valid():
		shake_tween.kill()
	var orig_x = position.x
	shake_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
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
		hint_bubble.add_theme_font_size_override("font_size", 12)
		hint_bubble.add_theme_color_override("font_color", Color("#FDE047"))
		var h_sb := StyleBoxFlat.new()
		h_sb.bg_color = Color(0.08, 0.06, 0.12, 0.92)
		h_sb.border_color = Color("#EAB308")
		h_sb.set_border_width_all(1)
		h_sb.set_corner_radius_all(4)
		h_sb.content_margin_left = 10
		h_sb.content_margin_right = 10
		h_sb.content_margin_top = 4
		h_sb.content_margin_bottom = 4
		hint_bubble.add_theme_stylebox_override("panel", h_sb)
		add_child(hint_bubble)
		hint_bubble.position = Vector2(10, 160)
		hint_bubble.size = Vector2(220, 36)
	
	var prereq_name = prerequisite_stage if prerequisite_stage != "" else "前置关卡"
	hint_bubble.text = "🔒 需先通关前置关卡【%s】以解除封印" % prereq_name
	hint_bubble.modulate = Color(1, 1, 1, 1)
	hint_bubble.visible = true
	
	if hint_tween and hint_tween.is_valid():
		hint_tween.kill()
	hint_tween = create_tween()
	hint_tween.tween_interval(1.2)
	hint_tween.tween_property(hint_bubble, "modulate:a", 0.0, 0.3)
	hint_tween.tween_callback(func(): hint_bubble.visible = false)

func _draw() -> void:
	# 若未解锁，纯代码自绘双交叉暗金粗锁链与中央八角形几何挂锁 (OPT-008)
	if not is_unlocked:
		var chain_color := Color("#b38b32")
		var chain_dark := Color("#5c4618")
		var center := size * 0.5
		
		# 绘制左上到右下的粗斜交叉链条
		_draw_chain_line(Vector2(20, 20), Vector2(size.x - 20, size.y - 20), chain_color, chain_dark)
		# 绘制右上到左下的粗斜交叉链条
		_draw_chain_line(Vector2(size.x - 20, 20), Vector2(20, size.y - 20), chain_color, chain_dark)
		
		# 中央八角形古金挂锁主体
		var lock_size := 36.0
		var lock_rect := Rect2(center.x - lock_size * 0.5, center.y - lock_size * 0.3, lock_size, lock_size * 0.9)
		draw_rect(lock_rect, Color(0.1, 0.1, 0.12, 0.95), true)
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

## 鼠标悬停进入 (PRD 3.1 规范: 禁止 position:y 晃动，使用 scale 1.03x + 纯金光晕 + 抬高 z_index 防兄弟遮挡)
func _on_mouse_entered() -> void:
	is_hovered = true
	z_index = 10
	_update_style()
	if is_unlocked:
		pivot_offset = size * 0.5
		if hover_tween and hover_tween.is_valid():
			hover_tween.kill()
		hover_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		hover_tween.tween_property(self, "scale", Vector2(1.03, 1.03), 0.18)

## 鼠标离开 (恢复 1.0x 缩放、z_index 归零与暗金边框)
func _on_mouse_exited() -> void:
	is_hovered = false
	z_index = 0
	_update_style()
	if is_unlocked:
		pivot_offset = size * 0.5
		if hover_tween and hover_tween.is_valid():
			hover_tween.kill()
		hover_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		hover_tween.tween_property(self, "scale", Vector2.ONE, 0.18)

func _on_action_button_pressed() -> void:
	_activate_card()

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var tw := create_tween().set_trans(Tween.TRANS_SINE)
			tw.tween_property(self, "scale", Vector2(0.98, 0.98), 0.06)
		else:
			var target_scale = Vector2(1.03, 1.03) if (is_hovered and is_unlocked) else Vector2.ONE
			var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(self, "scale", target_scale, 0.1)
			_activate_card()

func _activate_card() -> void:
	if is_unlocked:
		stage_clicked.emit(stage_id)
	else:
		play_shake()
