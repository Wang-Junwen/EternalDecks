# 牌桌卡牌 2D 透视射线伪 3D 悬停展示控制器
# 覆盖四大区域：场地中已放置卡牌、复苏区神座与场地永恒者、生命之河卡牌、场地卡(地形卡)
# 采用「原位隐形占位 + FXLayer 顶层 2x 超采样 SubViewport + 透视射线 Shader」架构：
# - 零点击拦截（原卡仍在原位接收所有点击与信号）
# - 零布局抖动与遮挡（始终悬浮于所有牌槽与相邻卡牌之上）
# - 零黑框（纯标准 UI 节点渲染于 transparent_bg SubViewport）
# - 兼容 SettingsService.reduce_motion 与 Headless 测试安全
class_name CardHover3DController
extends Node

const TILT_SHADER := preload("res://assets/shaders/card_3d_tilt.gdshader")
const PREFAB_ETERNAL_CARD := preload("res://scenes/cards/EternalCardView.tscn")
const PREFAB_NUMBER_CARD := preload("res://scenes/cards/NumberCardView.tscn")
const PREFAB_ABILITY_CARD := preload("res://scenes/cards/AbilityCardView.tscn")

const MAX_ROT_X_DEG: float = 15.0
const MAX_ROT_Y_DEG: float = 17.0
const HOVER_SCALE: float = 1.28
const HOVER_LIFT_Y: float = 16.0
const SUPERSAMPLE: float = 3.0
const VIEWPORT_PAD: float = 6.0

var _board_view: Control = null
var _custom_overlay_parent: Control = null
var _custom_card_picker: Callable = Callable()
var _custom_feedback_cb: Callable = Callable()
var _overlay_root: Control = null
var _shadow_panel: Panel = null
var _preview_rect: TextureRect = null
var _shader_mat: ShaderMaterial = null
var _sub_viewport: SubViewport = null
var _vp_scale_holder: Control = null

var _hovered_source: Control = null
var _active_snapshot: Control = null
var _hovered_base_rect: Rect2 = Rect2()
var _cur_rot_x: float = 0.0
var _cur_rot_y: float = 0.0
var _cur_scale: float = 1.0
var _cur_center: Vector2 = Vector2.ZERO
var _is_active: bool = false

## 观测属性（供自动化测试断言）
var active_source_card: Control:
	get: return _hovered_source
var current_tilt_deg: Vector2:
	get: return Vector2(_cur_rot_x, _cur_rot_y)
var is_hover_active: bool:
	get: return _is_active

## 返回当前 3D 放大悬停卡牌的屏幕包围盒（供 UniversalHoverTooltip 精准避让，避免遮挡）
func get_active_avoid_rect() -> Rect2:
	if not _is_active or _hovered_source == null or not is_instance_valid(_hovered_source):
		return Rect2()
	var base_size: Vector2 = _hovered_base_rect.size
	if base_size.x <= 1.0 or base_size.y <= 1.0:
		return Rect2()
	var target_scale: float = 1.12 if _is_reduce_motion() else HOVER_SCALE
	var padded_size: Vector2 = (base_size + Vector2(VIEWPORT_PAD * 2.0, VIEWPORT_PAD * 2.0)) * target_scale
	var vp_size := _get_viewport_size()
	var target_center := _hovered_base_rect.get_center() + Vector2(0.0, -HOVER_LIFT_Y)
	var half_w: float = padded_size.x * 0.5 + 8.0
	var half_h: float = padded_size.y * 0.5 + 8.0
	target_center.x = clampf(target_center.x, half_w, vp_size.x - half_w)
	target_center.y = clampf(target_center.y, half_h, vp_size.y - half_h)
	return Rect2(target_center - padded_size * 0.5, padded_size)

func setup(board_view: Control) -> void:
	dispose()
	_board_view = board_view
	if _is_headless():
		return
	_ensure_overlay_nodes()

## 通用自定义宿主接入（供 ArtTestSandbox 美术模拟沙盒等非 BoardView 场景复用）
func setup_custom(
	host: Control,
	card_picker: Callable,
	overlay_parent: Control = null,
	feedback_cb: Callable = Callable()
) -> void:
	dispose()
	_board_view = host
	_custom_card_picker = card_picker
	_custom_overlay_parent = overlay_parent if overlay_parent != null else host
	_custom_feedback_cb = feedback_cb
	if _is_headless():
		return
	_ensure_overlay_nodes()

