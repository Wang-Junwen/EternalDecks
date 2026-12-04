# PRD #108：InputStateMachine 状态对象化技术设计规范

> **任务编号**：Vikunja Task #108（`PRIORITY-P1-高` / `TYPE-优化`）  
> **文档状态**：技术设计定稿（暂留 `02 分析设计`，待 Coordinator 审核并安排开发拆单）  
> **设计负责人**：`designer_agent`（产品与规则设计专家）  
> **面向对象**：主控主程（`coordinator_agent`）、核心逻辑开发（`core_dev_agent`）、界面交互开发（`ui_dev_agent`）、质量保证（`qa_agent`）  
> **架构依据**：[Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md)（第三章 `P1-2` 节）  
> **关联并行重构单**：`#106`（[PRD_106_Typed_Data_Contracts.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_106_Typed_Data_Contracts.md) 中的 `StateChangeContext` 与 `SlotRef`）  
> **规则母本影响**：纯交互状态机内部面向对象架构重构，**零桌游玩法规则改动、零数值调整、零 UI 表现与交互手感变化**

---

## 1. 现状盘点与重构目标

### 1.1 源码现状审计（基于 `scripts/interaction/InputStateMachine.gd` 实测）

经只读通读 `scripts/interaction/InputStateMachine.gd`（当前实测 **1145 行**，超出架构报告基线 953 行）及全仓调用检索，现状痛点如下：

1. **巨型单体类与职责混杂**：
   - 单个脚本承载 5 种交互状态（`IDLE`、`PLAY_MODE`、`CRAFT_MODE`、`GIVE_MODE`、`ABILITY_TARGET_MODE`）、3 个全局能力阶段守卫（`AWAITING_CAMP_REWARD_TARGET`、`AWAITING_MUMMY_DRAW`、`AWAITING_GHOST_DISCUSSION`）及所有反馈文本拼接逻辑，体积达 1145 行。
2. **状态数据平铺与手工复位隐患**：
   - 5 个状态共享约 **19 个成员变量/属性**（含 `craft_stage`、`is_consecration_locked`、`selected_craft_*`、`selected_give_*`、`pending_ability_*` 等）；
   - `cancel_to_idle()`（第 71-88 行）、`cancel_action()`（第 137-151 行）与 `start_give_mode()`（第 786-794 行）均须手工逐一复位十余个状态字段，任何新增状态字段漏清都会引发跨状态脏数据污染。
3. **跨模块消费现状（兼容性红线）**：
   - 全仓共有 **20+ 个生产与测试脚本**直接调用 `InputStateMachine` 公开方法、连接 8 个信号或读写其公开属性（包括 `scenes/board/BoardView.gd`、`scenes/board/presenters/BoardHandPresenter.gd`、`scripts/presentation/PresentationSyncController.gd`，以及 `tests/ui/`、`tests/bugfix/`、`tests/qa/` 下大量集成与打压测试）。
   - 部分既有用例直接访问门面属性（如 `sm.current_state`、`sm.craft_stage`、`sm.is_consecration_locked`、`sm.selected_craft_cards`、`sm.selected_craft_recipe`、`sm.selected_recipe`、`sm.selected_craft_shrine_slot`、`sm.selected_craft_eternal_id`、`sm.selected_give_target_seat`、`sm.pending_ability_id`、`sm.pending_ability_recipe`、`sm.selected_hand_cards`、`sm.selected_hand_card_id`），甚至存在测试直接赋值 `sm.current_state = InputStateMachine.State.IDLE` 或 `sm.selected_craft_cards.clear()`。

### 1.2 重构目标与硬性指标

| 指标维度 | 重构前基线 | 重构后目标 |
| :--- | :---: | :---: |
| **主状态机行数** | `InputStateMachine.gd` 1145 行 | **`≤ 380 行`**（且所有拆分文件均 **`≤ 400 行`**） |
| **状态数据归属** | 约 19 个变量平铺在门面 | 门面仅保留 5 个核心/共享缓冲字段；其余 **14 个状态专属变量全部下沉至各状态私有 Context** |
| **复位机制** | `cancel_to_idle()` 手工复位 16+ 行 | **切换回 `IdleState` 并丢弃旧状态实例及其私有 Context**，零漏清风险 |
| **外部 API 与信号兼容性** | — | **100% 不变**（`extends RefCounted`、枚举、8 个信号、25 个公开/静态方法、所有兼容属性读写零破坏） |
| **测试零修改通过** | — | `BoardView.gd` 与现有一切 `tests/ui/`、`tests/bugfix/`、`tests/qa/` 用例**零改动直接 PASS** |

---

## 2. 总体架构：状态对象模式 + 门面代理

### 2.1 目录结构与文件拆分清单

所有新增脚本统一存放于 `scripts/interaction/states/`，全部 **`extends RefCounted`**，声明唯一全局 `class_name`，**严禁**引用 `Node`、`Control`、`scenes/*`，亦**严禁**在文件顶部通过 `const X = preload(".../X.gd")` 遮蔽全局 `class_name`（对齐架构报告 `P2-4`）。

