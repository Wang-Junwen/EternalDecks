# Tips 轻量化与交互分级重构专项深度测试套件 (SPEC-UX-20261123-01 质检验收)
# 深度覆盖：真实手牌实例ID传参解析、原生与自定义Tooltip冲突叠罗汉、浮窗高度180px硬性上限、ResourceToken实体悬停感知、智能九宫格避让算法边界
extends "res://tests/framework/test_case.gd"

const TooltipData = preload("res://scripts/core/models/TooltipData.gd")
const UniversalHoverTooltip = preload("res://scenes/ui/UniversalHoverTooltip.gd")
const BoardView = preload("res://scenes/board/BoardView.gd")
const ResourceToken = preload("res://scenes/components/ResourceToken.gd")

func _init() -> void:
	super("Tips 轻量化与交互分级重构专项深度测试")

func run_tests() -> void:
	print("=================================================================")
	print("【Tips 轻量化与交互分级重构专项深度测试套件】")
	print("=================================================================")
	test_recipe_real_game_hand_instance_id_resolution()
	test_recipe_button_native_tooltip_double_layer_conflict()
	test_resource_token_hover_tooltip_responsiveness()
	await test_tooltip_height_hard_cap_180px()
	test_smart_quadrant_position_bounds_and_safety()
	test_bug030_recipe_names_and_rules_master_fidelity()

# 辅助夹具：挂载节点到 SceneTree
func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame
	return node

# 辅助夹具：卸载节点
func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.queue_free()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame

func _create_card(id: int, num: int, color: CardDefinition.CardColor) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("DEF_%d" % id)
	def.card_type = CardDefinition.CardType.NUMBER
	def.number_value = num
	def.primary_color = color
	var inst := CardInstance.new(id, def, 0)
	inst.current_zone = CardInstance.Zone.PLAYER_HAND
	return inst

# ==============================================================================
# 1. 真实游戏真实手牌实例 ID 传参解析深度质检 (重大缺陷挖掘)
# ==============================================================================
func test_recipe_real_game_hand_instance_id_resolution() -> void:
	print("  >>> 子测试 1: 真实对局手牌 (包含卡牌实例对象与实例ID) 传参解析断言")

	var engine := GameEngine.new()
	var state: GameState = engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 42)

	# 场景 A: 玩家真实手牌为 CardInstance 对象数组
	# 构造 3 张真实卡牌：红 1, 红 5, 红 9
	var c1 := _create_card(101, 1, CardDefinition.CardColor.RED)
	var c2 := _create_card(102, 5, CardDefinition.CardColor.RED)
	var c3 := _create_card(103, 9, CardDefinition.CardColor.RED)
	state.card_instances[101] = c1
	state.card_instances[102] = c2
	state.card_instances[103] = c3

	var p0 := state.get_player(0)
	p0.hand = [101, 102, 103]

	# 传入 CardInstance 数组
	var res_cards_r5 := TooltipData.build_recipe_tooltip_data(5, [c1, c2, c3])
	assert_equal(res_cards_r5.tag_text, "[可合成]", "传入 CardInstance 数组时配方 5 (拥有红1) 必须能正确识别为[可合成]")

	var res_cards_r8 := TooltipData.build_recipe_tooltip_data(8, [c1, c2, c3])
	assert_equal(res_cards_r8.tag_text, "[可合成]", "传入 CardInstance 数组时配方 8 (拥有1/5/9) 必须能正确识别为[可合成]")

	# 场景 B: 真实游戏运行时，BoardView._on_recipe_btn_hovered 传入的是 p_state.hand (即 Array[int] 实例ID)
	# 校验在真实手牌 ID 数组输入下，Tips 逻辑是否能正确透视手牌，而不是把实例ID(101)当成卡牌点数导致颜色全丢与点数错乱
	var res_ids_r5 := TooltipData.build_recipe_tooltip_data(5, p0.hand)
	assert_equal(res_ids_r5.tag_text, "[可合成]", "【BUG 曝光】真实游戏对局中传入手牌实例ID [101, 102, 103] 时，配方 5 必须能识别真实点数红1为[可合成]，严禁因类型错把实例ID当数值而失效")

	var res_ids_r8 := TooltipData.build_recipe_tooltip_data(8, p0.hand)
	assert_equal(res_ids_r8.tag_text, "[可合成]", "【BUG 曝光】真实游戏对局中传入手牌实例ID [101, 102, 103] 时，配方 8 必须能识别真实1/5/9为[可合成]，严禁虚假提示素材不足")

