# tests/qa/test_qa_task_101_card_view_factory.gd
# QA 独立黑盒质量验收套件：Task #101 公共卡牌视图工厂 CardViewFactory 与全量能力卡映射
# 严格依据 docs/designer/PRD_101_CardViewFactory.md 与桌游母本规则独立编写，涵盖：
#   AC-1 全类型分发与空值/脏数据防御
#   AC-2 全量 11 位永恒者能力卡 + 兼容条目 + Fallback 规范化与母本交叉核验
#   AC-3 展示态防穿透、抑光与 _ready() 生命周期免疫 + Tooltip 宿主透传
#   AC-4 尺寸预设 (COMPACT / CUSTOM) 与缩放/锚点保持
#   AC-5 调用方去重迁移审计、BoardView/CardSlot/VortexInspectDialog 端到端流转与 1920x1080 UIGeometryAuditor 审计
class_name TestQATask101CardViewFactory
extends TestCase

const UIGeometryAuditor = preload("res://tests/framework/ui_geometry_auditor.gd")
const PREFAB_BOARD_VIEW := preload("res://scenes/board/BoardView.tscn")

func _init() -> void:
	super._init("QA-101: CardViewFactory 公共卡牌视图工厂与全量能力卡映射独立黑盒验收")

func run_tests() -> void:
	print("=================================================================")
	print("【QA-101 独立黑盒验收】CardViewFactory 全类型分发、展示态免疫与场景回归")
	print("=================================================================")
	await test_101_ac1_all_card_types_and_null_defenses()
	await test_101_ac2_all_eternal_abilities_and_fallback_mapping()
	await test_101_ac3_display_contexts_ready_immunity_and_tooltip_host()
	await test_101_ac4_size_presets_scale_and_pivot_stability()
	await test_101_ac5_caller_migration_e2e_board_vortex_and_geometry_audit()

# ------------------------------------------------------------------------------
# 辅助构造函数与场景挂载工具
# ------------------------------------------------------------------------------

func _make_card_instance(
	inst_id: int,
	card_type: CardDefinition.CardType,
	num: int = 0,
	p_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE,
	s_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE,
	rarity: CardDefinition.Rarity = CardDefinition.Rarity.COMMON,
	ab_id: StringName = &"",
	desc: String = "",
	card_id: StringName = &"QA_CARD"
) -> CardInstance:
	var def := CardDefinition.new()
	def.card_id = card_id
	def.card_type = card_type
	def.number_value = num
	def.primary_color = p_color
	def.secondary_color = s_color
	def.rarity = rarity
	def.ability_id = ab_id
	def.description = desc
	var inst := CardInstance.new(inst_id, def, 0)
	return inst

func _mount_control(ctrl: Control) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(ctrl)
		await tree.process_frame
		await tree.process_frame

func _mount_1080p_host(child: Control) -> Control:
	var host := Control.new()
	host.name = "QA101_1080pHost"
	host.set_anchors_preset(Control.PRESET_TOP_LEFT)
	host.position = Vector2.ZERO
	host.size = Vector2(1920, 1080)
	host.custom_minimum_size = Vector2(1920, 1080)
	host.add_child(child)
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.content_scale_factor = 1.0
		tree.root.size = Vector2i(1920, 1080)
		tree.root.add_child(host)
		await tree.process_frame
		await tree.process_frame
	return host

