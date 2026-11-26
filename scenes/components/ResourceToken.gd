# 资源指示物组件 (纯代码几何自绘：双面实体桌游心心代币、六边翡翠宝石晶体、金星指示物)
class_name ResourceToken
extends Control

enum TokenType {
	HEART,
	JEWEL,
	STAR
}

@export var token_type: TokenType = TokenType.HEART
@export var is_active: bool = true
@export var token_size: float = 34.0

var _flip_tween: Tween = null

func _ready() -> void:
	custom_minimum_size = Vector2(token_size, token_size)
	size = Vector2(token_size, token_size)
	pivot_offset = size * 0.5
	mouse_filter = Control.MOUSE_FILTER_PASS
	_update_tooltip()
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		pivot_offset = size * 0.5

# 兼容既有设置接口
func set_token(p_type: TokenType, p_active: bool) -> void:
	if token_type == p_type:
		flip_to(p_active, false)
	else:
		token_type = p_type
		is_active = p_active
		scale = Vector2.ONE
		_update_tooltip()
		queue_redraw()

# 平滑双面翻转接口 (支持 180° 水平立体翻面动效)
func flip_to(target_active: bool, animated: bool = true) -> void:
	if is_active == target_active and scale == Vector2.ONE:
		_update_tooltip()
		return
		
	if not animated or not is_inside_tree():
		if _flip_tween and _flip_tween.is_valid():
			_flip_tween.kill()
		is_active = target_active
		scale = Vector2.ONE
		_update_tooltip()
		queue_redraw()
		return
		
	if _flip_tween and _flip_tween.is_valid():
		_flip_tween.kill()
		
	# 逻辑状态立即确立并更新说明，动画负责平滑视觉过渡
	is_active = target_active
	_update_tooltip()
		
	pivot_offset = size * 0.5
	_flip_tween = create_tween()
	_flip_tween.set_parallel(false)
	
	# 阶段 1：向内收缩至 0（0° -> 90° 腾跃腾空，伴随微倾角）
	var t1 := _flip_tween.tween_property(self, "scale:x", 0.0, 0.15)
	t1.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_flip_tween.parallel().tween_property(self, "scale:y", 1.15, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flip_tween.parallel().tween_property(self, "rotation_degrees", -8.0, 0.15).set_trans(Tween.TRANS_SINE)
	
	# 阶段 2：即时重绘（90° 垂直瞬间）
	_flip_tween.tween_callback(func():
		queue_redraw()
	)
	
	# 阶段 3：从 0 展开回 1.0（90° -> 180° 弹性落定，角度归零）
	var t2 := _flip_tween.tween_property(self, "scale:x", 1.0, 0.18)
	t2.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_flip_tween.parallel().tween_property(self, "scale:y", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_flip_tween.parallel().tween_property(self, "rotation_degrees", 0.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# 回心/增益缩放脉冲反馈动效 (PRD #95 - 骷髅能力卡回心反馈)
func pulse_restore() -> void:
	if not is_inside_tree():
		return
	if _flip_tween and _flip_tween.is_valid():
		_flip_tween.kill()
	pivot_offset = size * 0.5
	scale = Vector2.ONE
	_flip_tween = create_tween()
	_flip_tween.tween_property(self, "scale", Vector2(1.32, 1.32), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_flip_tween.parallel().tween_property(self, "modulate", Color(1.35, 1.15, 1.15, 1.0), 0.14)
	_flip_tween.tween_property(self, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_flip_tween.parallel().tween_property(self, "modulate", Color.WHITE, 0.18)

func _make_custom_tooltip(_for_text: String) -> Object:
	# 抑制 Godot 原生黑底小框，交由 UniversalHoverTooltip 统管，杜绝双重提示叠罗汉
	var dummy := Control.new()
	dummy.visible = false
	dummy.custom_minimum_size = Vector2.ZERO
	return dummy

func _update_tooltip() -> void:
	match token_type:
		TokenType.HEART:
			if is_active:
				tooltip_text = "【心心代币·正面可用】\n消耗 1 颗可将 1 张手牌传递给队友魔像。\n可通过打出【三色共鸣宝石】配方复原已翻面的心心。"
			else:
				tooltip_text = "【心心代币·反面已消耗】\n该心心已在传牌中翻面，暂时无法用于传牌。\n合成【三色共鸣宝石配方】可将其翻回正面复原！"
		TokenType.JEWEL:
			if is_active:
				tooltip_text = "【纯净翡翠宝石】\n持有上限 3 颗。可用于供奉安抚永恒者诅咒。\n所有永恒者净化后即可点亮第 4 颗星获得对局胜利！"
			else:
				tooltip_text = "【空置宝石槽位】\n可通过消耗手牌合成配方制作宝石填补。"
		TokenType.STAR:
			if is_active:
				tooltip_text = "【胜利星辉】已点亮！收集满 4 颗星即可达成永恒羁绊胜利！"
			else:
				tooltip_text = "【未点亮星槽】达成阶段目标或全净化永恒者即可获得星星。"

func _draw() -> void:
	var center := size * 0.5
	var r := minf(size.x, size.y) * 0.46
	
	match token_type:
		TokenType.HEART:
			_draw_physical_heart_coin(center, r, is_active)
		TokenType.JEWEL:
			_draw_jewel(center, r, is_active)
		TokenType.STAR:
			_draw_star(center, r, is_active)

# 绘制拟真桌游实体心心双面代币 (正面亮金红心，反面玄武岩刻痕)
func _draw_physical_heart_coin(center: Vector2, radius: float, active: bool) -> void:
	if active:
		# === 正面：可用实体金边绯红代币 (Available Token) ===
		# 1. 外发光柔和微晕
		draw_circle(center, radius + 2.0, Color(0.9, 0.25, 0.3, 0.15))
		
		# 2. 外部黄铜/流金厚实外环
		draw_circle(center, radius, Color("#8c6818")) # 深金基底
		draw_circle(center, radius - 1.2, Color("#d4af37")) # 亮金主体
		
		# 3. 内嵌酒红深色基板
		draw_circle(center, radius - 3.2, Color("#3a0813"))
		
		# 4. 几何精密心形多边形
		var heart_pts := _generate_heart_polygon(center + Vector2(0, radius * 0.08), radius * 0.72)
		draw_colored_polygon(heart_pts, Color("#e63946")) # 鲜红心体
		draw_polyline(heart_pts, Color("#ff8fa3"), 1.2, true) # 柔粉反光边缘
		
		# 5. 立体水滴光泽高光
		draw_circle(center + Vector2(-radius * 0.22, -radius * 0.16), radius * 0.15, Color(1.0, 1.0, 1.0, 0.75))
		draw_circle(center + Vector2(-radius * 0.12, -radius * 0.08), radius * 0.08, Color(1.0, 1.0, 1.0, 0.4))
	else:
		# === 反面：已翻面玄武石板代币 (Spent / Flipped Token) ===
		# 1. 外部玄武岩冷铁外环
		draw_circle(center, radius, Color("#1e2126"))
		draw_circle(center, radius - 1.2, Color("#2f343d"))
		
		# 2. 内部哑光暗石板灰基板
		draw_circle(center, radius - 3.2, Color("#16181b"))
		
		# 3. 盘面同心刻槽细节 (桌游代币翻面质感)
		draw_arc(center, radius * 0.65, 0.0, TAU, 32, Color(0.28, 0.31, 0.38, 0.4), 1.0, true)
		
		# 4. 中央凹刻心形暗纹 (♡ 凹印空心)
		var spent_pts := _generate_heart_polygon(center + Vector2(0, radius * 0.08), radius * 0.65)
		draw_colored_polygon(spent_pts, Color(0.12, 0.13, 0.15, 0.8)) # 凹陷深色
		draw_polyline(spent_pts, Color(0.35, 0.38, 0.44, 0.7), 1.4, true)
		
		# 5. 翻面刻痕斜槽（⊘ 斜向反光凹线，清晰传达已翻面状态）
		var p1 := center + Vector2(-radius * 0.48, radius * 0.48)
		var p2 := center + Vector2(radius * 0.48, -radius * 0.48)
		# 阴影线
		draw_line(p1 + Vector2(0, 1), p2 + Vector2(0, 1), Color(0.08, 0.09, 0.1, 0.9), 2.2)
		# 高光线
		draw_line(p1, p2, Color(0.48, 0.52, 0.6, 0.75), 1.5)

# 心形参数方程生成精确多边形点集
func _generate_heart_polygon(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps := 28
	for i in range(steps + 1):
		var t := i * (TAU / steps)
		# 心形经典参数方程: x = 16 sin^3(t), y = -(13 cos(t) - 5 cos(2t) - 2 cos(3t) - cos(4t))
		var x := 16.0 * pow(sin(t), 3)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		var scale_factor := radius / 18.0
		points.append(center + Vector2(x * scale_factor, y * scale_factor))
	return points

func _draw_jewel(center: Vector2, radius: float, active: bool) -> void:
	var points := PackedVector2Array()
	var sides := 6
	for i in range(sides):
		var angle := i * (TAU / sides) - (PI / 6.0)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
		
	if active:
		var col_jewel := Color("#06d6a0") # 翡翠青绿晶体
		draw_colored_polygon(points, col_jewel)
		draw_polyline(points, ThemeStyles.COLOR_GOLD_ACCENT, 1.8, true)
		
		# 内部刻面反光线条
		for i in range(sides):
			draw_line(center, points[i], Color(1, 1, 1, 0.35), 1.0)
		draw_circle(center, radius * 0.28, Color(1, 1, 1, 0.5))
	else:
		var col_empty := Color(0.18, 0.22, 0.26, 0.4)
		draw_colored_polygon(points, col_empty)
		draw_polyline(points, Color(0.35, 0.4, 0.45, 0.5), 1.2, true)

func _draw_star(center: Vector2, radius: float, active: bool) -> void:
	var points := PackedVector2Array()
	var points_count := 10
	var inner_radius := radius * 0.45
	for i in range(points_count):
		var r := radius if (i % 2 == 0) else inner_radius
		var angle := i * (TAU / points_count) - (PI / 2.0)
		points.append(center + Vector2(cos(angle), sin(angle)) * r)
		
	if active:
		var col_star := Color("#ffd166") # 暖金黄
		draw_colored_polygon(points, col_star)
		draw_polyline(points, Color("#d4af37"), 1.8, true)
		# 耀光中心
		draw_circle(center, radius * 0.25, Color(1, 1, 1, 0.65))
	else:
		var col_empty := Color(0.22, 0.24, 0.28, 0.4)
		draw_colored_polygon(points, col_empty)
		draw_polyline(points, Color(0.45, 0.42, 0.35, 0.5), 1.2, true)
