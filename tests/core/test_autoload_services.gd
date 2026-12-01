# PRD #107 Autoload 服务层与调用方迁移全量验证测试套件
# 覆盖 AC-1（核心层零污染）、AC-2（三大服务契约与切关记分修复）、AC-3（无 Main 宿主兼容）、AC-4（旧存档平滑兼容）
class_name TestAutoloadServices
extends TestCase

const TEST_SAVE_PATH := "user://test_107_campaign_save.json"
const TEST_SETTINGS_PATH := "user://test_107_settings.cfg"

const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")
const PREFAB_TITLE := preload("res://scenes/title/TitleScreen.tscn")
const PREFAB_STAGE_SELECT := preload("res://scenes/stages/StageSelectScreen.tscn")

func _init() -> void:
	super._init("PRD #107 Autoload 服务层 (GameSession/SaveService/SettingsService) 单元测试")

func run_tests() -> void:
	test_ac1_core_zero_pollution_and_service_scripts()
	test_ac2_1_autoloads_registered()
	test_ac2_2_save_service_roundtrip_and_corrupt_fallback()
	test_ac2_3_settings_service_persistence_and_headless_safety()
	test_ac4_legacy_save_migration()
	await test_ac2_4_game_session_lifecycle_and_next_stage_victory()
	await test_ac3_standalone_screens_without_main_host()
	_cleanup_test_environment()

func _get_tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

func _get_save_service() -> Node:
	var tree := _get_tree()
	return tree.root.get_node_or_null("SaveService") if tree and tree.root else null

func _get_settings_service() -> Node:
	var tree := _get_tree()
	return tree.root.get_node_or_null("SettingsService") if tree and tree.root else null

func _get_game_session() -> Node:
	var tree := _get_tree()
	return tree.root.get_node_or_null("GameSession") if tree and tree.root else null

func _remove_user_file_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		var abs_path := ProjectSettings.globalize_path(path)
		DirAccess.remove_absolute(abs_path)

func _cleanup_test_environment() -> void:
	var ss := _get_save_service()
	var sets := _get_settings_service()
	var gs := _get_game_session()
	if ss != null:
		ss.set_save_path_for_test("user://campaign_save.json")
	if sets != null:
		sets.set_settings_path_for_test("user://settings.cfg")
	if gs != null:
		gs.reset_session_for_test()
	_remove_user_file_if_exists(TEST_SAVE_PATH)
	_remove_user_file_if_exists(TEST_SETTINGS_PATH)

## AC-1：核心层零污染与三大服务脚本规范
func test_ac1_core_zero_pollution_and_service_scripts() -> void:
	print("  >>> [AC-1] 静态审计 scripts/core/ 零 Autoload/Node 污染与服务脚本规范")

	var service_files: Array[String] = [
		"res://scripts/services/SaveService.gd",
		"res://scripts/services/SettingsService.gd",
		"res://scripts/services/GameSession.gd"
	]
	for path in service_files:
		assert_true(FileAccess.file_exists(path), "服务脚本必须存在: %s" % path)
		var f := FileAccess.open(path, FileAccess.READ)
		var txt: String = f.get_as_text() if f != null else ""
		if f != null:
			f.close()
		assert_true(txt.contains("extends Node"), "%s 必须继承 Node" % path)
		assert_false(txt.contains("class_name "), "%s 严禁声明 class_name 遮蔽 Autoload 单例名" % path)

	# 递归扫描 scripts/core/**，禁止任何 Autoload / Node / /root/ / Engine.get_main_loop 引用
	var core_files: Array[String] = []
	_collect_gd_files("res://scripts/core/", core_files)
	assert_true(core_files.size() > 0, "scripts/core/ 必须扫描到脚本文件")

	var forbidden_tokens: Array[String] = [
		"GameSession",
		"SaveService",
		"SettingsService",
		"/root/",
		"Engine.get_main_loop",
		"extends Node"
	]
	var violations: Array[String] = []
	for cf in core_files:
		var f := FileAccess.open(cf, FileAccess.READ)
		if f == null:
			continue
		var lines := f.get_as_text().split("\n")
		f.close()
		for i in range(lines.size()):
			var line_text: String = lines[i].strip_edges()
			if line_text.begins_with("#"):
				continue
			for token in forbidden_tokens:
				if line_text.contains(token):
					violations.append("%s:%d 包含禁止引用 '%s'" % [cf, i + 1, token])

	assert_equal(violations.size(), 0, "scripts/core/** 不得存在任何 Autoload/Node 引用: %s" % str(violations))

	# 纯 RefCounted 脱离场景树实例化检查
	var prog := CampaignProgress.create_default()
	assert_true(prog.is_stage_unlocked("STAGE_A"), "纯 RefCounted CampaignProgress 独立运行正常")
	var eng := GameEngine.new()
	var st := eng.initialize_stage_a(StageRunConfig.create_solo_golems(), 107)
	assert_not_null(st, "纯 RefCounted GameEngine 独立运行正常")

