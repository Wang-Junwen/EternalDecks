# 宝石工坊与资源表现调度器 (负责 2x4 配方按钮状态、心心与宝石代币翻面、工坊 Hover 提示与飞星起点坐标)
class_name BoardWorkshopPresenter
extends BoardPresenterBase

const PREFAB_TOKEN := preload("res://scenes/components/ResourceToken.tscn")

const REF_RECIPE_BUTTONS := &"recipe_buttons"
const REF_HEART_TRAY := &"heart_tray"
const REF_JEWEL_GRID := &"jewel_grid"
const REF_HEART_COUNT_LABEL := &"heart_count_label"
const REF_JEWEL_COUNT_LABEL := &"jewel_count_label"
const REF_HEART_TOKEN_NODES := &"heart_token_nodes"
const REF_JEWEL_TOKEN_NODES := &"jewel_token_nodes"
const REF_BTN_CONFIRM_CRAFT := &"btn_confirm_craft"
const REF_JEWEL_WORKSHOP := &"jewel_workshop"

var recipe_buttons: Dictionary = {}
var heart_token_nodes: Array[ResourceToken] = []
var jewel_token_nodes: Array[ResourceToken] = []
var heart_tray: BoxContainer = null
var jewel_grid: GridContainer = null
var heart_count_label: Label = null
var jewel_count_label: Label = null
var btn_confirm_craft: Button = null
var jewel_workshop: Control = null
var _astrolabe_dial: Control = null
var _astrolabe_slots: Dictionary = {} # StringName (recipe_id) -> Button
var _astrolabe_tags: Dictionary = {}  # StringName (recipe_id) -> Button
var _craft_btn_tween_group: TweenGroup = TweenGroup.new()

func _on_setup(refs: Dictionary) -> void:
	var ext_recipes = refs.get(REF_RECIPE_BUTTONS, null)
	recipe_buttons = ext_recipes if ext_recipes is Dictionary else {}
	heart_tray = refs.get(REF_HEART_TRAY, null) as BoxContainer
	jewel_grid = refs.get(REF_JEWEL_GRID, null) as GridContainer
	heart_count_label = refs.get(REF_HEART_COUNT_LABEL, null) as Label
	jewel_count_label = refs.get(REF_JEWEL_COUNT_LABEL, null) as Label
	btn_confirm_craft = refs.get(REF_BTN_CONFIRM_CRAFT, null) as Button
	jewel_workshop = refs.get(REF_JEWEL_WORKSHOP, null) as Control

	var ext_hearts = refs.get(REF_HEART_TOKEN_NODES, null)
	if ext_hearts is Array[ResourceToken]:
		heart_token_nodes = ext_hearts
	else:
		heart_token_nodes = []

	var ext_jewels = refs.get(REF_JEWEL_TOKEN_NODES, null)
	if ext_jewels is Array[ResourceToken]:
		jewel_token_nodes = ext_jewels
	else:
		jewel_token_nodes = []

	setup_recipe_tokens()
	_setup_astrolabe_backdrop()
	_bind_hover_tips()

