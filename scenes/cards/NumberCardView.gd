# 基础数字卡牌视图组件 (纯原生 UI / 纯代码自绘，符合桌游实体印刷质感与多汁交互手感)
class_name NumberCardView
extends Control

signal card_clicked(card_view: NumberCardView)
signal card_rotated(card_view: NumberCardView)

@export var card_instance_id: int = 0
@export var number_value: int = 1
@export var primary_color: CardDefinition.CardColor = CardDefinition.CardColor.RED
@export var secondary_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE
@export var is_rare_wild: bool = false
@export var is_camp_reward: bool = false

var is_selected: bool = false
var is_interactive: bool = true
var enable_hover_lift: bool = true
var base_pos_y: float = 0.0
var hover_tween: Tween
var _tween_group: TweenGroup = TweenGroup.new()
var is_rotating: bool = false
var is_rotated: bool = false
var suppress_aura_glow: bool = false
var is_stacked_bottom: bool = false
var _art_base_rect: TextureRect = null
var _art_frame_rect: TextureRect = null
var _art_totem_rect: TextureRect = null
var _art_dual_totem_ctrl: Control = null
var _dual_totem_bl_tex: Texture2D = null
var _dual_totem_tr_tex: Texture2D = null
var _art_select_rect: Control = null
var _art_select_tex: Texture2D = null
var _shadow_panel: Panel = null
var _art_tl_num_lbl: Label = null
var _art_br_num_lbl: Label = null
var _art_tr_suit_rect: TextureRect = null
var _art_bl_suit_rect: TextureRect = null
var _art_tr_suit_lbl: Label = null
var _art_bl_suit_lbl: Label = null
var _art_back_rect: TextureRect = null
var is_face_down: bool = false
var _is_dragging: bool = false
var art_overrides: Dictionary = {}

@onready var bg_panel: Panel = $BgPanel
@onready var corner_num_label: Label = $Margin/Content/TopBar/CornerNumLabel
@onready var corner_suit_label: Label = $Margin/Content/TopBar/CornerSuitLabel
@onready var center_num_label: Label = $Margin/Content/CenterBox/CenterNumLabel
@onready var bottom_suit_label: Label = $Margin/Content/BottomBar/BottomSuitLabel
@onready var bottom_num_label: Label = $Margin/Content/BottomBar/BottomNumLabel

func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = ThemeStyles.CARD_SIZE_NORMAL
	if size == Vector2.ZERO:
		size = custom_minimum_size
	pivot_offset = size * 0.5
	if is_interactive:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		mouse_default_cursor_shape = Control.CURSOR_ARROW
	
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	gui_input.connect(_on_gui_input)
	
	_update_view()

func _exit_tree() -> void:
	_tween_group.kill_all()
	hover_tween = null

func setup_from_instance(card: CardInstance) -> void:
	if card == null or card.definition == null:
		return
	card_instance_id = card.instance_id
	is_rare_wild = card.is_rare_wild()
	is_camp_reward = card.is_camp_reward()
	number_value = card.get_effective_number()
	is_rotated = card.is_rotated
	if card.definition.secondary_color != CardDefinition.CardColor.NONE:
		primary_color = card.get_left_color()
		secondary_color = card.get_right_color()
	else:
		primary_color = card.definition.primary_color
		secondary_color = CardDefinition.CardColor.NONE
	var def_art: Dictionary = card.definition.to_art_overrides_dict()
	for k in def_art:
		if not art_overrides.has(k):
			art_overrides[k] = def_art[k]
	_update_view()

func setup(p_id: int, p_num: int, p_color: CardDefinition.CardColor, p_sec_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE, p_is_rare_wild: bool = false) -> void:
	card_instance_id = p_id
	is_rare_wild = p_is_rare_wild
	number_value = p_num
	primary_color = p_color
	secondary_color = p_sec_color
	_update_view()

func set_selected(selected: bool) -> void:
	if is_selected == selected:
		return
	is_selected = selected
	_update_style()
	_update_selected_offset()
	queue_redraw()

func _update_selected_offset() -> void:
	var target_y := base_pos_y - (28.0 if is_selected else 0.0)
	var target_scale := Vector2(1.06, 1.06) if is_selected else Vector2.ONE
	z_index = 20 if is_selected else 0
	var p1 := Vector2(0.22, 1.32) if is_selected else Vector2(0.25, 1.12)
	var p2 := Vector2(0.36, 1.0) if is_selected else Vector2(0.45, 1.0)
	hover_tween = CardAnimator.animate_card_lift(self, target_y, target_scale, _tween_group, 0.24 if is_selected else 0.20, p1, p2)

# --- OPT-004: 原生拖拽支持 (Drag & Drop) ---

