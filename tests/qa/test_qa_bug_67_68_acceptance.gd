# 质量验收与极端打压套件：Task #67 & Task #68 专属全景验证 (QA Independent Acceptance & Stress Suite)
# 针对对局重启防崩溃/高频防重入打压，以及多永恒者宝石合成目标选定/高频切换/防重复解咒守卫进行客观极限验证
class_name TestQABug6768Acceptance
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_MAIN := preload("res://scenes/main/Main.tscn")

func _init() -> void:
	super._init("QA-验收打压套件: Task #67 多神明解咒 & Task #68 重启对局防崩溃")

func run_tests() -> void:
	print("=================================================================")
	print("【QA 独立验收套件】Task #67 & Task #68 极限边界与防回归打压")
	print("=================================================================")
	await test_task_68_restart_stress_and_anti_reentry()
	await test_task_68_main_lifecycle_rapid_restart()
	await test_task_67_single_eternal_craft_auto_selection()
	await test_task_67_triple_eternal_rapid_toggle_and_purify()
	await test_task_67_purified_eternal_guard_logic()
	await test_task_67_68_combined_craft_then_restart()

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

# ==============================================================================
# 场景 1: Task #68 - BoardView 重启高频连击与防重入机制极限打压
# ==============================================================================
func test_task_68_restart_stress_and_anti_reentry() -> void:
	print("  >>> [QA-68-1] BoardView 高频点击重启/重置防重入打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)

	var board_view: BoardView = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	await _mount_scene(board_view)

	var restart_count := {"count": 0}
	board_view.restart_game_requested.connect(func(): restart_count["count"] += 1)

	# 1. 模拟极端手速或高频误触：瞬间连续调用 10 次 _on_reset_pressed
	for i in range(10):
		board_view._on_reset_pressed()

	assert_equal(restart_count["count"], 1, "多次极速点击重置按钮时，防重入标志必须生效，只发射一次重启信号")
	assert_true(board_view._is_restarting, "_is_restarting 状态必须被置为 true 锁定重入")

	# 2. 处于重入锁定期间，模拟再次触发 _on_pause_restarted，断言坚决被拦截
	board_view._on_pause_restarted()
	assert_equal(restart_count["count"], 1, "在已处于重启流程中时，暂停菜单重启请求必须被静默拦截，避免双重销毁")

	await _unmount_and_free(board_view)

# ==============================================================================
# 场景 2: Task #68 - Main 总控层高频重建对局生命周期打压 (5次连续重启)
# ==============================================================================
func test_task_68_main_lifecycle_rapid_restart() -> void:
	print("  >>> [QA-68-2] Main 总控层连续 5 次对局重建生命周期平稳打压")
	var main_scene: Main = PREFAB_MAIN.instantiate()
	await _mount_scene(main_scene)
	var tree := Engine.get_main_loop() as SceneTree

	main_scene.start_gameplay("stage_a", 100)
	if tree:
		await tree.process_frame
		await tree.process_frame

	var last_board = main_scene.board_view
	assert_not_null(last_board, "初始对局必须成功挂载 BoardView")

	# 连续触发 5 次完整重启流程，验证内存、信号无悬挂与内存泄漏
	for cycle in range(5):
		var prev_board = main_scene.board_view
		prev_board.restart_game_requested.emit()
		if tree:
			await tree.process_frame
			await tree.process_frame

		assert_not_null(main_scene.board_view, "第 %d 次重启后必须生成新的 BoardView" % (cycle + 1))
		assert_not_equal(main_scene.board_view, prev_board, "第 %d 次重启后旧 BoardView 必须已被替换" % (cycle + 1))
		assert_not_null(main_scene.engine, "第 %d 次重启后必须生成全新的 GameEngine" % (cycle + 1))
		assert_equal(main_scene.engine.get_state().turn_count, 1, "第 %d 次重启后回合数必须重置为 1" % (cycle + 1))

	await _unmount_and_free(main_scene)

# ==============================================================================
# 场景 3: Task #67 - 单神明 (1位永恒者) 在场时合成解咒顺畅度验收
# ==============================================================================
func test_task_67_single_eternal_craft_auto_selection() -> void:
	print("  >>> [QA-67-1] 单神明入驻神座时自动选定与合成解咒顺畅度验收")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 777)

	var st := engine.get_state()
	var et_keys: Array = st.eternals.keys()
	var et_id: StringName = et_keys[0]
	var et: EternalState = st.get_eternal(et_id)
	et.status = EternalState.Status.REVIVED

	st.revival_shrine.clear()
	st.revival_shrine.append(et_id)

	var cur_player := st.get_current_player()
	assert_true(cur_player.hand.size() >= 2, "手牌素材张数必须充足")

	var board_view: BoardView = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	await _mount_scene(board_view)

	var sm: InputStateMachine = board_view.state_machine

	# 开启制宝模式 (基础配方: 2张素材)
	sm.start_craft_mode(RuleEngine.RECIPE_BASIC_2)
	assert_equal(sm.current_state, InputStateMachine.State.CRAFT_MODE, "状态机必须切换到 CRAFT_MODE")
	assert_equal(sm.selected_craft_shrine_slot, 0, "单神明在场时必须自动选定唯一神座槽位 0")
	assert_equal(sm.selected_craft_eternal_id, et_id, "自动选定的永恒者 ID 必须匹配当前神明")

	# 选中手牌并提交
	sm.on_hand_card_clicked(cur_player.hand[0])
	sm.on_hand_card_clicked(cur_player.hand[1])
	sm.confirm_action()

	assert_equal(et.status, EternalState.Status.PURIFIED, "单神明制宝供奉后必须成功净化解咒")
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "合成完毕后状态机必须平稳回归 IDLE")

	await _unmount_and_free(board_view)

