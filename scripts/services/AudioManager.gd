extends Node

## 全局音频与配乐调度服务 (AudioManager Autoload)
## 严格遵循 docs/audio/Audio_Asset_Outline_V1.md 第七章工程规范：
## - 总线对齐 SettingsService.gd：Master / BGM / SFX
## - 双音轨 AudioStreamPlayer 实现 BGM 平滑交叉淡入淡出 (Crossfade)
## - 自动监听 GameSession 与 GameEvents 实现场景配乐流转、残血紧张变奏与全量核心事件音效
## - 支持高频音效随机音高微调、防叠音冷却限流与获星音高递增 (Pitch Escalation)
## - 全程 Headless 安全（保留逻辑状态供自动化测试断言，无硬件音频设备不报错）
## 注意：严禁声明 class_name，避免遮蔽 project.godot 注册的 Autoload 单例名

signal bgm_changed(bgm_id: StringName, resource_path: String)
signal sfx_played(sfx_id: StringName, resource_path: String)

const BUS_BGM: StringName = &"BGM"
const BUS_SFX: StringName = &"SFX"

# BGM 曲目 ID
const BGM_TITLE: StringName = &"M-01"
const BGM_STAGE_SELECT: StringName = &"M-02"
const BGM_STAGE_A: StringName = &"M-03"
const BGM_TENSION: StringName = &"M-04"

# 音效与短乐段 ID
const SFX_CARD_SELECT: StringName = &"C-02"
const SFX_CARD_PLACE: StringName = &"C-04"
const SFX_CARD_FLIP: StringName = &"C-05"
const SFX_CARD_DRAW: StringName = &"C-06"
const SFX_CARD_SHUFFLE: StringName = &"C-07"
const SFX_CARD_VORTEX: StringName = &"C-08"
const SFX_CARD_INVALID: StringName = &"C-11"

const SFX_BTN_PRIMARY: StringName = &"U-01"
const SFX_BTN_SECONDARY: StringName = &"U-02"
const SFX_DIALOG_OPEN: StringName = &"U-04"
const SFX_DIALOG_CLOSE: StringName = &"U-05"
const SFX_PAGE_TURN: StringName = &"U-06"
const SFX_TURN_SWITCH: StringName = &"U-07"

const SFX_ROW_SEAL: StringName = &"G-03"
const SFX_JEWEL_CRAFT: StringName = &"G-13"
const SFX_STAR_GAIN: StringName = &"G-15"

const SFX_ETERNAL_AWAKEN: StringName = &"E-02"
const SFX_CURSE_PURIFY: StringName = &"E-04"

const SFX_VICTORY_STINGER: StringName = &"M-05"
const SFX_DEFEAT_STINGER: StringName = &"M-06"

const BGM_TRACKS: Dictionary = {
	BGM_TITLE: "res://assets/audio/bgm/m01_title_theme.ogg",
	BGM_STAGE_SELECT: "res://assets/audio/bgm/m02_stage_select.ogg",
	BGM_STAGE_A: "res://assets/audio/bgm/m03_stage_a_nature_star.ogg",
	BGM_TENSION: "res://assets/audio/bgm/m04_gameplay_tension.ogg",
}

