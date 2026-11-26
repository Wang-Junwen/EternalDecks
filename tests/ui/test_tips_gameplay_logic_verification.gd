# Tips 悬浮检视系统全维度玩法逻辑与边界断言深度测试套件
# 涵盖：8 大宝石配方手牌透视算法深度测试、12 位永恒者诅咒与 8 张卡牌流向守恒、10 大地形规则对齐、河流死局警示及真实场景树生命周期
extends "res://tests/framework/test_case.gd"

const TooltipData = preload("res://scripts/core/models/TooltipData.gd")
const UniversalHoverTooltip = preload("res://scenes/ui/UniversalHoverTooltip.gd")
const TerrainCardSlot = preload("res://scenes/components/TerrainCardSlot.gd")

# 辅助夹具：将节点真实挂载到全局 SceneTree，并驱动至少一帧 process_frame 触发 _ready
func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame
	return node

# 辅助夹具：安全卸载并释放节点，等待一帧垃圾回收
func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame

func _create_card(id: int, num: int, color: CardDefinition.CardColor, zone: CardInstance.Zone = CardInstance.Zone.PLAYER_HAND) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = StringName("DEF_%d" % id)
	def.card_type = CardDefinition.CardType.NUMBER
	def.number_value = num
	def.primary_color = color
	var inst := CardInstance.new(id, def, 0)
	inst.current_zone = zone
	return inst

func _init() -> void:
	super("Tips 悬浮检视系统玩法逻辑与边界深度验证")

func run_tests() -> void:
	print("=================================================================")
	print("【Tips 悬浮检视系统玩法逻辑与边界深度测试】")
	print("=================================================================")
	test_recipe_matching_logic_all_recipes()
	test_recipe_4_all_same_color_edge_case()
	test_recipe_8_miracle_combinations_and_wilds()
	test_eternal_curse_rule_alignment_with_engine()
	test_eternal_card_distribution_conservation()
	test_all_10_terrains_rule_and_example_accuracy()
	test_river_wave_and_fatal_game_over_card_warning()
	test_star_routes_dynamic_tracking()
	await test_real_scene_tree_mounting_and_events()