func _setup_astrolabe_backdrop() -> void:
	if jewel_workshop == null or not is_instance_valid(jewel_workshop):
		return
	var old_bg := jewel_workshop.get_node_or_null("ArtWorkshopAstrolabeBg")
	if old_bg != null:
		old_bg.queue_free()
	var vbox := jewel_workshop.get_node_or_null("Margin/VBox") as VBoxContainer
	if vbox == null:
		return

	# 隐藏旧版 2x4 矩形配方列表与副标题，保留节点供信号与既有单测兼容
	var recipe_box := vbox.get_node_or_null("RecipeBox") as VBoxContainer
	if recipe_box != null:
		var old_sub := recipe_box.get_node_or_null("Label") as Control
		if old_sub != null:
			old_sub.visible = false
		var old_cols := recipe_box.get_node_or_null("RecipeColumns") as Control
		if old_cols != null:
			old_cols.visible = false

	if _astrolabe_dial != null and is_instance_valid(_astrolabe_dial):
		return
	var tex := ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_JEWEL_WORKSHOP_ASTROLABE)
	if tex == null:
		return

	jewel_workshop.custom_minimum_size.x = maxf(jewel_workshop.custom_minimum_size.x, 284.0)

	const STAGE_W := 264.0
	const STAGE_H := 252.0
	const DIAL_SIZE := 164.0

	var center_wrap := CenterContainer.new()
	center_wrap.name = "AstrolabeWrap"
	center_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if recipe_box != null:
		recipe_box.add_child(center_wrap)
		var confirm_btn := recipe_box.get_node_or_null("BtnConfirmCraft")
		if confirm_btn != null:
			recipe_box.move_child(center_wrap, confirm_btn.get_index())
	else:
		vbox.add_child(center_wrap)

	var stage := Control.new()
	stage.name = "AstrolabeStage"
	stage.custom_minimum_size = Vector2(STAGE_W, STAGE_H)
	stage.size = Vector2(STAGE_W, STAGE_H)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_wrap.add_child(stage)

	_astrolabe_dial = Control.new()
	_astrolabe_dial.name = "AstrolabeDial"
	_astrolabe_dial.custom_minimum_size = Vector2(DIAL_SIZE, DIAL_SIZE)
	_astrolabe_dial.size = Vector2(DIAL_SIZE, DIAL_SIZE)
	_astrolabe_dial.position = Vector2((STAGE_W - DIAL_SIZE) * 0.5, (STAGE_H - DIAL_SIZE) * 0.5)
	_astrolabe_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(_astrolabe_dial)

	var dial_rect := TextureRect.new()
	dial_rect.name = "DialTexture"
	dial_rect.texture = tex
	dial_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	dial_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dial_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	dial_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dial_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_astrolabe_dial.add_child(dial_rect)

	_astrolabe_slots.clear()
	_astrolabe_tags.clear()
	var dial_center := Vector2(DIAL_SIZE * 0.5, DIAL_SIZE * 0.5)
	var ring_r := DIAL_SIZE * 0.323
	const SLOT_SIZE := 28.0
	var stage_center := Vector2(STAGE_W * 0.5, STAGE_H * 0.5)
	var tag_specs := [
		{"pos": stage_center + Vector2(0, -104), "w": 68.0},    # 0 正上: 任意 2 张
		{"pos": stage_center + Vector2(88, -68), "w": 66.0},    # 1 右上: 任意 3 张
		{"pos": stage_center + Vector2(104, 0), "w": 58.0},     # 2 正右: 同色 3 张
		{"pos": stage_center + Vector2(88, 68), "w": 66.0},     # 3 右下: 异色 3 张
		{"pos": stage_center + Vector2(0, 104), "w": 76.0},     # 4 正下: 1 或 9 (1张)
		{"pos": stage_center + Vector2(-88, 68), "w": 66.0},    # 5 左下: 同数 2 张
		{"pos": stage_center + Vector2(-104, 0), "w": 58.0},    # 6 正左: 同数 3 张
		{"pos": stage_center + Vector2(-88, -68), "w": 68.0},   # 7 左上: 1・5・9 ★
	]

	for i in range(RuleEngine.ALL_RECIPES.size()):
		var r_id: StringName = RuleEngine.ALL_RECIPES[i]
		var angle := -PI * 0.5 + float(i) * (TAU / 8.0)
		var slot_center := dial_center + Vector2(cos(angle), sin(angle)) * ring_r

		var s_btn := Button.new()
		s_btn.name = "AstrolabeSlot_%d" % (i + 1)
		s_btn.flat = false
		s_btn.focus_mode = Control.FOCUS_NONE
		s_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		s_btn.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		s_btn.size = Vector2(SLOT_SIZE, SLOT_SIZE)
		s_btn.position = slot_center - Vector2(SLOT_SIZE * 0.5, SLOT_SIZE * 0.5)
		s_btn.set_meta("recipe_id", r_id)
		_apply_astrolabe_slot_style(s_btn, false, false)

		var j_tok: ResourceToken = PREFAB_TOKEN.instantiate()
		j_tok.name = "DialJewelToken"
		j_tok.token_type = ResourceToken.TokenType.JEWEL
		j_tok.token_size = 18.0
		j_tok.mouse_filter = Control.MOUSE_FILTER_IGNORE
		j_tok.set_anchors_preset(Control.PRESET_CENTER)
		j_tok.offset_left = -9.0
		j_tok.offset_top = -9.0
		j_tok.offset_right = 9.0
		j_tok.offset_bottom = 9.0
		s_btn.add_child(j_tok)

		s_btn.pressed.connect(func():
			var linked: Button = recipe_buttons.get(r_id, null)
			if linked != null and not linked.disabled:
				linked.pressed.emit()
		)
		s_btn.mouse_entered.connect(_on_recipe_button_mouse_entered.bind(s_btn))
		s_btn.mouse_exited.connect(_on_tooltip_mouse_exited)

		_astrolabe_dial.add_child(s_btn)
		_astrolabe_slots[r_id] = s_btn

		# 外侧配方简称铭牌
		var linked_btn: Button = recipe_buttons.get(r_id, null)
		var short_txt := linked_btn.text if linked_btn != null else ""
		var t_spec: Dictionary = tag_specs[i]
		var tw: float = float(t_spec["w"])
		const TH := 20.0
		var tag_btn := Button.new()
		tag_btn.name = "AstrolabeTag_%d" % (i + 1)
		tag_btn.text = short_txt
		tag_btn.clip_text = true
		tag_btn.focus_mode = Control.FOCUS_NONE
		tag_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tag_btn.custom_minimum_size = Vector2(tw, TH)
		tag_btn.size = Vector2(tw, TH)
		tag_btn.position = (t_spec["pos"] as Vector2) - Vector2(tw * 0.5, TH * 0.5)
		tag_btn.add_theme_font_size_override("font_size", 10)
		tag_btn.set_meta("recipe_id", r_id)
		_apply_astrolabe_tag_style(tag_btn, false, false)

		tag_btn.pressed.connect(func():
			var lb: Button = recipe_buttons.get(r_id, null)
			if lb != null and not lb.disabled:
				lb.pressed.emit()
		)
		tag_btn.mouse_entered.connect(_on_recipe_button_mouse_entered.bind(tag_btn))
		tag_btn.mouse_exited.connect(_on_tooltip_mouse_exited)
		stage.add_child(tag_btn)
		_astrolabe_tags[r_id] = tag_btn

	_mount_center_confirm_button(dial_center)

