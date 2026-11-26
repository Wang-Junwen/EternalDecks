# 核心逻辑单测：表现层动画阻塞同步屏障契约测试 (Task #94)
class_name TestPresentationSyncCore
extends TestCase

const TestCase = preload("res://tests/framework/test_case.gd")

func _init() -> void:
	super._init("表现层动画同步屏障核心契约测试 (Task #94)")

func run_tests() -> void:
	test_default_sync_disabled_keeps_synchronous_flow()
	test_craft_jewel_blocks_and_resumes_on_ack()
	test_witch_ability_populates_purify_context()
	test_reentry_rejected_and_idempotent_ack()
	test_victory_deferred_until_presentation_ack()
	test_defeat_deferred_until_presentation_ack()
	test_revival_phase_preserved_after_presentation_ack()
	test_free_action_does_not_advance_turn_after_ack()
	test_deserialize_recovers_safely_from_awaiting_presentation()

# 1. 默认关闭同步开关，保持全同步零回归
func test_default_sync_disabled_keeps_synchronous_flow() -> void:
	print("  >>> 子测试: 默认关闭表现层同步保持全同步推进")
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_multiplayer(2)
	engine.initialize_stage_a(cfg, 9401)
	var state := engine.get_state()

	assert_false(engine.lifecycle.require_presentation_sync, "默认 require_presentation_sync 必须为 false")
	assert_false(engine.is_awaiting_presentation(), "初始状态不应处于等待表现层挂起态")

	var sync_req_count := [0]
	var turn_started_seats: Array[int] = []
	engine.get_events().presentation_sync_requested.connect(func(_sid, _ctx): sync_req_count[0] += 1)
	engine.get_events().turn_started.connect(func(seat_id, _t): turn_started_seats.append(seat_id))

	var p0 := state.get_player(0)
	var card_id: int = p0.hand[0]
	var res := engine.execute_command(PlayCardCommand.new(0, card_id, PlayCardCommand.DestinationType.RIVER))
	assert_true(res.is_valid, "常规出牌至河流必须成功")
	assert_equal(sync_req_count[0], 0, "关闭同步时不应发射 presentation_sync_requested")
	assert_equal(state.phase, GameState.Phase.NORMAL, "状态阶段应保持 NORMAL")
	assert_equal(state.current_seat_id, 1, "席位应立即同步推进至 Seat 1")
	assert_equal(turn_started_seats.size(), 1, "turn_started 应已立即同步发射")

