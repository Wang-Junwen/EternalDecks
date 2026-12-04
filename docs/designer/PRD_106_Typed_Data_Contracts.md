# PRD #106：跨模块 Dictionary 契约强类型化（Typed Data Contracts）技术设计规范

> **任务编号**：Vikunja Task #106（P0 架构重构）  
> **文档状态**：技术设计定稿（待 Coordinator 审核并安排开发拆单）  
> **设计负责人**：`designer_agent`（产品与规则设计专家）  
> **面向对象**：主控主程（`coordinator_agent`）、核心逻辑开发（`core_dev_agent`）、界面交互开发（`ui_dev_agent`）、质量保证（`qa_agent`）  
> **架构依据**：[Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md)（第三章 P0-3 节）  
> **规则母本影响**：纯工程内部数据契约强类型重构，**零玩法规则改动、零数值调整、零 UI 表现与交互手感变化**

---

## 1. 背景、现状盘点与并行 P0 边界切割

### 1.1 现状问题与源码事实核查

经只读全量检索 `scripts/`、`scenes/` 与 `tests/`，当前跨模块边界存在以下 **4 类高频弱类型 `Dictionary` 契约**，极易因键名拼写错误导致运行时静默失败，且阻碍静态重构与 IDE 补全：

1. **区域流转参数字典（`CardZones.move_card` / `move_cards`）**
   - 实际路径：`scripts/core/zones/CardZones.gd`（注：位于 `zones/` 而非 `models/`）。
   - 当前签名：`move_card(state: GameState, instance_id: int, to_zone: CardInstance.Zone, target_args: Dictionary = {}) -> bool`。
   - 调用规模：`scripts/` 生产代码共 **31 处**调用（分布于 `ActionResolver.gd`、`GameEngine.gd`、`TurnLifecycleManager.gd`、`AbilityResolver.gd`、`GiveResolver.gd`、`InsightResolver.gd`、`JewelResolver.gd`、`PlayResolver.gd`、`SoloGolemController.gd`）；`tests/` 测试代码共 **198 处**调用。
   - 隐式键名集合（由 `_insert_into_target_zone` 消费）：`seat_id`、`is_face_down`、`at_bottom`、`row`、`slot`、`eternal_id`、`is_rare_deck`。

2. **交互高亮槽位数组（`InputStateMachine.highlight_slots_requested`）**
   - 实际路径：`scripts/interaction/InputStateMachine.gd:18`。
   - 当前签名：`signal highlight_slots_requested(legal_slots: Array)`，注释约定为 `Array[{row: int, slot: int, is_river: bool}]`，实际发射还包含 `is_stage_zone: bool` 与 `is_vortex: bool`。
   - 发射点：`InputStateMachine.gd` 共 **9 处** `emit`（7 处传 `[]`，2 处构造 `Array[Dictionary]`）。
   - 消费点：`scenes/board/BoardView.gd:895-928`（`_on_highlight_slots_requested`）与 `tests/bugfix/test_bug_74_ability_card_placement.gd:88-103`。

3. **状态机变更上下文字典（`InputStateMachine.state_changed`）**
   - 实际路径：`scripts/interaction/InputStateMachine.gd:17`。
   - 当前签名：`signal state_changed(new_state: State, context: Dictionary)`。
   - 发射点：`InputStateMachine.gd` 共 **12 处** `emit`，覆盖 `IDLE`、`PLAY_MODE`、`CRAFT_MODE`（含 Stage 1/2）、`GIVE_MODE`、`ABILITY_TARGET_MODE`（女巫/克拉肯/美杜莎）。
   - 消费点：`scenes/board/BoardView.gd:975-1035`（`_on_state_changed`，通过 10 余次 `context.get(...)` 取值）、`tests/bugfix/test_bug_96_gem_recipe_selection.gd:175-182`、`tests/qa/test_qa_bug_96_gem_recipe_selection.gd:361-379`。

4. **对局席位配置字典列表（`StageRunConfig.seat_configs`）**
   - 实际路径：`scripts/core/models/StageRunConfig.gd:41`。
   - 当前类型：`var seat_configs: Array = []`，元素为含 `seat_id`、`name`、`hand_limit`、`insight_tokens`、`color`、可选 `secondary_color` 的裸字典。
   - 消费点：`scripts/core/engine/GameEngine.gd:54-59`（初始化 `PlayerState`）及 `StageRunConfig.to_dict()` / `from_dict()`。

### 1.2 与并行 P0 重构单（#104 / #105）的精确边界切割

为避免多个 P0 重构任务在相同文件交叉修改导致工作区冲突或需求膨胀，本单严格执行以下边界切割：

