# 卡牌插槽组件 (场域与生命之河插槽，支持合法放置高亮光晕脉冲、拖拽吸附与落牌容纳)
class_name CardSlot
extends Control

signal slot_clicked(row_index: int, slot_index: int, is_river: bool)

@export var row_index: int = -1
@export var slot_index: int = -1
@export var is_river: bool = false
@export var is_legal: bool = false
@export var is_camp_highlight: bool = false
@export var is_special_reward_slot: bool = false
@export var is_sealed: bool = false
@export var is_ability_selected: bool = false

var current_card_view: Control = null
var current_card_id: int = -1
var stacked_card_views: Array[Control] = []
var stack_root: Control = null
var pulse_tween: Tween
var is_drag_hovered: bool = false
var _stacked_base_positions: Array[Vector2] = []
var _fan_tween: Tween = null
var is_fan_expanded: bool = false
var _tween_group: TweenGroup = TweenGroup.new()
var _art_slot_rect: TextureRect = null
var _selected_badge: PanelContainer = null

@onready var bg_panel: Panel = $BgPanel
@onready var card_holder: CenterContainer = $CardHolder
@onready var guide_label: Label = $GuideLabel

func _ensure_node_refs() -> void:
	if bg_panel == null:
		bg_panel = get_node_or_null("BgPanel") as Panel
	if card_holder == null:
		card_holder = get_node_or_null("CardHolder") as CenterContainer
	if guide_label == null:
		guide_label = get_node_or_null("GuideLabel") as Label

func _ready() -> void:
	_ensure_node_refs()
	custom_minimum_size = ThemeStyles.CARD_SIZE_SLOT
	size = ThemeStyles.CARD_SIZE_SLOT
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pivot_offset = size * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP
	
	gui_input.connect(_on_gui_input)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	
	_update_style()

func _exit_tree() -> void:
	_tween_group.kill_all()
	pulse_tween = null
	_fan_tween = null

func setup(p_row: int, p_slot: int, p_is_river: bool = false) -> void:
	row_index = p_row
	slot_index = p_slot
	is_river = p_is_river
	_update_guide_text()
	_update_style()

func set_as_reward_slot(reward: bool, label_text: String = "") -> void:
	is_special_reward_slot = reward
	is_legal = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	if guide_label != null:
		guide_label.text = label_text if label_text != "" else tr(LocalizationKeys.UI_SLOT_REWARD_POOL)
	_update_style()

func set_sealed(sealed: bool) -> void:
	var changed := (is_sealed != sealed)
	is_sealed = sealed
	if is_sealed:
		is_legal = false
		is_camp_highlight = false
		is_ability_selected = false
		_update_selected_badge()
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_update_guide_text()
		_update_style()
	elif changed:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_update_guide_text()
		_update_style()

func set_legal(legal: bool) -> void:
	if is_sealed:
		is_legal = false
		is_camp_highlight = false
		_update_style()
		return
	if is_special_reward_slot or (is_river and slot_index == 5):
		is_legal = false
		is_camp_highlight = false
		return
	is_legal = legal
	if not legal:
		is_camp_highlight = false
	_update_guide_text()
	_update_style()

# Task #81: 营地奖励卡待放置专属高辨识度高亮模式
func set_camp_highlight(active: bool) -> void:
	if is_sealed:
		is_camp_highlight = false
		is_legal = false
		_update_style()
		return
	if is_special_reward_slot or (is_river and slot_index == 5):
		is_camp_highlight = false
		is_legal = false
		return
	is_camp_highlight = active
	is_legal = active
	_update_guide_text()
	_update_style()

## 能力选牌态（如克拉肯河流捞牌）专属醒目选中效果
func set_ability_selected(selected: bool) -> void:
	if is_sealed or is_special_reward_slot or (is_river and slot_index == 5):
		selected = false
	if is_ability_selected == selected and (current_card_view == null or not current_card_view.has_method("set_selected")):
		_update_selected_badge()
		return
	is_ability_selected = selected
	if current_card_view != null and current_card_view.has_method("set_selected"):
		current_card_view.set_selected(selected)
	_update_selected_badge()
	_update_style()

