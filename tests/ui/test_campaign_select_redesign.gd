class_name TestCampaignSelectRedesign
extends TestCase

## 【任务 #79】选关流程重塑与战备 UI 规范专属验收测试套件 (PRD-079)
## 验证单链路选关流、微缩放光晕、暗金扁平轨、母本权威战役设定与出征防抖锁定

const PREFAB_STAGE_SELECT := preload("res://scenes/stages/StageSelectScreen.tscn")
const PREFAB_STAGE_CARD := preload("res://scenes/stages/StageCard.tscn")
const PREFAB_STAGE_BRIEFING := preload("res://scenes/ui/StageBriefingDialog.tscn")
const StageRunConfig := preload("res://scripts/core/models/StageRunConfig.gd")

func _init() -> void:
	super._init("【任务 #79】关卡选择重构与战备 UI 专属测试")

func run_tests() -> void:
	await test_stage_card_micro_interaction_scale_and_halo()
	await test_stage_card_locked_shake_and_hint()
	await test_stage_briefing_dialog_master_lore_and_diff_matrix()
	await test_single_path_streamlined_embark_flow()
	await test_scrollbar_completely_hidden_and_clean_presentation()

func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame
	return node

func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

## 1. 验证关卡卡片微交互：彻底杜绝 Y 轴晃动，改为 scale 1.03x 平滑微缩放与纯金光晕
func test_stage_card_micro_interaction_scale_and_halo() -> void:
	print("  >>> 子测试 1: StageCard 缩放微交互与 Y 轴物理位移杜绝验证")
	var card: StageCard = PREFAB_STAGE_CARD.instantiate()
	await _mount_scene(card)
	card.setup("STAGE_A", "自然之星", "Nature Star", 1, 4, true, 4, 10)
	
	var initial_y = card.position.y
	assert_equal(card.scale, Vector2.ONE, "初始卡片缩放比例必须为 1.0x")
	
	# 模拟鼠标 Hover 进入
	card._on_mouse_entered()
	assert_true(card.is_hovered, "鼠标进入后 is_hovered 应为 true")
	assert_equal(card.position.y, initial_y, "Hover 进入后卡片 Y 坐标必须绝对稳定，禁止产生 -6px 晃动！")
	
	# 等待 0.2s 缓动完成
	var tree := Engine.get_main_loop() as SceneTree
	for _i in range(15):
		await tree.process_frame
		
	assert_true(abs(card.scale.x - 1.03) < 0.05, "Hover 缓动后 X 缩放必须达到 1.03x")
	assert_true(abs(card.scale.y - 1.03) < 0.05, "Hover 缓动后 Y 缩放必须达到 1.03x")
	assert_equal(card.position.y, initial_y, "Hover 缓动完成后 Y 坐标依然保持守恒，零晃动")
	
	# 模拟鼠标离开
	card._on_mouse_exited()
	assert_false(card.is_hovered, "鼠标移出后 is_hovered 应为 false")
	assert_equal(card.position.y, initial_y, "移出时 Y 坐标必须绝对稳定")
	
	for _i in range(15):
		await tree.process_frame
		
	assert_true(abs(card.scale.x - 1.0) < 0.05, "移出后 X 缩放恢复 1.0x")
	assert_true(abs(card.scale.y - 1.0) < 0.05, "移出后 Y 缩放恢复 1.0x")
	
	await _unmount_and_free(card)

## 2. 验证未解锁卡片点击反馈：触发 Shake 震颤与前置解锁提示，拦截选关
func test_stage_card_locked_shake_and_hint() -> void:
	print("  >>> 子测试 2: 未解锁卡片金属震颤 Shake 动效与前置提示阻断")
	var card: StageCard = PREFAB_STAGE_CARD.instantiate()
	await _mount_scene(card)
	card.setup("STAGE_B", "幽灵镇", "Ghost Town", 2, 4, false, 0, 0, "STAGE_A")
	
	var clicked_box: Array[String] = []
	card.stage_clicked.connect(func(s_id: String): clicked_box.append(s_id))
	
	# 模拟点击未解锁卡片
	card._activate_card()
	assert_equal(clicked_box.size(), 0, "未解锁卡片点击绝对不得发射 stage_clicked 信号")
	
	# 验证 Shake 动效已启动
	assert_true(card.shake_tween != null and card.shake_tween.is_valid(), "未解锁卡片必须启动金属震颤 Shake 动效")
	
	# 验证解锁提示气泡生成
	assert_not_null(card.hint_bubble, "未解锁卡片被点击时必须生成解锁前置提示气泡")
	assert_true(card.hint_bubble.visible, "提示气泡必须处于可见展示态")
	assert_true(card.hint_bubble.text.contains("STAGE_A"), "提示文本必须明确指出需通关前置关卡 STAGE_A")
	
	await _unmount_and_free(card)