| 脚本路径 | 全局 `class_name` | 定位与职责 | 预计行数 |
| :--- | :--- | :--- | :---: |
| `scripts/interaction/InputStateMachine.gd` | `InputStateMachine` | **门面与调度中枢**：持有 `engine`、`is_input_locked`、共享手牌选择缓冲区及 `_state_obj`；统一执行全局守卫、生命周期切换 `_transition_to()`、信号发射出口、兼容属性代理与静态辅助工具 | ~320 行 |
| `scripts/interaction/states/InputStateBase.gd` | `InputStateBase` | **状态抽象基类**：定义 `get_state_id()`、`enter(sm, ctx)`、`exit(sm)`、`handle_hand_card_clicked(sm, cid)`、`handle_slot_clicked(sm, row, slot, is_river)`、`confirm(sm)`、`cancel(sm)` 等生命周期与输入虚方法 | ~75 行 |
| `scripts/interaction/states/IdleState.gd` | `IdleState` | **空闲态**：支持“彻底清空进入（`cancel_to_idle`）”与“撤销保留手牌选中进入（`cancel_action`）”；按 `GameState.Phase` 输出全局阶段提示；点击手牌切入 `PlayState` | ~70 行 |
| `scripts/interaction/states/PlayState.gd` | `PlayState` | **出牌模式**：管理 1~3 张手牌选中（防冲刷），调用 `engine.get_legal_actions()` 计算场域/河流/关卡区/漩涡合法槽位高亮，生成详细规则解释文案，执行 `PlayCardCommand`（或识别女巫/克拉肯/美杜莎切入 `AbilityTargetState`） | ~220 行 |
| `scripts/interaction/states/CraftContext.gd` | `CraftContext` | **制宝私有上下文**：封装 `craft_stage`、`is_consecration_locked`、`selected_craft_cards`、`selected_craft_recipe`、`selected_appease_curse`、`selected_craft_shrine_slot`、`selected_craft_eternal_id` | ~55 行 |
| `scripts/interaction/states/CraftState.gd` | `CraftState` | **制宝模式（Task #80 两阶段）**：Stage 1 智能吸附与配方自动匹配、反选/FIFO 替换、神座选择、切换配方自动截断；Stage 2 强制神殿供奉锁定（拒斥撤销/改配方/点手牌）；提交 `CraftJewelCommand` | ~220 行 |
| `scripts/interaction/states/GiveContext.gd` | `GiveContext` | **传牌私有上下文**：封装 `selected_give_target_seat`、`selected_give_extra_card` | ~35 行 |
| `scripts/interaction/states/GiveState.gd` | `GiveState` | **传牌模式**：智能降级保留最后 1 张选中手牌，支持骷髅税额外弃牌、禁止传给自身席位守卫、高亮可接收队友席位、提交 `GiveCardCommand` | ~140 行 |
| `scripts/interaction/states/AbilityContext.gd` | `AbilityContext` | **能力目标私有上下文**：封装 `pending_ability_id`、`pending_ability_card_id`、`pending_ability_recipe`、`pending_ability_targets`、`pending_ability_shrine_slot` | ~45 行 |
| `scripts/interaction/states/AbilityTargetState.gd` | `AbilityTargetState` | **能力卡多步目标模式（Task #76）**：承载 `ABILITY_WITCH`（选配方 1~7 ➔ 选神座）、`ABILITY_KRAKEN`（河流逐张选牌至多 2 张）、`ABILITY_MEDUSA`（漩涡弹窗选稀有 R 牌）三套子状态流 | ~190 行 |

### 2.2 状态机生命周期与切换流转机制

```
                 ┌─────────────────────────────────────────┐
                 │  InputStateMachine (Facade / 门面中枢)   │
                 │  - _state_obj: InputStateBase           │
                 │  - selected_hand_cards / card_id (缓冲)  │
                 │  - is_input_locked (#94 全局锁)          │
                 └───────────────────┬─────────────────────┘
                                     │ _transition_to(next_state, ctx)
                                     │   1. _state_obj.exit(self)
                                     │   2. _state_obj = next_state (旧状态与旧 Context 立即丢弃)
                                     │   3. _state_obj.enter(self, ctx)
         ┌───────────────────────────┼───────────────────────────┐
         ▼                           ▼                           ▼
   [IdleState]                 [PlayState]                 [CraftState]
  (无私有 Context)             (无私有 Context)         (持有 CraftContext)
         ▲                           │                           │
         │                           ├─► 能力牌需选目标 ─────────┼──► [AbilityTargetState]
         │                           │                           │     (持有 AbilityContext)
         └────── cancel_to_idle() / cancel_action() / 执行成功 ◄──┴──► [GiveState]
                                                                       (持有 GiveContext)
```

- **彻底消灭手工复位**：
  - 任何状态向 `IdleState`（或向 `CraftState`、`GiveState`、`AbilityTargetState`）切换时，统一通过 `transition_to(next_state: InputStateBase, ctx: Variant = null)` 完成：
    1. 若 `_state_obj != null`，先调用 `_state_obj.exit(self)`；
    2. 将 `_state_obj` 替换为全新实例 `next_state`（旧状态对象及其 `CraftContext` / `GiveContext` / `AbilityContext` 在无外部强引用时随 `RefCounted` 自动回收）；
    3. 调用 `_state_obj.enter(self, ctx)` 完成高亮、状态变更信号与规则反馈发射。
- **关于“跨模式手牌选中缓冲区（Task #80 防冲刷）”的明确边界**：
  - `selected_hand_cards: Array[int]` 与 `selected_hand_card_id: int` 是 Task #80 专门设计的**跨模式共享选择栏**（用户在 `IDLE` / `PLAY_MODE` 选好手牌后点“制宝”或“传牌”直接吸附，点 `cancel_action()` 撤销回 `IDLE` 时仍保持手牌浮起）。
  - 因此，门面保留 `selected_hand_cards` 与 `selected_hand_card_id` 两个缓冲区字段；提供 `clear_hand_selection()` 供 `cancel_to_idle()` 清空，而 `cancel_action()` 则保留它并传入 `IdleState` 的进入上下文。
  - **其余所有 14 个状态专属变量**（制宝阶段/锁定/配方/神座、传牌席位/税牌、能力卡 ID/目标列表等）**全部移出门面，严格私有化在各状态对象的 Context 内**。

---

## 3. 详细类设计与代码契约

### 3.1 `InputStateBase`（状态抽象基类）

