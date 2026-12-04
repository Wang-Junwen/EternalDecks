# QA 独立异源验收套件：Task #113（架构规格同步、静态门禁与仓库卫生收口）
# 严格依据 docs/designer/PRD_113_Architecture_Sync_And_Repo_Hygiene.md (AC-01 ~ AC-07) 独立编写
extends TestCase

const ARCH_SPEC_PATH := "res://docs/coordinator/Architecture_Spec_v2.1.md"
const ARCH_REVIEW_PATH := "res://docs/coordinator/Architecture_Review_Godot_Best_Practices.md"
const DOCS_README_PATH := "res://docs/README.md"
const BUG_LIST_PATH := "res://docs/coordinator/Bug_List.md"
const BUG_ARCHIVE_PATH := "res://docs/archive/legacy_coordinator_specs/Bug_List_Archive_20261123.md"
const ARCH_GUARD_SCRIPT := "res://.agents/tools/ci/arch_guard.py"
const CI_WORKFLOW_PATH := "res://.github/workflows/ci.yml"

func _init() -> void:
	super._init("【QA-113】架构规格同步、静态门禁与仓库卫生独立验收套件")

func run_tests() -> void:
	_test_ac01_architecture_specs_and_readme_sync()
	_test_ac02_bug_list_archive_and_dedup()
	_test_ac03_zero_preload_shadow_and_global_class_resolution()
	_test_ac04_core_isolation_autoload_guard_and_ci()
	_test_ac05_orphan_uids_and_removed_artifacts()
	_test_ac06_protected_whitelist_assets_intact()

func _read_text(res_path: String) -> String:
	var abs_path := ProjectSettings.globalize_path(res_path)
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return ""
	return f.get_as_text()

func _collect_files_recursive(dir_abs: String, suffix: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir_abs)
	if d == null:
		return
	d.list_dir_begin()
	var item := d.get_next()
	while item != "":
		if item == "." or item == ".." or item == ".godot" or item == ".git" or item == "__pycache__":
			item = d.get_next()
			continue
		var full := dir_abs.path_join(item)
		if d.current_is_dir():
			_collect_files_recursive(full, suffix, out)
		elif item.ends_with(suffix):
			out.append(full)
		item = d.get_next()
	d.list_dir_end()

func _strip_gd_comment(line: String) -> String:
	var in_single := false
	var in_double := false
	var escaped := false
	for i in range(line.length()):
		var ch := line.substr(i, 1)
		if escaped:
			escaped = false
			continue
		if ch == "\\":
			escaped = true
			continue
		if ch == "'" and not in_double:
			in_single = not in_single
		elif ch == "\"" and not in_single:
			in_double = not in_double
		elif ch == "#" and not in_single and not in_double:
			return line.substr(0, i)
	return line

# ==============================================================================
# AC-01: 规格同步完备性
# ==============================================================================
func _test_ac01_architecture_specs_and_readme_sync() -> void:
	print("  >>> [QA-113-01] 验证 Architecture_Spec_v2.1.md、Architecture_Review 与 docs/README.md 同步")
	var spec := _read_text(ARCH_SPEC_PATH)
	assert_true(spec.length() > 1000, "Architecture_Spec_v2.1.md 必须存在且内容完整")
	assert_true(spec.contains("v2.2"), "Architecture_Spec_v2.1.md 必须升级标注 v2.2")
	assert_true(spec.contains("设计目标") and spec.contains("当前现状"), "必须明确标注设计目标 vs 当前现状")
	assert_true(spec.contains("ResourceCatalogLoader") and spec.contains("EternalDefinition") and spec.contains("RecipeDefinition"), "必须涵盖 #105 四大 Resource 模型")
	assert_true(spec.contains("SeatConfig") and spec.contains("SlotRef") and spec.contains("ZoneMoveArgs") and spec.contains("StateChangeContext") and spec.contains("SettlementContext") and spec.contains("MatchSnapshot"), "必须涵盖 #106 六大强类型契约")
	assert_true(spec.contains("SaveService") and spec.contains("SettingsService") and spec.contains("GameSession"), "必须涵盖 #107 三大 Autoload 服务层")
	assert_true(spec.contains("IdleState") and spec.contains("PlayState") and spec.contains("CraftState") and spec.contains("GiveState") and spec.contains("AbilityTargetState"), "必须涵盖 #108 五大状态对象")
	assert_true(spec.contains("SaveData") and spec.contains("ReplayRunner") and spec.contains("compute_state_hash"), "必须涵盖 #109 存档与确定性回放")
	assert_true(spec.contains("FieldState.row_sealed"), "必须涵盖 #115 场域行封锁权威态原则")
	assert_true(spec.contains("BoardTopBarPresenter") and spec.contains("BoardRevivalCoordinator"), "必须涵盖 #104 九大 Presenter")

	var review := _read_text(ARCH_REVIEW_PATH)
	assert_true(review.contains("整改跟踪回溯表"), "Architecture_Review_Godot_Best_Practices.md 必须包含第六章整改跟踪回溯表")
	assert_true(review.contains("P0-1") and review.contains("P2-4"), "回溯表必须覆盖 P0-1 ~ P2-4 整改项")

	var readme := _read_text(DOCS_README_PATH)
	assert_true(readme.contains("assets/") and readme.contains("data/") and readme.contains("services/") and readme.contains("presenters/") and readme.contains("states/") and readme.contains("art/") and readme.contains("reports/"), "docs/README.md 必须包含全部现行新目录")
	assert_true(readme.contains("core/") and readme.contains("ui/") and readme.contains("bugfix/") and readme.contains("qa/") and readme.contains("framework/"), "docs/README.md 必须反映 tests 正交目录")
	assert_false(readme.contains("tests/unit/") or readme.contains("tests/simulation/") or readme.contains("tests/fixtures/"), "docs/README.md 不得保留已废弃测试子目录")