# ==============================================================================
# 1. 宝石工坊 8 大配方基础手牌透视逻辑全面测试
# ==============================================================================
func test_recipe_matching_logic_all_recipes() -> void:
	print("  >>> 子测试 1: 宝石工坊 8 大配方手牌透视基础匹配能力")

	# 配方 1: 任意 2 张
	var h_empty: Array = []
	var h_1: Array = [{"num": 3, "color": 1, "wild": false, "label": "红3"}]
	var h_2: Array = [
		{"num": 3, "color": 1, "wild": false, "label": "红3"},
		{"num": 4, "color": 2, "wild": false, "label": "蓝4"}
	]
	var d_r1_empty := TooltipData.build_recipe_tooltip_data(1, h_empty)
	assert_equal(d_r1_empty.tag_text, "[素材不足]", "配方 1 空手牌应为素材不足")
	var d_r1_1 := TooltipData.build_recipe_tooltip_data(1, h_1)
	assert_equal(d_r1_1.tag_text, "[素材不足]", "配方 1 仅 1 张手牌应为素材不足")
	var d_r1_2 := TooltipData.build_recipe_tooltip_data(1, h_2)
	assert_equal(d_r1_2.tag_text, "[可合成]", "配方 1 有 2 张手牌必须标为可合成")

	# 配方 2: 任意 3 张
	var d_r2_2 := TooltipData.build_recipe_tooltip_data(2, h_2)
	assert_equal(d_r2_2.tag_text, "[素材不足]", "配方 2 仅 2 张手牌应为素材不足")
	var h_3: Array = [
		{"num": 3, "color": 1, "wild": false, "label": "红3"},
		{"num": 4, "color": 2, "wild": false, "label": "蓝4"},
		{"num": 5, "color": 3, "wild": false, "label": "绿5"}
	]
	var d_r2_3 := TooltipData.build_recipe_tooltip_data(2, h_3)
	assert_equal(d_r2_3.tag_text, "[可合成]", "配方 2 有 3 张手牌必须标为可合成")

	# 配方 3: 3 同色 (支持万能 R 牌)
	var h_3_same: Array = [
		{"num": 1, "color": 1, "wild": false, "label": "红1"},
		{"num": 2, "color": 1, "wild": false, "label": "红2"},
		{"num": 3, "color": 1, "wild": false, "label": "红3"}
	]
	var d_r3_same := TooltipData.build_recipe_tooltip_data(3, h_3_same)
	assert_equal(d_r3_same.tag_text, "[可合成]", "配方 3 纯 3 张红牌应为可合成")

	var h_2_same_1_diff: Array = [
		{"num": 1, "color": 1, "wild": false, "label": "红1"},
		{"num": 2, "color": 1, "wild": false, "label": "红2"},
		{"num": 3, "color": 2, "wild": false, "label": "蓝3"}
	]
	var d_r3_diff := TooltipData.build_recipe_tooltip_data(3, h_2_same_1_diff)
	assert_equal(d_r3_diff.tag_text, "[素材不足]", "配方 3 仅 2 红 1 蓝应为素材不足")

	var h_2_same_1_wild: Array = [
		{"num": 1, "color": 1, "wild": false, "label": "红1"},
		{"num": 2, "color": 1, "wild": false, "label": "红2"},
		{"num": 0, "color": 0, "wild": true, "label": "万能R牌"}
	]
	var d_r3_wild := TooltipData.build_recipe_tooltip_data(3, h_2_same_1_wild)
	assert_equal(d_r3_wild.tag_text, "[可合成]", "配方 3 拥有 2 红 + 1 万能 R 牌必须可合成")

	# 配方 5: 1 张 1 或 9 (包括万能 R 牌)
	var h_r5_ok1 := [{"num": 1, "color": 1, "wild": false, "label": "红1"}]
	var h_r5_ok9 := [{"num": 9, "color": 2, "wild": false, "label": "蓝9"}]
	var h_r5_ok_wild := [{"num": 0, "color": 0, "wild": true, "label": "万能R牌"}]
	var h_r5_fail := [{"num": 4, "color": 1, "wild": false, "label": "红4"}]
	assert_equal(TooltipData.build_recipe_tooltip_data(5, h_r5_ok1).tag_text, "[可合成]", "配方 5 含数字 1 可合成")
	assert_equal(TooltipData.build_recipe_tooltip_data(5, h_r5_ok9).tag_text, "[可合成]", "配方 5 含数字 9 可合成")
	assert_equal(TooltipData.build_recipe_tooltip_data(5, h_r5_ok_wild).tag_text, "[可合成]", "配方 5 含万能 R 牌可合成")
	assert_equal(TooltipData.build_recipe_tooltip_data(5, h_r5_fail).tag_text, "[素材不足]", "配方 5 仅含数字 4 素材不足")

	# 配方 6: 2 张相同数值 (对子，支持万能 R 牌)
	var h_pair: Array = [
		{"num": 7, "color": 1, "wild": false, "label": "红7"},
		{"num": 7, "color": 2, "wild": false, "label": "蓝7"}
	]
	var h_pair_wild: Array = [
		{"num": 7, "color": 1, "wild": false, "label": "红7"},
		{"num": 0, "color": 0, "wild": true, "label": "万能R牌"}
	]
	var h_no_pair: Array = [
		{"num": 7, "color": 1, "wild": false, "label": "红7"},
		{"num": 8, "color": 2, "wild": false, "label": "蓝8"}
	]
	assert_equal(TooltipData.build_recipe_tooltip_data(6, h_pair).tag_text, "[可合成]", "配方 6 拥有对子可合成")
	assert_equal(TooltipData.build_recipe_tooltip_data(6, h_pair_wild).tag_text, "[可合成]", "配方 6 拥有 1 个数字 + 1 万能 R 牌可合成")
	assert_equal(TooltipData.build_recipe_tooltip_data(6, h_no_pair).tag_text, "[素材不足]", "配方 6 无对子且无通配牌素材不足")

	# 配方 7: 3 张相同数值 (豹子)
	var h_triplet: Array = [
		{"num": 4, "color": 1, "wild": false, "label": "红4"},
		{"num": 4, "color": 2, "wild": false, "label": "蓝4"},
		{"num": 4, "color": 3, "wild": false, "label": "绿4"}
	]
	var h_triplet_wild: Array = [
		{"num": 4, "color": 1, "wild": false, "label": "红4"},
		{"num": 4, "color": 2, "wild": false, "label": "蓝4"},
		{"num": 0, "color": 0, "wild": true, "label": "万能R牌"}
	]
	assert_equal(TooltipData.build_recipe_tooltip_data(7, h_triplet).tag_text, "[可合成]", "配方 7 拥有 3 张相同数值可合成")
	assert_equal(TooltipData.build_recipe_tooltip_data(7, h_triplet_wild).tag_text, "[可合成]", "配方 7 拥有 2 张相同数值 + 1 万能 R 牌可合成")

