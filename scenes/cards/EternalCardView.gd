# 永恒者展示牌组件 (重构版: 居中巨幅图腾立绘、下半部 2x4 规则色块面板、同组同色、沉睡石化与 3D 觉醒翻面仪式)
# 严格依循 docs/designer/PRD_Task_73_Eternal_Card_And_Tips_Redesign.md 定本规范
class_name EternalCardView
extends Control

const TooltipData = preload("res://scripts/core/models/TooltipData.gd")
const EternalDatabase = preload("res://scripts/core/models/EternalDatabase.gd")

signal appease_requested(eternal_id: StringName)
signal eternal_clicked(card_view: EternalCardView)
signal inspect_requested(data: TooltipData)
signal inspect_canceled()

enum VisualState {
	SLEEPING_STONE,
	AWAKENED_FULL_COLOR,
	PURIFIED_GLORY
}

@export var eternal_id: StringName = &"ET_PHOENIX"
@export var eternal_name: String = "凤凰"
@export var curse_name: String = "灰烬禁制"
@export var curse_desc: String = "所有席位禁止打出偶数牌"
@export var remaining_deck_count: int = 8
@export var max_deck_count: int = 8
@export var current_status: EternalState.Status = EternalState.Status.SLEEPING

var is_interactive: bool = true
var is_revival_candidate: bool = false
var pulse_tween: Tween
var candidate_glow_tween: Tween
var flip_tween: Tween

# 节点引用 - 主界面
@onready var bg_panel: Panel = $BgPanel
@onready var content_box: VBoxContainer = $Margin/Content
@onready var header_hbox: HBoxContainer = $Margin/Content/HeaderHBox
@onready var name_label: Label = $Margin/Content/HeaderHBox/NameLabel
@onready var code_badge: Label = $Margin/Content/HeaderHBox/CodeBadge
@onready var portrait_box: CenterContainer = $Margin/Content/PortraitBox
@onready var aura_backdrop: Panel = $Margin/Content/PortraitBox/AuraBackdrop
@onready var portrait_icon: Label = $Margin/Content/PortraitBox/PortraitIcon
@onready var rule_footer_panel: PanelContainer = $Margin/Content/RuleFooterPanel
@onready var mini_chips_grid: GridContainer = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/MiniChipsGrid
@onready var curse_conce_slot: CenterContainer = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/CurseConceSlot
@onready var curse_view: VBoxContainer = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/CurseConceSlot/CurseView
@onready var curse_num_label: Label = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/CurseConceSlot/CurseView/CurseNumLabel
@onready var purged_view: VBoxContainer = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/CurseConceSlot/PurgedView
@onready var purged_icon_label: Label = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/CurseConceSlot/PurgedView/PurgedIconLabel

# 节点引用 - 向下兼容保留
@onready var deck_label: Label = $Margin/Content/DeckBox/DeckLabel
@onready var status_light: ColorRect = $Margin/Content/StatusBox/StatusLight
@onready var status_text: Label = $Margin/Content/StatusBox/StatusText
@onready var curse_summary_label: Label = $Margin/Content/CurseBox/CurseSummaryLabel
@onready var appease_btn: Button = $Margin/Content/AppeaseBtn
@onready var hover_popup: Panel = $HoverPopup
@onready var popup_curse_name: Label = $HoverPopup/Margin/VBox/CurseTitle
@onready var popup_curse_desc: Label = $HoverPopup/Margin/VBox/CurseDetail

func _ready() -> void:
	custom_minimum_size = ThemeStyles.CARD_SIZE_SLOT
	size = ThemeStyles.CARD_SIZE_SLOT
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pivot_offset = size * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	
	if hover_popup:
		hover_popup.visible = false
		hover_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if appease_btn:
		ThemeStyles.apply_button_theme(appease_btn)
	
	if not mouse_entered.is_connected(_on_mouse_entered):
		mouse_entered.connect(_on_mouse_entered)
	if not mouse_exited.is_connected(_on_mouse_exited):
		mouse_exited.connect(_on_mouse_exited)
	if not gui_input.is_connected(_on_gui_input):
		gui_input.connect(_on_gui_input)
	if appease_btn and not appease_btn.pressed.is_connected(_on_appease_pressed):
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

