# 合成宝石行动命令 (消耗手牌打入河流，合成宝石并可选择安抚诅咒)
class_name CraftJewelCommand
extends GameCommand

var recipe_id: StringName = &""
var ingredient_card_ids: Array[int] = []
var target_curse_to_appease: StringName = &""

func _init(
	p_seat: int = -1,
	p_recipe: StringName = &"",
	p_ingredients: Array[int] = [],
	p_appease: StringName = &""
) -> void:
	super._init(ActionType.CRAFT_JEWEL, p_seat)
	recipe_id = p_recipe
	ingredient_card_ids = p_ingredients.duplicate()
	target_curse_to_appease = p_appease
