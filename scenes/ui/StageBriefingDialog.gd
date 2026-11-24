# 一体化战备与出征指挥台 (Stage Briefing & Embarkation Console)
# 遵循 PRD-079 重构规约，集战役情报与难度选择于一体，提供单链路直通出征出口
class_name StageBriefingDialog
extends Control

signal embark_requested(config: StageRunConfig)
signal closed()

const COLOR_PANEL_BG := Color("#131D31")
const COLOR_PANEL_BORDER := Color("#2A3A5A")
const COLOR_GOLD_ACCENT := Color("#F59E0B")
const COLOR_CYAN_FOCUS := Color("#38BDF8")
const COLOR_MUTED_TEXT := Color("#94A3B8")

const COLOR_DIFF_NOVICE := Color("#10B981")   # 翠绿
const COLOR_DIFF_STANDARD := Color("#38BDF8") # 天蓝
const COLOR_DIFF_VETERAN := Color("#F59E0B")  # 流金
const COLOR_DIFF_EXPERT := Color("#EF4444")   # 赤红

@export var current_stage_id: String = "STAGE_A"
@export var selected_difficulty: StageRunConfig.Difficulty = StageRunConfig.Difficulty.NOVICE

var base_config: StageRunConfig = null
var is_debounced: bool = false

# UI 核心控件引用
@onready var overlay_rect: ColorRect = $Overlay if has_node("Overlay") else null
@onready var main_panel: Panel = $MainPanel if has_node("MainPanel") else null
@onready var stage_title_label: Label = $MainPanel/Margin/VBox/HeaderBar/StageTitleLabel if has_node("MainPanel/Margin/VBox/HeaderBar/StageTitleLabel") else null
@onready var close_btn: Button = $MainPanel/Margin/VBox/HeaderBar/CloseButton if has_node("MainPanel/Margin/VBox/HeaderBar/CloseButton") else null

# 左侧情报区引用
@onready var bg_lore_label: Label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/BgLoreLabel") as Label
@onready var objective_label: Label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/ObjectiveLabel") as Label
@onready var ways_to_star_panel: PanelContainer = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/WaysToStarPanel") as PanelContainer
@onready var eternals_label: Label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/EternalsLabel") as Label
@onready var mechanics_label: Label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/MechanicsLabel") as Label

# 右侧难度与参数引用
@onready var diff_cards_container: VBoxContainer = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Right_DiffPanel/Margin/VBox/DiffCardsVBox") as VBoxContainer
@onready var readiness_summary_label: Label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Right_DiffPanel/Margin/VBox/ReadinessSummaryLabel") as Label

# 底部按钮引用
@onready var return_btn: Button = get_node_or_null("MainPanel/Margin/VBox/BottomBar/ReturnButton") as Button
@onready var embark_btn: Button = get_node_or_null("MainPanel/Margin/VBox/BottomBar/EmbarkButton") as Button

var diff_buttons: Dictionary = {} # Difficulty -> Button

func _ready() -> void:
	_ensure_components()
	visible = false
	if close_btn and not close_btn.pressed.is_connected(close_dialog):
		close_btn.pressed.connect(close_dialog)
	if return_btn and not return_btn.pressed.is_connected(close_dialog):
		return_btn.pressed.connect(close_dialog)
	if embark_btn and not embark_btn.pressed.is_connected(_on_embark_button_pressed):
		embark_btn.pressed.connect(_on_embark_button_pressed)

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_dialog()
		get_viewport().set_input_as_handled()