## 3. 验证一体化战备与出征指挥台：母本权威战役情报、Stage A 6大夺星途径与 4 档难度卡片
func test_stage_briefing_dialog_master_lore_and_diff_matrix() -> void:
	print("  >>> 子测试 3: StageBriefingDialog 母本世界观、6大夺星途径与4档难度动态摘要")
	var briefing_dlg: StageBriefingDialog = PREFAB_STAGE_BRIEFING.instantiate()
	await _mount_scene(briefing_dlg)
	
	# 1. 检视 Stage A
	briefing_dlg.open_for_stage("STAGE_A")
	assert_true(briefing_dlg.visible, "打开战备指挥台后必须可见")
	assert_true(briefing_dlg.stage_title_label.text.contains("自然之星"), "标题必须包含自然之星")
	assert_true(briefing_dlg.objective_label.text.contains("夺取 4 颗黄金星星"), "Stage A 核心获胜条件必须为夺取 4 颗黄金星星")
	assert_true(briefing_dlg.ways_to_star_panel.visible, "Stage A 检视中必须展示官方 6 大夺星途径清单")
	assert_true(briefing_dlg.eternals_label.text.contains("凤凰"), "登场永恒者阵容必须包含凤凰")
	assert_true(briefing_dlg.mechanics_label.text.contains("山脉"), "战场地形必须包含山脉升序")
	
	# 2. 检视 Stage B
	briefing_dlg.open_for_stage("STAGE_B")
	assert_true(briefing_dlg.stage_title_label.text.contains("幽灵镇"), "Stage B 标题必须为幽灵镇")
	assert_true(briefing_dlg.objective_label.text.contains("收集 4 把钥匙"), "Stage B~F 核心获胜条件必须为收集 4 把钥匙！")
	assert_false(briefing_dlg.ways_to_star_panel.visible, "Stage B 不应显示 Stage A 的夺星面板")
	
	# 3. 验证四大难度卡片与战备参数动态更新
	# 默认新手模式
	assert_equal(briefing_dlg.selected_difficulty, StageRunConfig.Difficulty.NOVICE, "默认难度必须为新手模式 NOVICE")
	assert_true(briefing_dlg.readiness_summary_label.text.contains("3 颗心心代币"), "新手模式初始必须包含 3 颗心心")
	assert_true(briefing_dlg.readiness_summary_label.text.contains("全额 3 张万能神鹿"), "新手模式必须包含全额神鹿 R 牌")
	
	# 切换至标准模式
	briefing_dlg.select_difficulty(StageRunConfig.Difficulty.STANDARD)
	assert_equal(briefing_dlg.selected_difficulty, StageRunConfig.Difficulty.STANDARD, "选定难度应为 STANDARD")
	assert_true(briefing_dlg.readiness_summary_label.text.contains("动态场地卡堆轮换"), "标准模式战备参数应提示动态场地轮换")
	
	# 切换至资深模式
	briefing_dlg.select_difficulty(StageRunConfig.Difficulty.VETERAN)
	assert_equal(briefing_dlg.selected_difficulty, StageRunConfig.Difficulty.VETERAN, "选定难度应为 VETERAN")
	assert_true(briefing_dlg.readiness_summary_label.text.contains("2 颗心心代币"), "资深模式初始心心必须被压制为 2 颗")
	
	# 切换至专业模式
	briefing_dlg.select_difficulty(StageRunConfig.Difficulty.EXPERT)
	assert_equal(briefing_dlg.selected_difficulty, StageRunConfig.Difficulty.EXPERT, "选定难度应为 EXPERT")
	assert_true(briefing_dlg.readiness_summary_label.text.contains("已彻底剔除"), "专业模式河流 R 牌必须提示已彻底剔除")
	
	await _unmount_and_free(briefing_dlg)

