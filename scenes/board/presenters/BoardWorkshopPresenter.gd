# 宝石工坊与资源表现调度器 (负责 2x4 配方按钮状态、心心与宝石代币翻面)
class_name BoardWorkshopPresenter
extends RefCounted

const PREFAB_TOKEN := preload("res://scenes/components/ResourceToken.tscn")

var view: BoardView
var recipe_buttons: Dictionary = {}
var heart_token_nodes: Array[ResourceToken] = []
var jewel_token_nodes: Array[ResourceToken] = []
var heart_tray: BoxContainer = null
var jewel_grid: GridContainer = null
var heart_count_label: Label = null
var jewel_count_label: Label = null

func setup(
	p_view: BoardView,
	p_recipe_btns: Dictionary,
	p_heart_tray: BoxContainer,
	p_jewel_grid: GridContainer,
	p_heart_lbl: Label,
	p_jewel_lbl: Label,
	p_heart_tokens: Array[ResourceToken],
	p_jewel_tokens: Array[ResourceToken]
) -> void:
	view = p_view
	recipe_buttons = p_recipe_btns
	heart_tray = p_heart_tray
	jewel_grid = p_jewel_grid
	heart_count_label = p_heart_lbl
	jewel_count_label = p_jewel_lbl
	heart_token_nodes = p_heart_tokens
	jewel_token_nodes = p_jewel_tokens
	setup_recipe_tokens()
	if view:
		view.jewel_token_nodes = jewel_token_nodes

func setup_recipe_tokens() -> void:
	jewel_token_nodes.clear()
	for i in range(8):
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

func dispose() -> void:
	view = null
	recipe_buttons.clear()
	heart_token_nodes.clear()
	jewel_token_nodes.clear()
	heart_tray = null
	jewel_grid = null
	heart_count_label = null
	jewel_count_label = null

func refresh_resources(state: GameState) -> void:
	if state == null:
		return
	var res := state.resources
	
	# 心心托盘
	if heart_tray:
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
				
	if heart_count_label:
		heart_count_label.text = "心心 %d/%d (已翻面 %d)" % [res.available_hearts, res.max_hearts, res.spent_hearts]
	
	# 独立宝石计数 Label（若场景存在，赋值更新以保证单测兼容性）
	if jewel_count_label:
		jewel_count_label.text = "宝石工坊: %d/%d 宝石 (即造即献)" % [res.jewel_count, res.max_jewels]

	refresh_workshop_recipes(state)

func refresh_workshop_recipes(state: GameState) -> void:
	if state == null:
		return
	var has_unpurified := state.has_unpurified_eternal()
	for r_id in RuleEngine.ALL_RECIPES:
		var btn: Button = recipe_buttons.get(r_id, null)
		if btn:
			var is_used: bool = state.is_recipe_used(r_id)
			
			# 更新配方内嵌翡翠宝石代币状态 (未消耗: 可用翡翠亮绿; 已消耗: 暗石凹槽态)
			var j_tok: ResourceToken = btn.get_node_or_null("JewelToken") as ResourceToken
			if j_tok == null:
				j_tok = btn.find_child("JewelToken", true, false) as ResourceToken
			if j_tok:
				j_tok.set_token(ResourceToken.TokenType.JEWEL, not is_used)
				
			# 若为配方 8，同步更新内嵌金黄色星星 UI 状态
			if r_id == RuleEngine.RECIPE_8:
				var s_tok: ResourceToken = btn.get_node_or_null("StarToken") as ResourceToken
				if s_tok == null:
					s_tok = btn.find_child("StarToken", true, false) as ResourceToken
				if s_tok:
					s_tok.set_token(ResourceToken.TokenType.STAR, not is_used)
			
			if is_used:
				btn.disabled = true
				btn.modulate = Color(0.4, 0.4, 0.4, 0.5)
			else:
				btn.disabled = not has_unpurified
				btn.modulate = Color.WHITE if has_unpurified else Color(0.7, 0.7, 0.7, 0.7)

func highlight_active_recipe(active_recipe_id: StringName, state: GameState) -> void:
	for r_id in recipe_buttons:
		var btn: Button = recipe_buttons[r_id]
		if btn:
			if r_id == active_recipe_id:
				btn.modulate = Color(1.2, 1.2, 1.0, 1.0)
			elif state != null and not state.is_recipe_used(r_id):
				btn.modulate = Color.WHITE