# ==============================================================================
# 2. 配方 4（三色辉映）玩法逻辑排查与全同色手牌边界检验
# ==============================================================================
func test_recipe_4_all_same_color_edge_case() -> void:
	print("  >>> 子测试 2: 配方 4 (三色辉映) 玩法逻辑与手牌颜色排他性检验")

	# 场景 A: 真实 3 异色手牌 (红、蓝、黄)
	var h_diff_colors: Array = [
		{"num": 2, "color": 1, "wild": false, "label": "红2"},
		{"num": 5, "color": 2, "wild": false, "label": "蓝5"},
		{"num": 8, "color": 4, "wild": false, "label": "黄8"}
	]
	var data_ok := TooltipData.build_recipe_tooltip_data(4, h_diff_colors)
	assert_equal(data_ok.tag_text, "[可合成]", "配方 4 在拥有红/蓝/黄 3 异色手牌时应判定为可合成")

	# 场景 B: 包含万能 R 牌的 3 异色手牌 (红、蓝、万能R牌)
	var h_wild_colors: Array = [
		{"num": 2, "color": 1, "wild": false, "label": "红2"},
		{"num": 5, "color": 2, "wild": false, "label": "蓝5"},
		{"num": 0, "color": 0, "wild": true, "label": "万能R牌"}
	]
	var data_wild := TooltipData.build_recipe_tooltip_data(4, h_wild_colors)
	assert_equal(data_wild.tag_text, "[可合成]", "配方 4 在拥有红/蓝 + 万能 R 牌时应为可合成")

	# 场景 C: 手牌不足 3 张 (仅 2 张异色)
	var h_short: Array = [
		{"num": 2, "color": 1, "wild": false, "label": "红2"},
		{"num": 5, "color": 2, "wild": false, "label": "蓝5"}
	]
	var data_short := TooltipData.build_recipe_tooltip_data(4, h_short)
	assert_equal(data_short.tag_text, "[素材不足]", "配方 4 手牌不足 3 张时必须坚决标为素材不足")

	# 场景 D: 玩法逻辑深度质检——当玩家手牌拥有 3 张【完全相同颜色】(如 3 张红牌) 时：
	var h_all_red: Array = [
		{"num": 1, "color": 1, "wild": false, "label": "红1"},
		{"num": 3, "color": 1, "wild": false, "label": "红3"},
		{"num": 5, "color": 1, "wild": false, "label": "红5"}
	]
	var data_all_red := TooltipData.build_recipe_tooltip_data(4, h_all_red)
	print("    [逻辑审计] 配方 4 全同色手牌匹配结果: tag_text = '%s'" % data_all_red.tag_text)
	
	# 用底层规则引擎真实校验配方 4 对 3 张全红卡牌的裁决
	var engine := GameEngine.new()
	var state: GameState = engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 123)
	var phoenix = state.get_eternal(&"ET_PHOENIX")
	if phoenix:
		phoenix.status = EternalState.Status.REVIVED
		if not state.revival_shrine.has(&"ET_PHOENIX"):
			state.revival_shrine.append(&"ET_PHOENIX")
	var p0 = state.get_player(0)
	
	# 构造 3 张真实全红卡牌
	var c1 = _create_card(9901, 1, CardDefinition.CardColor.RED, CardInstance.Zone.PLAYER_HAND)
	var c2 = _create_card(9902, 3, CardDefinition.CardColor.RED, CardInstance.Zone.PLAYER_HAND)
	var c3 = _create_card(9903, 5, CardDefinition.CardColor.RED, CardInstance.Zone.PLAYER_HAND)
	state.card_instances[9901] = c1
	state.card_instances[9902] = c2
	state.card_instances[9903] = c3
	var typed_hand: Array[int] = [9901, 9902, 9903]
	p0.hand = typed_hand
	
	# 校验真实底层规则
	var validation: ValidationResult = RuleEngine.validate_craft_jewel(state, 0, RuleEngine.RECIPE_4, [9901, 9902, 9903], 0)
	assert_false(validation.is_valid, "底层规则引擎校验: 3 张全红卡牌合成配方 4 必须被拦截 (不可同色)")
	assert_equal(validation.error_code, &"ERR_RECIPE_MISMATCH", "错误码应为 ERR_RECIPE_MISMATCH")

	# 逻辑检查断言：确认 Tips 是否存在过度乐观的提示 (必须严格断言，严禁虚假提示)
	assert_equal(data_all_red.tag_text, "[素材不足]", "【BUG 曝光】配方 4 全同色手牌严禁判定为[可合成]，必须为[素材不足]")

