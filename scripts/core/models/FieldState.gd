# 场域插槽与行状态模型 (继承 RefCounted，管理 3 行阶梯动态扩展 4->5->6->7 槽位、行清空圈数与石门封印)
class_name FieldState
extends RefCounted

const ROW_MOUNTAIN: int = 0  # 上层行：山脉 (1↗9 严格递增)
const ROW_CAVE: int = 1      # 中层行：洞穴 (9↘1 严格递减)
const ROW_CAMP: int = 2      # 下层行：营地 (自由放置，无单调性约束)

# ==========================================
# 场地地形常量定义 (对齐官方 10 大场地)
# ==========================================
const TERRAIN_CAMP: StringName = &"camp"           # 营地 (自由互斥)
const TERRAIN_MOUNTAIN: StringName = &"mountain"   # 山脉 (严格升序)
const TERRAIN_CAVE: StringName = &"cave"           # 洞穴 (严格降序)
const TERRAIN_GRASSLAND: StringName = &"grassland" # 草原 (禁 5/6/7)
const TERRAIN_RIVERSIDE: StringName = &"riverside" # 河畔 (仅限奇数)
const TERRAIN_FOREST: StringName = &"forest"       # 森林 (相邻差 != 1)
const TERRAIN_LAKE: StringName = &"lake"           # 湖泊 (红蓝绿黄顺时针轮换)
const TERRAIN_VALLEY: StringName = &"valley"       # 山谷 (仅限偶数 2/4/6/8)
const TERRAIN_DESERT: StringName = &"desert"       # 沙漠 (相邻数值差严格为 1)
const TERRAIN_SWAMP: StringName = &"swamp"         # 沼泽 (仅限数值 <= 5)

const ROWS_COUNT: int = 3
const MIN_SLOTS_PER_ROW: int = 4  # 初始默认可用卡槽长度 (4 格)
const MAX_SLOTS_PER_ROW: int = 7  # 动态阶梯演进最大卡槽长度 (7 格：4 初始 + 3 永恒者空位)
const SLOTS_PER_ROW: int = 4      # 兼容旧代码引用常数 (初始 4 格)
const MAX_LAPS_BEFORE_SEAL: int = 4 # 第 4 回清空后永久封印

# 存储各行插槽中的卡牌 instance_id，空槽用 -1 表示 (3 × 7 物理最大槽位)
var grid: Array = []

# 各行已完成并清空的圈数 (Laps completed: 0~4)
var row_laps: Array[int] = [0, 0, 0]

# 各行当前的可用卡槽容量 (4 -> 5 -> 6 -> 7 格，由复苏事件正式扩展)
var row_capacities: Array[int] = [MIN_SLOTS_PER_ROW, MIN_SLOTS_PER_ROW, MIN_SLOTS_PER_ROW]

# 各行是否已被玄武岩石门永久封印锁死
var row_sealed: Array[bool] = [false, false, false]

## 每行当前生效的场地地形 ID (Array[StringName], 大小为 3)
## 默认新手模式: [TERRAIN_MOUNTAIN, TERRAIN_CAVE, TERRAIN_CAMP]
var row_terrains: Array[StringName] = [TERRAIN_MOUNTAIN, TERRAIN_CAVE, TERRAIN_CAMP]

## 每行配置的动态备选地形牌堆 (Array[Array], 大小为 3, 存放 StringName)
## 标准模式下: row 0=[], row 1=[], row 2 包含混洗后的 4 张卡牌 (开局取出 1 张赋予 row_terrains[2], 剩余 3 张在堆中)
var terrain_decks: Array = [[], [], []]

## 湖泊颜色追踪字典 (记录每行湖泊状态机，结构: {"pending": bool, "last_color": int})
var lake_states: Array[Dictionary] = [
	{"pending": true, "last_color": -1},
	{"pending": true, "last_color": -1},
	{"pending": true, "last_color": -1}
]

## 每行营地卡所在的物理槽位索引（-1 表示该行当前无营地卡）
var row_camp_slots: Array[int] = [-1, -1, -1]

## 场地右上端预置的实体营地奖励卡牌 ID
var reward_camp_card_id: int = -1

func _init() -> void:
	reset()

