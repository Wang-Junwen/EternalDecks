# QA 独立异源验收套件：Task #107 引入 Autoload 服务层（GameSession / SaveService / SettingsService）
# 严格遵循独立盲审原则：基于 docs/designer/PRD_107_Autoload_Service_Layer.md 与官方规则母本，
# 独立验证 AC-1 ~ AC-4：
#   1. 物理目录隔离、无 class_name 遮蔽、scripts/core/** 零 Autoload/Node/SceneTree 依赖门禁；
#   2. SaveService / SettingsService / GameSession 持久化、边界钳位、损坏回退、旁路修改同步与信号转发；
#   3. 无 Main 宿主独立挂载 TitleScreen / StageSelectScreen 兼容与 _exit_tree() 信号清理；
#   4. Main.tscn 1920x1080 端到端黑盒点击流（Title -> StageSelect -> Briefing -> BoardView -> 胜利 -> 下一关再胜利）、
#      UIGeometryAuditor 几何审计与 next_stage_requested 切关后胜利写入正确关卡缺陷回归；
#   5. 旧版无 schema_version 存档平滑迁移与不覆盖已有 settings.cfg 规则。
class_name TestQATask107AutoloadServices
extends TestCase

const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")
const PREFAB_TITLE := preload("res://scenes/title/TitleScreen.tscn")
const PREFAB_STAGE_SELECT := preload("res://scenes/stages/StageSelectScreen.tscn")
const UIGeometryAuditor := preload("res://tests/framework/ui_geometry_auditor.gd")

const QA_SAVE_PATH := "user://qa_107_campaign_save.json"
const QA_CORRUPT_SAVE_PATH := "user://qa_107_corrupt_save.json"
const QA_LEGACY_SAVE_PATH := "user://qa_107_legacy_save.json"
const QA_SETTINGS_PATH := "user://qa_107_settings.cfg"
const QA_CORRUPT_SETTINGS_PATH := "user://qa_107_corrupt_settings.cfg"
const QA_MIGRATE_SETTINGS_PATH := "user://qa_107_migrate_settings.cfg"
const QA_EXISTING_SETTINGS_PATH := "user://qa_107_existing_settings.cfg"

func _init() -> void:
	super._init("QA-独立验收套件: Task #107 Autoload 服务层 (GameSession/SaveService/SettingsService)")

func run_tests() -> void:
	print("=================================================================")
	print("【QA 独立验收套件】Task #107 Autoload 服务层独立质量验收")
	print("=================================================================")

	# 备份/隔离真实 user:// 路径，避免污染玩家或后续测试状态
	var save_svc := _get_autoload("SaveService")
	var settings_svc := _get_autoload("SettingsService")
	var session_svc := _get_autoload("GameSession")

	_cleanup_qa_temp_files()
	if save_svc != null:
		save_svc.set_save_path_for_test(QA_SAVE_PATH)
		save_svc.reset_campaign()
	if settings_svc != null:
		settings_svc.set_settings_path_for_test(QA_SETTINGS_PATH)
		settings_svc.reset_to_defaults()
	if session_svc != null:
		session_svc.reset_session_for_test()

	test_qa_01_ac1_physical_isolation_and_zero_core_dependency()
	test_qa_02_ac2_save_service_contracts_corruption_and_external_sync()
	test_qa_03_ac2_settings_service_clamping_persistence_and_headless_safety()
	await test_qa_04_ac2_game_session_lifecycle_enum_alignment_and_signal_forwarding()
	await test_qa_05_ac3_e2e_blackbox_flow_standalone_screens_and_geometry_audit()
	test_qa_06_ac4_legacy_save_migration_and_non_overwrite_guard()

	# 收尾复原
	if session_svc != null:
		session_svc.reset_session_for_test()
	if save_svc != null:
		save_svc.set_save_path_for_test("user://campaign_save.json")
	if settings_svc != null:
		settings_svc.set_settings_path_for_test("user://settings.cfg")
	_cleanup_qa_temp_files()

# ------------------------------------------------------------------------------
# 辅助设施
# ------------------------------------------------------------------------------
func _get_autoload(node_name: String) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(node_name)