# 2. 开启同步开关：合成宝石挂起等待回执，回执后再推进回合
func test_craft_jewel_blocks_and_resumes_on_ack() -> void:
	print("  >>> 子测试: 合成宝石触发表现层屏障挂起与匹配回执推进")
	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	var cfg := StageRunConfig.create_multiplayer(2)
	engine.initialize_stage_a(cfg, 9402)
	var state := engine.get_state()

	# 入驻凤凰于神座 0
	var phoenix := state.get_eternal(&"ET_PHOENIX")
	phoenix.revive_into_shrine(0)
	state.revival_shrine.append(&"ET_PHOENIX")

	var captured_sync := {"id": -1, "ctx": {}}
	var completed_ids: Array[int] = []
	var turn_started_seats: Array[int] = []
	engine.get_events().presentation_sync_requested.connect(func(sid: int, ctx: Dictionary):
		captured_sync["id"] = sid
		captured_sync["ctx"] = ctx
	)
	engine.get_events().presentation_sync_completed.connect(func(sid: int):
		completed_ids.append(sid)
	)
	engine.get_events().turn_started.connect(func(seat_id: int, _t: int):
		turn_started_seats.append(seat_id)
	)

	var p0 := state.get_player(0)
	var ing: Array[int] = [p0.hand[0], p0.hand[1]]
	var cmd := CraftJewelCommand.new(0, RuleEngine.RECIPE_1, ing, 0)
	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "合成宝石命令应成功执行: %s" % res.error_message)

	# 断言处于挂起态，尚未推进回合
	assert_equal(state.phase, GameState.Phase.AWAITING_PRESENTATION, "执行后必须进入 AWAITING_PRESENTATION 挂起态")
	assert_true(engine.is_awaiting_presentation(), "is_awaiting_presentation() 必须返回 true")
	assert_equal(phoenix.status, EternalState.Status.PURIFIED, "核心数据已原子落盘：凤凰已净化")
	assert_equal(state.current_seat_id, 0, "动画结束前席位不得提前推进")
	assert_equal(turn_started_seats.size(), 0, "动画结束前严禁提前发射 turn_started")

	# 校验 context 完整契约字段
	var sid: int = captured_sync["id"]
	var ctx: Dictionary = captured_sync["ctx"]
	assert_true(sid > 0, "sync_id 必须为正整数")
	assert_equal(ctx.get("sync_id", 0), sid, "context.sync_id 必须与参数一致")
	assert_equal(ctx.get("command_type", &""), &"CraftJewelCommand", "command_type 必须为 CraftJewelCommand")
	assert_equal(ctx.get("acting_seat_id", -1), 0, "acting_seat_id 必须为 0")
	assert_equal(ctx.get("purified_eternal_id", &""), &"ET_PHOENIX", "purified_eternal_id 必须为 ET_PHOENIX")
	assert_equal(ctx.get("purified_shrine_slot", -1), 0, "purified_shrine_slot 必须为 0")
	assert_equal(ctx.get("used_recipe_id", &""), RuleEngine.RECIPE_1, "used_recipe_id 必须为 RECIPE_1")
	assert_false(ctx.get("will_trigger_victory", true), "will_trigger_victory 应为 false")
	assert_false(ctx.get("will_trigger_defeat", true), "will_trigger_defeat 应为 false")
	assert_true(ctx.get("will_advance_turn", false), "will_advance_turn 应为 true")
	assert_equal(ctx.get("next_phase", -1), int(GameState.Phase.NORMAL), "next_phase 应为 NORMAL")

	# 表现层回执放行
	var ack_ok := engine.complete_presentation_sync(sid)
	assert_true(ack_ok, "匹配 sync_id 回执必须返回 true")
	assert_false(engine.is_awaiting_presentation(), "回执后不应再处于等待表现层挂起态")
	assert_equal(state.phase, GameState.Phase.NORMAL, "回执后阶段应恢复 NORMAL")
	assert_equal(completed_ids.size(), 1, "应发射 1 次 presentation_sync_completed")
	assert_equal(completed_ids[0], sid, "completed 的 sync_id 必须匹配")
	assert_equal(state.current_seat_id, 1, "回执后席位必须推进至 Seat 1")
	assert_equal(turn_started_seats.size(), 1, "回执后应发射 turn_started")
	assert_equal(turn_started_seats[0], 1, "turn_started 的席位应为 1")

# 3. 女巫能力卡免费净化：context 必须正确捕获净化目标与配方
func test_witch_ability_populates_purify_context() -> void:
	print("  >>> 子测试: 女巫能力卡免费净化填充完整同步 context")
	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	var cfg := StageRunConfig.create_solo_golems()
	engine.initialize_stage_a(cfg, 9403)
	var state := engine.get_state()

	var mermaid := state.get_eternal(&"ET_MERMAID")
	mermaid.revive_into_shrine(0)
	state.revival_shrine.append(&"ET_MERMAID")

	var def := CardDefinition.new()
	def.card_id = &"WITCH_AB_94"
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = &"ABILITY_WITCH"
	def.eternal_group = &"B"
	var witch_card := state.create_card_instance(def, 0)
	CardZones.move_card(state, witch_card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})

	var captured := {"id": -1, "ctx": {}}
	engine.get_events().presentation_sync_requested.connect(func(sid: int, ctx: Dictionary):
		captured["id"] = sid
		captured["ctx"] = ctx
	)

	var cmd := PlayCardCommand.new(0, witch_card.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd.ability_recipe_id = RuleEngine.RECIPE_2
	cmd.ability_target_eternal_id = &"ET_MERMAID"
	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "女巫能力卡应成功执行")
	var captured_ctx: Dictionary = captured["ctx"]
	assert_equal(captured_ctx.get("command_type", &""), &"PlayCardCommand", "command_type 应为 PlayCardCommand")
	assert_equal(captured_ctx.get("purified_eternal_id", &""), &"ET_MERMAID", "purified_eternal_id 应为 ET_MERMAID")
	assert_equal(captured_ctx.get("purified_shrine_slot", -1), 0, "purified_shrine_slot 应为 0")
	assert_equal(captured_ctx.get("used_recipe_id", &""), RuleEngine.RECIPE_2, "used_recipe_id 应为 RECIPE_2")
	assert_true(engine.complete_presentation_sync(captured["id"]), "放行女巫同步批次应成功")

