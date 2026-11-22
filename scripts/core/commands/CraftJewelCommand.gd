# 合成宝石行动命令 (消耗手牌打入河流，合成宝石并供奉复苏永恒者)
class_name CraftJewelCommand
extends GameCommand

var recipe_id: StringName = &""
var ingredient_card_ids: Array[int] = []
var target_shrine_slot: int = -1 # 指定供奉的神座索引 (0~8)；若为 -1 则采用默认消歧规则：从左至右首个未供奉神明

func _init(
	p_seat: int = -1,
	p_recipe: StringName = &"",
	p_ingredients: Array[int] = [],
	p_target_slot: Variant = -1,
	_p_legacy_curse: Variant = null
) -> void:
	super._init(ActionType.CRAFT_JEWEL, p_seat)
	recipe_id = p_recipe
	ingredient_card_ids = p_ingredients.duplicate()
	if p_target_slot is int:
		target_shrine_slot = p_target_slot
	else:
		target_shrine_slot = -1