| 类别 | 归属任务 | 本单（#106）处理策略 |
| :--- | :---: | :--- |
| **`SlotRef`、`ZoneMoveArgs`、`StateChangeContext`、`SeatConfig`** 及其直接生产/消费边界改造 | **#106（本单）** | **In Scope（必做）** |
| `BoardView` Presenter 拆分（`BoardTopBarPresenter` 等）、`setup(refs: Dictionary)` 统一、`has_method` 清理 | **#104** | **Out of Scope（严禁触碰）**；#106 仅修改 `BoardView.gd` 中 `_on_highlight_slots_requested` 与 `_on_state_changed` 两个信号槽 |
| `EternalDatabase`、`TooltipData`、`CampaignProgress.STAGE_METADATA`、`BoardView.TERRAIN_DISPLAY_CONFIG`、`GameEngine.ETERNAL_DECK_SPECS` 外置为 `.tres` | **#105** | **Out of Scope（严禁触碰）** |
| `SceneRouter.save_data` 与 `GameState.serialize()` 存档资源化 | **P1-3（后续单）** | **Out of Scope（严禁触碰）** |
| `GameEvents.presentation_sync_requested(sync_id, context)` 与 `ghost_solo_draw_resolved` | **后续 P1 延伸建议** | **Out of Scope**：因涉及 `PresentationSyncController` 及 12+ 个 #94/#95 核心/QA 测试信号签名，不在本单强行捆绑扩单 |
| 内部私有局部字典与结构自检字典（如 `TurnLifecycleManager._pending_post_action`、`GameState.verify_state_invariants()`、`GameState.get_workshop_recipes_info()`、`FieldState.cycle_row_terrain()`） | — | **保留现状**：属于函数局部实现或同构统计，不强制过度对象化 |

> **命名与工程卫生约束（对齐架构审视报告 P2-4）**：所有新增强类型类统一使用 `class_name` 注册全局类型并继承 `RefCounted`；**严禁**在引用方脚本顶部再写 `const X = preload("res://.../X.gd")` 遮蔽全局 `class_name`。

---

## 2. 强类型契约类详细设计

### 2.1 `SlotRef`（槽位引用值对象）

- **脚本路径**：`scripts/core/models/SlotRef.gd`
- **类声明**：`class_name SlotRef extends RefCounted`
- **职责**：替代 `highlight_slots_requested` 与 `StateChangeContext.legal_slots` 中无类型的 `{row, slot, is_river, is_stage_zone, is_vortex}` 字典。

#### 字段定义
| 字段名 | 类型 | 默认值 | 说明 |
| :--- | :---: | :---: | :--- |
| `row` | `int` | `-1` | 场域行索引（`0..2`）；非场域槽位约定为河流 `-1`、关卡区 `-2`、漩涡 `-3` |
| `slot` | `int` | `-1` | 槽位索引（场域 `0..5`、河流 `0..4`、关卡区收集位等） |
| `is_river` | `bool` | `false` | 是否为生命之河槽位 |
| `is_stage_zone` | `bool` | `false` | 是否为关卡能力牌收集区（A 组能力卡） |
| `is_vortex` | `bool` | `false` | 是否为弃牌区 / 漩涡槽位 |

#### 方法契约
```gdscript
class_name SlotRef
extends RefCounted

enum TargetKind {
	FIELD,
	RIVER,
	STAGE_ZONE,
	VORTEX
}

var row: int = -1
var slot: int = -1
var is_river: bool = false
var is_stage_zone: bool = false
var is_vortex: bool = false

func _init(
	p_row: int = -1,
	p_slot: int = -1,
	p_is_river: bool = false,
	p_is_stage_zone: bool = false,
	p_is_vortex: bool = false
) -> void:
	row = p_row
	slot = p_slot
	is_river = p_is_river
	is_stage_zone = p_is_stage_zone
	is_vortex = p_is_vortex

## 静态工厂方法（唯一推荐构造入口）
static func field(p_row: int, p_slot: int) -> SlotRef:
	return SlotRef.new(p_row, p_slot, false, false, false)

static func river(p_slot: int) -> SlotRef:
	return SlotRef.new(-1, p_slot, true, false, false)

static func stage_zone(p_slot: int = 0) -> SlotRef:
	return SlotRef.new(-2, p_slot, false, true, false)

static func vortex(p_slot: int = 0) -> SlotRef:
	return SlotRef.new(-3, p_slot, false, false, true)

## 分类判定辅助
func get_target_kind() -> TargetKind:
	if is_river:
		return TargetKind.RIVER
	if is_stage_zone:
		return TargetKind.STAGE_ZONE
	if is_vortex:
		return TargetKind.VORTEX
	return TargetKind.FIELD

func is_field() -> bool:
	return not is_river and not is_stage_zone and not is_vortex

## 等值比较与序列化
func equals(other: SlotRef) -> bool:
	if other == null:
		return false
	return (
		row == other.row
		and slot == other.slot
		and is_river == other.is_river
		and is_stage_zone == other.is_stage_zone
		and is_vortex == other.is_vortex
	)

static func from_dict(data: Dictionary) -> SlotRef:
	return SlotRef.new(
		int(data.get("row", -1)),
		int(data.get("slot", -1)),
		bool(data.get("is_river", false)),
		bool(data.get("is_stage_zone", false)),
		bool(data.get("is_vortex", false))
	)

func to_dict() -> Dictionary:
	return {
		"row": row,
		"slot": slot,
		"is_river": is_river,
		"is_stage_zone": is_stage_zone,
		"is_vortex": is_vortex
	}
```