const SFX_TRACKS: Dictionary = {
	SFX_CARD_SELECT: "res://assets/audio/sfx/card/c02_card_select.wav",
	SFX_CARD_PLACE: "res://assets/audio/sfx/card/c04_card_place.wav",
	SFX_CARD_FLIP: "res://assets/audio/sfx/card/c05_card_flip.wav",
	SFX_CARD_DRAW: "res://assets/audio/sfx/card/c06_card_draw.wav",
	SFX_CARD_SHUFFLE: "res://assets/audio/sfx/card/c07_card_shuffle.wav",
	SFX_CARD_VORTEX: "res://assets/audio/sfx/card/c08_card_vortex.wav",
	SFX_CARD_INVALID: "res://assets/audio/sfx/card/c11_card_invalid.wav",
	SFX_BTN_PRIMARY: "res://assets/audio/sfx/ui/u01_btn_primary.wav",
	SFX_BTN_SECONDARY: "res://assets/audio/sfx/ui/u02_btn_secondary.wav",
	SFX_DIALOG_OPEN: "res://assets/audio/sfx/ui/u04_dialog_open.wav",
	SFX_DIALOG_CLOSE: "res://assets/audio/sfx/ui/u05_dialog_close.wav",
	SFX_PAGE_TURN: "res://assets/audio/sfx/ui/u06_page_turn.wav",
	SFX_TURN_SWITCH: "res://assets/audio/sfx/ui/u07_turn_switch.wav",
	SFX_ROW_SEAL: "res://assets/audio/sfx/gameplay/g03_row_seal.wav",
	SFX_JEWEL_CRAFT: "res://assets/audio/sfx/gameplay/g13_jewel_craft.wav",
	SFX_STAR_GAIN: "res://assets/audio/sfx/gameplay/g15_star_gain.wav",
	SFX_ETERNAL_AWAKEN: "res://assets/audio/sfx/eternal/e02_eternal_awaken.wav",
	SFX_CURSE_PURIFY: "res://assets/audio/sfx/eternal/e04_curse_purify.wav",
	SFX_VICTORY_STINGER: "res://assets/audio/stingers/m05_victory_stinger.ogg",
	SFX_DEFEAT_STINGER: "res://assets/audio/stingers/m06_defeat_stinger.ogg",
}

const DEFAULT_CROSSFADE_SEC: float = 1.1
const SILENT_DB: float = -45.0
const NORMAL_DB: float = 0.0
const SETTLEMENT_DUCK_DB: float = -8.0
const TENSION_HEART_THRESHOLD: int = 1
const SFX_POOL_SIZE: int = 10
const SFX_COOLDOWN_MSEC: int = 45

var current_bgm_id: StringName = &""
var current_bgm_path: String = ""
var is_tension_active: bool = false
var last_sfx_id: StringName = &""
var sfx_play_count: int = 0

var _base_gameplay_bgm_id: StringName = BGM_STAGE_A
var _last_jewel_count: int = -1
var _last_star_count: int = -1
var _sfx_last_msec: Dictionary = {} # sfx_id -> int

var _bgm_players: Array[AudioStreamPlayer] = []
var _active_player_idx: int = 0
var _crossfade_tween: Tween = null
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _stream_cache: Dictionary = {} # path -> AudioStream

var _connected_session: Node = null
var _connected_events: GameEvents = null

func _enter_tree() -> void:
	_connect_game_session()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_audio_players()
	_sync_bus_volumes_from_settings()
	_connect_game_session()
	_connect_global_ui_hooks()
	if _connected_session != null:
		var screen_val: int = int(_connected_session.get("current_screen"))
		if screen_val != 0:
			_on_screen_changed(screen_val)

func _exit_tree() -> void:
	_kill_crossfade_tween()
	_disconnect_global_ui_hooks()
	_disconnect_engine_events()
	_disconnect_game_session()

## 监听全局场景树 node_added，为所有 BaseButton 自动统一绑定点击音效（防遗漏、零入侵）
func _connect_global_ui_hooks() -> void:
	var tree := get_tree()
	if tree == null:
		return
	if not tree.node_added.is_connected(_on_tree_node_added):
		tree.node_added.connect(_on_tree_node_added)
	if tree.root != null:
		_scan_and_bind_buttons_recursive(tree.root)

func _disconnect_global_ui_hooks() -> void:
	var tree := get_tree()
	if tree != null and tree.node_added.is_connected(_on_tree_node_added):
		tree.node_added.disconnect(_on_tree_node_added)

func _scan_and_bind_buttons_recursive(node: Node) -> void:
	_bind_global_button_sfx(node)
	for child in node.get_children():
		_scan_and_bind_buttons_recursive(child)

func _on_tree_node_added(node: Node) -> void:
	_bind_global_button_sfx(node)

func _bind_global_button_sfx(node: Node) -> void:
	if not (node is BaseButton):
		return
	var btn := node as BaseButton
	if btn.get_meta("_audio_sfx_bound", false) or btn.get_meta("_suppress_click_sfx", false):
		return
	btn.set_meta("_audio_sfx_bound", true)
	btn.pressed.connect(func() -> void:
		play_sfx_by_id(SFX_BTN_PRIMARY, 0.025)
	)

func _is_headless() -> bool:
	return OS.has_feature("headless") or DisplayServer.get_name() == "headless"

