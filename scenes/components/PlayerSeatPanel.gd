# 魔像席位面板组件 (PRD Task #80 / #114: 帝皇金行动席位、传牌四态互斥高亮与定向翡翠脉冲)
class_name PlayerSeatPanel
extends Control

enum GiveHighlightRole {
	NONE = 0,            # 非传牌模式：恢复常规 Active Turn 金色 / 待命中 / 木乃伊抽牌态
	SENDER_SELF = 1,     # 传牌发起方（当前行动玩家自身，不可自传）
	CANDIDATE = 2,       # 可选接收队友（分为“全局未选目标-脉冲引导”与“已选他人-退隐降噪”两级）
	SELECTED_TARGET = 3, # 当前已被选中的唯一接收目标玩家
}

signal seat_clicked(seat_id: int)

@export var seat_id: int = 0
@export var seat_name: String = "Golem A"
@export var deck_count: int = 3
@export var hand_count: int = 3
@export var is_active_turn: bool = false
@export var is_targetable: bool = false
@export var is_give_selected: bool = false
var give_highlight_role: GiveHighlightRole = GiveHighlightRole.NONE
var has_any_give_selection: bool = false
var target_prompt_text: String = ""
var _is_hovered: bool = false

var pulse_tween: Tween
var arrow_tween: Tween
var hover_tween: Tween
var _tween_group: TweenGroup = TweenGroup.new()

@onready var bg_panel: Panel = $BgPanel
@onready var name_label: Label = $Margin/VBox/NameLabel
@onready var turn_indicator: Label = $Margin/VBox/TurnIndicator
@onready var stats_label: Label = $Margin/VBox/StatsLabel

# PRD Task #80 / #114: 头部皇冠挂件、传牌动态指针与选中态实心胶囊底组件
var crown_badge: Label = null
var target_pointer_arrow: Control = null
var selected_badge_bg: Panel = null
var arrow_label: Label = null
var _art_panel_rect: Control = null
var _art_panel_tex: Texture2D = null
var _art_panel_modulate: Color = Color(1, 1, 1, 0.96)
var _avatar_circle_clip: Panel = null
var _art_avatar_rect: TextureRect = null
var _avatar_badge_label: Label = null

func _ready() -> void:
	if target_prompt_text == "":
		target_prompt_text = tr(LocalizationKeys.UI_SEAT_GIVE_POINTER)
	custom_minimum_size = Vector2(240, 80)
	size = Vector2(240, 80)
	pivot_offset = size * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP
	if name_label:
		name_label.add_theme_color_override("font_color", ThemeStyles.COLOR_LIGHT_TEXT)
	if stats_label:
		stats_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)

	_create_badge_and_arrow_nodes()

	resized.connect(_on_resized)
	gui_input.connect(_on_gui_input)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)

	_update_view()

func _on_resized() -> void:
	pivot_offset = size * 0.5

