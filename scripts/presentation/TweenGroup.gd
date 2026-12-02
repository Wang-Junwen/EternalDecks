# 表现层 Tween 与临时特效节点生命周期管理容器 (Class B 自管动画与调度器底层容器)
# 负责统一应用 SettingsService.animation_speed_scale / reduce_motion、绑定宿主、按标签替换与销毁零泄漏清理。
class_name TweenGroup
extends RefCounted

## 已注册的活跃 Tween 映射: tag(StringName) -> Array[Tween]
var _tagged_tweens: Dictionary = {}
## 匿名 Tween 列表
var _anonymous_tweens: Array[Tween] = []
## 关联的临时特效节点（如飞行的宝石/幻影卡牌），kill_all 时一并安全释放
var _tracked_fx_nodes: Array[Node] = []
## 局部速率倍率覆盖（<= 0.0 表示跟随全局 SettingsService）
var _speed_scale_override: float = -1.0
## 局部减弱动效覆盖（null 表示跟随全局 SettingsService）
var _reduce_motion_override: Variant = null

## 安全查询 /root/SettingsService Autoload（无 Autoload 的隔离测试返回 null）
static func query_settings_service() -> Node:
	var main_loop := Engine.get_main_loop()
	if main_loop is SceneTree:
		var tree := main_loop as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null("SettingsService")
	return null

## 安全读取全局动画播放速率倍率（无 SettingsService 时安全回退 1.0）
static func query_global_speed_scale() -> float:
	var settings := query_settings_service()
	if settings != null:
		var raw: Variant = settings.get("animation_speed_scale")
		if raw is float or raw is int:
			return clampf(float(raw), 0.1, 100.0)
	return 1.0

## 安全读取全局减弱动效开关（无 SettingsService 时安全回退 false）
static func query_global_reduce_motion() -> bool:
	var settings := query_settings_service()
	if settings != null:
		var raw: Variant = settings.get("reduce_motion")
		if raw is bool:
			return raw
	return false

## 供外部无宿主 Tween 场景（如 CardAnimator 静态方法）直接解析有效速率与减弱动效标志
static func resolve_params(
	p_group: TweenGroup = null,
	p_speed_scale: float = -1.0,
	p_reduce_motion: Variant = null
) -> Dictionary:
	var eff_speed: float
	if p_speed_scale > 0.0:
		eff_speed = clampf(p_speed_scale, 0.1, 100.0)
	elif p_group != null:
		eff_speed = p_group.get_effective_speed_scale()
	else:
		eff_speed = query_global_speed_scale()

	var eff_reduce: bool
	if p_reduce_motion != null:
		eff_reduce = bool(p_reduce_motion)
	elif p_group != null:
		eff_reduce = p_group.is_reduce_motion()
	else:
		eff_reduce = query_global_reduce_motion()

	return {
		"speed_scale": eff_speed,
		"reduce_motion": eff_reduce
	}

## 创建并追踪一个绑定到 host 的 Tween。
## - replace_existing == true 且 tag != &"" 时，先 kill 同名旧 Tween。
## - 自动绑定宿主节点并应用有效播放倍率。
## - 若 host 无效或未入树返回 null。
func create_tween(
	host: Node,
	tag: StringName = &"",
	replace_existing: bool = true,
	ignore_speed_scale: bool = false
) -> Tween:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return null

	if replace_existing and tag != &"":
		kill_tag(tag)

	var tw: Tween = host.create_tween()
	if tw == null:
		return null
	tw.bind_node(host)

	if not ignore_speed_scale:
		var scale := get_effective_speed_scale()
		if not is_equal_approx(scale, 1.0):
			tw.set_speed_scale(scale)

	_register_tween(tw, tag)
	return tw

## 接管外部（如 CardAnimator）创建的 Tween，纳入生命周期管理
func track_tween(tween: Tween, tag: StringName = &"", replace_existing: bool = true) -> Tween:
	if tween == null or not tween.is_valid():
		return tween
	if replace_existing and tag != &"":
		kill_tag(tag)
	_register_tween(tween, tag)
	return tween

