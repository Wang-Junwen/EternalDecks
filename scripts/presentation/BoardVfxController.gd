# 牌桌 P0 粒子特效总控器（纯 Godot 原生 CPUParticles2D + 复古矿物色板，挂载于 UILayers.LAYER_FX）
# 彻底规避 Forward Plus (Vulkan) 下第三方自定义 Shader 编译卡顿与 SubViewport 黑框问题：
# - 零自定义 .gdshader（0ms 首次触发零卡顿）
# - 零 SubViewport（100% 纯透明，绝无黑框）
# - 严格对齐《永恒牌》V3.0 新艺术复古塔罗矿物色板
# - 默认保留 pixelfx 8-bit 音效试听（走 SFX 总线，一键可关）
class_name BoardVfxController
extends RefCounted

signal vfx_spawned(effect_id: String, world_pos: Vector2)

# P0 特效 ID 常量
const FX_ETERNAL_AWAKEN: String = "holy/holy-pillar"
const FX_CURSE_ACTIVATE: String = "shadow/curse"
const FX_CURSE_SHATTER: String = "ice/ice-shatter"
const FX_CURSE_BLESSING: String = "holy/blessing"
const FX_JEWEL_CRAFT: String = "pickups/collect-burst"
const FX_MIRACLE_CRAFT: String = "holy/holy-pillar"
const FX_STAR_GAIN: String = "ui/achievement"
const FX_HEART_LOST: String = "ui/heart-lost"
const FX_HEART_HEAL: String = "holy/heal"
const FX_VICTORY_CONFETTI: String = "ui/confetti"

const P0_EFFECT_IDS: Array[String] = [
	FX_ETERNAL_AWAKEN,
	FX_CURSE_ACTIVATE,
	FX_CURSE_SHATTER,
	FX_CURSE_BLESSING,
	FX_JEWEL_CRAFT,
	FX_STAR_GAIN,
	FX_HEART_LOST,
	FX_HEART_HEAL,
	FX_VICTORY_CONFETTI,
]

# V3.0 复古矿物色板
const COL_GOLD := Color("#E2A83B")
const COL_GOLD_BRIGHT := Color("#F7DCA1")
const COL_VERMILION := Color("#D93B1C")
const COL_IVORY := Color("#F3EAD8")
const COL_TEAL := Color("#2D7A6E")
const COL_COBALT := Color("#225B9E")
const COL_PURPLE := Color("#4E3468")
const COL_PURPLE_BRIGHT := Color("#9A74C8")
const COL_PINK := Color("#E8A8AE")

const TEX_STAR := "res://addons/pixelfx_particles/textures/star5.png"
const TEX_SPARK := "res://addons/pixelfx_particles/textures/spark7.png"
const TEX_RING := "res://addons/pixelfx_particles/textures/ring13.png"
const TEX_DISC := "res://addons/pixelfx_particles/textures/disc5.png"
const TEX_STREAK := "res://addons/pixelfx_particles/textures/streak8.png"
const PIXELFX_SFX_ROOT := "res://addons/pixelfx_particles/sfx/"

## 是否启用 pixelfx 8-bit 音效试听（默认开启，走 SFX 总线受设置面板控制）
var enable_pixelfx_sound: bool = true
var sound_bus: StringName = &"SFX"
var sound_volume_db: float = -6.0

## 测试与观测状态
var last_vfx_id: String = ""
var vfx_spawn_count: int = 0

var _board_view: Control = null
var _engine: GameEngine = null
var _events: GameEvents = null
var _active_nodes: Array[Node] = []
var _tex_cache: Dictionary = {}
var _sfx_cache: Dictionary = {}

var _last_hearts: int = -1
var _last_jewels: int = -1
var _last_stars: int = -1

func setup(board_view: Control, engine: GameEngine) -> void:
	dispose()
	_board_view = board_view
	_engine = engine
	if _engine != null:
		if _engine.get_state() != null and _engine.get_state().resources != null:
			var r := _engine.get_state().resources
			_last_hearts = r.available_hearts
			_last_jewels = r.jewel_count
			_last_stars = r.star_count
		_connect_events(_engine.get_events())

