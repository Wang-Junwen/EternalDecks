# 表现层动画与核心状态机阻塞同步控制器 (Task #94)
# 负责通过票据锁 (acquire_ticket / release_ticket) 阻塞核心状态机的后置推进，
# 确保宝石净化、河流清空、地形翻牌、星标弹出等关键动效播完后再触发回合交接或胜负结算。
class_name PresentationSyncController
extends Node

signal sync_batch_started(sync_id: int)
signal sync_batch_finished(sync_id: int, timed_out: bool)
signal input_lock_changed(is_locked: bool)

## 单批次最大等待超时（秒），超时强制放行防止死锁
@export var max_batch_timeout_sec: float = 5.0
## Headless 环境下是否自动跳过动画等待（默认 true，保证 UI 测试秒过；专项测试可置 false）
@export var auto_skip_in_headless: bool = true

var engine: GameEngine = null
var state_machine: InputStateMachine = null

var _current_sync_id: int = -1
var _is_collecting: bool = false
var _next_ticket_id: int = 0
var _active_tickets: Dictionary = {} # ticket_id -> {tag, elapsed, timeout, sync_id}
var _batch_elapsed_sec: float = 0.0
var _input_locked: bool = false

func _exit_tree() -> void:
	_disconnect_engine_signals()

## 绑定当前对局引擎与交互状态机
func setup(p_engine: GameEngine, p_state_machine: InputStateMachine = null) -> void:
	_disconnect_engine_signals()
	force_flush()
	engine = p_engine
	state_machine = p_state_machine
	if engine != null and engine.get_events() != null:
		var ev := engine.get_events()
		if not ev.presentation_sync_requested.is_connected(_on_presentation_sync_requested):
			ev.presentation_sync_requested.connect(_on_presentation_sync_requested)

func _disconnect_engine_signals() -> void:
	if engine != null and engine.get_events() != null:
		var ev := engine.get_events()
		if ev.presentation_sync_requested.is_connected(_on_presentation_sync_requested):
			ev.presentation_sync_requested.disconnect(_on_presentation_sync_requested)

## 判断当前是否应走 Headless 自动跳过快路径
func should_auto_skip() -> bool:
	return auto_skip_in_headless and DisplayServer.get_name() == "headless"

## 查询当前是否正在等待表现层动画批次完成
func is_busy() -> bool:
	return _current_sync_id > 0

## 查询当前活跃票据数量（供调试与测试断言）
func get_active_ticket_count() -> int:
	return _active_tickets.size()

## 申请一个动画票据
## 支持在当前同步批次活跃期间调用，以及在同一行动事务期间预登记（将在 presentation_sync_requested 到达时自动并入批次）
## 返回全局唯一 ticket_id (> 0)；若当前不需要阻塞同步则返回 -1
func acquire_ticket(tag: String, custom_timeout_sec: float = 3.0) -> int:
	if should_auto_skip():
		return -1
	if engine == null or engine.lifecycle == null or not engine.lifecycle.require_presentation_sync:
		return -1

	_next_ticket_id += 1
	var tid: int = _next_ticket_id
	var bound_sync_id: int = _current_sync_id if _current_sync_id > 0 else 0
	_active_tickets[tid] = {
		"tag": tag,
		"elapsed": 0.0,
		"timeout": maxf(0.1, custom_timeout_sec),
		"sync_id": bound_sync_id
	}

	# 若在事务中预登记（尚未收到 presentation_sync_requested），帧末做孤儿清理兜底
	if bound_sync_id == 0:
		call_deferred("_cleanup_orphan_pre_tickets")

	return tid

## 释放一个已完成的动画票据；当活跃票据归零且收集窗口已关闭时，自动完成同步并回调引擎
func release_ticket(ticket_id: int) -> void:
	if ticket_id <= 0 or not _active_tickets.has(ticket_id):
		return
	_active_tickets.erase(ticket_id)

	if _current_sync_id > 0 and not _is_collecting and _active_tickets.is_empty():
		_finish_current_batch(false)