func _mount_center_confirm_button(dial_center: Vector2) -> void:
	if btn_confirm_craft == null or not is_instance_valid(btn_confirm_craft) or _astrolabe_dial == null:
		return
	const CENTER_BTN_SIZE := 54.0
	var old_parent := btn_confirm_craft.get_parent()
	if old_parent != null and old_parent != _astrolabe_dial:
		old_parent.remove_child(btn_confirm_craft)
		_astrolabe_dial.add_child(btn_confirm_craft)
	elif old_parent == null:
		_astrolabe_dial.add_child(btn_confirm_craft)

	btn_confirm_craft.text = "合成"
	btn_confirm_craft.focus_mode = Control.FOCUS_NONE
	btn_confirm_craft.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_confirm_craft.custom_minimum_size = Vector2(CENTER_BTN_SIZE, CENTER_BTN_SIZE)
	btn_confirm_craft.size = Vector2(CENTER_BTN_SIZE, CENTER_BTN_SIZE)
	btn_confirm_craft.position = dial_center - Vector2(CENTER_BTN_SIZE * 0.5, CENTER_BTN_SIZE * 0.5)
	btn_confirm_craft.z_index = 10
	btn_confirm_craft.add_theme_font_size_override("font_size", 14)
	btn_confirm_craft.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
	btn_confirm_craft.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.72, 1.0))
	btn_confirm_craft.add_theme_color_override("font_pressed_color", Color(0.18, 0.12, 0.02, 1.0))

	var sb_norm := ThemeStyles.make_flat_style(Color(0.10, 0.12, 0.20, 0.95), ThemeStyles.COLOR_GOLD_ACCENT, 27, 2)
	sb_norm.shadow_color = Color(1.0, 0.84, 0.20, 0.45)
	sb_norm.shadow_size = 10
	var sb_hover := ThemeStyles.make_flat_style(Color(0.22, 0.18, 0.06, 0.98), Color(1.0, 0.92, 0.45, 1.0), 27, 2)
	sb_hover.shadow_color = Color(1.0, 0.86, 0.25, 0.75)
	sb_hover.shadow_size = 14
	var sb_press := ThemeStyles.make_flat_style(ThemeStyles.COLOR_GOLD_ACCENT, Color(1.0, 0.96, 0.75, 1.0), 27, 2)
	var sb_dis := ThemeStyles.make_flat_style(Color(0.08, 0.09, 0.14, 0.72), Color(0.35, 0.38, 0.46, 0.55), 27, 1)

	btn_confirm_craft.add_theme_stylebox_override("normal", sb_norm)
	btn_confirm_craft.add_theme_stylebox_override("hover", sb_hover)
	btn_confirm_craft.add_theme_stylebox_override("pressed", sb_press)
	btn_confirm_craft.add_theme_stylebox_override("disabled", sb_dis)

