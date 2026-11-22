# 衔尾蛇暗金几何微光徽印 (纯代码自绘莫比乌斯永恒图腾与古金呼吸微光，零外部贴图)
class_name OuroborosBadge
extends Control

@export var badge_radius: float = 46.0

var pulse_time: float = 0.0

func _ready() -> void:
	custom_minimum_size = Vector2(badge_radius * 2.4, badge_radius * 2.4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	pulse_time += delta * 1.5
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var r := badge_radius
	var gold := ThemeStyles.COLOR_GOLD_ACCENT
	var glow_alpha := (sin(pulse_time) * 0.2 + 0.8) # 呼吸微光系数
	
	var outer_gold := Color(gold.r, gold.g, gold.b, 0.45 * glow_alpha)
	var main_gold := Color(gold.r, gold.g, gold.b, 0.95)
	var dark_accent := Color(0.12, 0.14, 0.18, 0.9)
	
	# 1. 外部微光晕环
	draw_arc(center, r * 1.15, 0, TAU, 48, outer_gold, 4.0, true)
	
	# 2. 外部细齿轮/星芒几何同心圆
	draw_arc(center, r, 0, TAU, 48, main_gold, 2.0, true)
	draw_arc(center, r * 0.82, 0, TAU, 36, Color(gold.r, gold.g, gold.b, 0.4), 1.2, true)
	
	# 3. 几何双交叉衔尾莫比乌斯八字环 (Lemniscate / Infinity)
	var steps := 48
	var lemni_pts := PackedVector2Array()
	var a := r * 0.65
	for i in range(steps + 1):
		var t := i * (TAU / steps)
		# 双纽线参数方程: x = a * cos(t) / (1 + sin^2(t)), y = a * sin(t) * cos(t) / (1 + sin^2(t))
		var denom := 1.0 + pow(sin(t), 2)
		var x := (a * 1.25 * cos(t)) / denom
		var y := (a * 0.95 * sin(t) * cos(t)) / denom
		lemni_pts.append(center + Vector2(x, y))
		
	draw_polyline(lemni_pts, main_gold, 3.0, true)
	
	# 4. 蛇首与蛇尾交汇明珠 (光核)
	var core_pos := center + Vector2(0, 0)
	draw_circle(core_pos, 4.5, main_gold)
	draw_circle(core_pos, 2.0, Color(1, 1, 1, 0.8 * glow_alpha))
	
	# 5. 上下左右四方位守护星芒
	var offsets := [
		Vector2(0, -r),
		Vector2(r, 0),
		Vector2(0, r),
		Vector2(-r, 0)
	]
	for off in offsets:
		draw_circle(center + off, 2.5, main_gold)
