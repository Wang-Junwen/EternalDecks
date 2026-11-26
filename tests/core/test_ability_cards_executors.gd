# 核心逻辑单测：全 12 位永恒者专属能力卡解算器与弃牌区数据流专项测试 (Task #76)
class_name TestAbilityCardsExecutors
extends TestCase

const TestCase = preload("res://tests/framework/test_case.gd")

func _init() -> void:
	super._init("能力卡官方全解算器与弃牌区数据流测试 (Task #76)")

func run_tests() -> void:
	test_witch_ability_craft_free_jewel()
	test_witch_ability_recipe_8_forbidden()
	test_witch_ability_no_unpurified_eternal_rejected()
	test_kraken_ability_take_river_cards()
	test_kraken_ability_empty_river_rejected()
	test_skeleton_ability_restore_heart()
	test_medusa_ability_recycle_rare_wild_to_river()
	test_minotaur_ability_field_swap()
	test_minotaur_ability_empty_slot_rejected()
	test_ghost_ability_solo_golems_draw()
	test_mummy_ability_draw_three_cards()
	test_stage_a_ability_vortex_gain_star()
	test_legal_actions_ability_enumeration()

# 辅助函数：创建指定永恒者的专属能力卡
func _create_ability_card(
	state: GameState,
	seat_id: int,
	card_id: StringName,
	ability_id: StringName,
	group: StringName = &"B"
) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = card_id
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = ability_id
	def.eternal_group = group
	def.rarity = CardDefinition.Rarity.SPECIAL
	def.primary_color = CardDefinition.CardColor.NONE
	def.number_value = 0

	var inst := state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

# 1. 女巫能力卡：免费合成宝石 (无素材消耗、河流牌数不变、解除诅咒)
func test_witch_ability_craft_free_jewel() -> void:
	print("  >>> 子测试: 女巫专属能力卡免费生成宝石解咒")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1001)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	# 复苏凤凰入驻神殿，初始处于 REVIVED 诅咒生效状态
	var phoenix_et := state.get_eternal(&"ET_PHOENIX")
	assert_not_null(phoenix_et, "凤凰永恒者必须存在")
	phoenix_et.revive_into_shrine(0)
	state.revival_shrine.append(&"ET_PHOENIX")
	assert_equal(phoenix_et.status, EternalState.Status.REVIVED, "前置凤凰必须处于 REVIVED 状态")

	var initial_jewels: int = state.resources.jewel_count
	var initial_river_size: int = state.river_cards.size()

	# 创建女巫能力卡
	var witch_card := _create_ability_card(state, cur_seat, &"ET_WITCH_ABILITY", &"ABILITY_WITCH", &"B")

	# 打出女巫能力卡 (指定使用配方 3，解除凤凰诅咒)
	var cmd := PlayCardCommand.new(cur_seat, witch_card.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd.ability_recipe_id = RuleEngine.RECIPE_3
	cmd.ability_target_eternal_id = &"ET_PHOENIX"

	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "女巫能力卡打出命令必须成功执行: %s" % res.error_message)

	# 断言：女巫卡进入弃牌区 (vortex_cards / discard_pile)
	assert_true(state.vortex_cards.has(witch_card.instance_id), "女巫能力卡必须进入弃牌区 (vortex_cards)")
	assert_true(state.discard_pile.has(witch_card.instance_id), "discard_pile 门面属性必须同步包含女巫卡")

	# 断言：凤凰诅咒成功解除 (变为 PURIFIED)
	assert_equal(phoenix_et.status, EternalState.Status.PURIFIED, "凤凰永恒者必须被成功解咒净化")

	# 断言：工坊宝石扣除 1 颗
	assert_equal(state.resources.jewel_count, initial_jewels - 1, "工坊储备宝石应减少 1 颗")

	# 断言：配方 3 标记为已使用
	assert_true(state.used_recipes.has(RuleEngine.RECIPE_3), "配方 3 必须被标记为已使用")

	# 核心规则断言：免素材合成，河流卡牌数量绝对不变！
	assert_equal(state.river_cards.size(), initial_river_size, "女巫免素材合成，生命之河卡牌数量严禁变化！")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量必须完全保持")

