# 音频总线、BGM/SFX 资产导入与 AudioManager 全事件自动化单元测试
class_name TestAudioManager
extends TestCase

func _init() -> void:
	super._init("AudioManager 与全量 BGM/SFX 资产导入及事件联动验证")

func run_tests() -> void:
	test_audio_bus_layout_aligned_with_settings()
	test_bgm_assets_exist_and_loop_enabled()
	test_sfx_and_stinger_assets_exist_and_loadable()
	await test_audio_manager_screen_and_event_routing()
	await test_global_button_sfx_auto_binding()

func _get_tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

func _get_audio_manager() -> Node:
	var tree := _get_tree()
	return tree.root.get_node_or_null("AudioManager") if tree and tree.root else null

func _get_game_session() -> Node:
	var tree := _get_tree()
	return tree.root.get_node_or_null("GameSession") if tree and tree.root else null

func test_audio_bus_layout_aligned_with_settings() -> void:
	assert_true(FileAccess.file_exists("res://default_bus_layout.tres"), "default_bus_layout.tres 必须存在")
	assert_true(AudioServer.get_bus_index(&"Master") >= 0, "Master 音频总线必须存在")
	assert_true(AudioServer.get_bus_index(&"BGM") >= 0, "BGM 音频总线必须存在")
	assert_true(AudioServer.get_bus_index(&"SFX") >= 0, "SFX 音频总线必须存在")

func test_bgm_assets_exist_and_loop_enabled() -> void:
	var am := _get_audio_manager()
	assert_not_null(am, "AudioManager 必须存在")
	if am == null:
		return
	var expected_ids: Array[StringName] = [&"M-01", &"M-02", &"M-03", &"M-04"]
	for bgm_id in expected_ids:
		var path: String = String(am.BGM_TRACKS[bgm_id])
		assert_true(ResourceLoader.exists(path), "BGM 资源必须存在: %s" % path)
		var stream: AudioStream = am.get_bgm_stream(bgm_id)
		assert_true(stream is AudioStreamOggVorbis, "BGM 必须导入为 AudioStreamOggVorbis: %s" % path)
		if stream is AudioStreamOggVorbis:
			assert_true((stream as AudioStreamOggVorbis).loop, "经 AudioManager 加载的 BGM 必须强制开启 loop=true: %s" % path)

func test_sfx_and_stinger_assets_exist_and_loadable() -> void:
	var am := _get_audio_manager()
	assert_not_null(am, "AudioManager 必须存在")
	if am == null:
		return
	var tracks: Dictionary = am.SFX_TRACKS
	assert_equal(tracks.size(), 20, "首批应注册全部 20 条 SFX/Stinger 映射")
	for sfx_id in tracks.keys():
		var path: String = String(tracks[sfx_id])
		assert_true(ResourceLoader.exists(path), "音效资源必须存在: %s (%s)" % [sfx_id, path])
		var stream := ResourceLoader.load(path)
		assert_true(stream is AudioStream, "音效必须可加载为 AudioStream: %s" % path)

