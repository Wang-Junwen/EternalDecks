# 《永恒牌》（Eternal Decks）表现层动画与状态机流转阻塞同步架构 PRD
### Presentation-Engine Asynchronous Synchronization Architecture PRD
*(Task #94: 构建 Core 与 UI 解耦的「表现层屏障锁」同步机制，确保关键动效播完后再推进回合交接与胜负结算)*

> **文档状态**：APPROVED (Ready for Development)  
> **文档版本**：v1.0.0  
> **关联任务**：Vikunja Task #94（从 Task #83 实机验收衍生，Admin 点名立项）  
> **联合联动**：[PRD_98_Gem_Purify_VFX_And_Icon.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_98_Gem_Purify_VFX_And_Icon.md)（Task #98 宝石净化飞向诅咒位置并消散动效）  
> **设计责任人**：产品与规则设计专家 (`designer_agent`)  
> **面向对象**：主控主程 (`coordinator_agent`)、核心逻辑开发 (`core_dev_agent`)、界面交互开发 (`ui_dev_agent`)、质量保证 (`qa_agent`)  
> **母本真理源**：`docs/official_rules/Official_Rulebook_Master_Transcription.md`（回合流转、行动结算与多人传屏隐私交接规则）

---

## 一、 问题背景与根因诊断

### 1.1 现状痛点（Admin 实机试玩反馈）
在 Task #83（宝石净化飞行动效）实机体验中，Admin 指出：
- 合成宝石后，宝石飞向永恒者的特效播太快且未播完，游戏就已经同步弹出了下一位玩家的交接遮罩屏（`TurnHandoverOverlay`），直接遮挡了整个牌桌；
- 同理，当玩家通过合成最后一颗宝石/打出最后一张关键牌达成胜利或失败时，`GameOverDialog` 会在动画尚未播放完毕前立刻弹出覆盖画面。

### 1.2 架构级根因定位
经源码走查，根因位于当前 `TurnLifecycleManager.execute_action()` 的**全同步一次性推进模型**：
1. `InputStateMachine` 调用 `engine.execute_command(cmd)` ➔ `TurnLifecycleManager.execute_action(cmd)`；
2. `TurnLifecycleManager` 在**同一个同步调用栈**内连续执行：
   - `ActionResolver.execute_command_transactional()`（完成数据变更，触发 `eternal_curse_appeased` / `terrain_changed` / `river_cleared` 等核心事件）；
   - 若胜负已分 ➔ 立即同步 `events.game_victory.emit()` / `game_defeat.emit()`；
   - 否则立即 `_replenish_hand()` ➔ `_advance_turn()` ➔ `start_turn()` ➔ **立即同步 `events.turn_started.emit()`**；
3. `Main.gd` 监听 `ev.turn_started` 并同步调用 `handover_overlay.display_handover(seat_id)`；
4. 直到 `engine.execute_command(cmd)` 返回后，`InputStateMachine` 才发出 `action_executed`，`BoardView._on_action_executed` 此时才启动 `CardAnimator` 的 `Tween` 动效——此时交接遮罩屏或结算弹窗早已盖满屏幕。

### 1.3 设计目标与核心约束
1. **严格分层解耦（Zero UI Coupling in Core）**：`scripts/core/` 必须保持纯 `RefCounted` 逻辑层，**严禁**在 Core 中引用 `Node`、`SceneTree`、`Tween` 或任何 UI 脚本；
2. **表现层等待阻塞（Barrier Gate）**：当开启表现层同步时，状态机在执行完原子行动事务后进入挂起屏障态，等待表现层将本步关联的动画全部播完并回执后，再推进手牌补足、回合轮转（`turn_started` ➔ `TurnHandoverOverlay`）或胜负结算（`game_victory` / `game_defeat` ➔ `GameOverDialog`）；
3. **动画期间输入锁定（Input Lock）**：在等待表现层动画结算期间，锁定玩家交互输入，防止连点穿透引发非法命令或状态错乱；
4. **自动化测试 100% 兼容（Headless Auto-Pass）**：
   - Core 引擎默认 `require_presentation_sync = false`，所有无 UI 的纯引擎单测、QA 仿真测试行为 **100% 保持原同步语义，零破坏、零改动**；
   - 挂载了表现层同步器的 UI 测试在 `headless` 环境下默认开启 `auto_skip_in_headless = true`，自动瞬时放行，不卡顿不超时；同时支持测试用例显式关闭自动跳过以验证真实阻塞与放行契约；
5. **绝对防死锁（Watchdog Timeout & Idempotency）**：引入单调递增 `sync_id` 防重入幂等校验 + 表现层超时看门狗（Watchdog Timeout），即使某动画节点异常被销毁或未触发回调，超时后仍能安全强制放行，绝不死锁对局。

---

## 二、 总体架构设计：「表现层屏障锁」双向握手机制

### 2.1 状态机流转拓扑图

```mermaid
stateDiagram-v2
    [*] --> NORMAL: 回合开始 (turn_started)
    NORMAL --> ExecutingAction: 玩家提交合法 GameCommand

    state ExecutingAction {
        [*] --> AtomicTx: ActionResolver 事务结算 (数据落盘)
        AtomicTx --> SyncCheck: 检查 require_presentation_sync
    }

    ExecutingAction --> PostActionCommit: sync == false (Headless/纯Core测试快路径)
    ExecutingAction --> AWAITING_PRESENTATION: sync == true (发射 presentation_sync_requested)

    state AWAITING_PRESENTATION {
        [*] --> InputLocked: 锁定 InputStateMachine
        InputLocked --> PlayingVFX: BoardView/Presenters 注册并播放动画票据
        PlayingVFX --> AllTicketsReleased: 所有动画票据归零 (或零动画快路径)
        PlayingVFX --> WatchdogFallback: 超时兜底 (默认 5.0s) 强制清理
        AllTicketsReleased --> UnlockAndAck: 解除输入锁并调用 complete_presentation_sync(sync_id)
        WatchdogFallback --> UnlockAndAck
    }

    AWAITING_PRESENTATION --> PostActionCommit: 收到匹配的 sync_id 回执

    state PostActionCommit {
        [*] --> CheckOutcome
        CheckOutcome --> EmitVictory: is_victory == true (弹出 GameOverDialog)
        CheckOutcome --> EmitDefeat: is_game_over == true (弹出 GameOverDialog)
        CheckOutcome --> HoldRevival: target_phase == AWAITING_REVIVAL_CHOICE
        CheckOutcome --> HoldCamp: target_phase == AWAITING_CAMP_REWARD_TARGET
        CheckOutcome --> KeepSeat: 免费行动 (UseInsightCommand)
        CheckOutcome --> AdvanceTurn: 补牌 -> 切换席位 -> start_turn() (弹出 TurnHandoverOverlay)
    }

    HoldRevival --> AWAITING_REVIVAL_CHOICE
    HoldCamp --> AWAITING_CAMP_REWARD_TARGET
    KeepSeat --> NORMAL
    AdvanceTurn --> NORMAL
    EmitVictory --> [*]
    EmitDefeat --> [*]
```

### 2.2 端到端异步握手时序图（以合成宝石触发多人交接为例）

```mermaid
sequenceDiagram
    autonumber
    actor Player as 当前玩家 (Seat 0)
    participant ISM as InputStateMachine
    participant Engine as GameEngine / TurnLifecycleManager
    participant Sync as PresentationSyncController
    participant Board as BoardView / CardAnimator
    participant Main as Main.gd (Handover / GameOver)

    Player->>ISM: 点击神殿目标永恒者完成供奉
    ISM->>Engine: execute_command(CraftJewelCommand)
    Engine->>Engine: ActionResolver 事务结算 (扣材料/入河/净化永恒者/评星)
    Note over Engine: 暂存后置动作: {replenish_and_advance: true, victory: false}
    Engine->>Engine: state.phase = AWAITING_PRESENTATION, sync_id += 1
    Engine-->>Sync: emit presentation_sync_requested(sync_id, payload)
    Sync->>ISM: set_input_locked(true)
    Sync->>Sync: 开启批次收集窗口 (sync_id)
    Engine-->>ISM: 返回 ValidationResult(valid)
    ISM-->>Board: emit action_executed(cmd, result)
    Board->>Sync: ticket_id = acquire_ticket("jewel_purify")
    Board->>Board: 播放 💎 飞向诅咒位置并消散 + 诅咒净化动效 (约 0.95s)
    Note over Main: 此期间 turn_started 尚未发射，TurnHandoverOverlay 不会弹出！
    Board-->>Sync: 动画结束回调 -> release_ticket(ticket_id)
    Sync->>Sync: 所有票据归零 -> 解除输入锁
    Sync->>ISM: set_input_locked(false)
    Sync->>Engine: complete_presentation_sync(sync_id)
    Engine->>Engine: 恢复 phase = NORMAL -> 补牌 -> 推进至 Seat 1 -> start_turn()
    Engine-->>Board: emit turn_started(Seat 1) -> refresh_all()
    Engine-->>Main: emit turn_started(Seat 1)
    Main->>Main: 弹出 TurnHandoverOverlay ("请将设备交还给【玩家 2】")
```

---

## 三、 需要阻塞等待表现层动画的关键节点清单

为保证节奏明快不拖沓，**仅对具有明确视觉叙事意义的关键动效接入屏障票据**，微交互反馈（如悬浮提示、非法点击抖动、按钮高亮）不阻塞状态机：

| 序号 | 触发场景 / 命令 | 涉及动画与视觉表现 | 预期动画时长 | 阻塞的后续流转 | 优先级 |
| :---: | :--- | :--- | :---: | :--- | :---: |
| **1** | **合成宝石净化** (`CraftJewelCommand`) | `💎` 从配方飞向诅咒位置消散 + 诅咒净化刷新 +（若触发）星标点亮 +（若触发）河流满溢清空 | `~0.95s`（联动 #98） | 下一玩家交接弹窗 / 胜利结算弹窗 | **P0 (本次必做)** |
| **2** | **女巫能力卡免费净化** (`PlayCardCommand` -> `ABILITY_WITCH`) | 同上，`💎` 从指定配方飞向目标诅咒位置消散并净化 | `~0.95s`（联动 #98） | 下一玩家交接弹窗 / 胜利结算弹窗 | **P0 (本次必做)** |
| **3** | **河流满溢清空与 R 牌发放** (`river_bonus_triggered` / `river_cleared`) | 河流 5 张牌淡出下沉清空动画 (`animate_river_clear`) | `~0.35s` | 下一玩家交接弹窗 / 抽到游戏结束牌失败结算弹窗 | **P0 (本次必做)** |
| **4** | **地形卡动态翻牌轮换** (`terrain_changed`) | 场地左侧地形牌 180° 翻转与规则金光闪烁 (`animate_terrain_card_flip`) | `~0.40s` | 复苏选择解锁 / 下一玩家交接弹窗 | **P1 (本次必做)** |
| **5** | **永恒者复苏入驻神座** (`ChooseRevivalEternalCommand`) | 永恒者翻面觉醒并入驻神座（注意：当前飞行在提交命令前播放，提交后的神座落位翻面/星3点亮接入票据） | `~0.30s` | 下一玩家交接弹窗 / 胜利结算弹窗 | **P1 (本次必做)** |
| **6** | **胜利/失败终局结算** (`game_victory` / `game_defeat`) | 等待当步触发胜负的任意前置动画（如第 4 颗星点亮 `pop_star`、宝石净化、河流清空）全部播完 | 依前置动画 + `0.40s`（星标弹出） | `GameOverDialog` 弹出 | **P0 (本次必做)** |
| **7** | **普通出牌 / 传牌** (`PlayCardCommand` / `GiveCardCommand` 无连锁特效时) | 若无额外长动画注册，走**零动画快路径**（或在未来扩展卡牌飞行时直接注册票据，架构原生支持） | `0.0s` (或未来 `~0.22s`) | 下一玩家交接弹窗 | **P2 (架构预留)** |

> **关键规则说明**：
> - `UseInsightCommand`（沟通圆片免费抽牌）属于免费行动，即使播放轻微反馈也不推进席位，不弹出交接屏；
> - 若单步行动同时触发多个动画（例如：合成宝石时材料入河导致河流满 5 张触发 `river_cleared`，同时宝石净化点亮第 4 颗星触发胜利），多个 Presenter 可并行（或链式）向 `PresentationSyncController` 申请各自票据，**所有票据全部释放后**，状态机才统一放行！

---

## 四、 数据原型与接口契约（GDScript Contract）

### 4.1 Core 层契约（`core_dev_agent` 负责）

#### 1. `GameState.gd` 新增枚举与状态字段
```gdscript
enum Phase {
    NORMAL,                      # 正常回合行动阶段
    AWAITING_REVIVAL_CHOICE,     # 挂起态：等待选择复苏神明
    AWAITING_CAMP_REWARD_TARGET, # 挂起态：等待放置营地奖励卡
    AWAITING_PRESENTATION        # 新增挂起态：等待表现层动画结算完毕
}
```
- `serialize()` / `deserialize()` 需兼容 `AWAITING_PRESENTATION` 枚举值（序列化为 int，若存档恢复时处于 `AWAITING_PRESENTATION`，应安全回退恢复为挂起前目标态或 `NORMAL`，避免读档卡死）。

#### 2. `GameEvents.gd` 新增信号
```gdscript
# 表现层动画阻塞同步信号
# sync_id: 本次同步批次唯一递增 ID
# context: 携带本步行动摘要，供 UI 层精准触发对应动效，字段结构见下表
signal presentation_sync_requested(sync_id: int, context: Dictionary)
signal presentation_sync_completed(sync_id: int)
```

`context: Dictionary` 契约字段定义：
| 字段名 | 类型 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- |
| `sync_id` | `int` | `0` | 本次同步批次 ID |
| `command_type` | `StringName` | `&""` | 触发命令类型（如 `&"CraftJewelCommand"`, `&"PlayCardCommand"`, `&"ChooseRevivalEternalCommand"`） |
| `acting_seat_id` | `int` | `-1` | 执行本步行动的席位 ID |
| `purified_eternal_id` | `StringName` | `&""` | 本步被净化的永恒者 ID（若有，含配方合成与女巫能力卡） |
| `purified_shrine_slot` | `int` | `-1` | 本步被净化的神座索引 `0..8`（若有） |
| `used_recipe_id` | `StringName` | `&""` | 本步使用的宝石配方 ID（若有，用于定位飞行起点锚点） |
| `will_trigger_victory` | `bool` | `false` | 动画播完后是否即将触发胜利结算 |
| `will_trigger_defeat` | `bool` | `false` | 动画播完后是否即将触发失败结算 |
| `will_advance_turn` | `bool` | `false` | 动画播完后是否即将补牌并轮转至下一席位 |
| `next_phase` | `int` (`GameState.Phase`) | `GameState.Phase.NORMAL` | 动画播完后状态机将进入的目标阶段 |

#### 3. `TurnLifecycleManager.gd` 与 `GameEngine.gd` 接口契约
```gdscript
# GameEngine.gd 新增门面方法
## 开启/关闭表现层动画阻塞同步（默认 false，纯引擎/headless 测试保持全同步）
func set_presentation_sync_enabled(enabled: bool) -> void

## 查询当前是否处于等待表现层动画挂起态
func is_awaiting_presentation() -> bool

## 由表现层在所有注册动画播完（或超时兜底）后回调，恢复推进状态机
## 返回 true 表示成功匹配 sync_id 并完成推进；返回 false 表示 sync_id 过期或非等待态（幂等忽略）
func complete_presentation_sync(sync_id: int) -> bool
```

**`TurnLifecycleManager.gd` 内部状态与防呆要求**：
- `var require_presentation_sync: bool = false`（**默认 `false`**，确保所有存量 Core/QA 测试 100% 行为不变）；
- `var _pending_sync_id: int = 0`（单调递增计数器）；
- `var _active_sync_id: int = -1`（当前正在等待回执的 `sync_id`，`-1` 表示空闲）；
- `var _pending_post_action: Dictionary = {}`（暂存后置推进上下文：`next_phase`、`should_replenish_and_advance`、`trigger_victory`、`trigger_defeat`、`defeat_seat_id`、`defeat_reason`、`is_free_action`）；
- **重要细节（关于 `game_defeat` 与 `ActionResolver`）**：
  - 当 `require_presentation_sync == true` 且在 `ActionResolver` 中触发失败（例如河流抽到游戏结束牌）时，`TurnLifecycleManager` 需确保 `game_defeat` 信号延迟到 `complete_presentation_sync` 时再发射（或者由 `ActionResolver` 仅写入 `state.is_game_over = true` 与 `state.game_over_reason`，统一由 `TurnLifecycleManager` 在后置推进阶段发射 `game_defeat`，避免重复/提前弹窗）；
- **重入保护**：当 `state.phase == GameState.Phase.AWAITING_PRESENTATION` 时，若外部错误调用 `execute_action(cmd)`，必须立刻返回 `ValidationResult.failure(&"ERR_AWAITING_PRESENTATION", "动画结算中，请稍候")`，严禁破坏状态。

---

### 4.2 UI / Presentation 层契约（`ui_dev_agent` 负责）

#### 1. 新建表现层同步控制器：`scripts/presentation/PresentationSyncController.gd`（继承 `Node`）
挂载于 `Main.tscn` 或在 `Main.start_gameplay()` 中作为子节点创建，负责连接 `engine`、`board_view`、`InputStateMachine`。

```gdscript
class_name PresentationSyncController
extends Node

signal sync_batch_started(sync_id: int)
signal sync_batch_finished(sync_id: int, timed_out: bool)
signal input_lock_changed(is_locked: bool)

## 单批次最大等待超时（秒），超时强制放行防止死锁
@export var max_batch_timeout_sec: float = 5.0
## Headless 环境下是否自动跳过动画等待（默认 true，保证 UI 测试秒过；专项测试可置 false）
@export var auto_skip_in_headless: bool = true

## 绑定当前对局引擎与状态机
func setup(p_engine: GameEngine, p_state_machine: InputStateMachine = null) -> void

## 申请一个动画票据（必须在当前批次活跃期间调用）
## 返回全局唯一 ticket_id (> 0)；若当前无活跃批次返回 -1
func acquire_ticket(tag: String, custom_timeout_sec: float = 3.0) -> int

## 释放一个已完成的动画票据；当活跃票据归零且收集阶段结束时，自动完成同步并回调 engine
func release_ticket(ticket_id: int) -> void

## 强制释放所有票据并立即推进（用于重置对局/返回选关/异常清理）
func force_flush() -> void

## 查询当前是否正在等待动画
func is_busy() -> bool
```

#### 2. 批次生命周期与「零动画快路径」防竞争机制（Critical Design Detail）
为防止 `presentation_sync_requested` 发出瞬间还没来得及让 `BoardView._on_action_executed` 注册票据就被误判为“零动画”：
- 当 `PresentationSyncController` 收到 `presentation_sync_requested(sync_id, context)` 时：
  1. 若 `auto_skip_in_headless` 为 `true` 且 `DisplayServer.get_name() == "headless"`：直接同步调用 `engine.complete_presentation_sync(sync_id)` 并返回；
  2. 否则标记 `_current_sync_id = sync_id`，`_is_collecting = true`，锁定输入 `input_lock_changed.emit(true)`；
  3. 使用 `call_deferred("_finalize_collection_window", sync_id)` 在**当前帧末尾**关闭收集窗口（`_is_collecting = false`）：
     - 在同一帧内，`BoardView` / `BoardRiverPresenter` / `BoardTerrainPresenter` / `BoardWorkshopPresenter` 收到事件或 `action_executed` 后，均通过 `acquire_ticket(...)` 注册各自正在播放的动画；
     - 帧末 `_finalize_collection_window(sync_id)` 执行时，若 `_active_tickets.is_empty()`（说明本步没有任何需要阻塞的动画），**立即解除输入锁并调用 `engine.complete_presentation_sync(sync_id)`**；
     - 若 `_active_tickets` 非空，则等待所有票据调用 `release_ticket(ticket_id)`；当最后一个票据释放时，解除输入锁并调用 `engine.complete_presentation_sync(sync_id)`；
  4. `_process(delta)` 中累计当前批次已等待时长，若超过 `max_batch_timeout_sec`（默认 `5.0s`），打印 `push_warning`，清空残留票据，解除输入锁并调用 `engine.complete_presentation_sync(sync_id)` 强制放行。

#### 3. `InputStateMachine.gd` 输入锁契约
- 新增字段 `var is_input_locked: bool = false` 与方法 `set_input_locked(locked: bool) -> void`；
- 当 `is_input_locked == true` 时，所有玩家交互入口（`on_hand_card_clicked`、`on_slot_clicked`、`play_card_to_stage_zone`、`play_card_to_vortex`、`start_craft_mode`、`start_give_mode`、`confirm_action`、`cancel_action`、`select_craft_target_eternal` 等）静默拦截并返回，杜绝动画期间重复操作。

#### 4. `Main.gd` 装配契约
- 在 `Main.start_gameplay()` 中实例化 `PresentationSyncController` 并加入场景树；
- 调用 `engine.set_presentation_sync_enabled(true)`；
- 将 `sync_controller.setup(engine, board_view.state_machine)` 与 `board_view.set_presentation_sync_controller(sync_controller)` 注入；
- 监听 `turn_started` 弹出 `TurnHandoverOverlay`、监听 `game_victory` / `game_defeat` 弹出 `GameOverDialog` 的逻辑**无需改变触发信号名**，因为 Core 层已保证这些信号严格在动画播完、收到 `complete_presentation_sync` 后才发射！
- **场景切换/重开清理**：在 `_clear_screens()` 或重开对局前，调用 `sync_controller.force_flush()` 并断开信号，防止旧局残留回调污染新局。

---

## 五、 Core Dev 与 UI Dev 职责切分与依赖顺序

| 阶段 | 负责角色 | 核心改造范围 | 修改目录 |
| :---: | :--- | :--- | :--- |
| **Phase 1（前置）** | `core_dev_agent` | 1. `GameState.gd` 新增 `Phase.AWAITING_PRESENTATION` 及序列化兼容；<br>2. `GameEvents.gd` 新增 `presentation_sync_requested` / `presentation_sync_completed`；<br>3. `TurnLifecycleManager.gd` & `GameEngine.gd` 实现 `require_presentation_sync` 开关、后置动作暂存、`complete_presentation_sync(sync_id)` 幂等推进、以及等待态重入拒斥；<br>4. 编写 `tests/core/` 单元测试验证同步开关、阻塞挂起、匹配回执推进、过期 `sync_id` 幂等忽略、挂起态拒斥新命令。 | `scripts/core/`<br>`tests/core/` |
| **Phase 2（后置，依赖 Phase 1）** | `ui_dev_agent` | 1. 新建 `scripts/presentation/PresentationSyncController.gd`（票据管理、帧末收集窗口、Headless 自动放行、Watchdog 超时兜底）；<br>2. `InputStateMachine.gd` 接入 `is_input_locked` 输入锁；<br>3. `Main.gd` 装配同步器并开启 `engine.set_presentation_sync_enabled(true)`；<br>4. `BoardView.gd`、`BoardRiverPresenter.gd`、`BoardTerrainPresenter.gd` 将关键动画（宝石净化、女巫净化、河流清空、地形翻牌、星标点亮）接入 `acquire_ticket` / `release_ticket`；<br>5. 编写 `tests/ui/` 自动化测试验证：开启同步且关闭 headless 跳过时，动画未结束前 `TurnHandoverOverlay` 不显示、输入被锁定，动画结束后立即显示交接屏；以及超时 Watchdog 兜底测试。 | `scripts/presentation/`<br>`scripts/interaction/`<br>`scenes/main/`<br>`scenes/board/`<br>`tests/ui/` |

---

## 六、 QA 验收标准 (Acceptance Criteria)

1. **【AC-01 纯引擎与存量测试零回归】**：
   - 当 `require_presentation_sync == false`（默认）时，`engine.execute_command()` 保持完全同步推进；全量既有 `tests/core/`、`tests/bugfix/`、`tests/qa/` 测试 **100% PASS**，无任何死锁或超时。
2. **【AC-02 阻塞同步核心时序验证】**：
   - 开启 `set_presentation_sync_enabled(true)` 执行 `CraftJewelCommand` 后：
     - `engine.get_state().phase == GameState.Phase.AWAITING_PRESENTATION`；
     - 此时 `turn_started` 信号**尚未发射**，当前席位仍为行动席位，多人模式下 `TurnHandoverOverlay.visible == false`；
     - `InputStateMachine.is_input_locked == true`，此时尝试提交新命令被 Core 拒斥（`ERR_AWAITING_PRESENTATION`）且被 UI 拦截；
     - 调用 `engine.complete_presentation_sync(sync_id)`（或动画自然播完释放全部票据）后，`phase` 恢复 `NORMAL`，席位推进至下一位，`turn_started` 正常发射，`TurnHandoverOverlay` 弹出。
3. **【AC-03 终局结算防抢弹验证】**：
   - 当合成宝石刚好达成第 4 颗星胜利（或河流满溢抽到游戏结束牌失败）时，`game_victory` / `game_defeat` 与 `GameOverDialog` 必须等待当前动画票据全部释放后才触发显示。
4. **【AC-04 零动画快路径验证】**：
   - 执行不注册任何动画票据的普通行动时，帧末收集窗口关闭后自动放行，不卡死、无明显延迟。
5. **【AC-05 幂等与超时防死锁兜底验证】**：
   - 重复调用 `complete_presentation_sync(old_sync_id)` 返回 `false` 且不重复推进回合；
   - 模拟某动画票据永远不调用 `release_ticket()`（如节点异常被释放），在超过 `max_batch_timeout_sec` 后，Watchdog 自动清理票据、解除输入锁并推进状态机，不发生死锁。
6. **【AC-06 Headless 自动放行验证】**：
   - 在 Godot `--headless` 模式下，`PresentationSyncController` 默认 `auto_skip_in_headless == true`，完整跑通 UI 套件耗时无显著增加且无卡死；测试显式设置 `auto_skip_in_headless = false` 时可精确观测到阻塞与放行全过程。