# 4. 挂起态重入拒斥与幂等防重入校验
func test_reentry_rejected_and_idempotent_ack() -> void:
	print("  >>> 子测试: 挂起态拒斥新命令与过期 sync_id 幂等忽略")
	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	engine.initialize_stage_a(StageRunConfig.create_multiplayer(2), 9404)
	var state := engine.get_state()

	var captured_id := [-1]
	engine.get_events().presentation_sync_requested.connect(func(sid: int, _ctx: Dictionary):
		captured_id[0] = sid
	)

	var p0 := state.get_player(0)
	var res1 := engine.execute_command(PlayCardCommand.new(0, p0.hand[0], PlayCardCommand.DestinationType.RIVER))
	assert_true(res1.is_valid, "首步命令应成功进入挂起态")

	# 挂起态提交新命令必须被拒斥
	var res_reentry := engine.execute_command(PlayCardCommand.new(0, p0.hand[0], PlayCardCommand.DestinationType.RIVER))
	assert_false(res_reentry.is_valid, "挂起态提交新命令必须被拒斥")
	assert_equal(res_reentry.error_code, &"ERR_AWAITING_PRESENTATION", "错误码必须为 ERR_AWAITING_PRESENTATION")
	assert_equal(engine.get_legal_actions().size(), 0, "挂起态合法行动集必须为空")

	# 错误 sync_id 必须返回 false
	var sid: int = captured_id[0]
	assert_false(engine.complete_presentation_sync(sid + 99), "不匹配的 sync_id 必须返回 false")
	assert_false(engine.complete_presentation_sync(-1), "负数 sync_id 必须返回 false")
	assert_true(engine.is_awaiting_presentation(), "错误回执后仍应保持挂起态")

	# 正确 sync_id 首次返回 true
	assert_true(engine.complete_presentation_sync(sid), "正确 sync_id 首次调用应返回 true")
	assert_equal(state.current_seat_id, 1, "首次放行后推进至 Seat 1")

	# 重复调用同一个旧 sync_id 必须返回 false 且不重复推进席位
	assert_false(engine.complete_presentation_sync(sid), "重复提交旧 sync_id 必须幂等返回 false")
	assert_equal(state.current_seat_id, 1, "重复提交旧 sync_id 不得再次推进席位")