func _get_drag_data(_at_position: Vector2) -> Variant:
	if not is_interactive or is_rotating:
		return null
		
	# 严防槽位或展台卡牌拖拽：回溯父级，若属于奖励展台或河流槽位，绝对禁止拖拽
	var p: Node = get_parent()
	while p != null:
		if p.get("is_special_reward_slot") == true:
			return null
		if p.name == "RiverSlot" or p.name.begins_with("RiverSlot"):
			return null
		p = p.get_parent()
		
	# 点击激活状态机进入出牌/选中态（若尚未选中才激活，严防重复发射导致反选取消，BUG-006）
	if not is_selected:
		card_clicked.emit(self)
	
	# 创建与真实卡牌一致的美术预览虚影
	var preview := _create_visual_proxy()
	# BUG-011: 使用透明无尺寸根容器包裹 preview，消除 Godot 4 引擎每帧将根节点位置覆盖归零的问题
	var drag_root := Control.new()
	drag_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_root.add_child(preview)
	preview.position = -size * 0.5
	set_drag_preview(drag_root)
	_is_dragging = true
	modulate.a = 0.0
	
	return {
		"type": "card",
		"card_id": card_instance_id,
		"view": self
	}

func _create_visual_proxy() -> Control:
	var preview := CardViewFactory.PREFAB_NUMBER_CARD.instantiate() as NumberCardView
	preview.custom_minimum_size = size
	preview.size = size
	preview.is_interactive = false
	preview.is_selected = false
	preview.suppress_aura_glow = true
	preview.is_camp_reward = is_camp_reward
	preview.is_rotated = is_rotated
	preview.art_overrides = art_overrides.duplicate(true)
	preview.setup(card_instance_id, number_value, primary_color, secondary_color, is_rare_wild)
	CardViewFactory.set_mouse_passthrough_recursive(preview, true)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.modulate.a = 0.88
	return preview

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _is_dragging:
		_is_dragging = false
		if not is_inside_tree():
			return
		var vp := get_viewport()
		if vp != null and vp.gui_is_drag_successful():
			modulate.a = 1.0
			return
		var tree := get_tree()
		var host: Node = tree.current_scene if (tree != null and tree.current_scene != null) else get_parent()
		if host == null or not host.is_inside_tree() or _tween_group.is_reduce_motion():
			modulate.a = 1.0
			return
		var proxy := _create_visual_proxy()
		proxy.modulate.a = 0.95
		UILayers.mount_to_layer(host, proxy, UILayers.LAYER_FX)
		_tween_group.track_fx_node(proxy)
		proxy.global_position = get_global_mouse_position() - size * 0.5
		var tw := _tween_group.create_tween(proxy, &"drag_return")
		if tw == null:
			var p_n := proxy.get_parent()
			if p_n != null: p_n.remove_child(proxy)
			proxy.queue_free()
			modulate.a = 1.0
			return
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(proxy, "global_position", global_position, 0.18)
		tw.tween_callback(func():
			if proxy != null and is_instance_valid(proxy):
				var p_n := proxy.get_parent()
				if p_n != null: p_n.remove_child(proxy)
				proxy.queue_free()
			if is_instance_valid(self):
				modulate.a = 1.0
		)

# --- 双色卡牌 180° 旋转物理反馈 (Dual Color Spin) ---

func rotate_colors(animated: bool = true) -> void:
	if is_rotating:
		return
		
	if is_rare_wild or secondary_color == CardDefinition.CardColor.NONE:
		# 单色牌与万能神鹿 R 牌产生弹性左右阻尼摆动 (Wobble)
		if animated and is_inside_tree():
			CardAnimator.wobble_card(self, get_tree())
		return
		
	if animated and is_inside_tree():
		is_rotating = true
		CardAnimator.animate_card_rotate_180(self, get_tree(), func():
			if not is_instance_valid(self):
				return
			is_rotated = not is_rotated
			var temp := primary_color
			primary_color = secondary_color
			secondary_color = temp
			_update_view()
			is_rotating = false
			card_rotated.emit(self)
		, _tween_group)
	else:
		is_rotated = not is_rotated
		var temp := primary_color
		primary_color = secondary_color
		secondary_color = temp
		_update_view()
		card_rotated.emit(self)

## 设置卡牌美术要素覆盖（供美术测试沙盒与皮肤系统热替换使用）
func set_art_override(key: StringName, value: Variant) -> void:
	if value == null or (value is String and value == ""):
		art_overrides.erase(key)
	else:
		art_overrides[key] = value
	_update_view()

## 批量合并美术覆盖配置
func apply_art_overrides(overrides: Dictionary) -> void:
	for k in overrides:
		var v: Variant = overrides[k]
		if v == null or (v is String and v == ""):
			art_overrides.erase(StringName(k))
		else:
			art_overrides[StringName(k)] = v
	_update_view()

## 清除所有美术覆盖，恢复默认 ArtCatalog 表现
func clear_art_overrides() -> void:
	art_overrides.clear()
	_update_view()

## 设置正/背面状态（支持卡背翻转动画）
func set_face_down(face_down: bool, animated: bool = false) -> void:
	if is_face_down == face_down:
		_update_art_layers()
		return
	if animated and is_inside_tree():
		CardAnimator.animate_card_spin_180(self, get_tree(), func():
			is_face_down = face_down
			_update_art_layers()
		, Callable(), _tween_group)
	else:
		is_face_down = face_down
		_update_art_layers()