func _collect_gd_files(dir_path: String, out_files: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var full := dir_path + entry
			if dir.current_is_dir():
				_collect_gd_files(full + "/", out_files)
			elif entry.ends_with(".gd"):
				out_files.append(full)
		entry = dir.get_next()
	dir.list_dir_end()

## AC-2.1：三大 Autoload 已注册并就绪
func test_ac2_1_autoloads_registered() -> void:
	print("  >>> [AC-2.1] 校验 /root/SaveService、SettingsService、GameSession 注册就绪")
	assert_not_null(_get_save_service(), "/root/SaveService 必须已注册且非空")
	assert_not_null(_get_settings_service(), "/root/SettingsService 必须已注册且非空")
	assert_not_null(_get_game_session(), "/root/GameSession 必须已注册且非空")

## AC-2.2：SaveService 隔离路径存档往返与损坏 JSON 回退
func test_ac2_2_save_service_roundtrip_and_corrupt_fallback() -> void:
	print("  >>> [AC-2.2] 校验 SaveService 隔离读写、解锁信号与损坏 JSON 回退")
	var ss := _get_save_service()
	assert_not_null(ss, "SaveService 不可为 null")
	if ss == null:
		return

	_remove_user_file_if_exists(TEST_SAVE_PATH)
	ss.set_save_path_for_test(TEST_SAVE_PATH)
	ss.reset_campaign()

	assert_true(ss.is_stage_unlocked("STAGE_A"), "重置后 STAGE_A 默认解锁")
	assert_false(ss.is_stage_unlocked("STAGE_B"), "重置后 STAGE_B 默认锁定")

	var unlocked_list: Array[String] = []
	var cb := func(s_id: String): unlocked_list.append(s_id)
	ss.stage_unlocked.connect(cb)

	var result: Dictionary = ss.record_stage_victory("STAGE_A", 4, 16, StageRunConfig.Difficulty.STANDARD)
	ss.stage_unlocked.disconnect(cb)

	assert_equal(unlocked_list.size(), 1, "通关 STAGE_A 应发射 1 次 stage_unlocked 信号")
	assert_equal(unlocked_list[0], "STAGE_B", "解锁关卡应为 STAGE_B")
	assert_equal(result.get("newly_unlocked", ""), "STAGE_B", "返回字典应报告 newly_unlocked = STAGE_B")
	assert_true(ss.is_stage_unlocked("STAGE_B"), "SaveService 内存应立即解锁 STAGE_B")

	# 重新从磁盘加载，验证持久化往返
	var reloaded: CampaignProgress = ss.load_campaign()
	assert_true(reloaded.is_stage_unlocked("STAGE_B"), "重新加载后 STAGE_B 解锁状态必须持久化保留")
	assert_equal(reloaded.get_mastery_stars("STAGE_A"), 4, "重新加载后 STAGE_A 星数应为 4")
	assert_equal(reloaded.get_best_turns("STAGE_A"), 16, "重新加载后 STAGE_A 最佳回合应为 16")
	var legacy_dict: Dictionary = ss.get_legacy_save_dict()
	assert_equal(int(legacy_dict.get("schema_version", 0)), 1, "raw_save_data 必须包含 schema_version = 1")

	# 写入损坏 JSON 验证优雅回退
	var bad_file := FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	bad_file.store_string("{corrupt_json_data_107!!!")
	bad_file.close()

	var fallback_prog: CampaignProgress = ss.load_campaign()
	assert_not_null(fallback_prog, "损坏 JSON 时 load_campaign 不可返回 null")
	assert_true(ss.is_stage_unlocked("STAGE_A"), "损坏 JSON 回退后 STAGE_A 必须解锁")
	assert_false(ss.is_stage_unlocked("STAGE_B"), "损坏 JSON 回退后 STAGE_B 必须恢复锁定")

## AC-2.3：SettingsService 持久化、边界裁剪与 Headless 安全
func test_ac2_3_settings_service_persistence_and_headless_safety() -> void:
	print("  >>> [AC-2.3] 校验 SettingsService 读写往返与 Headless 环境安全")
	var sets := _get_settings_service()
	assert_not_null(sets, "SettingsService 不可为 null")
	if sets == null:
		return

	_remove_user_file_if_exists(TEST_SETTINGS_PATH)
	sets.set_settings_path_for_test(TEST_SETTINGS_PATH)
	sets.reset_to_defaults()

	var changed_events: Array[StringName] = []
	var cb := func(k: StringName, _v: Variant): changed_events.append(k)
	sets.settings_changed.connect(cb)

	sets.set_master_volume(0.45)
	sets.set_bgm_volume(0.6)
	sets.set_sfx_volume(0.7)
	sets.set_fullscreen(true)
	sets.set_animation_speed_scale(1.5)
	sets.set_reduce_motion(true)
	sets.settings_changed.disconnect(cb)

	assert_equal(changed_events.size(), 6, "6 项设置修改应发射 6 次 settings_changed")

	# 重载检验持久化
	sets.load_settings()
	assert_true(absf(sets.get_master_volume() - 0.45) < 0.001, "master_volume 应持久化恢复为 0.45")
	assert_true(absf(sets.bgm_volume - 0.6) < 0.001, "bgm_volume 应持久化恢复为 0.6")
	assert_true(absf(sets.sfx_volume - 0.7) < 0.001, "sfx_volume 应持久化恢复为 0.7")
	assert_true(sets.fullscreen, "fullscreen 应持久化恢复为 true")
	assert_true(absf(sets.animation_speed_scale - 1.5) < 0.001, "animation_speed_scale 应持久化恢复为 1.5")
	assert_true(sets.reduce_motion, "reduce_motion 应持久化恢复为 true")

	# 边界裁剪测试
	sets.set_master_volume(2.5, false)
	assert_true(absf(sets.get_master_volume() - 1.0) < 0.001, "音量上限应裁剪至 1.0")
	sets.set_master_volume(-1.0, false)
	assert_true(absf(sets.get_master_volume() - 0.0) < 0.001, "音量下限应裁剪至 0.0")
	sets.set_animation_speed_scale(5.0, false)
	assert_true(absf(sets.animation_speed_scale - 3.0) < 0.001, "动画倍速上限应裁剪至 3.0")
	sets.set_animation_speed_scale(0.1, false)
	assert_true(absf(sets.animation_speed_scale - 0.5) < 0.001, "动画倍速下限应裁剪至 0.5")

	sets.reset_to_defaults()
	assert_true(absf(sets.get_master_volume() - 0.8) < 0.001, "reset_to_defaults 后 master_volume 应恢复 0.8")
	assert_false(sets.reduce_motion, "reset_to_defaults 后 reduce_motion 应恢复 false")

## AC-4：旧版 campaign_save.json 无损恢复与 audio_volume 平滑继承
func test_ac4_legacy_save_migration() -> void:
	print("  >>> [AC-4] 校验旧版存档无损恢复与 audio_volume 平滑迁移")
	var ss := _get_save_service()
	var sets := _get_settings_service()
	assert_not_null(ss, "SaveService 不可为 null")
	assert_not_null(sets, "SettingsService 不可为 null")
	if ss == null or sets == null:
		return

	_remove_user_file_if_exists(TEST_SAVE_PATH)
	_remove_user_file_if_exists(TEST_SETTINGS_PATH)

	var legacy_json := {
		"unlocked_stages": ["STAGE_A", "STAGE_B"],
		"stage_stars": {"STAGE_A": 4},
		"best_turns": {"STAGE_A": 15},
		"audio_volume": 0.37
	}
	var f := FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(legacy_json, "\t"))
	f.close()

	ss.set_save_path_for_test(TEST_SAVE_PATH)
	sets.set_settings_path_for_test(TEST_SETTINGS_PATH)

	assert_true(ss.is_stage_unlocked("STAGE_B"), "旧版存档 STAGE_B 解锁应无损恢复")
	assert_equal(ss.get_campaign_progress().get_mastery_stars("STAGE_A"), 4, "旧版存档 STAGE_A 星数应恢复为 4")
	assert_equal(ss.get_campaign_progress().get_best_turns("STAGE_A"), 15, "旧版存档 STAGE_A 回合应恢复为 15")
	assert_false(ss.get_legacy_save_dict().has("audio_volume"), "新战役存档字典不应再包含 audio_volume 字段")
	assert_true(absf(sets.get_master_volume() - 0.37) < 0.001, "无 settings.cfg 时 SettingsService 应平滑继承旧 audio_volume=0.37")
	assert_true(FileAccess.file_exists(TEST_SETTINGS_PATH), "迁移后应生成 settings.cfg 文件")

