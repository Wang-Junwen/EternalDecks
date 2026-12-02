# tests/ui/test_gem_purify_vfx_and_icon.gd
# Task #98 (宝石净化飞向诅咒消散动效 & 全局 💎 图标统一专项测试)
class_name TestGemPurifyVFXAndIcon
extends TestCase

func get_suite_name() -> String:
	return "【任务 #98】宝石净化飞向诅咒消散 & 全局 💎 图标统一专项测试"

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

func run() -> void:
	await test_purified_state_hides_jewel_badge_and_cleans_labels()
	await test_curse_anchor_position_below_portrait()
	await test_jewel_fly_to_curse_impact_disappear_and_fallback()
	await test_unified_diamond_emoji_icon_in_workshop()
	await test_witch_ability_purify_triggers_vfx_and_sync_ticket()

## 1. 验证 PURIFIED 态下 JewelBadge.visible == false，底部文案更新为 ✦ 已净化 ✦ / ✔ 诅咒已解除，EternalCardView 同步为 ✦✔
func test_purified_state_hides_jewel_badge_and_cleans_labels() -> void:
	print("  >>> 子测试 1: 验证 PURIFIED 态隐藏 JewelBadge 且清理立绘遮挡与文案")
	var revival_scene: PackedScene = load("res://scenes/board/RevivalAreaView.tscn")
	var view: RevivalAreaView = revival_scene.instantiate() as RevivalAreaView
	await _mount_scene(view)

	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var st := engine.get_state()
	st.revival_shrine.append(&"ET_PHOENIX")
	var et := st.get_eternal(&"ET_PHOENIX")
	et.status = EternalState.Status.PURIFIED

	view.setup(engine)
	await view.get_tree().process_frame

	var slot0: PanelContainer = view.slot_panels[0]
	var jewel_badge: Label = slot0.find_child("JewelBadge", true, false) as Label
	var name_lbl: Label = slot0.find_child("EternalName", true, false) as Label
	var curse_lbl: Label = slot0.find_child("CurseLabel", true, false) as Label

	assert_not_null(jewel_badge, "JewelBadge 节点应保留以兼容查找")
	assert_false(jewel_badge.visible, "PURIFIED 态严禁在立绘上方常驻显示 JewelBadge")
	assert_equal(name_lbl.text, "✦ 已净化 ✦", "PURIFIED 态标题应为 '✦ 已净化 ✦'")
	assert_equal(curse_lbl.text, "✔ 诅咒已解除", "PURIFIED 态诅咒区文案应为 '✔ 诅咒已解除'")
	assert_false(curse_lbl.text.contains("💎"), "PURIFIED 态诅咒区文案不应残留 💎")

	# 校验 EternalCardView 同步清理为 ✦✔
	var et_card_scene: PackedScene = load("res://scenes/cards/EternalCardView.tscn")
	var et_card: EternalCardView = et_card_scene.instantiate() as EternalCardView
	await _mount_scene(et_card)
	et_card.setup_from_state(et)
	assert_equal(et_card.purged_icon_label.text, "✦✔", "EternalCardView 净化态徽标应为 '✦✔'")

	await _unmount_and_free(et_card)
	await _unmount_and_free(view)

## 2. 验证诅咒锚点接口定位在立绘下方诅咒区
func test_curse_anchor_position_below_portrait() -> void:
	print("  >>> 子测试 2: 验证 get_curse_anchor_global_pos 与 get_curse_area_node 精准定位诅咒区域")
	var revival_scene: PackedScene = load("res://scenes/board/RevivalAreaView.tscn")
	var view: RevivalAreaView = revival_scene.instantiate() as RevivalAreaView
	await _mount_scene(view)

	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var st := engine.get_state()
	st.revival_shrine.append(&"ET_PHOENIX")
	st.get_eternal(&"ET_PHOENIX").status = EternalState.Status.AWAKENED

	view.setup(engine)
	await view.get_tree().process_frame
	await view.get_tree().process_frame

	var curse_node := view.get_curse_area_node(0)
	assert_not_null(curse_node, "get_curse_area_node(0) 必须返回有效控件")

	var slot0 := view.slot_panels[0]
	var portrait := slot0.find_child("PortraitCenter", true, false) as Control
	assert_not_null(portrait, "PortraitCenter 节点应存在")

	var portrait_center_y := portrait.global_position.y + portrait.size.y * 0.5
	var curse_anchor := view.get_curse_anchor_global_pos(0)
	assert_true(curse_anchor.y > portrait_center_y, "诅咒锚点 Y 坐标 (%.1f) 必须严格大于立绘中心 Y (%.1f)" % [curse_anchor.y, portrait_center_y])

	await _unmount_and_free(view)