func _update_view() -> void:
	if not is_inside_tree() or bg_panel == null:
		return

	if is_camp_reward:
		var camp_col := ThemeStyles.COLOR_CAMP_CARD_TEXT
		var gold_col := ThemeStyles.COLOR_GOLD_ACCENT
		var camp_title := tr(LocalizationKeys.UI_CARD_CAMP_REWARD_TITLE)
		corner_num_label.text = "⛺"
		corner_num_label.add_theme_color_override("font_color", gold_col)
		corner_suit_label.text = camp_title
		corner_suit_label.add_theme_color_override("font_color", camp_col)
		center_num_label.text = "⛺"
		center_num_label.add_theme_color_override("font_color", camp_col)
		bottom_suit_label.text = camp_title
		bottom_suit_label.add_theme_color_override("font_color", camp_col)
		bottom_num_label.text = "⛺"
		bottom_num_label.add_theme_color_override("font_color", gold_col)
		tooltip_text = tr(LocalizationKeys.UI_CARD_CAMP_REWARD_TOOLTIP)
		_update_style()
		queue_redraw()
		return
		
	if is_rare_wild:
		var white_col: Color = ThemeStyles.COLOR_RARE_DIAMOND_WHITE
		var cyan_col: Color = ThemeStyles.COLOR_RARE_AURA_CYAN
		var rare_text: String = tr(LocalizationKeys.UI_CARD_RARE_LABEL)
		var deer_sym: String = "✦"
		
		corner_num_label.text = rare_text
		corner_num_label.add_theme_color_override("font_color", white_col)
		
		corner_suit_label.text = deer_sym
		corner_suit_label.add_theme_color_override("font_color", cyan_col)
		
		center_num_label.text = rare_text
		center_num_label.add_theme_color_override("font_color", white_col)
		
		bottom_suit_label.text = deer_sym
		bottom_suit_label.add_theme_color_override("font_color", cyan_col)
		bottom_num_label.text = rare_text
		bottom_num_label.add_theme_color_override("font_color", white_col)
		
		tooltip_text = tr(LocalizationKeys.UI_CARD_RARE_TOOLTIP)
		_update_style()
		queue_redraw()
		return
		
	var main_col: Color = ThemeStyles.get_suit_color(primary_color)
	var suit_sym: String = String(art_overrides.get(&"custom_icon_text", ThemeStyles.get_suit_symbol(primary_color)))
	var num_str: String = String(art_overrides.get(&"custom_title_text", str(number_value)))
	for lbl in [corner_num_label, center_num_label, bottom_num_label]:
		if lbl != null:
			lbl.add_theme_font_override("font", ThemeStyles.get_serif_font_display())
	if art_overrides.has(&"custom_title_text") and String(art_overrides[&"custom_title_text"]) == "":
		num_str = str(number_value)
	
	corner_num_label.text = num_str
	corner_num_label.add_theme_color_override("font_color", main_col)
	
	corner_suit_label.text = suit_sym
	corner_suit_label.add_theme_color_override("font_color", main_col)
	
	center_num_label.text = num_str
	center_num_label.add_theme_color_override("font_color", main_col)
	
	# 右下角副角标 (倒置显示或双色提示)
	if secondary_color != CardDefinition.CardColor.NONE:
		var sec_col: Color = ThemeStyles.get_suit_color(secondary_color)
		var sec_sym: String = ThemeStyles.get_suit_symbol(secondary_color)
		bottom_suit_label.text = sec_sym
		bottom_suit_label.add_theme_color_override("font_color", sec_col)
		bottom_num_label.text = num_str
		bottom_num_label.add_theme_color_override("font_color", sec_col)
		tooltip_text = tr(LocalizationKeys.UI_CARD_DUAL_TOOLTIP_FMT) % [ThemeStyles.get_suit_name_cn(primary_color), ThemeStyles.get_suit_name_cn(secondary_color)]
	else:
		bottom_suit_label.text = suit_sym
		bottom_suit_label.add_theme_color_override("font_color", main_col)
		bottom_num_label.text = num_str
		bottom_num_label.add_theme_color_override("font_color", main_col)
		tooltip_text = tr(LocalizationKeys.UI_CARD_NUMBER_TOOLTIP_FMT) % [ThemeStyles.get_suit_name_cn(primary_color), number_value]
		
	if bottom_num_label != null:
		bottom_num_label.pivot_offset = bottom_num_label.size * 0.5
		bottom_num_label.rotation_degrees = 180.0
	_update_style()
	queue_redraw()

func set_suppress_aura_glow(suppress: bool, p_is_bottom: bool = false) -> void:
	suppress_aura_glow = suppress
	is_stacked_bottom = p_is_bottom
	_update_style()
	queue_redraw()

func should_draw_rare_inner_frame() -> bool:
	return is_rare_wild and not suppress_aura_glow

