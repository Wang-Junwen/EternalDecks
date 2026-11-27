# 稀有能力卡牌视图组件 (浅金紫调底，大徽标与自动换行说明)
class_name AbilityCardView
extends Control

signal card_clicked(card_view: AbilityCardView)

@export var card_instance_id: int = 0
@export var ability_title: String = "稀有能力"
@export var ability_desc: String = "打出时产生强力共鸣效果。"
@export var ability_symbol: String = "✦"

var is_selected: bool = false
var is_interactive: bool = true
var base_pos_y: float = 0.0
var hover_tween: Tween
var suppress_aura_glow: bool = false
var is_stacked_bottom: bool = false

## 全量永恒者能力卡及兼容条目静态展示配置表
const ABILITY_DISPLAY_CONFIG: Dictionary = {
	&"ABILITY_PHOENIX": {
		"title": "不死火鸟之羽",
		"symbol": "🔥",
		"desc": "在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星（非关卡 A 打入弃牌区获 1 星）。"
	},
	&"ABILITY_MERMAID": {
		"title": "海妖潮汐之泪",
		"symbol": "🧜",
		"desc": "在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星（非关卡 A 打入弃牌区获 1 星）。"
	},
	&"ABILITY_KING": {
		"title": "先王统御王权",
		"symbol": "👑",
		"desc": "在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星（非关卡 A 打入弃牌区获 1 星）。"
	},
	&"ABILITY_FAIRY": {
		"title": "妖精幻境之尘",
		"symbol": "🧚",
		"desc": "在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星（非关卡 A 打入弃牌区获 1 星）。"
	},
	&"ABILITY_GHOST": {
		"title": "摄魂洞察",
		"symbol": "👻",
		"desc": "揭示所有玩家手牌并允许讨论；单人模式下每个魔像从各自牌库免费抽 1 张牌。"
	},
	&"ABILITY_SKELETON": {
		"title": "亡者复苏之骨",
		"symbol": "💀",
		"desc": "恢复 1 个已消耗的心心（将 1 个消耗的心心恢复为可用状态）。"
	},
	&"ABILITY_WITCH": {
		"title": "炼金秘药之釜",
		"symbol": "🧙",
		"desc": "不使用任何手牌，免费合成任意 1 个宝石并供奉解咒（配方 8 除外）。"
	},
	&"ABILITY_MEDUSA": {
		"title": "石化之眸",
		"symbol": "🐍",
		"desc": "从弃牌旋涡中将任意 1 张稀有卡 (R 牌) 放回生命之河奖励区。"
	},
	&"ABILITY_MINOTAUR": {
		"title": "蛮牛撼地置换",
		"symbol": "🐂",
		"desc": "将此卡与场上任意已有数字卡置换，原卡回手，米诺陶留场视为万能神鹿 R 牌（禁换营地卡）。"
	},
	&"ABILITY_KRAKEN": {
		"title": "深渊巨触捞取",
		"symbol": "🐙",
		"desc": "从生命之河中将任意 2 张卡牌拿入手牌。"
	},
	&"ABILITY_MUMMY": {
		"title": "法老亡魂引渡",
		"symbol": "🧟",
		"desc": "从任意玩家牌库连续抽取 3 张卡牌加入当前手牌。"
	},
	&"ABILITY_REFRESH_HEART": {
		"title": "涌潮之泉",
		"symbol": "♥",
		"desc": "打出时恢复 1 颗已消耗的心心"
	}
}

@onready var bg_panel: Panel = $BgPanel
@onready var title_label: Label = $Margin/Content/TitleBar/TitleLabel
@onready var icon_label: Label = $Margin/Content/IconBox/IconLabel
@onready var desc_label: Label = $Margin/Content/DescBox/DescLabel

func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = ThemeStyles.CARD_SIZE_NORMAL
	if size == Vector2.ZERO:
		size = custom_minimum_size
	pivot_offset = size * 0.5
	if is_interactive:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		mouse_default_cursor_shape = Control.CURSOR_ARROW
	
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	gui_input.connect(_on_gui_input)
	
	_update_view()