# 2. 女巫能力卡：严禁选择配方 8
func test_witch_ability_recipe_8_forbidden() -> void:
	print("  >>> 子测试: 女巫能力卡严禁选择配方 8 (1・5・9 奇迹)")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1002)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	# 前置入驻凤凰，使女巫具备合法解咒目标
	var phoenix_et := state.get_eternal(&"ET_PHOENIX")
	phoenix_et.revive_into_shrine(0)
	state.revival_shrine.append(&"ET_PHOENIX")

	var witch_card := _create_ability_card(state, cur_seat, &"ET_WITCH_ABILITY", &"ABILITY_WITCH", &"B")

	var cmd := PlayCardCommand.new(cur_seat, witch_card.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd.ability_recipe_id = RuleEngine.RECIPE_8

	var res := engine.execute_command(cmd)
	assert_false(res.is_valid, "女巫能力卡选择配方 8 必须被坚决拦截")
	assert_equal(res.error_code, &"ERR_RECIPE_FORBIDDEN", "错误码必须为 ERR_RECIPE_FORBIDDEN")

# 3. 女巫能力卡：神殿无未解咒永恒者时拦截
func test_witch_ability_no_unpurified_eternal_rejected() -> void:
	print("  >>> 子测试: 神殿无未解咒永恒者时女巫能力卡被拦截")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1003)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	# 神殿未入驻任何永恒者 (has_unpurified_eternal 为 false)
	var witch_card := _create_ability_card(state, cur_seat, &"ET_WITCH_ABILITY", &"ABILITY_WITCH", &"B")
	var cmd := PlayCardCommand.new(cur_seat, witch_card.instance_id, PlayCardCommand.DestinationType.VORTEX)

	var res := engine.execute_command(cmd)
	assert_false(res.is_valid, "神殿无未解咒神明时女巫能力必须被拦截")
	assert_equal(res.error_code, &"ERR_NO_UNPURIFIED_ETERNAL", "错误码必须为 ERR_NO_UNPURIFIED_ETERNAL")

# 4. 克拉肯能力卡：从生命之河捞取卡牌到手牌
func test_kraken_ability_take_river_cards() -> void:
	print("  >>> 子测试: 克拉肯专属能力卡从生命之河捞取卡牌")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1004)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id
	var player := state.get_player(cur_seat)

	# 构造河流中有 3 张卡牌
	var def1 := CardDefinition.new()
	def1.card_id = &"RIVER_1"
	def1.number_value = 1
	var c1 := state.create_card_instance(def1)
	CardZones.move_card(state, c1.instance_id, CardInstance.Zone.RIVER)

	var def2 := CardDefinition.new()
	def2.card_id = &"RIVER_2"
	def2.number_value = 2
	var c2 := state.create_card_instance(def2)
	CardZones.move_card(state, c2.instance_id, CardInstance.Zone.RIVER)

	var def3 := CardDefinition.new()
	def3.card_id = &"RIVER_3"
	def3.number_value = 3
	var c3 := state.create_card_instance(def3)
	CardZones.move_card(state, c3.instance_id, CardInstance.Zone.RIVER)

	assert_equal(state.river_cards.size(), 3, "前置河流必须有 3 张卡牌")

	# 创建克拉肯专属能力卡并打出 (捞取 c1 和 c2)
	var kraken_card := _create_ability_card(state, cur_seat, &"ET_KRAKEN_ABILITY", &"ABILITY_KRAKEN", &"C")
	var cmd := PlayCardCommand.new(cur_seat, kraken_card.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd.ability_target_cards = [c1.instance_id, c2.instance_id]

	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "克拉肯能力卡必须成功执行: %s" % res.error_message)

	# 断言：克拉肯卡进入弃牌区
	assert_true(state.vortex_cards.has(kraken_card.instance_id), "克拉肯卡必须进入弃牌区")

	# 断言：c1 和 c2 成功加入当前玩家手牌
	assert_true(player.has_card_in_hand(c1.instance_id), "河流牌 c1 必须成功加入手牌")
	assert_true(player.has_card_in_hand(c2.instance_id), "河流牌 c2 必须成功加入手牌")

	# 断言：河流中仅剩余 c3 (共 1 张)
	assert_equal(state.river_cards.size(), 1, "河流中应仅剩余 1 张牌")
	assert_true(state.river_cards.has(c3.instance_id), "河流剩余牌必须为 c3")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量保持完好")