func _update_style() -> void:
	if bg_panel == null:
		return
	var sb: StyleBoxFlat
	if is_rare_wild:
		var border_color := ThemeStyles.COLOR_RARE_AURA_CYAN
		var border_width := 2
		if is_selected:
			border_color = ThemeStyles.COLOR_RARE_BORDER_SELECTED
			border_width = 3
		elif suppress_aura_glow and is_stacked_bottom:
			# 展台底层态：降为 1px 低调暗晶青卡边剪影，彻底去除叠加刺眼亮框
			border_color = ThemeStyles.COLOR_RARE_BORDER_MUTED
			border_width = 1
		sb = ThemeStyles.create_rare_card_base_style(border_color, ThemeStyles.RADIUS_MD)
		sb.set_border_width_all(border_width)
		if is_selected:
			sb.shadow_color = ThemeStyles.COLOR_RARE_SHADOW_SELECTED
			sb.shadow_size = 10
		elif suppress_aura_glow and is_stacked_bottom:
			# 展台底层态：shadow_size 归 0，无外发光扩散
			sb.shadow_size = 0
			sb.shadow_color = ThemeStyles.COLOR_TRANSPARENT
			sb.set_expand_margin_all(0)
		elif suppress_aura_glow:
			# 展台顶层态：保留单层 2px 冰青轮廓 + 2px 紧致暗色微投影
			sb.shadow_color = ThemeStyles.COLOR_SHADOW_CARD_STRONG
			sb.shadow_size = 2
			sb.shadow_offset = Vector2(0, 2)
			sb.set_expand_margin_all(0)
		else:
			sb.shadow_color = ThemeStyles.COLOR_RARE_SHADOW
			sb.shadow_size = 7
		bg_panel.add_theme_stylebox_override("panel", sb)
		_update_art_layers()
		return

	var border_color: Color = ThemeStyles.COLOR_CARD_BORDER_SUBTLE
	var border_width: int = 1
	if is_selected:
		# PRD Task #80: 破空亮天蓝 (Sky Cyan)
		border_color = ThemeStyles.COLOR_ACTIVE_CARD_CYAN
		border_width = 3
		
	sb = ThemeStyles.create_card_base_style(ThemeStyles.COLOR_IVORY_PAPER, border_color, 5)
	sb.set_border_width_all(border_width)
	if is_selected:
		sb.shadow_color = ThemeStyles.COLOR_SELECTED_CARD_SHADOW # #38BDF8 天蓝外轮廓
		sb.shadow_size = 12
	bg_panel.add_theme_stylebox_override("panel", sb)
	_update_art_layers()

func _ensure_art_layers() -> void:
	if bg_panel == null:
		return
	if _shadow_panel == null:
		clip_contents = false
		_shadow_panel = Panel.new()
		_shadow_panel.name = "ArtCardShadowLayer"
		_shadow_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_shadow_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var sh_sb := StyleBoxFlat.new()
		sh_sb.bg_color = Color(0, 0, 0, 0)
		sh_sb.set_corner_radius_all(5)
		sh_sb.shadow_color = Color(0, 0, 0, 0.40)
		sh_sb.shadow_size = 7
		sh_sb.shadow_offset = Vector2(0, 5)
		_shadow_panel.add_theme_stylebox_override("panel", sh_sb)
		add_child(_shadow_panel)
		move_child(_shadow_panel, 0)
	bg_panel.clip_contents = true
	bg_panel.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	if _art_base_rect == null:
		_art_base_rect = TextureRect.new()
		_art_base_rect.name = "ArtBaseLayer"
		_art_base_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_base_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_base_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_base_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_art_base_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg_panel.add_child(_art_base_rect)
	if _art_frame_rect == null:
		_art_frame_rect = TextureRect.new()
		_art_frame_rect.name = "ArtFrameLayer"
		_art_frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_frame_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_frame_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_frame_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_art_frame_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_art_frame_rect.offset_left = 2.0
		_art_frame_rect.offset_top = 2.0
		_art_frame_rect.offset_right = -2.0
		_art_frame_rect.offset_bottom = -2.0
		bg_panel.add_child(_art_frame_rect)
	if _art_dual_totem_ctrl == null:
		_art_dual_totem_ctrl = Control.new()
		_art_dual_totem_ctrl.name = "ArtDualTotemLayer"
		_art_dual_totem_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_dual_totem_ctrl.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_dual_totem_ctrl.custom_minimum_size = Vector2(74, 74)
		_art_dual_totem_ctrl.size = Vector2(74, 74)
		_art_dual_totem_ctrl.visible = false
		_art_dual_totem_ctrl.draw.connect(_on_dual_totem_draw)
		bg_panel.add_child(_art_dual_totem_ctrl)
		# 置于卡框之下，让双色框自带的中间斜线压在两半图腾接缝正上方
		bg_panel.move_child(_art_dual_totem_ctrl, _art_frame_rect.get_index())
	if _art_totem_rect == null:
		_art_totem_rect = TextureRect.new()
		_art_totem_rect.name = "ArtTotemLayer"
		_art_totem_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_totem_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_totem_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_totem_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_art_totem_rect.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_art_totem_rect.custom_minimum_size = Vector2(74, 74)
		_art_totem_rect.size = Vector2(74, 74)
		_art_totem_rect.position = -Vector2(37, 37)
		bg_panel.add_child(_art_totem_rect)
	if _art_tl_num_lbl == null:
		_art_tl_num_lbl = _create_corner_num_label("ArtTLNumLabel", 0.145, 0.107)
		_art_frame_rect.add_child(_art_tl_num_lbl)
	if _art_br_num_lbl == null:
		_art_br_num_lbl = _create_corner_num_label("ArtBRNumLabel", 0.855, 0.893)
		_art_frame_rect.add_child(_art_br_num_lbl)
	if _art_tr_suit_rect == null:
		_art_tr_suit_rect = _create_corner_suit_rect("ArtTRSuitIcon", 0.855, 0.107)
		_art_frame_rect.add_child(_art_tr_suit_rect)
	if _art_bl_suit_rect == null:
		_art_bl_suit_rect = _create_corner_suit_rect("ArtBLSuitIcon", 0.145, 0.893)
		_art_frame_rect.add_child(_art_bl_suit_rect)
	if _art_tr_suit_lbl == null:
		_art_tr_suit_lbl = _create_corner_suit_label("ArtTRSuitLabel", 0.855, 0.107)
		_art_frame_rect.add_child(_art_tr_suit_lbl)
	if _art_bl_suit_lbl == null:
		_art_bl_suit_lbl = _create_corner_suit_label("ArtBLSuitLabel", 0.145, 0.893)
		_art_frame_rect.add_child(_art_bl_suit_lbl)
	if _art_select_rect == null:
		_art_select_rect = Control.new()
		_art_select_rect.name = "ArtSelectVfxLayer"
		_art_select_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_select_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_select_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# 外扩 16px 挂载于根节点（非裁切的 bg_panel 内），确保 I-10 金框完整包在卡牌最外侧且四角星芒不被裁切
		_art_select_rect.offset_left = -16.0
		_art_select_rect.offset_top = -16.0
		_art_select_rect.offset_right = 16.0
		_art_select_rect.offset_bottom = 16.0
		_art_select_rect.visible = false
		_art_select_rect.draw.connect(_on_art_select_draw)
		add_child(_art_select_rect)
	if _art_back_rect == null:
		_art_back_rect = TextureRect.new()
		_art_back_rect.name = "ArtBackLayer"
		_art_back_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_back_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_back_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_art_back_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_art_back_rect.visible = false
		add_child(_art_back_rect)