func dispose() -> void:
	_clear_hover_immediate()
	if _overlay_root != null and is_instance_valid(_overlay_root) and not _overlay_root.is_queued_for_deletion():
		_overlay_root.queue_free()
	_overlay_root = null
	_shadow_panel = null
	_preview_rect = null
	_shader_mat = null
	_sub_viewport = null
	_vp_scale_holder = null
	_board_view = null
	_custom_overlay_parent = null
	_custom_card_picker = Callable()
	_custom_feedback_cb = Callable()

func _exit_tree() -> void:
	dispose()

func _is_headless() -> bool:
	return OS.has_feature("headless") or DisplayServer.get_name() == "headless"

func _is_reduce_motion() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return false
	var sets := tree.root.get_node_or_null("SettingsService")
	return sets != null and bool(sets.get("reduce_motion"))

func _ensure_overlay_nodes() -> void:
	if _overlay_root != null and is_instance_valid(_overlay_root):
		return
	if _board_view == null or not is_instance_valid(_board_view) or not _board_view.is_inside_tree():
		return
	var fx_layer: Node = _custom_overlay_parent if (_custom_overlay_parent != null and is_instance_valid(_custom_overlay_parent)) else UILayers.resolve_layer(_board_view, UILayers.LAYER_FX)
	if fx_layer == null:
		return

	_overlay_root = Control.new()
	_overlay_root.name = "CardHover3DOverlay"
	_overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_root.z_index = 80 if _custom_overlay_parent != null else 40
	_overlay_root.visible = false
	fx_layer.add_child(_overlay_root)

	_sub_viewport = SubViewport.new()
	_sub_viewport.name = "CardSnapshotViewport"
	_sub_viewport.transparent_bg = true
	_sub_viewport.disable_3d = true
	_sub_viewport.gui_disable_input = true
	_sub_viewport.size_2d_override_stretch = true
	_sub_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_sub_viewport.size_2d_override = Vector2i(128, 178)
	_sub_viewport.size = Vector2i(384, 534)
	_overlay_root.add_child(_sub_viewport)

	_vp_scale_holder = Control.new()
	_vp_scale_holder.name = "ScaleHolder"
	_vp_scale_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp_scale_holder.scale = Vector2.ONE
	_sub_viewport.add_child(_vp_scale_holder)

	_shadow_panel = Panel.new()
	_shadow_panel.name = "DynamicShadow"
	_shadow_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh_sb := StyleBoxFlat.new()
	sh_sb.bg_color = Color(0.02, 0.03, 0.06, 0.48)
	sh_sb.corner_radius_top_left = 10
	sh_sb.corner_radius_top_right = 10
	sh_sb.corner_radius_bottom_left = 10
	sh_sb.corner_radius_bottom_right = 10
	sh_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sh_sb.shadow_size = 18
	_shadow_panel.add_theme_stylebox_override("panel", sh_sb)
	_overlay_root.add_child(_shadow_panel)

	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = TILT_SHADER
	_shader_mat.set_shader_parameter("fov", 36.0)
	_shader_mat.set_shader_parameter("x_rot", 0.0)
	_shader_mat.set_shader_parameter("y_rot", 0.0)
	_shader_mat.set_shader_parameter("glint_intensity", 0.16)

	_preview_rect = TextureRect.new()
	_preview_rect.name = "PerspectiveCardPreview"
	_preview_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_preview_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_preview_rect.material = _shader_mat
	_preview_rect.texture = _sub_viewport.get_texture()
	_overlay_root.add_child(_preview_rect)

## 供外部在刷新牌桌或切屏前安全归还悬停卡牌
func clear_hover() -> void:
	_clear_hover_immediate()

func _clear_hover_immediate() -> void:
	if _hovered_source != null and is_instance_valid(_hovered_source):
		_hovered_source.modulate.a = 1.0
	_hovered_source = null
	_active_snapshot = null
	_is_active = false
	_cur_rot_x = 0.0
	_cur_rot_y = 0.0
	_cur_scale = 1.0
	if _overlay_root != null and is_instance_valid(_overlay_root):
		_overlay_root.visible = false
	if _sub_viewport != null and is_instance_valid(_sub_viewport):
		_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _vp_scale_holder != null and is_instance_valid(_vp_scale_holder):
		# 立即从节点树移除并释放旧预览，杜绝切换卡牌时旧卡与新卡重叠或串牌
		for c in _vp_scale_holder.get_children():
			_vp_scale_holder.remove_child(c)
			c.free()