# ==============================================================================
# AC-02: Bug_List 归档与去重
# ==============================================================================
func _test_ac02_bug_list_archive_and_dedup() -> void:
	print("  >>> [QA-113-02] 验证 Bug_List.md 轻量指针、1680 行归档及重复文档移除")
	var pointer_abs := ProjectSettings.globalize_path(BUG_LIST_PATH)
	assert_true(FileAccess.file_exists(pointer_abs), "docs/coordinator/Bug_List.md 必须存在")
	var f_ptr := FileAccess.open(pointer_abs, FileAccess.READ)
	var ptr_len := f_ptr.get_length()
	var ptr_text := f_ptr.get_as_text()
	assert_true(ptr_len > 0 and ptr_len < 4096, "Bug_List.md 必须为 < 4KB 轻量指针 (实测: %d 字节)" % ptr_len)
	assert_true(ptr_text.contains("Vikunja Project #2"), "Bug_List.md 必须明确指向 Vikunja Project #2")
	assert_true(ptr_text.contains("BUG-030"), "Bug_List.md 必须包含 BUG-030 核查追踪指引")

	var archive_abs := ProjectSettings.globalize_path(BUG_ARCHIVE_PATH)
	assert_true(FileAccess.file_exists(archive_abs), "Bug_List_Archive_20261123.md 必须存在")
	var arch_text := _read_text(BUG_ARCHIVE_PATH)
	var line_count := arch_text.split("\n", true).size()
	# 末尾换行可能导致 1680 或 1681
	assert_true(line_count >= 1680, "归档文件必须完整保留 1680 行历史正文 (实测分割数: %d)" % line_count)
	assert_true(arch_text.contains("BUG-001") and arch_text.contains("BUG-030"), "归档文件必须完整保留 BUG-001 ~ BUG-030 记录")

	assert_false(FileAccess.file_exists(ProjectSettings.globalize_path("res://docs/rules/Game_Ingress_And_Stage_Selection_Spec.md")), "重复文档 docs/rules/Game_Ingress_And_Stage_Selection_Spec.md 必须已移除")