# ==============================================================================
# 2. 配方按钮原生黑框与自定义大金框“叠罗汉”冲突质检 (SPEC 核心病灶 1)
# ==============================================================================
func test_recipe_button_native_tooltip_double_layer_conflict() -> void:
	print("  >>> 子测试 2: 配方按钮原生 Tooltip 抑制与叠罗汉冲突排查")

	var board_scene = load("res://scenes/board/BoardView.tscn")
	assert_not_null(board_scene, "BoardView.tscn 必须能够成功加载")
	var board: BoardView = board_scene.instantiate()

	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 123)
	board.setup(engine)

	# 依据 SPEC-UX-20261123-01 核心病灶 1 与全局设计规约：
	# “在所有已接入富文本悬停的组件中，彻底阻断引擎渲染原生黑底小框，杜绝双重提示叠罗汉”
	# 检查 board.recipe_buttons 中的配方按钮是否残留原生 tooltip_text 或未抑制
	for r_id in board.recipe_buttons:
		var btn: Button = board.recipe_buttons[r_id]
		if btn:
			# 如果设置了 tooltip_text，且没有通过自定义脚本重写 _make_custom_tooltip 抑制，Godot 原生小黑框将与 UniversalHoverTooltip 同时弹出叠罗汉
			var has_custom_suppression: bool = btn.has_method("_make_custom_tooltip")
			var is_tooltip_text_empty: bool = btn.tooltip_text.is_empty()
			var is_suppressed: bool = is_tooltip_text_empty or has_custom_suppression
			assert_true(is_suppressed, "【BUG 曝光】配方按钮 %s 必须清空原生 tooltip_text 或重写 _make_custom_tooltip 抑制原生黑框，杜绝与大金框叠罗汉 (当前 tooltip_text: '%s', has_custom: %s)" % [str(r_id), btn.tooltip_text, str(has_custom_suppression)])

	board.free()

# ==============================================================================
# 3. ResourceToken 实体代币悬停响应断言
# ==============================================================================
func test_resource_token_hover_tooltip_responsiveness() -> void:
	print("  >>> 子测试 3: ResourceToken 实体心心/星星代币悬停交互响应验证")

	var board_scene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate()
	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 456)
	board.setup(engine)

	# 检查心心代币实体节点 (heart_token_nodes) 是否能够响应悬停展示 Tooltip
	# 修复前：ResourceToken 内部加了 _make_custom_tooltip 抑制了原生小黑框，
	# 但 BoardView 仅监听了 heart_count_label，未对 heart_token_nodes 建立任何 hover 连接，导致玩家悬停在实体心心上没有任何反馈
	for i in range(board.heart_token_nodes.size()):
		var tok: ResourceToken = board.heart_token_nodes[i]
		assert_not_null(tok, "心心代币节点 %d 不能为空" % i)
		# 验证实体代币是否有有效的悬停感知能力 (mouse_entered 必须连接到悬停处理，或者 mouse_filter 必须为 PASS 向上冒泡)
		var has_hover_connection: bool = tok.mouse_entered.is_connected(board._on_heart_hovered)
		var allows_bubbling: bool = (tok.mouse_filter == Control.MOUSE_FILTER_PASS)
		assert_true(has_hover_connection or allows_bubbling, "【BUG 曝光】实体心心代币 %d 必须能够触发悬停检视 (已连接 _on_heart_hovered 或允许事件冒泡)" % i)

	board.free()

