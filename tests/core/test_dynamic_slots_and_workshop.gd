# 场地动态卡槽 (4->5->6格) 与宝石工坊 8 配方单次消耗专项测试套件
extends "res://tests/framework/test_case.gd"

func _init() -> void:
	super("Stage A 场地动态卡槽(4->5->6格)与2x4宝石工坊单次消耗专项测试")

func run_tests() -> void:
	test_field_slots_dynamic_progression_4_to_5_to_6()
	test_cave_and_camp_dynamic_slots_progression()
	test_workshop_precondition_unpurified_eternal()
	test_craft_jewel_mandatory_player_selection_and_no_inventory()
	test_workshop_8_recipes_single_use_enforcement()
	test_workshop_recipes_2_to_7_coverage()
	test_workshop_recipe_8_star_4_combo_reward()
	test_player_modes_deck_and_workshop_setup()
	await test_board_view_dynamic_slots_and_workshop_ui()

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

# 辅助方法：创建隔离测试环境
func _create_test_env() -> GameEngine:
	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 42)
	return engine

# 辅助生成单张测试卡牌并原子化置入指定席位手牌
func _create_card(state: GameState, seat_id: int, num: int, col: CardDefinition.CardColor) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("TEST_DYNAMIC_%d_%d_%d" % [seat_id, num, int(col)])
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	def.card_type = CardDefinition.CardType.NUMBER
	var inst := state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

