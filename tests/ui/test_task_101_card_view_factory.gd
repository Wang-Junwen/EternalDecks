# tests/ui/test_task_101_card_view_factory.gd
# Task #101 (公共 CardViewFactory 与全量永恒者能力卡映射) 专项自动化测试
class_name TestTask101CardViewFactory
extends TestCase

const BoardViewPrefab: PackedScene = preload("res://scenes/board/BoardView.tscn")
const CardSlotPrefab: PackedScene = preload("res://scenes/components/CardSlot.tscn")

func _init() -> void:
	super("【Task #101】CardViewFactory 全类型分发、11张能力卡映射与展示态防穿透测试")

func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame
	return node

func _unmount_and_free(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func _make_def(
	p_id: StringName,
	p_type: CardDefinition.CardType,
	p_num: int = 0,
	p_c1: CardDefinition.CardColor = CardDefinition.CardColor.NONE,
	p_c2: CardDefinition.CardColor = CardDefinition.CardColor.NONE,
	p_ab: StringName = &"",
	p_desc: String = ""
) -> CardDefinition:
	var d := CardDefinition.new()
	d.card_id = p_id
	d.card_type = p_type
	d.number_value = p_num
	d.primary_color = p_c1
	d.secondary_color = p_c2
	d.ability_id = p_ab
	d.description = p_desc
	if p_type == CardDefinition.CardType.RARE:
		d.rarity = CardDefinition.Rarity.RARE
	elif p_type == CardDefinition.CardType.ABILITY or p_type == CardDefinition.CardType.ETERNAL_SKILL:
		d.rarity = CardDefinition.Rarity.SPECIAL
	return d

func _assert_all_controls_mouse_ignore(node: Node, tag: String) -> void:
	if node is Control:
		assert_equal(
			(node as Control).mouse_filter,
			Control.MOUSE_FILTER_IGNORE,
			"%s 节点 %s 的 mouse_filter 必须为 MOUSE_FILTER_IGNORE" % [tag, node.name]
		)
	for child in node.get_children():
		_assert_all_controls_mouse_ignore(child, tag)

func _assert_no_zero_label(node: Node, tag: String) -> void:
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Label:
			assert_not_equal((cur as Label).text.strip_edges(), "0", "%s 绝不得显示占位白字 '0'" % tag)
		for child in cur.get_children():
			stack.append(child)

func run_tests() -> void:
	await test_ac1_all_card_types_routing_and_null_guard()
	await test_ac2_all_eternal_ability_mappings()
	await test_ac3_display_contexts_passthrough_glow_and_ready_immunity()
	await test_ac4_size_presets_and_scale_after_ready()
	await test_ac5_caller_compatibility_and_slot_tooltip_clear()

# AC-1：全 7 类 CardType 分发正确性与空值防御
func test_ac1_all_card_types_routing_and_null_guard() -> void:
	print("  >>> 子测试 AC-1: 全 7 类 CardType 分发与空值防御")

	# 空实例与空定义防御
	assert_true(CardViewFactory.create_card_view(null) == null, "传入 null CardInstance 必须安全返回 null")
	var broken_card := CardInstance.new(90000, null, 0)
	assert_true(CardViewFactory.create_card_view(broken_card) == null, "definition == null 必须安全返回 null")

	# 1. NUMBER
	var c_num := CardInstance.new(90001, _make_def(&"T_NUM", CardDefinition.CardType.NUMBER, 7, CardDefinition.CardColor.RED), 0)
	var v_num := CardViewFactory.create_card_view(c_num)
	assert_true(v_num is NumberCardView, "NUMBER 必须分发至 NumberCardView")
	await _mount_scene(v_num)
	var nv_num := v_num as NumberCardView
	assert_equal(nv_num.number_value, 7, "NUMBER 数值必须为 7")
	assert_equal(nv_num.primary_color, CardDefinition.CardColor.RED, "NUMBER 主色必须为 RED")
	assert_equal(nv_num.center_num_label.text, "7", "NUMBER 中心标签必须为 7")
	await _unmount_and_free(v_num)

	# 2. DUAL_COLOR
	var c_dual := CardInstance.new(90002, _make_def(&"T_DUAL", CardDefinition.CardType.DUAL_COLOR, 5, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.YELLOW), 0)
	var v_dual := CardViewFactory.create_card_view(c_dual)
	assert_true(v_dual is NumberCardView, "DUAL_COLOR 必须分发至 NumberCardView")
	await _mount_scene(v_dual)
	var nv_dual := v_dual as NumberCardView
	assert_equal(nv_dual.primary_color, CardDefinition.CardColor.BLUE, "DUAL_COLOR 主色必须为 BLUE")
	assert_equal(nv_dual.secondary_color, CardDefinition.CardColor.YELLOW, "DUAL_COLOR 副色必须为 YELLOW")
	await _unmount_and_free(v_dual)

	# 3. RARE
	var c_rare := CardInstance.new(90003, _make_def(&"RARE_DEER", CardDefinition.CardType.RARE), -1)
	var v_rare := CardViewFactory.create_card_view(c_rare)
	assert_true(v_rare is NumberCardView, "RARE 必须分发至 NumberCardView")
	await _mount_scene(v_rare)
	var nv_rare := v_rare as NumberCardView
	assert_true(nv_rare.is_rare_wild, "RARE 必须开启 is_rare_wild")
	assert_equal(nv_rare.center_num_label.text, "R", "RARE 中心文字必须为 R")
	await _unmount_and_free(v_rare)

	# 4. CAMP_REWARD
	var c_camp := CardInstance.new(90004, CardFactory.get_camp_reward_definition(), -1)
	var v_camp := CardViewFactory.create_card_view(c_camp)
	assert_true(v_camp is NumberCardView, "CAMP_REWARD 必须分发至 NumberCardView")
	await _mount_scene(v_camp)
	var nv_camp := v_camp as NumberCardView
	assert_true(nv_camp.is_camp_reward, "CAMP_REWARD 必须开启 is_camp_reward")
	assert_equal(nv_camp.center_num_label.text, "⛺", "CAMP_REWARD 中心文字必须为 ⛺")
	await _unmount_and_free(v_camp)

	# 5. ETERNAL_SKILL (正常数值与 <=0 兜底)
	var c_skill := CardInstance.new(90005, _make_def(&"T_SKILL", CardDefinition.CardType.ETERNAL_SKILL, 0, CardDefinition.CardColor.PURPLE), 0)
	var v_skill := CardViewFactory.create_card_view(c_skill)
	assert_true(v_skill is NumberCardView, "ETERNAL_SKILL 必须分发至 NumberCardView")
	await _mount_scene(v_skill)
	var nv_skill := v_skill as NumberCardView
	assert_equal(nv_skill.number_value, 1, "ETERNAL_SKILL 若 number_value <= 0 必须兜底为 1")
	assert_equal(nv_skill.primary_color, CardDefinition.CardColor.PURPLE, "ETERNAL_SKILL 颜色必须为 PURPLE")
	_assert_no_zero_label(nv_skill, "ETERNAL_SKILL")
	await _unmount_and_free(v_skill)

	# 6. ABILITY
	var c_ab := CardInstance.new(90006, _make_def(&"T_AB", CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, &"ABILITY_PHOENIX"), 0)
	var v_ab := CardViewFactory.create_card_view(c_ab)
	assert_true(v_ab is AbilityCardView, "ABILITY 必须分发至 AbilityCardView")
	await _mount_scene(v_ab)
	_assert_no_zero_label(v_ab, "ABILITY")
	await _unmount_and_free(v_ab)

	# 7. GAME_OVER_CARD
	var c_go := CardInstance.new(90007, _make_def(&"T_GO", CardDefinition.CardType.GAME_OVER_CARD), -1)
	var v_go := CardViewFactory.create_card_view(c_go)
	assert_true(v_go is AbilityCardView, "GAME_OVER_CARD 必须分发至 AbilityCardView")
	await _mount_scene(v_go)
	var av_go := v_go as AbilityCardView
	assert_equal(av_go.title_label.text, "游戏结束", "GAME_OVER_CARD 标题必须为 游戏结束")
	assert_equal(av_go.icon_label.text, "💀", "GAME_OVER_CARD 图标必须为 💀")
	assert_true(av_go.tooltip_text.contains("游戏结束"), "GAME_OVER_CARD Tooltip 必须包含 游戏结束")
	_assert_no_zero_label(av_go, "GAME_OVER_CARD")
	await _unmount_and_free(v_go)

# AC-2：全量 11 张永恒者能力卡 + 兼容卡 + fallback 映射零缺漏
func test_ac2_all_eternal_ability_mappings() -> void:
	print("  >>> 子测试 AC-2: 全部 11 张永恒者能力卡与兼容/Fallback 映射")
	var cases: Array[Dictionary] = [
		{"id": &"ABILITY_PHOENIX", "title": "不死火鸟之羽", "symbol": "🔥"},
		{"id": &"ABILITY_MERMAID", "title": "海妖潮汐之泪", "symbol": "🧜"},
		{"id": &"ABILITY_KING", "title": "先王统御王权", "symbol": "👑"},
		{"id": &"ABILITY_FAIRY", "title": "妖精幻境之尘", "symbol": "🧚"},
		{"id": &"ABILITY_GHOST", "title": "摄魂洞察", "symbol": "👻"},
		{"id": &"ABILITY_SKELETON", "title": "亡者复苏之骨", "symbol": "💀"},
		{"id": &"ABILITY_WITCH", "title": "炼金秘药之釜", "symbol": "🧙"},
		{"id": &"ABILITY_MEDUSA", "title": "石化之眸", "symbol": "🐍"},
		{"id": &"ABILITY_MINOTAUR", "title": "蛮牛撼地置换", "symbol": "🐂"},
		{"id": &"ABILITY_KRAKEN", "title": "深渊巨触捞取", "symbol": "🐙"},
		{"id": &"ABILITY_MUMMY", "title": "法老亡魂引渡", "symbol": "🧟"},
		{"id": &"ABILITY_REFRESH_HEART", "title": "涌潮之泉", "symbol": "♥"},
		{"id": &"ABILITY_ET_PHOENIX", "title": "不死火鸟之羽", "symbol": "🔥"},
	]

	for i in range(cases.size()):
		var spec: Dictionary = cases[i]
		var ab_id: StringName = spec["id"]
		var def := _make_def(StringName("TEST_%s" % String(ab_id)), CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, ab_id, "")
		var inst := CardInstance.new(91000 + i, def, 0)
		var cv := CardViewFactory.create_card_view(inst) as AbilityCardView
		assert_not_null(cv, "%s 必须创建为 AbilityCardView" % String(ab_id))
		await _mount_scene(cv)
		assert_equal(cv.title_label.text, spec["title"], "%s 标题映射必须准确" % String(ab_id))
		assert_equal(cv.icon_label.text, spec["symbol"], "%s 图标映射必须准确" % String(ab_id))
		assert_not_equal(cv.title_label.text, "秘技卡", "%s 不得退化为秘技卡" % String(ab_id))
		assert_not_equal(cv.icon_label.text, "★", "%s 不得退化为 ★" % String(ab_id))
		assert_true(cv.desc_label.text.strip_edges() != "", "%s 默认描述不得为空" % String(ab_id))
		assert_true(cv.tooltip_text.contains(spec["title"]), "%s Tooltip 必须包含能力标题" % String(ab_id))
		assert_true(CardViewFactory.extract_tooltip_text(cv).contains(cv.desc_label.text), "%s extract_tooltip_text 必须完整" % String(ab_id))
		await _unmount_and_free(cv)

	# 验证 def.description 非空时优先使用自定义描述
	var custom_def := _make_def(&"CUSTOM_PHX", CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, &"ABILITY_PHOENIX", "自定义凤凰说明文案")
	var custom_inst := CardInstance.new(91999, custom_def, 0)
	var custom_cv := CardViewFactory.create_card_view(custom_inst) as AbilityCardView
	await _mount_scene(custom_cv)
	assert_equal(custom_cv.title_label.text, "不死火鸟之羽", "优先自定义描述时标题仍应命中凤凰映射")
	assert_equal(custom_cv.desc_label.text, "自定义凤凰说明文案", "def.description 非空时必须优先使用 def.description")
	await _unmount_and_free(custom_cv)

# AC-3：展示态防穿透、抑光与 _ready() 免疫
func test_ac3_display_contexts_passthrough_glow_and_ready_immunity() -> void:
	print("  >>> 子测试 AC-3: 展示态防穿透、抑光、Tooltip 透传与 _ready() 免疫")
	var r_def := _make_def(&"RARE_AC3", CardDefinition.CardType.RARE)
	var r_card := CardInstance.new(92001, r_def, -1)

	var ab_def := _make_def(&"AB_AC3", CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, &"ABILITY_MEDUSA")
	var ab_card := CardInstance.new(92002, ab_def, 0)

	var display_contexts: Array[CardViewFactory.DisplayContext] = [
		CardViewFactory.DisplayContext.DIALOG_PREVIEW,
		CardViewFactory.DisplayContext.REWARD_STACK,
		CardViewFactory.DisplayContext.FIELD_SLOT,
		CardViewFactory.DisplayContext.RIVER_SLOT
	]

	for ctx in display_contexts:
		var host_btn := Button.new()
		await _mount_scene(host_btn)
		var cv := CardViewFactory.create_card_view(r_card, ctx, {
			CardViewFactory.OPT_TOOLTIP_HOST: host_btn
		}) as NumberCardView
		assert_not_null(cv, "上下文 %d 必须创建 R 牌视图" % int(ctx))
		await _mount_scene(cv)
		assert_false(cv.is_interactive, "上下文 %d 下 _ready() 后 is_interactive 必须保持 false" % int(ctx))
		assert_equal(cv.mouse_default_cursor_shape, Control.CURSOR_ARROW, "上下文 %d 下光标必须为 CURSOR_ARROW" % int(ctx))
		_assert_all_controls_mouse_ignore(cv, "上下文 %d" % int(ctx))
		assert_true(host_btn.tooltip_text.contains("万能长角神鹿"), "上下文 %d 下 _ready() 后必须透传 Tooltip 至 host" % int(ctx))

		if ctx == CardViewFactory.DisplayContext.DIALOG_PREVIEW or ctx == CardViewFactory.DisplayContext.REWARD_STACK:
			assert_true(cv.suppress_aura_glow, "上下文 %d 下 R 牌必须开启 suppress_aura_glow" % int(ctx))
			assert_false(cv.should_draw_rare_inner_frame(), "上下文 %d 下 R 牌必须关闭内层幻彩框" % int(ctx))
		else:
			assert_false(cv.suppress_aura_glow, "上下文 %d 下普通卡槽默认保留 R 牌光晕" % int(ctx))

		await _unmount_and_free(cv)
		await _unmount_and_free(host_btn)

	# 验证 AbilityCardView 在 REWARD_STACK 底层态抑制阴影
	var ab_bottom := CardViewFactory.create_card_view(ab_card, CardViewFactory.DisplayContext.REWARD_STACK, {
		CardViewFactory.OPT_IS_STACKED_BOTTOM: true
	}) as AbilityCardView
	await _mount_scene(ab_bottom)
	assert_true(ab_bottom.suppress_aura_glow, "AbilityCardView 在 REWARD_STACK 下 suppress_aura_glow 必须为 true")
	assert_true(ab_bottom.is_stacked_bottom, "AbilityCardView 底层态 is_stacked_bottom 必须为 true")
	var ab_sb := ab_bottom.bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_equal(ab_sb.shadow_size, 0, "AbilityCardView 底层态 shadow_size 必须归 0")
	await _unmount_and_free(ab_bottom)

	# 验证 INTERACTIVE_HAND 快捷方法与交互恢复
	var hand_cv := CardViewFactory.create_interactive_card(r_card) as NumberCardView
	await _mount_scene(hand_cv)
	assert_true(hand_cv.is_interactive, "INTERACTIVE_HAND 下 is_interactive 必须为 true")
	assert_equal(hand_cv.mouse_filter, Control.MOUSE_FILTER_STOP, "INTERACTIVE_HAND 根节点 mouse_filter 必须为 STOP")
	assert_equal(hand_cv.mouse_default_cursor_shape, Control.CURSOR_POINTING_HAND, "INTERACTIVE_HAND 光标必须为 POINTING_HAND")
	for child in hand_cv.get_children():
		_assert_all_controls_mouse_ignore(child, "INTERACTIVE_HAND 子节点")
	await _unmount_and_free(hand_cv)

	# 验证 create_display_card 快捷方法等价 DIALOG_PREVIEW
	var disp_cv := CardViewFactory.create_display_card(ab_card) as AbilityCardView
	await _mount_scene(disp_cv)
	assert_false(disp_cv.is_interactive, "create_display_card 必须禁用交互")
	assert_true(disp_cv.suppress_aura_glow, "create_display_card 必须开启抑光")
	_assert_all_controls_mouse_ignore(disp_cv, "create_display_card")
	await _unmount_and_free(disp_cv)

	# 验证 resolve_options 配置合成
	var resolved := CardViewFactory.resolve_options(CardViewFactory.DisplayContext.REWARD_STACK, {
		CardViewFactory.OPT_IS_STACKED_BOTTOM: true
	})
	assert_false(resolved[CardViewFactory.OPT_IS_INTERACTIVE], "resolve_options REWARD_STACK 默认不可交互")
	assert_true(resolved[CardViewFactory.OPT_SUPPRESS_AURA_GLOW], "resolve_options REWARD_STACK 默认抑光")
	assert_true(resolved[CardViewFactory.OPT_IS_STACKED_BOTTOM], "resolve_options 覆盖项 is_stacked_bottom 生效")

# AC-4：尺寸规格枚举与缩放生效
func test_ac4_size_presets_and_scale_after_ready() -> void:
	print("  >>> 子测试 AC-4: 尺寸规格预设与自定义缩放 _ready() 后保持")
	var card := CardInstance.new(93001, _make_def(&"T_MINI", CardDefinition.CardType.NUMBER, 3, CardDefinition.CardColor.GREEN), 0)

	# 1. TOOLTIP_MINI 默认 COMPACT (85 x 119)
	var mini_cv := CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.TOOLTIP_MINI) as NumberCardView
	await _mount_scene(mini_cv)
	assert_equal(mini_cv.custom_minimum_size, ThemeStyles.CARD_SIZE_COMPACT, "TOOLTIP_MINI _ready() 后 custom_minimum_size 必须保持 COMPACT")
	assert_equal(mini_cv.size, ThemeStyles.CARD_SIZE_COMPACT, "TOOLTIP_MINI _ready() 后 size 必须保持 COMPACT")
	assert_equal(mini_cv.pivot_offset, ThemeStyles.CARD_SIZE_COMPACT * 0.5, "TOOLTIP_MINI pivot_offset 必须居中心")
	await _unmount_and_free(mini_cv)

	# 2. CUSTOM 尺寸 + SCALE
	var custom_sz := Vector2(96, 134)
	var custom_sc := Vector2(0.9, 0.9)
	var custom_cv := CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.DIALOG_PREVIEW, {
		CardViewFactory.OPT_SIZE_PRESET: CardViewFactory.SizePreset.CUSTOM,
		CardViewFactory.OPT_CUSTOM_SIZE: custom_sz,
		CardViewFactory.OPT_SCALE: custom_sc
	}) as NumberCardView
	await _mount_scene(custom_cv)
	assert_equal(custom_cv.custom_minimum_size, custom_sz, "CUSTOM _ready() 后 custom_minimum_size 不得被重置")
	assert_equal(custom_cv.size, custom_sz, "CUSTOM _ready() 后 size 不得被重置")
	assert_equal(custom_cv.scale, custom_sc, "OPT_SCALE 在 _ready() 后必须生效")
	assert_equal(custom_cv.pivot_offset, custom_sz * 0.5, "CUSTOM pivot_offset 必须等于 size * 0.5")
	await _unmount_and_free(custom_cv)