# ==============================================================================
# 4. Tooltip 尺寸硬性上限 (不超过 180px) 深度真实渲染断言
# ==============================================================================
func test_tooltip_height_hard_cap_180px() -> void:
	print("  >>> 子测试 4: Tooltip 浮窗尺寸硬性约束 (高度 <= 180px, 宽度 240~270px) 真实渲染检验")

	var tooltip_scene = load("res://scenes/ui/UniversalHoverTooltip.tscn")
	assert_not_null(tooltip_scene, "UniversalHoverTooltip.tscn 必须成功加载")
	var tooltip: UniversalHoverTooltip = tooltip_scene.instantiate()
	await _mount_scene(tooltip)

	var tree := Engine.get_main_loop() as SceneTree

	# 测试 1: 永恒者复苏入驻态 (Section 1 专属牌库 + Section 2 场地诅咒 + Section 3 专属能力卡)
	var et_data := TooltipData.build_eternal_tooltip_data("A-1")
	tooltip.display(et_data, Vector2(500, 300))
	await tree.process_frame
	await tree.process_frame

	print("    - 永恒者 A-1 浮窗尺寸: 宽 %.1f px, 高 %.1f px" % [tooltip.size.x, tooltip.size.y])
	assert_true(tooltip.size.x >= UniversalHoverTooltip.MIN_WIDTH and tooltip.size.x <= UniversalHoverTooltip.MAX_WIDTH + 10.0, "永恒者浮窗宽度必须在 240px ~ 270px 规范区间内 (实际: %.1f)" % tooltip.size.x)
	assert_true(tooltip.size.y <= 180.0, "【BUG 曝光】根据 SPEC-UX-20261123-01 规范第 2.1 节，永恒者 Hover 浮窗高度严禁超过 180px！(实际: %.1f px)" % tooltip.size.y)

	# 测试 2: 黄金星进度透视 (6 大途径)
	var star_data := TooltipData.build_star_tooltip_data(1, 4, [0])
	tooltip.display(star_data, Vector2(500, 300))
	await tree.process_frame
	await tree.process_frame

	print("    - 黄金星星进度浮窗尺寸: 宽 %.1f px, 高 %.1f px" % [tooltip.size.x, tooltip.size.y])
	assert_true(tooltip.size.y <= 180.0, "【BUG 曝光】黄金星星全途径 Hover 浮窗高度严禁超过 180px！(实际: %.1f px)" % tooltip.size.y)

	# 测试 3: 配方 8 (1・5・9 奇迹) 浮窗
	var r8_data := TooltipData.build_recipe_tooltip_data(8, [])
	tooltip.display(r8_data, Vector2(500, 300))
	await tree.process_frame
	await tree.process_frame

	print("    - 配方 8 浮窗尺寸: 宽 %.1f px, 高 %.1f px" % [tooltip.size.x, tooltip.size.y])
	assert_true(tooltip.size.y <= 180.0, "配方 8 Hover 浮窗高度严禁超过 180px！(实际: %.1f px)" % tooltip.size.y)

	await _unmount_and_free(tooltip)

# ==============================================================================
# 5. 智能九宫格动态避让算法安全性与数学边界断言
# ==============================================================================
func test_smart_quadrant_position_bounds_and_safety() -> void:
	print("  >>> 子测试 5: calculate_smart_quadrant_position 象限避让与视口边界安全断言")

	var vp := Vector2(1920, 1080)
	var sz := Vector2(260, 150)

	# 1. 象限 A: 左侧工坊极端位置 (x = 5, y = 5)
	var pos_a := UniversalHoverTooltip.calculate_smart_quadrant_position(Vector2(5, 5), sz, vp)
	assert_true(pos_a.x >= UniversalHoverTooltip.SCREEN_MARGIN, "象限 A 极左边界 X 严禁小于屏幕边距 10px (实际: %.1f)" % pos_a.x)
	assert_true(pos_a.y >= UniversalHoverTooltip.SCREEN_MARGIN, "象限 A 极上边界 Y 严禁小于屏幕边距 10px (实际: %.1f)" % pos_a.y)

	# 2. 象限 B: 顶部神座右侧边缘位置 (x = 1910, y = 10)
	var pos_b := UniversalHoverTooltip.calculate_smart_quadrant_position(Vector2(1910, 10), sz, vp)
	assert_true(pos_b.x + sz.x <= vp.x - UniversalHoverTooltip.SCREEN_MARGIN + 0.1, "象限 B 极右上角浮窗右边缘严禁突破屏幕边界 1910px (实际: %.1f)" % (pos_b.x + sz.x))
	assert_true(pos_b.y >= UniversalHoverTooltip.SCREEN_MARGIN, "象限 B 顶部浮窗 Y 坐标必须大于等于边距 (实际: %.1f)" % pos_b.y)

	# 3. 象限 C: 底部资源区边缘位置 (x = 1900, y = 1050)
	var pos_c := UniversalHoverTooltip.calculate_smart_quadrant_position(Vector2(1900, 1050), sz, vp)
	assert_true(pos_c.y + sz.y <= vp.y - UniversalHoverTooltip.SCREEN_MARGIN + 0.1, "象限 C 极右下角浮窗下边缘严禁突破屏幕底边 1070px (实际: %.1f)" % (pos_c.y + sz.y))
	assert_true(pos_c.x + sz.x <= vp.x - UniversalHoverTooltip.SCREEN_MARGIN + 0.1, "象限 C 极右下角浮窗右边缘严禁突破屏幕右边 1910px (实际: %.1f)" % (pos_c.x + sz.x))

