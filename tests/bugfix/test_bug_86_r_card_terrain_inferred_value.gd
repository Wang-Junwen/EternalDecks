# 缺陷防回归测试：Task #86 【bug】R牌-使用逻辑错误 (P1-高)
class_name TestBug86RCardTerrainInferredValue
extends TestCase

const PlacementValidator := preload("res://scripts/core/rules/PlacementValidator.gd")
const TerrainRule := preload("res://scripts/core/rules/TerrainRule.gd")
const PlayCardCommand := preload("res://scripts/core/commands/PlayCardCommand.gd")

func _init() -> void:
	super._init("BUG-86 R牌落地数值上下文推导与地形约束防回归测试")

func run_tests() -> void:
	await test_mountain_first_slot_r_card()
	await test_mountain_r_card_subsequent_ascension()
	await test_cave_first_slot_r_card()

func _create_r_card(state: GameState, seat_id: int) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = &"RARE_DEER_WILD"
	def.card_type = CardDefinition.CardType.NUMBER
	def.rarity = CardDefinition.Rarity.RARE
	def.primary_color = CardDefinition.CardColor.NONE
	def.number_value = 0
	var inst := state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

func _create_num_card(state: GameState, seat_id: int, num: int, col: CardDefinition.CardColor) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("N_%d_%d" % [num, col])
	def.card_type = CardDefinition.CardType.NUMBER
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	var inst := state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

func test_mountain_first_slot_r_card() -> void:
	print("  >>> 子测试 1: 山脉首位打入 R 牌，推导值为 1，后置位必须接 >1，接 1 必须被坚决拦截！")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR", 42)
	engine.initialize_stage_a(cfg, 42)
	var st := engine.get_state()
	var seat: int = st.current_seat_id

	# 1. Slot 0 打入 R 牌
	st.current_seat_id = seat
	var r_card := _create_r_card(st, seat)
	var cmd0 := PlayCardCommand.new(seat, r_card.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 0)
	var res0 := engine.execute_command(cmd0)
	assert_true(res0.is_valid, "R 牌打入山脉首格必须成功")
	assert_equal(TerrainRule.get_inferred_number_at_slot(st, 0, 0), 1, "山脉首位 R 牌推导数值必须为 1")

	# 2. Slot 1 尝试打入数字 1 (红 1) -> 必须失败！
	st.current_seat_id = seat
	var card_1 := _create_num_card(st, seat, 1, CardDefinition.CardColor.RED)
	var cmd1 := PlayCardCommand.new(seat, card_1.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 1)
	var res1 := engine.execute_command(cmd1)
	assert_false(res1.is_valid, "山脉首位为 R 牌时，第二位接 1 必须被坚决拦截！")
	assert_equal(res1.error_code, &"ERR_MOUNTAIN_NOT_ASC", "错误码必须为 ERR_MOUNTAIN_NOT_ASC")

	# 3. Slot 1 尝试打入数字 2 (蓝 2) -> 必须成功！
	st.current_seat_id = seat
	var card_2 := _create_num_card(st, seat, 2, CardDefinition.CardColor.BLUE)
	var cmd2 := PlayCardCommand.new(seat, card_2.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 1)
	var res2 := engine.execute_command(cmd2)
	assert_true(res2.is_valid, "山脉首位为 R 牌时，第二位接 2 必须成功通过")

func test_mountain_r_card_subsequent_ascension() -> void:
	print("  >>> 子测试 2: 山脉已有 1, 2，第三张为 R 牌(推导为 3)，第四张接 2 必须阻断，接 4 必须通过！")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR", 100)
	engine.initialize_stage_a(cfg, 100)
	var st := engine.get_state()
	var seat: int = st.current_seat_id

	# 铺设 c0=1, c1=2
	var c0 := _create_num_card(st, seat, 1, CardDefinition.CardColor.RED)
	var c1 := _create_num_card(st, seat, 2, CardDefinition.CardColor.BLUE)
	var r_card := _create_r_card(st, seat)
	CardZones.move_card(st, c0.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	CardZones.move_card(st, c1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 1})
	CardZones.move_card(st, r_card.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 2})

	assert_equal(TerrainRule.get_inferred_number_at_slot(st, 0, 2), 3, "在 1, 2 之后打入的 R 牌推导数值必须为 3")

	# 第 4 格打入 2 (Admin 截图中的典型 Bug: R 后面接 2) -> 必须被坚决拦截！
	st.current_seat_id = seat
	var c_illegal := _create_num_card(st, seat, 2, CardDefinition.CardColor.YELLOW)
	var cmd_illegal := PlayCardCommand.new(seat, c_illegal.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 3)
	var res_illegal := engine.execute_command(cmd_illegal)
	assert_false(res_illegal.is_valid, "R 牌代表 3 时，后续绝对严禁接逆序数字 2！")
	assert_equal(res_illegal.error_code, &"ERR_MOUNTAIN_NOT_ASC", "错误码应为 ERR_MOUNTAIN_NOT_ASC")

	# 第 4 格打入 4 -> 必须成功通过！
	st.current_seat_id = seat
	var c_legal := _create_num_card(st, seat, 4, CardDefinition.CardColor.GREEN)
	var cmd_legal := PlayCardCommand.new(seat, c_legal.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 3)
	var res_legal := engine.execute_command(cmd_legal)
	assert_true(res_legal.is_valid, "R 牌代表 3 时，后续接 4 必须成功通过: %s" % res_legal.error_message)

func test_cave_first_slot_r_card() -> void:
	print("  >>> 子测试 3: 洞穴首位打入 R 牌，推导值为 9，后续接 9 必须拦截，接 8 必须通过！")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR", 200)
	engine.initialize_stage_a(cfg, 200)
	var st := engine.get_state()
	var seat: int = st.current_seat_id

	# 1. 洞穴 Slot 0 打入 R 牌
	st.current_seat_id = seat
	var r_card := _create_r_card(st, seat)
	var cmd0 := PlayCardCommand.new(seat, r_card.instance_id, PlayCardCommand.DestinationType.FIELD, 1, 0)
	var res0 := engine.execute_command(cmd0)
	assert_true(res0.is_valid, "R 牌打入洞穴首格必须成功")
	assert_equal(TerrainRule.get_inferred_number_at_slot(st, 1, 0), 9, "洞穴首位 R 牌推导数值必须为 9")

	# 2. Slot 1 尝试打入数字 9 (蓝 9) -> 必须被拦截！
	st.current_seat_id = seat
	var card_9 := _create_num_card(st, seat, 9, CardDefinition.CardColor.BLUE)
	var cmd1 := PlayCardCommand.new(seat, card_9.instance_id, PlayCardCommand.DestinationType.FIELD, 1, 1)
	var res1 := engine.execute_command(cmd1)
	assert_false(res1.is_valid, "洞穴首位为 R 牌时，第二位接 9 必须被坚决拦截！")
	assert_equal(res1.error_code, &"ERR_CAVE_NOT_DESC", "错误码必须为 ERR_CAVE_NOT_DESC")

	# 3. Slot 1 尝试打入数字 8 (黄 8) -> 必须成功通过！
	st.current_seat_id = seat
	var card_8 := _create_num_card(st, seat, 8, CardDefinition.CardColor.YELLOW)
	var cmd2 := PlayCardCommand.new(seat, card_8.instance_id, PlayCardCommand.DestinationType.FIELD, 1, 1)
	var res2 := engine.execute_command(cmd2)
	assert_true(res2.is_valid, "洞穴首位为 R 牌时，第二位接 8 必须成功通过")