# 重置场域所有插槽与封印状态
func reset() -> void:
	reward_camp_card_id = -1
	grid.clear()
	for r in range(ROWS_COUNT):
		var row_slots: Array[int] = []
		for s in range(MAX_SLOTS_PER_ROW):
			row_slots.append(-1)
		grid.append(row_slots)
	row_laps = [0, 0, 0]
	row_capacities = [MIN_SLOTS_PER_ROW, MIN_SLOTS_PER_ROW, MIN_SLOTS_PER_ROW]
	row_sealed = [false, false, false]
	row_terrains = [TERRAIN_MOUNTAIN, TERRAIN_CAVE, TERRAIN_CAMP]
	terrain_decks = [[], [], []]
	lake_states = [
		{"pending": true, "last_color": -1},
		{"pending": true, "last_color": -1},
		{"pending": true, "last_color": -1}
	]
	row_camp_slots = [-1, -1, -1]

## 获取指定行营地卡所在插槽索引 (-1 表示该行无营地卡)
func get_row_camp_slot(row: int) -> int:
	if row < 0 or row >= ROWS_COUNT:
		return -1
	return row_camp_slots[row]

## 设置指定行营地卡插槽
func set_row_camp_slot(row: int, slot: int) -> void:
	if row >= 0 and row < ROWS_COUNT:
		row_camp_slots[row] = slot

## 判断指定槽位是否处于营地规则覆盖区 (营地卡自身及右侧后续所有槽位)
func is_slot_under_camp_rule(row: int, slot: int) -> bool:
	if row < 0 or row >= ROWS_COUNT:
		return false
	var camp_slot: int = row_camp_slots[row]
	if camp_slot == -1:
		return false
	return slot >= camp_slot

# 获取指定行当前卡槽容量 (4 ➔ 5 ➔ 6 ➔ 7 格)
func get_row_capacity(row: int) -> int:
	if row < 0 or row >= ROWS_COUNT:
		return MIN_SLOTS_PER_ROW
	return row_capacities[row]

# 该行左侧可用卡槽正式扩展 +1 (最大到 MAX_SLOTS_PER_ROW 7)
func expand_row_capacity(row: int) -> void:
	if row >= 0 and row < ROWS_COUNT:
		row_capacities[row] = clampi(row_capacities[row] + 1, MIN_SLOTS_PER_ROW, MAX_SLOTS_PER_ROW)

# 检查指定插槽序号是否为该行当前的复苏清行触发末槽 (即 slot == capacity - 1)
func is_row_trigger_slot(row: int, slot: int) -> bool:
	if row < 0 or row >= ROWS_COUNT:
		return false
	return slot == get_row_capacity(row) - 1

# 检查指定行是否已被永久封印
func is_row_sealed(row: int) -> bool:
	if row < 0 or row >= ROWS_COUNT:
		return true
	return row_sealed[row]

# 封印指定行
func seal_row(row: int) -> void:
	if row >= 0 and row < ROWS_COUNT:
		row_sealed[row] = true

# 检查是否 3 行全部被封印
func all_rows_sealed() -> bool:
	return row_sealed[0] and row_sealed[1] and row_sealed[2]

# 获取指定槽位的卡牌 instance_id (-1 表示空)
func get_card_at(row: int, slot: int) -> int:
	if row < 0 or row >= ROWS_COUNT or slot < 0 or slot >= MAX_SLOTS_PER_ROW:
		return -1
	return grid[row][slot]

# 设置指定槽位的卡牌 instance_id
func set_card_at(row: int, slot: int, instance_id: int) -> void:
	if row >= 0 and row < ROWS_COUNT and slot >= 0 and slot < MAX_SLOTS_PER_ROW:
		grid[row][slot] = instance_id

# 清空指定槽位
func clear_slot(row: int, slot: int) -> void:
	set_card_at(row, slot, -1)

# 获取指定行的第一个空插槽索引 (0 ~ capacity - 1)，若当前开放槽位全满或已封印返回 -1
func get_first_empty_slot(row: int) -> int:
	if row < 0 or row >= ROWS_COUNT or is_row_sealed(row):
		return -1
	var cap: int = get_row_capacity(row)
	for s in range(cap):
		if grid[row][s] == -1:
			return s
	return -1