func _apply_astrolabe_slot_style(s_btn: Button, is_selected: bool, is_used: bool, is_craftable: bool = true) -> void:
	if s_btn == null:
		return
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(999)
	if is_selected:
		sb.bg_color = Color(0.32, 0.25, 0.06, 0.45)
		sb.border_color = Color(1.0, 0.86, 0.18, 1.0)
		sb.set_border_width_all(3)
		sb.shadow_color = Color(1.0, 0.80, 0.12, 0.85)
		sb.shadow_size = 8
	elif is_used:
		sb.bg_color = Color(0.08, 0.10, 0.14, 0.55)
		sb.border_color = Color(0.30, 0.34, 0.40, 0.5)
		sb.set_border_width_all(1)
	elif is_craftable:
		sb.bg_color = Color(0.24, 0.18, 0.04, 0.30)
		sb.border_color = Color(1.0, 0.84, 0.32, 0.92)
		sb.set_border_width_all(2)
		sb.shadow_color = Color(1.0, 0.80, 0.22, 0.55)
		sb.shadow_size = 5
	else:
		sb.bg_color = Color(0.05, 0.06, 0.09, 0.45)
		sb.border_color = Color(0.35, 0.38, 0.44, 0.45)
		sb.set_border_width_all(1)
	s_btn.add_theme_stylebox_override("normal", sb)
	s_btn.add_theme_stylebox_override("hover", sb)
	s_btn.add_theme_stylebox_override("pressed", sb)
	s_btn.add_theme_stylebox_override("disabled", sb)

func _apply_astrolabe_tag_style(tag_btn: Button, is_selected: bool, is_used: bool, is_craftable: bool = true) -> void:
	if tag_btn == null:
		return
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 4.0
	sb.content_margin_right = 4.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	if is_selected:
		sb.bg_color = Color(0.28, 0.22, 0.05, 0.92)
		sb.border_color = Color(1.0, 0.86, 0.18, 1.0)
		sb.set_border_width_all(2)
		tag_btn.add_theme_color_override("font_color", Color(1.0, 0.95, 0.72, 1.0))
	elif is_used:
		sb.bg_color = Color(0.08, 0.10, 0.14, 0.70)
		sb.border_color = Color(0.24, 0.28, 0.34, 0.50)
		sb.set_border_width_all(1)
		tag_btn.add_theme_color_override("font_color", Color(0.45, 0.50, 0.58, 0.75))
	elif is_craftable:
		sb.bg_color = Color(0.14, 0.16, 0.22, 0.94)
		sb.border_color = Color(0.98, 0.82, 0.34, 0.90)
		sb.set_border_width_all(1)
		sb.shadow_color = Color(1.0, 0.80, 0.22, 0.38)
		sb.shadow_size = 4
		tag_btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84, 1.0))
	else:
		sb.bg_color = Color(0.06, 0.08, 0.12, 0.72)
		sb.border_color = Color(0.28, 0.32, 0.38, 0.45)
		sb.set_border_width_all(1)
		tag_btn.add_theme_color_override("font_color", Color(0.48, 0.52, 0.60, 0.78))
	tag_btn.add_theme_stylebox_override("normal", sb)
	tag_btn.add_theme_stylebox_override("hover", sb)
	tag_btn.add_theme_stylebox_override("pressed", sb)
	tag_btn.add_theme_stylebox_override("disabled", sb)

