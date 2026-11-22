# 关卡展台卡片组件 (纯代码自绘：已解锁微浮光环 / 未解锁交叉暗金锁链与八角挂锁，OPT-008)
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

var is_hovered: bool = false
var hover_tween: Tween

@onready var bg_panel: Panel = $BgPanel
@onready var id_label: Label = $Margin/VBox/IdLabel
@onready var title_label: Label = $Margin/VBox/TitleLabel
@onready var subtitle_label: Label = $Margin/VBox/SubtitleLabel
@onready var status_label: Label = $Margin/VBox/StatusLabel
@onready var difficulty_label: Label = $Margin/VBox/DifficultyLabel
@onready var stats_label: Label = $Margin/VBox/StatsLabel
@onready var action_button: Button = $Margin/VBox/ActionButton

func _ready() -> void:
	custom_minimum_size = Vector2(240, 360)
	size = Vector2(240, 360)
	pivot_offset = size * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP
	
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	gui_input.connect(_on_gui_input)
	if action_button:
		action_button.pressed.connect(func(): stage_clicked.emit(stage_id))
		ThemeStyles.apply_button_theme(action_button)
		
	_update_view()

func setup(
	p_id: String,
	p_title: String,
	p_subtitle: String,
	p_diff: int,
	p_target_stars: int,
	p_unlocked: bool,
	p_stars: int = 0,
	p_turns: int = 0
) -> void:
	stage_id = p_id
	stage_title = p_title
	stage_subtitle = p_subtitle
	difficulty = p_diff
	target_stars = p_target_stars
	is_unlocked = p_unlocked
	best_stars = p_stars
	best_turns = p_turns
	_update_view()

func _update_view() -> void:
	if not is_inside_tree() or bg_panel == null:
		return
		
	id_label.text = stage_id
	title_label.text = stage_title
	subtitle_label.text = stage_subtitle
	difficulty_label.text = "难度: " + "★".repeat(difficulty) + "☆".repeat(5 - difficulty)
	
	if is_unlocked:
		status_label.text = "【已开放】"
		status_label.add_theme_color_override("font_color", Color(0.2, 0.9, 0.5))
		if best_stars > 0:
			stats_label.text = "最佳星级: %s\n最佳回合: %d" % ["⭐".repeat(best_stars), best_turns]
		else:
			stats_label.text = "目标: 夺取 %d 颗黄金星星\n尚未通关" % target_stars
		stats_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
		action_button.disabled = false
		action_button.text = "选择关卡"
	else:
		status_label.text = "【暗金锁链封印】"
		status_label.add_theme_color_override("font_color", Color(0.85, 0.35, 0.35))
		stats_label.text = "解锁条件:\n通关前置关卡"
		stats_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))
		action_button.disabled = true
		action_button.text = "🔒 尚未解锁"
		
	_update_style()
	queue_redraw()

func _update_style() -> void:
	if bg_panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(2)
	
	if is_unlocked:
		sb.bg_color = Color(0.12, 0.15, 0.20, 0.95)
		sb.border_color = ThemeStyles.COLOR_GOLD_ACCENT
		sb.shadow_color = Color(1.0, 0.85, 0.3, 0.3) if is_hovered else Color(0, 0, 0, 0.5)
		sb.shadow_size = 12 if is_hovered else 6
	else:
		sb.bg_color = Color(0.08, 0.09, 0.11, 0.92)
		sb.border_color = Color(0.35, 0.32, 0.28, 0.6)
		sb.shadow_color = Color(0, 0, 0, 0.6)
		sb.shadow_size = 4
		
	bg_panel.add_theme_stylebox_override("panel", sb)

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

func _on_mouse_entered() -> void:
	is_hovered = true
	_update_style()
	if is_unlocked:
		if hover_tween and hover_tween.is_valid():
			hover_tween.kill()
		hover_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hover_tween.tween_property(self, "position:y", -6.0, 0.15)

func _on_mouse_exited() -> void:
	is_hovered = false
	_update_style()
	if is_unlocked:
		if hover_tween and hover_tween.is_valid():
			hover_tween.kill()
		hover_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hover_tween.tween_property(self, "position:y", 0.0, 0.15)

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			# 点击弹性缩放 0.98x
			var tw := create_tween().set_trans(Tween.TRANS_SINE)
			tw.tween_property(self, "scale", Vector2(0.98, 0.98), 0.06)
		else:
			var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(self, "scale", Vector2.ONE, 0.1)
			if is_unlocked:
				stage_clicked.emit(stage_id)