func _create_badge_and_arrow_nodes() -> void:
	# 1. 顶部金色皇冠挂件 👑 【当前回合】
	if crown_badge == null:
		crown_badge = Label.new()
		crown_badge.name = "CrownBadge"
		crown_badge.text = tr(LocalizationKeys.UI_SEAT_ACTIVE_CROWN)
		crown_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		crown_badge.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
		crown_badge.add_theme_color_override("font_color", ThemeStyles.COLOR_ACTIVE_SEAT_GOLD) # #FFD700
		crown_badge.set_anchors_preset(Control.PRESET_TOP_WIDE)
		crown_badge.offset_top = -22.0
		crown_badge.offset_bottom = -2.0
		crown_badge.visible = false
		crown_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(crown_badge)

	# 2. 传牌目标动态光标组件 TargetPointerArrow（含预创建实心胶囊背景 SelectedBadgeBg）
	if target_pointer_arrow == null:
		target_pointer_arrow = Control.new()
		target_pointer_arrow.name = "TargetPointerArrow"
		target_pointer_arrow.set_anchors_preset(Control.PRESET_TOP_WIDE)
		target_pointer_arrow.offset_top = -26.0
		target_pointer_arrow.offset_bottom = -2.0
		target_pointer_arrow.visible = false
		target_pointer_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE

		selected_badge_bg = Panel.new()
		selected_badge_bg.name = "SelectedBadgeBg"
		selected_badge_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		selected_badge_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		selected_badge_bg.visible = false
		var badge_sb := ThemeStyles.make_flat_style(
			ThemeStyles.COLOR_GIVE_SELECTED_BADGE,
			ThemeStyles.COLOR_GIVE_SELECTED_TEXT,
			ThemeStyles.RADIUS_LG,
			1
		)
		selected_badge_bg.add_theme_stylebox_override("panel", badge_sb)
		target_pointer_arrow.add_child(selected_badge_bg)

		arrow_label = Label.new()
		arrow_label.name = "ArrowLabel"
		arrow_label.text = tr(LocalizationKeys.UI_SEAT_GIVE_POINTER)
		arrow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		arrow_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		arrow_label.add_theme_font_size_override("font_size", ThemeStyles.FONT_SIZE_CAPTION)
		arrow_label.add_theme_color_override("font_color", ThemeStyles.COLOR_GIVE_TARGET_EMERALD) # #00FF88
		arrow_label.set_anchors_preset(Control.PRESET_FULL_RECT)
		arrow_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		target_pointer_arrow.add_child(arrow_label)

		add_child(target_pointer_arrow)

func setup(p_seat_id: int, p_name: String) -> void:
	seat_id = p_seat_id
	seat_name = p_name
	_update_view()

func update_data(p_hand: int, p_deck: int, p_is_turn: bool) -> void:
	hand_count = p_hand
	deck_count = p_deck
	is_active_turn = p_is_turn
	_update_view()

## 传牌模式四态驱动入口（由 BoardSeatPresenter 统一调用）
func set_give_state(role: GiveHighlightRole, has_any_selected: bool) -> void:
	give_highlight_role = role
	has_any_give_selection = has_any_selected
	match role:
		GiveHighlightRole.NONE:
			is_targetable = false
			is_give_selected = false
			target_prompt_text = tr(LocalizationKeys.UI_SEAT_GIVE_POINTER)
		GiveHighlightRole.SENDER_SELF:
			is_targetable = false
			is_give_selected = false
			target_prompt_text = tr(LocalizationKeys.UI_SEAT_GIVE_POINTER)
		GiveHighlightRole.CANDIDATE:
			is_targetable = true
			is_give_selected = false
			target_prompt_text = tr(LocalizationKeys.UI_SEAT_GIVE_POINTER)
		GiveHighlightRole.SELECTED_TARGET:
			is_targetable = true
			is_give_selected = true
			target_prompt_text = tr(LocalizationKeys.UI_SEAT_GIVE_SELECTED_POINTER)
	_update_view()

## 兼容旧版调用入口（木乃伊抽牌与外部旧接口直接触发）
func set_targetable(targetable: bool, custom_prompt: String = "") -> void:
	give_highlight_role = GiveHighlightRole.NONE
	has_any_give_selection = false
	is_give_selected = false
	is_targetable = targetable
	var default_give := tr(LocalizationKeys.UI_SEAT_GIVE_POINTER)
	target_prompt_text = (custom_prompt if custom_prompt != "" else default_give) if targetable else default_give
	if arrow_label:
		arrow_label.text = target_prompt_text
	_update_view()

func _is_mummy_target_prompt(prompt: String) -> bool:
	return prompt == tr(LocalizationKeys.UI_SEAT_MUMMY_POINTER) or prompt.contains("抽")