func _apply_astrolabe_slot_style_legacy_removed() -> void:
	pass

func _bind_hover_tips() -> void:
	for r_id in recipe_buttons:
		var btn: Button = recipe_buttons[r_id]
		if btn != null:
			btn.set_meta("recipe_id", r_id)
			for conn in btn.mouse_entered.get_connections():
				if conn.callable.get_method() == "_on_recipe_button_mouse_entered":
					btn.mouse_entered.disconnect(conn.callable)
			btn.mouse_entered.connect(_on_recipe_button_mouse_entered.bind(btn))
			if not btn.mouse_exited.is_connected(_on_tooltip_mouse_exited):
				btn.mouse_exited.connect(_on_tooltip_mouse_exited)

	if heart_count_label != null:
		heart_count_label.mouse_filter = Control.MOUSE_FILTER_PASS
		if not heart_count_label.mouse_entered.is_connected(_on_heart_hovered):
			heart_count_label.mouse_entered.connect(_on_heart_hovered)
		if not heart_count_label.mouse_exited.is_connected(_on_tooltip_mouse_exited):
			heart_count_label.mouse_exited.connect(_on_tooltip_mouse_exited)

func _on_recipe_button_mouse_entered(btn: Button) -> void:
	var r_id = btn.get_meta("recipe_id", null)
	if r_id != null:
		_on_recipe_btn_hovered(r_id, btn)

func _on_recipe_btn_hovered(r_id: Variant, btn: Button) -> void:
	var hand := []
	var is_used: bool = false
	var st := _get_state()
	if st != null:
		var cur_seat: int = st.current_seat_id
		var p_state: PlayerState = st.get_player(cur_seat)
		if p_state != null:
			hand = p_state.hand
		if st.resources != null:
			is_used = st.is_recipe_used(r_id)
	var data := TooltipData.build_recipe_tooltip_data(r_id, hand, is_used)
	data.source_node = btn
	_emit_tooltip(data)

func _on_heart_hovered() -> void:
	var cur_h: int = 3
	var max_h: int = 3
	var st := _get_state()
	if st != null and st.resources != null:
		cur_h = st.resources.available_hearts
		max_h = st.resources.max_hearts
	var data := TooltipData.build_heart_tooltip_data(cur_h, max_h)
	data.source_node = heart_count_label
	_emit_tooltip(data)

func _on_tooltip_mouse_exited() -> void:
	_emit_tooltip_canceled(false)

