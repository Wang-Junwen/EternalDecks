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
	if jewel_workshop.get_node_or_null("ArtWorkshopAstrolabeBg") != null:
		return
	var tex := ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_JEWEL_WORKSHOP_ASTROLABE)
	if tex == null:
		return
	var bg := TextureRect.new()
	bg.name = "ArtWorkshopAstrolabeBg"
	bg.texture = tex
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.modulate = Color(1, 1, 1, 0.18)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	jewel_workshop.add_child(bg)
	jewel_workshop.move_child(bg, 0)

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

func refresh_workshop_recipes(state: GameState) -> void:
	if state == null:
		return
	var has_unpurified := state.has_unpurified_eternal()
	for r_id in RuleEngine.ALL_RECIPES:
		var btn: Button = recipe_buttons.get(r_id, null)
		if btn == null:
			continue
		var is_used: bool = state.is_recipe_used(r_id)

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

func highlight_active_recipe(active_recipe_id: StringName, state: GameState) -> void:
	for r_id in recipe_buttons:
		var btn: Button = recipe_buttons[r_id]
		if btn != null:
			if r_id == active_recipe_id:
				btn.modulate = ThemeStyles.COLOR_PULSE_ABILITY
			elif state != null and not state.is_recipe_used(r_id):
				btn.modulate = Color.WHITE

## 获取指定配方的宝石飞行起点全局坐标
func get_recipe_jewel_start_pos(recipe_id: StringName) -> Vector2:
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
