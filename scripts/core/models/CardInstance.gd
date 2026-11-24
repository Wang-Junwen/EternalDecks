# 运行时卡牌唯一实例 (继承 RefCounted，持有独立 ID 与容器位置)
class_name CardInstance
extends RefCounted

enum Zone {
	UNKNOWN,
	PLAYER_DECK,    # 玩家私有牌库
	PLAYER_HAND,    # 玩家私有手牌
	PLAYER_DISCARD, # 玩家私有弃牌区
	FIELD,          # 场域插槽
	RIVER,          # 生命之河
	VORTEX,         # 弃牌旋涡
	ETERNAL_POOL,   # 永恒者未唤醒牌库池
	STAGE_ZONE      # 关卡板块区 (如放置 A 组能力牌)
}

var instance_id: int = 0
var definition: CardDefinition
var owner_seat_id: int = -1                 # 归属魔像席位 (0: Golem A, 1: Golem B, 2: Golem C, -1: 公共)
var current_zone: Zone = Zone.UNKNOWN       # 当前所在容器区域
var slot_coord: Vector2i = Vector2i(-1, -1) # 若在场域中，存储 (row, col)；否则为 (-1, -1)
var is_face_down: bool = false              # 是否面朝下 (用于 Pass-and-Play 传牌隐私)
var is_rotated: bool = false                # 是否旋转 180° (双色卡边缘对调)
var modifiers: Array[CardModifier] = []     # 临时修饰器列表

static var _active_instances: Dictionary = {}

static func get_instance_by_id(id: int) -> CardInstance:
	if _active_instances.has(id):
		var w = _active_instances[id]
		if w is WeakRef:
			return w.get_ref() as CardInstance
		elif w is CardInstance:
			return w as CardInstance
	return null

static func register_instance(inst: CardInstance) -> void:
	if inst != null and inst.instance_id > 0:
		_active_instances[inst.instance_id] = weakref(inst)

func _init(p_id: int = 0, p_def: CardDefinition = null, p_owner: int = -1) -> void:
	instance_id = p_id
	definition = p_def
	owner_seat_id = p_owner
	if p_id > 0:
		_active_instances[p_id] = weakref(self)

# 检查是否为营地奖励卡
func is_camp_reward() -> bool:
	return definition != null and definition.card_type == CardDefinition.CardType.CAMP_REWARD

# 检查是否为万能稀有神鹿卡 (R 牌)
func is_rare_wild() -> bool:
	if definition != null and definition.is_rare_wild():
		return true
	if definition != null and definition.ability_id == &"ABILITY_MINOTAUR" and current_zone == Zone.FIELD:
		return true
	return false

# 获取卡牌左半侧边缘物理颜色 (打出时与左侧卡牌右边缘相接)
func get_left_color() -> CardDefinition.CardColor:
	if definition == null or is_camp_reward():
		return CardDefinition.CardColor.NONE
	if is_rare_wild():
		return CardDefinition.CardColor.NONE
	if definition.secondary_color == CardDefinition.CardColor.NONE:
		return definition.primary_color
	return definition.secondary_color if is_rotated else definition.primary_color

# 获取卡牌右半侧边缘物理颜色 (打出时与右侧卡牌左边缘相接)
func get_right_color() -> CardDefinition.CardColor:
	if definition == null or is_camp_reward():
		return CardDefinition.CardColor.NONE
	if is_rare_wild():
		return CardDefinition.CardColor.NONE
	if definition.secondary_color == CardDefinition.CardColor.NONE:
		return definition.primary_color
	return definition.primary_color if is_rotated else definition.secondary_color

# 获取经过临时修饰器修正后的实际数值
func get_effective_number() -> int:
	if definition == null or is_camp_reward():
		return 0
	var val: int = definition.number_value
	for mod in modifiers:
		if mod.modifier_type == CardModifier.ModifierType.MODIFY_NUMBER:
			val += mod.int_param
	return val

# 检查是否包含指定颜色
func has_color(color: CardDefinition.CardColor) -> bool:
	if definition == null or is_camp_reward():
		return false
	if definition.primary_color == color or definition.secondary_color == color:
		return true
	for mod in modifiers:
		if mod.modifier_type == CardModifier.ModifierType.ADD_COLOR and mod.int_param == int(color):
			return true
	return false

# 检查是否为稀有卡
func is_rare() -> bool:
	return definition != null and definition.is_rare()

# 检查是否为游戏结束卡
func is_game_over_card() -> bool:
	return definition != null and definition.card_type == CardDefinition.CardType.GAME_OVER_CARD
