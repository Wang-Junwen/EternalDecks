# 《永恒牌》（Eternal Decks）多 Agent 协作开发工作手册

> **版本**：v1.0 (Phase 0 冻结)  
> **适用对象**：后续由用户在不同会话中启动的专属角色 Agent（规则策划、核心引擎、测试工程、UI表现、主控集成）。

---

## 一、 团队角色分工与执行流水线

```mermaid
flowchart TD
    RuleAgent["Agent 1: 规则策划 (Rule Designer)<br/>维护规则规格书与数据字典"]
    EngineAgent["Agent 2: 核心引擎开发 (Core Engine)<br/>实现 GameState / RuleEngine / Resolvers"]
    TestAgent["Agent 3: 自动化测试 (QA & Test)<br/>编写单测、边界断言与全流程模拟"]
    UIAgent["Agent 4: UI 与表现开发 (Presentation)<br/>卡牌模板、桌面布局、交互状态机"]
    LeadAgent["主 Agent (Lead Integrator)<br/>工程配置、版本集成、终审验收"]

    RuleAgent -->|提供数据契约| EngineAgent
    RuleAgent -->|提供断言依据| TestAgent
    EngineAgent -->|提供权威接口与事件| TestAgent
    EngineAgent -->|提供 GameState 观察口| UIAgent
    TestAgent -->|绿色全通过报告| LeadAgent
    UIAgent -->|完成桌面场景与交互| LeadAgent
    LeadAgent -->|发布版本与存档集成| FinalRelease["Stage A 最终可玩版本"]
```

---

## 二、 各角色详细职责与交付清单

### 2.1 Agent 1：规则策划 (Rule & Data Designer)
- **核心输入**：官方规则书、`docs/Rule_Traceability_Matrix.md`。
- **职责范围**：
  1. 维护 `docs/Stage_A_Rules_Spec.md` 与 `docs/Action_Specification.md`。
  2. 维护 `data/*.json` 规则数据字典（卡牌、永恒者、诅咒、宝石配方）。
  3. 审查其他 Agent 的实现是否偏离官方规则。
- **严格禁令**：**未经官方依据或追踪矩阵登记，严禁擅自修改规则数值（如随意改动河流阈值、手牌上限）！**

### 2.2 Agent 2：核心引擎开发 (Core Engine Developer)
- **核心输入**：`docs/Architecture_Spec_v2.1.md`、`data/*.json`。
- **职责范围**：
  1. 建立数据模型：`CardDefinition`, `CardInstance`, `GameState`, `PlayerState`, `GameResources`。
  2. 建立区域管理器：`CardZones`（保证每张卡牌在任意时刻唯一归属）。
  3. 建立规则引擎：`RuleEngine`（包含 `get_legal_actions()` 与错误码）。
  4. 建立专用解析器：`PlayResolver`, `JewelResolver`, `GiveResolver` 与 `ActionTransaction`。
  5. 建立回合流转：`TurnLifecycleManager`。
- **严格禁令**：
  - **严禁在核心引擎（`scripts/core/`）中引入任何 `Node`、`Control` 或 UI 组件依赖！** 必须是纯粹的高性能、可无头运行（Headless）的 GDScript 逻辑代码。
  - 严禁在卡牌移动时遗漏原始席位所有权或在多容器中重复添加同一 `instance_id`。

### 2.3 Agent 3：自动化测试工程 (QA & Test Engineer)
- **核心输入**：`docs/Rule_Traceability_Matrix.md`（按 R-001 ~ R-025 逐条编写用例）。
- **职责范围**：
  1. 搭建 Godot 4 Headless 测试执行入口（`tests/run_tests.gd`）。
  2. 编写单元测试（`tests/unit/`）：地形放置、相邻互斥、诅咒过滤、宝石合成、心心扣除。
  3. 编写状态不变量测试（`tests/unit/test_invariants.gd`）：卡牌唯一性、资源界限自检。
  4. 编写全流程模拟测试（`tests/simulation/test_stage_a_loop.gd`）：固定随机数种子，自动模拟整局对局直到胜利或失败。
- **严格禁令**：测试用例不得使用模糊断言，必须对每个状态变更后的卡牌位置与资源数值进行精确断言。

### 2.4 Agent 4：UI 与表现开发 (Presentation & UX Developer)
- **核心输入**：`docs/Architecture_Spec_v2.1.md`（第四章）、程序化视觉色板。
- **职责范围**：
  1. 制作三大卡牌预制体：`NumberCardView.tscn`, `AbilityCardView.tscn`, `EternalCardView.tscn`（纯代码绘制，支持双色切分与辅助花色符号）。
  2. 制作插槽预制体：`CardSlot.tscn`。
  3. 搭建 16:9 响应式桌面：`BoardView.tscn`（山脉、洞窟、营地、生命之河、魔像三席位操作盘）。
  4. 实现交互状态机：`InputStateMachine.gd` 与规则解释条 `RuleExplanation.tscn`。
  5. 制作 Tween 补间动效（选牌轻微上浮、落牌飞行动画、河流清理下沉动效）。
- **严格禁令**：
  - **UI 表现层严禁直接篡改 `GameState`！** 必须通过生成 `GameCommand` 交付 `GameEngine` 提交。
  - 严禁让逻辑等待动画播完才变更数据状态，必须是逻辑原子提交后，UI 再播放平滑动画。

### 2.5 主 Agent：架构集成与项目管理 (Lead Integrator)
- **职责范围**：
  1. 维护 `project.godot` 基础工程配置（分辨率、Autoload、全局类型索引）。
  2. 代码合并与审查，确保各模块严格遵守架构规约。
  3. 运行全套自动化测试，对首个 Stage A MVP 进行整体验收。

---

## 三、 代码规范与协作契约 (Coding Conventions)

1. **强静态类型**：所有类定义必须使用 `class_name`，所有变量、函数参数与返回值必须显式标注强类型：
   ```gdscript
   class_name RuleEngine
   extends RefCounted
   
   func validate_placement(state: GameState, card: CardInstance, row: int, slot: int) -> ValidationResult:
   ```
2. **全中文注释**：所有脚本文件顶部必须附带中文职责说明，复杂业务逻辑必须包含中文注释。
3. **信号与解耦**：模块间单向通知使用标准 Godot 信号（Signal），全局事件由 `GameEvents.gd` 统一派发。
4. **确定性随机器**：所有随机洗牌与抽牌必须调用注入的 `rng: RandomNumberGenerator`，禁止直接调用无种子的 `randi()` 或 `randf()`。
