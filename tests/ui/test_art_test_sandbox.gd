## 美术测试沙盒自动化验证测试
class_name TestArtTestSandbox
extends TestCase

func _init() -> void:
	super._init("美术测试沙盒自动化测试")

func run_tests() -> void:
	await test_sandbox_initialization_and_gallery()
	await test_art_element_overrides_and_face_down()
	await test_hand_sort_play_place_rotate_and_revive()
	await test_real_card_resource_sync_and_save()

func _mount_scene(node: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame

func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func test_sandbox_initialization_and_gallery() -> void:
	var scene: PackedScene = load("res://scenes/tools/ArtTestSandbox.tscn")
	assert_true(scene != null, "ArtTestSandbox.tscn 应能成功加载")
	var sandbox: ArtTestSandbox = scene.instantiate()
	assert_true(sandbox != null, "ArtTestSandbox 应能成功实例化")
	await _mount_scene(sandbox)

	assert_true(sandbox._hand_views.size() == 6, "初始沙盒应预发 6 张示例手牌")
	assert_true(sandbox._field_slots.size() == 3 and sandbox._field_slots[0].size() == 4, "场地应为 3x4 共 12 个 CardSlot")
	assert_true(sandbox._shrine_cards.size() == 4, "复苏区应有 4 个永恒者神座")

	sandbox.switch_view_mode(true)
	assert_true(sandbox._is_gallery_mode, "应切换至全卡牌图鉴模式")
	assert_true(sandbox._gallery_views.size() >= 75, "图鉴模式应加载全套数字、双色、稀有、营地、能力及永恒者卡牌")

	await _unmount_and_free(sandbox)

func test_art_element_overrides_and_face_down() -> void:
	var scene: PackedScene = load("res://scenes/tools/ArtTestSandbox.tscn")
	var sandbox: ArtTestSandbox = scene.instantiate()
	await _mount_scene(sandbox)

	var test_tex := ArtCatalog.load_texture(ArtCatalog.PATH_CARD_FRAME_RED)
	var test_back := ArtCatalog.load_texture(ArtCatalog.PATH_CARD_BACK_COMMON)
	var test_base := ArtCatalog.load_texture(ArtCatalog.PATH_CARD_BASE_PAPER)
	var test_icon := ArtCatalog.load_texture(ArtCatalog.PATH_ICON_RUBY)
	var test_illust := ArtCatalog.load_texture(ArtCatalog.PATH_CARD_ILLUST_PHOENIX_ABILITY)

	var hand_ids := sandbox.sandbox_state.get_player(0).hand
	var first_cid: int = hand_ids[0]
	sandbox.select_hand_card(first_cid)
	sandbox.apply_art_override_to_target(&"base_tex", test_base)
	sandbox.apply_art_override_to_target(&"frame_tex", test_tex)
	sandbox.apply_art_override_to_target(&"back_tex", test_back)
	sandbox.apply_art_override_to_target(&"icon_tex", test_icon)
	sandbox.apply_art_override_to_target(&"custom_icon_text", "★")
	sandbox.apply_art_override_to_target(&"custom_title_text", "99")

	var nv: NumberCardView = sandbox._hand_views[first_cid] as NumberCardView
	assert_true(nv != null, "首个测试卡应为 NumberCardView")
	assert_true(nv.art_overrides.get(&"frame_tex", null) == test_tex, "卡框贴图应已热替换")
	assert_true(nv.corner_num_label.text == "99", "自定义数字/文字应生效")
	assert_true(nv.corner_suit_label.text == "★", "自定义 Icon 符号应生效")

	# 测试正反面翻面
	nv.set_face_down(true, false)
	assert_true(nv.is_face_down and nv._art_back_rect.visible, "翻面后应显示卡背层")
	nv.set_face_down(false, false)
	assert_true(not nv.is_face_down and not nv._art_back_rect.visible, "翻回正面后应隐藏卡背层")

	# 测试能力卡立绘替换
	var ab_cid: int = hand_ids[5]
	sandbox.select_hand_card(ab_cid)
	sandbox.apply_art_override_to_target(&"illust_tex", test_illust)
	sandbox.apply_art_override_to_target(&"custom_desc_text", "测试能力描述")
	var av: AbilityCardView = sandbox._hand_views[ab_cid] as AbilityCardView
	assert_true(av.desc_label.text == "测试能力描述", "能力卡自定义描述文字应生效")
	assert_true(av._art_illust_rect.texture == test_illust, "能力卡立绘替换应生效")

	# 测试永恒者卡牌可选中并热替换美术要素
	var ev := sandbox._shrine_cards[0]
	assert_true(ev.mouse_filter == Control.MOUSE_FILTER_STOP, "复苏区永恒者卡牌应接收鼠标点击以供选中调试")
	var click_ev := InputEventMouseButton.new()
	click_ev.button_index = MOUSE_BUTTON_LEFT
	click_ev.pressed = true
	ev.gui_input.emit(click_ev)
	assert_true(sandbox._selected_target_view == ev, "左键点击永恒者卡牌后应将其设为当前选中目标")
	sandbox.apply_art_override_to_target(&"custom_title_text", "测试神明")
	sandbox.apply_art_override_to_target(&"custom_number_text", "8")
	assert_true(ev.name_label.text == "测试神明", "永恒者自定义标题应生效")
	assert_true(ev.curse_target_label.text == "8", "永恒者自定义诅咒数字应生效")

	# 测试批量应用与清除
	sandbox.apply_current_overrides_to_all_cards()
	assert_true(nv.art_overrides.get(&"custom_title_text", "") == "测试神明", "批量应用应同步更新其他卡牌")
	sandbox.clear_selected_art_overrides()
	assert_true(ev.art_overrides.is_empty(), "清除覆盖后永恒者 art_overrides 应为空")

	await _unmount_and_free(sandbox)

func test_hand_sort_play_place_rotate_and_revive() -> void:
	var scene: PackedScene = load("res://scenes/tools/ArtTestSandbox.tscn")
	var sandbox: ArtTestSandbox = scene.instantiate()
	await _mount_scene(sandbox)

	# 1. 手牌整理测试
	sandbox.sort_hand("number")
	var hand := sandbox.sandbox_state.get_player(0).hand
	var prev_num := -1
	for cid in hand:
		var inst := sandbox.sandbox_state.get_card(cid)
		var cur_num := inst.get_effective_number()
		assert_true(cur_num >= prev_num, "按数字整理后手牌数值应呈非降序")
		prev_num = cur_num

	# 2. 双色牌旋转测试
	var dual_cid := -1
	for cid in hand:
		var inst := sandbox.sandbox_state.get_card(cid)
		if inst.definition.is_dual_color():
			dual_cid = cid
			break
	assert_true(dual_cid > 0, "应存在双色测试卡")
	var dual_inst := sandbox.sandbox_state.get_card(dual_cid)
	var before_rot := dual_inst.is_rotated
	sandbox.rotate_card(dual_cid)
	assert_true(dual_inst.is_rotated != before_rot, "旋转双色牌后 is_rotated 应翻转")

	# 3. 出牌与放置测试
	var ok := sandbox.play_card_to_slot(dual_cid, 0, 0)
	assert_true(ok, "应成功将双色牌放置到场地 (0, 0)")
	assert_true((sandbox._field_slots[0][0] as CardSlot).current_card_id == dual_cid, "卡槽 (0, 0) 应持有打出的卡牌 ID")
	sandbox.return_slot_card_to_hand(0, 0)
	assert_true(not (sandbox._field_slots[0][0] as CardSlot).is_occupied(), "收回后卡槽应为空")

	# 4. 永恒者复苏与净化测试
	var ev := sandbox._shrine_cards[0]
	assert_true(ev.current_status == EternalState.Status.SLEEPING, "初始应为沉睡态")
	sandbox.cycle_eternal_status(0)
	assert_true(ev.current_status == EternalState.Status.AWAKENED, "点击一次后应进入复苏觉醒态")
	sandbox.cycle_eternal_status(0)
	assert_true(ev.current_status == EternalState.Status.PURIFIED, "再点击一次应进入净化态")

	await _unmount_and_free(sandbox)

func test_real_card_resource_sync_and_save() -> void:
	assert_true(CardDatabase.get_all_card_defs().size() == 31, "CardDatabase 应加载 31 张真实基础/特殊卡牌")
	var scene: PackedScene = load("res://scenes/tools/ArtTestSandbox.tscn")
	var sandbox: ArtTestSandbox = scene.instantiate()
	await _mount_scene(sandbox)

	sandbox.switch_view_mode(true)
	assert_true(sandbox._gallery_views.size() >= 139, "真实图鉴应包含 31 基础卡 + 12 永恒者 + 96 专属牌 + 补充预览")

	# 找到真实卡牌 STARTER_RED_1 的视图并修改保存
	var target_view: NumberCardView = null
	for gv in sandbox._gallery_views:
		var rdef: Variant = gv.get_meta("real_card_def", null)
		if rdef is CardDefinition and (rdef as CardDefinition).card_id == &"STARTER_RED_1":
			target_view = gv as NumberCardView
			break
	assert_true(target_view != null, "图鉴中应能找到真实资源卡 STARTER_RED_1")

	sandbox._select_target_view(target_view)
	sandbox.apply_art_override_to_target(&"custom_icon_text", "✦")
	var saved := sandbox.save_selected_to_game_resource(false)
	assert_true(saved, "应能将修改保存写回 starter_red_1.tres")

	CardDatabase.reload()
	var reloaded_def := CardDatabase.get_card_def(&"STARTER_RED_1")
	assert_true(reloaded_def != null and reloaded_def.custom_icon_text == "✦", "重新加载后真实资源应同步更新为 ✦")

	# 校验正式对局实例化该卡时自动生效
	var game_inst := CardInstance.new(8888, reloaded_def, 0)
	var game_view := CardViewFactory.create_card_view(game_inst, CardViewFactory.DisplayContext.INTERACTIVE_HAND) as NumberCardView
	await _mount_scene(game_view)
	assert_true(game_view.corner_suit_label.text == "✦", "正式对局生成的卡牌视图应自动同步最新美术修改")
	await _unmount_and_free(game_view)

	# 还原测试现场，避免污染仓库资产
	reloaded_def.custom_icon_text = ""
	CardDatabase.save_card_def(reloaded_def)
	CardDatabase.reload()

	await _unmount_and_free(sandbox)
