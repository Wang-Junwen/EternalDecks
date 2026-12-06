# 永恒者展示牌组件 (统一场地未复苏灰雕态与复苏区全彩态、数字+UI 诅咒徽章、禁色精准配色、防圆角重叠布局)
# 严格依循 docs/designer/PRD_Task_73_Eternal_Card_And_Tips_Redesign.md & PRD_102_Eternal_Card_Revival_UI_Unification.md
class_name EternalCardView
extends Control

const GRAYSCALE_SHADER := preload("res://assets/shaders/grayscale_desaturate.gdshader")
const PORTRAIT_3D_DEPTH_SHADER := preload("res://assets/shaders/eternal_portrait_3d_depth.gdshader")

signal appease_requested(eternal_id: StringName)
signal eternal_clicked(card_view: EternalCardView)
signal inspect_requested(data: TooltipData)
signal inspect_canceled()

enum VisualState {
	SLEEPING_STONE,
	AWAKENED_FULL_COLOR,
	PURIFIED_GLORY
}

enum DisplayContext {
	FIELD_SLEEPING,   # 场地未复苏模式：图腾灰度、静态诅咒徽章
	REVIVAL_SHRINE    # 复苏区神座模式：图腾全彩、生效红光脉动、净化置灰
}

@export var eternal_id: StringName = &"ET_PHOENIX"
@export var eternal_name: String = ""
@export var curse_name: String = ""
@export var curse_desc: String = ""
@export var remaining_deck_count: int = 8
@export var max_deck_count: int = 8
@export var current_status: EternalState.Status = EternalState.Status.SLEEPING
@export var display_context: DisplayContext = DisplayContext.FIELD_SLEEPING

var is_interactive: bool = true
var is_revival_candidate: bool = false
var pulse_tween: Tween
var candidate_glow_tween: Tween
var flip_tween: Tween
var curse_glow_tween: Tween
var _purify_flash_tween: Tween
var _tween_group: TweenGroup = TweenGroup.new()
var _is_curse_triggered_alert: bool = false

var _portrait_grayscale_mat: ShaderMaterial = null
var _portrait_3d_depth_mat: ShaderMaterial = null
var _curse_grayscale_mat: ShaderMaterial = null
var _curse_glow_active: bool = false
var _curse_target_text: String = "1"
var _curse_target_color: Color = ThemeStyles.COLOR_CURSE_TEXT_NUMBER
var _craft_highlight_mode: String = ""
var _craft_select_glow_panel: Panel = null
var _craft_select_vfx_layer: Control = null
var _craft_select_vfx_tex: Texture2D = null
var _art_base_rect: TextureRect = null
var _art_frame_rect: TextureRect = null
var _art_portrait_rect: TextureRect = null
var _art_icon_rect: TextureRect = null
var _art_back_rect: TextureRect = null
var _shadow_panel: Panel = null
var is_face_down: bool = false
var art_overrides: Dictionary = {}

# 节点引用 - 主界面
@onready var bg_panel: Panel = $BgPanel
@onready var content_box: VBoxContainer = $Margin/Content
@onready var header_hbox: Control = $Margin/Content/HeaderHBox
@onready var name_label: Label = $Margin/Content/HeaderHBox/NameLabel
@onready var code_badge: Label = $Margin/Content/HeaderHBox/CodeBadge
@onready var portrait_box: CenterContainer = $Margin/Content/PortraitBox
@onready var portrait_center: Control = $Margin/Content/PortraitBox/PortraitCenter
@onready var aura_backdrop: Panel = $Margin/Content/PortraitBox/PortraitCenter/AuraBackdrop
@onready var portrait_icon: Label = $Margin/Content/PortraitBox/PortraitCenter/PortraitIcon
@onready var totem_icon_compat: Label = $Margin/Content/PortraitBox/PortraitCenter/TotemIcon
@onready var jewel_badge_compat: Label = $Margin/Content/PortraitBox/PortraitCenter/JewelBadge
@onready var rule_footer_panel: Panel = $Margin/Content/RuleFooterPanel
@onready var mini_chips_grid: GridContainer = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/MiniChipsGrid
@onready var curse_conce_slot: Control = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/CurseConceSlot
@onready var curse_badge_panel: Panel = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/CurseConceSlot/CurseBadgePanel
@onready var curse_target_label: Label = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/CurseConceSlot/CurseBadgePanel/BadgeMargin/BadgeHBox/CurseTargetLabel
@onready var curse_ban_label: Label = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/CurseConceSlot/CurseBadgePanel/BadgeMargin/BadgeHBox/CurseBanLabel
@onready var curse_view: VBoxContainer = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/CurseConceSlot/CurseView
@onready var curse_num_label: Label = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/CurseConceSlot/CurseView/CurseNumLabel
@onready var purged_view: VBoxContainer = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/CurseConceSlot/PurgedView
@onready var purged_icon_label: Label = $Margin/Content/RuleFooterPanel/FooterMargin/FooterHBox/CurseConceSlot/PurgedView/PurgedIconLabel
@onready var craft_hint_banner: PanelContainer = $CraftHintBanner
@onready var craft_hint_label: Label = $CraftHintBanner/CraftHintLabel
@onready var compat_eternal_name: Label = $CompatHidden/EternalName
@onready var compat_curse_label: Label = $CompatHidden/CurseLabel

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
	if eternal_name == "":
		eternal_name = tr(LocalizationKeys.UI_CARD_ETERNAL_DEFAULT_NAME)
	if curse_name == "":
		curse_name = tr(LocalizationKeys.UI_CARD_ETERNAL_DEFAULT_CURSE)
	if curse_desc == "":
		curse_desc = tr(LocalizationKeys.UI_CARD_ETERNAL_DEFAULT_CURSE_DESC)
	custom_minimum_size = ThemeStyles.CARD_SIZE_SLOT
	size = ThemeStyles.CARD_SIZE_SLOT
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pivot_offset = size * 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE if display_context == DisplayContext.REVIVAL_SHRINE else Control.MOUSE_FILTER_STOP
	clip_contents = true

	if hover_popup:
		hover_popup.visible = false
		hover_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var popup_sb := ThemeStyles.make_flat_style(ThemeStyles.COLOR_SURFACE_OBSIDIAN, ThemeStyles.with_alpha(ThemeStyles.COLOR_GOLD_ACCENT, 0.8), ThemeStyles.RADIUS_MD, 1)
		popup_sb.shadow_color = ThemeStyles.COLOR_SHADOW_PANEL_DARK
		popup_sb.shadow_size = 8
		hover_popup.add_theme_stylebox_override("panel", popup_sb)
	if rule_footer_panel:
		var footer_sb := ThemeStyles.make_flat_style(ThemeStyles.COLOR_SURFACE_OBSIDIAN, ThemeStyles.COLOR_BORDER_SUBTLE, ThemeStyles.RADIUS_SM, 1)
		footer_sb.set_content_margin_all(0.0)
		rule_footer_panel.add_theme_stylebox_override("panel", footer_sb)
	if popup_curse_name:
		popup_curse_name.add_theme_color_override("font_color", ThemeStyles.COLOR_HIGHLIGHT_SELECT)
	if popup_curse_desc:
		popup_curse_desc.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)
	if purged_icon_label:
		purged_icon_label.add_theme_color_override("font_color", ThemeStyles.COLOR_ETERNAL_PURIFIED_BDR)
	if deck_label:
		deck_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
	if curse_summary_label:
		curse_summary_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_MUTED)
	if appease_btn:
		appease_btn.text = tr(LocalizationKeys.UI_CARD_ETERNAL_APPEASE_BTN)
		ThemeStyles.apply_button_theme(appease_btn)
	if jewel_badge_compat:
		jewel_badge_compat.visible = false

	if not mouse_entered.is_connected(_on_mouse_entered):
		mouse_entered.connect(_on_mouse_entered)
	if not mouse_exited.is_connected(_on_mouse_exited):
		mouse_exited.connect(_on_mouse_exited)
	if not gui_input.is_connected(_on_gui_input):
		gui_input.connect(_on_gui_input)
	if appease_btn and not appease_btn.pressed.is_connected(_on_appease_pressed):
		appease_btn.pressed.connect(_on_appease_pressed)

	_update_view()

func _exit_tree() -> void:
	_tween_group.kill_all()
	pulse_tween = null
	candidate_glow_tween = null
	flip_tween = null
	curse_glow_tween = null
	_purify_flash_tween = null