func _free_node_sync(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func _assert_recursive_mouse_filter(node: Node, expected_root_filter: Control.MouseFilter, expected_child_filter: Control.MouseFilter, tag: String, is_root: bool = true) -> void:
	if node is Control:
		var expected := expected_root_filter if is_root else expected_child_filter
		assert_equal(
			(node as Control).mouse_filter,
			expected,
			"%s 节点 %s 的 mouse_filter 应为 %d" % [tag, node.name, int(expected)]
		)
	for c in node.get_children():
		_assert_recursive_mouse_filter(c, expected_root_filter, expected_child_filter, tag, false)

func _assert_no_white_zero_placeholder(card_view: Control, tag: String) -> void:
	var stack: Array[Node] = [card_view]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Label:
			var txt := (cur as Label).text.strip_edges()
			assert_true(txt != "0", "%s 不得出现占位白字 '0' (节点: %s)" % [tag, cur.name])
			assert_true(txt != "普通牌", "%s 不得退化为占位文案 '普通牌' (节点: %s)" % [tag, cur.name])
		for c in cur.get_children():
			stack.append(c)

func _get_bg_shadow_size(card_view: Control) -> int:
	var bg := card_view.get_node_or_null("BgPanel") as Panel
	if bg == null:
		return -1
	var sb := bg.get_theme_stylebox("panel")
	if sb is StyleBoxFlat:
		return (sb as StyleBoxFlat).shadow_size
	return -1

# ------------------------------------------------------------------------------
# AC-1：全类型分发与空值/脏数据防御
# ------------------------------------------------------------------------------
func test_101_ac1_all_card_types_and_null_defenses() -> void:
	print("  >>> [AC-1] 核验 7 类 CardDefinition.CardType 分发、快捷方法与空值/脏数据防御")

	# 1. NUMBER
	var c_num := _make_card_instance(101001, CardDefinition.CardType.NUMBER, 8, CardDefinition.CardColor.RED)
	var v_num := CardViewFactory.create_card_view(c_num, CardViewFactory.DisplayContext.INTERACTIVE_HAND)
	await _mount_control(v_num)
	assert_true(v_num is NumberCardView, "NUMBER 卡牌必须分发至 NumberCardView")
	var nv_num := v_num as NumberCardView
	assert_equal(nv_num.number_value, 8, "NUMBER 卡牌数值应为 8")
	assert_equal(nv_num.primary_color, CardDefinition.CardColor.RED, "NUMBER 卡牌主色应为 RED")
	assert_false(nv_num.is_rare_wild, "NUMBER 卡牌 is_rare_wild 应为 false")
	assert_false(nv_num.is_camp_reward, "NUMBER 卡牌 is_camp_reward 应为 false")
	assert_equal(nv_num.center_num_label.text, "8", "NUMBER 中心数字文本应为 '8'")
	assert_true(nv_num.tooltip_text.contains("8"), "NUMBER 卡牌 tooltip_text 应包含数值")
	await _free_node_sync(v_num)

	# 2. DUAL_COLOR
	var c_dual := _make_card_instance(101002, CardDefinition.CardType.DUAL_COLOR, 4, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.YELLOW, CardDefinition.Rarity.SPECIAL)
	var v_dual := CardViewFactory.create_interactive_card(c_dual)
	await _mount_control(v_dual)
	assert_true(v_dual is NumberCardView, "DUAL_COLOR 卡牌必须分发至 NumberCardView")
	var nv_dual := v_dual as NumberCardView
	assert_equal(nv_dual.number_value, 4, "DUAL_COLOR 数值应为 4")
	assert_equal(nv_dual.primary_color, CardDefinition.CardColor.BLUE, "DUAL_COLOR 主色应为 BLUE")
	assert_equal(nv_dual.secondary_color, CardDefinition.CardColor.YELLOW, "DUAL_COLOR 副色应为 YELLOW")
	assert_true(nv_dual.is_interactive, "create_interactive_card 必须开启交互态")
	assert_true(nv_dual.tooltip_text.contains("双色牌"), "DUAL_COLOR tooltip_text 应包含双色说明")
	await _free_node_sync(v_dual)

	# 3. RARE
	var c_rare := _make_card_instance(101003, CardDefinition.CardType.RARE, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.RARE, &"", "", &"RARE_QA_TEST")
	var v_rare := CardViewFactory.create_card_view(c_rare, CardViewFactory.DisplayContext.INTERACTIVE_HAND)
	await _mount_control(v_rare)
	assert_true(v_rare is NumberCardView, "RARE 卡牌必须分发至 NumberCardView")
	var nv_rare := v_rare as NumberCardView
	assert_true(nv_rare.is_rare_wild, "RARE 卡牌 is_rare_wild 必须为 true")
	assert_equal(nv_rare.center_num_label.text, "R", "RARE 卡牌中心必须显示 'R'")
	assert_equal(nv_rare.corner_suit_label.text, "✦", "RARE 卡牌角标必须显示 '✦'")
	await _free_node_sync(v_rare)

	# 4. CAMP_REWARD
	var c_camp := CardInstance.new(101004, CardFactory.get_camp_reward_definition(), -1)
	var v_camp := CardViewFactory.create_card_view(c_camp, CardViewFactory.DisplayContext.FIELD_SLOT)
	await _mount_control(v_camp)
	assert_true(v_camp is NumberCardView, "CAMP_REWARD 卡牌必须分发至 NumberCardView")
	var nv_camp := v_camp as NumberCardView
	assert_true(nv_camp.is_camp_reward, "CAMP_REWARD is_camp_reward 必须为 true")
	assert_equal(nv_camp.center_num_label.text, "⛺", "CAMP_REWARD 中心必须显示 '⛺'")
	assert_equal(nv_camp.corner_suit_label.text, "营地", "CAMP_REWARD 角标必须显示 '营地'")
	_assert_no_white_zero_placeholder(nv_camp, "CAMP_REWARD")
	await _free_node_sync(v_camp)

	# 5. ETERNAL_SKILL (正常数值与 <= 0 兜底数值 1)
	var c_skill_ok := _make_card_instance(101005, CardDefinition.CardType.ETERNAL_SKILL, 5, CardDefinition.CardColor.PURPLE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL)
	var v_skill_ok := CardViewFactory.create_card_view(c_skill_ok, CardViewFactory.DisplayContext.INTERACTIVE_HAND)
	await _mount_control(v_skill_ok)
	assert_true(v_skill_ok is NumberCardView, "ETERNAL_SKILL 必须分发至 NumberCardView")
	assert_equal((v_skill_ok as NumberCardView).number_value, 5, "ETERNAL_SKILL 数值为 5 时保持 5")
	assert_equal((v_skill_ok as NumberCardView).center_num_label.text, "5", "ETERNAL_SKILL 中心应渲染 '5'")
	await _free_node_sync(v_skill_ok)

	var c_skill_zero := _make_card_instance(101006, CardDefinition.CardType.ETERNAL_SKILL, 0, CardDefinition.CardColor.GREEN, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL)
	var v_skill_zero := CardViewFactory.create_card_view(c_skill_zero, CardViewFactory.DisplayContext.INTERACTIVE_HAND)
	await _mount_control(v_skill_zero)
	assert_true(v_skill_zero is NumberCardView, "ETERNAL_SKILL(num=0) 必须分发至 NumberCardView")
	assert_equal((v_skill_zero as NumberCardView).number_value, 1, "ETERNAL_SKILL 数值<=0 时必须兜底为 1")
	_assert_no_white_zero_placeholder(v_skill_zero, "ETERNAL_SKILL兜底")
	await _free_node_sync(v_skill_zero)

	# 6. ABILITY（含场地留存态米诺陶）
	var c_ab := _make_card_instance(101007, CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, &"ABILITY_MINOTAUR")
	c_ab.current_zone = CardInstance.Zone.FIELD
	assert_true(c_ab.is_rare_wild(), "场上米诺陶运行时 is_rare_wild() 为 true，但仍应由 ABILITY 类型分发至 AbilityCardView")
	var v_ab := CardViewFactory.create_card_view(c_ab, CardViewFactory.DisplayContext.FIELD_SLOT)
	await _mount_control(v_ab)
	assert_true(v_ab is AbilityCardView, "ABILITY(米诺陶留场) 必须分发至 AbilityCardView")
	assert_equal((v_ab as AbilityCardView).title_label.text, "蛮牛撼地置换", "米诺陶能力卡标题应完整渲染")
	_assert_no_white_zero_placeholder(v_ab, "ABILITY_MINOTAUR")
	await _free_node_sync(v_ab)

	# 7. GAME_OVER_CARD（默认说明 & 自定义说明）
	var c_go_default := _make_card_instance(101008, CardDefinition.CardType.GAME_OVER_CARD, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, &"", "")
	var v_go_default := CardViewFactory.create_display_card(c_go_default)
	await _mount_control(v_go_default)
	assert_true(v_go_default is AbilityCardView, "GAME_OVER_CARD 必须分发至 AbilityCardView")
	var av_go := v_go_default as AbilityCardView
	assert_equal(av_go.title_label.text, "游戏结束", "GAME_OVER_CARD 标题必须为 '游戏结束'")
	assert_equal(av_go.icon_label.text, "💀", "GAME_OVER_CARD 图标必须为 '💀'")
	assert_true(av_go.desc_label.text.contains("判负"), "GAME_OVER_CARD 默认说明必须包含判负警示")
	assert_false(av_go.is_interactive, "create_display_card 快捷方法必须禁用交互")
	_assert_no_white_zero_placeholder(av_go, "GAME_OVER_CARD默认")
	await _free_node_sync(v_go_default)

	var c_go_custom := _make_card_instance(101009, CardDefinition.CardType.GAME_OVER_CARD, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, &"", "自定义终局警报：摸到即败北")
	var v_go_custom := CardViewFactory.create_card_view(c_go_custom, CardViewFactory.DisplayContext.DIALOG_PREVIEW)
	await _mount_control(v_go_custom)
	assert_true(v_go_custom is AbilityCardView, "自定义说明 GAME_OVER_CARD 必须分发至 AbilityCardView")
	assert_equal((v_go_custom as AbilityCardView).desc_label.text, "自定义终局警报：摸到即败北", "GAME_OVER_CARD 应优先使用非空 definition.description")
	_assert_no_white_zero_placeholder(v_go_custom, "GAME_OVER_CARD自定义")
	await _free_node_sync(v_go_custom)

	# 8. 空值与脏数据防御
	assert_equal(CardViewFactory.create_card_view(null), null, "传入 null CardInstance 必须安全返回 null")
	var c_bad := CardInstance.new(101099, null, -1)
	assert_equal(CardViewFactory.create_card_view(c_bad), null, "传入 definition == null 的 CardInstance 必须安全返回 null")
	assert_equal(CardViewFactory.create_interactive_card(null), null, "create_interactive_card(null) 必须安全返回 null")
	assert_equal(CardViewFactory.create_display_card(null), null, "create_display_card(null) 必须安全返回 null")
	CardViewFactory.configure_card_view(null, CardViewFactory.DisplayContext.DIALOG_PREVIEW)
	assert_equal(CardViewFactory.extract_tooltip_text(null), "", "extract_tooltip_text(null) 必须返回空字符串")
	CardViewFactory.set_mouse_passthrough_recursive(null, true)
	assert_true(true, "空值防御方法链调用均安全完成不崩溃")

# ------------------------------------------------------------------------------
# AC-2：全量 11 位永恒者能力卡 + 兼容条目 + Fallback 规范化与母本交叉核验
# ------------------------------------------------------------------------------
func test_101_ac2_all_eternal_abilities_and_fallback_mapping() -> void:
	print("  >>> [AC-2] 核验 11 张永恒者能力卡、兼容条目、ABILITY_ET_ 规范化与 EternalDatabase 母本交叉核验")

	# 1. 母本数据核对：确认 EternalDatabase 12 位永恒者中 11 位有专属能力，吸血鬼无专属能力但含 2 张 R 牌
	var all_eternals := EternalDatabase.get_all_eternals()
	assert_equal(all_eternals.size(), 12, "EternalDatabase 必须包含全部 12 位永恒者")
	var ab_count := 0
	var vampire_rare_count := 0
	for et in all_eternals:
		if et.get("id") == &"ET_VAMPIRE":
			for item in et.get("deck_spec", []):
				if bool(item.get("is_rare", false)):
					vampire_rare_count += 1
				assert_false(bool(item.get("is_ability", false)), "吸血鬼不应存在专属能力卡")
		else:
			var has_ab := false
			for item in et.get("deck_spec", []):
				if bool(item.get("is_ability", false)):
					has_ab = true
			assert_true(has_ab, "永恒者 %s 必须配置专属能力卡" % str(et.get("id")))
			ab_count += 1
	assert_equal(ab_count, 11, "12 位永恒者中必须恰好有 11 位拥有专属能力卡")
	assert_equal(vampire_rare_count, 2, "吸血鬼必须拥有 2 张万能神鹿 R 牌")

	# 2. 全部 11 张能力卡 + 兼容卡 + Fallback 映射表核对（依据 PRD 第 5.1 节）
	var expected_specs := [
		{"id": &"ABILITY_PHOENIX", "title": "不死火鸟之羽", "symbol": "🔥", "kw": "关卡 A"},
		{"id": &"ABILITY_MERMAID", "title": "海妖潮汐之泪", "symbol": "🧜", "kw": "关卡 A"},
		{"id": &"ABILITY_KING", "title": "先王统御王权", "symbol": "👑", "kw": "关卡 A"},
		{"id": &"ABILITY_FAIRY", "title": "妖精幻境之尘", "symbol": "🧚", "kw": "关卡 A"},
		{"id": &"ABILITY_GHOST", "title": "摄魂洞察", "symbol": "👻", "kw": "揭示"},
		{"id": &"ABILITY_SKELETON", "title": "亡者复苏之骨", "symbol": "💀", "kw": "心心"},
		{"id": &"ABILITY_WITCH", "title": "炼金秘药之釜", "symbol": "🧙", "kw": "宝石"},
		{"id": &"ABILITY_MEDUSA", "title": "石化之眸", "symbol": "🐍", "kw": "旋涡"},
		{"id": &"ABILITY_MINOTAUR", "title": "蛮牛撼地置换", "symbol": "🐂", "kw": "R 牌"},
		{"id": &"ABILITY_KRAKEN", "title": "深渊巨触捞取", "symbol": "🐙", "kw": "生命之河"},
		{"id": &"ABILITY_MUMMY", "title": "法老亡魂引渡", "symbol": "🧟", "kw": "3 张"},
		{"id": &"ABILITY_REFRESH_HEART", "title": "涌潮之泉", "symbol": "♥", "kw": "心心"},
		{"id": &"ABILITY_ET_PHOENIX", "title": "不死火鸟之羽", "symbol": "🔥", "kw": "关卡 A"},
		{"id": &"ABILITY_ET_MUMMY", "title": "法老亡魂引渡", "symbol": "🧟", "kw": "3 张"},
	]

	for idx in range(expected_specs.size()):
		var spec: Dictionary = expected_specs[idx]
		var ab_id: StringName = spec["id"]
		var exp_title: String = spec["title"]
		var exp_sym: String = spec["symbol"]
		var kw: String = spec["kw"]

		# 路径 A：description 为空时回退默认说明
		var card_empty_desc := _make_card_instance(102000 + idx, CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, ab_id, "")
		var cv_a := CardViewFactory.create_card_view(card_empty_desc, CardViewFactory.DisplayContext.DIALOG_PREVIEW)
		await _mount_control(cv_a)
		assert_true(cv_a is AbilityCardView, "%s 必须创建为 AbilityCardView" % String(ab_id))
		var av_a := cv_a as AbilityCardView
		assert_equal(av_a.title_label.text, exp_title, "%s 标题应为 '%s'" % [String(ab_id), exp_title])
		assert_equal(av_a.icon_label.text, exp_sym, "%s 图腾图标应为 '%s'" % [String(ab_id), exp_sym])
		assert_not_equal(av_a.title_label.text, "秘技卡", "%s 严禁退化为 '秘技卡'" % String(ab_id))
		assert_not_equal(av_a.icon_label.text, "★", "%s 严禁退化为 '★'" % String(ab_id))
		assert_true(av_a.desc_label.text.contains(kw), "%s 默认描述应包含关键词 '%s'" % [String(ab_id), kw])
		assert_true(av_a.tooltip_text.contains(exp_title) and av_a.tooltip_text.contains(kw), "%s tooltip_text 必须包含标题与效果说明" % String(ab_id))
		_assert_no_white_zero_placeholder(av_a, String(ab_id))
		await _free_node_sync(cv_a)

		# 路径 B：description 非空时优先展示注入文案
		var custom_desc := "QA注入专属说明_%s" % String(ab_id)
		var card_custom_desc := _make_card_instance(102100 + idx, CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, ab_id, custom_desc)
		var cv_b := CardViewFactory.create_card_view(card_custom_desc, CardViewFactory.DisplayContext.INTERACTIVE_HAND)
		await _mount_control(cv_b)
		var av_b := cv_b as AbilityCardView
		assert_equal(av_b.desc_label.text, custom_desc, "%s 非空 definition.description 必须优先展示" % String(ab_id))
		assert_true(av_b.tooltip_text.contains(custom_desc), "%s tooltip_text 必须同步展示自定义说明" % String(ab_id))
		await _free_node_sync(cv_b)

	# 3. 未知自定义能力卡仍应保留友好兜底，不崩溃也不显示 "0"
	var card_unknown := _make_card_instance(102999, CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, &"ABILITY_CUSTOM_TEST", "未知能力测试说明")
	var cv_unk := CardViewFactory.create_card_view(card_unknown, CardViewFactory.DisplayContext.DIALOG_PREVIEW)
	await _mount_control(cv_unk)
	assert_true(cv_unk is AbilityCardView, "未知能力卡必须分发至 AbilityCardView")
	assert_equal((cv_unk as AbilityCardView).title_label.text, "秘技卡", "未知能力卡保留 '秘技卡' 兜底")
	assert_equal((cv_unk as AbilityCardView).desc_label.text, "未知能力测试说明", "未知能力卡必须展示传入说明")
	_assert_no_white_zero_placeholder(cv_unk, "UNKNOWN_ABILITY")
	await _free_node_sync(cv_unk)

# ------------------------------------------------------------------------------
# AC-3：展示态防穿透、抑光、_ready() 免疫与 Tooltip 宿主透传
# ------------------------------------------------------------------------------
func test_101_ac3_display_contexts_ready_immunity_and_tooltip_host() -> void:
	print("  >>> [AC-3] 核验 DisplayContext 入树前后防穿透、R牌/能力卡抑光与 _ready() 免疫")

	var rare_card := _make_card_instance(103001, CardDefinition.CardType.RARE, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.RARE, &"", "", &"RARE_AC3")
	var ability_card := _make_card_instance(103002, CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, &"ABILITY_WITCH")

	# 1. 四种非手牌展示上下文入树触发 _ready() 后全部免疫覆写
	var passive_contexts := [
		{"ctx": CardViewFactory.DisplayContext.DIALOG_PREVIEW, "name": "DIALOG_PREVIEW", "expect_suppress": true},
		{"ctx": CardViewFactory.DisplayContext.REWARD_STACK, "name": "REWARD_STACK", "expect_suppress": true},
		{"ctx": CardViewFactory.DisplayContext.FIELD_SLOT, "name": "FIELD_SLOT", "expect_suppress": false},
		{"ctx": CardViewFactory.DisplayContext.RIVER_SLOT, "name": "RIVER_SLOT", "expect_suppress": false},
	]

	for entry in passive_contexts:
		var ctx: CardViewFactory.DisplayContext = entry["ctx"]
		var cname: String = entry["name"]
		var exp_sup: bool = entry["expect_suppress"]

		var host_btn := Button.new()
		host_btn.name = "HostBtn_" + cname
		var cv_rare := CardViewFactory.create_card_view(rare_card, ctx, {CardViewFactory.OPT_TOOLTIP_HOST: host_btn})
		await _mount_control(host_btn)
		await _mount_control(cv_rare)

		assert_false(cv_rare.get("is_interactive"), "%s 下 R 牌 _ready() 后 is_interactive 必须为 false" % cname)
		assert_equal(cv_rare.mouse_default_cursor_shape, Control.CURSOR_ARROW, "%s 下光标形状应为 CURSOR_ARROW" % cname)
		_assert_recursive_mouse_filter(cv_rare, Control.MOUSE_FILTER_IGNORE, Control.MOUSE_FILTER_IGNORE, cname + "_RARE")
		assert_equal(cv_rare.get("suppress_aura_glow"), exp_sup, "%s 下 R 牌 suppress_aura_glow 应为 %s" % [cname, str(exp_sup)])
		assert_equal((cv_rare as NumberCardView).should_draw_rare_inner_frame(), not exp_sup, "%s 下 should_draw_rare_inner_frame 应为 %s" % [cname, str(not exp_sup)])
		assert_true(host_btn.tooltip_text.contains("R牌"), "%s 下 OPT_TOOLTIP_HOST 在 _ready() 后必须保留 R 牌 Tooltip" % cname)

		await _free_node_sync(cv_rare)
		await _free_node_sync(host_btn)

		# 同样验证 AbilityCardView
		var host_ab_btn := Button.new()
		var cv_ab := CardViewFactory.create_card_view(ability_card, ctx, {CardViewFactory.OPT_TOOLTIP_HOST: host_ab_btn})
		await _mount_control(host_ab_btn)
		await _mount_control(cv_ab)
		assert_false(cv_ab.get("is_interactive"), "%s 下能力卡 _ready() 后 is_interactive 必须为 false" % cname)
		_assert_recursive_mouse_filter(cv_ab, Control.MOUSE_FILTER_IGNORE, Control.MOUSE_FILTER_IGNORE, cname + "_ABILITY")
		assert_equal(cv_ab.get("suppress_aura_glow"), exp_sup, "%s 下能力卡 suppress_aura_glow 应为 %s" % [cname, str(exp_sup)])
		assert_true(host_ab_btn.tooltip_text.contains("炼金秘药之釜"), "%s 下能力卡必须透传完整 Tooltip 到宿主" % cname)
		await _free_node_sync(cv_ab)
		await _free_node_sync(host_ab_btn)

	# 2. REWARD_STACK 底层卡 (OPT_IS_STACKED_BOTTOM: true) 阴影必须归 0
	var cv_bottom := CardViewFactory.create_card_view(rare_card, CardViewFactory.DisplayContext.REWARD_STACK, {
		CardViewFactory.OPT_IS_STACKED_BOTTOM: true
	})
	await _mount_control(cv_bottom)
	assert_true(cv_bottom.get("suppress_aura_glow"), "REWARD_STACK 底层卡必须抑制外溢光晕")
	assert_true(cv_bottom.get("is_stacked_bottom"), "REWARD_STACK 底层卡 is_stacked_bottom 必须为 true")
	assert_equal(_get_bg_shadow_size(cv_bottom), 0, "REWARD_STACK 底层卡入树后阴影尺寸必须严格归 0")
	await _free_node_sync(cv_bottom)

	# 3. INTERACTIVE_HAND 下：根 STOP、子 IGNORE、允许交互与流光
	var cv_hand := CardViewFactory.create_card_view(rare_card, CardViewFactory.DisplayContext.INTERACTIVE_HAND)
	await _mount_control(cv_hand)
	assert_true(cv_hand.get("is_interactive"), "INTERACTIVE_HAND 下 is_interactive 必须为 true")
	assert_equal(cv_hand.mouse_default_cursor_shape, Control.CURSOR_POINTING_HAND, "INTERACTIVE_HAND 下光标形状必须为手型")
	assert_false(cv_hand.get("suppress_aura_glow"), "INTERACTIVE_HAND 下 R 牌不允许抑制流光")
	assert_true((cv_hand as NumberCardView).should_draw_rare_inner_frame(), "INTERACTIVE_HAND 下 R 牌必须保留内层流光边框")
	_assert_recursive_mouse_filter(cv_hand, Control.MOUSE_FILTER_STOP, Control.MOUSE_FILTER_IGNORE, "INTERACTIVE_HAND")

	# 4. 已入树节点通过 configure_card_view 动态复用切换上下文
	var dynamic_host := Control.new()
	await _mount_control(dynamic_host)
	CardViewFactory.configure_card_view(cv_hand, CardViewFactory.DisplayContext.REWARD_STACK, {
		CardViewFactory.OPT_IS_STACKED_BOTTOM: true,
		CardViewFactory.OPT_TOOLTIP_HOST: dynamic_host
	})
	assert_false(cv_hand.get("is_interactive"), "已入树节点重配为 REWARD_STACK 后应立即禁用交互")
	_assert_recursive_mouse_filter(cv_hand, Control.MOUSE_FILTER_IGNORE, Control.MOUSE_FILTER_IGNORE, "DYNAMIC_REWARD_STACK")
	assert_equal(_get_bg_shadow_size(cv_hand), 0, "已入树节点重配为底层叠放后阴影应立即归 0")
	assert_true(dynamic_host.tooltip_text.contains("R牌"), "已入树节点重配时应同步透传 Tooltip")
	await _free_node_sync(dynamic_host)
	await _free_node_sync(cv_hand)

	# 5. 逆向打压：入树前绑定 OPT_TOOLTIP_HOST，但在 _ready() 之前提前释放宿主不崩溃
	var doomed_host := Button.new()
	var cv_orphan := CardViewFactory.create_card_view(ability_card, CardViewFactory.DisplayContext.DIALOG_PREVIEW, {
		CardViewFactory.OPT_TOOLTIP_HOST: doomed_host
	})
	doomed_host.free()
	await _mount_control(cv_orphan)
	assert_false(cv_orphan.get("is_interactive"), "宿主提前销毁时，卡视图入树回调仍应安全生效且无野指针崩溃")
	await _free_node_sync(cv_orphan)

# ------------------------------------------------------------------------------
# AC-4：尺寸预设 (COMPACT / CUSTOM) 与缩放/锚点保持
# ------------------------------------------------------------------------------
func test_101_ac4_size_presets_scale_and_pivot_stability() -> void:
	print("  >>> [AC-4] 核验 TOOLTIP_MINI(COMPACT) 与 CUSTOM + OPT_SCALE 入树后尺寸与中心锚点稳定性")

	var num_card := _make_card_instance(104001, CardDefinition.CardType.NUMBER, 9, CardDefinition.CardColor.PURPLE)
	var ab_card := _make_card_instance(104002, CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, &"ABILITY_PHOENIX")

	# 1. TOOLTIP_MINI 默认 COMPACT (85 x 119)
	var v_mini := CardViewFactory.create_card_view(num_card, CardViewFactory.DisplayContext.TOOLTIP_MINI)
	await _mount_control(v_mini)
	assert_equal(v_mini.custom_minimum_size, ThemeStyles.CARD_SIZE_COMPACT, "TOOLTIP_MINI 入树后 custom_minimum_size 必须保持 COMPACT")
	assert_equal(v_mini.size, ThemeStyles.CARD_SIZE_COMPACT, "TOOLTIP_MINI 入树后 size 必须保持 COMPACT")
	assert_equal(v_mini.pivot_offset, ThemeStyles.CARD_SIZE_COMPACT * 0.5, "TOOLTIP_MINI pivot_offset 必须等于 size * 0.5")
	assert_true(v_mini.get("suppress_aura_glow"), "TOOLTIP_MINI 必须抑制外溢光晕")
	_assert_recursive_mouse_filter(v_mini, Control.MOUSE_FILTER_IGNORE, Control.MOUSE_FILTER_IGNORE, "TOOLTIP_MINI")
	await _free_node_sync(v_mini)

	# 2. CUSTOM + OPT_SCALE (NumberCardView & AbilityCardView)
	var target_sz := Vector2(96, 134)
	var target_scale := Vector2(0.9, 0.9)
	var custom_opts := {
		CardViewFactory.OPT_SIZE_PRESET: CardViewFactory.SizePreset.CUSTOM,
		CardViewFactory.OPT_CUSTOM_SIZE: target_sz,
		CardViewFactory.OPT_SCALE: target_scale
	}

	for pair in [{"card": num_card, "tag": "CUSTOM_NUMBER"}, {"card": ab_card, "tag": "CUSTOM_ABILITY"}]:
		var cv := CardViewFactory.create_card_view(pair["card"], CardViewFactory.DisplayContext.DIALOG_PREVIEW, custom_opts)
		await _mount_control(cv)
		var tag: String = pair["tag"]
		assert_equal(cv.custom_minimum_size, target_sz, "%s _ready() 后 custom_minimum_size 必须保持 (96,134)" % tag)
		assert_equal(cv.size, target_sz, "%s _ready() 后 size 必须保持 (96,134)" % tag)
		assert_equal(cv.scale, target_scale, "%s _ready() 后 scale 必须保持 (0.9,0.9)" % tag)
		assert_equal(cv.pivot_offset, target_sz * 0.5, "%s _ready() 后 pivot_offset 必须保持 size * 0.5" % tag)
		await _free_node_sync(cv)

	# 3. 边界极值：非法负 CUSTOM 尺寸安全回退到 CARD_SIZE_NORMAL；resolve_options 兼容 String 键
	var bad_custom := CardViewFactory.create_card_view(num_card, CardViewFactory.DisplayContext.DIALOG_PREVIEW, {
		"size_preset": CardViewFactory.SizePreset.CUSTOM,
		"custom_size": Vector2(-10, 0)
	})
	await _mount_control(bad_custom)
	assert_equal(bad_custom.size, ThemeStyles.CARD_SIZE_NORMAL, "非法负 CUSTOM 尺寸必须安全回退至 CARD_SIZE_NORMAL")
	await _free_node_sync(bad_custom)

# ------------------------------------------------------------------------------
# AC-5：调用方迁移审计、BoardView/CardSlot/Vortex 端到端流转与 1920x1080 几何审计
# ------------------------------------------------------------------------------
func test_101_ac5_caller_migration_e2e_board_vortex_and_geometry_audit() -> void:
	print("  >>> [AC-5] 核验调用方去重迁移、兼容门面、CardSlot 清空归零与 1920x1080 实机几何审计")

	# 1. 静态源码去重审计：确认不再各自重复 preload 卡牌视图预制体
	var migration_files := [
		"res://scenes/board/BoardView.gd",
		"res://scenes/ui/VortexInspectDialog.gd",
		"res://scenes/board/presenters/BoardHandPresenter.gd",
		"res://scenes/board/presenters/BoardRiverPresenter.gd"
	]
	for fpath in migration_files:
		var content := FileAccess.get_file_as_string(fpath)
		assert_true(content != "", "必须能读取已迁移文件: %s" % fpath)
		assert_false(content.contains("NumberCardView.tscn"), "%s 不得再重复 preload NumberCardView.tscn" % fpath)
		assert_false(content.contains("AbilityCardView.tscn"), "%s 不得再重复 preload AbilityCardView.tscn" % fpath)
		assert_true(content.contains("CardViewFactory"), "%s 必须接入 CardViewFactory" % fpath)

	# 2. 挂载真实 BoardView (1920x1080) + GameEngine
	var board: BoardView = PREFAB_BOARD_VIEW.instantiate()
	var host := await _mount_1080p_host(board)
	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("stage_a")
	engine.initialize_stage_a(cfg, 10101)
	board.setup(engine)
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	await tree.process_frame

	var st := engine.get_state()

	# 3. 核验 BoardView.create_card_view_for_instance() 向后兼容门面
	var facade_card := _make_card_instance(105001, CardDefinition.CardType.NUMBER, 3, CardDefinition.CardColor.GREEN)
	var facade_view := board.create_card_view_for_instance(facade_card)
	assert_true(facade_view is NumberCardView, "BoardView.create_card_view_for_instance() 兼容门面必须正常返回 NumberCardView")
	assert_true(facade_view.get("is_interactive"), "兼容门面默认应返回可交互手牌视图")
	facade_view.free()
	assert_equal(board.create_card_view_for_instance(null), null, "兼容门面传入 null 必须安全返回 null")

	# 4. 在场域、河流（含 Slot 5 多张 R 牌叠放）、手牌与漩涡中填入全种类卡牌
	var fld_num := _make_card_instance(105101, CardDefinition.CardType.NUMBER, 7, CardDefinition.CardColor.RED)
	var fld_dual := _make_card_instance(105102, CardDefinition.CardType.DUAL_COLOR, 6, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.YELLOW, CardDefinition.Rarity.SPECIAL)
	var fld_camp := CardInstance.new(105103, CardFactory.get_camp_reward_definition(), -1)
	var fld_mino := _make_card_instance(105104, CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, &"ABILITY_MINOTAUR")
	fld_mino.current_zone = CardInstance.Zone.FIELD

	for c in [fld_num, fld_dual, fld_camp, fld_mino]:
		st.card_instances[c.instance_id] = c

	st.field.set_card_at(0, 0, fld_num.instance_id)
	st.field.set_card_at(0, 1, fld_dual.instance_id)
	st.field.set_card_at(1, 0, fld_camp.instance_id)
	st.field.set_card_at(2, 0, fld_mino.instance_id)

	# 河流前 5 格（Slot 0~4）及 Slot 5 堆叠 3 张 R 牌
	var r0 := _make_card_instance(105201, CardDefinition.CardType.NUMBER, 2, CardDefinition.CardColor.GREEN)
	var r5_a := _make_card_instance(105202, CardDefinition.CardType.RARE, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.RARE, &"", "", &"RARE_R5_A")
	var r5_b := _make_card_instance(105203, CardDefinition.CardType.RARE, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.RARE, &"", "", &"RARE_R5_B")
	var r5_c := _make_card_instance(105204, CardDefinition.CardType.RARE, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.RARE, &"", "", &"RARE_R5_C")
	for c in [r0, r5_a, r5_b, r5_c]:
		st.card_instances[c.instance_id] = c
	st.river_cards = [r0.instance_id]
	st.river_rare_deck = [r5_a.instance_id, r5_b.instance_id, r5_c.instance_id]

	# 手牌加入能力卡（含 3 组代表）与数字卡
	var h_phoenix := _make_card_instance(105301, CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, &"ABILITY_PHOENIX")
	var h_ghost := _make_card_instance(105302, CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, &"ABILITY_GHOST")
	var h_kraken := _make_card_instance(105303, CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, &"ABILITY_KRAKEN")
	for c in [h_phoenix, h_ghost, h_kraken]:
		st.card_instances[c.instance_id] = c
		st.players[0].hand.append(c.instance_id)

	board.refresh_all()
	await tree.process_frame
	await tree.process_frame

	# 验证场地卡槽 Tooltip 透传与防穿透
	var slot_0_0: CardSlot = board.field_slot_nodes[0][0]
	var slot_2_0: CardSlot = board.field_slot_nodes[2][0]
	assert_true(slot_0_0.is_occupied(), "场地槽 (0,0) 应处于占用状态")
	assert_true(slot_0_0.tooltip_text.contains("7"), "场地槽 (0,0) 必须透传数字牌 Tooltip")
	assert_true(slot_2_0.current_card_view is AbilityCardView, "场地槽 (2,0) 留场米诺陶必须为 AbilityCardView")
	assert_true(slot_2_0.tooltip_text.contains("蛮牛撼地置换"), "场地槽 (2,0) 必须透传米诺陶能力卡 Tooltip")
	_assert_recursive_mouse_filter(slot_0_0.current_card_view, Control.MOUSE_FILTER_IGNORE, Control.MOUSE_FILTER_IGNORE, "BOARD_FIELD_SLOT")

	# 验证河流 Slot 0 防穿透与 Slot 5 叠放 R 牌抑光与底层零阴影
	var river_slot_0: CardSlot = board.river_slot_nodes[0]
	assert_true(river_slot_0.is_occupied(), "河流 Slot 0 应处于占用状态")
	assert_true(river_slot_0.tooltip_text.contains("2"), "河流 Slot 0 必须透传数字牌 Tooltip")
	_assert_recursive_mouse_filter(river_slot_0.current_card_view, Control.MOUSE_FILTER_IGNORE, Control.MOUSE_FILTER_IGNORE, "BOARD_RIVER_SLOT_0")

	var river_slot_5: CardSlot = board.river_slot_nodes[5]
	assert_equal(river_slot_5.stacked_card_views.size(), 3, "河流 Slot 5 必须堆叠 3 张 R 牌视图")
	for i in range(3):
		var stacked_cv := river_slot_5.stacked_card_views[i]
		assert_true(stacked_cv.get("suppress_aura_glow"), "河流 Slot 5 第 %d 张 R 牌必须抑制外溢光晕" % i)
		if i < 2:
			assert_equal(_get_bg_shadow_size(stacked_cv), 0, "河流 Slot 5 底层 R 牌 #%d 阴影必须归 0" % i)

	# 5. 验证清行 / 清槽后 CardSlot.clear_card_view() 严格清空 tooltip_text（防止残留旧牌 Tooltip）
	st.field.clear_slot(0, 0)
	st.field.clear_slot(2, 0)
	board.refresh_all()
	await tree.process_frame
	await tree.process_frame
	assert_false(slot_0_0.is_occupied(), "清槽后场地槽 (0,0) 必须解除占用")
	assert_equal(slot_0_0.tooltip_text, "", "CardSlot.clear_card_view() 后必须清空残留 tooltip_text")
	assert_equal(slot_2_0.tooltip_text, "", "米诺陶清槽后 CardSlot.tooltip_text 必须同步清空")

	# 6. 通过 VortexSlot 真实信号打开弃牌区弹窗（包含 11 张永恒者能力卡中的代表 + GAME_OVER_CARD + R 牌 + 营地卡）
	var vx_go := _make_card_instance(105401, CardDefinition.CardType.GAME_OVER_CARD)
	var vx_medusa := _make_card_instance(105402, CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, &"ABILITY_MEDUSA")
	var vx_skeleton := _make_card_instance(105403, CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, &"ABILITY_SKELETON")
	var vx_mummy := _make_card_instance(105404, CardDefinition.CardType.ABILITY, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.SPECIAL, &"ABILITY_ET_MUMMY")
	var vx_rare := _make_card_instance(105405, CardDefinition.CardType.RARE, 0, CardDefinition.CardColor.NONE, CardDefinition.CardColor.NONE, CardDefinition.Rarity.RARE, &"", "", &"RARE_VX")
	for c in [vx_go, vx_medusa, vx_skeleton, vx_mummy, vx_rare]:
		st.card_instances[c.instance_id] = c
		st.vortex_cards.append(c.instance_id)

	board.vortex_slot.inspect_requested.emit()
	await tree.create_timer(0.25).timeout
	await tree.process_frame
	await tree.process_frame

	var dlg := board.vortex_inspect_dialog
	assert_true(dlg != null and dlg.visible, "VortexSlot 触发后必须打开 VortexInspectDialog")
	assert_equal(dlg.cards_grid.get_child_count(), 5, "弃牌区弹窗必须完整渲染 5 张混合卡牌")

	var btn_go := dlg.cards_grid.get_child(0) as Button
	var cv_go := btn_go.get_node("CardCenter").get_child(0) as Control
	assert_true(cv_go is AbilityCardView, "弃牌区 GAME_OVER_CARD 必须渲染为 AbilityCardView")
	assert_equal((cv_go as AbilityCardView).title_label.text, "游戏结束", "弃牌区 GAME_OVER_CARD 必须展示 '游戏结束'")
	assert_true(btn_go.tooltip_text.contains("游戏结束"), "弃牌区 GAME_OVER_CARD 按钮必须透传 Tooltip")
	_assert_no_white_zero_placeholder(cv_go, "VORTEX_GAME_OVER")
	_assert_recursive_mouse_filter(cv_go, Control.MOUSE_FILTER_IGNORE, Control.MOUSE_FILTER_IGNORE, "VORTEX_GAME_OVER")

	var btn_mummy := dlg.cards_grid.get_child(3) as Button
	var cv_mummy := btn_mummy.get_node("CardCenter").get_child(0) as Control
	assert_true(cv_mummy is AbilityCardView, "弃牌区 ABILITY_ET_MUMMY 必须规范化并渲染为 AbilityCardView")
	assert_equal((cv_mummy as AbilityCardView).title_label.text, "法老亡魂引渡", "弃牌区 ABILITY_ET_MUMMY 必须展示 '法老亡魂引渡'")
	assert_true(btn_mummy.tooltip_text.contains("法老亡魂引渡"), "弃牌区按钮必须透传木乃伊能力 Tooltip")

	# 7. 1920x1080 UIGeometryAuditor 全场景几何审计
	var audit_res := UIGeometryAuditor.audit_tree(board, true)
	if not audit_res.passed:
		for iss in audit_res.issues:
			print("    ⚠️ UIGeometryAuditor 异常: ", iss)
	assert_true(audit_res.passed, "1920x1080 真实 BoardView + VortexInspectDialog 全量几何审计必须零问题")

	# 8. 正常关闭弹窗并再做一次 BoardView 常态几何审计
	dlg.close_btn.pressed.emit()
	await tree.create_timer(0.20).timeout
	await tree.process_frame
	assert_false(dlg.visible, "点击关闭按钮后弃牌区弹窗必须隐藏")

	var audit_board_only := UIGeometryAuditor.audit_tree(board, true)
	if not audit_board_only.passed:
		for iss in audit_board_only.issues:
			print("    ⚠️ BoardView 常态几何审计异常: ", iss)
	assert_true(audit_board_only.passed, "1920x1080 关闭弹窗后 BoardView 常态几何审计必须零问题")

	await _free_node_sync(host)
