# 传牌模式私有上下文：封装接收席位与骷髅税额外弃牌数据，随 GiveState 一并创建与回收
class_name GiveContext
extends RefCounted

## 选中的接收传牌目标席位 ID（-1 表示未选）
var selected_give_target_seat: int = -1
## 骷髅骨冢重压诅咒下额外选定的弃牌实例 ID（-1 表示未选）
var selected_give_extra_card: int = -1
