# 卡牌动效与视觉表现工具类 (受控 Tween 动效工厂，统一支持 TweenGroup 托管、SettingsService 倍率与减弱动效)
class_name CardAnimator
extends RefCounted

static func _create_managed_tween(
	bind_target: Node,
	tree: SceneTree,
	p_group: TweenGroup,
	eff_speed: float,
	tag: StringName = &""
) -> Tween:
	if bind_target == null or not is_instance_valid(bind_target) or not bind_target.is_inside_tree():
		return null
	if p_group != null:
		var g_tw := p_group.create_tween(bind_target, tag, false, false)
		if g_tw != null and not is_equal_approx(eff_speed, p_group.get_effective_speed_scale()):
			g_tw.set_speed_scale(eff_speed)
		return g_tw
	if tree == null:
		return null
	var tw: Tween = tree.create_tween()
	if tw == null:
		return null
	tw.bind_node(bind_target)
	if not is_equal_approx(eff_speed, 1.0):
		tw.set_speed_scale(eff_speed)
	return tw

# 1. 卡牌打出平滑位移动画
static func animate_play_card(
	card_view: Control,
	target_global_pos: Vector2,
	tree: SceneTree,
	duration: float = 0.22,
	on_finished: Callable = Callable(),
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Tween:
	if card_view == null or tree == null or not card_view.is_inside_tree():
		if on_finished.is_valid():
			on_finished.call()
		return null

	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])

	var tween := _create_managed_tween(card_view, tree, p_group, eff_speed)
	if tween == null:
		if on_finished.is_valid():
			on_finished.call()
		return null

	if reduce:
		tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(card_view, "global_position", target_global_pos, minf(duration, 0.06))
		card_view.scale = Vector2.ONE
	else:
		tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(card_view, "global_position", target_global_pos, duration)
		tween.parallel().tween_property(card_view, "scale", Vector2(1.06, 1.06), duration * 0.45)
		tween.tween_property(card_view, "scale", Vector2(1.0, 1.0), duration * 0.55).set_trans(Tween.TRANS_BACK)

	if on_finished.is_valid():
		tween.tween_callback(on_finished)
	return tween

# 2. 卡牌吸附落槽微击打反馈 (Card Snap to Slot)
static func animate_card_snap_to_slot(
	card_view: Control,
	slot_node: Control,
	tree: SceneTree,
	on_finished: Callable = Callable(),
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Tween:
	if card_view == null or tree == null or not card_view.is_inside_tree():
		if on_finished.is_valid():
			on_finished.call()
		return null

	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])

	if reduce:
		card_view.scale = Vector2.ONE
		if slot_node != null and slot_node.is_inside_tree():
			slot_node.scale = Vector2.ONE
		if on_finished.is_valid():
			on_finished.call()
		return null

	card_view.pivot_offset = card_view.size * 0.5
	var tween := _create_managed_tween(card_view, tree, p_group, eff_speed)
	if tween == null:
		if on_finished.is_valid():
			on_finished.call()
		return null
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	card_view.scale = Vector2(1.08, 1.08)
	tween.tween_property(card_view, "scale", Vector2(1.0, 1.0), 0.15)

	if slot_node != null and slot_node.is_inside_tree():
		slot_node.pivot_offset = slot_node.size * 0.5
		var slot_tween := _create_managed_tween(slot_node, tree, p_group, eff_speed)
		if slot_tween != null:
			slot_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			slot_node.scale = Vector2(1.04, 1.04)
			slot_tween.tween_property(slot_node, "scale", Vector2(1.0, 1.0), 0.18)

	if on_finished.is_valid():
		tween.tween_callback(on_finished)
	return tween

# 3. 双色卡牌 180° 水平旋转物理阻尼反馈 (Dual Color Spin)
static func animate_card_spin_180(
	card_view: Control,
	tree: SceneTree,
	on_halfway: Callable = Callable(),
	on_finished: Callable = Callable(),
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Tween:
	if card_view == null or tree == null or not card_view.is_inside_tree():
		if on_halfway.is_valid():
			on_halfway.call()
		if on_finished.is_valid():
			on_finished.call()
		return null

	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])

	card_view.pivot_offset = card_view.size * 0.5
	var tween := _create_managed_tween(card_view, tree, p_group, eff_speed)
	if tween == null:
		if on_halfway.is_valid():
			on_halfway.call()
		if on_finished.is_valid():
			on_finished.call()
		return null
	tween.set_parallel(false)

	if reduce:
		tween.tween_property(card_view, "modulate:a", 0.55, 0.03).set_trans(Tween.TRANS_SINE)
		tween.tween_callback(func():
			if on_halfway.is_valid():
				on_halfway.call()
		)
		tween.tween_property(card_view, "modulate:a", 1.0, 0.03).set_trans(Tween.TRANS_SINE)
	else:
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
	return tween