func _update_view() -> void:
	if not is_inside_tree() or name_label == null:
		return
	name_label.text = seat_name
	stats_label.text = tr(LocalizationKeys.UI_SEAT_STATS_FMT) % [hand_count, deck_count]
	var has_c19 := ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_SEAT_PANEL) != null
	if has_c19:
		stats_label.add_theme_color_override("font_color", Color(0.24, 0.29, 0.38, 1.0))
	else:
		stats_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)

	if give_highlight_role != GiveHighlightRole.NONE:
		_update_give_role_texts()
	else:
		name_label.add_theme_color_override("font_color", Color(0.11, 0.14, 0.20, 1.0) if has_c19 else ThemeStyles.COLOR_LIGHT_TEXT)
		var is_mummy_prompt: bool = is_targetable and _is_mummy_target_prompt(target_prompt_text)
		if is_active_turn and is_targetable:
			turn_indicator.text = tr(LocalizationKeys.UI_SEAT_TURN_MUMMY) if is_mummy_prompt else tr(LocalizationKeys.UI_SEAT_TURN_TARGET)
			turn_indicator.add_theme_color_override("font_color", Color(0.75, 0.38, 0.02, 1.0) if has_c19 else ThemeStyles.COLOR_SEAT_MUMMY_BORDER)
		elif is_active_turn:
			turn_indicator.text = tr(LocalizationKeys.UI_SEAT_TURN_ACTIVE)
			turn_indicator.add_theme_color_override("font_color", Color(0.68, 0.42, 0.02, 1.0) if has_c19 else ThemeStyles.COLOR_ACTIVE_SEAT_GOLD)
		elif is_targetable:
			if is_mummy_prompt:
				turn_indicator.text = tr(LocalizationKeys.UI_SEAT_ACTION_MUMMY)
				turn_indicator.add_theme_color_override("font_color", Color(0.75, 0.38, 0.02, 1.0) if has_c19 else ThemeStyles.COLOR_SEAT_MUMMY_BORDER)
			else:
				turn_indicator.text = tr(LocalizationKeys.UI_SEAT_ACTION_GIVE)
				turn_indicator.add_theme_color_override("font_color", Color(0.02, 0.50, 0.30, 1.0) if has_c19 else ThemeStyles.COLOR_GIVE_TARGET_EMERALD)
		else:
			turn_indicator.text = tr(LocalizationKeys.UI_SEAT_IDLE)
			turn_indicator.add_theme_color_override("font_color", Color(0.35, 0.42, 0.52, 1.0) if has_c19 else ThemeStyles.COLOR_TEXT_MUTED)

	_update_style()

func _update_give_role_texts() -> void:
	var has_c19 := ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_SEAT_PANEL) != null
	match give_highlight_role:
		GiveHighlightRole.SENDER_SELF:
			name_label.add_theme_color_override("font_color", Color(0.11, 0.14, 0.20, 1.0) if has_c19 else ThemeStyles.COLOR_LIGHT_TEXT)
			turn_indicator.text = tr(LocalizationKeys.UI_SEAT_GIVE_SENDER_TURN)
			turn_indicator.add_theme_color_override("font_color", Color(0.68, 0.42, 0.02, 1.0) if has_c19 else ThemeStyles.COLOR_ACTIVE_SEAT_GOLD)
		GiveHighlightRole.SELECTED_TARGET:
			name_label.add_theme_color_override("font_color", Color(0.08, 0.12, 0.18, 1.0) if has_c19 else Color.WHITE)
			turn_indicator.text = tr(LocalizationKeys.UI_SEAT_GIVE_SELECTED_ACTION)
			turn_indicator.add_theme_color_override("font_color", Color(0.02, 0.46, 0.26, 1.0) if has_c19 else ThemeStyles.COLOR_GIVE_SELECTED_TEXT)
		GiveHighlightRole.CANDIDATE:
			if has_any_give_selection:
				name_label.add_theme_color_override("font_color", Color(0.32, 0.36, 0.44, 1.0) if has_c19 else ThemeStyles.COLOR_GIVE_DIM_NAME_TEXT)
				turn_indicator.text = tr(LocalizationKeys.UI_SEAT_GIVE_SWITCH_ACTION)
				turn_indicator.add_theme_color_override("font_color", Color(0.40, 0.45, 0.52, 1.0) if has_c19 else ThemeStyles.COLOR_GIVE_DIM_TEXT)
			else:
				name_label.add_theme_color_override("font_color", Color(0.11, 0.14, 0.20, 1.0) if has_c19 else ThemeStyles.COLOR_LIGHT_TEXT)
				turn_indicator.text = tr(LocalizationKeys.UI_SEAT_ACTION_GIVE)
				turn_indicator.add_theme_color_override("font_color", Color(0.02, 0.50, 0.30, 1.0) if has_c19 else ThemeStyles.COLOR_GIVE_TARGET_EMERALD)