---

### 2.2 `ZoneMoveArgs`（区域流转目标参数对象）

- **脚本路径**：`scripts/core/zones/ZoneMoveArgs.gd`
- **类声明**：`class_name ZoneMoveArgs extends RefCounted`
- **职责**：替代 `CardZones.move_card()` 与 `CardZones.move_cards()` 中的 `target_args: Dictionary`，彻底消除 `"seat_id"`、`"at_bottom"`、`"is_face_down"`、`"row"`、`"slot"`、`"eternal_id"`、`"is_rare_deck"` 的键名拼写风险。

#### 字段定义
| 字段名 | 类型 | 默认值 | 适用目标区域 | 说明 |
| :--- | :---: | :---: | :--- | :--- |
| `seat_id` | `int` | `-1` | `PLAYER_HAND`, `PLAYER_DECK`, `PLAYER_DISCARD` | 目标席位 ID；`-1` 表示未覆盖，沿用 `inst.owner_seat_id`（与原逻辑完全一致） |
| `at_bottom` | `bool` | `false` | `PLAYER_DECK` | `true` 时垫入牌库底（`append`），`false` 时置于牌库顶（`push_front`） |
| `is_face_down` | `bool` | `false` | `PLAYER_HAND` | 是否暗置入目标手牌（多人传屏模式传牌） |
| `row` | `int` | `-1` | `FIELD` | 场域行坐标（`0..2`） |
| `slot` | `int` | `-1` | `FIELD` | 场域槽位坐标（`0..5`） |
| `eternal_id` | `StringName` | `&""` | `ETERNAL_POOL` | 目标永恒者 ID |
| `is_rare_deck` | `bool` | `false` | `ETERNAL_POOL` | 是否放入河流稀有奖励牌堆（`river_rare_deck`） |

#### 方法契约
```gdscript
class_name ZoneMoveArgs
extends RefCounted

var seat_id: int = -1
var at_bottom: bool = false
var is_face_down: bool = false
var row: int = -1
var slot: int = -1
var eternal_id: StringName = &""
var is_rare_deck: bool = false

## 常用构造工厂
static func empty() -> ZoneMoveArgs:
	return ZoneMoveArgs.new()

static func for_hand(p_seat_id: int, p_face_down: bool = false) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.seat_id = p_seat_id
	args.is_face_down = p_face_down
	return args

static func for_deck(p_seat_id: int, p_at_bottom: bool = false) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.seat_id = p_seat_id
	args.at_bottom = p_at_bottom
	return args

static func for_discard(p_seat_id: int) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.seat_id = p_seat_id
	return args

static func for_seat(p_seat_id: int, p_at_bottom: bool = false, p_face_down: bool = false) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.seat_id = p_seat_id
	args.at_bottom = p_at_bottom
	args.is_face_down = p_face_down
	return args

static func for_field(p_row: int, p_slot: int) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.row = p_row
	args.slot = p_slot
	return args

static func for_eternal(p_eternal_id: StringName) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.eternal_id = p_eternal_id
	return args

static func for_rare_deck() -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	args.is_rare_deck = true
	return args

## 向后兼容字典适配器（仅供兼容过渡期与反序列化使用）
static func from_dict(data: Dictionary) -> ZoneMoveArgs:
	var args := ZoneMoveArgs.new()
	if data.is_empty():
		return args
	args.seat_id = int(data.get("seat_id", -1))
	args.at_bottom = bool(data.get("at_bottom", false))
	args.is_face_down = bool(data.get("is_face_down", false))
	args.row = int(data.get("row", -1))
	args.slot = int(data.get("slot", -1))
	args.eternal_id = StringName(data.get("eternal_id", ""))
	args.is_rare_deck = bool(data.get("is_rare_deck", false))
	return args
```

#### `CardZones.gd` 逻辑对接规范
- 在 `CardZones._insert_into_target_zone` 中：
  - `PLAYER_HAND`: `var target_seat: int = args.seat_id if args.seat_id >= 0 else inst.owner_seat_id`
  - `PLAYER_DECK`: `var target_seat: int = args.seat_id if args.seat_id >= 0 else inst.owner_seat_id`；`at_bottom = args.at_bottom`
  - `PLAYER_DISCARD`: `var target_seat: int = args.seat_id if args.seat_id >= 0 else inst.owner_seat_id`
  - `FIELD`: `var row: int = args.row`；`var slot: int = args.slot`
  - `ETERNAL_POOL`: `var eternal_id: StringName = args.eternal_id`；`var is_rare_deck: bool = args.is_rare_deck`

---

### 2.3 `StateChangeContext`（状态机状态变更上下文）

