# 《永恒牌》（Eternal Decks）工程文档索引与目录总览

> **版本**：v2.0 (多 Agent 职责隔离与分类归档定本)  
> **更新时间**：2026-11-21  
> **维护责任人**：主控 Agent (Coordinator)  

---

## 📂 项目整体目录架构

```text
EternalDecks/
├── .gitignore                                 # Git 忽略配置（忽略 .godot 缓存与临时文件）
├── project.godot                              # Godot 4.x 引擎主工程配置
│
├── docs/                                      # 【项目全量文档中枢】
│   ├── README.md                              # 本索引文件
│   │
│   ├── official_rules/                        # 【官方母本库】不可动摇的真理之源
│   │   ├── 永恒牌说明书/                       # 27 张实拍照原始图像（最底层基准）
│   │   ├── Eternal_Decks_Official_Rulebook_EN_CN.md # 官方全量中英文逐页转录定本
│   │   ├── Eternal_Decks_Rule_Analysis_And_Mapping.md # 规则映射与分析
│   │   ├── desktop_analysis_and_usage.md      # 物理桌布 5 大功能分区真实用途定本
│   │   ├── Eternals_Master_Data_Spec.md       # 全 12 位永恒者专属牌堆与 ▲ 诅咒字典
│   │   ├── Dual_Color_Card_Specification.md   # 双色卡对角分割与 180° 旋转规约
│   │   └── Eternal_Card_Design_Specification.md # 永恒者卡面几何绘制规约
│   │
│   ├── coordinator/                           # 【主控 Agent 结果区】项目总舵、版本与协同
│   │   ├── Agent_Governance_And_Workflow.md   # 多 Agent 职能定义与协同契约
│   │   ├── Architecture_Spec_v2.1.md          # 顶层系统与数据流架构设计
│   │   ├── Rule_Traceability_Matrix.md        # 官方规则溯源与映射矩阵
│   │   ├── Bug_List.md                        # 系统缺陷与阻塞问题追踪
│   │   └── Optimization_List.md               # 交互手感与视觉优化追踪表
│   │
│   ├── designer/                              # 【设计 Agent 结果区】玩法、场景与 UI/UX 设计
│   │   ├── Master_Design_Spec_SceneFlow_And_StageA.md # 场景流转系统与 Stage A 全景重设计主案
│   │   ├── Stage_A_Rules_Spec.md              # Stage A 关卡玩法、6星与8宝石配方细则
│   │   ├── Action_Specification.md            # 核心出牌与状态操作规约
│   │   └── Feature_Design_SceneFlow_And_StageA.md # 功能级细化设计草案
│   │
│   ├── reviewer/                              # 【审查 Agent 结果区】独立审查与找茬报告
│   │   ├── Review_Template.md                 # 审查报告标准模板与验收准则
│   │   └── StageA_Design_Review_Report.md     # （评审输出中）Stage A 方案专项审查报告
│   │
│   └── archive/                               # 【历史归档区】无害历史记录与交接草稿
│       ├── Agent2_Handover_Prompt.md
│       ├── Agent3_Handover_Prompt.md
│       ├── Agent4_Handover_Prompt.md
│       └── Design_Agent_Handover_Spec.md
│
├── scenes/                                    # 【Godot 场景资产】（开发/修复 Agent 维护）
│   ├── board/                                 # 游戏主桌面容器与视图组件
│   ├── cards/                                 # 卡牌视图与程序化渲染节点
│   ├── components/                            # 通用 UI 组件
│   ├── main/                                  # 启动与主入口
│   └── ui/                                    # HUD、弹窗与提示遮罩
│
├── scripts/                                   # 【GDScript 脚本】（开发/修复 Agent 维护）
│   ├── core/                                  # 核心游戏规则引擎（纯数据无视图依赖）
│   ├── interaction/                           # 玩家交互状态机与操作解析
│   ├── presentation/                          # 程序化绘制、Shader、动效与音频管理
│   └── ui/                                    # UI 表现层控制器
│
└── tests/                                     # 【自动化测试】（开发/修复 Agent 维护）
    ├── unit/                                  # 单元测试用例
    ├── simulation/                            # 自动走查仿真测试
    ├── framework/                             # 测试框架基类
    └── fixtures/                              # 测试假数据
```

---

## 👥 Agent 职能速查指南

| 角色 (Agent) | 职责定位 | 产出物存放目录 | 主要工作内容 |
| :--- | :--- | :--- | :--- |
| **主控 (Coordinator)** | 架构师 / 版本守卫 | `docs/coordinator/` | 守卫官方基准、Git 版本管理、目录治理、任务下发与总控 |
| **设计 (Designer)** | 玩法 / 关卡 / UI 策展 | `docs/designer/` | 场景流转系统、Stage A 全景设计、UI 线框、多汁感规格 |
| **审查 (Reviewer)** | 独立质检 / 找茬专家 | `docs/reviewer/` | 对照 27 张母本严格审查设计与代码、推演极端死局、提整改清单 |
| **开发/修复 (Developer/Fixer)** | 引擎工程 / 代码落地 | `scenes/`, `scripts/`, `tests/` | 纯代码绘制、数据引擎实现、Pass-and-Play 状态机、单测编写 |