func _init_audio_players() -> void:
	if not _bgm_players.is_empty():
		return
	for i in range(2):
		var player := AudioStreamPlayer.new()
		player.name = "BgmPlayer_%d" % i
		player.bus = BUS_BGM
		player.volume_db = SILENT_DB
		add_child(player)
		_bgm_players.append(player)

	for i in range(SFX_POOL_SIZE):
		var sfx := AudioStreamPlayer.new()
		sfx.name = "SfxPlayer_%d" % i
		sfx.bus = BUS_SFX
		add_child(sfx)
		_sfx_players.append(sfx)

func _sync_bus_volumes_from_settings() -> void:
	var settings := _get_autoload("SettingsService")
	if settings != null and settings.has_method("_apply_all_runtime_settings"):
		settings.call("_apply_all_runtime_settings")

func _get_autoload(autoload_name: String) -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/" + autoload_name)
	var parent_node := get_parent()
	if parent_node != null:
		return parent_node.get_node_or_null(autoload_name)
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null(autoload_name)
	return null

func _connect_game_session() -> void:
	var gs := _get_autoload("GameSession")
	if gs == null or gs == _connected_session:
		return
	_disconnect_game_session()
	_connected_session = gs
	if gs.has_signal("screen_changed") and not gs.screen_changed.is_connected(_on_screen_changed):
		gs.screen_changed.connect(_on_screen_changed)
	if gs.has_signal("engine_started") and not gs.engine_started.is_connected(_on_engine_started):
		gs.engine_started.connect(_on_engine_started)
	if gs.has_signal("engine_cleared") and not gs.engine_cleared.is_connected(_on_engine_cleared):
		gs.engine_cleared.connect(_on_engine_cleared)

func _disconnect_game_session() -> void:
	if _connected_session != null and is_instance_valid(_connected_session):
		if _connected_session.has_signal("screen_changed") and _connected_session.screen_changed.is_connected(_on_screen_changed):
			_connected_session.screen_changed.disconnect(_on_screen_changed)
		if _connected_session.has_signal("engine_started") and _connected_session.engine_started.is_connected(_on_engine_started):
			_connected_session.engine_started.disconnect(_on_engine_started)
		if _connected_session.has_signal("engine_cleared") and _connected_session.engine_cleared.is_connected(_on_engine_cleared):
			_connected_session.engine_cleared.disconnect(_on_engine_cleared)
	_connected_session = null

func _connect_engine_events(engine: GameEngine) -> void:
	_disconnect_engine_events()
	if engine == null:
		return
	var ev := engine.get_events()
	if ev == null:
		return
	_connected_events = ev
	if not ev.card_moved.is_connected(_on_card_moved):
		ev.card_moved.connect(_on_card_moved)
	if not ev.card_given.is_connected(_on_card_given):
		ev.card_given.connect(_on_card_given)
	if not ev.hand_replenished.is_connected(_on_hand_replenished):
		ev.hand_replenished.connect(_on_hand_replenished)
	if not ev.mummy_card_drawn.is_connected(_on_mummy_card_drawn):
		ev.mummy_card_drawn.connect(_on_mummy_card_drawn)
	if not ev.row_completed.is_connected(_on_row_completed):
		ev.row_completed.connect(_on_row_completed)
	if not ev.terrain_changed.is_connected(_on_terrain_changed):
		ev.terrain_changed.connect(_on_terrain_changed)
	if not ev.eternal_awakened.is_connected(_on_eternal_awakened):
		ev.eternal_awakened.connect(_on_eternal_awakened)
	if not ev.eternal_curse_appeased.is_connected(_on_eternal_curse_appeased):
		ev.eternal_curse_appeased.connect(_on_eternal_curse_appeased)
	if not ev.turn_started.is_connected(_on_turn_started):
		ev.turn_started.connect(_on_turn_started)
	if not ev.resources_changed.is_connected(_on_resources_changed):
		ev.resources_changed.connect(_on_resources_changed)
	if not ev.game_victory.is_connected(_on_game_victory):
		ev.game_victory.connect(_on_game_victory)
	if not ev.game_defeat.is_connected(_on_game_defeat):
		ev.game_defeat.connect(_on_game_defeat)