- **脚本路径**：`scripts/interaction/StateChangeContext.gd`
- **类声明**：`class_name StateChangeContext extends RefCounted`
- **职责**：精确覆盖 `InputStateMachine` 全 12 处 `state_changed.emit(...)` 载荷与 `BoardView._on_state_changed(...)` 全部分支消费字段，消除一切 `.get("...", ...)` 散落字典访问。

#### 字段定义（逐项核对 `InputStateMachine.gd` 全部发射与 `BoardView.gd` 全部消费）
| 字段名 | 类型 | 默认值 | 原字典键名 | 适用模式 |
| :--- | :---: | :---: | :--- | :--- |
| `selected_card_id` | `int` | `-1` | `"selected_card_id"` | `IDLE`(撤销保留) / `PLAY_MODE` |
| `selected_cards` | `Array[int]` | `[]` | `"selected_cards"` | `IDLE`(撤销保留) / `PLAY_MODE` / `CRAFT_MODE` |
| `legal_slots` | `Array[SlotRef]` | `[]` | `"legal_slots"` | `PLAY_MODE` |
| `give_card_id` | `int` | `-1` | `"give_card_id"` | `GIVE_MODE` |
| `target_seat` | `int` | `-1` | `"target_seat"` | `GIVE_MODE` |
| `extra_discard` | `int` | `-1` | `"extra_discard"` | `GIVE_MODE`（骷髅税） |
| `recipe` | `StringName` | `&""` | `"recipe"` | `CRAFT_MODE` / `ABILITY_TARGET_MODE`(女巫) |
| `appease` | `StringName` | `&""` | `"appease"` | `CRAFT_MODE` |
| `target_slot` | `int` | `-1` | `"target_slot"` | `CRAFT_MODE` |
| `target_eternal` | `StringName` | `&""` | `"target_eternal"` | `CRAFT_MODE` |
| `craft_stage` | `int` | `1` | `"craft_stage"` | `CRAFT_MODE` / `ABILITY_TARGET_MODE`(女巫) |
| `is_locked` | `bool` | `false` | `"is_locked"` | `CRAFT_MODE`（Stage 2 锁定） |
| `available_eternals` | `Array[StringName]` | `[]` | `"available_eternals"` | `CRAFT_MODE`（Stage 2 候选神明） |
| `ability_id` | `StringName` | `&""` | `"ability_id"` | `ABILITY_TARGET_MODE` |
| `ability_step` | `StringName` | `&""` | `"step"` | `ABILITY_TARGET_MODE`（`&"SELECT_RECIPE"` / `&"SELECT_ETERNAL"`） |
| `max_take` | `int` | `0` | `"max_take"` | `ABILITY_TARGET_MODE`（克拉肯） |
| `ability_selected_cards` | `Array[int]` | `[]` | `"selected"` | `ABILITY_TARGET_MODE`（克拉肯已选卡牌） |

#### 方法契约与关键注意点
```gdscript
class_name StateChangeContext
extends RefCounted

var selected_card_id: int = -1
var selected_cards: Array[int] = []
var legal_slots: Array[SlotRef] = []

var give_card_id: int = -1
var target_seat: int = -1
var extra_discard: int = -1

var recipe: StringName = &""
var appease: StringName = &""
var target_slot: int = -1
var target_eternal: StringName = &""
var craft_stage: int = 1
var is_locked: bool = false
var available_eternals: Array[StringName] = []

var ability_id: StringName = &""
var ability_step: StringName = &""
var max_take: int = 0
var ability_selected_cards: Array[int] = []

## 空上下文工厂（用于 cancel_to_idle）
static func empty() -> StateChangeContext:
	return StateChangeContext.new()

static func for_idle_preserved(p_selected_cards: Array[int], p_selected_card_id: int) -> StateChangeContext:
	var ctx := StateChangeContext.new()
	ctx.selected_cards = p_selected_cards.duplicate()
	ctx.selected_card_id = p_selected_card_id
	return ctx

static func for_play(
	p_selected_card_id: int,
	p_selected_cards: Array[int],
	p_legal_slots: Array[SlotRef]
) -> StateChangeContext:
	var ctx := StateChangeContext.new()
	ctx.selected_card_id = p_selected_card_id
	ctx.selected_cards = p_selected_cards.duplicate()
	ctx.legal_slots = p_legal_slots.duplicate()
	return ctx

static func for_craft(
	p_selected_cards: Array[int],
	p_recipe: StringName,
	p_appease: StringName,
	p_target_slot: int,
	p_target_eternal: StringName,
	p_craft_stage: int,
	p_is_locked: bool,
	p_available_eternals: Array[StringName] = []
) -> StateChangeContext:
	var ctx := StateChangeContext.new()
	ctx.selected_cards = p_selected_cards.duplicate()
	ctx.recipe = p_recipe
	ctx.appease = p_appease
	ctx.target_slot = p_target_slot
	ctx.target_eternal = p_target_eternal
	ctx.craft_stage = p_craft_stage
	ctx.is_locked = p_is_locked
	ctx.available_eternals = p_available_eternals.duplicate()
	return ctx

static func for_give(
	p_give_card_id: int,
	p_target_seat: int,
	p_extra_discard: int
) -> StateChangeContext:
	var ctx := StateChangeContext.new()
	ctx.give_card_id = p_give_card_id
	ctx.target_seat = p_target_seat
	ctx.extra_discard = p_extra_discard
	return ctx

static func for_ability(
	p_ability_id: StringName,
	p_step: StringName = &"",
	p_recipe: StringName = &"",
	p_craft_stage: int = 1,
	p_max_take: int = 0,
	p_selected: Array[int] = []
) -> StateChangeContext:
	var ctx := StateChangeContext.new()
	ctx.ability_id = p_ability_id
	ctx.ability_step = p_step
	ctx.recipe = p_recipe
	ctx.craft_stage = p_craft_stage
	ctx.max_take = p_max_take
	ctx.ability_selected_cards = p_selected.duplicate()
	return ctx
```

