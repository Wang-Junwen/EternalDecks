# Eternal Decks 架构与设计审视报告（对照游戏开发 / Godot 常用模式）

> 审视日期：2026-11-26　范围：`scripts/`、`scenes/`、`tests/`、`project.godot`、`docs/coordinator/Architecture_Spec_v2.1.md`
> 方法：目录结构、行数统计、关键文件（GameEngine / InputStateMachine / BoardView / Main / EternalDatabase）抽样阅读、静态 grep 统计。
> 局限：未逐文件通读全部源码，也未运行测试。下文"事实"来自实测数据，"推断"已标注，落地前请核实。

---

## 一、总体结论

| 维度 | 评级 | 一句话 |
| :--- | :---: | :--- |
| 逻辑/表现分层 | 🟢 优 | `scripts/core` 全部 `RefCounted`、无 Node/场景依赖，可 headless 测试，是项目最大资产 |
| 命令 + 解算 + 事件模式 | 🟢 优 | Command / Resolver / Transaction / EventQueue 结构清晰，符合回合制卡牌游戏通用做法 |
| 数据驱动 | 🔴 弱 | 卡牌、永恒者、关卡、地形文案全写在 GDScript 常量字典里，项目内仅 4 个 `.tres/.json` |
| 场景/视图层 | 🟠 中差 | `BoardView.gd` 1335 行、169 个成员；`$`/`get_node` 重度使用；Presenter 拆分只做了一半 |
| 全局服务 / 依赖注入 | 🟠 中 | 无 Autoload，`Main` 手工传 `router`/`engine`；可行但耦合靠约定 |
| 存档 / 复现 | 🟠 中 | 规格里有 `SaveData` Resource，实际仍是 `Dictionary save_data`（推断：未落地） |
| 表现层常量 / 主题 / 本地化 | 🔴 弱 | 465 处 `Color(`/大向量字面量散落在 `scenes/`；中文文案硬编码，无 `tr()` |
| 动画 | 🟠 中 | 69 处 `create_tween`，同步靠引擎 `sync_id` 握手（设计好），但缺统一动画调度 |
| 测试 | 🟡 良但臃肿 | 按角色分目录，覆盖面大；存在重复、`legacy/`、以 Bug 号命名的堆叠 |
| 工程卫生 | 🟡 | 95 次提交、工作区有大量未提交修改；`docs/` 体量过大（Bug_List 166KB） |

**判断**：核心规则层是合格甚至优秀的工程设计；问题集中在 **表现层臃肿、数据未外置、全局基础设施缺失**。无需重写，按下文分阶段重构即可。

---

## 二、做得好的地方（应保持）

1. **纯逻辑核心**：`GameEngine` 等均 `extends RefCounted`，门面 + `execute_command()` + `get_legal_actions()`，UI 只发命令、读状态。符合"逻辑与表现分离"。
2. **Command 模式**：`scripts/core/commands/*`（小文件、统一基类 `GameCommand`），便于做回放、AI、联机、撤销。
3. **Resolver 拆分 + 事务快照**：`PlayResolver/JewelResolver/GiveResolver/AbilityResolver` + `ActionTransaction`，失败可回滚。
4. **区域不变量**：`CardZones` 只存 `instance_id`，卡牌"单容器唯一"，是卡牌游戏防复制 bug 的正确做法。
5. **表现同步握手**：`require_presentation_sync` + `complete_presentation_sync(sync_id)`，幂等、有超时兜底，headless 默认同步，设计成熟。
6. **输入状态机去 UI 化**：`InputStateMachine extends RefCounted`，通过信号向视图要高亮/反馈，可单测。
7. **RNG 统一**：`state.set_seed()` + 独立 `RandomNumberGenerator`，具备复现基础。
8. **测试目录按职责隔离**，并有 `UIGeometryAuditor` 等几何审计工具，对 UI 回归很有价值。

---

## 三、问题清单与整改建议

优先级：P0 = 阻碍后续迭代，P1 = 近期应做，P2 = 机会性改进。