## 4. 验证单链路流畅出征：大地图去重、点击卡片直通 BriefingDialog、防抖出征发射
func test_single_path_streamlined_embark_flow() -> void:
	print("  >>> 子测试 4: 单链路直通选关流程与 0.5s 防抖锁定测试")
	var select_screen: StageSelectScreen = PREFAB_STAGE_SELECT.instantiate()
	await _mount_scene(select_screen)
	
	# 1. 验证大地图纯净性：常驻 BriefingPanel 已从大地图视觉中移除/隐藏
	assert_false(select_screen.briefing_panel.visible, "大地图右下角常驻出征面板必须彻底隐藏，杜绝双入口混淆")
	
	# 2. 验证横向暗金滚动条规范
	var h_bar := select_screen.stage_carousel.get_h_scroll_bar()
	assert_not_null(h_bar, "画卷滚动容器必须包含横向滚动条")
	assert_equal(select_screen.stage_carousel.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_NEVER, "水平滚动模式必须强制为 SCROLL_MODE_SHOW_NEVER 彻底隐形")
	assert_false(h_bar.visible, "横向滚动条必须彻底隐藏不可见，杜绝任何丑陋滚动条露面")
	
	# 3. 点击 Stage A 卡片，直通呼出一体化 StageBriefingDialog
	var card_a: StageCard = select_screen.card_nodes["STAGE_A"]
	assert_true(card_a.is_unlocked, "Stage A 必须已解锁")
	
	# 触发点击
	card_a._activate_card()
	assert_true(select_screen.stage_briefing_dialog.visible, "点击 Stage A 卡片后必须立即平滑升起 StageBriefingDialog")
	
	# 4. 在一体化战备中选定资深难度，并点击【⚔ 立即出征】
	select_screen.stage_briefing_dialog.select_difficulty(StageRunConfig.Difficulty.VETERAN)
	
	var embark_dispatched: Array[StageRunConfig] = []
	var stage_started_dispatched: Array[String] = []
	select_screen.embark_requested.connect(func(cfg: StageRunConfig): embark_dispatched.append(cfg))
	select_screen.stage_started.connect(func(s_id: String): stage_started_dispatched.append(s_id))
	
	var embark_btn: Button = select_screen.stage_briefing_dialog.embark_btn
	assert_not_null(embark_btn, "战备指挥台必须包含 EmbarkButton")
	
	# 触发点击出征
	embark_btn.pressed.emit()
	
	# 验证防抖机制：按钮立即置灰锁定
	assert_true(embark_btn.disabled, "出征按钮点击后必须立即置灰锁定，严防狂点连击！")
	
	# 狂点第二次不应重复发射
	embark_btn.pressed.emit()
	assert_equal(embark_dispatched.size(), 1, "多次连击绝不可重复发射 embark_requested 信号")
	assert_equal(stage_started_dispatched.size(), 1, "多次连击绝不可重复发射 stage_started 信号")
	
	# 验证出征配置契约
	var final_cfg: StageRunConfig = embark_dispatched[0]
	assert_equal(final_cfg.stage_id, "STAGE_A", "出征关卡 ID 必须为 STAGE_A")
	assert_equal(final_cfg.difficulty, StageRunConfig.Difficulty.VETERAN, "出征难度必须为 VETERAN")
	assert_equal(final_cfg.initial_hearts, 2, "资深模式初始心心必须为 2")
	assert_true(final_cfg.dynamic_terrain_middle, "资深模式必须开启中层动态地形")
	assert_true(final_cfg.dynamic_terrain_bottom, "资深模式必须开启下层动态地形")
	
	await _unmount_and_free(select_screen)

## 5. 验证滚动条彻底隐藏与极简纯净呈现 (遵从 Admin 审美纠偏，严禁任何丑陋滚动条露面)
func test_scrollbar_completely_hidden_and_clean_presentation() -> void:
	print("  >>> 子测试 5: ScrollContainer 滚动条彻底隐形与纯净视觉核验")
	var select_screen: StageSelectScreen = PREFAB_STAGE_SELECT.instantiate()
	await _mount_scene(select_screen)
	
	assert_true(select_screen.stage_carousel != null, "stage_carousel 必须有效")
	assert_equal(select_screen.stage_carousel.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_NEVER, "水平滚动模式必须强制为 SCROLL_MODE_SHOW_NEVER")
	assert_equal(select_screen.stage_carousel.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_NEVER, "垂直滚动模式必须强制为 SCROLL_MODE_SHOW_NEVER")
	
	var h_bar = select_screen.stage_carousel.get_h_scroll_bar()
	if h_bar:
		assert_false(h_bar.visible, "水平滚动条可视性必须强制为 false，严禁暴露")
		assert_equal(h_bar.modulate.a, 0.0, "水平滚动条透明度必须为 0.0 完全隐形")
		
	# 验证依然支持鼠标滚轮平滑驱动横向滚动
	var init_scroll = select_screen.stage_carousel.scroll_horizontal
	var wheel_down = InputEventMouseButton.new()
	wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel_down.pressed = true
	select_screen._on_stage_carousel_gui_input(wheel_down)
	assert_equal(select_screen.stage_carousel.scroll_horizontal, init_scroll + 70, "隐藏滚动条后鼠标滚轮仍应能平滑横向滚动画卷")
	
	await _unmount_and_free(select_screen)

