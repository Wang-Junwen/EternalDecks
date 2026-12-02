# 全项目公共卡牌视图工厂 (统一标准卡牌视图实例化、展示态配置、交互穿透与 Tooltip 透传)
class_name CardViewFactory
extends RefCounted

const PREFAB_NUMBER_CARD: PackedScene = preload("res://scenes/cards/NumberCardView.tscn")
const PREFAB_ABILITY_CARD: PackedScene = preload("res://scenes/cards/AbilityCardView.tscn")
const LocalizationKeys = preload("res://scripts/presentation/LocalizationKeys.gd")

## 卡牌视图展示上下文枚举（决定默认交互性、发光抑制、穿透与尺寸预设）
enum DisplayContext {
	INTERACTIVE_HAND, ## 玩家手牌区 / 魔像托盘：可点击、可悬停上浮、可拖拽、允许 R 牌正常流光
	FIELD_SLOT,       ## 场地 3x4 卡槽：不可单独交互、鼠标穿透至 CardSlot（支持米诺陶置换选槽）、常规投影
	RIVER_SLOT,       ## 生命之河前 5 格槽：不可单独交互、鼠标穿透至 CardSlot（支持克拉肯选牌）、常规投影
	REWARD_STACK,     ## 生命之河 Slot 5 R 牌叠放展台：不可交互、鼠标穿透、强抑制外溢光晕
	DIALOG_PREVIEW,   ## 弹窗网格检视（如 VortexInspectDialog）：不可交互、鼠标穿透至外层 Button、抑制光晕、支持 Tooltip 透传
	TOOLTIP_MINI      ## 悬浮 Tips / 图鉴微缩预览：纯静态展示、紧凑尺寸、全递归穿透、抑制光晕
}

## 卡牌标准尺寸规格枚举
enum SizePreset {
	NORMAL,  ## ThemeStyles.CARD_SIZE_NORMAL (110 x 154)
	COMPACT, ## ThemeStyles.CARD_SIZE_COMPACT (85 x 119)
	CUSTOM   ## 使用 options[OPT_CUSTOM_SIZE] 指定的 Vector2 尺寸
}

## Options 字典标准键名常量
const OPT_IS_INTERACTIVE: StringName = &"is_interactive"
const OPT_SUPPRESS_AURA_GLOW: StringName = &"suppress_aura_glow"
const OPT_IS_STACKED_BOTTOM: StringName = &"is_stacked_bottom"
const OPT_MOUSE_PASSTHROUGH: StringName = &"mouse_passthrough"
const OPT_SIZE_PRESET: StringName = &"size_preset"
const OPT_CUSTOM_SIZE: StringName = &"custom_size"
const OPT_SCALE: StringName = &"scale"
const OPT_TOOLTIP_HOST: StringName = &"tooltip_host"

## 1. 核心工厂方法：依据 CardInstance 与 DisplayContext 实例化并配置标准卡牌视图
## 若 card == null 或 card.definition == null，返回 null 并输出 push_warning，不崩溃。
static func create_card_view(
	card: CardInstance,
	context: DisplayContext = DisplayContext.INTERACTIVE_HAND,
	options: Dictionary = {}
) -> Control:
	if card == null or card.definition == null:
		push_warning("[CardViewFactory] create_card_view 收到无效卡牌实例或空定义，已安全返回 null。")
		return null

	var def := card.definition
	var card_view: Control = null

	match def.card_type:
		CardDefinition.CardType.GAME_OVER_CARD:
			var av: AbilityCardView = PREFAB_ABILITY_CARD.instantiate()
			var desc: String = def.description if def.description != "" else TranslationServer.translate(LocalizationKeys.UI_CARD_GAME_OVER_FALLBACK_DESC)
			av.setup(card.instance_id, TranslationServer.translate(LocalizationKeys.UI_CARD_GAME_OVER_TITLE), "💀", desc)
			card_view = av
		CardDefinition.CardType.ABILITY:
			var av: AbilityCardView = PREFAB_ABILITY_CARD.instantiate()
			av.setup_from_instance(card)
			card_view = av
		CardDefinition.CardType.ETERNAL_SKILL:
			var nv: NumberCardView = PREFAB_NUMBER_CARD.instantiate()
			nv.setup_from_instance(card)
			if not nv.is_rare_wild and not nv.is_camp_reward and nv.number_value <= 0:
				nv.number_value = 1
			card_view = nv
		_:
			var nv: NumberCardView = PREFAB_NUMBER_CARD.instantiate()
			nv.setup_from_instance(card)
			card_view = nv

	if card_view == null:
		return null

	configure_card_view(card_view, context, options)
	return card_view