func _exit_tree() -> void:
	_tween_group.kill_all()
	pulse_tween = null
	arrow_tween = null
	hover_tween = null

func _kill_tweens() -> void:
	_tween_group.kill_all()
	pulse_tween = null
	arrow_tween = null
	hover_tween = null

func _ensure_art_layers() -> void:
	if bg_panel == null:
		return
	bg_panel.clip_contents = true
	if _avatar_circle_clip == null:
		_avatar_circle_clip = Panel.new()
		_avatar_circle_clip.name = "ArtAvatarCircleClip"
		_avatar_circle_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_avatar_circle_clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		_avatar_circle_clip.anchor_left = 0.06
		_avatar_circle_clip.anchor_top = 0.14
		_avatar_circle_clip.anchor_right = 0.295
		_avatar_circle_clip.anchor_bottom = 0.86
		var clip_sb := StyleBoxFlat.new()
		clip_sb.bg_color = Color(0.08, 0.11, 0.17, 1.0)
		clip_sb.set_corner_radius_all(999)
		_avatar_circle_clip.add_theme_stylebox_override("panel", clip_sb)
		bg_panel.add_child(_avatar_circle_clip)
	if _art_avatar_rect == null:
		_art_avatar_rect = TextureRect.new()
		_art_avatar_rect.name = "ArtGolemAvatarLayer"
		_art_avatar_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_avatar_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_avatar_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_avatar_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_art_avatar_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_avatar_circle_clip.add_child(_art_avatar_rect)
	if _avatar_badge_label == null:
		_avatar_badge_label = Label.new()
		_avatar_badge_label.name = "AvatarBadgeLabel"
		_avatar_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_avatar_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_avatar_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_avatar_badge_label.add_theme_font_size_override("font_size", 15)
		_avatar_badge_label.add_theme_color_override("font_color", Color(0.92, 0.78, 0.44, 1.0))
		_avatar_badge_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_avatar_circle_clip.add_child(_avatar_badge_label)
	if _art_panel_rect == null:
		_art_panel_rect = Control.new()
		_art_panel_rect.name = "ArtSeatPanelLayer"
		_art_panel_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art_panel_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_art_panel_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_art_panel_rect.draw.connect(_on_art_panel_draw)
		bg_panel.add_child(_art_panel_rect)
	bg_panel.move_child(_avatar_circle_clip, 0)
	bg_panel.move_child(_art_panel_rect, 1)

func _on_art_panel_draw() -> void:
	if _art_panel_rect == null or _art_panel_tex == null:
		return
	ArtCatalog.draw_h3_slice(_art_panel_rect, _art_panel_tex, Rect2(Vector2.ZERO, _art_panel_rect.size), 0.308, 0.050, _art_panel_modulate)

func _update_art_layers() -> void:
	_ensure_art_layers()
	var is_dim_candidate := (give_highlight_role == GiveHighlightRole.CANDIDATE and has_any_give_selection)
	if _art_panel_rect != null:
		var panel_tex := ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_SEAT_PANEL)
		_art_panel_tex = panel_tex
		_art_panel_rect.visible = panel_tex != null
		_art_panel_modulate = Color(0.75, 0.75, 0.75, 0.58) if is_dim_candidate else Color(1, 1, 1, 0.96)
		_art_panel_rect.queue_redraw()
	if _art_avatar_rect != null:
		var is_golem := seat_name.contains("Golem") or seat_name.contains("魔像")
		var avatar_tex := ArtCatalog.load_texture(ArtCatalog.PATH_CHAR_GOLEM_ALPHA) if is_golem else null
		_art_avatar_rect.texture = avatar_tex
		_art_avatar_rect.visible = avatar_tex != null
		_art_avatar_rect.modulate = Color(1, 1, 1, 0.96)
		if _avatar_badge_label != null:
			_avatar_badge_label.visible = (avatar_tex == null)
			_avatar_badge_label.text = "P%d" % (seat_id + 1)