- **路径**：`scripts/interaction/states/InputStateBase.gd`
- **声明**：`class_name InputStateBase extends RefCounted`

```gdscript
class_name InputStateBase
extends RefCounted

## 返回状态对应的对外 State 枚举值
func get_state_id() -> InputStateMachine.State:
	return InputStateMachine.State.IDLE

## 进入状态：初始化内部上下文、发射高亮/状态变更/反馈信号
func enter(_sm: InputStateMachine, _ctx: Variant = null) -> void:
	pass

## 退出状态：执行离开本状态的轻量清理（不触发冗余 UI 信号）
func exit(_sm: InputStateMachine) -> void:
	pass

## 处理手牌点击
func handle_hand_card_clicked(_sm: InputStateMachine, _instance_id: int) -> void:
	pass

## 处理场域 / 河流 / 关卡槽位点击
func handle_slot_clicked(_sm: InputStateMachine, _row: int, _slot: int, _is_river: bool) -> void:
	pass

## 统一确认当前行动（对应 InputStateMachine.confirm_action）
func confirm(_sm: InputStateMachine) -> void:
	pass

## 统一撤销当前行动（对应 InputStateMachine.cancel_action）
## 返回 true 允许门面回退到 IdleState（保留手牌选中）；返回 false 表示状态锁定拒绝撤销
func cancel(_sm: InputStateMachine) -> bool:
	return true
```

---

### 3.2 5 个具体状态对象与 3 个私有 Context 详细契约

#### 3.2.1 `IdleState`（`scripts/interaction/states/IdleState.gd`）

- **职责**：承载空闲态及撤销保留态的入口渲染、提示更新与向 `PlayState` 的切换。
- **进入上下文 `ctx`（`Dictionary` 或轻量内部结构）**：
  - `{"preserve_selection": bool}`（默认 `false`）：
    - `false`（由 `cancel_to_idle()` 进入）：门面已清空 `selected_hand_cards` 与 `selected_hand_card_id`，发出 `highlight_slots_requested([])`、`state_changed(IDLE, {})`、`hand_selection_updated([])`，随后根据 `st.phase` 输出对应反馈（`AWAITING_REVIVAL_CHOICE`、`AWAITING_CAMP_REWARD_TARGET`、`AWAITING_MUMMY_DRAW`、`AWAITING_GHOST_DISCUSSION` 或当前行动玩家提示）。
    - `true`（由 `cancel_action()` 进入）：保留门面上的 `selected_hand_cards` 与 `selected_hand_card_id`，发出 `highlight_slots_requested([])`、`state_changed(IDLE, {"selected_cards": ..., "selected_card_id": ...})`、`hand_selection_updated(selected_hand_cards)`，并输出 `"已撤销行动。手牌保持选中，请选择出牌位置或重新选择操作。"`。
- **方法行为**：
  - `handle_hand_card_clicked(sm, instance_id)`：将手牌加入 `sm.selected_hand_cards`（更新 `sm.selected_hand_card_id = instance_id`），并调用 `sm.transition_to(PlayState.new())`。
  - `cancel(sm)`：已在 `IDLE` 且有保留手牌时（或由 `BoardView` ESC 触发），若存在选中手牌可经门面 `cancel_action()` 逻辑清空或维持保留行为——与原代码第 114-167 行 100% 一致（即原代码中 `cancel_action()` 在 `IDLE` 调用时仍保持当前 `selected_hand_cards` 并刷新 `IDLE` 反馈）。

#### 3.2.2 `PlayState`（`scripts/interaction/states/PlayState.gd`）

- **职责**：处理 `PLAY_MODE` 下的多手牌选中切换（最多 3 张防冲刷）、合法槽位计算与高亮、详细规则解释、以及将牌打出至场域/河流/关卡区/漩涡。
- **生命周期**：
  - `enter(sm, _ctx)`：发射 `hand_selection_updated(sm.selected_hand_cards)`，调用私有方法 `_update_play_mode_highlights(sm)`（内部发射 `highlight_slots_requested`、`state_changed(PLAY_MODE, ...)` 与 `feedback_updated`）。
  - `handle_hand_card_clicked(sm, instance_id)`：
    - 若 `sm.selected_hand_cards.has(instance_id)` ➔ `erase`，重算 `selected_hand_card_id`；
    - 否则若 `size >= 3` ➔ `pop_front()`，再 `append(instance_id)` 并更新 `selected_hand_card_id`；
    - 若操作后 `sm.selected_hand_cards.is_empty()` ➔ 调用 `sm.cancel_to_idle()` 并立即返回；
    - 否则发射 `hand_selection_updated` 并刷新 `_update_play_mode_highlights(sm)`（不重复重建 `PlayState` 实例）。
  - `handle_slot_clicked(sm, row, slot, is_river)`：
    - 校验 `sm.selected_hand_card_id != -1` 与 `sm.engine != null`；
    - 映射 `dest`：`row == -2` ➔ `STAGE_ZONE`；`is_river` ➔ `RIVER`；其余 ➔ `FIELD`；
    - 执行 `PlayCardCommand`，发射 `action_executed`；成功则 `sm.cancel_to_idle()`，失败则发错误提示（保持在 `PlayState` 供玩家重选槽位）。
- **与 `play_card_to_stage_zone` / `play_card_to_vortex` 的协同**：
  - `BoardView` 或测试可能在 `PLAY_MODE` 或 `IDLE`（直接传 `card_id` 参数）调用这两个方法，因此由 `InputStateMachine` 门面执行统一守卫后委托给内部执行函数 `_execute_play_to_stage_zone(card_id)` / `_execute_play_to_vortex(card_id)`：
    - 当 `play_card_to_vortex` 命中 `&"ABILITY_WITCH"`、`&"ABILITY_KRAKEN"`、`&"ABILITY_MEDUSA"` 且满足前置条件时，通过 `sm.transition_to(AbilityTargetState.new(), enter_ctx)` 切入 `ABILITY_TARGET_MODE`！