## 2. 快捷方法：创建可交互手牌视图（等价于 context = INTERACTIVE_HAND）
static func create_interactive_card(
	card: CardInstance,
	options: Dictionary = {}
) -> Control:
	return create_card_view(card, DisplayContext.INTERACTIVE_HAND, options)

## 3. 快捷方法：创建纯展示态卡牌视图（等价于 context = DIALOG_PREVIEW）
static func create_display_card(
	card: CardInstance,
	options: Dictionary = {}
) -> Control:
	return create_card_view(card, DisplayContext.DIALOG_PREVIEW, options)

## 4. 对已有卡牌视图实例（如入槽复用节点）统一应用 DisplayContext 与覆盖选项
static func configure_card_view(
	card_view: Control,
	context: DisplayContext,
	options: Dictionary = {}
) -> void:
	if card_view == null or not is_instance_valid(card_view):
		return

	var resolved := resolve_options(context, options)
	_apply_resolved_options(card_view, resolved)

	if not card_view.is_node_ready():
		var host: Control = resolved.get(OPT_TOOLTIP_HOST, null) as Control
		var view_ref: WeakRef = weakref(card_view)
		var host_ref: WeakRef = weakref(host) if host != null else null
		card_view.ready.connect(func() -> void:
			var cv: Control = view_ref.get_ref() as Control
			if cv == null or not is_instance_valid(cv):
				return
			var callback_resolved: Dictionary = resolved.duplicate()
			if host_ref != null:
				var h: Control = host_ref.get_ref() as Control
				callback_resolved[OPT_TOOLTIP_HOST] = h if (h != null and is_instance_valid(h)) else null
			_apply_resolved_options(cv, callback_resolved)
		, Object.CONNECT_ONE_SHOT)

## 5. 提取任意标准卡牌视图的完整可读 Tooltip 文本（兼容 NumberCardView 与 AbilityCardView）
static func extract_tooltip_text(card_view: Control) -> String:
	if card_view == null or not is_instance_valid(card_view):
		return ""
	if card_view.tooltip_text.strip_edges() != "":
		return card_view.tooltip_text

	# 若视图尚未入树执行 _update_view()，依据视图属性回退构造完整语义文本
	if card_view is AbilityCardView or ("ability_title" in card_view and "ability_desc" in card_view):
		var t := str(card_view.get("ability_title"))
		var d := str(card_view.get("ability_desc"))
		if t != "" or d != "":
			return TranslationServer.translate(LocalizationKeys.UI_CARD_ABILITY_TOOLTIP_FMT) % [t, d]

	if card_view is NumberCardView or ("number_value" in card_view and "primary_color" in card_view):
		if bool(card_view.get("is_camp_reward")):
			return TranslationServer.translate(LocalizationKeys.UI_CARD_CAMP_REWARD_TOOLTIP)
		if bool(card_view.get("is_rare_wild")):
			return TranslationServer.translate(LocalizationKeys.UI_CARD_RARE_TOOLTIP)
		var p_color := int(card_view.get("primary_color")) as CardDefinition.CardColor
		var s_color := int(card_view.get("secondary_color")) as CardDefinition.CardColor
		if s_color != CardDefinition.CardColor.NONE:
			return TranslationServer.translate(LocalizationKeys.UI_CARD_DUAL_TOOLTIP_FMT) % [
				ThemeStyles.get_suit_name_cn(p_color),
				ThemeStyles.get_suit_name_cn(s_color)
			]
		var num_val := int(card_view.get("number_value"))
		return TranslationServer.translate(LocalizationKeys.UI_CARD_NUMBER_TOOLTIP_FMT) % [ThemeStyles.get_suit_name_cn(p_color), num_val]

	return ""