## 注册临时生成的 FX 节点（kill_all 时自动移除并 queue_free）
func track_fx_node(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if not _tracked_fx_nodes.has(node):
		_tracked_fx_nodes.append(node)

## 立即中止并清理指定 tag 的全部 Tween
func kill_tag(tag: StringName) -> void:
	if tag == &"" or not _tagged_tweens.has(tag):
		return
	var arr: Array = _tagged_tweens[tag]
	_tagged_tweens.erase(tag)
	for item in arr:
		if item is Tween:
			var tw := item as Tween
			if tw.is_valid():
				tw.kill()

## 中止并清理全部已追踪的 Tween 与临时 FX 节点（用于 _exit_tree / dispose / cancel_all）
func kill_all() -> void:
	for tag in _tagged_tweens.keys():
		var arr: Array = _tagged_tweens[tag]
		for item in arr:
			if item is Tween:
				var tw := item as Tween
				if tw.is_valid():
					tw.kill()
	_tagged_tweens.clear()

	for item in _anonymous_tweens:
		if item is Tween:
			var tw := item as Tween
			if tw.is_valid():
				tw.kill()
	_anonymous_tweens.clear()

	for fx in _tracked_fx_nodes:
		if fx != null and is_instance_valid(fx) and not fx.is_queued_for_deletion():
			var p := fx.get_parent()
			if p != null:
				p.remove_child(fx)
			fx.queue_free()
	_tracked_fx_nodes.clear()

## 清理已失效条目并统计当前活跃 Tween 数量（供测试断言零泄漏）
func get_active_count() -> int:
	_prune_invalid()
	var total: int = _anonymous_tweens.size()
	for tag in _tagged_tweens:
		total += (_tagged_tweens[tag] as Array).size()
	return total

## 查询当前仍存活的托管 FX 节点数量（供测试断言零泄漏）
func get_tracked_fx_count() -> int:
	var alive: Array[Node] = []
	for fx in _tracked_fx_nodes:
		if fx != null and is_instance_valid(fx) and not fx.is_queued_for_deletion():
			alive.append(fx)
	_tracked_fx_nodes = alive
	return _tracked_fx_nodes.size()

## 查询当前生效的速率倍率（安全查询 /root/SettingsService，无 Autoload 回退 1.0）
func get_effective_speed_scale() -> float:
	if _speed_scale_override > 0.0:
		return clampf(_speed_scale_override, 0.1, 100.0)
	return query_global_speed_scale()

## 查询当前是否启用减弱动效（安全查询 /root/SettingsService，无 Autoload 回退 false）
func is_reduce_motion() -> bool:
	if _reduce_motion_override != null:
		return bool(_reduce_motion_override)
	return query_global_reduce_motion()

## 测试/调度器注入覆盖接口
func set_overrides(speed_scale: float = -1.0, reduce_motion: Variant = null) -> void:
	_speed_scale_override = speed_scale
	_reduce_motion_override = reduce_motion

## 动态更新仍在运行中 Tween 的播放速率（如 SettingsService 实时修改或调度器切换模式）
func refresh_running_speed_scales() -> void:
	_prune_invalid()
	var scale := get_effective_speed_scale()
	for tag in _tagged_tweens:
		for tw in _tagged_tweens[tag]:
			if tw is Tween and (tw as Tween).is_valid():
				(tw as Tween).set_speed_scale(scale)
	for tw in _anonymous_tweens:
		if tw is Tween and (tw as Tween).is_valid():
			(tw as Tween).set_speed_scale(scale)

func _register_tween(tw: Tween, tag: StringName) -> void:
	_prune_invalid()
	if tag == &"":
		_anonymous_tweens.append(tw)
	else:
		var arr: Array[Tween] = []
		if _tagged_tweens.has(tag):
			arr = _tagged_tweens[tag]
		arr.append(tw)
		_tagged_tweens[tag] = arr

func _prune_invalid() -> void:
	var alive_anon: Array[Tween] = []
	for tw in _anonymous_tweens:
		if tw != null and tw.is_valid():
			alive_anon.append(tw)
	_anonymous_tweens = alive_anon

	var dead_tags: Array[StringName] = []
	for tag in _tagged_tweens:
		var arr: Array = _tagged_tweens[tag]
		var alive_tagged: Array[Tween] = []
		for tw in arr:
			if tw is Tween and (tw as Tween).is_valid():
				alive_tagged.append(tw as Tween)
		if alive_tagged.is_empty():
			dead_tags.append(tag)
		else:
			_tagged_tweens[tag] = alive_tagged
	for dt in dead_tags:
		_tagged_tweens.erase(dt)