func _process(delta: float) -> void:
	if _is_headless() or _board_view == null or not is_instance_valid(_board_view) or not _board_view.is_inside_tree():
		return
	if not _board_view.visible or _is_modal_blocking() or _is_dragging_or_busy():
		if _is_active:
			_clear_hover_immediate()
		return

	var vp := _board_view.get_viewport()
	if vp == null:
		return
	var mouse_pos: Vector2 = vp.get_mouse_position()
	var hit_card := _pick_hoverable_card(mouse_pos)
	update_hover_for_card(hit_card, mouse_pos, delta)

func _unhandled_key_input(event: InputEvent) -> void:
	if _is_headless() or not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_V and not key_ev.ctrl_pressed and not key_ev.alt_pressed:
		# 避免在输入框打字时误触
		var vp := get_viewport()
		var focused := vp.gui_get_focus_owner() if vp != null else null
		if focused is LineEdit or focused is TextEdit:
			return
		var variant: StringName = ArtCatalog.toggle_medusa_depth_variant()
		var label := "A 版 (E-09-1-a)" if variant == &"a" else "B 版 (E-09-1-b)"
		var tip_msg := "【美杜莎深度图 A/B 对比】已切换为：%s（按 V 键随时切换）" % label
		if _custom_feedback_cb.is_valid():
			_custom_feedback_cb.call(tip_msg)
		elif _board_view != null and is_instance_valid(_board_view) and _board_view.has_method("_on_feedback_updated"):
			_board_view._on_feedback_updated(tip_msg, false)
		if _active_snapshot != null and is_instance_valid(_active_snapshot) and _active_snapshot.has_method("apply_hover_3d_depth_material"):
			var norm_tilt := Vector2(
				clampf(_cur_rot_y / maxf(MAX_ROT_Y_DEG, 0.001), -1.0, 1.0),
				clampf(-_cur_rot_x / maxf(MAX_ROT_X_DEG, 0.001), -1.0, 1.0)
			)
			_active_snapshot.apply_hover_3d_depth_material(true, norm_tilt)

## 核心更新入口（同时供单元测试直接驱动验证）
func update_hover_for_card(target_card: Control, mouse_pos: Vector2, delta: float = 0.016) -> void:
	if target_card == null or not is_instance_valid(target_card) or not target_card.is_visible_in_tree():
		if _is_active:
			_clear_hover_immediate()
		return

	if target_card != _hovered_source:
		_begin_hover(target_card)

	if not _is_active or _hovered_source == null or not is_instance_valid(_hovered_source):
		return

	var rect := _hovered_source.get_global_rect()
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		_clear_hover_immediate()
		return
	_hovered_base_rect = rect

	# 计算鼠标相对放大后卡牌中心的归一化偏移 [-1, 1]，确保在放大卡面全范围内 3D 倾斜平滑线性
	var center := rect.get_center()
	var active_scale: float = maxf(_cur_scale, 1.0)
	var active_center: Vector2 = _cur_center if _cur_center != Vector2.ZERO else center
	var active_half_w: float = maxf(rect.size.x * active_scale * 0.5, 1.0)
	var active_half_h: float = maxf(rect.size.y * active_scale * 0.5, 1.0)
	var nx: float = clampf((mouse_pos.x - active_center.x) / active_half_w, -1.0, 1.0)
	var ny: float = clampf((mouse_pos.y - active_center.y) / active_half_h, -1.0, 1.0)

	var reduce := _is_reduce_motion()
	var target_rot_y: float = 0.0 if reduce else (nx * MAX_ROT_Y_DEG)
	var target_rot_x: float = 0.0 if reduce else (-ny * MAX_ROT_X_DEG)
	var target_scale: float = 1.12 if reduce else HOVER_SCALE

	var smooth: float = 1.0 - exp(-14.0 * maxf(delta, 0.001))
	_cur_rot_x = lerpf(_cur_rot_x, target_rot_x, smooth)
	_cur_rot_y = lerpf(_cur_rot_y, target_rot_y, smooth)
	_cur_scale = lerpf(_cur_scale, target_scale, smooth)

	# 屏幕边缘防裁切：顶部神座向下微舒展，中下部卡牌优雅上浮
	var vp_size := _get_viewport_size()
	var target_center := center + Vector2(0.0, -HOVER_LIFT_Y)
	var half_w: float = rect.size.x * target_scale * 0.5 + 16.0
	var half_h: float = rect.size.y * target_scale * 0.5 + 16.0
	target_center.x = clampf(target_center.x, half_w, vp_size.x - half_w)
	target_center.y = clampf(target_center.y, half_h, vp_size.y - half_h)
	_cur_center = _cur_center.lerp(target_center, smooth)

	if _is_headless() or _preview_rect == null or not is_instance_valid(_preview_rect):
		return

	_shader_mat.set_shader_parameter("x_rot", _cur_rot_x)
	_shader_mat.set_shader_parameter("y_rot", _cur_rot_y)

	# 联动驱动复苏态永恒者立绘的 2.5D 深度视差 + 法线光照（如国王 E-03 深度/法线贴图试验）
	if _active_snapshot != null and is_instance_valid(_active_snapshot) and _active_snapshot.has_method("apply_hover_3d_depth_material"):
		var norm_tilt := Vector2(
			clampf(_cur_rot_y / maxf(MAX_ROT_Y_DEG, 0.001), -1.0, 1.0),
			clampf(-_cur_rot_x / maxf(MAX_ROT_X_DEG, 0.001), -1.0, 1.0)
		)
		_active_snapshot.apply_hover_3d_depth_material(true, norm_tilt)

	var display_size: Vector2 = (rect.size + Vector2(VIEWPORT_PAD * 2.0, VIEWPORT_PAD * 2.0)) * _cur_scale
	_preview_rect.size = display_size
	_preview_rect.position = _cur_center - display_size * 0.5

	if _shadow_panel != null and is_instance_valid(_shadow_panel):
		var sh_size: Vector2 = rect.size * _cur_scale * 0.94
		var sh_offset := Vector2(-_cur_rot_y * 0.9, _cur_rot_x * 0.9 + 14.0)
		_shadow_panel.size = sh_size
		_shadow_panel.position = _cur_center - sh_size * 0.5 + sh_offset

