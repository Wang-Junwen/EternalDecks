# 场域插槽与行状态模型 (继承 RefCounted，管理 3 行阶梯动态扩展 4->5->6 槽位、行清空圈数与石门封印)
class_name FieldState
extends RefCounted

const ROW_MOUNTAIN: int = 0  # 上层行：山脉 (1↗9 严格递增)
const ROW_CAVE: int = 1      # 中层行：洞穴 (9↘1 严格递减)
const ROW_CAMP: int = 2      # 下层行：营地 (自由放置，无单调性约束)

const ROWS_COUNT: int = 3
const MIN_SLOTS_PER_ROW: int = 4  # 初始默认可用卡槽长度 (4 格)
const MAX_SLOTS_PER_ROW: int = 6  # 动态阶梯演进最大卡槽长度 (6 格)
const SLOTS_PER_ROW: int = 4      # 兼容旧代码引用常数 (初始 4 格)
const MAX_LAPS_BEFORE_SEAL: int = 4 # 第 4 回清空后永久封印

# 存储各行插槽中的卡牌 instance_id，空槽用 -1 表示 (3 × 6 物理最大槽位)
var grid: Array = []

# 各行已完成并清空的圈数 (Laps completed: 0~4)
var row_laps: Array[int] = [0, 0, 0]

# 各行当前的可用卡槽容量 (4 -> 5 -> 6 格，由复苏事件正式扩展)
var row_capacities: Array[int] = [MIN_SLOTS_PER_ROW, MIN_SLOTS_PER_ROW, MIN_SLOTS_PER_ROW]

# 各行是否已被玄武岩石门永久封印锁死
var row_sealed: Array[bool] = [false, false, false]

func _init() -> void:
	reset()

# 重置场域所有插槽与封印状态
func reset() -> void:
	grid.clear()
	for r in range(ROWS_COUNT):
		var row_slots: Array[int] = []
		for s in range(MAX_SLOTS_PER_ROW):
			row_slots.append(-1)
		grid.append(row_slots)
	row_laps = [0, 0, 0]
	row_capacities = [MIN_SLOTS_PER_ROW, MIN_SLOTS_PER_ROW, MIN_SLOTS_PER_ROW]
	row_sealed = [false, false, false]

# 获取指定行当前卡槽容量 (4 ➔ 5 ➔ 6 格)
func get_row_capacity(row: int) -> int:
	if row < 0 or row >= ROWS_COUNT:
		return MIN_SLOTS_PER_ROW
	return row_capacities[row]

# 该行左侧可用卡槽正式扩展 +1 (最大到 MAX_SLOTS_PER_ROW 6)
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

	row_laps[row] += 1
	return cleared_cards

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

# 序列化
func serialize() -> Dictionary:
	var rows_data: Array = []
	for r in range(ROWS_COUNT):
		rows_data.append(grid[r].duplicate())
	return {
		"grid": rows_data,
		"row_laps": row_laps.duplicate(),
		"row_capacities": row_capacities.duplicate(),
		"row_sealed": row_sealed.duplicate()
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