### P0-1　`BoardView` 上帝类（1335 行 / 169 成员 / 50 处 `$`/`get_node`）

- **事实**：已有 5 个 Presenter（Hand/River/Terrain/Workshop/Revival），但 `BoardView` 仍含 `TERRAIN_DISPLAY_CONFIG` 样式字典、大量节点引用与逻辑，自称"Facade + 交互表现中枢"。
- **风险**：任何 UI 需求都改它；多 Agent 并行改同一 `.gd/.tscn` 极易冲突（与 AGENTS.md 第七章目标冲突）。
- **整改**：
  1. 样式/地形展示配置迁出（见 P0-2），`BoardView` 只保留：节点引用、信号接线、把 `state` 分发给 Presenter。
  2. 继续拆出：`BoardTopBarPresenter`（星星/回合/目标）、`BoardSeatPresenter`（席位面板与资源）、`BoardFeedbackPresenter`（规则反馈条）、`BoardInputRouter`（点击→状态机）。目标：`BoardView.gd` < 400 行。
  3. Presenter 统一契约：`setup(refs: Dictionary)` + `render(state: GameState)` + `dispose()`；禁止 Presenter 之间互相引用，经 `BoardView` 或信号通信。
  4. 节点引用改用 `@onready var x: Type = %UniqueName`（场景唯一名）或 `@export var x: NodePath/Node`，取代字符串路径 `$A/B/C`，重命名节点时编辑器可感知。

### P0-2　数据硬编码在脚本，缺少数据驱动层

- **事实**：`EternalDatabase.gd` 681 行、`TooltipData.gd` 896 行、`CampaignProgress.STAGE_METADATA`、`BoardView.TERRAIN_DISPLAY_CONFIG` 均为 GDScript 大字典；全项目仅 4 个 `.tres/.json`。
- **风险**：策划/文案改动必须改代码；字典无类型检查，字段拼写错误只能运行时发现；与规则文档同步靠人工。
- **整改**：
  1. 为数据定义 `Resource` 类：`EternalDefinition`、`StageDefinition`、`TerrainDefinition`（已有 `CardDefinition` 可复用），以 `.tres` 存放于 `data/`。
  2. `EternalDatabase` 退化为"加载并索引 `data/eternals/*.tres`"的薄层，保持现有静态 API 不变（先加载器、后迁数据，测试不用改）。
  3. 迁移顺序：地形展示配置 → 关卡元数据 → 永恒者 → Tooltip 文案。每迁一类跑 `--suite=core`。
  4. 添加数据校验测试（字段完整、ID 唯一、引用存在），替代部分现有的 "database_spec" 手写断言。
  - 若仍想保留 GDScript 数据，至少改用带类型的 `class_name` 内部类/`Resource` 实例，而非 `Dictionary`。

### P0-3　`Dictionary` 弱类型契约泛滥

- **事实**：`seat_configs`、`save_data`、`context: Dictionary`（`state_changed`、`move_card(..., {"seat_id":..})`、`highlight_slots_requested(Array[{row,slot,is_river}])`）等均用字典传数据。
- **风险**：键名拼错静默失败；重构不可追踪；`has_method/.call/get_meta` 共 37 处同类动态调用（推断：多为兼容性手段）。
- **整改**：对跨模块边界的数据引入小型 typed 类：`SeatConfig`、`SlotRef(row, slot, is_river)`、`ZoneMoveArgs`、`StateChangeContext`。内部私有字典可保留。信号参数尽量用具体类型。

### P1-1　无 Autoload，全局服务靠手工传递