# 5. 克拉肯能力卡：河流为空时严禁使用
func test_kraken_ability_empty_river_rejected() -> void:
	print("  >>> 子测试: 生命之河为空时克拉肯能力卡严禁使用")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1005)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	state.river_cards.clear()

	var kraken_card := _create_ability_card(state, cur_seat, &"ET_KRAKEN_ABILITY", &"ABILITY_KRAKEN", &"C")
	var cmd := PlayCardCommand.new(cur_seat, kraken_card.instance_id, PlayCardCommand.DestinationType.VORTEX)

	var res := engine.execute_command(cmd)
	assert_false(res.is_valid, "河流为空时打出克拉肯能力卡必须被拦截")
	assert_equal(res.error_code, &"ERR_RIVER_EMPTY", "错误码必须为 ERR_RIVER_EMPTY")

# 6. 骷髅能力卡：恢复 1 个已消耗的心心
func test_skeleton_ability_restore_heart() -> void:
	print("  >>> 子测试: 骷髅专属能力卡恢复 1 个已消耗的心心")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1006)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	# 先消耗 1 个心
	var spend_ok := state.resources.spend_heart(1)
	assert_true(spend_ok, "必须成功消耗 1 个心心")
	assert_equal(state.resources.spent_hearts, 1, "已消耗心心数应为 1")
	var hearts_before := state.resources.available_hearts

	var skel_card := _create_ability_card(state, cur_seat, &"ET_SKELETON_ABILITY", &"ABILITY_SKELETON", &"B")
	var cmd := PlayCardCommand.new(cur_seat, skel_card.instance_id, PlayCardCommand.DestinationType.VORTEX)

	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "骷髅能力卡必须成功执行")
	assert_true(state.vortex_cards.has(skel_card.instance_id), "骷髅能力卡必须进入弃牌区")

	# 断言：已消耗心心数归 0，可用心心数 +1
	assert_equal(state.resources.spent_hearts, 0, "已消耗心心数应恢复为 0")
	assert_equal(state.resources.available_hearts, hearts_before + 1, "可用心心数应增加 1")

# 7. 美杜莎能力卡：从弃牌区回收 R 牌至河流奖励区
func test_medusa_ability_recycle_rare_wild_to_river() -> void:
	print("  >>> 子测试: 美杜莎能力卡从弃牌区回收 R 牌至河流奖励区")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1007)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	# 在弃牌漩涡中构造一张 R 牌
	var r_def := CardDefinition.new()
	r_def.card_id = &"RECYCLED_R_CARD"
	r_def.card_type = CardDefinition.CardType.RARE
	var r_card := state.create_card_instance(r_def)
	CardZones.move_card(state, r_card.instance_id, CardInstance.Zone.VORTEX)
	assert_true(state.vortex_cards.has(r_card.instance_id), "前置漩涡中必须包含 R 牌")

	var rare_deck_size_before: int = state.river_rare_deck.size()

	var medusa_card := _create_ability_card(state, cur_seat, &"ET_MEDUSA_ABILITY", &"ABILITY_MEDUSA", &"C")
	var cmd := PlayCardCommand.new(cur_seat, medusa_card.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd.ability_target_cards = [r_card.instance_id]

	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "美杜莎能力卡必须成功执行: %s" % res.error_message)

	# 断言：美杜莎卡留在弃牌区
	assert_true(state.vortex_cards.has(medusa_card.instance_id), "美杜莎能力卡必须进入弃牌区")

	# 断言：R 牌已被移出弃牌区并放回河流奖励区
	assert_false(state.vortex_cards.has(r_card.instance_id), "R 牌必须从弃牌区移出")
	assert_true(state.river_rare_deck.has(r_card.instance_id), "R 牌必须成功归还至河流奖励区")
	assert_equal(state.river_rare_deck.size(), rare_deck_size_before + 1, "河流奖励区卡牌数应 +1")
	assert_true(state.verify_state_invariants().is_valid, "卡牌唯一容器状态不变量保持完好")