# 测试 1: 场地 3 行卡槽由 4 ➔ 5 ➔ 6 格动态变长及复苏触发判定
func test_field_slots_dynamic_progression_4_to_5_to_6() -> void:
	print("  >>> 子测试: 场地阶梯难度卡槽动态变长 (4 -> 5 -> 6 格)")
	var engine := _create_test_env()
	var state := engine.get_state()
	var field := state.field

	# 初始状态 (第 1 回): 3 行容量均为 4 格
	for r in range(3):
		assert_equal(field.get_row_capacity(r), 4, "初始第 1 回，第 %d 行可用卡槽容量必须为 4 格" % r)
		assert_equal(field.get_first_empty_slot(r), 0, "初始第 1 回，第 %d 行首个可用槽位必须为 Slot 0" % r)
		assert_true(field.is_row_trigger_slot(r, 3), "第 1 回触发复苏的槽位必须为 Slot 3 (第4格)")
		assert_false(field.is_row_trigger_slot(r, 2), "Slot 2 不应是第 1 回复苏触发槽")

	# 模拟上层山脉行放置第 1 回卡牌 (Slot 0 ~ 3)
	# 构造 4 张升序不同色卡牌: 1红 < 2蓝 < 3绿 < 4黄
	var colors_lap1 := [CardDefinition.CardColor.RED, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.GREEN, CardDefinition.CardColor.YELLOW]
	for s in range(4):
		var active_seat: int = state.current_seat_id
		var inst := _create_card(state, active_seat, s + 1, colors_lap1[s])
		var cmd := PlayCardCommand.new(active_seat, inst.instance_id, PlayCardCommand.DestinationType.FIELD, 0, s, (&"ET_PHOENIX" if s == 3 else &""))
		var res := engine.execute_command(cmd)
		assert_true(res.is_valid, "放置卡牌到山脉行 Slot %d 必须成功: %s" % [s, res.error_message])

	# 此时第 1 回填满并清空，永恒者入驻神殿，圈数变为 1
	assert_equal(field.get_row_laps(0), 1, "山脉行第 1 回结算后，圈数必须递增为 1")
	assert_equal(field.get_row_capacity(0), 5, "复苏 1 位永恒者后，山脉行可用卡槽容量必须动态扩展为 5 格！")
	assert_equal(field.get_first_empty_slot(0), 0, "清行后山脉行首个可用槽位重置为 Slot 0")
	assert_true(field.is_row_trigger_slot(0, 4), "第 2 回触发复苏的槽位必须扩展为 Slot 4 (第5格)")
	assert_false(field.is_row_trigger_slot(0, 3), "Slot 3 已不再是第 2 回复苏触发槽")

	# 模拟第 2 回放置 (Slot 0 ~ 4 共 5 张牌): 2 < 3 < 5 < 7 < 9 (避开已复苏凤凰禁止数字 1 诅咒，红蓝绿黄紫交替)
	var nums_lap2 := [2, 3, 5, 7, 9]
	var colors_lap2 := [CardDefinition.CardColor.RED, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.GREEN, CardDefinition.CardColor.YELLOW, CardDefinition.CardColor.PURPLE]
	for s in range(5):
		var active_seat: int = state.current_seat_id
		var inst := _create_card(state, active_seat, nums_lap2[s], colors_lap2[s])
		var cmd := PlayCardCommand.new(active_seat, inst.instance_id, PlayCardCommand.DestinationType.FIELD, 0, s, (&"ET_MERMAID" if s == 4 else &""))
		var res := engine.execute_command(cmd)
		assert_true(res.is_valid, "第 2 回放置卡牌到山脉行 Slot %d 必须成功: %s" % [s, res.error_message])

	# 此时第 2 回填满并清空，永恒者再次入驻，圈数变为 2
	assert_equal(field.get_row_laps(0), 2, "山脉行第 2 回结算后，圈数必须递增为 2")
	assert_equal(field.get_row_capacity(0), 6, "复苏 2 位永恒者后，山脉行可用卡槽容量必须动态扩展为 6 格！")
	assert_true(field.is_row_trigger_slot(0, 5), "第 3 回触发复苏的槽位必须扩展为 Slot 5 (第6格)")

	# 净化已复苏永恒者诅咒以确保第 3 回升序测试聚焦于卡槽扩展
	for et_id in [&"ET_PHOENIX", &"ET_MERMAID"]:
		var et := state.get_eternal(et_id)
		if et:
			et.status = EternalState.Status.PURIFIED

	# 模拟第 3 回放置 (Slot 0 ~ 5 共 6 张牌): 1 < 2 < 3 < 5 < 7 < 9，复苏第 3 位永恒者 ET_KING
	var nums_lap3 := [1, 2, 3, 5, 7, 9]
	var colors_lap3 := [
		CardDefinition.CardColor.RED, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.GREEN,
		CardDefinition.CardColor.YELLOW, CardDefinition.CardColor.PURPLE, CardDefinition.CardColor.RED
	]
	for s in range(6):
		var active_seat: int = state.current_seat_id
		var inst := _create_card(state, active_seat, nums_lap3[s], colors_lap3[s])
		var cmd := PlayCardCommand.new(active_seat, inst.instance_id, PlayCardCommand.DestinationType.FIELD, 0, s, (&"ET_KING" if s == 5 else &""))
		var res := engine.execute_command(cmd)
		assert_true(res.is_valid, "第 3 回放置卡牌到山脉行 Slot %d 必须成功: %s" % [s, res.error_message])

	# 此时第 3 回填满并清空，第 3 位永恒者入驻，圈数变为 3，可用卡槽必须扩展至 7 格
	assert_equal(field.get_row_laps(0), 3, "山脉行第 3 回结算后，圈数必须递增为 3")
	assert_equal(field.get_row_capacity(0), 7, "复苏 3 位永恒者后，山脉行可用卡槽容量必须动态扩展为 7 格！")
	assert_true(field.is_row_trigger_slot(0, 6), "第 4 回触发封门的槽位必须扩展为 Slot 6 (第7格)")