func _update_style() -> void:
	if bg_panel == null or not is_inside_tree():
		return

	_kill_tweens()

	if give_highlight_role != GiveHighlightRole.NONE:
		_apply_give_role_style()
		_update_art_layers()
		return

	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(ThemeStyles.RADIUS_MD)

	# 控制头部挂件显示（当同时为当前行动席位与可选目标时，优先显示顶部目标指针避免叠字）
	if crown_badge:
		crown_badge.visible = is_active_turn and not is_targetable
	if selected_badge_bg:
		selected_badge_bg.visible = false
	if target_pointer_arrow:
		target_pointer_arrow.visible = is_targetable
	if arrow_label:
		arrow_label.text = target_prompt_text
		var is_mummy_prompt: bool = _is_mummy_target_prompt(target_prompt_text)
		arrow_label.add_theme_color_override(
			"font_color",
			ThemeStyles.COLOR_SEAT_MUMMY_BORDER if is_mummy_prompt else ThemeStyles.COLOR_GIVE_TARGET_EMERALD
		)

	if is_targetable:
		var is_mummy_prompt: bool = _is_mummy_target_prompt(target_prompt_text)
		if is_mummy_prompt:
			# PRD #95: 木乃伊选库抽牌（琥珀金脉冲，含当前行动玩家自身！）
			sb.bg_color = ThemeStyles.COLOR_SEAT_MUMMY_BG if is_active_turn else ThemeStyles.COLOR_SEAT_MUMMY_BG_INACTIVE
			sb.border_color = ThemeStyles.COLOR_SEAT_MUMMY_BORDER
			sb.set_border_width_all(3)
			sb.shadow_color = ThemeStyles.COLOR_SEAT_MUMMY_SHADOW
			sb.shadow_size = 20
		else:
			# PRD Task #80: 定向翡翠绿 (Emerald Pulse)
			sb.bg_color = ThemeStyles.COLOR_SEAT_GIVE_BG
			sb.border_color = ThemeStyles.COLOR_GIVE_TARGET_EMERALD # #00FF88
			sb.set_border_width_all(3)
			sb.shadow_color = ThemeStyles.COLOR_SEAT_GIVE_SHADOW
			sb.shadow_size = 20
		bg_panel.modulate = Color.WHITE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		bg_panel.modulate.a = 1.0
		if target_pointer_arrow:
			target_pointer_arrow.position.y = -26.0
		scale = Vector2(1.03, 1.03) if _is_hovered else Vector2.ONE
		_start_candidate_pulse_and_arrow_tweens()
	elif is_active_turn:
		# PRD Task #80: 尊贵帝皇金 (Imperial Gold)
		sb.bg_color = ThemeStyles.COLOR_SEAT_ACTIVE_BG # 金色底衬微光
		sb.border_color = ThemeStyles.COLOR_ACTIVE_SEAT_GOLD # #FFD700 纯正亮金
		sb.set_border_width_all(3)
		sb.shadow_color = ThemeStyles.COLOR_SEAT_ACTIVE_SHADOW # 金色暖光外泛
		sb.shadow_size = 14
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		bg_panel.modulate = Color.WHITE
		scale = Vector2.ONE
	else:
		# 普通闲置态
		bg_panel.modulate = Color.WHITE
		sb.bg_color = ThemeStyles.COLOR_SEAT_IDLE_BG
		sb.border_color = ThemeStyles.COLOR_SEAT_IDLE_BORDER
		sb.set_border_width_all(2)
		sb.shadow_color = ThemeStyles.COLOR_SHADOW_CARD
		sb.shadow_size = 3
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		scale = Vector2.ONE

	bg_panel.add_theme_stylebox_override("panel", sb)
	_update_art_layers()