# 8. 米诺陶能力卡：与场上已有卡牌置换 (留场视为 Wild R 牌，原卡回手)
func test_minotaur_ability_field_swap() -> void:
	print("  >>> 子测试: 米诺陶专属能力卡与场上卡牌交换")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1008)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id
	var player := state.get_player(cur_seat)

	# 在场域 (0, 0) 放置一张普通卡牌
	var def_field := CardDefinition.new()
	def_field.card_id = &"FIELD_CARD_A"
	def_field.number_value = 3
	var field_card := state.create_card_instance(def_field)
	CardZones.move_card(state, field_card.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	assert_equal(state.field.get_card_at(0, 0), field_card.instance_id, "场上 (0, 0) 必须有牌")

	# 创建米诺陶能力卡
	var mino_card := _create_ability_card(state, cur_seat, &"ET_MINOTAUR_ABILITY", &"ABILITY_MINOTAUR", &"C")

	# 校验与执行置换命令
	var cmd := PlayCardCommand.new(cur_seat, mino_card.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 0)
	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "米诺陶能力卡置换命令必须成功执行: %s" % res.error_message)

	# 断言：原卡牌回手牌
	assert_true(player.has_card_in_hand(field_card.instance_id), "场上原卡牌必须回到打出者手牌")

	# 断言：米诺陶卡留在 (0, 0) 插槽
	assert_equal(state.field.get_card_at(0, 0), mino_card.instance_id, "米诺陶能力卡必须留在插槽 (0, 0)")

	# 官方母本核心断言：米诺陶留在场上必须被判定为 Wild R 牌！
	assert_true(mino_card.is_rare_wild(), "米诺陶专属能力卡驻场时必须被视作万能神鹿 R 牌 (is_rare_wild = true)")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完备")

# 9. 米诺陶能力卡：置换空槽位时必须被拦截拒斥
func test_minotaur_ability_empty_slot_rejected() -> void:
	print("  >>> 子测试: 米诺陶置换空插槽时必须被拦截")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1009)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	var mino_card := _create_ability_card(state, cur_seat, &"ET_MINOTAUR_ABILITY", &"ABILITY_MINOTAUR", &"C")

	# 尝试置换空槽 (0, 0 为空)
	var cmd := PlayCardCommand.new(cur_seat, mino_card.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 0)
	var res := engine.execute_command(cmd)
	assert_false(res.is_valid, "米诺陶置换空插槽必须被拦截拒斥")
	assert_equal(res.error_code, &"ERR_NO_CARD_TO_SWAP", "错误码必须为 ERR_NO_CARD_TO_SWAP")