## 获取阵营基准色彩
func get_group_color() -> Color:
	var spec := EternalDatabase.get_eternal(eternal_id)
	var group: Variant = spec.get("group", EternalDatabase.GROUP_A)
	return EternalDatabase.get_group_color(group)

## 获取对应图腾符号
static func get_totem_icon(p_id: Variant) -> String:
	var sid: String = str(p_id).to_upper()
	match sid:
		"ET_PHOENIX", "A-1", "PHOENIX": return "🔥"
		"ET_MERMAID", "A-2", "MERMAID": return "🧜"
		"ET_KING", "A-3", "KING": return "👑"
		"ET_FAIRY", "A-4", "FAIRY": return "🧚"
		"ET_GHOST", "B-1", "GHOST": return "👻"
		"ET_SKELETON", "B-2", "SKELETON": return "💀"
		"ET_WITCH", "B-3", "WITCH": return "🧙"
		"ET_VAMPIRE", "B-4", "VAMPIRE": return "🧛"
		"ET_MEDUSA", "C-1", "MEDUSA": return "🐍"
		"ET_MINOTAUR", "C-2", "MINOTAUR": return "🐂"
		"ET_KRAKEN", "C-3", "KRAKEN": return "🐙"
		"ET_MUMMY", "C-4", "MUMMY": return "🧟"
		_: return "✦"

func update_deck_count(count: int) -> void:
	remaining_deck_count = count
	if deck_label:
		deck_label.text = "专属牌: %d/%d" % [remaining_deck_count, max_deck_count]

func update_status(new_status: EternalState.Status) -> void:
	current_status = new_status
	_update_view()

## 开启/关闭复苏候选金色流光高亮与交互状态
func set_revival_candidate(candidate: bool) -> void:
	is_revival_candidate = candidate
	if not is_inside_tree():
		return
		
	if candidate_glow_tween and candidate_glow_tween.is_valid():
		candidate_glow_tween.kill()
		
	if is_revival_candidate:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if status_text:
			status_text.text = "✦ 点击复苏 ✦"
			status_text.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
		if status_light:
			status_light.color = Color(1.0, 0.85, 0.2)
		
		# 金色高亮呼吸流光
		candidate_glow_tween = create_tween().set_loops()
		candidate_glow_tween.tween_property(self, "scale", Vector2(1.05, 1.05), 0.45).set_trans(Tween.TRANS_SINE)
		candidate_glow_tween.tween_property(self, "scale", Vector2(1.0, 1.0), 0.45).set_trans(Tween.TRANS_SINE)
	else:
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		scale = Vector2.ONE
		_update_view()
		
	_update_style()