# 检查指定行是否已被填满 (当前开放的所有槽位均有牌)
func is_row_full(row: int) -> bool:
	if row < 0 or row >= ROWS_COUNT:
		return false
	var cap: int = get_row_capacity(row)
	for s in range(cap):
		if grid[row][s] == -1:
			return false
	return true

# 官方清空行流程：当末槽放满时清空该行，所有卡牌退场移入弃牌漩涡，并递增圈数
func complete_and_clear_row(row: int) -> Array[int]:
	var cleared_cards: Array[int] = []
	if row < 0 or row >= ROWS_COUNT:
		return cleared_cards

	for s in range(MAX_SLOTS_PER_ROW):
		var cid: int = grid[row][s]
		if cid != -1:
			cleared_cards.append(cid)
		grid[row][s] = -1

	row_camp_slots[row] = -1 # 彻底注销营地卡槽位，恢复原地形
	row_laps[row] += 1
	return cleared_cards

# 官方第 4 回封门流程 (BUG-018)：不清除卡牌，保留场上卡牌展示玄武岩石门封印，并递增圈数
func complete_and_seal_row(row: int) -> void:
	if row < 0 or row >= ROWS_COUNT:
		return
	row_laps[row] += 1
	seal_row(row)

# 获取指定行当前已完成的圈数
func get_row_laps(row: int) -> int:
	if row < 0 or row >= ROWS_COUNT:
		return 0
	return row_laps[row]

# 获取指定行中当前开放槽位中所有已放置卡牌的 instance_id 列表
func get_row_cards(row: int) -> Array[int]:
	var result: Array[int] = []
	if row < 0 or row >= ROWS_COUNT:
		return result
	var cap: int = get_row_capacity(row)
	for s in range(cap):
		var id: int = grid[row][s]
		if id != -1:
			result.append(id)
	return result

# ==========================================
# 动态地形管理 API
# ==========================================

## 获取指定行当前激活生效的地形 ID
func get_row_terrain(row: int) -> StringName:
	if row < 0 or row >= ROWS_COUNT:
		return TERRAIN_CAMP
	return row_terrains[row]

## 设置指定行的当前地形
func set_row_terrain(row: int, terrain_id: StringName) -> void:
	if row >= 0 and row < ROWS_COUNT:
		row_terrains[row] = terrain_id
		reset_lake_state(row)

## 初始化动态地形牌堆 (由 StageRunConfig 或关卡初始化驱动)
## 开局取出牌堆顶部的第 1 张作为当前生效地形，其余留在牌堆中
func init_terrain_deck(row: int, initial_cards: Array[StringName]) -> void:
	if row >= 0 and row < ROWS_COUNT:
		terrain_decks[row] = initial_cards.duplicate()
		if not terrain_decks[row].is_empty():
			var top_terrain: StringName = terrain_decks[row].pop_front()
			row_terrains[row] = top_terrain
			reset_lake_state(row)

