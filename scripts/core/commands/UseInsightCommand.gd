# 洞察沟通免费行动命令 (单人模式消耗 1 枚魔像沟通圆片，从个人牌库免费抽取 1 张牌)
class_name UseInsightCommand
extends GameCommand

func _init(p_seat: int = -1) -> void:
	super._init(ActionType.USE_INSIGHT, p_seat)
