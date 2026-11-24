# 全局共享游戏资源池模型 (继承 RefCounted，管理心心、宝石与全 6 颗黄金星星)
class_name GameResources
extends RefCounted

var available_hearts: int = 3   # 当前可用心心数量 (官方初始 3 颗)
var spent_hearts: int = 0       # 已消耗待恢复的心心数量
var max_hearts: int = 3         # 心心最大上限

var jewel_count: int = 8        # 宝石储备池数量 (官方工坊总储备 8 颗宝石)
var jewel_bank: int:
	get:
		return jewel_count
var max_jewels: int = 8         # 宝石最大上限

# 6 颗黄金星星达成追踪 (索引 0~5 对应星 1~6)
# 星 1: 复苏神殿前 3 位供奉
# 星 2: 复苏神殿中 3 位供奉
# 星 3: 全 9 位永恒者复苏入驻神殿
# 星 4: 1・5・9 奇迹合成 (配方 8)
# 星 5: 营地行第 4 回封印
# 星 6: 打出 3 张 A 组能力牌
var stars_achieved: Array[bool] = [false, false, false, false, false, false]
var star_count: int = 0         # 已收集星星数量
var stars: int:
	get:
		return star_count
var target_stars: int = 4       # 通关所需目标星星数 (4 颗)

func _init(p_hearts: int = 3, p_jewels: int = 8, p_stars: int = 0, p_max_hearts: int = -1) -> void:
	available_hearts = p_hearts
	spent_hearts = 0
	max_hearts = p_hearts if p_max_hearts < 0 else p_max_hearts
	jewel_count = p_jewels
	max_jewels = 8
	star_count = p_stars
	target_stars = 4
	stars_achieved = [false, false, false, false, false, false]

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

# 恢复已消耗的心心 (从 spent 移回 available)
func refresh_heart(amount: int = 1) -> int:
	var refreshed: int = mini(amount, spent_hearts)
	refreshed = mini(refreshed, max_hearts - available_hearts)
	if refreshed > 0:
		spent_hearts -= refreshed
		available_hearts += refreshed
	return refreshed

# 兼容别名：恢复已消耗心心
func restore_heart(amount: int = 1) -> int:
	return refresh_heart(amount)

# 恢复所有已消耗的心心 (用于洞穴第 4 回封印奖励)
func restore_all_hearts() -> int:
	var count: int = spent_hearts
	available_hearts += spent_hearts
	spent_hearts = 0
	available_hearts = mini(available_hearts, max_hearts)
	return count

# 消耗工坊储备宝石 1 颗供奉给神明
func spend_jewel(amount: int = 1) -> bool:
	if jewel_count < amount:
		return false
	jewel_count -= amount
	return true

# 颁发指定索引的黄金星星 (0~5 对应星 1~6)
func award_star(star_index: int) -> bool:
	if star_index < 0 or star_index >= stars_achieved.size():
		return false
	if stars_achieved[star_index]:
		return false # 已经获得过该星星，不可重复获得
	stars_achieved[star_index] = true
	star_count += 1
	return true

# 增加星星 (兼容旧测试接口)
func gain_star(amount: int = 1) -> void:
	star_count += amount
	for i in range(mini(star_count, stars_achieved.size())):
		stars_achieved[i] = true

# 检查指定星星是否已达成
func is_star_achieved(star_index: int) -> bool:
	if star_index < 0 or star_index >= stars_achieved.size():
		return false
	return stars_achieved[star_index]

# 是否已达成大胜利 (星星 >= 4)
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
		"stars_achieved": stars_achieved.duplicate(),
		"star_count": star_count,
		"target_stars": target_stars
	}

# 反序列化
func deserialize(data: Dictionary) -> void:
	available_hearts = data.get("available_hearts", 3)
	spent_hearts = data.get("spent_hearts", 0)
	max_hearts = data.get("max_hearts", 3)
	jewel_count = data.get("jewel_count", 8)
	max_jewels = data.get("max_jewels", 8)
	star_count = data.get("star_count", 0)
	target_stars = data.get("target_stars", 4)
	stars_achieved.clear()
	for b in data.get("stars_achieved", [false, false, false, false, false, false]):
		stars_achieved.append(bool(b))
