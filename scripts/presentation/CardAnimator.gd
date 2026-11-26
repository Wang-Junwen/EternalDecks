# 卡牌动效与视觉表现工具类 (纯代码轻量化 Tween 动画引擎，与数据逻辑完全解耦，稳定 60 FPS)
class_name CardAnimator
extends RefCounted

# 1. 卡牌打出平滑位移动画
static func animate_play_card(
	card_view: Control,
	target_global_pos: Vector2,
	tree: SceneTree,
	duration: float = 0.22,
	on_finished: Callable = Callable()
) -> void:
	if card_view == null or tree == null or not card_view.is_inside_tree():
		if on_finished.is_valid():
			on_finished.call()
		return
		
	var tween: Tween = tree.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.bind_node(card_view)
	tween.tween_property(card_view, "global_position", target_global_pos, duration)
	tween.parallel().tween_property(card_view, "scale", Vector2(1.06, 1.06), duration * 0.45)
	tween.tween_property(card_view, "scale", Vector2(1.0, 1.0), duration * 0.55).set_trans(Tween.TRANS_BACK)
	if on_finished.is_valid():
		tween.tween_callback(on_finished)

# 2. 卡牌吸附落槽微击打反馈 (Card Snap to Slot)
static func animate_card_snap_to_slot(
	card_view: Control,
	slot_node: Control,
	tree: SceneTree,
	on_finished: Callable = Callable()
) -> void:
	if card_view == null or tree == null or not card_view.is_inside_tree():
		if on_finished.is_valid():
			on_finished.call()
		return
		
	card_view.pivot_offset = card_view.size * 0.5
	var tween: Tween = tree.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.bind_node(card_view)
	card_view.scale = Vector2(1.08, 1.08)
	tween.tween_property(card_view, "scale", Vector2(1.0, 1.0), 0.15)
	
	if slot_node != null and slot_node.is_inside_tree():
		slot_node.pivot_offset = slot_node.size * 0.5
		var slot_tween: Tween = tree.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		slot_tween.bind_node(slot_node)
		slot_node.scale = Vector2(1.04, 1.04)
		slot_tween.tween_property(slot_node, "scale", Vector2(1.0, 1.0), 0.18)
		
	if on_finished.is_valid():
		tween.tween_callback(on_finished)

# 3. 双色卡牌 180° 水平旋转物理阻尼反馈 (Dual Color Spin)
static func animate_card_spin_180(
	card_view: Control,
	tree: SceneTree,
	on_halfway: Callable = Callable(),
	on_finished: Callable = Callable()
) -> void:
	if card_view == null or tree == null or not card_view.is_inside_tree():
		if on_halfway.is_valid():
			on_halfway.call()
		if on_finished.is_valid():
			on_finished.call()
		return
		
	card_view.pivot_offset = card_view.size * 0.5
	var tween: Tween = tree.create_tween().set_parallel(false)
	tween.bind_node(card_view)
	
	# 阶段 1：向内挤压至 0 (0° -> 90°)，伴随轻微纵向拉伸与微仰角
	var t1 := tween.tween_property(card_view, "scale:x", 0.0, 0.10)
	t1.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(card_view, "scale:y", 1.08, 0.10)
	
	# 中间瞬时：执行颜色翻转回调
	tween.tween_callback(func():
		if on_halfway.is_valid():
			on_halfway.call()
	)
	
	# 阶段 2：展开回 1.0 (90° -> 180°)，带 TRANS_BACK 阻尼回弹
	var t2 := tween.tween_property(card_view, "scale:x", 1.0, 0.12)
	t2.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(card_view, "scale:y", 1.0, 0.12)
	
	if on_finished.is_valid():
		tween.tween_callback(on_finished)

# 4. 卡牌受拨动/非法拨动的弹性左右摆动 (Tilt Wobble)
static func wobble_card(node: Control, tree: SceneTree, max_angle: float = 6.0) -> void:
	if node == null or tree == null or not node.is_inside_tree():
		return
	node.pivot_offset = node.size * 0.5
	var tween: Tween = tree.create_tween().set_trans(Tween.TRANS_SINE)
	tween.bind_node(node)
	tween.tween_property(node, "rotation_degrees", max_angle, 0.06)
	tween.tween_property(node, "rotation_degrees", -max_angle * 0.7, 0.06)
	tween.tween_property(node, "rotation_degrees", max_angle * 0.3, 0.05)
	tween.tween_property(node, "rotation_degrees", 0.0, 0.05)