func _begin_hover(card: Control) -> void:
	_clear_hover_immediate()
	_hovered_source = card
	_is_active = true
	_hovered_base_rect = card.get_global_rect()
	_cur_center = _hovered_base_rect.get_center()
	_cur_scale = 1.0
	_cur_rot_x = 0.0
	_cur_rot_y = 0.0

	if _is_headless():
		return
	_ensure_overlay_nodes()
	if _overlay_root == null or _sub_viewport == null or _vp_scale_holder == null:
		return

	# 构建 2x 超采样纯静态视觉快照（剥离脚本避免重跑 _ready 或触发信号）
	var card_size := _hovered_base_rect.size
	if card_size.x <= 1.0 or card_size.y <= 1.0:
		card_size = card.custom_minimum_size
	if card_size.x <= 1.0 or card_size.y <= 1.0:
		_clear_hover_immediate()
		return

	# 使用 size_2d_override + size_2d_override_stretch 以 3x 原生 DPI 重新光栅化矢量字体与高分原画
	var logical_w: int = maxi(32, int(ceil(card_size.x + VIEWPORT_PAD * 2.0)))
	var logical_h: int = maxi(32, int(ceil(card_size.y + VIEWPORT_PAD * 2.0)))
	_sub_viewport.size_2d_override = Vector2i(logical_w, logical_h)
	_sub_viewport.size_2d_override_stretch = true
	_sub_viewport.size = Vector2i(int(round(logical_w * SUPERSAMPLE)), int(round(logical_h * SUPERSAMPLE)))

	# 使用真实卡牌预制体构建 100% 高保真视图快照（保留双色牌库芯片、双色数字卡、诅咒徽章等全部自绘逻辑）
	var snapshot := _build_faithful_card_snapshot(card, card_size)
	if snapshot == null:
		_clear_hover_immediate()
		return
	_active_snapshot = snapshot
	snapshot.visible = true
	snapshot.modulate = Color.WHITE
	snapshot.scale = Vector2.ONE
	snapshot.custom_minimum_size = card_size
	snapshot.size = card_size
	snapshot.pivot_offset = card_size * 0.5
	snapshot.position = Vector2(VIEWPORT_PAD, VIEWPORT_PAD)
	# 保留双色卡 180° 旋转后的视觉朝向
	snapshot.rotation = card.rotation
	if snapshot.has_method("apply_hover_3d_depth_material"):
		snapshot.apply_hover_3d_depth_material(true, Vector2.ZERO)

	# 活跃悬停期间持续刷新，确保容器排版与自绘信号完整渲染，退出悬停时立即关闭
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# 原卡隐形占位（保留在原位继续接收点击，零重影零布局抖动）
	_hovered_source.modulate.a = 0.0
	_overlay_root.visible = true