func _update_selected_badge() -> void:
	if is_ability_selected and is_occupied():
		if _selected_badge == null:
			_selected_badge = PanelContainer.new()
			_selected_badge.name = "AbilitySelectedBadge"
			_selected_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_selected_badge.z_index = 30
			var badge_sb := StyleBoxFlat.new()
			badge_sb.bg_color = Color(1.0, 0.84, 0.14, 1.0)
			badge_sb.border_color = Color(0.16, 0.11, 0.02, 1.0)
			badge_sb.set_border_width_all(2)
			badge_sb.set_corner_radius_all(10)
			badge_sb.content_margin_left = 6
			badge_sb.content_margin_right = 6
			badge_sb.content_margin_top = 1
			badge_sb.content_margin_bottom = 1
			_selected_badge.add_theme_stylebox_override("panel", badge_sb)
			var lbl := Label.new()
			lbl.text = "✓"
			lbl.add_theme_font_size_override("font_size", 14)
			lbl.add_theme_color_override("font_color", Color(0.14, 0.09, 0.02, 1.0))
			_selected_badge.add_child(lbl)
			add_child(_selected_badge)
		_selected_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 2)
		_selected_badge.position = Vector2(maxf(0.0, size.x - 24.0), -6.0)
		_selected_badge.visible = true
	elif _selected_badge != null:
		_selected_badge.visible = false

# --- OPT-004: 原生拖放接收与拖拽阻断 (Drag & Drop Defense) ---

func _get_drag_data(_at_position: Vector2) -> Variant:
	# 严禁卡槽本身或特殊展示槽发起任何拖拽行为
	return null

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if is_sealed or is_special_reward_slot or (is_river and slot_index == 5):
		return false
	if not (data is Dictionary and data.get("type", "") == "card"):
		return false
	if not is_legal:
		return false

	var cid: int = data.get("card_id", -1)
	var card: CardInstance = CardInstance.get_instance_by_id(cid)
	var is_minotaur := (card != null and card.definition != null and card.definition.ability_id == &"ABILITY_MINOTAUR")

	if is_minotaur:
		# 米诺陶专属能力卡：仅可拖放至已占用的非河流场上卡槽执行置换
		return (not is_river) and is_occupied()

	if is_occupied():
		return false
	# 场地普通卡槽额外防御：其他能力卡严禁打入场地
	if not is_river and card and card.definition:
		if card.definition.card_type != CardDefinition.CardType.NUMBER \
			and card.definition.card_type != CardDefinition.CardType.DUAL_COLOR \
			and not card.is_rare_wild():
			return false
	return true

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if _can_drop_data(_at_position, data):
		# 触发吸附落地与落牌信号
		if not _tween_group.is_reduce_motion() and is_inside_tree():
			scale = Vector2(1.08, 1.08)
			var drop_tween := _tween_group.create_tween(self, &"drop_scale")
			if drop_tween != null:
				drop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				drop_tween.tween_property(self, "scale", Vector2.ONE, 0.16)
		else:
			scale = Vector2.ONE
		slot_clicked.emit(row_index, slot_index, is_river)

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_DRAG_BEGIN:
			pass
		NOTIFICATION_DRAG_END:
			if scale != Vector2.ONE:
				if not _tween_group.is_reduce_motion() and is_inside_tree():
					var tw := _tween_group.create_tween(self, &"drop_scale")
					if tw != null:
						tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
						tw.tween_property(self, "scale", Vector2.ONE, 0.12)
				else:
					scale = Vector2.ONE

func set_card_view(card_view: Control, p_card_id: int = -1) -> void:
	_ensure_node_refs()
	clear_card_view()
	is_camp_highlight = false
	current_card_id = p_card_id
	if card_view != null and card_holder != null:
		current_card_view = card_view
		card_holder.add_child(card_view)
		card_view.scale = Vector2.ONE
		card_view.rotation = 0.0
		var ctx := CardViewFactory.DisplayContext.REWARD_STACK if is_special_reward_slot else (
			CardViewFactory.DisplayContext.RIVER_SLOT if is_river else CardViewFactory.DisplayContext.FIELD_SLOT
		)
		CardViewFactory.configure_card_view(card_view, ctx, {
			CardViewFactory.OPT_IS_STACKED_BOTTOM: false,
			CardViewFactory.OPT_TOOLTIP_HOST: self
		})
		if is_special_reward_slot and not card_view.has_method("set_suppress_aura_glow"):
			_adjust_card_style_in_reward_slot(card_view, false)
		scale = Vector2.ONE
		# 落入槽位瞬间播放微撞击反馈动画
		CardAnimator.animate_card_snap_to_slot(card_view, self, get_tree(), Callable(), _tween_group)
	_update_style()

