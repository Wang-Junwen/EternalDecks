# 《永恒牌》（Eternal Decks）系统技术架构规约 (Architecture Spec v2.2)

> **版本**：v2.2 (架构重构同期对齐版 — 标注「设计目标 vs 当前现状」，基于 `master @ 3507d4a`)  
> **说明**：为保持现有外部文档链接稳定，保留文件名 `Architecture_Spec_v2.1.md`，正文同步至 `#104`~`#115` 落地后的最新架构现状。  
> **语言与引擎**：Godot 4.4.1+ / 静态强类型 GDScript  
> **核心原则**：规则引擎完全独立于表现层，数据驱动，状态机权威驱动，状态不变量自检，静态门禁防回退。

---

## 一、 领域数据模型层 (Domain Models)

### 1.1 卡牌与领域资源蓝图（设计目标 vs 当前现状）

- **已落地的四大 `Resource` 数据模型与加载器 (`#105`)**：
  - `EternalDefinition` (`res://scripts/core/models/EternalDefinition.gd`) ➔ `res://data/eternals/*.tres`（共 **12** 份）
  - `StageDefinition` (`res://scripts/core/models/StageDefinition.gd`) ➔ `res://data/stages/*.tres`（共 **6** 份）
  - `TerrainDefinition` (`res://scripts/core/models/TerrainDefinition.gd`) ➔ `res://data/terrains/*.tres`（共 **10** 份）
  - `RecipeDefinition` (`res://scripts/core/models/RecipeDefinition.gd`) ➔ `res://data/recipes/*.tres`（共 **8** 份）
  - `ResourceCatalogLoader` (`res://scripts/core/models/ResourceCatalogLoader.gd`)：统一静态目录加载器（继承 `RefCounted`，兼容编辑器 `.tres` 与导出 `.tres.remap`，确定性字典序加载）。
  - `EternalDatabase`（419 行）、`StageDatabase`（103 行）、`TerrainDatabase`（109 行）、`RecipeDatabase`（68 行）均已退化为只读加载与索引门面。
- **卡牌蓝图与运行时实例**：
  - **`CardDefinition.gd` (extends Resource)**：定义只读卡牌蓝图属性（`card_id: StringName`, `card_type: int`, `number_value: int`, `primary_color: int`, `secondary_color: int`, `rarity: int`, `ability_id: StringName`, `description: String`）。
    - **当前现状**：普通数字牌与能力牌当前仍由 `CardFactory.gd` + `res://data/cards_spec.json` 驱动；`TooltipData.gd`（675 行）仍保留部分脚本内静态悬浮提示拼装逻辑。
    - **设计目标**：后续将全部 `CardDefinition` 数据迁出至 `res://data/cards/*.tres`，并进一步外置 `TooltipData` 文案。
  - **`CardInstance.gd` (extends RefCounted)**：运行时动态生成，分配全局唯一整型 `instance_id`，包含 `definition: CardDefinition`、`owner_seat_id: int`、`current_zone: int`、`slot_coord: Vector2i`、`is_face_down: bool`、`modifiers: Array[CardModifier]`。

### 1.2 权威全局卡牌注册表与 CardZones 不变量
- **当前现状**：`GameState.gd` 第 54 行声明为无参字典以兼容 GDScript 嵌套泛型与序列化兼容：
  ```gdscript
  var card_instances: Dictionary = {}
  ```
- **设计目标（类型契约语义）**：键固定为 `int`（`instance_id`），值固定为 `CardInstance`（即语义上的 `Dictionary[int, CardInstance]`），由运行期校验与注释严格约束。
- **核心状态不变量 (State Invariant)**：
  > 在任意合法状态下，任意激活的 `instance_id` **必须且只能**存在于一个容器区域中（`PLAYER_DECK`, `PLAYER_HAND`, `FIELD`, `RIVER`, `VORTEX`, `ETERNAL_POOL`, `STAGE_ZONE`）。  
  > 任何容器不保存卡牌对象本身，只保存 `Array[int]`（存储 `instance_id`），由 `CardZones.gd`（180 行）配合 `ZoneMoveArgs` 统一调度流转。

### 1.3 跨模块强类型数据契约 (`#106`)
为彻底替代历史跨模块边界的松散 `Dictionary` 约定，项目已落地 6 大强类型契约类：