func _update_art_layers() -> void:
	_ensure_art_layers()
	if _art_frame_rect == null or _art_totem_rect == null:
		return

	var margin_node := get_node_or_null("Margin") as Control
	if _art_back_rect != null:
		if is_face_down:
			var back_tex: Texture2D = art_overrides.get(&"back_tex", null) as Texture2D
			if back_tex == null:
				back_tex = ArtCatalog.get_card_back_texture()
			_art_back_rect.texture = back_tex
			_art_back_rect.visible = back_tex != null
			if _art_select_rect != null:
				_art_select_rect.visible = false
			if margin_node != null:
				margin_node.visible = false
			return
		else:
			_art_back_rect.visible = false
			if margin_node != null:
				margin_node.visible = true

	var has_base_override := art_overrides.has(&"base_tex")
	var has_frame_override := art_overrides.has(&"frame_tex")
	var has_icon_override := art_overrides.has(&"icon_tex")

	if is_camp_reward:
		var camp_base: Texture2D = art_overrides.get(&"base_tex", null) as Texture2D if has_base_override else ArtCatalog.get_card_base_texture()
		if _art_base_rect != null:
			_art_base_rect.texture = camp_base
			_art_base_rect.visible = camp_base != null
			_art_base_rect.modulate = art_overrides.get(&"base_modulate", Color(1, 1, 1, 0.92))
		var camp_frame: Texture2D = art_overrides.get(&"frame_tex", null) as Texture2D if has_frame_override else ArtCatalog.get_card_frame_texture(CardDefinition.CardColor.GREEN, CardDefinition.CardColor.NONE, false)
		_art_frame_rect.texture = camp_frame
		_art_frame_rect.visible = camp_frame != null
		_art_frame_rect.modulate = art_overrides.get(&"frame_modulate", Color(1, 1, 1, 0.95))
		var camp_illust: Texture2D = art_overrides.get(&"icon_tex", null) as Texture2D if has_icon_override else ArtCatalog.get_terrain_illustration_texture(&"camp")
		_art_totem_rect.texture = camp_illust
		_art_totem_rect.visible = camp_illust != null
		_art_totem_rect.modulate = art_overrides.get(&"icon_modulate", Color(1, 1, 1, 0.92))
		_art_totem_rect.position = (bg_panel.size - _art_totem_rect.size) * 0.5
		return

	if is_rare_wild:
		if _art_base_rect != null:
			var rare_base: Texture2D = art_overrides.get(&"base_tex", null) as Texture2D
			_art_base_rect.texture = rare_base
			_art_base_rect.visible = rare_base != null
			_art_base_rect.modulate = art_overrides.get(&"base_modulate", Color(1, 1, 1, 0.9))
		var rare_frame: Texture2D = art_overrides.get(&"frame_tex", null) as Texture2D
		_art_frame_rect.texture = rare_frame
		_art_frame_rect.visible = rare_frame != null
		_art_frame_rect.modulate = art_overrides.get(&"frame_modulate", Color(1, 1, 1, 0.95))
		var rare_icon: Texture2D = art_overrides.get(&"icon_tex", null) as Texture2D
		_art_totem_rect.texture = rare_icon
		_art_totem_rect.visible = rare_icon != null
		_art_totem_rect.modulate = art_overrides.get(&"icon_modulate", Color(1, 1, 1, 0.85))
		_art_totem_rect.position = (bg_panel.size - _art_totem_rect.size) * 0.5
		return

	var base_tex: Texture2D = art_overrides.get(&"base_tex", null) as Texture2D if has_base_override else ArtCatalog.get_card_base_texture()
	if _art_base_rect != null:
		_art_base_rect.texture = base_tex
		_art_base_rect.visible = base_tex != null
		_art_base_rect.modulate = art_overrides.get(&"base_modulate", Color(1, 1, 1, 0.92))

	var frame_tex: Texture2D = art_overrides.get(&"frame_tex", null) as Texture2D if has_frame_override else ArtCatalog.get_card_frame_texture(primary_color, secondary_color, is_rare_wild)
	var has_card_frame := frame_tex != null
	_art_frame_rect.texture = frame_tex
	_art_frame_rect.visible = has_card_frame
	_art_frame_rect.modulate = art_overrides.get(&"frame_modulate", Color.WHITE)

	var is_dual := secondary_color != CardDefinition.CardColor.NONE
	var frame_rot := _get_dual_frame_rotation_degrees(has_card_frame)
	_art_frame_rect.pivot_offset = _art_frame_rect.size * 0.5
	_art_frame_rect.rotation_degrees = frame_rot
	if _art_tl_num_lbl != null:
		_art_tl_num_lbl.pivot_offset = _art_tl_num_lbl.size * 0.5
		_art_tl_num_lbl.rotation_degrees = 0.0
	if _art_br_num_lbl != null:
		_art_br_num_lbl.pivot_offset = _art_br_num_lbl.size * 0.5
		_art_br_num_lbl.rotation_degrees = 180.0
	for suit_child in [_art_tr_suit_lbl, _art_bl_suit_lbl, _art_tr_suit_rect, _art_bl_suit_rect]:
		if suit_child != null:
			suit_child.pivot_offset = suit_child.size * 0.5
			suit_child.rotation_degrees = frame_rot
	var totem_tex: Texture2D = art_overrides.get(&"icon_tex", null) as Texture2D if has_icon_override else (ArtCatalog.get_card_totem_texture(primary_color) if not is_dual else null)
	_art_totem_rect.texture = totem_tex
	_art_totem_rect.visible = totem_tex != null
	_art_totem_rect.modulate = art_overrides.get(&"icon_modulate", Color(1, 1, 1, 0.50 if not has_icon_override else 0.88))
	_art_totem_rect.position = (bg_panel.size - _art_totem_rect.size) * 0.5

	if _art_dual_totem_ctrl != null:
		if is_dual and not has_icon_override:
			var bl_col := primary_color
			var tr_col := secondary_color
			if (primary_color == CardDefinition.CardColor.RED and secondary_color == CardDefinition.CardColor.GREEN) or (primary_color == CardDefinition.CardColor.GREEN and secondary_color == CardDefinition.CardColor.RED):
				bl_col = CardDefinition.CardColor.RED
				tr_col = CardDefinition.CardColor.GREEN
			elif (primary_color == CardDefinition.CardColor.BLUE and secondary_color == CardDefinition.CardColor.YELLOW) or (primary_color == CardDefinition.CardColor.YELLOW and secondary_color == CardDefinition.CardColor.BLUE):
				bl_col = CardDefinition.CardColor.BLUE
				tr_col = CardDefinition.CardColor.YELLOW
			_dual_totem_bl_tex = ArtCatalog.get_card_totem_texture(bl_col)
			_dual_totem_tr_tex = ArtCatalog.get_card_totem_texture(tr_col)
			_art_dual_totem_ctrl.visible = (_dual_totem_bl_tex != null or _dual_totem_tr_tex != null)
			_art_dual_totem_ctrl.position = (bg_panel.size - _art_dual_totem_ctrl.size) * 0.5
			_art_dual_totem_ctrl.pivot_offset = _art_dual_totem_ctrl.size * 0.5
			_art_dual_totem_ctrl.rotation_degrees = frame_rot
			_art_dual_totem_ctrl.queue_redraw()
		else:
			_art_dual_totem_ctrl.visible = false

	# 四角对角分工（只要存在实体卡框，全部统一接管四角圆环，彻底告别旧版偏移角标与空圆环）
	var top_bar := get_node_or_null("Margin/Content/TopBar") as Control
	var bottom_bar := get_node_or_null("Margin/Content/BottomBar") as Control
	var use_corner_rings := has_card_frame
	if top_bar != null:
		top_bar.modulate.a = 0.0 if use_corner_rings else 1.0
	if bottom_bar != null:
		bottom_bar.modulate.a = 0.0 if use_corner_rings else 1.0
	var display_num := String(art_overrides.get(&"custom_title_text", str(number_value)))
	if display_num.is_empty():
		display_num = str(number_value)
	for lbl_node in [_art_tl_num_lbl, _art_br_num_lbl]:
		if lbl_node != null:
			lbl_node.visible = use_corner_rings
			lbl_node.text = display_num
	# _art_bl / _art_tr 为 _art_frame_rect 子节点：frame_rot=180° 时会随框对调到对角，故按屏幕最终位置反推归属颜色
	var right_col := secondary_color if secondary_color != CardDefinition.CardColor.NONE else primary_color
	var is_frame_flipped := is_equal_approx(frame_rot, 180.0)
	var bl_color := right_col if is_frame_flipped else primary_color
	var tr_color := primary_color if is_frame_flipped else right_col
	_apply_corner_suit_slot(use_corner_rings, tr_color, _art_tr_suit_rect, _art_tr_suit_lbl)
	_apply_corner_suit_slot(use_corner_rings, bl_color, _art_bl_suit_rect, _art_bl_suit_lbl)

	# 中央大数字套色留白描边（将朱砂红数字与背后红色图腾利落分开）
	if center_num_label != null:
		if totem_tex != null or has_card_frame:
			center_num_label.add_theme_color_override("font_outline_color", ThemeStyles.COLOR_MINERAL_IVORY)
			center_num_label.add_theme_constant_override("outline_size", 5)
		else:
			center_num_label.remove_theme_color_override("font_outline_color")
			center_num_label.remove_theme_constant_override("outline_size")

	if _art_select_rect != null:
		if is_selected:
			var sel_tex := ArtCatalog.load_texture(ArtCatalog.PATH_VFX_CARD_SELECT)
			_art_select_tex = sel_tex
			_art_select_rect.visible = sel_tex != null
			_art_select_rect.queue_redraw()
		else:
			_art_select_rect.visible = false