> **⚠️ Godot 4 类型化数组信号发射陷阱警示（Core Dev 必读）**：  
> `InputStateMachine` 新信号签名：  
> - `signal state_changed(new_state: State, context: StateChangeContext)`  
> - `signal highlight_slots_requested(legal_slots: Array[SlotRef])`  
> 在 GDScript 4.x 中，如果 `signal` 声明为 `Array[SlotRef]`，直接调用 `highlight_slots_requested.emit([])` 会因 `[]` 是无类型 `Array` 而在运行时报参数类型错误！  
> **强制规范**：在 `InputStateMachine.gd` 中提供私有辅助函数或空类型数组变量：  
> ```gdscript
> func _emit_empty_highlights() -> void:
>     var empty: Array[SlotRef] = []
>     highlight_slots_requested.emit(empty)
> ```
> 全部 7 处清空高亮的位置统一调用 `_emit_empty_highlights()`。

---

### 2.4 `SeatConfig`（对局席位配置对象）

- **脚本路径**：`scripts/core/models/SeatConfig.gd`
- **类声明**：`class_name SeatConfig extends RefCounted`
- **职责**：替代 `StageRunConfig.seat_configs` 中的弱类型字典元素，统一 `StageRunConfig` 与 `GameEngine` 之间的席位装配契约。

#### 字段定义
| 字段名 | 类型 | 默认值 | 原字典键名 | 说明 |
| :--- | :---: | :---: | :--- | :--- |
| `seat_id` | `int` | `0` | `"seat_id"` | 席位索引（`0..3`） |
| `seat_name` | `String` | `""` | `"name"` | 席位名称（如 `"Golem A (主要魔像)"` / `"Player 1"`） |
| `hand_limit` | `int` | `3` | `"hand_limit"` | 手牌上限（主魔像/多人为 3，次要魔像为 2） |
| `insight_tokens` | `int` | `0` | `"insight_tokens"` | 初始沟通圆片数（单人魔像为 2，多人模式为 0） |
| `primary_color` | `CardDefinition.CardColor` | `CardDefinition.CardColor.NONE` | `"color"` | 席位主牌组颜色 |
| `secondary_color` | `CardDefinition.CardColor` | `CardDefinition.CardColor.NONE` | `"secondary_color"` | 2 人局垫底第二副牌颜色（其余模式为 `NONE`） |

#### 方法契约与 `StageRunConfig` / `GameEngine` 改造点
```gdscript
class_name SeatConfig
extends RefCounted

var seat_id: int = 0
var seat_name: String = ""
var hand_limit: int = 3
var insight_tokens: int = 0
var primary_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE
var secondary_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE

static func create(
	p_seat_id: int,
	p_seat_name: String,
	p_hand_limit: int = 3,
	p_insight_tokens: int = 0,
	p_primary_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE,
	p_secondary_color: CardDefinition.CardColor = CardDefinition.CardColor.NONE
) -> SeatConfig:
	var cfg := SeatConfig.new()
	cfg.seat_id = p_seat_id
	cfg.seat_name = p_seat_name
	cfg.hand_limit = p_hand_limit
	cfg.insight_tokens = p_insight_tokens
	cfg.primary_color = p_primary_color
	cfg.secondary_color = p_secondary_color
	return cfg

func duplicate_config() -> SeatConfig:
	return SeatConfig.create(
		seat_id,
		seat_name,
		hand_limit,
		insight_tokens,
		primary_color,
		secondary_color
	)

func to_dict() -> Dictionary:
	var d: Dictionary = {
		"seat_id": seat_id,
		"name": seat_name,
		"hand_limit": hand_limit,
		"insight_tokens": insight_tokens,
		"color": int(primary_color)
	}
	if secondary_color != CardDefinition.CardColor.NONE:
		d["secondary_color"] = int(secondary_color)
	return d

static func from_dict(data: Dictionary) -> SeatConfig:
	var p_color: int = int(data.get("color", data.get("primary_color", CardDefinition.CardColor.NONE)))
	var s_color: int = int(data.get("secondary_color", CardDefinition.CardColor.NONE))
	return SeatConfig.create(
		int(data.get("seat_id", 0)),
		String(data.get("name", data.get("seat_name", ""))),
		int(data.get("hand_limit", 3)),
		int(data.get("insight_tokens", 0)),
		p_color as CardDefinition.CardColor,
		s_color as CardDefinition.CardColor
	)
```