# 3b. 双色卡牌顺时针平面旋转 180° 动效 (Clockwise 180° Planar Rotation)
static func animate_card_rotate_180(
	card_view: Control,
	tree: SceneTree,
	on_finished: Callable = Callable(),
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Tween:
	if card_view == null or tree == null or not card_view.is_inside_tree():
		if on_finished.is_valid():
			on_finished.call()
		return null

	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])

	card_view.pivot_offset = card_view.size * 0.5
	var tween := _create_managed_tween(card_view, tree, p_group, eff_speed)
	if tween == null:
		if on_finished.is_valid():
			on_finished.call()
		return null

	if reduce:
		tween.tween_property(card_view, "modulate:a", 0.65, 0.04).set_trans(Tween.TRANS_SINE)
		tween.tween_property(card_view, "modulate:a", 1.0, 0.04).set_trans(Tween.TRANS_SINE)
	else:
		var start_rot: float = card_view.rotation_degrees
		tween.set_parallel(true)
		tween.tween_property(card_view, "rotation_degrees", start_rot + 180.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		var sc_chain := _create_managed_tween(card_view, tree, p_group, eff_speed)
		if sc_chain != null:
			sc_chain.set_parallel(false)
			sc_chain.tween_property(card_view, "scale", Vector2(1.08, 1.08), 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			sc_chain.tween_property(card_view, "scale", Vector2(1.0, 1.0), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.set_parallel(false)

	tween.tween_callback(func():
		card_view.rotation_degrees = 0.0
		card_view.scale = Vector2.ONE
		if on_finished.is_valid():
			on_finished.call()
	)
	return tween

# 4. 卡牌受拨动/非法拨动的弹性左右摆动 (Tilt Wobble)
static func wobble_card(
	node: Control,
	tree: SceneTree,
	max_angle: float = 6.0,
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Tween:
	if node == null or tree == null or not node.is_inside_tree():
		return null
	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])
	if reduce:
		node.rotation_degrees = 0.0
		return null
	node.pivot_offset = node.size * 0.5
	var tween := _create_managed_tween(node, tree, p_group, eff_speed)
	if tween == null:
		return null
	tween.set_trans(Tween.TRANS_SINE)
	tween.tween_property(node, "rotation_degrees", max_angle, 0.06)
	tween.tween_property(node, "rotation_degrees", -max_angle * 0.7, 0.06)
	tween.tween_property(node, "rotation_degrees", max_angle * 0.3, 0.05)
	tween.tween_property(node, "rotation_degrees", 0.0, 0.05)
	return tween

# 5. 非法槽位拒斥暗红闪烁反馈 (BUG-011: 绝不修改 position，严防破坏容器排版)
static func animate_illegal_slot_reject(
	slot_node: Control,
	tree: SceneTree,
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Tween:
	if slot_node == null or tree == null or not slot_node.is_inside_tree():
		return null
	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])

	var bg = slot_node.get_node_or_null("BgPanel") as Control
	var target: Control = bg if bg != null else slot_node
	target.modulate = ThemeStyles.COLOR_FLASH_REJECT

	var tween := _create_managed_tween(target, tree, p_group, eff_speed)
	if tween == null:
		target.modulate = Color.WHITE
		return null
	tween.set_trans(Tween.TRANS_SINE)
	tween.tween_property(target, "modulate", Color.WHITE, 0.08 if reduce else 0.18)
	return tween

# 6. 河流满溢清空淡出下沉动画（单 Tween 链式完成，杜绝双游离 Tween）
static func animate_river_clear(
	river_card_views: Array[Control],
	tree: SceneTree,
	duration: float = 0.35,
	on_finished: Callable = Callable(),
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Tween:
	if river_card_views.is_empty() or tree == null:
		if on_finished.is_valid():
			on_finished.call()
		return null

	var valid_views: Array[Control] = []
	for cv in river_card_views:
		if cv != null and is_instance_valid(cv) and cv.is_inside_tree():
			valid_views.append(cv)

	if valid_views.is_empty():
		if on_finished.is_valid():
			on_finished.call()
		return null

	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])
	var eff_dur: float = minf(duration, 0.08) if reduce else duration

	var tween := _create_managed_tween(valid_views[0], tree, p_group, eff_speed)
	if tween == null:
		if on_finished.is_valid():
			on_finished.call()
		return null

	tween.set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for cv in valid_views:
		if not reduce:
			tween.tween_property(cv, "position:y", cv.position.y + 40.0, eff_dur)
		tween.tween_property(cv, "modulate:a", 0.0, eff_dur)

	if on_finished.is_valid():
		tween.chain().tween_callback(on_finished)
	return tween

