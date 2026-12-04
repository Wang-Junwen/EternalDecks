# 《永恒牌》（Eternal Decks）工程文档索引与目录总览

> **版本**：v2.2 (架构重构同期对齐与正交隔离定本)  
> **更新时间**：2026-12-02  
> **维护责任人**：主控 Agent (Coordinator)  

---

## 📂 项目整体目录架构

```text
EternalDecks/
├── .gitignore                                 # Git 忽略配置（忽略 .godot 缓存、*.log、.env.vikunja 等）
├── .github/workflows/ci.yml                   # 静态架构门禁与 Headless Core 单测 CI 流水线
├── project.godot                              # Godot 4.4.1+ 引擎主工程配置（含 [autoload] 服务注册）
│
├── .agents/                                   # 【多 Agent 协同基础设施】
│   ├── agents/                                # 角色定义文件
│   ├── templates/                             # 研发、RCA、QA、试玩、发布标准交付模板
│   └── tools/                                 # 看板 CLI（vikunja/）与静态架构门禁（ci/arch_guard.py）
│
├── assets/                                    # 【视觉、主题与本地化资产】
│   ├── brand/                                 # 品牌主视觉资产
│   ├── cards/                                 # 卡牌背图、边框、插画与图腾资产
│   ├── eternals/                              # 永恒者肖像与封印资产
│   ├── localization/                          # 本地化字典（ui_strings.csv 与编译产物）
│   ├── shaders/                               # 程序化着色器（如灰阶去饱和 grayscale_desaturate.gdshader）
│   └── theme/                                 # 全局 UI Theme（main.tres）
│
├── data/                                      # 【数据驱动资产库】
│   ├── cards_spec.json                        # 普通数字牌与能力牌蓝图配置
│   ├── eternals/                              # 永恒者定义资源（12 份 .tres）
│   ├── recipes/                               # 宝石工坊配方资源（8 份 .tres）
│   ├── stages/                                # 关卡配置资源（6 份 .tres）
│   └── terrains/                              # 地形规则与展示配置资源（10 份 .tres）
│
├── docs/                                      # 【项目全量文档中枢】
│   ├── README.md                              # 本索引文件
│   │
│   ├── official_rules/                        # 【官方母本库】不可动摇的真理之源（全工程唯一终极基石）
│   │   ├── 永恒牌说明书/                       # 27 张实拍照原始图像（权威母本实物底座）
│   │   └── Official_Rulebook_Master_Transcription.md # 全量官方说明书数字转录终极基石定本
│   │
│   ├── art/                                   # 【美术规范区】美术资产大纲与风格锚点
│   ├── coordinator/                           # 【主控 Agent 结果区】顶层架构、治理与路线图
│   │   ├── Architecture_Spec_v2.1.md          # 顶层系统与数据流架构规约（已同步至 v2.2 实况）
│   │   ├── Architecture_Review_Godot_Best_Practices.md # 架构审视与 P0~P2 整改跟踪回溯表
│   │   ├── Bug_List.md                        # Vikunja Project #2 缺陷追踪中枢指针
│   │   ├── Project_Milestones_Roadmap.md      # 项目里程碑路线图
│   │   └── model_allocation_guide.md          # Agent 模型配额与实测消耗指南
│   │
│   ├── designer/                              # 【设计 Agent 结果区】玩法、场景与技术重构 PRD（PRD_101~114 等）
│   ├── reports/                               # 【故障根因分析区】历史 RCA 报告归档
│   ├── reviewer/                              # 【审查 / QA Agent 结果区】独立审查与 QA 验收报告
│   └── archive/                               # 【历史归档区】无害历史记录、旧版 Spec 与 Bug_List 历史全文
│       ├── legacy_coordinator_specs/          # 历史总控文档归档（含 Bug_List_Archive_20261123.md）
│       ├── legacy_designer_specs/             # 历史设计草稿归档
│       ├── legacy_reviewer_reports/           # 历史审查报告归档
│       └── official_rules_backup/             # 历史旧规则分析文件备份
│
├── scenes/                                    # 【Godot 场景与视图层】
│   ├── board/                                 # 游戏主桌面、复活区与 9 大业务 Presenter（presenters/）
│   ├── cards/                                 # 数字牌、能力牌与永恒者卡牌视图
│   ├── components/                            # 通用 UI 控件（卡槽、席位面板、资源代币等）
│   ├── main/                                  # 主入口与根节点容器
│   ├── stages/                                # 战役关卡选择界面与卡片组件
│   ├── title/                                 # 主菜单标题界面
│   └── ui/                                    # HUD、弹窗、悬浮提示与规则手册
│
├── scripts/                                   # 【GDScript 脚本架构】
│   ├── core/                                  # 纯逻辑核心层（RefCounted/Resource，零 Node/UI/Autoload 依赖）
│   │   ├── commands/                          # 强类型玩家命令（GameCommand 子类）
│   │   ├── engine/                            # GameEngine、TurnLifecycleManager、ReplayRunner 与 5 大 resolvers/
│   │   ├── events/                            # 核心领域事件总线
│   │   ├── models/                            # Resource 蓝图、Database 门面、契约、SaveData v2 与 GameState
│   │   ├── rules/                             # RuleEngine、PlacementValidator、TerrainRule、CurseFilter
│   │   └── zones/                             # CardZones 唯一归属容器与 ZoneMoveArgs
│   ├── interaction/                           # 交互状态机（InputStateMachine 与 states/ 5 状态 + 3 上下文）
│   ├── presentation/                          # BoardAnimationScheduler、TweenGroup、CardAnimator、ThemeStyles、LocalizationKeys
│   ├── services/                              # Autoload 全局服务层（GameSession、SaveService、SettingsService）
│   └── tools/                                 # 工程辅助脚本
│
└── tests/                                     # 【自动化测试工程（按角色物理正交隔离）】
    ├── core/                                  # Core Dev 专属：离散规则、状态机、资源与数据契约单测（--suite=core）
    ├── ui/                                    # UI Dev 专属：表现层控件、动效调度、主题与交互测试（--suite=ui）
    ├── bugfix/                                # Bugfixer 专属：按 Bug ID 归档防回归测试（--suite=bugfix）
    ├── qa/                                    # QA 专属：独立异源验收、端到端仿真与模糊打压测试（--suite=qa）
    ├── framework/                             # 共享测试基类（TestCase）与 UI 几何审计工具（UIGeometryAuditor）
    └── tools/                                 # 测试辅助工具
```