- **`StageRunConfig.gd` 改造**：
  - `var seat_configs: Array[SeatConfig] = []`
  - `create_solo_golems()` 与 `create_multiplayer()` 中全部使用 `SeatConfig.create(...)` 装配数组。
  - `to_dict()` 中对 `seat_configs` 映射为 `Array[Dictionary]`（调用 `s.to_dict()`），维持外部 JSON/Dict 序列化格式 100% 不变。
  - `from_dict()` 中遍历 `data.get("seat_configs", [])`，兼容元素为 `SeatConfig` 实例或历史 `Dictionary`（调用 `SeatConfig.from_dict(item)`）。
- **`GameEngine.gd` 改造（第 54-59 行）**：
  - `for s_cfg: SeatConfig in config.seat_configs:`
  - 直接读取强类型字段：`s_cfg.seat_id`、`s_cfg.seat_name`、`s_cfg.hand_limit`、`s_cfg.insight_tokens`。

---

## 3. 向后兼容与零回归迁移策略

### 3.1 `CardZones.move_card` / `move_cards` 过渡期兼容方案（兼顾 31 处生产与 198 处既有测试）

由于 `tests/` 目录下共有 **198 处** 测试代码调用了 `CardZones.move_card(..., {"seat_id": ...})` / `{"row": ..., "slot": ...}`，若直接将签名硬改且不同步改测试，会导致大量旧测试报错；若一次性在单次提交改动 40+ 个测试文件，审核噪声极大。

因此采用 **“核心强类型 + 过渡适配器 + 生产零裸字典硬门禁”** 的两层策略：

1. **核心 API 签名与类型适配器（`scripts/core/zones/CardZones.gd`）**：
   - 保留 `move_card(state: GameState, instance_id: int, to_zone: CardInstance.Zone, target_args: Variant = null) -> bool` 与 `move_cards(..., target_args: Variant = null) -> bool` 的向后兼容参数入口；
   - 提供显式纯强类型入口（可选）：内部由 `_resolve_move_args(target_args: Variant) -> ZoneMoveArgs` 统一收敛：
     - `target_args == null` ➔ 返回 `ZoneMoveArgs.empty()`；
     - `target_args is ZoneMoveArgs` ➔ 直接使用（生产代码 100% 走此零开销强类型通道）；
     - `target_args is Dictionary` ➔ 通过 `ZoneMoveArgs.from_dict(target_args)` 无损转换为强类型对象（专用于既有测试平滑过渡）；
     - 其余非法类型 ➔ `push_error(...)` 并返回 `null` 阻断写入。
2. **全工程生产代码统一替换清单（共 31 处，本单 100% 必须替换完毕）**：
   - `scripts/core/engine/ActionResolver.gd`（第 210、344 行，其余 5 处无第 4 参传空默认）
   - `scripts/core/engine/GameEngine.gd`（第 78、397、421、458、476、499、511、521 行，共 8 处）
   - `scripts/core/engine/TurnLifecycleManager.gd`（第 261 行，1 处）
   - `scripts/core/engine/resolvers/AbilityResolver.gd`（第 29、164、200、220、255、274、323、333 行，共 8 处）
   - `scripts/core/engine/resolvers/GiveResolver.gd`（第 23 行，1 处）
   - `scripts/core/engine/resolvers/InsightResolver.gd`（第 24 行，1 处）
   - `scripts/core/engine/resolvers/PlayResolver.gd`（第 25 行，1 处）
   - `scripts/interaction/SoloGolemController.gd`（第 29 行，1 处）
   - 注：`JewelResolver.gd:32`、`ActionResolver.gd:191,306,355`、`PlayResolver.gd:70,86` 均无第 4 参（`VORTEX`/`RIVER`/`STAGE_ZONE`），默认传 `null` 即可；`AbilityResolver.gd:29` 需核对实际调用（为 `VORTEX` 或无参）。
3. **测试代码迁移原则**：
   - **既有测试**：依托 `ZoneMoveArgs.from_dict()` 适配器确保 198 处既有测试零改动 100% PASS；新增测试（`test_typed_data_contracts.gd`）全部使用 `ZoneMoveArgs.for_*` 强类型工厂；
   - （可选后续清理）：待主干稳定后，可批量将 `tests/` 中 198 处字典逐步替换为 `ZoneMoveArgs.for_*` 并最终将 `move_card` 第 4 参数收紧为 `target_args: ZoneMoveArgs = null`。

### 3.2 `InputStateMachine` 信号签名升级与全消费端精准替换清单

在 GDScript 4.x 中，若信号的接收端 lambda 或回调函数参数显式标注了 `Dictionary`（如 `func(st, ctx: Dictionary)`），当信号发射 `StateChangeContext` 实例时会在运行时触发参数类型不匹配报错。经全仓库检索，**全部受影响的消费端仅以下 4 个文件**，必须在本单内全部同步替换：

