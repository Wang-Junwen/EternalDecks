# 《永恒牌》（Eternal Decks）大特性设计规格书

> **特性代号**：`FEAT-001-SCENEFLOW-STAGEA`  
> **特性名称**：全局场景流转体系与 Stage A（自然之星）完整系统设计  
> **设计责任人**：Lead Game Designer & System Optimizer  
> **文档等级**：工程级冻结设计规约 (Ready for Implementation)  
> **创建日期**：2026-11-21  

---

## 一、 特性背景与设计目标

### 1.1 问题现状
在此前阶段，项目完成了“单人三魔偶原型模式”的核心规则验证，但存在两个结构性断层：
1. **缺少游戏全局生命周期与场景流转**：游戏启动后直接进入 `Main.tscn`（单局玩法桌面对局），没有标题主界面、没有关卡选择界面，结算后也仅能局限在当前对局重开，无法形成现代电子游戏的完整用户体验闭环。
2. **Stage A（自然之星 Nature Star）未形成独立的关卡规约注入实体**：关卡配置被硬编码在引擎初始化逻辑中，未实现“关卡数据驱动（Data-Driven Stage）”架构，不利于战役后续关卡（Stage B ~ F）的工业化扩展。

### 1.2 本特性设计目标
1. **建立高内聚、松耦合的全局场景流转框架**：
   - 标题主菜单 (`TitleScreen`) $\rightarrow$ 战役关卡选择 (`StageSelectScreen`) $\rightarrow$ 玩法桌面对局 (`Gameplay/Main`) $\rightarrow$ 结算与循环导航 (`Result & Loop`)。
2. **完成 Stage A（自然之星 Nature Star）的工程级设计与数据解耦**：
   - 定义统一的 `StageDefinition` 关卡元数据结构；
   - 完备规定 Stage A 专属规则、4 颗黄金星星获取闭环、永恒者与诅咒配置；
   - 局内动态展示 Stage A 关卡板块（Stage Card View），向玩家实时呈现通关进度与环境规则。
3. **遵循 Godot 4.x 纯代码自绘铁律**：零外部图片贴图依赖，全流程采用 ThemeStyles 与 CanvasItem 纯代码渲染，保障高品质暗黑奇幻桌游审美。

---

## 二、 全局场景流转架构与状态机

### 2.1 场景流转状态机 (Scene State Machine)

```mermaid
flowchart TD
    AppLaunch([游戏启动 / Godot Entry]) --> SceneRouter[场景路由调度器: SceneRouter]
    SceneRouter --> TitleScreen[1. 标题主菜单: TitleScreen]

    TitleScreen -->|点击 开始冒险| StageSelectScreen[2. 关卡选择界面: StageSelectScreen]
    TitleScreen -->|点击 规则手册| RuleModal[规则速查弹窗 / OPT-003]

    StageSelectScreen -->|点击 返回主菜单| TitleScreen
    StageSelectScreen -->|选中 Stage A 并点击 出征| GameplayScene[3. 玩法对局主场景: Gameplay]

    subgraph GameplayScene [玩法对局场景: Main / BoardView]
        FieldActive[对局进行中: 3 魔像轮转]
        FieldActive -->|按 ESC / 点击菜单| PauseModal[局内暂停与放弃菜单 / OPT-007]
        PauseModal -->|继续对局| FieldActive
        PauseModal -->|重新开始| ReloadStage[重置本关卡]
        PauseModal -->|放弃对局| StageSelectScreen
        
        FieldActive -->|达成 4 Stars| VictoryDialog[胜利结算弹窗]
        FieldActive -->|无法出牌 / 牌库摸空| DefeatDialog[失败结算弹窗]
    end

    VictoryDialog -->|再战一局| ReloadStage
    VictoryDialog -->|关卡选择| StageSelectScreen

    DefeatDialog -->|再战一局| ReloadStage
    DefeatDialog -->|关卡选择| StageSelectScreen
```

### 2.2 核心场景划分与职责边界

