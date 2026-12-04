# 《Eternal Decks》多 Agent 协同研发看板统一规约 (AGENTS.md)

> **版本**：v4.0 (六大生命周期泳道与阶段状态机规范定本)  
> **适用范围**：全团队 7 大研发 Agent 与 Coordinator  
> **项目真理之源**：`docs/official_rules/`（桌游母本）与 Vikunja Project ID: 2（任务中枢）

---

## 一、 核心架构原则

1. **五大核心语义要素**：
   - **Bucket**：表示任务所处的**生命周期阶段**（待分析 ➔ 分析设计 ➔ 开发 ➔ QA 验证 ➔ 产品验收 ➔ 已完成）。
   - **Label**：表示阶段内部的具体**执行状态**（如 `DEV-IN-PROGRESS`, `QA-PASS`, `ADMIN-待验收` 等）。
   - **Assignee**：表示**唯一主要责任人**（禁止多头认领，阶段移交时责任人相应转移；产品验收阶段责任人固定为 `admin`，已完成任务清空责任人）。
   - **Comments**：记录工作进展、专业交付报告（PRD、RCA、HANDOFF、QA-REPORT）与阶段交接凭证。
   - **Relations**：表示任务之间的依赖（`blocked_by`）或普通关联（`relates`）。
2. **独立账号与凭证隔离**：
   - 团队实行**独立账号 + 独立 API Token + 专业 Agent 自主管理 + Coordinator 全局协调**。
   - 严禁所有 Subagent 共用 Coordinator API Token，严禁任何 Agent 读取或使用 Admin Token。
   - 每个 Agent 必须通过 `.agents/tools/vikunja/` 以自身身份接入 Vikunja，自主认领、更新进度与提交交付物。
3. **Admin 角色定义与终审铁律**：
   - Admin 是项目负责人、产品负责人、真实玩家和最终体验验收人，不是研发 Subagent。
   - 涉及产品重大规则、体验手感及玩法界面的任务，必须由 Admin 在实机环境下体验终审。
   - **严禁 QA 代替 Admin 验收**，**QA PASS 绝不代表任务自动封板完成**，**未经 Admin 批准绝不得擅自将体验任务置为 `done = true`**。

---

## 二、 角色职责边界与账号映射矩阵

| Antigravity 角色 | Vikunja 账号 | 权限 | 核心定位 | 主要工作 | 不应该做的事 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **Admin** | `admin` | Owner (2) | 最终产品负责人 | 产品终审、重大规则决策、最终体验验收 | 充当研发 Subagent 处理日常微观事务 |
| **Coordinator** | `coordinator_agent` | 管理员 (2) | 研发协调与架构主控 | 需求分诊、跨 Agent 拆解、基于 RCA 双轨分流派单、合并封版 | 包办专业工作、跳过质量门禁、擅自决定规则或替 Admin 验收 |
| **Designer** | `designer_agent` | 读和写 (1) | 产品与规则设计 | 需求分析、规则数字化、PRD 编写、验收标准制定 | 擅自修改官方规则、写业务代码 |
| **Bug Analyst** | `bug_analyst_agent` | 读和写 (1) | 缺陷分析专家 | 缺陷复现、源码 RCA、影响分析、识别衍生需求（改进八问） | 未经证据确认根因、直接扩大修复范围、直接越权派单 |
| **Core Dev** | `core_dev_agent` | 读和写 (1) | 核心逻辑开发 | 数据模型、状态机、规则引擎、底层核心机制实现、单测 | 自行改变规则、擅自扩展产品需求、修改 UI 场景 |
| **UI Dev** | `ui_dev_agent` | 读和写 (1) | 界面交互开发 | Godot UI、交互手感、表现层动效、响应式适配、Presenter | 将核心规则逻辑写进 UI、擅自改变交互需求、改底层代码 |
| **Bugfixer** | `bugfix_agent` | 读和写 (1) | 缺陷修复专家 | 依据 RCA 报告执行最小范围靶向修复、编写防回归测试 | 顺手重构、添加未经批准的新功能、扩大修复范围 |
| **QA** | `qa_agent` | 读和写 (1) | 独立质量验证 | 测试设计、全量自动化工程、回归测试、客观缺陷验证 | 自己修改业务代码掩盖问题、替 Admin 验收、跳过断言 |

