# Stage A 全流程与人数模式专项验收测试套件
# 依据：Stage_A_Game_Flow_Specification.md, BUG-004, OPT-010
# 覆盖四大验收维度：
# 1. 2人局 7 张牌库生成与抽牌
# 2. 3人局 6 宝石初始配比
# 3. 单人魔像手牌 3/2/2 分布、常驻公开推演、技能圆片抓牌扣除
# 4. 场景真实入树（add_child + await process_frame）杜绝假阳性
class_name TestStageAFlowVerification
extends TestCase

const StageRunConfig = preload("res://scripts/core/models/StageRunConfig.gd")
const GameEngine = preload("res://scripts/core/engine/GameEngine.gd")
const GameState = preload("res://scripts/core/models/GameState.gd")
const CardInstance = preload("res://scripts/core/models/CardInstance.gd")
const CardDefinition = preload("res://scripts/core/models/CardDefinition.gd")
const UseInsightCommand = preload("res://scripts/core/commands/UseInsightCommand.gd")
const BoardView = preload("res://scenes/board/BoardView.gd")

func _init() -> void:
	super._init("Stage A 全流程与人数配置专项验收测试")

func run_tests() -> void:
	test_two_player_seven_card_deck_generation_and_draw()
	test_three_player_six_jewels_configuration()
	await test_solo_golem_hand_distribution_and_insight_disc()
	await test_scene_real_tree_mount_and_lifecycle_no_false_positive()

# 辅助夹具：将节点真实挂载到全局 SceneTree，并驱动至少一帧 process_frame 触发 _ready
func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame
	return node

# 辅助夹具：安全卸载并释放节点，等待一帧垃圾回收，防止 RID 泄漏
func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

# ==============================================================================
# 维度 1: 验证 2人局 7 张牌库生成与抽牌 (SPEC 2.2 & BUG-004)
# ==============================================================================
func test_two_player_seven_card_deck_generation_and_draw() -> void:
	print("  >>> [验收项 1] 验证 2人局 7 张牌库生成、抽牌与状态不变量")
	
	var engine := GameEngine.new()
	var config := StageRunConfig.create_multiplayer(2, "STAGE_A_NATURE_STAR")
	engine.initialize_stage_a(config, 777)
	var state := engine.get_state()
	
	# 基础席位与模式断言
	assert_equal(state.player_count, 2, "2人局操控席位必须严格为 2")
	assert_equal(state.game_mode, GameState.GameMode.PASS_AND_PLAY, "2人局必须为本地多人合作模式 (PASS_AND_PLAY)")
	assert_equal(state.resources.jewel_count, 8, "2人局必须采用标准宝石版块 (8 颗宝石)")
	
	# 校验各席位 7 张牌库算法
	for i in range(2):
		var p := state.get_player(i)
		assert_not_null(p, "席位 %d 必须有效存在" % i)
		
		# 手牌起手 3 张
		assert_equal(p.hand.size(), 3, "2人局玩家 %d 起手手牌必须恰好为 3 张" % i)
		# 抽牌库剩余 4 张 (7 - 3 = 4)
		assert_equal(p.draw_pile.size(), 4, "2人局玩家 %d 牌库剩余张数必须恰好为 4 张 (总牌库 7 张 - 起手 3 张)" % i)
		assert_equal(p.discard_pile.size(), 0, "2人局玩家 %d 初始弃牌堆必须为 0" % i)
		
		# 检验名下卡牌总数
		var total_cards := p.hand.size() + p.draw_pile.size()
		assert_equal(total_cards, 7, "2人局玩家 %d 名下活跃卡牌总数必须严格等于 7 张" % i)
		
		# 检查颜色构成：主色 5 张 + 第二副颜色抽取 2 张垫底
		var primary_color_count := 0
		var secondary_color_count := 0
		var expected_primary: CardDefinition.CardColor = CardDefinition.CardColor.RED if i == 0 else CardDefinition.CardColor.BLUE
		var expected_secondary: CardDefinition.CardColor = CardDefinition.CardColor.GREEN if i == 0 else CardDefinition.CardColor.YELLOW
		
		var all_card_ids := p.hand.duplicate()
		all_card_ids.append_array(p.draw_pile)
		
		for cid in all_card_ids:
			var inst := state.get_card(cid)
			assert_not_null(inst, "卡牌实例 %d 必须存在" % cid)
			if inst.definition.primary_color == expected_primary:
				primary_color_count += 1
			elif inst.definition.primary_color == expected_secondary:
				secondary_color_count += 1
				
		assert_equal(primary_color_count, 5, "玩家 %d 必须包含 5 张专属主色卡牌" % i)
		assert_equal(secondary_color_count, 2, "玩家 %d 必须恰好包含 2 张从第二副颜色抽取的垫底牌" % i)
		
	# 验证卡牌唯一容器全局不变量
	var inv := state.verify_state_invariants()
	assert_true(inv.is_valid, "2人局 7张牌库生成后状态不变量必须保持完整: %s" % str(inv.violated_cards))