func _disconnect_engine_events() -> void:
	if _connected_events != null:
		if _connected_events.card_moved.is_connected(_on_card_moved):
			_connected_events.card_moved.disconnect(_on_card_moved)
		if _connected_events.card_given.is_connected(_on_card_given):
			_connected_events.card_given.disconnect(_on_card_given)
		if _connected_events.hand_replenished.is_connected(_on_hand_replenished):
			_connected_events.hand_replenished.disconnect(_on_hand_replenished)
		if _connected_events.mummy_card_drawn.is_connected(_on_mummy_card_drawn):
			_connected_events.mummy_card_drawn.disconnect(_on_mummy_card_drawn)
		if _connected_events.row_completed.is_connected(_on_row_completed):
			_connected_events.row_completed.disconnect(_on_row_completed)
		if _connected_events.terrain_changed.is_connected(_on_terrain_changed):
			_connected_events.terrain_changed.disconnect(_on_terrain_changed)
		if _connected_events.eternal_awakened.is_connected(_on_eternal_awakened):
			_connected_events.eternal_awakened.disconnect(_on_eternal_awakened)
		if _connected_events.eternal_curse_appeased.is_connected(_on_eternal_curse_appeased):
			_connected_events.eternal_curse_appeased.disconnect(_on_eternal_curse_appeased)
		if _connected_events.turn_started.is_connected(_on_turn_started):
			_connected_events.turn_started.disconnect(_on_turn_started)
		if _connected_events.resources_changed.is_connected(_on_resources_changed):
			_connected_events.resources_changed.disconnect(_on_resources_changed)
		if _connected_events.game_victory.is_connected(_on_game_victory):
			_connected_events.game_victory.disconnect(_on_game_victory)
		if _connected_events.game_defeat.is_connected(_on_game_defeat):
			_connected_events.game_defeat.disconnect(_on_game_defeat)
	_connected_events = null

func _on_screen_changed(screen_id: int) -> void:
	is_tension_active = false
	match screen_id:
		1:
			play_bgm(BGM_TITLE)
		2:
			play_bgm(BGM_STAGE_SELECT)
		3:
			_base_gameplay_bgm_id = _resolve_stage_bgm_id()
			play_bgm(_base_gameplay_bgm_id)
		_:
			pass

func _on_engine_started(engine: GameEngine, _config: StageRunConfig) -> void:
	is_tension_active = false
	_base_gameplay_bgm_id = _resolve_stage_bgm_id()
	_connect_engine_events(engine)
	if engine != null and engine.get_state() != null and engine.get_state().resources != null:
		var r := engine.get_state().resources
		_last_jewel_count = r.jewel_count
		_last_star_count = r.star_count
		if r.available_hearts <= TENSION_HEART_THRESHOLD:
			is_tension_active = true
			play_bgm(BGM_TENSION)
			return
	else:
		_last_jewel_count = -1
		_last_star_count = -1
	play_bgm(_base_gameplay_bgm_id)
	play_sfx_by_id(SFX_CARD_SHUFFLE, 0.0, 0.0, -3.0)

func _on_engine_cleared() -> void:
	is_tension_active = false
	_last_jewel_count = -1
	_last_star_count = -1
	_disconnect_engine_events()

func _on_card_moved(_instance_id: int, _from_zone: int, to_zone: int, _target_coord: Vector2i) -> void:
	match to_zone:
		CardInstance.Zone.FIELD:
			play_sfx_by_id(SFX_CARD_PLACE, 0.04)
		CardInstance.Zone.RIVER:
			play_sfx_by_id(SFX_CARD_PLACE, 0.04, -0.05, -2.0)
		CardInstance.Zone.VORTEX:
			play_sfx_by_id(SFX_CARD_VORTEX, 0.03)
		_:
			pass

func _on_card_given(_from_seat: int, _to_seat: int, _instance_id: int) -> void:
	play_sfx_by_id(SFX_CARD_DRAW, 0.03, 0.04)

func _on_hand_replenished(_seat_id: int, drawn_cards_count: int) -> void:
	if drawn_cards_count > 0:
		play_sfx_by_id(SFX_CARD_DRAW, 0.04)

func _on_mummy_card_drawn(_seat_id: int, _target_seat_id: int, _card_instance_id: int, _remaining_draws: int) -> void:
	play_sfx_by_id(SFX_CARD_DRAW, 0.04)

func _on_row_completed(_row_index: int, _triggering_seat: int) -> void:
	play_sfx_by_id(SFX_ROW_SEAL)