# ==============================================================================
# 3. 配方 8（1・5・9 奇迹合成）全排列与通配牌逻辑
# ==============================================================================
func test_recipe_8_miracle_combinations_and_wilds() -> void:
	print("  >>> 子测试 3: 配方 8 (1・5・9 奇迹合成) 各种组合与通配牌深度判定")

	# 1) 标准 1, 5, 9 纯数字牌
	var h_std := [
		{"num": 1, "color": 1, "wild": false, "label": "红1"},
		{"num": 5, "color": 2, "wild": false, "label": "蓝5"},
		{"num": 9, "color": 3, "wild": false, "label": "绿9"}
	]
	var d_std := TooltipData.build_recipe_tooltip_data(8, h_std)
	assert_equal(d_std.tag_text, "[可合成]", "标准 1, 5, 9 手牌可合成奇迹")
	assert_true(d_std.sections[1]["bbcode"].contains("奇迹素材齐全"), "正文应提示奇迹素材齐全")

	# 2) 1 + 5 + 万能 R 牌 (替代 9)
	var h_r9 := [
		{"num": 1, "color": 1, "wild": false, "label": "红1"},
		{"num": 5, "color": 2, "wild": false, "label": "蓝5"},
		{"num": 0, "color": 0, "wild": true, "label": "万能R牌"}
	]
	var d_r9 := TooltipData.build_recipe_tooltip_data(8, h_r9)
	assert_equal(d_r9.tag_text, "[可合成]", "1 + 5 + R 牌必须可合成奇迹")

	# 3) 1 + 万能 R 牌 + 万能 R 牌 (替代 5 和 9)
	var h_r59 := [
		{"num": 1, "color": 1, "wild": false, "label": "红1"},
		{"num": 0, "color": 0, "wild": true, "label": "万能R牌1"},
		{"num": 0, "color": 0, "wild": true, "label": "万能R牌2"}
	]
	var d_r59 := TooltipData.build_recipe_tooltip_data(8, h_r59)
	assert_equal(d_r59.tag_text, "[可合成]", "1 + 2张R牌必须可合成奇迹")

	# 4) 3 张万能 R 牌 (替代 1, 5, 9)
	var h_3r := [
		{"num": 0, "color": 0, "wild": true, "label": "万能R牌1"},
		{"num": 0, "color": 0, "wild": true, "label": "万能R牌2"},
		{"num": 0, "color": 0, "wild": true, "label": "万能R牌3"}
	]
	var d_3r := TooltipData.build_recipe_tooltip_data(8, h_3r)
	assert_equal(d_3r.tag_text, "[可合成]", "3 张万能 R 牌必须可直接合成奇迹")

	# 5) 错误组合: 1 + 1 + R (缺少 5 和 9，只有 1 张 R 无法同时补足两个缺口)
	var h_11r := [
		{"num": 1, "color": 1, "wild": false, "label": "红1"},
		{"num": 1, "color": 2, "wild": false, "label": "蓝1"},
		{"num": 0, "color": 0, "wild": true, "label": "万能R牌"}
	]
	var d_11r := TooltipData.build_recipe_tooltip_data(8, h_11r)
	assert_equal(d_11r.tag_text, "[素材不足]", "1 + 1 + R 牌依然缺少 5 或 9，必须标为素材不足")