func setup_recipe_tokens() -> void:
	jewel_token_nodes.clear()
	for i in range(RuleEngine.ALL_RECIPES.size()):
		var r_id: StringName = RuleEngine.ALL_RECIPES[i]
		var btn: Button = recipe_buttons.get(r_id, null)
		if btn == null:
			continue

		# 确保配方按钮有内嵌 JewelToken 宝石代币
		var jewel_tok: ResourceToken = btn.get_node_or_null("JewelToken") as ResourceToken
		if jewel_tok == null:
			jewel_tok = PREFAB_TOKEN.instantiate()
			jewel_tok.name = "JewelToken"
			jewel_tok.token_type = ResourceToken.TokenType.JEWEL
			jewel_tok.token_size = 20.0
			jewel_tok.set_anchors_preset(Control.PRESET_CENTER_LEFT)
			jewel_tok.offset_left = 6.0
			jewel_tok.offset_top = -10.0
			jewel_tok.offset_right = 26.0
			jewel_tok.offset_bottom = 10.0
			btn.add_child(jewel_tok)
			jewel_tok.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			jewel_tok.mouse_filter = Control.MOUSE_FILTER_IGNORE

		jewel_token_nodes.append(jewel_tok)

		# 配方 8 专属：再嵌入一颗金黄色星星 UI
		if r_id == RuleEngine.RECIPE_8:
			var star_tok: ResourceToken = btn.get_node_or_null("StarToken") as ResourceToken
			if star_tok == null:
				star_tok = PREFAB_TOKEN.instantiate()
				star_tok.name = "StarToken"
				star_tok.token_type = ResourceToken.TokenType.STAR
				star_tok.token_size = 18.0
				star_tok.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
				star_tok.offset_left = -24.0
				star_tok.offset_top = -9.0
				star_tok.offset_right = -6.0
				star_tok.offset_bottom = 9.0
				btn.add_child(star_tok)
				star_tok.mouse_filter = Control.MOUSE_FILTER_IGNORE
			else:
				star_tok.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _on_render(state: GameState) -> void:
	refresh_resources(state)

func refresh_resources(state: GameState) -> void:
	if state == null:
		return
	var res := state.resources

	# 心心托盘
	if heart_tray != null:
		if heart_token_nodes.size() != res.max_hearts:
			for child in heart_tray.get_children():
				child.queue_free()
			heart_token_nodes.clear()
			for i in range(res.max_hearts):
				var tok: ResourceToken = PREFAB_TOKEN.instantiate()
				tok.set_token(ResourceToken.TokenType.HEART, i < res.available_hearts)
				heart_tray.add_child(tok)
				heart_token_nodes.append(tok)
		else:
			for i in range(res.max_hearts):
				var tok: ResourceToken = heart_token_nodes[i]
				var is_avail := (i < res.available_hearts)
				tok.flip_to(is_avail, true)

	if heart_count_label != null:
		heart_count_label.text = tr(LocalizationKeys.UI_BOARD_HEART_COUNT_FMT) % [res.available_hearts, res.max_hearts, res.spent_hearts]

	# 独立宝石计数 Label（若场景存在，赋值更新以保证单测兼容性）
	if jewel_count_label != null:
		jewel_count_label.text = tr(LocalizationKeys.UI_BOARD_JEWEL_COUNT_FMT) % [res.jewel_count, res.max_jewels]

	refresh_workshop_recipes(state)

func _get_current_hand_cards(state: GameState) -> Array:
	var cards: Array = []
	if state == null:
		return cards
	var p: PlayerState = state.get_player(state.current_seat_id)
	if p == null:
		return cards
	for cid in p.hand:
		var c := state.get_card(cid)
		if c != null:
			cards.append(c)
	return cards

