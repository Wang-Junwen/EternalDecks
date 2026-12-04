# PRD #111：动画 / Tween 统一调度与同步握手重构技术设计规范

> **任务编号**：Vikunja Task `#111`（`PRIORITY-P1-高` / `TYPE-优化`）  
> **文档状态**：技术设计定稿（暂留 `02 分析设计`，待 Coordinator 审核拆单准入 `03 开发`）  
> **设计负责人**：`designer_agent`（产品与规则设计专家）  
> **面向对象**：主控主程（`coordinator_agent`）、界面交互开发（`ui_dev_agent`）、核心逻辑开发（`core_dev_agent`）、质量保证（`qa_agent`）  
> **架构依据**：[Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md)（第三章 `P1-5` 节）  
> **关联前序与并行任务**：`#94`（[PRD_94_Animation_State_Sync.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_94_Animation_State_Sync.md)）、`#98`（宝石净化动效）、`#104`（[PRD_104_BoardView_Presenter_Refactor.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_104_BoardView_Presenter_Refactor.md)）、`#107`（[PRD_107_Autoload_Service_Layer.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_107_Autoload_Service_Layer.md)）、`#108`（[PRD_108_InputStateMachine_States.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_108_InputStateMachine_States.md)）  
> **规则母本影响**：纯表现层动画调度与同步握手基础设施重构，**零玩法规则改动、零数值调整、零 `scripts/core/` 逆向依赖**

---

## 1. 现状盘点与架构根因诊断

### 1.1 全仓 `create_tween()` 实测盘点

经对 `scripts/` 与 `scenes/` 全量 `.gd` 脚本静态审计，当前共有 **24 个脚本、65 处 `create_tween()` 调用**（其中表现层脚本 16 处，场景与组件脚本 49 处），且已有 5 处关键缺陷直接影响稳定性与可维护性：