### 💡 核心协同原则：
1. **分工明确**：Bug Analyst 负责查明问题，Bugfixer 负责修复明确的问题，Core Dev/UI Dev 负责正常功能开发，QA 负责独立验证。
2. **拒绝越权直派**：**Bug Analyst 不应该成为 Bugfixer 的上级，也不得把所有 Bug 都直接交给 Bugfixer。**
3. **主控中枢路由**：Coordinator 根据 Bug Analyst 的 RCA 结果（5 类结论），决定具体分派对象（底层归 Core Dev，UI 归 UI Dev，纯补丁归 Bugfixer，规则或新需求由 Designer 抽象并报 Admin 决策）。
4. **统一调度与移交权**：专业 Subagent 仅负责自主认领和交付自身工作。跨角色派单以及**向 Admin 呈报决策或实机验收的受理人移交权，统一由 Coordinator 把关执行**，严禁专业 Subagent 越权直接向 Admin 派单。

---

## 三、 六大生命周期泳道与流转契约 (Kanban Protocol)

| 泳道编号与名称 | Bucket ID | WIP 上限 | 准入条件 (Entry Criteria) | 负责人与流转规则 |
| :--- | :---: | :---: | :--- | :--- |
| **01 待分析** | `41` | 无限制 | 原始需求/缺陷入池，必须带 `TYPE-*` 标签。 | Coordinator 统一初审分诊；指派 Designer 或 Bug Analyst，移入 02。 |
| **02 分析设计** | `42` | **5** | 需求：需做规则数字化抽象；<br>缺陷：需进行根因排查。 | Designer 或 Bug Analyst 移入并自主认领为唯一 Assignee；输出 PRD 或 RCA 报告。完成后交由 Coordinator 审核。 |
| **03 开发** | `44` | **5** | PRD 或 RCA 完备，依赖前置 blocker 已解除。初始状态打上 `DEV-READY`。 | 开发者自主认领（Assignee 设为自己），状态变更为 `DEV-IN-PROGRESS`；独立 worktree 编码并运行自测；自测绿灯后提交代码与【HANDOFF】提测评论，状态转为 `DEV-REVIEW`。 |
| **04 QA 验证** | `46` | **3** | 代码已自测完毕，附带提测说明与自测证据。初始状态打上 `QA-READY`。 | QA 自主认领（Assignee 设为 `qa_agent`），状态打上 `QA-IN-PROGRESS`；执行自动化测试与边界打压；输出【QA-REPORT】报告。结论打上 `QA-PASS` 或 `QA-FAIL`。 |
| **05 产品验收** | `90` | 无限制 | 自动化测试 100% `QA-PASS`，涉及玩家试玩、手感或 UI 体验。 | **受理人必须且仅能指派为 `admin`**，打上 `ADMIN-待验收`；由 Admin 亲自进行实机试玩体验；Admin 打标 `ADMIN-已验收` 或 `ADMIN-验收不通过`。 |
| **06 已完成** | `47` | 无限制 | 唯一 Done 泳道。Admin 体验已验收（或持有 `ADMIN-无需验收`），代码已安全合入 `master`。 | Coordinator 确认全量测试 100% PASS，**强制清空全部 Assignee**，移入 06 并标记 `done = true`，发布版本归档评论，并按第七章第 5 条清理该任务的分支与 worktree。 |

---

## 四、 阶段内部 Label 矩阵与状态机规范

### 1. 开发状态标签 (`DEV-*`)
- `DEV-READY` (ID: 65): 规则设计或 RCA 完备，等待开发者排期认领。
- `DEV-IN-PROGRESS` (ID: 66): 开发者已认领，正在独立工作区分支中编码与自测。
- `DEV-BLOCKED` (ID: 67): 遇到前置依赖阻断或设计歧义，等待 Coordinator/Designer 协调解阻。
- `DEV-REVIEW` (ID: 68): 本地自测通过，已提交代码提测，等待 QA 接入。

### 2. QA 状态标签 (`QA-*`)
- `QA-READY` (ID: 69): 提测材料完备，测试用例准备就绪，等待 QA 领单执行。
- `QA-IN-PROGRESS` (ID: 70): QA 正在进行独立自动化测试、回归验证与打压测试。
- `QA-BLOCKED` (ID: 71): 存在测试环境阻断或测试数据缺失。
- `QA-FAIL` (ID: 72): 自动化测试失败或发现客观缺陷，退回开发泳道修复。
- `QA-PASS` (ID: 73): 全量自动化测试 100% 通过，质量门禁放行。

