# 能力卡多步目标选择私有上下文：封装女巫/克拉肯/美杜莎等能力目标状态，随 AbilityTargetState 一并创建与回收
class_name AbilityContext
extends RefCounted

## 当前等待目标选择的能力 ID
var pending_ability_id: StringName = &""
## 打出的能力卡实例 ID
var pending_ability_card_id: int = -1
## 女巫能力已选定的配方 ID
var pending_ability_recipe: StringName = &""
## 克拉肯或美杜莎选定的目标卡牌实例 ID 列表
var pending_ability_targets: Array[int] = []
## 目标神殿槽位索引
var pending_ability_shrine_slot: int = -1