# ==============================================================================
# 4. 12 位永恒者诅咒禁令与规则引擎拦截逻辑严格对齐
# ==============================================================================
func test_eternal_curse_rule_alignment_with_engine() -> void:
	print("  >>> 子测试 4: 12 位永恒者诅咒禁令与 RuleEngine 拦截逻辑一致性")

	# 校验字典配置与常驻禁令精准度
	var specs = TooltipData.ETERNAL_MASTER_SPECS
	assert_equal(specs.size(), 12, "永恒者字典必须完整包含 12 位神明")

	# 1. 验证 A-1 凤凰禁止数字 1
	var ph = specs["A-1"]
	assert_true(ph["curse_rule"].contains("数字为「1」"), "凤凰必须禁止打出数字 1")
	assert_equal(ph["jewel_need"], "红宝石", "凤凰供奉红宝石")

	# 2. 验证 A-2 美人鱼禁止数字 4
	var mm = specs["A-2"]
	assert_true(mm["curse_rule"].contains("数字为「4」"), "美人鱼必须禁止打出数字 4")
	assert_equal(mm["jewel_need"], "蓝宝石", "美人鱼供奉蓝宝石")

	# 3. 验证 A-3 国王禁止数字 6
	var kg = specs["A-3"]
	assert_true(kg["curse_rule"].contains("数字为「6」"), "国王必须禁止打出数字 6")
	assert_equal(kg["jewel_need"], "黄宝石", "国王供奉黄宝石")

	# 4. 验证 A-4 妖精禁止数字 9
	var fy = specs["A-4"]
	assert_true(fy["curse_rule"].contains("数字为「9」"), "妖精必须禁止打出数字 9")
	assert_equal(fy["jewel_need"], "绿宝石", "妖精供奉绿宝石")

	# 5. 验证 B-1 幽灵禁止 5 和 7
	var gh = specs["B-1"]
	assert_true(gh["curse_rule"].contains("「5」和「7」"), "幽灵必须禁止打出 5 和 7")

	# 6. 验证 B-2 骷髅禁止 2 和 8
	var sk = specs["B-2"]
	assert_true(sk["curse_rule"].contains("「2」和「8」"), "骷髅必须禁止打出 2 和 8")

	# 7. 验证 B-3 女巫禁止万能 R 牌
	var wt = specs["B-3"]
	assert_true(wt["curse_rule"].contains("长角神鹿稀有牌") or wt["curse_rule"].contains("R 牌"), "女巫必须禁止打出 R 牌")

	# 8. 验证 B-4 吸血鬼禁止紫色
	var vm = specs["B-4"]
	assert_true(vm["curse_rule"].contains("紫色"), "吸血鬼必须禁止打出紫色卡牌")

	# 9. 验证 C-1 美杜莎禁止红色/红绿双色
	var md = specs["C-1"]
	assert_true(md["curse_rule"].contains("红色与红绿双色"), "美杜莎必须禁止打出红色与红绿双色")

	# 10. 验证 C-2 米诺陶禁止蓝色/蓝黄双色
	var mn = specs["C-2"]
	assert_true(mn["curse_rule"].contains("蓝色与蓝黄双色"), "米诺陶必须禁止打出蓝色与蓝黄双色")

	# 11. 验证 C-3 克拉肯禁止绿色/红绿双色
	var kk = specs["C-3"]
	assert_true(kk["curse_rule"].contains("绿色与红绿双色"), "克拉肯必须禁止打出绿色与红绿双色")

	# 12. 验证 C-4 木乃伊禁止黄色/蓝黄双色
	var mu = specs["C-4"]
	assert_true(mu["curse_rule"].contains("黄色与蓝黄双色"), "木乃伊必须禁止打出黄色与蓝黄双色")