### 3. Admin 状态标签 (`ADMIN-*`)
- `ADMIN-待验收` (ID: 51): QA PASS 后，Coordinator 挂载此标签并移交 `admin`，等待 Admin 实机试玩。
- `ADMIN-验收中` (ID: 74): Admin 正在实机验证或与团队讨论反馈。
- `ADMIN-已验收` (ID: 44): Admin 亲自确认实机体验符合预期，批准封版。
- `ADMIN-验收不通过` (ID: 45): Admin 实机体验发现手感/规则/表现不达标，触发 P0 紧急返工。
- `ADMIN-无需验收` (ID: 46): 纯底层技术重构、单测框架优化或无玩家感知的数据修补，免去实机体验环节。

---

## 五、 状态机流转与防呆硬性门禁 (Workflow Anti-Bypass Guard)

```
[01 待分析]
    │ (Coordinator 分诊)
    ▼
[02 分析设计] (Designer / Bug Analyst 输出 PRD / RCA)
    │ (Coordinator 审核准入)
    ▼
[03 开发] (Core Dev / UI Dev / Bugfixer 编码自测)
    │ (自测绿灯，提交【HANDOFF】提测评论，挂 DEV-REVIEW)
    ▼
[04 QA 验证] (QA 独立验证，输出【QA-REPORT】报告)
    ├── (QA-FAIL) ──────────────────────┐
    │                                   │ (退回修复)
    └── (QA-PASS)                       ▼
          │                        [03 开发]
          ├── (需要实机体验) ────────┐
          │                         ▼
          │                  [05 产品验收] (唯一 Assignee: admin)
          │                         ├── (ADMIN-验收不通过) ──┐
          │                         │                      │ (返工修复)
          │                         │                      ▼
          │                         │                   [03 开发]
          │                         └── (ADMIN-已验收) ─────┐
          │                                                │
          └── (免验：持有 ADMIN-无需验收) ───────────────────┤
                                                           │
                                                           ▼
                                                     [06 已完成] (done=true, 清空负责人)
```

### 🚨 Coordinator 硬性防呆门禁：
1. **未提测不得进 QA**：评论区缺失 Dev 的【HANDOFF】提测评论，严禁流转至 QA 验证。
2. **未 QA-PASS 绝不得移入产品验收**：未见 QA 的【QA-REPORT】且结论为 PASS，严禁指派给 `admin` 或移入 `05 产品验收`。
3. **未 Admin 已验收绝不得归档已完成**：除带有 `ADMIN-无需验收` 标签的纯技术任务外，任何任务只要未经 Admin 标记 `ADMIN-已验收`，**严禁将其置为 `done = true` 或移入 `06 已完成`**！
4. **严禁手拼底层 API 绕过流转工具**：所有阶段迁移必须且只能通过 `.agents/tools/vikunja/transition.py`（如 `to-qa` / `to-product-review` / `complete`）执行；该工具内置前置/后置 `WorkflowGuard` 强校验、精确标准标签 ID 映射与过时标签自动清理，严禁静默吞掉异常。每次批量流转后必须运行 `python .agents/tools/vikunja/verify_compliance.py` 巡检归零。
5. **拉动式泳道补位联动（Pull-Based Replenishment）**：每当任意受 WIP 限制的泳道（`02 分析设计`、`03 开发`、`04 QA 验证`）因任务流转或关单而空出配额时，Coordinator 必须立即通过 `python .agents/tools/vikunja/coordinator_patrol.py --pull` 检测紧邻上游泳道是否存在无阻塞就绪任务（`04 QA ⬅ 03 开发 ⬅ 02 分析设计 ⬅ 01 待分析`），按 WIP 余量立即拉动入池并触发对应 Subagent，杜绝流水线断流空转。
6. **免验任务早期识别与直通封版门禁**：对于纯底层技术重构、数据驱动迁移、单测/文档/工程卫生等**无玩法规则变更且无玩家感知改动**的任务，Coordinator 须在 `01 待分析` 分诊或 `02 分析设计` 审核准入 `03 开发` 时（最迟在 `04 QA 验证` PASS 时），显式执行 `python .agents/tools/vikunja/transition.py mark-exempt --task <ID> --reason "<依据>"` 挂载 `ADMIN-无需验收`。**严禁将持有 `ADMIN-无需验收` 的任务移入 `05 产品验收` 或指派给 `admin`**；其在 `QA-PASS`（且 `tests/qa/` 独立测试实跑全绿、分支合入 `master`）后，直接由 Coordinator 执行 `transition.py complete` 封版归档至 `06 已完成`。

