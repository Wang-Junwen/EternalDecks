# 《永恒牌》（Eternal Decks）全局游戏入口流转、战役选关与难度系统架构规格书
### Game Ingress, Mode Hierarchy, Stage Selection & Difficulty System Specification

> **文档版本**：v1.0.0 (System Design Baseline)  
> **设计角色**：首席系统设计师（Lead System Designer）  
> **唯一真相源**：`docs/official_rules/Official_Rulebook_Master_Transcription.md`  
> **设计准则**：100% 严格忠于官方正版母本规则，全生命周期链路闭环，绝对零脑补与零逻辑断层。  
> **工程定位**：指导全局场景流（Scenes/UI）、核心配置层（`StageRunConfig` / `GameLaunchContext`）、战役持久化（`SceneRouter` / SaveSystem）与测试验证矩阵的最高蓝图。

---

## 目录索引

1. [全局入口分流与状态机拓扑 (Game Ingress State Machine)](#1-全局入口分流与状态机拓扑-game-ingress-state-machine)
   - 1.1 全景状态流转拓扑图 (Mermaid Topology)
   - 1.2 核心状态节点规格与职责定义
   - 1.3 状态转移事件与守卫条件 (Guards & Transitions)
   - 1.4 非法状态拦截与容错回退机制
2. [单人模式专属子模式架构 (Solo Mode Hierarchy)](#2-单人模式专属子模式架构-solo-mode-hierarchy)
   - 2.1 模式一：魔像崛起 (Rise of the Golems)
   - 2.2 模式二：故事模式“炼金术士与猫” (The Alchemist & The Cat)
   - 2.3 模式三：官方练习模式 (Practice Simulation)
   - 2.4 单人子模式与对局控制器绑定映射
3. [六大战役关卡（Stage A ~ F）全景大纲与解锁链条](#3-六大战役关卡stage-a--f全景大纲与解锁链条)
   - 3.1 战役全景矩阵一览表 (Stage A~F)
   - 3.2 关卡解锁图谱与依赖链条
   - 3.3 存档标记模型与持久化结构 (`SaveData`)
4. [难度梯度体系与差异化参数矩阵 (Difficulty Tiers)](#4-难度梯度体系与差异化参数矩阵-difficulty-tiers)
   - 4.1 官方四大难度等级定义 (Novice / Standard / Advanced / Expert)
   - 4.2 场地地形动态卡组注入机制
   - 4.3 难度差异化参数矩阵表
   - 4.4 败北严苛度与河流通量控制
5. [核心数据模型设计 (Engine Data Contract)](#5-核心数据模型设计-engine-data-contract)
   - 5.1 数据模型契约架构：`GameLaunchContext`
   - 5.2 核心枚举与类型定义
   - 5.3 工厂装配器：`GameLaunchContextFactory` (GDScript 规范实现)
   - 5.4 序列化与存档快照模型 (`GameSaveSnapshot`)
6. [架构验收标准与边界测试矩阵](#6-架构验收标准与边界测试矩阵)

---

## 1. 全局入口分流与状态机拓扑 (Game Ingress State Machine)

### 1.1 全景状态流转拓扑图 (Mermaid Topology)

从玩家点击游戏主界面的第一秒起，系统依据选定模式（单人 vs 本地多人）展开完全隔离的导引管道，直至生成不可变的 `GameLaunchContext` 并载入对局棋盘 `BoardView`。

```mermaid
flowchart TD
    %% 样式定义
    classDef entryNode fill:#1E293B,stroke:#94A3B8,stroke-width:2px,color:#F8FAFC;
    classDef stateNode fill:#0F172A,stroke:#38BDF8,stroke-width:2px,color:#E2E8F0;
    classDef decisionNode fill:#312E81,stroke:#818CF8,stroke-width:2px,color:#EEF2FF;
    classDef actionNode fill:#064E3B,stroke:#34D399,stroke-width:2px,color:#ECFDF5;
    classDef terminalNode fill:#701A75,stroke:#F472B6,stroke-width:2px,color:#FDF2F8;

    %% 状态节点
    S_BOOT(["游戏启动 BootLoader"]):::entryNode
    S_TITLE["TitleScreen (主界面)\n[开始游戏 / 设置 / 退出]"]:::stateNode
    
    %% 主模式分流
    S_MODE_SELECT{"主模式选择\nMain Mode Select"}:::decisionNode
    
    %% 单人分支
    S_SOLO_SUB{"单人子模式选择\nSolo Sub-Mode Select"}:::decisionNode
    S_SOLO_PRACTICE["练习模式准备\nPractice Setup\n[固定教学/简化规则]"]:::actionNode
    S_SOLO_STORY_HUB["故事模式中枢\nAlchemist & Cat Hub\n[技能树/封存记录/当前关卡]"]:::actionNode
    S_SOLO_GOLEMS_STAGE["战役选关展台\nSolo Golems Stage Select\n[Stage A~F 选关]"]:::stateNode
    
    %% 多人分支
    S_MP_PLAYER_COUNT{"多人人数选择\nPlayer Count Select"}:::decisionNode
    S_MP_STAGE_SELECT["战役选关展台\nMultiplayer Stage Select\n[Stage A~F 选关]"]:::stateNode
    
    %% 公共配置与校验
    S_STAGE_PREVIEW["关卡详情与目标预览\nStage Details & Objectives\n[胜利条件/特殊规则/首领信息]"]:::stateNode
    S_DIFFICULTY_SELECT{"难度选择\nDifficulty Select\n[新手/标准/资深/专业]"}:::decisionNode
    
    %% 终极组装与载入
    S_VALIDATE{"参数校验与工厂装配\nLaunchContext Validation"}:::decisionNode
    S_LAUNCH["对局引擎初始化\nGameEngine.initialize(ctx)"]:::actionNode
    S_BOARD(["进入棋盘场景\nBoardView.tscn"]):::terminalNode

    %% 拓扑连接
    S_BOOT --> S_TITLE
    S_TITLE -->|点击开始游戏| S_MODE_SELECT
    
    %% 单人流转
    S_MODE_SELECT -->|SOLO 单人模式| S_SOLO_SUB
    S_SOLO_SUB -->|官方练习模式| S_SOLO_PRACTICE
    S_SOLO_SUB -->|故事模式 炼金术士与猫| S_SOLO_STORY_HUB
    S_SOLO_SUB -->|魔像崛起 标准单人| S_SOLO_GOLEMS_STAGE
    
    S_SOLO_PRACTICE -->|确定参数| S_VALIDATE
    S_SOLO_STORY_HUB -->|继续战役关卡 A->B->C->D->E| S_STAGE_PREVIEW
    S_SOLO_GOLEMS_STAGE -->|选择已解锁关卡| S_STAGE_PREVIEW
    
    %% 多人流转
    S_MODE_SELECT -->|MULTIPLAYER 本地多人| S_MP_PLAYER_COUNT
    S_MP_PLAYER_COUNT -->|2人 局| S_MP_STAGE_SELECT
    S_MP_PLAYER_COUNT -->|3人 局| S_MP_STAGE_SELECT
    S_MP_PLAYER_COUNT -->|4人 局| S_MP_STAGE_SELECT
    
    S_MP_STAGE_SELECT -->|选择已解锁关卡| S_STAGE_PREVIEW
    
    %% 关卡预览 -> 难度选择 -> 装配进入
    S_STAGE_PREVIEW --> S_DIFFICULTY_SELECT
    S_DIFFICULTY_SELECT -->|Novice / Standard / Advanced / Expert| S_VALIDATE
    
    %% 校验通过与失败
    S_VALIDATE -->|校验成功 OK| S_LAUNCH
    S_VALIDATE -->|校验失败 Error| S_TITLE
    S_LAUNCH --> S_BOARD
```

---

### 1.2 核心状态节点规格与职责定义

| 状态节点编号 | 状态标识符 (`StateID`) | 关联 UI 视图 / 场景 | 输入数据契约 | 核心职责与业务逻辑 |
| :--- | :--- | :--- | :--- | :--- |
| **ST-00** | `BOOT_LOADER` | `res://scenes/Boot.tscn` | 无 | 读取全局存档（`campaign_save.json`）、初始化音频、校验配置字典完整性。 |
| **ST-01** | `TITLE_SCREEN` | `res://scenes/ui/TitleScreen.tscn` | `SaveData` | 渲染游戏主标题、动态背景；提供“开始探索”、“继续战役”、“系统设置”、“关于”按钮。 |
| **ST-02** | `MAIN_MODE_SELECT` | `res://scenes/ui/ModeSelectDialog.tscn` | `SaveData` | 二级分流：单人游戏（SOLO）vs 本地多人（MULTIPLAYER Pass-and-Play）。 |
| **ST-03A** | `SOLO_SUB_SELECT` | `res://scenes/ui/SoloSubModeDialog.tscn` | `SaveData.story_progress` | 单人子模式选择：魔像崛起（标准）、炼金术士与猫（故事）、练习模式（新手演练）。 |
| **ST-03B** | `MP_PLAYER_COUNT` | `res://scenes/ui/PlayerCountDialog.tscn` | 无 | 本地多人人数设置：2人、3人、4人。高亮展示不同人数下的规则提示（如2人起始牌库7张）。 |
| **ST-04** | `STAGE_CAROUSEL` | `res://scenes/ui/StageSelectCarousel.tscn` | `SaveData.unlocked_stages` | 3D/2D 关卡展台：展示 Stage A ~ F。标识已解锁/锁定、通关星星、最佳回合数、关卡简报。 |
| **ST-05** | `STAGE_PREVIEW` | `res://scenes/ui/StageDetailsPanel.tscn` | `StageID`, `SaveData` | 展开选中关卡的战场规格：出场永恒者、胜负条件、关卡专属机制（如 Stage B 救猫/Stage C 迷宫）。 |
| **ST-06** | `DIFFICULTY_SELECT` | `res://scenes/ui/DifficultyDialog.tscn` | `StageID` | 选择难度梯度：新手（Novice）、标准（Standard）、资深（Advanced）、专业（Expert）。 |
| **ST-07** | `LAUNCH_VALIDATION` | 纯逻辑层 (Headless) | 候选上下文字段 | 调用 `GameLaunchContextFactory.build()`，执行数据自洽性硬断言与合法性校验。 |
| **ST-08** | `BOARD_LOADING` | `res://scenes/Main.tscn` (`BoardView`) | `GameLaunchContext` | 实例化 `GameEngine`，依据上下文注入控制器、洗牌发牌、挂载 UI 分区，正式开启首回合。 |

---

### 1.3 状态转移事件与守卫条件 (Guards & Transitions)

状态机遵循**单向强校验原则**，任何回退事件（Back）必须释放临时选择数据，严禁产生脏上下文缓存：

1. **`EV_SELECT_MAIN_MODE(mode)`**：
   - 转移：`TITLE_SCREEN` ➔ `MAIN_MODE_SELECT` ➔ `(SOLO_SUB_SELECT | MP_PLAYER_COUNT)`
   - 守卫条件：若 `mode == SOLO`，直接注入 `seat_count = 3`（母本铁律：单人固定控3台魔像）。
2. **`EV_SELECT_STAGE(stage_id)`**：
   - 转移：`STAGE_CAROUSEL` ➔ `STAGE_PREVIEW`
   - 守卫条件：`stage_id in save_data.unlocked_stages`。若关卡未解锁，触发界面震动与音效警告，禁止向下转移。
3. **`EV_CONFIRM_DIFFICULTY(diff)`**：
   - 转移：`STAGE_PREVIEW` ➔ `DIFFICULTY_SELECT` ➔ `LAUNCH_VALIDATION`
   - 守卫条件：检查当前关卡是否支持该难度（如练习模式锁定新手难度，禁止选拔高难度；故事模式锁定官方特定梯度）。
4. **`EV_LAUNCH_SUCCESS`**：
   - 转移：`LAUNCH_VALIDATION` ➔ `BOARD_LOADING`
   - 守卫条件：`GameLaunchContext.is_valid() == true`。

---

### 1.4 非法状态拦截与容错回退机制

- **拦截策略 1（关卡锁死越权）**：若玩家通过篡改存档或非法信号企图进入未解锁的 Stage D，状态机在 `STAGE_PREVIEW` 状态直接抛出 `E_STAGE_LOCKED` 拦截异常，并将焦点重置回当前最高已解锁关卡。
- **拦截策略 2（单人人数篡改）**：任何尝试在单人模式下传递 `player_count != 3` 的请求将被工厂底层强制修正为 3，并向日志输出警告。
- **拦截策略 3（练习模式污染）**：练习模式（Practice）严禁搭载任何难度调节选项（`difficulty` 强制恒定为 `NOVICE`），且胜利目标强制替换为“复苏全部9位永恒者/魔像”，星星系统直接被剔除。
- **全局回退支持（Esc / Back 按键）**：在任意配置界面点击返回，均可无损回退至上一层节点，数据上下文按堆栈弹出。

---

## 2. 单人模式专属子模式架构 (Solo Mode Hierarchy)

依据母本第十一节 `[单人模式01~04.jpg]` 与第十二节 `[基础规则21.jpg]`，官方单人模式并非简单的“AI 陪练”，而是拥有一套极其精密的三位一体操控体系：

```
                      ┌────────────────────────────────────────┐
                      │          单人游戏体系 (Solo Mode)       │
                      └───────────────────┬────────────────────┘
                                          │
         ┌────────────────────────────────┼────────────────────────────────┐
         ▼                                ▼                                ▼
┌──────────────────┐            ┌──────────────────┐            ┌──────────────────┐
│   魔像崛起        │            │ 炼金术士与猫      │            │   官方练习模式   │
│ Rise of Golems   │            │ The Alchemist&Cat│            │ Practice Mode    │
├──────────────────┤            ├──────────────────┤            ├──────────────────┤
│• 1人控3台魔像    │            │• 连续战役A->B->C │            │• 极简教学模拟    │
│• 手牌全公开      │            │  ->D->E (100分制)│            │• 移除星星系统    │
│• 主手牌3/次手牌2 │            │• 必满6宝石供奉   │            │• 9体复苏直接获胜 │
│• 圆片变免费摸牌  │            │• 猫咪卡救助与特权│            │• 魔像自带宝石解咒│
│• 关卡A~F自由选关 │            │• 技能树与卡牌封存│            │• 传牌完全不耗心  │
└──────────────────┘            └──────────────────┘            └──────────────────┘
```

### 2.1 模式一：魔像崛起 (Rise of the Golems) `[母本溯源：单人模式01.jpg]`

- **操控实体**：单一玩家独自控制三台魔像：**阿尔法 α（红色）、贝塔 β（绿色）、伽马 γ（黄色）**，逻辑席位严格按照 3 人游戏规则运转。
- **主次魔像与手牌上限**：
  - **主要魔像（Alpha α）**：作为起始玩家，手牌上限为 **3 张**。回合结束如常补牌至 3 张。
  - **次要魔像（Beta β & Gamma γ）**：手牌上限仅为 **2 张**！回合结束只能补牌至 2 张！
- **全公开全知推演（Open-Hand Information）**：
  - 三台魔像的手牌**全部正面朝上公开摆在桌面上**，供玩家运筹全局最优解，杜绝视线遮挡。
- **沟通圆片技能转化（Token-to-Draw Skill）**：
  - 圆片不再用于插槽占位。
  - **摸牌效果**：任一魔像消耗自身 1 枚圆片（放回盒中），**立即从其个人牌库摸 1 张牌加入手牌**。
  - **随时发动的自由动作**：魔像可在**任何时机**（包括其他魔像的回合中、打牌前或打牌后）发动，不计入每回合三大法定行动！
  - **使用额度**：每台魔像初始拥有 2 枚圆片，每关最多使用 2 次过牌技能。魔像之间**严禁交叉借用**圆片。
- **特殊卡牌效果适配**：
  - 幽灵能力卡 / 关卡 E“光线手牌”：转换为**“从每个魔像的牌库中各抽取 1 张卡牌加入其手牌”**。
  - 关卡 E“展开卡牌”：转换为**“抽通用任务卡时，将整个任务牌库正面朝上展开，由玩家自由挑选”**。

---

### 2.2 模式二：故事模式“炼金术士与猫” (The Alchemist & The Cat) `[母本溯源：单人模式02~04.jpg]`

- **背景剧情**：年轻的女炼金术士携心爱的黑猫，带领三台魔像深入永恒世界解开生命与宝石的终极奥秘。
- **线性连续战役与及格线**：
  - 挑战链条：连续攻克 **关卡 A ➔ 关卡 B ➔ 关卡 C ➔ 关卡 D ➔ 关卡 E**。
  - 终局结算：采用 **100 分制战役评分**，及格通关门槛为 **60 分**（低于 60 分判定战役失败）。
- **极限严苛通关附加律**：
  - 除了达成关卡常规胜负目标外，**每个关卡都必须生成 3 人游戏宝石板块上的全部 6 个宝石，并全部供奉给六位永恒者**！少供奉 1 个宝石即判该关失败！
- **黑猫机制（B-3 女巫特化）**：
  - **女巫永恒者（B-3）缺席**：其 7 张专属牌全部移出游戏。
  - **心爱的猫卡牌**：女巫的能力卡化身为“心爱的猫卡牌”，在关卡 B 中被困在上层行第 4 格等待营救。救出后黑猫入驻关卡板块。
  - **黑猫宝石特权**：在 C、D、E 关卡中，全队拥有 1 次调用“黑猫专属宝石”的特权，由任意魔像代为供奉。
- **第四法定行动：“存放一张卡牌” (Store a Card) 与魔像升级**：
  - 每关每台魔像可执行 1 次第四行动：将手牌中 1 张卡牌垫入魔像卡下方进行**物理改造**。
  - **存放约束**：所有存放的卡牌必须为**相同数字**或为**稀有卡牌（R牌）**。
  - **得分奖励**：基础卡 2 分；在 Stage C/D/E 存放额外获得高阶加分（每台魔像积分上限 15 分，三台魔像总计最高斩获 45 分！）。
  - **被动解锁**：在关卡 A 和 B 存放卡牌可永久激活魔像六边形强力被动技能（如红色卡牌在合成宝石时可任意变色/变数）。
- **关卡 E 终局决战：九星九宝石仪式**：
  - 必须向全部 9 位永恒者供奉宝石（6 个工坊宝石 + 3 台魔像存放卡牌解锁的专属宝石）。
  - **溢出救济机制**：若永恒者全被解咒但工坊还剩最后一个配方，允许将该宝石喂给心爱的黑猫完成全满闭环！

---

### 2.3 模式三：官方练习模式 (Practice Simulation) `[母本溯源：基础规则21.jpg]`

专为新手熟悉基本打牌、地形规则与清行机制而设立的官方沙盒演练模式：
- **完全移除星星与宝石工坊**：
  - 棋盘上不摆放任何黄金星星；
  - **宝石工坊关闭**：严禁执行法定行动 2“生成一个宝石”。
- **胜利条件特化**：
  - **胜利判定**：全队成功**复苏场上全部九位永恒者/魔像**，立即取得游戏胜利！
- **地形与卡牌极简化配置**：
  - 场地地形死锁：上层【山脉】（严格升序）、中层【洞穴】（严格降序）、下层【营地】（仅相邻互斥）。
  - **剔除所有专属能力卡牌**：所有永恒者牌库精简为纯粹数字牌。
- **下层行魔像宝石解咒特权**：
  - 下层行放置阿尔法(α)、贝塔(β)、伽马(γ)三台魔像（每台由 40 张随机卡牌中分配 8 张牌库）。
  - **初始配置**：在三台魔像身上**各放置 1 颗现成的切面宝石**。
  - **解咒途径**：每当清空下层行复苏一台魔像时，直接拿取其身上的宝石，解开复苏区任意一位永恒者的诅咒！
- **零消耗无限传牌**：
  - 移除心心代币系统。
  - 玩家执行行动 3“给予队友一张卡牌”时，**消耗心心数量为 0**！全场可无限次自由调配手牌结构。
- **取消第 4 回奖励**：每行在被清空 3 次后直接关闭，不触发任何第 4 回特殊收益。

---

### 2.4 单人子模式与对局控制器绑定映射

| 单人子模式枚举 | 控制器绑定类型 (`IPlayerController`) | 视野可见性 | 席位配置结构 | 专属生命周期驱动器 |
| :--- | :--- | :--- | :--- | :--- |
| `SOLO_GOLEMS` | `SoloGolemController` | 全手牌全公开 (Open Hand) | 1 主魔像 (上限3) + 2 次魔像 (上限2) | `StandardRunLifecycle` |
| `SOLO_STORY` | `StoryAlchemistController` | 全手牌公开 + 技能树 HUD | 3 台魔像 + 黑猫插槽 + 存放槽 | `StoryCampaignLifecycle` |
| `SOLO_PRACTICE` | `SoloPracticeController` | 全手牌全公开 (无心心无星星) | 3 个基础练习席位 (手牌上限3) | `PracticeSimulationLifecycle` |

---

## 3. 六大战役关卡（Stage A ~ F）全景大纲与解锁链条

### 3.1 战役全景矩阵一览表 (Stage A~F)

依据母本第二节 `[基础规则03.jpg]`、第九节 `[基础规则17.jpg]`、第十节 `[关卡说明01~04.jpg]`，六大战役呈现环环相扣的世界观演进与机制飞跃：

| 关卡编号 | 关卡官方全称 | 世界观战役背景 | 战场上/中/下层永恒者矩阵 | 核心通关获胜目标 | 核心特色机制与配件特化 |
| :---: | :--- | :--- | :--- | :--- | :--- |
| **Stage A** | **自然之星**<br>*(Nature Star)* | 初入永恒世界。在广袤森林与山川中与古老生灵建立连接，掌握星星力量。 | **上层**：A 组 (凤凰/人鱼/国王/妖精)<br>**中层**：B 组 (幽灵/骷髅/女巫/吸血鬼)<br>**下层**：C 组 (美杜莎/牛头/海怪/木乃伊) | **夺取 4 颗黄金星星**<br>(全场共 6 颗可夺取途径) | 经典第 4 回奖励系统；1/5/9 炼金奇迹配方；打出 3 张 A 组能力卡献祭得星。 |
| **Stage B** | **幽灵镇**<br>*(Ghost Town)* | 穿越迷雾荒原，抵达废弃古镇。唤醒被死灵拘束的幽灵，解放受困生灵。 | **上层**：B 组 (幽灵全员 4 位)<br>**中层**：C 组 (3 位)<br>**下层**：A 组 (3 位) | **收集 4 把钥匙**<br>(复苏全部 4 位 B 组幽灵永恒者) | 星星转变为即时手牌奖励（每得 1 星抽 1 张紫色星星卡）；救出被困黑猫。 |
| **Stage C** | **迷宫**<br>*(Labyrinth)* | 深入无尽地底回廊。在变幻莫测的重叠地貌中寻找逃生谜底。 | **上层**：C 组 (3 位)<br>**中层**：A 组 (3 位)<br>**下层**：B 组 / E 组随机魔像 | **完成 4 张谜题卡牌**<br>(对应解开四色钥匙) | 引入四色钥匙谜题牌组（◆~◆◆◆◆）；中下层场地卡每轮随机翻新。 |
| **Stage D** | **守门人**<br>*(Gate Keeper)* | 迷宫尽头的禁断之门。山岳般庞大的古神守门人阻断去路，展开正面对决。 | **上层**：D 组 (鹰身人/巴隆/暗灵/九尾狐)<br>**中层**：B 组 (3 位)<br>**下层**：C 组 (3 位) | **击败守门人**<br>(将其生命值/护甲值降至 0) | 引入守门人血槽面板与守门人牌库；打出特定颜色和数字造成真实伤害。 |
| **Stage E** | **寂静**<br>*(Silent)* | 踏入寂静虚空。永恒者的低语被法则切断，每个人唯有背负各自的终极使命。 | **上层**：E 组随机永恒者<br>**中层**：B 组 (3 位)<br>**下层**：C 组 / D 组 | **每位玩家达成各自任务牌**<br>(全员集齐各自专属钥匙) | 任务卡分配机制（4色个人任务+4张通用任务）；全场禁止言语沟通（高级限制）。 |
| **Stage F** | **龙之复苏**<br>*(Dragon Awakening)* | 永恒世界的极点。生命的终极奥秘深藏于龙蛋之中，迎接神龙涅槃破壳。 | **上层**：远古龙之巢穴<br>**中层**：全明星守护者组合<br>**下层**：大地灵脉支柱 | **见证神龙破壳复苏**<br>(达成复合多维终极战役条件) | 龙蛋孵化能量刻度槽；全 16 位永恒者联合共鸣；通关后揭晓人类寿命奥秘。 |

---

### 3.2 关卡解锁图谱与依赖链条

战役推进严格绑定前置关卡的通关成就。图谱支持**分支挑战**与**全星评价**：

```mermaid
graph LR
    A["Stage A: 自然之星\n(Nature Star)"] -->|通关且★>=1| B["Stage B: 幽灵镇\n(Ghost Town)"]
    B -->|通关且★>=1| C["Stage C: 迷宫\n(Labyrinth)"]
    C -->|通关且★>=1| D["Stage D: 守门人\n(Gate Keeper)"]
    D -->|通关且★>=1| E["Stage E: 寂静\n(Silent)"]
    E -->|通关且★>=1| F["Stage F: 龙之复苏\n(Dragon)"]

    style A fill:#064E3B,stroke:#34D399,stroke-width:2px,color:#fff
    style B fill:#1E293B,stroke:#94A3B8,stroke-width:2px,color:#fff
    style C fill:#1E293B,stroke:#94A3B8,stroke-width:2px,color:#fff
    style D fill:#1E293B,stroke:#94A3B8,stroke-width:2px,color:#fff
    style E fill:#1E293B,stroke:#94A3B8,stroke-width:2px,color:#fff
    style F fill:#4C0519,stroke:#FB7185,stroke-width:2px,color:#fff
```

- **解锁前置铁律**：`Stage N` 的解锁充分必要条件为：`SaveData.stage_records[Stage_(N-1)].cleared == true`。
- **星级通关标准 (Mastery Stars)**：
  - ★☆☆（通关星）：成功达成关卡获胜目标（如 Stage A 获得 4 星；Stage B~F 获得 4 把钥匙）。
  - ★★☆（专家星）：在标准（Standard）或以上难度下通关，且心心未曾耗尽归零。
  - ★★★（大师星）：在专业（Expert）难度下通关，或在单人故事模式中取得 80 分以上卓越评价。

---

### 3.3 存档标记模型与持久化结构 (`SaveData`)

持久化数据以原子化 JSON 格式存储于 `user://campaign_save.json`，结构严密：

```json
{
  "version": "1.0.0",
  "last_updated": "2026-11-22T16:00:00Z",
  "unlocked_stages": ["STAGE_A", "STAGE_B"],
  "stage_records": {
    "STAGE_A": {
      "cleared": true,
      "highest_difficulty": "EXPERT",
      "mastery_stars": 3,
      "best_turns": 18,
      "total_victories": 4
    },
    "STAGE_B": {
      "cleared": false,
      "highest_difficulty": "STANDARD",
      "mastery_stars": 0,
      "best_turns": 999,
      "total_victories": 0
    }
  },
  "story_campaign": {
    "current_stage": "STAGE_B",
    "total_score": 28,
    "stored_cards": {
      "golem_alpha": [7],
      "golem_beta": [7],
      "golem_gamma": ["R"]
    },
    "unlocked_perks": ["ALPHA_ANY_COLOR", "BETA_FREE_PASS_159"],
    "cat_rescued": true,
    "cat_jewel_used": false
  },
  "settings": {
    "audio_master": 0.8,
    "audio_bgm": 0.7,
    "audio_sfx": 1.0,
    "screen_shake": true
  }
}
```

---

## 4. 难度梯度体系与差异化参数矩阵 (Difficulty Tiers)

### 4.1 官方四大难度等级定义 `[母本溯源：关卡说明01.jpg, 基础规则22.jpg]`

母本第十节确立了严密的四大进阶梯度。数字版统一映射并规范化其命名：

1. **新手模式 (Novice / 简单)**：
   - 专为初次游玩或休闲体验设计。
   - 场地规则全静态固化（上层【山脉】升序、中层【洞穴】降序、下层【营地】仅相邻互斥）。
   - 初始全额 3 颗心心，全量 8 颗工坊宝石（3人局为 6 颗），河流奖励区配备 3 张长角神鹿稀有牌（R牌）。
2. **标准模式 (Standard / 普通)**：
   - 下层行不再使用固定的营地！
   - **动态场地注入**：混洗【森林、湖泊、草原、河畔】四张场地卡牌形成“下层场地堆”。第 1 回翻开顶牌；**每次清行复苏永恒者后，将当前场地卡弃入漩涡，翻开下一张全新场地卡**！
   - 玩家必须实时调整打牌策略，面对如“湖泊（只能打出蓝色/黄色且和为偶数）”等严苛微观地形挑战。
3. **资深模式 (Advanced / 困难)**：
   - 中层行与下层行**同时变为动态轮替场地**！
   - 混洗 8 张非特定场地卡（排除山脉和营地），均分为两组各 4 张分别叠在中层和下层行。每次清行双行各自换新地形！
   - 初始生命心心代币压制为 **2 颗**，极大限制传牌频率。
4. **专业模式 (Expert / 极限挑战)**：
   - 包含资深模式的双行动动态场地轮换。
   - **河流奖励区致命替换**：**完全剔除河流中的稀有神鹿牌（R牌）！替换为紫色的 1、5、9 号星星卡牌！** 玩家无法再依赖 R 牌万能变色变数强行破局。
   - **随机牌库稀有卡剔除**：在关卡使用随机牌库设置永恒者前，**直接从中永久剔除 4 张稀有卡牌**，全牌库纯度剧增。

---

### 4.2 场地地形动态卡组注入机制

在 `Standard` 与 `Advanced/Expert` 难度下，场地左端的卡槽不再是静态纹理，而是挂载了 `TerrainDeck` 动态洗牌组件：

```
[上层行]：固定地形牌堆 ──> 恒定【山脉】(升序 ▲)
[中层行]：动态地形牌堆 ──> 初始翻开 [洞穴] ──(第1次清行)──> 翻开 [草原] ──(第2次清行)──> 翻开 [沼泽] ...
[下层行]：动态地形牌堆 ──> 初始翻开 [森林] ──(第1次清行)──> 翻开 [湖泊] ──(第2次清行)──> 翻开 [河畔] ...
```

- **清行监听触发器**：当 `RuleEngine` 发射 `row_cleared(row_index)` 信号时，若该行属于动态地形配置，则：
  1. 将当前生效的 `TerrainCard` 移入 `CardZones.DISCARD_VORTEX`；
  2. 从对应的 `TerrainDeck` 弹出一张新牌；
  3. 挂载新地形规则至 `PlacementValidator`；
  4. 发射 UI 动画通知 `terrain_changed(row_index, new_terrain_id)`。

---

### 4.3 难度差异化参数矩阵表

| 参数维度 | 新手模式 (Novice) | 标准模式 (Standard) | 资深模式 (Advanced) | 专业模式 (Expert) |
| :--- | :---: | :---: | :---: | :---: |
| **中层行场地机制** | 静态【洞穴】(降序 ▼) | 静态【洞穴】(降序 ▼) | **动态 4 张地形轮替** | **动态 4 张地形轮替** |
| **下层行场地机制** | 静态【营地】(相邻互斥) | **动态 4 张地形轮替** | **动态 4 张地形轮替** | **动态 4 张地形轮替** |
| **初始生命心心数** | 3 颗 | 3 颗 | **2 颗** | **2 颗** |
| **心心恢复上限** | 3 颗 | 3 颗 | 2 颗 | 2 颗 |
| **河流奖励区顶牌** | 3 张稀有神鹿卡 (R牌) | 3 张稀有神鹿卡 (R牌) | 3 张稀有神鹿卡 (R牌) | **紫色 1/5/9 星星卡** |
| **随机牌库 R 牌存留** | 4 张全额保留 | 4 张全额保留 | 4 张全额保留 | **强制剔除 4 张 R 牌** |
| **永恒者 4面骰移除** | 每组随机移除 1 位 | 每组随机移除 1 位 | 每组随机移除 1 位 | 每组随机移除 1 位 |
| **败北容错阈值** | 常规生命循环检测 | 常规生命循环检测 | 严苛河流通量溢出检测 | 极限死锁即败 |

---

### 4.4 败北严苛度与河流通量控制

- **生命循环断裂 (Life Cycle Collapse)**：任何玩家在己方回合开始或摸牌后，**手牌中合法行动集合为空（无法打出牌、无法合成宝石、无法传牌）**，瞬间判定游戏失败！全员生命循环熄灭。
- **河流断流与结束牌暴毙 (River Depletion Game Over)**：
  - 生命之河 5 个波浪插槽打满时触发清空入漩涡。
  - 当河流奖励区的 3 张 R 牌被玩家摸完后，底层的 **【游戏结束牌】正面朝上暴露**。
  - **任何后续操作（清空河流、特定能力卡）导致该游戏结束牌被抽取或被移入河流时，整场游戏瞬间立即失败！**
- **第 4 回封门时限要求 (Row Lockdown Deadline)**：
  - 任一行被清空 4 次后永久锁死封印，卡牌无法再打入该行。
  - 剩余未复苏的永恒者若被挤压无法放置，将加速场上合法位置的耗尽。

---

## 5. 核心数据模型设计 (Engine Data Contract)

为彻底解耦 UI、战役选关和后端规则引擎，系统确立单一大对象 **`GameLaunchContext`** 作为全局唯一合法的游戏启动上下文契约。

### 5.1 数据模型契约架构：`GameLaunchContext`

```
┌──────────────────────────────────────────────────────────────────┐
│                   GameLaunchContext (不可变运行上下文)             │
├────────────────────────────────┬─────────────────────────────────┤
│ 1. 基础识别与分类元数据           │ • main_mode (SOLO / MULTI)      │
│                                │ • sub_mode (GOLEMS/STORY/PRACT) │
│                                │ • stage_id (STAGE_A ~ STAGE_F)  │
│                                │ • difficulty (NOVICE ~ EXPERT)  │
├────────────────────────────────┼─────────────────────────────────┤
│ 2. 席位与手牌拓扑                │ • player_count (2, 3, 4)        │
│                                │ • seat_configs: Array[SeatData] │
│                                │ • starting_deck_size (5 or 7)   │
├────────────────────────────────┼─────────────────────────────────┤
│ 3. 战场资源配额与银行            │ • total_jewels_in_bank (6 or 8) │
│                                │ • hearts_initial / hearts_max   │
│                                │ • insight_tokens_per_seat       │
├────────────────────────────────┼─────────────────────────────────┤
│ 4. 地形卡组与河流生成规范        │ • terrain_deck_mid: Array       │
│                                │ • terrain_deck_low: Array       │
│                                │ • river_reward_type (R_OR_STAR) │
├────────────────────────────────┼─────────────────────────────────┤
│ 5. 战役胜负与终局条件            │ • win_condition_type            │
│                                │ • target_stars / target_keys    │
│                                │ • require_all_jewels_offered    │
└────────────────────────────────┴─────────────────────────────────┘
```

---

### 5.2 核心枚举与类型定义

在 `scripts/core/models/GameLaunchContext.gd` 中定义严密的枚举体系：

```gdscript
# GameLaunchContext.gd
class_name GameLaunchContext
extends RefCounted

## 主模式分类
enum MainMode {
	SOLO,          ## 单人模式
	MULTIPLAYER    ## 本地多人合作模式 (Pass-and-Play)
}

## 单人子模式细分
enum SoloSubMode {
	NONE,          ## 非单人模式
	RISE_OF_GOLEMS,## 魔像崛起 (标准 1 控 3 魔像)
	STORY_CAMPAIGN,## 故事模式“炼金术士与猫”
	PRACTICE       ## 官方极简练习模式
}

## 战役关卡代号
enum StageID {
	STAGE_A,       ## 自然之星 (Nature Star)
	STAGE_B,       ## 幽灵镇 (Ghost Town)
	STAGE_C,       ## 迷宫 (Labyrinth)
	STAGE_D,       ## 守门人 (Gate Keeper)
	STAGE_E,       ## 寂静 (Silent)
	STAGE_F        ## 龙之复苏 (Dragon)
}

## 难度等级
enum DifficultyTier {
	NOVICE,        ## 新手模式 (简单 - 静态场地/全额资源)
	STANDARD,      ## 标准模式 (普通 - 下层动态场地)
	ADVANCED,      ## 资深模式 (困难 - 中下层动态场地/2颗心)
	EXPERT         ## 专业模式 (极限 - 剔除R牌/紫色星星替代)
}

## 胜利条件类型
enum WinConditionType {
	COLLECT_STARS,         ## 收集黄金星星 (Stage A 核心: 达成 4 颗)
	COLLECT_KEYS,          ## 收集通关钥匙 (Stage B~F 核心: 达成 4 把)
	AWAKEN_ALL_NINE,       ## 唤醒场上全部 9 位永恒者/魔像 (练习模式)
	DEFEAT_GATE_KEEPER,    ## 守门人生命归零 (Stage D)
	STORY_ALL_JEWELS_OFFER ## 故事模式苛刻条件: 必须合成并供奉满全 6 宝石且胜出
}
```

---

### 5.3 工厂装配器：`GameLaunchContextFactory` (GDScript 规范实现)

工厂负责封装官方母本的所有计算规则。外层场景只需传递高阶意图，底层即可自动派生所有微观参数：

```gdscript
# GameLaunchContextFactory.gd
class_name GameLaunchContextFactory
extends RefCounted

## 统一对外构建入口
static func create_context(
	p_main_mode: GameLaunchContext.MainMode,
	p_sub_mode: GameLaunchContext.SoloSubMode,
	p_stage: GameLaunchContext.StageID,
	p_difficulty: GameLaunchContext.DifficultyTier,
	p_player_count: int = 3
) -> GameLaunchContext:
	var ctx = GameLaunchContext.new()
	ctx.main_mode = p_main_mode
	ctx.sub_mode = p_sub_mode
	ctx.stage_id = p_stage
	ctx.difficulty = p_difficulty
	
	# 1. 席位与人数规范化
	if p_main_mode == GameLaunchContext.MainMode.SOLO:
		ctx.player_count = 3 # 母本铁律：单人模式固定操作 3 台魔像
		_setup_solo_seats(ctx)
	else:
		ctx.player_count = clampi(p_player_count, 2, 4)
		_setup_multiplayer_seats(ctx)
		
	# 2. 初始牌库深度与宝石银行配置
	_setup_resources_and_bank(ctx)
	
	# 3. 难度矩阵参数注入 (场地卡与河流奖励)
	_setup_difficulty_parameters(ctx)
	
	# 4. 关卡目标与胜负条件绑定
	_setup_stage_objectives(ctx)
	
	# 5. 完整性自检断言
	assert(ctx.is_valid(), "GameLaunchContext validation failed!")
	return ctx

## 装配单人模式席位 (魔像崛起 / 故事模式 / 练习模式)
static func _setup_solo_seats(ctx: GameLaunchContext) -> void:
	if ctx.sub_mode == GameLaunchContext.SoloSubMode.PRACTICE:
		ctx.seat_configs = [
			{"seat_id": 0, "name": "魔像阿尔法 α", "hand_limit": 3, "tokens": 0, "color": "RED"},
			{"seat_id": 1, "name": "魔像贝塔 β",   "hand_limit": 3, "tokens": 0, "color": "GREEN"},
			{"seat_id": 2, "name": "魔像伽马 γ",   "hand_limit": 3, "tokens": 0, "color": "YELLOW"}
		]
	else:
		# 母本规则：主要魔像上限 3 张，次要魔像上限 2 张，各配 2 个沟通圆片用于过牌
		ctx.seat_configs = [
			{"seat_id": 0, "name": "主要魔像 α (Alpha)", "hand_limit": 3, "tokens": 2, "color": "RED"},
			{"seat_id": 1, "name": "次要魔像 β (Beta)",  "hand_limit": 2, "tokens": 2, "color": "BLUE"},
			{"seat_id": 2, "name": "次要魔像 γ (Gamma)", "hand_limit": 2, "tokens": 2, "color": "GREEN"}
		]

## 装配多人合作席位
static func _setup_multiplayer_seats(ctx: GameLaunchContext) -> void:
	ctx.seat_configs = []
	var colors = ["RED", "BLUE", "GREEN", "YELLOW"]
	for i in range(ctx.player_count):
		ctx.seat_configs.append({
			"seat_id": i,
			"name": "探险者 %d" % (i + 1),
			"hand_limit": 3, # 多人模式全员手牌上限均为 3
			"tokens": 2,     # 每位玩家 2 个沟通圆片用于占位推演
			"color": colors[i]
		})

## 资源与银行深度装配
static func _setup_resources_and_bank(ctx: GameLaunchContext) -> void:
	# 练习模式特殊对待
	if ctx.sub_mode == GameLaunchContext.SoloSubMode.PRACTICE:
		ctx.starting_deck_size = 5
		ctx.total_jewels_in_bank = 0 # 练习模式关闭工坊，魔像自带宝石
		ctx.hearts_initial = 0       # 练习模式不使用心，传牌免费
		ctx.hearts_max = 0
		return

	# 2人局特殊规则：牌库 7 张 (5 主色 + 2 张随机杂色垫底)，宝石 8 颗
	if ctx.main_mode == GameLaunchContext.MainMode.MULTIPLAYER and ctx.player_count == 2:
		ctx.starting_deck_size = 7
		ctx.total_jewels_in_bank = 8
	elif ctx.player_count == 3 or ctx.main_mode == GameLaunchContext.MainMode.SOLO:
		# 3人局与单人魔像：牌库 5 张，专用 3 人宝石板块 (6 颗宝石)
		ctx.starting_deck_size = 5
		ctx.total_jewels_in_bank = 6
	else:
		# 4人局：牌库 5 张，标准 8 颗宝石
		ctx.starting_deck_size = 5
		ctx.total_jewels_in_bank = 8

	# 生命心心代币依据难度装配
	if ctx.difficulty == GameLaunchContext.DifficultyTier.ADVANCED or ctx.difficulty == GameLaunchContext.DifficultyTier.EXPERT:
		ctx.hearts_initial = 2
		ctx.hearts_max = 2
	else:
		ctx.hearts_initial = 3
		ctx.hearts_max = 3

## 难度梯度场地与河流卡组装配
static func _setup_difficulty_parameters(ctx: GameLaunchContext) -> void:
	# 练习模式固定地形
	if ctx.sub_mode == GameLaunchContext.SoloSubMode.PRACTICE:
		ctx.terrain_mode_mid = "STATIC_CAVE"
		ctx.terrain_mode_low = "STATIC_CAMP"
		ctx.river_reward_type = "RARE_DEER_R"
		return

	match ctx.difficulty:
		GameLaunchContext.DifficultyTier.NOVICE:
			ctx.terrain_mode_mid = "STATIC_CAVE"
			ctx.terrain_mode_low = "STATIC_CAMP"
			ctx.river_reward_type = "RARE_DEER_R"
		GameLaunchContext.DifficultyTier.STANDARD:
			ctx.terrain_mode_mid = "STATIC_CAVE"
			ctx.terrain_mode_low = "DYNAMIC_DECK" # 4 张场地卡动态轮替
			ctx.river_reward_type = "RARE_DEER_R"
		GameLaunchContext.DifficultyTier.ADVANCED:
			ctx.terrain_mode_mid = "DYNAMIC_DECK" # 中层动态轮换
			ctx.terrain_mode_low = "DYNAMIC_DECK" # 下层动态轮换
			ctx.river_reward_type = "RARE_DEER_R"
		GameLaunchContext.DifficultyTier.EXPERT:
			ctx.terrain_mode_mid = "DYNAMIC_DECK"
			ctx.terrain_mode_low = "DYNAMIC_DECK"
			ctx.river_reward_type = "PURPLE_STARS_159" # 移除 R 牌，替换为紫色星星牌！

## 关卡胜利目标装配
static func _setup_stage_objectives(ctx: GameLaunchContext) -> void:
	if ctx.sub_mode == GameLaunchContext.SoloSubMode.PRACTICE:
		ctx.win_condition_type = GameLaunchContext.WinConditionType.AWAKEN_ALL_NINE
		ctx.target_stars = 0
		ctx.target_keys = 0
		return

	match ctx.stage_id:
		GameLaunchContext.StageID.STAGE_A:
			ctx.win_condition_type = GameLaunchContext.WinConditionType.COLLECT_STARS
			ctx.target_stars = 4
			ctx.total_available_stars = 6
			ctx.target_keys = 0
		GameLaunchContext.StageID.STAGE_B:
			ctx.win_condition_type = GameLaunchContext.WinConditionType.COLLECT_KEYS
			ctx.target_keys = 4
			ctx.target_stars = 0
		GameLaunchContext.StageID.STAGE_C:
			ctx.win_condition_type = GameLaunchContext.WinConditionType.COLLECT_KEYS
			ctx.target_keys = 4
		GameLaunchContext.StageID.STAGE_D:
			ctx.win_condition_type = GameLaunchContext.WinConditionType.DEFEAT_GATE_KEEPER
			ctx.target_keys = 4
		GameLaunchContext.StageID.STAGE_E:
			ctx.win_condition_type = GameLaunchContext.WinConditionType.COLLECT_KEYS
			ctx.target_keys = 4
		GameLaunchContext.StageID.STAGE_F:
			ctx.win_condition_type = GameLaunchContext.WinConditionType.COLLECT_KEYS
			ctx.target_keys = 4
			
	# 故事模式强力附加约束
	if ctx.sub_mode == GameLaunchContext.SoloSubMode.STORY_CAMPAIGN:
		ctx.require_all_jewels_offered = true # 必须供奉满全部 6 个宝石才算通关
```

---

### 5.4 序列化与存档快照模型 (`GameSaveSnapshot`)

为支持战役进度中断续玩（Save & Resume）与单人故事模式跨关卡继承，`GameLaunchContext` 提供完整的字典序列化反序列化能力：

```gdscript
## 导出可持久化快照字典
func serialize() -> Dictionary:
	return {
		"main_mode": main_mode,
		"sub_mode": sub_mode,
		"stage_id": stage_id,
		"difficulty": difficulty,
		"player_count": player_count,
		"starting_deck_size": starting_deck_size,
		"total_jewels_in_bank": total_jewels_in_bank,
		"hearts_initial": hearts_initial,
		"hearts_max": hearts_max,
		"seat_configs": seat_configs.duplicate(true),
		"win_condition_type": win_condition_type,
		"target_stars": target_stars,
		"target_keys": target_keys,
		"require_all_jewels_offered": require_all_jewels_offered
	}

## 自检校验方法
func is_valid() -> bool:
	if player_count < 2 or player_count > 4:
		return false
	if seat_configs.size() != player_count:
		return false
	if starting_deck_size != 5 and starting_deck_size != 7:
		return false
	if main_mode == MainMode.SOLO and player_count != 3:
		return false
	return true
```

---

## 6. 架构验收标准与边界测试矩阵

为保障前端场景与引擎实现完全契合本架构规格书，特制定以下 8 项验收黄金标准与回归测试矩阵：

| 校验编号 | 边界测试场景 | 预期测试输出与系统反应 | 映射母本条款 |
| :---: | :--- | :--- | :--- |
| **TC-ING-01** | 在单人模式下尝试强行传入 `player_count = 2` 或 `4` | `GameLaunchContextFactory` 强制断言拦截，纠正为 3，并配置 1 主 2 次席位。 | 第十一节 1 |
| **TC-ING-02** | 2 人多人对局初始牌库深度校验 | `starting_deck_size == 7`，两名玩家各自融合 2 张第二副颜色牌，移除 3 张牌。 | 第五节 3 |
| **TC-ING-03** | 3 人多人对局与单人魔像对局宝石储备校验 | `total_jewels_in_bank == 6`（采用专用 3 人宝石板块，严禁摆放 8 颗）。 | 第五节 3 / 第十一节 1 |
| **TC-ING-04** | 练习模式（Practice）资源脱耦校验 | 棋盘上 `target_stars == 0`，`hearts == 0`，宝石工坊完全关闭，魔像自带宝石。 | 第十二节 1~5 |
| **TC-ING-05** | 专业模式（Expert）河流卡组校验 | 河流奖励堆完全不生成神鹿 R 牌，顶层必须为紫色 1、5、9 号星星卡牌。 | 第十节 1 |
| **TC-ING-06** | 资深/专业模式下清行地形重置校验 | 监听到第 1 次清行后，中层与下层场地卡同时被移入漩涡，顶部翻开全新地形规则。 | 第十节 1 |
| **TC-ING-07** | 故事模式关卡 A 未供奉满 6 宝石结算校验 | 即便队伍已获得 4 颗黄金星星，但因宝石未满 6 个，终局判定依然输出为失败！ | 第十一节 2 |
| **TC-ING-08** | 战役未解锁关卡选关拦截校验 | 点击未解锁的 Stage C，状态机停留在 `STAGE_CAROUSEL` 并发出告警，禁止创建对局。 | 第二节 2 / 存档模型 |

---

> **设计签章**：Lead System Designer (AI Systems Architect)  
> **归档位置**：`docs/designer/Game_Ingress_And_Stage_Selection_Spec.md`  
> **后续联动**：通知 Coordinator 组织前端 UI 场景改造（`TitleScreen` / `StageSelectCarousel`）与核心配置层重构（`StageRunConfig.gd`），以此规格书为准绳展开自动化测试用例编写。