func set_stacked_card_views(views: Array[Control], offset_step: Vector2 = Vector2(8, -4)) -> void:
	_ensure_node_refs()
	clear_card_view()
	if views.is_empty():
		_update_style()
		return
	if card_holder == null:
		return
		
	stack_root = Control.new()
	stack_root.name = "StackRoot"
	stack_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack_root.custom_minimum_size = ThemeStyles.CARD_SIZE_NORMAL
	stack_root.size = ThemeStyles.CARD_SIZE_NORMAL
	card_holder.add_child(stack_root)
	
	var count := views.size()
	_stacked_base_positions.clear()
	# 以居中为基准对称错位排列，避免牌堆偏离槽位中心
	var base_offset := -offset_step * float(count - 1) * 0.5
	var ctx := CardViewFactory.DisplayContext.REWARD_STACK if is_special_reward_slot else (
		CardViewFactory.DisplayContext.RIVER_SLOT if is_river else CardViewFactory.DisplayContext.FIELD_SLOT
	)
	for i in range(count):
		var cv := views[i]
		if cv == null:
			continue
		stack_root.add_child(cv)
		var p := base_offset + offset_step * float(i)
		cv.position = p
		cv.scale = Vector2.ONE
		cv.rotation = 0.0
		# 依赖 stack_root.add_child(cv) 子节点顺序实现从底到顶的层叠，避免抬升 z_index 穿透全局遮罩
		cv.z_index = 0
		var is_bottom := (i < count - 1)
		CardViewFactory.configure_card_view(cv, ctx, {
			CardViewFactory.OPT_IS_STACKED_BOTTOM: is_bottom,
			CardViewFactory.OPT_TOOLTIP_HOST: self
		})
		if is_special_reward_slot and not cv.has_method("set_suppress_aura_glow"):
			_adjust_card_style_in_reward_slot(cv, is_bottom)
		cv.pivot_offset = Vector2(cv.size.x * 0.5, cv.size.y) # 底部中心作为扇形展开锚点
		stacked_card_views.append(cv)
		_stacked_base_positions.append(p)
		
	_update_style()

func _adjust_card_style_in_reward_slot(cv: Control, is_bottom: bool) -> void:
	if cv.has_method("set_suppress_aura_glow"):
		cv.set_suppress_aura_glow(true, is_bottom)
		return
	# 兜底分支：非 NumberCardView 的普通控件才执行通用阴影收敛
	var c_bg := cv.get_node_or_null("BgPanel") as Panel
	if c_bg == null:
		return
	var c_sb := c_bg.get_theme_stylebox("panel")
	if c_sb is StyleBoxFlat:
		var new_sb: StyleBoxFlat = c_sb.duplicate()
		if is_bottom:
			new_sb.shadow_size = 0
			new_sb.shadow_color = ThemeStyles.COLOR_TRANSPARENT
			new_sb.set_expand_margin_all(0)
		else:
			new_sb.shadow_color = ThemeStyles.COLOR_SHADOW_CARD_STRONG
			new_sb.shadow_size = 2
			new_sb.shadow_offset = Vector2(0, 2)
			new_sb.set_expand_margin_all(0)
		c_bg.add_theme_stylebox_override("panel", new_sb)

func clear_stacked_card_views() -> void:
	_tween_group.kill_tag(&"fan")
	_fan_tween = null
	_stacked_base_positions.clear()
	is_fan_expanded = false
	for cv in stacked_card_views:
		if cv != null and is_instance_valid(cv):
			if cv.get_parent():
				cv.get_parent().remove_child(cv)
			cv.queue_free()
	stacked_card_views.clear()
	if stack_root != null and is_instance_valid(stack_root):
		if stack_root.get_parent():
			stack_root.get_parent().remove_child(stack_root)
		stack_root.queue_free()
		stack_root = null

func clear_card_view() -> void:
	_ensure_node_refs()
	current_card_id = -1
	is_ability_selected = false
	_update_selected_badge()
	self.tooltip_text = ""
	clear_stacked_card_views()
	if card_holder == null:
		return
	if current_card_view != null:
		if current_card_view.get_parent() == card_holder:
			card_holder.remove_child(current_card_view)
		current_card_view = null
	for child in card_holder.get_children():
		child.queue_free()
	_update_style()