# 5. 终局胜利信号延迟至表现层回执后发射
func test_victory_deferred_until_presentation_ack() -> void:
	print("  >>> 子测试: 达成 4 星胜利时 game_victory 延迟至动画回执后发射")
	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 9405)
	var state := engine.get_state()

	# 预设 3 颗星，用配方 8 (1/5/9) 合成宝石直接拿星 4 触发胜利
	state.resources.gain_star(3)
	var phoenix := state.get_eternal(&"ET_PHOENIX")
	phoenix.revive_into_shrine(0)
	state.revival_shrine.append(&"ET_PHOENIX")

	var p0 := state.get_player(0)
	var ids: Array[int] = []
	for n in [1, 5, 9]:
		var d := CardDefinition.new()
		d.card_id = StringName("VIC_%d" % n)
		d.number_value = n
		d.primary_color = CardDefinition.CardColor.RED
		var inst := state.create_card_instance(d, 0)
		CardZones.move_card(state, inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})
		ids.append(inst.instance_id)

	var victory_count := [0]
	var captured := {"id": -1, "ctx": {}}
	engine.get_events().game_victory.connect(func(_r: String): victory_count[0] += 1)
	engine.get_events().presentation_sync_requested.connect(func(sid: int, ctx: Dictionary):
		captured["id"] = sid
		captured["ctx"] = ctx
	)

	var res := engine.execute_command(CraftJewelCommand.new(0, RuleEngine.RECIPE_8, ids, 0))
	assert_true(res.is_valid, "配方 8 合成宝石应成功")
	assert_true(state.is_victory, "数据层已判定胜利")
	assert_true(captured["ctx"].get("will_trigger_victory", false), "context.will_trigger_victory 必须为 true")
	assert_equal(victory_count[0], 0, "动画回执前严禁提前发射 game_victory")

	assert_true(engine.complete_presentation_sync(captured["id"]), "回执放行应成功")
	assert_equal(victory_count[0], 1, "回执放行后必须发射 1 次 game_victory")

# 6. 终局失败信号延迟至表现层回执后发射（河流满 5 张摸到游戏结束牌）
func test_defeat_deferred_until_presentation_ack() -> void:
	print("  >>> 子测试: 河流满溢翻出游戏结束牌时 game_defeat 延迟至动画回执后发射")
	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 9406)
	var state := engine.get_state()

	# 清空前面 3 张 R 牌，仅保留底层游戏结束牌
	while state.river_rare_deck.size() > 1:
		var cid: int = state.river_rare_deck[0]
		CardZones.move_card(state, cid, CardInstance.Zone.VORTEX)

	# 预先往河流放入 4 张牌
	for i in range(4):
		var d := CardDefinition.new()
		d.card_id = StringName("RIV_PRE_%d" % i)
		d.number_value = i + 1
		var c := state.create_card_instance(d)
		CardZones.move_card(state, c.instance_id, CardInstance.Zone.RIVER)

	var defeat_count := [0]
	var captured := {"id": -1, "ctx": {}}
	engine.get_events().game_defeat.connect(func(_s: int, _r: String): defeat_count[0] += 1)
	engine.get_events().presentation_sync_requested.connect(func(sid: int, ctx: Dictionary):
		captured["id"] = sid
		captured["ctx"] = ctx
	)

	var p0 := state.get_player(0)
	var res := engine.execute_command(PlayCardCommand.new(0, p0.hand[0], PlayCardCommand.DestinationType.RIVER))
	assert_true(res.is_valid, "第 5 张牌入河命令应合法执行")
	assert_true(state.is_game_over and not state.is_victory, "数据层已判定失败")
	assert_true(captured["ctx"].get("will_trigger_defeat", false), "context.will_trigger_defeat 必须为 true")
	assert_equal(defeat_count[0], 0, "动画回执前严禁提前发射 game_defeat")

	assert_true(engine.complete_presentation_sync(captured["id"]), "回执放行应成功")
	assert_equal(defeat_count[0], 1, "回执放行后必须发射 1 次 game_defeat")

