# 永恒者展示牌组件 (暗色神秘金边质感，诅咒状态灯，供奉与悬停浮层)
class_name EternalCardView
extends Control

signal appease_requested(eternal_id: StringName)
signal eternal_clicked(card_view: EternalCardView)

@export var eternal_id: StringName = &"ET_PHOENIX"
@export var eternal_name: String = "Phoenix (凤凰)"
@export var curse_name: String = "灰烬禁制"
@export var curse_desc: String = "所有席位禁止打出偶数牌"
@export var remaining_deck_count: int = 8
@export var max_deck_count: int = 8
@export var current_status: EternalState.Status = EternalState.Status.SLEEPING

var is_interactive: bool = true
var pulse_tween: Tween

@onready var bg_panel: Panel = $BgPanel
@onready var name_label: Label = $Margin/Content/NameLabel
@onready var deck_label: Label = $Margin/Content/DeckBox/DeckLabel
@onready var status_light: ColorRect = $Margin/Content/StatusBox/StatusLight
@onready var status_text: Label = $Margin/Content/StatusBox/StatusText
@onready var curse_summary_label: Label = $Margin/Content/CurseBox/CurseSummaryLabel
@onready var appease_btn: Button = $Margin/Content/AppeaseBtn
@onready var hover_popup: Panel = $HoverPopup
@onready var popup_curse_name: Label = $HoverPopup/Margin/VBox/CurseTitle
@onready var popup_curse_desc: Label = $HoverPopup/Margin/VBox/CurseDetail

func _ready() -> void:
	custom_minimum_size = Vector2(120, 170)
	size = Vector2(120, 170)
	mouse_filter = Control.MOUSE_FILTER_STOP
	
	hover_popup.visible = false
	ThemeStyles.apply_button_theme(appease_btn)
	
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	gui_input.connect(_on_gui_input)
	appease_btn.pressed.connect(_on_appease_pressed)
	
	_update_view()

func setup_from_state(et_state: EternalState) -> void:
	if et_state == null:
		return
	eternal_id = et_state.eternal_id
	eternal_name = et_state.eternal_name
	curse_name = et_state.curse_name
	curse_desc = et_state.curse_description
	remaining_deck_count = et_state.exclusive_deck.size()
	current_status = et_state.status
	_update_view()

func update_deck_count(count: int) -> void:
	remaining_deck_count = count
	if deck_label:
		deck_label.text = "专属牌: %d/%d" % [remaining_deck_count, max_deck_count]

func update_status(new_status: EternalState.Status) -> void:
	current_status = new_status
	_update_view()

func _update_view() -> void:
	if not is_inside_tree() or bg_panel == null:
		return
		
	name_label.text = eternal_name
	deck_label.text = "专属牌: %d/%d" % [remaining_deck_count, max_deck_count]
	popup_curse_name.text = "【%s】" % curse_name
	popup_curse_desc.text = curse_desc
	
	if pulse_tween and pulse_tween.is_valid():
		pulse_tween.kill()
		
	match current_status:
		EternalState.Status.SLEEPING:
			status_light.color = Color(0.4, 0.4, 0.4, 0.8) # 灰暗
			status_text.text = "沉睡中"
			status_text.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
			curse_summary_label.text = "诅咒封印中"
			curse_summary_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
			appease_btn.visible = false
		EternalState.Status.AWAKENED:
			status_light.color = Color(0.95, 0.2, 0.2, 1.0) # 警示红
			status_text.text = "诅咒激活"
			status_text.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
			curse_summary_label.text = curse_name
			curse_summary_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			appease_btn.visible = true
			appease_btn.text = "供奉1宝石"
			# 红光呼吸闪烁
			pulse_tween = create_tween().set_loops()
			pulse_tween.tween_property(status_light, "modulate:a", 0.3, 0.6)
			pulse_tween.tween_property(status_light, "modulate:a", 1.0, 0.6)
		EternalState.Status.PURIFIED:
			status_light.color = Color(0.1, 0.85, 0.45, 1.0) # 翡翠绿
			status_text.text = "已净化"
			status_text.add_theme_color_override("font_color", Color(0.2, 0.9, 0.5))
			curse_summary_label.text = "已安抚净化"
			curse_summary_label.add_theme_color_override("font_color", Color(0.3, 0.85, 0.5))
			appease_btn.visible = false
			
	_update_style()

func _update_style() -> void:
	if bg_panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.12, 0.15, 0.95)
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(2)
	
	match current_status:
		EternalState.Status.AWAKENED:
			sb.border_color = Color(0.95, 0.3, 0.3, 0.8)
			sb.shadow_color = Color(0.8, 0.1, 0.1, 0.4)
		EternalState.Status.PURIFIED:
			sb.border_color = Color(0.1, 0.85, 0.45, 0.6)
			sb.shadow_color = Color(0.1, 0.85, 0.45, 0.3)
		_:
			sb.border_color = ThemeStyles.COLOR_GOLD_ACCENT * 0.7
			sb.shadow_color = Color(0, 0, 0, 0.4)
			
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	bg_panel.add_theme_stylebox_override("panel", sb)

func _on_mouse_entered() -> void:
	hover_popup.visible = true

func _on_mouse_exited() -> void:
	# 如果鼠标离开卡牌，隐藏悬浮详情
	hover_popup.visible = false

func _on_gui_input(event: InputEvent) -> void:
	if not is_interactive:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		eternal_clicked.emit(self)

func _on_appease_pressed() -> void:
	appease_requested.emit(eternal_id)