1. **`scenes/board/BoardView.gd`**
   - 第 895-928 行：`_on_highlight_slots_requested(legal_slots: Array[SlotRef]) -> void`
     - 将 `slot_info is Dictionary` 与 `slot_info.get(...)` 全部替换为 `slot_info.is_stage_zone`、`slot_info.is_vortex`、`slot_info.is_river`、`slot_info.row`、`slot_info.slot`。
   - 第 975-1035 行：`_on_state_changed(new_state: InputStateMachine.State, context: StateChangeContext) -> void`
     - `var ctx := context if context != null else StateChangeContext.empty()`
     - 全部 `.get(...)` 替换为强类型属性：`ctx.selected_card_id`、`ctx.selected_cards`、`ctx.give_card_id`、`ctx.extra_discard`、`ctx.recipe`、`ctx.target_seat`、`ctx.craft_stage`、`ctx.target_slot`、`ctx.ability_id`、`ctx.ability_step == &"SELECT_ETERNAL"`。
2. **`tests/bugfix/test_bug_74_ability_card_placement.gd`**
   - 第 88-100 行：`sm.highlight_slots_requested.connect(func(slots: Array[SlotRef]): ...)`，将 `slot_info.get("is_stage_zone", false)` / `slot_info.get("is_river", false)` 改为 `slot_info.is_stage_zone` / `slot_info.is_river`。
3. **`tests/bugfix/test_bug_96_gem_recipe_selection.gd`**
   - 第 174-182 行：`sm.state_changed.connect(func(_st_enum: InputStateMachine.State, ctx: StateChangeContext): if ctx and ctx.recipe != &"": last_ctx["recipe"] = ctx.recipe)`。
4. **`tests/qa/test_qa_bug_96_gem_recipe_selection.gd`**
   - 第 361-379 行：`sm.state_changed.connect(func(_st_enum: InputStateMachine.State, ctx: StateChangeContext): ...)`，读取 `ctx != null and ctx.recipe != &""` 与 `ctx.recipe`。

> **注**：`InputStateMachine.gd` 内部 `_update_play_mode_highlights()` 第 1004-1008 行也存在自读 `matching_slots` 的 `ms.get("is_stage_zone", false)` / `ms.get("is_vortex", false)`，需同步改为 `ms.is_stage_zone` / `ms.is_vortex`！

### 3.3 静态 Grep 门禁检查项（开发自测与 QA 验收必跑）

重构完成后，执行以下静态检查命令，预期**生产代码命中数为 0**：

```powershell
# 1. scripts/ 生产代码中严禁再向 CardZones.move_card / move_cards 传裸 Dictionary 字面量
git grep -n -E "CardZones\.move_card.*\{|CardZones\.move_cards.*\{" scripts/

# 2. InputStateMachine.gd 中严禁再通过字典字面量发射 state_changed 或 highlight_slots_requested
git grep -n -E "state_changed\.emit\(.*\{|highlight_slots_requested\.emit\(\[" scripts/

# 3. StageRunConfig 与 GameEngine 中 seat_configs 不得出现 .get( 字典访问
git grep -n -E "s_cfg\.get\(|seat_configs.*Array\s*=" scripts/

# 4. BoardView.gd 的两个信号槽内不得再出现 context.get( 或 slot_info.get(
git grep -n -E "context\.get\(|slot_info\.get\(" scenes/board/BoardView.gd
```

---

## 4. Core / UI 拆单建议与协同排期

因 `InputStateMachine`（归属 `scripts/interaction/`）与 `BoardView.gd`（归属 `scenes/board/`）通过强类型信号直接耦合，若严格按 `AGENTS.md` 分工拆单，建议采用 **“Core 主单先落 + UI 消费单紧随对接（或同分支接力）”** 策略：

| 子单建议 | 负责角色 | 负责文件范围 | 依赖关系 |
| :--- | :---: | :--- | :--- |
| **子单 #106-Core** | `core_dev_agent` | 1. 新建 `SlotRef.gd`、`ZoneMoveArgs.gd`、`SeatConfig.gd`、`StateChangeContext.gd`<br>2. 改造 `CardZones.gd`、`StageRunConfig.gd`、`GameEngine.gd` 及 `scripts/` 31 处 `move_card` 调用<br>3. 改造 `InputStateMachine.gd` 信号签名与发射点<br>4. 同步更新 `tests/bugfix/test_bug_74_*` 及新增 `tests/core/test_typed_data_contracts.gd` | 无前置阻塞；完成后需保证 `--suite=core` 100% PASS |
| **子单 #106-UI** | `ui_dev_agent` | 1. 改造 `scenes/board/BoardView.gd` 中 `_on_highlight_slots_requested` 与 `_on_state_changed` 两个信号槽<br>2. 同步更新 `tests/bugfix/test_bug_96_*` 与 `tests/qa/test_qa_bug_96_*` 中的信号回调签名<br>3. 运行 `--suite=ui`、`--suite=bugfix`、`--suite=qa` 确认全绿 | **`blocked_by` #106-Core**（建议在 #106-Core 分支基础上接力或待 Core 合并后基于同一基线修改，防止中途断层） |