# ==============================================================================
# 维度 2: 验证 3人局 6 宝石初始配比 (SPEC 1.0 & BUG-004)
# ==============================================================================
func test_three_player_six_jewels_configuration() -> void:
	print("  >>> [验收项 2] 验证 3人局 6 宝石初始配比与 5 张牌库")
	
	var engine := GameEngine.new()
	var config := StageRunConfig.create_multiplayer(3, "STAGE_A_NATURE_STAR")
	engine.initialize_stage_a(config, 888)
	var state := engine.get_state()
	
	assert_equal(state.player_count, 3, "3人局操控席位必须为 3")
	assert_equal(state.resources.jewel_count, 6, "3人局必须采用 3 人宝石版块 (初始储备恰好为 6 颗宝石，防止牌库耗尽)")
	assert_equal(state.resources.max_jewels, 8, "宝石工坊托盘最大上限槽位为 8")
	
	for i in range(3):
		var p := state.get_player(i)
		assert_not_null(p, "席位 %d 必须存在" % i)
		assert_equal(p.hand.size(), 3, "3人局玩家 %d 起手手牌为 3 张" % i)
		assert_equal(p.draw_pile.size(), 2, "3人局玩家 %d 牌库剩余为 2 张 (总计 5 张单色起始牌)" % i)
		assert_equal(p.hand.size() + p.draw_pile.size(), 5, "3人局每位玩家名下总牌数必须为 5 张")
		
	var inv := state.verify_state_invariants()
	assert_true(inv.is_valid, "3人局必须满足全局卡牌唯一容器不变量")

# ==============================================================================
# 维度 3: 验证单人魔像手牌 3/2/2 分布与公开状态、技能圆片抓牌扣除 (SPEC 3.0 & BUG-004)
# ==============================================================================
func test_solo_golem_hand_distribution_and_insight_disc() -> void:
	print("  >>> [验收项 3] 验证单人魔像手牌 3/2/2 分布、全公开托盘与圆片抓牌")
	
	var engine := GameEngine.new()
	var config := StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR")
	engine.initialize_stage_a(config, 999)
	var state := engine.get_state()
	
	assert_equal(state.game_mode, GameState.GameMode.SOLO_GOLEMS, "模式必须为单人魔像模式 (SOLO_GOLEMS)")
	assert_equal(state.player_count, 3, "单人模式下统一管理 3 台魔像 (α, β, γ)")
	assert_equal(state.resources.jewel_count, 6, "单人魔像模式使用 3 人宝石版块 (6 颗宝石)")
	
	var golem_a := state.get_player(0)
	var golem_b := state.get_player(1)
	var golem_c := state.get_player(2)
	
	# 1. 验证手牌 3/2/2 分布
	assert_equal(golem_a.hand.size(), 3, "主要魔像 α 初始手牌必须为 3 张 (上限 3)")
	assert_equal(golem_a.draw_pile.size(), 2, "主要魔像 α 牌库剩余必须为 2 张")
	assert_equal(golem_b.hand.size(), 2, "次要魔像 β 初始手牌必须为 2 张 (上限 2)")
	assert_equal(golem_b.draw_pile.size(), 3, "次要魔像 β 牌库剩余必须为 3 张")
	assert_equal(golem_c.hand.size(), 2, "次要魔像 γ 初始手牌必须为 2 张 (上限 2)")
	assert_equal(golem_c.draw_pile.size(), 3, "次要魔像 γ 牌库剩余必须为 3 张")
	
	# 2. 验证各魔像分配 2 枚沟通圆片
	assert_equal(golem_a.insight_tokens, 2, "魔像 α 初始必须拥有 2 枚沟通圆片")
	assert_equal(golem_b.insight_tokens, 2, "魔像 β 初始必须拥有 2 枚沟通圆片")
	assert_equal(golem_c.insight_tokens, 2, "魔像 γ 初始必须拥有 2 枚沟通圆片")
	
	# 3. 验证圆片抓牌行动逻辑 (UseInsightCommand)
	var initial_cur_seat := state.current_seat_id
	var cmd_insight := UseInsightCommand.new(0)
	var res := engine.execute_command(cmd_insight)
	assert_true(res.is_valid, "魔像 α 执行圆片免费抓牌应成功通过: %s" % res.error_message)
	assert_equal(golem_a.insight_tokens, 1, "执行后魔像 α 沟通圆片应扣减为 1 枚")
	assert_equal(golem_a.hand.size(), 4, "抓牌后魔像 α 手牌数应增至 4 张")
	assert_equal(golem_a.draw_pile.size(), 1, "抓牌后魔像 α 牌库剩余应减少至 1 张")
	assert_equal(state.current_seat_id, initial_cur_seat, "免费抓牌属于非行动沟通，绝对不可推进回合轮转席位")
	
	# 再次执行第 2 次抓牌
	var res2 := engine.execute_command(UseInsightCommand.new(0))
	assert_true(res2.is_valid, "第 2 次免费抓牌应成功通过")
	assert_equal(golem_a.insight_tokens, 0, "魔像 α 沟通圆片耗尽归 0")
	assert_equal(golem_a.hand.size(), 5, "手牌数增至 5 张")
	assert_equal(golem_a.draw_pile.size(), 0, "牌库已抽空为 0 张")
	
	# 第 3 次抓牌应被规则引擎拦截 (圆片耗尽且牌库抽空)
	var res3 := engine.execute_command(UseInsightCommand.new(0))
	assert_false(res3.is_valid, "圆片耗尽后第 3 次抓牌必须被坚决拦截")
	assert_equal(res3.error_code, &"ERR_NO_INSIGHT_AVAILABLE", "错误码应为 ERR_NO_INSIGHT_AVAILABLE")
	
	# 4. 挂载真实场景树，验证手牌全公开平铺表现
	var board: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board)
	board.setup(engine)
	
	assert_true(board.solo_golems_tray.visible, "单人魔像模式下平铺托盘 solo_golems_tray 必须可见")
	assert_false(board.center_hand_area.visible, "单人魔像模式下多人中央手牌区 center_hand_area 必须隐藏")
	assert_equal(board.solo_golems_tray.get_child_count(), 3, "平铺托盘中必须包含 3 台魔像的独立展示卡片")
	
	await _unmount_and_free(board)

