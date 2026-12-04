# PRD #112：测试套件整理与确定性/不变量模糊测试设计规范

> **任务编号**：Vikunja Task `#112`（P2 架构卫生与质量基础设施）  
> **文档状态**：设计定稿（待 Coordinator 审核并安排 QA / 相关开发实施）  
> **设计负责人**：`designer_agent`（产品与规则设计专家）  
> **面向对象**：主控主程（`coordinator_agent`）、质量保证（`qa_agent`）、核心逻辑开发（`core_dev_agent`）、界面交互开发（`ui_dev_agent`）  
> **架构依据**：
> - [Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md)（第三章 P2-3 节）
> - [AGENTS.md](file:///e:/GameStudyProject/EternalDecks/AGENTS.md)（第七章第 4 条 测试套件物理目录正交隔离）
> - [PRD_109_SaveData_Deterministic_Replay.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_109_SaveData_Deterministic_Replay.md)（`ReplayRunner` 与 `state.compute_state_hash()` 确定性基础设施）
> **规则母本影响**：纯测试工程整理、框架防呆修复与无头模糊测试建设，**零桌游规则改动、零核心数值调整、零玩家感知 UI 变更**（符合申请 `ADMIN-无需验收` 前提条件，具体由 Coordinator 终裁）

---

## 1. 现状审计与基线实测结论

### 1.1 全量测试当前实测基线

于 `master` 分支无头实跑 `tests/run_all_tests.gd`（`Godot_v4.4.1-stable_win64_console.exe --headless --path . -s res://tests/run_all_tests.gd`）：

- **总套件数**：`109` 套件（覆盖 `tests/bugfix/`、`tests/core/`、`tests/qa/`、`tests/ui/`）
- **断言总数**：`18576`（通过 `18568` / 失败 `8`）
- **通过率**：`99.96%`（未达 100% 绿灯门禁）
- **额外发现**：控制台存在 `4` 处不影响断言计数但污染日志的 `SCRIPT ERROR`（由旧重构遗留的过期接口调用引起），以及 `tests/legacy/` 中 `3` 个未纳入 `TestCase` 调度且包含早期废弃规则断言的历史脚本。

### 1.2 现存三大结构性痛点

1. **历史测试与现行 UI/渲染架构脱节（8 条 FAIL + 4 处 SCRIPT ERROR）**：
   - `StageSelectScreen` 新增左右缓冲边距节点后，旧测试仍校验 `stage_container.get_child_count() == 6`（实际为 8）；
   - `CardAnimator.animate_jewel_fly_and_purify()` 迁移至 `UILayers.LAYER_FX` 后，旧测试仍使用 `get_node_or_null` 只查直接子节点；
   - `EternalCardView` 沉睡态在 `#102` 改为着色器局部去饱和后，旧测试仍断言整体 `modulate.r < 0.85`；
   - `test_qa_geometry_audit.gd` 未按 1080p 视口预设挂载，且 `UIGeometryAuditor` 递归检测按钮重叠时未跳过隐藏态弹窗子树。
2. **目录臃肿与跨目录重复**：
   - `tests/legacy/` 保留着早期 `extends SceneTree` 的过时脚本（部分仍写有 `available_hearts == 2`、`jewel_count == 0`、`River Bonus >= 6` 等废弃规则）；
   - `tests/bugfix/` 与 `tests/qa/`、`tests/ui/` 存在同 Bug/同 Task 编号的测试文件并存现象，部分文件仅按任务号命名（`test_task_*`）而非按功能域命名。
3. **缺少高吞吐、全自动的不变量模糊测试（Fuzzing & Invariant Testing）**：
   - 现有 `tests/qa/test_full_game_simulation.gd` 仅覆盖了少量固定种子的简单启发式打牌，未系统覆盖**4 档难度 × 单人/2P/3P/4P 多人 × 全 4 类挂起态（复苏选神、营地奖励、木乃伊逐张选库抽牌、幽灵公开讨论）**，也未做每步资源非负/状态机上下文闭合/负向命令抗性/确定性回放交叉验证。

---

## 2. 历史失效测试修复方案（实现 100% 绿灯）

> **修复铁律**：**严禁通过删除有效测试用例、放宽规则阈值或修改游戏本体业务逻辑来掩盖测试失败。** 仅修正因过时测试脚本未同步已定稿 PRD 契约或测试工具本身缺陷导致的失效。

### 2.1 8 条历史 FAIL 精确清单与修复契约

| 编号 | 测试文件与行号 | 失败断言数量 | 失败现象 | 根因定位 | 修复方案契约 |
| :---: | :--- | :---: | :--- | :--- | :--- |
| **F-01** | [test_stage_a_flow_verification.gd](file:///e:/GameStudyProject/EternalDecks/tests/core/test_stage_a_flow_verification.gd#L232) | 1 | `期望: 6, 实际: 8`（StageSelectScreen 卡片数） | PRD-079 重构后 [StageSelectScreen.gd](file:///e:/GameStudyProject/EternalDecks/scenes/stages/StageSelectScreen.gd#L274-L306) 为防止边缘卡片 Hover 1.03x 缩放被裁切，在 `stage_container` 首尾各添加了 `left_pad`、`right_pad` 两个占位 `Control`（`1 + 6 + 1 = 8`） | 改为断言 `select_scene.card_nodes.size() == 6` 且遍历 `stage_container.get_children()` 统计 `child is StageCard` 的数量为 `6`（同时核对 `STAGE_A ~ STAGE_F` 键齐备） |
| **F-02** | [test_scene_flow_and_modes.gd](file:///e:/GameStudyProject/EternalDecks/tests/ui/test_scene_flow_and_modes.gd#L214) | 1 | `期望: 6, 实际: 8`（StageSelectScreen 卡片数） | 同 F-01 | 同 F-01，校验 `stage_select_screen.card_nodes.size() == 6` 与 `StageCard` 子节点计数为 `6` |
| **F-03** | [test_gem_purify_vfx_and_icon.gd](file:///e:/GameStudyProject/EternalDecks/tests/ui/test_gem_purify_vfx_and_icon.gd#L129-L133)<br>[test_gem_purify_vfx_and_icon.gd](file:///e:/GameStudyProject/EternalDecks/tests/ui/test_gem_purify_vfx_and_icon.gd#L253) | 2 | `飞行期间应创建临时 FlyingJewelPurifyFX 节点` 返回 `null`（进而访问 `.text` 触发空指针 `SCRIPT ERROR`） | Task #99 五级 CanvasLayer 层级治理后，[CardAnimator.gd](file:///e:/GameStudyProject/EternalDecks/scripts/presentation/CardAnimator.gd#L288-L291) 通过 `UILayers.mount_to_layer(..., UILayers.LAYER_FX)` 将特效挂载至 `UILayer_FX` 下且 `z_index = 0`（不再直接挂在 `board` 子节点下，也不再用 `z_index = 120`） | 1. 节点查找从 `board.get_node_or_null("FlyingJewelPurifyFX")` 改为 `board.find_child("FlyingJewelPurifyFX", true, false)`；<br>2. 层级断言从 `fx_node.z_index == 120` 更新为验证其祖先 `CanvasLayer.layer == UILayers.LAYER_FX`（参照已通过的 `test_qa_task_94_98_sync_and_gem_vfx.gd`） |
| **F-04** | [test_qa_task_73_eternal_card_acceptance.gd](file:///e:/GameStudyProject/EternalDecks/tests/qa/test_qa_task_73_eternal_card_acceptance.gd#L273) | 1 | `沉睡态必须应用石雕灰度`（`card.modulate.r < 0.85` 失败） | PRD #102 统一神明卡牌表现后，[EternalCardView.gd](file:///e:/GameStudyProject/EternalDecks/scenes/cards/EternalCardView.gd#L350-L355) 为防止整卡调暗污染底部 2x4 牌库色块与诅咒徽章，改为仅对图腾 `portrait_icon` 施加 `grayscale_desaturate.gdshader`（`desaturate = 1.0`, `brightness = 0.82`），整卡 `modulate` 设为 `Color(0.92, 0.94, 0.98, 1.0)` | 断言改为：`assert_true(card.is_portrait_grayscale(), ...)` 且校验 `card.modulate.is_equal_approx(Color(0.92, 0.94, 0.98, 1.0))`（确认图腾石雕灰度着色器生效且未污染整卡色彩） |
| **F-05** | [test_qa_geometry_audit.gd](file:///e:/GameStudyProject/EternalDecks/tests/qa/test_qa_geometry_audit.gd#L11-L69)<br>[ui_geometry_auditor.gd](file:///e:/GameStudyProject/EternalDecks/tests/framework/ui_geometry_auditor.gd#L78-L84) | 3 | `StageSelectScreen`、`StageBriefingDialog`、`BoardView` 几何审计均失败（报告隐藏态弹窗按钮重叠与视口越界 3812x2152） | 1. `test_qa_geometry_audit.gd` 覆写了 `run()` 而非 `run_tests()`，破坏 `TestCase` 生命周期且缺少 `_init()` 命名；<br>2. `_mount_scene_1080p` 未设置 `tree.root.size = Vector2i(1920, 1080)`、`content_scale_factor = 1.0` 及 `PRESET_TOP_LEFT`，导致 `add_child` 时全屏锚点按默认视口重算撑爆尺寸；<br>3. `UIGeometryAuditor._check_sibling_button_overlaps()` 递归子树时未检查中间父容器 `CanvasItem.visible == false`，把隐藏在 `UILayer_Modal` 中的 `StageBriefingDialog`/`StageDetailsPanel`/`DifficultyDialog` 内部按钮误判为重叠 | 1. 修复 [ui_geometry_auditor.gd](file:///e:/GameStudyProject/EternalDecks/tests/framework/ui_geometry_auditor.gd#L78-L84)：`_check_sibling_button_overlaps()` 在向下递归前先判断 `if child is CanvasItem and (not (child as CanvasItem).visible or (child as CanvasItem).modulate.a <= 0.05): continue`，跳过不可见子树；<br>2. 重构 `test_qa_geometry_audit.gd`：使用标准 `_init()` + `run_tests()`，参照 `test_qa_bug_103_clockwise_seat_layout.gd` 正确设定 `tree.root` 为 `1920x1080` 与 `PRESET_TOP_LEFT`；若修复挂载后 `BoardView` 单人模式仍存在任何真实控件越界，则**严禁屏蔽**，必须拆出 UI Bug 单交给 `ui_dev_agent` 修复场景布局！ |

### 2.2 控制台 `SCRIPT ERROR` 清理清单（目标：0 SCRIPT ERROR）

实测全量运行中存在以下 `4` 处测试脚本调用了已废弃属性/方法而产生的控制台 `SCRIPT ERROR`（需同步修正）：

1. [test_bug_115_sealed_row_brightness.gd:189](file:///e:/GameStudyProject/EternalDecks/tests/bugfix/test_bug_115_sealed_row_brightness.gd#L189)：调用了已不存在的 `board.state_machine.enter_craft_mode(...)` ➔ 对齐 `#108 InputStateMachine` 现行公开 API（如通过工坊按钮点击或状态机合法触发入口进入合成态）。
2. [test_qa_bug_67_68_acceptance.gd:241](file:///e:/GameStudyProject/EternalDecks/tests/qa/test_qa_bug_67_68_acceptance.gd#L241)：访问了已从 `BoardView` 迁出的 `board_view.action_feedback_updated` ➔ 对齐 `#104` 后的反馈信号或 `BoardFeedbackPresenter` 接口。
3. [test_qa_bug_81_camp_reward_acceptance.gd:121,125](file:///e:/GameStudyProject/EternalDecks/tests/qa/test_qa_bug_81_camp_reward_acceptance.gd#L121-L125)：访问了 `FieldState` 上已废弃的属性 `seal_bonus_awarded` ➔ 对齐现行营地奖励/行封印状态字段（如 `pending_camp_reward_card_id`、`row_sealed`、`row_laps` 等）。
4. [test_qa_task_94_98_sync_and_gem_vfx.gd:407](file:///e:/GameStudyProject/EternalDecks/tests/qa/test_qa_task_94_98_sync_and_gem_vfx.gd#L407)：调用了 `SceneRouter` 上不存在的 `set_game_mode(...)` ➔ 改为 `main.router.current_mode = ...` 或经 `GameSession` 设置。

---

## 3. 测试套件整理与归档规范

### 3.1 `tests/legacy/` 清理与覆盖率核验结论

经逐行比对，`tests/legacy/` 下的 `3` 个脚本均为早期 `extends SceneTree` 原型测试（未被 `run_all_tests.gd` 纳入调度），且包含早已被官方母本废弃的旧数字（如 `available_hearts == 2`、`jewel_count == 0`、`River Bonus >= 6`）：

| 待清理文件 | 现行替代套件 | 覆盖核验结论 | 处置方式 |
| :--- | :--- | :--- | :--- |
| [tests/legacy/test_task21_22.gd](file:///e:/GameStudyProject/EternalDecks/tests/legacy/test_task21_22.gd) | [tests/core/test_task21_22.gd](file:///e:/GameStudyProject/EternalDecks/tests/core/test_task21_22.gd) + [tests/core/test_savedata_and_replay.gd](file:///e:/GameStudyProject/EternalDecks/tests/core/test_savedata_and_replay.gd) | 100% 覆盖（现行套件额外覆盖 `STAGE_ZONE` 与 `CF-01~CF-04` 契约保护） | **物理删除** |
| [tests/legacy/test_task23_rules.gd](file:///e:/GameStudyProject/EternalDecks/tests/legacy/test_task23_rules.gd) | [tests/core/test_field_rules.gd](file:///e:/GameStudyProject/EternalDecks/tests/core/test_field_rules.gd) + [tests/core/test_official_rules.gd](file:///e:/GameStudyProject/EternalDecks/tests/core/test_official_rules.gd) | 100% 覆盖（左对齐、递增、诅咒拦截、解咒、合法行动枚举均已覆及） | **物理删除** |
| [tests/legacy/test_engine_integration.gd](file:///e:/GameStudyProject/EternalDecks/tests/legacy/test_engine_integration.gd) | [tests/core/test_official_rules.gd](file:///e:/GameStudyProject/EternalDecks/tests/core/test_official_rules.gd) + [tests/qa/test_full_game_simulation.gd](file:///e:/GameStudyProject/EternalDecks/tests/qa/test_full_game_simulation.gd) | 100% 覆盖（legacy 中的 6 张河流规则与旧版诅咒名已过时） | **物理删除** |

> **根目录旧辅助入口处置**：
> - `tests/run_all_tests.gd` 确立为**唯一权威全量与分套件调度器**；
> - `tests/run_tests.gd` 与 `tests/smoke_ui_test.gd`（仍在直接读取已重构的旧版 `main_node.board_view` 启动态）若不再需要独立维护，移入 `tests/tools/` 或在确认无外部脚本引用后清理，避免开发者误运行过时入口。

### 3.2 四大角色套件物理正交边界与去重规范

依据 [AGENTS.md](file:///e:/GameStudyProject/EternalDecks/AGENTS.md) 第七章第 4 条，各测试目录严格遵循职责正交、禁止跨界堆叠：

| 目录 | 责任人 | 核心职责边界 | 命名规范（新用例强制执行） | 严禁事项 |
| :--- | :---: | :--- | :--- | :--- |
| `tests/core/` | `core_dev_agent` | 纯 `RefCounted` 离散规则、数据模型、状态机、序列化与回放单测 | `test_<domain>_<topic>.gd`<br>（例：`test_field_rules.gd`） | 严禁挂载 `.tscn` 场景或依赖 `SceneTree` UI 节点（注：历史遗留 `test_stage_a_flow_verification.gd`、`test_campaign_stage_selection_flow.gd`、`test_autoload_services.gd` 中涉及 UI 场景挂载的子测试应逐步迁入 `tests/ui/` 或 `tests/qa/`） |
| `tests/ui/` | `ui_dev_agent` | 控件生命周期、Presenter 契约、动效缓动、拖拽与悬停交互测试 | `test_<ui_module>_<topic>.gd`<br>（例：`test_board_presenters.gd`） | 严禁编写纯底层伤害/配方数值规则推导断言 |
| `tests/bugfix/` | `bugfix_agent` | 针对明确 Bug ID 的**轻量级秒级防回归测试**（仅覆盖触发病灶与直接邻接条件） | `test_bug_<id>_<brief_slug>.gd`<br>（例：`test_bug_96_gem_recipe_selection.gd`） | 严禁在此目录拷贝粘贴大型 E2E 多回合仿真或全树几何审计 |
| `tests/qa/` | `qa_agent` | 独立端到端验收、多回合对局仿真、1080p 几何审计、极端边界与模糊测试 | `test_qa_<domain_or_scenario>.gd`<br>（例：`test_qa_deterministic_fuzzing.gd`） | 严禁 1:1 复制粘贴 `bugfix/` 或 `ui/` 中的单元测试断言；只做端到端组合链路、边界逆向与全局不变量打压 |

#### 跨目录重复用例去重与归档规则
1. **禁止以 Task 编号作为长期命名**：所有新建测试脚本必须按**功能域/场景主题**命名（禁止再新增 `test_task_XX_*` 或 `test_qa_task_XX_*`）。现有历史 `test_task_*` / `test_qa_task_*` 文件若与 `bugfix/` 或 `ui/` 存在重复：
   - **合并原则**：`bugfix/` 保留最小病灶回归（< 30 断言，秒级），`qa/` 保留跨模块 E2E 与压力测试；移除 `qa/` 中逐行复制自 `ui/`/`bugfix/` 的单组件白盒断言，改为引用场景级黑盒交互断言。
   - **安全校验**：任何合并或重命名操作前后，必须核对对应功能路径的分支覆盖与总有效断言覆盖不降。
2. **明确成对排查清单**（以下成对文件须在本次整理中核对并消除纯粹的拷贝冗余）：
   - `#67 / #68`：`bugfix/test_bug_67_*`, `bugfix/test_bug_68_*` vs `qa/test_qa_bug_67_68_acceptance.gd`
   - `#74`：`bugfix/test_bug_74_*` vs `qa/test_qa_bug_74_ability_card_acceptance.gd`
   - `#96`：`bugfix/test_bug_96_*` vs `qa/test_qa_bug_96_gem_recipe_selection.gd`
   - `#97`：`bugfix/test_bug_97_*` vs `qa/test_qa_bug_97_river_rare_z_order.gd`
   - `#100`：`ui/test_bug_100_*` vs `qa/test_qa_bug_100_vortex_card_views.gd`
   - `#103`：`bugfix/test_bug_103_*` vs `qa/test_qa_bug_103_clockwise_seat_layout.gd`
   - `#115`：`bugfix/test_bug_115_*` vs `qa/test_qa_task_115_sealed_row_brightness.gd`
   - 以及 `ui/test_task_*` 与 `qa/test_qa_task_*`（82、83、93、99、101、102、104）中重复的白盒单组件断言。

---

## 4. 确定性 / 不变量模糊测试设计（Deterministic Fuzzing & Invariant Testing）

利用 `scripts/core/` 完全 `RefCounted`、无 UI 依赖及 `PRD #109` 已落地的 `ReplayLog` / `ReplayRunner` / `compute_state_hash()` 架构优势，在 `tests/qa/test_qa_deterministic_fuzzing.gd` 建立一套高吞吐、可比特级复现的确定性模糊测试引擎。

### 4.1 架构与随机源隔离铁律

```text
+-----------------------------------------------------------------------+
|  DeterministicFuzzer (tests/qa/test_qa_deterministic_fuzzing.gd)      |
|                                                                       |
|  [fuzz_rng: RandomNumberGenerator]  <--- 独立种子，只选命令，绝不碰引擎  |
|          │                                                            |
|          ▼                                                            |
|  engine.get_legal_actions() ──► 加权采样合法命令 / 周期性负向探针        |
|          │                                                            |
|          ▼                                                            |
|  engine.execute_command(cmd)                                          |
|          │                                                            |
|          ▼                                                            |
|  InvariantAuditor.check_all(state)  <--- 每步强制校验 INV-01 ~ INV-08  |
|          │                                                            |
|          ▼ (终局 / 到达步数上限)                                        |
|  ReplayRunner.replay_all(engine.get_replay_log(), true)  <--- INV-09  |
+-----------------------------------------------------------------------+
```

- **双随机源严格隔离**：
  - 引擎内部随机源 `state.rng`（种子 `match_seed`）仅用于发牌、洗牌、标准模式动态地形与 D4 随机永恒者抽取；
  - 模糊测试动作采样器 `fuzz_rng: RandomNumberGenerator` **必须独立实例化**，使用确定性派生种子（例如 `fuzz_rng.seed = match_seed ^ 0x9E3779B97F4A7C15`），**严禁直接调用 `state.rng` 或全局 `randi()`/`randf()`**，确保回放与复现不受测试采样器干扰。

### 4.2 种子矩阵与运行配置契约

#### 1. 标准门禁种子矩阵（Default CI Gate — 共 12 局，纳入 `--suite=qa` 与全量测试）
默认运行必须覆盖全部玩法模式、人数与难度组合，并强制包含极端 64 位种子与 `randomize_eternals = true`（确保 12 位永恒者全数进入模糊测试采样空间）：

| 组别 | 局数 | 游戏模式 (`GameMode`) | 难度 (`Difficulty`) | `randomize_eternals` | 固定种子列表（含高精度 64-bit 边界） |
| :--- | :---: | :--- | :--- | :---: | :--- |
| **G1-单人全难度** | 4 | `SOLO_GOLEMS` (3 魔像) | `NOVICE`, `STANDARD`, `VETERAN`, `EXPERT` 各 1 | `false` / `true` 交替 | `100001`, `20261201`, `9007199254740993` (`2^53+1`), `777777` |
| **G2-2人合作** | 2 | `MULTIPLAYER_PASS_PLAY` (2P) | `STANDARD`, `VETERAN` | `true` | `200001`, `200002` |
| **G3-3人合作** | 3 | `MULTIPLAYER_PASS_PLAY` (3P) | `NOVICE`, `STANDARD`, `EXPERT` | `false` / `true` | `300001`, `300002`, `300003` |
| **G4-4人合作** | 3 | `MULTIPLAYER_PASS_PLAY` (4P) | `NOVICE`, `VETERAN`, `EXPERT` | `true` | `400001`, `400002`, `400003` |

#### 2. CLI 参数扩展（支持深度压力与单种子精确复现）
- `--fuzz-runs=<N>`：扩展运行局数（例如 Nightly CI 传 `--fuzz-runs=100`，前 12 局使用上述黄金矩阵，第 `13..N` 局按确定性公式 `base_seed + idx * 7919` 轮流覆盖各模式与难度）；
- `--fuzz-seed=<S>`：仅复现指定单一种子 `S` 并开启详细步骤轨迹日志，便于开发/Bugfixer 秒级定位故障。

### 4.3 动作覆盖与加权探索策略

若采用纯均匀随机，大量可用合法动作集中在 `PlayCardCommand (RIVER)`，极易导致对局在 20 步内快速抽空 `river_rare_deck` 暴毙，无法探索到高圈数封印、宝石解咒与能力卡挂起态。因此采用**分层加权采样（Weighted Valid Action Sampling）**：

1. **常规态 (`Phase.NORMAL`) 动作桶权重分配**：
   - **桶 A — 场域出牌**（`PlayCardCommand.DestinationType.FIELD`）：**权重 38%**（核心推进器：推动行满清行、唤醒神明、4 圈封印与地形规则交锋）；
   - **桶 B — 宝石工坊合成**（`CraftJewelCommand`）：**权重 24%**（触发 8 大配方消耗、神座指定解咒、以及配方 8 奇迹星星）；
   - **桶 C — 能力卡释放**（`PlayCardCommand` 至 `STAGE_ZONE` / `VORTEX`）：**权重 18%**（覆盖 A 组集星与 B/C 组 8 位能力卡全部解算分支，含女巫免费净化的可选配方与克拉肯/美杜莎选牌）；
   - **桶 D — 协同与圆片**（`GiveCardCommand` / `UseInsightCommand`）：**权重 12%**（检验心心扣减、骷髅加税、单人免费抽牌与手牌上限边界）；
   - **桶 E — 生命之河出牌**（`PlayCardCommand.DestinationType.RIVER`）：**权重 8%**（保底泄牌与触发 5 张满溢抽 R 牌）。
   - *注*：仅从当前非空动作桶中按归一化权重抽取桶，再从桶内均匀随机选出 1 条命令；若所有合法行动为空，则立即检查 `ObjectiveTracker.check_seat_legal_actions(state, state.current_seat_id)` 或确认对局正常进入 `is_game_over == true`（绝不允许出现"合法行动为空但游戏既不结束也不推进"的静默死锁）。
2. **挂起态专职驱动**：
   - 当 `state.phase` 处于 `AWAITING_REVIVAL_CHOICE`、`AWAITING_CAMP_REWARD_TARGET`、`AWAITING_MUMMY_DRAW` 或 `AWAITING_GHOST_DISCUSSION` 时，`RuleEngine.get_legal_actions()` 仅返回对应专职命令；模糊器随机从中采样 1 条执行并校验挂起态是否正确退出或步进（如木乃伊连续抽至 `pending_mummy_draws_left == 0` 或全库抽空自动解除）。
3. **周期性负向抗性探针（Negative Fuzz Probes，每局随机穿插 `3~5` 次）**：
   - 构造必然非法的畸形命令并调用 `engine.execute_command(bad_cmd)`：
     - 非当前激活席位提交命令（`seat_id = (current_seat + 1) % player_count`）；
     - 不存在的卡牌 ID（`card_instance_id = 999999`）或属于其他玩家手牌的卡牌；
     - 处于 `AWAITING_*` 挂起态时强行发送普通 `PlayCardCommand`；
     - 向已封印行（`field.is_row_sealed(r) == true`）发送落牌命令。
   - **硬性断言**：`res.is_valid == false` **且** 调用前后 `state.compute_state_hash()` 必须**比特级完全一致**（验证 `ActionTransaction` / 前置校验绝不产生任何半途状态脏写）。
4. **中盘存档往返穿插校验（Mid-Match Save/Restore Check）**：
   - 在每局第 `10~20` 步之间（当 `state.phase != Phase.AWAITING_PRESENTATION` 且未终局时），执行一次 `var save := engine.export_save_data()`，将 `save` 注入全新 `GameEngine.new().restore_from_save_data(save)`，分别继续执行后续相同动作序列至终局，断言两者终局 `compute_state_hash()` 完全一致。

### 4.4 核心不变量断言清单 (`INV-01 ~ INV-10`)

每一局从开局初始化后开始，以及**每一步 `execute_command()` 成功后**，必须立即执行以下全部不变量断言：

| 不变量 ID | 名称 | 精确断言表达式 / 规则契约 |
| :---: | :--- | :--- |
| **`INV-01`** | **全局卡牌单容器唯一性** | `state.verify_state_invariants().is_valid == true`（`card_instances` 中每个 `instance_id` 有且仅出现在 1 个有效容器中，计数严格为 `1`，无复制、无丢失、无幽灵 ID）。 |
| **`INV-02`** | **全局与席位资源非负与守恒** | 1. `state.resources.available_hearts >= 0` 且 `spent_hearts >= 0` 且 `available_hearts <= max_hearts` 且 `available_hearts + spent_hearts <= max_hearts`；<br>2. `0 <= state.resources.jewel_count <= state.resources.max_jewels`；<br>3. `0 <= state.resources.star_count <= 6`，且在 Stage A 中 `star_count` 等于 `stars_achieved` 中 `true` 的数量；<br>4. 对所有 `p in state.players`：`p.insight_tokens >= 0`。 |
| **`INV-03`** | **席位索引与回合单调性** | 1. `0 <= state.current_seat_id < state.players.size()`；<br>2. `state.turn_count >= 1` 且严格非递减（`turn_count >= prev_turn_count`）。 |
| **`INV-04`** | **场域容量、连续性与封印一致性** | 对每一行 `r in 0..2`：<br>1. `4 <= field.get_row_capacity(r) <= 6`，`0 <= field.get_row_laps(r) <= 4`；<br>2. 槽位连续性：在 `[0 .. capacity-1]` 范围内，一旦出现空槽（`-1`），其右侧所有槽位必须全为 `-1`（不存在中间空洞）；<br>3. 若 `field.is_row_sealed(r)` 为 `true`，则 `field.get_row_laps(r) == 4` 且该行所有槽位均为 `-1`（清行后封印），且 `get_legal_actions()` 不得生成向该行落牌的 `PlayCardCommand`。 |
| **`INV-05`** | **复苏神殿与永恒者状态机一致性** | 1. `state.revival_shrine.size() <= 9`，且无重复 `eternal_id`；<br>2. 凡在 `revival_shrine` 中的 `et_id`，其 `EternalState.status` 必为 `REVIVED` 或 `PURIFIED`（非 `UNREVIVED`），且 `exclusive_deck.is_empty()`（8 张专属牌已悉数洗入触发者牌库）；<br>3. 凡仍在 `row_eternal_stacks[r]` 中的 `et_id`，其状态必为 `UNREVIVED`/`SLEEPING`，且 `exclusive_deck.size() == 8`。 |
| **`INV-06`** | **生命之河与宝石配方边界** | 1. 每步动作结算完成后，`state.river_cards.size() < 5`（因第 5 张落河须当步触发满溢清空并抽 R 牌）；<br>2. `state.used_recipes.size() <= 8`，且所有元素唯一不重复、均属于 `RuleEngine.ALL_RECIPES`。 |
| **`INV-07`** | **挂起态上下文闭合性** | 1. 当 `phase == NORMAL` 时：`pending_revival_row == -1`、`pending_revival_candidates.is_empty()`、`pending_camp_reward_card_id == -1`、`pending_mummy_draws_left == 0`、`pending_ghost_seat == -1`；<br>2. 当处于任一 `AWAITING_*` 挂起态且未终局时，`get_legal_actions()` 必非空，且全部合法动作均为对应专职命令类型。 |
| **`INV-08`** | **终局不可逆与合法行动非空性** | 1. 一旦 `is_game_over == true`，`game_over_reason != ""`，且后续不可变回 `false`；若 `is_victory == true`，必有 `resources.star_count >= resources.target_stars`；<br>2. 若未终局（`is_game_over == false`），单步最多不超过 `MAX_STEPS_PER_MATCH = 300`，且若 `get_legal_actions()` 为空，则调用回合前检后必须正确触发判负终局，绝不静默僵死。 |
| **`INV-09`** | **同种子同序列回放确定性** | 每局结束（或到达步数上限）后，调用 `ReplayRunner.replay_all(engine.get_replay_log(), true)` 必须返回 `ok == true`，且 `final_state_hash` 与原始对局完全一致。 |
| **`INV-10`** | **零静默吞错与可复现故障包** | 任意不变量断言失败时，立即中止当前局并打印结构化复现报告（含 `seed_val`、`config`、`step_index`、`last_cmd`、`invariant_id`、`error_detail`）。 |

### 4.5 运行时长预算与性能约束

| 运行模式 | CLI 调用方式 | 局数 × 最大步数 | 耗时预算 (Headless) | 门禁定位 |
| :--- | :--- | :---: | :---: | :--- |
| **标准门禁模式（默认）** | `--suite=qa` 或全量 `run_all_tests.gd` | `12` 局 × `250` 步 | **≤ 3.0 秒**（硬上限 `5.0` 秒） | 纳入每次提交与合并必跑门禁 |
| **深度压力模式（Nightly）** | `--file=res://tests/qa/test_qa_deterministic_fuzzing.gd --fuzz-runs=100` | `100` 局 × `300` 步 | **≤ 25.0 秒**（硬上限 `40.0` 秒） | 每日定时 / 重大核心重构后深度打压 |
| **单种子精准调试模式** | `--file=res://tests/qa/test_qa_deterministic_fuzzing.gd --fuzz-seed=<S>` | `1` 局 × `300` 步 | **< 0.5 秒** | 故障秒级复现与靶向修复 |

---

## 5. 数据原型契约与调度器扩展

### 5.1 模糊测试配置与报告契约（`tests/qa/test_qa_deterministic_fuzzing.gd` 内部轻量类）

```gdscript
class FuzzRunConfig extends RefCounted:
    var seed_val: int = 0
    var run_config: StageRunConfig = null
    var max_steps: int = 250
    var enable_negative_probes: bool = true
    var enable_mid_match_save_check: bool = true
    var enable_replay_verification: bool = true

class FuzzRunResult extends RefCounted:
    var passed: bool = true
    var seed_val: int = 0
    var steps_executed: int = 0
    var is_game_over: bool = false
    var is_victory: bool = false
    var game_over_reason: String = ""
    var final_state_hash: String = ""
    var failed_invariant_id: String = ""
    var failure_detail: String = ""
    var last_command_summary: String = ""
    var elapsed_ms: int = 0
```

### 5.2 `tests/run_all_tests.gd` 调度器接口约定

1. **保持既有分套件过滤**：
   - `--suite=core`：运行 `res://tests/core/`
   - `--suite=ui`：运行 `res://tests/ui/`
   - `--suite=bugfix`：运行 `res://tests/bugfix/`
   - `--suite=qa`：运行 `res://tests/qa/`
   - `--file=<path>`：单独运行指定测试脚本
2. **新增模糊测试参数透传**（供 `TestQADeterministicFuzzing` 从 `OS.get_cmdline_user_args()` 读取）：
   - `--fuzz-runs=<int>`：覆盖默认 `12` 局数（最小 `1`，最大无硬限）；
   - `--fuzz-seed=<int>`：仅运行单一种子并输出精简逐回合轨迹。
3. **退出码严格保障**：`total_failed == 0` 退出码 `0`，否则退出码 `1`，供 CI 脚本直接判定门禁通过与否。
4. **生命周期防泄漏守则**：所有在 `tests/ui/` 或 `tests/qa/` 中挂载的 `Control`/`Node` 必须通过 `remove_child` + `free()`（或 `queue_free()` 后等待足够帧数）完全清理，逐步消除退出时的 RID / ObjectDB 泄漏报错。

---

## 6. 验收标准 (`AC-1 ~ AC-4`)

- [ ] **`AC-1`（全量测试 100% 绿灯与脏错误清零）**：
  - 修复本文第 2.1 节所列 `5` 个测试文件共 `8` 条历史失效断言（含 `UIGeometryAuditor` 隐藏子树剪枝及 `test_qa_geometry_audit.gd` 标准 1080p 挂载修复），以及第 2.2 节 `4` 处控制台 `SCRIPT ERROR`；
  - 执行全量 `tests/run_all_tests.gd` 达到 `failed_count == 0`、通过率 **`100.00%`**，且不以删减有效业务断言或放宽规则为代价。
- [ ] **`AC-2`（测试目录清理与归档卫生）**：
  - `tests/legacy/` 中 `3` 个过时脚本确认已被现行核心套件 100% 覆盖后物理清理；
  - 清理并去重 `tests/bugfix/` 与 `tests/qa/`、`tests/ui/` 之间的 1:1 冗余拷贝断言；
  - 四大角色测试目录（`core/`、`ui/`、`bugfix/`、`qa/`）职责边界清晰、通过率均 100%，有效断言覆盖核心路径不降；建立测试目录命名与归档规范。
- [ ] **`AC-3`（确定性/不变量模糊测试上线）**：
  - 交付 `tests/qa/test_qa_deterministic_fuzzing.gd`；
  - 默认门禁跑通 `>= 12` 个黄金种子（覆盖单人 4 难度 + 2P/3P/4P 多人 + `randomize_eternals=true` + 64 位边界种子 + 全部 4 类挂起态）；
  - 每步强制校验 `INV-01 ~ INV-08` 与负向非法命令抗性探针，中盘存档往返一致，并调用 `ReplayRunner.replay_all` 通过 `INV-09` 确定性回放校验；
  - 默认 12 局模糊测试总耗时 **`<= 5.0` 秒**（目标 `<= 3.0` 秒）。
- [ ] **`AC-4`（CI 分套件运行与可复现报告机制）**：
  - 分别执行 `--suite=core`、`--suite=ui`、`--suite=bugfix`、`--suite=qa` 均独立绿灯退出（Exit Code `0`）；
  - 验证 `--fuzz-runs=30` 与 `--fuzz-seed=9007199254740993` 参数均能正确生效且结果比特级可复现；
  - 故意注入一次违规（仅在单元测试中通过临时断言或探针验证故障包格式）时能打印完整的 `seed_val + config + step_index + invariant_id` 一键复现信息。