func _get_dual_frame_rotation_degrees(has_card_frame: bool) -> float:
	if not has_card_frame or secondary_color == CardDefinition.CardColor.NONE:
		return 0.0
	# D-15.png 原生 0° 为左红右绿；D-16.png 原生 0° 为左蓝右黄
	if (primary_color == CardDefinition.CardColor.RED and secondary_color == CardDefinition.CardColor.GREEN) \
		or (primary_color == CardDefinition.CardColor.GREEN and secondary_color == CardDefinition.CardColor.RED):
		return 180.0 if primary_color == CardDefinition.CardColor.GREEN else 0.0
	if (primary_color == CardDefinition.CardColor.BLUE and secondary_color == CardDefinition.CardColor.YELLOW) \
		or (primary_color == CardDefinition.CardColor.YELLOW and secondary_color == CardDefinition.CardColor.BLUE):
		return 180.0 if primary_color == CardDefinition.CardColor.YELLOW else 0.0
	return 180.0 if is_rotated else 0.0

func _on_art_select_draw() -> void:
	if _art_select_rect == null or _art_select_tex == null:
		return
	ArtCatalog.draw_card_select_vfx(_art_select_rect, _art_select_tex, _art_select_rect.size, 16.0)

func _draw() -> void:
	# 万能神鹿 R 牌：手牌/常规态绘制极光幻彩双层边框与星钻流光；展台展示态 (suppress_aura_glow) 强制关闭
	if is_rare_wild:
		if should_draw_rare_inner_frame():
			var inner_rect := Rect2(Vector2(3, 3), size - Vector2(6, 6))
			draw_rect(inner_rect, ThemeStyles.COLOR_RARE_AURA_MAGENTA, false, 1.2)
			draw_line(Vector2(size.x * 0.35, 2), Vector2(size.x * 0.65, 2), ThemeStyles.COLOR_RARE_AURA_CYAN, 1.5)
			draw_line(Vector2(size.x * 0.35, size.y - 2), Vector2(size.x * 0.65, size.y - 2), ThemeStyles.COLOR_RARE_AURA_MAGENTA, 1.5)
		
	# 双色牌支持：无实体双色卡框时绘制程序兜底斜切色块与金线；有实体卡框时由贴图自行呈现
	elif secondary_color != CardDefinition.CardColor.NONE and (_art_frame_rect == null or not _art_frame_rect.visible):
		var sec_col: Color = ThemeStyles.get_suit_color(secondary_color)
		sec_col.a = 0.32
		var tri := PackedVector2Array([
			Vector2(size.x * 0.4, 0),
			Vector2(size.x, 0),
			Vector2(size.x, size.y * 0.6)
		])
		draw_colored_polygon(tri, sec_col)
		draw_line(Vector2(size.x * 0.4, 0), Vector2(size.x, size.y * 0.6), ThemeStyles.COLOR_GOLD_ACCENT, 1.6, true)
		
	# 选中状态下向四周投射微弱色彩束光晕
	if is_selected:
		var col: Color = ThemeStyles.COLOR_RARE_AURA_CYAN if is_rare_wild else ThemeStyles.get_suit_color(primary_color)
		col.a = 0.2
		draw_rect(Rect2(Vector2.ZERO, size), col, false, 2.0)