| 契约类名 | 脚本路径 | 所在层级 | 核心边界职责 |
| :--- | :--- | :--- | :--- |
| **`SeatConfig`** | `scripts/core/models/SeatConfig.gd` | Core Models | 封装席位编号、名称、手牌上限、主/副花色与魔像归属配置，替代 `seat_configs` 字典。 |
| **`SlotRef`** | `scripts/core/models/SlotRef.gd` | Core Models | 槽位引用值对象，内置 `TargetKind` 枚举（`FIELD / RIVER / STAGE_ZONE / VORTEX`），统一 `legal_slots` 与交互高亮定位。 |
| **`ZoneMoveArgs`** | `scripts/core/zones/ZoneMoveArgs.gd` | Core Zones | 封装区域迁移附加参数（目标席位、槽位坐标、正反面等），规范 `CardZones` 移动入口。 |
| **`StateChangeContext`** | `scripts/interaction/StateChangeContext.gd` | Interaction | 封装 `InputStateMachine.state_changed` 信号携带的 5 大模式状态上下文。 |
| **`SettlementContext`** | `scripts/presentation/SettlementContext.gd` | Presentation | 承载对局胜负结算全量上下文（关卡、回合数、模式、评级等），与底层规则解耦。 |
| **`MatchSnapshot`** | `scripts/core/models/MatchSnapshot.gd` | Core Models | 对局中盘权威可序列化状态快照（含 64 位 RNG 十六进制状态与 `state_checksum` 状态哈希校验）。 |

---

## 二、 规则与状态执行引擎 (Game Engine Core)

```mermaid
flowchart LR
    GameEngine["GameEngine<br/>(503行 · 命令门面 & 同步握手)"] --> TurnManager["TurnLifecycleManager<br/>(278行 · 回合流转控制)"]
    TurnManager --> RuleEngine["RuleEngine<br/>(734行 · 组合校验 & get_legal_actions)"]
    RuleEngine --> ActionTx["ActionTransaction<br/>(状态原子快照)"]
    ActionTx --> ActionResolver["ActionResolver<br/>(503行 · 事务调度)"]
    ActionResolver --> Resolvers["5 大专用 Resolvers<br/>(Play / Jewel / Give / Ability / Insight)"]
    Resolvers --> GameState["权威 GameState<br/>(825行 · 卡牌/区域/FieldState/资源)"]
    Resolvers --> EventQueue["EventQueue<br/>(被动连锁触发)"]
    EventQueue --> ObjectiveTracker["ObjectiveTracker<br/>(星星/钥匙与胜负仲裁)"]
```

### 2.1 组合式规则校验器与 5 大专用 Resolver
- **`RuleEngine.gd`（734 行）**：提供基础单项校验与终极决策支持 `get_legal_actions(state: GameState, seat_id: int) -> Array[GameCommand]`，既服务 UI 合法性高亮，也作为 `TurnLifecycleManager` 判定“无牌可出/无法行动导致全队失败”的唯一依据。
- **5 大专用 Resolver**（位于 `scripts/core/engine/resolvers/`）：
  - `PlayResolver.gd`：数字牌/能力牌落位场域、河流与关卡收集区；
  - `JewelResolver.gd`：宝石工坊 8 大配方合成与永恒者净化；
  - `GiveResolver.gd`：消耗心心传牌与目标席位手牌交付；
  - `AbilityResolver.gd`：全部特殊能力卡（美杜莎、克拉肯、木乃伊、幽灵、女巫、骷髅等）效果解算；
  - `InsightResolver.gd`：洞察免费抽牌解算。
- **场域行封锁权威态原则 (`#115`)**：`FieldState.row_sealed` 是行封锁（第 4 轮封门）的唯一权威态，决定对应行保持持续暗灰且不可交互；UI 高亮与清除高亮仅处理可交互差量叠加态，严禁越权覆写已封锁行的禁用态与暗灰外观。