# ==============================================================================
# 维度 4: 场景进入真实入树 (add_child + await process_frame) 杜绝假阳性 (SPEC & BUG-002)
# ==============================================================================
func test_scene_real_tree_mount_and_lifecycle_no_false_positive() -> void:
	print("  >>> [验收项 4] 验证全 UI 场景真实入树挂载、生命周期驱动与零假阳性")
	
	var tree := Engine.get_main_loop() as SceneTree
	assert_not_null(tree, "SceneTree 必须有效存在")
	if tree == null or tree.root == null:
		return
		
	# 1. 真实挂载 TitleScreen，验证人数选择弹窗打开与关闭
	var title_scene: Node = load("res://scenes/title/TitleScreen.tscn").instantiate()
	await _mount_scene(title_scene)
	
	var pass_play_btn: Button = title_scene.get_node_or_null("VBoxContainer/PassPlayButton")
	assert_not_null(pass_play_btn, "TitleScreen 必须存在 PassPlayButton (本地多人)")
	
	# 模拟点击本地多人按钮，切出人数选择弹窗 (PlayerCountModal)
	pass_play_btn.emit_signal("pressed")
	await tree.process_frame
	
	var modal: Control = title_scene.player_count_modal
	assert_not_null(modal, "点击本地多人后必须呼出 PlayerCountModal 弹窗")
	assert_true(modal.visible, "PlayerCountModal 弹窗必须处于可见展示态")
	
	# 模拟点击 2人局按钮
	assert_not_null(modal.card_2p_btn, "弹窗中必须存在 2P 选择按钮")
	modal.card_2p_btn.emit_signal("pressed")
	await tree.process_frame
	assert_false(modal.visible, "选定人数后弹窗应自动关闭")
	
	await _unmount_and_free(title_scene)
	
	# 2. 真实挂载 StageSelectScreen，彻底验证动态自绘无崩溃 (BUG-002)
	var select_scene: StageSelectScreen = load("res://scenes/stages/StageSelectScreen.tscn").instantiate()
	await _mount_scene(select_scene)
	
	var stage_container: HBoxContainer = select_scene.stage_container
	assert_not_null(stage_container, "StageSelectScreen 必须存在 stage_container")
	assert_equal(select_scene.card_nodes.size(), 6, "StageSelectScreen.card_nodes 必须包含 6 张战役关卡卡片")
	var live_stage_cards: int = 0
	for child in stage_container.get_children():
		if child is StageCard and not child.is_queued_for_deletion():
			live_stage_cards += 1
	assert_equal(live_stage_cards, 6, "必须动态实例化并渲染 6 张战役关卡卡片 (Stage A~F 全景展台)")
	for expected_key in ["STAGE_A", "STAGE_B", "STAGE_C", "STAGE_D", "STAGE_E", "STAGE_F"]:
		assert_true(select_scene.card_nodes.has(expected_key), "StageSelectScreen.card_nodes 必须包含 %s" % expected_key)
	
	await _unmount_and_free(select_scene)
	
	# 3. 真实挂载 BoardView，验证 5 大分区完整呈现 (OPT-010)
	var engine := GameEngine.new()
	engine.initialize_stage_a(StageRunConfig.create_solo_golems())
	var board_scene: BoardView = load("res://scenes/board/BoardView.tscn").instantiate()
	await _mount_scene(board_scene)
	board_scene.setup(engine)
	
	assert_not_null(board_scene.revival_area, "顶部复苏神殿区必须存在")
	assert_not_null(board_scene.jewel_workshop, "左侧宝石工坊必须存在")
	assert_not_null(board_scene.field_board_area, "中央三行场地区必须存在")
	assert_not_null(board_scene.stage_column_area, "右侧关卡封印列必须存在")
	assert_not_null(board_scene.river_container, "底部生命之河必须存在")
	
	await _unmount_and_free(board_scene)