## 3. 验证宝石飞向诅咒位置 -> 命中触发 on_impact -> 爆散消散 queue_free -> 触发 on_finished；以及未入树安全降级
func test_jewel_fly_to_curse_impact_disappear_and_fallback() -> void:
	print("  >>> 子测试 3: 验证宝石飞向诅咒锚点、命中回调、消散销毁及未入树安全降级")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate() as BoardView
	await _mount_scene(board)

	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	await board.get_tree().process_frame

	var target_slot := board.revival_area.slot_panels[0]
	var curse_pos := board.revival_area.get_curse_anchor_global_pos(0)

	var order_log: Array[String] = []
	CardAnimator.animate_jewel_fly_and_purify(
		Vector2(120, 420),
		target_slot,
		board,
		board.get_tree(),
		0.05,
		func(): order_log.append("finished"),
		curse_pos,
		func(): order_log.append("impact")
	)

	# 启动瞬间场景中应存在挂载至 UILayers.LAYER_FX 的临时飞行宝石节点
	var fx_node := board.find_child("FlyingJewelPurifyFX", true, false) as Label
	assert_not_null(fx_node, "飞行期间应创建临时 FlyingJewelPurifyFX 节点")
	if fx_node != null:
		assert_equal(fx_node.text, "💎", "飞行节点文本必须为 '💎'")
		assert_equal(UILayers.get_effective_canvas_layer(fx_node), UILayers.LAYER_FX, "飞行节点必须挂载至 UILayers.LAYER_FX 层")

	# 等待动画播完并销毁
	var waited := 0
	while order_log.size() < 2 and waited < 60:
		await board.get_tree().process_frame
		waited += 1
	await board.get_tree().process_frame

	assert_equal(order_log.size(), 2, "应依次触发 impact 与 finished 回调")
	assert_equal(order_log[0], "impact", "必须先在命中瞬间触发 on_impact")
	assert_equal(order_log[1], "finished", "必须在余韵结束后触发 on_finished")
	assert_true(board.find_child("FlyingJewelPurifyFX", true, false) == null, "动画结束后飞行宝石节点必须被 queue_free 彻底销毁，无残留")

	# 验证未入树容器安全降级（不抛异常且立即触发 impact + finished）
	var detached_parent := Control.new()
	var fallback_log: Array[String] = []
	CardAnimator.animate_jewel_fly_and_purify(
		Vector2.ZERO,
		null,
		detached_parent,
		board.get_tree(),
		0.48,
		func(): fallback_log.append("finished"),
		Vector2(100, 100),
		func(): fallback_log.append("impact")
	)
	assert_equal(fallback_log.size(), 2, "未入树容器安全降级必须立即触发 on_impact 与 on_finished")
	detached_parent.free()

	await _unmount_and_free(board)

## 4. 验证全局宝石图标统一为 💎（8 大配方内嵌 JewelToken + 可用/已消耗视觉区分 + Tooltip）
func test_unified_diamond_emoji_icon_in_workshop() -> void:
	print("  >>> 子测试 4: 验证宝石工坊 8 大配方内嵌 JewelToken 统一渲染 💎 与状态区分")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate() as BoardView
	await _mount_scene(board)

	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	board.setup(engine)
	await board.get_tree().process_frame

	assert_equal(board.jewel_token_nodes.size(), 8, "必须包含 8 颗配方内嵌 JewelToken")
	for r_id in RuleEngine.ALL_RECIPES:
		var btn: Button = board.recipe_buttons[r_id]
		var tok: ResourceToken = btn.get_node_or_null("JewelToken") as ResourceToken
		assert_not_null(tok, "配方 %s 必须保留 JewelToken 节点" % r_id)
		assert_equal(tok.get_jewel_icon_text(), "💎", "JewelToken.get_jewel_icon_text() 必须返回 '💎'")
		var emoji_lbl: Label = tok.get_node_or_null("EmojiLabel") as Label
		assert_not_null(emoji_lbl, "JewelToken 内部必须包含居中 EmojiLabel")
		assert_equal(emoji_lbl.text, "💎", "EmojiLabel.text 必须为 '💎'")
		assert_true(emoji_lbl.visible, "JEWEL 类型下 EmojiLabel 必须可见")
		assert_equal(emoji_lbl.mouse_filter, Control.MOUSE_FILTER_IGNORE, "EmojiLabel 不得拦截按钮点击")
		assert_true(tok.tooltip_text.contains("💎"), "JEWEL Tooltip 必须包含 💎")

	# 消耗配方 1 后验证透明度暗化与 is_active 同步
	var st := engine.get_state()
	st.used_recipes.append(RuleEngine.RECIPE_1)
	board.refresh_all()

	var tok1: ResourceToken = board.recipe_buttons[RuleEngine.RECIPE_1].get_node_or_null("JewelToken") as ResourceToken
	var lbl1: Label = tok1.get_node_or_null("EmojiLabel") as Label
	assert_false(tok1.is_active, "消耗后配方 1 JewelToken.is_active 应为 false")
	assert_true(lbl1.modulate.a < 0.5, "已消耗态 💎 应暗灰半透明显示")

	var tok2: ResourceToken = board.recipe_buttons[RuleEngine.RECIPE_2].get_node_or_null("JewelToken") as ResourceToken
	var lbl2: Label = tok2.get_node_or_null("EmojiLabel") as Label
	assert_true(tok2.is_active, "未消耗配方 2 JewelToken.is_active 应为 true")
	assert_equal(lbl2.modulate, Color.WHITE, "可用态 💎 应为清晰明亮白色")

	await _unmount_and_free(board)