func _ensure_components() -> void:
	if main_panel == null and has_node("MainPanel"):
		main_panel = $MainPanel
	if stage_title_label == null and has_node("MainPanel/Margin/VBox/HeaderBar/StageTitleLabel"):
		stage_title_label = $MainPanel/Margin/VBox/HeaderBar/StageTitleLabel
	if close_btn == null and has_node("MainPanel/Margin/VBox/HeaderBar/CloseButton"):
		close_btn = $MainPanel/Margin/VBox/HeaderBar/CloseButton
	if bg_lore_label == null:
		bg_lore_label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/BgLoreLabel") as Label
	if objective_label == null:
		objective_label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/ObjectiveLabel") as Label
	if ways_to_star_panel == null:
		ways_to_star_panel = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/WaysToStarPanel") as PanelContainer
	if eternals_label == null:
		eternals_label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/EternalsLabel") as Label
	if mechanics_label == null:
		mechanics_label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Left_IntelPanel/Margin/Scroll/VBox/MechanicsLabel") as Label
	if diff_cards_container == null:
		diff_cards_container = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Right_DiffPanel/Margin/VBox/DiffCardsVBox") as VBoxContainer
	if readiness_summary_label == null:
		readiness_summary_label = get_node_or_null("MainPanel/Margin/VBox/ContentSplit/Right_DiffPanel/Margin/VBox/ReadinessSummaryLabel") as Label
	if return_btn == null:
		return_btn = get_node_or_null("MainPanel/Margin/VBox/BottomBar/ReturnButton") as Button
	if embark_btn == null:
		embark_btn = get_node_or_null("MainPanel/Margin/VBox/BottomBar/EmbarkButton") as Button

	_bind_diff_buttons()

func _bind_diff_buttons() -> void:
	if diff_cards_container == null:
		return
	var diff_map := {
		StageRunConfig.Difficulty.NOVICE: "NoviceCard",
		StageRunConfig.Difficulty.STANDARD: "StandardCard",
		StageRunConfig.Difficulty.VETERAN: "VeteranCard",
		StageRunConfig.Difficulty.EXPERT: "ExpertCard"
	}
	for d in diff_map.keys():
		var node_name: String = diff_map[d]
		var btn = diff_cards_container.get_node_or_null(node_name) as Button
		if btn:
			diff_buttons[d] = btn
			if not btn.pressed.is_connected(func(): select_difficulty(d)):
				btn.pressed.connect(func(): select_difficulty(d))

## 打开指定关卡的战备指挥台
func open_for_stage(stage_id: String, p_base_config: StageRunConfig = null) -> void:
	_ensure_components()
	current_stage_id = stage_id
	if p_base_config != null:
		base_config = p_base_config
		selected_difficulty = p_base_config.difficulty
	else:
		selected_difficulty = StageRunConfig.Difficulty.NOVICE
	
	is_debounced = false
	if embark_btn:
		embark_btn.disabled = false
		
	_populate_stage_intel(current_stage_id)
	select_difficulty(selected_difficulty)
	
	# 平滑渐入动效
	modulate.a = 0.0
	visible = true
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, 0.18)

## 填充 Stage A~F 真实官方母本数据
func _populate_stage_intel(stage_id: String) -> void:
	var info: Dictionary = _get_stage_master_info(stage_id)
	
	if stage_title_label:
		stage_title_label.text = "⚔ 关卡战备与出征指挥台 - 【%s: %s】" % [stage_id, info.get("title", "")]
	if bg_lore_label:
		bg_lore_label.text = "【世界观背景】\n%s" % info.get("lore", "")
	if objective_label:
		objective_label.text = "【核心获胜条件】\n%s" % info.get("objective", "")
	
	# Stage A 特有：6 大夺星途径精炼清单展示
	if ways_to_star_panel:
		ways_to_star_panel.visible = (stage_id == "STAGE_A")
		
	if eternals_label:
		eternals_label.text = "【登场永恒者阵营 (Eternals)】\n%s" % info.get("eternals", "")
	if mechanics_label:
		mechanics_label.text = "【核心战场地形与机制】\n%s" % info.get("mechanics", "")

## 选中指定难度并动态更新战备参数摘要
func select_difficulty(diff: StageRunConfig.Difficulty) -> void:
	selected_difficulty = diff
	
	# 更新各难度卡片的激活高亮态
	for d in diff_buttons.keys():
		var btn: Button = diff_buttons[d]
		if btn:
			_update_diff_card_style(btn, d == selected_difficulty, d)
			
	# 更新出征战备参数动态摘要
	_update_readiness_summary()

func _update_diff_card_style(btn: Button, is_selected: bool, diff: StageRunConfig.Difficulty) -> void:
	var accent_color: Color = _get_difficulty_color(diff)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(2 if is_selected else 1)
	
	if is_selected:
		sb.bg_color = Color(0.12, 0.16, 0.24, 0.95)
		sb.border_color = accent_color
		sb.shadow_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.35)
		sb.shadow_size = 8
	else:
		sb.bg_color = Color(0.08, 0.10, 0.14, 0.8)
		sb.border_color = Color(0.25, 0.28, 0.35, 0.5)
		sb.shadow_color = Color(0, 0, 0, 0.3)
		sb.shadow_size = 3
		
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)