func _on_terrain_changed(_row_index: int, _new_terrain: StringName, _old_terrain: StringName, _remaining_count: int) -> void:
	play_sfx_by_id(SFX_CARD_FLIP, 0.03)

func _on_eternal_awakened(_eternal_id: StringName, _row_index: int) -> void:
	play_sfx_by_id(SFX_ETERNAL_AWAKEN)

func _on_eternal_curse_appeased(_curse_id: StringName) -> void:
	play_sfx_by_id(SFX_CURSE_PURIFY)

func _on_turn_started(_current_seat_id: int, turn_number: int) -> void:
	if turn_number > 1:
		play_sfx_by_id(SFX_TURN_SWITCH, 0.03)

func _on_resources_changed(available_hearts: int, _spent_hearts: int, jewels: int, stars: int) -> void:
	# 1. 宝石合成（工坊储备宝石消耗）
	if _last_jewel_count >= 0 and jewels < _last_jewel_count:
		play_sfx_by_id(SFX_JEWEL_CRAFT, 0.02)
	_last_jewel_count = jewels

	# 2. 获得胜利之星（随星数递增音高 Pitch Escalation）
	if _last_star_count >= 0 and stars > _last_star_count:
		var pitch_boost: float = clampf(float(stars - 1) * 0.04, 0.0, 0.24)
		play_sfx_by_id(SFX_STAR_GAIN, 0.0, pitch_boost)
	_last_star_count = stars

	# 3. 残血紧张变奏切换
	if _connected_session != null and int(_connected_session.get("current_screen")) != 3:
		return
	var should_be_tense: bool = available_hearts <= TENSION_HEART_THRESHOLD
	if should_be_tense and not is_tension_active:
		is_tension_active = true
		play_bgm(BGM_TENSION, 1.2)
	elif not should_be_tense and is_tension_active:
		is_tension_active = false
		play_bgm(_base_gameplay_bgm_id, 1.2)

func _on_game_victory(_reason: String) -> void:
	duck_bgm(SETTLEMENT_DUCK_DB, 0.6)
	play_sfx_by_id(SFX_VICTORY_STINGER)

func _on_game_defeat(_seat_id: int, _reason: String) -> void:
	duck_bgm(SETTLEMENT_DUCK_DB, 0.6)
	play_sfx_by_id(SFX_DEFEAT_STINGER)

func _resolve_stage_bgm_id() -> StringName:
	return BGM_STAGE_A