#### 3.2.3 `CraftContext` 与 `CraftState`

- **`CraftContext.gd`（`scripts/interaction/states/CraftContext.gd`）** 字段定义：

| 字段名 | 类型 | 默认值 | 原 `InputStateMachine` 变量名 |
| :--- | :---: | :---: | :--- |
| `craft_stage` | `int` | `1` | `craft_stage` |
| `is_consecration_locked` | `bool` | `false` | `is_consecration_locked` |
| `selected_craft_cards` | `Array[int]` | `[]` | `selected_craft_cards` |
| `selected_craft_recipe` | `StringName` | `RuleEngine.RECIPE_BASIC_2` | `selected_craft_recipe` |
| `selected_appease_curse` | `StringName` | `&""` | `selected_appease_curse` |
| `selected_craft_shrine_slot` | `int` | `-1` | `selected_craft_shrine_slot` |
| `selected_craft_eternal_id` | `StringName` | `&""` | `selected_craft_eternal_id` |

- **`CraftState.gd`（`scripts/interaction/states/CraftState.gd`）** 契约：
  - 持有 `var ctx: CraftContext = CraftContext.new()`。
  - `get_state_id()` ➔ `InputStateMachine.State.CRAFT_MODE`。
  - `enter(sm, enter_ctx)`（`enter_ctx` 为 `{"recipe": StringName, "candidates": Array[int]}`）：
    - 初始化 `ctx.craft_stage = 1`、`ctx.is_consecration_locked = false`；
    - 若传入 `recipe == &""`，调用 `_detect_matching_recipe(st, candidates)` 智能匹配可用配方（无匹配回退 `available_recipes[0]` 或 `RuleEngine.RECIPE_BASIC_2`）；若显式指定非空 `recipe` 则严格保留；
    - 按 `get_recipe_required_card_count(ctx.selected_craft_recipe)` 吸附 `candidates` 填入 `ctx.selected_craft_cards`，并同步更新 `sm.selected_hand_cards = ctx.selected_craft_cards.duplicate()` 与 `sm.selected_hand_card_id`；
    - 若 `st.revival_shrine.size() == 1`，自动预选 `slot=0` 与 `eternal_id=st.revival_shrine[0]`；
    - 发射 `highlight_slots_requested([])`、`hand_selection_updated`、`state_changed(CRAFT_MODE, ...)` 与 `_update_craft_mode_feedback(sm)`。
  - `handle_hand_card_clicked(sm, instance_id)`：
    - **Stage 2 锁定守卫**：`if ctx.is_consecration_locked or ctx.craft_stage == 2:` 发射 `"【供奉锁定】请在神殿中点击选择一位未净化的永恒者进行供奉！"` 警告并 `return`；
    - Stage 1：反选或追加（超过 `max_needed` 时 `pop_front` FIFO 替换），同步 `sm.selected_hand_cards` / `sm.selected_hand_card_id`，发射 `hand_selection_updated`、`state_changed` 与反馈。
  - `set_parameters(sm, recipe: StringName, appease_curse: StringName)`：
    - **Stage 2 锁定守卫**：`if ctx.is_consecration_locked: return`；
    - 更新 `ctx.selected_craft_recipe` / `ctx.selected_appease_curse`，超容量时从尾部 `pop_back()` 并同步从 `sm.selected_hand_cards` 移除，发射 `state_changed` 与反馈。
  - `select_target_eternal(sm, slot_index: int, eternal_id: StringName)`：
    - 更新 `ctx.selected_craft_shrine_slot`、`ctx.selected_craft_eternal_id`、`ctx.selected_appease_curse`，发射 `state_changed` 与反馈；
    - 若 `ctx.is_consecration_locked or ctx.craft_stage == 2`，立即调用 `confirm(sm)` 完成供奉闭环！
  - `confirm(sm)`（对应 `confirm_craft_jewel`）：
    - 校验素材数量 ≥ `needed`、校验 `st.has_unpurified_eternal()`；
    - 若未指定目标神明且 `revival_shrine.size() == 1`，自动补全神座 `0`；
    - 若仍未指定目标神明 ➔ 推进进入 **Stage 2**：设置 `ctx.craft_stage = 2`、`ctx.is_consecration_locked = true`，收集未净化永恒者列表 `available_eternals`，发射 `craft_stage2_consecration_requested`、`state_changed(..., craft_stage=2, is_locked=true, available_eternals)` 与提示文案；
    - 若已指定目标神明 ➔ 构造并执行 `CraftJewelCommand`，发射 `action_executed`，成功则 `sm.cancel_to_idle()`（连同 `CraftState` 及 `CraftContext` 一起丢弃），失败则发错误提示。
  - `cancel(sm) -> bool`：
    - 若 `ctx.is_consecration_locked or ctx.craft_stage == 2`：发射 `"【供奉锁定】宝石已诞生，必须选择神明供奉，不可撤销！"` 警告并 **返回 `false`**（阻止回退）；
    - 否则返回 `true`（允许门面保留 `ctx.selected_craft_cards` 回退至 `IdleState`）。

#### 3.2.4 `GiveContext` 与 `GiveState`

- **`GiveContext.gd`（`scripts/interaction/states/GiveContext.gd`）** 字段定义：

| 字段名 | 类型 | 默认值 | 原 `InputStateMachine` 变量名 |
| :--- | :---: | :---: | :--- |
| `selected_give_target_seat` | `int` | `-1` | `selected_give_target_seat` |
| `selected_give_extra_card` | `int` | `-1` | `selected_give_extra_card` |