# AC-5：调用方兼容门面与 CardSlot Tooltip 清理
func test_ac5_caller_compatibility_and_slot_tooltip_clear() -> void:
	print("  >>> 子测试 AC-5: BoardView 门面兼容与 CardSlot Tooltip 清理")
	var board: BoardView = BoardViewPrefab.instantiate()
	await _mount_scene(board)

	var phx_card := CardInstance.new(94001, _make_def(&"T_PHX_FACADE", CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, &"ABILITY_PHOENIX"), 0)
	var facade_cv := board.create_card_view_for_instance(phx_card)
	assert_true(facade_cv is AbilityCardView, "BoardView.create_card_view_for_instance() 门面必须正常委托工厂返回 AbilityCardView")
	await _mount_scene(facade_cv)
	assert_equal((facade_cv as AbilityCardView).title_label.text, "不死火鸟之羽", "门面创建的能力卡必须具备完整永恒者映射")
	assert_true((facade_cv as AbilityCardView).is_interactive, "门面默认返回 INTERACTIVE_HAND 可交互视图")
	await _unmount_and_free(facade_cv)

	var slot: CardSlot = CardSlotPrefab.instantiate()
	await _mount_scene(slot)
	slot.setup(0, 0, false)
	var slot_card := CardViewFactory.create_interactive_card(phx_card)
	slot.set_card_view(slot_card, phx_card.instance_id)
	assert_false(slot_card.get("is_interactive"), "CardSlot.set_card_view() 必须将入槽视图配置为非交互")
	_assert_all_controls_mouse_ignore(slot_card, "CardSlot 入槽视图")
	assert_true(slot.tooltip_text.contains("不死火鸟之羽"), "CardSlot.set_card_view() 必须透传 Tooltip 至 CardSlot")

	slot.clear_card_view()
	assert_equal(slot.tooltip_text, "", "CardSlot.clear_card_view() 必须同步清空残留 tooltip_text")

	await _unmount_and_free(slot)
	await _unmount_and_free(board)
