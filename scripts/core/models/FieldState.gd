# 场域插槽与行状态模型 (继承 RefCounted，管理 3 行 × 4 槽位)
class_name FieldState
extends RefCounted

const ROW_MOUNTAIN: int = 0
const ROW_CAVE: int = 1
const ROW_CAMP: int = 2

const ROWS_COUNT: int = 3
const SLOTS_PER_ROW: int = 4

# 存储各行插槽中的卡牌 instance_id，空槽用 -1 表示
# 结构：Array[Array[int]]，尺寸为 3 × 4
var grid: Array = []

func _init() -> void:
	reset()

# 重置所有插槽为 -1 (空)
func reset() -> void:
	grid.clear()
	for r in range(ROWS_COUNT):
		var row_slots: Array[int] = []
		for s in range(SLOTS_PER_ROW):
			row_slots.append(-1)
		grid.append(row_slots)

# 获取指定槽位的卡牌 instance_id (-1 表示空)
func get_card_at(row: int, slot: int) -> int:
	if row < 0 or row >= ROWS_COUNT or slot < 0 or slot >= SLOTS_PER_ROW:
		return -1
	return grid[row][slot]

# 设置指定槽位的卡牌 instance_id
func set_card_at(row: int, slot: int, instance_id: int) -> void:
	if row >= 0 and row < ROWS_COUNT and slot >= 0 and slot < SLOTS_PER_ROW:
		grid[row][slot] = instance_id

# 清空指定槽位
func clear_slot(row: int, slot: int) -> void:
	set_card_at(row, slot, -1)

# 获取指定行的第一个空插槽索引 (0~3)，若全满返回 -1
func get_first_empty_slot(row: int) -> int:
	if row < 0 or row >= ROWS_COUNT:
		return -1
	for s in range(SLOTS_PER_ROW):
		if grid[row][s] == -1:
			return s
	return -1

# 检查指定行是否已被填满 (所有 4 个槽位均有牌)
func is_row_full(row: int) -> bool:
	if row < 0 or row >= ROWS_COUNT:
		return false
	for s in range(SLOTS_PER_ROW):
		if grid[row][s] == -1:
			return false
	return true

# 获取指定行中所有已放置卡牌的 instance_id 列表 (按从左到右顺序)
func get_row_cards(row: int) -> Array[int]:
	var result: Array[int] = []
	if row < 0 or row >= ROWS_COUNT:
		return result
	for s in range(SLOTS_PER_ROW):
		var id: int = grid[row][s]
		if id != -1:
			result.append(id)
	return result

# 获取场域中所有已放置卡牌的 instance_id 集合
func get_all_field_cards() -> Array[int]:
	var result: Array[int] = []
	for r in range(ROWS_COUNT):
		for s in range(SLOTS_PER_ROW):
			var id: int = grid[r][s]
			if id != -1:
				result.append(id)
	return result

# 序列化
func serialize() -> Dictionary:
	var rows_data: Array = []
	for r in range(ROWS_COUNT):
		rows_data.append(grid[r].duplicate())
	return {
		"grid": rows_data
	}

# 反序列化
func deserialize(data: Dictionary) -> void:
	reset()
	var rows_data: Array = data.get("grid", [])
	for r in range(mini(ROWS_COUNT, rows_data.size())):
		var row_list: Array = rows_data[r]
		for s in range(mini(SLOTS_PER_ROW, row_list.size())):
			grid[r][s] = int(row_list[s])