- **事实**：`project.godot` 无 `[autoload]`；`Main._ready()` 手工 `SceneRouter.new()` 并赋给各屏幕 `title_screen.router = router`；`EternalDatabase` 是带 `campaign_progress`/`save_data` 实例变量的 RefCounted（"单例"语义与实现不一致）。
- **整改**：
  - 新建少量 Autoload（仅服务，不放玩法逻辑）：`GameSession`（当前 `StageRunConfig`、`GameEngine`、`CampaignProgress`）、`SaveService`、`SettingsService`、`AudioService`（如有）。
  - `Main` 的屏幕切换保留，但屏幕通过 `GameSession` 取依赖，去掉 `screen.router = router` 式属性注入。
  - `EternalDatabase` 中的会话/存档状态移到 `GameSession`/`SaveService`，数据库只留只读元数据。
  - 保持核心层不依赖 Autoload（测试可独立实例化）。

### P1-2　`InputStateMachine`（953 行）过大，状态与数据混在一起

- **事实**：5 个状态共享约 20 个成员变量，`cancel_to_idle()` 手工逐一复位，易漏。
- **整改**：采用"状态对象"模式：`IdleState/PlayState/CraftState/GiveState/AbilityTargetState`，各自持有自己的上下文（如 `CraftContext`、`GiveContext`、`AbilityContext`），进入/退出时 `enter()/exit()`；复位 = 丢弃上下文对象。外部信号接口保持不变，以便 UI 和测试无需改动。

### P1-3　存档与复现未落地（推断）

- **事实**：架构规格 v2.1 定义了 `SaveData` Resource（含 `rng_state`、`schema_version`）；代码中仍是 `Dictionary save_data`。
- **整改**：按规格实现 `SaveData` + `GameState.to_save()/from_save()`；用 `ResourceSaver` 或 JSON（带 `schema_version` 与迁移函数）；落盘到 `user://`；加"同种子 + 同命令序列 ⇒ 同终局"的确定性回放测试，这也能顺带成为 QA 的黄金测试。

### P1-4　表现层常量、主题与本地化

- **事实**：`scenes/` 下 465 处 `Color(`/像素级向量字面量；`ThemeStyles.gd` 已存在但覆盖不足；中文文案内嵌于脚本；`EternalDatabase` 里也有颜色常量（核心层带 UI 色值，边界轻微越界）。
- **整改**：
  1. 建立 Godot `Theme` 资源（`assets/theme/main.tres`）与 `ThemeStyles` 语义色表（`COLOR_TERRAIN_CAMP` 等），场景脚本只引用语义名。
  2. 核心层只保留语义键（如 `group_id`），颜色由表现层映射。
  3. 文案使用 CSV/PO + `tr("KEY")`；即使短期只有中文，也能一次性抽离，后续多语言与文案批量校对成本低。
  4. 布局数值改用 Container + anchors/`custom_minimum_size`，减少脚本里的硬编码坐标；现有 1920×1080 + `canvas_items` 拉伸设置合理，可保留，并补 `aspect = keep`（避免非 16:9 时错位）。

### P1-5　动画与 Tween 管理

- **事实**：69 处 `create_tween`，`CardAnimator` 298 行；同步握手机制好，但 Tween 分散在各视图。
- **整改**：所有会影响"回合推进"的动画统一注册到 `CardAnimator`（或 `AnimationCoordinator`），由其负责计数完成后回调 `complete_presentation_sync`；视图内装饰性 Tween 保持自管，但节点销毁时 `kill()`。加一个"动画开关/加速"项（测试与 QA 提速、无障碍均受益）。

### P2-1　场景类（`.tscn`）与脚本规范

- 为频繁复用的卡牌/槽位保持"场景 = 一个根脚本 + 子节点唯一名"；避免脚本通过 `get_parent()` 向上访问（`grep` 命中项请逐个排查，改为信号向上、调用向下）。
- 对象池：手牌/卡牌视图频繁 `instantiate/queue_free`，（推断）可对 `NumberCardView` 做池化，但仅在 profiling 证明有卡顿后再做。
- 输入：自定义 `InputMap` 动作（`ui_cancel`、`card_select` 等）替代硬编码鼠标键，便于手柄/重绑。

### P2-2　`SceneRouter` 与场景切换

- 现 `Main` 用"清空 children + instantiate"切换，简单有效。若后续需要过渡动画、返回栈、异步加载，建议将切换集中为 `SceneRouter.go(screen_id, payload)`，由路由器持有加载/回收与淡入淡出，`Main` 只负责挂载容器。

