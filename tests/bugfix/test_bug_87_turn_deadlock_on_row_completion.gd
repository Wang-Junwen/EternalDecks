# 缺陷防回归测试：Task #87 [Bug] 游戏流程-出牌卡住 (P0 阻断)
class_name TestBug87TurnDeadlockOnRowCompletion
extends TestCase

const InputStateMachine := preload("res://scripts/interaction/InputStateMachine.gd")
const PlayCardCommand := preload("res://scripts/core/commands/PlayCardCommand.gd")
const ChooseRevivalEternalCommand := preload("res://scripts/core/commands/ChooseRevivalEternalCommand.gd")

func _init() -> void:
	super._init("BUG-87 满行复苏挂起态文案防冲刷与回合流转死锁防回归测试")

func run_tests() -> void:
	await test_revival_choice_feedback_guard()
	await test_revival_completion_and_hand_replenish()

func _create_card(
	state: GameState,
	seat_id: int,
	card_id: StringName,
	num: int,
	col: CardDefinition.CardColor
) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = card_id
	def.number_value = num
	def.primary_color = col
	def.rarity = CardDefinition.Rarity.COMMON
	def.card_type = CardDefinition.CardType.NUMBER
	var inst := state.create_card_instance(def, seat_id)
	CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat_id})
	return inst

func test_revival_choice_feedback_guard() -> void:
	print("  >>> 子测试 1: 验证复苏挂起态下 cancel_to_idle 坚决保护复苏引导文案，不被出牌提示冲刷")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR", 42)
	engine.initialize_stage_a(cfg, 42)

	var ism := InputStateMachine.new()
	ism.engine = engine

	var holder := [""]
	ism.feedback_updated.connect(func(msg: String, _is_warn: bool):
		holder[0] = msg
	)

	# 模拟进入 AWAITING_REVIVAL_CHOICE 挂起态
	var st := engine.get_state()
	st.phase = GameState.Phase.AWAITING_REVIVAL_CHOICE

	# 触发 cancel_to_idle
	ism.cancel_to_idle()

	assert_true("场地填满复苏" in holder[0], "复苏挂起态下 cancel_to_idle 必须保持复苏指引！当前: %s" % holder[0])
	assert_false("请点击手牌出牌" in holder[0], "复苏挂起态下绝对不得提示请点击手牌出牌！")

	# 模拟进入 AWAITING_CAMP_REWARD_TARGET
	st.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET
	ism.cancel_to_idle()
	assert_true("营地奖励" in holder[0], "营地挂起态下必须提示放置营地奖励卡！当前: %s" % holder[0])

func test_revival_completion_and_hand_replenish() -> void:
	print("  >>> 子测试 2: 验证打完最后一张手牌填满行后，提交神明复苏命令必须正确补齐手牌并流转回合")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR", 12345)
	engine.initialize_stage_a(cfg, 12345)

	var st := engine.get_state()
	var active_seat := st.current_seat_id
	var player := st.get_player(active_seat)
	assert_not_null(player, "当前玩家必须有效")

	# 铺设前 3 格
	var c0 := _create_card(st, active_seat, &"M_1", 1, CardDefinition.CardColor.RED)
	var c1 := _create_card(st, active_seat, &"M_2", 2, CardDefinition.CardColor.BLUE)
	var c2 := _create_card(st, active_seat, &"M_3", 3, CardDefinition.CardColor.GREEN)
	CardZones.move_card(st, c0.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 0})
	CardZones.move_card(st, c1.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 1})
	CardZones.move_card(st, c2.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": 2})

	# 将 player 手牌移入弃牌堆，仅保留最后 1 张有效手牌，严格维持卡牌守恒不变量
	while player.hand.size() > 1:
		var extra_id: int = player.hand[0]
		CardZones.move_card(st, extra_id, CardInstance.Zone.PLAYER_DISCARD, {"seat_id": active_seat})

	# 创建第 4 张牌放入手牌，并将手牌最后原本的那张牌也移走，确保手牌只有 c3
	var c3 := _create_card(st, active_seat, &"M_4", 5, CardDefinition.CardColor.YELLOW)
	var old_last: int = player.hand[0]
	CardZones.move_card(st, old_last, CardInstance.Zone.PLAYER_DISCARD, {"seat_id": active_seat})

	assert_equal(player.hand.size(), 1, "出牌前手牌恰好仅剩最后 1 张")

	# 打出第 4 张牌填满行
	var cmd := PlayCardCommand.new(active_seat, c3.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 3)
	var play_res := engine.execute_command(cmd)
	assert_true(play_res.is_valid, "出牌必须合法: %s (hint: %s)" % [play_res.error_message, play_res.hint_message])
	assert_equal(st.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "填满行必须挂起进入 AWAITING_REVIVAL_CHOICE")

	# 此时手牌确实被打空 (0 张)
	assert_equal(player.hand.size(), 0, "出牌后手牌被打空为 0 张")

	# 执行复苏选择命令
	var choose_cmd := ChooseRevivalEternalCommand.new(0, &"ET_PHOENIX", active_seat)
	var choose_res := engine.execute_command(choose_cmd)

	assert_true(choose_res.is_valid, "选择复苏神明必须成功: %s" % choose_res.error_message)
	assert_equal(st.phase, GameState.Phase.NORMAL, "复苏完成后阶段必须恢复为 NORMAL")
	assert_true(player.hand.size() > 0, "复苏神明牌库垫底后，手牌必须成功补齐，绝对不得停留在 0 张死锁！(当前: %d)" % player.hand.size())
