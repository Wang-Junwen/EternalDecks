# 制宝模式私有上下文：封装两阶段宝石合成与神殿供奉状态数据，随 CraftState 一并创建与回收
class_name CraftContext
extends RefCounted

## 当前制宝阶段（1：炼金装配阶段；2：强制神殿供奉锁定阶段）
var craft_stage: int = 1
## Stage 2 强制供奉锁（锁定后不可撤销、不可改配方、不可点手牌）
var is_consecration_locked: bool = false
## 已选中的素材手牌实例 ID 列表
var selected_craft_cards: Array[int] = []
## 当前选定的制宝配方 ID
var selected_craft_recipe: StringName = RuleEngine.RECIPE_BASIC_2
## 当前待安抚诅咒或目标永恒者 ID
var selected_appease_curse: StringName = &""
## 选中的神殿槽位索引（-1 表示未指定）
var selected_craft_shrine_slot: int = -1
## 选中的目标永恒者 ID
var selected_craft_eternal_id: StringName = &""