func is_occupied() -> bool:
	_ensure_node_refs()
	if card_holder == null:
		return false
	return current_card_view != null or not stacked_card_views.is_empty() or card_holder.get_child_count() > 0

func _update_guide_text() -> void:
	_ensure_node_refs()
	if guide_label == null:
		return
	if is_special_reward_slot:
		guide_label.text = tr(LocalizationKeys.UI_SLOT_REWARD_POOL)
	elif is_camp_highlight and not is_occupied():
		guide_label.text = tr(LocalizationKeys.UI_SLOT_CAMP_TARGET)
	elif is_river:
		guide_label.text = tr(LocalizationKeys.UI_SLOT_RIVER_FMT) % (slot_index + 1)
	else:
		guide_label.text = tr(LocalizationKeys.UI_SLOT_EMPTY)

func _update_art_slot_layer(occupied: bool) -> void:
	if bg_panel == null:
		return
	if _art_slot_rect == null:
		bg_panel.clip_contents = true
		_art_slot_rect = TextureRect.new()
		_art_slot_rect.name = "ArtSlotFrameLayer"
		_art_slot_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_slot_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_slot_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_art_slot_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg_panel.add_child(_art_slot_rect)
	var show_camp_preview := is_camp_highlight and (not is_special_reward_slot) and (not is_river) and (not occupied) and (not is_sealed)
	var show_field_art := (not show_camp_preview) and (not is_special_reward_slot) and (not is_river) and (not occupied) and (not is_sealed)
	var show_reward_art := is_special_reward_slot and (not occupied) and (not is_sealed)
	if show_camp_preview:
		var camp_tex := ArtCatalog.get_terrain_illustration_texture(&"camp")
		_art_slot_rect.texture = camp_tex if camp_tex != null else ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_FIELD_SLOT)
		_art_slot_rect.visible = _art_slot_rect.texture != null
		_art_slot_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_slot_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_art_slot_rect.modulate = Color(1, 1, 1, 0.78)
		_art_slot_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_art_slot_rect.offset_left = 4.0
		_art_slot_rect.offset_top = 4.0
		_art_slot_rect.offset_right = -4.0
		_art_slot_rect.offset_bottom = -4.0
	elif show_field_art:
		var tex := ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_FIELD_SLOT)
		_art_slot_rect.texture = tex
		_art_slot_rect.visible = tex != null
		_art_slot_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_slot_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_art_slot_rect.modulate = Color(1, 1, 1, 0.85)
		_art_slot_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	elif show_reward_art:
		var r_tex := ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_RIVER_REWARD_BASE)
		_art_slot_rect.texture = r_tex
		_art_slot_rect.visible = r_tex != null
		_art_slot_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_slot_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_art_slot_rect.modulate = Color(1, 1, 1, 0.72)
		_art_slot_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		_art_slot_rect.visible = false