| 区域 / 文件 | 实测 `create_tween` 数量 | `_exit_tree` / `dispose` 清理 | 当前暴露的主要架构问题 |
| :--- | :---: | :---: | :--- |
| [CardAnimator.gd](file:///e:/GameStudyProject/EternalDecks/scripts/presentation/CardAnimator.gd) | 16 | 无（静态 `RefCounted`） | 返回 `void`，调用方无法持有/中止 Tween；`animate_river_clear` 启动双游离 Tween（`tween` + `seq`）；`animate_jewel_fly_and_purify` 内部嵌套 2 个匿名 Tween 与临时节点 `FlyingJewelPurifyFX`，切屏 `force_flush()` 时无法连带中止与销毁；未接入 `SettingsService` 倍速与减弱动效。 |
| [BoardView.gd](file:///e:/GameStudyProject/EternalDecks/scenes/board/BoardView.gd) | 2 | 有（仅杀 `_camp_banner_tween`） | `pop_tween` 未保存引用未清理；`refresh_all()` 与 `_on_presentation_sync_requested()` 两处均尝试申请 `"star_pop"` 票据，存在逻辑重复与链式时序耦合；与 `PresentationSyncController` 同时直连 `ev.presentation_sync_requested`，存在信号顺序依赖。 |
| [BoardRevivalCoordinator.gd](file:///e:/GameStudyProject/EternalDecks/scenes/board/presenters/BoardRevivalCoordinator.gd) | 1 | 无 Tween 清理 | `animate_eternal_revival_flight()` 在提交 `ChooseRevivalEternalCommand` **之前**播放 0.42s 飞行动画：既未接入 `PresentationSyncController` 也未锁定 `InputStateMachine`，飞行期间玩家可重复点击另一位候选永恒者引发双飞/非法提交；且 `dispose()` 未清理运行中的飞行卡与 Tween。 |
| [BoardHandPresenter.gd](file:///e:/GameStudyProject/EternalDecks/scenes/board/presenters/BoardHandPresenter.gd) | 2 | `dispose()` 仅杀 `_mummy_pulse_tweens` | `highlight_drawn_card()` 的 `tw` 为游离匿名 Tween，未保存未清理。 |
| [BoardRiverPresenter.gd](file:///e:/GameStudyProject/EternalDecks/scenes/board/presenters/BoardRiverPresenter.gd) / [BoardTerrainPresenter.gd](file:///e:/GameStudyProject/EternalDecks/scenes/board/presenters/BoardTerrainPresenter.gd) | 0（调 `CardAnimator`） | 无 | 自行手工拼接 `acquire_presentation_ticket()` 与 `CardAnimator` 回调，若宿主 `dispose()` 时动画未完，容易产生悬空回调或依赖 Watchdog 超时。 |
| 卡牌视图（[NumberCardView.gd](file:///e:/GameStudyProject/EternalDecks/scenes/cards/NumberCardView.gd) / [EternalCardView.gd](file:///e:/GameStudyProject/EternalDecks/scenes/cards/EternalCardView.gd) / [AbilityCardView.gd](file:///e:/GameStudyProject/EternalDecks/scenes/cards/AbilityCardView.gd)） | 10（3+5+2） | 仅 `EternalCardView` 有 `_exit_tree()` | `NumberCardView` 与 `AbilityCardView` 缺失 `_exit_tree()` `kill()`；`EternalCardView` 循环脉冲未响应 `reduce_motion`。 |
| 组件与槽位（[CardSlot.gd](file:///e:/GameStudyProject/EternalDecks/scenes/components/CardSlot.gd) / [PlayerSeatPanel.gd](file:///e:/GameStudyProject/EternalDecks/scenes/components/PlayerSeatPanel.gd) / `ResourceToken` / `StageAbilitySlot` / `TerrainCardSlot` / `VortexSlot` / `RevivalAreaView`） | 22 | 仅 `PlayerSeatPanel`、`RevivalAreaView` 有 `_exit_tree()` | `CardSlot.pulse_tween`（`.set_loops()`）与 `_fan_tween`、多个 `drop_tween`/hover 匿名 Tween 在销毁时无 `_exit_tree()` 清理，易触发节点释放期 Tween 报错。 |
| 弹窗与卡片（[StageCard.gd](file:///e:/GameStudyProject/EternalDecks/scenes/stages/StageCard.gd) / [TurnHandoverOverlay.gd](file:///e:/GameStudyProject/EternalDecks/scenes/ui/TurnHandoverOverlay.gd) / [UniversalHoverTooltip.gd](file:///e:/GameStudyProject/EternalDecks/scenes/ui/UniversalHoverTooltip.gd) / 8 个 Dialog） | 18 | 无 `_exit_tree()` | 全部游离启动、未在节点销毁时 `kill()`、未响应 `animation_speed_scale` / `reduce_motion`。 |

### 1.2 核心痛点总结

1. **游离 Tween 泄漏与悬空回调风险**：大量匿名 Tween 未登记跟踪；节点被移除/切屏/重开时循环 Tween 或延迟回调仍可能触发。
2. **同步握手存在隐式竞态与锁覆盖盲区**：
   - **盲区 A（信号连接顺序耦合）**：[Main.gd](file:///e:/GameStudyProject/EternalDecks/scenes/main/Main.gd#L150-L152) 先执行 `board_view.setup(engine)` 连接 `ev.presentation_sync_requested`，后执行 `presentation_sync.setup(engine, ...)`，导致每次引擎请求同步时 `BoardView` 先于 `PresentationSyncController` 收到信号，`PresentationSyncController` 被迫依赖预登记（`bound_sync_id == 0`）兜底，且若瞬间同步释放将导致竞态。
   - **盲区 B（命令提交前动画无输入锁）**：`BoardRevivalCoordinator` 点击候选神明后的 0.42s 飞行在命令提交前发生，期间 `InputStateMachine.is_input_locked` 为 `false`。
   - **盲区 C（多段动画链式隐患）**：`CraftJewelCommand` 净化后若触发第 4 颗星，当前依赖 `animate_jewel_fly_and_purify` 结束回调里先 `refresh_all()`（第 1084 行申请 `"star_pop"` 票据）再 `release_presentation_ticket(jewel_ticket)`（第 1085 行）；若顺序微调或节点提前销毁，同步锁将提前放行，导致 `GameOverDialog` 抢弹。
3. **无全局速率与无障碍配置联动**：[PRD_107_Autoload_Service_Layer.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_107_Autoload_Service_Layer.md) 已预留 `SettingsService.animation_speed_scale`（`0.5 ~ 3.0`）与 `reduce_motion`（`bool`），但现有全部动画均硬编码秒数且不感知减速/加速/减动效；且当 `animation_speed_scale = 0.5` 时，固定 `1.5s` / `3.0s` 票据超时会被误触发。
4. **Headless / QA 同步测试等待笨重**：开启阻塞验证（`auto_skip_in_headless = false`）时，测试只能 `while waited_frames < 180: await process_frame` 盲等，缺少统一倍速快进与确定性调度完成信号。

---

## 2. 与并行重构单（#104 / #107 / #108）的边界与衔接契约

为确保多单并行开发与 `master` 合入零冲突，明确如下**硬性边界切割与衔接点**：

| 关联任务 | 对方契约与范围 | `#111` 的严格边界（不冲突铁律） | 双方精准衔接点 |
| :--- | :--- | :--- | :--- |
| **#104**<br>`BoardView` 瘦身与 Presenter 契约 | 新增 `BoardPresenterBase.gd`、`BoardTopBarPresenter`、`BoardSeatPresenter`、`BoardFeedbackPresenter`、`BoardInputRouter`；统一 `setup(refs)/render(state)/dispose()`；不动 `BoardView.tscn` 层级。 | 1. `#111` **不修改** `BoardPresenterBase` 的三段式生命周期签名与既有信号名；<br>2. `#111` **不修改** `BoardView.tscn` 节点树与命名；<br>3. `#111` **不越界拆分** `BoardView.gd` 的 UI 业务方法。 | 1. 在 `BoardPresenterBase` 中增加轻量 `var _tween_group: TweenGroup` 与 `var _anim_scheduler: BoardAnimationScheduler`（通过 `refs.get(&"anim_scheduler")` 可选注入），并在 `dispose()` 中自动执行 `_tween_group.kill_all()`；<br>2. `#104` 预留的 `BoardTopBarPresenter.pop_newly_earned_stars`、`BoardFeedbackPresenter._camp_banner_tween`、`BoardSeatPresenter` 心心脉冲，在 `#111` 中分别通过 `anim_scheduler`（阻塞级）与 `_tween_group`（装饰级）接入；<br>3. 若 `#111` 在 `#104` 之前合入：`BoardView` 中对应动画方法先收口调用 `anim_scheduler`，`#104` 拆出 Presenter 时直接搬迁调用点即可；若 `#104` 先合入：`#111` 直接对接各 Presenter 实例。 |
| **#107**<br>Autoload 服务层 | 提供 `/root/SettingsService`（`animation_speed_scale`、`reduce_motion`、`settings_changed`）与 `/root/GameSession`。 | 1. `#111` **不修改** `SaveService`、`GameSession`、`SceneRouter`；<br>2. `scripts/core/**` **严禁**引用 `SettingsService`、`TweenGroup` 或 `BoardAnimationScheduler`。 | `BoardAnimationScheduler` 与 `TweenGroup` 通过 `get_node_or_null("/root/SettingsService")` 安全读取 `animation_speed_scale` 与 `reduce_motion` 并监听 `settings_changed`；无 Autoload 的隔离单测下自动回退默认值 `1.0` / `false`。 |
| **#108**<br>`InputStateMachine` 状态对象化 | 状态对象拆分为 `IdleState` 等 5 个状态，保持 `is_input_locked`、`set_input_locked(locked)` 与 8 个信号签名不变。 | `#111` **不修改** `InputStateMachine` 内部状态拆分子类，只消费其既有门面锁方法 `set_input_locked(locked)`。 | `PresentationSyncController` 通过 `set_input_locked(true/false)` 与新增的“预提交锁（`acquire_pre_command_lock`）”驱动同一 `is_input_locked` 开关，零侵入 `#108`。 |

> **建议合入顺序**：`#107`（或容错读取） ➔ `#104` ➔ `#111`（可与 `#108` 完全并行，零文件交叉）。若 `#111` 先于 `#104` 或 `#107` 开发，所有对 `/root/SettingsService` 与 Presenter 的对接均采用安全降级查询，可独立合入并通过全量测试。

---

## 3. 总体架构设计与同步握手闭环

### 3.1 动画两级分类原则

延续 [PRD_94_Animation_State_Sync.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_94_Animation_State_Sync.md) 与架构审视报告 `P1-5` 原则，全仓动画严格划分为两类、统一收口管理：

| 级别 | 定义 | 调度归口 | 是否阻塞 `GameEngine` 与 `InputStateMachine` | `reduce_motion` 行为 |
| :--- | :--- | :--- | :---: | :--- |
| **Class A：回合阻塞级叙事动画** | 宝石净化飞行、女巫净化、河流满溢清空、地形翻牌轮换、黄金星标弹出、永恒者复苏入座飞行 | **`BoardAnimationScheduler`** + `PresentationSyncController` | **是**（持有同步票据或预提交锁，锁定输入直到播完或快进结束） | 跳过长轨迹位移/旋转，改为短促原地渐显/高光脉冲（`~0.08s` 或 `INSTANT`），**100% 保留 `on_halfway`/`on_impact`/`on_finished` 语义触发** |
| **Class B：装饰与微交互自管动画** | 手牌悬停/选中上浮、双色牌 180° 旋色、非法抖动/闪烁、槽位脉冲高亮、诅咒呼吸光、魔像提示脉冲、营地引导横幅、弹窗淡入淡出、Tooltip 显隐 | 各节点/Presenter 私有 **`TweenGroup`** | **否**（各自 `_exit_tree()` / `dispose()` 时 `kill_all()`，绝不阻塞回合推进） | 无限循环脉冲（`.set_loops()`）停止或降为静态高亮边框；悬停/弹窗缩放位移缩减或即时完成 |

### 3.2 模块依赖与职责拓扑

```mermaid
flowchart TB
    subgraph Core["scripts/core (RefCounted, 零 UI/Autoload 依赖)"]
        GE["GameEngine / TurnLifecycleManager"]
        EV["GameEvents (presentation_sync_requested)"]
        GE --> EV
    end

    subgraph Services["scripts/services (Autoload, 可选存在)"]
        SET["SettingsService<br/>animation_speed_scale / reduce_motion"]
    end

    subgraph Interaction["scripts/interaction"]
        ISM["InputStateMachine<br/>set_input_locked(bool)"]
    end

    subgraph Presentation["scripts/presentation"]
        SYNC["PresentationSyncController<br/>批次收集 / 输入锁闭环 / Watchdog"]
        SCHED["BoardAnimationScheduler<br/>阻塞序列/并发编排 / 倍速 / Headless快进"]
        CA["CardAnimator<br/>无状态动效工厂 (返回受控 Tween)"]
        TG["TweenGroup<br/>Tween 与临时 FX 节点生命周期容器"]
        SYNC <--> SCHED
        SCHED --> TG
        SCHED --> CA
        CA -. 可选注入 .-> TG
    end

    subgraph Board["scenes/board & scenes/cards & scenes/components & scenes/ui"]
        BV["BoardView / Presenters (BoardPresenterBase)"]
        CARDS["NumberCardView / EternalCardView / CardSlot / Dialogs"]
        BV --> SCHED
        BV --> TG
        CARDS --> TG
    end

    EV -->|"1. presentation_sync_requested(sync_id, ctx)"| SYNC
    SYNC -->|"2. set_input_locked(true/false)"| ISM
    SYNC -->|"3. sync_batch_dispatched(sync_id, ctx)"| BV
    SYNC -->|"4. complete_presentation_sync(sync_id)"| GE
    SET -.->|"只读查询 + settings_changed"| SCHED
    SET -.->|"只读查询"| TG
```

### 3.3 完整同步握手闭环时序图

#### 场景 A：正常行动后触发阻塞动画（含多段序列：宝石净化 ➔ 星标弹出 ➔ 回合交接/胜利）

```mermaid
sequenceDiagram
    autonumber
    participant ISM as InputStateMachine
    participant Engine as GameEngine
    participant Sync as PresentationSyncController
    participant Sched as BoardAnimationScheduler
    participant Board as BoardView / Presenters

    ISM->>Engine: execute_command(CraftJewelCommand)
    Engine->>Engine: ActionResolver 事务结算 (phase = AWAITING_PRESENTATION)
    Engine-->>Sync: emit presentation_sync_requested(sync_id, ctx)

    alt Headless 自动跳过 或 Scheduler.mode == INSTANT
        Sync-->>Board: emit sync_presentation_instant(sync_id, ctx)
        Board->>Board: 仅同步数据视图 refresh_all() (不播耗时动画)
        Sync->>Engine: complete_presentation_sync(sync_id)
    else 常规 / 倍速 / 测试同步阻塞模式
        Sync->>ISM: set_input_locked(true) [必然先于一切动画派发!]
        Sync->>Sync: _current_sync_id = sync_id, _is_collecting = true
        Sync-->>Board: emit sync_batch_dispatched(sync_id, ctx)
        Board->>Sched: play_sequence(&"craft_and_stars", [宝石飞行步骤, refresh+星标步骤])
        Sched->>Sync: acquire_ticket("craft_and_stars", dynamic_timeout)
        Sync->>Sync: call_deferred(_finalize_collection_window) -> _is_collecting = false
        Note over Sched: 按 SettingsService.animation_speed_scale / reduce_motion 播放
        Sched->>Board: Step 1 命中 on_impact -> 刷新净化神座
        Sched->>Board: Step 2 刷新星轨 -> 若获新星则播放 pop_star
        Sched->>Sync: 所有子步完成 -> 幂等释放 release_ticket(ticket_id)
        Sync->>ISM: set_input_locked(false)
        Sync->>Engine: complete_presentation_sync(sync_id)
        Engine-->>Board: emit turn_started / game_victory
    end
```

#### 场景 B：命令提交前表现过渡（以 `BoardRevivalCoordinator` 复苏飞行为例）

```mermaid
sequenceDiagram
    autonumber
    actor Player as 玩家
    participant Board as BoardRevivalCoordinator
    participant Sync as PresentationSyncController
    participant ISM as InputStateMachine
    participant Sched as BoardAnimationScheduler
    participant Engine as GameEngine

    Player->>Board: 点击候选永恒者
    Board->>Sched: play_locked_action(&"revival_flight", builder, submit_cmd)
    Sched->>Sync: lock_id = acquire_pre_command_lock("revival_flight")
    Sync->>ISM: set_input_locked(true) [立即锁死，杜绝连点双飞!]
    Sched->>Sched: 播放永恒者飞往神座 (0.42s / 速率缩放 / 或 headless 瞬时)
    Sched->>Board: 飞行结束 -> 回调 submit_cmd
    Board->>Engine: execute_command(ChooseRevivalEternalCommand)
    Sched->>Sync: release_pre_command_lock(lock_id)
    Note over Sync,ISM: 若 execute_command 进入 AWAITING_PRESENTATION，输入锁平滑保持为 true；否则立即解锁为 false！
```

#### 场景 C：异常中断 / 切屏 / 重开（`force_flush` 与销毁防泄漏）

1. `Main._clear_screens()` 或 `BoardView._exit_tree()` 触发时，按严格顺序清理：
   - 第一步：调用 `board_view.anim_scheduler.cancel_all()`（立即 `kill()` 全部运行中的 Class A Tween，**并 `queue_free()` 全部追踪中的临时 FX 节点如 `FlyingJewelPurifyFX` 与 `flying_card`**，且不触发已失效节点的 `on_complete` 业务回调）；
   - 第二步：调用 `presentation_sync.force_flush()`（清空票据与预提交锁、解除 `InputStateMachine` 输入锁，若引擎仍处于挂起态则推进 `complete_presentation_sync(flush_sync_id)`）；
   - 第三步：调用各 Presenter 的 `dispose()`（自动清理各自的 `TweenGroup`）与各子节点 `_exit_tree()`（清理 Class B `TweenGroup`）。

---

## 4. 核心类与 GDScript 接口契约

### 4.1 `TweenGroup`（`res://scripts/presentation/TweenGroup.gd`）

- **定位**：轻量级 Tween 与临时特效节点生命周期管理器，供所有 `Control` 组件、`Dialog`、`Presenter` 内聚持有。
- **继承**：`class_name TweenGroup extends RefCounted`（纯工具容器，允许持有 `Tween` 弱/强引用并在清理时 `kill()`）。

```gdscript
class_name TweenGroup
extends RefCounted

## 已注册的活跃 Tween 映射: tag(StringName) -> Array[Tween]
var _tagged_tweens: Dictionary = {}
## 匿名 Tween 列表
var _anonymous_tweens: Array[Tween] = []
## 关联的临时特效节点（如飞行的宝石/幻影卡牌），kill_all 时一并安全释放
var _tracked_fx_nodes: Array[Node] = []
## 局部速率倍率覆盖（< 0.0 表示跟随全局 SettingsService）
var _speed_scale_override: float = -1.0
## 局部减弱动效覆盖（null 表示跟随全局 SettingsService）
var _reduce_motion_override: Variant = null

## 创建并追踪一个绑定到 host 的 Tween。
## - replace_existing == true 且 tag != &"" 时，先 kill 同名旧 Tween（替代手写 if tw and tw.is_valid(): tw.kill()）。
## - 自动应用有效播放倍率（SettingsService.animation_speed_scale 或覆盖值）。
## - 若 host 无效或未入树返回 null（调用方无需崩溃）。
func create_tween(
	host: Node,
	tag: StringName = &"",
	replace_existing: bool = true,
	ignore_speed_scale: bool = false
) -> Tween

## 接管外部（如 CardAnimator）创建的 Tween，纳入生命周期管理
func track_tween(tween: Tween, tag: StringName = &"", replace_existing: bool = true) -> Tween

## 注册临时生成的 FX 节点（kill_all 时自动 queue_free）
func track_fx_node(node: Node) -> void

## 立即中止并清理指定 tag 的全部 Tween
func kill_tag(tag: StringName) -> void

## 中止并清理全部已追踪的 Tween 与临时 FX 节点（用于 _exit_tree / dispose / cancel_all）
## 注意：Godot Tween.kill() 本身不会触发后续 tween_callback 与 finished 信号，天然杜绝销毁后悬空回调。
func kill_all() -> void

## 清理已失效（!is_valid() 或 !is_running()）的条目并统计当前活跃 Tween 数量（供测试断言零泄漏）
func get_active_count() -> int

## 查询当前生效的速率倍率（安全查询 /root/SettingsService，无 Autoload 回退 1.0）
func get_effective_speed_scale() -> float

## 查询当前是否启用减弱动效（安全查询 /root/SettingsService，无 Autoload 回退 false）
func is_reduce_motion() -> bool

## 测试/调度器注入覆盖接口
func set_overrides(speed_scale: float = -1.0, reduce_motion: Variant = null) -> void
```

> **核心防呆细节**：
> 1. 在 `create_tween` 中，若未调用 `tween.bind_node(host)` 时宿主在外部被释放仍可能游离，因此 **`TweenGroup.create_tween(host)` 内部强制调用 `tw.bind_node(host)`**；同时在宿主 `_exit_tree()` 中显式调用 `_tween_group.kill_all()` 实现双保险。
> 2. **安全读取 `SettingsService` 方式**：由于 `TweenGroup` 是 `RefCounted`，通过 `Engine.get_main_loop()` 安全获取 `SceneTree`，再 `tree.root.get_node_or_null("SettingsService")`（或先检测 `Engine.get_main_loop() is SceneTree`），**绝不**在 `scripts/core/` 中使用，且在无 Autoload 时稳健回退 `(1.0, false)`。
> 3. `SettingsService.animation_speed_scale` 支持 `0.5 ~ 3.0`；通过 `tw.set_speed_scale(scale)` 应用倍率时，应同时确保**Watchdog 超时同步感知该倍率**（见 4.3 节）。

---

### 4.2 `BoardAnimationScheduler`（`res://scripts/presentation/BoardAnimationScheduler.gd`）

- **定位**：牌桌级阻塞动画统一调度器，负责协调序列编排、并发屏障、`PresentationSyncController` 票据自动托管、Headless 快路径与测试确定性控制。
- **继承**：`class_name BoardAnimationScheduler extends Node`（随 `BoardView` 或 `Main` 挂载于场景树，随 `_exit_tree()` 自动清理）。

#### 枚举与信号

```gdscript
class_name BoardAnimationScheduler
extends Node

enum PlaybackMode {
	NORMAL,       ## 常规实时播放（受 SettingsService.animation_speed_scale 与 reduce_motion 调节）
	FAST_FORWARD, ## 高倍速快进（默认 20x，用于 UI 验证/QA 加速回放，仍经过 Tween 帧推进与真实信号流）
	INSTANT       ## 零等待瞬时完成（headless 默认跳过或极端测试加速，立即触发语义回调并释放票据）
}

signal task_started(task_id: int, tag: StringName)
signal task_finished(task_id: int, tag: StringName, cancelled: bool)
signal all_blocking_finished()
```

#### 核心成员变量与方法契约

```gdscript
## 关联的同步控制器（允许为 null，此时退化为纯表现调度而不申请屏障票据）
var sync_controller: PresentationSyncController = null
## 内部管理的全部动画与 FX 生命周期组
var _tween_group: TweenGroup = TweenGroup.new()
## 当前播放模式
var playback_mode: PlaybackMode = PlaybackMode.NORMAL
## 快进模式下的倍速因子
@export var fast_forward_scale: float = 20.0
## 无绑定具体宿主节点时的默认宿主（通常为 BoardView）
var _default_host: Node = null

## 装配同步控制器与默认宿主，并安全连接 /root/SettingsService.settings_changed
func setup(p_sync_controller: PresentationSyncController, p_default_host: Node) -> void

## 设置播放模式（测试可通过此接口切换 FAST_FORWARD / INSTANT）
func set_playback_mode(mode: PlaybackMode) -> void

## 便捷测试接口：开启或关闭确定性快进模式
func set_deterministic_fast_forward(enabled: bool, scale: float = 20.0) -> void

## 1. 调度单个回合阻塞动画（Class A）
## - builder 签名: func(ctx: Dictionary) -> Tween
##   或简化签名: func(group: TweenGroup, host: Node, done: Callable) -> void
##   （具体约定见下方 TaskContext 契约）
## - 自动向 sync_controller 申请 ticket（超时自动按有效速率倍率缩放），并在完成/异常/取消时保证幂等释放恰好一次。
## - 返回 task_id (> 0)。
func play_blocking(
	tag: StringName,
	runner: Callable,
	base_timeout_sec: float = 3.0,
	on_complete: Callable = Callable()
) -> int

## 2. 串行序列编排：前一步完成后再执行下一步，全程持有单一总同步票据，彻底杜绝交接竞态
## - steps: Array[Callable]，每个 step 签名: func(step_done: Callable, task_ctx: Dictionary) -> void
##   （step 内部可启动 CardAnimator 并将返回的 Tween 交给 task_ctx.group 管理，结束时调用 step_done.call()）
func play_sequence(
	tag: StringName,
	steps: Array[Callable],
	base_timeout_sec: float = 4.0,
	on_complete: Callable = Callable()
) -> int

## 3. 并行屏障编排：同时启动多个分支动画，全部完成后统一释放总同步票据与触发 on_complete
func play_parallel(
	tag: StringName,
	branches: Array[Callable],
	base_timeout_sec: float = 4.0,
	on_complete: Callable = Callable()
) -> int

## 4. 命令提交前锁定动画（如永恒者复苏起飞）：
## - 在命令尚未提交至 GameEngine 前先申请 pre_command_lock 锁定 InputStateMachine；
## - runner 播完后执行 submit_action_cb（提交命令）；
## - 随后自动释放 pre_command_lock（若命令触发了 AWAITING_PRESENTATION，同步器接管锁定无缝延续）。
func play_locked_action(
	tag: StringName,
	runner: Callable,
	submit_action_cb: Callable,
	base_timeout_sec: float = 2.0
) -> int

## 注册临时 FX 节点到当前调度器托管池（随 cancel_all 或 _exit_tree 自动释放）
func track_fx_node(node: Node) -> void

## 立即中止全部运行中动画、销毁托管 FX 节点并幂等清理任务状态（供 force_flush / 切屏 / 销毁调用）
func cancel_all() -> void

## 查询接口（供单元测试/QA 断言）
func is_busy() -> bool
func get_active_blocking_count() -> int
func get_active_tween_count() -> int
func get_effective_speed_scale() -> float
func is_reduce_motion() -> bool
```

#### `task_ctx: Dictionary`（`runner` / `step` 回调上下文）

为避免强耦合，每个调度步骤接收只读工具上下文 `task_ctx`：
- `task_id: int`
- `tag: StringName`
- `group: TweenGroup`（已同步好 `playback_mode` 与 `SettingsService` 倍率）
- `host: Node`（`_default_host`）
- `instant: bool`（若为 `true` 表示当前处于 `INSTANT` 或 headless 自动跳过模式，step 可跳过创建 Tween 直接执行终态逻辑并调用 `step_done`）
- `reduce_motion: bool`
- `speed_scale: float`

> **关键防泄漏与幂等保证**：
> - `play_blocking` / `play_sequence` / `play_parallel` 内部为每个 `task_id` 维护 `var settled: bool = false` 与安全包装的 `step_done` 回调。
> - 若在动画进行中 `cancel_all()` 被调用，则将任务标记为 `cancelled = true`，`kill_all()` 中止全部关联 `Tween` 与 FX 节点，**跳过业务 `on_complete`（防止已销毁棋盘执行 `refresh_all()`）**，仅安全释放已持有的 `ticket_id` / `pre_command_lock` 并发射 `task_finished(task_id, tag, true)`；当阻塞任务归零时发射 `all_blocking_finished()`。

---

### 4.3 `PresentationSyncController` 同步握手增强契约

文件路径：`res://scripts/presentation/PresentationSyncController.gd`

在 **100% 保留既有公开属性、信号与方法**（`max_batch_timeout_sec`、`auto_skip_in_headless`、`setup`、`acquire_ticket`、`release_ticket`、`force_flush`、`is_busy`、`get_active_ticket_count`、`should_auto_skip`）的基础上，新增以下闭环能力：

1. **新增信号（消除信号连接顺序依赖）**：
   ```gdscript
   ## 在锁输入与开启批次收集窗口 **之后** 发射，供 BoardView / BoardAnimationScheduler 唯一安全响应常规同步动画
   signal sync_batch_dispatched(sync_id: int, context: Dictionary)
   ## 在 Headless 自动跳过或瞬间模式下发射，供视图仅做无动画数据态同步（若需要）
   signal sync_batch_skipped(sync_id: int, context: Dictionary)
   ```
   - **执行顺序绝对确定**：当 `ev.presentation_sync_requested(sync_id, context)` 到达 `_on_presentation_sync_requested` 时：
     1. 若 `should_auto_skip()` 为 `true`：清理残余票据 ➔ `sync_batch_skipped.emit(sync_id, context)` ➔ 立即 `engine.complete_presentation_sync(sync_id)`；
     2. 否则：
        - 合并同帧预登记票据 ➔ 设置 `_current_sync_id = sync_id`、`_is_collecting = true`、`_batch_elapsed_sec = 0.0`；
        - **先调用 `_update_input_lock()`（将 `InputStateMachine.is_input_locked` 设为 `true`）**；
        - 发射 `sync_batch_started.emit(sync_id)`；
        - 发射 **`sync_batch_dispatched.emit(sync_id, context)`**（此时输入已锁定、`_current_sync_id` 已就绪、收集窗口已打开，不存在任何连接顺序竞态！）；
        - 帧末 `call_deferred("_finalize_collection_window", sync_id)`：若无任何票据，则立即 `_finish_current_batch(false)`。
   - **向后兼容**：继续保留原有同事务 `pre_ticket`（`bound_sync_id == 0`）逻辑，保证既有测试 `test_qa_task_94_98_sync_and_gem_vfx.gd` 100% PASS。

2. **新增预提交输入锁（`acquire_pre_command_lock` / `release_pre_command_lock`）**：
   ```gdscript
   var _next_pre_lock_id: int = 0
   var _active_pre_locks: Dictionary = {} # lock_id -> tag

   ## 在提交引擎命令前播放前置动画（如复苏入座飞行）时锁定输入
   func acquire_pre_command_lock(tag: String) -> int
   func release_pre_command_lock(lock_id: int) -> void
   ```
   - 统一锁状态计算公式：
     ```gdscript
     var should_lock: bool = (_current_sync_id > 0) or (not _active_pre_locks.is_empty())
     ```
   - 如此实现“预动画起飞锁输入 ➔ 动画结束提交命令（若触发同步批次，`_current_sync_id > 0` 接管锁定）➔ 释放预锁但锁仍保持 `true` ➔ 批次完成统一解锁 `false`”的**零缝隙锁定闭环**！

3. **动态倍率感知超时（防止 `animation_speed_scale < 1.0` 时被误杀）**：
   - 新增辅助方法 `_get_timeout_multiplier() -> float`：安全读取 `SettingsService.animation_speed_scale`（若 `scale < 1.0`，乘数为 `1.0 / maxf(scale, 0.25)`，即 0.5x 慢放时超时窗口自动翻倍，上限 `clampf(..., 1.0, 4.0)`；加速时保持原基础超时作为安全下限）。
   - 单票据超时 `timeout` 与批次 `max_batch_timeout_sec`（默认 `5.0s` ➔ 0.5x 时 `10.0s`）均乘以该乘数。

4. **`BoardAnimationScheduler` 双向绑定与 `force_flush()` 联动清理**：
   - 新增 `var scheduler: BoardAnimationScheduler = null`（或 `set_animation_scheduler(p_scheduler)`）。
   - 调用 `force_flush()` 时：若 `scheduler != null and is_instance_valid(scheduler)`，先调用 `scheduler.cancel_all()` 再清空 `_active_tickets`、`_active_pre_locks`、解除输入锁并推进状态机。

---

### 4.4 `CardAnimator.gd` 升级契约

文件路径：`res://scripts/presentation/CardAnimator.gd`

1. **返回值升级（100% 兼容旧调用）**：
   - 将 `animate_play_card`、`animate_card_snap_to_slot`、`animate_card_spin_180`、`wobble_card`、`animate_illegal_slot_reject`、`animate_river_clear`、`shake_control`、`pop_star`、`animate_seal_door_slam`、`animate_terrain_card_flip`、`animate_terrain_highlight`、`animate_jewel_fly_and_purify` 的返回类型从 `void` 改为 `Tween`（安全降级未入树时返回 `null`）。
   - GDScript 允许忽略返回值，**所有既有 63 个脚本与测试的调用代码无需任何修改即可直接通过**。

2. **新增末尾可选参数（或统一配置读取）**：
   - 为各方法末尾追加可选参数：`p_group: TweenGroup = null, p_speed_scale: float = -1.0, p_reduce_motion: Variant = null`。
   - 当参数缺省时，自动通过 `TweenGroup` 的静态工具安全读取 `SettingsService` 默认倍率与 `reduce_motion`；若传入 `p_group`，则使用 `p_group.create_tween(...)` 创建（或 `p_group.track_tween(...)`）并将临时 FX 节点（如 `jewel_fx`）通过 `p_group.track_fx_node(jewel_fx)` 纳入托管。

3. **内部游离 Tween 彻底收敛**：
   - **`animate_river_clear`**：删除独立的 `var seq: Tween = tree.create_tween()`，改在同一个 `tween` 上使用 `tween.chain().tween_callback(on_finished)`，避免单次清河产生 2 个独立 Tween；同时绑定至所有有效节点或首个有效节点并检测存活，确保 `on_finished` 必执行。
   - **`animate_seal_door_slam`**：将内嵌的 `shake_control` 并入同一个序列化 `tween`（或记录至同一 `TweenGroup`）。
   - **`animate_jewel_fly_and_purify`**：
     - 内部子动画 `flash_tw`（翡翠爆光）与 `pulse_tw`（神座弹性确认脉冲）若传入 `p_group`，必须统一通过 `p_group.create_tween(...)` 托管（或直接复用 `target_node` 绑定的受控 Tween），`jewel_fx` 必须调用 `p_group.track_fx_node(jewel_fx)`；
     - `reduce_motion == true` 时：跳过二次贝塞尔长弧线飞行与大幅放大（改为 `~0.08s` 在目标神座位置直接翡翠微光亮起 ➔ 立即触发 `on_impact` ➔ 淡出 ➔ 触发 `on_finished`），**确保 100% 触发 `on_impact`、`jewel_fx.queue_free()` 与 `on_finished`**。
   - **`animate_card_spin_180` & `animate_terrain_card_flip`**：`reduce_motion == true` 时，将 2 段 X 轴缩放翻转缩短为 `0.06s` 柔和透明度微闪（触发 `on_halfway` ➔ 恢复 ➔ 触发 `on_finished`）。

---

### 4.5 `BoardView`、Presenter 与组件微交互收敛规范

#### A. 消除 `BoardView.gd` 中的动画重复与连接竞态

1. **统一星标与净化调度**：
   - `BoardView` 不再直接连接 `ev.presentation_sync_requested`（改由连接 `sync_controller.sync_batch_dispatched`；若未注入 `sync_controller` 的极简测试下，`BoardView` 可保留降级监听 `_on_presentation_sync_requested`，一旦注入 `sync_controller` 则自动断开引擎信号避免双份监听）。
   - 当 `sync_batch_dispatched(sync_id, context)` 触发宝石净化时，由 `BoardAnimationScheduler.play_sequence(&"jewel_purify_sequence", [...])` 顺序编排：
     - **Step 1**：`CardAnimator.animate_jewel_fly_and_purify(...)`（命中 `on_impact` 时更新神座净化态）；
     - **Step 2**：`refresh_all()`（此时同步检查是否有新黄金星点亮；若新星点亮，在同一 `play_sequence` 内接着播放 `CardAnimator.pop_star(...)`，播完后 Step 2 `done()`）；
     - **Sequence 全部完成**：统一释放唯一 `ticket_id`！彻底根除第 1084/1085 行顺序敏感脆弱点，且 `refresh_all()` 在处于活跃 `"jewel_purify_sequence"` 期间不重复另行申请孤立的 `"star_pop"` 票据。
2. **合并 `BoardRevivalCoordinator` 飞行锁**：
   - `BoardRevivalCoordinator.animate_eternal_revival_flight()` 改为通过 `anim_scheduler.play_locked_action(&"revival_flight", ...)` 执行，`flying_card` 注册到 `anim_scheduler.track_fx_node(flying_card)`，确保飞行期间 `InputStateMachine` 锁定、且 `dispose()` / `cancel_all()` 时无悬空回调与残留节点。
3. **收敛 `BoardRiverPresenter` / `BoardTerrainPresenter`**：
   - 河流清空（`on_river_bonus_triggered`）与地形翻牌（`on_terrain_changed`）统一经由 `anim_scheduler.play_blocking(...)` 调度（无 `anim_scheduler` 的极简独立单元测试环境下保留向后兼容降级分支）。

#### B. 全仓 Class B 微交互与循环 Tween 清理清单

在以下全部节点脚本中添加统一的 `var _tween_group: TweenGroup = TweenGroup.new()`（或在 `BoardPresenterBase` 中基类提供），并在 `_exit_tree()`（或 `Presenter._on_dispose()`）调用 `_tween_group.kill_all()`：

| 类别 | 目标脚本列表 | 具体治理要求 |
| :--- | :--- | :--- |
| **Presenter 基类与子类** | `BoardPresenterBase.gd`（#104）及 `BoardHandPresenter.gd`、`BoardFeedbackPresenter.gd`、`BoardSeatPresenter.gd`、`BoardTopBarPresenter.gd`、`BoardRevivalCoordinator.gd`、`BoardRiverPresenter.gd`、`BoardTerrainPresenter.gd` | 基类统一持有 `_tween_group` 并在 `dispose()` 自动 `kill_all()`；`BoardHandPresenter` 的 `_mummy_pulse_tweens` 与 `highlight_drawn_card` 迁入 `_tween_group`；`BoardFeedbackPresenter` 的 `_camp_banner_tween` 与 `pop_tween` 迁入 `_tween_group`。 |
| **卡牌视图** | `NumberCardView.gd`、`EternalCardView.gd`、`AbilityCardView.gd` | 全部悬停/选中/净化闪烁/候选脉冲/翻面 Tween 迁入 `_tween_group`，补充 `_exit_tree()` 调用 `kill_all()`；`reduce_motion == true` 时关闭 `EternalCardView` 候选/诅咒无限呼吸脉冲（保持静态发光框）。 |
| **棋盘插槽与部件** | `CardSlot.gd`、`PlayerSeatPanel.gd`、`ResourceToken.gd`、`StageAbilitySlot.gd`、`TerrainCardSlot.gd`、`VortexSlot.gd`、`RevivalAreaView.gd` | 消灭 `CardSlot` 匿名 `drop_tween` 与无清理 `pulse_tween` / `_fan_tween`；补充 `_exit_tree()` `kill_all()`；`reduce_motion == true` 时关闭 `pulse_tween` / `arrow_tween` 循环脉动（保持静态高亮边框）。 |
| **全局 UI 与弹窗** | `StageCard.gd`、`TurnHandoverOverlay.gd`、`UniversalHoverTooltip.gd`、`DifficultyDialog.gd`、`GameOverDialog.gd`、`GhostRevealDialog.gd`、`PauseDialog.gd`、`PlayerCountModal.gd`、`StageBriefingDialog.gd`、`StageDetailsPanel.gd`、`VortexInspectDialog.gd` | 全部弹出/淡入/摇晃动画迁入 `_tween_group` 并在 `_exit_tree()` 调用 `kill_all()`；响应 `SettingsService.animation_speed_scale` 与 `reduce_motion`（`reduce_motion == true` 时弹窗直接以最终态显示或 `0.05s` 微淡入）。 |

---

## 5. Headless 测试友好模式与确定性设计

为满足本地快速跑测、CI `--headless` 门禁与同步阻塞专项测试的不同诉求，系统提供**三级正交控制模式**：

| 运行模式 | 触发条件 | `PresentationSyncController` 行为 | `BoardAnimationScheduler` / `TweenGroup` 行为 | 适用场景 |
| :--- | :--- | :--- | :--- | :--- |
| **1. 纯 Core 同步模式** | `engine.require_presentation_sync == false`（默认） | 不激活阻塞屏障 | 不参与 Core 推进 | `--suite=core`、AI/蒙特卡洛模拟、模糊不变量测试 |
| **2. Headless UI 零等待快路径** | `DisplayServer.get_name() == "headless"` 且 `auto_skip_in_headless == true`（默认） | 收到 `presentation_sync_requested` 后发 `sync_batch_skipped` 并当帧同步 `complete_presentation_sync(sync_id)` | `play_blocking` / `play_sequence` / `play_locked_action` 走 `instant = true` 路径：不创建耗时 Tween，同步刷新数据状态并立即执行 `on_impact`/`on_finished` | 全量 `--suite=ui`、`--suite=bugfix`、`--suite=qa` 常规回归（秒级通关） |
| **3. 同步验证确定性快进模式** | 测试显式设 `auto_skip_in_headless = false` | 真实进入 `AWAITING_PRESENTATION`、锁定输入、等待票据或 Watchdog | 支持两种精细控制：<br>① 默认 `NORMAL`（真实 Tween 计时，可断言 `is_busy() == true`）；<br>② 调用 `scheduler.set_deterministic_fast_forward(true, 20.0)` 或 `SettingsService.set_animation_speed_scale(3.0)` 加速动画，并可 `await scheduler.all_blocking_finished` / `await sync_controller.sync_batch_finished` | 专测异步阻塞、输入锁定、Watchdog 超时、多段动画序列、切屏防泄漏 |

> **关键测试友好契约**：
> 1. 严禁在 `BoardAnimationScheduler` 中使用无限死循环或依赖系统墙钟（`Time.get_ticks_msec()`）计算动画进度，必须完全基于 Godot `SceneTree` `Tween` 与 `_process(delta)`，以便 headless 下每帧推进确定可测；
> 2. 在 `INSTANT` 或 `auto_skip_in_headless == true` 路径下，**即使跳过等待时间，所有数据副作用回调（如 `on_halfway`、`on_impact`、`clear_deferred_purify_visual`、`submit_action_cb`）也必须同步顺序触发**，不得因为跳过动画而遗漏状态刷新！

---

## 6. 建议拆单与实施路线（供 Coordinator 评估）

建议全部由 **`ui_dev_agent`** 在独立 worktree 分支中分 3 个渐进阶段实施（每阶段均需跑通 `--suite=ui` 与 `--suite=qa` 确认无回归）：

1. **Stage 1：调度底座与同步握手闭环**
   - 新增 `scripts/presentation/TweenGroup.gd` 与 `scripts/presentation/BoardAnimationScheduler.gd`；
   - 升级 `PresentationSyncController.gd`（增加 `sync_batch_dispatched` / `sync_batch_skipped`、`acquire_pre_command_lock` / `release_pre_command_lock`、速率感知超时缩放、联动 `scheduler.cancel_all()`）；
   - 在 `Main.gd` / `BoardView.gd` 注入 `BoardAnimationScheduler`（并兼顾不经 `Main` 直接实例化 `BoardView` 场景的自洽初始化）；
   - 对接 `SettingsService` 安全查询。
2. **Stage 2：`CardAnimator` 与 Class A 回合阻塞动画迁移**
   - 升级 `CardAnimator.gd` 返回受控 `Tween`、合并 `animate_river_clear` 双 Tween、托管 `animate_jewel_fly_and_purify` 内部子 Tween 与 `FlyingJewelPurifyFX`、接入 `speed_scale` / `reduce_motion`；
   - 将 `BoardView` / `BoardRevivalCoordinator` / `BoardRiverPresenter` / `BoardTerrainPresenter` / `BoardTopBarPresenter` 的 6 类阻塞动画全部迁入 `BoardAnimationScheduler`（含 `play_sequence` 宝石净化+星标串联、`play_locked_action` 复苏飞行锁定）。
3. **Stage 3：Class B 微交互 Tween 全仓清理与专项自动化测试**
   - 为 `BoardPresenterBase`（若 `#104` 已合入）及全部卡牌视图、槽位、组件、弹窗接入 `TweenGroup` 与 `_exit_tree()` `kill_all()`，完成 `reduce_motion` 循环脉冲屏蔽；
   - 编写 `tests/ui/test_task_111_animation_scheduler.gd`（或由 QA 在 `tests/qa/` 补充打压），跑通全量四套件确认零泄漏、零退化。

---

## 7. 可测验收标准 (Acceptance Criteria)

### AC-1：游离 Tween 零泄漏与节点销毁安全
- **判定条件**：
  1. 静态扫描 `scenes/` 与 `scripts/presentation/`，除 `TweenGroup.gd`、`BoardAnimationScheduler.gd`、`CardAnimator.gd` 外，其余业务节点与 Presenter **不再直接裸调 `create_tween()` / `get_tree().create_tween()`**（全部通过 `TweenGroup` 或 `BoardAnimationScheduler` 创建与托管）；
  2. 实例化 `BoardView` 并触发全部阻塞动画与循环高亮（宝石净化飞行、河流清空、地形翻牌、复苏飞行、营地脉冲、槽位脉冲）后，在动画中途立即调用 `scheduler.cancel_all()` + `queue_free()`（以及 `Main` 连续重开对局 5 次），不产生任何 Godot Tween 报错、残留 `FlyingJewelPurifyFX` / `flying_card` 节点或已释放对象回调报错，`scheduler.get_active_tween_count() == 0` 且各存活组件 `TweenGroup.get_active_count() == 0`。

### AC-2：同步握手与输入锁零缝隙闭环
- **判定条件**：
  1. 在 `auto_skip_in_headless = false` 模式下执行触发“宝石净化 + 点亮第 4 颗星胜利”的 `CraftJewelCommand`：
     - `sync_batch_dispatched` 触发瞬间，`InputStateMachine.is_input_locked` **已为 `true`**；
     - 在宝石飞行及后续星标弹出序列尚未完全结束前，`engine.is_awaiting_presentation() == true`，`GameOverDialog.visible == false`；
     - 序列全部完成后，票据释放、`is_input_locked` 恢复 `false`、`GameOverDialog` 正确弹出；
  2. 点击 `BoardRevivalCoordinator` 候选永恒者触发复苏飞行时，飞行期间 `InputStateMachine.is_input_locked == true`（尝试再次点击另一候选或点击操作按钮被拦截），飞行结束提交命令并完成同步后恢复 `false`。

### AC-3：`SettingsService` 倍速与减弱动效联动
- **判定条件**：
  1. 通过隔离测试配置设置 `SettingsService.set_animation_speed_scale(2.0)`，实测阻塞动画播放耗时约为默认 `1.0x` 的一半；设置 `0.5`（慢速）时，`PresentationSyncController` 动态延长票据/批次超时阈值，**不触发** Watchdog 误超时；
  2. 设置 `SettingsService.set_reduce_motion(true)` 后：
     - 无限循环脉冲动画（槽位合法脉动、诅咒红光呼吸、营地横幅脉动）不启动或自动停止；
     - `CardAnimator.animate_jewel_fly_and_purify` / `animate_terrain_card_flip` / `animate_card_spin_180` 在大幅缩短时长的同时，**`on_halfway`、`on_impact`、`on_finished` 回调仍 100% 触发，且 `jewel_fx` 正常释放**；
  3. 在脱离 `SettingsService` Autoload 的极简实例化测试中，全部组件安全回退默认值（`speed_scale = 1.0`, `reduce_motion = false`），无空指针报错。

### AC-4：异常防死锁与幂等性保障
- **判定条件**：
  1. 模拟阻塞动画步骤永不回调 `step_done`，Watchdog 超时后 `PresentationSyncController` 与 `BoardAnimationScheduler` 同步清理残留票据、中止卡死 Tween、解除 `is_input_locked` 并推进 `GameEngine`，后续回合可继续正常操作；
  2. 重复调用 `force_flush()` 或重复释放同一 `ticket_id` 保持幂等安全，不重复推进回合。

### AC-5：Headless 测试友好模式与全量零回归
- **判定条件**：
  1. `auto_skip_in_headless == true`（默认）模式下，执行全量 `run_all_tests.gd`（`core`、`ui`、`bugfix`、`qa` 四大套件），**100% PASS**，总耗时无退化；
  2. 开启 `scheduler.set_deterministic_fast_forward(true, 20.0)` 且 `auto_skip_in_headless = false` 时，可通过 `await scheduler.all_blocking_finished` 确定性等待阻塞动画收尾，耗时远低于实时等待；
  3. 静态门禁检查 `scripts/core/**` 对 `Node`、`Tween`、`SettingsService`、`BoardAnimationScheduler`、`TweenGroup` 保持 **0 引用**。

---

## 8. `ADMIN-无需验收` 评估结论

- **评估建议**：**建议申请挂载 `ADMIN-无需验收`**（前提是默认配置 `animation_speed_scale = 1.0`、`reduce_motion = false` 下实机体验等价不变）。
- **评估依据**：
  1. 对照 [Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md) 第四章，本任务属于**纯表现层底层调度与防泄漏架构重构**，不新增玩家可见设置界面入口、不改动玩法规则与数值、不改变默认动画时长、轨迹与像素布局；
  2. 既有同步阻塞与交互手感在默认配置下保持 100% 等价，且通过自动化测试全量覆盖验证。
- **例外触发条件（必须转入 `05 产品验收` 的情况）**：
  - 若开发期间在 UI 中新增了玩家可见的“动画倍速 / 减弱动效”设置菜单控件；
  - 或因修复 `BoardRevivalCoordinator` 复苏飞行期间输入锁定、调整序列衔接导致实机操作节奏出现玩家可感知的变化，则须由 Coordinator 取消免验并移交 `admin` 实机验收。