func _on_mouse_entered() -> void:
	if not is_interactive or not enable_hover_lift or is_selected:
		return
	var p := get_parent()
	if p is FlowContainer or p is GridContainer:
		return
	z_index = 10
	hover_tween = CardAnimator.animate_card_lift(self, base_pos_y - 12.0, Vector2(1.03, 1.03), _tween_group, 0.20, Vector2(0.22, 1.24), Vector2(0.36, 1.0))

func _on_mouse_exited() -> void:
	if not is_interactive or not enable_hover_lift or is_selected:
		return
	var p := get_parent()
	if p is FlowContainer or p is GridContainer:
		return
	z_index = 0
	hover_tween = CardAnimator.animate_card_lift(self, base_pos_y, Vector2.ONE, _tween_group, 0.18, Vector2(0.25, 1.10), Vector2(0.45, 1.0))

func _on_gui_input(event: InputEvent) -> void:
	if not is_interactive:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			card_clicked.emit(self)
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			# 右键快捷触发旋转
			rotate_colors(true)
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_R:
			rotate_colors(true)

func _create_corner_num_label(node_name: String, ax: float, ay: float) -> Label:
	var lbl := Label.new()
	lbl.name = node_name
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.anchor_left = ax
	lbl.anchor_top = ay
	lbl.anchor_right = ax
	lbl.anchor_bottom = ay
	lbl.offset_left = -10.0
	lbl.offset_top = -10.0
	lbl.offset_right = 10.0
	lbl.offset_bottom = 10.0
	lbl.add_theme_font_override("font", ThemeStyles.get_serif_font_display())
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_MINERAL_INK)
	lbl.visible = false
	return lbl