func refresh_workshop_recipes(state: GameState) -> void:
	if state == null:
		return
	var has_unpurified := state.has_unpurified_eternal()
	var hand_cards := _get_current_hand_cards(state) if has_unpurified else []
	for r_id in RuleEngine.ALL_RECIPES:
		var btn: Button = recipe_buttons.get(r_id, null)
		if btn == null:
			continue
		var is_used: bool = state.is_recipe_used(r_id)
		var is_craftable: bool = has_unpurified and (not is_used) and TooltipData.can_craft_recipe(r_id, hand_cards)

		var j_tok: ResourceToken = btn.get_node_or_null("JewelToken") as ResourceToken
		if j_tok == null:
			j_tok = btn.find_child("JewelToken", true, false) as ResourceToken
		if j_tok != null:
			j_tok.set_token(ResourceToken.TokenType.JEWEL, not is_used)

		if r_id == RuleEngine.RECIPE_8:
			var s_tok: ResourceToken = btn.get_node_or_null("StarToken") as ResourceToken
			if s_tok == null:
				s_tok = btn.find_child("StarToken", true, false) as ResourceToken
			if s_tok != null:
				s_tok.set_token(ResourceToken.TokenType.STAR, not is_used)

		if is_used:
			btn.disabled = true
			btn.modulate = ThemeStyles.COLOR_BTN_USED_DIM
		else:
			btn.disabled = not has_unpurified
			btn.modulate = Color.WHITE if has_unpurified else ThemeStyles.COLOR_BTN_NO_TARGET_DIM

		var dial_mod := ThemeStyles.COLOR_BTN_USED_DIM if is_used else (
			ThemeStyles.COLOR_BTN_NO_TARGET_DIM if not has_unpurified else (
				Color(1.08, 1.08, 1.0, 1.0) if is_craftable else Color(0.55, 0.58, 0.65, 0.72)
			)
		)

		var dial_btn: Button = _astrolabe_slots.get(r_id, null)
		if dial_btn != null:
			var d_tok := dial_btn.get_node_or_null("DialJewelToken") as ResourceToken
			if d_tok != null:
				d_tok.set_token(ResourceToken.TokenType.JEWEL, not is_used)
			dial_btn.disabled = btn.disabled
			dial_btn.modulate = dial_mod
			_apply_astrolabe_slot_style(dial_btn, false, is_used, is_craftable)

		var tag_btn: Button = _astrolabe_tags.get(r_id, null)
		if tag_btn != null:
			tag_btn.text = btn.text
			tag_btn.disabled = btn.disabled
			tag_btn.modulate = dial_mod
			_apply_astrolabe_tag_style(tag_btn, false, is_used, is_craftable)

func highlight_active_recipe(
	active_recipe_id: StringName,
	state: GameState,
	new_state: InputStateMachine.State = InputStateMachine.State.IDLE,
	ctx: StateChangeContext = null
) -> void:
	var has_unpurified := state != null and state.has_unpurified_eternal()
	var hand_cards := _get_current_hand_cards(state) if has_unpurified else []
	for r_id in recipe_buttons:
		var btn: Button = recipe_buttons[r_id]
		var is_used: bool = (state != null and state.is_recipe_used(r_id))
		var is_sel: bool = (StringName(r_id) == active_recipe_id)
		var is_craftable: bool = has_unpurified and (not is_used) and TooltipData.can_craft_recipe(r_id, hand_cards)
		if btn != null:
			if is_sel:
				btn.modulate = ThemeStyles.COLOR_PULSE_ABILITY
			elif not is_used:
				btn.modulate = Color.WHITE
		var base_mod := ThemeStyles.COLOR_BTN_USED_DIM if is_used else (
			ThemeStyles.COLOR_BTN_NO_TARGET_DIM if not has_unpurified else (
				Color(1.08, 1.08, 1.0, 1.0) if is_craftable else Color(0.55, 0.58, 0.65, 0.72)
			)
		)
		var dial_btn: Button = _astrolabe_slots.get(r_id, null)
		if dial_btn != null:
			_apply_astrolabe_slot_style(dial_btn, is_sel, is_used, is_craftable)
			dial_btn.modulate = ThemeStyles.COLOR_PULSE_ABILITY if is_sel else base_mod
		var tag_btn: Button = _astrolabe_tags.get(r_id, null)
		if tag_btn != null:
			_apply_astrolabe_tag_style(tag_btn, is_sel, is_used, is_craftable)
			tag_btn.modulate = ThemeStyles.COLOR_PULSE_ABILITY if is_sel else base_mod
	_update_craft_confirm_button_fx(new_state, state, ctx)