### 2.2 回合生命周期时序与表现同步握手
1. **Turn Start**：`TurnLifecycleManager` 检查席位合法性并调用 `RuleEngine.get_legal_actions()`，无合法行动即刻触发全队失败。
2. **Player Action Phase**：等待表现层通过 `GameEngine.execute_command(cmd)` 提交强类型 `GameCommand`（含 `PlayCardCommand`、`CraftJewelCommand`、`GiveCardCommand`、`UseInsightCommand`、`ChooseRevivalEternalCommand`、`PlayCampRewardCommand`、`MummyDrawStepCommand`、`EndGhostDiscussionCommand`）。
3. **Transaction Execution & Sync Handshake**：`ActionResolver` 在 `ActionTransaction` 事务包裹下分发至 5 大 Resolver 执行，触发 `EventQueue` 连锁。`GameEngine.gd`（503 行）内置表现同步握手（`require_presentation_sync` / `complete_presentation_sync(sync_id)`），配合 `PresentationSyncController` 实现播完阻塞级动画后再推进下一阶段（Headless 模式零阻塞直通）。
4. **Victory Check & Replenish & Turn Advance**：`ObjectiveTracker` 校验胜负条件，补牌并推进席位。

---

## 三、 持久性、存档与确定性回放 (Persistence & Replay) (`#109`)

- **统一伪随机与 64 位状态保留**：
  - 核心引擎使用独立 `RandomNumberGenerator` 实例（`state.set_seed()`），并通过 `MatchSnapshot` 显式保存 64 位 `rng_seed` / `rng_seed_hex` 与 `rng_state` / `rng_state_hex`，杜绝 JSON 浮点精度丢失。
- **已落地的 `SaveData` v2 与回放体系**：
  - **`SaveData.gd`（215 行，`extends Resource`）**：
    - `schema_version: int = 2`（由 `SaveSchemaMigrator.gd`（726 行）负责 v1 ➔ v2 兼容迁移）；
    - `save_kind: SaveKind`（`CAMPAIGN_ONLY = 0`、`MID_MATCH = 1`、`REPLAY_ARCHIVE = 2`）；
    - 核心字段：`saved_at_unix`、`stage_id`、`rng_seed` / `rng_seed_hex`、`rng_state` / `rng_state_hex`、`current_seat_id`、`turn_count`、`stars_collected`、`active_curses`、`match_snapshot: MatchSnapshot`、`replay_log: ReplayLog`、`campaign_data: Dictionary`。
  - **状态快照与哈希校验 (`GameState.gd`)**：
    - `to_save() -> MatchSnapshot`、`from_save(snapshot: MatchSnapshot) -> ValidationResult`、`compute_state_hash() -> String`（SHA-256 确定性状态摘要）。
  - **确定性回放链路**：
    - `ReplayLog.gd`（96 行）+ `ReplayActionRecord.gd`（210 行）+ `ReplayRunner.gd`（352 行），保证 **「同种子 + 同命令序列 ⇒ 同终局哈希」**。

---

## 四、 全局服务层 (Autoload) 与单向依赖边界 (`#107`)

已在 `project.godot` `[autoload]` 段注册三大纯服务 `Node`（位于 `res://scripts/services/`，**严禁声明 `class_name`**，防止遮蔽全局 Autoload 单例名）：

| Autoload 单例名 | 脚本路径 | 核心职责 |
| :--- | :--- | :--- |
| **`SaveService`** | `scripts/services/SaveService.gd`（188 行） | 战役进度、中盘断点续局 (`SaveData` v2) 与回放归档的 `.tres` / `.json` 持久化读写与迁移。 |
| **`SettingsService`** | `scripts/services/SettingsService.gd`（182 行） | 全局设置（动画倍率 `animation_speed_scale`、减弱动效 `reduce_motion`、语言偏好等）与 `settings_changed` 信号。 |
| **`GameSession`** | `scripts/services/GameSession.gd`（159 行） | 管理当前 `StageRunConfig`、`GameEngine`、`CampaignProgress` 与局间切换上下文。 |

- **过渡外观兼容**：`scripts/core/SceneRouter.gd`（146 行）已标记 `@deprecated`，保留纯 `RefCounted` 过渡外观供存量测试使用，严禁在其中引用任何 `Node` 或 Autoload。
- **单向依赖铁律**：表现层与 `Main` 读取 Autoload 服务；`scripts/core/**` 保持对 Autoload（`GameSession / SaveService / SettingsService / /root/`）与表现层（`Node / Control / scenes/` / `res://scenes/`）**0 引用**，使所有核心逻辑可独立无头实例化单测。

---

## 五、 表现层、主题本地化、动画调度与交互状态机 (`#104` / `#108` / `#110` / `#111` / `#114`)