func _get_difficulty_color(diff: StageRunConfig.Difficulty) -> Color:
	match diff:
		StageRunConfig.Difficulty.NOVICE: return COLOR_DIFF_NOVICE
		StageRunConfig.Difficulty.STANDARD: return COLOR_DIFF_STANDARD
		StageRunConfig.Difficulty.VETERAN: return COLOR_DIFF_VETERAN
		StageRunConfig.Difficulty.EXPERT: return COLOR_DIFF_EXPERT
		_: return COLOR_DIFF_NOVICE

## 动态生成战备参数摘要
func _update_readiness_summary() -> void:
	if readiness_summary_label == null:
		return
		
	var test_cfg := StageRunConfig.new()
	if base_config != null:
		test_cfg.game_mode = base_config.game_mode
		test_cfg.player_count = base_config.player_count
	else:
		test_cfg.game_mode = StageRunConfig.GameMode.SOLO_GOLEMS
		test_cfg.player_count = 3
		
	test_cfg.difficulty = selected_difficulty
	test_cfg.recalculate_parameters()
	
	var mode_str := "🔮 单人探索 (3魔像)" if test_cfg.game_mode == StageRunConfig.GameMode.SOLO_GOLEMS else "👥 本地多人 (%d人局)" % test_cfg.player_count
	var r_str := "全额 3 张万能神鹿 (高容错)" if test_cfg.has_r_cards_pool else "已彻底剔除 (替换为紫色星星卡，极限试炼)"
	var terrain_str := "全场三行静态地形"
	if test_cfg.dynamic_terrain_middle and test_cfg.dynamic_terrain_bottom:
		terrain_str = "中层 + 下层 双动态场地卡堆轮换"
	elif test_cfg.dynamic_terrain_bottom:
		terrain_str = "中层固定洞穴 / 下层动态场地卡堆轮换"
		
	readiness_summary_label.text = """【出征战备参数动态摘要】
• 出征模式: %s
• 初始生命: %d 颗心心代币 (上限 %d 颗)
• 宝石工坊: 初始储备 %d 颗神圣宝石
• 河流 R 牌池: %s
• 战场地形: %s""" % [
		mode_str,
		test_cfg.initial_hearts,
		test_cfg.max_hearts,
		test_cfg.total_jewels_in_bank,
		r_str,
		terrain_str
	]

## 确认立即出征 (防抖 0.5s 锁定)
func _on_embark_button_pressed() -> void:
	if is_debounced:
		return
	is_debounced = true
	
	if embark_btn:
		embark_btn.disabled = true
		
	var final_config: StageRunConfig = null
	if base_config != null:
		final_config = base_config
	else:
		final_config = StageRunConfig.create_solo_golems(current_stage_id, selected_difficulty)
		
	final_config.stage_id = current_stage_id
	final_config.apply_difficulty(selected_difficulty)
	
	embark_requested.emit(final_config)
	
	# 平滑淡出后关闭
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.15)
	tw.tween_callback(func():
		visible = false
		closed.emit()
	)

func close_dialog() -> void:
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.15)
	tw.tween_callback(func():
		visible = false
		closed.emit()
	)