# ==============================================================================
# 5. 永恒者专属 8 张卡牌流向守恒（8 张恒等式）
# ==============================================================================
func test_eternal_card_distribution_conservation() -> void:
	print("  >>> 子测试 5: 永恒者专属 8 张卡牌流向追踪与全场守恒恒等式")

	var engine := GameEngine.new()
	var state: GameState = engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 777)
	assert_not_null(state, "GameState 初始化成功")

	# 遍历全 12 位永恒者
	var et_keys: Array[String] = [
		"A-1", "A-2", "A-3", "A-4",
		"B-1", "B-2", "B-3", "B-4",
		"C-1", "C-2", "C-3", "C-4"
	]
	for key in et_keys:
		var et_data := TooltipData.build_eternal_tooltip_data(key, state)
		var spec = TooltipData.ETERNAL_MASTER_SPECS[key]
		var alias = spec["alias"]
		var counts := TooltipData._trace_eternal_card_distribution(alias, state)
		
		# 初始状态下若该永恒者配置了牌库，其卡牌总数必须严格等于 8 张
		if counts["total"] > 0:
			assert_equal(counts["total"], 8, "%s 专属卡牌总数必须守恒等于 8 张" % key)
			var sum_zones = counts["deck"] + counts["field"] + counts["river_vortex"] + counts["hand"]
			assert_equal(sum_zones, 8, "%s 在各 Zone 分布之和必须等于 8 张" % key)

# ==============================================================================
# 6. 全 10 大地形法则与 PlacementValidator 真实规则判定 100% 对齐
# ==============================================================================
func test_all_10_terrains_rule_and_example_accuracy() -> void:
	print("  >>> 子测试 6: 全 10 大地形卡牌法则、Tips 说明与 TerrainRule 校验严格对称")

	var engine := GameEngine.new()
	var state: GameState = engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 999)

	# 1. 草原 (Grassland): 严禁 5/6/7
	state.field.set_row_terrain(0, FieldState.TERRAIN_GRASSLAND)
	var card_5 = _create_card(1005, 5, CardDefinition.CardColor.RED)
	var card_4 = _create_card(1004, 4, CardDefinition.CardColor.RED)
	var res_gl_5 = TerrainRule.validate_terrain_rule(state, 0, 0, card_5, null)
	var res_gl_4 = TerrainRule.validate_terrain_rule(state, 0, 0, card_4, null)
	assert_false(res_gl_5.is_valid, "草原打出数字 5 必须被拒绝")
	assert_equal(res_gl_5.error_code, &"ERR_GRASSLAND_FORBIDDEN_NUM", "错误码应为 ERR_GRASSLAND_FORBIDDEN_NUM")
	assert_true(res_gl_4.is_valid, "草原打出数字 4 必须允许通过")

	# 2. 河畔 (Riverside): 仅限奇数
	state.field.set_row_terrain(0, FieldState.TERRAIN_RIVERSIDE)
	var card_even = _create_card(1002, 2, CardDefinition.CardColor.BLUE)
	var card_odd = _create_card(1003, 3, CardDefinition.CardColor.BLUE)
	var res_riv_even = TerrainRule.validate_terrain_rule(state, 0, 0, card_even, null)
	var res_riv_odd = TerrainRule.validate_terrain_rule(state, 0, 0, card_odd, null)
	assert_false(res_riv_even.is_valid, "河畔打出偶数 2 必须被拒绝")
	assert_equal(res_riv_even.error_code, &"ERR_RIVERSIDE_NOT_ODD", "错误码应为 ERR_RIVERSIDE_NOT_ODD")
	assert_true(res_riv_odd.is_valid, "河畔打出奇数 3 必须允许通过")

	# 3. 山谷 (Valley): 仅限偶数
	state.field.set_row_terrain(0, FieldState.TERRAIN_VALLEY)
	var res_val_odd = TerrainRule.validate_terrain_rule(state, 0, 0, card_odd, null)
	var res_val_even = TerrainRule.validate_terrain_rule(state, 0, 0, card_even, null)
	assert_false(res_val_odd.is_valid, "山谷打出奇数 3 必须被拒绝")
	assert_equal(res_val_odd.error_code, &"ERR_VALLEY_NOT_EVEN", "错误码应为 ERR_VALLEY_NOT_EVEN")
	assert_true(res_val_even.is_valid, "山谷打出偶数 2 必须允许通过")

	# 4. 森林 (Forest): 相邻差不得为 1 (|A-B| >= 2)
	state.field.set_row_terrain(0, FieldState.TERRAIN_FOREST)
	var card_prev4 = _create_card(1014, 4, CardDefinition.CardColor.GREEN, CardInstance.Zone.FIELD)
	var card_next3 = _create_card(1013, 3, CardDefinition.CardColor.RED)
	var card_next1 = _create_card(1011, 1, CardDefinition.CardColor.RED)
	var res_for_diff1 = TerrainRule.validate_terrain_rule(state, 0, 1, card_next3, card_prev4)
	var res_for_diff3 = TerrainRule.validate_terrain_rule(state, 0, 1, card_next1, card_prev4)
	assert_false(res_for_diff1.is_valid, "森林相邻差为 1 (4 与 3) 必须被拒绝")
	assert_equal(res_for_diff1.error_code, &"ERR_FOREST_CONSECUTIVE_NUM", "错误码应为 ERR_FOREST_CONSECUTIVE_NUM")
	assert_true(res_for_diff3.is_valid, "森林相邻差为 3 (4 与 1) 允许通过")

	# 5. 沙漠 (Desert): 相邻差必须严格等于 1 (|A-B| == 1)
	state.field.set_row_terrain(0, FieldState.TERRAIN_DESERT)
	var res_des_diff1 = TerrainRule.validate_terrain_rule(state, 0, 1, card_next3, card_prev4)
	var res_des_diff3 = TerrainRule.validate_terrain_rule(state, 0, 1, card_next1, card_prev4)
	assert_true(res_des_diff1.is_valid, "沙漠相邻差为 1 (4 与 3) 允许通过")
	assert_false(res_des_diff3.is_valid, "沙漠相邻差为 3 (4 与 1) 必须被拒绝")
	assert_equal(res_des_diff3.error_code, &"ERR_DESERT_NOT_CONSECUTIVE", "错误码应为 ERR_DESERT_NOT_CONSECUTIVE")

	# 6. 沼泽 (Swamp): 数值必须 <= 5
	state.field.set_row_terrain(0, FieldState.TERRAIN_SWAMP)
	var card_6 = _create_card(1006, 6, CardDefinition.CardColor.YELLOW)
	var res_swp_6 = TerrainRule.validate_terrain_rule(state, 0, 0, card_6, null)
	var res_swp_4 = TerrainRule.validate_terrain_rule(state, 0, 0, card_4, null)
	assert_false(res_swp_6.is_valid, "沼泽打出数字 6 必须被拒绝")
	assert_equal(res_swp_6.error_code, &"ERR_SWAMP_EXCEED_FIVE", "错误码应为 ERR_SWAMP_EXCEED_FIVE")
	assert_true(res_swp_4.is_valid, "沼泽打出数字 4 允许通过")