# 5. 非法槽位拒斥暗红闪烁反馈 (BUG-011: 绝不修改 position，严防破坏容器排版)
static func animate_illegal_slot_reject(slot_node: Control, tree: SceneTree) -> void:
	if slot_node == null or tree == null or not slot_node.is_inside_tree():
		return
	var bg = slot_node.get_node_or_null("BgPanel") as Control
	var target = bg if bg != null else slot_node
	target.modulate = Color(1.3, 0.5, 0.5, 1.0)
	
	var tween: Tween = tree.create_tween().set_trans(Tween.TRANS_SINE)
	tween.bind_node(target)
	tween.tween_property(target, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.18)

# 6. 河流满溢清空淡出下沉动画
static func animate_river_clear(
	river_card_views: Array[Control],
	tree: SceneTree,
	duration: float = 0.35,
	on_finished: Callable = Callable()
) -> void:
	if river_card_views.is_empty() or tree == null:
		if on_finished.is_valid():
			on_finished.call()
		return
		
	var valid_views: Array[Control] = []
	for cv in river_card_views:
		if cv != null and cv.is_inside_tree():
			valid_views.append(cv)

	if valid_views.is_empty():
		if on_finished.is_valid():
			on_finished.call()
		return

	var tween: Tween = tree.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.bind_node(valid_views[0])
	for cv in valid_views:
		tween.tween_property(cv, "position:y", cv.position.y + 40.0, duration)
		tween.tween_property(cv, "modulate:a", 0.0, duration)
			
	var seq: Tween = tree.create_tween()
	seq.bind_node(valid_views[0])
	seq.tween_interval(duration)
	if on_finished.is_valid():
		seq.tween_callback(on_finished)

# 7. 操作非法/警告抖动反馈
static func shake_control(node: Control, tree: SceneTree, intensity: float = 8.0, duration: float = 0.2) -> void:
	if node == null or tree == null or not node.is_inside_tree():
		return
	var orig_pos := node.position
	var tween: Tween = tree.create_tween().set_trans(Tween.TRANS_SINE)
	tween.bind_node(node)
	tween.tween_property(node, "position:x", orig_pos.x - intensity, duration * 0.25)
	tween.tween_property(node, "position:x", orig_pos.x + intensity, duration * 0.25)
	tween.tween_property(node, "position:x", orig_pos.x - intensity * 0.5, duration * 0.25)
	tween.tween_property(node, "position:x", orig_pos.x, duration * 0.25)

# 8. 星星获得耀光放大动效
static func pop_star(token_node: Control, tree: SceneTree) -> void:
	if token_node == null or tree == null or not token_node.is_inside_tree():
		return
	var tween: Tween = tree.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.bind_node(token_node)
	token_node.scale = Vector2(0.3, 0.3)
	tween.tween_property(token_node, "scale", Vector2(1.3, 1.3), 0.25)
	tween.tween_property(token_node, "scale", Vector2(1.0, 1.0), 0.15)

# 9. 玄武岩石门封印震颤轰鸣动效 (Basalt Gate Seal Slam)
static func animate_seal_door_slam(
	panel_node: Control,
	tree: SceneTree,
	on_finished: Callable = Callable()
) -> void:
	if panel_node == null or tree == null or not panel_node.is_inside_tree():
		if on_finished.is_valid():
			on_finished.call()
		return
		
	var orig_pos := panel_node.position
	panel_node.pivot_offset = panel_node.size * 0.5
	panel_node.position.y = orig_pos.y - 30.0
	panel_node.modulate.a = 0.4
	
	var tween: Tween = tree.create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tween.bind_node(panel_node)
	tween.tween_property(panel_node, "position:y", orig_pos.y, 0.32)
	tween.parallel().tween_property(panel_node, "modulate:a", 1.0, 0.25)
	
	# 落地微弱水平震颤
	tween.tween_callback(func():
		shake_control(panel_node, tree, 4.0, 0.15)
	)
	
	if on_finished.is_valid():
		tween.tween_interval(0.18)
		tween.tween_callback(on_finished)

