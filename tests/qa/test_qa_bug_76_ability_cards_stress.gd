# =================================================================
# 独立质量验收与极端边界打压套件：Task #76 专属全景验证
# (QA Independent Acceptance & Stress Suite - Ability Cards & Discard Vortex)
#
# 依据：
# 1. 《说明书母本》第八章全 12 位永恒者专属能力卡官方规则；
# 2. Vikunja 任务 #76【[bug] 能力卡-好几个能力卡不能用】验收标准；
# 3. 严格执行卡牌唯一容器守恒不变量与高频极限打压。
# =================================================================
class_name TestQABug76AbilityCardsStress
extends TestCase

const TestCase = preload("res://tests/framework/test_case.gd")
const AbilityResolver = preload("res://scripts/core/engine/resolvers/AbilityResolver.gd")

func _init() -> void:
	super._init("QA-验收打压套件: Task #76 全量能力卡解算器与弃牌区数据流极限打压")

func run_tests() -> void:
	print("=================================================================")
	print("【QA 独立验收套件】Task #76 全量能力卡解算器与弃牌区数据流极限打压")
	print("=================================================================")
	test_qa_76_1_witch_extreme_stress_and_recipe_boundaries()
	test_qa_76_2_kraken_river_take_extreme_stress()
	test_qa_76_3_skeleton_heart_overflow_and_high_frequency_defense()
	test_qa_76_4_medusa_vortex_rare_wild_recycle_stress()
	test_qa_76_5_minotaur_swap_field_and_rare_wild_stress()
	test_qa_76_6_ghost_and_mummy_deck_depletion_stress()
	test_qa_76_7_stage_a_abilities_vortex_gain_star()
	test_qa_76_8_state_invariants_and_container_mutex_stress()

# -----------------------------------------------------------------
# 辅助构建工具
# -----------------------------------------------------------------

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

func _create_number_card(
	state: GameState,
	seat_id: int,
	color: CardDefinition.CardColor = CardDefinition.CardColor.RED,
	value: int = 5
) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("TEST_NUM_%d_%d_%d" % [color, value, state.card_instances.size()])
	def.card_type = CardDefinition.CardType.NUMBER
	def.primary_color = color
	def.number_value = value
	def.rarity = CardDefinition.Rarity.COMMON

	var inst := state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

func _create_rare_wild_card(state: GameState, seat_id: int) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("TEST_RARE_WILD_%d" % state.card_instances.size())
	def.card_type = CardDefinition.CardType.RARE
	def.rarity = CardDefinition.Rarity.RARE
	def.primary_color = CardDefinition.CardColor.NONE
	def.number_value = 0

	var inst := state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