# ==============================================================================
# AC-03 & AC-07: 全仓零 preload 遮蔽与全局 class_name 无头实例化
# ==============================================================================
func _test_ac03_zero_preload_shadow_and_global_class_resolution() -> void:
	print("  >>> [QA-113-03] 独立扫描全仓 preload 遮蔽与验证全局 class_name 直接实例化")
	var root_abs := ProjectSettings.globalize_path("res://")
	var gd_files: Array[String] = []
	_collect_files_recursive(root_abs.path_join("scripts"), ".gd", gd_files)
	_collect_files_recursive(root_abs.path_join("scenes"), ".gd", gd_files)

	var re_cname := RegEx.new()
	re_cname.compile("^\\s*class_name\\s+(\\w+)")
	var global_classes: Dictionary = {}
	for fp in gd_files:
		var txt := FileAccess.open(fp, FileAccess.READ).get_as_text()
		for line in txt.split("\n"):
			var code := _strip_gd_comment(line)
			var m := re_cname.search(code)
			if m != null:
				global_classes[m.get_string(1)] = fp

	assert_true(global_classes.size() >= 100, "项目全局 class_name 数量应正常注册 (>=100, 实测: %d)" % global_classes.size())

	var all_gd: Array[String] = gd_files.duplicate()
	_collect_files_recursive(root_abs.path_join("tests"), ".gd", all_gd)
	var re_preload := RegEx.new()
	re_preload.compile("^\\s*(?:const|var)\\s+(\\w+)\\b.*preload\\s*\\(")
	var shadow_hits: Array[String] = []
	for fp in all_gd:
		var txt := FileAccess.open(fp, FileAccess.READ).get_as_text()
		var lines := txt.split("\n")
		for idx in range(lines.size()):
			var code := _strip_gd_comment(lines[idx])
			var m := re_preload.search(code)
			if m != null:
				var ident := m.get_string(1)
				if global_classes.has(ident):
					shadow_hits.append("%s:%d (%s)" % [fp, idx + 1, ident])

	assert_equal(shadow_hits.size(), 0, "scripts/scenes/tests 全仓 preload 遮蔽必须为 0 (命中: %s)" % str(shadow_hits))

	# 验证关键全局类在无 preload 声明下均可正常实例化与加载资源
	var eng := GameEngine.new()
	eng.set_presentation_sync_enabled(false)
	assert_not_null(eng, "GameEngine 全局类必须可直接实例化")
	var st := eng.initialize_stage_a(StageRunConfig.create_multiplayer(2), 113001)
	assert_not_null(st, "GameState 与 StageRunConfig 全局类必须正常协作初始化")
	assert_true(EternalDatabase.get_all_eternals().size() == 12, "EternalDatabase 必须加载 12 位永恒者")
	assert_true(RecipeDatabase.get_all_recipes().size() == 8, "RecipeDatabase 必须加载 8 个配方")
	assert_true(StageDatabase.get_all_stages().size() == 6, "StageDatabase 必须加载 6 个关卡")
	assert_true(TerrainDatabase.get_all_terrains().size() == 10, "TerrainDatabase 必须加载 10 种地形")

# ==============================================================================
# AC-04: Core 层零 UI/Autoload 依赖、Autoload 零 class_name、CI 与门禁脚本校验
# ==============================================================================
func _test_ac04_core_isolation_autoload_guard_and_ci() -> void:
	print("  >>> [QA-113-04] 验证 Core 隔离、Autoload 无 class_name 及 CI 门禁文件")
	assert_true(FileAccess.file_exists(ProjectSettings.globalize_path(ARCH_GUARD_SCRIPT)), "arch_guard.py 必须存在")
	assert_true(FileAccess.file_exists(ProjectSettings.globalize_path(CI_WORKFLOW_PATH)), ".github/workflows/ci.yml 必须存在")
	var ci_txt := _read_text(CI_WORKFLOW_PATH)
	assert_true(ci_txt.contains("arch_guard.py") and ci_txt.contains("--only-g05"), "ci.yml 必须接入 static-arch-guard 与 godot-headless-core")

	# G-01 独立验证
	var core_files: Array[String] = []
	_collect_files_recursive(ProjectSettings.globalize_path("res://scripts/core"), ".gd", core_files)
	var re_g01 := RegEx.new()
	re_g01.compile("\\b(Node|Node2D|Control|CanvasItem|SceneTree|GameSession|SaveService|SettingsService)\\b|res://scenes/|/root/|\\bget_tree\\s*\\(|\\bget_node\\b|@onready")
	var g01_hits: Array[String] = []
	for fp in core_files:
		var lines := FileAccess.open(fp, FileAccess.READ).get_as_text().split("\n")
		for idx in range(lines.size()):
			var code := _strip_gd_comment(lines[idx]).strip_edges()
			if code.is_empty():
				continue
			if re_g01.search(code) != null:
				g01_hits.append("%s:%d" % [fp, idx + 1])
	assert_equal(g01_hits.size(), 0, "scripts/core/** 对 Node/UI/Autoload 依赖必须为 0 (命中: %s)" % str(g01_hits))

	# G-03 独立验证
	var autoload_scripts := [
		"res://scripts/services/SaveService.gd",
		"res://scripts/services/SettingsService.gd",
		"res://scripts/services/GameSession.gd",
	]
	var re_cname := RegEx.new()
	re_cname.compile("^\\s*class_name\\s+\\w+")
	for sp in autoload_scripts:
		var txt := _read_text(sp)
		assert_true(txt.length() > 0, "Autoload 脚本必须存在: %s" % sp)
		var has_cname := false
		for line in txt.split("\n"):
			if re_cname.search(_strip_gd_comment(line)) != null:
				has_cname = true
		assert_false(has_cname, "Autoload 脚本严禁声明 class_name: %s" % sp)

