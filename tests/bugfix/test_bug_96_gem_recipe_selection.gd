# 缺陷防回归测试：Task #96 [bug]宝石模块-配方判断错误
class_name TestBug96GemRecipeSelection
extends TestCase

const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super._init("BUG-96 宝石模块配方选择与已用配方过滤防回归测试")

func run_tests() -> void:
	await test_explicit_recipe_1_not_overridden_when_recipe_6_used()
	await test_auto_mode_skips_used_recipe_6_and_falls_back_to_recipe_1()
	await test_auto_mode_skips_used_recipes_5_7_8()
	await test_state_changed_recipe_key_and_workshop_highlight_and_stage2_lock()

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

func _setup_engine_with_revived_eternal(seed_val: int = 96) -> GameEngine:
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, seed_val)
	var st := engine.get_state()
	var et_keys: Array = st.eternals.keys()
	var et1_id: StringName = et_keys[0]
	var et1: EternalState = st.get_eternal(et1_id)
	et1.status = EternalState.Status.REVIVED
	st.revival_shrine.clear()
	st.revival_shrine.append(et1_id)
	return engine

func _set_hand_numbers(st: GameState, numbers: Array[int]) -> Array[int]:
	var cur_player := st.get_current_player()
	var selected_ids: Array[int] = []
	for i in range(numbers.size()):
		assert_true(i < cur_player.hand.size(), "当前玩家手牌数量必须满足测试构造需求")
		var cid: int = cur_player.hand[i]
		var inst: CardInstance = st.get_card(cid)
		var dup_def: CardDefinition = inst.definition.duplicate()
		dup_def.card_type = CardDefinition.CardType.NUMBER
		dup_def.number_value = numbers[i]
		inst.definition = dup_def
		inst.modifiers.clear()
		selected_ids.append(cid)
	return selected_ids

# 断言组 1：已用 RECIPE_6 后，手选 2 张同数字牌并显式点击 RECIPE_1（任意 2 张），不报错且成功使用 RECIPE_1
func test_explicit_recipe_1_not_overridden_when_recipe_6_used() -> void:
	print("  >>> 子测试 1: 已用 RECIPE_6 后显式点击 RECIPE_1 携带同数 2 张牌，不得被覆盖且成功合成")
	var engine := _setup_engine_with_revived_eternal(9601)
	var st := engine.get_state()
	var et1_id: StringName = st.revival_shrine[0]

	# 标记 RECIPE_6 本局已使用
	st.used_recipes = [RuleEngine.RECIPE_6]
	assert_true(st.is_recipe_used(RuleEngine.RECIPE_6), "前置条件: RECIPE_6 必须处于已使用状态")
	assert_false(st.is_recipe_used(RuleEngine.RECIPE_1), "前置条件: RECIPE_1 必须处于未使用状态")

	# 构造 2 张同数字手牌 (例如两张 4)
	var pair_ids := _set_hand_numbers(st, [4, 4])

	var sm := InputStateMachine.new(engine)

	# 模拟玩家先选 2 张同数字牌，再显式点击“任意 2 张”按钮 (RECIPE_1 / RECIPE_BASIC_2)
	sm.selected_hand_cards = pair_ids.duplicate()
	sm.selected_hand_card_id = pair_ids[-1]
	sm.start_craft_mode(RuleEngine.RECIPE_1)

	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_1, "显式点击 RECIPE_1 时绝不可被自动覆盖为 RECIPE_6")
	assert_equal(sm.selected_craft_cards.size(), 2, "应保留已选中的 2 张素材手牌")

	var exec_result := {"valid": false, "error_code": "", "recipe": &""}
	sm.action_executed.connect(func(cmd: GameCommand, res: ValidationResult):
		exec_result["valid"] = res.is_valid
		exec_result["error_code"] = res.error_code
		if cmd is CraftJewelCommand:
			exec_result["recipe"] = cmd.recipe_id
	)

	sm.confirm_craft_jewel()
	assert_true(exec_result["valid"], "显式使用 RECIPE_1 提交合成必须成功，不得报 ERR_RECIPE_ALREADY_USED")
	assert_equal(exec_result["recipe"], RuleEngine.RECIPE_1, "实际执行的合成命令配方必须为 RECIPE_1")
	assert_true(st.is_recipe_used(RuleEngine.RECIPE_1), "合成成功后 RECIPE_1 应标记为已使用")
	assert_equal(st.get_eternal(et1_id).status, EternalState.Status.PURIFIED, "目标永恒者应成功净化")