| 场景名称 | 场景文件推荐路径 | 核心职责 |
| :--- | :--- | :--- |
| **SceneRouter** (总控调度) | `scripts/ui/SceneRouter.gd` (可作为根节点控制器或主调度器) | 维护当前激活场景，负责场景实例化、数据跨场景传递与转场切换 |
| **TitleScreen** (标题主界面) | `scenes/title/TitleScreen.tscn` | 呈现《永恒牌》主视觉与氛围；提供“开始冒险”、“规则手册”、“设置”、“退出”入口 |
| **StageSelectScreen** (关卡选择) | `scenes/stages/StageSelectScreen.tscn` | 横向卡片式战役地图；展示 Stage A ~ F；查看关卡简报与目标；发起出征 |
| **Main / Gameplay** (对局玩法) | `scenes/main/Main.tscn` | 纯玩法对局容器，接收外部传入的 `StageDefinition` 并驱动 `GameEngine` 与 `BoardView` |

---

## 三、 Stage A（自然之星 Nature Star）工程级规则规约

### 3.1 关卡数据模型 (`StageDefinition.gd`)

关卡采用数据契约类进行解耦配置，定义位于 `scripts/core/models/StageDefinition.gd`：

```gdscript
class_name StageDefinition
extends RefCounted

var stage_id: String            # 关卡唯一ID，如 "STAGE_A"
var stage_title: String         # 关卡主标题，如 "Stage A: 自然之星"
var subtitle: String            # 副标题，如 "Nature Star"
var target_stars: int = 4       # 胜利目标所需星星数 (关卡A全局6颗，集齐4颗获胜)
var total_stars: int = 6        # 关卡内可夺取星星总数
var initial_hearts: int = 3     # 初始心心代币数量 (3个双面心心，初始均在左侧可用)
var initial_jewels: int = 8     # 宝石区初始储备宝石总数
var description: String         # 关卡战报与策略简报
var row_eternals: Dictionary = {} # 行绑定的永恒者组: {"mountain": ["A-1", "A-2", "A-3"], "cave": ["B-1", "B-2", "B-3"], "camp": ["C-1", "C-2", "C-3"]}
```

### 3.2 Stage A 专属主数据配置 (100% 依循官方正版说明书)

- **Stage ID**：`STAGE_A`
- **标题**：Stage A: 自然之星 (Nature Star)
- **通关目标**：在全版图 **6 颗黄金星星中夺取任意 4 颗星星 (4 / 6 Stars)**
- **初始公共资源**：
  - 3 个心心（位于第 4 回奖励区中层行左侧，全部可用）；
  - 8 个通用宝石（位于宝石区 8 大配方槽位中）；
  - 3 张河流稀有卡（R 牌）堆叠于 1 张【游戏结束牌】上方置于河流奖励区；
  - 6 颗星星放置于版图专属星标槽位中。
- **场地永恒者与行绑定**：
  - `Row 0 (Mountain)`：放置 3 位 A 组永恒者正面朝下（A-1 凤凰、A-2 美人鱼、A-3 国王各带 8 张专属牌堆，A-4 移出），数值严格升序 (1 ↗ 9)；
  - `Row 1 (Cave)`：放置 3 位 B 组永恒者正面朝下（B-1 幽灵、B-2 骷髅、B-3 女巫各带 8 张专属牌堆，B-4 移出），数值严格降序 (9 ↘ 1)；
  - `Row 2 (Camp)`：放置 3 位 C 组永恒者正面朝下（C-1 美杜莎、C-2 米诺陶、C-3 克拉肯各带 8 张专属牌堆，C-4 移出），自由无序。
- **真实永恒者诅咒（作用于场地区域 `▲`）**：
  - **A-1 凤凰**：`▲ 1 ❌`（禁止向场地打出数字 1）；
  - **B-2 骷髅**：`▲ 2 8 ❌`（禁止向场地打出数字 2 和 8）；
  - **C-1 美杜莎**：`▲ 红色与红绿双色 ❌`（禁止向场地打出红色卡与红绿双色卡）。
  *(其余永恒者诅咒严格依据 `Eternals_Master_Data_Spec.md` 触发与解除)*
