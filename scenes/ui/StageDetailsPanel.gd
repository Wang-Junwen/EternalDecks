# 关卡战备详情检视浮层 (Stage Details Panel)
# 遵循 PRD 4.3 规约，呈现登场永恒者阵容、核心目标、战场机制与出征难度跳转
class_name StageDetailsPanel
extends Control

signal difficulty_requested(stage_id: String)
signal closed()

const COLOR_PANEL_BG := Color("#131D31")
const COLOR_PANEL_BORDER := Color("#2A3A5A")
const COLOR_GOLD_ACCENT := Color("#F59E0B")
const COLOR_CYAN_FOCUS := Color("#38BDF8")
const COLOR_CRIMSON_ALERT := Color("#EF4444")

@export var stage_id: String = "STAGE_A"

var overlay_bg: ColorRect
var main_panel: Panel
var title_label: Label
var close_btn: Button

# 左侧永恒者神像区域
var eternals_vbox: VBoxContainer
var row0_label: Label
var row1_label: Label
var row2_label: Label

# 右侧关卡机制与目标
var objective_label: Label
var mechanics_label: Label
var alert_label: Label

# 底部按钮
var back_btn: Button
var select_diff_btn: Button

func _init() -> void:
	visible = false

func _ready() -> void:
	_build_ui_if_needed()
	_update_content()

func _ensure_nodes() -> void:
	_build_ui_if_needed()