## 3D Y 轴 180°觉醒翻面仪式动效 (PRD 第五节定本实现)
func play_revival_awakening_animation(target_pos: Vector2, on_complete: Callable = Callable()) -> void:
	if flip_tween and flip_tween.is_valid():
		flip_tween.kill()

	flip_tween = create_tween().set_parallel(false)
	
	# 1. 浮空蓄力微放大
	flip_tween.tween_property(self, "scale", Vector2(1.15, 1.15), 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	
	# 2. 绕 Y 轴水平翻转至 90° (Scale X 降为 0)
	flip_tween.tween_property(self, "scale:x", 0.0, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	
	# 3. 翻转中点：材质切换为全彩，解除石化灰度
	flip_tween.tween_callback(func():
		_set_visual_state(VisualState.AWAKENED_FULL_COLOR)
	)
	
	# 4. 继续翻转展开至 180° (Scale X 恢复至 1.15)
	flip_tween.tween_property(self, "scale:x", 1.15, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	
	# 5. 弧线飞向复苏槽位并砸下 (缩放与位移同步落地弹动)
	flip_tween.tween_property(self, "global_position", target_pos, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	flip_tween.parallel().tween_property(self, "scale", Vector2(1.0, 1.0), 0.24).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	
	# 6. 落地精准吸附、冲击波与回调
	flip_tween.tween_callback(func():
		global_position = target_pos
		scale = Vector2.ONE
		if on_complete.is_valid():
			on_complete.call()
	)

## 设置视觉形态：石化灰雕 vs 全彩觉醒
func _set_visual_state(state: VisualState) -> void:
	match state:
		VisualState.SLEEPING_STONE:
			modulate = Color(0.68, 0.70, 0.75, 0.92) # 冷石雕灰调
			if aura_backdrop:
				aura_backdrop.visible = false
		VisualState.AWAKENED_FULL_COLOR:
			modulate = Color.WHITE # 全彩饱和
			if aura_backdrop:
				aura_backdrop.visible = true
				var grp_color: Color = get_group_color()
				var aura_sb := StyleBoxFlat.new()
				aura_sb.bg_color = Color(grp_color.r, grp_color.g, grp_color.b, 0.18)
				aura_sb.set_corner_radius_all(34)
				aura_backdrop.add_theme_stylebox_override("panel", aura_sb)
		VisualState.PURIFIED_GLORY:
			modulate = Color(1.05, 1.05, 1.05, 1.0)
			if aura_backdrop:
				aura_backdrop.visible = true
				var aura_sb := StyleBoxFlat.new()
				aura_sb.bg_color = Color(0.1, 0.85, 0.45, 0.22)
				aura_sb.set_corner_radius_all(34)
				aura_backdrop.add_theme_stylebox_override("panel", aura_sb)

func _update_view() -> void:
	if not is_inside_tree() or bg_panel == null:
		return
	
	var spec := EternalDatabase.get_eternal(eternal_id)
	var grp_color: Color = get_group_color()
	
	# 1. 头部标题与编号徽章
	var d_name: String = spec.get("name", eternal_name)
	var d_code: String = spec.get("code", "A-1")
	name_label.text = d_name
	name_label.add_theme_color_override("font_color", grp_color)
	code_badge.text = d_code
	code_badge.add_theme_color_override("font_color", grp_color)
	
	# 2. 居中巨幅神明图腾立绘
	var totem := get_totem_icon(eternal_id)
	portrait_icon.text = totem
	
	# 3. 下半部 2x4 微缩色块点阵 (Mini Deck Chips)
	_build_mini_deck_chips(spec)
	
	# 4. 诅咒与解咒状态呈现
	_update_curse_consecration_slot(spec)
	
	# 5. 向下兼容老字段
	if deck_label:
		deck_label.text = "专属牌: %d/%d" % [remaining_deck_count, max_deck_count]
	if popup_curse_name:
		popup_curse_name.text = "【%s】" % spec.get("title", curse_name)
	if popup_curse_desc:
		popup_curse_desc.text = spec.get("curse_description", curse_desc)
	if curse_summary_label:
		curse_summary_label.text = spec.get("curse_rule", curse_name)
		curse_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	
	if pulse_tween and pulse_tween.is_valid():
		pulse_tween.kill()

	# 6. 状态流转与视觉更新
	match current_status:
		EternalState.Status.SLEEPING:
			_set_visual_state(VisualState.SLEEPING_STONE)
			if status_text:
				status_text.text = "沉睡中"
				status_text.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
			if status_light:
				status_light.color = Color(0.4, 0.4, 0.4, 0.8)
			if appease_btn:
				appease_btn.visible = false
		EternalState.Status.AWAKENED:
			_set_visual_state(VisualState.AWAKENED_FULL_COLOR)
			if status_text:
				status_text.text = "诅咒激活"
				status_text.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
			if status_light:
				status_light.color = Color(0.95, 0.2, 0.2, 1.0)
				pulse_tween = create_tween().set_loops()
				pulse_tween.tween_property(status_light, "modulate:a", 0.3, 0.6)
				pulse_tween.tween_property(status_light, "modulate:a", 1.0, 0.6)
			if appease_btn:
				appease_btn.visible = true
				appease_btn.text = "供奉1宝石"
		EternalState.Status.PURIFIED:
			_set_visual_state(VisualState.PURIFIED_GLORY)
			if status_text:
				status_text.text = "已净化"
				status_text.add_theme_color_override("font_color", Color(0.2, 0.9, 0.5))
			if status_light:
				status_light.color = Color(0.1, 0.85, 0.45, 1.0)
			if appease_btn:
				appease_btn.visible = false

	_update_style()

## 渲染卡牌下半部 2x4 微缩色块点阵 (Mini Deck Chips)
func _build_mini_deck_chips(spec: Dictionary) -> void:
	if mini_chips_grid == null:
		return
	
	for child in mini_chips_grid.get_children():
		mini_chips_grid.remove_child(child)
		child.free()
	
	var chips := EternalDatabase.get_deck_chips_data(spec.get("id", eternal_id))
	for chip in chips:
		var chip_panel := PanelContainer.new()
		chip_panel.custom_minimum_size = Vector2(12, 16)
		chip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(chip["color_hex"])
		sb.set_corner_radius_all(2)
		if chip["is_rare"]:
			sb.border_color = Color("#F59E0B")
			sb.set_border_width_all(1)
		elif chip["is_ability"]:
			sb.border_color = get_group_color()
			sb.set_border_width_all(1)
		chip_panel.add_theme_stylebox_override("panel", sb)
		
		var lbl := Label.new()
		var txt: String = chip["label"]
		if txt.begins_with("绿") or txt.begins_with("红") or txt.begins_with("蓝") or txt.begins_with("紫") or txt.begins_with("棕") or txt.begins_with("白"):
			txt = txt.substr(1)
		elif chip["is_rare"]:
			txt = "R"
		elif chip["is_ability"]:
			txt = "✦"
		lbl.text = txt
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 8)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		chip_panel.add_child(lbl)
		
		mini_chips_grid.add_child(chip_panel)

## 更新诅咒与解咒槽呈现
func _update_curse_consecration_slot(spec: Dictionary) -> void:
	if curse_conce_slot == null:
		return
	
	var icon_text: String = spec.get("curse_icon", "[ 1 ❌ ]")
	# 过滤括号
	icon_text = icon_text.replace("[", "").replace("]", "").strip_edges()
	curse_num_label.text = icon_text
	
	if current_status == EternalState.Status.PURIFIED:
		curse_view.visible = false
		purged_view.visible = true
		purged_icon_label.text = "💎✔"
	else:
		curse_view.visible = true
		purged_view.visible = false

func _update_style() -> void:
	if bg_panel == null:
		return
	var grp_color: Color = get_group_color()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.11, 0.14, 0.96)
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(2)
	
	if is_revival_candidate:
		# 金色高亮流光边框
		sb.border_color = Color(1.0, 0.85, 0.2, 1.0)
		sb.shadow_color = Color(1.0, 0.8, 0.1, 0.7)
		sb.shadow_size = 12
		sb.set_border_width_all(3)
	else:
		match current_status:
			EternalState.Status.AWAKENED:
				sb.border_color = Color(0.95, 0.3, 0.3, 0.9)
				sb.shadow_color = Color(0.8, 0.1, 0.1, 0.45)
			EternalState.Status.PURIFIED:
				sb.border_color = Color(0.1, 0.85, 0.45, 0.8)
				sb.shadow_color = Color(0.1, 0.85, 0.45, 0.35)
			_:
				# 沉睡状态：带有微弱阵营色边框
				sb.border_color = Color(grp_color.r * 0.5, grp_color.g * 0.5, grp_color.b * 0.5, 0.6)
				sb.shadow_color = Color(0, 0, 0, 0.5)
				
		sb.shadow_size = 6
		
	sb.shadow_offset = Vector2(0, 3)
	bg_panel.add_theme_stylebox_override("panel", sb)

func build_tooltip_data(state = null) -> TooltipData:
	var data := TooltipData.build_eternal_tooltip_data(String(eternal_id), state)
	data.source_node = self
	data.set_meta("is_eternal", true)
	data.set_meta("eternal_id", eternal_id)
	return data

func _on_mouse_entered() -> void:
	if is_revival_candidate:
		modulate = Color(1.15, 1.15, 1.15, 1.0)
	inspect_requested.emit(build_tooltip_data())

func _on_mouse_exited() -> void:
	if is_revival_candidate:
		modulate = Color.WHITE
	inspect_canceled.emit()

func _on_gui_input(event: InputEvent) -> void:
	if not is_interactive:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		eternal_clicked.emit(self)

func _on_appease_pressed() -> void:
	appease_requested.emit(eternal_id)