# 测试 2: 宝石工坊 8 大独立配方单次消耗铁律
func test_workshop_8_recipes_single_use_enforcement() -> void:
	print("  >>> 子测试: 宝石工坊 8 大独立单次消耗配方")
	var engine := _create_test_env()
	var state := engine.get_state()

	# 模拟 1 位永恒者入驻神殿并处于 REVIVED 状态 (前置约束 C-02)
	var et := state.get_eternal(&"ET_PHOENIX")
	if et:
		et.status = EternalState.Status.REVIVED
		state.revival_shrine.append(&"ET_PHOENIX")
	assert_true(state.has_unpurified_eternal(), "必须有复苏神明待解咒")

	# 验证初始所有配方均为可用且单次未消耗态
	var recipes_info := state.get_workshop_recipes_info()
	assert_equal(recipes_info.size(), 8, "宝石工坊必须提供完整 8 大独立配方")
	for r_info in recipes_info:
		assert_false(r_info.is_used, "初始时配方 %s 必须为未消耗态" % r_info.id)
		assert_true(r_info.has_jewel, "初始时配方 %s 必须保有宝石代币" % r_info.id)

	# 构造测试素材卡牌
	var active_seat: int = state.current_seat_id
	var c1 := _create_card(state, active_seat, 2, CardDefinition.CardColor.RED)
	var c2 := _create_card(state, active_seat, 3, CardDefinition.CardColor.BLUE)

	var cmd1 := CraftJewelCommand.new(active_seat, RuleEngine.RECIPE_1, [c1.instance_id, c2.instance_id], 0)
	var res1 := engine.execute_command(cmd1)
	assert_true(res1.is_valid, "配方 1 首次合成必须成功: %s" % res1.error_message)
	assert_true(state.is_recipe_used(RuleEngine.RECIPE_1), "配方 1 成功后必须标记为已消耗")

	# 再次尝试执行配方 1，必须坚决拦截
	active_seat = state.current_seat_id
	var c3 := _create_card(state, active_seat, 4, CardDefinition.CardColor.RED)
	var c4 := _create_card(state, active_seat, 5, CardDefinition.CardColor.BLUE)

	var cmd1_repeat := CraftJewelCommand.new(active_seat, RuleEngine.RECIPE_1, [c3.instance_id, c4.instance_id], 0)
	var res1_repeat := engine.execute_command(cmd1_repeat)
	assert_false(res1_repeat.is_valid, "配方 1 重复合成必须被拦截")
	assert_equal(res1_repeat.error_code, &"ERR_RECIPE_ALREADY_USED", "错误码必须为 ERR_RECIPE_ALREADY_USED")

# 测试 3: 配方 8 (1・5・9 奇迹合成) 产出 1 宝石并同时激活黄金星 4
func test_workshop_recipe_8_star_4_combo_reward() -> void:
	print("  >>> 子测试: 配方 8 (1・5・9 奇迹合成) 奖星 4 复合结算")
	var engine := _create_test_env()
	var state := engine.get_state()

	var et := state.get_eternal(&"ET_PHOENIX")
	if et:
		et.status = EternalState.Status.REVIVED
		state.revival_shrine.append(&"ET_PHOENIX")

	assert_false(state.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_4), "初始时黄金星 4 必须未获得")

	# 构造 1, 5, 9 三张素材手牌
	var active_seat: int = state.current_seat_id
	var card_1 := _create_card(state, active_seat, 1, CardDefinition.CardColor.RED)
	var card_5 := _create_card(state, active_seat, 5, CardDefinition.CardColor.GREEN)
	var card_9 := _create_card(state, active_seat, 9, CardDefinition.CardColor.PURPLE)

	var cmd8 := CraftJewelCommand.new(active_seat, RuleEngine.RECIPE_8, [card_1.instance_id, card_5.instance_id, card_9.instance_id], 0)
	var res8 := engine.execute_command(cmd8)
	assert_true(res8.is_valid, "配方 8 (1・5・9) 合成必须成功: %s" % res8.error_message)
	assert_true(state.is_recipe_used(RuleEngine.RECIPE_8), "配方 8 执行后必须置为已消耗")
	assert_true(state.resources.is_star_achieved(ObjectiveTracker.STAR_INDEX_4), "配方 8 执行后必须成功颁发黄金星 4！")

# 测试 4: BoardView 中 16:9 动态卡槽与 2x4 宝石工坊 UI 呈现联动
func test_board_view_dynamic_slots_and_workshop_ui() -> void:
	print("  >>> 子测试: BoardView 动态卡槽扩展与 2x4 宝石工坊 UI 联动")
	var engine := _create_test_env()
	var board_scene = load("res://scenes/board/BoardView.tscn")
	assert_true(board_scene != null, "BoardView.tscn 必须能够成功加载")

	var board: BoardView = board_scene.instantiate()
	await _mount_scene(board)
	board.setup(engine)

	# 1. 验证 2x4 宝石工坊 8 个配方按钮均已正确注册绑定
	assert_equal(board.recipe_buttons.size(), 8, "BoardView 必须维护全部 8 个配方按钮映射")
	assert_true(board.btn_recipe_basic != null, "配方 1 基础按钮必须有效")
	assert_true(board.btn_recipe_color != null, "配方 4 三色按钮必须有效")
	assert_true(board.btn_recipe_159 != null, "配方 8 奇迹按钮必须有效")

	# 2. 初始状态下每行卡槽数量为 4 格
	assert_equal(board.field_slot_nodes[0].size(), 4, "山脉行初始插槽必须为 4 个")

	# 3. 模拟触发第 1 回清行复苏，验证 UI 自动动态扩展出第 5 个卡槽
	engine.get_state().field.row_laps[0] = 1
	engine.get_state().field.expand_row_capacity(0)
	board.refresh_all()
	assert_equal(board.field_slot_nodes[0].size(), 5, "山脉行完成第 1 回后，UI 必须动态扩展至 5 个插槽！")

	# 4. 模拟触发第 2 回清行复苏，验证 UI 自动动态扩展出第 6 个卡槽
	engine.get_state().field.row_laps[0] = 2
	engine.get_state().field.expand_row_capacity(0)
	board.refresh_all()
	assert_equal(board.field_slot_nodes[0].size(), 6, "山脉行完成第 2 回后，UI 必须动态扩展至 6 个插槽！")

	# 5. 模拟触发第 3 回清行复苏，验证 UI 自动动态扩展出第 7 个卡槽
	engine.get_state().field.row_laps[0] = 3
	engine.get_state().field.expand_row_capacity(0)
	board.refresh_all()
	assert_equal(board.field_slot_nodes[0].size(), 7, "山脉行完成第 3 回解锁完第 3 个永恒者后，UI 必须动态扩展至 7 个插槽！")

	_unmount_and_free(board)