# 断言组 2：自动模式（&""）在 RECIPE_6 已用时跳过已用配方，降级选中可用配方 RECIPE_1
func test_auto_mode_skips_used_recipe_6_and_falls_back_to_recipe_1() -> void:
	print("  >>> 子测试 2: 自动模式(&\"\")在 RECIPE_6 已用时跳过并降级选中可用配方 RECIPE_1")
	var engine := _setup_engine_with_revived_eternal(9602)
	var st := engine.get_state()

	st.used_recipes = [RuleEngine.RECIPE_6]
	var pair_ids := _set_hand_numbers(st, [7, 7])

	var sm := InputStateMachine.new(engine)

	# 预选 2 张同数手牌，调用自动模式 start_craft_mode(&"")
	sm.selected_hand_cards = pair_ids.duplicate()
	sm.selected_hand_card_id = pair_ids[-1]
	sm.start_craft_mode(&"")

	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_1, "RECIPE_6 已用时自动模式必须跳过它并降级选中 RECIPE_1")
	assert_false(st.is_recipe_used(sm.selected_craft_recipe), "自动模式选中的配方绝不能是已使用配方")

# 断言组 3：其余配方（RECIPE_5 / RECIPE_7 / RECIPE_8）已使用时均不会被自动匹配重复选中
func test_auto_mode_skips_used_recipes_5_7_8() -> void:
	print("  >>> 子测试 3: RECIPE_5 / RECIPE_7 / RECIPE_8 已用时自动模式均不得重复选中")
	# 3.1 RECIPE_5 (单张 1 或 9) 已用
	var eng5 := _setup_engine_with_revived_eternal(9603)
	var st5 := eng5.get_state()
	st5.used_recipes = [RuleEngine.RECIPE_5]
	var card_1 := _set_hand_numbers(st5, [1])
	var sm5 := InputStateMachine.new(eng5)
	sm5.selected_hand_cards = card_1.duplicate()
	sm5.selected_hand_card_id = card_1[0]
	sm5.start_craft_mode(&"")
	assert_not_equal(sm5.selected_craft_recipe, RuleEngine.RECIPE_5, "RECIPE_5 已用时自动模式不得再选中 RECIPE_5")
	assert_true(st5.get_available_recipes().has(sm5.selected_craft_recipe), "RECIPE_5 已用时自动回退配方必须为有效的可用配方")

	# 3.2 RECIPE_7 (同数 3 张) 已用
	var eng7 := _setup_engine_with_revived_eternal(9604)
	var st7 := eng7.get_state()
	st7.used_recipes = [RuleEngine.RECIPE_7]
	var triple_ids := _set_hand_numbers(st7, [3, 3, 3])
	var sm7 := InputStateMachine.new(eng7)
	sm7.selected_hand_cards = triple_ids.duplicate()
	sm7.selected_hand_card_id = triple_ids[-1]
	sm7.start_craft_mode(&"")
	assert_not_equal(sm7.selected_craft_recipe, RuleEngine.RECIPE_7, "RECIPE_7 已用时自动模式不得再选中 RECIPE_7")
	assert_true(st7.get_available_recipes().has(sm7.selected_craft_recipe), "RECIPE_7 已用时自动回退配方必须为有效的可用配方")

	# 3.3 RECIPE_8 (1・5・9) 已用
	var eng8 := _setup_engine_with_revived_eternal(9605)
	var st8 := eng8.get_state()
	st8.used_recipes = [RuleEngine.RECIPE_8]
	var seq_ids := _set_hand_numbers(st8, [1, 5, 9])
	var sm8 := InputStateMachine.new(eng8)
	sm8.selected_hand_cards = seq_ids.duplicate()
	sm8.selected_hand_card_id = seq_ids[-1]
	sm8.start_craft_mode(&"")
	assert_not_equal(sm8.selected_craft_recipe, RuleEngine.RECIPE_8, "RECIPE_8 已用时自动模式不得再选中 RECIPE_8")
	assert_true(st8.get_available_recipes().has(sm8.selected_craft_recipe), "RECIPE_8 已用时自动回退配方必须为有效的可用配方")