func _on_dual_totem_draw() -> void:
	if _art_dual_totem_ctrl == null:
		return
	var sz := _art_dual_totem_ctrl.size
	var w := sz.x
	var h := sz.y
	if w <= 0.0 or h <= 0.0:
		return
	# 与卡面宽高比 (110:154 = 1:1.407) 一致的主对角斜线穿过中心 (w/2, h/2)
	var dx := (h * 0.5) / 1.407
	var x_top := clampf(w * 0.5 - dx, 0.0, w)
	var x_bot := clampf(w * 0.5 + dx, 0.0, w)
	var u_top := x_top / w
	var u_bot := x_bot / w
	var tint: Color = art_overrides.get(&"icon_modulate", Color(1.0, 1.0, 1.0, 0.52))
	var cols := PackedColorArray([tint, tint, tint, tint])

	if _dual_totem_bl_tex != null:
		var bl_pts := PackedVector2Array([Vector2(0, 0), Vector2(x_top, 0), Vector2(x_bot, h), Vector2(0, h)])
		var bl_uvs := PackedVector2Array([Vector2(0, 0), Vector2(u_top, 0), Vector2(u_bot, 1), Vector2(0, 1)])
		_art_dual_totem_ctrl.draw_polygon(bl_pts, cols, bl_uvs, _dual_totem_bl_tex)

	if _dual_totem_tr_tex != null:
		var tr_pts := PackedVector2Array([Vector2(x_top, 0), Vector2(w, 0), Vector2(w, h), Vector2(x_bot, h)])
		var tr_uvs := PackedVector2Array([Vector2(u_top, 0), Vector2(1, 0), Vector2(1, 1), Vector2(u_bot, 1)])
		_art_dual_totem_ctrl.draw_polygon(tr_pts, cols, tr_uvs, _dual_totem_tr_tex)

func _create_corner_suit_rect(node_name: String, ax: float, ay: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = node_name
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.anchor_left = ax
	tr.anchor_top = ay
	tr.anchor_right = ax
	tr.anchor_bottom = ay
	tr.offset_left = -5.5
	tr.offset_top = -5.5
	tr.offset_right = 5.5
	tr.offset_bottom = 5.5
	tr.visible = false
	return tr

func _create_corner_suit_label(node_name: String, ax: float, ay: float) -> Label:
	var lbl := Label.new()
	lbl.name = node_name
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.anchor_left = ax
	lbl.anchor_top = ay
	lbl.anchor_right = ax
	lbl.anchor_bottom = ay
	lbl.offset_left = -10.0
	lbl.offset_top = -10.0
	lbl.offset_right = 10.0
	lbl.offset_bottom = 10.0
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_outline_color", ThemeStyles.COLOR_MINERAL_INK)
	lbl.add_theme_constant_override("outline_size", 1)
	lbl.visible = false
	return lbl

func _apply_corner_suit_slot(enabled: bool, suit_color: CardDefinition.CardColor, icon_rect: TextureRect, icon_lbl: Label) -> void:
	if not enabled:
		if icon_rect != null:
			icon_rect.visible = false
		if icon_lbl != null:
			icon_lbl.visible = false
		return
	var tex: Texture2D = ArtCatalog.load_texture(ArtCatalog.PATH_ICON_RED_NUMBER) if suit_color == CardDefinition.CardColor.RED else null
	if tex != null:
		if icon_rect != null:
			icon_rect.texture = tex
			icon_rect.visible = true
		if icon_lbl != null:
			icon_lbl.visible = false
	else:
		if icon_rect != null:
			icon_rect.visible = false
		if icon_lbl != null:
			var custom_sym := String(art_overrides.get(&"custom_icon_text", ""))
			icon_lbl.text = custom_sym if not custom_sym.is_empty() else ThemeStyles.get_suit_symbol(suit_color)
			icon_lbl.add_theme_color_override("font_color", ThemeStyles.get_suit_color(suit_color))
			icon_lbl.visible = true