# 测试 5: 洞穴行与营同行动态卡槽阶梯演进
func test_cave_and_camp_dynamic_slots_progression() -> void:
	print("  >>> 子测试: 洞穴行与营同行动态卡槽阶梯演进")
	var engine := _create_test_env()
	var state := engine.get_state()
	var field := state.field

	# 1. 洞穴行 (中层 降序): 初始 4 格 -> 填入 9蓝, 8红, 7绿, 6黄 清行
	assert_equal(field.get_row_capacity(1), 4, "洞穴行初始容量必须为 4")
	var cave_nums := [9, 8, 7, 6]
	var cave_colors := [CardDefinition.CardColor.BLUE, CardDefinition.CardColor.RED, CardDefinition.CardColor.GREEN, CardDefinition.CardColor.YELLOW]
	for s in range(4):
		var active_seat: int = state.current_seat_id
		var card := _create_card(state, active_seat, cave_nums[s], cave_colors[s])
		var cmd := PlayCardCommand.new(active_seat, card.instance_id, PlayCardCommand.DestinationType.FIELD, 1, s, (&"ET_GHOST" if s == 3 else &""))
		var res := engine.execute_command(cmd)
		assert_true(res.is_valid, "洞穴行放入 Slot %d 必须成功: %s" % [s, res.error_message])

	# 结算后洞穴行圈数递增为 1，容量扩展为 5 格
	assert_equal(field.get_row_laps(1), 1, "洞穴行清行后圈数必须为 1")
	assert_equal(field.get_row_capacity(1), 5, "洞穴行第 1 回后卡槽必须动态扩展为 5 格！")
	assert_true(field.is_row_trigger_slot(1, 4), "第 2 回复苏触发槽必须为 Slot 4 (第5格)")

	# 2. 营同行 (下层 自由): 初始 4 格 -> 填入 4 张合法卡牌 (避开已复苏幽灵禁止数字 5 诅咒)
	assert_equal(field.get_row_capacity(2), 4, "营同行初始容量必须为 4")
	var camp_nums := [2, 3, 4, 6]
	var camp_colors := [CardDefinition.CardColor.RED, CardDefinition.CardColor.GREEN, CardDefinition.CardColor.YELLOW, CardDefinition.CardColor.PURPLE]
	for s in range(4):
		var active_seat: int = state.current_seat_id
		var card := _create_card(state, active_seat, camp_nums[s], camp_colors[s])
		var cmd := PlayCardCommand.new(active_seat, card.instance_id, PlayCardCommand.DestinationType.FIELD, 2, s, (&"ET_MEDUSA" if s == 3 else &""))
		var res := engine.execute_command(cmd)
		assert_true(res.is_valid, "营同行放入 Slot %d 必须成功: %s" % [s, res.error_message])

	assert_equal(field.get_row_laps(2), 1, "营同行清行后圈数必须为 1")
	assert_equal(field.get_row_capacity(2), 5, "营同行第 1 回后卡槽必须动态扩展为 5 格！")

	# 3. 封门拦截测试
	field.seal_row(0)
	assert_true(field.is_row_sealed(0), "第 0 行封门状态必须为 true")
	assert_equal(field.get_first_empty_slot(0), -1, "封门行获取首个空槽必须返回 -1")
	var active_seat_seal: int = state.current_seat_id
	var blocked_card := _create_card(state, active_seat_seal, 1, CardDefinition.CardColor.RED)
	var blocked_cmd := PlayCardCommand.new(active_seat_seal, blocked_card.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 0)
	var blocked_res := engine.execute_command(blocked_cmd)
	assert_false(blocked_res.is_valid, "封门行放置卡牌必须被严厉拒绝")
	assert_equal(blocked_res.error_code, &"ERR_ROW_SEALED", "错误码必须为 ERR_ROW_SEALED")