func _update_style() -> void:
	_ensure_node_refs()
	if bg_panel == null:
		return
		
	_tween_group.kill_tag(&"pulse")
	pulse_tween = null
		
	var occupied := is_occupied()
	guide_label.visible = not occupied
	_update_art_slot_layer(occupied)
	z_index = 10 if (is_ability_selected and occupied) else 0
	
	if is_special_reward_slot:
		bg_panel.modulate.a = 1.0
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(ThemeStyles.RADIUS_MD)
		if occupied:
			# 关键视觉纠偏 (Admin 实机高亮异常返工治理)：
			# 当 Slot 5 内部有叠放卡牌（3 张或 1 张 R 牌）时，底座 Slot 的边框宽度 (border_width)、
			# 外发光扩散 (shadow_size / expand_margin) 必须彻底归零并隐藏，确保底座槽位 100% 视觉隐形！
			bg_panel.visible = false
			sb.bg_color = ThemeStyles.COLOR_TRANSPARENT
			sb.set_border_width_all(0)
			sb.border_color = ThemeStyles.COLOR_TRANSPARENT
			sb.shadow_size = 0
			sb.shadow_color = ThemeStyles.COLOR_TRANSPARENT
			sb.set_expand_margin_all(0)
		else:
			# 当未放置卡牌（底牌或已取尽）时：恢复可见，暗晶底板，低调空槽边框，无发光阴影
			bg_panel.visible = true
			sb.bg_color = ThemeStyles.COLOR_SLOT_REWARD_BG
			sb.set_border_width_all(1)
			sb.border_color = ThemeStyles.COLOR_SLOT_EMPTY_BORDER
			sb.shadow_size = 0
			sb.shadow_color = ThemeStyles.COLOR_TRANSPARENT
			sb.set_expand_margin_all(0)
		bg_panel.add_theme_stylebox_override("panel", sb)
		if guide_label != null:
			guide_label.add_theme_color_override("font_color", ThemeStyles.COLOR_RARE_AURA_CYAN)
		return
	
	bg_panel.visible = true
	if is_sealed:
		is_legal = false
		is_camp_highlight = false
		is_ability_selected = false
		_update_selected_badge()
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		modulate = ThemeStyles.COLOR_SLOT_SEALED_MODULATE
		bg_panel.modulate = Color.WHITE
		var sb := ThemeStyles.create_slot_style(false, occupied)
		bg_panel.add_theme_stylebox_override("panel", sb)
		if guide_label != null:
			guide_label.remove_theme_color_override("font_color")
		return
	if guide_label != null:
		guide_label.self_modulate = Color.WHITE
		if is_camp_highlight and not occupied:
			pass
		elif not is_river and not is_special_reward_slot and not is_legal and not is_sealed and not occupied:
			guide_label.self_modulate = Color(1, 1, 1, 0.0)
	if is_ability_selected and occupied:
		# 能力目标已选中（如克拉肯河流捞牌）：耀眼金色外扩发光边框 + 可点击取消手型光标
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(ThemeStyles.RADIUS_LG)
		sb.bg_color = Color(0.28, 0.22, 0.04, 0.42)
		sb.border_color = Color(1.0, 0.86, 0.16, 1.0)
		sb.set_border_width_all(4)
		sb.set_expand_margin_all(4)
		sb.shadow_color = Color(1.0, 0.80, 0.12, 0.90)
		sb.shadow_size = 16
		bg_panel.add_theme_stylebox_override("panel", sb)
		modulate = Color.WHITE
	elif is_camp_highlight and not occupied:
		# Task #81: 营地奖励卡放置专属耀眼翠金脉动边框与光晕
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(ThemeStyles.RADIUS_LG)
		sb.bg_color = ThemeStyles.COLOR_CAMP_SLOT_BG
		sb.set_border_width_all(3)
		sb.border_color = ThemeStyles.COLOR_CAMP_SLOT_BORDER
		sb.shadow_color = ThemeStyles.COLOR_CAMP_SLOT_SHADOW
		sb.shadow_size = 12
		bg_panel.add_theme_stylebox_override("panel", sb)
		if guide_label != null:
			guide_label.add_theme_color_override("font_color", ThemeStyles.COLOR_CAMP_SLOT_TEXT)
		modulate = Color.WHITE
		if is_inside_tree() and not _tween_group.is_reduce_motion():
			pulse_tween = _tween_group.create_tween(self, &"pulse")
			if pulse_tween != null:
				pulse_tween.set_loops()
				pulse_tween.tween_property(self, "modulate", ThemeStyles.COLOR_PULSE_CAMP, 0.38)
				pulse_tween.tween_property(self, "modulate", Color.WHITE, 0.38)
	elif is_legal:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var sb := ThemeStyles.create_slot_style(true, occupied)
		if occupied:
			# 已占用但合法 (米诺陶置换 / 克拉肯河流选牌)：耀眼金青高亮边框
			sb.border_color = ThemeStyles.COLOR_SLOT_OCCUPIED_BORDER_L
			sb.set_border_width_all(3)
			sb.shadow_color = ThemeStyles.COLOR_SLOT_OCCUPIED_SHADOW_L
			sb.shadow_size = 10
		bg_panel.add_theme_stylebox_override("panel", sb)
		if guide_label != null:
			guide_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
		
		modulate = Color.WHITE
		# 脉冲微光提示可点击/置换
		if is_inside_tree() and not _tween_group.is_reduce_motion():
			pulse_tween = _tween_group.create_tween(self, &"pulse")
			if pulse_tween != null:
				pulse_tween.set_loops()
				pulse_tween.tween_property(self, "modulate", ThemeStyles.COLOR_PULSE_LEGAL, 0.40)
				pulse_tween.tween_property(self, "modulate", Color.WHITE, 0.40)
	else:
		modulate = Color.WHITE
		bg_panel.modulate.a = 1.0
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		var sb := ThemeStyles.create_slot_style(false, occupied)
		if not is_river and not occupied:
			sb.bg_color = Color(0.039, 0.059, 0.094, 0.52) # #0A0F18 Alpha 52% 凹槽底衬
			sb.set_border_width_all(0)
			sb.set_corner_radius_all(4)
		bg_panel.add_theme_stylebox_override("panel", sb)
		if guide_label != null:
			guide_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_MUTED)