# 10. 地形卡翻牌动效与规则高亮 (Terrain Card Flip & Rule Highlight)
static func animate_terrain_card_flip(
	card_node: Control,
	tree: SceneTree,
	on_halfway: Callable = Callable(),
	on_finished: Callable = Callable()
) -> void:
	if card_node == null or tree == null or not card_node.is_inside_tree():
		if on_halfway.is_valid():
			on_halfway.call()
		if on_finished.is_valid():
			on_finished.call()
		return
		
	card_node.pivot_offset = card_node.size * 0.5
	var tween: Tween = tree.create_tween().set_parallel(false)
	tween.bind_node(card_node)
	
	# 阶段 1：向内沿 X 轴挤压至 0 (正面扣下翻牌)
	var t1 := tween.tween_property(card_node, "scale:x", 0.0, 0.16)
	t1.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(card_node, "scale:y", 1.05, 0.16)
	
	# 中间瞬时：执行换牌数据更新 (新卡名称/描述/剩余牌堆)
	tween.tween_callback(func():
		if on_halfway.is_valid():
			on_halfway.call()
	)
	
	# 阶段 2：展开回 1.0 (新地形翻开，带弹性阻尼)
	var t2 := tween.tween_property(card_node, "scale:x", 1.0, 0.22)
	t2.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(card_node, "scale:y", 1.0, 0.22)
	
	# 阶段 3：规则高亮微光闪烁 (Highlight Flash)
	tween.tween_callback(func():
		animate_terrain_highlight(card_node, tree)
		if on_finished.is_valid():
			on_finished.call()
	)

# 地形规则高亮微光反馈动效
static func animate_terrain_highlight(card_node: Control, tree: SceneTree) -> void:
	if card_node == null or tree == null or not card_node.is_inside_tree():
		return
	var highlight_tween: Tween = tree.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	highlight_tween.bind_node(card_node)
	card_node.modulate = Color(1.4, 1.3, 0.8, 1.0) # 亮金高光
	highlight_tween.tween_property(card_node, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.45)

# 11. 合成宝石飞向神殿永恒者并展示净化解咒动效 (Task #83)
static func animate_jewel_fly_and_purify(
	start_pos: Vector2,
	target_node: Control,
	parent_container: Node,
	tree: SceneTree,
	duration: float = 0.38,
	on_finished: Callable = Callable()
) -> void:
	if parent_container == null or tree == null or not parent_container.is_inside_tree():
		if on_finished.is_valid():
			on_finished.call()
		return

	var jewel_fx := Label.new()
	jewel_fx.text = "💎"
	jewel_fx.add_theme_font_size_override("font_size", 28)
	jewel_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jewel_fx.z_index = 0
	jewel_fx.global_position = start_pos - Vector2(14, 14)
	jewel_fx.scale = Vector2(0.6, 0.6)
	jewel_fx.pivot_offset = Vector2(14, 14)
	UILayers.mount_to_layer(parent_container, jewel_fx, UILayers.LAYER_FX)

	var target_pos := target_node.global_position + (target_node.size * 0.5) if (target_node and target_node.is_inside_tree()) else Vector2(960, 100)

	var tween: Tween = tree.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.bind_node(jewel_fx)
	tween.tween_property(jewel_fx, "global_position", target_pos - Vector2(14, 14), duration)
	tween.tween_property(jewel_fx, "scale", Vector2(1.3, 1.3), duration * 0.5)
	tween.chain().tween_property(jewel_fx, "scale", Vector2(2.0, 2.0), 0.15)
	tween.parallel().tween_property(jewel_fx, "modulate:a", 0.0, 0.15)

	# 击中解咒反馈
	tween.chain().tween_callback(func():
		if target_node != null and target_node.is_inside_tree():
			var hit_tween: Tween = tree.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			hit_tween.bind_node(target_node)
			target_node.modulate = Color(1.8, 2.0, 1.5, 1.0) # 翡翠神圣爆光
			hit_tween.tween_property(target_node, "scale", Vector2(1.08, 1.08), 0.12)
			hit_tween.tween_property(target_node, "scale", Vector2(1.0, 1.0), 0.18)
			hit_tween.parallel().tween_property(target_node, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.3)
		if jewel_fx != null and is_instance_valid(jewel_fx):
			jewel_fx.queue_free()
		if on_finished.is_valid():
			on_finished.call()
	)

