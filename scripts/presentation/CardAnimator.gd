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
	target.modulate = ThemeStyles.COLOR_FLASH_REJECT
	
	var tween: Tween = tree.create_tween().set_trans(Tween.TRANS_SINE)
	tween.bind_node(target)
	tween.tween_property(target, "modulate", Color.WHITE, 0.18)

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
static func pop_star(token_node: Control, tree: SceneTree, on_finished: Callable = Callable()) -> void:
	if token_node == null or tree == null or not token_node.is_inside_tree():
		if on_finished.is_valid():
			on_finished.call()
		return
	var tween: Tween = tree.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.bind_node(token_node)
	token_node.scale = Vector2(0.3, 0.3)
	tween.tween_property(token_node, "scale", Vector2(1.3, 1.3), 0.25)
	tween.tween_property(token_node, "scale", Vector2(1.0, 1.0), 0.15)
	if on_finished.is_valid():
		tween.tween_callback(on_finished)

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
	card_node.modulate = ThemeStyles.COLOR_FLASH_GOLD # 亮金高光
	highlight_tween.tween_property(card_node, "modulate", Color.WHITE, 0.45)

# 11. 合成宝石飞向神殿永恒者诅咒位置并爆散消散净化动效 (Task #83 / #94 / #98)
# 四阶段时序 (默认 duration=0.48 时总长 0.95s)：
# 1. 起飞微蓄力放大 (0.12s: 0.8 -> 1.25)
# 2. 二次贝塞尔抛物弧线飞向诅咒锚点 (0.48s)
# 3. 命中瞬间触发 on_impact 切换净化态 + 宝石爆散淡出并 queue_free() + 翡翠爆光 (0.20s)
# 4. 神座弹性确认脉冲余韵 (0.15s) -> 触发 on_finished 释放 #94 票据
static func animate_jewel_fly_and_purify(
	start_pos: Vector2,
	target_node: Control,
	parent_container: Node,
	tree: SceneTree,
	duration: float = 0.48,
	on_finished: Callable = Callable(),
	target_global_pos_override: Vector2 = Vector2.INF,
	on_impact: Callable = Callable()
) -> void:
	if parent_container == null or tree == null or not parent_container.is_inside_tree():
		if on_impact.is_valid():
			on_impact.call()
		if on_finished.is_valid():
			on_finished.call()
		return

	var jewel_fx := Label.new()
	jewel_fx.name = "FlyingJewelPurifyFX"
	jewel_fx.text = "💎"
	jewel_fx.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_HEADING)
	jewel_fx.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	jewel_fx.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	jewel_fx.custom_minimum_size = Vector2(32, 32)
	jewel_fx.size = Vector2(32, 32)
	jewel_fx.pivot_offset = Vector2(16, 16)
	jewel_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jewel_fx.z_index = 0
	jewel_fx.global_position = start_pos - Vector2(16, 16)
	jewel_fx.scale = Vector2(0.8, 0.8)
	UILayers.mount_to_layer(parent_container, jewel_fx, UILayers.LAYER_FX)

	var target_pos: Vector2
	if target_global_pos_override != Vector2.INF:
		target_pos = target_global_pos_override
	elif target_node != null and target_node.is_inside_tree():
		target_pos = target_node.global_position + (target_node.size * 0.5)
	else:
		target_pos = Vector2(960, 140)

	var half_fx := Vector2(16, 16)
	var p0 := start_pos - half_fx
	var p2 := target_pos - half_fx
	var p1 := (p0 + p2) * 0.5 + Vector2(0.0, -60.0)

	# 默认 duration=0.48 时 time_scale=1.0，精确匹配 0.12 + 0.48 + 0.20 + 0.15 = 0.95s；
	# 测试传入加速 duration 时等比缩放各阶段时长，确保测试零超时。
	var fly_dur := maxf(0.02, duration)
	var time_scale := clampf(fly_dur / 0.48, 0.05, 2.0)
	var t_charge := 0.12 * time_scale
	var t_burst := 0.20 * time_scale
	var t_settle := 0.15 * time_scale

	var tween: Tween = tree.create_tween().set_parallel(false)
	tween.bind_node(jewel_fx)

	# 阶段 1：配方起飞微蓄力放大 (0.8 -> 1.25)
	tween.tween_property(jewel_fx, "scale", Vector2(1.25, 1.25), t_charge).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# 阶段 2：沿二次贝塞尔抛物弧线飞向诅咒锚点，伴随缩放律动 (峰值 1.35 -> 抵达收束 1.15)
	tween.tween_method(func(t: float):
		if jewel_fx == null or not is_instance_valid(jewel_fx):
			return
		var u := 1.0 - t
		var pos := (u * u) * p0 + (2.0 * u * t) * p1 + (t * t) * p2
		jewel_fx.global_position = pos
		var s_val: float
		if t < 0.5:
			s_val = lerpf(1.25, 1.35, t * 2.0)
		else:
			s_val = lerpf(1.35, 1.15, (t - 0.5) * 2.0)
		jewel_fx.scale = Vector2(s_val, s_val)
	, 0.0, 1.0, fly_dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

	# 阶段 3：抵达诅咒位置瞬间 -> 触发 on_impact 切换净化态 + 翡翠爆光 + 宝石爆散淡出
	tween.tween_callback(func():
		if on_impact.is_valid():
			on_impact.call()
		if target_node != null and is_instance_valid(target_node) and target_node.is_inside_tree():
			target_node.pivot_offset = target_node.size * 0.5
			target_node.modulate = ThemeStyles.COLOR_FLASH_PURIFY
			var flash_tw: Tween = tree.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			flash_tw.bind_node(target_node)
			flash_tw.tween_property(target_node, "modulate", Color.WHITE, t_burst + t_settle)
	)
	tween.tween_property(jewel_fx, "scale", Vector2(1.85, 1.85), t_burst).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(jewel_fx, "modulate:a", 0.0, t_burst).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	# 宝石爆散后隐藏，随后播放神座弹性确认脉冲余韵
	tween.tween_callback(func():
		if jewel_fx != null and is_instance_valid(jewel_fx):
			jewel_fx.visible = false
		if target_node != null and is_instance_valid(target_node) and target_node.is_inside_tree():
			target_node.pivot_offset = target_node.size * 0.5
			var pulse_tw: Tween = tree.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			pulse_tw.bind_node(target_node)
			pulse_tw.tween_property(target_node, "scale", Vector2(1.06, 1.06), t_settle * 0.45)
			pulse_tw.tween_property(target_node, "scale", Vector2.ONE, t_settle * 0.55)
	)
	tween.tween_interval(t_settle)

	# 阶段 4：彻底销毁飞行宝石节点并回调 on_finished 释放 #94 同步票据
	tween.tween_callback(func():
		if jewel_fx != null and is_instance_valid(jewel_fx):
			jewel_fx.queue_free()
		if on_finished.is_valid():
			on_finished.call()
	)