func _kill_tween(tw: Tween) -> void:
	if tw != null and tw.is_valid():
		tw.kill()

func _is_sleeping_status(st: EternalState.Status = current_status) -> bool:
	return st == EternalState.Status.SLEEPING or st == EternalState.Status.UNREVIVED

func _is_awakened_status(st: EternalState.Status = current_status) -> bool:
	return st == EternalState.Status.AWAKENED or st == EternalState.Status.REVIVED

func _is_purified_status(st: EternalState.Status = current_status) -> bool:
	return st == EternalState.Status.PURIFIED

func _get_portrait_grayscale_material() -> ShaderMaterial:
	if _portrait_grayscale_mat == null:
		_portrait_grayscale_mat = ShaderMaterial.new()
		_portrait_grayscale_mat.shader = GRAYSCALE_SHADER
	_portrait_grayscale_mat.set_shader_parameter("desaturate", 1.0)
	_portrait_grayscale_mat.set_shader_parameter("brightness", 0.82)
	return _portrait_grayscale_mat

func _get_curse_grayscale_material() -> ShaderMaterial:
	if _curse_grayscale_mat == null:
		_curse_grayscale_mat = ShaderMaterial.new()
		_curse_grayscale_mat.shader = GRAYSCALE_SHADER
	_curse_grayscale_mat.set_shader_parameter("desaturate", 1.0)
	_curse_grayscale_mat.set_shader_parameter("brightness", 0.72)
	return _curse_grayscale_mat

## 设置显示上下文并刷新视图 (PRD #102)
func set_display_context(ctx: DisplayContext) -> void:
	display_context = ctx
	mouse_filter = Control.MOUSE_FILTER_IGNORE if ctx == DisplayContext.REVIVAL_SHRINE else Control.MOUSE_FILTER_STOP
	if is_inside_tree():
		_update_view()

## 查询当前图腾 Icon 是否处于灰度去饱和状态 (PRD #102)
func is_portrait_grayscale() -> bool:
	if portrait_icon == null:
		return false
	var mat := portrait_icon.material as ShaderMaterial
	if mat == null or mat.shader == null:
		return false
	var d: Variant = mat.get_shader_parameter("desaturate")
	return float(d if d != null else 0.0) >= 0.9

## 查询当前诅咒徽章是否处于生效发光状态 (PRD #102)
func is_curse_glow_active() -> bool:
	return _curse_glow_active and curse_glow_tween != null and curse_glow_tween.is_valid()

## 获取诅咒徽章槽节点 (PRD #102 & #98)
func get_curse_slot_node() -> Control:
	return curse_conce_slot

## 获取当前诅咒目标文字 (PRD #102)
func get_curse_target_text() -> String:
	if curse_target_label != null and curse_target_label.text != "":
		return curse_target_label.text
	return _curse_target_text

## 获取当前诅咒目标文字渲染色 (PRD #102)
func get_curse_target_color() -> Color:
	return _curse_target_color

## 播放诅咒被宝石净化置灰的瞬间过渡反馈 (由 #98 on_impact 触发)
func play_curse_purify_transition() -> void:
	current_status = EternalState.Status.PURIFIED
	_update_view()
	if curse_badge_panel == null or not is_inside_tree():
		return
	_tween_group.kill_tag(&"purify_flash")
	_purify_flash_tween = null
	curse_badge_panel.modulate = ThemeStyles.COLOR_FLASH_BADGE_PURIFY
	_purify_flash_tween = _tween_group.create_tween(curse_badge_panel, &"purify_flash")
	if _purify_flash_tween != null:
		var dur := 0.08 if _tween_group.is_reduce_motion() else 0.25
		_purify_flash_tween.tween_property(curse_badge_panel, "modulate", ThemeStyles.COLOR_SLATE_BADGE_DIM, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## 供奉选目标模式边框高亮与顶部悬浮提示条 (不覆写底部诅咒区)
func set_craft_highlight(mode: String) -> void:
	_craft_highlight_mode = mode
	if not is_inside_tree():
		return
	_update_craft_banner()
	_update_craft_outer_vfx()
	_update_style()
	_sync_compat_labels()

func _ensure_craft_outer_vfx() -> void:
	if _craft_select_glow_panel == null:
		_craft_select_glow_panel = Panel.new()
		_craft_select_glow_panel.name = "CraftSelectGlowPanel"
		_craft_select_glow_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_craft_select_glow_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_craft_select_glow_panel.offset_left = -3.0
		_craft_select_glow_panel.offset_top = -3.0
		_craft_select_glow_panel.offset_right = 3.0
		_craft_select_glow_panel.offset_bottom = 3.0
		_craft_select_glow_panel.z_index = 24
		_craft_select_glow_panel.visible = false
		add_child(_craft_select_glow_panel)
	if _craft_select_vfx_layer == null:
		_craft_select_vfx_layer = Control.new()
		_craft_select_vfx_layer.name = "CraftSelectVfxLayer"
		_craft_select_vfx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_craft_select_vfx_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_craft_select_vfx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_craft_select_vfx_layer.offset_left = -16.0
		_craft_select_vfx_layer.offset_top = -16.0
		_craft_select_vfx_layer.offset_right = 16.0
		_craft_select_vfx_layer.offset_bottom = 16.0
		_craft_select_vfx_layer.z_index = 25
		_craft_select_vfx_layer.visible = false
		_craft_select_vfx_layer.draw.connect(_on_craft_select_vfx_draw)
		add_child(_craft_select_vfx_layer)

func _on_craft_select_vfx_draw() -> void:
	if _craft_select_vfx_layer == null or _craft_select_vfx_tex == null:
		return
	ArtCatalog.draw_card_select_vfx(_craft_select_vfx_layer, _craft_select_vfx_tex, _craft_select_vfx_layer.size, 16.0)

func _update_craft_outer_vfx() -> void:
	_ensure_craft_outer_vfx()
	_tween_group.kill_tag(&"craft_pulse")
	if _craft_select_glow_panel != null:
		_craft_select_glow_panel.modulate = Color.WHITE
		_craft_select_glow_panel.scale = Vector2.ONE
	if craft_hint_banner != null:
		craft_hint_banner.modulate = Color.WHITE
		craft_hint_banner.scale = Vector2.ONE

	if _craft_highlight_mode == "" or _is_purified_status():
		if _craft_select_glow_panel != null:
			_craft_select_glow_panel.visible = false
		if _craft_select_vfx_layer != null:
			_craft_select_vfx_layer.visible = false
		return

	if _craft_highlight_mode == "selected":
		var glow_sb := StyleBoxFlat.new()
		glow_sb.bg_color = Color(1.0, 0.85, 0.2, 0.08)
		glow_sb.border_color = ThemeStyles.COLOR_ACTIVE_SEAT_GOLD
		glow_sb.set_border_width_all(3)
		glow_sb.set_corner_radius_all(8)
		glow_sb.shadow_color = Color(1.0, 0.84, 0.15, 0.92)
		glow_sb.shadow_size = 20
		_craft_select_glow_panel.add_theme_stylebox_override("panel", glow_sb)
		_craft_select_glow_panel.visible = true

		var sel_tex := ArtCatalog.load_texture(ArtCatalog.PATH_VFX_CARD_SELECT)
		_craft_select_vfx_tex = sel_tex
		_craft_select_vfx_layer.visible = (sel_tex != null)
		if _craft_select_vfx_layer.visible:
			_craft_select_vfx_layer.queue_redraw()
	elif _craft_highlight_mode == "call":
		var call_sb := StyleBoxFlat.new()
		call_sb.bg_color = Color(0.2, 1.0, 0.72, 0.08)
		call_sb.border_color = ThemeStyles.COLOR_CONSEC_HOLY_MINT
		call_sb.set_border_width_all(3)
		call_sb.set_corner_radius_all(8)
		call_sb.shadow_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_CONSEC_HOLY_MINT, 0.85)
		call_sb.shadow_size = 18
		_craft_select_glow_panel.add_theme_stylebox_override("panel", call_sb)
		_craft_select_glow_panel.visible = true
		_craft_select_vfx_layer.visible = false
		_start_craft_pulse_anim()
	elif _craft_highlight_mode == "candidate":
		var cand_sb := StyleBoxFlat.new()
		cand_sb.bg_color = Color(0.24, 0.88, 0.68, 0.06)
		cand_sb.border_color = ThemeStyles.COLOR_CRAFT_CAND_BORDER
		cand_sb.set_border_width_all(2)
		cand_sb.set_corner_radius_all(8)
		cand_sb.shadow_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_CRAFT_CAND_BORDER, 0.75)
		cand_sb.shadow_size = 14
		_craft_select_glow_panel.add_theme_stylebox_override("panel", cand_sb)
		_craft_select_glow_panel.visible = true
		_craft_select_vfx_layer.visible = false
		_start_craft_pulse_anim()
	else:
		_craft_select_glow_panel.visible = false
		_craft_select_vfx_layer.visible = false

