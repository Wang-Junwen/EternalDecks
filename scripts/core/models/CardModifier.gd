# 卡牌临时效果修饰器 (受控强类型对象，禁止使用松散无约束的 Dictionary)
class_name CardModifier
extends RefCounted

enum ModifierType {
	MODIFY_NUMBER,    # 修改临时数值 (如 +1 / -1)
	ADD_COLOR,        # 附加额外花色
	SET_INVULNERABLE  # 免疫特定诅咒
}

var modifier_id: StringName = &""
var modifier_type: ModifierType
var int_param: int = 0
var string_param: StringName = &""
var turns_remaining: int = 1