# 测试 6: 宝石工坊前置约束 (无待解咒永恒者时工坊锁定)
func test_workshop_precondition_unpurified_eternal() -> void:
	print("  >>> 子测试: 宝石工坊前置约束 (无待解咒永恒者时严格锁定)")
	var engine := _create_test_env()
	var state := engine.get_state()

	# 初始神殿未复苏任何永恒者
	state.revival_shrine.clear()
	assert_false(state.has_unpurified_eternal(), "初始神殿无永恒者")

	var active_seat: int = state.current_seat_id
	var c1 := _create_card(state, active_seat, 1, CardDefinition.CardColor.RED)
	var c2 := _create_card(state, active_seat, 2, CardDefinition.CardColor.RED)

	var cmd := CraftJewelCommand.new(active_seat, RuleEngine.RECIPE_1, [c1.instance_id, c2.instance_id], 0)
	var res := engine.execute_command(cmd)
	assert_false(res.is_valid, "无待解咒神明时，合成宝石必须被拒绝！")
	assert_equal(res.error_code, &"ERR_NO_UNPURIFIED_ETERNAL", "错误码必须为 ERR_NO_UNPURIFIED_ETERNAL")

	# 若神殿中永恒者已全部处于 PURIFIED 状态，同样拒绝合成
	var et := state.get_eternal(&"ET_PHOENIX")
	if et:
		et.status = EternalState.Status.PURIFIED
		state.revival_shrine.append(&"ET_PHOENIX")
	assert_false(state.has_unpurified_eternal(), "全部已解咒时无待解咒永恒者")

	var res_purified := engine.execute_command(cmd)
	assert_false(res_purified.is_valid, "所有神明均已供奉时，依然严禁合成宝石！")
	assert_equal(res_purified.error_code, &"ERR_NO_UNPURIFIED_ETERNAL", "错误码必须为 ERR_NO_UNPURIFIED_ETERNAL")

