# 质量验收与极端打压套件：Task #74 专属全景验证 (QA Independent Acceptance & Stress Suite)
# 针对能力卡严禁打入场地三行普通卡槽、关卡板块收集通道 (StageAbilitySlot) 交互/高频切换/拖拽防御、
# 黄金星 6 (远古传承共鸣星) 达成全生命周期与超额打入边界防御进行客观独立质量验收
class_name TestQABug74AbilityCardAcceptance
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const STAGE_ABILITY_SLOT_SCRIPT := preload("res://scenes/components/StageAbilitySlot.gd")

func _init() -> void:
	super._init("QA-验收打压套件: Task #74 能力卡使用方式与关卡板块收集全景打压")

func run_tests() -> void:
	print("=================================================================")
	print("【QA 独立验收套件】Task #74 能力卡规则拦截、关卡插槽交互与星 6 全景打压")
	print("=================================================================")
	test_qa_74_1_all_field_slots_and_terrain_rejection()
	await test_qa_74_2_stage_ability_slot_high_frequency_switching()
	await test_qa_74_3_stage_ability_slot_drag_and_drop_defense()
	await test_qa_74_4_click_mode_direct_play_to_stage_zone()
	test_qa_74_5_stage_a_star_6_lifecycle_and_overflow_defense()
	test_qa_74_6_ability_card_river_play_compatibility()
	test_qa_74_7_non_ability_cards_stage_zone_defense()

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