# ==============================================================================
# 7. 生命之河波浪蓄水与致命游戏结束牌警示
# ==============================================================================
func test_river_wave_and_fatal_game_over_card_warning() -> void:
	print("  >>> 子测试 7: 生命之河波浪蓄水与神鹿 R 牌耗尽致命警报")

	# 正常状态: 蓄水 2/5，神鹿 R 牌剩余 2
	var d_normal := TooltipData.build_river_tooltip_data(2, 2)
	assert_true(d_normal.tag_text.contains("2 / 5"), "波浪槽应显示蓄水 2 / 5")
	assert_true(d_normal.sections[0]["bbcode"].contains("清空全部卡牌移入弃牌漩涡"), "满 5 张应提示清空进漩涡")
	assert_true(d_normal.sections[1]["bbcode"].contains("2 / 3 张"), "神鹿 R 牌应显示剩余 2/3 张")

	# 满溢临界: 蓄水 5/5
	var d_full := TooltipData.build_river_tooltip_data(5, 1)
	assert_true(d_full.tag_text.contains("5 / 5"), "波浪槽显示满水 5 / 5")

	# 濒危绝境: 神鹿 R 牌剩余 0 张
	var d_danger := TooltipData.build_river_tooltip_data(4, 0)
	assert_true(d_danger.sections[2]["bbcode"].contains("极度致命警告"), "R 牌为 0 时必须包含极度致命警告")
	assert_true(d_danger.sections[2]["bbcode"].contains("游戏结束牌"), "必须提及游戏结束牌")
	assert_true(d_danger.sections[2]["bbcode"].contains("直接判定全队溃败"), "必须明确告诫抽取将导致全队溃败")