func _apply_give_role_style() -> void:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(ThemeStyles.RADIUS_MD)

	match give_highlight_role:
		GiveHighlightRole.SENDER_SELF:
			if crown_badge:
				crown_badge.visible = true
			if selected_badge_bg:
				selected_badge_bg.visible = false
			if target_pointer_arrow:
				target_pointer_arrow.visible = false
			sb.bg_color = ThemeStyles.COLOR_SEAT_ACTIVE_BG
			sb.border_color = ThemeStyles.COLOR_ACTIVE_SEAT_GOLD
			sb.set_border_width_all(3)
			sb.shadow_color = ThemeStyles.COLOR_SEAT_ACTIVE_SHADOW
			sb.shadow_size = 14
			bg_panel.modulate = Color.WHITE
			scale = Vector2.ONE
			mouse_default_cursor_shape = Control.CURSOR_ARROW

		GiveHighlightRole.SELECTED_TARGET:
			if crown_badge:
				crown_badge.visible = false
			if target_pointer_arrow:
				target_pointer_arrow.visible = true
				target_pointer_arrow.position.y = -26.0
			if selected_badge_bg:
				selected_badge_bg.visible = true
			if arrow_label:
				arrow_label.text = tr(LocalizationKeys.UI_SEAT_GIVE_SELECTED_POINTER)
				arrow_label.add_theme_color_override("font_color", Color.WHITE)
			sb.bg_color = ThemeStyles.COLOR_GIVE_SELECTED_BG
			sb.border_color = ThemeStyles.COLOR_GIVE_SELECTED_BORDER
			sb.set_border_width_all(4)
			sb.shadow_color = ThemeStyles.COLOR_GIVE_SELECTED_SHADOW
			sb.shadow_size = 22
			bg_panel.modulate = Color.WHITE
			scale = Vector2(1.03, 1.03)
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		GiveHighlightRole.CANDIDATE:
			if crown_badge:
				crown_badge.visible = false
			if has_any_give_selection:
				# 退隐降噪态：熄灭发光、停止脉冲、隐藏跳动箭头
				if selected_badge_bg:
					selected_badge_bg.visible = false
				if target_pointer_arrow:
					target_pointer_arrow.visible = false
				sb.bg_color = ThemeStyles.COLOR_GIVE_DIM_BG
				sb.border_color = ThemeStyles.COLOR_GIVE_HOVER_BORDER if _is_hovered else ThemeStyles.COLOR_GIVE_DIM_BORDER
				sb.set_border_width_all(2 if _is_hovered else 1)
				sb.shadow_size = 0
				bg_panel.modulate = ThemeStyles.COLOR_GIVE_DIM_MODULATE
				scale = Vector2(1.02, 1.02) if _is_hovered else Vector2.ONE
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			else:
				# 尚未选定任何接收者：翡翠脉冲引导
				if selected_badge_bg:
					selected_badge_bg.visible = false
				if target_pointer_arrow:
					target_pointer_arrow.visible = true
				if arrow_label:
					arrow_label.text = tr(LocalizationKeys.UI_SEAT_GIVE_POINTER)
					arrow_label.add_theme_color_override("font_color", ThemeStyles.COLOR_GIVE_TARGET_EMERALD)
				sb.bg_color = ThemeStyles.COLOR_SEAT_GIVE_BG
				sb.border_color = ThemeStyles.COLOR_GIVE_TARGET_EMERALD
				sb.set_border_width_all(3)
				sb.shadow_color = ThemeStyles.COLOR_SEAT_GIVE_SHADOW
				sb.shadow_size = 20
				bg_panel.modulate = Color.WHITE
				scale = Vector2(1.03, 1.03) if _is_hovered else Vector2.ONE
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				_start_candidate_pulse_and_arrow_tweens()

	bg_panel.add_theme_stylebox_override("panel", sb)

