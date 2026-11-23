# 抑制原生悬停黑框的通用按钮类
# 配合 UniversalHoverTooltip 实现单一大金框富文本悬停，避免原生黑框叠罗汉
class_name SuppressedTooltipButton
extends Button

func _make_custom_tooltip(_for_text: String) -> Object:
	var dummy := Control.new()
	dummy.visible = false
	dummy.custom_minimum_size = Vector2.ZERO
	return dummy