func dispose() -> void:
	_disconnect_events()
	for node in _active_nodes:
		if node != null and is_instance_valid(node) and not node.is_queued_for_deletion():
			node.queue_free()
	_active_nodes.clear()
	_board_view = null
	_engine = null
	_last_hearts = -1
	_last_jewels = -1
	_last_stars = -1

func _is_headless() -> bool:
	return OS.has_feature("headless") or DisplayServer.get_name() == "headless"

func _is_reduce_motion() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return false
	var sets := tree.root.get_node_or_null("SettingsService")
	return sets != null and bool(sets.get("reduce_motion"))

func _connect_events(ev: GameEvents) -> void:
	_disconnect_events()
	if ev == null:
		return
	_events = ev
	if not ev.eternal_awakened.is_connected(_on_eternal_awakened):
		ev.eternal_awakened.connect(_on_eternal_awakened)
	if not ev.eternal_curse_activated.is_connected(_on_eternal_curse_activated):
		ev.eternal_curse_activated.connect(_on_eternal_curse_activated)
	if not ev.eternal_curse_appeased.is_connected(_on_eternal_curse_appeased):
		ev.eternal_curse_appeased.connect(_on_eternal_curse_appeased)
	if not ev.resources_changed.is_connected(_on_resources_changed):
		ev.resources_changed.connect(_on_resources_changed)
	if not ev.game_victory.is_connected(_on_game_victory):
		ev.game_victory.connect(_on_game_victory)

func _disconnect_events() -> void:
	if _events != null:
		if _events.eternal_awakened.is_connected(_on_eternal_awakened):
			_events.eternal_awakened.disconnect(_on_eternal_awakened)
		if _events.eternal_curse_activated.is_connected(_on_eternal_curse_activated):
			_events.eternal_curse_activated.disconnect(_on_eternal_curse_activated)
		if _events.eternal_curse_appeased.is_connected(_on_eternal_curse_appeased):
			_events.eternal_curse_appeased.disconnect(_on_eternal_curse_appeased)
		if _events.resources_changed.is_connected(_on_resources_changed):
			_events.resources_changed.disconnect(_on_resources_changed)
		if _events.game_victory.is_connected(_on_game_victory):
			_events.game_victory.disconnect(_on_game_victory)
	_events = null

## 在 UILayers.LAYER_FX 上指定屏幕坐标播放原生零卡顿粒子特效
func spawn_vfx(
	effect_id: String,
	world_pos: Vector2,
	_palette_preset: String = "",
	zoom_scale: int = 2,
	allow_sound: bool = true
) -> Node2D:
	if effect_id == "":
		return null
	last_vfx_id = effect_id
	vfx_spawn_count += 1
	vfx_spawned.emit(effect_id, world_pos)

	if _is_headless() or _is_reduce_motion():
		return null
	if _board_view == null or not is_instance_valid(_board_view) or not _board_view.is_inside_tree():
		return null

	var fx_layer := UILayers.resolve_layer(_board_view, UILayers.LAYER_FX)
	if fx_layer == null:
		return null

	var root := Node2D.new()
	root.name = "Vfx_%s" % effect_id.replace("/", "_")
	root.position = world_pos
	root.z_index = 20
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fx_layer.add_child(root)

	var duration: float = _build_native_vfx(root, effect_id, float(clampi(zoom_scale, 1, 4)))
	if enable_pixelfx_sound and allow_sound:
		_play_optional_8bit_sfx(root, effect_id)

	_active_nodes.append(root)
	root.tree_exited.connect(func() -> void:
		_active_nodes.erase(root)
	, CONNECT_ONE_SHOT)

	var cleanup_tw := root.create_tween()
	cleanup_tw.tween_interval(duration + 0.35)
	cleanup_tw.tween_callback(func() -> void:
		if is_instance_valid(root):
			root.queue_free()
	)
	return root