# ==============================================================================
# 6. BUG-030 专项回归测试：宝石工坊 8 大配方标题与描述母本契约深度核验
# ==============================================================================
func test_bug030_recipe_names_and_rules_master_fidelity() -> void:
	print("  >>> 子测试 6: 【BUG-030】宝石工坊 8 大配方标题与描述母本契约核验 (杜绝顺子与和为10伪配方)")

	var board_scene = load("res://scenes/board/BoardView.tscn")
	assert_not_null(board_scene, "BoardView.tscn 必须成功加载")
	var board: BoardView = board_scene.instantiate()
	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 789)
	board.setup(engine)

	# 1. 验证配方 5 (官方母本法定规则：一张数字为 1 或 9 的卡牌，绝非顺子 3 张)
	var btn_r5: Button = board.recipe_buttons.get(RuleEngine.RECIPE_5, null)
	assert_not_null(btn_r5, "配方 5 按钮必须存在")
	print("    - 当前配方 5 按钮文本: '%s'" % btn_r5.text)
	print("    - 当前配方 5 原生Tooltip: '%s'" % btn_r5.tooltip_text)
	assert_false(btn_r5.text.contains("顺子"), "【BUG-030 曝光】配方 5 按钮文本严禁捏造为'顺子 3 张'！(当前实际文本: '%s')" % btn_r5.text)
	assert_true(btn_r5.text.contains("1") and btn_r5.text.contains("9"), "【BUG-030 曝光】配方 5 按钮文本必须准确遵照官方母本说明为包含'1或9' (当前实际: '%s')" % btn_r5.text)
	assert_false(btn_r5.tooltip_text.contains("连续数字"), "【BUG-030 曝光】配方 5 说明严禁描述为'3张连续数字' (当前说明: '%s')" % btn_r5.tooltip_text)
	assert_true(btn_r5.tooltip_text.contains("1") and btn_r5.tooltip_text.contains("9"), "【BUG-030 曝光】配方 5 说明必须包含'1 或 9' (当前说明: '%s')" % btn_r5.tooltip_text)

	# 2. 验证配方 7 (官方母本法定规则：三张相同数字的卡牌，绝非和为 10)
	var btn_r7: Button = board.recipe_buttons.get(RuleEngine.RECIPE_7, null)
	assert_not_null(btn_r7, "配方 7 按钮必须存在")
	print("    - 当前配方 7 按钮文本: '%s'" % btn_r7.text)
	print("    - 当前配方 7 原生Tooltip: '%s'" % btn_r7.tooltip_text)
	assert_false(btn_r7.text.contains("和为 10") or btn_r7.text.contains("和为10"), "【BUG-030 曝光】配方 7 按钮文本严禁捏造为'和为 10'！(当前实际文本: '%s')" % btn_r7.text)
	assert_true(btn_r7.text.contains("同数 3") or btn_r7.text.contains("3 张相同") or btn_r7.text.contains("同数字"), "【BUG-030 曝光】配方 7 按钮文本必须准确遵照官方母本说明为'同数 3 张' (当前实际: '%s')" % btn_r7.text)
	assert_false(btn_r7.tooltip_text.contains("点数之和严格为 10") or btn_r7.tooltip_text.contains("和严格为 10"), "【BUG-030 曝光】配方 7 说明严禁描述为'点数之和严格为 10' (当前说明: '%s')" % btn_r7.tooltip_text)
	assert_true(btn_r7.tooltip_text.contains("相同数字") or btn_r7.tooltip_text.contains("相同数值"), "【BUG-030 曝光】配方 7 说明必须包含'相同数字' (当前说明: '%s')" % btn_r7.tooltip_text)

	board.free()