### P2-3　测试体系整理

- `tests/legacy/` 与 `tests/core/` 存在同名/同主题用例（如 `test_task21_22.gd` 两处），`qa/` 与 `bugfix/` 对同一 Bug 各有一份（如 67/68、74、96、97、100）。
- **整改**：legacy 用例确认被覆盖后删除；同一 Bug 的 QA 打压用例合并到 `qa/` 且避免复制 bugfix 断言；按功能域（而非 Task 号）命名新用例；CI 中分套件并行（`--suite=core|ui|bugfix|qa`），headless 跑 core 作为提交门禁。
- 增加属性/模糊测试：随机合法命令序列 N 步，断言区域不变量（每个 `instance_id` 仅在一个容器）与资源非负。

### P2-4　命名、文档与仓库卫生

- `Architecture_Spec_v2.1.md` 与代码已有偏差（`SaveData` 未落地等）：每次重构后更新，或在文档中标注"设计目标 vs 现状"。
- `docs/coordinator/Bug_List.md` 166KB 不适合作为人读文档，Vikunja 才是事实来源，建议归档并只留指向。
- 当前工作区有大量未提交改动（`.agents/*` 等），建议提交/清理后再开启重构分支。
- 统一文件头约定：每个 `.gd` 一个 `class_name`；避免在文件内再 `const X = preload(同名脚本)`（`EternalDatabase` 的 `CardDefinition`、`BoardView` 的 `TooltipData` 等会遮蔽全局类名，编辑器报警且易混淆）。

---

## 四、建议实施路线

| 阶段 | 内容 | 预期收益 | 风险控制 |
| :--- | :--- | :--- | :--- |
| 0（半天） | 清理未提交改动，建立 `refactor/*` 分支，跑通全量测试基线 | 可回退基线 | 记录当前通过数 |
| 1（1~2 周） | P0-1 `BoardView` 瘦身 + P0-2 先迁地形/关卡数据到 Resource | 冲突减少、改文案无需动代码 | 每次抽出一个 Presenter 即跑 `--suite=ui` |
| 2（1 周） | P1-1 Autoload 服务 + P1-3 `SaveData` | 流程清晰、可存档 | 核心层不引用 Autoload |
| 3（1 周） | P1-2 状态机状态对象化 + P0-3 typed 契约 | 降低隐性 bug | 保持对外信号签名不变 |
| 4（持续） | 主题/本地化、Tween 统一、测试整理、文档同步 | 体验与维护 | 机会性并入日常需求 |

按 AGENTS.md 分工：P0-1/P1-4/P1-5 → UI Dev；P0-2/P0-3/P1-1(核心部分)/P1-2/P1-3 → Core Dev；P2-3 → QA；本文档与 `Architecture_Spec` 同步 → Coordinator/Designer。上述任务均属**无玩家感知的技术重构**，可由 Coordinator 申请 `ADMIN-无需验收`，但 UI 重构若改变表现，仍须 Admin 实机确认。

## 五、验收标准（重构完成的"可度量"目标）

- `BoardView.gd` ≤ 400 行；`scenes/` 中单脚本 ≤ 500 行（`UniversalHoverTooltip` 除外需另议）。
- `scripts/core/**` 对 `Node/Control/scenes/*` 零引用（可用 grep 门禁，当前已满足，加入 CI 防回退）。
- 卡牌/永恒者/关卡/地形数据 100% 位于 `data/*.tres`，数据校验测试通过。
- `scenes/` 内 `Color(` 字面量下降 ≥ 80%（改引用 Theme/语义色）。
- 存档往返与确定性回放测试通过。
- 全量 `run_all_tests.gd` 重构前后通过数不降。

---

## 六、 整改跟踪回溯表（截至 `master @ 3507d4a`）

> 说明：保留上方 2026-11-26 历史审视原文作为基线参照，以下逐项回溯 `#104` ~ `#115` 合入 `master` 后的实际达成状态。

