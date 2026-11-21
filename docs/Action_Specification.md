# 《永恒牌》（Eternal Decks）行动规格与解析器规约 (Action Specification)

> **版本**：v1.0 (Phase 0 冻结)  
> **目标**：规范三大基础行动（Play Card, Craft Jewel, Give Card）的输入参数、前置校验、专职解析器、事件发布与事务原子性。

---

## 一、 行动体系概览与专属解析器

为了避免单一庞大的 `ActionResolver` 演变为条件分支黑洞，系统采用**专职解析器模式（Specialized Resolvers）**结合统一的**行动事务（ActionTransaction）**与**事件队列（EventQueue）**。

```mermaid
flowchart TD
    UserAction["玩家操作 / 命令提交"] --> ActionTx["ActionTransaction (原子事务容器)"]
    ActionTx --> PreValidate["RuleEngine 预先校验 (合法性 + 错误原因)"]
    
    PreValidate -->|通过| Dispatch["根据 ActionType 路由至专职解析器"]
    Dispatch --> PlayRes["PlayResolver (打牌到场域/河流/能力)"]
    Dispatch --> JewelRes["JewelResolver (宝石配方/进河/安抚诅咒)"]
    Dispatch --> GiveRes["GiveResolver (心心消耗/手牌转移)"]
    
    PlayRes --> CascadeQueue["EventQueue (收集级联被动事件)"]
    JewelRes --> CascadeQueue
    GiveRes --> CascadeQueue
    
    CascadeQueue --> ProcessEvents["级联事件逐项解析:<br/>1. 检查行填满与永恒者唤醒<br/>2. 检查河流满溢 (River Bonus)<br/>3. 检查星星目标与胜败"]
    
    ProcessEvents --> CommitTx["提交状态变更并广播全局信号"]
```

---

## 二、 三大行动规约定义

### 2.1 行动 1：打出卡牌 (Play Card Action)
- **命令结构**：
  ```gdscript
  class_name PlayCardCommand extends RefCounted
  var seat_id: int
  var card_instance_id: int
  var destination: DestinationType # FIELD 或 RIVER
  var field_row: int = -1           # 目标行 (0: Mountain, 1: Cave, 2: Camp)
  var field_slot: int = -1          # 目标槽位 (必须为当前行最左空槽)
  ```
- **前置校验（RuleEngine 流水线）**：
  1. `ERR_CARD_NOT_IN_HAND`：该卡牌实例确实属于该席位手牌。
  2. 若打入 Field：
     - `ERR_NOT_LEFTMOST`：目标槽位必须为当前行第一个空槽。
     - `ERR_SAME_NUMBER_ADJACENT`：与左侧紧邻卡牌数值相同。
     - `ERR_SAME_COLOR_ADJACENT`：与左侧紧邻卡牌颜色相同。
     - `ERR_TERRAIN_VIOLATION`：违反 Mountain 递增或 Cave 递减。
     - `ERR_CURSE_RESTRICTION`：受到复苏区激活的永恒者诅咒（`▲` 场地限制）制约（如 A-1 凤凰禁止数字 1，B-2 骷髅禁止数字 2 和 8，C-1 美杜莎禁止红色/红绿双色卡等）。
- **PlayResolver 执行链路**：
  1. 将卡牌从席位手牌移入指定槽位或河流。
  2. 若放入场域且为该行第 4 槽（Slot 3），向 EventQueue 追加 `RowCompletedEvent(row, seat_id)`（触发永恒者复苏或第 4 回奖励）。
  3. 若打入河流，向 EventQueue 追加 `RiverCardAddedEvent(card_instance_id)`（检测河流是否满 5 张触发 R 牌奖励）。

---

### 2.2 行动 2：生成宝石 (Craft Jewel Action)
- **官方前置硬性条件 (Pre-Conditions)**：
  1. `ERR_NO_REVIVED_ETERNAL`：**场上必须存在已复苏的永恒者**（若无复苏永恒者，禁止生成宝石）。
  2. `ERR_ALL_ETERNALS_HAVE_JEWELS`：**必须存在尚未拥有宝石的已复苏永恒者**（若所有复苏永恒者均已供奉，禁止生成宝石）。
  3. `ERR_RECIPE_ALREADY_USED`：所选配方整局限用一次，已使用的配方不可重复使用。
  4. `ERR_CARDS_NOT_IN_HAND`：所有作为合成材料的卡牌必须均在当前席位手牌中。
  5. `ERR_RECIPE_MISMATCH`：所选材料不满足指定配方（如同色配方未满足 3 张相同颜色）。
- **命令结构**：
  ```gdscript
  class_name CraftJewelCommand extends RefCounted
  var seat_id: int
  var recipe_id: StringName           # 8 大配方之一，如 &"RECIPE_1_5_9" 或 &"RECIPE_SAME_COLOR_3"
  var ingredient_card_ids: Array[int] # 消耗的手牌实例 ID
  var target_eternal_id: StringName   # 供奉的目标已复苏永恒者ID (解咒)
  ```
