# 设置面板 (SettingsDialog) 局内外全入口与音频开关/音量联动自动化测试
class_name TestSettingsDialog
extends TestCase

const TEST_SETTINGS_PATH := "user://test_settings_dialog.cfg"
const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")

func _init() -> void:
	super._init("SettingsDialog 音频开关/音量调节与局内外调出全链路测试")

func run_tests() -> void:
	await test_settings_dialog_controls_and_persistence()
	await test_settings_dialog_accessible_from_all_screens()
	_cleanup_test_settings()

func _get_tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

func _get_settings_service() -> Node:
	var tree := _get_tree()
	return tree.root.get_node_or_null("SettingsService") if tree and tree.root else null

func _cleanup_test_settings() -> void:
	var sets := _get_settings_service()
	if sets != null:
		sets.set_settings_path_for_test("user://settings.cfg")
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))

func test_settings_dialog_controls_and_persistence() -> void:
	var sets := _get_settings_service()
	assert_not_null(sets, "SettingsService 必须已注册")
	if sets == null:
		return

	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))
	sets.set_settings_path_for_test(TEST_SETTINGS_PATH)
	sets.reset_to_defaults()

	var dlg: SettingsDialog = load("res://scenes/ui/SettingsDialog.tscn").instantiate() as SettingsDialog
	_get_tree().root.add_child(dlg)
	await _get_tree().process_frame

	dlg.open_dialog()
	assert_true(dlg.visible, "open_dialog 后设置面板必须可见")
	assert_equal(dlg.bgm_percent.text, "80%", "初始背景音乐百分比应为 80%")
	assert_equal(dlg.sfx_percent.text, "80%", "初始游戏音效百分比应为 80%")

	# 1. 调节 BGM 滑块与静音开关（静音后应保留原滑块音量）
	dlg.bgm_slider.value = 35.0
	assert_true(absf(float(sets.bgm_volume) - 0.35) < 0.01, "拖动 BGM 滑块应同步至 SettingsService (0.35)")
	dlg.bgm_toggle.button_pressed = false
	assert_true(bool(sets.bgm_muted), "关闭 BGM 开关应设置 bgm_muted = true")
	assert_true(absf(float(sets.bgm_volume) - 0.35) < 0.01, "静音 BGM 时应保留原音量值 0.35")
	assert_equal(dlg.bgm_percent.text, "静音", "静音时百分比标签应显示静音")

	# 2. 拖动 SFX 滑块应自动解除 SFX 静音
	dlg.sfx_toggle.button_pressed = false
	assert_true(bool(sets.sfx_muted), "关闭 SFX 开关应设置 sfx_muted = true")
	dlg.sfx_slider.value = 60.0
	assert_false(bool(sets.sfx_muted), "拖动 SFX 滑块至 >0 应自动解除静音")
	assert_true(absf(float(sets.sfx_volume) - 0.60) < 0.01, "SFX 音量应更新为 0.60")

	# 3. 持久化重新加载校验
	sets.load_settings(TEST_SETTINGS_PATH)
	assert_true(bool(sets.bgm_muted), "重新加载后 bgm_muted 必须保持 true")
	assert_true(absf(float(sets.bgm_volume) - 0.35) < 0.01, "重新加载后 bgm_volume 必须保持 0.35")
	assert_false(bool(sets.sfx_muted), "重新加载后 sfx_muted 必须保持 false")
	assert_true(absf(float(sets.sfx_volume) - 0.60) < 0.01, "重新加载后 sfx_volume 必须保持 0.60")

	# 4. 点击恢复默认
	dlg.reset_btn.pressed.emit()
	assert_false(bool(sets.bgm_muted), "恢复默认后 bgm_muted 应为 false")
	assert_true(absf(float(sets.bgm_volume) - 0.8) < 0.01, "恢复默认后 bgm_volume 应为 0.8")
	assert_equal(dlg.bgm_percent.text, "80%", "恢复默认后 UI 应同步刷新为 80%")

	dlg.close_dialog()
	assert_false(dlg.visible, "close_dialog 后设置面板必须隐藏")
	dlg.queue_free()
	await _get_tree().process_frame

func test_settings_dialog_accessible_from_all_screens() -> void:
	var main_inst: Main = PREFAB_MAIN.instantiate() as Main
	_get_tree().root.add_child(main_inst)
	await _get_tree().process_frame

	# 入口 1：局外 - 标题界面
	assert_not_null(main_inst.title_screen, "Main 启动后应显示标题界面")
	assert_not_null(main_inst.title_screen.settings_btn, "标题界面必须包含设置按钮")
	main_inst.title_screen.settings_btn.pressed.emit()
	assert_not_null(main_inst.settings_dialog, "点击标题界面设置按钮应创建 SettingsDialog")
	assert_true(main_inst.settings_dialog.visible, "标题界面点击设置按钮应弹出设置面板")
	main_inst.settings_dialog.close_dialog()

	# 入口 2：局外 - 战役选关界面
	main_inst.show_stage_select_screen()
	await _get_tree().process_frame
	assert_not_null(main_inst.stage_select_screen, "应切换至战役选关界面")
	assert_not_null(main_inst.stage_select_screen.settings_btn, "战役选关顶栏必须包含设置按钮")
	main_inst.stage_select_screen.settings_btn.pressed.emit()
	assert_not_null(main_inst.settings_dialog, "战役选关界面点击设置按钮应创建 SettingsDialog")
	assert_true(main_inst.settings_dialog.visible, "战役选关界面点击设置按钮应弹出设置面板")
	main_inst.settings_dialog.close_dialog()

	# 入口 3 & 4：局内 - 牌桌顶栏直达 & 暂停菜单内调出
	main_inst.start_gameplay("STAGE_A", 2026)
	await _get_tree().process_frame
	assert_not_null(main_inst.board_view, "应进入局内牌桌")
	assert_not_null(main_inst.board_view.settings_button, "牌桌顶栏必须包含设置按钮")
	main_inst.board_view.settings_button.pressed.emit()
	assert_not_null(main_inst.settings_dialog, "牌桌顶栏点击设置按钮应弹出 SettingsDialog")
	assert_true(main_inst.settings_dialog.visible, "牌桌顶栏调出后设置面板必须可见")
	main_inst.settings_dialog.close_dialog()

	assert_not_null(main_inst.pause_dialog, "局内必须挂载 PauseDialog")
	assert_not_null(main_inst.pause_dialog.settings_btn, "暂停菜单必须包含音频设置按钮")
	main_inst.pause_dialog.open_dialog()
	main_inst.pause_dialog.settings_btn.pressed.emit()
	assert_true(main_inst.settings_dialog.visible, "暂停菜单中点击音频设置按钮必须弹出设置面板")
	main_inst.settings_dialog.close_dialog()

	main_inst.queue_free()
	await _get_tree().process_frame
