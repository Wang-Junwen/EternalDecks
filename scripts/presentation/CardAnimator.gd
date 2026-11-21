# 卡牌动效与视觉表现工具类 (纯代码 Tween 平滑动画，与数据逻辑完全解耦)
class_name CardAnimator
extends RefCounted

# 卡牌打出平滑位移动画
static func animate_play_card(
	card_view: Control,
	target_global_pos: Vector2,
	tree: SceneTree,
	duration: float = 0.25,
	on_finished: Callable = Callable()
) -> void:
	if card_view == null or tree == null:
		if on_finished.is_valid():
			on_finished.call()
		return
		
	var tween: Tween = tree.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(card_view, "global_position", target_global_pos, duration)
	tween.parallel().tween_property(card_view, "scale", Vector2(1.05, 1.05), duration * 0.5)
	tween.tween_property(card_view, "scale", Vector2(1.0, 1.0), duration * 0.5)
	if on_finished.is_valid():
		tween.tween_callback(on_finished)

# 河流满溢清空淡出下沉动画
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
		
	var tween: Tween = tree.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for cv in river_card_views:
		if cv != null and cv.is_inside_tree():
			tween.tween_property(cv, "position:y", cv.position.y + 40.0, duration)
			tween.tween_property(cv, "modulate:a", 0.0, duration)
			
	var seq: Tween = tree.create_tween()
	seq.tween_interval(duration)
	if on_finished.is_valid():
		seq.tween_callback(on_finished)

# 操作非法/警告抖动反馈
static func shake_control(node: Control, tree: SceneTree, intensity: float = 8.0, duration: float = 0.2) -> void:
	if node == null or tree == null:
		return
	var orig_pos := node.position
	var tween: Tween = tree.create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_property(node, "position:x", orig_pos.x - intensity, duration * 0.25)
	tween.tween_property(node, "position:x", orig_pos.x + intensity, duration * 0.25)
	tween.tween_property(node, "position:x", orig_pos.x - intensity * 0.5, duration * 0.25)
	tween.tween_property(node, "position:x", orig_pos.x, duration * 0.25)

# 星星获得耀光放大动效
static func pop_star(token_node: Control, tree: SceneTree) -> void:
	if token_node == null or tree == null:
		return
	var tween: Tween = tree.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	token_node.scale = Vector2(0.3, 0.3)
	tween.tween_property(token_node, "scale", Vector2(1.3, 1.3), 0.25)
	tween.tween_property(token_node, "scale", Vector2(1.0, 1.0), 0.15)
