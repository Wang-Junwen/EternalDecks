# 《永恒牌》（Eternal Decks）多 Agent 协作体系与治理规范

> **文档标识**：`DOC-GOVERNANCE-2026-MULTIAGENT-V1`  
> **责任角色**：主控 Agent (Coordinator / Project Director)  
> **维护路径**：`docs/coordinator/Agent_Governance_And_Workflow.md`  
> **生效原则**：明确四权分立，专人专事，成果分类归档，工程严谨可控。

---

## 一、 协作模型核心原则

为了彻底避免“多角色交叉污染”、“文件无序堆叠”和“规则偏离”的混乱，本项目建立**四权分立的高效协作流水线**：

1. **主控负责全局体系与版本守卫（Coordinator）**：不直接写业务实现与细部推演，专职统筹目录结构、版本控制（Git）、任务派发与合规把关。
2. **策划负责方案深化与手感推演（Designer）**：基于官方母本深入推演关卡、交互、线框图与视听多汁感，输出冻结设计规约。
3. **审查负责独立挑刺与保真把关（Reviewer）**：以官方 27 张说明书母本为标尺，严审方案与代码，指出致命漏洞与规则偏离。
4. **开发与修复负责代码落地与测试（Developer / Fixer）**：直接修改 `scenes/`, `scripts/`, `tests/`，编写高质量、解耦、纯代码绘制的 GDScript 逻辑与自动化测试。
5. **产出物料分类归档原则**：除开发与修复 Agent 直接向工程目录（`scenes/`, `scripts/`, `tests/`）提交代码外，**其余所有 Agent 的产出成果必须存放在各自的专属目录下**，严禁在 `docs/` 根目录平铺文件！

---

## 二、 各 Agent 职能、边界与产出目录规范

```mermaid
flowchart TD
    Coordinator["【主控 Agent】\n统筹大局 / Git / 任务派发 / 规则仲裁\n产出目录: docs/coordinator/"]
    Official["【官方母本库】\n27 张说明书母本 / 主数据字典 / 物理桌布定本\n存放目录: docs/official_rules/"]
    Designer["【设计 Agent】\n玩法推演 / 场景流转 / UI 线框 / 多汁感\n产出目录: docs/designer/"]
    Reviewer["【审查 Agent】\n独立审查 / 找茬挑刺 / 规则保真校验\n产出目录: docs/reviewer/"]
    Developer["【开发与修复 Agent】\nGodot 4 纯代码实现 / 单元测试 / Bug修复\n直接修改: scenes/ | scripts/ | tests/"]

    Official --> Coordinator
    Official --> Designer
    Official --> Reviewer
    Coordinator -->|"下发设计任务"| Designer
    Designer -->|"提交设计规格书"| Reviewer
    Reviewer -->|"输出审查报告与整改清单"| Designer
    Reviewer -->|"审查合格 / 批准实施"| Developer
    Developer -->|"代码与单测就绪"| Coordinator
    Coordinator -->|"版本提交 / 阶段验收"| Done(["版本交付 / 关卡完成"])
```

### 1. 主控 Agent (Coordinator / Project Director)
- **定位**：项目总架构师与流程掌舵人（即当前主对话 Agent）。
- **核心职能**：
  - 维护官方真理基准与规约一致性；
  - 维护 Git 仓库健康状态，执行原子化提交与回滚保障；
  - 规划与重构工程目录体系，杜绝垃圾文件与冗余；
  - 为用户提供其他 Agent 的精准提示词（Prompts）与任务调度。
- **成果归属目录**：`docs/coordinator/`
  - `Agent_Governance_And_Workflow.md`（协同治理手册）
  - `Architecture_Spec_v2.1.md`（全局架构规格）
  - `Rule_Traceability_Matrix.md`（规则溯源矩阵）
  - `Bug_List.md`（缺陷清单）
  - `Optimization_List.md`（体验优化清单）

### 2. 设计 Agent (Lead Game Designer)
- **定位**：玩法体验、关卡系统与交互设计主策。
- **核心职能**：
  - 将官方母本规则具象化为完整的系统设计书；
  - 规划场景流转生命周期（主菜单、单人魔像、本地多人、大地图、局内暂停与结算）；
  - 设计 16:9 桌面 UI 拓扑布局、微光/物理手感（Juiciness）与动效时序；
  - 明确各关卡（Stage A~F）的判定机制与胜利/失败闭环。
- **成果归属目录**：`docs/designer/`
  - `Master_Design_Spec_SceneFlow_And_StageA.md`（Stage A 与场景流转主设计案）
  - `Stage_A_Rules_Spec.md`（Stage A 关卡规则细案）
  - `Action_Specification.md`（卡牌交互与行为规约）
  - `Feature_Design_*.md`（具体功能细化案）

### 3. 审查 Agent (Reviewer / System & Design Auditor)
- **定位**：独立第三方审查官、挑刺专家与规则守门人。
- **核心职能**：
  - 对齐 `docs/official_rules/` 官方 27 张说明书母本，排查任何脑补和逻辑偏差；
  - 审查 16:9 桌面空间利用率，评估操作交互与手感；
  - 推演极端卡手死局与边界状态；
  - 评估 Godot 4.x 纯代码落地可行性与性能风险；
  - 出具客观、量化、带有明确改进指令的审查报告。
- **成果归属目录**：`docs/reviewer/`
  - `Review_Template.md`（审查标准模板）
  - `<功能名>_Review_Report.md`（专项审查报告，例如 `StageA_Design_Review_Report.md`）

### 4. 开发与修复 Agent (Developer / Fixer)
- **定位**：Godot 4.x 客户端架构师与代码落地工程师。
- **核心职能**：
  - 严格依据通过审查的《设计规格书》编写 GDScript 代码；
  - 坚持 0 外部贴图依赖，使用 `_draw()` 与 Shader 进行纯代码程序化渲染；
  - 严格保持数据引擎（`scripts/core/`）与表现视图（`scenes/board/`）彻底解耦；
  - 编写端到端单元测试与仿真测试；
  - 定位并修复运行态 Bug 与性能瓶颈。
- **成果归属路径**：直接修改工程业务代码，不生成文档垃圾：
  - `scenes/`（UI 视图与场景节点）
  - `scripts/`（核心规则引擎、交互状态机、控制器）
  - `tests/`（测试夹具与单元测试）

---

## 三、 标准协同工作流 (Standard Operating Procedure)

1. **阶段 1：设计与推演 (Design Phase)**
   - 主控 Agent 梳理输入基准与边界条件，向用户提供 Designer Prompt；
   - 用户与 Designer Agent 对话，产出设计案并落盘于 `docs/designer/`。
2. **阶段 2：独立审查与挑刺 (Review Phase)**
   - 用户使用 Reviewer Prompt 启动 Reviewer Agent，调阅 `docs/official_rules/` 与设计案；
   - Reviewer 输出审查报告与整改清单，落盘于 `docs/reviewer/`；
   - 若评审结果为“🟡 有条件通过”或“🔴 驳回”，则由 Designer 修正设计案直至“🟢 通过”。
3. **阶段 3：工程实施与编码 (Implementation Phase)**
   - 将合格设计案交给 Developer / Fixer Agent 执行编码；
   - 代码与测试直接修改 `scenes/`, `scripts/`, `tests/`；
   - 运行自动化测试验证通过。
4. **阶段 4：版本守卫与交付 (Commit Phase)**
   - 主控 Agent 执行 Git 状态检查、变更核对与阶段归档提交。