## 强制释放所有票据并立即推进（用于重置对局/返回选关/异常清理）
func force_flush() -> void:
	var had_batch := (_current_sync_id > 0)
	var flush_sync_id := _current_sync_id
	_active_tickets.clear()
	_is_collecting = false
	_batch_elapsed_sec = 0.0
	_current_sync_id = -1
	_set_input_locked(false)

	if had_batch:
		if engine != null:
			engine.complete_presentation_sync(flush_sync_id)
		sync_batch_finished.emit(flush_sync_id, true)

func _on_presentation_sync_requested(sync_id: int, _context: Dictionary) -> void:
	if should_auto_skip():
		_active_tickets.clear()
		if engine != null:
			engine.complete_presentation_sync(sync_id)
		return

	# 将同一行动事务内预登记的票据并入当前批次
	for tid in _active_tickets.keys():
		var info: Dictionary = _active_tickets[tid]
		if int(info.get("sync_id", 0)) == 0:
			info["sync_id"] = sync_id
			_active_tickets[tid] = info

	_current_sync_id = sync_id
	_is_collecting = true
	_batch_elapsed_sec = 0.0
	_set_input_locked(true)
	sync_batch_started.emit(sync_id)

	# 帧末关闭收集窗口：确保同帧内所有 Presenter 与 action_executed 均有机会申请票据
	call_deferred("_finalize_collection_window", sync_id)

func _finalize_collection_window(sync_id: int) -> void:
	if _current_sync_id != sync_id:
		return
	_is_collecting = false
	if _active_tickets.is_empty():
		_finish_current_batch(false)

func _cleanup_orphan_pre_tickets() -> void:
	if _current_sync_id > 0:
		return
	var orphans: Array = []
	for tid in _active_tickets.keys():
		if int(_active_tickets[tid].get("sync_id", 0)) == 0:
			orphans.append(tid)
	for tid in orphans:
		_active_tickets.erase(tid)

func _process(delta: float) -> void:
	if _current_sync_id <= 0:
		return

	_batch_elapsed_sec += delta

	# 检查单票据超时
	var expired_tickets: Array = []
	for tid in _active_tickets.keys():
		var info: Dictionary = _active_tickets[tid]
		info["elapsed"] = float(info.get("elapsed", 0.0)) + delta
		_active_tickets[tid] = info
		if float(info["elapsed"]) >= float(info.get("timeout", 3.0)):
			expired_tickets.append(tid)

	for tid in expired_tickets:
		var tag_name := String(_active_tickets[tid].get("tag", "unknown"))
		push_warning("[PresentationSyncController] 动画票据超时强制释放: ticket=%d tag=%s sync_id=%d" % [tid, tag_name, _current_sync_id])
		_active_tickets.erase(tid)

	# 检查整批次总超时（Watchdog 防死锁兜底）
	if _batch_elapsed_sec >= max_batch_timeout_sec:
		push_warning("[PresentationSyncController] 表现层同步批次超时 (%.2fs >= %.2fs)，Watchdog 强制放行 sync_id=%d" % [_batch_elapsed_sec, max_batch_timeout_sec, _current_sync_id])
		_finish_current_batch(true)
		return

	if not _is_collecting and _active_tickets.is_empty():
		_finish_current_batch(not expired_tickets.is_empty())

func _finish_current_batch(timed_out: bool) -> void:
	if _current_sync_id <= 0:
		return
	var finished_sync_id := _current_sync_id
	_current_sync_id = -1
	_is_collecting = false
	_batch_elapsed_sec = 0.0
	_active_tickets.clear()
	_set_input_locked(false)

	if engine != null:
		engine.complete_presentation_sync(finished_sync_id)
	sync_batch_finished.emit(finished_sync_id, timed_out)

func _set_input_locked(locked: bool) -> void:
	if _input_locked == locked and (state_machine == null or state_machine.is_input_locked == locked):
		return
	_input_locked = locked
	if state_machine != null:
		state_machine.set_input_locked(locked)
	input_lock_changed.emit(locked)