# 断言组 4：state_changed 信号上下文键名 "recipe" 与工坊配方高亮联动 + Stage 2 锁定态防重入
func test_state_changed_recipe_key_and_workshop_highlight_and_stage2_lock() -> void:
	print("  >>> 子测试 4: state_changed 键名 \"recipe\" 与工坊高亮联调及 Stage 2 锁定态防重入")
	var engine := _setup_engine_with_revived_eternal(9606)
	var st := engine.get_state()
	# 放入 2 位永恒者以便验证 Stage 2 锁定态
	var et_keys: Array = st.eternals.keys()
	var et2_id: StringName = et_keys[1]
	st.get_eternal(et2_id).status = EternalState.Status.REVIVED
	st.revival_shrine.append(et2_id)

	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	board.setup(engine)
	await _mount_scene(board)

	var sm: InputStateMachine = board.state_machine
	var last_ctx := {"recipe": &""}
	sm.state_changed.connect(func(_st_enum: InputStateMachine.State, ctx: StateChangeContext):
		if ctx != null and ctx.recipe != &"":
			last_ctx["recipe"] = ctx.recipe
	)

	# 点击具体配方按钮 RECIPE_2，验证信号上下文与工坊按钮高亮联动
	board._on_recipe_button_pressed(RuleEngine.RECIPE_2)
	assert_equal(last_ctx["recipe"], RuleEngine.RECIPE_2, "state_changed 上下文必须通过 \"recipe\" 键发出当前激活配方")

	var btn_r2: Button = board.recipe_buttons.get(RuleEngine.RECIPE_2)
	var btn_r1: Button = board.recipe_buttons.get(RuleEngine.RECIPE_1)
	assert_not_null(btn_r2, "BoardView 必须注册 RECIPE_2 配方按钮")
	assert_not_null(btn_r1, "BoardView 必须注册 RECIPE_1 配方按钮")
	assert_equal(btn_r2.modulate, Color(1.2, 1.2, 1.0, 1.0), "激活配方 RECIPE_2 按钮必须呈现高亮 modulate")
	assert_equal(btn_r1.modulate, Color.WHITE, "非激活可用配方 RECIPE_1 按钮应保持默认白色")

	# 测试主按钮 _on_btn_craft_pressed() 走自动模式 (&"")：RECIPE_6 已用 + 预选同数 2 张牌应降级高亮 RECIPE_1
	st.used_recipes = [RuleEngine.RECIPE_6]
	var pair_ids := _set_hand_numbers(st, [6, 6])
	sm.cancel_to_idle()
	sm.selected_hand_cards = pair_ids.duplicate()
	sm.selected_hand_card_id = pair_ids[-1]
	board._on_btn_craft_pressed()
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_1, "点击制作宝石主按钮在 RECIPE_6 已用时应自动降级至 RECIPE_1")
	assert_equal(btn_r1.modulate, Color(1.2, 1.2, 1.0, 1.0), "自动降级至 RECIPE_1 后，RECIPE_1 按钮必须被正确高亮")

	# 验证 Stage 2 锁定态下调用 start_craft_mode 不得重入重置 Stage 2
	sm.confirm_craft_jewel()
	assert_equal(sm.craft_stage, 2, "多神明未选目标时提交应进入 Stage 2 锁定态")
	assert_true(sm.is_consecration_locked, "Stage 2 必须锁定 is_consecration_locked = true")

	sm.start_craft_mode(RuleEngine.RECIPE_2)
	assert_equal(sm.craft_stage, 2, "Stage 2 锁定态下禁止 start_craft_mode 重入重置回 Stage 1")
	assert_true(sm.is_consecration_locked, "Stage 2 锁定态下 is_consecration_locked 必须维持为 true")
	assert_equal(sm.selected_craft_recipe, RuleEngine.RECIPE_1, "Stage 2 锁定态下不得覆盖已锁定的配方")

	await _unmount_and_free(board)