## 6. 递归设置节点树鼠标穿透（mouse_filter = MOUSE_FILTER_IGNORE）或恢复根交互
static func set_mouse_passthrough_recursive(node: Node, passthrough: bool) -> void:
	if node == null or not is_instance_valid(node):
		return
	if passthrough:
		if node is Control:
			(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		for child in node.get_children():
			set_mouse_passthrough_recursive(child, true)
	else:
		if node is Control:
			(node as Control).mouse_filter = Control.MOUSE_FILTER_STOP
		for child in node.get_children():
			set_mouse_passthrough_recursive(child, true)

## 7. 查询某上下文合成后的最终配置字典（供单元测试与调试断言）
static func resolve_options(context: DisplayContext, options: Dictionary = {}) -> Dictionary:
	var defaults: Dictionary = _get_context_defaults(context)
	for raw_key in options.keys():
		var key: StringName = raw_key if raw_key is StringName else StringName(str(raw_key))
		defaults[key] = options[raw_key]
	return defaults

static func _get_context_defaults(context: DisplayContext) -> Dictionary:
	var base := {
		OPT_IS_INTERACTIVE: false,
		OPT_SUPPRESS_AURA_GLOW: false,
		OPT_IS_STACKED_BOTTOM: false,
		OPT_MOUSE_PASSTHROUGH: true,
		OPT_SIZE_PRESET: SizePreset.NORMAL,
		OPT_CUSTOM_SIZE: ThemeStyles.CARD_SIZE_NORMAL,
		OPT_SCALE: Vector2.ONE,
		OPT_TOOLTIP_HOST: null
	}
	match context:
		DisplayContext.INTERACTIVE_HAND:
			base[OPT_IS_INTERACTIVE] = true
			base[OPT_SUPPRESS_AURA_GLOW] = false
			base[OPT_MOUSE_PASSTHROUGH] = false
			base[OPT_SIZE_PRESET] = SizePreset.NORMAL
		DisplayContext.FIELD_SLOT:
			base[OPT_IS_INTERACTIVE] = false
			base[OPT_SUPPRESS_AURA_GLOW] = false
			base[OPT_MOUSE_PASSTHROUGH] = true
			base[OPT_SIZE_PRESET] = SizePreset.NORMAL
		DisplayContext.RIVER_SLOT:
			base[OPT_IS_INTERACTIVE] = false
			base[OPT_SUPPRESS_AURA_GLOW] = false
			base[OPT_MOUSE_PASSTHROUGH] = true
			base[OPT_SIZE_PRESET] = SizePreset.NORMAL
		DisplayContext.REWARD_STACK:
			base[OPT_IS_INTERACTIVE] = false
			base[OPT_SUPPRESS_AURA_GLOW] = true
			base[OPT_MOUSE_PASSTHROUGH] = true
			base[OPT_SIZE_PRESET] = SizePreset.NORMAL
		DisplayContext.DIALOG_PREVIEW:
			base[OPT_IS_INTERACTIVE] = false
			base[OPT_SUPPRESS_AURA_GLOW] = true
			base[OPT_MOUSE_PASSTHROUGH] = true
			base[OPT_SIZE_PRESET] = SizePreset.NORMAL
		DisplayContext.TOOLTIP_MINI:
			base[OPT_IS_INTERACTIVE] = false
			base[OPT_SUPPRESS_AURA_GLOW] = true
			base[OPT_MOUSE_PASSTHROUGH] = true
			base[OPT_SIZE_PRESET] = SizePreset.COMPACT
	return base

static func _resolve_target_size(resolved: Dictionary) -> Vector2:
	var preset := int(resolved.get(OPT_SIZE_PRESET, SizePreset.NORMAL)) as SizePreset
	match preset:
		SizePreset.COMPACT:
			return ThemeStyles.CARD_SIZE_COMPACT
		SizePreset.CUSTOM:
			var custom_sz: Variant = resolved.get(OPT_CUSTOM_SIZE, ThemeStyles.CARD_SIZE_NORMAL)
			if custom_sz is Vector2 and custom_sz.x > 0.0 and custom_sz.y > 0.0:
				return custom_sz
			return ThemeStyles.CARD_SIZE_NORMAL
		_:
			return ThemeStyles.CARD_SIZE_NORMAL

static func _apply_resolved_options(card_view: Control, resolved: Dictionary) -> void:
	if card_view == null or not is_instance_valid(card_view):
		return

	var interactive := bool(resolved.get(OPT_IS_INTERACTIVE, false))
	if "is_interactive" in card_view:
		card_view.set("is_interactive", interactive)
	card_view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if interactive else Control.CURSOR_ARROW

	var target_size := _resolve_target_size(resolved)
	card_view.custom_minimum_size = target_size
	card_view.size = target_size
	card_view.pivot_offset = target_size * 0.5

	var target_scale: Variant = resolved.get(OPT_SCALE, Vector2.ONE)
	if target_scale is Vector2:
		card_view.scale = target_scale

	var suppress_glow := bool(resolved.get(OPT_SUPPRESS_AURA_GLOW, false))
	var is_bottom := bool(resolved.get(OPT_IS_STACKED_BOTTOM, false))
	if card_view.has_method("set_suppress_aura_glow"):
		card_view.call("set_suppress_aura_glow", suppress_glow, is_bottom)

	var passthrough := bool(resolved.get(OPT_MOUSE_PASSTHROUGH, true))
	set_mouse_passthrough_recursive(card_view, passthrough)

	var host: Variant = resolved.get(OPT_TOOLTIP_HOST, null)
	if host is Control and is_instance_valid(host):
		var tip := extract_tooltip_text(card_view)
		if tip != "":
			(host as Control).tooltip_text = tip