# -----------------------------------------------------------------
# QA-76-1: 女巫 (ABILITY_WITCH) 免素材解咒全景与非法配方打压
# -----------------------------------------------------------------
func test_qa_76_1_witch_extreme_stress_and_recipe_boundaries() -> void:
	print("  >>> [QA-76-1] 女巫 (ABILITY_WITCH) 免素材合成全景与边界打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 2001)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	# 1. 正常免素材解咒验证：河流卡牌零变化，神明诅咒解除，宝石工坊储备 -1
	var phoenix_et := state.get_eternal(&"ET_PHOENIX")
	assert_not_null(phoenix_et, "前置: 凤凰永恒者必须存在")
	phoenix_et.revive_into_shrine(0)
	state.revival_shrine.append(&"ET_PHOENIX")
	assert_equal(phoenix_et.status, EternalState.Status.REVIVED, "凤凰初始必须为 REVIVED")

	var initial_jewels: int = state.resources.jewel_count
	var initial_river_size: int = state.river_cards.size()

	var witch_card := _create_ability_card(state, cur_seat, &"QA_WITCH_1", &"ABILITY_WITCH", &"B")
	var cmd := PlayCardCommand.new(cur_seat, witch_card.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd.ability_recipe_id = RuleEngine.RECIPE_1
	cmd.ability_target_eternal_id = &"ET_PHOENIX"

	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "女巫能力卡打出必须成功: %s" % res.error_message)
	assert_true(state.vortex_cards.has(witch_card.instance_id), "女巫能力卡必须进入弃牌区 (vortex_cards)")
	assert_true(state.discard_pile.has(witch_card.instance_id), "discard_pile 门面必须同步包含女巫卡")
	assert_equal(phoenix_et.status, EternalState.Status.PURIFIED, "凤凰必须被成功解咒为 PURIFIED")
	assert_equal(state.resources.jewel_count, initial_jewels - 1, "宝石储备应精确扣除 1 颗")
	assert_true(state.used_recipes.has(RuleEngine.RECIPE_1), "配方 1 必须记录为已使用")
	assert_equal(state.river_cards.size(), initial_river_size, "核心铁律: 女巫免素材解咒河流卡牌数量绝对不变！")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量必须通过")

	# 为了测试配方拦截，向神殿加入美人鱼并保持 REVIVED 待解咒状态
	var mermaid_et := state.get_eternal(&"ET_MERMAID")
	mermaid_et.revive_into_shrine(1)
	state.revival_shrine.append(&"ET_MERMAID")
	assert_true(state.has_unpurified_eternal(), "前置: 神殿必须有待解咒永恒者")

	var cur_seat_2 := state.current_seat_id

	# 2. 边界打压 A: 企图选择配方 8 (1・5・9 奇迹合成) 坚决拒斥
	var witch_card_r8 := _create_ability_card(state, cur_seat_2, &"QA_WITCH_R8", &"ABILITY_WITCH", &"B")
	var cmd_r8 := PlayCardCommand.new(cur_seat_2, witch_card_r8.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd_r8.ability_recipe_id = RuleEngine.RECIPE_8
	var val_r8 := RuleEngine.validate_play_vortex(state, cmd_r8)
	assert_false(val_r8.is_valid, "女巫能力卡选择配方 8 必须被规则引擎拦截拒斥")
	assert_equal(val_r8.error_code, &"ERR_RECIPE_FORBIDDEN", "错误码必须为 ERR_RECIPE_FORBIDDEN")

	# 3. 边界打压 B: 企图重复选择已被使用的配方 1 坚决拒斥
	var witch_card_dup := _create_ability_card(state, cur_seat_2, &"QA_WITCH_DUP", &"ABILITY_WITCH", &"B")
	var cmd_dup := PlayCardCommand.new(cur_seat_2, witch_card_dup.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd_dup.ability_recipe_id = RuleEngine.RECIPE_1
	var val_dup := RuleEngine.validate_play_vortex(state, cmd_dup)
	assert_false(val_dup.is_valid, "女巫能力卡选择已用配方必须被拦截拒斥")
	assert_equal(val_dup.error_code, &"ERR_RECIPE_ALREADY_USED", "错误码必须为 ERR_RECIPE_ALREADY_USED")

	# 净化美人鱼，使神殿全部解咒
	mermaid_et.purify()

	# 4. 边界打压 C: 神殿无未解咒神明时的拒斥打压 (此时全部净化)
	var witch_card_no_et := _create_ability_card(state, cur_seat_2, &"QA_WITCH_NO_ET", &"ABILITY_WITCH", &"B")
	var cmd_no_et := PlayCardCommand.new(cur_seat_2, witch_card_no_et.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd_no_et.ability_recipe_id = RuleEngine.RECIPE_2
	var val_no_et := RuleEngine.validate_play_vortex(state, cmd_no_et)
	assert_false(val_no_et.is_valid, "神殿无未解咒神明时女巫能力卡打出必须被拦截拒斥")
	assert_equal(val_no_et.error_code, &"ERR_NO_UNPURIFIED_ETERNAL", "错误码必须为 ERR_NO_UNPURIFIED_ETERNAL")

	# 5. 边界打压 D: 宝石储备耗尽时的拒斥打压
	var king_et := state.get_eternal(&"ET_KING")
	king_et.revive_into_shrine(2)
	state.revival_shrine.append(&"ET_KING")
	state.resources.jewel_count = 0 # 模拟宝石用光
	var witch_card_no_j := _create_ability_card(state, cur_seat_2, &"QA_WITCH_NO_J", &"ABILITY_WITCH", &"B")
	var cmd_no_j := PlayCardCommand.new(cur_seat_2, witch_card_no_j.instance_id, PlayCardCommand.DestinationType.VORTEX)
	var val_no_j := RuleEngine.validate_play_vortex(state, cmd_no_j)
	assert_false(val_no_j.is_valid, "宝石储备为 0 时女巫能力卡必须被拦截拒斥")
	assert_equal(val_no_j.error_code, &"ERR_NO_JEWELS_LEFT", "错误码必须为 ERR_NO_JEWELS_LEFT")

	# 恢复宝石
	state.resources.jewel_count = 5

	# 6. 边界打压 E: 配方 1~7 全部被使用后的拒斥打压
	for r in AbilityResolver.RECIPES_WITHOUT_STAR:
		if not state.used_recipes.has(r):
			state.used_recipes.append(r)
	var witch_card_all_used := _create_ability_card(state, cur_seat_2, &"QA_WITCH_ALL_USED", &"ABILITY_WITCH", &"B")
	var cmd_all_used := PlayCardCommand.new(cur_seat_2, witch_card_all_used.instance_id, PlayCardCommand.DestinationType.VORTEX)
	var val_all_used := RuleEngine.validate_play_vortex(state, cmd_all_used)
	assert_false(val_all_used.is_valid, "配方 1~7 全被消耗后女巫能力卡未指定配方打出必须被拦截")
	assert_equal(val_all_used.error_code, &"ERR_NO_AVAILABLE_RECIPES", "错误码必须为 ERR_NO_AVAILABLE_RECIPES")

# -----------------------------------------------------------------
# QA-76-2: 克拉肯 (ABILITY_KRAKEN) 河流捕捞极端打压与空河防御
# -----------------------------------------------------------------
func test_qa_76_2_kraken_river_take_extreme_stress() -> void:
	print("  >>> [QA-76-2] 克拉肯 (ABILITY_KRAKEN) 河流捕捞极端打压与空河防御")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 2002)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	# 清空河流构造受控环境
	state.river_cards.clear()

	# 1. 边界打压 A: 河流完全为空时打出克拉肯卡坚决拒斥
	var kraken_card_empty := _create_ability_card(state, cur_seat, &"QA_KRAKEN_EMPTY", &"ABILITY_KRAKEN", &"C")
	var cmd_empty := PlayCardCommand.new(cur_seat, kraken_card_empty.instance_id, PlayCardCommand.DestinationType.VORTEX)
	var val_empty := RuleEngine.validate_play_vortex(state, cmd_empty)
	assert_false(val_empty.is_valid, "河流为空时克拉肯能力卡严禁使用")
	assert_equal(val_empty.error_code, &"ERR_RIVER_EMPTY", "错误码必须为 ERR_RIVER_EMPTY")

	# 2. 边界打压 B: 指定不存在于河流中的 card_id 坚决拒斥
	var c_outside := _create_number_card(state, cur_seat, CardDefinition.CardColor.BLUE, 3)
	var c_river := _create_number_card(state, cur_seat, CardDefinition.CardColor.RED, 7)
	CardZones.move_card(state, c_river.instance_id, CardInstance.Zone.RIVER)

	var kraken_card_invalid := _create_ability_card(state, cur_seat, &"QA_KRAKEN_INVALID", &"ABILITY_KRAKEN", &"C")
	var cmd_invalid := PlayCardCommand.new(cur_seat, kraken_card_invalid.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd_invalid.ability_target_cards.append(c_outside.instance_id) # 不在河流中
	var val_invalid := RuleEngine.validate_play_vortex(state, cmd_invalid)
	assert_false(val_invalid.is_valid, "指定不在河流中的卡牌必须被规则引擎拦截")
	assert_equal(val_invalid.error_code, &"ERR_TARGET_CARD_NOT_IN_RIVER", "错误码必须为 ERR_TARGET_CARD_NOT_IN_RIVER")

	# 3. 边界打压 C: 河流仅有 1 张牌时自适应捕捞 1 张，无越界崩溃
	var p_before_hand_size := state.get_player(cur_seat).hand.size()
	var cmd_one := PlayCardCommand.new(cur_seat, kraken_card_invalid.instance_id, PlayCardCommand.DestinationType.VORTEX)
	# 不显式指定目标，自适应捞取
	var res_one := engine.execute_command(cmd_one)
	assert_true(res_one.is_valid, "河流仅 1 张牌时克拉肯打出必须成功: %s" % res_one.error_message)
	assert_true(state.vortex_cards.has(kraken_card_invalid.instance_id), "克拉肯卡进入弃牌区")
	assert_true(state.get_player(cur_seat).has_card_in_hand(c_river.instance_id), "河流仅有的卡牌成功加入手牌")
	assert_true(state.river_cards.is_empty(), "河流应已被捞空")
	assert_equal(state.get_player(cur_seat).hand.size(), p_before_hand_size, "手牌净数量应不变 (打1克拉肯摸1河流)")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完备")

	# 4. 边界打压 D: 河流有 4 张牌，指定捞取 2 张
	var cur_seat_d := state.current_seat_id
	var c_r1 := _create_number_card(state, cur_seat_d, CardDefinition.CardColor.YELLOW, 1)
	var c_r2 := _create_number_card(state, cur_seat_d, CardDefinition.CardColor.PURPLE, 2)
	var c_r3 := _create_number_card(state, cur_seat_d, CardDefinition.CardColor.GREEN, 4)
	var c_r4 := _create_number_card(state, cur_seat_d, CardDefinition.CardColor.RED, 8)
	CardZones.move_card(state, c_r1.instance_id, CardInstance.Zone.RIVER)
	CardZones.move_card(state, c_r2.instance_id, CardInstance.Zone.RIVER)
	CardZones.move_card(state, c_r3.instance_id, CardInstance.Zone.RIVER)
	CardZones.move_card(state, c_r4.instance_id, CardInstance.Zone.RIVER)

	var kraken_card_2 := _create_ability_card(state, cur_seat_d, &"QA_KRAKEN_2", &"ABILITY_KRAKEN", &"C")
	var cmd_take2 := PlayCardCommand.new(cur_seat_d, kraken_card_2.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd_take2.ability_target_cards.append(c_r2.instance_id)
	cmd_take2.ability_target_cards.append(c_r4.instance_id)

	var res_take2 := engine.execute_command(cmd_take2)
	assert_true(res_take2.is_valid, "指定捞取两张河流牌必须成功: %s" % res_take2.error_message)
	assert_true(state.get_player(cur_seat_d).has_card_in_hand(c_r2.instance_id), "c_r2 成功入掌")
	assert_true(state.get_player(cur_seat_d).has_card_in_hand(c_r4.instance_id), "c_r4 成功入掌")
	assert_false(state.river_cards.has(c_r2.instance_id), "c_r2 已不在河流")
	assert_false(state.river_cards.has(c_r4.instance_id), "c_r4 已不在河流")
	assert_equal(state.river_cards.size(), 2, "河流应剩余 2 张牌")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完备")

# -----------------------------------------------------------------
# QA-76-3: 骷髅 (ABILITY_SKELETON) 心心恢复与上限溢出防卫
# -----------------------------------------------------------------
func test_qa_76_3_skeleton_heart_overflow_and_high_frequency_defense() -> void:
	print("  >>> [QA-76-3] 骷髅 (ABILITY_SKELETON) 心心恢复与上限溢出防卫打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 2003)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	# 1. 正常消耗 2 心后恢复 1 心
	state.resources.spend_heart(2)
	assert_equal(state.resources.spent_hearts, 2, "消耗 2 颗心心")
	assert_equal(state.resources.available_hearts, 1, "剩余可用心心应为 1")

	var skel_card_1 := _create_ability_card(state, cur_seat, &"QA_SKEL_1", &"ABILITY_SKELETON", &"B")
	var cmd_1 := PlayCardCommand.new(cur_seat, skel_card_1.instance_id, PlayCardCommand.DestinationType.VORTEX)
	var res_1 := engine.execute_command(cmd_1)
	assert_true(res_1.is_valid, "打出骷髅能力卡必须成功: %s" % res_1.error_message)
	assert_equal(state.resources.spent_hearts, 1, "已消耗心心数应减少至 1")
	assert_equal(state.resources.available_hearts, 2, "可用心心数应增加至 2")
	assert_true(state.vortex_cards.has(skel_card_1.instance_id), "骷髅卡必须沉入 VORTEX")

	# 2. 边界打压 A: 心心已满 (available_hearts = 3, spent_hearts = 0) 时的防溢出打压
	state.resources.restore_heart(1) # 回满到 3
	assert_equal(state.resources.available_hearts, 3, "前置心心已满")
	assert_equal(state.resources.spent_hearts, 0, "前置已消耗为 0")

	var cur_seat_2 := state.current_seat_id
	var skel_card_full := _create_ability_card(state, cur_seat_2, &"QA_SKEL_FULL", &"ABILITY_SKELETON", &"B")
	var cmd_full := PlayCardCommand.new(cur_seat_2, skel_card_full.instance_id, PlayCardCommand.DestinationType.VORTEX)
	var res_full := engine.execute_command(cmd_full)
	assert_true(res_full.is_valid, "心心已满时打出骷髅卡不应报错崩溃: %s" % res_full.error_message)
	assert_equal(state.resources.available_hearts, 3, "铁律防线: 可用心心坚决不得溢出上限 3！")
	assert_equal(state.resources.spent_hearts, 0, "已消耗心心坚决不得低于 0！")
	assert_true(state.vortex_cards.has(skel_card_full.instance_id), "骷髅卡安全沉入 VORTEX")

	# 3. 边界打压 B: 连续高速打出 5 张骷髅卡打压 (动态按当前行动席位)
	for i in range(5):
		var seat_now := state.current_seat_id
		var skel_card_loop := _create_ability_card(state, seat_now, StringName("QA_SKEL_LOOP_%d" % i), &"ABILITY_SKELETON", &"B")
		var cmd_loop := PlayCardCommand.new(seat_now, skel_card_loop.instance_id, PlayCardCommand.DestinationType.VORTEX)
		var res_loop := engine.execute_command(cmd_loop)
		assert_true(res_loop.is_valid, "第 %d 次打出骷髅卡必须成功: %s" % [i, res_loop.error_message])
		assert_equal(state.resources.available_hearts, 3, "心心数稳如磐石等于 3")

	assert_true(state.verify_state_invariants().is_valid, "状态不变量完备")

# -----------------------------------------------------------------
# QA-76-4: 美杜莎 (ABILITY_MEDUSA) 弃牌区 R 牌回收与防伪打压
# -----------------------------------------------------------------
func test_qa_76_4_medusa_vortex_rare_wild_recycle_stress() -> void:
	print("  >>> [QA-76-4] 美杜莎 (ABILITY_MEDUSA) 弃牌区 R 牌回收与防伪打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 2004)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	# 1. 正常回收 R 牌验证：弃牌区有万能神鹿 R 牌，打出美杜莎回收至河流奖励区
	var rare_card := _create_rare_wild_card(state, cur_seat)
	CardZones.move_card(state, rare_card.instance_id, CardInstance.Zone.VORTEX)
	assert_true(state.vortex_cards.has(rare_card.instance_id), "前置: R 牌处于 VORTEX")

	var initial_rare_deck_count: int = state.rare_river_deck.size()

	var medusa_card_1 := _create_ability_card(state, cur_seat, &"QA_MEDUSA_1", &"ABILITY_MEDUSA", &"C")
	var cmd_1 := PlayCardCommand.new(cur_seat, medusa_card_1.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd_1.ability_target_cards.append(rare_card.instance_id)

	var res_1 := engine.execute_command(cmd_1)
	assert_true(res_1.is_valid, "打出美杜莎能力卡回收 R 牌必须成功: %s" % res_1.error_message)
	assert_false(state.vortex_cards.has(rare_card.instance_id), "被回收的 R 牌必须已从弃牌区移出")
	assert_true(state.rare_river_deck.has(rare_card.instance_id), "被回收的 R 牌必须进入河流奖励区 (rare_river_deck)")
	assert_equal(state.rare_river_deck.size(), initial_rare_deck_count + 1, "河流奖励区牌数应 +1")
	assert_true(state.vortex_cards.has(medusa_card_1.instance_id), "美杜莎卡沉入弃牌区")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完备")

	var cur_seat_2 := state.current_seat_id

	# 2. 边界打压 A (防伪打压): 试图回收普通数字卡坚决拒斥
	var num_card := _create_number_card(state, cur_seat_2, CardDefinition.CardColor.GREEN, 4)
	CardZones.move_card(state, num_card.instance_id, CardInstance.Zone.VORTEX)
	assert_true(state.vortex_cards.has(num_card.instance_id), "前置: 数字卡处于 VORTEX")

	var medusa_card_num := _create_ability_card(state, cur_seat_2, &"QA_MEDUSA_NUM", &"ABILITY_MEDUSA", &"C")
	var cmd_num := PlayCardCommand.new(cur_seat_2, medusa_card_num.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd_num.ability_target_cards.append(num_card.instance_id)
	var val_num := RuleEngine.validate_play_vortex(state, cmd_num)
	assert_false(val_num.is_valid, "美杜莎试图回收普通数字卡必须被规则引擎拦截")
	assert_equal(val_num.error_code, &"ERR_TARGET_NOT_RARE_WILD", "错误码必须为 ERR_TARGET_NOT_RARE_WILD")

	# 3. 边界打压 B (自指攻击): 试图回收美杜莎卡本身坚决拒斥
	var medusa_card_self := _create_ability_card(state, cur_seat_2, &"QA_MEDUSA_SELF", &"ABILITY_MEDUSA", &"C")
	var cmd_self := PlayCardCommand.new(cur_seat_2, medusa_card_self.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd_self.ability_target_cards.append(medusa_card_self.instance_id) # 指定自己
	var val_self := RuleEngine.validate_play_vortex(state, cmd_self)
	assert_false(val_self.is_valid, "美杜莎试图自指回收自己必须被拦截")
	assert_equal(val_self.error_code, &"ERR_TARGET_NOT_IN_VORTEX", "错误码必须为 ERR_TARGET_NOT_IN_VORTEX")

	# 4. 边界打压 C (虚空目标): 试图回收不在 VORTEX 的卡牌坚决拒斥
	var outside_rare := _create_rare_wild_card(state, cur_seat_2)
	var cmd_outside := PlayCardCommand.new(cur_seat_2, medusa_card_self.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd_outside.ability_target_cards.append(outside_rare.instance_id)
	var val_outside := RuleEngine.validate_play_vortex(state, cmd_outside)
	assert_false(val_outside.is_valid, "指定不在弃牌区的卡牌必须被拦截")
	assert_equal(val_outside.error_code, &"ERR_TARGET_NOT_IN_VORTEX", "错误码必须为 ERR_TARGET_NOT_IN_VORTEX")

	# 5. 边界打压 D: 弃牌区无任何 R 牌时未指定目标打出，平稳容错不崩溃
	var medusa_card_empty_r := _create_ability_card(state, cur_seat_2, &"QA_MEDUSA_EMPTY_R", &"ABILITY_MEDUSA", &"C")
	var cmd_empty_r := PlayCardCommand.new(cur_seat_2, medusa_card_empty_r.instance_id, PlayCardCommand.DestinationType.VORTEX)
	var res_empty_r := engine.execute_command(cmd_empty_r)
	assert_true(res_empty_r.is_valid, "弃牌区无 R 牌时美杜莎能力卡安全执行通过")
	assert_true(state.vortex_cards.has(medusa_card_empty_r.instance_id), "美杜莎卡沉入弃牌区")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完备")

# -----------------------------------------------------------------
# QA-76-5: 米诺陶 (ABILITY_MINOTAUR) 场地置换与 Wild R 驻场打压
# -----------------------------------------------------------------
func test_qa_76_5_minotaur_swap_field_and_rare_wild_stress() -> void:
	print("  >>> [QA-76-5] 米诺陶 (ABILITY_MINOTAUR) 场地置换与 Wild R 驻场打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 2005)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	# 1. 正常置换验证：场上已有数字卡，米诺陶置换留场，原卡回手
	var placed_num := _create_number_card(state, cur_seat, CardDefinition.CardColor.RED, 6)
	CardZones.move_card(state, placed_num.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	assert_equal(state.field.get_card_at(0, 0), placed_num.instance_id, "前置: (0, 0) 插槽有牌")

	var mino_card := _create_ability_card(state, cur_seat, &"QA_MINO_1", &"ABILITY_MINOTAUR", &"C")
	var cmd_mino := PlayCardCommand.new(cur_seat, mino_card.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 0)

	var res_mino := engine.execute_command(cmd_mino)
	assert_true(res_mino.is_valid, "米诺陶置换命令必须成功执行: %s" % res_mino.error_message)
	assert_equal(state.field.get_card_at(0, 0), mino_card.instance_id, "米诺陶卡必须留场占据插槽 (0, 0)")
	assert_true(state.get_player(cur_seat).has_card_in_hand(placed_num.instance_id), "原场地卡牌必须成功退回玩家手牌")

	# 核心规则断言：米诺陶留场后必须具有万能神鹿 R 牌属性！
	var mino_inst := state.get_card(mino_card.instance_id)
	assert_not_null(mino_inst, "米诺陶卡牌实例必须有效")
	assert_true(mino_inst.is_rare_wild(), "铁律母本: 米诺陶专属能力卡驻场时必须被视作 Wild R 牌！")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完备")

	var cur_seat_2 := state.current_seat_id

	# 2. 边界打压 A: 企图置换空插槽坚决拒斥
	var mino_card_empty := _create_ability_card(state, cur_seat_2, &"QA_MINO_EMPTY", &"ABILITY_MINOTAUR", &"C")
	var val_empty := RuleEngine.validate_play_field(state, cur_seat_2, mino_card_empty.instance_id, 0, 1)
	assert_false(val_empty.is_valid, "米诺陶置换空插槽必须被拦截拒斥")
	assert_equal(val_empty.error_code, &"ERR_NO_CARD_TO_SWAP", "错误码必须为 ERR_NO_CARD_TO_SWAP")

	# 3. 边界打压 B: 企图打入弃牌区 VORTEX 坚决拒斥 (米诺陶只能在场地上置换)
	var legals := RuleEngine.get_legal_actions(state, cur_seat_2)
	for l_cmd in legals:
		if l_cmd is PlayCardCommand and l_cmd.card_instance_id == mino_card_empty.instance_id:
			assert_not_equal(l_cmd.destination, PlayCardCommand.DestinationType.VORTEX, "米诺陶绝不可生成 VORTEX 打出命令")

# -----------------------------------------------------------------
# QA-76-6: 幽灵 (ABILITY_GHOST) & 木乃伊 (ABILITY_MUMMY) 极端摸牌打压
# -----------------------------------------------------------------
func test_qa_76_6_ghost_and_mummy_deck_depletion_stress() -> void:
	print("  >>> [QA-76-6] 幽灵 & 木乃伊能力卡极端抽牌打压与牌库耗尽防崩溃")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 2006)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id

	# 1. 幽灵在牌库完全耗尽时的解算器平稳防崩溃
	for p in state.players:
		var pile_copy := p.draw_pile.duplicate()
		for cid in pile_copy:
			CardZones.move_card(state, cid, CardInstance.Zone.VORTEX)
		assert_true(p.draw_pile.is_empty(), "前置: 魔像牌库已空")

	var ghost_card := _create_ability_card(state, cur_seat, &"QA_GHOST_EMPTY", &"ABILITY_GHOST", &"B")
	var cmd_ghost := PlayCardCommand.new(cur_seat, ghost_card.instance_id, PlayCardCommand.DestinationType.VORTEX)
	# 直接调用解算器验证在牌库彻底耗尽时平稳解算，不发生下标越界崩溃
	var ok_ghost := AbilityResolver.resolve_ability(state, cmd_ghost, null)
	assert_true(ok_ghost, "牌库耗尽时幽灵能力卡解算器平稳执行通过")
	assert_true(state.vortex_cards.has(ghost_card.instance_id), "幽灵卡进入弃牌区")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完备")

	# 2. 木乃伊在牌库仅剩 1 张牌时的解算器平稳防崩溃 (需摸 3 张，但仅剩 1 张)
	var cur_seat_2 := state.current_seat_id
	var single_card := _create_number_card(state, cur_seat_2, CardDefinition.CardColor.PURPLE, 9)
	CardZones.move_card(state, single_card.instance_id, CardInstance.Zone.PLAYER_DECK, {"seat_id": cur_seat_2})
	assert_equal(state.get_player(cur_seat_2).draw_pile.size(), 1, "前置: 牌库仅剩 1 张牌")

	var mummy_card := _create_ability_card(state, cur_seat_2, &"QA_MUMMY_1", &"ABILITY_MUMMY", &"C")
	var cmd_mummy := PlayCardCommand.new(cur_seat_2, mummy_card.instance_id, PlayCardCommand.DestinationType.VORTEX)
	var res_mummy := engine.execute_command(cmd_mummy)
	assert_true(res_mummy.is_valid, "牌库不足 3 张时木乃伊能力卡打出必须成功: %s" % res_mummy.error_message)
	if state.phase == GameState.Phase.AWAITING_MUMMY_DRAW:
		var step_mummy := engine.execute_command(MummyDrawStepCommand.new(cur_seat_2, cur_seat_2))
		assert_true(step_mummy.is_valid, "木乃伊剩余 1 张牌分步抽取必须成功: %s" % step_mummy.error_message)
	assert_true(state.get_player(cur_seat_2).has_card_in_hand(single_card.instance_id), "仅剩的 1 张牌成功抽入手中")
	assert_true(state.get_player(cur_seat_2).draw_pile.is_empty(), "牌库抽尽清空")
	assert_true(state.vortex_cards.has(mummy_card.instance_id), "木乃伊卡进入弃牌区")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完备")

# -----------------------------------------------------------------
# QA-76-7: A 组专属能力卡打入弃牌区奖星核验
# -----------------------------------------------------------------
func test_qa_76_7_stage_a_abilities_vortex_gain_star() -> void:
	print("  >>> [QA-76-7] A 组专属能力卡打入弃牌区奖星核验")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_b")
	engine.initialize_stage_a(cfg, 2007)
	var state := engine.get_state()
	var cur_seat := state.current_seat_id
	state.stage_id = &"STAGE_B_SHADOW" # 模拟非关卡 A

	var initial_stars: int = state.resources.star_count

	# 打出凤凰能力卡入 VORTEX
	var phoenix_card := _create_ability_card(state, cur_seat, &"QA_PHOENIX_AB", &"ABILITY_PHOENIX", &"A")
	var cmd_p := PlayCardCommand.new(cur_seat, phoenix_card.instance_id, PlayCardCommand.DestinationType.VORTEX)
	var res_p := engine.execute_command(cmd_p)
	assert_true(res_p.is_valid, "打出 A 组能力卡必须成功")
	assert_true(state.vortex_cards.has(phoenix_card.instance_id), "能力卡沉入 VORTEX")
	assert_equal(state.resources.star_count, initial_stars + 1, "打出 A 组能力卡立即奖励 1 颗黄金星！")
	assert_true(state.verify_state_invariants().is_valid, "状态不变量完备")

# -----------------------------------------------------------------
# QA-76-8: 唯一容器守恒不变量破坏打压与 30 轮极限并发混合打牌
# -----------------------------------------------------------------
func test_qa_76_8_state_invariants_and_container_mutex_stress() -> void:
	print("  >>> [QA-76-8] 容器互斥守恒不变量与 30 轮极限混合打出打压")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 2008)
	var state := engine.get_state()

	# 铺垫神殿与河流
	var phoenix_et := state.get_eternal(&"ET_PHOENIX")
	phoenix_et.revive_into_shrine(0)
	state.revival_shrine.append(&"ET_PHOENIX")
	state.resources.jewel_count = 20

	var river_num_1 := _create_number_card(state, state.current_seat_id, CardDefinition.CardColor.RED, 1)
	var river_num_2 := _create_number_card(state, state.current_seat_id, CardDefinition.CardColor.BLUE, 2)
	CardZones.move_card(state, river_num_1.instance_id, CardInstance.Zone.RIVER)
	CardZones.move_card(state, river_num_2.instance_id, CardInstance.Zone.RIVER)

	var ability_pool: Array[StringName] = [
		&"ABILITY_SKELETON",
		&"ABILITY_GHOST",
		&"ABILITY_MUMMY"
	]

	# 循环打出 30 张能力卡 (动态匹配当前行动席位)
	for i in range(30):
		var seat_now := state.current_seat_id
		var ab_id: StringName = ability_pool[i % ability_pool.size()]
		var ab_card := _create_ability_card(state, seat_now, StringName("QA_STRESS_CARD_%d" % i), ab_id, &"B")
		var cmd := PlayCardCommand.new(seat_now, ab_card.instance_id, PlayCardCommand.DestinationType.VORTEX)

		var res := engine.execute_command(cmd)
		assert_true(res.is_valid, "第 %d 轮打出能力卡 %s 必须成功: %s" % [i, ab_id, res.error_message])

		while state.phase == GameState.Phase.AWAITING_MUMMY_DRAW:
			var target_seat: int = -1
			for p in state.players:
				if not p.draw_pile.is_empty():
					target_seat = p.seat_id
					break
			if target_seat == -1:
				break
			var step_res := engine.execute_command(MummyDrawStepCommand.new(state.pending_mummy_seat, target_seat))
			assert_true(step_res.is_valid, "第 %d 轮木乃伊分步抽牌必须成功: %s" % [i, step_res.error_message])
		if state.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION:
			var ghost_res := engine.execute_command(EndGhostDiscussionCommand.new(state.pending_ghost_seat))
			assert_true(ghost_res.is_valid, "第 %d 轮幽灵结束讨论必须成功: %s" % [i, ghost_res.error_message])

		# 核心铁律核验 1: 卡牌唯一存在于 VORTEX，严禁残留在 HAND / RIVER / FIELD
		var cid: int = ab_card.instance_id
		assert_true(state.vortex_cards.has(cid), "卡牌必须在 vortex_cards")
		assert_true(state.discard_pile.has(cid), "卡牌必须在 discard_pile 门面中")
		assert_false(state.get_player(seat_now).has_card_in_hand(cid), "严禁继续残留在手牌中！")
		assert_false(state.river_cards.has(cid), "严禁在河流中出现！")

		# 核心铁律核验 2: 全局状态唯一容器不变量
		var inv_res := state.verify_state_invariants()
		assert_true(inv_res.is_valid, "第 %d 轮打出后全局状态不变量必须 100%% 保持正常: %s" % [i, str(inv_res)])

	# 核验 discard_pile 与 vortex_cards 大小完全一致
	assert_equal(state.discard_pile.size(), state.vortex_cards.size(), "discard_pile 与 vortex_cards 尺寸完全相等")
	print("  [PASS] 30 轮极限能力卡混合打压全部通过，唯一容器不变量坚固如初！")
