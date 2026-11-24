# 打出卡牌行动命令 (可打入场域插槽、生命之河、右上角关卡板块区或弃牌旋涡)
class_name PlayCardCommand
extends GameCommand

enum DestinationType {
	FIELD,       # 打入场域插槽
	RIVER,       # 打入生命之河
	STAGE_ZONE,  # 打入右上角关卡板块区 (A 组能力牌激活星 6)
	VORTEX       # 打入弃牌区/旋涡 (能力牌直接结算)
}

var destination: DestinationType = DestinationType.FIELD
var card_instance_id: int = 0
var field_row: int = -1
var field_slot: int = -1
var chosen_eternal_id: StringName = &""
var is_rotated: bool = false

# 能力卡专属结算参数
var ability_recipe_id: StringName = &""          # 女巫：免素材指定的配方 (RECIPE_1~7)
var ability_target_shrine_slot: int = -1         # 女巫：指定解咒的目标神座
var ability_target_eternal_id: StringName = &""  # 女巫：指定解咒的目标永恒者 ID
var ability_target_cards: Array[int] = []        # 克拉肯/美杜莎：目标卡牌列表 (河流捞牌或弃牌堆 R 牌)
var ability_target_seat_ids: Array[int] = []     # 木乃伊：抽牌目标席位列表
var ability_params: Dictionary = {}              # 预留透传参数

func _init(
	p_seat: int = -1,
	p_card_id: int = 0,
	p_dest: DestinationType = DestinationType.FIELD,
	p_row: int = -1,
	p_slot: int = -1,
	p_chosen_eternal: StringName = &"",
	p_is_rotated: bool = false,
	p_ability_cards: Array = [],
	p_recipe_id: StringName = &"",
	p_shrine_slot: int = -1
) -> void:
	super._init(ActionType.PLAY_CARD, p_seat)
	card_instance_id = p_card_id
	destination = p_dest
	field_row = p_row
	field_slot = p_slot
	chosen_eternal_id = p_chosen_eternal
	is_rotated = p_is_rotated
	ability_recipe_id = p_recipe_id
	ability_target_shrine_slot = p_shrine_slot
	ability_target_cards.clear()
	for c in p_ability_cards:
		ability_target_cards.append(int(c))
