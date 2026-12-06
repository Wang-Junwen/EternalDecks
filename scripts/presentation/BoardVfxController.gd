# 牌桌 P0 粒子特效总控器 (基于 pixelfx_particles GPU 粒子，挂载于 UILayers.LAYER_FX)
# 覆盖 P0 全部 7 大核心反馈：永恒者复苏、诅咒激活、诅咒净化破碎、宝石合成、胜利之星、生命之心变化、胜利庆典
class_name BoardVfxController
extends RefCounted

signal vfx_spawned(effect_id: String, world_pos: Vector2)

# P0 特效 ID 映射常量
const FX_ETERNAL_AWAKEN: String = "holy/resurrection"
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
	FX_MIRACLE_CRAFT,
	FX_STAR_GAIN,
	FX_HEART_LOST,
	FX_HEART_HEAL,
	FX_VICTORY_CONFETTI,
]

## 是否启用 pixelfx 自带的 8-bit 音效（默认开启供试听，统一走 SFX 总线受设置面板控制）
var enable_pixelfx_sound: bool = true
var sound_bus: StringName = &"SFX"
var sound_volume_db: float = -4.0

## 测试与观测状态
var last_vfx_id: String = ""
var vfx_spawn_count: int = 0

var _board_view: Control = null
var _engine: GameEngine = null
var _events: GameEvents = null
var _active_nodes: Array[Node] = []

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

## 在 UILayers.LAYER_FX 上指定屏幕坐标播放一个 pixelfx 粒子特效
func spawn_vfx(
	effect_id: String,
	world_pos: Vector2,
	palette_preset: String = "",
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

	var fx := PixelFxParticles2D.new()
	fx.effect = effect_id
	if palette_preset != "":
		fx.palette_preset = palette_preset
	fx.zoom = clampi(zoom_scale, 1, 4)
	fx.sound = enable_pixelfx_sound and allow_sound
	fx.sound_bus = sound_bus
	fx.sound_volume_db = sound_volume_db
	fx.autoplay = true
	fx.free_when_done = true
	fx.position = world_pos
	fx.z_index = 20

	_active_nodes.append(fx)
	fx.tree_exited.connect(func() -> void:
		_active_nodes.erase(fx)
	, CONNECT_ONE_SHOT)

	fx_layer.add_child(fx)
	return fx

func _on_eternal_awakened(eternal_id: StringName, _row_index: int) -> void:
	var pos := _get_eternal_shrine_center(eternal_id)
	spawn_vfx(FX_ETERNAL_AWAKEN, pos, "gold", 2, true)

func _on_eternal_curse_activated(_curse_id: StringName, eternal_id: StringName) -> void:
	var pos := _get_eternal_shrine_center(eternal_id)
	spawn_vfx(FX_CURSE_ACTIVATE, pos, "shadow", 2, true)

func _on_eternal_curse_appeased(curse_id: StringName) -> void:
	var pos := _get_eternal_shrine_center(curse_id)
	spawn_vfx(FX_CURSE_SHATTER, pos, "arcane", 2, true)
	spawn_vfx(FX_CURSE_BLESSING, pos, "gold", 2, false)

func _on_resources_changed(available_hearts: int, _spent_hearts: int, jewels: int, stars: int) -> void:
	var jewel_crafted: bool = (_last_jewels >= 0 and jewels < _last_jewels)
	var star_gained: bool = (_last_stars >= 0 and stars > _last_stars)
	var heart_lost: bool = (_last_hearts >= 0 and available_hearts < _last_hearts)
	var heart_healed: bool = (_last_hearts >= 0 and available_hearts > _last_hearts)

	_last_hearts = available_hearts
	_last_jewels = jewels
	_last_stars = stars

	# 1. 宝石工坊合成（若同时获星则为配方 8 奇迹星）
	if jewel_crafted:
		var workshop_pos := _get_control_center(_board_view.get("jewel_workshop") as Control)
		if star_gained:
			spawn_vfx(FX_MIRACLE_CRAFT, workshop_pos, "gold", 2, true)
		else:
			spawn_vfx(FX_JEWEL_CRAFT, workshop_pos, "gold", 2, true)

	# 2. 获得胜利之星
	if star_gained:
		var star_pos := _get_star_token_center(stars - 1)
		spawn_vfx(FX_STAR_GAIN, star_pos, "gold", 2, not jewel_crafted)

	# 3. 生命之心消耗 / 恢复
	if heart_lost:
		var heart_pos := _get_control_center(_board_view.get("heart_tray") as Control)
		spawn_vfx(FX_HEART_LOST, heart_pos, "", 2, true)
	elif heart_healed:
		var heart_pos := _get_control_center(_board_view.get("heart_tray") as Control)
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

func _get_eternal_shrine_center(eternal_or_curse_id: StringName) -> Vector2:
	if _board_view != null and is_instance_valid(_board_view):
		var ev_nodes = _board_view.get("eternal_view_nodes")
		if ev_nodes is Dictionary and ev_nodes.has(eternal_or_curse_id):
			var node := ev_nodes[eternal_or_curse_id] as Control
			if node != null and is_instance_valid(node) and node.is_inside_tree():
				return _get_control_center(node)
		var revival_area := _board_view.get("revival_area") as Control
		if revival_area != null and is_instance_valid(revival_area):
			return _get_control_center(revival_area)
	return _get_viewport_size() * Vector2(0.5, 0.22)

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