func _build_native_vfx(root: Node2D, effect_id: String, scale_mult: float) -> float:
	match effect_id:
		FX_ETERNAL_AWAKEN:
			# 神圣金色星芒爆发 + 太阳光环扩散 + 上升光束粒子
			_add_ring_pulse(root, COL_GOLD_BRIGHT, 0.8 * scale_mult, 4.6 * scale_mult, 0.55)
			_add_ring_pulse(root, COL_IVORY, 0.4 * scale_mult, 3.2 * scale_mult, 0.42)
			_add_cpu_burst(root, TEX_STAR, 26, 0.75, 110.0, 220.0, Vector2(0, -140), 1.6 * scale_mult, _grad([COL_IVORY, COL_GOLD, Color(COL_GOLD, 0.0)]))
			_add_cpu_burst(root, TEX_STREAK, 14, 0.65, 90.0, 180.0, Vector2(0, -240), 1.4 * scale_mult, _grad([COL_GOLD_BRIGHT, COL_VERMILION, Color(COL_GOLD, 0.0)]), Vector2(0, -1), 45.0)
			return 1.15

		FX_CURSE_ACTIVATE:
			# 星夜紫诅咒暗环收缩 + 紫红菱形碎片散射
			_add_ring_pulse(root, COL_PURPLE_BRIGHT, 4.2 * scale_mult, 0.6 * scale_mult, 0.48)
			_add_cpu_burst(root, TEX_SPARK, 22, 0.65, 60.0, 150.0, Vector2(0, 40), 1.5 * scale_mult, _grad([COL_PURPLE_BRIGHT, COL_PURPLE, Color(COL_PURPLE, 0.0)]))
			return 0.95

		FX_CURSE_SHATTER:
			# 暗紫碎裂飞溅
			_add_ring_pulse(root, COL_PURPLE_BRIGHT, 0.6 * scale_mult, 3.8 * scale_mult, 0.35)
			_add_cpu_burst(root, TEX_DISC, 24, 0.6, 130.0, 260.0, Vector2(0, 220), 1.3 * scale_mult, _grad([COL_IVORY, COL_PURPLE_BRIGHT, Color(COL_PURPLE, 0.0)]))
			return 0.9

		FX_CURSE_BLESSING:
			# 净化金色余韵星芒
			_add_ring_pulse(root, COL_GOLD, 0.5 * scale_mult, 4.0 * scale_mult, 0.55)
			_add_cpu_burst(root, TEX_STAR, 18, 0.8, 50.0, 130.0, Vector2(0, -110), 1.5 * scale_mult, _grad([COL_IVORY, COL_GOLD_BRIGHT, Color(COL_GOLD, 0.0)]))
			return 1.05

		FX_JEWEL_CRAFT:
			# 宝石工坊合成：清脆晶石星芒爆发
			_add_ring_pulse(root, COL_GOLD_BRIGHT, 0.5 * scale_mult, 3.4 * scale_mult, 0.42)
			_add_cpu_burst(root, TEX_STAR, 24, 0.65, 95.0, 210.0, Vector2(0, 80), 1.5 * scale_mult, _grad([COL_IVORY, COL_GOLD, COL_TEAL, Color(COL_GOLD, 0.0)]))
			return 0.95

		FX_STAR_GAIN:
			# 胜利之星点亮：锋利日轮金星芒 + 双圆环
			_add_ring_pulse(root, COL_GOLD_BRIGHT, 0.4 * scale_mult, 3.8 * scale_mult, 0.45)
			_add_cpu_burst(root, TEX_STAR, 22, 0.7, 80.0, 190.0, Vector2(0, 30), 1.6 * scale_mult, _grad([COL_IVORY, COL_GOLD_BRIGHT, COL_GOLD, Color(COL_GOLD, 0.0)]))
			return 1.0

		FX_HEART_LOST:
			# 生命之心消耗：朱砂红碎片下坠
			_add_ring_pulse(root, COL_VERMILION, 0.5 * scale_mult, 2.6 * scale_mult, 0.32)
			_add_cpu_burst(root, TEX_DISC, 18, 0.55, 70.0, 160.0, Vector2(0, 280), 1.3 * scale_mult, _grad([COL_VERMILION, Color("#8B2014"), Color(COL_VERMILION, 0.0)]))
			return 0.85

		FX_HEART_HEAL:
			# 生命之心恢复：暖金樱粉上升星点
			_add_ring_pulse(root, COL_PINK, 0.5 * scale_mult, 3.0 * scale_mult, 0.45)
			_add_cpu_burst(root, TEX_STAR, 20, 0.75, 50.0, 120.0, Vector2(0, -140), 1.4 * scale_mult, _grad([COL_IVORY, COL_PINK, COL_GOLD, Color(COL_PINK, 0.0)]), Vector2(0, -1), 70.0)
			return 1.0

		FX_VICTORY_CONFETTI:
			# 胜利礼花：复古四色纸屑双侧喷洒飘落
			_add_cpu_burst(root, TEX_DISC, 36, 1.4, 180.0, 360.0, Vector2(0, 320), 1.4 * scale_mult, _grad([COL_GOLD, COL_VERMILION, COL_TEAL, Color(COL_IVORY, 0.0)]), Vector2(0, -1), 75.0)
			_add_cpu_burst(root, TEX_STAR, 20, 1.2, 140.0, 280.0, Vector2(0, 180), 1.5 * scale_mult, _grad([COL_IVORY, COL_GOLD_BRIGHT, Color(COL_GOLD, 0.0)]), Vector2(0, -1), 85.0)
			return 1.75

		_:
			_add_cpu_burst(root, TEX_STAR, 16, 0.6, 80.0, 160.0, Vector2.ZERO, 1.3 * scale_mult, _grad([COL_IVORY, COL_GOLD, Color(COL_GOLD, 0.0)]))
			return 0.85

