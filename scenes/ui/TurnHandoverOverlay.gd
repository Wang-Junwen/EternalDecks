class_name TurnHandoverOverlay
extends Control

## Pass-and-Play 本地多人防窥隐私交接遮罩屏

signal handover_confirmed(seat_id: int)

@onready var background_rect: ColorRect = $BackgroundRect
@onready var title_label: Label = $VBoxContainer/TitleLabel
@onready var prompt_label: Label = $VBoxContainer/PromptLabel
@onready var hint_label: Label = $VBoxContainer/HintLabel

var target_seat_id: int = 0

func _init() -> void:
	visible = false

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

func display_handover(next_seat_id: int) -> void:
	target_seat_id = next_seat_id
	if title_label:
		title_label.text = "【 回 合 交 接 】"
	if prompt_label:
		prompt_label.text = "请将设备交还给 玩家 %d" % (target_seat_id + 1)
	if hint_label:
		hint_label.text = "请其他玩家暂时回避屏幕以保持纯粹的限制交流机制\n\n[ 点击屏幕任意位置揭示手牌 ]"
	visible = true

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		visible = false
		handover_confirmed.emit(target_seat_id)