| 整改项 | 当前状态 | 关联任务 | 实测对齐证据与备注 |
| :--- | :---: | :---: | :--- |
| **P0-1 `BoardView` 瘦身** | ✅ 已达标 | `#104` | `scenes/board/BoardView.gd` 从 1335 行降至 **399 行**（≤ 400 行目标）；拆出 9 大业务 Presenter 统一继承 `BoardPresenterBase`（`setup` / `render` / `dispose`），禁止 Presenter 互引。 |
| **P0-2 数据驱动** | 🟡 部分达标 | `#105` | `EternalDefinition`(12)、`StageDefinition`(6)、`TerrainDefinition`(10)、`RecipeDefinition`(8) 共 **36** 份 `.tres` 已落盘至 `data/{eternals,stages,terrains,recipes}/` 并由 `ResourceCatalogLoader` 加载；普通数字/能力牌仍由 `CardFactory` + `data/cards_spec.json` 驱动（待后续迁至 `data/cards/*.tres`），`TooltipData.gd`（675 行）待后续完全外置。 |
| **P0-3 `Dictionary` 强类型契约** | ✅ 已达标 | `#106` | 6 大跨模块强类型契约类落地：`SeatConfig`、`SlotRef`（含 `TargetKind`）、`ZoneMoveArgs`、`StateChangeContext`、`SettlementContext`、`MatchSnapshot`。 |
| **P1-1 Autoload 服务层** | ✅ 已达标 | `#107` | `project.godot` `[autoload]` 已注册 `SaveService`、`SettingsService`、`GameSession`（均无 `class_name`）；`SceneRouter.gd` 标记 `@deprecated`；`scripts/core/**` 保持对 Autoload **0 引用**。 |
| **P1-2 `InputStateMachine` 状态对象化** | ✅ 已达标 | `#108` | `scripts/interaction/InputStateMachine.gd` 从 953 行降至 **381 行**；拆为 `InputStateBase` + 5 个状态对象（`IdleState` / `PlayState` / `CraftState` / `GiveState` / `AbilityTargetState`）与 3 个上下文（`CraftContext` / `GiveContext` / `AbilityContext`）。 |
| **P1-3 `SaveData` 与确定性回放** | ✅ 已达标 | `#109` | `SaveData.gd` v2 + `SaveSchemaMigrator`（v1➔v2）+ `ReplayLog` / `ReplayActionRecord` / `ReplayRunner` + `GameState.to_save()/from_save()/compute_state_hash()` 落地并通过确定性回放验证。 |
| **P1-4 Theme / 语义色 / `tr()`** | ✅ 已达标 | `#110` | `assets/theme/main.tres`、`ThemeStyles.gd` 语义色表、`LocalizationKeys.gd` + `assets/localization/ui_strings.csv` + `tr()` 已合入 `master`；`scenes/*.gd` 内 `Color(` 字面量从 465 处降至 **27 处**（降幅 **94.2%**）。 |
| **P1-5 动画 Tween 调度** | ✅ 已达标 | `#111` | `BoardAnimationScheduler.gd`（Class A 回合阻塞调度）+ `TweenGroup.gd`（Class B 生命周期容器）+ `CardAnimator.gd` 统一调度已合入 `master`，完整对接 `PresentationSyncController` 与 `SettingsService`。 |
| **P2-3 测试体系整理** | ✅ 已达标 | `#112` | 测试目录已按 `core / ui / bugfix / qa / framework` 正交收口，清理历史失效与重复用例，并上线确定性模糊测试 `test_qa_deterministic_fuzzing.gd`。 |
| **P2-4 文档与仓库卫生** | ✅ 已达标 | `#113` | 架构规格与索引同步、`Bug_List.md` 归档瘦身、重复文档与孤立 `.uid`/高危一次性脚本清理、全仓 `preload` 遮蔽归零，并上线 `.agents/tools/ci/arch_guard.py`（G-01~G-05）与 `.github/workflows/ci.yml`。 |