- **JewelResolver 执行链路**：
  1. 将所有材料卡牌原子化移入河流区（`CardZones.move_cards(ingredient_card_ids, Zone.RIVER)`）。
  2. 从宝石区取走对应配方的宝石，标记该配方为已使用（`used_recipes.append(recipe_id)`）。
  3. 若使用 `RECIPE_1_5_9`，触发关卡 A 星星奖励（`StarEarnedEvent(star_index=4)`）。
  4. 将宝石覆盖到 `target_eternal_id` 的诅咒图标上，立即解除该永恒者的诅咒限制（`CurseAppeasedEvent(eternal_id)`）。
  5. 向 EventQueue 追加 `RiverCardsAddedBatchEvent(ingredient_card_ids.size())`（若河流卡牌达到 5 张或更多，触发河流清空与稀有卡获取）。

---

### 2.3 行动 3：传递卡牌 (Give Card Action)
- **命令结构**：
  ```gdscript
  class_name GiveCardCommand extends RefCounted
  var from_seat_id: int
  var to_seat_id: int
  var card_instance_id: int
  ```
- **前置校验**：
  1. `ERR_NO_HEART_AVAILABLE`：可用 Heart 必须 $\ge 1$（中层行左侧心心代币数量 $> 0$）。
  2. `ERR_INVALID_TARGET_SEAT`：目标席位必须是合法且不同的其他席位（`to_seat_id != from_seat_id`）。
  3. `ERR_CARD_NOT_IN_HAND`：卡牌必须在 `from_seat_id` 的手牌中。
- **GiveResolver 执行链路**：
  1. 消耗 1 个心心（将 1 个心心标记从中层行左侧移至右侧已花费区）。
  2. 将该卡牌实例正面朝下转移至 `to_seat_id` 的手牌。
  3. 发布 `CardTransferredEvent(from_seat, to_seat, card_instance_id)`。

---

## 三、 行动事务模型 (ActionTransaction)

为保证在执行复杂连环触发时系统状态不发生半提交或损坏，所有命令由 `ActionTransaction` 包裹：

```gdscript
class_name ActionTransaction
extends RefCounted

var game_state: GameState
var backup_state: Dictionary

func begin(state: GameState) -> void:
    game_state = state
    # 建立关键核心数据快照 (包括卡牌归属、资源、场域槽位)
    backup_state = state.serialize()

func commit() -> void:
    backup_state.clear() # 提交成功，释放快照

func rollback() -> void:
    if not backup_state.is_empty():
        game_state.deserialize(backup_state)
        backup_state.clear()
```

---

## 四、 标准错误码与规则解释对照表 (Validation Error Codes)

| 错误代码 (Error Code) | 错误原因 (Reason Message) | 规则提示 (Hint / Resolution) |
| :--- | :--- | :--- |
| `ERR_CARD_NOT_IN_HAND` | 所选卡牌不在当前魔像手牌中 | 请从当前激活席位的高亮手牌中选择 |
| `ERR_NOT_LEFTMOST` | 未放置于当前行最左侧的空位 | 必须紧随左侧已有卡牌后方连续放置，不可跳格 |
| `ERR_SAME_NUMBER_ADJACENT`| 与左邻卡牌数字相同 | 相邻卡牌数值不可重复，请更换其他数值卡牌 |
| `ERR_SAME_COLOR_ADJACENT` | 与左邻卡牌颜色相同 | 相邻卡牌花色不可相同，请更换其他颜色卡牌 |
| `ERR_MOUNTAIN_NOT_ASC` | 违反山脉地形规则（必须递增） | 新放置卡牌的数值必须严格大于左侧卡牌 |
| `ERR_CAVE_NOT_DESC` | 违反洞窟地形规则（必须递减） | 新放置卡牌的数值必须严格小于左侧卡牌 |
| `ERR_CURSE_RESTRICTION` | 受到激活的永恒者诅咒（`▲` 场地限制）制约 | 当前卡牌触发了复苏永恒者的禁止条款（如禁数字、禁颜色、禁稀有卡等） |
| `ERR_NO_HEART_AVAILABLE` | 可用心心不足 | 传牌需要消耗 1 个心心（需有心心位于左侧可用区），可通过第4回中层行或骷髅能力卡恢复 |
| `ERR_NO_REVIVED_ETERNAL` | 场上没有已复苏的永恒者 | 官方铁律：无复苏永恒者时禁止生成宝石 |
| `ERR_ALL_ETERNALS_HAVE_JEWELS` | 所有已复苏永恒者均已供奉宝石 | 官方铁律：所有已复苏永恒者已有宝石时禁止生成宝石 |
| `ERR_RECIPE_ALREADY_USED` | 该宝石配方已被使用 | 官方铁律：8 大宝石配方每种整局限用一次 |
| `ERR_RECIPE_MISMATCH` | 所选卡牌不满足当前宝石配方 | 请检查合成条件（例如配方需 3 张同色、同数字或 1/5/9 组合） |
| `ERR_NO_LEGAL_ACTIONS` | 当前玩家无任何法定行动可执行 | 无法在场地、河流打牌，且无法制宝或传牌，游戏判定失败 |