# ==============================================================================
# 场景 4: Task #67 - 三神明 (3位永恒者) 在场极限高频切换选人与精准解咒打压
# ==============================================================================
func test_task_67_triple_eternal_rapid_toggle_and_purify() -> void:
	print("  >>> [QA-67-2] 三神明入驻神座极限高频来回切换选人与精准解咒打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 888)

	var st := engine.get_state()
	var et_keys: Array = st.eternals.keys()
	assert_true(et_keys.size() >= 3, "工程必须至少具备 3 位永恒者")

	var et0_id: StringName = et_keys[0]
	var et1_id: StringName = et_keys[1]
	var et2_id: StringName = et_keys[2]

	var et0: EternalState = st.get_eternal(et0_id)
	var et1: EternalState = st.get_eternal(et1_id)
	var et2: EternalState = st.get_eternal(et2_id)
	et0.status = EternalState.Status.REVIVED
	et1.status = EternalState.Status.REVIVED
	et2.status = EternalState.Status.REVIVED

	st.revival_shrine.clear()
	st.revival_shrine.append(et0_id)
	st.revival_shrine.append(et1_id)
	st.revival_shrine.append(et2_id)

	var cur_player := st.get_current_player()
	var board_view: BoardView = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	await _mount_scene(board_view)

	var sm: InputStateMachine = board_view.state_machine
	var revival_area: RevivalAreaView = board_view.revival_area

	sm.start_craft_mode(RuleEngine.RECIPE_BASIC_2)
	assert_equal(sm.selected_craft_shrine_slot, -1, "三神明并存时初始目标槽位必须为待选 (-1)")

	# 模拟玩家高频在神座 0, 1, 2 之间来回切换点击: 0 -> 2 -> 1 -> 0 -> 2
	var click_sequence := [0, 2, 1, 0, 2]
	for target_slot in click_sequence:
		var target_id = st.revival_shrine[target_slot]
		# 触发槽位点击
		revival_area.shrine_slot_selected.emit(target_slot, target_id)
		assert_equal(sm.selected_craft_shrine_slot, target_slot, "点击神座 %d 后状态机必须同步选定槽位 %d" % [target_slot, target_slot])
		assert_equal(sm.selected_craft_eternal_id, target_id, "选定的永恒者 ID 必须为 %s" % target_id)

	# 选中手牌进行制作
	sm.on_hand_card_clicked(cur_player.hand[0])
	sm.on_hand_card_clicked(cur_player.hand[1])
	sm.confirm_action()

	# 检验解咒结果：只有最终选定的槽位 2 (et2) 获得净化，槽位 0 和 1 坚决保持 REVIVED
	assert_equal(et2.status, EternalState.Status.PURIFIED, "最终选定的永恒者 2 必须成功净化")
	assert_equal(et0.status, EternalState.Status.REVIVED, "未选定的永恒者 0 绝不能被误解咒")
	assert_equal(et1.status, EternalState.Status.REVIVED, "未选定的永恒者 1 绝不能被误解咒")
	assert_equal(sm.current_state, InputStateMachine.State.IDLE, "合成成功后状态机重置为 IDLE")

	await _unmount_and_free(board_view)

# ==============================================================================
# 场景 5: Task #67 - 已解咒永恒者不可重复供奉宝石的守卫逻辑打压
# ==============================================================================
func test_task_67_purified_eternal_guard_logic() -> void:
	print("  >>> [QA-67-3] 已解咒永恒者不可重复供奉宝石守卫逻辑打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 999)

	var st := engine.get_state()
	var et_keys: Array = st.eternals.keys()
	var et0_id: StringName = et_keys[0]
	var et1_id: StringName = et_keys[1]

	var et0: EternalState = st.get_eternal(et0_id)
	var et1: EternalState = st.get_eternal(et1_id)

	# 构造：神明 0 已经净化，神明 1 依然在诅咒中
	et0.status = EternalState.Status.PURIFIED
	et1.status = EternalState.Status.REVIVED

	st.revival_shrine.clear()
	st.revival_shrine.append(et0_id)
	st.revival_shrine.append(et1_id)

	var board_view: BoardView = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	await _mount_scene(board_view)

	var sm: InputStateMachine = board_view.state_machine
	var revival_area: RevivalAreaView = board_view.revival_area

	sm.start_craft_mode(RuleEngine.RECIPE_BASIC_2)

	var last_feedback := {"msg": "", "warn": false}
	var on_feedback := func(msg: String, warn: bool):
		last_feedback["msg"] = msg
		last_feedback["warn"] = warn
	if board_view.input_router != null:
		board_view.input_router.feedback_requested.connect(on_feedback)
	if sm != null:
		sm.feedback_updated.connect(on_feedback)

	# 模拟玩家点击已经 PURIFIED 的神明 0 的神座
	revival_area.shrine_slot_selected.emit(0, et0_id)

	# 断言：必须被 BoardView._on_shrine_slot_selected 拦截！
	assert_not_equal(sm.selected_craft_shrine_slot, 0, "已解咒神座坚决不得被选为目标神座！")
	assert_true(last_feedback["msg"].contains("此前已被净化解咒"), "必须弹出已被净化不可重复选择的警告提示")
	assert_true(last_feedback["warn"], "反馈提示必须标记为警告 (is_warning = true)")

	# 模拟玩家转而点击仍受诅咒的神明 1 的神座
	revival_area.shrine_slot_selected.emit(1, et1_id)
	assert_equal(sm.selected_craft_shrine_slot, 1, "转而点击受诅咒神明时必须能成功选定")
	assert_equal(sm.selected_craft_eternal_id, et1_id, "选定 ID 必须匹配神明 1")

	await _unmount_and_free(board_view)

# ==============================================================================
# 场景 6: 复合边界打压 - 在宝石合成选择中途点击重新开始对局
# ==============================================================================
func test_task_67_68_combined_craft_then_restart() -> void:
	print("  >>> [QA-67-68] 复合边界打压: 在宝石合成状态中途触发对局重新开始")
	var main_scene: Main = PREFAB_MAIN.instantiate()
	await _mount_scene(main_scene)
	var tree := Engine.get_main_loop() as SceneTree

	main_scene.start_gameplay("stage_a", 555)
	if tree:
		await tree.process_frame
		await tree.process_frame

	var board := main_scene.board_view
	assert_not_null(board, "BoardView 必须就绪")

	# 制造制宝状态并选择素材
	board.state_machine.start_craft_mode(RuleEngine.RECIPE_BASIC_2)
	assert_equal(board.state_machine.current_state, InputStateMachine.State.CRAFT_MODE, "当前处于 CRAFT_MODE")

	# 在合成模式下直接触发重置按钮
	board._on_reset_pressed()
	if tree:
		await tree.process_frame
		await tree.process_frame

	# 验证平滑过渡到新牌局，无任何孤立节点或报错卡死
	assert_not_null(main_scene.board_view, "新牌局 BoardView 必须平稳生成")
	assert_equal(main_scene.board_view.state_machine.current_state, InputStateMachine.State.IDLE, "新牌局状态机初始必须为 IDLE")
	assert_equal(main_scene.engine.get_state().turn_count, 1, "回合数平稳重置为 1")

	await _unmount_and_free(main_scene)