# 10. 幽灵能力卡：单人模式魔像全员摸牌
func test_ghost_ability_solo_golems_draw() -> void:
	print("  >>> 子测试: 幽灵专属能力卡单人模式魔像各抓 1 张牌")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1010)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	var ghost_card := _create_ability_card(state, cur_seat, &"ET_GHOST_ABILITY", &"ABILITY_GHOST", &"B")

	# 记录创建能力卡后各魔像手牌数
	var p0_hand := state.players[0].get_hand_size()
	var p1_hand := state.players[1].get_hand_size()
	var p2_hand := state.players[2].get_hand_size()

	var cmd := PlayCardCommand.new(cur_seat, ghost_card.instance_id, PlayCardCommand.DestinationType.VORTEX)

	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "幽灵能力卡必须成功执行")
	assert_true(state.vortex_cards.has(ghost_card.instance_id), "幽灵卡必须进入弃牌区")

	# 席位 0 打出 1 张牌 (-1) 并摸 1 张牌 (+1)，净变化 0
	assert_equal(state.players[0].get_hand_size(), p0_hand, "打出者手牌数净值不变 (打1摸1)")
	# 席位 1 和 2 各摸 1 张牌 (+1)
	assert_equal(state.players[1].get_hand_size(), p1_hand + 1, "魔像 1 手牌数应 +1")
	assert_equal(state.players[2].get_hand_size(), p2_hand + 1, "魔像 2 手牌数应 +1")

# 11. 木乃伊能力卡：累计抽取 3 张牌
func test_mummy_ability_draw_three_cards() -> void:
	print("  >>> 子测试: 木乃伊专属能力卡累计摸 3 张牌")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1011)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id
	var player := state.get_player(cur_seat)

	var mummy_card := _create_ability_card(state, cur_seat, &"ET_MUMMY_ABILITY", &"ABILITY_MUMMY", &"C")
	var hand_before := player.get_hand_size()

	var cmd := PlayCardCommand.new(cur_seat, mummy_card.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd.ability_target_seat_ids = [cur_seat, cur_seat, cur_seat]

	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "木乃伊能力卡必须成功执行")
	assert_true(state.vortex_cards.has(mummy_card.instance_id), "木乃伊卡必须进入弃牌区")

	# 打出 1 张 (-1)，抽 3 张 (+3)，手牌净增 2
	assert_equal(player.get_hand_size(), hand_before + 2, "打出者手牌净增加 2 张牌 (打 1 摸 3)")

# 12. A 组能力卡在非关卡 A 打入弃牌区：直接奖 1 星
func test_stage_a_ability_vortex_gain_star() -> void:
	print("  >>> 子测试: A 组专属能力卡打入弃牌区立即奖 1 星")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_b")
	engine.initialize_stage_a(cfg, 1012)
	var state := engine.get_state()
	state.stage_id = &"STAGE_B_GHOST_TOWN"
	var cur_seat := state.current_seat_id

	var stars_before: int = state.resources.star_count

	var phoenix_card := _create_ability_card(state, cur_seat, &"ET_PHOENIX_ABILITY", &"ABILITY_PHOENIX", &"A")
	var cmd := PlayCardCommand.new(cur_seat, phoenix_card.instance_id, PlayCardCommand.DestinationType.VORTEX)

	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "非关卡 A 打出 A 组能力卡必须成功执行")
	assert_true(state.vortex_cards.has(phoenix_card.instance_id), "能力卡必须进入弃牌区")
	assert_equal(state.resources.star_count, stars_before + 1, "星星数量应立即 +1")

# 13. 合法行动集生成测试 (get_legal_actions)
func test_legal_actions_ability_enumeration() -> void:
	print("  >>> 子测试: 规则引擎合法行动枚举涵盖能力卡")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 1013)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	# 复苏凤凰入神殿，使女巫有合法解咒目标
	var phoenix_et := state.get_eternal(&"ET_PHOENIX")
	phoenix_et.revive_into_shrine(0)
	state.revival_shrine.append(&"ET_PHOENIX")

	var witch_card := _create_ability_card(state, cur_seat, &"ET_WITCH_ABILITY", &"ABILITY_WITCH", &"B")

	var legals := engine.get_legal_actions()
	var has_witch_vortex: bool = false
	for act in legals:
		if act is PlayCardCommand and act.card_instance_id == witch_card.instance_id:
			if act.destination == PlayCardCommand.DestinationType.VORTEX:
				has_witch_vortex = true

	assert_true(has_witch_vortex, "有未解咒神明时，女巫能力卡打入 VORTEX 必须出现在合法行动集中！")
