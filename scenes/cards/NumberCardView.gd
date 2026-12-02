# 基础数字卡牌视图组件 (纯原生 UI / 纯代码自绘，符合桌游实体印刷质感与多汁交互手感)
class_name NumberCardView
extends Control

const LocalizationKeys = preload("res://scripts/presentation/LocalizationKeys.gd")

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
var base_pos_y: float = 0.0
var hover_tween: Tween
var _tween_group: TweenGroup = TweenGroup.new()
var is_rotating: bool = false
var suppress_aura_glow: bool = false
var is_stacked_bottom: bool = false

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
	primary_color = card.definition.primary_color
	secondary_color = card.definition.secondary_color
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
	var target_y := base_pos_y - (20.0 if is_selected else 0.0)
	if not is_inside_tree() or _tween_group.is_reduce_motion():
		_tween_group.kill_tag(&"hover")
		hover_tween = null
		position.y = target_y
		return
	hover_tween = _tween_group.create_tween(self, &"hover")
	if hover_tween != null:
		hover_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hover_tween.tween_property(self, "position:y", target_y, 0.12)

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
	
	# 创建轻量化半透明卡牌预览虚影
	var preview := Control.new()
	preview.custom_minimum_size = size
	preview.size = size
	
	var preview_panel := Panel.new()
	preview_panel.size = size
	var sb: StyleBoxFlat
	if is_rare_wild:
		sb = ThemeStyles.create_rare_card_base_style(ThemeStyles.COLOR_RARE_AURA_CYAN, ThemeStyles.RADIUS_MD)
		sb.shadow_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_RARE_AURA_CYAN, 0.6)
	else:
		sb = ThemeStyles.create_card_base_style(ThemeStyles.COLOR_IVORY_PAPER, ThemeStyles.COLOR_GOLD_ACCENT, ThemeStyles.RADIUS_MD)
		sb.shadow_color = ThemeStyles.COLOR_SHADOW_CARD_STRONG
	sb.shadow_size = 12
	preview_panel.add_theme_stylebox_override("panel", sb)
	preview.add_child(preview_panel)
	
	var center_lbl := Label.new()
	if is_rare_wild:
		center_lbl.text = "%s✦" % tr(LocalizationKeys.UI_CARD_RARE_LABEL)
		center_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_RARE_DIAMOND_WHITE)
	else:
		center_lbl.text = "%s%s" % [str(number_value), ThemeStyles.get_suit_symbol(primary_color)]
		center_lbl.add_theme_color_override("font_color", ThemeStyles.get_suit_color(primary_color))
	center_lbl.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_TITLE)
	center_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	center_lbl.size = size
	preview.add_child(center_lbl)
	
	preview.modulate.a = 0.85
	# BUG-011: 使用透明无尺寸根容器包裹 preview，消除 Godot 4 引擎每帧将根节点位置覆盖归零的问题
	var drag_root := Control.new()
	drag_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_root.add_child(preview)
	preview.position = -size * 0.5
	set_drag_preview(drag_root)
	
	return {
		"type": "card",
		"card_id": card_instance_id,
		"view": self
	}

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
		CardAnimator.animate_card_spin_180(self, get_tree(), func():
			var temp := primary_color
			primary_color = secondary_color
			secondary_color = temp
			_update_view()
		, func():
			is_rotating = false
			card_rotated.emit(self)
		, _tween_group)
	else:
		var temp := primary_color
		primary_color = secondary_color
		secondary_color = temp
		_update_view()
		card_rotated.emit(self)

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
	var suit_sym: String = ThemeStyles.get_suit_symbol(primary_color)
	var num_str: String = str(number_value)
	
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
		return

	var border_color: Color = ThemeStyles.COLOR_CARD_BORDER_SUBTLE
	var border_width: int = 1
	if is_selected:
		# PRD Task #80: 破空亮天蓝 (Sky Cyan)
		border_color = ThemeStyles.COLOR_ACTIVE_CARD_CYAN
		border_width = 3
		
	sb = ThemeStyles.create_card_base_style(ThemeStyles.COLOR_IVORY_PAPER, border_color, ThemeStyles.RADIUS_MD)
	sb.set_border_width_all(border_width)
	if is_selected:
		sb.shadow_color = ThemeStyles.COLOR_SELECTED_CARD_SHADOW # #38BDF8 天蓝外轮廓
		sb.shadow_size = 12
	bg_panel.add_theme_stylebox_override("panel", sb)

func _draw() -> void:
	# 万能神鹿 R 牌：手牌/常规态绘制极光幻彩双层边框与星钻流光；展台展示态 (suppress_aura_glow) 强制关闭
	if is_rare_wild:
		if should_draw_rare_inner_frame():
			var inner_rect := Rect2(Vector2(3, 3), size - Vector2(6, 6))
			draw_rect(inner_rect, ThemeStyles.COLOR_RARE_AURA_MAGENTA, false, 1.2)
			draw_line(Vector2(size.x * 0.35, 2), Vector2(size.x * 0.65, 2), ThemeStyles.COLOR_RARE_AURA_CYAN, 1.5)
			draw_line(Vector2(size.x * 0.35, size.y - 2), Vector2(size.x * 0.65, size.y - 2), ThemeStyles.COLOR_RARE_AURA_MAGENTA, 1.5)
		
	# 双色牌支持：绘制右上角对角对切色块与金线
	elif secondary_color != CardDefinition.CardColor.NONE:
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
	if not is_interactive:
		return
	if _tween_group.is_reduce_motion():
		_tween_group.kill_tag(&"hover")
		hover_tween = null
		position.y = base_pos_y - 12.0
		scale = Vector2.ONE
		return
	hover_tween = _tween_group.create_tween(self, &"hover")
	if hover_tween != null:
		hover_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hover_tween.tween_property(self, "position:y", base_pos_y - 12.0, 0.12)
		hover_tween.parallel().tween_property(self, "scale", Vector2(1.03, 1.03), 0.12)

func _on_mouse_exited() -> void:
	if not is_interactive:
		return
	if _tween_group.is_reduce_motion():
		_tween_group.kill_tag(&"hover")
		hover_tween = null
		position.y = base_pos_y
		scale = Vector2.ONE
		return
	hover_tween = _tween_group.create_tween(self, &"hover")
	if hover_tween != null:
		hover_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hover_tween.tween_property(self, "position:y", base_pos_y, 0.12)
		hover_tween.parallel().tween_property(self, "scale", Vector2(1.0, 1.0), 0.12)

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
