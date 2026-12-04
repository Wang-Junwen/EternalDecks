# PRD #113：架构规格同步与仓库卫生治理规范

> **任务编号**：Vikunja Task `#113`（P2 文档同步与工程卫生）  
> **文档状态**：设计定稿（待 Coordinator 审核准入并分派执行）  
> **设计负责人**：`designer_agent`（产品与规则设计专家）  
> **面向对象**：主控主程（`coordinator_agent`）、核心逻辑开发（`core_dev_agent`）、界面交互开发（`ui_dev_agent`）、质量保证（`qa_agent`）  
> **架构与规则依据**：
> - [Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md)（第三章 P2-4 节 & 第五章验收标准）
> - [Architecture_Spec_v2.1.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Spec_v2.1.md)（Phase 0 基准规格）
> - [AGENTS.md](file:///e:/GameStudyProject/EternalDecks/AGENTS.md)（第五章/第七章/第八章工作流、目录隔离与封板清理规约）
> - [PRD_112_Test_Suite_Hygiene_And_Fuzzing.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_112_Test_Suite_Hygiene_And_Fuzzing.md)（测试域边界协同）
> **规则母本影响**：纯架构文档同步、静态门禁建设与仓库目录/分支卫生治理，**零桌游玩法规则改动、零核心数值调整、零玩家感知 UI 变更**（符合申请 `ADMIN-无需验收` 前提条件，最终由 Coordinator 审定）。

---

## 1. 背景与现状审计结论

自 2026-11-26 发布 [Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md) 以来，项目已连续完成 `#104`、`#105`、`#106`、`#107`、`#108`、`#109` 与 `#115` 等多轮核心架构重构并合入 `master`（基线提交 `e6df414`）。然而，顶层架构文档、历史追踪清单与工作区仓库卫生尚未同步跟进，产生如下工程债务：

1. **顶层架构规格与代码实际脱节**：`Architecture_Spec_v2.1.md` 仍停留在 Phase 0 冻结口径（如标注旧版平铺 `SaveData` 字段、`CardDefinition` 全盘独立描述，且缺少 `#104` 9 大 Presenter、`#105` 数据资源层、`#106` 强类型契约、`#107` Autoload 服务层、`#108` 状态对象化与 `#109` 确定性回放等新落地架构）。
2. **历史清单文档体量膨胀与事实源双轨**：`docs/coordinator/Bug_List.md` 高达 `166,261` 字节（`1680` 行），且最后更新于 `2026-11-23`，与唯一事实源 Vikunja Project #2 脱节；`docs/README.md` 目录树仍记录已废弃的 `tests/unit/`、`tests/simulation/`、`tests/fixtures/`；`docs/rules/` 存在与 `docs/designer/` SHA-256 完全相同的重复文档。
3. **跨脚本 `preload` 遮蔽全局 `class_name`（实测 130 处）**：全仓共有 `130` 处 `const/var X = preload(...)` 与全局 `class_name X` 同名遮蔽（其中运行期代码 `scripts/` + `scenes/` 占 **40 处**，测试代码 `tests/` 占 **90 处**），导致 Godot 编译器警告（`SHADOWED_GLOBAL_IDENTIFIER`）与静态类型语义歧义。
4. **缺少自动化的静态架构门禁与 CI 阻断**：当前 `scripts/core/` 已保持对 `Node`/`Control`/`scenes/`/Autoload 的 **0 引用**，但尚无自动化脚本与 CI workflow 防止后续提交回退；同时测试目录残留 `11` 个无对应 `.gd` 的孤立 `.uid` 文件。
5. **工作区未跟踪有效资产与待清理临时物混杂**：根目录存在大量**有效未跟踪设计 PRD（11 份）**与**有效美术资产/风格锚点（31 项）**，同时混杂本地临时日志 `test_verbose.log`、含硬编码明文旧密码的一次性脚本 `scripts/tools/phase2_to_4_implementation.py`，以及 `18` 个子 Agent 历史 worktree 与对应分支。若缺乏精确的白名单/黑名单边界直接执行清理，存在极高误删风险。

---

## 2. 任务边界与协同分工（Scope & Boundary）

### 2.1 本次范围（In Scope）
1. 同步更新 [Architecture_Spec_v2.1.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Spec_v2.1.md)（标注「设计目标 vs 当前现状」并补齐 `#104`~`#109`、`#115` 落地架构）、[Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md) 状态回溯与 [docs/README.md](file:///e:/GameStudyProject/EternalDecks/docs/README.md) 索引树。
2. 将 `docs/coordinator/Bug_List.md` 归档至 `docs/archive/`，原路径改为指向 Vikunja Project #2 的轻量指针文档。
3. 清理仓库已确认冗余/临时垃圾文件（`test_verbose.log`、含明文凭证的一次性脚本、重复文档副本、`11` 个孤立 `.uid`），并将有效未跟踪 PRD/美术资产/修改文档按分类稳妥纳入 Git。
4. 消除运行期脚本（`scripts/` 与 `scenes/`）全部 **40 处**同名 `preload` 遮蔽（并与 `#112` 协同推进 `tests/` 下 **90 处**清零）。
5. 交付静态架构门禁脚本与 CI Workflow 配置，固化 `scripts/core/` 零 UI/Autoload 依赖、`class_name` 零遮蔽、Autoload 零 `class_name`、零孤立 `.uid` 及 `--suite=core` 门禁。

### 2.2 非本次范围（Out of Scope）
- **严禁改动任何玩法规则、数值或 UI 玩家体验**。
- **不直接重构或删除 `tests/legacy/`、`tests/run_tests.gd`、`tests/smoke_ui_test.gd` 及 `tests/` 跨目录重复用例**——上述测试架构重构与模糊测试由兄弟任务 `#112`（[PRD_112](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_112_Test_Suite_Hygiene_And_Fuzzing.md)）专职负责；本任务仅清理 `tests/` 下已失去原文件的 **11 个孤立 `.uid` 残片**，并在门禁生效前协同消除 `tests/` 中的 `preload` 遮蔽。
- **不涉及 Theme/语义色/`tr()` 抽离（`#110`）与动画 Tween 调度（`#111`）的业务代码实现**，仅在规格文档中准确标注其当前状态为 `设计定稿 / 进行中`。

---

## 3. 架构规格同步清单（Spec Sync Matrix）

### 3.1 `Architecture_Spec_v2.1.md` 同步对照与修订契约

建议将 `docs/coordinator/Architecture_Spec_v2.1.md` 顶部版本标识升级为 `v2.2 (架构重构同期对齐版 — 标注「设计目标 vs 当前现状」)`（保留文件名 `Architecture_Spec_v2.1.md` 以免破坏既有文档外链，或由 Coordinator 决定是否在 `docs/README.md` 注明别名）。以下为逐章必须更新的精确清单：

| 章节 | 原 v2.1 描述 | 当前代码现状（`master @ e6df414` 实测） | 同步修订要求（标注「目标 vs 现状」） |
| :--- | :--- | :--- | :--- |
| **1.1 卡牌与领域数据模型** | 仅列 `CardDefinition`（`res://data/cards/`）与 `CardInstance`；无其他领域 Resource 定义。 | `#105` 已落地 `EternalDefinition`、`StageDefinition`、`TerrainDefinition`、`RecipeDefinition` 及 `ResourceCatalogLoader`，全量 `.tres` 位于 `data/{eternals,stages,terrains,recipes}/`（共 `12+6+10+8 = 36` 个）；`EternalDatabase`（419 行）、`StageDatabase`、`TerrainDatabase`、`RecipeDatabase` 已退化为只读加载/索引门面。<br>注：普通数字牌与能力牌仍由 `CardFactory` + `data/cards_spec.json` 驱动，尚未全量拆为 `data/cards/*.tres`；`TooltipData.gd`（640 行）仍含脚本中文文案（待 `#110` 迁出）。 | **补齐**四大已落地 `Resource` 模型与 `ResourceCatalogLoader` 目录结构；**显式标注** `CardDefinition` 数据文件迁至 `data/cards/*.tres` 为「设计目标（待后续数据迁出）」。 |
| **1.2 全局注册表与不变量** | `var card_instances: Dictionary[int, CardInstance] = {}`；`CardZones` 单容器不变量。 | `GameState.gd` 实为 `var card_instances: Dictionary = {}`（因 GDScript 嵌套/序列化兼容保留无参 `Dictionary`，运行期键 `int`/值 `CardInstance`）；`CardZones.gd` 严格维持 `Array[int]` 唯一归属不变量。 | **标注**：`Dictionary[int, CardInstance]` 为类型契约语义目标，代码实现采用 `Dictionary` 并以运行期校验/注释约束。 |
| **新增 1.3 跨模块强类型契约** | 原文缺失。 | `#106` 已落地：`SeatConfig`、`SlotRef`（含 `TargetKind` 枚举）、`ZoneMoveArgs`、`StateChangeContext`、`SettlementContext`、`MatchSnapshot`。 | **新增小节**，列出上述 6 个强类型契约类及其跨模块边界职责，替代历史松散 `Dictionary` 约定。 |
| **2.1~2.2 核心规则引擎** | 仅列 `Play / Jewel / Give` 3 个 Resolver。 | 实际 `scripts/core/engine/resolvers/` 包含 5 个专用 Resolver：`PlayResolver`、`JewelResolver`、`GiveResolver`、`AbilityResolver`、`InsightResolver`；`GameEngine.gd`（503 行）内置表现同步握手（`require_presentation_sync` / `complete_presentation_sync(sync_id)`）与 `PresentationSyncController`。 | **更新**流程图与文字，补全 5 大 Resolver、表现同步握手契约，以及 `#115` 确立的**场域行封锁权威态原则**（`FieldState.row_sealed` 决定行持续暗灰不可交互，UI 高亮与清除高亮仅处理差量叠加态）。 |
| **3. 持久性、存档与确定性回放** | 列出平铺草案 `SaveData`（`card_instances_data: Array[Dictionary]`、`zones_data: Dictionary`、`resources_data: Dictionary`、`schema_version: int = 1`）。 | `#109` 已落地真实体系：<br>- `SaveData.gd`（215 行，`schema_version = 2`，含 `SaveKind` 枚举、`rng_seed` / `rng_seed_hex`、`rng_state` / `rng_state_hex`、`match_snapshot: MatchSnapshot`、`replay_log: ReplayLog`、`campaign_data: Dictionary`）；<br>- `SaveSchemaMigrator`（v1 ➔ v2 迁移）；<br>- `ReplayLog`、`ReplayActionRecord`、`ReplayRunner`（352 行）；<br>- `GameState.to_save() -> MatchSnapshot`、`from_save(snapshot)`、`compute_state_hash() -> String`。 | **替换**旧版 `SaveData` 字段草案为 `#109` 实际强类型字段与 `ReplayRunner` 确定性回放链路，并标注“同种子 + 同命令序列 ⇒ 同终局哈希”。 |
| **新增 4. 全局服务层 (Autoload)** | 原文缺失。 | `#107` 已在 `project.godot` `[autoload]` 注册三大 Node 服务：`SaveService`、`SettingsService`、`GameSession`（均在 `scripts/services/`，严禁声明 `class_name`）；`scripts/core/SceneRouter.gd` 标记 `@deprecated` 作为纯 `RefCounted` 过渡外观；`scripts/core/**` 保持对 Autoload **0 引用**。 | **新增章节**，明确“Autoload 服务层与 `scripts/core` 单向依赖边界”（表现层读服务，核心层绝不反向引用 Autoload）。 |
| **4. 表现层与交互状态机（原第4章）** | 仅列线框分区与 5 状态 ASCII 图；无 Presenter 与状态对象架构描述。 | `#104` 已完成 `BoardView.gd` 瘦身（1335 行 ➔ **398 行**，达成 ≤ 400 行目标），拆出统一继承 `BoardPresenterBase`（`setup` / `render` / `dispose`）的 9 大业务组件/Presenter（`BoardTopBarPresenter`、`BoardSeatPresenter`、`BoardFeedbackPresenter`、`BoardInputRouter`、`BoardHandPresenter`、`BoardRiverPresenter`、`BoardTerrainPresenter`、`BoardWorkshopPresenter`、`BoardRevivalCoordinator`），禁止 Presenter 间互引。<br>`#108` 已将 `InputStateMachine.gd` 瘦身（953 行 ➔ **363 行**），拆为 `InputStateBase` + `IdleState` / `PlayState` / `CraftState` / `GiveState` / `AbilityTargetState` 与上下文对象 `CraftContext` / `GiveContext` / `AbilityContext`。<br>注：`#110`（Theme/语义色/`tr()`）与 `#111`（Tween 统一调度）正在推进中。 | **同步** Presenter 契约与状态对象化结构；**标注** Theme/`tr()`（`#110`）与 `CardAnimator` 统一调度（`#111`）为「设计定稿 / 待合入」。 |

### 3.2 其他治理文档同步要求

1. **[Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md)**：
   - 在文档末尾追加 **「六、整改跟踪回溯表（截至 master e6df414）」**，保留历史审视基线不篡改，仅通过状态列精确记录：
     - `P0-1 BoardView 瘦身`：✅ 已达标（`BoardView.gd` 1335 ➔ **398 行**，9 大 Presenter 契约统一，见 `#104`）；
     - `P0-2 数据驱动`：🟡 部分达标（永恒者/关卡/地形/配方已 `.tres` 化，见 `#105`；普通数字/能力牌待迁至 `data/cards/*.tres`，Tooltip 文案待 `#110`）；
     - `P0-3 Dictionary 强类型契约`：✅ 已达标（6 大强类型契约落地，见 `#106`）；
     - `P1-1 Autoload 服务层`：✅ 已达标（3 大 Autoload 落地且 Core 零依赖，见 `#107`）；
     - `P1-2 InputStateMachine 状态对象化`：✅ 已达标（953 ➔ **363 行**，5 状态对象 + 3 上下文，见 `#108`）；
     - `P1-3 SaveData 与确定性回放`：✅ 已达标（`SaveData` v2 + `ReplayRunner` + 状态哈希，见 `#109`）；
     - `P1-4 Theme/语义色/tr()`：🔄 进行中（`#110`）；
     - `P1-5 动画 Tween 调度`：🔄 进行中（`#111`）；
     - `P2-3 测试体系整理`：🔄 进行中（`#112`）；
     - `P2-4 文档与仓库卫生`：🔄 本任务（`#113`）。
2. **[Bug_List.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Bug_List.md) 归档**：
   - 将当前 `166KB`（1680 行）历史全文整体归档移动至 `docs/archive/legacy_coordinator_specs/Bug_List_Archive_20261123.md`（保留完整历史审计溯源，不做内容删减）；
   - 原路径 `docs/coordinator/Bug_List.md` 替换为 **≤ 2KB 的轻量指针文档**，内容包括：归档文件链接、Vikunja Project #2 唯一事实来源声明、以及原末尾唯一未闭环项 `BUG-030` 在 Vikunja 中的对应追踪指引（若尚未建单或已另案处理需核实注明）。
3. **[docs/README.md](file:///e:/GameStudyProject/EternalDecks/docs/README.md) 索引刷新**：
   - 补录现行顶层目录：`assets/`、`data/`、`scripts/services/`、`scripts/interaction/states/`、`scenes/board/presenters/`、`docs/art/`、`docs/reports/`；
   - 修正 `tests/` 子目录索引为实际正交结构：`core/`、`ui/`、`bugfix/`、`qa/`、`framework/`（移除不存在的 `unit/`、`simulation/`、`fixtures/`）。

---

## 4. 代码卫生与静态门禁设计（Code Hygiene & CI Guard）

### 4.1 消除同名 `preload` 遮蔽全局 `class_name`

#### 4.1.1 实测盘点（总计 130 处）
- **运行期工程代码（40 处 — 本任务必须 100% 清零）**：
  - `scripts/core/`：**18 处**（涉及 `SceneRouter.gd`、`ActionResolver.gd`、`TurnLifecycleManager.gd`、`PlayResolver.gd`、`CampaignProgress.gd`、`RuleEngine.gd`）；
  - `scenes/board/`：**17 处**（涉及 `BoardView.gd`、`RevivalAreaView.gd` 及 `presenters/` 下 6 个 Presenter）；
  - `scenes/cards/`：**2 处**（`EternalCardView.gd`）；
  - `scenes/ui/`：**2 处**（`UniversalHoverTooltip.gd`）；
  - `scenes/components/`：**1 处**（`TerrainCardSlot.gd`）。
- **测试套件代码（90 处 — 与 `#112` 协同清零）**：
  - `tests/core/`：**44 处**；`tests/ui/`：**26 处**；`tests/qa/`：**12 处**；`tests/bugfix/`：**8 处**。

#### 4.1.2 清理与编码规范契约
1. **禁止遮蔽原则**：凡在 `scripts/` 或 `scenes/` 中已声明 `class_name Foo` 的脚本，全仓其他任何 `.gd` 文件禁止定义同名 `const Foo = preload(...)` 或 `var Foo = preload(...)`。需要引用时直接使用全局类名 `Foo`。
2. **合法 `preload` 白名单场景**：
   - `.tscn` 场景资源预加载：必须使用语义前缀命名（如 `const PREFAB_CARD_SLOT := preload("res://scenes/components/CardSlot.tscn")` 或 `SCENE_*`），严禁与任何 `class_name` 重名；
   - 无 `class_name` 的脚本（如测试底座 `test_case.gd` 或局部工具脚本）：若确需 `preload`，变量名不得与全仓任意已注册 `class_name` 冲突；
   - **Autoload 禁止 `class_name`**：`scripts/services/{GameSession,SaveService,SettingsService}.gd` 严禁声明 `class_name`，防止遮蔽 `project.godot` 注册的全局 Autoload 单例名。
3. **Headless 类缓存验证注意事项**：移除 `preload` 改用全局 `class_name` 后，必须在无头环境验证 Godot 已刷新 `.godot/global_script_class_cache.cfg` 且全量运行 `tests/run_all_tests.gd` 无 `Identifier not found` 或解析顺序报错；若存在局部循环引用导致的编译解析异常，须按单向依赖拆解接口而非重新加回同名 `preload`。

### 4.2 静态架构门禁工具契约与 CI 接入

建议在仓库新增统一静态检查脚本 **`.agents/tools/ci/arch_guard.py`**（纯 Python 3 标准库实现，零外部依赖，Windows/Linux 通用，退出码 `0` 放行 / 非 `0` 阻断），纳入本地提测前置检查与 CI 流水线。

#### 门禁检查项清单（5 项硬性检查）

| 门禁编号 | 检查名称 | 扫描范围与规则定义 | 豁免/注释处理 | 通过阈值 |
| :---: | :--- | :--- | :--- | :---: |
| **G-01** | **核心层零表现/Autoload 依赖** | 扫描 `scripts/core/**/*.gd` 有效代码行，禁止匹配正则：<br>1. `\b(Node|Node2D|Control|CanvasItem|SceneTree)\b`<br>2. `res://scenes/`<br>3. `\b(GameSession|SaveService|SettingsService)\b` 或 `/root/`<br>4. `\bget_tree\s*\(|\bget_node\b|@onready` | 剥离 `#` 行尾注释与纯字符串文档注释；仅允许 `RefCounted` / `Resource`。 | `0` 命中 |
| **G-02** | **全局 `class_name` 零 `preload` 遮蔽** | 先收集 `scripts/`、`scenes/` 中所有 `^\s*class_name\s+(\w+)` 集合 $C$；再扫描 `scripts/`、`scenes/`（及清零后的 `tests/`）代码行，禁止匹配 `^\s*(?:const|var)\s+(\w+)\b.*preload\s*\(` 且捕获组 $\in C$。 | 剥离 `#` 注释；允许 `.tscn` 使用 `PREFAB_*`/`SCENE_*` 命名。 | `0` 命中 |
| **G-03** | **Autoload 脚本禁止声明 `class_name`** | 解析 `project.godot` `[autoload]` 段注册的脚本路径，检查目标 `.gd` 文件不得包含 `^\s*class_name\s+`。 | 无豁免。 | `0` 命中 |
| **G-04** | **零孤立 `.uid` 残片** | 遍历 `scripts/`、`scenes/`、`tests/`、`data/`、`assets/`、`docs/` 下所有 `*.uid` 文件，验证去掉 `.uid` 后缀的源文件路径在磁盘上物理存在。 | `.godot/` 忽略目录不扫描。 | `0` 孤立 |
| **G-05** | **Headless Core 单测门禁** | 若系统存在 Godot 可执行文件（环境变量 `GODOT_BIN` 或标准路径），执行：<br>`<GODOT_BIN> --headless --path . -s res://tests/run_all_tests.gd -- --suite=core` | 静态 CI Runner 无 Godot 二进制时可拆分 Job（Job 1 必跑 G-01~G-04；Job 2 含 Godot 容器或本地 Runner 跑 G-05）。 | 退出码 `0` |

#### CI Workflow 配置契约
- 新增 **`.github/workflows/ci.yml`**，触发条件为 `push`（`master`）与 `pull_request`（`master`）：
  - **Job `static-arch-guard`**：运行 `python .agents/tools/ci/arch_guard.py`（强制执行 G-01 ~ G-04，任何违规直接 PR 红灯阻断）；
  - **Job `godot-headless-core`**（如配备 Godot 4.4.1+ 容器镜像）：运行 `godot --headless --import --quit` 刷新类缓存后执行 `--suite=core`（G-05），防止核心逻辑破坏。

---

## 5. 仓库卫生清理清单与绝对保护边界（Repo Hygiene Boundary）

> **执行铁律**：任何清理操作必须**逐文件路径显式执行**，**绝对禁止**使用通配符 `git clean -fd` 或批量删除未跟踪文件！所有受保护文件在清理前后必须通过哈希/存在性校验。

### 5.1 🟢 允许清理 / 归档 / 提交入库清单

| 类别 | 具体路径 / 对象 | 当前状态 | 处置动作 | 依据与说明 |
| :--- | :--- | :--- | :--- | :--- |
| **本地临时日志** | `test_verbose.log`（562 KB） | 未跟踪（`.gitignore` 忽略） | **物理删除** | 2026-11-23 测试残留输出，无任何引用价值。 |
| **高风险一次性脚本** | `scripts/tools/phase2_to_4_implementation.py` | 已跟踪 | **物理删除**（`git rm`） | 一次性看板初始化工具，内含已废弃的 7 泳道配置及明文旧密码（`'1234qwer'`），留存 Git 历史即可，严禁保留在 `scripts/`。 |
| **重复冗余文档** | `docs/rules/Game_Ingress_And_Stage_Selection_Spec.md`（及空目录 `docs/rules/`） | 已跟踪 | **物理删除**（`git rm`） | 与 `docs/designer/Game_Ingress_And_Stage_Selection_Spec.md` SHA-256 完全一致（`662c1022...`），且 `docs/rules/` 非规约目录。 |
| **孤立 `.uid` 残片（11 个）** | 1. `tests/check_syntax.gd.uid`<br>2. `tests/core/test_eternal_revival_layout_verification.gd.uid`<br>3. `tests/core/test_hover_tips_and_terrain_system.gd.uid`<br>4. `tests/core/test_scene_flow_and_modes.gd.uid`<br>5. `tests/core/test_tips_gameplay_logic_verification.gd.uid`<br>6. `tests/core/test_tips_optimization_verification.gd.uid`<br>7. `tests/core/test_tooltip_data_model.gd.uid`<br>8. `tests/core/test_ui_board_redesign.gd.uid`<br>9. `tests/core/test_ui_difficulty_terrain_flow.gd.uid`<br>10. `tests/core/test_ui_flow.gd.uid`<br>11. `tests/core/test_ui_interactions.gd.uid` | 已跟踪（对应 `.gd` 均已迁走或删除） | **物理删除**（`git rm`） | 原 `.gd` 文件已不存在，消除 `G-04` 孤立 `.uid` 残片。 |
| **历史缺陷文档归档** | `docs/coordinator/Bug_List.md`（166 KB） | 已跟踪 | **迁移归档至 `docs/archive/legacy_coordinator_specs/Bug_List_Archive_20261123.md` 并替换为轻量指针** | 保留全部历史记录，正文迁入归档区，原路径改由 Vikunja Project #2 接管。 |
| **已修改待提交文档** | `docs/coordinator/model_allocation_guide.md` | 已修改未暂存 | **审核后 `git add` 提交入库** | 含 2026-11-27 实测消耗校准数据，为有效治理文档。 |
| **历史 worktree 与分支** | 对应已合入 `master` 且正式封板（`06 已完成` + `done=true`）的任务分支/worktree（涉及 `#104`~`#109`、`#115` 等共 15 个已合并 worktree） | 滞留磁盘 | **仅在对应任务正式封板后按规约清理** | 严格遵循 `AGENTS.md` 第七章第 5 条：先确认 `git branch --merged master` 且 `status --porcelain` 为空，再依次 `git worktree remove` ➔ `git branch -d` ➔ `git worktree prune`；**严禁触碰未合入的 `feat/ui-110*`、`feat/core-112*` 等在研 worktree**。 |

### 5.2 🔴 绝对保护红线清单（NEVER DELETE — 严禁任何清理动作删除）

以下未跟踪或已跟踪资产属于项目有效资产与基础设施，**必须完整保留**，其中未跟踪的文档与美术资产应由 Coordinator 核验后**显式纳入 Git 版本控制（`git add` 提交）**：

1. **有效设计 PRD 文档（11 份未跟踪文件 — 必须保留并提交入库）**：
   - `docs/designer/PRD_101_CardViewFactory.md`
   - `docs/designer/PRD_104_BoardView_Presenter_Refactor.md`
   - `docs/designer/PRD_105_Data_Driven_Resources.md`
   - `docs/designer/PRD_106_Typed_Data_Contracts.md`
   - `docs/designer/PRD_107_Autoload_Service_Layer.md`
   - `docs/designer/PRD_108_InputStateMachine_States.md`
   - `docs/designer/PRD_109_SaveData_Deterministic_Replay.md`
   - `docs/designer/PRD_110_Theme_SemanticColors_Localization.md`
   - `docs/designer/PRD_111_Animation_Tween_Scheduler.md`
   - `docs/designer/PRD_112_Test_Suite_Hygiene_And_Fuzzing.md`
   - `docs/designer/PRD_114_GiveMode_Player_Highlight.md`
   - （含本 PRD：`docs/designer/PRD_113_Architecture_Sync_And_Repo_Hygiene.md`）
2. **有效美术资产与美术大纲（31 项未跟踪资产 — 必须保留并纳入资产提交）**：
   - `docs/art/Art_Asset_Outline_V2.md`
   - `docs/art/style_anchors/S-00.png`、`S-01.jpg`、`S-02.jpg`
   - `assets/brand/A-03.jpg`
   - `assets/cards/backs/D-01.jpg`
   - `assets/cards/frames/{D-10..D-16.png, D-31.jpg, D-33.jpg, E-00.jpg}`（共 10 个）
   - `assets/cards/illustrations/{D-30.jpg, D-34.jpg}`（共 2 个）
   - `assets/cards/totems/{D-17.jpg..D-21.jpg}`（共 5 个）
   - `assets/eternals/portraits/{A-1.jpg..A-3.jpg, B-1.jpg..B-3.jpg, C-1.jpg}`（共 7 个）
   - `assets/eternals/seals/E-13.jpg`
   - 注：上述图片旁的 `*.import` 缓存文件继续由 `.gitignore` 忽略，无需手动删除也无需提交入库。
3. **项目规范模板、规则母本与工具链（必须原样保留）**：
   - `.agents/templates/*.md`（全部 5 份研发/RCA/QA/试玩/发布规范模板）
   - `.agents/tools/vikunja/*.py`（看板门禁与工作流 CLI）
   - `docs/official_rules/**`（27 张实拍照母本与《官方说明书全量转录》）
   - `AGENTS.md`、`.gitignore`、`.env.vikunja`（本地凭证保持忽略，严禁删除或提交入库）
4. **测试协同保留项（留待 `#112` 处理，#113 禁止擅删）**：
   - `tests/legacy/*`、`tests/run_tests.gd`、`tests/smoke_ui_test.gd`、`tests/bugfix/*`、`tests/qa/*` 中的 `.gd` 测试用例由 `#112` 核验覆盖后处置。

---

## 6. 建议实施拆解与执行顺序

为遵守 [AGENTS.md](file:///e:/GameStudyProject/EternalDecks/AGENTS.md) 物理隔离纪律，建议 Coordinator 按如下顺序拆解/执行：

1. **阶段 A — 基线提交与卫生清理（Coordinator）**：
   - 保护并分批提交未跟踪的有效 PRD（12 份）、美术大纲与美术资产（31 项）及 `model_allocation_guide.md`；
   - 清理 `test_verbose.log`、`scripts/tools/phase2_to_4_implementation.py`、重复文档 `docs/rules/Game_Ingress_And_Stage_Selection_Spec.md`、`11` 个孤立 `.uid`；
   - 归档 `Bug_List.md` 并刷新 `Architecture_Spec_v2.1.md`、`Architecture_Review_Godot_Best_Practices.md`、`docs/README.md`。
2. **阶段 B — 消除同名 `preload` 遮蔽（按目录隔离）**：
   - `core_dev_agent`（或指定执行分支）：清理 `scripts/core/` 内 **18 处**遮蔽（并在 `#112` 合入或协同处理 `tests/` 90 处）；
   - `ui_dev_agent`（或指定执行分支）：清理 `scenes/` 内 **22 处**遮蔽（`scenes/board/` 17 + `scenes/cards/` 2 + `scenes/ui/` 2 + `scenes/components/` 1）。
3. **阶段 C — 门禁与 CI 落地（Coordinator / Core Dev）**：
   - 落盘 `.agents/tools/ci/arch_guard.py` 与 `.github/workflows/ci.yml`，本地运行验证全项通过后合入 `master`。
4. **阶段 D — 封板清理遗留 Worktree（Coordinator）**：
   - 待 `#104`~`#109`、`#115` 等已合入任务完成 `05 产品验收` 并正式封板 `done = true` 后，依规清理其残留 worktree 与分支。

---

## 7. 验收标准（Acceptance Criteria — 可自动化测试与门禁校验）

本任务必须满足以下 **7 项**可客观检验的验收准则，方可判定 `QA-PASS`：

1. **AC-01（规格同步完备性）**：
   - `docs/coordinator/Architecture_Spec_v2.1.md` 已明确标注「设计目标 vs 当前现状」，完整覆盖 `#104`（9 大 Presenter）、`#105`（4 类 `.tres` 资源与 `ResourceCatalogLoader`）、`#106`（6 个强类型契约）、`#107`（3 大 Autoload 与 Core 零依赖边界）、`#108`（状态对象化）、`#109`（`SaveData` v2 + `ReplayRunner` + 状态哈希）及 `#115`（封锁行权威态）；`docs/README.md` 目录树与真实目录一致。
2. **AC-02（Bug_List 归档与去重）**：
   - 历史全文已完整迁移至 `docs/archive/legacy_coordinator_specs/Bug_List_Archive_20261123.md`，原 `docs/coordinator/Bug_List.md` 大小 `< 4 KB` 且明确指向 Vikunja Project #2；重复副本 `docs/rules/Game_Ingress_And_Stage_Selection_Spec.md` 已移除。
3. **AC-03（运行期同名 `preload` 遮蔽归零）**：
   - 执行静态门禁 `G-02` 扫描 `scripts/` 与 `scenes/`，与全局 `class_name` 同名的 `preload` 遮蔽数量从 `40` 降至 **`0`**（若协同完成测试域清理，全仓从 `130` 降至 `0`）。
4. **AC-04（Core 层隔离门禁与 CI 生效）**：
   - `.agents/tools/ci/arch_guard.py` 与 `.github/workflows/ci.yml` 已落盘；执行 `python .agents/tools/ci/arch_guard.py` 返回退出码 `0`，且 `G-01`（`scripts/core/**` 对 `Node`/`Control`/`scenes/`/Autoload 引用）= `0`、`G-03`（Autoload 含 `class_name`）= `0`。
5. **AC-05（仓库冗余与孤立 `.uid` 清零）**：
   - 根目录不存在 `test_verbose.log`；`scripts/tools/phase2_to_4_implementation.py` 已移除（全仓无明文旧凭证）；执行 `G-04` 扫描全仓孤立 `.uid` 文件数为 **`0`**（原 `11` 处已清理）。
6. **AC-06（白名单资产零误删校验）**：
   - 第 5.2 节列出的全部 **11 份未跟踪有效 PRD**、**31 项美术资产与大纲**、**`.agents/templates/*.md`** 与 **`docs/official_rules/**`** 100% 物理存在且内容完整，无一误删或损坏；且均已按规范纳入 Git 或 `.gitignore` 保护。
7. **AC-07（Headless 自动化测试无回归）**：
   - 移除 `preload` 遮蔽并刷新 Godot 类缓存后，执行 `Godot --headless --path . -s res://tests/run_all_tests.gd -- --suite=core` 与全量套件，无新增因 `class_name` 解析失败引起的报错或回归失败（通过率不低于改动前基线）。