## 按源卡真实类型实例化高保真视图（替代 duplicate(0) 避免丢失双色绘制与动态节点）
func _build_faithful_card_snapshot(card: Control, card_size: Vector2) -> Control:
	if card is EternalCardView:
		var src := card as EternalCardView
		var ev := PREFAB_ETERNAL_CARD.instantiate() as EternalCardView
		ev.is_interactive = false
		ev.eternal_id = src.eternal_id
		ev.eternal_name = src.eternal_name
		ev.curse_name = src.curse_name
		ev.curse_desc = src.curse_desc
		ev.remaining_deck_count = src.remaining_deck_count
		ev.max_deck_count = src.max_deck_count
		ev.current_status = src.current_status
		ev.display_context = src.display_context
		ev.is_revival_candidate = src.is_revival_candidate
		ev.is_face_down = src.is_face_down
		ev.art_overrides = src.art_overrides.duplicate(true)
		ev.custom_minimum_size = card_size
		ev.size = card_size
		_vp_scale_holder.add_child(ev)
		ev._update_view()
		_disable_input_recursive(ev)
		return ev

	if card is NumberCardView:
		var src := card as NumberCardView
		var nv := PREFAB_NUMBER_CARD.instantiate() as NumberCardView
		nv.is_interactive = false
		nv.suppress_aura_glow = true
		nv.card_instance_id = src.card_instance_id
		nv.number_value = src.number_value
		nv.primary_color = src.primary_color
		nv.secondary_color = src.secondary_color
		nv.is_rare_wild = src.is_rare_wild
		nv.is_camp_reward = src.is_camp_reward
		nv.is_rotated = src.is_rotated
		nv.is_face_down = src.is_face_down
		nv.art_overrides = src.art_overrides.duplicate(true)
		nv.custom_minimum_size = card_size
		nv.size = card_size
		_vp_scale_holder.add_child(nv)
		nv._update_view()
		_disable_input_recursive(nv)
		return nv

	if card is AbilityCardView:
		var src := card as AbilityCardView
		var av := PREFAB_ABILITY_CARD.instantiate() as AbilityCardView
		av.is_interactive = false
		av.suppress_aura_glow = true
		av.card_instance_id = src.card_instance_id
		av.ability_title = src.ability_title
		av.ability_desc = src.ability_desc
		av.ability_symbol = src.ability_symbol
		av._ability_id = src._ability_id
		av.is_face_down = src.is_face_down
		av.art_overrides = src.art_overrides.duplicate(true)
		av.custom_minimum_size = card_size
		av.size = card_size
		_vp_scale_holder.add_child(av)
		av._update_view()
		_disable_input_recursive(av)
		return av

	if card is TerrainCardSlot:
		var src := card as TerrainCardSlot
		var tv := TerrainCardSlot.new()
		tv.custom_minimum_size = card_size
		tv.size = card_size
		_vp_scale_holder.add_child(tv)
		tv.setup(src.row_index, src.terrain_id, src.remaining_deck_count, src.is_sealed, src.has_dynamic_deck)
		_disable_input_recursive(tv)
		return tv

	# 未知控件兜底
	var fallback := card.duplicate(0) as Control
	if fallback == null:
		return null
	_strip_scripts_and_input_recursive(fallback)
	_vp_scale_holder.add_child(fallback)
	return fallback

func _disable_input_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_disable_input_recursive(child)

func _strip_scripts_and_input_recursive(node: Node) -> void:
	if node.get_script() != null:
		node.set_script(null)
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_strip_scripts_and_input_recursive(child)

## 获取当前激活的放大卡牌屏幕包围盒（含原卡并集与微小边缘防抖余量，作为悬停保活范围）
func get_active_enlarged_rect() -> Rect2:
	if not _is_active or _hovered_source == null or not is_instance_valid(_hovered_source):
		return Rect2()
	if not _hovered_source.is_visible_in_tree():
		return Rect2()
	var base_rect := _hovered_source.get_global_rect()
	if base_rect.size.x <= 1.0 or base_rect.size.y <= 1.0:
		return Rect2()
	var s: float = maxf(_cur_scale, 1.0)
	var enlarged_size: Vector2 = base_rect.size * s + Vector2(8.0, 8.0)
	var c: Vector2 = _cur_center if _cur_center != Vector2.ZERO else base_rect.get_center()
	var enlarged_rect := Rect2(c - enlarged_size * 0.5, enlarged_size)
	return enlarged_rect.merge(base_rect)