- **关卡 A 全 6 颗星星夺取条件 (Star Conditions)**：
  1. **星 1 (复苏区前三位供奉)**：供奉宝石给复苏区域中的第 1、第 2 和第 3 个永恒者；
  2. **星 2 (复苏区中三位供奉)**：供奉宝石给复苏区域中的第 4、第 5 和第 6 个永恒者；
  3. **星 3 (全永恒者复苏)**：复苏全部 9 个永恒者（当第 9 个永恒者放入复苏区时直接获得，无需宝石）；
  4. **星 4 (1/5/9 炼金奇迹)**：使用 **1/5/9 配方** 生成宝石（配方自带星标奖励）；
  5. **星 5 (下层行第 4 回封印)**：完成**下层行（营地）的第 4 回清空**（获得第 4 回星标奖励，该行永久关闭）；
  6. **星 6 (A 组能力共鸣)**：打出 **三张 A 组永恒者专属能力卡** 到关卡 A 板块区。
- **全队败北条件**：
  - 任何玩家在自身回合，手牌无法合法打入场地、无法合法打入河流、也无法执行制宝或传牌（无任何法定行动可执行）；
  - 河流奖励区的 3 张稀有卡被领光后，河流第 4 次满 5 张触发清空，当前玩家摸到**【游戏结束卡】**，全队立即失败。

---

## 四、 界面与视觉表现规约 (UI/UX Specification)

### 4.1 标题主界面 (`TitleScreen.tscn`)
- **构图比例**：16:9（1920 × 1080 标准视口，CanvasItem 自适应缩放）；
- **纯代码自绘视觉**：
  - 背景：深石墨灰渐变（`Color(0.08, 0.09, 0.11)`）；
  - 徽标：程序化绘制中央金色衔尾蛇双重几何环（Ouroboros Seal），中心镶嵌暗金八角星；
  - 主标题：大字号《永恒牌》（ETERNAL DECKS），字体采用黄金辉光渐变色（`Color(0.94, 0.84, 0.52)`）；
  - 副标题：*A Cooperative Limited-Communication Puzzle Game*；
- **按钮群交互**：
  - 【开始冒险 / START】：长矩形黄铜金边高亮按钮，主行动点；
  - 【规则速查 / RULEBOOK】：次级暗金按钮，呼出规则速查面板；
  - 【退出游戏 / QUIT】：危险红暗色微光小按钮。

---

### 4.2 关卡选择界面 (`StageSelectScreen.tscn`)
- **布局划分**：
  - **顶部导航条 (Top Navigation Bar, 高度 80px)**：
    - 左侧：【< 返回主菜单 (Back)】按钮；
    - 中央：大标题【战役模式 (CAMPAIGN)】；
    - 右侧：【📖 规则速查】快捷入口。
  - **中央关卡卡片展台 (Stage Carousel / Grid, 高度 620px)**：
    - 横向排列 4~6 张标准关卡卡片（Stage Card）：
      - **Stage A: 自然之星 (Nature Star)**：【已开放 (OPEN)】，绿金辉光边框，显示 3 位永恒者微缩图标与 4 颗空星进度条，点击激活选中并允许出征；
      - **Stage B: 深渊之影 (Abyss Shadow)**：【封印中 (LOCKED)】，半透明暗岩质感，表面程序化自绘暗金双交叉粗锁链与几何挂锁，悬停提示“通关 Stage A 解锁”；
      - **Stage C ~ F**：【待探索 (LOCKED)】，深色封印态。
  - **底部关卡简报看板 (Stage Briefing Panel, 高度 260px)**：
    - 联动显示当前选中关卡的详细战报：
      - 关卡代号、难度星级（Stage A 为 ★☆☆☆☆）；
      - 核心胜利目标：“收集并点亮 4 颗黄金星星”；
      - 特殊机制速览：“山脉升序、洞窟降序、营地自由；宝石供奉解咒；生命之河泄压”；
      - 右下角巨型高亮按钮：【立即出征 (START BATTLE) ⚔】。