func _add_cpu_burst(
	parent: Node2D,
	tex_path: String,
	amount: int,
	lifetime: float,
	vel_min: float,
	vel_max: float,
	gravity: Vector2,
	base_scale: float,
	grad: Gradient,
	direction: Vector2 = Vector2(0, -1),
	spread_deg: float = 180.0
) -> void:
	var p := CPUParticles2D.new()
	p.texture = _load_tex(tex_path)
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = amount
	p.lifetime = lifetime
	p.direction = direction
	p.spread = spread_deg
	p.initial_velocity_min = vel_min
	p.initial_velocity_max = vel_max
	p.gravity = gravity
	p.damping_min = 35.0
	p.damping_max = 75.0
	p.scale_amount_min = base_scale * 0.65
	p.scale_amount_max = base_scale * 1.25
	p.angular_velocity_min = -180.0
	p.angular_velocity_max = 180.0
	p.color_ramp = grad
	p.emitting = true
	parent.add_child(p)

func _add_ring_pulse(parent: Node2D, col: Color, start_scale: float, end_scale: float, duration: float) -> void:
	var tex := _load_tex(TEX_RING)
	if tex == null:
		return
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.modulate = Color(col.r, col.g, col.b, 0.9)
	sp.scale = Vector2(start_scale, start_scale)
	parent.add_child(sp)
	var tw := sp.create_tween()
	tw.set_parallel(true)
	tw.tween_property(sp, "scale", Vector2(end_scale, end_scale), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(sp, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

func _grad(colors: Array[Color]) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array()
	g.colors = PackedColorArray()
	var n: int = colors.size()
	for i in range(n):
		var offset: float = float(i) / float(maxi(1, n - 1))
		g.add_point(offset, colors[i])
	return g

func _load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var tex := ResourceLoader.load(path) as Texture2D
	if tex != null:
		_tex_cache[path] = tex
	return tex

func _play_optional_8bit_sfx(parent: Node2D, effect_id: String) -> void:
	var path: String = PIXELFX_SFX_ROOT + effect_id + "/full.ogg"
	var stream: AudioStream = _sfx_cache.get(path, null) as AudioStream
	if stream == null:
		if not ResourceLoader.exists(path):
			return
		stream = ResourceLoader.load(path) as AudioStream
		if stream == null:
			return
		_sfx_cache[path] = stream
	var player := AudioStreamPlayer.new()
	player.bus = sound_bus
	player.volume_db = sound_volume_db
	player.stream = stream
	parent.add_child(player)
	player.play()

## 动画帧级卡点接口：宝石从工坊起飞瞬间在精确起点触发合成特效
func play_jewel_launch_vfx(start_pos: Vector2, is_miracle: bool = false) -> void:
	if is_miracle:
		spawn_vfx(FX_MIRACLE_CRAFT, start_pos, "gold", 2, true)
	else:
		spawn_vfx(FX_JEWEL_CRAFT, start_pos, "gold", 2, true)

## 动画帧级卡点接口：宝石命中诅咒锚点瞬间在精确位置触发破咒+净化特效
func play_curse_purify_impact_vfx(impact_pos: Vector2) -> void:
	spawn_vfx(FX_CURSE_SHATTER, impact_pos, "arcane", 2, true)
	spawn_vfx(FX_CURSE_BLESSING, impact_pos, "gold", 2, false)

## 动画帧级卡点接口：顶部星标 pop 点亮瞬间在该星标中心触发获星特效
func play_star_pop_vfx(star_pos: Vector2) -> void:
	spawn_vfx(FX_STAR_GAIN, star_pos, "gold", 2, true)

## 查询 12 位永恒者各自的复苏专属围绕特效主题（火焰/潮汐/日轮/蝶光/冥雾/沙漏/炼金/血月/蛇辉/烈斧/深海/金沙）
static func get_eternal_revival_theme(eternal_id: StringName) -> Dictionary:
	match eternal_id:
		&"ET_PHOENIX":
			return {"tag": &"phoenix_flame", "tint": COL_VERMILION, "accent": COL_GOLD_BRIGHT, "tex": TEX_STREAK, "spark_tex": TEX_SPARK, "dir": Vector2(0, -1), "spread": 50.0, "grav": Vector2(0, -220), "vel": Vector2(75, 165), "amount": 44}
		&"ET_MERMAID":
			return {"tag": &"mermaid_tide", "tint": COL_COBALT, "accent": COL_TEAL, "tex": TEX_DISC, "spark_tex": TEX_RING, "dir": Vector2(0, -1), "spread": 140.0, "grav": Vector2(0, -65), "vel": Vector2(45, 115), "amount": 38}
		&"ET_KING":
			return {"tag": &"king_sunburst", "tint": COL_GOLD, "accent": COL_IVORY, "tex": TEX_STAR, "spark_tex": TEX_STREAK, "dir": Vector2(0, -1), "spread": 180.0, "grav": Vector2(0, -40), "vel": Vector2(85, 180), "amount": 40}
		&"ET_FAIRY":
			return {"tag": &"fairy_pollen", "tint": COL_PINK, "accent": COL_TEAL, "tex": TEX_STAR, "spark_tex": TEX_DISC, "dir": Vector2(0, -1), "spread": 180.0, "grav": Vector2(0, -55), "vel": Vector2(40, 105), "amount": 42}
		&"ET_GHOST":
			return {"tag": &"ghost_mist", "tint": COL_COBALT, "accent": COL_IVORY, "tex": TEX_DISC, "spark_tex": TEX_SPARK, "dir": Vector2(0, -1), "spread": 120.0, "grav": Vector2(0, -90), "vel": Vector2(30, 85), "amount": 36}
		&"ET_SKELETON":
			return {"tag": &"skeleton_hourglass", "tint": COL_IVORY, "accent": COL_GOLD, "tex": TEX_SPARK, "spark_tex": TEX_STAR, "dir": Vector2(0, 1), "spread": 55.0, "grav": Vector2(0, 120), "vel": Vector2(35, 95), "amount": 40}
		&"ET_WITCH":
			return {"tag": &"witch_alchemy", "tint": COL_PURPLE_BRIGHT, "accent": COL_TEAL, "tex": TEX_DISC, "spark_tex": TEX_STAR, "dir": Vector2(0, -1), "spread": 135.0, "grav": Vector2(0, -110), "vel": Vector2(55, 130), "amount": 40}
		&"ET_VAMPIRE":
			return {"tag": &"vampire_bloodmoon", "tint": Color("#A61C1C"), "accent": COL_VERMILION, "tex": TEX_SPARK, "spark_tex": TEX_DISC, "dir": Vector2(0, -1), "spread": 160.0, "grav": Vector2(0, -70), "vel": Vector2(60, 140), "amount": 42}
		&"ET_MEDUSA":
			return {"tag": &"medusa_serpent", "tint": COL_TEAL, "accent": COL_GOLD, "tex": TEX_SPARK, "spark_tex": TEX_STAR, "dir": Vector2(0, -1), "spread": 180.0, "grav": Vector2(0, -30), "vel": Vector2(65, 145), "amount": 40}
		&"ET_MINOTAUR":
			return {"tag": &"minotaur_fury", "tint": COL_VERMILION, "accent": Color("#B85D19"), "tex": TEX_STREAK, "spark_tex": TEX_DISC, "dir": Vector2(0, -1), "spread": 180.0, "grav": Vector2(0, 90), "vel": Vector2(110, 220), "amount": 44}
		&"ET_KRAKEN":
			return {"tag": &"kraken_abyss", "tint": COL_COBALT, "accent": COL_PURPLE_BRIGHT, "tex": TEX_DISC, "spark_tex": TEX_STREAK, "dir": Vector2(0, -1), "spread": 140.0, "grav": Vector2(0, 110), "vel": Vector2(85, 175), "amount": 42}
		&"ET_MUMMY":
			return {"tag": &"mummy_sands", "tint": COL_GOLD, "accent": Color("#C98A2E"), "tex": TEX_DISC, "spark_tex": TEX_STAR, "dir": Vector2(1, -0.35), "spread": 45.0, "grav": Vector2(45, -35), "vel": Vector2(70, 160), "amount": 44}
		_:
			return {"tag": &"eternal_default", "tint": COL_GOLD, "accent": COL_IVORY, "tex": TEX_STAR, "spark_tex": TEX_SPARK, "dir": Vector2(0, -1), "spread": 180.0, "grav": Vector2(0, -80), "vel": Vector2(65, 145), "amount": 36}

## 在中央放大的永恒者卡牌周围生成专属环绕特效（纯原生 CPUParticles2D，零卡顿零黑框）
func spawn_eternal_revival_aura(parent: Node2D, eternal_id: StringName, card_size: Vector2) -> Array[CPUParticles2D]:
	var emitters: Array[CPUParticles2D] = []
	var theme: Dictionary = get_eternal_revival_theme(eternal_id)
	last_vfx_id = "eternal_aura/" + String(theme["tag"])
	vfx_spawn_count += 1
	var pos: Vector2 = parent.global_position if (parent != null and is_instance_valid(parent)) else _get_viewport_size() * 0.5
	vfx_spawned.emit(last_vfx_id, pos)

	if _is_headless() or _is_reduce_motion() or parent == null or not is_instance_valid(parent):
		return emitters

	var tint: Color = theme["tint"]
	var accent: Color = theme["accent"]
	var vel_range: Vector2 = theme["vel"]
	var extents := Vector2(maxf(card_size.x * 0.52, 48.0), maxf(card_size.y * 0.52, 64.0))

	# 1. 持续环绕卡面四周的主特效粒子（如火焰升腾、潮汐水泡、金沙流转、幽冥灵雾）
	var aura := CPUParticles2D.new()
	aura.name = "EternalAuraPrimary"
	aura.texture = _load_tex(String(theme["tex"]))
	aura.one_shot = false
	aura.amount = int(round(float(theme["amount"]) * 1.4))
	aura.lifetime = 1.15
	aura.preprocess = 0.2
	aura.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	aura.emission_rect_extents = extents
	aura.direction = theme["dir"] as Vector2
	aura.spread = float(theme["spread"])
	aura.initial_velocity_min = vel_range.x
	aura.initial_velocity_max = vel_range.y
	aura.gravity = theme["grav"] as Vector2
	aura.damping_min = 20.0
	aura.damping_max = 50.0
	aura.scale_amount_min = 2.0
	aura.scale_amount_max = 3.8
	aura.angular_velocity_min = -140.0
	aura.angular_velocity_max = 140.0
	aura.color_ramp = _grad([COL_IVORY, accent, tint, Color(tint, 0.0)])
	aura.emitting = true
	parent.add_child(aura)
	emitters.append(aura)

	# 2. 变彩苏醒瞬间的星芒伴生脉冲
	var spark := CPUParticles2D.new()
	spark.name = "EternalAuraSparks"
	spark.texture = _load_tex(String(theme["spark_tex"]))
	spark.one_shot = false
	spark.amount = 28
	spark.lifetime = 0.95
	spark.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	spark.emission_rect_extents = extents * 0.92
	spark.direction = Vector2(0, -1)
	spark.spread = 180.0
	spark.initial_velocity_min = 55.0
	spark.initial_velocity_max = 155.0
	spark.gravity = Vector2(0, -30)
	spark.scale_amount_min = 1.8
	spark.scale_amount_max = 3.2
	spark.angular_velocity_min = -180.0
	spark.angular_velocity_max = 180.0
	spark.color_ramp = _grad([COL_IVORY, accent, Color(accent, 0.0)])
	spark.emitting = true
	parent.add_child(spark)
	emitters.append(spark)

	# 3. 主题扩散双光环
	_add_ring_pulse(parent, accent, 1.6, 8.4, 0.90)
	_add_ring_pulse(parent, tint, 1.0, 6.6, 0.72)

	return emitters

func _is_in_animation_sync_mode() -> bool:
	if _is_headless() or _board_view == null or not is_instance_valid(_board_view):
		return false
	var sc: Variant = _board_view.get("sync_controller")
	if sc == null or not is_instance_valid(sc):
		return false
	return not bool(sc.should_auto_skip())

func _on_eternal_awakened(eternal_id: StringName, _row_index: int) -> void:
	if _is_headless():
		spawn_vfx(FX_ETERNAL_AWAKEN, _get_eternal_shrine_center(eternal_id), "gold", 2, true)
		return
	call_deferred(&"_spawn_eternal_awakened_deferred", eternal_id)

func _spawn_eternal_awakened_deferred(eternal_id: StringName) -> void:
	var pos := _get_eternal_shrine_center(eternal_id)
	spawn_vfx(FX_ETERNAL_AWAKEN, pos, "gold", 2, true)

func _on_eternal_curse_activated(_curse_id: StringName, eternal_id: StringName) -> void:
	if _is_headless():
		spawn_vfx(FX_CURSE_ACTIVATE, _get_eternal_curse_center(eternal_id), "shadow", 2, true)
		return
	call_deferred(&"_spawn_curse_activated_deferred", eternal_id)

func _spawn_curse_activated_deferred(eternal_id: StringName) -> void:
	var pos := _get_eternal_curse_center(eternal_id)
	spawn_vfx(FX_CURSE_ACTIVATE, pos, "shadow", 2, true)

func _on_eternal_curse_appeased(curse_id: StringName) -> void:
	# 实机动画模式下由 BoardRevivalCoordinator.run_jewel_purify_step 在宝石命中瞬间精准触发
	if _is_in_animation_sync_mode():
		return
	var pos := _get_eternal_curse_center(curse_id)
	play_curse_purify_impact_vfx(pos)

func _on_resources_changed(available_hearts: int, _spent_hearts: int, jewels: int, stars: int) -> void:
	var jewel_crafted: bool = (_last_jewels >= 0 and jewels < _last_jewels)
	var star_gained: bool = (_last_stars >= 0 and stars > _last_stars)
	var heart_lost: bool = (_last_hearts >= 0 and available_hearts < _last_hearts)
	var heart_healed: bool = (_last_hearts >= 0 and available_hearts > _last_hearts)

	_last_hearts = available_hearts
	_last_jewels = jewels
	_last_stars = stars

	var in_sync: bool = _is_in_animation_sync_mode()

	# 1. 宝石合成：实机动画模式下由 run_jewel_purify_step 在宝石起飞帧精准触发
	if jewel_crafted and not in_sync:
		var workshop_pos := _get_control_center(_board_view.get("jewel_workshop") as Control)
		play_jewel_launch_vfx(workshop_pos, star_gained)

	# 2. 获得胜利之星：实机动画模式下由 BoardTopBarPresenter._run_star_pop_tokens 在星标弹出帧精准触发
	if star_gained and not in_sync:
		var star_pos := _get_star_token_center(stars - 1)
		spawn_vfx(FX_STAR_GAIN, star_pos, "gold", 2, not jewel_crafted)

	# 3. 生命之心消耗 / 恢复：精准定位到刚变化的那颗心形代币中心
	if heart_lost:
		var heart_pos := _get_heart_token_center(available_hearts)
		spawn_vfx(FX_HEART_LOST, heart_pos, "", 2, true)
	elif heart_healed:
		var heart_pos := _get_heart_token_center(available_hearts - 1)
		spawn_vfx(FX_HEART_HEAL, heart_pos, "holy", 2, true)

func _on_game_victory(_reason: String) -> void:
	var vp_size := _get_viewport_size()
	spawn_vfx(FX_VICTORY_CONFETTI, Vector2(vp_size.x * 0.32, vp_size.y * 0.38), "gold", 3, true)
	spawn_vfx(FX_VICTORY_CONFETTI, Vector2(vp_size.x * 0.68, vp_size.y * 0.38), "gold", 3, false)

func _get_viewport_size() -> Vector2:
	if _board_view != null and is_instance_valid(_board_view) and _board_view.is_inside_tree():
		var vp := _board_view.get_viewport()
		if vp != null:
			return vp.get_visible_rect().size
	return Vector2(1920.0, 1080.0)

func _get_control_center(ctrl: Control) -> Vector2:
	if ctrl != null and is_instance_valid(ctrl) and ctrl.is_inside_tree():
		var rect := ctrl.get_global_rect()
		if rect.size != Vector2.ZERO:
			return rect.get_center()
	return _get_viewport_size() * 0.5

func _resolve_shrine_slot_index(eternal_or_curse_id: StringName) -> int:
	if _engine == null or _engine.get_state() == null:
		return -1
	var shrine: Array = _engine.get_state().revival_shrine
	var idx: int = shrine.find(eternal_or_curse_id)
	if idx >= 0:
		return idx
	# 兼容传入 curse_id（如 CURSE_PHOENIX）时反查对应永恒者
	for i in range(shrine.size()):
		var et_state: EternalState = _engine.get_state().get_eternal(shrine[i])
		if et_state != null and et_state.definition != null and et_state.definition.curse_id == eternal_or_curse_id:
			return i
	return -1

func _get_eternal_shrine_center(eternal_or_curse_id: StringName) -> Vector2:
	if _board_view != null and is_instance_valid(_board_view):
		var revival_area := _board_view.get("revival_area") as RevivalAreaView
		var slot_idx := _resolve_shrine_slot_index(eternal_or_curse_id)
		if revival_area != null and is_instance_valid(revival_area):
			if slot_idx >= 0 and slot_idx < revival_area.slot_panels.size():
				var slot_panel := revival_area.slot_panels[slot_idx]
				if slot_panel != null and is_instance_valid(slot_panel) and slot_panel.is_inside_tree():
					return _get_control_center(slot_panel)
			if revival_area.is_inside_tree():
				return _get_control_center(revival_area)
	return _get_viewport_size() * Vector2(0.5, 0.22)

func _get_eternal_curse_center(eternal_or_curse_id: StringName) -> Vector2:
	if _board_view != null and is_instance_valid(_board_view):
		var revival_area := _board_view.get("revival_area") as RevivalAreaView
		var slot_idx := _resolve_shrine_slot_index(eternal_or_curse_id)
		if revival_area != null and is_instance_valid(revival_area) and slot_idx >= 0:
			var anchor := revival_area.get_curse_anchor_global_pos(slot_idx)
			if anchor != Vector2.INF and anchor != Vector2.ZERO:
				return anchor
	return _get_eternal_shrine_center(eternal_or_curse_id)

func _get_heart_token_center(heart_idx: int) -> Vector2:
	if _board_view != null and is_instance_valid(_board_view):
		var tokens = _board_view.get("heart_token_nodes")
		if tokens is Array and not tokens.is_empty():
			var clamped_idx: int = clampi(heart_idx, 0, tokens.size() - 1)
			var tok := tokens[clamped_idx] as Control
			if tok != null and is_instance_valid(tok) and tok.is_inside_tree():
				return _get_control_center(tok)
		var tray := _board_view.get("heart_tray") as Control
		if tray != null and is_instance_valid(tray):
			return _get_control_center(tray)
	return _get_viewport_size() * Vector2(0.15, 0.25)

func _get_star_token_center(star_idx: int) -> Vector2:
	if _board_view != null and is_instance_valid(_board_view):
		var tokens = _board_view.get("star_token_nodes")
		if tokens is Array and not tokens.is_empty():
			var clamped_idx: int = clampi(star_idx, 0, tokens.size() - 1)
			var tok := tokens[clamped_idx] as Control
			if tok != null and is_instance_valid(tok) and tok.is_inside_tree():
				return _get_control_center(tok)
		var top_bar = _board_view.get("top_bar_presenter")
		if top_bar != null and top_bar.get("star_track_box") is Control:
			return _get_control_center(top_bar.get("star_track_box") as Control)
	return _get_viewport_size() * Vector2(0.84, 0.16)