# ==============================================================================
# AC-05: 仓库冗余与孤立 .uid 清零
# ==============================================================================
func _test_ac05_orphan_uids_and_removed_artifacts() -> void:
	print("  >>> [QA-113-05] 验证高危一次性脚本已删及全仓零孤立 .uid")
	assert_false(FileAccess.file_exists(ProjectSettings.globalize_path("res://scripts/tools/phase2_to_4_implementation.py")), "高危一次性脚本 phase2_to_4_implementation.py 必须已删除")
	assert_false(FileAccess.file_exists(ProjectSettings.globalize_path("res://test_verbose.log")), "工作区不得存在 test_verbose.log")
	assert_false(FileAccess.file_exists(ProjectSettings.globalize_path("res://tests/core/test_ui_flow.gd.uid")), "孤立 .uid 残片 test_ui_flow.gd.uid 必须已清理")

	var root_abs := ProjectSettings.globalize_path("res://")
	var uid_files: Array[String] = []
	for d in ["scripts", "scenes", "tests", "data", "assets", "docs"]:
		_collect_files_recursive(root_abs.path_join(d), ".uid", uid_files)
	var orphans: Array[String] = []
	for uf in uid_files:
		var src := uf.substr(0, uf.length() - 4)
		if not FileAccess.file_exists(src):
			orphans.append(uf)
	assert_equal(orphans.size(), 0, "全仓孤立 .uid 残片数必须为 0 (发现: %s)" % str(orphans))

# ==============================================================================
# AC-06: 白名单保护资产零误删校验
# ==============================================================================
func _test_ac06_protected_whitelist_assets_intact() -> void:
	print("  >>> [QA-113-06] 验证 PRD_113 第 5.2 节保护白名单资产 100% 物理完整")
	var protected_files := [
		"res://docs/designer/PRD_101_CardViewFactory.md",
		"res://docs/designer/PRD_104_BoardView_Presenter_Refactor.md",
		"res://docs/designer/PRD_105_Data_Driven_Resources.md",
		"res://docs/designer/PRD_106_Typed_Data_Contracts.md",
		"res://docs/designer/PRD_107_Autoload_Service_Layer.md",
		"res://docs/designer/PRD_108_InputStateMachine_States.md",
		"res://docs/designer/PRD_109_SaveData_Deterministic_Replay.md",
		"res://docs/designer/PRD_110_Theme_SemanticColors_Localization.md",
		"res://docs/designer/PRD_111_Animation_Tween_Scheduler.md",
		"res://docs/designer/PRD_112_Test_Suite_Hygiene_And_Fuzzing.md",
		"res://docs/designer/PRD_113_Architecture_Sync_And_Repo_Hygiene.md",
		"res://docs/designer/PRD_114_GiveMode_Player_Highlight.md",
		"res://docs/art/Art_Asset_Outline_V2.md",
		"res://docs/art/style_anchors/S-00.png",
		"res://docs/art/style_anchors/S-01.jpg",
		"res://docs/art/style_anchors/S-02.jpg",
		"res://assets/brand/A-03.jpg",
		"res://assets/cards/backs/D-01.jpg",
		"res://assets/cards/frames/D-10.png",
		"res://assets/cards/frames/D-11.png",
		"res://assets/cards/frames/D-12.png",
		"res://assets/cards/frames/D-13.png",
		"res://assets/cards/frames/D-14.png",
		"res://assets/cards/frames/D-15.png",
		"res://assets/cards/frames/D-16.png",
		"res://assets/cards/frames/D-31.jpg",
		"res://assets/cards/frames/D-33.jpg",
		"res://assets/cards/frames/E-00.jpg",
		"res://assets/cards/illustrations/D-30.jpg",
		"res://assets/cards/illustrations/D-34.jpg",
		"res://assets/cards/totems/D-17.jpg",
		"res://assets/cards/totems/D-18.jpg",
		"res://assets/cards/totems/D-19.jpg",
		"res://assets/cards/totems/D-20.jpg",
		"res://assets/cards/totems/D-21.jpg",
		"res://assets/eternals/portraits/A-1.jpg",
		"res://assets/eternals/portraits/A-2.jpg",
		"res://assets/eternals/portraits/A-3.jpg",
		"res://assets/eternals/portraits/B-1.jpg",
		"res://assets/eternals/portraits/B-2.jpg",
		"res://assets/eternals/portraits/B-3.jpg",
		"res://assets/eternals/portraits/C-1.jpg",
		"res://assets/eternals/seals/E-13.jpg",
		"res://.agents/templates/development_task_template.md",
		"res://.agents/templates/playtest_feedback_template.md",
		"res://.agents/templates/bug_rca_template.md",
		"res://.agents/templates/qa_report_template.md",
		"res://.agents/templates/release_template.md",
		"res://docs/official_rules/Official_Rulebook_Master_Transcription.md",
	]
	for p in protected_files:
		assert_true(FileAccess.file_exists(ProjectSettings.globalize_path(p)), "白名单保护文件必须完整存在: %s" % p)