## AC-2.4：GameSession 生命周期与 Main.next_stage_requested 切关记分修复
func test_ac2_4_game_session_lifecycle_and_next_stage_victory() -> void:
	print("  >>> [AC-2.4] 校验 GameSession 生命周期与 Main 切关后胜利写入正确关卡")
	var ss := _get_save_service()
	var gs := _get_game_session()
	assert_not_null(ss, "SaveService 不可为 null")
	assert_not_null(gs, "GameSession 不可为 null")
	if ss == null or gs == null:
		return

	_remove_user_file_if_exists(TEST_SAVE_PATH)
	ss.set_save_path_for_test(TEST_SAVE_PATH)
	ss.reset_campaign()
	gs.reset_session_for_test()

	# 1. 模式、选关与引擎生命周期
	gs.set_mode(gs.GameMode.PASS_AND_PLAY)
	assert_equal(gs.active_controller_type, "PassAndPlayController", "PASS_AND_PLAY 应同步控制器名")
	assert_false(gs.select_stage("STAGE_C"), "未解锁关卡 STAGE_C 应拒绝选择并返回 false")
	assert_true(gs.select_stage("STAGE_A"), "已解锁关卡 STAGE_A 应允许选择")

	var started_count: Array[int] = [0]
	var cleared_count: Array[int] = [0]
	var cb_start := func(_e, _c): started_count[0] += 1
	var cb_clear := func(): cleared_count[0] += 1
	gs.engine_started.connect(cb_start)
	gs.engine_cleared.connect(cb_clear)

	var eng: GameEngine = gs.start_new_engine(StageRunConfig.create_solo_golems("STAGE_A"), 2026, false)
	assert_not_null(eng, "start_new_engine 必须返回有效 GameEngine")
	assert_equal(gs.current_engine, eng, "GameSession.current_engine 必须绑定当前引擎")
	assert_equal(started_count[0], 1, "start_new_engine 必须发射 engine_started")

	gs.clear_engine()
	assert_equal(gs.current_engine, null, "clear_engine 后 current_engine 必须为 null")
	assert_equal(cleared_count[0], 1, "clear_engine 必须发射 engine_cleared")

	gs.engine_started.disconnect(cb_start)
	gs.engine_cleared.disconnect(cb_clear)

	# 2. Main 真实场景树下：验证不注入 router 与 next_stage_requested 切关记分正确
	var tree := _get_tree()
	if tree == null or tree.root == null:
		return

	ss.reset_campaign()
	gs.reset_session_for_test()

	var main_node: Main = PREFAB_MAIN.instantiate() as Main
	tree.root.add_child(main_node)
	await tree.process_frame

	assert_not_null(main_node.title_screen, "Main 启动后必须挂载 TitleScreen")
	assert_equal(main_node.title_screen.router, null, "Main 不再向 TitleScreen 注入 screen.router")

	main_node.show_stage_select_screen()
	await tree.process_frame
	assert_not_null(main_node.stage_select_screen, "show_stage_select_screen 必须挂载 StageSelectScreen")
	assert_equal(main_node.stage_select_screen.router, null, "Main 不再向 StageSelectScreen 注入 screen.router")

	main_node.start_gameplay("STAGE_A", 77)
	await tree.process_frame
	assert_equal(gs.current_stage_id, "STAGE_A", "开局后 GameSession.current_stage_id 应为 STAGE_A")

	# 模拟 STAGE_A 胜利（4 星，14 回合），解锁 STAGE_B
	var st_a: GameState = main_node.engine.get_state()
	st_a.resources.star_count = 4
	st_a.turn_count = 14
	main_node._on_game_victory("STAGE_A_CLEAR")
	await tree.process_frame

	assert_true(ss.is_stage_unlocked("STAGE_B"), "STAGE_A 胜利后应解锁 STAGE_B")
	assert_equal(ss.get_campaign_progress().get_mastery_stars("STAGE_A"), 4, "STAGE_A 战绩应记入 4 星")

	# 通过 GameOverDialog.next_stage_requested 切关到 STAGE_B
	main_node.game_over_dialog.next_stage_requested.emit("STAGE_B")
	await tree.process_frame

	assert_equal(gs.current_stage_id, "STAGE_B", "next_stage_requested 切关后 GameSession.current_stage_id 必须更新为 STAGE_B")
	assert_equal(String(main_node.current_run_config.stage_id), "STAGE_B", "next_stage_requested 切关后 current_run_config.stage_id 必须为 STAGE_B")

	# 模拟 STAGE_B 胜利（5 星，11 回合），断言战绩记入 STAGE_B 且解锁 STAGE_C
	var st_b: GameState = main_node.engine.get_state()
	st_b.resources.star_count = 5
	st_b.turn_count = 11
	main_node._on_game_victory("STAGE_B_CLEAR")
	await tree.process_frame

	assert_equal(ss.get_campaign_progress().get_mastery_stars("STAGE_B"), 5, "切关后胜利战绩必须准确记入 STAGE_B (5 星)")
	assert_equal(ss.get_campaign_progress().get_best_turns("STAGE_B"), 11, "切关后胜利回合数必须准确记入 STAGE_B (11 回合)")
	assert_equal(ss.get_campaign_progress().get_mastery_stars("STAGE_A"), 4, "STAGE_A 原本 4 星记录不得被 STAGE_B 覆盖")
	assert_true(ss.is_stage_unlocked("STAGE_C"), "STAGE_B 胜利后应解锁 STAGE_C")

	main_node.queue_free()
	await tree.process_frame
	await tree.process_frame