---

## 👥 Agent 职能速查指南

| 角色 (Agent) | 职责定位 | 产出物存放目录 | 主要工作内容 |
| :--- | :--- | :--- | :--- |
| **Coordinator** | 主控主程 / 架构守卫 | `docs/coordinator/` | 守卫官方基准、分诊派单、门禁审查、合并封版与分支清理 |
| **Designer** | 产品与规则设计 | `docs/designer/` | 规则数字化抽象、PRD 编写与验收标准制定 |
| **Bug Analyst** | 缺陷分析专家 | `docs/reports/` | 缺陷复现、源码根因分析（RCA）与衍生需求识别 |
| **Core Dev** | 核心逻辑开发 | `scripts/core/`, `tests/core/` | 数据模型、状态机、规则引擎、底层核心机制与单测 |
| **UI Dev** | 界面交互开发 | `scenes/`, `scripts/presentation/`, `tests/ui/` | Godot UI、Presenter、动效调度、主题与手感交互 |
| **Bugfixer** | 缺陷修复专家 | `tests/bugfix/` | 依据 RCA 报告执行最小范围靶向修复与防回归测试 |
| **QA** | 独立质量验证 | `docs/reviewer/`, `tests/qa/` | 独立异源验收、全量回归与确定性模糊打压 |