## 5. 验证女巫能力卡 (ABILITY_WITCH) 免费净化同样触发 💎 飞向诅咒消散并接入 #94 票据锁
func test_witch_ability_purify_triggers_vfx_and_sync_ticket() -> void:
	print("  >>> 子测试 5: 验证女巫能力卡免费净化触发 💎 飞行消散动效与 #94 同步票据")
	var board_scene: PackedScene = load("res://scenes/board/BoardView.tscn")
	var board: BoardView = board_scene.instantiate() as BoardView
	await _mount_scene(board)

	var engine := GameEngine.new()
	engine.set_presentation_sync_enabled(true)
	engine.initialize_stage_a(StageRunConfig.create_multiplayer(2), 42)
	var st := engine.get_state()

	# 准备神殿未净化神明与玩家 0 手中的女巫能力卡
	var target_et_id: StringName = st.eternals.keys()[0]
	if not st.revival_shrine.has(target_et_id):
		st.revival_shrine.append(target_et_id)
	var target_et := st.get_eternal(target_et_id)
	target_et.status = EternalState.Status.REVIVED
	target_et.shrine_slot = 0

	var witch_def := CardDefinition.new()
	witch_def.card_id = &"TEST_WITCH_ABILITY"
	witch_def.card_type = CardDefinition.CardType.ABILITY
	witch_def.ability_id = &"ABILITY_WITCH"
	witch_def.rarity = CardDefinition.Rarity.SPECIAL
	var witch_inst := st.create_card_instance(witch_def, 0)
	CardZones.move_card(st, witch_inst.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": 0})

	board.setup(engine)
	var sync := PresentationSyncController.new()
	sync.auto_skip_in_headless = false
	await _mount_scene(sync)
	sync.setup(engine, board.state_machine)
	board.set_presentation_sync_controller(sync)
	await board.get_tree().process_frame

	# 执行女巫能力卡打入漩涡免费净化神座 0 (消耗配方 1)
	var cmd := PlayCardCommand.new(0, witch_inst.instance_id, PlayCardCommand.DestinationType.VORTEX)
	cmd.ability_recipe_id = RuleEngine.RECIPE_1
	cmd.ability_target_shrine_slot = 0
	cmd.ability_target_eternal_id = target_et_id
	var res := engine.execute_command(cmd)
	assert_true(res.is_valid, "女巫能力卡免费净化应执行成功")

	# 此时应处于 #94 阻塞态，且场景中已生成飞行 💎 特效
	assert_true(sync.is_busy(), "女巫净化期间同步器必须处于阻塞态")
	assert_true(engine.is_awaiting_presentation(), "女巫净化期间引擎必须挂起等待动画")
	var witch_fx := board.find_child("FlyingJewelPurifyFX", true, false) as Label
	assert_not_null(witch_fx, "女巫净化必须触发 FlyingJewelPurifyFX 飞行 💎")
	if witch_fx != null:
		assert_equal(UILayers.get_effective_canvas_layer(witch_fx), UILayers.LAYER_FX, "女巫净化飞行特效必须挂载至 UILayers.LAYER_FX 层")

	# 等待动画播完释放票据
	var waited := 0
	while sync.is_busy() and waited < 180:
		await board.get_tree().process_frame
		waited += 1
	await board.get_tree().process_frame

	assert_false(sync.is_busy(), "女巫净化动效结束后票据必须自动释放")
	assert_false(engine.is_awaiting_presentation(), "引擎应已完成推进")
	assert_equal(st.current_seat_id, 1, "推进后席位应切至 Seat 1")
	assert_true(board.find_child("FlyingJewelPurifyFX", true, false) == null, "女巫净化动效结束后无残留飞行宝石")
	var badge0 := board.revival_area.slot_panels[0].find_child("JewelBadge", true, false) as Label
	assert_false(badge0.visible, "女巫净化后神座 JewelBadge 必须保持隐藏")

	await _unmount_and_free(sync)
	await _unmount_and_free(board)