# 测试 7: 宝石工坊配方 2~7 覆盖与单次消耗验证
func test_workshop_recipes_2_to_7_coverage() -> void:
	print("  >>> 子测试: 宝石工坊配方 2~7 覆盖与单次消耗铁律")
	var engine := _create_test_env()
	var state := engine.get_state()

	# 辅助函数：重置神殿待解咒永恒者
	var ensure_curse = func():
		var et := state.get_eternal(&"ET_PHOENIX")
		if et:
			et.status = EternalState.Status.REVIVED
			if not state.revival_shrine.has(&"ET_PHOENIX"):
				state.revival_shrine.append(&"ET_PHOENIX")

	# 配方 2: 任意 3 张
	ensure_curse.call()
	var s2: int = state.current_seat_id
	var r2_cards := [
		_create_card(state, s2, 2, CardDefinition.CardColor.RED),
		_create_card(state, s2, 4, CardDefinition.CardColor.BLUE),
		_create_card(state, s2, 6, CardDefinition.CardColor.GREEN)
	]
	var cmd2 := CraftJewelCommand.new(s2, RuleEngine.RECIPE_2, [r2_cards[0].instance_id, r2_cards[1].instance_id, r2_cards[2].instance_id], 0)
	var res2 := engine.execute_command(cmd2)
	assert_true(res2.is_valid, "配方 2 (任意 3 张) 合成应成功: %s" % res2.error_message)
	assert_true(state.is_recipe_used(RuleEngine.RECIPE_2), "配方 2 执行后必须标记为已消耗")

	# 配方 3: 同色 3 张
	ensure_curse.call()
	var s3: int = state.current_seat_id
	var r3_cards := [
		_create_card(state, s3, 2, CardDefinition.CardColor.RED),
		_create_card(state, s3, 5, CardDefinition.CardColor.RED),
		_create_card(state, s3, 8, CardDefinition.CardColor.RED)
	]
	var cmd3 := CraftJewelCommand.new(s3, RuleEngine.RECIPE_3, [r3_cards[0].instance_id, r3_cards[1].instance_id, r3_cards[2].instance_id], 0)
	var res3 := engine.execute_command(cmd3)
	assert_true(res3.is_valid, "配方 3 (同色 3 张) 合成应成功: %s" % res3.error_message)
	assert_true(state.is_recipe_used(RuleEngine.RECIPE_3), "配方 3 执行后必须标记为已消耗")

	# 配方 4: 异色 3 张
	ensure_curse.call()
	var s4: int = state.current_seat_id
	var r4_cards := [
		_create_card(state, s4, 3, CardDefinition.CardColor.RED),
		_create_card(state, s4, 5, CardDefinition.CardColor.BLUE),
		_create_card(state, s4, 7, CardDefinition.CardColor.YELLOW)
	]
	var cmd4 := CraftJewelCommand.new(s4, RuleEngine.RECIPE_4, [r4_cards[0].instance_id, r4_cards[1].instance_id, r4_cards[2].instance_id], 0)
	var res4 := engine.execute_command(cmd4)
	assert_true(res4.is_valid, "配方 4 (异色 3 张) 合成应成功: %s" % res4.error_message)
	assert_true(state.is_recipe_used(RuleEngine.RECIPE_4), "配方 4 执行后必须标记为已消耗")

	# 配方 5: 1 或 9 (1 张)
	ensure_curse.call()
	var s5: int = state.current_seat_id
	var r5_card := _create_card(state, s5, 9, CardDefinition.CardColor.PURPLE)
	var cmd5 := CraftJewelCommand.new(s5, RuleEngine.RECIPE_5, [r5_card.instance_id], 0)
	var res5 := engine.execute_command(cmd5)
	assert_true(res5.is_valid, "配方 5 (数字 9 单张) 合成应成功: %s" % res5.error_message)
	assert_true(state.is_recipe_used(RuleEngine.RECIPE_5), "配方 5 执行后必须标记为已消耗")

	# 配方 6: 同数 2 张
	ensure_curse.call()
	var s6: int = state.current_seat_id
	var r6_cards := [
		_create_card(state, s6, 7, CardDefinition.CardColor.RED),
		_create_card(state, s6, 7, CardDefinition.CardColor.BLUE)
	]
	var cmd6 := CraftJewelCommand.new(s6, RuleEngine.RECIPE_6, [r6_cards[0].instance_id, r6_cards[1].instance_id], 0)
	var res6 := engine.execute_command(cmd6)
	assert_true(res6.is_valid, "配方 6 (同数 2 张) 合成应成功: %s" % res6.error_message)
	assert_true(state.is_recipe_used(RuleEngine.RECIPE_6), "配方 6 执行后必须标记为已消耗")

	# 配方 7: 同数 3 张
	ensure_curse.call()
	var s7: int = state.current_seat_id
	var r7_cards := [
		_create_card(state, s7, 4, CardDefinition.CardColor.RED),
		_create_card(state, s7, 4, CardDefinition.CardColor.BLUE),
		_create_card(state, s7, 4, CardDefinition.CardColor.GREEN)
	]
	var cmd7 := CraftJewelCommand.new(s7, RuleEngine.RECIPE_7, [r7_cards[0].instance_id, r7_cards[1].instance_id, r7_cards[2].instance_id], 0)
	var res7 := engine.execute_command(cmd7)
	assert_true(res7.is_valid, "配方 7 (同数 3 张) 合成应成功: %s" % res7.error_message)
	assert_true(state.is_recipe_used(RuleEngine.RECIPE_7), "配方 7 执行后必须标记为已消耗")