func _start_craft_pulse_anim() -> void:
	if not is_inside_tree() or _tween_group.is_reduce_motion() or _craft_select_glow_panel == null:
		return
	var pulse_tw := _tween_group.create_tween(_craft_select_glow_panel, &"craft_pulse")
	if pulse_tw == null:
		return
	pulse_tw.set_loops()
	pulse_tw.tween_property(_craft_select_glow_panel, "modulate:a", 0.38, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if craft_hint_banner != null and craft_hint_banner.visible:
		craft_hint_banner.pivot_offset = craft_hint_banner.size * 0.5
		pulse_tw.parallel().tween_property(craft_hint_banner, "scale", Vector2(1.05, 1.05), 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pulse_tw.tween_property(_craft_select_glow_panel, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if craft_hint_banner != null and craft_hint_banner.visible:
		pulse_tw.parallel().tween_property(craft_hint_banner, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _update_craft_banner() -> void:
	if craft_hint_banner == null or craft_hint_label == null:
		return
	if _craft_highlight_mode == "" or _is_purified_status():
		craft_hint_banner.visible = false
		return

	craft_hint_banner.visible = true
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(ThemeStyles.RADIUS_SM)
	sb.set_border_width_all(1)
	sb.content_margin_left = 2.0
	sb.content_margin_right = 2.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0

	match _craft_highlight_mode:
		"call":
			sb.bg_color = ThemeStyles.COLOR_CRAFT_CALL_BG
			sb.border_color = ThemeStyles.COLOR_CONSEC_HOLY_MINT
			craft_hint_label.text = tr(LocalizationKeys.UI_CARD_ETERNAL_CONSECRATE_HINT)
			craft_hint_label.add_theme_color_override("font_color", ThemeStyles.COLOR_CONSEC_HOLY_MINT)
		"selected":
			sb.bg_color = Color(0.95, 0.76, 0.16, 0.96)
			sb.border_color = Color(1.0, 0.95, 0.65, 1.0)
			sb.set_border_width_all(2)
			craft_hint_banner.z_index = 28
			craft_hint_label.text = tr(LocalizationKeys.UI_CARD_ETERNAL_SELECTED_HINT)
			craft_hint_label.add_theme_color_override("font_color", Color(0.16, 0.10, 0.02, 1.0))
		"candidate":
			sb.bg_color = ThemeStyles.COLOR_CRAFT_CAND_BG
			sb.border_color = ThemeStyles.COLOR_CRAFT_CAND_BORDER
			craft_hint_label.text = tr(LocalizationKeys.UI_CARD_ETERNAL_SELECT_HINT)
			craft_hint_label.add_theme_color_override("font_color", ThemeStyles.COLOR_CRAFT_CAND_TEXT)
		_:
			craft_hint_banner.visible = false
			return

	craft_hint_banner.add_theme_stylebox_override("panel", sb)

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
	return ThemeStyles.get_group_color(group)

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
		deck_label.text = tr(LocalizationKeys.UI_CARD_ETERNAL_DECK_FMT) % [remaining_deck_count, max_deck_count]

func update_status(new_status: EternalState.Status) -> void:
	current_status = new_status
	_update_view()

## 开启/关闭复苏候选金色流光高亮与交互状态
func set_revival_candidate(candidate: bool) -> void:
	is_revival_candidate = candidate
	if not is_inside_tree():
		return

	_tween_group.kill_tag(&"candidate_glow")
	candidate_glow_tween = null

	if is_revival_candidate:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if status_text:
			status_text.text = tr(LocalizationKeys.UI_CARD_ETERNAL_REVIVAL_CANDIDATE)
			status_text.add_theme_color_override("font_color", ThemeStyles.COLOR_HIGHLIGHT_SELECT)
		if status_light:
			status_light.color = ThemeStyles.COLOR_SLOT_OCCUPIED_BORDER_L

		if not _tween_group.is_reduce_motion():
			candidate_glow_tween = _tween_group.create_tween(self, &"candidate_glow")
			if candidate_glow_tween != null:
				candidate_glow_tween.set_loops()
				candidate_glow_tween.tween_property(self, "scale", Vector2(1.05, 1.05), 0.45).set_trans(Tween.TRANS_SINE)
				candidate_glow_tween.tween_property(self, "scale", Vector2(1.0, 1.0), 0.45).set_trans(Tween.TRANS_SINE)
	else:
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		scale = Vector2.ONE
		_update_view()

	_update_style()

## 3D Y 轴 180°觉醒翻面仪式动效 (PRD 第五节定本实现)
func play_revival_awakening_animation(target_pos: Vector2, on_complete: Callable = Callable()) -> void:
	_tween_group.kill_tag(&"awakening_flip")
	flip_tween = null

	flip_tween = _tween_group.create_tween(self, &"awakening_flip")
	if flip_tween == null:
		_set_visual_state(VisualState.AWAKENED_FULL_COLOR)
		global_position = target_pos
		scale = Vector2.ONE
		if on_complete.is_valid():
			on_complete.call()
		return
	flip_tween.set_parallel(false)

	if _tween_group.is_reduce_motion():
		_set_visual_state(VisualState.AWAKENED_FULL_COLOR)
		flip_tween.tween_property(self, "global_position", target_pos, 0.08).set_trans(Tween.TRANS_SINE)
		flip_tween.tween_callback(func():
			global_position = target_pos
			scale = Vector2.ONE
			if on_complete.is_valid():
				on_complete.call()
		)
		return

	# 1. 浮空蓄力微放大
	flip_tween.tween_property(self, "scale", Vector2(1.15, 1.15), 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# 2. 绕 Y 轴水平翻转至 90° (Scale X 降为 0)
	flip_tween.tween_property(self, "scale:x", 0.0, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	# 3. 翻转中点：图腾材质从灰度切换为 null（全彩复苏），点亮阵营光环
	flip_tween.tween_callback(func():
		_set_visual_state(VisualState.AWAKENED_FULL_COLOR)
	)

	# 4. 继续翻转展开至 180° (Scale X 恢复至 1.15)
	flip_tween.tween_property(self, "scale:x", 1.15, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# 5. 弧线飞向复苏槽位并砸下 (缩放与位移同步落地弹动)
	flip_tween.tween_property(self, "global_position", target_pos, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	flip_tween.parallel().tween_property(self, "scale", Vector2(1.0, 1.0), 0.24).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

	# 6. 落地精准吸附、回调
	flip_tween.tween_callback(func():
		global_position = target_pos
		scale = Vector2.ONE
		if on_complete.is_valid():
			on_complete.call()
	)

## 设置视觉形态：仅图腾应用灰度着色器 vs 全彩觉醒（严禁污染牌库色块与禁色诅咒）
func _set_visual_state(state: VisualState) -> void:
	match state:
		VisualState.SLEEPING_STONE:
			modulate = ThemeStyles.COLOR_ETERNAL_SLEEP_MODULATE
			if portrait_icon:
				portrait_icon.material = _get_portrait_grayscale_material()
			if _art_portrait_rect:
				_art_portrait_rect.material = _get_portrait_art_grayscale_material()
			if aura_backdrop:
				aura_backdrop.visible = false
		VisualState.AWAKENED_FULL_COLOR:
			modulate = Color.WHITE
			if portrait_icon:
				portrait_icon.material = null
			if _art_portrait_rect:
				_art_portrait_rect.material = null
			if aura_backdrop:
				aura_backdrop.visible = true
				var has_portrait_art := _art_portrait_rect != null and _art_portrait_rect.visible
				var grp_color: Color = get_group_color()
				var aura_sb := StyleBoxFlat.new()
				if has_portrait_art:
					aura_sb.bg_color = Color(0, 0, 0, 0)
					aura_sb.border_color = Color(0, 0, 0, 0)
					aura_sb.shadow_color = Color(0, 0, 0, 0)
					aura_sb.shadow_size = 0
				else:
					aura_sb.bg_color = ThemeStyles.with_alpha(grp_color, 0.24)
					aura_sb.border_color = ThemeStyles.with_alpha(grp_color, 0.72)
					aura_sb.set_border_width_all(2)
					aura_sb.set_corner_radius_all(ThemeStyles.RADIUS_PILL)
					aura_sb.shadow_color = ThemeStyles.with_alpha(grp_color, 0.45)
					aura_sb.shadow_size = 8
				aura_backdrop.add_theme_stylebox_override("panel", aura_sb)
		VisualState.PURIFIED_GLORY:
			modulate = Color.WHITE
			if portrait_icon:
				portrait_icon.material = null
			if _art_portrait_rect:
				_art_portrait_rect.material = null
			if aura_backdrop:
				aura_backdrop.visible = true
				var has_portrait_art := _art_portrait_rect != null and _art_portrait_rect.visible
				var aura_sb := StyleBoxFlat.new()
				if has_portrait_art:
					aura_sb.bg_color = Color(0, 0, 0, 0)
					aura_sb.border_color = Color(0, 0, 0, 0)
					aura_sb.shadow_color = Color(0, 0, 0, 0)
					aura_sb.shadow_size = 0
				else:
					aura_sb.bg_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_ETERNAL_PURIFIED_BDR, 0.24)
					aura_sb.border_color = ThemeStyles.COLOR_ETERNAL_PURIFIED_BDR
					aura_sb.set_border_width_all(2)
					aura_sb.set_corner_radius_all(ThemeStyles.RADIUS_PILL)
					aura_sb.shadow_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_ETERNAL_PURIFIED_BDR, 0.45)
					aura_sb.shadow_size = 8
				aura_backdrop.add_theme_stylebox_override("panel", aura_sb)

## 设置永恒者美术要素覆盖（供美术测试沙盒热替换使用）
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

## 清除所有美术覆盖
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

	var spec := EternalDatabase.get_eternal(eternal_id)
	var et_def: EternalDefinition = EternalDatabase.get_eternal_def(eternal_id)
	var merged_art: Dictionary = {}
	if et_def != null:
		merged_art = et_def.to_art_overrides_dict()
	for k in art_overrides:
		merged_art[k] = art_overrides[k]
	var grp_color: Color = get_group_color()

	# 1. 头部标题与编号徽章（有卡框时采用象牙米白/日轮金 + 深炭墨描边 + 古典衬线字体）
	var d_name: String = String(merged_art.get(&"custom_title_text", spec.get("name", eternal_name)))
	var d_code: String = spec.get("code", "A-1")
	var has_art_frame := ArtCatalog.get_eternal_frame_texture() != null
	name_label.text = d_name
	code_badge.text = d_code
	if has_art_frame:
		name_label.add_theme_color_override("font_color", ThemeStyles.COLOR_MINERAL_IVORY)
		name_label.add_theme_font_override("font", ThemeStyles.get_serif_font_cn())
		name_label.add_theme_font_size_override("font_size", 11)
		code_badge.add_theme_color_override("font_color", ThemeStyles.COLOR_MINERAL_YELLOW)
		code_badge.add_theme_font_override("font", ThemeStyles.get_serif_font_display())
		code_badge.add_theme_font_size_override("font_size", 10)
	else:
		name_label.add_theme_color_override("font_color", grp_color)
		code_badge.add_theme_color_override("font_color", grp_color)

	# 2. 居中巨幅神明图腾立绘 (同步兼容 TotemIcon，保持 JewelBadge 强制隐藏)
	var totem := String(merged_art.get(&"custom_icon_text", get_totem_icon(eternal_id)))
	portrait_icon.text = totem
	_update_art_layers(merged_art)
	if totem_icon_compat:
		totem_icon_compat.text = totem
		totem_icon_compat.visible = false
	if jewel_badge_compat:
		jewel_badge_compat.visible = false

	# 3. 下半部 2x4 微缩色块点阵 (Mini Deck Chips)
	_build_mini_deck_chips(spec)

	# 4. 诅咒与解咒状态呈现
	_update_curse_consecration_slot(spec)
	if merged_art.has(&"custom_number_text"):
		var custom_num := String(merged_art[&"custom_number_text"])
		if curse_target_label != null:
			curse_target_label.text = custom_num
		if curse_num_label != null:
			curse_num_label.text = custom_num

	# 5. 向下兼容老字段
	if deck_label:
		deck_label.text = tr(LocalizationKeys.UI_CARD_ETERNAL_DECK_FMT) % [remaining_deck_count, max_deck_count]
	if popup_curse_name:
		var c_title: String = spec.get("title", curse_name if curse_name != "" else tr(LocalizationKeys.UI_CARD_ETERNAL_DEFAULT_CURSE))
		popup_curse_name.text = "【%s】" % c_title
	if popup_curse_desc:
		var desc_override: String = String(merged_art.get(&"custom_desc_text", ""))
		popup_curse_desc.text = desc_override if desc_override != "" else spec.get("curse_description", curse_desc if curse_desc != "" else tr(LocalizationKeys.UI_CARD_ETERNAL_DEFAULT_CURSE_DESC))
	if curse_summary_label:
		var summary_override: String = String(merged_art.get(&"custom_desc_text", ""))
		curse_summary_label.text = summary_override if summary_override != "" else spec.get("curse_rule", curse_name if curse_name != "" else tr(LocalizationKeys.UI_CARD_ETERNAL_DEFAULT_CURSE))
		curse_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_kill_tween(pulse_tween)

	# 6. 状态流转与视觉更新
	if _is_sleeping_status():
		_set_visual_state(VisualState.SLEEPING_STONE)
		if status_text:
			status_text.text = tr(LocalizationKeys.UI_CARD_ETERNAL_STATUS_SLEEPING)
			status_text.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
		if status_light:
			status_light.color = ThemeStyles.COLOR_SLATE_MUTED_ICON
		if appease_btn:
			appease_btn.visible = false
	elif _is_purified_status():
		_set_visual_state(VisualState.PURIFIED_GLORY)
		if status_text:
			status_text.text = tr(LocalizationKeys.UI_CARD_ETERNAL_STATUS_PURIFIED)
			status_text.add_theme_color_override("font_color", ThemeStyles.COLOR_STATUS_SUCCESS)
		if status_light:
			status_light.color = ThemeStyles.COLOR_STATUS_SUCCESS
		if appease_btn:
			appease_btn.visible = false
	else:
		_set_visual_state(VisualState.AWAKENED_FULL_COLOR)
		if status_text:
			status_text.text = tr(LocalizationKeys.UI_CARD_ETERNAL_STATUS_CURSE_ACTIVE)
			status_text.add_theme_color_override("font_color", ThemeStyles.COLOR_CURSE_TEXT_RED)
		if status_light:
			_tween_group.kill_tag(&"status_pulse")
			pulse_tween = null
			status_light.color = ThemeStyles.COLOR_ETERNAL_CURSE_ACTIVE_BDR
			status_light.modulate.a = 1.0
			if is_inside_tree() and not _tween_group.is_reduce_motion():
				pulse_tween = _tween_group.create_tween(status_light, &"status_pulse")
				if pulse_tween != null:
					pulse_tween.set_loops()
					pulse_tween.tween_property(status_light, "modulate:a", 0.3, 0.6)
					pulse_tween.tween_property(status_light, "modulate:a", 1.0, 0.6)
		if appease_btn:
			appease_btn.visible = false

	_update_craft_banner()
	_update_craft_outer_vfx()
	_sync_compat_labels(spec)
	_update_style()

func _sync_compat_labels(spec: Dictionary = {}) -> void:
	if spec.is_empty():
		spec = EternalDatabase.get_eternal(eternal_id)
	var c_name: String = spec.get("curse_name", curse_name)
	if c_name == "":
		c_name = curse_name
	var c_desc: String = spec.get("curse_description", curse_desc)

	if compat_eternal_name:
		if _is_purified_status():
			compat_eternal_name.text = tr(LocalizationKeys.UI_CARD_ETERNAL_COMPAT_PURIFIED)
		elif _craft_highlight_mode == "call":
			compat_eternal_name.text = tr(LocalizationKeys.UI_CARD_ETERNAL_COMPAT_CALL)
		elif _craft_highlight_mode == "selected":
			compat_eternal_name.text = tr(LocalizationKeys.UI_CARD_ETERNAL_COMPAT_SELECTED)
		elif _craft_highlight_mode == "candidate":
			compat_eternal_name.text = tr(LocalizationKeys.UI_CARD_ETERNAL_COMPAT_CANDIDATE)
		else:
			compat_eternal_name.text = "▲ %s" % c_name

	if compat_curse_label:
		if _is_purified_status():
			compat_curse_label.text = tr(LocalizationKeys.UI_CARD_ETERNAL_COMPAT_CURSE_CLEAR)
		else:
			compat_curse_label.text = c_desc

## 渲染卡牌下半部 2x4 微缩色块点阵 (Mini Deck Chips)
func _build_mini_deck_chips(spec: Dictionary) -> void:
	if mini_chips_grid == null:
		return

	for child in mini_chips_grid.get_children():
		mini_chips_grid.remove_child(child)
		child.free()

	var chips := EternalDatabase.get_deck_chips_data(spec.get("id", eternal_id))
	var has_art_frame := ArtCatalog.get_eternal_frame_texture() != null
	mini_chips_grid.add_theme_constant_override("h_separation", 2)
	mini_chips_grid.add_theme_constant_override("v_separation", 2 if has_art_frame else 2)
	mini_chips_grid.custom_minimum_size = Vector2(46, 24) if has_art_frame else Vector2(50, 34)
	for chip in chips:
		var chip_panel := Panel.new()
		var chip_sz := Vector2(10, 11) if has_art_frame else Vector2(11, 16)
		chip_panel.custom_minimum_size = chip_sz
		chip_panel.size = chip_sz
		chip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var sb := StyleBoxFlat.new()
		var sec_hex: String = String(chip.get("secondary_color_hex", ""))
		var is_dual_chip := not sec_hex.is_empty()
		sb.bg_color = Color(chip["color_hex"])
		sb.set_corner_radius_all(2)
		sb.border_color = ThemeStyles.COLOR_MINERAL_INK
		sb.set_border_width_all(1)
		sb.content_margin_left = 0.0
		sb.content_margin_top = 0.0
		sb.content_margin_right = 0.0
		sb.content_margin_bottom = 0.0
		if chip["is_rare"]:
			sb.border_color = ThemeStyles.COLOR_ACCENT_AMBER
			sb.set_border_width_all(1)
		elif chip["is_ability"]:
			sb.border_color = ThemeStyles.COLOR_MINERAL_GOLD
			sb.set_border_width_all(1)
		chip_panel.add_theme_stylebox_override("panel", sb)

		if is_dual_chip:
			chip_panel.clip_contents = true
			var dual_fill := Control.new()
			dual_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dual_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			var col_a := Color(chip["color_hex"])
			var col_b := Color(sec_hex)
			dual_fill.draw.connect(func() -> void:
				var sz := dual_fill.size
				var pad := 1.0
				var p_tl := Vector2(pad, pad)
				var p_tr := Vector2(sz.x - pad, pad)
				var p_bl := Vector2(pad, sz.y - pad)
				var p_br := Vector2(sz.x - pad, sz.y - pad)
				dual_fill.draw_colored_polygon(PackedVector2Array([p_tl, p_tr, p_bl]), col_a)
				dual_fill.draw_colored_polygon(PackedVector2Array([p_tr, p_br, p_bl]), col_b)
			)
			chip_panel.add_child(dual_fill)

		var lbl := Label.new()
		var txt: String = chip["label"]
		if txt.begins_with("绿") or txt.begins_with("红") or txt.begins_with("蓝") or txt.begins_with("黄") or txt.begins_with("紫") or txt.begins_with("棕") or txt.begins_with("白"):
			txt = txt.substr(1)
		elif chip["is_rare"]:
			txt = "R"
		elif chip["is_ability"]:
			txt = "✦"
		lbl.text = txt
		lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.clip_text = true
		lbl.add_theme_font_size_override("font_size", 9 if has_art_frame else ThemeStyles.FONT_SIZE_MICRO)
		if has_art_frame:
			lbl.add_theme_font_override("font", ThemeStyles.get_serif_font_display())
		lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_MINERAL_IVORY)
		if is_dual_chip:
			lbl.add_theme_color_override("font_outline_color", ThemeStyles.COLOR_MINERAL_INK)
			lbl.add_theme_constant_override("outline_size", 1)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip_panel.add_child(lbl)

		mini_chips_grid.add_child(chip_panel)

## 解析全 12 位永恒者诅咒徽章显示文本与精准荧光色板 (PRD 2.4)
func _resolve_curse_badge_data(spec: Dictionary) -> Dictionary:
	if spec.is_empty():
		return {
			"text": "1",
			"color": ThemeStyles.COLOR_CURSE_TEXT_NUMBER,
			"font_size": ThemeStyles.FONT_SIZE_CAPTION
		}

	if bool(spec.get("forbid_rare_cards", false)):
		return {
			"text": "R",
			"color": ThemeStyles.get_curse_target_color(CardDefinition.CardColor.NONE, true),
			"font_size": ThemeStyles.FONT_SIZE_CAPTION
		}

	var f_colors: Array = spec.get("forbidden_colors", [])
	if not f_colors.is_empty():
		var col_enum: CardDefinition.CardColor = f_colors[0] as CardDefinition.CardColor
		return {
			"text": ThemeStyles.get_suit_name_cn(col_enum),
			"color": ThemeStyles.get_curse_target_color(col_enum, false),
			"font_size": ThemeStyles.FONT_SIZE_CAPTION
		}

	var f_nums: Array = spec.get("forbidden_numbers", [])
	if not f_nums.is_empty():
		var parts: PackedStringArray = []
		for n in f_nums:
			parts.append(str(int(n)))
		return {
			"text": "·".join(parts),
			"color": ThemeStyles.get_curse_target_color(CardDefinition.CardColor.NONE, false),
			"font_size": ThemeStyles.FONT_SIZE_MICRO if f_nums.size() > 1 else ThemeStyles.FONT_SIZE_CAPTION
		}

	return {
		"text": "!",
		"color": ThemeStyles.COLOR_CURSE_TEXT_NUMBER,
		"font_size": ThemeStyles.FONT_SIZE_CAPTION
	}

## 更新诅咒与解咒槽三态呈现与生效红光脉动 / 净化置灰 (PRD 2.3 & 2.4)
func _update_curse_consecration_slot(spec: Dictionary) -> void:
	if curse_conce_slot == null:
		return

	var badge_data := _resolve_curse_badge_data(spec)
	_curse_target_text = badge_data["text"]
	_curse_target_color = badge_data["color"]

	var f_colors: Array = spec.get("forbidden_colors", [])
	var has_color_curse := not f_colors.is_empty()
	if curse_target_label:
		curse_target_label.text = "" if has_color_curse else _curse_target_text
		curse_target_label.visible = true
		curse_target_label.add_theme_font_size_override("font_size", int(badge_data["font_size"]))
		var has_art_frame := ArtCatalog.get_eternal_frame_texture() != null
		var is_num_curse := _curse_target_color == ThemeStyles.COLOR_CURSE_TEXT_NUMBER
		if has_art_frame:
			curse_target_label.add_theme_font_override("font", ThemeStyles.get_serif_font_display())
		if has_art_frame and is_num_curse:
			curse_target_label.add_theme_color_override("font_color", ThemeStyles.COLOR_MINERAL_INK)
		else:
			curse_target_label.add_theme_color_override("font_color", _curse_target_color)

	# 禁止颜色色块 + C 组双色附带禁令斜切色块（如美杜莎: 红 + 红绿；米诺陶: 蓝 + 蓝黄；克拉肯: 绿 + 红绿）
	var et_key := String(spec.get("id", eternal_id)).to_upper()
	var is_rg_curse := (et_key == "ET_MEDUSA" or et_key == "ET_KRAKEN" or bool(spec.get("forbid_red_green_dual", false)))
	var is_by_curse := (et_key == "ET_MINOTAUR" or et_key == "ET_MUMMY" or bool(spec.get("forbid_blue_yellow_dual", false)))
	var has_dual_curse := is_rg_curse or is_by_curse
	var badge_hbox := curse_target_label.get_parent() as HBoxContainer if curse_target_label != null else null
	if curse_view != null:
		var legacy_dual := curse_view.get_node_or_null("ArtDualCurseChip")
		if legacy_dual != null:
			legacy_dual.queue_free()
	if badge_hbox != null:
		badge_hbox.add_theme_constant_override("separation", 2)
		var single_chip := badge_hbox.get_node_or_null("ArtSingleColorCurseChip") as Control
		if has_color_curse:
			var col_enum: CardDefinition.CardColor = f_colors[0] as CardDefinition.CardColor
			var single_col := Color(EternalDatabase._get_color_hex(col_enum, false, false))
			if single_chip == null:
				single_chip = Control.new()
				single_chip.name = "ArtSingleColorCurseChip"
				single_chip.custom_minimum_size = Vector2(10, 12)
				single_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				single_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
				badge_hbox.add_child(single_chip)
				if curse_ban_label != null and curse_ban_label.get_parent() == badge_hbox:
					badge_hbox.move_child(single_chip, curse_ban_label.get_index())
			for conn in single_chip.draw.get_connections():
				single_chip.draw.disconnect(conn.callable)
			single_chip.draw.connect(func() -> void:
				var sz := single_chip.size
				single_chip.draw_rect(Rect2(Vector2.ZERO, sz), single_col, true)
				single_chip.draw_rect(Rect2(Vector2.ZERO, sz), ThemeStyles.COLOR_MINERAL_INK, false, 1.0)
			)
			single_chip.visible = true
			single_chip.queue_redraw()
		elif single_chip != null:
			single_chip.visible = false

		var dual_chip := badge_hbox.get_node_or_null("ArtDualCurseChip") as Control
		if has_dual_curse:
			if dual_chip == null:
				dual_chip = Control.new()
				dual_chip.name = "ArtDualCurseChip"
				dual_chip.custom_minimum_size = Vector2(10, 12)
				dual_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				dual_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
				badge_hbox.add_child(dual_chip)
				if curse_ban_label != null and curse_ban_label.get_parent() == badge_hbox:
					badge_hbox.move_child(dual_chip, curse_ban_label.get_index())
			for conn in dual_chip.draw.get_connections():
				dual_chip.draw.disconnect(conn.callable)
			var c_left := Color(EternalDatabase.SUIT_HEX_RED if is_rg_curse else EternalDatabase.SUIT_HEX_BLUE)
			var c_right := Color(EternalDatabase.SUIT_HEX_GREEN if is_rg_curse else EternalDatabase.SUIT_HEX_YELLOW)
			dual_chip.draw.connect(func() -> void:
				var sz := dual_chip.size
				dual_chip.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(sz.x, 0), Vector2(0, sz.y)]), c_left)
				dual_chip.draw_colored_polygon(PackedVector2Array([Vector2(sz.x, 0), sz, Vector2(0, sz.y)]), c_right)
				dual_chip.draw_rect(Rect2(Vector2.ZERO, sz), ThemeStyles.COLOR_MINERAL_INK, false, 1.0)
			)
			dual_chip.visible = true
			dual_chip.queue_redraw()
		elif dual_chip != null:
			dual_chip.visible = false

	if curse_ban_label:
		curse_ban_label.text = "✖"
		curse_ban_label.visible = true
		curse_ban_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_MICRO)
		var ban_tex := ArtCatalog.load_texture(ArtCatalog.PATH_ICON_CURSE_BAN)
		var ban_icon_rect := curse_ban_label.get_node_or_null("ArtCurseBanIcon") as TextureRect
		if ban_icon_rect == null and ban_tex != null:
			ban_icon_rect = TextureRect.new()
			ban_icon_rect.name = "ArtCurseBanIcon"
			ban_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ban_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ban_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ban_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			ban_icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			curse_ban_label.add_child(ban_icon_rect)
		if ban_icon_rect != null:
			ban_icon_rect.texture = ban_tex
			ban_icon_rect.visible = ban_tex != null
		curse_ban_label.add_theme_color_override("font_color", ThemeStyles.COLOR_CURSE_BAN_ICON)
		curse_ban_label.self_modulate = Color(1, 1, 1, 0.0) if ban_tex != null else Color.WHITE

	if curse_num_label:
		curse_num_label.text = "%s ❌" % _curse_target_text

	_tween_group.kill_tag(&"curse_glow")
	_tween_group.kill_tag(&"curse_alert")
	_tween_group.kill_tag(&"purify_flash")
	curse_glow_tween = null
	_purify_flash_tween = null
	_curse_glow_active = false

	if curse_badge_panel == null:
		return

	var has_art_frame_badge := ArtCatalog.get_eternal_frame_texture() != null
	if has_art_frame_badge:
		var badge_w := 46.0 if (has_color_curse and has_dual_curse) else (40.0 if has_dual_curse else 32.0)
		curse_conce_slot.custom_minimum_size = Vector2(badge_w, 24)
		curse_badge_panel.custom_minimum_size = Vector2(badge_w, 24)
		curse_badge_panel.offset_left = -badge_w * 0.5
		curse_badge_panel.offset_top = -12.0
		curse_badge_panel.offset_right = badge_w * 0.5
		curse_badge_panel.offset_bottom = 12.0
	curse_badge_panel.visible = true
	curse_badge_panel.pivot_offset = curse_badge_panel.size * 0.5 if curse_badge_panel.size.x > 0.0 else Vector2(16.0, 12.0)

	var badge_sb := StyleBoxFlat.new()
	badge_sb.set_corner_radius_all(ThemeStyles.RADIUS_SM)
	badge_sb.content_margin_left = 0.0
	badge_sb.content_margin_top = 0.0
	badge_sb.content_margin_right = 0.0
	badge_sb.content_margin_bottom = 0.0

	if _is_purified_status():
		# 3. 宝石净化已解除 (PURIFIED)：置灰失活态 + 柔和 ✦✔ 标记，严禁显示 💎
		badge_sb.bg_color = ThemeStyles.COLOR_SLOT_EMPTY_BG
		badge_sb.border_color = ThemeStyles.COLOR_SLOT_EMPTY_BORDER
		badge_sb.set_border_width_all(1)
		badge_sb.shadow_size = 0
		curse_badge_panel.add_theme_stylebox_override("panel", badge_sb)
		curse_badge_panel.material = _get_curse_grayscale_material()
		curse_badge_panel.modulate = ThemeStyles.COLOR_SLATE_BADGE_DIM
		curse_badge_panel.self_modulate = Color.WHITE
		curse_badge_panel.scale = Vector2.ONE

		if curse_view:
			curse_view.visible = false
		if purged_view:
			purged_view.visible = true
		if purged_icon_label:
			purged_icon_label.text = "✦✔"
	elif _is_awakened_status() and display_context == DisplayContext.REVIVAL_SHRINE:
		# 2. 诅咒生效中 (AWAKENED，复苏区)：融入暖象牙米白纸面，极轻朱砂红 10% 底衬 + 1px 朱砂红细边
		badge_sb.bg_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_MINERAL_RED, 0.10) if has_art_frame_badge else ThemeStyles.COLOR_ETERNAL_CURSE_ACTIVE_BG
		badge_sb.border_color = ThemeStyles.COLOR_MINERAL_RED if has_art_frame_badge else ThemeStyles.COLOR_ETERNAL_CURSE_ACTIVE_BDR
		badge_sb.set_border_width_all(1 if has_art_frame_badge else 2)
		badge_sb.set_corner_radius_all(3)
		badge_sb.shadow_size = 0
		curse_badge_panel.add_theme_stylebox_override("panel", badge_sb)
		curse_badge_panel.material = null
		curse_badge_panel.modulate = Color.WHITE
		curse_badge_panel.self_modulate = Color.WHITE
		curse_badge_panel.scale = Vector2.ONE

		if curse_view:
			curse_view.visible = true
		if purged_view:
			purged_view.visible = false

		if _is_curse_triggered_alert:
			_apply_curse_triggered_alert_fx(has_art_frame_badge)
		else:
			curse_badge_panel.z_index = 0
			_curse_glow_active = true
			if is_inside_tree() and not _tween_group.is_reduce_motion():
				curse_glow_tween = _tween_group.create_tween(curse_badge_panel, &"curse_glow")
				if curse_glow_tween != null:
					curse_glow_tween.set_loops()
					curse_glow_tween.set_parallel(true)
					curse_glow_tween.tween_property(curse_badge_panel, "self_modulate", ThemeStyles.COLOR_MODULATE_CURSE_PEAK, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
					curse_glow_tween.tween_property(curse_badge_panel, "scale", Vector2(1.06, 1.06), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
					curse_glow_tween.chain().set_parallel(true)
					curse_glow_tween.tween_property(curse_badge_panel, "self_modulate", Color.WHITE, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
					curse_glow_tween.tween_property(curse_badge_panel, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		_is_curse_triggered_alert = false
		if curse_badge_panel != null:
			curse_badge_panel.z_index = 0
		# 1. 沉睡未生效 (SLEEPING，场地或静态上下文)：融入米白纸面的极轻复古哑金细线框
		badge_sb.bg_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_MINERAL_RED, 0.06) if has_art_frame_badge else ThemeStyles.COLOR_SURFACE_OBSIDIAN
		badge_sb.border_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_MINERAL_GOLD, 0.85) if has_art_frame_badge else ThemeStyles.COLOR_MINERAL_INK
		badge_sb.set_border_width_all(1)
		badge_sb.set_corner_radius_all(3)
		badge_sb.shadow_size = 0
		curse_badge_panel.add_theme_stylebox_override("panel", badge_sb)
		curse_badge_panel.material = null
		curse_badge_panel.modulate = Color.WHITE
		curse_badge_panel.self_modulate = Color.WHITE
		curse_badge_panel.scale = Vector2.ONE

		if curse_view:
			curse_view.visible = true
		if purged_view:
			purged_view.visible = false

func set_curse_triggered_alert(active: bool) -> void:
	var effective: bool = active and _is_awakened_status() and (not _is_purified_status()) and display_context == DisplayContext.REVIVAL_SHRINE
	if _is_curse_triggered_alert == effective:
		return
	_is_curse_triggered_alert = effective
	_update_view()

func _apply_curse_triggered_alert_fx(has_art_frame_badge: bool) -> void:
	if curse_badge_panel == null or not is_instance_valid(curse_badge_panel):
		return
	_tween_group.kill_tag(&"curse_glow")
	_tween_group.kill_tag(&"curse_alert")
	var alert_sb := StyleBoxFlat.new()
	alert_sb.bg_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_MINERAL_RED, 0.34 if has_art_frame_badge else 0.75)
	alert_sb.border_color = ThemeStyles.COLOR_MINERAL_RED
	alert_sb.set_border_width_all(2)
	alert_sb.set_corner_radius_all(4)
	alert_sb.shadow_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_MINERAL_RED, 0.85)
	alert_sb.shadow_size = 10
	curse_badge_panel.add_theme_stylebox_override("panel", alert_sb)
	curse_badge_panel.z_index = 26
	curse_badge_panel.pivot_offset = curse_badge_panel.size * 0.5 if curse_badge_panel.size.x > 0.0 else Vector2(16.0, 12.0)

	if not is_inside_tree() or _tween_group.is_reduce_motion():
		curse_badge_panel.scale = Vector2(1.30, 1.30)
		curse_badge_panel.self_modulate = Color(1.25, 1.02, 1.02, 1.0)
		return

	var tw := _tween_group.create_tween(curse_badge_panel, &"curse_alert")
	if tw != null:
		tw.set_loops()
		tw.tween_property(curse_badge_panel, "scale", Vector2(1.36, 1.36), 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_property(curse_badge_panel, "self_modulate", Color(1.35, 1.05, 1.05, 1.0), 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(curse_badge_panel, "scale", Vector2(1.22, 1.22), 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_property(curse_badge_panel, "self_modulate", Color(1.08, 0.96, 0.96, 1.0), 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _update_style() -> void:
	if bg_panel == null:
		return
	var grp_color: Color = get_group_color()
	var sb := StyleBoxFlat.new()
	sb.bg_color = ThemeStyles.COLOR_ETERNAL_DARK_PANEL
	sb.set_corner_radius_all(ThemeStyles.RADIUS_MD)
	sb.set_border_width_all(2)

	if is_revival_candidate:
		# 场地复苏候选：金色高亮流光边框
		sb.border_color = ThemeStyles.COLOR_SLOT_OCCUPIED_BORDER_L
		sb.shadow_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_SLOT_OCCUPIED_BORDER_L, 0.7)
		sb.shadow_size = 12
		sb.set_border_width_all(3)
	elif _craft_highlight_mode == "call" and not _is_purified_status():
		sb.bg_color = ThemeStyles.COLOR_CRAFT_CALL_CARD_BG
		sb.border_color = ThemeStyles.COLOR_CONSEC_HOLY_MINT
		sb.shadow_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_CONSEC_HOLY_MINT, 0.75)
		sb.shadow_size = 12
		sb.set_border_width_all(3)
	elif _craft_highlight_mode == "selected" and not _is_purified_status():
		sb.bg_color = ThemeStyles.COLOR_CRAFT_SEL_CARD_BG
		sb.border_color = ThemeStyles.COLOR_ACTIVE_SEAT_GOLD
		sb.shadow_color = ThemeStyles.COLOR_SLOT_OCCUPIED_SHADOW_L
		sb.shadow_size = 8
		sb.set_border_width_all(3)
	elif _craft_highlight_mode == "candidate" and not _is_purified_status():
		sb.bg_color = ThemeStyles.COLOR_CRAFT_CAND_CARD_BG
		sb.border_color = ThemeStyles.COLOR_CRAFT_CAND_BORDER
		sb.shadow_color = ThemeStyles.with_alpha(ThemeStyles.COLOR_RECIPE_FORGE_AMBER, 0.25)
		sb.shadow_size = 4
		sb.set_border_width_all(2)
	elif _is_awakened_status():
		sb.bg_color = Color(grp_color.r * 0.18 + 0.08, grp_color.g * 0.12 + 0.06, grp_color.b * 0.18 + 0.08, 0.97)
		sb.border_color = ThemeStyles.COLOR_MINERAL_RED
		sb.shadow_color = Color(0, 0, 0, 0.40)
		sb.shadow_size = 6
	elif _is_purified_status():
		sb.bg_color = ThemeStyles.COLOR_ETERNAL_PURIFIED_BG
		sb.border_color = ThemeStyles.COLOR_ETERNAL_PURIFIED_BDR
		sb.shadow_color = Color(0, 0, 0, 0.40)
		sb.shadow_size = 6
	else:
		# 沉睡状态：带有微弱阵营色边框与实体卡投影
		sb.border_color = Color(grp_color.r * 0.5, grp_color.g * 0.5, grp_color.b * 0.5, 0.6)
		sb.shadow_color = Color(0, 0, 0, 0.40)
		sb.shadow_size = 6

	sb.set_corner_radius_all(5)
	sb.shadow_offset = Vector2(0, 4)
	bg_panel.add_theme_stylebox_override("panel", sb)

func build_tooltip_data(state = null) -> TooltipData:
	var data := TooltipData.build_eternal_tooltip_data(String(eternal_id), state)
	data.source_node = self
	data.set_meta("is_eternal", true)
	data.set_meta("eternal_id", eternal_id)
	return data

func _on_mouse_entered() -> void:
	if display_context == DisplayContext.REVIVAL_SHRINE:
		return
	if is_revival_candidate:
		modulate = ThemeStyles.COLOR_PULSE_LEGAL
	inspect_requested.emit(build_tooltip_data())

func _on_mouse_exited() -> void:
	if display_context == DisplayContext.REVIVAL_SHRINE:
		return
	if is_revival_candidate:
		modulate = ThemeStyles.COLOR_ETERNAL_SLEEP_MODULATE if _is_sleeping_status() else Color.WHITE
	inspect_canceled.emit()

func _on_gui_input(event: InputEvent) -> void:
	if display_context == DisplayContext.REVIVAL_SHRINE or not is_interactive:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		eternal_clicked.emit(self)

func _on_appease_pressed() -> void:
	appease_requested.emit(eternal_id)

func _get_portrait_art_grayscale_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GRAYSCALE_SHADER
	mat.set_shader_parameter("desaturate", 1.0)
	mat.set_shader_parameter("brightness", 1.45)
	return mat

## 复苏态立绘 2.5D 深度视差 + 法线动态打光开关（仅对已复苏且具备深度/法线贴图的永恒者生效）
func apply_hover_3d_depth_material(enabled: bool, tilt_offset: Vector2 = Vector2.ZERO) -> bool:
	if _art_portrait_rect == null or not is_instance_valid(_art_portrait_rect):
		return false
	var is_revived_visual: bool = (display_context == DisplayContext.REVIVAL_SHRINE) or _is_awakened_status() or _is_purified_status()
	if not enabled or not is_revived_visual:
		if _portrait_3d_depth_mat != null and _art_portrait_rect.material == _portrait_3d_depth_mat:
			_art_portrait_rect.material = _get_portrait_art_grayscale_material() if _is_sleeping_status() else null
		return false

	var depth_tex: Texture2D = ArtCatalog.get_eternal_portrait_depth_texture(eternal_id)
	if depth_tex == null:
		return false

	if _portrait_3d_depth_mat == null:
		_portrait_3d_depth_mat = ShaderMaterial.new()
		_portrait_3d_depth_mat.shader = PORTRAIT_3D_DEPTH_SHADER
		_portrait_3d_depth_mat.set_shader_parameter("depth_tex", depth_tex)
	elif _portrait_3d_depth_mat.get_shader_parameter("depth_tex") != depth_tex:
		_portrait_3d_depth_mat.set_shader_parameter("depth_tex", depth_tex)
	_portrait_3d_depth_mat.set_shader_parameter("tilt_offset", tilt_offset)
	if _art_portrait_rect.material != _portrait_3d_depth_mat:
		_art_portrait_rect.material = _portrait_3d_depth_mat
	return true

func _ensure_art_layers() -> void:
	if _shadow_panel == null and bg_panel != null:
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
	if bg_panel != null and _art_base_rect == null:
		bg_panel.clip_contents = true
		bg_panel.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		_art_base_rect = TextureRect.new()
		_art_base_rect.name = "ArtEternalBaseLayer"
		_art_base_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_base_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_base_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_art_base_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_art_base_rect.visible = false
		bg_panel.add_child(_art_base_rect)
	if bg_panel != null and _art_portrait_rect == null:
		_art_portrait_rect = TextureRect.new()
		_art_portrait_rect.name = "ArtEternalPortraitLayer"
		_art_portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_art_portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_portrait_rect.anchor_left = 0.08
		_art_portrait_rect.anchor_top = 0.055
		_art_portrait_rect.anchor_right = 0.92
		_art_portrait_rect.anchor_bottom = 0.755
		_art_portrait_rect.offset_left = 0.0
		_art_portrait_rect.offset_top = 0.0
		_art_portrait_rect.offset_right = 0.0
		_art_portrait_rect.offset_bottom = 0.0
		bg_panel.add_child(_art_portrait_rect)
	if bg_panel != null and _art_frame_rect == null:
		bg_panel.clip_contents = true
		_art_frame_rect = TextureRect.new()
		_art_frame_rect.name = "ArtEternalFrameLayer"
		_art_frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_frame_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_frame_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_art_frame_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_frame_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg_panel.add_child(_art_frame_rect)
	if bg_panel != null and _art_base_rect != null and _art_portrait_rect != null and _art_frame_rect != null:
		bg_panel.move_child(_art_base_rect, 0)
		bg_panel.move_child(_art_portrait_rect, 1)
		bg_panel.move_child(_art_frame_rect, 2)
	if portrait_center != null and _art_icon_rect == null:
		_art_icon_rect = TextureRect.new()
		_art_icon_rect.name = "ArtEternalIconLayer"
		_art_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_art_icon_rect.custom_minimum_size = Vector2(28, 28)
		_art_icon_rect.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_art_icon_rect.position = Vector2(-30, -30)
		_art_icon_rect.visible = false
		portrait_center.add_child(_art_icon_rect)
	if _art_back_rect == null:
		_art_back_rect = TextureRect.new()
		_art_back_rect.name = "ArtBackLayer"
		_art_back_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_back_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_back_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_art_back_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_art_back_rect.visible = false
		add_child(_art_back_rect)

func _update_art_layers(overrides: Dictionary = art_overrides) -> void:
	_ensure_art_layers()
	var margin_node := get_node_or_null("Margin") as Control
	if _art_back_rect != null:
		if is_face_down:
			var back_tex: Texture2D = overrides.get(&"back_tex", null) as Texture2D
			if back_tex == null:
				back_tex = ArtCatalog.get_card_back_texture()
			_art_back_rect.texture = back_tex
			_art_back_rect.visible = back_tex != null
			if margin_node != null:
				margin_node.visible = false
			return
		else:
			_art_back_rect.visible = false
			if margin_node != null:
				margin_node.visible = true

	if _art_base_rect != null:
		var base_tex: Texture2D = overrides.get(&"base_tex", null) as Texture2D
		_art_base_rect.texture = base_tex
		_art_base_rect.visible = base_tex != null
		_art_base_rect.modulate = overrides.get(&"base_modulate", Color(1, 1, 1, 0.9))

	var frame_tex: Texture2D = overrides.get(&"frame_tex", null) as Texture2D if overrides.has(&"frame_tex") else ArtCatalog.get_eternal_frame_texture()
	if _art_frame_rect != null:
		_art_frame_rect.texture = frame_tex
		_art_frame_rect.visible = frame_tex != null
		_art_frame_rect.modulate = overrides.get(&"frame_modulate", Color(1, 1, 1, 0.95))

	var portrait_tex: Texture2D = overrides.get(&"illust_tex", null) as Texture2D if overrides.has(&"illust_tex") else ArtCatalog.get_eternal_portrait_texture(eternal_id)
	if _art_portrait_rect != null:
		_art_portrait_rect.texture = portrait_tex
		_art_portrait_rect.visible = portrait_tex != null
		_art_portrait_rect.modulate = overrides.get(&"illust_modulate", Color.WHITE)
		if portrait_icon != null:
			portrait_icon.visible = portrait_tex == null

	var margin_mc := get_node_or_null("Margin") as MarginContainer
	if margin_mc != null:
		var has_frame := frame_tex != null
		margin_mc.add_theme_constant_override("margin_left", 14 if has_frame else 7)
		margin_mc.add_theme_constant_override("margin_right", 14 if has_frame else 7)
		margin_mc.add_theme_constant_override("margin_top", 14 if has_frame else 6)
		margin_mc.add_theme_constant_override("margin_bottom", 7 if has_frame else 5)
	if rule_footer_panel != null:
		if frame_tex != null:
			rule_footer_panel.custom_minimum_size = Vector2(86, 26)
			var fm := rule_footer_panel.get_node_or_null("FooterMargin") as MarginContainer
			if fm != null:
				fm.add_theme_constant_override("margin_left", 1)
				fm.add_theme_constant_override("margin_right", 1)
				fm.add_theme_constant_override("margin_top", 1)
				fm.add_theme_constant_override("margin_bottom", 1)
			var trans_sb := StyleBoxFlat.new()
			trans_sb.bg_color = Color(0, 0, 0, 0)
			trans_sb.set_border_width_all(0)
			trans_sb.set_content_margin_all(0.0)
			rule_footer_panel.add_theme_stylebox_override("panel", trans_sb)
		else:
			rule_footer_panel.custom_minimum_size = Vector2(100, 46)
			var footer_sb := ThemeStyles.make_flat_style(ThemeStyles.COLOR_SURFACE_OBSIDIAN, ThemeStyles.COLOR_BORDER_SUBTLE, ThemeStyles.RADIUS_SM, 1)
			footer_sb.set_content_margin_all(0.0)
			rule_footer_panel.add_theme_stylebox_override("panel", footer_sb)
	if name_label != null:
		name_label.add_theme_color_override("font_outline_color", ThemeStyles.COLOR_MINERAL_INK)
		name_label.add_theme_constant_override("outline_size", 2)
	if code_badge != null:
		code_badge.add_theme_color_override("font_outline_color", ThemeStyles.COLOR_MINERAL_INK)
		code_badge.add_theme_constant_override("outline_size", 2)

	if _art_icon_rect != null:
		var icon_tex: Texture2D = art_overrides.get(&"icon_tex", null) as Texture2D
		_art_icon_rect.texture = icon_tex
		_art_icon_rect.visible = icon_tex != null

	if art_overrides.has(&"custom_number_text"):
		var custom_num := String(art_overrides[&"custom_number_text"])
		if curse_num_label != null:
			curse_num_label.text = custom_num
		if curse_target_label != null:
			curse_target_label.text = custom_num
