# 结算上下文数据契约 (SettlementContext)
# 承载胜负结算全量上下文数据，与底离散规则彻底解耦
class_name SettlementContext
extends RefCounted

var is_victory: bool = true
var stage_id: String = "STAGE_A"
var stage_title: String = "自然之星"
var stage_code: String = "Stage A"
var game_mode: StageRunConfig.GameMode = StageRunConfig.GameMode.SOLO_GOLEMS
var player_count: int = 3
var difficulty: StageRunConfig.Difficulty = StageRunConfig.Difficulty.NOVICE
var turn_count: int = 15
var target_collected: int = 4
var target_total: int = 4
var defeat_reason: String = ""
var next_stage_id: String = ""
var next_stage_title: String = ""
var next_stage_code: String = ""
var is_all_stages_completed: bool = false
var rank_letter: String = "S"
var rank_title: String = "至臻神契"

## 关卡静态元数据辅助映射
const STAGE_CODE_MAP: Dictionary = {
	"STAGE_A": {"code": "Stage A", "title": "自然之星", "target_name": "黄金星星", "next_id": "STAGE_B"},
	"STAGE_B": {"code": "Stage B", "title": "幽灵镇", "target_name": "古老钥匙", "next_id": "STAGE_C"},
	"STAGE_C": {"code": "Stage C", "title": "迷宫", "target_name": "古老钥匙", "next_id": "STAGE_D"},
	"STAGE_D": {"code": "Stage D", "title": "守门人", "target_name": "古老钥匙", "next_id": "STAGE_E"},
	"STAGE_E": {"code": "Stage E", "title": "寂静", "target_name": "古老钥匙", "next_id": "STAGE_F"},
	"STAGE_F": {"code": "Stage F", "title": "龙之复苏", "target_name": "古老钥匙", "next_id": ""}
}

## 规范化关卡 ID
static func normalize_stage_id(raw_id: String) -> String:
	var u := raw_id.to_upper()
	if u.contains("STAGE_A") or u.begins_with("STAGE_A") or u == "A":
		return "STAGE_A"
	if u.contains("STAGE_B") or u.begins_with("STAGE_B") or u == "B":
		return "STAGE_B"
	if u.contains("STAGE_C") or u.begins_with("STAGE_C") or u == "C":
		return "STAGE_C"
	if u.contains("STAGE_D") or u.begins_with("STAGE_D") or u == "D":
		return "STAGE_D"
	if u.contains("STAGE_E") or u.begins_with("STAGE_E") or u == "E":
		return "STAGE_E"
	if u.contains("STAGE_F") or u.begins_with("STAGE_F") or u == "F":
		return "STAGE_F"
	return "STAGE_A"

## 计算对局评级 (Rank S / A / B / C)
static func calculate_rank(turns: int, diff: StageRunConfig.Difficulty) -> Dictionary:
	if turns <= 18 or diff == StageRunConfig.Difficulty.EXPERT:
		return {"letter": "S", "title": TranslationServer.translate(LocalizationKeys.UI_DIALOG_RANK_S)}
	elif turns <= 25:
		return {"letter": "A", "title": TranslationServer.translate(LocalizationKeys.UI_DIALOG_RANK_A)}
	elif turns <= 35:
		return {"letter": "B", "title": TranslationServer.translate(LocalizationKeys.UI_DIALOG_RANK_B)}
	else:
		return {"letter": "C", "title": TranslationServer.translate(LocalizationKeys.UI_DIALOG_RANK_C)}

## 获取难度本地化名称
static func get_difficulty_name(diff: StageRunConfig.Difficulty) -> String:
	match diff:
		StageRunConfig.Difficulty.NOVICE:
			return TranslationServer.translate(LocalizationKeys.UI_DIALOG_DIFF_NOVICE)
		StageRunConfig.Difficulty.STANDARD:
			return TranslationServer.translate(LocalizationKeys.UI_DIALOG_DIFF_STANDARD)
		StageRunConfig.Difficulty.VETERAN:
			return TranslationServer.translate(LocalizationKeys.UI_DIALOG_DIFF_VETERAN)
		StageRunConfig.Difficulty.EXPERT:
			return TranslationServer.translate(LocalizationKeys.UI_DIALOG_DIFF_EXPERT)
		_:
			return TranslationServer.translate(LocalizationKeys.UI_DIALOG_DIFF_STANDARD)

## 获取关卡本地化标题
static func get_localized_stage_title(norm_stage_id: String, fallback: String = "") -> String:
	match norm_stage_id:
		"STAGE_A": return TranslationServer.translate(LocalizationKeys.UI_DIALOG_STAGE_A_TITLE)
		"STAGE_B": return TranslationServer.translate(LocalizationKeys.UI_DIALOG_STAGE_B_TITLE)
		"STAGE_C": return TranslationServer.translate(LocalizationKeys.UI_DIALOG_STAGE_C_TITLE)
		"STAGE_D": return TranslationServer.translate(LocalizationKeys.UI_DIALOG_STAGE_D_TITLE)
		"STAGE_E": return TranslationServer.translate(LocalizationKeys.UI_DIALOG_STAGE_E_TITLE)
		"STAGE_F": return TranslationServer.translate(LocalizationKeys.UI_DIALOG_STAGE_F_TITLE)
		_: return fallback

## 工厂方法：基于 StageRunConfig 与运行时数据构建
static func create_context(
	p_is_victory: bool,
	p_config: StageRunConfig,
	p_turn_count: int,
	p_target_collected: int = 4,
	p_defeat_reason: String = ""
) -> SettlementContext:
	var ctx := SettlementContext.new()
	ctx.is_victory = p_is_victory
	ctx.turn_count = p_turn_count
	ctx.target_collected = p_target_collected
	ctx.defeat_reason = p_defeat_reason
	
	if p_config != null:
		ctx.stage_id = normalize_stage_id(String(p_config.stage_id))
		ctx.game_mode = p_config.game_mode
		ctx.player_count = p_config.player_count
		ctx.difficulty = p_config.difficulty
		ctx.target_total = p_config.target_stars if p_config.target_stars > 0 else 4
	else:
		ctx.stage_id = "STAGE_A"
		ctx.game_mode = StageRunConfig.GameMode.SOLO_GOLEMS
		ctx.player_count = 3
		ctx.difficulty = StageRunConfig.Difficulty.NOVICE
		ctx.target_total = 4

	var meta: Dictionary = STAGE_CODE_MAP.get(ctx.stage_id, STAGE_CODE_MAP["STAGE_A"])
	ctx.stage_code = meta.get("code", "Stage A")
	ctx.stage_title = get_localized_stage_title(ctx.stage_id, meta.get("title", "自然之星"))
	
	var nxt_id: String = meta.get("next_id", "")
	if nxt_id != "":
		ctx.next_stage_id = nxt_id
		var nxt_meta: Dictionary = STAGE_CODE_MAP.get(nxt_id, {})
		ctx.next_stage_code = nxt_meta.get("code", "")
		ctx.next_stage_title = get_localized_stage_title(nxt_id, nxt_meta.get("title", ""))
		ctx.is_all_stages_completed = false
	else:
		ctx.next_stage_id = ""
		ctx.next_stage_code = ""
		ctx.next_stage_title = ""
		ctx.is_all_stages_completed = true

	var rank_info := calculate_rank(ctx.turn_count, ctx.difficulty)
	ctx.rank_letter = rank_info["letter"]
	ctx.rank_title = rank_info["title"]
	
	return ctx
