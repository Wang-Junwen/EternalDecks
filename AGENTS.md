# 《Eternal Decks》多 Agent 协同研发看板统一规约 (AGENTS.md)

> **版本**：v3.0 (Vikunja 独立账号驱动敏捷研发体系定本)  
> **适用范围**：全团队 7 大研发 Agent 与 Coordinator  
> **项目真理之源**：`docs/official_rules/`（桌游母本）与 Vikunja Project ID: 2（任务中枢）

---

## 一、 核心架构原则

1. **独立账号与凭证隔离**：
   - 团队实行**独立账号 + 独立 API Token + 专业 Agent 自主管理 + Coordinator 全局协调**。
   - 严禁所有 Subagent 共用 Coordinator API Token，严禁任何 Agent 读取或使用 Admin Token。
   - 每个 Agent 必须通过 `.agents/tools/vikunja/` 以自身身份接入 Vikunja，自主认领、更新进度与提交交付物。
2. **看板唯一留痕**：
   - 废止散落本地的 Handover 文件，一切需求、设计、缺陷、提测与验收必须在 Vikunja 卡片及结构化评论中完整闭环。
3. **Admin 角色定义**：
   - Admin 是项目负责人、产品负责人、真实玩家和最终体验验收人，不是研发 Subagent。涉及产品重大规则、试玩反馈验收均需由 Admin 终审。

---

## 二、 角色职责边界与账号映射矩阵

| Antigravity 角色 | Vikunja 账号 | 权限 | 核心定位 | 主要工作 | 不应该做的事 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **Admin** | `admin` | Owner (2) | 最终产品负责人 | 产品终审、重大规则决策、最终体验验收 | 充当研发 Subagent 处理日常微观事务 |
| **Coordinator** | `coordinator_agent` | 管理员 (2) | 研发协调与架构主控 | 需求分诊、跨 Agent 拆解、基于 RCA 双轨分流派单、合并封版 | 包办专业工作、成为单点操作瓶颈、擅自决定规则 |
| **Designer** | `designer_agent` | 读和写 (1) | 产品与规则设计 | 需求分析、规则数字化、PRD 编写、验收标准制定 | 擅自修改官方规则、写业务代码 |
| **Bug Analyst** | `bug_analyst_agent` | 读和写 (1) | 缺陷分析专家 | 缺陷复现、源码 RCA、影响分析、识别衍生需求（改进八问） | 未经证据确认根因、直接扩大修复范围、直接派单开发 |
| **Core Dev** | `core_dev_agent` | 读和写 (1) | 核心逻辑开发 | 数据模型、状态机、规则引擎、底层核心机制实现、单测 | 自行改变规则、擅自扩展产品需求、修改 UI 场景 |
| **UI Dev** | `ui_dev_agent` | 读和写 (1) | 界面交互开发 | Godot UI、交互手感、表现层动效、响应式适配、Presenter | 将核心规则逻辑写进 UI、擅自改变交互需求、改底层代码 |
| **Bugfixer** | `bugfix_agent` | 读和写 (1) | 缺陷修复专家 | 依据 RCA 报告执行最小范围靶向修复、编写防回归测试 | 顺手重构、添加未经批准的新功能、扩大修复范围 |
| **QA** | `qa_agent` | 读和写 (1) | 独立质量验证 | 测试设计、全量自动化工程、回归测试、客观缺陷验证 | 自己修改业务代码掩盖问题、替 Admin 验收 |

### 💡 核心协同原则：
1. **分工明确**：Bug Analyst 负责查明问题，Bugfixer 负责修复明确的问题，Core Dev/UI Dev 负责正常功能开发，QA 负责独立验证。
2. **拒绝越权直派**：**Bug Analyst 不应该成为 Bugfixer 的上级，也不得把所有 Bug 都直接交给 Bugfixer。**
3. **主控中枢路由**：Coordinator 根据 Bug Analyst 的 RCA 结果（5 类结论），决定具体分派对象（底层问题归 Core Dev，UI 归 UI Dev，纯补丁归 Bugfixer，规则或新需求由 Designer 抽象并报 Admin 决策）。
4. **统一调度与移交权**：专业 Subagent 仅负责自主认领和交付自身工作。跨角色派单以及**向 Admin 呈报决策或实机验收的受理人移交权，统一由 Coordinator 把关执行**，严禁专业 Subagent 越权直接向 Admin 派单。

---

## 三、 七大标准泳道准入与流转契约 (Kanban Protocol)