- **`GiveState.gd`（`scripts/interaction/states/GiveState.gd`）** 契约：
  - 持有 `var ctx: GiveContext = GiveContext.new()`。
  - `get_state_id()` ➔ `InputStateMachine.State.GIVE_MODE`。
  - `enter(sm, enter_ctx)`（`enter_ctx` 为 `{"candidates": Array[int]}`）：
    - 若候选牌 > 1 张，优雅降级保留最后 1 张 `candidates[-1]` 并同步 `sm.selected_hand_card_id` / `sm.selected_hand_cards`，发射降级提示 `"已为您选定待传递手牌，请指定接收队友席位。"`；
    - 发射 `highlight_slots_requested([])`、`hand_selection_updated`、`state_changed(GIVE_MODE, ...)`、`_update_give_mode_feedback(sm)` 与 `_emit_give_target_highlights(sm)`（`give_target_highlight_requested`）。
  - `handle_hand_card_clicked(sm, instance_id)`：
    - 若 `sm.selected_hand_card_id == -1 or sm.selected_hand_card_id == instance_id` 或无骷髅税诅咒：选定/切换 `sm.selected_hand_card_id = instance_id`，`sm.selected_hand_cards = [instance_id]`；
    - 若存在 `CurseFilter.CURSE_SKELETON_GIVE_TAX` 且已选定主传牌：记录 `ctx.selected_give_extra_card = instance_id`；
    - 发射 `hand_selection_updated`、`state_changed`、反馈与目标高亮。
  - `set_target_seat(sm, seat_id: int)`：
    - 若 `seat_id == st.current_seat_id`，发射 `"不能向自身传递卡牌，请选择其他魔像席位。"` 警告并 `return`；
    - 记录 `ctx.selected_give_target_seat = seat_id`，发射 `state_changed` 与反馈。
  - `confirm(sm)`（对应 `confirm_give_card`）：
    - 构造并执行 `GiveCardCommand(st.current_seat_id, ctx.selected_give_target_seat, sm.selected_hand_card_id)`，发射 `action_executed`；
    - 成功则 `sm.cancel_to_idle()`，失败则发错误提示。

#### 3.2.5 `AbilityContext` 与 `AbilityTargetState`

- **`AbilityContext.gd`（`scripts/interaction/states/AbilityContext.gd`）** 字段定义：

| 字段名 | 类型 | 默认值 | 原 `InputStateMachine` 变量名 |
| :--- | :---: | :---: | :--- |
| `pending_ability_id` | `StringName` | `&""` | `pending_ability_id` |
| `pending_ability_card_id` | `int` | `-1` | `pending_ability_card_id` |
| `pending_ability_recipe` | `StringName` | `&""` | `pending_ability_recipe` |
| `pending_ability_targets` | `Array[int]` | `[]` | `pending_ability_targets` |
| `pending_ability_shrine_slot` | `int` | `-1` | `pending_ability_shrine_slot` |

- **`AbilityTargetState.gd`（`scripts/interaction/states/AbilityTargetState.gd`）** 契约：
  - 持有 `var ctx: AbilityContext = AbilityContext.new()`。
  - `get_state_id()` ➔ `InputStateMachine.State.ABILITY_TARGET_MODE`。
  - `enter(sm, enter_ctx)`（`enter_ctx` 为 `{"ability_id": StringName, "card_id": int}`）：
    - 填充 `ctx.pending_ability_id` 与 `ctx.pending_ability_card_id`；
    - 按 `ability_id` 分发初始化：
      - `&"ABILITY_WITCH"`：清空槽位高亮，发射 `state_changed(ABILITY_TARGET_MODE, {"ability_id": &"ABILITY_WITCH", "step": "SELECT_RECIPE"})` 与引导反馈；
      - `&"ABILITY_KRAKEN"`：调用 `_emit_kraken_river_highlights(sm, st)`，发射 `state_changed(ABILITY_TARGET_MODE, {"ability_id": &"ABILITY_KRAKEN", "max_take": max_take, "selected": []})` 与引导反馈；
      - `&"ABILITY_MEDUSA"`：清空槽位高亮，发射 `state_changed(ABILITY_TARGET_MODE, {"ability_id": &"ABILITY_MEDUSA"})` 与 `ability_vortex_inspect_requested(&"ABILITY_MEDUSA", card_id)` 与引导反馈。
  - `handle_slot_clicked(sm, _row, slot, is_river)`：
    - 仅当 `ctx.pending_ability_id == &"ABILITY_KRAKEN" and is_river` 时处理河流捞取选牌：去重入队，满 `mini(2, st.river_cards.size())` 张后提交 `PlayCardCommand(..., VORTEX)` 并 `cancel_to_idle()`（无论结果成功或失败均复位，与原逻辑 453-457 行一致）。
  - `select_witch_recipe(sm, recipe_id)`：校验 `pending_ability_id == &"ABILITY_WITCH"`、拦截 `RECIPE_8` 与已用配方，写入 `ctx.pending_ability_recipe = recipe_id`，发射 `state_changed(..., step="SELECT_ETERNAL", craft_stage=2)` 与提示。
  - `select_witch_target_eternal(sm, slot_index, eternal_id)`：校验已选配方后提交 `PlayCardCommand(..., VORTEX)`，成功则 `cancel_to_idle()`，失败发提示并停留在当前态供重新点选（与原逻辑 503-506 行一致）。
  - `select_medusa_vortex_card(sm, vortex_card_id)`：校验 `pending_ability_id == &"ABILITY_MEDUSA"` 后提交 `PlayCardCommand(..., VORTEX)`，**无论成功或失败均 `cancel_to_idle()`**（与原逻辑 520-524 行一致）。

---

### 3.3 `InputStateMachine` 门面兼容层与全部守卫契约

#### 3.3.1 对外枚举、信号与方法（100% 签名不变）