## 获取官方说明书母本真理数据
func _get_stage_master_info(stage_id: String) -> Dictionary:
	match stage_id:
		"STAGE_A":
			return {
				"title": "自然之星 (Nature Star)",
				"lore": "探险者为探寻人类寿命缩短之谜，前往永恒世界，与永恒者产生羁绊并复苏沉睡的生命能量。广袤的自然之地，生命循环的起点。",
				"objective": "夺取 4 颗黄金星星 (全场共有 6 大夺星途径，达成任 4 项即获胜)",
				"eternals": "• 上层：A 组永恒者 (凤凰/美人鱼/国王/妖精 随机 3 位)\n• 中层：B 组永恒者 (幽灵/骷髅/女巫/吸血鬼 随机 3 位)\n• 下层：C 组永恒者 (美杜莎/米诺陶/克拉肯/木乃伊 随机 3 位)",
				"mechanics": "• 基础三行地形：上层山脉(升序) / 中层洞穴(降序) / 下层营地(相邻异色异数)\n• A组专属能力卡打到关卡板块，满 3 张得星\n• 第 4 回清行触发强大清行奖励 (上层营地卡/中层回心/下层得星)"
			}
		"STAGE_B":
			return {
				"title": "幽灵镇 (Ghost Town)",
				"lore": "解开秘密的钥匙。阴森废弃的古镇，迷途的幽灵等待解脱与救赎。",
				"objective": "收集 4 把钥匙 (唤醒全部 4 位 B 组永恒者，每复苏 1 位得 1 把钥匙)",
				"eternals": "• 上层：B 组全部 4 位永恒者 (幽灵、骷髅、女巫、吸血鬼)\n• 中层：C 组永恒者 (随机 3 位)\n• 下层：A 组永恒者 (随机 3 位)",
				"mechanics": "• 星星机制转变：获得星星转为即时奖励 (摸取专属紫色星星卡)\n• 场地轮换：下层引入动态场地牌堆，清行即更迭规则\n• 故事模式救猫：心爱的黑猫被困上层第 4 格等待救援"
			}
		"STAGE_C":
			return {
				"title": "迷宫 (Labyrinth)",
				"lore": "逃离迷宫。错综复杂的古代迷宫，解开谜题方能逃出生天。",
				"objective": "收集 4 把钥匙 (全队协力解开 4 张迷宫谜题卡牌 Puzzle Cards)",
				"eternals": "• 上层：C 组永恒者 (美杜莎/米诺陶/克拉肯/木乃伊 随机 3 位)\n• 中层：A 组永恒者 (随机 3 位)\n• 下层：B 组永恒者 (随机 3 位)",
				"mechanics": "• 谜题卡牌机制：关卡卡槽翻开谜题卡，达成指定颜色/数字组合解开谜题\n• 双动态场地：中层与下层均由场地卡堆覆盖，迷宫地形多变"
			}
		"STAGE_D":
			return {
				"title": "守门人 (Gate Keeper)",
				"lore": "与守门人战斗。通往禁断圣域的大门，巍峨守门人阻断去路。",
				"objective": "收集 4 把钥匙 (与守门人激烈交锋，将其生命值削减至 0)",
				"eternals": "• 上层：D 组永恒者与守门人专属牌库\n• 中层：B 组永恒者 (随机 3 位)\n• 下层：C 组永恒者 (随机 3 位)",
				"mechanics": "• 守门人血槽：打出指定克制卡牌或供奉宝石造成伤害\n• 压制诅咒：守门人定期释放全场灵压诅咒，心心消耗加剧"
			}
		"STAGE_E":
			return {
				"title": "寂静 (Silent)",
				"lore": "一场寂静的试炼。无声虚空，彻底切断语言沟通的默契极限挑战。",
				"objective": "收集 4 把钥匙 (每位探险者/魔像各自达成特化专属任务卡)",
				"eternals": "• 上层：E 组随机永恒者\n• 中层：B 组永恒者 (随机 3 位)\n• 下层：C 组永恒者 (随机 3 位)",
				"mechanics": "• 绝对静默：严禁打字/沟通标记，仅凭推演协同\n• 任务牌分配：每位席位获得私密任务卡，完成后点亮专属钥匙"
			}
		"STAGE_F":
			return {
				"title": "龙之复苏 (Dragon Awakening)",
				"lore": "见证神龙复苏。永恒世界的终极真相，生命龙蛋破壳涅槃。",
				"objective": "收集 4 把钥匙 (复合多元史诗目标，激活龙蛋图腾见证龙之复苏)",
				"eternals": "• 上层：龙族永恒者神像与古龙之卵\n• 中层：全组别精英永恒者\n• 下层：远古神圣遗迹",
				"mechanics": "• 龙蛋孵化能量环：汇聚 5 色至纯能量喂养龙蛋\n• 终极生命循环：全场高频诅咒与高阶宝石合成交织"
			}
		_:
			return {
				"title": stage_id,
				"lore": "神秘的未勘探战役领域。",
				"objective": "达成关卡指定目标以获胜",
				"eternals": "未知永恒者阵营",
				"mechanics": "标准战场规则"
			}