func test_audio_manager_screen_and_event_routing() -> void:
	var am := _get_audio_manager()
	var gs := _get_game_session()
	assert_not_null(am, "AudioManager Autoload 必须已注册")
	assert_not_null(gs, "GameSession Autoload 必须已注册")
	if am == null or gs == null:
		return

	if not am.is_node_ready():
		await _get_tree().process_frame

	gs.reset_session_for_test()
	am.stop_bgm(0.0)

	# 1. 场景切屏自动映射 BGM
	gs.set_screen(gs.ScreenId.TITLE)
	assert_equal(am.current_bgm_id, &"M-01", "标题界面应自动播放 M-01")

	gs.set_screen(gs.ScreenId.STAGE_SELECT)
	assert_equal(am.current_bgm_id, &"M-02", "战役地图界面应自动播放 M-02")

	gs.set_screen(gs.ScreenId.GAMEPLAY)
	var eng: GameEngine = gs.start_new_engine(StageRunConfig.create_solo_golems(&"STAGE_A"), 12345, false)
	assert_equal(am.current_bgm_id, &"M-03", "Stage A 对局初始应播放 M-03")
	assert_equal(am.last_sfx_id, &"C-07", "开局应触发洗牌发牌音效 C-07")
	assert_false(am.is_tension_active, "满心状态下不应激活紧张变奏")

	var ev := eng.get_events()

	# 2. 核心玩法事件自动触发对应音效
	ev.card_moved.emit(1, CardInstance.Zone.PLAYER_HAND, CardInstance.Zone.FIELD, Vector2i(0, 0))
	assert_equal(am.last_sfx_id, &"C-04", "打牌落槽应触发 C-04")

	ev.card_moved.emit(2, CardInstance.Zone.PLAYER_HAND, CardInstance.Zone.VORTEX, Vector2i(-1, -1))
	assert_equal(am.last_sfx_id, &"C-08", "卡牌入漩涡应触发 C-08")

	ev.hand_replenished.emit(0, 1)
	assert_equal(am.last_sfx_id, &"C-06", "回合补牌应触发 C-06")

	ev.row_completed.emit(0, 0)
	assert_equal(am.last_sfx_id, &"G-03", "行完成/封门应触发 G-03")

	ev.eternal_awakened.emit(&"ET_PHOENIX", 0)
	assert_equal(am.last_sfx_id, &"E-02", "永恒者复苏应触发 E-02")

	ev.eternal_curse_appeased.emit(&"CURSE_PHOENIX")
	assert_equal(am.last_sfx_id, &"E-04", "诅咒净化应触发 E-04")

	# 3. 宝石消耗与获星音效 + 残血紧张变奏
	var init_jewels: int = eng.get_state().resources.jewel_count
	ev.resources_changed.emit(3, 0, init_jewels - 1, 0)
	assert_equal(am.last_sfx_id, &"G-13", "合成宝石消耗储备应触发 G-13")

	ev.resources_changed.emit(1, 2, init_jewels - 1, 1)
	assert_equal(am.last_sfx_id, &"G-15", "获得胜利之星应触发 G-15")
	assert_true(am.is_tension_active, "剩余 1 心时应激活紧张变奏")
	assert_equal(am.current_bgm_id, &"M-04", "紧张变奏应切换至 M-04")

	ev.resources_changed.emit(2, 1, init_jewels - 1, 1)
	assert_false(am.is_tension_active, "恢复至 2 心时应解除紧张变奏")
	assert_equal(am.current_bgm_id, &"M-03", "解除紧张后应切回 M-03")

	# 4. 胜负结算短乐段
	ev.game_victory.emit("4_STARS")
	assert_equal(am.last_sfx_id, &"M-05", "胜利结算应触发 M-05")

	ev.game_defeat.emit(0, "NO_CARDS")
	assert_equal(am.last_sfx_id, &"M-06", "失败结算应触发 M-06")

	gs.reset_session_for_test()
	am.stop_bgm(0.0)

func test_global_button_sfx_auto_binding() -> void:
	var am := _get_audio_manager()
	assert_not_null(am, "AudioManager 必须存在")
	if am == null:
		return
	if not am.is_node_ready():
		await _get_tree().process_frame

	# 动态挂载一个未调用任何主题工具的裸 Button，验证 node_added 自动统一绑音
	var raw_btn := Button.new()
	raw_btn.text = "任意未样式化按钮"
	_get_tree().root.add_child(raw_btn)
	await _get_tree().process_frame

	var before_cnt: int = int(am.sfx_play_count)
	raw_btn.pressed.emit()
	assert_equal(am.last_sfx_id, &"U-01", "任意裸 Button 点击应自动触发统一按钮音效 U-01")
	assert_equal(int(am.sfx_play_count), before_cnt + 1, "单次点击只应触发 1 次音效（防双响）")

	# 再次调用 ThemeStyles.apply_button_theme 也不得重复绑定
	ThemeStyles.apply_button_theme(raw_btn)
	raw_btn.pressed.emit()
	assert_equal(int(am.sfx_play_count), before_cnt + 2, "叠加主题绑定后单次点击仍只应触发 1 次音效")

	raw_btn.queue_free()
	await _get_tree().process_frame