func _set_stacked_fan_out(is_open: bool) -> void:
	is_fan_expanded = is_open
	var count := stacked_card_views.size()
	if count <= 1:
		return
		
	_tween_group.kill_tag(&"fan")
	_fan_tween = null

	if not is_inside_tree() or _tween_group.is_reduce_motion():
		for i in range(count):
			var cv := stacked_card_views[i]
			if cv == null or not is_instance_valid(cv):
				continue
			var base_pos: Vector2 = _stacked_base_positions[i] if i < _stacked_base_positions.size() else cv.position
			if is_open:
				var t := (float(i) - float(count - 1) * 0.5)
				cv.position = base_pos + Vector2(t * 8.0, -1.0 if abs(t) > 0.01 else -3.0)
				cv.rotation = deg_to_rad(t * 3.5)
			else:
				cv.position = base_pos
				cv.rotation = 0.0
		return

	_fan_tween = _tween_group.create_tween(self, &"fan")
	if _fan_tween == null:
		return
	_fan_tween.set_parallel(true)
	
	if is_open:
		_fan_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		for i in range(count):
			var cv := stacked_card_views[i]
			if cv == null or not is_instance_valid(cv):
				continue
			var base_pos: Vector2 = _stacked_base_positions[i] if i < _stacked_base_positions.size() else cv.position
			var t := (float(i) - float(count - 1) * 0.5) # 对称偏移因子，如 count=3 为 -1.0, 0.0, 1.0
			var fan_x := t * 8.0
			var fan_y := -1.0 if abs(t) > 0.01 else -3.0 # 纵向微拱收敛，避免顶层牌触碰 HeaderHBox
			var fan_rot := deg_to_rad(t * 3.5)
			_fan_tween.tween_property(cv, "position", base_pos + Vector2(fan_x, fan_y), 0.20)
			_fan_tween.tween_property(cv, "rotation", fan_rot, 0.20)
	else:
		_fan_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		for i in range(count):
			var cv := stacked_card_views[i]
			if cv == null or not is_instance_valid(cv):
				continue
			var base_pos: Vector2 = _stacked_base_positions[i] if i < _stacked_base_positions.size() else cv.position
			_fan_tween.tween_property(cv, "position", base_pos, 0.16)
			_fan_tween.tween_property(cv, "rotation", 0.0, 0.16)

func _on_mouse_entered() -> void:
	if is_sealed:
		return
	if is_special_reward_slot:
		if not stacked_card_views.is_empty():
			_set_stacked_fan_out(true)
		return
	if is_legal and not is_occupied():
		bg_panel.modulate = ThemeStyles.COLOR_PULSE_HOVER_BRIGHT
		if _tween_group.is_reduce_motion():
			_tween_group.kill_tag(&"hover_scale")
			scale = Vector2(1.03, 1.03)
		else:
			var t := _tween_group.create_tween(self, &"hover_scale")
			if t != null:
				t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				t.tween_property(self, "scale", Vector2(1.05, 1.05), 0.1)

func _on_mouse_exited() -> void:
	if is_sealed:
		return
	if is_special_reward_slot:
		if not stacked_card_views.is_empty():
			_set_stacked_fan_out(false)
		return
	bg_panel.modulate = Color.WHITE
	if _tween_group.is_reduce_motion():
		_tween_group.kill_tag(&"hover_scale")
		scale = Vector2.ONE
	else:
		var t := _tween_group.create_tween(self, &"hover_scale")
		if t != null:
			t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			t.tween_property(self, "scale", Vector2(1.0, 1.0), 0.1)

func _set_node_mouse_filter_recursive(node: Node, filter_mode: int) -> void:
	if node is Control:
		node.mouse_filter = filter_mode
	for child in node.get_children():
		_set_node_mouse_filter_recursive(child, filter_mode)


func _on_gui_input(event: InputEvent) -> void:
	if is_sealed or is_special_reward_slot:
		return # 已封印槽与特殊奖励槽拒斥普通点击落牌
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		slot_clicked.emit(row_index, slot_index, is_river)
