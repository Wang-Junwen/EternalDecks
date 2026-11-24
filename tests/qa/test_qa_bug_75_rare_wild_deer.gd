# 质量验收与极端打压套件：Task #75 专属全景验证 (QA Independent Acceptance & Stress Suite)
# 针对万能长角神鹿 R 牌彻底绝迹“数字 0”与“灰色圆点”、母本正统“R✦”渲染规范、
# 全真河流满溢发牌手牌链路、出牌与拖拽交互、宝石工坊万能合成消耗及高频视图复用进行客观极限质量验收
class_name TestQABug75RareWildDeer
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")
const PREFAB_NUMBER_CARD := preload("res://scenes/cards/NumberCardView.tscn")

func _init() -> void:
	super._init("QA-验收打压套件: Task #75 万能长角神鹿 R 牌尊贵渲染与防 0 牌全链路打压")

func run_tests() -> void:
	print("=================================================================")
	print("【QA 独立验收套件】Task #75 万能长角神鹿 R 牌渲染与防 0 牌全景打压")
	print("=================================================================")
	await test_qa_75_1_zero_and_dot_complete_elimination()
	await test_qa_75_2_authentic_r_sparkle_visual_styling()
	await test_qa_75_3_river_overflow_simulation_to_hand()
	await test_qa_75_4_play_to_field_slots_and_interactions()
	await test_qa_75_5_gem_workshop_crafting_with_rare_card()
	await test_qa_75_6_rapid_view_recycling_stress_test()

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

