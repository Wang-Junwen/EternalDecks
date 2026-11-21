# 基础数字卡牌视图组件 (纯原生 UI / 纯代码自绘，符合桌游实体印刷质感)
class_name NumberCardView
extends Control

signal card_clicked(card_view: NumberCardView)

@export var card_instance_id: int = 0
@export var number_value: int = 1
@export var primary_color: CardDefinition.CardColor = CardDefinition.CardColor.RED
@export var secondary_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE

var is_selected: bool = false
var is_interactive: bool = true
var base_pos_y: float = 0.0
var hover_tween: Tween

@onready var bg_panel: Panel = $BgPanel
@onready var corner_num_label: Label = $Margin/Content/TopBar/CornerNumLabel
@onready var corner_suit_label: Label = $Margin/Content/TopBar/CornerSuitLabel
@onready var center_num_label: Label = $Margin/Content/CenterBox/CenterNumLabel
@onready var bottom_suit_label: Label = $Margin/Content/BottomBar/BottomSuitLabel
@onready var bottom_num_label: Label = $Margin/Content/BottomBar/BottomNumLabel

func _ready() -> void:
	custom_minimum_size = ThemeStyles.CARD_SIZE_NORMAL
	size = ThemeStyles.CARD_SIZE_NORMAL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	gui_input.connect(_on_gui_input)
	
	_update_view()

func setup_from_instance(card: CardInstance) -> void:
	if card == null or card.definition == null:
		return
	card_instance_id = card.instance_id
	number_value = card.get_effective_number()
	primary_color = card.definition.primary_color
	secondary_color = card.definition.secondary_color
	_update_view()

func setup(p_id: int, p_num: int, p_color: CardDefinition.CardColor, p_sec_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE) -> void:
	card_instance_id = p_id
	number_value = p_num
	primary_color = p_color
	secondary_color = p_sec_color
	_update_view()

func set_selected(selected: bool) -> void:
	is_selected = selected
	_update_style()
	queue_redraw()

func _update_view() -> void:
	if not is_inside_tree() or bg_panel == null:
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
	else:
		bottom_suit_label.text = suit_sym
		bottom_suit_label.add_theme_color_override("font_color", main_col)
		bottom_num_label.text = num_str
		bottom_num_label.add_theme_color_override("font_color", main_col)
		
	_update_style()
	queue_redraw()

func _update_style() -> void:
	if bg_panel == null:
		return
	var border_color: Color = Color(0, 0, 0, 0.15)
	var border_width: int = 1
	if is_selected:
		border_color = ThemeStyles.COLOR_HIGHLIGHT_SELECT
		border_width = 3
		
	var sb := ThemeStyles.create_card_base_style(ThemeStyles.COLOR_IVORY_PAPER, border_color, 6)
	sb.set_border_width_all(border_width)
	if is_selected:
		sb.shadow_color = Color(1.0, 0.82, 0.4, 0.6)
		sb.shadow_size = 8
	bg_panel.add_theme_stylebox_override("panel", sb)

func _draw() -> void:
	# 双色牌支持：绘制右上角对角对切色块
	if secondary_color != CardDefinition.CardColor.NONE:
		var sec_col: Color = ThemeStyles.get_suit_color(secondary_color)
		sec_col.a = 0.28 # 柔和半透印刷水彩质感
		var poly := PackedVector2Array([
			Vector2(size.x * 0.45, 0),
			Vector2(size.x - 6, 0),
			Vector2(size.x, 6),
			Vector2(size.x, size.y * 0.55),
			Vector2(0, size.y * 0.55),
		])
		# 绘制切角三角形
		var tri := PackedVector2Array([
			Vector2(size.x * 0.4, 0),
			Vector2(size.x, 0),
			Vector2(size.x, size.y * 0.6)
		])
		draw_colored_polygon(tri, sec_col)
		# 绘制对角装饰金线
		draw_line(Vector2(size.x * 0.4, 0), Vector2(size.x, size.y * 0.6), ThemeStyles.COLOR_GOLD_ACCENT, 1.5, true)

func _on_mouse_entered() -> void:
	if not is_interactive:
		return
	if hover_tween and hover_tween.is_valid():
		hover_tween.kill()
	hover_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hover_tween.tween_property(self, "position:y", base_pos_y - 10.0, 0.12)

func _on_mouse_exited() -> void:
	if not is_interactive:
		return
	if hover_tween and hover_tween.is_valid():
		hover_tween.kill()
	hover_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hover_tween.tween_property(self, "position:y", base_pos_y, 0.12)

func _on_gui_input(event: InputEvent) -> void:
	if not is_interactive:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		card_clicked.emit(self)