1. **类声明**：`class_name InputStateMachine extends RefCounted`
2. **枚举**：`enum State { IDLE, PLAY_MODE, CRAFT_MODE, GIVE_MODE, ABILITY_TARGET_MODE }`
3. **信号（共 8 个，签名 100% 不变）**：
   - `signal state_changed(new_state: State, context: Dictionary)`
   - `signal highlight_slots_requested(legal_slots: Array)`
   - `signal feedback_updated(text: String, is_warning: bool)`
   - `signal action_executed(cmd: GameCommand, result: ValidationResult)`
   - `signal craft_stage2_consecration_requested(recipe_id: StringName, available_eternals: Array[StringName])`
   - `signal give_target_highlight_requested(eligible_seat_ids: Array[int])`
   - `signal hand_selection_updated(selected_cards: Array[int])`
   - `signal ability_vortex_inspect_requested(ability_id: StringName, card_id: int)`
4. **公开与静态方法（共 25 个，名称/参数/默认值/返回值 100% 不变）**：
   - `_init(p_engine: GameEngine = null) -> void`
   - `set_engine(p_engine: GameEngine) -> void`
   - `set_input_locked(locked: bool) -> void`
   - `cancel_to_idle() -> void`
   - `cancel_action() -> void`
   - `on_hand_card_clicked(instance_id: int) -> void`
   - `on_slot_clicked(row: int, slot: int, is_river: bool) -> void`
   - `play_card_to_stage_zone(card_id: int = -1) -> void`
   - `play_card_to_vortex(card_id: int = -1) -> void`
   - `select_witch_recipe(recipe_id: StringName) -> void`
   - `select_witch_target_eternal(slot_index: int, eternal_id: StringName) -> void`
   - `select_medusa_vortex_card(vortex_card_id: int) -> void`
   - `submit_mummy_draw_seat(target_seat_id: int) -> void`
   - `confirm_end_ghost_discussion() -> void`
   - `start_craft_mode(recipe: StringName = &"") -> void`
   - `select_craft_target_eternal(slot_index: int, eternal_id: StringName) -> void`
   - `set_craft_parameters(recipe: StringName, appease_curse: StringName = &"") -> void`
   - `confirm_action() -> void`
   - `confirm_craft_jewel() -> void`
   - `start_give_mode() -> void`
   - `set_give_target_seat(seat_id: int) -> void`
   - `confirm_give_card() -> void`
   - `request_appease_curse(curse_or_et_id: StringName) -> void`
   - `static func get_ability_short_name(ability_id: StringName) -> String`
   - `static func get_recipe_required_card_count(recipe_id: StringName) -> int`

#### 3.3.2 门面兼容属性代理表（消除脏数据 + 100% 兼容外部直读/直写）

门面不再持有 14 个状态专属成员变量，改为通过 GDScript Property `get` / `set` 直接代理到当前激活状态对象的私有 Context（非对应状态时返回安全默认值）：

| 属性名 | 类型 | `get` 行为（当前态 / 非当前态返回值） | `set(val)` 兼容行为 |
| :--- | :---: | :--- | :--- |
| `current_state` | `State` | `_state_obj.get_state_id()` / `State.IDLE` | 若 `val != current_state`，按枚举构造新状态并调用 `transition_to(...)`（设为 `IDLE` 时保留手牌选中） |
| `craft_stage` | `int` | `CraftState` ➔ `ctx.craft_stage` / 其余 ➔ `1` | 若为 `CraftState` 则写入 `ctx.craft_stage` |
| `is_consecration_locked` | `bool` | `CraftState` ➔ `ctx.is_consecration_locked` / 其余 ➔ `false` | 若为 `CraftState` 则写入 `ctx.is_consecration_locked` |
| `selected_craft_cards` | `Array[int]` | `CraftState` ➔ `ctx.selected_craft_cards` / 其余 ➔ `[]` | 若为 `CraftState` 则替换 `ctx.selected_craft_cards` |
| `selected_craft_recipe` | `StringName` | `CraftState` ➔ `ctx.selected_craft_recipe` / 其余 ➔ `RuleEngine.RECIPE_BASIC_2` | 若为 `CraftState` 则写入 `ctx.selected_craft_recipe` |
| `selected_recipe` | `StringName` | 代理 `selected_craft_recipe` | 代理 `selected_craft_recipe` |
| `selected_appease_curse` | `StringName` | `CraftState` ➔ `ctx.selected_appease_curse` / 其余 ➔ `&""` | 若为 `CraftState` 则写入 `ctx.selected_appease_curse` |
| `selected_craft_shrine_slot` | `int` | `CraftState` ➔ `ctx.selected_craft_shrine_slot` / 其余 ➔ `-1` | 若为 `CraftState` 则写入 `ctx.selected_craft_shrine_slot` |
| `selected_craft_eternal_id` | `StringName` | `CraftState` ➔ `ctx.selected_craft_eternal_id` / 其余 ➔ `&""` | 若为 `CraftState` 则写入 `ctx.selected_craft_eternal_id` |
| `selected_give_target_seat` | `int` | `GiveState` ➔ `ctx.selected_give_target_seat` / 其余 ➔ `-1` | 若为 `GiveState` 则写入 `ctx.selected_give_target_seat` |
| `selected_give_extra_card` | `int` | `GiveState` ➔ `ctx.selected_give_extra_card` / 其余 ➔ `-1` | 若为 `GiveState` 则写入 `ctx.selected_give_extra_card` |
| `pending_ability_id` | `StringName` | `AbilityTargetState` ➔ `ctx.pending_ability_id` / 其余 ➔ `&""` | 若为 `AbilityTargetState` 则写入 `ctx.pending_ability_id` |
| `pending_ability_card_id` | `int` | `AbilityTargetState` ➔ `ctx.pending_ability_card_id` / 其余 ➔ `-1` | 若为 `AbilityTargetState` 则写入 `ctx.pending_ability_card_id` |
| `pending_ability_recipe` | `StringName` | `AbilityTargetState` ➔ `ctx.pending_ability_recipe` / 其余 ➔ `&""` | 若为 `AbilityTargetState` 则写入 `ctx.pending_ability_recipe` |
| `pending_ability_targets` | `Array[int]` | `AbilityTargetState` ➔ `ctx.pending_ability_targets` / 其余 ➔ `[]` | 若为 `AbilityTargetState` 则替换 `ctx.pending_ability_targets` |
| `pending_ability_shrine_slot` | `int` | `AbilityTargetState` ➔ `ctx.pending_ability_shrine_slot` / 其余 ➔ `-1` | 若为 `AbilityTargetState` 则写入 `ctx.pending_ability_shrine_slot` |