func setup_from_instance(card: CardInstance) -> void:
	if card == null or card.definition == null:
		return
	card_instance_id = card.instance_id
	var def := card.definition
	var norm_id := StringName(String(def.ability_id).replace("ABILITY_ET_", "ABILITY_"))

	if ABILITY_DISPLAY_CONFIG.has(norm_id):
		var cfg: Dictionary = ABILITY_DISPLAY_CONFIG[norm_id]
		ability_title = cfg["title"]
		ability_symbol = cfg["symbol"]
		ability_desc = def.description if def.description != "" else cfg["desc"]
	elif def.card_type == CardDefinition.CardType.DUAL_COLOR:
		ability_title = "双生辉映"
		ability_symbol = "▲◆"
		ability_desc = def.description if def.description != "" else ("数值 %d 的红蓝双色共鸣牌" % def.number_value)
	else:
		ability_title = "秘技卡"
		ability_symbol = "★"
		ability_desc = def.description if def.description != "" else "稀有奥术加护"
		
	_update_view()

func setup(p_id: int, p_title: String, p_symbol: String, p_desc: String) -> void:
	card_instance_id = p_id
	ability_title = p_title
	ability_symbol = p_symbol
	ability_desc = p_desc
	_update_view()

func set_selected(selected: bool) -> void:
	is_selected = selected
	_update_style()

func set_suppress_aura_glow(suppress: bool, p_is_bottom: bool = false) -> void:
	suppress_aura_glow = suppress
	is_stacked_bottom = p_is_bottom
	_update_style()
	queue_redraw()

# --- OPT-004: 原生拖拽支持 (Drag & Drop) ---

func _get_drag_data(_at_position: Vector2) -> Variant:
	if not is_interactive:
		return null
		
	if not is_selected:
		card_clicked.emit(self)
	
	var preview := Control.new()
	preview.custom_minimum_size = size
	preview.size = size
	
	var preview_panel := Panel.new()
	preview_panel.size = size
	var sb := ThemeStyles.create_card_base_style(Color("#f5f0e6"), ThemeStyles.COLOR_GOLD_ACCENT, 6)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 12
	preview_panel.add_theme_stylebox_override("panel", sb)
	preview.add_child(preview_panel)
	
	var title_lbl := Label.new()
	title_lbl.text = "%s %s" % [ability_symbol, ability_title]
	title_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.size = size
	preview.add_child(title_lbl)
	
	preview.modulate.a = 0.85
	# BUG-011: 使用透明无尺寸根容器包裹 preview，消除 Godot 4 引擎每帧将根节点位置覆盖归零的问题
	var drag_root := Control.new()
	drag_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_root.add_child(preview)
	preview.position = -size * 0.5
	set_drag_preview(drag_root)
	
	return {
		"type": "card",
		"card_id": card_instance_id,
		"view": self
	}

func _update_view() -> void:
	if not is_inside_tree() or bg_panel == null:
		return
	title_label.text = ability_title
	icon_label.text = ability_symbol
	desc_label.text = ability_desc
	tooltip_text = "【%s】\n%s" % [ability_title, ability_desc]
	_update_style()

func _update_style() -> void:
	if bg_panel == null:
		return
	var border_color: Color = ThemeStyles.COLOR_GOLD_ACCENT
	var border_width: int = 1
	if is_selected:
		border_color = ThemeStyles.COLOR_HIGHLIGHT_SELECT
		border_width = 3
		
	# 浅金紫调纸底
	var paper_color := Color("#f5f0e6")
	var sb := ThemeStyles.create_card_base_style(paper_color, border_color, 6)
	sb.set_border_width_all(border_width)
	if is_selected:
		sb.shadow_color = Color(1.0, 0.82, 0.4, 0.7)
		sb.shadow_size = 8
	elif suppress_aura_glow and is_stacked_bottom:
		sb.shadow_size = 0
		sb.shadow_color = Color(0, 0, 0, 0)
		sb.set_expand_margin_all(0)
	elif suppress_aura_glow:
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_size = 2
		sb.shadow_offset = Vector2(0, 2)
		sb.set_expand_margin_all(0)
	bg_panel.add_theme_stylebox_override("panel", sb)

func _on_mouse_entered() -> void:
	if not is_interactive:
		return
	if hover_tween and hover_tween.is_valid():
		hover_tween.kill()
	hover_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hover_tween.tween_property(self, "position:y", base_pos_y - 10.0, 0.12)

func _on_mouse_exited() -> void:
	if not is_interactive:
		return
	if hover_tween and hover_tween.is_valid():
		hover_tween.kill()
	hover_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hover_tween.tween_property(self, "position:y", base_pos_y, 0.12)

func _on_gui_input(event: InputEvent) -> void:
	if not is_interactive:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		card_clicked.emit(self)