## 初始化标准模式下层行混洗牌堆 (森林, 湖泊, 草原, 河畔 4 张地形卡)
func setup_standard_mode_terrains(rng: RandomNumberGenerator = null) -> void:
	var standard_deck: Array[StringName] = [
		TERRAIN_FOREST,
		TERRAIN_LAKE,
		TERRAIN_GRASSLAND,
		TERRAIN_RIVERSIDE
	]
	if rng != null:
		# Fisher-Yates 洗牌
		for i in range(standard_deck.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: StringName = standard_deck[i]
			standard_deck[i] = standard_deck[j]
			standard_deck[j] = tmp
	else:
		push_warning("FieldState.setup_standard_mode_terrains: 未传入确定性 rng，保持固定默认顺序（禁止全局随机 shuffle）")
	
	init_terrain_deck(ROW_CAMP, standard_deck)

## 检查指定行是否存在可轮换的备选地形
func has_next_terrain(row: int) -> bool:
	if row < 0 or row >= ROWS_COUNT:
		return false
	return not terrain_decks[row].is_empty()

## 获取指定行剩余未翻开的地形卡数量
func get_remaining_terrain_count(row: int) -> int:
	if row < 0 or row >= ROWS_COUNT:
		return 0
	return terrain_decks[row].size()

## 轮换并翻开下一张地形卡 (弃置旧卡，翻开新卡，返回结果字典)
func cycle_row_terrain(row: int) -> Dictionary:
	if row < 0 or row >= ROWS_COUNT or terrain_decks[row].is_empty():
		return {
			"old_terrain": get_row_terrain(row),
			"new_terrain": get_row_terrain(row),
			"remaining_count": get_remaining_terrain_count(row),
			"cycled": false
		}
	
	var old_terrain: StringName = row_terrains[row]
	var new_terrain: StringName = terrain_decks[row].pop_front()
	row_terrains[row] = new_terrain
	reset_lake_state(row)
	return {
		"old_terrain": old_terrain,
		"new_terrain": new_terrain,
		"remaining_count": terrain_decks[row].size(),
		"cycled": true
	}

## 重置指定行的湖泊追踪状态
func reset_lake_state(row: int) -> void:
	if row >= 0 and row < ROWS_COUNT:
		lake_states[row] = {"pending": true, "last_color": -1}

# 序列化
func serialize() -> Dictionary:
	var rows_data: Array = []
	for r in range(ROWS_COUNT):
		rows_data.append(grid[r].duplicate())
	
	var decks_data: Array = []
	for r in range(ROWS_COUNT):
		decks_data.append(terrain_decks[r].duplicate())

	return {
		"grid": rows_data,
		"row_laps": row_laps.duplicate(),
		"row_capacities": row_capacities.duplicate(),
		"row_sealed": row_sealed.duplicate(),
		"row_terrains": row_terrains.duplicate(),
		"terrain_decks": decks_data,
		"lake_states": lake_states.duplicate(true),
		"row_camp_slots": row_camp_slots.duplicate(),
		"reward_camp_card_id": reward_camp_card_id
	}

# 反序列化
func deserialize(data: Dictionary) -> void:
	reset()
	var rows_data: Array = data.get("grid", [])
	for r in range(mini(ROWS_COUNT, rows_data.size())):
		var row_list: Array = rows_data[r]
		for s in range(mini(MAX_SLOTS_PER_ROW, row_list.size())):
			grid[r][s] = int(row_list[s])

	row_laps.clear()
	for l in data.get("row_laps", [0, 0, 0]):
		row_laps.append(int(l))

	row_capacities.clear()
	if data.has("row_capacities"):
		for c in data.get("row_capacities", []):
			row_capacities.append(int(c))
	else:
		for r in range(ROWS_COUNT):
			row_capacities.append(clampi(MIN_SLOTS_PER_ROW + row_laps[r], MIN_SLOTS_PER_ROW, MAX_SLOTS_PER_ROW))

	row_sealed.clear()
	for s in data.get("row_sealed", [false, false, false]):
		row_sealed.append(bool(s))

	if data.has("row_terrains"):
		row_terrains.clear()
		for t in data.get("row_terrains", []):
			row_terrains.append(StringName(t))
	else:
		row_terrains = [TERRAIN_MOUNTAIN, TERRAIN_CAVE, TERRAIN_CAMP]

	if data.has("terrain_decks"):
		terrain_decks = [[], [], []]
		var decks: Array = data.get("terrain_decks", [])
		for r in range(mini(ROWS_COUNT, decks.size())):
			for item in decks[r]:
				terrain_decks[r].append(StringName(item))
	else:
		terrain_decks = [[], [], []]

	if data.has("lake_states"):
		lake_states.clear()
		for ls in data.get("lake_states", []):
			var d: Dictionary = ls if ls is Dictionary else {}
			lake_states.append({
				"pending": bool(d.get("pending", true)),
				"last_color": int(d.get("last_color", -1))
			})
	else:
		lake_states = [
			{"pending": true, "last_color": -1},
			{"pending": true, "last_color": -1},
			{"pending": true, "last_color": -1}
		]

	if data.has("row_camp_slots"):
		row_camp_slots.clear()
		for cs in data.get("row_camp_slots", [-1, -1, -1]):
			row_camp_slots.append(int(cs))
	else:
		row_camp_slots = [-1, -1, -1]

	reward_camp_card_id = int(data.get("reward_camp_card_id", -1))