#### 3.3.3 门面全局守卫矩阵（100% 保留 #80 / #94 / #95 全部防御）

所有守卫在进入具体状态对象前由门面优先校验（`cancel_to_idle()`、`set_engine()`、`set_input_locked()` 为系统强制复位/配置入口，不受 `is_input_locked` 拦截，与原实现保持一致）：

| 守卫条件 | 适用入口 | 拦截行为（保持原文案与零偏差） |
| :--- | :--- | :--- |
| **`is_input_locked == true`（#94 动画锁）** | 除 `cancel_to_idle` / `set_engine` / `set_input_locked` 外全部 19 个交互入口 | 静默 `return` |
| **`engine == null` 或 `engine.get_state() == null`** | 全部交互入口 | 安全 `return`（不报错） |
| **`st.is_game_over == true`** | `on_hand_card_clicked`、`start_craft_mode`、`start_give_mode`、`request_appease_curse` | `on_hand_card_clicked` 与 `request_appease_curse` 发射 `"对局已结束，无法进行操作。"` 警告并 `return`；模式切换静默 `return` |
| **`st.phase == AWAITING_MUMMY_DRAW`（#95 木乃伊）** | `cancel_action`、`on_hand_card_clicked`、`start_craft_mode`、`start_give_mode`、`request_appease_curse` | 拦截并按原规则发射对应警告文案；仅允许 `submit_mummy_draw_seat()` 推进，阶段回归 `NORMAL` 时自动 `cancel_to_idle()` |
| **`st.phase == AWAITING_GHOST_DISCUSSION`（#95 幽灵）** | `cancel_action`、`on_hand_card_clicked`、`start_craft_mode`、`start_give_mode`、`request_appease_curse` | 拦截并按原规则发射对应警告文案；仅允许 `confirm_end_ghost_discussion()` 结束讨论并 `cancel_to_idle()` |
| **`st.phase == AWAITING_CAMP_REWARD_TARGET`（#81 营地）** | `on_slot_clicked(row, slot, is_river)` | 在门面内**最高优先级**截获 `row in [0, FieldState.ROWS_COUNT)` 点击并执行 `PlayCampRewardCommand` |
| **`is_consecration_locked == true`（#80 Stage 2 供奉锁）** | `cancel_action`（经 `CraftState.cancel()`）、`start_craft_mode`、`start_give_mode`、`CraftState.handle_hand_card_clicked`、`CraftState.set_parameters` | 禁止退出锁定、禁止切入其他模式或修改素材/配方，必须点击神殿完成供奉 |

> **关键细节说明（`cancel_action()` 对 `CraftState` 的手牌保留）**：  
> 当在 `CRAFT_MODE` Stage 1 调用 `cancel_action()` 时，门面先检查 `is_input_locked`、木乃伊/幽灵锁定，再调用 `_state_obj.cancel(self)`；若返回 `false`（如 `CraftState` Stage 2 锁定），门面直接中止。若返回 `true`，门面收集待保留手牌优先级与原实现完全一致：`selected_craft_cards` 非空优先，其次 `selected_hand_cards`，最后 `[selected_hand_card_id]`，随后切换至 `IdleState.new()`（传入 `{"preserve_selection": true}`）。

---

## 4. 与 #106（`StateChangeContext` / `SlotRef`）的双向衔接策略

为避免 `#108` 与并行重构单 `#106`（[PRD_106_Typed_Data_Contracts.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_106_Typed_Data_Contracts.md)）在合并顺序上相互阻塞或造成 `BoardView.gd` / 测试冲突，本单采用 **“内部强类型结构化 + 门面出口隔离”** 策略：

1. **当前基线（#108 保持 100% 对外信号不变）**：
   - `InputStateMachine.gd` 保留 `signal state_changed(new_state: State, context: Dictionary)` 与 `signal highlight_slots_requested(legal_slots: Array)` 原签名不变；
   - 状态对象内部**不直接写 `sm.state_changed.emit({...})` 或 `sm.highlight_slots_requested.emit([...])`**，而是统一通过门面提供的语义化发射出口：
     - `sm.emit_state_changed(payload: Dictionary) -> void`（或按模式构造的标准负载 helper）
     - `sm.emit_highlight_slots(slots: Array) -> void`
2. **字段命名与 `#106` 完全对齐**：
   - 各状态私有 Context（`CraftContext`、`GiveContext`、`AbilityContext`）与发射 `payload` 的所有键名均与 `PRD_106` 第 2.3 节 `StateChangeContext` 字段保持 1:1 语义对应（如 `selected_card_id`、`selected_cards`、`legal_slots`、`give_card_id`、`target_seat`、`extra_discard`、`recipe`、`appease`、`target_slot`、`target_eternal`、`craft_stage`、`is_locked`、`available_eternals`、`ability_id`、`step`、`max_take`、`selected`）。