# 7. 挂起态嵌套衔接：触发 AWAITING_REVIVAL_CHOICE 时，回执后应保持在复苏选择态而非轮转回合
func test_revival_phase_preserved_after_presentation_ack() -> void:
	print("  >>> 子测试: 行满触发复苏选择时，表现层回执后精准恢复 AWAITING_REVIVAL_CHOICE")
	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 9407)
	var state := engine.get_state()

	# 在第 0 行前 3 格填入万能 R 牌，让第 4 格触发复苏选择
	for s in range(3):
		var d := CardDefinition.new()
		d.card_id = StringName("FILL_R_%d" % s)
		d.card_type = CardDefinition.CardType.RARE
		var c := state.create_card_instance(d)
		CardZones.move_card(state, c.instance_id, CardInstance.Zone.FIELD, {"row": 0, "slot": s})

	# 给 Seat 0 一张万能 R 牌放到 (0, 3)
	var d4 := CardDefinition.new()
	d4.card_id = &"TRIG_R_4"
	d4.card_type = CardDefinition.CardType.RARE
	var c4 := state.create_card_instance(d4, 0)
	CardZones.move_card(state, c4.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})

	var captured := {"id": -1, "ctx": {}}
	engine.get_events().presentation_sync_requested.connect(func(sid: int, ctx: Dictionary):
		captured["id"] = sid
		captured["ctx"] = ctx
	)

	var res := engine.execute_command(PlayCardCommand.new(0, c4.instance_id, PlayCardCommand.DestinationType.FIELD, 0, 3))
	assert_true(res.is_valid, "行末槽出牌应成功")
	assert_equal(state.phase, GameState.Phase.AWAITING_PRESENTATION, "应先进入 AWAITING_PRESENTATION")
	assert_equal(captured["ctx"].get("next_phase", -1), int(GameState.Phase.AWAITING_REVIVAL_CHOICE), "next_phase 应为 AWAITING_REVIVAL_CHOICE")
	assert_false(captured["ctx"].get("will_advance_turn", true), "触发挂起态时 will_advance_turn 应为 false")

	assert_true(engine.complete_presentation_sync(captured["id"]), "放行同步批次应成功")
	assert_equal(state.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "放行后必须准确恢复为 AWAITING_REVIVAL_CHOICE")
	assert_equal(state.current_seat_id, 0, "放行后席位仍为 0，等待提交复苏选择")

# 8. 免费行动 (UseInsightCommand) 回执后不推进席位
func test_free_action_does_not_advance_turn_after_ack() -> void:
	print("  >>> 子测试: 免费行动 UseInsightCommand 同步回执后不推进席位")
	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 9408)
	var state := engine.get_state()

	var captured := {"id": -1, "ctx": {}}
	engine.get_events().presentation_sync_requested.connect(func(sid: int, ctx: Dictionary):
		captured["id"] = sid
		captured["ctx"] = ctx
	)

	var res := engine.execute_command(UseInsightCommand.new(0))
	assert_true(res.is_valid, "沟通圆片免费抽牌应成功")
	assert_false(captured["ctx"].get("will_advance_turn", true), "免费行动 will_advance_turn 必须为 false")
	assert_true(engine.complete_presentation_sync(captured["id"]), "放行同步批次应成功")
	assert_equal(state.current_seat_id, 0, "免费行动放行后席位必须保持为 0")

# 9. 读档安全回退兼容：存档处于 AWAITING_PRESENTATION 时反序列化绝不卡死
func test_deserialize_recovers_safely_from_awaiting_presentation() -> void:
	print("  >>> 子测试: GameState 读档处于 AWAITING_PRESENTATION 时安全回退")
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems(), 9409)
	var state := engine.get_state()

	# 情况 A：普通状态被序列化为 AWAITING_PRESENTATION -> 应回退 NORMAL
	state.phase = GameState.Phase.AWAITING_PRESENTATION
	var snap_normal := state.serialize()
	var restored_normal := GameState.new()
	restored_normal.deserialize(snap_normal)
	assert_equal(restored_normal.phase, GameState.Phase.NORMAL, "常规态读档应从 AWAITING_PRESENTATION 安全回退为 NORMAL")

	# 情况 B：存在待复苏上下文时 -> 应回退 AWAITING_REVIVAL_CHOICE
	state.pending_revival_row = 0
	state.pending_revival_candidates = [&"ET_PHOENIX"]
	state.pending_revival_seat = 0
	var snap_revival := state.serialize()
	var restored_revival := GameState.new()
	restored_revival.deserialize(snap_revival)
	assert_equal(restored_revival.phase, GameState.Phase.AWAITING_REVIVAL_CHOICE, "待复苏态读档应安全回退为 AWAITING_REVIVAL_CHOICE")