func _update_craft_confirm_button_fx(new_state: InputStateMachine.State, state: GameState, ctx: StateChangeContext) -> void:
	_craft_btn_tween_group.kill_tag(&"craft_btn_pulse")
	if btn_confirm_craft == null or not is_instance_valid(btn_confirm_craft):
		return
	btn_confirm_craft.pivot_offset = btn_confirm_craft.size * 0.5
	if new_state != InputStateMachine.State.CRAFT_MODE or state == null or ctx == null:
		btn_confirm_craft.scale = Vector2.ONE
		btn_confirm_craft.modulate = Color.WHITE
		return

	var needed: int = InputStateMachine.get_recipe_required_card_count(ctx.recipe)
	var has_enough_cards: bool = needed > 0 and ctx.selected_cards.size() >= needed
	var has_target: bool = (ctx.target_slot >= 0 or ctx.target_eternal != &"") and state.has_unpurified_eternal()
	var is_ready: bool = has_enough_cards and has_target and not ctx.is_locked
	if is_ready:
		btn_confirm_craft.modulate = Color.WHITE
		if btn_confirm_craft.is_inside_tree() and not _craft_btn_tween_group.is_reduce_motion():
			var tw := _craft_btn_tween_group.create_tween(btn_confirm_craft, &"craft_btn_pulse")
			if tw != null:
				tw.set_loops()
				tw.tween_property(btn_confirm_craft, "scale", Vector2(1.13, 1.13), 0.48).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				tw.parallel().tween_property(btn_confirm_craft, "modulate", Color(1.22, 1.15, 0.72, 1.0), 0.48).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				tw.tween_property(btn_confirm_craft, "scale", Vector2.ONE, 0.48).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				tw.parallel().tween_property(btn_confirm_craft, "modulate", Color.WHITE, 0.48).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		btn_confirm_craft.scale = Vector2.ONE
		btn_confirm_craft.modulate = Color(0.82, 0.84, 0.90, 0.88)

## 获取指定配方的宝石飞行起点全局坐标
func get_recipe_jewel_start_pos(recipe_id: StringName) -> Vector2:
	if recipe_id != &"" and _astrolabe_slots.has(recipe_id):
		var dial_btn: Button = _astrolabe_slots[recipe_id]
		if dial_btn != null and is_instance_valid(dial_btn) and dial_btn.is_inside_tree():
			return dial_btn.global_position + dial_btn.size * 0.5
	if recipe_id != &"" and recipe_buttons.has(recipe_id):
		var btn: Button = recipe_buttons[recipe_id]
		if btn != null and is_instance_valid(btn) and btn.is_inside_tree():
			var j_tok: Control = btn.get_node_or_null("JewelToken") as Control
			if j_tok != null and j_tok.is_inside_tree():
				return j_tok.global_position + j_tok.size * 0.5
			return btn.global_position + btn.size * 0.5
	if btn_confirm_craft != null and is_instance_valid(btn_confirm_craft) and btn_confirm_craft.is_inside_tree():
		return btn_confirm_craft.global_position + btn_confirm_craft.size * 0.5
	if jewel_workshop != null and is_instance_valid(jewel_workshop) and jewel_workshop.is_inside_tree():
		return jewel_workshop.global_position + jewel_workshop.size * 0.5
	if _board_view != null and is_instance_valid(_board_view):
		return _board_view.global_position
	return Vector2.ZERO

func _on_dispose() -> void:
	_craft_btn_tween_group.kill_all()
	for r_id in recipe_buttons:
		var btn: Button = recipe_buttons[r_id]
		if btn != null and is_instance_valid(btn):
			for conn in btn.mouse_entered.get_connections():
				if conn.callable.get_method() == "_on_recipe_button_mouse_entered":
					btn.mouse_entered.disconnect(conn.callable)
			if btn.mouse_exited.is_connected(_on_tooltip_mouse_exited):
				btn.mouse_exited.disconnect(_on_tooltip_mouse_exited)
	if heart_count_label != null and is_instance_valid(heart_count_label):
		if heart_count_label.mouse_entered.is_connected(_on_heart_hovered):
			heart_count_label.mouse_entered.disconnect(_on_heart_hovered)
		if heart_count_label.mouse_exited.is_connected(_on_tooltip_mouse_exited):
			heart_count_label.mouse_exited.disconnect(_on_tooltip_mouse_exited)
	recipe_buttons.clear()
	heart_token_nodes.clear()
	jewel_token_nodes.clear()
	heart_tray = null
	jewel_grid = null
	heart_count_label = null
	jewel_count_label = null
	btn_confirm_craft = null
	jewel_workshop = null
