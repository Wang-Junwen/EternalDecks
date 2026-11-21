# 全局共享游戏资源池模型 (继承 RefCounted，管理心心、宝石与星星)
class_name GameResources
extends RefCounted

var available_hearts: int = 2   # 当前可用心心数量
var spent_hearts: int = 0       # 已消耗待恢复的心心数量
var max_hearts: int = 3         # 心心最大上限

var jewel_count: int = 0        # 当前持有宝石数量
var max_jewels: int = 3         # 宝石最大上限

var star_count: int = 0         # 已收集星星数量
var target_stars: int = 4       # 通关所需目标星星数

func _init(p_hearts: int = 2, p_jewels: int = 0, p_stars: int = 0) -> void:
	available_hearts = p_hearts
	spent_hearts = 0
	max_hearts = 3
	jewel_count = p_jewels
	max_jewels = 3
	star_count = p_stars
	target_stars = 4

# 检查是否可以消耗指定数量的心心
func can_spend_heart(amount: int = 1) -> bool:
	return available_hearts >= amount

# 消耗心心 (将 available 转化为 spent)
func spend_heart(amount: int = 1) -> bool:
	if not can_spend_heart(amount):
		return false
	available_hearts -= amount
	spent_hearts += amount
	return true

# 恢复已消耗的心心 (将 spent 转化回 available)
func refresh_heart(amount: int = 1) -> int:
	var refreshed: int = mini(amount, spent_hearts)
	# 确保恢复后不超过最大上限
	refreshed = mini(refreshed, max_hearts - available_hearts)
	if refreshed > 0:
		spent_hearts -= refreshed
		available_hearts += refreshed
	return refreshed

# 获得宝石 (不超过上限)
func gain_jewel(amount: int = 1) -> bool:
	if jewel_count >= max_jewels:
		return false
	jewel_count = mini(jewel_count + amount, max_jewels)
	return true

# 消耗宝石
func spend_jewel(amount: int = 1) -> bool:
	if jewel_count < amount:
		return false
	jewel_count -= amount
	return true

# 获得星星
func gain_star(amount: int = 1) -> void:
	star_count += amount

# 是否已达成星星胜利
func is_victory() -> bool:
	return star_count >= target_stars

# 序列化
func serialize() -> Dictionary:
	return {
		"available_hearts": available_hearts,
		"spent_hearts": spent_hearts,
		"max_hearts": max_hearts,
		"jewel_count": jewel_count,
		"max_jewels": max_jewels,
		"star_count": star_count,
		"target_stars": target_stars
	}

# 反序列化
func deserialize(data: Dictionary) -> void:
	available_hearts = data.get("available_hearts", 2)
	spent_hearts = data.get("spent_hearts", 0)
	max_hearts = data.get("max_hearts", 3)
	jewel_count = data.get("jewel_count", 0)
	max_jewels = data.get("max_jewels", 3)
	star_count = data.get("star_count", 0)
	target_stars = data.get("target_stars", 4)
