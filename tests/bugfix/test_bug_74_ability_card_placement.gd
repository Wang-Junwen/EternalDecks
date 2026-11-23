# 缺陷防回归测试：Task #74 [Bug] 能力卡 - 使用方式错误 (违规打入中央场地卡槽)
class_name TestBug74AbilityCardPlacement
extends TestCase

func _init() -> void:
	super._init("BUG-74 能力卡使用方式与关卡板块收集防回归测试")

func run_tests() -> void:
	test_ability_card_cannot_be_placed_on_field()
	test_ability_card_legal_actions_and_highlight()
	test_ability_card_play_to_stage_zone_and_star_6()
	await test_board_view_stage_ability_slot_interaction()

# 用例 1: 验证能力卡打入场地任何卡槽必定被 PlacementValidator 拦截拒斥
func test_ability_card_cannot_be_placed_on_field() -> void:
	print("  >>> 子测试 1: 验证能力卡打入普通场地卡槽必定被拦截拒斥")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()
	assert_not_null(player, "当前玩家必须有效")

	# 创建一张国王专属能力卡并加入玩家手牌
	var def := CardDefinition.new()
	def.card_id = &"ET_KING_ABILITY"
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = &"ABILITY_KING"
	def.eternal_group = &"A"
	def.rarity = CardDefinition.Rarity.SPECIAL
	def.primary_color = CardDefinition.CardColor.NONE
	def.number_value = 0

	var ability_card := st.create_card_instance(def, player.seat_id)
	CardZones.move_card(st, ability_card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": player.seat_id})

	# 尝试将能力卡打入中央场地三行的第 0 格
	for r in range(FieldState.ROWS_COUNT):
		var res: ValidationResult = PlacementValidator.validate_placement(
			st,
			player.seat_id,
			ability_card.instance_id,
			r,
			0
		)
		assert_false(res.is_valid, "能力卡绝不能合法打入场地第 %d 行卡槽" % r)
		assert_equal(res.error_code, &"ERR_INVALID_CARD_TYPE", "错误码必须为 ERR_INVALID_CARD_TYPE")

# 用例 2: 验证选中国王能力卡时，合法行动只包含关卡板块与河流，状态机高亮 is_stage_zone
func test_ability_card_legal_actions_and_highlight() -> void:
	print("  >>> 子测试 2: 验证能力卡合法行动生成与状态机关卡板块高亮")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()

	# 创建 A 组国王能力卡
	var def := CardDefinition.new()
	def.card_id = &"ET_KING_ABILITY"
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = &"ABILITY_KING"
	def.eternal_group = &"A"
	def.rarity = CardDefinition.Rarity.SPECIAL
	def.primary_color = CardDefinition.CardColor.NONE
	def.number_value = 0

	var ability_card := st.create_card_instance(def, player.seat_id)
	CardZones.move_card(st, ability_card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": player.seat_id})

	var legals := engine.get_legal_actions()
	var has_field_play: bool = false
	var has_stage_play: bool = false

	for cmd in legals:
		if cmd is PlayCardCommand and cmd.card_instance_id == ability_card.instance_id:
			if cmd.destination == PlayCardCommand.DestinationType.FIELD:
				has_field_play = true
			elif cmd.destination == PlayCardCommand.DestinationType.STAGE_ZONE:
				has_stage_play = true

	assert_false(has_field_play, "合法行动中严禁包含将能力卡打入场地的 PlayCardCommand")
	assert_true(has_stage_play, "合法行动中必须包含将 A 组能力卡打入 STAGE_ZONE 的 PlayCardCommand")

	# 测试 InputStateMachine 高亮收集
	var sm := InputStateMachine.new(engine)
	var received_highlights: Array = []
	sm.highlight_slots_requested.connect(func(slots: Array):
		received_highlights.clear()
		received_highlights.append_array(slots)
	)
	sm.on_hand_card_clicked(ability_card.instance_id)

	var has_stage_highlight: bool = false
	var has_field_highlight: bool = false
	for slot_info in received_highlights:
		if slot_info.get("is_stage_zone", false) == true:
			has_stage_highlight = true
		if slot_info.get("is_river", false) == false and slot_info.get("is_stage_zone", false) == false:
			has_field_highlight = true

	assert_true(has_stage_highlight, "选中 A 组能力牌时必须高亮关卡板块区 (is_stage_zone == true)")
	assert_false(has_field_highlight, "选中 A 组能力牌时不得高亮任何普通场地卡槽")

# 用例 3: 验证连续打入 3 张 A 组能力卡到关卡板块区，成功收集并激活黄金星 6
func test_ability_card_play_to_stage_zone_and_star_6() -> void:
	print("  >>> 子测试 3: 验证连续打入 3 张 A 组能力卡激活黄金星 6")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()

	assert_false(st.resources.stars_achieved[ObjectiveTracker.STAR_INDEX_6], "初始时星 6 未激活")
	assert_equal(st.stage_a_abilities_played.size(), 0, "初始打入关卡能力卡数为 0")

	# 创建 3 张 A 组能力卡依次打出
	var ability_ids := [&"ABILITY_KING", &"ABILITY_MERMAID", &"ABILITY_PHOENIX"]
	for i in range(3):
		var cur_player := st.get_current_player()
		var def := CardDefinition.new()
		def.card_id = StringName("ET_ABILITY_%d" % i)
		def.card_type = CardDefinition.CardType.ABILITY
		def.ability_id = ability_ids[i]
		def.eternal_group = &"A"
		def.rarity = CardDefinition.Rarity.SPECIAL
		def.primary_color = CardDefinition.CardColor.NONE
		def.number_value = 0

		var card := st.create_card_instance(def, cur_player.seat_id)
		CardZones.move_card(st, card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": cur_player.seat_id})

		var cmd := PlayCardCommand.new(cur_player.seat_id, card.instance_id, PlayCardCommand.DestinationType.STAGE_ZONE)
		var res := engine.execute_command(cmd)
		assert_true(res.is_valid, "第 %d 张能力卡打入关卡板块区必须成功" % (i + 1))

	assert_equal(st.stage_a_abilities_played.size(), 3, "已打入关卡能力卡数量应为 3")
	assert_true(st.resources.stars_achieved[ObjectiveTracker.STAR_INDEX_6], "打入 3 张 A 组能力牌后黄金星 6 必须成功激活！")

# 用例 4: 验证 BoardView 关卡能力插槽 UI 响应、拖拽接收与进度展示
func test_board_view_stage_ability_slot_interaction() -> void:
	print("  >>> 子测试 4: 验证 BoardView 关卡能力插槽 UI 交互与收集进度刷新")
	var prefab := load("res://scenes/board/BoardView.tscn") as PackedScene
	assert_not_null(prefab, "BoardView.tscn 必须可加载")

	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()

	var board_view: BoardView = prefab.instantiate()
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		tree.root.add_child(board_view)
		await tree.process_frame

	board_view.setup(engine)
	board_view.refresh_all()

	assert_not_null(board_view.stage_ability_slot, "BoardView 必须具备 stage_ability_slot 节点")
	assert_not_null(board_view.ability_slot_label, "BoardView 必须具备 ability_slot_label 节点")
	assert_false(board_view.stage_ability_slot.is_legal, "初始状态下关卡能力插槽不得高亮")
	assert_true(board_view.ability_slot_label.text.contains("0/3"), "初始进度应为 0/3")

	# 创建 A 组能力卡放入手牌
	var def := CardDefinition.new()
	def.card_id = &"ET_KING_ABILITY"
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = &"ABILITY_KING"
	def.eternal_group = &"A"
	def.rarity = CardDefinition.Rarity.SPECIAL
	def.primary_color = CardDefinition.CardColor.NONE
	def.number_value = 0

	var ability_card := st.create_card_instance(def, player.seat_id)
	CardZones.move_card(st, ability_card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": player.seat_id})
	board_view.refresh_all()

	# 验证普通场地插槽坚决拒绝能力卡拖入
	if not board_view.field_slot_nodes.is_empty() and not board_view.field_slot_nodes[0].is_empty():
		var field_slot: CardSlot = board_view.field_slot_nodes[0][0]
		var can_field_drop: bool = field_slot._can_drop_data(Vector2.ZERO, {"type": "card", "card_id": ability_card.instance_id})
		assert_false(can_field_drop, "普通场地卡槽坚决拒绝能力卡拖拽落入")

	# 点击选中能力卡
	board_view.state_machine.on_hand_card_clicked(ability_card.instance_id)

	# 选中后，关卡插槽必须高亮为合法落点
	assert_true(board_view.stage_ability_slot.is_legal, "选中 A 组能力牌后，关卡能力插槽必须被激活高亮")
	assert_true(board_view.stage_ability_slot._can_drop_data(Vector2.ZERO, {"type": "card", "card_id": ability_card.instance_id}), "关卡能力插槽必须允许拖入 A 组能力卡")

	# 模拟拖拽释放
	board_view.stage_ability_slot._drop_data(Vector2.ZERO, {"type": "card", "card_id": ability_card.instance_id})

	# 验证卡牌已成功移入 STAGE_ZONE
	assert_equal(st.stage_a_abilities_played.size(), 1, "拖入后关卡能力卡收集数量应为 1")
	assert_true(board_view.ability_slot_label.text.contains("1/3"), "UI 文本应实时刷新展示 1/3")

	if tree and tree.root and board_view.get_parent() == tree.root:
		tree.root.remove_child(board_view)
	board_view.free()
	if tree:
		await tree.process_frame