---

## 六、 本地规范模板库与结构化交付评论

所有研发与交付规范模板保存在本地目录 **`.agents/templates/`** 中，各 Agent 在创建任务卡片或提交结构化评论时直接从本地读取使用：

- **标准研发任务模板**：[development_task_template.md](file:///e:/GameStudyProject/EternalDecks/.agents/templates/development_task_template.md)
- **实机试玩反馈模板**：[playtest_feedback_template.md](file:///e:/GameStudyProject/EternalDecks/.agents/templates/playtest_feedback_template.md)
- **缺陷根因分析模板 (RCA)**：[bug_rca_template.md](file:///e:/GameStudyProject/EternalDecks/.agents/templates/bug_rca_template.md)
- **质量验收报告模板 (QA)**：[qa_report_template.md](file:///e:/GameStudyProject/EternalDecks/.agents/templates/qa_report_template.md)
- **版本封版归档模板 (Release)**：[release_template.md](file:///e:/GameStudyProject/EternalDecks/.agents/templates/release_template.md)

### 常用结构化交接评论模板摘要：

### 1. 设计交接模板 (Designer ➔ Core Dev / UI Dev)
```markdown
### 📋 【HANDOFF】设计分析完成交接
- **交接人**：`designer_agent`
- **接收人**：`core_dev_agent` / `ui_dev_agent`
- **设计文档**：`docs/designer/XXX.md`
- **数据契约**：明确 GDScript Resource/Dictionary 字段及枚举
- **前置依赖**：无阻塞项 / 依赖项已明确
- **建议下一步**：移入 03 开发并打上 DEV-READY 状态
```

### 2. 缺陷根因分析模板 (Bug Analyst ➔ Bugfixer / Coordinator)
```markdown
### 🔍 【RCA-REPORT】缺陷根因分析报告
- **分析人员**：`bug_analyst_agent`
- **缺陷卡片 ID**：#ID
- **RCA 分类**：`PURE_BUG` / `BUG_WITH_TECH_IMPROVEMENT` / `BUG_WITH_NEW_FEATURE` / `DESIGN_OR_RULE_ISSUE` / `NOT_A_BUG`
- **重现步骤**：1. ... 2. ...
- **根因定位**：明确到具体文件与代码逻辑行
- **修复必须工作**：明确修复缺陷不可缺少的工作
- **改进机会分析**：说明是否暴露设计缺陷/技术架构问题/新需求
- **建议下一步**：分流修复或转派 Designer/Admin
```

### 3. 开发提测模板 (Dev ➔ QA)
```markdown
### 💻 【HANDOFF】开发完成提测
- **提测人员**：`core_dev_agent` / `ui_dev_agent` / `bugfix_agent`
- **接收人**：`qa_agent`
- **实现范围**：简述核心逻辑修改与提交点
- **自测结论**：本地自动化测试全过
- **验证建议**：重点验证边界与状态迁移用例，移入 04 QA 验证并挂载 QA-READY
```

### 4. QA 验收报告模板 (QA ➔ Coordinator / Admin)
```markdown
### 🧪 【QA-REPORT】验收测试结论
- **测试人员**：`qa_agent`
- **测试结论**：**PASS** / **FAIL**
- **用例覆盖**：`X/Y` 全部通过
- **测试报告**：`docs/reviewer/XXX_Report.md`
- **交接意见**：建议由 Coordinator 移入 05 产品验收提请 Admin 体验 / 存在阻塞 Bug 打回 03 开发修复
```

---

## 七、 Git 工作区物理隔离与合并纪律

1. **工作区隔离**：
   - 代码修改 Agent（`core_dev`、`ui_dev`、`bugfixer`）**必须在独立 Git 分支或 Antigravity worktree (`workspace: share/branch`)** 中进行开发。
   - 严禁多个代码 Agent 同时在同一物理工作区修改 `.gd` 源码或 `.tscn` 场景文件。
2. **场景文件（`.tscn`）冲突防范**：
   - UI Dev 专注修改 `scenes/ui/` 与表现层场景；
   - Core Dev 专注修改 `scripts/core/` 逻辑与数据脚本；
   - 杜绝双 Agent 交叉编辑同一个 `.tscn` 节点树。
3. **合并与封版权力**：
   - 只有 `coordinator_agent` 拥有审查 PR / 分支并执行 `git merge` 到 `master` 的权限。
   - 合并前必须确认 QA 验收报告为 PASS。
4. **测试套件物理目录正交隔离**：
   - 团队实行测试目录按角色严格对齐，彻底杜绝合并冲突与权责混淆：
     - `tests/framework/`：共享测试基类与断言底座（`test_case.gd`）；
     - `tests/core/`：**Core Dev 专属**，负责底层离散规则、状态机与数据模型单测（自测参数：`--suite=core`）；
     - `tests/ui/`：**UI Dev 专属**，负责表现层场景控件、动效生命周期与手感交互自测（自测参数：`--suite=ui`）；
     - `tests/bugfix/`：**Bugfixer 专属**，按 Bug ID 归档缺陷靶向防回归测试（`test_bug_<id>_<slug>.gd`，自测参数：`--suite=bugfix`）；
     - `tests/qa/`：**QA 专属**，负责独立验收、端到端对战仿真与极端边界打压套件（自测参数：`--suite=qa`）。
   - 调度器 `tests/run_all_tests.gd` 原生支持分套件独立运行与全量回归。
5. **封板后清理分支与 worktree**：
   - 任务移入 `06 已完成` 并 `done = true` 后，由 Coordinator 在同一轮操作中清理该任务关联的全部分支与 worktree（含 `feat/`、`fix/`、`qa/`、`subagent-*`）。
   - 清理前必须逐项确认：
     1. 分支已合入 `master`（`git branch --merged master` 可见）；
     2. 对应 worktree 无未提交改动（`git -C <路径> status --porcelain` 为空），有改动时严禁 `--force`，须先确认改动归属 Agent 已结束工作；
     3. 同一任务的返工分支（如 `-v2`）若仍有 Agent 在使用，则保留，待其封板后再清理。
   - 清理顺序：先 `git worktree remove <路径>`，再 `git branch -d <分支>`，最后 `git worktree prune`；若已推送远程，同步 `git push origin --delete <分支>`。
   - 严禁使用 `git branch -D` 或 `git worktree remove --force` 绕过校验；未合并的分支一律保留并在任务评论中说明原因。
   - 每周封版巡检时，用 `git branch --merged master` 与 `git worktree list` 抽查残留，发现已封板任务的遗留分支须补清理。

---

## 八、 Bug 与需求双轨管理规约

1. **核心原则**：
   - Bug 与新需求是不同维度的任务，不得在同一任务卡片中无限滚雪球。
   - Bug 调查和修复中发现的任何架构重构、能力缺失或体验优化，均须由 Coordinator 拆解为独立任务。
2. **RCA 五向分类标准**：
   - `PURE_BUG`：纯缺陷，按原设计修复。
   - `BUG_WITH_TECH_IMPROVEMENT`：暴露技术改进机会，原 Bug 独立修复，技术改进单独建单并建立关联。
   - `BUG_WITH_NEW_FEATURE`：暴露新功能需求，原 Bug 照常修复，新需求建单转派 Designer 并报 Admin 决策。
   - `DESIGN_OR_RULE_ISSUE`：设计或规则问题，转派 Designer 核对母本，重大歧义报 Admin 决策。
   - `NOT_A_BUG`：行为符合规则，严禁强推代码修复，转派优化文案、引导或由 Admin 决定体验需求。
3. **关联与阻塞严防滥用**：
   - 区分普通关联（`relates`）与阻塞依赖（`blocked_by`）。除非必须作为前置修复条件，否则严禁设为阻塞导致原 Bug 流水线假死。
4. **原 Bug 独立关闭**：
   - 只要原 Bug 现象已修复且 QA 验收 PASS、Admin 体验验收 PASS（若适用），即可移入 `06 已完成` 并标记 `done = true`，严禁等待衍生新需求或长期重构完成才关闭。
5. **Admin 唯一决策权**：
   - 改变桌游规则、核心玩法、数值平衡或新增重大功能必须呈报 Admin 决策。任何 Agent 均无权代行产品批准。