func _create_rare_wild_card(st: GameState, seat_id: int, card_id: StringName = &"RARE_WILD_DEER_TEST") -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = card_id
	def.card_type = CardDefinition.CardType.RARE
	def.rarity = CardDefinition.Rarity.RARE
	def.primary_color = CardDefinition.CardColor.NONE
	def.secondary_color = CardDefinition.CardColor.NONE
	def.number_value = 0
	def.description = "母本官方万能神灵鹿 R 牌"

	var card := st.create_card_instance(def, seat_id)
	CardZones.move_card(st, card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return card

func _create_number_card(st: GameState, seat_id: int, color: CardDefinition.CardColor, number: int) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("QA_NUM_%d_%d_%d" % [color, number, randi() % 10000])
	def.card_type = CardDefinition.CardType.NUMBER
	def.primary_color = color
	def.number_value = number
	def.rarity = CardDefinition.Rarity.COMMON

	var card := st.create_card_instance(def, seat_id)
	CardZones.move_card(st, card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return card

# ==============================================================================
# 场景 1: 彻底绝迹“数字 0”与“灰色圆点”独立验收 (Visual & Label Zero Elimination)
# ==============================================================================
func test_qa_75_1_zero_and_dot_complete_elimination() -> void:
	print("  >>> [QA-75-1] 彻底绝迹“数字 0”与“灰色圆点”标签与拖拽预览验收")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()

	# 涵盖所有 3 张官方河流 R 牌与 1 张动态边界 R 牌
	var test_rare_cards: Array[CardInstance] = []
	for i in range(1, 4):
		var r_card := _create_rare_wild_card(st, player.seat_id, StringName("RARE_WILD_DEER_%d" % i))
		test_rare_cards.append(r_card)

	# 动态边界：rarity 为 RARE 但没有特定 ID 的卡牌
	var dynamic_r_card := _create_rare_wild_card(st, player.seat_id, &"CUSTOM_MYTHIC_DEER")
	test_rare_cards.append(dynamic_r_card)

	for card in test_rare_cards:
		assert_true(card.is_rare_wild(), "卡牌 %s 必须被判定为万能神鹿 R 牌 (is_rare_wild == true)" % card.definition.card_id)

		var view: NumberCardView = PREFAB_NUMBER_CARD.instantiate()
		await _mount_scene(view)
		view.setup_from_instance(card)

		# 1. 牌面各文本节点严禁包含 "0"
		assert_false(view.corner_num_label.text.contains("0"), "左上角角标绝不能包含数字 0 (卡牌: %s)" % card.definition.card_id)
		assert_false(view.center_num_label.text.contains("0"), "卡牌正中心绝不能包含数字 0 (卡牌: %s)" % card.definition.card_id)
		assert_false(view.bottom_num_label.text.contains("0"), "右下角角标绝不能包含数字 0 (卡牌: %s)" % card.definition.card_id)

		# 2. 花色图腾绝不能为灰色圆点 "•"
		assert_false(view.corner_suit_label.text.contains("•"), "左上角花色绝不能包含灰色圆点 • (卡牌: %s)" % card.definition.card_id)
		assert_false(view.bottom_suit_label.text.contains("•"), "右下角花色绝不能包含灰色圆点 • (卡牌: %s)" % card.definition.card_id)

		# 3. 悬停 Tooltip 绝不包含数字 0 与圆点
		assert_false(view.tooltip_text.contains(" 0"), "Tooltip 绝不能包含数字 0 牌描述 (卡牌: %s)" % card.definition.card_id)
		assert_false(view.tooltip_text.contains("•"), "Tooltip 绝不能包含灰色圆点 • (卡牌: %s)" % card.definition.card_id)

		# 4. 拖拽虚影预览 (Drag Preview) 严禁包含 "0" 与 "•"
		var drag_dict = view._get_drag_data(Vector2.ZERO)
		assert_true(drag_dict is Dictionary, "拖拽数据必须为有效 Dictionary")
		assert_equal(drag_dict.get("type"), "card", "拖拽类型必须为 card")

		# 检查预览树中所有 Label
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null and tree.root != null:
			for child in tree.root.get_children():
				if child is Control and child.name.contains("DragPreview"):
					var labels: Array[Node] = child.find_children("*", "Label", true, false)
					for lbl in labels:
						var l := lbl as Label
						assert_false(l.text.contains("0"), "拖拽预览文本绝不能包含数字 0 (实际: %s)" % l.text)
						assert_false(l.text.contains("•"), "拖拽预览文本绝不能包含灰色圆点 • (实际: %s)" % l.text)

		await _unmount_and_free(view)

# ==============================================================================
# 场景 2: 母本正统“R✦”尊贵古金渲染核验 (Authentic R✦ Styling & Tooltip Verification)
# ==============================================================================
func test_qa_75_2_authentic_r_sparkle_visual_styling() -> void:
	print("  >>> [QA-75-2] 母本正统“R✦”尊贵古金渲染、金线边框与规范 Tooltip 核验")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()

	var r_card := _create_rare_wild_card(st, player.seat_id, &"RARE_WILD_DEER_1")

	var view: NumberCardView = PREFAB_NUMBER_CARD.instantiate()
	await _mount_scene(view)
	view.setup_from_instance(r_card)

	# 1. 四角角标与中心大字必须为母本大写 "R"
	assert_equal(view.corner_num_label.text, "R", "左上角数值必须精准呈现字母 R")
	assert_equal(view.center_num_label.text, "R", "中心大字必须精准呈现字母 R")
	assert_equal(view.bottom_num_label.text, "R", "右下角数值必须精准呈现字母 R")

	# 2. 花色图腾必须为母本星芒 "✦"
	assert_equal(view.corner_suit_label.text, "✦", "左上角花色必须精准呈现星芒 ✦")
	assert_equal(view.bottom_suit_label.text, "✦", "右下角花色必须精准呈现星芒 ✦")

	# 3. 极光星钻与冰青主题色核验 (Task #75 返工：彻底杜绝偏黄古金与黄色混淆)
	var white_col: Color = ThemeStyles.COLOR_RARE_DIAMOND_WHITE
	var cyan_col: Color = ThemeStyles.COLOR_RARE_AURA_CYAN
	assert_equal(view.corner_num_label.get_theme_color("font_color"), white_col, "左上角字母 R 必须使用星钻耀白色")
	assert_equal(view.corner_suit_label.get_theme_color("font_color"), cyan_col, "左上角星芒 ✦ 必须使用极光冰青色")
	assert_equal(view.center_num_label.get_theme_color("font_color"), white_col, "中心字母 R 必须使用星钻耀白色")
	assert_equal(view.bottom_num_label.get_theme_color("font_color"), white_col, "右下角字母 R 必须使用星钻耀白色")
	assert_equal(view.bottom_suit_label.get_theme_color("font_color"), cyan_col, "右下角星芒 ✦ 必须使用极光冰青色")

	# 4. 专属 Tooltip 必须符合桌游母本规范说明
	assert_true(view.tooltip_text.contains("【稀有卡牌】万能长角神鹿 (R牌)"), "Tooltip 标题必须包含【稀有卡牌】万能长角神鹿 (R牌)")
	assert_true(view.tooltip_text.contains("万能通配"), "Tooltip 必须阐释万能通配属性")
	assert_true(view.tooltip_text.contains("1~9"), "Tooltip 必须说明通配 1~9 全数字")
	assert_true(view.tooltip_text.contains("五色"), "Tooltip 必须说明通配五色")

	# 5. 边框样式与选中高亮生命周期
	var sb = view.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_true(sb != null, "bg_panel 必须应用 StyleBoxFlat")
	assert_equal(sb.border_color, cyan_col, "未选中态下边框色必须为极光冰青色")
	assert_equal(sb.border_width_left, 2, "未选中态下极光边框宽度必须为 2")

	# 选中状态切换
	view.set_selected(true)
	var sb_selected = view.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_equal(sb_selected.border_color, Color(1.0, 1.0, 1.0, 0.95), "选中后边框色必须切换为极光高亮纯白色")
	assert_equal(sb_selected.border_width_left, 3, "选中后边框宽度必须变为 3")

	view.set_selected(false)
	var sb_restored = view.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_equal(sb_restored.border_color, cyan_col, "取消选中后边框色必须恢复为极光冰青色")

	await _unmount_and_free(view)

# ==============================================================================
# 场景 3: 全真河流满溢链路实机仿真与手牌渲染穿透验收 (River Overflow to Hand Real Game Flow)
# ==============================================================================
func test_qa_75_3_river_overflow_simulation_to_hand() -> void:
	print("  >>> [QA-75-3] 全真河流满溢链路实机对局仿真与手牌渲染穿透验收")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_multiplayer(2, &"STAGE_A_NATURE_STAR")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()

	# 挂载真实完整的 BoardView
	var board_view: BoardView = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	await _mount_scene(board_view)

	var p1 := st.players[0]
	assert_equal(p1.seat_id, st.current_seat_id, "初始行动玩家必须为 Player 1 (seat 0)")
	assert_true(st.river_rare_deck.size() >= 3, "河流稀有牌堆初始必须至少包含 3 张 R 牌")

	# 构造河流满溢：连续将 5 张卡牌打入中央【生命之河】(DestinationType.RIVER)
	var triggering_seat: int = -1
	for i in range(5):
		var cur_player := st.get_current_player()
		while cur_player.hand.is_empty():
			_create_number_card(st, cur_player.seat_id, CardDefinition.CardColor.RED, 3)
		var card_to_play: int = cur_player.hand[0]
		if i == 4:
			triggering_seat = cur_player.seat_id
		var cmd := PlayCardCommand.new(cur_player.seat_id, card_to_play, PlayCardCommand.DestinationType.RIVER)
		var res = engine.execute_command(cmd)
		assert_true(res.is_valid, "第 %d 次打入生命之河必须成功" % (i + 1))

	# 5 张打入后，ActionResolver 必须触发满溢清空河流，并将第 1 张神鹿 R 牌发给触发席位手牌
	assert_equal(st.river_cards.size(), 0, "满溢清空后河流卡牌数必须归 0")
	assert_equal(st.river_rare_deck.size(), 3, "河流奖励堆抽取 1 张后剩余 3 张 (2 R牌 + 1 结束牌)")

	# 验证触发席位手牌中存在万能长角神鹿 R 牌
	var trig_player := st.get_player(triggering_seat)
	var has_rare_wild_in_hand: bool = false
	var rare_card_id: int = -1
	for cid in trig_player.hand:
		var c := st.get_card(cid)
		if c != null and c.is_rare_wild():
			has_rare_wild_in_hand = true
			rare_card_id = cid
			break

	assert_true(has_rare_wild_in_hand, "河流满溢后触发席位手牌中必须成功获得万能长角神鹿 R 牌")

	# 将当前激活席位对齐至触发席位并刷新 BoardView 手牌容器
	st.current_seat_id = triggering_seat
	board_view.refresh_all()
	await Engine.get_main_loop().process_frame

	# 从 BoardView 手牌容器或字典中查找对应的 CardView 节点
	var rare_view_found: Control = board_view.hand_card_nodes.get(rare_card_id, null)
	if rare_view_found == null:
		for child in board_view.hand_container.get_children():
			if child is NumberCardView and child.card_instance_id == rare_card_id:
				rare_view_found = child
				break

	assert_true(rare_view_found != null, "BoardView 手牌容器中必须找到神鹿 R 牌的视图控件")
	var num_view := rare_view_found as NumberCardView
	assert_true(num_view.is_rare_wild, "手牌容器中的神鹿视图必须标记 is_rare_wild = true")

	# 核心断言：手牌中的 R 牌控件绝不出现 "0" 与 "•"，必须显示正统 "R" 与 "✦"
	assert_equal(num_view.corner_num_label.text, "R", "手牌中神鹿 R 牌左上角标必须为 R")
	assert_equal(num_view.center_num_label.text, "R", "手牌中神鹿 R 牌中心大字必须为 R")
	assert_equal(num_view.bottom_num_label.text, "R", "手牌中神鹿 R 牌右下角标必须为 R")
	assert_equal(num_view.corner_suit_label.text, "✦", "手牌中神鹿 R 牌左上角花色必须为 ✦")
	assert_equal(num_view.bottom_suit_label.text, "✦", "手牌中神鹿 R 牌右下角花色必须为 ✦")
	assert_false(num_view.corner_num_label.text.contains("0"), "手牌中神鹿 R 牌绝不能出现数字 0")
	assert_false(num_view.corner_suit_label.text.contains("•"), "手牌中神鹿 R 牌绝不能出现灰色圆点 •")

	await _unmount_and_free(board_view)

# ==============================================================================
# 场景 4: 出牌打落与交互全链路打压 (Card Play to Field Slot, Drag Preview & Wobble)
# ==============================================================================
func test_qa_75_4_play_to_field_slots_and_interactions() -> void:
	print("  >>> [QA-75-4] 神鹿 R 牌出牌打入场地、拖拽预览与右键阻尼微摆动交互打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()

	var r_card := _create_rare_wild_card(st, player.seat_id, &"RARE_WILD_DEER_PLAY_TEST")

	var board_view: BoardView = PREFAB_BOARD_VIEW.instantiate()
	board_view.setup(engine)
	await _mount_scene(board_view)

	board_view.refresh_all()
	await Engine.get_main_loop().process_frame

	var r_view: NumberCardView = board_view.hand_card_nodes.get(r_card.instance_id, null) as NumberCardView
	if r_view == null:
		for child in board_view.hand_container.get_children():
			if child is NumberCardView and child.card_instance_id == r_card.instance_id:
				r_view = child
				break
	assert_true(r_view != null, "必须在手牌中找到神鹿 R 牌视图")

	# 1. 模拟右键点击或旋转按键：万能神鹿 R 牌应当产生阻尼微摆动 (Wobble)，绝不改变主色与副色
	var orig_primary = r_view.primary_color
	var orig_secondary = r_view.secondary_color
	r_view.rotate_colors(false)
	assert_equal(r_view.primary_color, orig_primary, "万能神鹿 R 牌旋转后主色必须保持不变")
	assert_equal(r_view.secondary_color, orig_secondary, "万能神鹿 R 牌旋转后副色必须保持不变")
	assert_equal(r_view.corner_num_label.text, "R", "旋转后角标必须依然保持 R")

	# 2. 模拟点击选中神鹿 R 牌：验证状态机进入 PLAY_MODE
	board_view.state_machine.on_hand_card_clicked(r_card.instance_id)
	assert_equal(board_view.state_machine.current_state, InputStateMachine.State.PLAY_MODE, "选中 R 牌后状态机必须处于 PLAY_MODE")
	assert_equal(board_view.state_machine.selected_hand_card_id, r_card.instance_id, "状态机选中卡牌 ID 必须匹配神鹿 R 牌")

	# 3. 校验神鹿 R 牌万能打入能力：向场地打出神鹿 R 牌
	var cmd := PlayCardCommand.new(player.seat_id, r_card.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 0)
	var res = engine.execute_command(cmd)
	assert_true(res.is_valid, "万能长角神鹿 R 牌必须能够合法打入场地卡槽 (0, 0)")

	# 校验场地槽位中确实入驻了神鹿 R 牌
	var slot_cid: int = st.field.get_card_at(0, 0)
	assert_equal(slot_cid, r_card.instance_id, "场地槽位 (0, 0) 中的卡牌 ID 必须匹配神鹿 R 牌")
	var slot_card = st.get_card(slot_cid)
	assert_true(slot_card != null and slot_card.is_rare_wild(), "场地槽位中的卡牌必须是万能神鹿 R 牌")

	await _unmount_and_free(board_view)

# ==============================================================================
# 场景 5: 宝石工坊万能合成消耗与规则引擎打压 (Gem Workshop Crafting with R-Card)
# ==============================================================================
func test_qa_75_5_gem_workshop_crafting_with_rare_card() -> void:
	print("  >>> [QA-75-5] 宝石工坊配方合成通配性与神鹿 R 牌消耗链路打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()

	# 模拟 1 位永恒者入驻神殿并处于 REVIVED 状态 (前置约束 C-02: 神殿必须存在未供奉神明方可合成)
	var et := st.get_eternal(&"ET_PHOENIX")
	if et:
		et.status = EternalState.Status.REVIVED
		st.revival_shrine.append(&"ET_PHOENIX")
	assert_true(st.has_unpurified_eternal(), "必须有复苏神明待解咒")

	# 准备素材：1 张万能神鹿 R 牌 + 1 张普通数字牌 (蓝色 5)
	var r_card := _create_rare_wild_card(st, player.seat_id, &"RARE_WILD_DEER_CRAFT_1")
	var blue_5 := _create_number_card(st, player.seat_id, CardDefinition.CardColor.BLUE, 5)

	# 1. 验证配方 6 (同数 2 张): 普通牌为 5，R 牌万能通配数字 5，构成合法同数对子
	var val_rec6 := RuleEngine.validate_craft_jewel(st, player.seat_id, RuleEngine.RECIPE_6, [r_card.instance_id, blue_5.instance_id], 0)
	assert_true(val_rec6.is_valid, "神鹿 R 牌 + 任意数字牌必须合法匹配配方 6 (同数 2 张)")

	# 2. 验证配方 5 (数字 1 或 9，单张): R 牌单张通配 1 或 9
	var val_rec5 := RuleEngine.validate_craft_jewel(st, player.seat_id, RuleEngine.RECIPE_5, [r_card.instance_id], 0)
	assert_true(val_rec5.is_valid, "神鹿 R 牌单张必须合法匹配配方 5 (数字 1 或 9)")

	# 3. 验证配方 8 (1・5・9 奇迹组合): 数字 1 + 数字 5 + 神鹿 R 牌 (通配 9)
	var num_1 := _create_number_card(st, player.seat_id, CardDefinition.CardColor.RED, 1)
	var num_5 := _create_number_card(st, player.seat_id, CardDefinition.CardColor.GREEN, 5)
	var val_rec8 := RuleEngine.validate_craft_jewel(st, player.seat_id, RuleEngine.RECIPE_8, [num_1.instance_id, num_5.instance_id, r_card.instance_id], 0)
	assert_true(val_rec8.is_valid, "数字 1 + 数字 5 + 神鹿 R 牌必须合法匹配配方 8 (1・5・9)")

	# 4. 执行真实 CraftJewelCommand 合成：消耗神鹿 R 牌与 blue_5，完成配方 6 合成
	var initial_shrine_jewels: int = st.resources.jewel_count
	var craft_cmd := CraftJewelCommand.new(player.seat_id, RuleEngine.RECIPE_6, [r_card.instance_id, blue_5.instance_id], 0)
	var craft_res = engine.execute_command(craft_cmd)
	assert_true(craft_res.is_valid, "使用神鹿 R 牌进行配方 6 宝石合成必须成功执行")
	assert_equal(st.resources.jewel_count, initial_shrine_jewels - 1, "合成消耗后工坊储备宝石应减少 1")
	assert_equal(et.status, EternalState.Status.PURIFIED, "供奉神鹿 R 牌合成宝石后目标神明必须成功解咒净化")
	assert_true(st.used_recipes.has(RuleEngine.RECIPE_6), "配方 6 必须被记录为已使用")

	# 验证神鹿 R 牌已从手牌中彻底消耗移除
	assert_false(player.has_card_in_hand(r_card.instance_id), "神鹿 R 牌合成消耗后手牌中绝不能再残留该 ID")

# ==============================================================================
# 场景 6: 视图复用与高频极端切换打压 (Stress Test: Rapid View Reuse & Zero Residue)
# ==============================================================================
func test_qa_75_6_rapid_view_recycling_stress_test() -> void:
	print("  >>> [QA-75-6] 100 次极端高频普通牌与神鹿 R 牌交替复用渲染打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var player := st.get_current_player()

	var r_card := _create_rare_wild_card(st, player.seat_id, &"RARE_STRESS_CARD")
	var normal_card := _create_number_card(st, player.seat_id, CardDefinition.CardColor.YELLOW, 4)

	var view: NumberCardView = PREFAB_NUMBER_CARD.instantiate()
	await _mount_scene(view)

	# 100 次高频交叉切换
	for i in range(100):
		if i % 2 == 0:
			# 切换为神鹿 R 牌
			view.setup_from_instance(r_card)
			assert_true(view.is_rare_wild, "第 %d 次切换: is_rare_wild 必须为 true" % i)
			assert_equal(view.corner_num_label.text, "R", "第 %d 次切换: corner 必须为 R" % i)
			assert_equal(view.center_num_label.text, "R", "第 %d 次切换: center 必须为 R" % i)
			assert_equal(view.corner_suit_label.text, "✦", "第 %d 次切换: suit 必须为 ✦" % i)
			assert_false(view.corner_num_label.text.contains("0"), "第 %d 次切换: 绝不能残留数字 0" % i)
			assert_false(view.corner_suit_label.text.contains("•"), "第 %d 次切换: 绝不能残留圆点 •" % i)
		else:
			# 切换为普通数字牌 (黄色 4)
			view.setup_from_instance(normal_card)
			assert_false(view.is_rare_wild, "第 %d 次切换: is_rare_wild 必须为 false" % i)
			assert_equal(view.corner_num_label.text, "4", "第 %d 次切换: corner 必须呈现真实数字 4" % i)
			assert_equal(view.center_num_label.text, "4", "第 %d 次切换: center 必须呈现真实数字 4" % i)
			assert_equal(view.corner_suit_label.text, ThemeStyles.get_suit_symbol(CardDefinition.CardColor.YELLOW), "第 %d 次切换: 花色必须为黄色图腾" % i)
			assert_false(view.corner_num_label.text.contains("R"), "第 %d 次切换: 普通牌绝不能残留字母 R" % i)
			assert_false(view.corner_suit_label.text.contains("✦"), "第 %d 次切换: 普通牌绝不能残留星芒 ✦" % i)

	await _unmount_and_free(view)