func _start_candidate_pulse_and_arrow_tweens() -> void:
	if _tween_group.is_reduce_motion():
		return
	# 边框呼吸脉冲
	pulse_tween = _tween_group.create_tween(bg_panel, &"pulse")
	if pulse_tween != null:
		pulse_tween.set_loops()
		pulse_tween.tween_property(bg_panel, "modulate:a", 0.65, 0.35)
		pulse_tween.tween_property(bg_panel, "modulate:a", 1.0, 0.35)

	# 指针箭头上下跳动 (0.5s 周期)
	if target_pointer_arrow:
		target_pointer_arrow.position.y = -26.0
		arrow_tween = _tween_group.create_tween(target_pointer_arrow, &"arrow")
		if arrow_tween != null:
			arrow_tween.set_loops()
			arrow_tween.tween_property(target_pointer_arrow, "position:y", -32.0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			arrow_tween.tween_property(target_pointer_arrow, "position:y", -26.0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

func _on_mouse_entered() -> void:
	_is_hovered = true
	if give_highlight_role == GiveHighlightRole.SELECTED_TARGET:
		# 已选中目标常亮 1.03x 锁定，不受 hover 抖动影响
		scale = Vector2(1.03, 1.03)
		return
	if give_highlight_role == GiveHighlightRole.CANDIDATE and has_any_give_selection:
		# 退隐候选悬停时临时提亮边框并微放大 1.02x
		var sb := bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			sb.border_color = ThemeStyles.COLOR_GIVE_HOVER_BORDER
			sb.set_border_width_all(2)
		if _tween_group.is_reduce_motion():
			_tween_group.kill_tag(&"hover")
			hover_tween = null
			scale = Vector2(1.02, 1.02)
		else:
			hover_tween = _tween_group.create_tween(self, &"hover")
			if hover_tween != null:
				hover_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				hover_tween.tween_property(self, "scale", Vector2(1.02, 1.02), 0.1)
		return
	if is_targetable:
		if _tween_group.is_reduce_motion():
			_tween_group.kill_tag(&"hover")
			hover_tween = null
			scale = Vector2(1.02, 1.02)
		else:
			# PRD Task #80: 鼠标移入时席位微放大 1.03x，光标手势高亮
			hover_tween = _tween_group.create_tween(self, &"hover")
			if hover_tween != null:
				hover_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				hover_tween.tween_property(self, "scale", Vector2(1.03, 1.03), 0.1)
		if target_pointer_arrow:
			target_pointer_arrow.position.y = -22.0

func _on_mouse_exited() -> void:
	_is_hovered = false
	if give_highlight_role == GiveHighlightRole.SELECTED_TARGET:
		scale = Vector2(1.03, 1.03)
		return
	if give_highlight_role == GiveHighlightRole.CANDIDATE and has_any_give_selection:
		var sb := bg_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			sb.border_color = ThemeStyles.COLOR_GIVE_DIM_BORDER
			sb.set_border_width_all(1)
		if _tween_group.is_reduce_motion():
			_tween_group.kill_tag(&"hover")
			hover_tween = null
			scale = Vector2.ONE
		else:
			hover_tween = _tween_group.create_tween(self, &"hover")
			if hover_tween != null:
				hover_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				hover_tween.tween_property(self, "scale", Vector2.ONE, 0.1)
		return
	if is_targetable:
		if _tween_group.is_reduce_motion():
			_tween_group.kill_tag(&"hover")
			hover_tween = null
			scale = Vector2(1.0, 1.0)
		else:
			hover_tween = _tween_group.create_tween(self, &"hover")
			if hover_tween != null:
				hover_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				hover_tween.tween_property(self, "scale", Vector2(1.0, 1.0), 0.1)
		if target_pointer_arrow:
			target_pointer_arrow.position.y = -26.0

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		seat_clicked.emit(seat_id)