func _build_ui_if_needed() -> void:
	if main_panel != null:
		return
		
	# 全屏半透明遮罩
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	
	overlay_bg = ColorRect.new()
	overlay_bg.anchor_right = 1.0
	overlay_bg.anchor_bottom = 1.0
	overlay_bg.color = Color(0.02, 0.03, 0.05, 0.82)
	add_child(overlay_bg)
	
	# 中央主面板 (1200x720)
	main_panel = Panel.new()
	main_panel.custom_minimum_size = Vector2(1200, 720)
	main_panel.size = Vector2(1200, 720)
	main_panel.anchor_left = 0.5
	main_panel.anchor_top = 0.5
	main_panel.anchor_right = 0.5
	main_panel.anchor_bottom = 0.5
	main_panel.offset_left = -600
	main_panel.offset_top = -360
	main_panel.offset_right = 600
	main_panel.offset_bottom = 360
	
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_PANEL_BG
	sb.border_color = COLOR_GOLD_ACCENT
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.shadow_color = Color(0, 0, 0, 0.75)
	sb.shadow_size = 20
	main_panel.add_theme_stylebox_override("panel", sb)
	add_child(main_panel)
	
	var root_margin := MarginContainer.new()
	root_margin.anchor_right = 1.0
	root_margin.anchor_bottom = 1.0
	root_margin.add_theme_constant_override("margin_left", 32)
	root_margin.add_theme_constant_override("margin_top", 24)
	root_margin.add_theme_constant_override("margin_right", 32)
	root_margin.add_theme_constant_override("margin_bottom", 24)
	main_panel.add_child(root_margin)
	
	var content_vbox := VBoxContainer.new()
	content_vbox.add_theme_constant_override("separation", 18)
	root_margin.add_child(content_vbox)
	
	# 顶部标题栏
	var top_bar := HBoxContainer.new()
	content_vbox.add_child(top_bar)
	
	title_label = Label.new()
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_font_size_override("font_size", 24)
	title_label.add_theme_color_override("font_color", COLOR_GOLD_ACCENT)
	title_label.text = "⚔ 关卡战备检视 - 【Stage A: 自然之星】"
	top_bar.add_child(title_label)
	
	close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.custom_minimum_size = Vector2(40, 36)
	ThemeStyles.apply_button_theme(close_btn)
	close_btn.pressed.connect(close_dialog)
	top_bar.add_child(close_btn)
	
	# 主体左右分栏
	var body_hbox := HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override("separation", 28)
	content_vbox.add_child(body_hbox)
	
	# 左侧：永恒者神像阵容
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.1
	var left_sb := StyleBoxFlat.new()
	left_sb.bg_color = Color(0.08, 0.12, 0.20, 0.9)
	left_sb.border_color = COLOR_PANEL_BORDER
	left_sb.set_border_width_all(1)
	left_sb.set_corner_radius_all(8)
	left_panel.add_theme_stylebox_override("panel", left_sb)
	body_hbox.add_child(left_panel)
	
	var left_margin := MarginContainer.new()
	left_margin.add_theme_constant_override("margin_left", 20)
	left_margin.add_theme_constant_override("margin_top", 16)
	left_margin.add_theme_constant_override("margin_right", 20)
	left_margin.add_theme_constant_override("margin_bottom", 16)
	left_panel.add_child(left_margin)
	
	eternals_vbox = VBoxContainer.new()
	eternals_vbox.add_theme_constant_override("separation", 14)
	left_margin.add_child(eternals_vbox)
	
	var eternals_title := Label.new()
	eternals_title.text = "【登场永恒者神像阵容 (Eternals)】"
	eternals_title.add_theme_font_size_override("font_size", 18)
	eternals_title.add_theme_color_override("font_color", COLOR_CYAN_FOCUS)
	eternals_vbox.add_child(eternals_title)
	
	row0_label = Label.new()
	row0_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row0_label.add_theme_font_size_override("font_size", 15)
	row0_label.text = "• 上层 (行 0): 🔥 凤凰 (Phoenix)\n  常驻场地诅咒: ▲ 禁止打出数字 1 (供奉宝石消解)\n  关联生灵: 美人鱼、国王、妖精"
	eternals_vbox.add_child(row0_label)
	
	row1_label = Label.new()
	row1_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row1_label.add_theme_font_size_override("font_size", 15)
	row1_label.text = "• 中层 (行 1): 🧜 美人鱼 (Mermaid)\n  常驻场地诅咒: ▲ 禁止打出奇数牌\n  关联生灵: 幽灵、骷髅、女巫"
	eternals_vbox.add_child(row1_label)
	
	row2_label = Label.new()
	row2_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row2_label.add_theme_font_size_override("font_size", 15)
	row2_label.text = "• 下层 (行 2): 👑 国王 (King)\n  常驻场地诅咒: ▲ 打出卡牌数值必须严格大于上一张\n  关联生灵: 美杜莎、牛头怪、海怪"
	eternals_vbox.add_child(row2_label)
	
	var eternal_tip := Label.new()
	eternal_tip.text = "💡 提示: 达成该行所有卡槽放置后唤醒神像，向右靠齐并扩展新卡槽！"
	eternal_tip.add_theme_font_size_override("font_size", 13)
	eternal_tip.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
	eternals_vbox.add_child(eternal_tip)
	
	# 右侧：关卡核心机制与目标
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 1.1
	var right_sb := StyleBoxFlat.new()
	right_sb.bg_color = Color(0.08, 0.12, 0.20, 0.9)
	right_sb.border_color = COLOR_PANEL_BORDER
	right_sb.set_border_width_all(1)
	right_sb.set_corner_radius_all(8)
	right_panel.add_theme_stylebox_override("panel", right_sb)
	body_hbox.add_child(right_panel)
	
	var right_margin := MarginContainer.new()
	right_margin.add_theme_constant_override("margin_left", 20)
	right_margin.add_theme_constant_override("margin_top", 16)
	right_margin.add_theme_constant_override("margin_right", 20)
	right_margin.add_theme_constant_override("margin_bottom", 16)
	right_panel.add_child(right_margin)
	
	var right_vbox := VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 14)
	right_margin.add_child(right_vbox)
	
	var right_title := Label.new()
	right_title.text = "【关卡胜利目标与核心机制】"
	right_title.add_theme_font_size_override("font_size", 18)
	right_title.add_theme_color_override("font_color", COLOR_GOLD_ACCENT)
	right_vbox.add_child(right_title)
	
	objective_label = Label.new()
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.add_theme_font_size_override("font_size", 15)
	objective_label.text = "★ 核心获胜条件: 全场夺取 4 颗黄金星星 (共 6 条夺星途径)\n  - 唤醒 3 行神殿神像各颁发 1 颗 (共 3 颗)\n  - 配方 8 (1・5・9 奇迹合成) 额外获得 1 颗\n  - 第 4 回封门完成或特殊献祭额外获得 2 颗"
	right_vbox.add_child(objective_label)
	
	mechanics_label = Label.new()
	mechanics_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mechanics_label.add_theme_font_size_override("font_size", 14)
	mechanics_label.text = "⚙ 战场动态演进:\n  • 阶梯卡槽: 4 ➔ 5 ➔ 6 格动态变长\n  • 宝石工坊: 8 大单次消耗配方 (解咒/满溢转化)\n  • 封门阻断: 每行清空 4 次后触发终极石门封印"
	right_vbox.add_child(mechanics_label)
	
	alert_label = Label.new()
	alert_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	alert_label.add_theme_font_size_override("font_size", 13)
	alert_label.add_theme_color_override("font_color", COLOR_CRIMSON_ALERT)
	alert_label.text = "⚠ 败北警戒: 全体成员陷入行动死锁 或 生命之河抽牌见底抽到结束卡 即判负！"
	right_vbox.add_child(alert_label)
	
	# 底部按钮栏
	var bottom_bar := HBoxContainer.new()
	bottom_bar.add_theme_constant_override("separation", 24)
	bottom_bar.alignment = BoxContainer.ALIGNMENT_END
	content_vbox.add_child(bottom_bar)
	
	back_btn = Button.new()
	back_btn.text = "◀ 返回大地图"
	back_btn.custom_minimum_size = Vector2(180, 52)
	ThemeStyles.apply_button_theme(back_btn)
	back_btn.pressed.connect(close_dialog)
	bottom_bar.add_child(back_btn)
	
	select_diff_btn = Button.new()
	select_diff_btn.text = "⚔ 选择出征难度 ➔ (NEXT)"
	select_diff_btn.custom_minimum_size = Vector2(260, 52)
	ThemeStyles.apply_button_theme(select_diff_btn)
	select_diff_btn.add_theme_color_override("font_color", COLOR_GOLD_ACCENT)
	select_diff_btn.pressed.connect(_on_select_diff_pressed)
	bottom_bar.add_child(select_diff_btn)