# 测试 8: 2人/3人/4人模式人数设置合规性验证
func test_player_modes_deck_and_workshop_setup() -> void:
	print("  >>> 子测试: 2人/3人/4人模式人数设置合规性")
	# 1. 2 人局
	var cfg2 := StageRunConfig.create_multiplayer(2)
	assert_equal(cfg2.starting_deck_size, 7, "2人局起始牌库深度必须为 7")
	assert_equal(cfg2.total_jewels_in_bank, 8, "2人局必须使用标准 8 宝石板块")
	var eng2 := GameEngine.new()
	var st2 := eng2.initialize_stage_a(cfg2)
	var p0_total_2: int = st2.get_player(0).hand.size() + st2.get_player(0).draw_pile.size()
	assert_equal(p0_total_2, 7, "2人局玩家 0 总卡牌数应为 7 张 (5 主色 + 2 垫底副色)")
	assert_equal(st2.resources.jewel_count, 8, "2人局工坊可用宝石数应为 8 颗")

	# 2. 3 人局
	var cfg3 := StageRunConfig.create_multiplayer(3)
	assert_equal(cfg3.starting_deck_size, 5, "3人局起始牌库深度必须为 5")
	assert_equal(cfg3.total_jewels_in_bank, 6, "3人局必须使用专用 6 宝石板块")
	var eng3 := GameEngine.new()
	var st3 := eng3.initialize_stage_a(cfg3)
	var p0_total_3: int = st3.get_player(0).hand.size() + st3.get_player(0).draw_pile.size()
	assert_equal(p0_total_3, 5, "3人局玩家 0 总卡牌数应为 5 张")
	assert_equal(st3.resources.jewel_count, 6, "3人局工坊可用宝石数应为 6 颗")

	# 3. 4 人局
	var cfg4 := StageRunConfig.create_multiplayer(4)
	assert_equal(cfg4.starting_deck_size, 5, "4人局起始牌库深度必须为 5")
	assert_equal(cfg4.total_jewels_in_bank, 8, "4人局必须使用标准 8 宝石板块")
	var eng4 := GameEngine.new()
	var st4 := eng4.initialize_stage_a(cfg4)
	var p0_total_4: int = st4.get_player(0).hand.size() + st4.get_player(0).draw_pile.size()
	assert_equal(p0_total_4, 5, "4人局玩家 0 总卡牌数应为 5 张")
	assert_equal(st4.resources.jewel_count, 8, "4人局工坊可用宝石数应为 8 颗")

# 测试 9: BUG-010 强制要求玩家自由指定供奉目标，杜绝暗箱自动代选
func test_craft_jewel_mandatory_player_selection_and_no_inventory() -> void:
	print("  >>> 子测试: BUG-010 宝石合成强制玩家自由指定目标神明 (无暗箱代选)")
	var engine := _create_test_env()
	var state := engine.get_state()

	# 神殿仅有 1 位神明 (凤凰)
	var et := state.get_eternal(&"ET_PHOENIX")
	if et:
		et.status = EternalState.Status.REVIVED
		state.revival_shrine.clear()
		state.revival_shrine.append(&"ET_PHOENIX")

	var active_seat: int = state.current_seat_id
	var c1 := _create_card(state, active_seat, 2, CardDefinition.CardColor.RED)
	var c2 := _create_card(state, active_seat, 3, CardDefinition.CardColor.BLUE)

	# 1. 尝试不指定神座目标 (-1) -> 必须被坚决拦截！
	var cmd_unspecified := CraftJewelCommand.new(active_seat, RuleEngine.RECIPE_1, [c1.instance_id, c2.instance_id], -1)
	var res_unspecified := engine.execute_command(cmd_unspecified)
	assert_false(res_unspecified.is_valid, "即使仅有 1 位未解咒神明，未指定供奉目标也必须坚决拦截！")
	assert_equal(res_unspecified.error_code, &"ERR_MANDATORY_SHRINE_TARGET", "错误码必须为 ERR_MANDATORY_SHRINE_TARGET")
	assert_equal(et.status, EternalState.Status.REVIVED, "被拦截后凤凰必须维持 REVIVED 诅咒生效状态")

	# 2. 显式指定神座 0 -> 成功执行解咒
	var cmd_explicit := CraftJewelCommand.new(active_seat, RuleEngine.RECIPE_1, [c1.instance_id, c2.instance_id], 0)
	var res_explicit := engine.execute_command(cmd_explicit)
	assert_true(res_explicit.is_valid, "显式指定神座 0 供奉必须成功: %s" % res_explicit.error_message)
	assert_equal(et.status, EternalState.Status.PURIFIED, "供奉后凤凰状态必须转为 PURIFIED")
	assert_true(state.is_recipe_used(RuleEngine.RECIPE_1), "配方 1 必须记录为已消耗")