## 播放指定 ID 的 BGM（支持同曲去重与平滑交叉淡入淡出）
func play_bgm(bgm_id: StringName, fade_sec: float = DEFAULT_CROSSFADE_SEC, force_restart: bool = false) -> bool:
	if not BGM_TRACKS.has(bgm_id):
		return false
	var path: String = String(BGM_TRACKS[bgm_id])
	if not force_restart and current_bgm_id == bgm_id and current_bgm_path == path:
		_restore_active_bgm_volume(0.5)
		return true

	current_bgm_id = bgm_id
	current_bgm_path = path
	bgm_changed.emit(bgm_id, path)

	if _is_headless():
		return true

	var stream := _load_audio_stream(path, true)
	if stream == null:
		return false

	var next_idx: int = 1 - _active_player_idx
	var old_player: AudioStreamPlayer = _bgm_players[_active_player_idx]
	var new_player: AudioStreamPlayer = _bgm_players[next_idx]
	_active_player_idx = next_idx

	_kill_crossfade_tween()
	new_player.stream = stream
	new_player.volume_db = SILENT_DB if fade_sec > 0.0 else NORMAL_DB
	new_player.play()

	if fade_sec <= 0.0 or not is_inside_tree():
		if old_player.playing:
			old_player.stop()
		old_player.volume_db = SILENT_DB
		new_player.volume_db = NORMAL_DB
		return true

	_crossfade_tween = create_tween()
	_crossfade_tween.set_parallel(true)
	_crossfade_tween.tween_property(new_player, "volume_db", NORMAL_DB, fade_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if old_player.playing:
		_crossfade_tween.tween_property(old_player, "volume_db", SILENT_DB, fade_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_crossfade_tween.chain().tween_callback(func() -> void:
			if is_instance_valid(old_player):
				old_player.stop()
		)
	return true

## 停止当前 BGM（支持平滑淡出）
func stop_bgm(fade_sec: float = 0.8) -> void:
	current_bgm_id = &""
	current_bgm_path = ""
	is_tension_active = false
	if _is_headless():
		return
	_kill_crossfade_tween()
	if fade_sec <= 0.0 or not is_inside_tree():
		for p in _bgm_players:
			p.stop()
			p.volume_db = SILENT_DB
		return
	_crossfade_tween = create_tween()
	_crossfade_tween.set_parallel(true)
	for p in _bgm_players:
		if p.playing:
			_crossfade_tween.tween_property(p, "volume_db", SILENT_DB, fade_sec)
	_crossfade_tween.chain().tween_callback(func() -> void:
		for p in _bgm_players:
			if is_instance_valid(p):
				p.stop()
	)

## 柔和压低当前 BGM 音量（用于胜负结算等场景）
func duck_bgm(target_db: float = SETTLEMENT_DUCK_DB, duration_sec: float = 0.6) -> void:
	if _is_headless() or _bgm_players.is_empty():
		return
	var active_player: AudioStreamPlayer = _bgm_players[_active_player_idx]
	if not active_player.playing:
		return
	_kill_crossfade_tween()
	if duration_sec <= 0.0 or not is_inside_tree():
		active_player.volume_db = target_db
		return
	_crossfade_tween = create_tween()
	_crossfade_tween.tween_property(active_player, "volume_db", target_db, duration_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

## 按标准大纲 ID 播放音效（内置防叠音冷却、随机音高微调与 Headless 追踪）
func play_sfx_by_id(
	sfx_id: StringName,
	pitch_jitter: float = 0.0,
	pitch_offset: float = 0.0,
	volume_db: float = 0.0
) -> bool:
	if not SFX_TRACKS.has(sfx_id):
		return false
	var now_ms: int = Time.get_ticks_msec()
	if not _is_headless():
		var prev_ms: int = int(_sfx_last_msec.get(sfx_id, -9999))
		if now_ms - prev_ms < SFX_COOLDOWN_MSEC:
			return false
	_sfx_last_msec[sfx_id] = now_ms

	var path: String = String(SFX_TRACKS[sfx_id])
	last_sfx_id = sfx_id
	sfx_play_count += 1
	sfx_played.emit(sfx_id, path)

	if _is_headless():
		return true

	var final_pitch: float = 1.0 + pitch_offset
	if pitch_jitter > 0.0:
		final_pitch += randf_range(-pitch_jitter, pitch_jitter)
	return play_sfx(path, volume_db, clampf(final_pitch, 0.5, 2.0))

## 直接按路径播放音效
func play_sfx(path: String, volume_db: float = 0.0, pitch_scale: float = 1.0) -> bool:
	if path == "" or _is_headless() or _sfx_players.is_empty():
		return false
	var stream := _load_audio_stream(path, false)
	if stream == null:
		return false
	var player: AudioStreamPlayer = _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch_scale
	player.play()
	return true

func _restore_active_bgm_volume(duration_sec: float) -> void:
	if _is_headless() or _bgm_players.is_empty():
		return
	var active_player: AudioStreamPlayer = _bgm_players[_active_player_idx]
	if not active_player.playing or is_equal_approx(active_player.volume_db, NORMAL_DB):
		return
	_kill_crossfade_tween()
	if duration_sec <= 0.0 or not is_inside_tree():
		active_player.volume_db = NORMAL_DB
		return
	_crossfade_tween = create_tween()
	_crossfade_tween.tween_property(active_player, "volume_db", NORMAL_DB, duration_sec)

## 按 BGM ID 加载音轨并强制确保启用无缝循环（不依赖本地 .ogg.import 缓存）
func get_bgm_stream(bgm_id: StringName) -> AudioStream:
	if not BGM_TRACKS.has(bgm_id):
		return null
	return _load_audio_stream(String(BGM_TRACKS[bgm_id]), true)

func _load_audio_stream(path: String, enable_loop: bool) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	if not ResourceLoader.exists(path):
		return null
	var res := ResourceLoader.load(path)
	if not (res is AudioStream):
		return null
	var stream := res as AudioStream
	if enable_loop and stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	_stream_cache[path] = stream
	return stream

func _kill_crossfade_tween() -> void:
	if _crossfade_tween != null and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
	_crossfade_tween = null
