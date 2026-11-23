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
	
	# 宝石托盘
	if jewel_grid:
		if jewel_token_nodes.size() != res.max_jewels:
			for child in jewel_grid.get_children():
				child.queue_free()
			jewel_token_nodes.clear()
			for i in range(res.max_jewels):
				var tok: ResourceToken = PREFAB_TOKEN.instantiate()
				tok.set_token(ResourceToken.TokenType.JEWEL, i < res.jewel_count)
				jewel_grid.add_child(tok)
				jewel_token_nodes.append(tok)
		else:
			for i in range(res.max_jewels):
				var tok: ResourceToken = jewel_token_nodes[i]
				var has_jewel := (i < res.jewel_count)
				tok.flip_to(has_jewel, false)
				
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