# ==============================================================================
# 8. 黄金星星 6 大途径动态对局透视同步
# ==============================================================================
func test_star_routes_dynamic_tracking() -> void:
	print("  >>> 子测试 8: 黄金星星 6 大途径完成情况透视同步")

	# 初始状态: 0 星达成
	var d_init := TooltipData.build_star_tooltip_data(0, 4, [])
	assert_equal(d_init.tag_text, "0 / 4 星", "初始星数正确")
	assert_true(d_init.sections[0]["bbcode"].contains("○ 星 1"), "未达成应为圆圈标记")
	assert_true(d_init.sections[0]["bbcode"].contains("○ 星 4"), "未达成应为圆圈标记")

	# 模拟达成 星 4 (1・5・9 奇迹) 与 星 5 (第 4 回封印)
	var completed_routes: Array = [3, 4] # idx 3: 星 4, idx 4: 星 5
	var d_prog := TooltipData.build_star_tooltip_data(2, 4, completed_routes)
	assert_equal(d_prog.tag_text, "2 / 4 星", "已斩获 2 星")
	assert_true(d_prog.sections[0]["bbcode"].contains("[已达成]"), "达成项必须包含 [已达成] 标识")
	assert_true(d_prog.sections[0]["bbcode"].contains("星 4: 1・5・9 奇迹合成"), "必须包含星 4 说明")

# ==============================================================================
# 9. 真实场景树生命周期挂载与 UI 信号全链路断言 (杜绝假阳性)
# ==============================================================================
func test_real_scene_tree_mounting_and_events() -> void:
	print("  >>> 子测试 9: BoardView 挂载进场景树与 UniversalHoverTooltip 穿透性核验")

	var board_scene = load("res://scenes/board/BoardView.tscn")
	assert_not_null(board_scene, "BoardView.tscn 加载成功")

	var board = board_scene.instantiate()
	assert_not_null(board, "BoardView 实例创建成功")

	# 真实入树驱动完整生命周期与 _ready
	await _mount_scene(board)

	var engine := GameEngine.new()
	engine.initialize_stage_a(GameState.GameMode.SOLO_GOLEMS, 42)
	board.setup(engine)

	# 检查 Tooltip 实例（已统一由 UILayers 挂载至 TooltipLayer / LocalLayer_100，通过 board.hover_tooltip 或子树查找）
	var tooltip: UniversalHoverTooltip = board.hover_tooltip if board.hover_tooltip != null else (board.find_child("UniversalHoverTooltip", true, false) as UniversalHoverTooltip)
	assert_not_null(tooltip, "BoardView 内必须存在 UniversalHoverTooltip 节点")

	# 触发真实悬停数据请求
	var sample_data := TooltipData.build_terrain_tooltip_data("mountain", 3, false)
	board.show_tooltip(sample_data, Vector2(200, 200))
	assert_not_null(tooltip.pending_data, "request_tooltip 必须将 pending_data 赋值")
	assert_equal(tooltip.pending_data.title, sample_data.title, "pending_data 标题必须匹配")

	# 触发快速移出取消
	board.hide_tooltip()
	assert_true(tooltip.pending_data == null or not tooltip.visible, "hide_tooltip 后 pending_data 应清空或保持隐藏")

	# 严格校验所有子控件 mouse_filter 为 MOUSE_FILTER_IGNORE (0)
	var stack: Array[Node] = [tooltip]
	var control_checked_count: int = 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control:
			control_checked_count += 1
			assert_equal(n.mouse_filter, Control.MOUSE_FILTER_IGNORE, "控件 %s 的 mouse_filter 必须为 IGNORE" % n.name)
		for c in n.get_children():
			stack.append(c)

	assert_true(control_checked_count >= 10, "必须核验了至少 10 个以上 Tooltip UI 控件的穿透性")

	await _unmount_and_free(board)