### 5.1 `BoardView` 薄外观与 9 大 Presenter 契约 (`#104`)
- `scenes/board/BoardView.gd` 已由 1335 行瘦身为 **399 行**（达成 `≤ 400 行` 目标），仅保留节点引用映射（`%UniqueName`）、同步桥接与事件广播。
- 9 大业务 Presenter 统一继承 `BoardPresenterBase`（`scenes/board/presenters/BoardPresenterBase.gd`），严格遵循 `setup(refs: Dictionary)`、`render(state: GameState)`、`dispose()` 生命周期契约，且**严禁 Presenter 间互相引用**（一律经信号向 `BoardView` 上报）：
  1. `BoardTopBarPresenter`（顶部栏、星星/钥匙目标进度、回合数）
  2. `BoardSeatPresenter`（魔像席位面板、心心与资源托盘、#114 传牌模式四态互斥高亮）
  3. `BoardFeedbackPresenter`（规则反馈条与引导播报）
  4. `BoardInputRouter`（UI 点击/拖拽事件路由至状态机）
  5. `BoardHandPresenter`（手牌渲染、排序与选中态）
  6. `BoardRiverPresenter`（生命之河槽位与 R 牌叠放）
  7. `BoardTerrainPresenter`（3 行地形卡槽、封门暗灰态与营地引导）
  8. `BoardWorkshopPresenter`（宝石工坊 2×4 配方网格与制作确认）
  9. `BoardRevivalCoordinator`（永恒者复活选牌与殿堂协调）

### 5.2 状态对象化交互状态机 (`#108`)
- `scripts/interaction/InputStateMachine.gd` 已由 953 行瘦身为 **381 行**，对 UI 暴露的信号签名保持兼容并传递强类型 `StateChangeContext`。
- 内部拆分为独立状态对象与上下文对象（`scripts/interaction/states/`）：
  - **基类与 5 大状态**：`InputStateBase` ➔ `IdleState`、`PlayState`、`CraftState`、`GiveState`、`AbilityTargetState`；
  - **独立上下文对象**：`CraftContext`、`GiveContext`、`AbilityContext`（退出状态即丢弃上下文，彻底杜绝重置遗漏）。

### 5.3 全局 Theme、语义色与本地化 (`#110`)
- 已建立全局主题资源 `assets/theme/main.tres` 与语义色表 `scripts/presentation/ThemeStyles.gd`（597 行），`scenes/**/*.gd` 中硬编码 `Color(` 字面量已从 465 处降至 **27 处**（降幅 **94.2%**）。
- 全量 UI 文案已迁移至 `assets/localization/ui_strings.csv` + `scripts/presentation/LocalizationKeys.gd` + Godot `tr()` 体系。

### 5.4 动画与 Tween 统一调度 (`#111`)
- 回合阻塞级动画（Class A）由 `BoardAnimationScheduler.gd`（427 行）统一编排（`play_sequence` / `play_parallel` / `play_blocking` / `play_locked_action`），对接 `PresentationSyncController` 票据与 `SettingsService` 倍率/减弱动效。
- 装饰性与临时特效 Tween（Class B）统一纳入 `TweenGroup.gd`（230 行）与 `CardAnimator.gd`（654 行）管理，确保节点销毁与 `dispose()` 时 100% `kill_all()` 零泄漏。

---

## 六、 静态架构门禁与测试边界 (`#112` / `#113`)

- **自动化测试正交分套**：`tests/run_all_tests.gd` 按角色物理隔离为 `tests/core/`、`tests/ui/`、`tests/bugfix/`、`tests/qa/` 与共享底座 `tests/framework/`（含确定性模糊测试 `test_qa_deterministic_fuzzing.gd`）。
- **静态架构门禁与 CI**：`.agents/tools/ci/arch_guard.py` 固化 5 项硬性门禁并接入 `.github/workflows/ci.yml`：
  - **G-01**：`scripts/core/**/*.gd` 对 `Node/Control/scenes/`/Autoload 零引用；
  - **G-02**：全仓 `.gd` 零同名 `preload` 遮蔽全局 `class_name`；
  - **G-03**：`project.godot` `[autoload]` 脚本禁止声明 `class_name`；
  - **G-04**：全仓零孤立 `.uid` 残片；
  - **G-05**：Headless 执行 `tests/run_all_tests.gd -- --suite=core` 100% 通过。
