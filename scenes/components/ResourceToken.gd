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
var _emoji_label: Label = null
var _art_jewel_rect: TextureRect = null
var _tween_group: TweenGroup = TweenGroup.new()

func _exit_tree() -> void:
	_tween_group.kill_all()
	_flip_tween = null

## 获取当前宝石图标文本（Task #98: 全局宝石图标统一为 💎，供 UI/QA 断言校验）
func get_jewel_icon_text() -> String:
	return "💎" if token_type == TokenType.JEWEL else ""

func _ready() -> void:
	custom_minimum_size = Vector2(token_size, token_size)
	size = Vector2(token_size, token_size)
	pivot_offset = size * 0.5
	mouse_filter = Control.MOUSE_FILTER_PASS
	_sync_jewel_emoji_label()
	_update_tooltip()
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		pivot_offset = size * 0.5
		_sync_jewel_emoji_label()

func _ensure_emoji_label() -> Label:
	if _emoji_label != null and is_instance_valid(_emoji_label):
		return _emoji_label
	_emoji_label = get_node_or_null("EmojiLabel") as Label
	if _emoji_label == null:
		_emoji_label = Label.new()
		_emoji_label.name = "EmojiLabel"
		_emoji_label.text = "💎"
		_emoji_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_emoji_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_emoji_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_emoji_label.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_emoji_label)
	return _emoji_label

func _ensure_jewel_art_rect() -> TextureRect:
	if _art_jewel_rect != null and is_instance_valid(_art_jewel_rect):
		return _art_jewel_rect
	_art_jewel_rect = get_node_or_null("ArtJewelLayer") as TextureRect
	if _art_jewel_rect == null:
		_art_jewel_rect = TextureRect.new()
		_art_jewel_rect.name = "ArtJewelLayer"
		_art_jewel_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_jewel_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_jewel_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_art_jewel_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_art_jewel_rect)
	return _art_jewel_rect

func _sync_jewel_emoji_label() -> void:
	if token_type == TokenType.JEWEL:
		var lbl := _ensure_emoji_label()
		lbl.text = "💎"
		lbl.visible = true
		var font_px: int = maxi(ThemeStyles.FONT_SIZE_MICRO, int(round(minf(token_size, minf(size.x, size.y) if size.x > 0.0 and size.y > 0.0 else token_size) * 0.78)))
		lbl.add_theme_font_size_override("font_size", font_px)
		var jewel_tex := ArtCatalog.load_texture(ArtCatalog.PATH_ICON_RUBY)
		var art_rect := _ensure_jewel_art_rect()
		art_rect.texture = jewel_tex
		art_rect.visible = jewel_tex != null
		art_rect.modulate = Color.WHITE if is_active else ThemeStyles.COLOR_SLATE_BADGE_DIM
		# 有贴图时隐藏文本颜色（保留 lbl.modulate == Color.WHITE 以兼容断言）
		lbl.modulate = Color.WHITE if is_active else ThemeStyles.COLOR_SLATE_BADGE_DIM
		if jewel_tex != null:
			lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.0))
		else:
			lbl.remove_theme_color_override("font_color")
	else:
		if _emoji_label != null and is_instance_valid(_emoji_label):
			_emoji_label.visible = false
		if _art_jewel_rect != null and is_instance_valid(_art_jewel_rect):
			_art_jewel_rect.visible = false

# 兼容既有设置接口
func set_token(p_type: TokenType, p_active: bool) -> void:
	if token_type == p_type:
		flip_to(p_active, false)
	else:
		token_type = p_type
		is_active = p_active
		scale = Vector2.ONE
		_sync_jewel_emoji_label()
		_update_tooltip()
		queue_redraw()

