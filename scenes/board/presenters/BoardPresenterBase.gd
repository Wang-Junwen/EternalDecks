# 牌桌表现层调度器统一基类 (生命周期契约 + 弱耦合上下文 + 向上信号通信通道)
class_name BoardPresenterBase
extends RefCounted

## 统一信号契约（Presenter 向上通信唯一通道：禁止 Presenter 间互相引用）
signal feedback_requested(text: String, is_warning: bool)
signal tooltip_requested(data: TooltipData, pos: Vector2)
signal tooltip_canceled(immediate: bool)
signal refresh_requested()
signal presentation_ticket_requested(tag: String, timeout_sec: float, on_acquired: Callable)

## refs 字典标准公共键名常量
const REF_ENGINE := &"engine"
const REF_STATE_MACHINE := &"state_machine"
const REF_BOARD_VIEW := &"board_view"
const REF_ANIM_SCHEDULER := &"anim_scheduler"

## 受保护的弱耦合上下文（仅保留最小只读状态与场景树载体，严禁跨区操作他方 Presenter）
var _engine: GameEngine = null
var _board_view: Control = null
var _anim_scheduler: BoardAnimationScheduler = null
var _tween_group: TweenGroup = TweenGroup.new()
var _is_disposed: bool = false

## 统一生命周期入口 1：装配节点与配置引用
func setup(refs: Variant, legacy_arg1: Variant = null, legacy_arg2: Variant = null) -> void:
	_is_disposed = false
	if _tween_group != null:
		_tween_group.kill_all()
	if refs is Dictionary:
		var dict := refs as Dictionary
		_engine = dict.get(REF_ENGINE, null) as GameEngine
		_board_view = dict.get(REF_BOARD_VIEW, null) as Control
		_anim_scheduler = dict.get(REF_ANIM_SCHEDULER, null) as BoardAnimationScheduler
		_on_setup(dict)
	else:
		_on_legacy_setup(refs, legacy_arg1, legacy_arg2)

## 子类覆写钩子：兼容旧版多参数 setup 签名（新代码一律传 Dictionary）
func _on_legacy_setup(_arg0: Variant, _arg1: Variant, _arg2: Variant) -> void:
	pass

## 统一生命周期入口 2：幂等状态刷新（供 BoardView.refresh_all() 统一广播）
func render(state: GameState) -> void:
	if _is_disposed or state == null:
		return
	_on_render(state)

## 统一生命周期入口 3：安全清理（清理 Tween、断开信号、清空节点缓存）
func dispose() -> void:
	if _is_disposed:
		return
	_is_disposed = true
	if _tween_group != null:
		_tween_group.kill_all()
	_on_dispose()
	_anim_scheduler = null
	_engine = null
	_board_view = null

## 子类覆写钩子：装配节点引用并绑定局部事件
func _on_setup(_refs: Dictionary) -> void:
	pass

## 子类覆写钩子：根据 GameState 幂等更新表现
func _on_render(_state: GameState) -> void:
	pass

## 子类覆写钩子：释放 Tween、断开监听与清空缓存
func _on_dispose() -> void:
	pass

## 辅助方法：安全获取当前 GameState
func _get_state() -> GameState:
	return _engine.get_state() if _engine != null else null

## 辅助方法：判断宿主载体是否已入树
func _is_tree_ready() -> bool:
	return _board_view != null and is_instance_valid(_board_view) and _board_view.is_inside_tree()

## 辅助方法：安全获取 SceneTree
func _get_tree() -> SceneTree:
	return _board_view.get_tree() if _is_tree_ready() else null

## 辅助方法：安全创建并纳入 _tween_group 托管的 Tween
func _create_tween(tag: StringName = &"", host: Node = null, replace_existing: bool = true) -> Tween:
	var target_host: Node = host if host != null else _board_view
	if target_host == null or not is_instance_valid(target_host) or not target_host.is_inside_tree():
		return null
	return _tween_group.create_tween(target_host, tag, replace_existing)

## 辅助方法：安全获取挂载的 BoardAnimationScheduler
func _get_scheduler() -> BoardAnimationScheduler:
	if _anim_scheduler != null and is_instance_valid(_anim_scheduler):
		return _anim_scheduler
	if _board_view != null and is_instance_valid(_board_view) and "anim_scheduler" in _board_view:
		var cand: Variant = _board_view.get("anim_scheduler")
		if cand is BoardAnimationScheduler and is_instance_valid(cand):
			_anim_scheduler = cand as BoardAnimationScheduler
			return _anim_scheduler
	return null

## 辅助方法：允许 BoardView 在动态设置 sync_controller 时补充注入 anim_scheduler
func set_anim_scheduler(p_scheduler: BoardAnimationScheduler) -> void:
	_anim_scheduler = p_scheduler

## 辅助方法：申请表现层同步阻塞票据
func _acquire_ticket(tag: String, timeout_sec: float = 3.0) -> int:
	if _board_view != null and is_instance_valid(_board_view) and _board_view.has_method("acquire_presentation_ticket"):
		return int(_board_view.call("acquire_presentation_ticket", tag, timeout_sec))
	return -1

## 辅助方法：释放表现层同步阻塞票据
func _release_ticket(ticket_id: int) -> void:
	if ticket_id > 0 and _board_view != null and is_instance_valid(_board_view) and _board_view.has_method("release_presentation_ticket"):
		_board_view.call("release_presentation_ticket", ticket_id)

## 辅助方法：向上发射反馈文案信号
func _emit_feedback(text: String, is_warning: bool = false) -> void:
	feedback_requested.emit(text, is_warning)

## 辅助方法：向上发射 Tooltip 展示信号
func _emit_tooltip(data: TooltipData, pos: Vector2 = Vector2.ZERO) -> void:
	tooltip_requested.emit(data, pos)

## 辅助方法：向上发射 Tooltip 隐藏信号
func _emit_tooltip_canceled(immediate: bool = false) -> void:
	tooltip_canceled.emit(immediate)

## 辅助方法：向上请求全盘刷新
func _emit_refresh() -> void:
	refresh_requested.emit()