# 7. 操作非法/警告抖动反馈
static func shake_control(
	node: Control,
	tree: SceneTree,
	intensity: float = 8.0,
	duration: float = 0.2,
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Tween:
	if node == null or tree == null or not node.is_inside_tree():
		return null
	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])
	if reduce:
		return null
	var orig_pos := node.position
	var tween := _create_managed_tween(node, tree, p_group, eff_speed)
	if tween == null:
		return null
	tween.set_trans(Tween.TRANS_SINE)
	tween.tween_property(node, "position:x", orig_pos.x - intensity, duration * 0.25)
	tween.tween_property(node, "position:x", orig_pos.x + intensity, duration * 0.25)
	tween.tween_property(node, "position:x", orig_pos.x - intensity * 0.5, duration * 0.25)
	tween.tween_property(node, "position:x", orig_pos.x, duration * 0.25)
	return tween

# 8. 星星获得耀光放大动效
static func pop_star(
	token_node: Control,
	tree: SceneTree,
	on_finished: Callable = Callable(),
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Tween:
	if token_node == null or tree == null or not token_node.is_inside_tree():
		if on_finished.is_valid():
			on_finished.call()
		return null

	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])

	var tween := _create_managed_tween(token_node, tree, p_group, eff_speed)
	if tween == null:
		token_node.scale = Vector2.ONE
		if on_finished.is_valid():
			on_finished.call()
		return null

	if reduce:
		token_node.scale = Vector2.ONE
		token_node.modulate = ThemeStyles.COLOR_FLASH_GOLD
		tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(token_node, "modulate", Color.WHITE, 0.08)
	else:
		tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		token_node.scale = Vector2(0.3, 0.3)
		tween.tween_property(token_node, "scale", Vector2(1.3, 1.3), 0.25)
		tween.tween_property(token_node, "scale", Vector2(1.0, 1.0), 0.15)

	if on_finished.is_valid():
		tween.tween_callback(on_finished)
	return tween

# 9. 玄武岩石门封印震颤轰鸣动效 (Basalt Gate Seal Slam，单 Tween 链式完成)
static func animate_seal_door_slam(
	panel_node: Control,
	tree: SceneTree,
	on_finished: Callable = Callable(),
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Tween:
	if panel_node == null or tree == null or not panel_node.is_inside_tree():
		if on_finished.is_valid():
			on_finished.call()
		return null

	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])

	var orig_pos := panel_node.position
	panel_node.pivot_offset = panel_node.size * 0.5

	var tween := _create_managed_tween(panel_node, tree, p_group, eff_speed)
	if tween == null:
		panel_node.position = orig_pos
		panel_node.modulate.a = 1.0
		if on_finished.is_valid():
			on_finished.call()
		return null

	if reduce:
		panel_node.position = orig_pos
		panel_node.modulate.a = 0.4
		tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(panel_node, "modulate:a", 1.0, 0.08)
	else:
		panel_node.position.y = orig_pos.y - 30.0
		panel_node.modulate.a = 0.4
		tween.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tween.tween_property(panel_node, "position:y", orig_pos.y, 0.32)
		tween.parallel().tween_property(panel_node, "modulate:a", 1.0, 0.25)

		# 落地微弱水平震颤直接并入同一链式 Tween，避免游离分支
		tween.chain().set_trans(Tween.TRANS_SINE)
		tween.tween_property(panel_node, "position:x", orig_pos.x - 4.0, 0.0375)
		tween.tween_property(panel_node, "position:x", orig_pos.x + 4.0, 0.0375)
		tween.tween_property(panel_node, "position:x", orig_pos.x - 2.0, 0.0375)
		tween.tween_property(panel_node, "position:x", orig_pos.x, 0.0375)

	if on_finished.is_valid():
		tween.tween_callback(on_finished)
	return tween