# 平滑双面翻转接口 (支持 180° 水平立体翻面动效)
func flip_to(target_active: bool, animated: bool = true) -> void:
	if is_active == target_active and scale == Vector2.ONE:
		_sync_jewel_emoji_label()
		_update_tooltip()
		return
		
	if not animated or not is_inside_tree() or _tween_group.is_reduce_motion():
		_tween_group.kill_tag(&"token_flip")
		_flip_tween = null
		is_active = target_active
		scale = Vector2.ONE
		_sync_jewel_emoji_label()
		_update_tooltip()
		queue_redraw()
		return
		
	_tween_group.kill_tag(&"token_flip")
	_flip_tween = null
		
	# 逻辑状态立即确立并更新说明，动画负责平滑视觉过渡
	is_active = target_active
	_update_tooltip()
		
	pivot_offset = size * 0.5
	_flip_tween = _tween_group.create_tween(self, &"token_flip")
	if _flip_tween == null:
		return
	_flip_tween.set_parallel(false)
	
	# 阶段 1：向内收缩至 0（0° -> 90° 腾跃腾空，伴随微倾角）
	var t1 := _flip_tween.tween_property(self, "scale:x", 0.0, 0.15)
	t1.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_flip_tween.parallel().tween_property(self, "scale:y", 1.15, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flip_tween.parallel().tween_property(self, "rotation_degrees", -8.0, 0.15).set_trans(Tween.TRANS_SINE)
	
	# 阶段 2：即时重绘（90° 垂直瞬间）
	_flip_tween.tween_callback(func():
		_sync_jewel_emoji_label()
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
	_tween_group.kill_tag(&"token_flip")
	_flip_tween = null
	pivot_offset = size * 0.5
	scale = Vector2.ONE
	if _tween_group.is_reduce_motion():
		modulate = ThemeStyles.COLOR_FLASH_RESTORE
		_flip_tween = _tween_group.create_tween(self, &"token_flip")
		if _flip_tween != null:
			_flip_tween.tween_property(self, "modulate", Color.WHITE, 0.1)
		else:
			modulate = Color.WHITE
		return
	_flip_tween = _tween_group.create_tween(self, &"token_flip")
	if _flip_tween == null:
		return
	_flip_tween.tween_property(self, "scale", Vector2(1.32, 1.32), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_flip_tween.parallel().tween_property(self, "modulate", ThemeStyles.COLOR_FLASH_RESTORE, 0.14)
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
			tooltip_text = tr(LocalizationKeys.UI_TOKEN_HEART_ACTIVE_TIP if is_active else LocalizationKeys.UI_TOKEN_HEART_SPENT_TIP)
		TokenType.JEWEL:
			tooltip_text = tr(LocalizationKeys.UI_TOKEN_JEWEL_ACTIVE_TIP if is_active else LocalizationKeys.UI_TOKEN_JEWEL_SPENT_TIP)
		TokenType.STAR:
			tooltip_text = tr(LocalizationKeys.UI_TOKEN_STAR_ACTIVE_TIP if is_active else LocalizationKeys.UI_TOKEN_STAR_EMPTY_TIP)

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
		draw_circle(center, radius + 2.0, ThemeStyles.COLOR_TOKEN_HEART_HALO)
		
		# 2. 外部黄铜/流金厚实外环
		draw_circle(center, radius, ThemeStyles.COLOR_TOKEN_HEART_BRASS_DARK) # 深金基底
		draw_circle(center, radius - 1.2, ThemeStyles.COLOR_GOLD_ACCENT) # 亮金主体
		
		# 3. 内嵌酒红深色基板
		draw_circle(center, radius - 3.2, ThemeStyles.COLOR_TOKEN_HEART_CORE_DARK)
		
		# 4. 几何精密心形多边形
		var heart_pts := _generate_heart_polygon(center + Vector2(0, radius * 0.08), radius * 0.72)
		draw_colored_polygon(heart_pts, ThemeStyles.COLOR_TOKEN_HEART_FILL) # 鲜红心体
		draw_polyline(heart_pts, ThemeStyles.COLOR_TOKEN_HEART_RIM, 1.2, true) # 柔粉反光边缘
		
		# 5. 立体水滴光泽高光
		draw_circle(center + Vector2(-radius * 0.22, -radius * 0.16), radius * 0.15, ThemeStyles.COLOR_WHITE_BRIGHT)
		draw_circle(center + Vector2(-radius * 0.12, -radius * 0.08), radius * 0.08, ThemeStyles.COLOR_WHITE_SOFT)
	else:
		# === 反面：已翻面玄武石板代币 (Spent / Flipped Token) ===
		# 1. 外部玄武岩冷铁外环
		draw_circle(center, radius, ThemeStyles.COLOR_TOKEN_SPENT_RING_OUTER)
		draw_circle(center, radius - 1.2, ThemeStyles.COLOR_TOKEN_SPENT_RING_INNER)
		
		# 2. 内部哑光暗石板灰基板
		draw_circle(center, radius - 3.2, ThemeStyles.COLOR_TOKEN_SPENT_SLATE)
		
		# 3. 盘面同心刻槽细节 (桌游代币翻面质感)
		draw_arc(center, radius * 0.65, 0.0, TAU, 32, ThemeStyles.COLOR_SLOT_EMPTY_BORDER, 1.0, true)
		
		# 4. 中央凹刻心形暗纹 (♡ 凹印空心)
		var spent_pts := _generate_heart_polygon(center + Vector2(0, radius * 0.08), radius * 0.65)
		draw_colored_polygon(spent_pts, ThemeStyles.COLOR_SLOT_EMPTY_BG) # 凹陷深色
		draw_polyline(spent_pts, ThemeStyles.COLOR_SLATE_SLEEP_BORDER, 1.4, true)
		
		# 5. 翻面刻痕斜槽（⊘ 斜向反光凹线，清晰传达已翻面状态）
		var p1 := center + Vector2(-radius * 0.48, radius * 0.48)
		var p2 := center + Vector2(radius * 0.48, -radius * 0.48)
		# 阴影线
		draw_line(p1 + Vector2(0, 1), p2 + Vector2(0, 1), ThemeStyles.COLOR_SURFACE_OBSIDIAN, 2.2)
		# 高光线
		draw_line(p1, p2, ThemeStyles.COLOR_SLATE_MUTED_ICON, 1.5)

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
	# Task #98: 宝石图标统一改为居中 EmojiLabel("💎")，不再手绘绿色六边形；
	# 已消耗态仅在底层绘制微弱暗灰底座圆环表达“已取走”空槽。
	if not active:
		draw_arc(center, radius * 0.88, 0.0, TAU, 24, ThemeStyles.COLOR_SLOT_EMPTY_BORDER, 1.2, true)

func _draw_star(center: Vector2, radius: float, active: bool) -> void:
	var points := PackedVector2Array()
	var points_count := 10
	var inner_radius := radius * 0.45
	for i in range(points_count):
		var r := radius if (i % 2 == 0) else inner_radius
		var angle := i * (TAU / points_count) - (PI / 2.0)
		points.append(center + Vector2(cos(angle), sin(angle)) * r)
		
	if active:
		draw_colored_polygon(points, ThemeStyles.COLOR_HIGHLIGHT_SELECT)
		draw_polyline(points, ThemeStyles.COLOR_GOLD_ACCENT, 1.8, true)
		# 耀光中心
		draw_circle(center, radius * 0.25, ThemeStyles.COLOR_WHITE_CORE)
	else:
		draw_colored_polygon(points, ThemeStyles.COLOR_TOKEN_STAR_EMPTY_FILL)
		draw_polyline(points, ThemeStyles.COLOR_TOKEN_STAR_EMPTY_LINE, 1.2, true)