---

### 4.3 局内 Stage A 板块与目标看板 (`StageCardView.gd`)
- 位于玩法桌面右上角（原关卡板块区域）：
  - 顶部显示：`STAGE A: 自然之星`
  - 动态星星栏：4 个程序化绘制的五角星槽位，已收集为金光闪烁（⭐），未收集为暗金空心刻痕（☆）；
  - 悬停浮窗（Tooltip）：清晰列明 4 颗星星的当前获取状态（如“凤凰之星: 已获取”、“骷髅之星: 未获取”、“第4圈封印之星: 未达成”）。

---

### 4.4 局内暂停与结算导航升级
- **局内 ESC 暂停菜单 (`PauseDialog.gd`)**：
  - 玩家按 ESC 呼出；
  - 提供【继续对局】、【重新开始】、【放弃并返回关卡选择】。
- **胜利/失败结算弹窗升级 (`GameOverDialog.gd`)**：
  - 统一并列两个操作按钮：
    - 【再来一局 (Retry)】
    - 【关卡选择 (Stage Select)】（胜利时以金色高亮引导玩家返回选关）。

---

## 五、 工程落地分步实施计划 (Implementation Plan)

为确保工程落地严谨有序，划分为 4 个敏捷交付 Phase：

- **Phase 1: 关卡模型与数据契约搭建**
  - 新建 `scripts/core/models/StageDefinition.gd` 与 Stage A 配置工厂；
  - 改造 `GameEngine.gd`，支持 `initialize_stage(stage_def: StageDefinition, seed_val: int)` 动态关卡注入。
- **Phase 2: 全局场景调度与界面构建**
  - 新建 `scripts/ui/SceneRouter.gd`（管理 Title $\leftrightarrow$ StageSelect $\leftrightarrow$ Gameplay 转场）；
  - 新建 `scenes/title/TitleScreen.tscn` / `TitleScreen.gd`；
  - 新建 `scenes/stages/StageSelectScreen.tscn` / `StageSelectScreen.gd` / `StageCard.gd`。
- **Phase 3: 玩法场景 `Main.gd` 与 `BoardView` 适配**
  - 升级 `Main.gd`，支持从 `SceneRouter` 接收关卡定义并支持局内返回选关；
  - 升级 `GameOverDialog` 与新增局内 ESC 暂停菜单；
  - 在 `BoardView` 右上角呈现动态 `StageCardView`。
- **Phase 4: 全流程联调与自动化测试覆盖**
  - 编写场景流转与 Stage A 规则注入测试用例，确保无空引用与内存泄漏；
  - 验证 4 颗星星获取与胜负判定逻辑。

---

## 六、 验收标准 (Acceptance Criteria)

1. **场景流转完整性**：
   - 游戏启动进入 `TitleScreen`；
   - 点击“开始冒险”平滑过渡至 `StageSelectScreen`；
   - 在关卡选择界面点击 Stage A 的“立即出征”，成功加载对局；
   - 局内按 ESC 或结算后点击“关卡选择”，能够安全返回 `StageSelectScreen`，全流程无报错。
2. **Stage A 规则与表现保真度**：
   - 严格初始化 3 魔像席位、山脉/洞窟/营地三行与凤凰/骷髅/美杜莎 3 位永恒者；
   - 初始心心为 2 可用 / 0 已消耗，初始宝石为 0；
   - 右上角 Stage A 板块实时且准确反映 4 颗星星的收集进度；
   - 收集满 4 颗星星时正确弹出胜利面板，无法出牌时正确弹出失败面板。
3. **视觉与渲染合规性**：
   - 全流程 0 外部贴图引用，全代码自绘符合《永恒牌》高质感暗黑桌游风格。