# 10. 地形卡翻牌动效与规则高亮 (Terrain Card Flip & Rule Highlight)
static func animate_terrain_card_flip(
	card_node: Control,
	tree: SceneTree,
	on_halfway: Callable = Callable(),
	on_finished: Callable = Callable(),
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Tween:
	if card_node == null or tree == null or not card_node.is_inside_tree():
		if on_halfway.is_valid():
			on_halfway.call()
		if on_finished.is_valid():
			on_finished.call()
		return null

	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])

	card_node.pivot_offset = card_node.size * 0.5
	var tween := _create_managed_tween(card_node, tree, p_group, eff_speed)
	if tween == null:
		if on_halfway.is_valid():
			on_halfway.call()
		if on_finished.is_valid():
			on_finished.call()
		return null
	tween.set_parallel(false)

	if reduce:
		tween.tween_property(card_node, "modulate:a", 0.55, 0.03).set_trans(Tween.TRANS_SINE)
		tween.tween_callback(func():
			if on_halfway.is_valid():
				on_halfway.call()
		)
		tween.tween_property(card_node, "modulate:a", 1.0, 0.03).set_trans(Tween.TRANS_SINE)
		tween.tween_callback(func():
			animate_terrain_highlight(card_node, tree, p_group, p_speed_scale, true)
			if on_finished.is_valid():
				on_finished.call()
		)
	else:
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
			animate_terrain_highlight(card_node, tree, p_group, p_speed_scale, false)
			if on_finished.is_valid():
				on_finished.call()
		)
	return tween

# 地形规则高亮微光反馈动效
static func animate_terrain_highlight(
	card_node: Control,
	tree: SceneTree,
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Tween:
	if card_node == null or tree == null or not card_node.is_inside_tree():
		return null
	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])

	var highlight_tween := _create_managed_tween(card_node, tree, p_group, eff_speed)
	if highlight_tween == null:
		return null
	highlight_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	card_node.modulate = ThemeStyles.COLOR_FLASH_GOLD # 亮金高光
	highlight_tween.tween_property(card_node, "modulate", Color.WHITE, 0.08 if reduce else 0.45)
	return highlight_tween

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
	on_impact: Callable = Callable(),
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Tween:
	if parent_container == null or tree == null or not parent_container.is_inside_tree():
		if on_impact.is_valid():
			on_impact.call()
		if on_finished.is_valid():
			on_finished.call()
		return null

	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])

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
	jewel_fx.scale = Vector2(0.8, 0.8)
	var ruby_tex := ArtCatalog.load_texture(ArtCatalog.PATH_ICON_RUBY)
	if ruby_tex != null:
		jewel_fx.self_modulate = Color(1, 1, 1, 0.0)
		var ruby_rect := TextureRect.new()
		ruby_rect.name = "ArtRubyIcon"
		ruby_rect.texture = ruby_tex
		ruby_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		ruby_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ruby_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ruby_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ruby_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		jewel_fx.add_child(ruby_rect)
	UILayers.mount_to_layer(parent_container, jewel_fx, UILayers.LAYER_FX)
	if p_group != null:
		p_group.track_fx_node(jewel_fx)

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

	var tween := _create_managed_tween(jewel_fx, tree, p_group, eff_speed)
	if tween == null:
		if jewel_fx != null and is_instance_valid(jewel_fx):
			var fx_p := jewel_fx.get_parent()
			if fx_p != null:
				fx_p.remove_child(jewel_fx)
			jewel_fx.queue_free()
		if on_impact.is_valid():
			on_impact.call()
		if on_finished.is_valid():
			on_finished.call()
		return null
	tween.set_parallel(false)

	if reduce:
		# 减弱动效路径：跳过长轨迹抛物线位移与大幅放大，原地短促翡翠微光 + 100% 触发语义回调
		jewel_fx.global_position = p2
		tween.tween_property(jewel_fx, "scale", Vector2(1.15, 1.15), 0.04).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_callback(func():
			if on_impact.is_valid():
				on_impact.call()
			if target_node != null and is_instance_valid(target_node) and target_node.is_inside_tree():
				target_node.pivot_offset = target_node.size * 0.5
				target_node.modulate = ThemeStyles.COLOR_FLASH_PURIFY
				var flash_tw := _create_managed_tween(target_node, tree, p_group, eff_speed)
				if flash_tw != null:
					flash_tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
					flash_tw.tween_property(target_node, "modulate", Color.WHITE, 0.06)
		)
		tween.tween_property(jewel_fx, "modulate:a", 0.0, 0.04).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_callback(func():
			if jewel_fx != null and is_instance_valid(jewel_fx):
				var fx_p := jewel_fx.get_parent()
				if fx_p != null:
					fx_p.remove_child(jewel_fx)
				jewel_fx.queue_free()
			if on_finished.is_valid():
				on_finished.call()
		)
		return tween

	jewel_fx.global_position = p0

	# 默认 duration=0.48 时 time_scale=1.0，精确匹配 0.12 + 0.48 + 0.20 + 0.15 = 0.95s；
	# 测试传入加速 duration 时等比缩放各阶段时长，确保测试零超时。
	var fly_dur := maxf(0.02, duration)
	var time_scale := clampf(fly_dur / 0.48, 0.05, 2.0)
	var t_charge := 0.12 * time_scale
	var t_burst := 0.20 * time_scale
	var t_settle := 0.15 * time_scale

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
			var flash_tw := _create_managed_tween(target_node, tree, p_group, eff_speed)
			if flash_tw != null:
				flash_tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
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
			var pulse_tw := _create_managed_tween(target_node, tree, p_group, eff_speed)
			if pulse_tw != null:
				pulse_tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				pulse_tw.tween_property(target_node, "scale", Vector2(1.06, 1.06), t_settle * 0.45)
				pulse_tw.tween_property(target_node, "scale", Vector2.ONE, t_settle * 0.55)
	)
	tween.tween_interval(t_settle)

	# 阶段 4：彻底销毁飞行宝石节点并回调 on_finished 释放 #94 同步票据
	tween.tween_callback(func():
		if jewel_fx != null and is_instance_valid(jewel_fx):
			var fx_p := jewel_fx.get_parent()
			if fx_p != null:
				fx_p.remove_child(jewel_fx)
			jewel_fx.queue_free()
		if on_finished.is_valid():
			on_finished.call()
	)
	return tween