func open_for_stage(p_stage_id: String) -> void:
	stage_id = p_stage_id
	_build_ui_if_needed()
	_update_content()
	visible = true
	modulate.a = 0.0
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, 0.16)

func close_dialog() -> void:
	visible = false
	closed.emit()

func _update_content() -> void:
	if title_label == null:
		return
	var meta: Dictionary = CampaignProgress.get_stage_metadata(stage_id)
	var title_str = meta.get("title", stage_id)
	title_label.text = "⚔ 关卡战备检视 - 【%s: %s】" % [stage_id, title_str]
	
	if stage_id == "STAGE_A":
		row0_label.text = "• 上层 (行 0): 🔥 凤凰 (Phoenix)\n  登场阵容: A 组永恒者 (凤凰、美人鱼、国王、妖精 随机 3 位)\n  场地地形: 山脉 (卡牌升序排列，山脉高处禁止放置数字 1)"
		row1_label.text = "• 中层 (行 1): 🧜 美人鱼 (Mermaid)\n  登场阵容: B 组永恒者 (幽灵、骷髅、女巫、吸血鬼 随机 3 位)\n  场地地形: 洞穴 (卡牌降序排列，水流湍急禁止打出奇数牌)"
		row2_label.text = "• 下层 (行 2): 👑 国王 (King)\n  登场阵容: C 组永恒者 (美杜莎、米诺陶、克拉肯、木乃伊 随机 3 位)\n  场地地形: 营地 (相邻异色异数，守卫威严严格大于上一张)"
		objective_label.text = "★ 核心获胜条件: 全场夺取 4 颗黄金星星 (全场共有 6 大夺星途径，达成任 4 项即获胜)\n  - 为复苏区前排/中排供奉宝石\n  - 唤醒全部 9 位永恒者 / 炼金奇迹工坊 (1・5・9 合成)\n  - 完成下层行第 4 回挑战 / 专属能力卡共鸣满 3 张"
		mechanics_label.text = "⚙ 官方母本战场机制:\n  • 基础三行地形: 上层山脉 / 中层洞穴 / 下层营地\n  • 专属能力卡打到关卡板块，满 3 张得星\n  • 第 4 回清行触发强大清行奖励 (上层营地卡/中层回心/下层得星)"
	else:
		var desc = meta.get("description", "探索世界并唤醒永恒者。")
		var target_str = "夺取 4 颗黄金星星" if stage_id == "STAGE_A" else "收集 4 把钥匙"
		objective_label.text = "★ 核心目标: %s\n  %s" % [target_str, desc]
		mechanics_label.text = "⚙ 官方母本战场机制: 严格依循官方实体说明书母本规约"

func _on_select_diff_pressed() -> void:
	difficulty_requested.emit(stage_id)