| 泳道编号与名称 | WIP 上限 | 准入条件 (Entry Criteria) | 负责人动作与流转规则 |
| :--- | :---: | :--- | :--- |
| **01 待分析** | 无限制 (0) | 原始需求/缺陷入池，必须带 `TYPE-*` 标签。 | Coordinator 统一初审与分诊；符合条件的指派 Designer 或 Bug Analyst。 |
| **02 分析设计** | **5** | 需求：需做规则数字化抽象；<br>缺陷：需进行根因排查。 | Designer 或 Bug Analyst 移入并自主认领（Assignee 设为自己）；输出 PRD 或 RCA 报告。 |
| **03 待开发** | 无限制 (0) | 规则完备（PRD/RCA 就绪），移除 `STATUS-NEEDS-DESIGN`，加 `STATUS-READY-DEV`。 | 就绪开发池。Core Dev / UI Dev / Bugfixer 预检依赖，向 Coordinator 确认后领单。 |
| **04 开发中** | **5** | 已领取任务，依赖项均已满足（无未解决的前置 blocker）。 | 开发者自主认领并移入；独立 Git 分支/worktree 编码与单测；完成后发起提测。 |
| **05 待验证** | **3** | 代码已自测完毕，附带提测说明与自测证据，加 `STATUS-READY-QA`。 | 就绪提测池。QA 检查提测物完整性，准备测试环境与测试用例。 |
| **06 验证中** | **3** | QA 开始测试执行。 | QA 自主认领并移入执行冒烟与打压测试；<br>• 纯底层技术修复 PASS 后通知 Coordinator 归档；<br>• **若涉及体验/规则/UI 验收**：QA 发布 PASS 建议并解绑自身；**由 Coordinator 审核后打上 `ADMIN-待验收` 并将 Assignee 正式指派给 `admin`**，保留在 06 等待 Admin 实机试玩。 |
| **07 已完成** | 无限制 (0) | 自动化测试 PASS，且若涉及 Admin 体验验收项已获 Admin 打标 `ADMIN-已验收`。 | Coordinator 强制解除全部受理人（重点解绑 admin 与研发 Agent），复核交付物与 Git 分支合并，移入 07 并标记 `done = true`，发布封版归档评论。 |

### 💡 Coordinator “启动工作”全景巡检与自动化调度 SOP
当用户发出“启动工作”或周期性心跳唤醒时，Coordinator 必须运行 `.agents/tools/vikunja/coordinator_patrol.py` 扫描看板全泳道，按以下优先级无死角闭环推进：
1. **打回项排查（P0 紧急返工）**：扫描带 `ADMIN-验收不通过` (Label ID: 45) 的任务，立即清除该打回标签，分析打回原因转入 `04 开发中`，指派对应 Dev 启动返工；
2. **已验收项归档（封版归档）**：扫描带 `ADMIN-已验收` (Label ID: 44) 且位于 `06 验证中` 的任务，执行代码合并审查，确认全量测试 100% PASS，标记 `done = true`，解除全部 Assignee，移入 `07 已完成`；
3. **01 待分析分流（新任务分诊）**：扫描入池任务，基于 `TYPE-Bug` 派给 `bug_analyst_agent`，`TYPE-Feature`/`TYPE-优化` 派给 `designer_agent`，移入 `02 分析设计` 并拉起 Subagent；
4. **02/04 挂起检查（防死锁唤醒）**：检查处于 `02 分析设计` 和 `04 开发中` 但无活跃 Subagent 的任务，自动唤醒拉起对应专业 Subagent；
5. **03 待开发推进（准入排期）**：检查 PRD/RCA 就绪的任务，在 WIP 配额内指派对应 Dev 并进入 `04 开发中`；
6. **06 实机提请验收**：代码与自动化测试全绿的体验/规则任务，挂载 `ADMIN-待验收` (Label ID: 51)，将 Assignee 指派给 `admin`，呈报用户实机验收。

---

## 四、 任务自主认领与并发防冲突机制

1. **认领优先原则**：
   - 专业 Agent 自主查询任务时，**优先处理 Assignee 已指派为自己的任务**。
2. **未分配任务认领流程**：
   - 专业 Agent 不得在未协调的情况下跨职责恶意抢单。
   - 当就绪泳道有未分配任务时，专业 Agent 检查自身 WIP 配额与技能匹配，向 Coordinator 报备后自主认领。
3. **并发防冲突校验**：
   - Agent 调用 `tasks.claim_task(task_id)` 时，系统自动检查最新 Assignee 列表。
   - 若已被其他成员认领，系统强制抛出冲突异常阻断，严防双 Agent 重复开发。

---

## 五、 本地规范模板库与结构化交付评论

为了保证看板的绝对整洁，所有研发与交付规范模板均保存在本地目录 **`.agents/templates/`** 中，各 Agent 在创建任务卡片或提交结构化评论时直接从本地读取使用，禁止在看板中堆积占位模板卡片：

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
- **建议下一步**：移入 03 待开发并排期实现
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
- **验证建议**：重点验证边界与状态迁移用例
```

### 4. QA 验收报告模板 (QA ➔ Coordinator / Admin)
```markdown
### 🧪 【QA-REPORT】验收测试结论
- **测试人员**：`qa_agent`
- **测试结论**：**PASS** / **FAIL**
- **用例覆盖**：`X/Y` 全部通过
- **测试报告**：`docs/reviewer/XXX_Report.md`
- **交接意见**：建议封版归档 / 存在阻塞 Bug 打回重新设计
```

---

## 六、 Git 工作区物理隔离与合并纪律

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

---

## 七、 Bug 与需求双轨管理规约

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
   - 只要原 Bug 现象已修复且 QA 验收 PASS，即可移入 `07 已完成` 并标记 `done = true`，严禁等待衍生新需求或长期重构完成才关闭。
5. **Admin 唯一决策权**：
   - 改变桌游规则、核心玩法、数值平衡或新增重大功能必须呈报 Admin 决策。任何 Agent 均无权代行产品批准。