> **与 #104 错峰提示**：#106-UI 仅修改 `BoardView.gd` 第 895-928 行与第 975-1035 行。建议 Coordinator 统筹 #106 先行合入 `master`，再由 #104（`BoardView` 拆分）基于新版强类型信号继续拆分 Presenter，避免两单同改 `BoardView.gd` 产生 merge 冲突。

---

## 5. 可测验收标准（Acceptance Criteria）与 Admin 验收评估

### 5.1 验收标准清单（AC-1 ~ AC-5）

- **AC-1（强类型类结构与静态规范门禁）**
  - `SlotRef`、`ZoneMoveArgs`、`StateChangeContext`、`SeatConfig` 4 个文件按规定路径落地，均声明全局 `class_name` 并继承 `RefCounted`，对 `Node`/`Control`/`scenes/` 零引用；
  - Godot 4 headless 加载全工程脚本零语法/类型解析报错；
  - 第 3.3 节全部 4 条静态 `git grep` 检查项在 `scripts/` 与 `BoardView.gd` 中命中数均为 **0**。

- **AC-2（`CardZones` 强类型迁移与容器不变量）**
  - 新增单测覆盖 `ZoneMoveArgs` 全部分类工厂（`for_hand`、`for_deck`、`for_discard`、`for_field`、`for_eternal`、`for_rare_deck`、`from_dict`）及非法类型入参安全拦截（`push_error` 并返回 `false`）；
  - 全量 `scripts/` 调用改为强类型 `ZoneMoveArgs` 后，游戏初始化、出牌、传牌、制宝、清行、能力卡结算后的 `GameState.verify_state_invariants().is_valid` 100% 为 `true`；
  - 既有 198 处测试通过 `from_dict` 兼容层零修改直接通过。

- **AC-3（`InputStateMachine` 强类型信号闭环）**
  - 覆盖 `IDLE`（`cancel_to_idle` / `cancel_action`）、`PLAY_MODE`、`CRAFT_MODE`（Stage 1 选牌/切配方/选神座 & Stage 2 供奉锁定）、`GIVE_MODE`（含骷髅税额外弃牌与选席位）、`ABILITY_TARGET_MODE`（女巫 `SELECT_RECIPE`/`SELECT_ETERNAL`、克拉肯渐进选牌、美杜莎弹窗）全部状态迁移；
  - 验证 `highlight_slots_requested` 发射空 `Array[SlotRef]` 与非空 `Array[SlotRef]` 在 Godot 4 运行时零类型转换错误，`BoardView` 槽位/关卡区/漩涡高亮表现与重构前 100% 一致。

- **AC-4（`SeatConfig` 与 `StageRunConfig` 装配及往返一致性）**
  - 验证单人魔像（3 席位 `hand_limit` 为 `3/2/2`、`insight_tokens = 2`）与多人模式（2/3/4 人）创建的 `StageRunConfig.seat_configs` 均为强类型 `Array[SeatConfig]`，且 `GameEngine.initialize_stage_a()` 正确装配 `PlayerState`；
  - 验证 `StageRunConfig.to_dict()` -> `StageRunConfig.from_dict()` 往返后所有 `SeatConfig` 字段（含 2 人局 `secondary_color`）100% 还原无损，且兼容旧版 `Array[Dictionary]` 反序列化输入。

- **AC-5（全量自动化套件零回归）**
  - 通过 `tests/run_all_tests.gd` 依次运行全部 4 个测试套件：`--suite=core`、`--suite=ui`、`--suite=bugfix`、`--suite=qa`，**100% PASS**，总用例通过数相较重构前基准只增不减。

### 5.2 是否建议 `ADMIN-无需验收` 评估

- **评估结论**：**建议标记 `ADMIN-无需验收`**（前置条件：QA 执行全部 4 套自动化测试 100% PASS，包含 `test_qa_bug_96_gem_recipe_selection.gd`、`test_qa_task_80_interaction_stress.gd` 及 `UIGeometryAuditor` 场景级测试）。
- **评估依据**：
  1. 本次重构严格限定于工程内部跨模块数据载体从 `Dictionary` 替换为强类型 `RefCounted` 类，**不修改任何桌游规则、结算时序、卡牌数值、UI 布局、视觉样式、文案或交互流程**；
  2. 对照 `docs/coordinator/Architecture_Review_Godot_Best_Practices.md` 第四章及 `AGENTS.md` 第四章第 3 条，“纯底层技术重构且无玩家感知变化”的任务在 QA 全量自动化测试 100% PASS 后适用 `ADMIN-无需验收`；
  3. 若开发或 QA 过程中发现 `BoardView` 任何交互手感或视觉高亮出现异常差异，Coordinator 应立即撤销免验资格并转入 `05 产品验收` 由 Admin 实机复核。