func _create_ability_card(st: GameState, seat_id: int, card_id: StringName, ability_id: StringName, group: StringName = &"A") -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = card_id
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = ability_id
	def.eternal_group = group
	def.rarity = CardDefinition.Rarity.SPECIAL
	def.primary_color = CardDefinition.CardColor.NONE
	def.number_value = 0
	def.description = "专属能力测试卡"

	var card := st.create_card_instance(def, seat_id)
	CardZones.move_card(st, card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return card

func _create_number_card(st: GameState, seat_id: int, color: CardDefinition.CardColor, number: int) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("TEST_NUM_%d_%d" % [color, number])
	def.card_type = CardDefinition.CardType.NUMBER
	def.primary_color = color
	def.number_value = number
	def.rarity = CardDefinition.Rarity.COMMON

	var card := st.create_card_instance(def, seat_id)
	CardZones.move_card(st, card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return card

# ==============================================================================
# 场景 1: 场地全部三行、全卡槽位置、不同前置数字状态下能力卡强制拦截打压
# ==============================================================================
func test_qa_74_1_all_field_slots_and_terrain_rejection() -> void:
	print("  >>> [QA-74-1] 场地 3 行全部卡槽全排列能力卡拦截打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()

	# 涵盖全部 4 位 A 组永恒者专属能力卡
	var ability_configs := [
		{"id": &"ET_ABILITY_KING", "ability": &"ABILITY_KING"},
		{"id": &"ET_ABILITY_MERMAID", "ability": &"ABILITY_MERMAID"},
		{"id": &"ET_ABILITY_PHOENIX", "ability": &"ABILITY_PHOENIX"},
		{"id": &"ET_ABILITY_FAIRY", "ability": &"ABILITY_FAIRY"}
	]

	for ab in ability_configs:
		var ability_card := _create_ability_card(st, player.seat_id, ab["id"], ab["ability"], &"A")
		
		# 对中央场地山脉 (0)、洞穴 (1)、营地 (2) 的所有可用卡槽进行全覆盖尝试
		for r in range(FieldState.ROWS_COUNT):
			var capacity := st.field.get_row_capacity(r)
			for s in range(capacity):
				var res := PlacementValidator.validate_placement(st, player.seat_id, ability_card.instance_id, r, s)
				assert_false(res.is_valid, "能力卡 [%s] 绝不允许打入行 %d 槽 %d" % [ab["id"], r, s])
				assert_equal(res.error_code, &"ERR_INVALID_CARD_TYPE", "错误码必须为 ERR_INVALID_CARD_TYPE")

	# 验证合法行动生成器：合法行动中绝对不可含有目的地为 FIELD 的能力卡指令
	var legals := engine.get_legal_actions()
	for cmd in legals:
		if cmd is PlayCardCommand and cmd.destination == PlayCardCommand.DestinationType.FIELD:
			var card := st.get_card(cmd.card_instance_id)
			if card and card.definition:
				assert_not_equal(card.definition.card_type, CardDefinition.CardType.ABILITY, "合法行动列表中绝对不能包含能力卡打入 FIELD 的指令")

# ==============================================================================
# 场景 2: 手牌多类型卡牌高频交替点击，StageAbilitySlot 高亮状态与场地槽位严格对齐
# ==============================================================================
func test_qa_74_2_stage_ability_slot_high_frequency_switching() -> void:
	print("  >>> [QA-74-2] StageAbilitySlot 槽位高亮高频交替切换与无残留验证")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()

	var board_view: BoardView = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	await _mount_scene(board_view)

	var num_card := _create_number_card(st, player.seat_id, CardDefinition.CardColor.RED, 5)
	var ab_card := _create_ability_card(st, player.seat_id, &"ET_KING_ABILITY", &"ABILITY_KING")
	board_view.refresh_all()

	assert_not_null(board_view.stage_ability_slot, "StageAbilitySlot 必须存在")
	assert_false(board_view.stage_ability_slot.is_legal, "初始未选牌时关卡插槽不得高亮")

	# 快速来回切换 6 次：数字牌 -> 能力牌 -> 数字牌 -> 能力牌 -> 数字牌 -> 取消
	for cycle in range(3):
		board_view.state_machine.cancel_to_idle()
		# 1. 选中普通数字牌
		board_view.state_machine.on_hand_card_clicked(num_card.instance_id)
		assert_false(board_view.stage_ability_slot.is_legal, "选中数字牌时关卡插槽绝不能高亮 (Cycle %d)" % cycle)
		
		board_view.state_machine.cancel_to_idle()
		# 2. 选中能力牌
		board_view.state_machine.on_hand_card_clicked(ab_card.instance_id)
		assert_true(board_view.stage_ability_slot.is_legal, "选中能力牌时关卡插槽必须被激活高亮 (Cycle %d)" % cycle)

	# 取消选择并恢复 IDLE
	board_view.state_machine.cancel_to_idle()
	assert_false(board_view.stage_ability_slot.is_legal, "取消选择后关卡插槽高亮必须熄灭")

	await _unmount_and_free(board_view)

# ==============================================================================
# 场景 3: StageAbilitySlot 原生拖拽数据严格防御与落牌打压
# ==============================================================================
func test_qa_74_3_stage_ability_slot_drag_and_drop_defense() -> void:
	print("  >>> [QA-74-3] StageAbilitySlot 原生拖拽防御与非法数据拒斥打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()

	var board_view: BoardView = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	await _mount_scene(board_view)

	var num_card := _create_number_card(st, player.seat_id, CardDefinition.CardColor.BLUE, 3)
	var ab_card := _create_ability_card(st, player.seat_id, &"ET_MERMAID_ABILITY", &"ABILITY_MERMAID")
	board_view.refresh_all()

	var slot = board_view.stage_ability_slot
	assert_not_null(slot, "StageAbilitySlot 必须存在")

	# 1. 非法数据格式打压
	assert_false(slot._can_drop_data(Vector2.ZERO, null), "null 数据坚决拒斥")
	assert_false(slot._can_drop_data(Vector2.ZERO, 12345), "纯数值数据坚决拒斥")
	assert_false(slot._can_drop_data(Vector2.ZERO, {"type": "wrong_type"}), "非 card 类型字典坚决拒斥")

	# 2. 未激活高亮时能力卡拖放防御
	assert_false(slot.is_legal, "未选牌时插槽不应合法")
	assert_false(slot._can_drop_data(Vector2.ZERO, {"type": "card", "card_id": ab_card.instance_id}), "未高亮激活时能力卡也不可落入")

	# 3. 选中普通数字牌时，数字牌尝试拖入关卡板块插槽必须被拒斥
	board_view.state_machine.on_hand_card_clicked(num_card.instance_id)
	assert_false(slot.is_legal, "选中数字牌时插槽不应合法")
	assert_false(slot._can_drop_data(Vector2.ZERO, {"type": "card", "card_id": num_card.instance_id}), "普通数字卡坚决拒斥落入关卡插槽")

	# 4. 选中能力牌后，普通场地卡槽坚决拒斥能力卡落入
	board_view.state_machine.on_hand_card_clicked(ab_card.instance_id)
	assert_true(slot.is_legal, "选中能力卡后关卡插槽必须合法")
	if not board_view.field_slot_nodes.is_empty():
		for f_slot in board_view.field_slot_nodes[0]:
			assert_false(f_slot._can_drop_data(Vector2.ZERO, {"type": "card", "card_id": ab_card.instance_id}), "场地卡槽坚决不接收能力牌拖入")

	# 5. 关卡插槽成功接收能力牌拖拽
	assert_true(slot._can_drop_data(Vector2.ZERO, {"type": "card", "card_id": ab_card.instance_id}), "关卡插槽必须允许能力牌拖入")
	slot._drop_data(Vector2.ZERO, {"type": "card", "card_id": ab_card.instance_id})

	# 验证打入结果与状态机恢复
	assert_equal(st.stage_a_abilities_played.size(), 1, "能力卡必须成功计入关卡收集区")
	assert_equal(board_view.state_machine.current_state, InputStateMachine.State.IDLE, "打牌完成后状态机必须恢复 IDLE")
	assert_false(slot.is_legal, "打牌完成后插槽高亮必须熄灭")

	await _unmount_and_free(board_view)

# ==============================================================================
# 场景 4: 点击模式 (Click Mode) 直接点击 StageAbilitySlot 完成出牌打压
# ==============================================================================
func test_qa_74_4_click_mode_direct_play_to_stage_zone() -> void:
	print("  >>> [QA-74-4] 点击模式直接点击 StageAbilitySlot 槽位打入关卡区打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()

	var board_view: BoardView = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	await _mount_scene(board_view)

	var ab_card := _create_ability_card(st, player.seat_id, &"ET_PHOENIX_ABILITY", &"ABILITY_PHOENIX")
	board_view.refresh_all()

	var slot = board_view.stage_ability_slot

	# 1. 未选牌时直接点击插槽，不应有任何破坏性副作用
	var click_event := InputEventMouseButton.new()
	click_event.button_index = MOUSE_BUTTON_LEFT
	click_event.pressed = true
	slot._on_gui_input(click_event)
	assert_equal(st.stage_a_abilities_played.size(), 0, "未选牌点击关卡插槽不应触发收集")

	# 2. 点击选手牌能力卡，槽位亮起
	board_view.state_machine.on_hand_card_clicked(ab_card.instance_id)
	assert_true(slot.is_legal, "选中能力卡后关卡插槽必须亮起")

	# 3. 模拟点击激活的关卡插槽
	slot._on_gui_input(click_event)

	assert_equal(st.stage_a_abilities_played.size(), 1, "点击激活插槽后必须成功打入关卡区")
	assert_equal(board_view.state_machine.current_state, InputStateMachine.State.IDLE, "出牌后恢复 IDLE")

	await _unmount_and_free(board_view)

# ==============================================================================
# 场景 5: 关卡 A 收集 0/3 -> 1/3 -> 2/3 -> 3/3 黄金星 6 激活与超额收集防御打压
# ==============================================================================
func test_qa_74_5_stage_a_star_6_lifecycle_and_overflow_defense() -> void:
	print("  >>> [QA-74-5] 关卡 A 能力卡收集进度、星 6 达成与超额收集边界打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()

	var board_view: BoardView = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)

	# 初始状态
	board_view.refresh_all()
	assert_false(st.resources.stars_achieved[ObjectiveTracker.STAR_INDEX_6], "初始时星 6 未达成")
	assert_true(board_view.ability_slot_label.text.contains("0/3"), "UI 初始进度展示 0/3")

	var card_ids := [&"AB_1", &"AB_2", &"AB_3", &"AB_4_OVERFLOW"]

	# 打入第 1 张
	var p1 := st.get_current_player()
	var card1 := _create_ability_card(st, p1.seat_id, card_ids[0], &"ABILITY_KING")
	var cmd1 := PlayCardCommand.new(p1.seat_id, card1.instance_id, PlayCardCommand.DestinationType.STAGE_ZONE)
	var res1 := engine.execute_command(cmd1)
	assert_true(res1.is_valid, "第 1 张能力卡打入成功")
	board_view.refresh_all()
	assert_equal(st.stage_a_abilities_played.size(), 1, "当前收集数为 1")
	assert_false(st.resources.stars_achieved[ObjectiveTracker.STAR_INDEX_6], "收集 1 张星 6 不达成")
	assert_true(board_view.ability_slot_label.text.contains("1/3"), "UI 展示 1/3")

	# 打入第 2 张 (当前轮到的玩家)
	var p2 := st.get_current_player()
	var card2 := _create_ability_card(st, p2.seat_id, card_ids[1], &"ABILITY_MERMAID")
	var cmd2 := PlayCardCommand.new(p2.seat_id, card2.instance_id, PlayCardCommand.DestinationType.STAGE_ZONE)
	var res2 := engine.execute_command(cmd2)
	assert_true(res2.is_valid, "第 2 张能力卡打入成功")
	board_view.refresh_all()
	assert_equal(st.stage_a_abilities_played.size(), 2, "当前收集数为 2")
	assert_false(st.resources.stars_achieved[ObjectiveTracker.STAR_INDEX_6], "收集 2 张星 6 不达成")
	assert_true(board_view.ability_slot_label.text.contains("2/3"), "UI 展示 2/3")

	# 打入第 3 张 (关键临界点)
	var p3 := st.get_current_player()
	var card3 := _create_ability_card(st, p3.seat_id, card_ids[2], &"ABILITY_PHOENIX")
	var cmd3 := PlayCardCommand.new(p3.seat_id, card3.instance_id, PlayCardCommand.DestinationType.STAGE_ZONE)
	var res3 := engine.execute_command(cmd3)
	assert_true(res3.is_valid, "第 3 张能力卡打入成功")
	board_view.refresh_all()
	assert_equal(st.stage_a_abilities_played.size(), 3, "当前收集数为 3")
	assert_true(st.resources.stars_achieved[ObjectiveTracker.STAR_INDEX_6], "第 3 张放入瞬间黄金星 6 必须成功颁发！")
	assert_true(board_view.ability_slot_label.text.contains("已获星 6"), "UI 文本展示已获星 6 金色提示")

	# 极限边界测试：打入第 4 张（超额打入）
	var p4 := st.get_current_player()
	var card4 := _create_ability_card(st, p4.seat_id, card_ids[3], &"ABILITY_FAIRY")
	var cmd4 := PlayCardCommand.new(p4.seat_id, card4.instance_id, PlayCardCommand.DestinationType.STAGE_ZONE)
	var res4 := engine.execute_command(cmd4)
	# 引擎仍应稳健处理，星 6 始终稳固达成，UI 刷新无崩溃
	board_view.refresh_all()
	assert_true(st.resources.stars_achieved[ObjectiveTracker.STAR_INDEX_6], "超额打入后黄金星 6 稳固保持达成")

	board_view.free()

# ==============================================================================
# 场景 6: 官方母本消极打入河流 (Play to River) 兼容性验证
# ==============================================================================
func test_qa_74_6_ability_card_river_play_compatibility() -> void:
	print("  >>> [QA-74-6] 能力卡消极打入河流 (River) 官方规则兼容性验证")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()

	var ab_card := _create_ability_card(st, player.seat_id, &"ET_RIVER_ABILITY", &"ABILITY_KING")
	var initial_river_size := st.river_cards.size()

	# 验证合法行动中包含河流出牌
	var legals := engine.get_legal_actions()
	var river_cmd_found: bool = false
	for cmd in legals:
		if cmd is PlayCardCommand and cmd.card_instance_id == ab_card.instance_id:
			if cmd.destination == PlayCardCommand.DestinationType.RIVER:
				river_cmd_found = true
				break
	assert_true(river_cmd_found, "能力卡必须允许作为占位符打入河流")

	# 执行打入河流
	var river_cmd := PlayCardCommand.new(player.seat_id, ab_card.instance_id, PlayCardCommand.DestinationType.RIVER)
	var res := engine.execute_command(river_cmd)
	assert_true(res.is_valid, "能力卡消极打入河流必须执行成功")
	assert_equal(st.river_cards.size(), initial_river_size + 1, "河流卡牌总数增加 1")
	assert_equal(st.stage_a_abilities_played.size(), 0, "打入河流的能力卡不得计入关卡板块收集数")

# ==============================================================================
# 场景 7: 普通数字卡尝试打入关卡板块区 (STAGE_ZONE) 严格拦截防御
# ==============================================================================
func test_qa_74_7_non_ability_cards_stage_zone_defense() -> void:
	print("  >>> [QA-74-7] 普通数字牌严禁打入关卡板块区防御验证")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()

	var num_card := _create_number_card(st, player.seat_id, CardDefinition.CardColor.YELLOW, 7)

	# 尝试将数字牌打入 STAGE_ZONE
	var cmd := PlayCardCommand.new(player.seat_id, num_card.instance_id, PlayCardCommand.DestinationType.STAGE_ZONE)
	var legals := engine.get_legal_actions()
	var found_num_in_stage_legals := false
	for l_cmd in legals:
		if l_cmd is PlayCardCommand and l_cmd.card_instance_id == num_card.instance_id:
			if l_cmd.destination == PlayCardCommand.DestinationType.STAGE_ZONE:
				found_num_in_stage_legals = true

	assert_false(found_num_in_stage_legals, "合法行动中严禁允许普通数字牌打入关卡板块 STAGE_ZONE")