## AC-3：无 Main 宿主直接挂载 TitleScreen 与 StageSelectScreen
func test_ac3_standalone_screens_without_main_host() -> void:
	print("  >>> [AC-3] 校验无 Main 宿主直接挂载 TitleScreen / StageSelectScreen 与信号解绑安全")
	var tree := _get_tree()
	var ss := _get_save_service()
	var gs := _get_game_session()
	if tree == null or tree.root == null or ss == null or gs == null:
		return

	_remove_user_file_if_exists(TEST_SAVE_PATH)
	ss.set_save_path_for_test(TEST_SAVE_PATH)
	ss.reset_campaign()
	gs.reset_session_for_test()

	# 1. 独立挂载 TitleScreen，验证无 Main 宿主下直接读写 GameSession
	var title: TitleScreen = PREFAB_TITLE.instantiate()
	tree.root.add_child(title)
	await tree.process_frame
	assert_equal(title.router, null, "有 Autoload 时独立挂载的 TitleScreen 不应强制创建本地 router")

	title._on_player_count_selected(2)
	await tree.process_frame
	assert_equal(gs.current_mode, gs.GameMode.PASS_AND_PLAY, "TitleScreen 选择多人应写入 GameSession.PASS_AND_PLAY")
	assert_not_null(gs.current_run_config, "TitleScreen 选择模式后 GameSession.current_run_config 必须非空")
	assert_equal(gs.current_run_config.player_count, 2, "GameSession.current_run_config.player_count 应为 2")

	tree.root.remove_child(title)
	title.free()
	await tree.process_frame

	# 2. 先通过 SaveService 解锁 STAGE_B，再独立挂载 StageSelectScreen 验证数据来自 SaveService
	ss.record_stage_victory("STAGE_A", 3, 18)

	var select_screen: StageSelectScreen = PREFAB_STAGE_SELECT.instantiate()
	tree.root.add_child(select_screen)
	await tree.process_frame

	assert_equal(select_screen.router, null, "有 Autoload 时独立挂载的 StageSelectScreen 不应强制创建本地 router")
	assert_not_null(select_screen.current_run_config, "StageSelectScreen 应自动从 GameSession 同步 current_run_config")
	assert_true(select_screen.card_nodes["STAGE_B"].is_unlocked, "StageSelectScreen 应直接从 SaveService 读取 STAGE_B 已解锁")
	assert_equal(select_screen.card_nodes["STAGE_A"].best_stars, 3, "StageSelectScreen 应显示 SaveService 中的 STAGE_A 星数 3")
	assert_equal(select_screen.card_nodes["STAGE_A"].best_turns, 18, "StageSelectScreen 应显示 SaveService 中的 STAGE_A 回合数 18")

	# 点击已解锁 STAGE_B 并确认出征，验证写入 GameSession
	select_screen.selected_stage_id = "STAGE_B"
	select_screen._on_start_pressed()
	await tree.process_frame
	assert_equal(gs.current_stage_id, "STAGE_B", "StageSelectScreen 出征后 GameSession.current_stage_id 应更新为 STAGE_B")

	# 卸载 StageSelectScreen 后再次触发 SaveService 信号，确认无空悬连接崩溃
	tree.root.remove_child(select_screen)
	select_screen.free()
	await tree.process_frame
	ss.load_campaign()
	assert_true(true, "StageSelectScreen 退树后已安全断开 SaveService 信号连接")