# 12. 通用卡牌飞行替身动效 (挂载至 LAYER_FX，支持正面卡牌或牌背，零阻塞且自动清理)
static func animate_card_flight(
	parent_container: Node,
	start_center_pos: Vector2,
	target_center_pos: Vector2,
	card_inst: CardInstance,
	tree: SceneTree,
	duration: float = 0.28,
	on_finished: Callable = Callable(),
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null,
	p_delay: float = 0.0,
	p_card_size: Vector2 = Vector2(88, 124),
	p_is_rotated: bool = false
) -> Tween:
	if parent_container == null or tree == null or not parent_container.is_inside_tree():
		if on_finished.is_valid():
			on_finished.call()
		return null

	var params := TweenGroup.resolve_params(p_group, p_speed_scale, p_reduce_motion)
	var eff_speed: float = float(params["speed_scale"])
	var reduce: bool = bool(params["reduce_motion"])

	var fx_card: Control = null
	if card_inst != null:
		fx_card = CardViewFactory.create_card_view(
			card_inst,
			CardViewFactory.DisplayContext.FIELD_SLOT,
			{
				CardViewFactory.OPT_SIZE_PRESET: CardViewFactory.SizePreset.CUSTOM,
				CardViewFactory.OPT_CUSTOM_SIZE: p_card_size,
				CardViewFactory.OPT_MOUSE_PASSTHROUGH: true,
				CardViewFactory.OPT_SUPPRESS_AURA_GLOW: true
			}
		)
	if fx_card == null:
		var back_panel := PanelContainer.new()
		back_panel.custom_minimum_size = p_card_size
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.14, 0.2, 0.96)
		sb.border_color = Color(0.75, 0.65, 0.42, 0.9)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(6)
		back_panel.add_theme_stylebox_override("panel", sb)
		var back_tex := ArtCatalog.get_card_back_texture()
		if back_tex != null:
			var tex_rect := TextureRect.new()
			tex_rect.texture = back_tex
			tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			back_panel.add_child(tex_rect)
		fx_card = back_panel

	fx_card.name = "FlyingCardFX"
	fx_card.size = p_card_size
	fx_card.pivot_offset = p_card_size * 0.5
	# CardViewFactory.create_card_view 已根据 card_inst.is_rotated 渲染正确的双色朝向，不可再次整卡翻转 PI
	fx_card.rotation = 0.0 if card_inst != null else (PI if p_is_rotated else 0.0)
	fx_card.z_index = 20
	CardViewFactory.set_mouse_passthrough_recursive(fx_card, true)
	fx_card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	UILayers.mount_to_layer(parent_container, fx_card, UILayers.LAYER_FX)
	if p_group != null:
		p_group.track_fx_node(fx_card)

	var tween := _create_managed_tween(fx_card, tree, p_group, eff_speed)
	if tween == null:
		if fx_card != null and is_instance_valid(fx_card):
			var fx_p := fx_card.get_parent()
			if fx_p != null:
				fx_p.remove_child(fx_card)
			fx_card.queue_free()
		if on_finished.is_valid():
			on_finished.call()
		return null

	var half_size := p_card_size * 0.5
	var p0 := start_center_pos - half_size
	var p2 := target_center_pos - half_size
	tween.set_parallel(false)

	if reduce:
		fx_card.global_position = p2
		fx_card.scale = Vector2.ONE
		fx_card.modulate.a = 0.85
		tween.tween_property(fx_card, "modulate:a", 0.0, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		fx_card.global_position = p0
		fx_card.scale = Vector2(0.92, 0.92)
		if p_delay > 0.0:
			fx_card.visible = false
			tween.tween_interval(p_delay)
			tween.tween_callback(func():
				if fx_card != null and is_instance_valid(fx_card):
					fx_card.visible = true
			)
		var fly_dur := maxf(0.06, duration)
		var mid_pos := (p0 + p2) * 0.5 + Vector2(0.0, -28.0)
		tween.tween_method(func(t: float):
			if fx_card == null or not is_instance_valid(fx_card):
				return
			var u := 1.0 - t
			fx_card.global_position = (u * u) * p0 + (2.0 * u * t) * mid_pos + (t * t) * p2
			var s := lerpf(0.92, 1.08, t * 2.0) if t < 0.5 else lerpf(1.08, 0.94, (t - 0.5) * 2.0)
			fx_card.scale = Vector2(s, s)
		, 0.0, 1.0, fly_dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(fx_card, "modulate:a", 0.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	tween.tween_callback(func():
		if fx_card != null and is_instance_valid(fx_card):
			var fx_p := fx_card.get_parent()
			if fx_p != null:
				fx_p.remove_child(fx_card)
			fx_card.queue_free()
		if on_finished.is_valid():
			on_finished.call()
	)
	return tween

# 13. 标准三次贝塞尔缓动曲线采样 (支持过冲控制点)
static func cubic_bezier_ease(t: float, p1x: float, p1y: float, p2x: float, p2y: float) -> float:
	if t <= 0.0:
		return 0.0
	if t >= 1.0:
		return 1.0
	var cx := 3.0 * p1x
	var bx := 3.0 * (p2x - p1x) - cx
	var ax := 1.0 - cx - bx
	var cy := 3.0 * p1y
	var by := 3.0 * (p2y - p1y) - cy
	var ay := 1.0 - cy - by

	var u := t
	for _i in range(5):
		var x := ((ax * u + bx) * u + cx) * u - t
		var dx := (3.0 * ax * u + 2.0 * bx) * u + cx
		if absf(dx) < 1e-5:
			break
		u = clampf(u - x / dx, 0.0, 1.0)
	return ((ay * u + by) * u + cy) * u

# 14. 基于三次贝塞尔曲线的卡牌选中/悬停上下位移动效 (带灵动回弹与零跳变衔接)
static func animate_card_lift(
	card_view: Control,
	target_y: float,
	target_scale: Vector2,
	p_group: TweenGroup,
	duration: float = 0.24,
	p1: Vector2 = Vector2(0.22, 1.32),
	p2: Vector2 = Vector2(0.36, 1.0)
) -> Tween:
	if card_view == null or not is_instance_valid(card_view):
		return null
	if not card_view.is_inside_tree() or (p_group != null and p_group.is_reduce_motion()):
		if p_group != null:
			p_group.kill_tag(&"hover")
		card_view.position.y = target_y
		card_view.scale = target_scale
		return null

	var tw: Tween = p_group.create_tween(card_view, &"hover") if p_group != null else card_view.create_tween()
	if tw == null:
		card_view.position.y = target_y
		card_view.scale = target_scale
		return null

	var start_y := card_view.position.y
	var start_scale := card_view.scale
	tw.tween_method(func(t: float):
		if card_view == null or not is_instance_valid(card_view):
			return
		var e := cubic_bezier_ease(t, p1.x, p1.y, p2.x, p2.y)
		card_view.position.y = lerpf(start_y, target_y, e)
		var sx := maxf(0.05, lerpf(start_scale.x, target_scale.x, e))
		var sy := maxf(0.05, lerpf(start_scale.y, target_scale.y, e))
		card_view.scale = Vector2(sx, sy)
	, 0.0, 1.0, maxf(0.05, duration))
	return tw