func _mount_1080p(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.size = Vector2i(1920, 1080)
		if node is Control:
			(node as Control).size = Vector2(1920, 1080)
		tree.root.add_child(node)
		await tree.process_frame
		await tree.process_frame
	return node

func _unmount_and_free(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func _wait_frames(count: int = 2) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for _i in range(count):
		await tree.process_frame

func _remove_user_file(user_path: String) -> void:
	if FileAccess.file_exists(user_path):
		var abs_path := ProjectSettings.globalize_path(user_path)
		DirAccess.remove_absolute(abs_path)

func _cleanup_qa_temp_files() -> void:
	for p in [
		QA_SAVE_PATH,
		QA_CORRUPT_SAVE_PATH,
		QA_LEGACY_SAVE_PATH,
		QA_SETTINGS_PATH,
		QA_CORRUPT_SETTINGS_PATH,
		QA_MIGRATE_SETTINGS_PATH,
		QA_EXISTING_SETTINGS_PATH
	]:
		_remove_user_file(p)

func _collect_gd_files_recursive(dir_path: String, out_files: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var item := dir.get_next()
	while item != "":
		if item != "." and item != "..":
			var full := dir_path.path_join(item)
			if dir.current_is_dir():
				_collect_gd_files_recursive(full, out_files)
			elif item.ends_with(".gd"):
				out_files.append(full)
		item = dir.get_next()
	dir.list_dir_end()

func _read_text_file(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var content := f.get_as_text()
	f.close()
	return content

# ------------------------------------------------------------------------------
# QA-01: AC-1 物理目录隔离、无 class_name 遮蔽、scripts/core 零反向依赖门禁
# ------------------------------------------------------------------------------
func test_qa_01_ac1_physical_isolation_and_zero_core_dependency() -> void:
	print("  >>> [QA-01] AC-1 物理目录隔离、无 class_name 遮蔽与核心层零污染审计")

	# 1. 三大 Autoload 脚本物理存在、继承 Node、无 class_name 遮蔽
	var service_paths := [
		"res://scripts/services/SaveService.gd",
		"res://scripts/services/SettingsService.gd",
		"res://scripts/services/GameSession.gd"
	]
	for sp in service_paths:
		assert_true(FileAccess.file_exists(sp), "服务脚本必须存在于 scripts/services/: %s" % sp)
		var content := _read_text_file(sp)
		var has_extends_node := false
		var has_class_name_decl := false
		for raw_line in content.split("\n"):
			var line := raw_line.strip_edges()
			if line.begins_with("#") or line == "":
				continue
			if line.begins_with("extends Node"):
				has_extends_node = true
			if line.begins_with("class_name ") or line.begins_with("class_name\t"):
				has_class_name_decl = true
		assert_true(has_extends_node, "%s 必须继承 Node" % sp)
		assert_false(has_class_name_decl, "%s 严禁声明 class_name 以免遮蔽 Autoload 单例名" % sp)

	# 2. project.godot [autoload] 注册与顺序校验
	var godot_cfg := _read_text_file("res://project.godot")
	assert_true(godot_cfg.find("[autoload]") >= 0, "project.godot 必须包含 [autoload] 配置节")
	var idx_save := godot_cfg.find("SaveService=\"*res://scripts/services/SaveService.gd\"")
	var idx_settings := godot_cfg.find("SettingsService=\"*res://scripts/services/SettingsService.gd\"")
	var idx_session := godot_cfg.find("GameSession=\"*res://scripts/services/GameSession.gd\"")
	assert_true(idx_save >= 0, "project.godot 必须注册 SaveService Autoload")
	assert_true(idx_settings >= 0, "project.godot 必须注册 SettingsService Autoload")
	assert_true(idx_session >= 0, "project.godot 必须注册 GameSession Autoload")
	assert_true(idx_save < idx_session and idx_settings < idx_session, "SaveService 与 SettingsService 必须先于 GameSession 初始化")

	# 3. 场景树 /root/* 单例真实就绪
	var save_svc := _get_autoload("SaveService")
	var settings_svc := _get_autoload("SettingsService")
	var session_svc := _get_autoload("GameSession")
	assert_not_null(save_svc, "/root/SaveService 必须已自动挂载")
	assert_not_null(settings_svc, "/root/SettingsService 必须已自动挂载")
	assert_not_null(session_svc, "/root/GameSession 必须已自动挂载")

	# 4. scripts/core/** 全量静态扫描（过滤注释行，严防反向依赖）
	var core_files: Array[String] = []
	_collect_gd_files_recursive("res://scripts/core", core_files)
	assert_true(core_files.size() > 10, "scripts/core 下应扫描到全量核心脚本 (实际: %d)" % core_files.size())

	var forbidden_tokens := [
		"GameSession",
		"SaveService",
		"SettingsService",
		"/root/",
		"Engine.get_main_loop",
		"extends Node"
	]
	var violations: Array[String] = []
	for cf in core_files:
		var lines := _read_text_file(cf).split("\n")
		for i in range(lines.size()):
			var code_line := lines[i].strip_edges()
			if code_line == "" or code_line.begins_with("#"):
				continue
			# 剥离行尾注释
			var hash_pos := code_line.find("#")
			if hash_pos >= 0:
				code_line = code_line.substr(0, hash_pos).strip_edges()
			for tok in forbidden_tokens:
				if code_line.find(tok) >= 0:
					violations.append("%s:%d -> %s" % [cf, i + 1, tok])
	assert_equal(violations.size(), 0, "scripts/core/** 代码行不得出现任何 Autoload/Node/SceneTree 引用 (违规: %s)" % str(violations))

	# 5. Main.gd 移除 screen.router 手工注入验证
	var main_code := _read_text_file("res://scenes/main/Main.gd")
	assert_true(main_code.find("title_screen.router =") < 0, "Main.gd 不得再手工向 title_screen.router 注入")
	assert_true(main_code.find("stage_select_screen.router =") < 0, "Main.gd 不得再手工向 stage_select_screen.router 注入")

	# 6. 纯 RefCounted 核心对象脱离 Autoload 独立实例化运行
	var pure_cfg := StageRunConfig.create_solo_golems(&"STAGE_A")
	var pure_engine := GameEngine.new()
	var pure_state := pure_engine.initialize_stage_a(pure_cfg, 777)
	assert_not_null(pure_state, "纯核心 GameEngine 在脱离 Autoload 实例化时必须成功初始化")
	var pure_prog := CampaignProgress.create_default()
	assert_true(pure_prog.is_stage_unlocked("STAGE_A"), "纯核心 CampaignProgress 默认应解锁 STAGE_A")
	assert_false(pure_prog.is_stage_unlocked("STAGE_B"), "纯核心 CampaignProgress 默认应锁定 STAGE_B")

# ------------------------------------------------------------------------------
# QA-02: AC-2 SaveService 持久化契约、坏档容错与旁路同步打压
# ------------------------------------------------------------------------------
func test_qa_02_ac2_save_service_contracts_corruption_and_external_sync() -> void:
	print("  >>> [QA-02] AC-2 SaveService 持久化、单调最优记录、损坏回退与旁路感知校验")
	var ss := _get_autoload("SaveService")
	assert_not_null(ss, "SaveService 必须存在")

	ss.set_save_path_for_test(QA_SAVE_PATH)
	ss.reset_campaign()

	assert_true(ss.is_stage_unlocked("STAGE_A"), "重置后 STAGE_A 必须解锁")
	assert_false(ss.is_stage_unlocked("STAGE_B"), "重置后 STAGE_B 必须锁定")

	var unlocked_events: Array[String] = []
	var written_events: Array[bool] = []
	var on_unlock := func(sid: String): unlocked_events.append(sid)
	var on_written := func(_p: String, ok: bool): written_events.append(ok)
	ss.stage_unlocked.connect(on_unlock)
	ss.save_written.connect(on_written)

	# 1. 记录 STAGE_A 胜利 -> 落盘 + 解锁 STAGE_B + 发射信号
	var res: Dictionary = ss.record_stage_victory("STAGE_A", 4, 12, StageRunConfig.Difficulty.NOVICE)
	assert_equal(res.get("newly_unlocked", ""), "STAGE_B", "通关 STAGE_A 应解锁 STAGE_B")
	assert_true("STAGE_B" in unlocked_events, "SaveService 应发射 stage_unlocked('STAGE_B')")
	assert_true(written_events.size() >= 1 and written_events[-1], "SaveService 应发射 save_written(..., true)")

	# 2. 单调性校验：后续较低星数/较多回合不应覆盖历史更优战绩
	ss.record_stage_victory("STAGE_A", 2, 30, StageRunConfig.Difficulty.NOVICE)
	var legacy_dict: Dictionary = ss.get_legacy_save_dict()
	assert_equal(int(legacy_dict.get("schema_version", 0)), 1, "raw_save_data 必须包含 schema_version = 1")
	assert_equal(int(legacy_dict.get("stage_stars", {}).get("STAGE_A", 0)), 4, "较低星数胜利不应覆盖历史最高 4 星")
	assert_equal(int(legacy_dict.get("best_turns", {}).get("STAGE_A", 999)), 12, "较慢回合胜利不应覆盖历史最佳 12 回合")

	# 3. 破坏内存实例后从磁盘重新加载恢复
	ss.campaign_progress = null
	var reloaded: CampaignProgress = ss.load_campaign(QA_SAVE_PATH)
	assert_true(reloaded.is_stage_unlocked("STAGE_B"), "重新 load_campaign 后必须保留 STAGE_B 解锁")
	assert_equal(reloaded.get_mastery_stars("STAGE_A"), 4, "重新加载后 STAGE_A 星数应保持 4")
	assert_equal(reloaded.get_best_turns("STAGE_A"), 12, "重新加载后 STAGE_A 最佳回合应保持 12")

	# 4. 逆向打压：损坏 JSON / 非字典 JSON / 空文件
	for bad_payload in ["{corrupt_json:::!!!", "[1, 2, 3]", ""]:
		var f_bad := FileAccess.open(QA_CORRUPT_SAVE_PATH, FileAccess.WRITE)
		f_bad.store_string(bad_payload)
		f_bad.close()
		var fallback_prog: CampaignProgress = ss.load_campaign(QA_CORRUPT_SAVE_PATH)
		assert_not_null(fallback_prog, "损坏存档 '%s' 回退结果不得为 null" % bad_payload)
		assert_true(fallback_prog.is_stage_unlocked("STAGE_A"), "损坏存档回退后 STAGE_A 必须解锁")
		assert_false(fallback_prog.is_stage_unlocked("STAGE_B"), "损坏存档回退后 STAGE_B 必须锁定")

	# 5. 非法写入路径失败容错（不得崩溃）
	var bad_write_ok: bool = ss.save_campaign("user://qa_107_nonexistent_dir/impossible.json")
	assert_false(bad_write_ok, "写入不存在子目录应安全返回 false")
	assert_false(written_events[-1], "失败写入应发射 save_written(..., false)")

	# 6. 旁路修改磁盘存档时 get_campaign_progress() 自动感知重载
	ss.set_save_path_for_test(QA_SAVE_PATH)
	var ext_f := FileAccess.open(QA_SAVE_PATH, FileAccess.WRITE)
	ext_f.store_string(JSON.stringify({
		"schema_version": 1,
		"unlocked_stages": ["STAGE_A", "STAGE_B", "STAGE_C"]
	}))
	ext_f.close()
	assert_true(ss.is_stage_unlocked("STAGE_C"), "外部直接更新磁盘 JSON 后，SaveService 应感知同步并解锁 STAGE_C")

	ss.stage_unlocked.disconnect(on_unlock)
	ss.save_written.disconnect(on_written)

# ------------------------------------------------------------------------------
# QA-03: AC-2 SettingsService 钳位、持久化、损坏容错与 Headless 安全
# ------------------------------------------------------------------------------
func test_qa_03_ac2_settings_service_clamping_persistence_and_headless_safety() -> void:
	print("  >>> [QA-03] AC-2 SettingsService 边界钳位、ConfigFile 往返与 Headless 安全验证")
	var set_svc := _get_autoload("SettingsService")
	assert_not_null(set_svc, "SettingsService 必须存在")

	set_svc.set_settings_path_for_test(QA_SETTINGS_PATH)
	set_svc.reset_to_defaults()

	assert_true(absf(set_svc.master_volume - 0.8) < 0.001, "默认 master_volume 应为 0.8")
	assert_true(absf(set_svc.bgm_volume - 0.8) < 0.001, "默认 bgm_volume 应为 0.8")
	assert_true(absf(set_svc.sfx_volume - 0.8) < 0.001, "默认 sfx_volume 应为 0.8")
	assert_false(set_svc.fullscreen, "默认 fullscreen 应为 false")
	assert_true(absf(set_svc.animation_speed_scale - 1.0) < 0.001, "默认 animation_speed_scale 应为 1.0")
	assert_false(set_svc.reduce_motion, "默认 reduce_motion 应为 false")

	var changed_log: Dictionary = {}
	var on_changed := func(k: StringName, v: Variant): changed_log[k] = v
	set_svc.settings_changed.connect(on_changed)

	# 1. 极值钳位测试 (persist = false 不落盘)
	set_svc.set_master_volume(-4.0, false)
	assert_true(absf(set_svc.get_master_volume() - 0.0) < 0.001, "master_volume 下限必须钳位至 0.0")
	set_svc.set_master_volume(9.5, false)
	assert_true(absf(set_svc.get_master_volume() - 1.0) < 0.001, "master_volume 上限必须钳位至 1.0")
	set_svc.set_bgm_volume(-1.0, false)
	assert_true(absf(set_svc.bgm_volume - 0.0) < 0.001, "bgm_volume 下限必须钳位至 0.0")
	set_svc.set_sfx_volume(3.0, false)
	assert_true(absf(set_svc.sfx_volume - 1.0) < 0.001, "sfx_volume 上限必须钳位至 1.0")
	set_svc.set_animation_speed_scale(0.05, false)
	assert_true(absf(set_svc.animation_speed_scale - 0.5) < 0.001, "animation_speed_scale 下限必须钳位至 0.5")
	set_svc.set_animation_speed_scale(50.0, false)
	assert_true(absf(set_svc.animation_speed_scale - 3.0) < 0.001, "animation_speed_scale 上限必须钳位至 3.0")

	# 确认 persist=false 未覆盖磁盘上的默认值 0.8
	var cfg_check := ConfigFile.new()
	assert_equal(cfg_check.load(QA_SETTINGS_PATH), OK, "默认设置文件应已落盘")
	assert_true(absf(float(cfg_check.get_value("audio", "master_volume", -1.0)) - 0.8) < 0.001, "persist=false 时不得提前改写磁盘文件")

	# 2. 真实修改并落盘 -> 重新加载恢复
	set_svc.set_master_volume(0.45)
	set_svc.set_bgm_volume(0.60)
	set_svc.set_sfx_volume(0.25)
	set_svc.set_fullscreen(true)
	set_svc.set_animation_speed_scale(1.5)
	set_svc.set_reduce_motion(true)
	set_svc.set_fullscreen(false) # Headless 下往返切换安全不崩

	assert_equal(changed_log.get(&"reduce_motion"), true, "settings_changed 应记录 reduce_motion=true")
	assert_true(absf(float(changed_log.get(&"master_volume", -1.0)) - 0.45) < 0.001, "settings_changed 应记录 master_volume=0.45")

	# 清空内存字段并重读
	set_svc.master_volume = 0.0
	set_svc.animation_speed_scale = 0.5
	set_svc.reduce_motion = false
	set_svc.load_settings(QA_SETTINGS_PATH)
	assert_true(absf(set_svc.master_volume - 0.45) < 0.001, "重新加载后 master_volume 应恢复 0.45")
	assert_true(absf(set_svc.bgm_volume - 0.60) < 0.001, "重新加载后 bgm_volume 应恢复 0.60")
	assert_true(absf(set_svc.sfx_volume - 0.25) < 0.001, "重新加载后 sfx_volume 应恢复 0.25")
	assert_true(absf(set_svc.animation_speed_scale - 1.5) < 0.001, "重新加载后 animation_speed_scale 应恢复 1.5")
	assert_true(set_svc.reduce_motion, "重新加载后 reduce_motion 应恢复 true")

	# 3. 损坏 .cfg 文件容错回退
	var bad_cfg := FileAccess.open(QA_CORRUPT_SETTINGS_PATH, FileAccess.WRITE)
	bad_cfg.store_string("[broken\n===not_valid_ini===\n[[")
	bad_cfg.close()
	set_svc.load_settings(QA_CORRUPT_SETTINGS_PATH)
	assert_true(absf(set_svc.master_volume - 0.8) < 0.001, "损坏 settings.cfg 时应回退默认值 0.8")

	set_svc.settings_changed.disconnect(on_changed)

# ------------------------------------------------------------------------------
# QA-04: AC-2 GameSession 生命周期、枚举对齐与信号转发
# ------------------------------------------------------------------------------
func test_qa_04_ac2_game_session_lifecycle_enum_alignment_and_signal_forwarding() -> void:
	print("  >>> [QA-04] AC-2 GameSession 生命周期、枚举数值对齐与信号转发验证")
	var gs := _get_autoload("GameSession")
	var ss := _get_autoload("SaveService")
	assert_not_null(gs, "GameSession 必须存在")
	assert_not_null(ss, "SaveService 必须存在")
	await _wait_frames(1)

	ss.set_save_path_for_test(QA_SAVE_PATH)
	ss.reset_campaign()
	gs.reset_session_for_test()

	# 1. 枚举数值对齐 (防止过渡期 SceneRouter 转换错位)
	assert_equal(int(gs.GameMode.SOLO_GOLEM), int(SceneRouter.GameMode.SOLO_GOLEM), "SOLO_GOLEM 枚举值必须与 SceneRouter 一致 (0)")
	assert_equal(int(gs.GameMode.PASS_AND_PLAY), int(SceneRouter.GameMode.PASS_AND_PLAY), "PASS_AND_PLAY 枚举值必须与 SceneRouter 一致 (1)")

	var engine_counts: Array[int] = [0, 0] # [started, cleared]
	var forwarded_unlocks: Array[String] = []
	var on_eng_start := func(_e, _c): engine_counts[0] += 1
	var on_eng_clear := func(): engine_counts[1] += 1
	var on_gs_unlock := func(sid: String): forwarded_unlocks.append(sid)

	gs.engine_started.connect(on_eng_start)
	gs.engine_cleared.connect(on_eng_clear)
	gs.stage_unlocked.connect(on_gs_unlock)

	# 2. 模式与配置同步
	var mp_cfg := StageRunConfig.create_multiplayer(4, &"STAGE_A", StageRunConfig.Difficulty.STANDARD)
	gs.set_run_config(mp_cfg)
	assert_equal(int(gs.current_mode), int(gs.GameMode.PASS_AND_PLAY), "传入 MULTIPLAYER_PASS_PLAY 配置应自动同步 PASS_AND_PLAY")
	assert_equal(gs.active_controller_type, "PassAndPlayController", "多人模式控制器描述应为 PassAndPlayController")

	# 3. 锁定关卡拦截
	assert_false(gs.select_stage("STAGE_B"), "STAGE_B 未解锁时 select_stage 必须返回 false")
	assert_equal(gs.current_stage_id, "STAGE_A", "拒绝非法选关后 current_stage_id 不得被污染")
	assert_equal(gs.current_run_config.stage_id, &"STAGE_A", "拒绝非法选关后 current_run_config.stage_id 不得被污染")

	# 4. 启动引擎 & 清理引擎幂等性
	var eng: GameEngine = gs.start_new_engine(null, 2026, false)
	assert_not_null(eng, "start_new_engine 必须返回有效 GameEngine 实例")
	assert_equal(gs.current_engine, eng, "GameSession.current_engine 必须绑定新引擎")
	assert_equal(engine_counts[0], 1, "start_new_engine 应发射 engine_started")

	gs.clear_engine()
	gs.clear_engine() # 连续二次清理应幂等，不重复发射信号
	assert_true(gs.current_engine == null, "clear_engine 后 current_engine 必须为 null")
	assert_equal(engine_counts[1], 1, "连续两次 clear_engine 仅应发射 1 次 engine_cleared")

	# 5. 通过 GameSession 结算胜利并验证 SaveService 信号转发
	var v_res: Dictionary = gs.record_stage_victory(4, 10)
	assert_equal(v_res.get("newly_unlocked", ""), "STAGE_B", "GameSession.record_stage_victory 应正确委托解锁 STAGE_B")
	assert_true("STAGE_B" in forwarded_unlocks, "SaveService.stage_unlocked 必须转发至 GameSession.stage_unlocked")
	assert_true(gs.select_stage("stage_b"), "STAGE_B 解锁后 select_stage('stage_b') 应规范化并成功")
	assert_equal(gs.current_stage_id, "STAGE_B", "规范化后 current_stage_id 应为 STAGE_B")
	assert_equal(gs.current_run_config.stage_id, &"STAGE_B", "select_stage 后 current_run_config.stage_id 应同步为 STAGE_B")

	gs.engine_started.disconnect(on_eng_start)
	gs.engine_cleared.disconnect(on_eng_clear)
	gs.stage_unlocked.disconnect(on_gs_unlock)

# ------------------------------------------------------------------------------
# QA-05: AC-3 无 Main 宿主独立挂载、E2E 黑盒点击流、1080p 几何审计与切关回归
# ------------------------------------------------------------------------------
func test_qa_05_ac3_e2e_blackbox_flow_standalone_screens_and_geometry_audit() -> void:
	print("  >>> [QA-05] AC-3 无宿主独立屏幕挂载、1920x1080 几何审计、全链路点击流与切关结算回归")
	var gs := _get_autoload("GameSession")
	var ss := _get_autoload("SaveService")
	ss.set_save_path_for_test(QA_SAVE_PATH)
	ss.reset_campaign()
	gs.reset_session_for_test()

	# --- Part A: 无 Main 宿主独立挂载 TitleScreen ---
	var title: TitleScreen = PREFAB_TITLE.instantiate()
	await _mount_1080p(title)
	assert_true(title.router == null, "存在 GameSession Autoload 时，TitleScreen.router 不应被强行创建")
	var geo_title := UIGeometryAuditor.audit_tree(title, true)
	assert_true(geo_title.passed, "TitleScreen 独立 1080p 挂载不得存在几何缺陷 (issues=%s)" % str(geo_title.issues))

	# 真实点击多人按钮 -> 弹窗 -> 点击 3P 按钮
	title.passplay_btn.pressed.emit()
	await _wait_frames(2)
	assert_true(title.player_count_modal != null and title.player_count_modal.visible, "点击 PassPlayButton 应显示 PlayerCountModal")
	title.player_count_modal.card_3p_btn.pressed.emit()
	await _wait_frames(2)
	assert_equal(int(gs.current_mode), int(gs.GameMode.PASS_AND_PLAY), "点击 3P 后 GameSession.current_mode 应切换为 PASS_AND_PLAY")
	assert_not_null(gs.current_run_config, "点击 3P 后 GameSession.current_run_config 不得为空")
	assert_equal(gs.current_run_config.player_count, 3, "点击 3P 后 player_count 应为 3")

	# 真实点击单人按钮切回 SOLO_GOLEM
	title.solo_btn.pressed.emit()
	await _wait_frames(2)
	assert_equal(int(gs.current_mode), int(gs.GameMode.SOLO_GOLEM), "点击 SoloButton 后 GameSession.current_mode 应切换为 SOLO_GOLEM")
	assert_equal(int(gs.current_run_config.game_mode), int(StageRunConfig.GameMode.SOLO_GOLEMS), "单人配置应为 SOLO_GOLEMS")
	await _unmount_and_free(title)

	# --- Part B: 无 Main 宿主独立挂载 StageSelectScreen + 动态解锁刷新 + 解绑检查 ---
	var stage_sel: StageSelectScreen = PREFAB_STAGE_SELECT.instantiate()
	await _mount_1080p(stage_sel)
	assert_true(stage_sel.router == null, "存在 Autoload 时 StageSelectScreen.router 应保持 null")
	assert_true(stage_sel.card_nodes.has("STAGE_A") and stage_sel.card_nodes["STAGE_A"].is_unlocked, "STAGE_A 卡片应处于解锁态")
	assert_true(stage_sel.card_nodes.has("STAGE_B") and not stage_sel.card_nodes["STAGE_B"].is_unlocked, "STAGE_B 卡片初始应处于锁定态")

	var geo_topbar := UIGeometryAuditor.audit_tree(stage_sel.get_node("TopBar"), true)
	var geo_carousel := UIGeometryAuditor.audit_tree(stage_sel.get_node("StageCarousel"), true)
	assert_true(geo_topbar.passed and geo_carousel.passed, "StageSelectScreen 独立 1080p 挂载可见区域 (TopBar+StageCarousel) 不得存在几何缺陷 (issues=%s)" % str(geo_topbar.issues + geo_carousel.issues))

	# 逆向点击未解锁卡片 STAGE_B -> 不得打开战备台
	stage_sel.card_nodes["STAGE_B"].action_button.pressed.emit()
	await _wait_frames(2)
	assert_false(stage_sel.stage_briefing_dialog.visible, "点击未解锁 STAGE_B 卡片不得弹出战备指挥台")

	# 在线通关 STAGE_A -> SaveService 发射 stage_unlocked -> StageSelectScreen 自动刷新解锁 STAGE_B
	ss.record_stage_victory("STAGE_A", 4, 14, StageRunConfig.Difficulty.NOVICE)
	await _wait_frames(3)
	assert_true(stage_sel.card_nodes.has("STAGE_B") and stage_sel.card_nodes["STAGE_B"].is_unlocked, "SaveService 发射 stage_unlocked 后 StageSelectScreen 必须动态刷新解锁 STAGE_B")

	# 点击 STAGE_A 卡片弹出战备指挥台 + 1080p 几何审计
	stage_sel.card_nodes["STAGE_A"].action_button.pressed.emit()
	await _wait_frames(2)
	assert_true(stage_sel.stage_briefing_dialog.visible, "点击已解锁 STAGE_A 卡片应打开 StageBriefingDialog")
	var geo_brief := UIGeometryAuditor.audit_tree(stage_sel.stage_briefing_dialog, true)
	assert_true(geo_brief.passed, "StageBriefingDialog 展开态不得存在几何缺陷 (issues=%s)" % str(geo_brief.issues))

	# 卸载销毁后验证 _exit_tree() 显式解绑 SaveService 信号
	var conns_before: int = ss.stage_unlocked.get_connections().size()
	await _unmount_and_free(stage_sel)
	var conns_after: int = ss.stage_unlocked.get_connections().size()
	assert_true(conns_after < conns_before, "StageSelectScreen 退树销毁后必须断开对 SaveService.stage_unlocked 的信号连接")

	# --- Part C: 完整 Main.tscn E2E 黑盒流 + next_stage_requested 切关写对关卡回归 ---
	ss.reset_campaign()
	gs.reset_session_for_test()
	var main: Main = PREFAB_MAIN.instantiate()
	await _mount_1080p(main)

	assert_equal(int(gs.current_screen), int(gs.ScreenId.TITLE), "Main 启动后 GameSession.current_screen 应为 TITLE")
	assert_not_null(main.title_screen, "Main 启动后必须挂载 TitleScreen")
	assert_true(main.title_screen.router == null, "Main 不得再给 title_screen.router 注入实例")

	# 点击单人模式进入选关大地图
	main.title_screen.solo_btn.pressed.emit()
	await _wait_frames(3)
	assert_equal(int(gs.current_screen), int(gs.ScreenId.STAGE_SELECT), "进入选关界面后 current_screen 应为 STAGE_SELECT")
	assert_not_null(main.stage_select_screen, "Main 必须挂载 StageSelectScreen")
	assert_true(main.stage_select_screen.router == null, "Main 不得再给 stage_select_screen.router 注入实例")

	# 点击 STAGE_A 卡片 -> 点击出征按钮进入牌桌
	main.stage_select_screen.card_nodes["STAGE_A"].action_button.pressed.emit()
	await _wait_frames(2)
	main.stage_select_screen.stage_briefing_dialog.embark_btn.pressed.emit()
	await _wait_frames(3)

	assert_equal(int(gs.current_screen), int(gs.ScreenId.GAMEPLAY), "出征后 current_screen 应为 GAMEPLAY")
	assert_not_null(main.board_view, "出征后 Main 必须挂载 BoardView")
	assert_equal(gs.current_engine, main.engine, "GameSession.current_engine 必须与 Main.engine 一致")
	var geo_board := UIGeometryAuditor.audit_tree(main.board_view, true)
	assert_true(geo_board.passed, "Main -> BoardView 对局中 1080p 审计不得出现几何缺陷 (issues=%s)" % str(geo_board.issues))

	# 触发 STAGE_A 胜利结算
	main.engine.get_state().resources.star_count = 4
	main.engine.get_state().turn_count = 11
	main.engine.get_events().game_victory.emit("qa_stage_a_victory")
	await _wait_frames(2)
	assert_true(ss.is_stage_unlocked("STAGE_B"), "STAGE_A 胜利后 SaveService 必须解锁 STAGE_B")
	assert_equal(ss.get_campaign_progress().get_mastery_stars("STAGE_A"), 4, "STAGE_A 胜利应记录 4 星")

	# 【核心回归点】点击结算弹窗的“下一关”按钮切换到 STAGE_B，再触发胜利，绝不能记回 STAGE_A！
	assert_not_null(main.game_over_dialog.next_stage_btn, "结算弹窗必须存在 NextStageBtn")
	main.game_over_dialog.next_stage_btn.pressed.emit()
	await _wait_frames(3)
	assert_equal(gs.current_stage_id, "STAGE_B", "点击下一关后 GameSession.current_stage_id 必须更新为 STAGE_B")
	assert_equal(main.current_run_config.stage_id, &"STAGE_B", "点击下一关后 current_run_config.stage_id 必须更新为 STAGE_B")

	main.engine.get_state().resources.star_count = 3
	main.engine.get_state().turn_count = 15
	main.engine.get_events().game_victory.emit("qa_stage_b_victory")
	await _wait_frames(2)
	assert_true(ss.is_stage_unlocked("STAGE_C"), "切关至 STAGE_B 后再胜利必须解锁 STAGE_C")
	assert_equal(ss.get_campaign_progress().get_mastery_stars("STAGE_B"), 3, "STAGE_B 胜利战绩(3星)必须准确记入 STAGE_B")
	assert_equal(ss.get_campaign_progress().get_mastery_stars("STAGE_A"), 4, "STAGE_B 胜利不得篡改 STAGE_A 的 4 星记录")

	# 兼容代理压测：高频通过 main.router.set_mode 切换，确保与 GameSession 同步无崩
	for i in range(6):
		var m := SceneRouter.GameMode.PASS_AND_PLAY if i % 2 == 0 else SceneRouter.GameMode.SOLO_GOLEM
		main.router.set_mode(m)
		assert_equal(int(gs.current_mode), int(m), "main.router.set_mode 代理应实时同步至 GameSession (iter=%d)" % i)

	main.show_title_screen()
	await _wait_frames(2)
	assert_true(gs.current_engine == null, "返回标题页后 GameSession.current_engine 必须已被清理")
	assert_equal(int(gs.current_screen), int(gs.ScreenId.TITLE), "返回标题页后 current_screen 应恢复 TITLE")

	await _unmount_and_free(main)

# ------------------------------------------------------------------------------
# QA-06: AC-4 旧版无 schema_version 存档平滑迁移与不覆盖现有配置守卫
# ------------------------------------------------------------------------------
func test_qa_06_ac4_legacy_save_migration_and_non_overwrite_guard() -> void:
	print("  >>> [QA-06] AC-4 旧版存档无损迁移与已有 settings.cfg 不覆盖校验")
	var ss := _get_autoload("SaveService")
	var set_svc := _get_autoload("SettingsService")

	# 构造旧版 campaign_save.json（无 schema_version，含 audio_volume=0.35）
	var legacy_json := {
		"unlocked_stages": ["STAGE_A", "STAGE_B"],
		"stage_stars": {"STAGE_A": 3},
		"best_turns": {"STAGE_A": 18},
		"audio_volume": 0.35
	}
	var lf := FileAccess.open(QA_LEGACY_SAVE_PATH, FileAccess.WRITE)
	lf.store_string(JSON.stringify(legacy_json, "\t"))
	lf.close()

	_remove_user_file(QA_MIGRATE_SETTINGS_PATH)

	ss.set_save_path_for_test(QA_LEGACY_SAVE_PATH)
	assert_true(ss.is_stage_unlocked("STAGE_A"), "旧存档 STAGE_A 应保持解锁")
	assert_true(ss.is_stage_unlocked("STAGE_B"), "旧存档 STAGE_B 应无损迁移解锁")
	assert_false(ss.is_stage_unlocked("STAGE_C"), "旧存档 STAGE_C 应保持锁定")
	assert_equal(ss.get_campaign_progress().get_mastery_stars("STAGE_A"), 3, "旧存档 stage_stars 应无损恢复为 3")
	assert_equal(ss.get_campaign_progress().get_best_turns("STAGE_A"), 18, "旧存档 best_turns 应无损恢复为 18")
	assert_true(ss.has_legacy_audio_volume, "SaveService 应检测到旧存档遗留 audio_volume")
	assert_true(absf(ss.legacy_audio_volume - 0.35) < 0.001, "legacy_audio_volume 应解析为 0.35")

	# 1. 无 settings.cfg 时，SettingsService 应平滑继承 audio_volume=0.35 并落盘
	set_svc.set_settings_path_for_test(QA_MIGRATE_SETTINGS_PATH)
	assert_true(absf(set_svc.master_volume - 0.35) < 0.001, "无 settings.cfg 时应平滑迁移旧 audio_volume=0.35")
	assert_true(FileAccess.file_exists(QA_MIGRATE_SETTINGS_PATH), "迁移后应生成 settings.cfg 文件")

	# 2. 若已存在 settings.cfg（例如 master_volume=0.65），不得被旧存档 audio_volume 覆盖
	var existing_cfg := ConfigFile.new()
	existing_cfg.set_value("audio", "master_volume", 0.65)
	existing_cfg.set_value("audio", "bgm_volume", 0.70)
	existing_cfg.set_value("audio", "sfx_volume", 0.55)
	existing_cfg.save(QA_EXISTING_SETTINGS_PATH)

	set_svc.set_settings_path_for_test(QA_EXISTING_SETTINGS_PATH)
	assert_true(absf(set_svc.master_volume - 0.65) < 0.001, "已存在 settings.cfg 时严禁被旧存档 audio_volume 覆盖")
	assert_true(absf(set_svc.bgm_volume - 0.70) < 0.001, "已存在 settings.cfg 的 bgm_volume 必须保留")