## 按四大目标区域拾取鼠标悬停的卡牌（不含手牌区，保留手牌原有交互）
func _pick_hoverable_card(mouse_pos: Vector2) -> Control:
	if _board_view == null or not is_instance_valid(_board_view):
		return null

	# 0. 若当前已有放大的悬停卡牌，优先按「放大后的实际卡面范围」保活，避免检视边缘时提前退出
	if _is_active and _hovered_source != null and is_instance_valid(_hovered_source) and _hovered_source.is_visible_in_tree():
		var active_rect := get_active_enlarged_rect()
		if active_rect.size.x > 1.0 and active_rect.has_point(mouse_pos):
			return _hovered_source

	# 自定义宿主拾取器（如 ArtTestSandbox 美术模拟沙盒）
	if _custom_card_picker.is_valid():
		var picked: Variant = _custom_card_picker.call(mouse_pos)
		return picked as Control if picked is Control else null

	# 1. 复苏区神座中已入驻的永恒者
	var revival_area = _board_view.get("revival_area")
	if revival_area != null and is_instance_valid(revival_area) and revival_area.has_method("get_shrine_eternal_card"):
		for slot_i in range(9):
			var et_card: Control = revival_area.get_shrine_eternal_card(slot_i)
			if _hit_test_card(et_card, mouse_pos):
				return et_card

	# 2. 场地行侧等待复苏的永恒者卡牌
	var row_eternals = _board_view.get("row_eternal_nodes")
	if row_eternals is Array:
		for row_arr in row_eternals:
			if row_arr is Array:
				for et_node in row_arr:
					if et_node is Control and _hit_test_card(et_node as Control, mouse_pos):
						return et_node as Control

	# 3. 场地卡（地形卡：山脉 / 洞穴 / 营地等）
	var terrain_tags = _board_view.get("row_terrain_tags")
	if terrain_tags is Array:
		for t_node in terrain_tags:
			if t_node is Control and _hit_test_card(t_node as Control, mouse_pos):
				return t_node as Control

	# 4. 场地卡槽内已放置的卡牌
	var field_slots = _board_view.get("field_slot_nodes")
	if field_slots is Array:
		for row_arr in field_slots:
			if row_arr is Array:
				for slot in row_arr:
					var card_in_slot := _extract_card_from_slot(slot)
					if _hit_test_card(card_in_slot, mouse_pos):
						return card_in_slot

	# 5. 生命之河卡槽内的卡牌
	var river_slots = _board_view.get("river_slot_nodes")
	if river_slots is Array:
		for slot in river_slots:
			var card_in_slot := _extract_card_from_slot(slot)
			if _hit_test_card(card_in_slot, mouse_pos):
				return card_in_slot

	return null

func _extract_card_from_slot(slot: Variant) -> Control:
	if slot == null or not (slot is Node) or not is_instance_valid(slot):
		return null
	var slot_node := slot as Node
	if "current_card_view" in slot_node:
		var cv: Variant = slot_node.get("current_card_view")
		if cv is Control and is_instance_valid(cv):
			return cv as Control
	for child in slot_node.get_children():
		if child is NumberCardView or child is AbilityCardView or child is EternalCardView:
			return child as Control
	return null

func _hit_test_card(ctrl: Control, mouse_pos: Vector2) -> bool:
	if ctrl == null or not is_instance_valid(ctrl) or not ctrl.is_visible_in_tree():
		return false
	var rect := ctrl.get_global_rect()
	return rect.size.x > 1.0 and rect.size.y > 1.0 and rect.has_point(mouse_pos)

func _is_modal_blocking() -> bool:
	if _custom_card_picker.is_valid():
		return false
	for layer_id in [UILayers.LAYER_MODAL, UILayers.LAYER_HANDOVER]:
		var layer := UILayers.resolve_layer(_board_view, layer_id)
		if layer != null:
			for child in layer.get_children():
				if child is CanvasItem and (child as CanvasItem).visible:
					return true
	return false

func _is_dragging_or_busy() -> bool:
	var sched = _board_view.get("anim_scheduler")
	if sched != null and is_instance_valid(sched) and sched.has_method("is_busy") and bool(sched.is_busy()):
		return true
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

func _get_viewport_size() -> Vector2:
	if _board_view != null and is_instance_valid(_board_view) and _board_view.is_inside_tree():
		var vp := _board_view.get_viewport()
		if vp != null:
			return vp.get_visible_rect().size
	return Vector2(1920.0, 1080.0)