3. **两单合流时的零摩擦升级路径**：
   - **若 `#108` 先合入 `master`**：`#106` 只需在 `InputStateMachine.gd` 门面的 2 个出口方法（`emit_state_changed` / `emit_highlight_slots`）中切换为 `StateChangeContext` 与 `Array[SlotRef]` 即可，5 个状态类与 3 个 Context 类内部逻辑**零结构改动**。
   - **若 `#106` 先合入 `master`**：开发 `#108` 时直接将 `InputStateMachine` 门面出口保留为 `StateChangeContext` 与 `Array[SlotRef]`（对接 `#106` 后的最新主干基线），5 个状态对象依然按本 PRD 拆分落地。

---

## 5. 可测验收标准（Acceptance Criteria）与 Admin 验收评估

### 5.1 验收标准清单（AC-1 ~ AC-4）

- **AC-1（目录结构、文件体量与纯逻辑分层）**
  - `scripts/interaction/InputStateMachine.gd` 及 `scripts/interaction/states/` 下全部 9 个新脚本（`InputStateBase`、`IdleState`、`PlayState`、`CraftState`、`CraftContext`、`GiveState`、`GiveContext`、`AbilityTargetState`、`AbilityContext`）全部落地，均声明全局 `class_name` 并 `extends RefCounted`；
  - 上述全部脚本单文件行数均 **`≤ 400 行`**（其中 `InputStateMachine.gd` **`≤ 380 行`**）；
  - 全目录对 `Node`、`Control`、`scenes/` 零引用，且不使用 `const X = preload(...)` 遮蔽全局 `class_name`；Godot 4 headless 加载全工程零编译/解析警告与报错。

- **AC-2（状态对象隔离、零残留复位与守卫闭环单测）**
  - 在 `tests/core/` 新增单元测试 `tests/core/test_input_state_machine_states.gd`，全部通过：
    1. **生命周期与零残留**：依次经 `CRAFT_MODE`（选配方、选素材、指定神座、推进 Stage 2）➔ `cancel_to_idle()`，以及 `CRAFT_MODE`（Stage 1）➔ `GIVE_MODE`（指定席位与骷髅税牌）➔ `cancel_action()` ➔ `ABILITY_TARGET_MODE`（女巫选配方）➔ `cancel_to_idle()`；断言每次切离后，门面兼容属性自动归位默认值（`craft_stage == 1`、`is_consecration_locked == false`、`selected_craft_shrine_slot == -1`、`selected_craft_eternal_id == &""`、`selected_give_target_seat == -1`、`selected_give_extra_card == -1`、`pending_ability_id == &""`、`pending_ability_recipe == &""`、`pending_ability_targets.is_empty()`）；
    2. **Task #80 吸附与撤销保留**：断言 `cancel_action()` 保留 `selected_hand_cards` 与 `selected_hand_card_id` 至 `IdleState`，而 `cancel_to_idle()` 彻底清空手牌选中；
    3. **全部守卫验证**：`is_input_locked` 全入口拦截；Stage 2 `is_consecration_locked` 阻断 `cancel_action` / 手牌点击 / 切换配方 / 切入其他模式；`AWAITING_MUMMY_DRAW` 与 `AWAITING_GHOST_DISCUSSION` 阻断撤销/切模式/手牌点击；`AWAITING_CAMP_REWARD_TARGET` 优先截获槽位点击；
    4. **AbilityTargetState 完整流**：女巫禁配方 8 与两步选座（失败留在当前态）、克拉肯生命之河逐张选牌（至多 2 张）、美杜莎漩涡弹窗信号发射与执行复位。

- **AC-3（100% 外部兼容与全量测试套件零回归）**
  - `scenes/board/BoardView.gd` 及现有一切 `tests/ui/`、`tests/bugfix/`、`tests/qa/` 文件 **零代码修改**；
  - 通过 `tests/run_all_tests.gd` 运行全量 4 套自动化测试（`--suite=core`、`--suite=ui`、`--suite=bugfix`、`--suite=qa`），**100% PASS**，通过总数只增不减；
  - 重点回归验证：`test_qa_task_80_interaction_stress.gd`、`test_ui_task_80_action_workflow_and_highlights.gd`、`test_qa_task_76_ability_cards_e2e.gd`、`test_qa_task_94_98_sync_and_gem_vfx.gd`、`test_qa_task_95_remaining_abilities.gd`、`test_qa_bug_96_gem_recipe_selection.gd`、`test_qa_task_102_eternal_revival_ui.gd` 全部绿灯。

- **AC-4（极端边界与异常防御）**
  - `engine == null`、`engine.get_state() == null`、`st.is_game_over == true` 时调用任意公开方法不崩溃；
  - 兼容测试直写（`sm.current_state = InputStateMachine.State.IDLE`、`sm.selected_craft_cards.clear()`、`sm.selected_craft_cards = [...]`）保持门面与当前状态对象上下文一致，不触发空指针或类型报错。

### 5.2 是否建议 `ADMIN-无需验收` 评估

- **评估结论**：**建议标记 `ADMIN-无需验收`**（前提：QA 执行全量 4 套自动化测试 `--suite=core|ui|bugfix|qa` 100% PASS）。
- **评估依据**：
  1. 本次任务严格属于 `InputStateMachine` 内部从“单类大分支”向“State Pattern 状态对象模式”的结构重构，**不改变任何桌游母本规则、合法性校验、命令参数、信号契约、反馈文案或 UI 交互手感**；
  2. 符合 [Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md) 第四章及 [AGENTS.md](file:///e:/GameStudyProject/EternalDecks/AGENTS.md) 第四章第 3 节关于“纯底层技术重构且无玩家感知变化”的免验准则；
  3. 如开发或 QA 验证期间暴露出任何高亮缺失、操作锁定失效或交互路径异常，Coordinator 应立即撤销免验资格，修复后转入 `05 产品验收` 由 Admin 实机复核。
