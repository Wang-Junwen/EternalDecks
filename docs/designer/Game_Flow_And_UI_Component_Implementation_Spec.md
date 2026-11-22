# 《永恒牌》（Eternal Decks）全局场景流转、UI 组件架构与控制器接驳工程设计规约
### Game Flow, UI Component Architecture & Controller Bridge Specification

> **文档版本**：v1.0.0 (Engineering Design Baseline)  
> **文档密级**：项目核心设计规约（内部公开）  
> **执行角色**：主游戏策划与系统设计官（Lead Game Designer & Systems Architect）  
> **前置依赖**：`docs/designer/Game_Ingress_And_Stage_Selection_Spec.md`  
> **工程使命**：将全局入口状态机、战役选关、难度矩阵与单/多人控制器模型具象化为工业级、完备、无歧义的 Godot 4 前端与控制层实施方案，供开发 Agent 零臆造直接实施。

---

## 目录索引

1. [全局路由与视图调度架构 (`SceneRouter`)](#1-全局路由与视图调度架构-scenerouter)
   - 1.1 路由架构模式：单例中枢与视图堆栈 (View Stack)
   - 1.2 `SceneRouter.gd` 核心接口与信号契约
   - 1.3 场景切换生命周期与过渡遮罩 (Scene Transition Flow)
   - 1.4 全局 Esc 键与中断回退状态机 (Back Navigation)
2. [前端 UI 场景节点树与布局线框规约](#2-前端-ui-场景节点树与布局线框规约)
   - 2.1 主菜单界面 (`TitleScreen.tscn`) 节点树与布局
   - 2.2 单人子模式选择弹窗 (`SoloSubModeDialog.tscn`)
   - 2.3 本地多人人数配置弹窗 (`PlayerCountModal.tscn`)
   - 2.4 战役选关大地图 (`StageSelectScreen.tscn`) 与卡片展台 (`StageCard.tscn`)
   - 2.5 关卡战备详情浮层 (`StageDetailsPanel.tscn`)
   - 2.6 难度梯度配置弹窗 (`DifficultyDialog.tscn`)
   - 2.7 本地多人交接黑幕屏 (`TurnHandoverOverlay.tscn`)
3. [UI 视觉风格系统与多汁感动效规范 (Juiciness & Styling)](#3-ui-视觉风格系统与多汁感动效规范-juiciness--styling)
   - 3.1 统一色彩体系与调色板定义 (`ThemeStyles.gd`)
   - 3.2 控件状态样式与程序化自绘规格 (`StyleBoxFlat`)
   - 3.3 交互微动效与补间动画曲线 (`Tween / CardAnimator`)
   - 3.4 核心音效触发点位表 (Audio Event Matrix)
4. [控制器解耦架构与输入状态机接驳 (`IPlayerController`)](#4-控制器解耦架构与输入状态机接驳-iplayercontroller)
   - 4.1 控制器接口与统一生命周期契约 (`IPlayerController.gd`)
   - 4.2 单人魔像三位一体控制器 (`SoloGolemController.gd`) 交互实现
   - 4.3 本地多人同机轮替控制器 (`PassAndPlayController.gd`) 交互实现
   - 4.4 对局棋盘 (`BoardView.gd`) 席位排布自适应拓扑
5. [数据模型无缝桥接与持久化落地 (`SaveSystem`)](#5-数据模型无缝桥接与持久化落地-savesystem)
   - 5.1 `StageRunConfig` 兼容迁移至 `GameLaunchContext`
   - 5.2 战役持久化读写与原子化防损坏机制 (`SaveSystem.gd`)
   - 5.3 关卡结算与跨场景数据回调闭环
6. [开发 Agent 分阶段实施蓝图与自动化测试矩阵](#6-开发-agent-分阶段实施蓝图与自动化测试矩阵)
   - 6.1 里程碑任务分解 (Milestones M1 ~ M4)
   - 6.2 自动化测试用例清单与验收基准

---

## 1. 全局路由与视图调度架构 (`SceneRouter`)

在 `Game_Ingress_And_Stage_Selection_Spec.md` 确立的 9 大状态节点（ST-00 ~ ST-08）基础上，本节将抽象状态落地为 Godot 4 引擎中的视图调度管理器 `SceneRouter`。

### 1.1 路由架构模式：单例中枢与视图堆栈 (View Stack)

`SceneRouter` 采用 **Autoload 全局单例**（注册为 `SceneRouter`），维护整个游戏进程的顶层视窗容器、弹窗堆栈（Modal Stack）以及不可变的启动参数：

```mermaid
flowchart TD
    subgraph RootViewport ["Root Viewport (1920x1080)"]
        SceneRoot["SceneRoot (主场景挂载根节点)"]
        ModalOverlayLayer["ModalOverlayLayer (弹窗蒙版层 CanvasLayer)"]
        TransitionCurtain["TransitionCurtain (全局转场遮罩 CanvasLayer)"]
    end

    subgraph SceneRouterManager ["SceneRouter (Autoload Singleton)"]
        NavStack["Navigation Stack (导航回退栈)"]
        ActiveContext["active_launch_context: GameLaunchContext"]
        SaveManager["SaveSystem (存档读写器)"]
    end

    SceneRouterManager --> SceneRoot
    SceneRouterManager --> ModalOverlayLayer
    SceneRouterManager --> TransitionCurtain
```

- **SceneRoot**：承载全屏一级视图（`TitleScreen` ➔ `StageSelectScreen` ➔ `Main` 棋盘场景）。同一时刻只存在一个激活的主场景。
- **ModalOverlayLayer**：承载交互弹窗（`ModeSelectDialog`、`SoloSubModeDialog`、`PlayerCountModal`、`DifficultyDialog`、`StageDetailsPanel` 等）。支持多层嵌套压栈与无损回退。
- **TransitionCurtain**：恒定处于最顶层的纯黑带呼吸粒子遮罩，用于平滑场景淡入淡出（Fade-in / Fade-out 0.25s），杜绝场景实例化时的黑屏掉帧与资源抖动。

---

### 1.2 `SceneRouter.gd` 核心接口与信号契约

开发 Agent 必须依循以下接口签名重构或扩展 `scripts/core/SceneRouter.gd`：

```gdscript
# scripts/core/SceneRouter.gd
class_name SceneRouter
extends Node

## 全局路由与视图调度单例

signal navigation_started(from_scene: String, to_scene: String)
signal navigation_completed(current_scene: String)
signal modal_opened(modal_name: String)
signal modal_closed(modal_name: String)
signal stage_unlocked(stage_id: String)
signal campaign_saved()

## 常量场景路径表
const PATH_TITLE_SCREEN: String = "res://scenes/title/TitleScreen.tscn"
const PATH_STAGE_SELECT: String = "res://scenes/stages/StageSelectScreen.tscn"
const PATH_BOARD_MAIN: String   = "res://scenes/main/Main.tscn"

## 预加载弹窗预制体
const MODAL_SOLO_SUB: PackedScene   = preload("res://scenes/ui/SoloSubModeDialog.tscn")
const MODAL_PLAYER_COUNT: PackedScene = preload("res://scenes/ui/PlayerCountModal.tscn")
const MODAL_DIFFICULTY: PackedScene   = preload("res://scenes/ui/DifficultyDialog.tscn")
const MODAL_STAGE_DETAIL: PackedScene = preload("res://scenes/ui/StageDetailsPanel.tscn")

## 运行时状态
var active_launch_context: GameLaunchContext = null
var current_scene_node: Node = null
var modal_stack: Array[Control] = []
var save_system: SaveSystem = null

## 核心导航方法
func navigate_to_title() -> void
func navigate_to_stage_select() -> void
func launch_game(launch_ctx: GameLaunchContext) -> void
func restart_current_game() -> void
func return_to_stage_select_from_game() -> void

## 弹窗堆栈管理方法
func push_modal(modal_scene: PackedScene) -> Control
func pop_modal() -> void
func pop_all_modals() -> void

## 关卡结算与成就流转
func handle_stage_victory(stars_gained: int, turns_used: int, score: int = 0) -> void
func handle_stage_defeat(defeat_reason: String) -> void
```

---

### 1.3 场景切换生命周期与过渡遮罩 (Scene Transition Flow)

当调用 `launch_game(launch_ctx)` 时，触发严密的五阶段异步装配流：

```mermaid
sequenceDiagram
    autonumber
    actor Player as 玩家操作
    participant UI as 当前 UI / 弹窗
    participant Router as SceneRouter
    participant Curtain as TransitionCurtain
    participant Engine as GameEngine
    participant Board as BoardView

    Player->>UI: 点击出征 (Launch)
    UI->>Router: launch_game(launch_ctx)
    Router->>Curtain: fade_out(0.25s)
    Curtain-->>Router: 遮罩完全变黑 (black_screen)
    Router->>Router: pop_all_modals() 释放弹窗
    Router->>UI: queue_free() 释放旧主场景
    Router->>Board: instantiate(PATH_BOARD_MAIN)
    Router->>Engine: GameEngine.initialize(launch_ctx)
    Router->>Board: BoardView.setup(Engine, launch_ctx)
    Router->>Curtain: fade_in(0.35s)
    Curtain-->>Player: 展现战场全貌，首回合开始
```

- **无缝保全铁律**：在步骤 7 完成前，旧场景绝不提前释放；若步骤 8 初始化断言失败，系统捕获异常并调用 `pop_all_modals()` 安全回退至 `TitleScreen`，严禁抛出野指针崩坏画面。

---

### 1.4 全局 Esc 键与中断回退状态机 (Back Navigation)

在任何场景或弹窗下，按下键盘 `Esc` 键或手柄 `B` 键，统一触发 `SceneRouter._unhandled_input(event)`：

1. **若当前 `modal_stack.size() > 0`**：
   - 弹出栈顶弹窗，调用 `top_modal.close_animated()` 并释放；
   - 焦点自动归还给下一层弹窗或底层场景。
2. **若当前位于 `StageSelectScreen` 且无弹窗**：
   - 触发淡出过渡，平滑返回 `TitleScreen`。
3. **若当前位于对局棋盘 `BoardView`**：
   - 不直接退出！在 `ModalOverlayLayer` 压入 `PauseDialog`（暂停菜单：继续游戏 / 规则速查 / 重启对局 / 返回选关大地图）。
4. **若当前位于 `TitleScreen`**：
   - 聚焦于“退出游戏”按钮，或弹出二次确认退出弹窗。

---

## 2. 前端 UI 场景节点树与布局线框规约

所有场景均遵循 **1920x1080 (16:9)** 设计分辨率，使用 Godot 4 的标准锚点系统（Anchors Preset）保证高低 DPI 下完全自适应。

### 2.1 主菜单界面 (`TitleScreen.tscn`) 节点树与布局

#### 布局线框草图
```
+-----------------------------------------------------------------------------+
|                                                                 [音量/设置] |
|                                                                             |
|                           ETERNAL DECKS                                     |
|                           《 永 恒 牌 》                                    |
|                   - 众 神 遗 落 的 炼 金 秘 典 -                              |
|                                                                             |
|                         [ ⚔ 单人探索模式 ]                                  |
|                         [ 👥 本地同机多人 ]                                 |
|                         [ 📖 规则速查手册 ]                                 |
|                         [ ⚙ 系统首选项   ]                                 |
|                         [ 🚪 退出游戏     ]                                 |
|                                                                             |
| v1.0.0-Gold (Stage A Engine Ready)                    © 2026 Hiroken Rules  |
+-----------------------------------------------------------------------------+
```

#### 完整节点树拓扑 (Node Hierarchy)
```
TitleScreen (Control, Full Rect: 1920x1080)
├── Background (TextureRect / ColorRect, Full Rect, Color: #0A0F1D)
├── OuroborosBadge (Control, Center, Size: 600x600, 自绘旋转法阵)
├── TitleVBox (VBoxContainer, Center Top, Pos: (660, 160), Size: 600x200)
│   ├── LogoLabel (Label, Text: "ETERNAL DECKS", Size: 64pt, Color: #F59E0B)
│   ├── SubtitleLabel (Label, Text: "《永恒牌》", Size: 36pt, Color: #E2E8F0)
│   └── FlavorLabel (Label, Text: "众神遗落的炼金秘典", Size: 18pt, Color: #94A3B8)
├── MenuVBox (VBoxContainer, Center, Pos: (760, 480), Size: 400x380, Separation: 16)
│   ├── SoloButton (Button, Text: "⚔ 单人探索模式", CustomMinSize: (400, 56))
│   ├── PassPlayButton (Button, Text: "👥 本地合作模式 (Pass-and-Play)", CustomMinSize: (400, 56))
│   ├── HandbookButton (Button, Text: "📖 规则与永恒者图鉴", CustomMinSize: (400, 50))
│   ├── SettingsButton (Button, Text: "⚙ 音效与偏好设置", CustomMinSize: (400, 50))
│   └── ExitButton (Button, Text: "🚪 退出游戏", CustomMinSize: (400, 50))
└── FooterHBox (HBoxContainer, Bottom Wide, Margin: (40, 0, 40, 20))
    ├── VersionLabel (Label, Text: "v1.0.0 (Official Hiroken Engine)", Color: #64748B)
    └── Spacer (Control, SizeFlagsHorizontal: Expand)
    └── CopyrightLabel (Label, Text: "© 2026 Eternal Decks Studio", Color: #64748B)
```

- **按钮信号绑定**：
  - `SoloButton.pressed` ➔ 弹出 `SoloSubModeDialog`。
  - `PassPlayButton.pressed` ➔ 弹出 `PlayerCountModal`。
  - `HandbookButton.pressed` ➔ 弹出 `RuleHandbookDialog`。
  - `ExitButton.pressed` ➔ 退出游戏进程。

---

### 2.2 单人子模式选择弹窗 (`SoloSubModeDialog.tscn`)

严格呈现官方母本三大独立单人子玩法：

#### 布局线框草图
```
+-----------------------------------------------------------------------------+
|                               选择单人探索子模式                             |
|       [X] 关闭                                                              |
|                                                                             |
|  +--------------------+   +--------------------+   +---------------------+  |
|  |     魔像崛起       |   |   炼金术士与猫     |   |    官方练习模式     |  |
|  |  (Rise of Golems)  |   | (Alchemist & Cat)  |   | (Practice Sandbox)  |  |
|  |                    |   |                    |   |                     |  |
|  | • 1人运筹3台魔像   |   | • 5关连续剧情战役  |   | • 零死锁新手沙盒    |  |
|  | • 手牌全公开透明   |   | • 必须供奉满6宝石  |   | • 移除星星与宝石工坊|  |
|  | • 圆片化身过牌神技 |   | • 救出黑猫/卡牌改造|   | • 魔像自带解咒宝石  |  |
|  | • 自由选拔A~F关卡  |   | • 100分制严苛结算  |   | • 9位复苏直接通关   |  |
|  |                    |   |                    |   |                     |  |
|  |    [ 选定并选关 ]  |   |   [ 启程战役 (A) ] |   |    [ 快速演练 ]     |  |
|  +--------------------+   +--------------------+   +---------------------+  |
+-----------------------------------------------------------------------------+
```

#### 节点层级与脚本交互
- 根节点：`SoloSubModeDialog (PanelContainer, Center, Size: 1200x700)`
- 内部采用 `HBoxContainer` 分列三张 `ModeCardPanel`，悬停时触发卡片浮起微动效（Scale 1.0 ➔ 1.04，边框由 `#334155` 高亮为 `#38BDF8`）。
- **选择逻辑分流**：
  - 点击“魔像崛起” ➔ 设定 `launch_ctx.sub_mode = SOLO_GOLEMS`，跳转至 `StageSelectScreen`。
  - 点击“炼金术士与猫” ➔ 设定 `launch_ctx.sub_mode = STORY_CAMPAIGN`，读取战役进度，直接锁定从当前未完成关卡开始。
  - 点击“官方练习模式” ➔ 设定 `launch_ctx.sub_mode = PRACTICE`，难度强制锁死为 `NOVICE`，直接调用 `launch_game()` 进入对局。

---

### 2.3 本地多人人数配置弹窗 (`PlayerCountModal.tscn`)

#### 布局线框草图
```
+-----------------------------------------------------------------------------+
|                               本地合作模式 - 选择探险人数                    |
|                                                                             |
|             [ 👥 2 人 局 ]       [ 👥 3 人 局 ]       [ 👥 4 人 局 ]        |
|                                                                             |
|  +-----------------------------------------------------------------------+  |
|  | 💡 当前人数专属规则提示 (Dynamic Rule Callout)                          |  |
|  | • 每位探险者初始牌库为 7 张 (主色5张 + 随机副色2张垫底)，手牌上限3张   |  |
|  | • 棋盘摆放 8 颗标准宝石工坊                                           |  |
|  | • 沟通圆片用于插标推演，手牌受隐私交接屏保护                          |  |
|  +-----------------------------------------------------------------------+  |
|                                                                             |
|                     [ 取 消 ]                  [ 确 定 并 选 关 ➔ ]         |
+-----------------------------------------------------------------------------+
```

- **动态说明联动规范 (Dynamic Callout Binding)**：
  - 点击 `2人局`：提示“初始牌库 7 张（5主色+2杂色垫底，从剩余两色中移出各3张纯色牌），工坊摆放 8 颗宝石，每人 2 枚沟通圆片”。
  - 点击 `3人局`：提示“初始牌库 5 张纯色牌，**使用专用 3 人宝石板块（仅 6 颗宝石）**，每人 2 枚沟通圆片”。
  - 点击 `4人局`：提示“初始牌库 5 张纯色牌，工坊摆放全额 8 颗宝石，每人 2 枚沟通圆片”。

---

### 2.4 战役选关大地图 (`StageSelectScreen.tscn`) 与卡片展台 (`StageCard.tscn`)

#### 布局线框草图 (1920x1080)
```
+-----------------------------------------------------------------------------+
| [ < 返回主菜单 ]              战役关卡演进展台 (Campaign Map)      [模式: 魔像崛起] |
+-----------------------------------------------------------------------------+
|                                                                             |
|  < [左翻]                                                           [右翻] >|
|                                                                             |
|    +-------------+   +-------------+   +-------------+   +-------------+    |
|    |   Stage A   |   |   Stage B   |   |   Stage C   |   |   Stage D   |    |
|    |  自然之星   |   |   幽灵镇    |   |    迷宫     |   |   守门人    |    |
|    |  ★★★        |   |  🔒 锁定    |   |  🔒 锁定    |   |  🔒 锁定    |    |
|    | 目标: 4★   |   | 前置: 过A关 |   | 前置: 过B关 |   | 前置: 过C关 |    |
|    | [查看战备]  |   |             |   |             |   |             |    |
|    +-------------+   +-------------+   +-------------+   +-------------+    |
|                                                                             |
+-----------------------------------------------------------------------------+
| 关卡简报: 【Stage A - 自然之星】在古老森林中唤醒首批永恒者，达成4颗黄金星星！  |
| 最佳成绩: 18 回合 | 最高难度: EXPERT              [ ⚔ 进入关卡战备详情 ➔ ]  |
+-----------------------------------------------------------------------------+
```

#### `StageCard.tscn` 控件规格与状态机
`StageCard` 拥有三种视觉呈现态：
1. **`LOCKED`（锁死态）**：
   - 整体灰度化（Color: `#475569`），中心叠加暗金金属锁链与大锁头图标；
   - 底部高亮显眼红色警告：“需通关 Stage X 解锁”。禁止点击。
2. **`UNLOCKED`（已解锁就绪态）**：
   - 呈现关卡全彩主视觉；边缘金色流光轮廓；
   - 显示已获得的精通星级（0~3 颗黄色五角星）与最佳耗时。
3. **`SELECTED`（当前激活选中态）**：
   - 整体上浮 12 像素，背光泛起青色辉光；底部简报面板自动同步其详情。

---

### 2.5 关卡战备详情浮层 (`StageDetailsPanel.tscn`)

玩家选定关卡点击“进入关卡战备详情”后滑出本浮层：

#### 布局拓扑
- **左侧：永恒者出场预览 (Eternals Lineup)**：
  - 上层行（4位）、中层行（4位）、下层行（4位）的小头像及常驻 `▲` 场地诅咒图标；
  - 悬停永恒者卡片可展示悬浮 Tips，透视其 8 张牌堆结构。
- **右侧：核心胜负与机制摘要 (Objectives & Rules)**：
  - 胜负判定：如“夺取 4 颗黄金星星”、“收集 4 把通关钥匙”；
  - 关卡特殊机制：第 4 回封门机制、1/5/9 奇迹配方等；
  - 底部按钮：`[选择难度并出征 ➔]` ➔ 弹出 `DifficultyDialog`。

---

### 2.6 难度梯度配置弹窗 (`DifficultyDialog.tscn`)

#### 布局线框草图
```
+-----------------------------------------------------------------------------+
|                                选择出征难度等级                             |
|                                                                             |
|   +---------------+  +---------------+  +---------------+  +---------------+ |
|   |   新手模式    |  |   标准模式    |  |   资深模式    |  |   专业模式    | |
|   |    Novice     |  |   Standard    |  |   Advanced    |  |    Expert     | |
|   |     (★)       |  |     (★★)      |  |    (★★★)      |  |    (★★★★)     | |
|   +---------------+  +---------------+  +---------------+  +---------------+ |
|                                                                             |
|  +-----------------------------------------------------------------------+  |
|  | 难度实效对照明细 (Difficulty Parameter Spec):                           |  |
|  | • 场地机制: 中层固定【洞穴】 / 下层【动态场地牌堆】(每次清行更迭新场地)   |  |
|  | • 初始生命: 3 颗完整心心 (可恢复至上限 3)                               |  |
|  | • 河流奖励: 3 张长角神鹿万能稀有卡 (R 牌)                               |  |
|  +-----------------------------------------------------------------------+  |
|                                                                             |
|                     [ 返 回 战 备 ]            [ ⚔ 开启对局引擎 ➔ ]         |
+-----------------------------------------------------------------------------+
```

- **交互硬拦截**：若在单人“官方练习模式”下，本弹窗被跳过（强制 `NOVICE`）；若玩家选择 `EXPERT`，说明文本显著变红警示：“河流 R 牌将被移除，替换为紫色星星卡，全牌库无神鹿护体！”。

---

### 2.7 本地多人交接黑幕屏 (`TurnHandoverOverlay.tscn`)

在本地同机多人（Pass-and-Play）对局中，用于彻底杜绝非当前玩家窥屏，捍卫官方“禁止查看队友手牌”母本铁律：

#### 交互全流程
```mermaid
stateDiagram-v2
    [*] --> PlayerATurn: 探险者 1 决策中
    PlayerATurn --> TriggerHandoff: 探险者 1 点击【结束回合】
    
    state TriggerHandoff {
        HideCards: 当前手牌平滑飞出并遮蔽
        ShowBlackout: 全屏升起纯黑磨砂遮罩 (Alpha 0.95)
        DisplayNotice: 大字浮现 "请将设备交给【探险者 2】"
    }

    TriggerHandoff --> WaitingConfirm: 等待探险者 2 就座
    WaitingConfirm --> RevealHand: 探险者 2 点击【我已就绪，揭晓手牌】
    
    state RevealHand {
        DismissOverlay: 遮罩消散 (Fade-out 0.2s)
        DealCardsAnim: 探险者 2 的私密手牌翻转展开至主操作槽
    }
    
    RevealHand --> PlayerBTurn: 探险者 2 回合正式开始
```

---

## 3. UI 视觉风格系统与多汁感动效规范 (Juiciness & Styling)

依据项目 `presentation/ThemeStyles.gd`，UI 采用**纯代码程序化自绘 (`StyleBoxFlat`)** 结合动态微动效，打造厚重奇幻桌面质感。

### 3.1 统一色彩体系与调色板定义 (`ThemeStyles.gd`)

开发 Agent 统一调用以下预设色板，严禁在业务场景中硬编码十六进制颜色值：

```gdscript
# scripts/presentation/ThemeStyles.gd 调色板基准
const COLOR_BG_DARK: Color        = Color("#0A0F1D") # 宇宙深邃石板夜空
const COLOR_PANEL_BG: Color       = Color("#131D31") # 悬浮面板底色
const COLOR_PANEL_BORDER: Color   = Color("#2A3A5A") # 磨砂边缘镶边
const COLOR_GOLD_ACCENT: Color    = Color("#F59E0B") # 黄金星星/胜利徽章金色
const COLOR_CYAN_FOCUS: Color     = Color("#38BDF8") # 当前激活/悬停天青色
const COLOR_CRIMSON_ALERT: Color  = Color("#EF4444") # 诅咒/锁定/警告绯红色
const COLOR_EMERALD_NATURE: Color = Color("#10B981") # Stage A 自然翡翠绿
const COLOR_PURPLE_MYSTIC: Color  = Color("#8B5CF6") # Stage B 幽灵镇秘术紫
```

---

### 3.2 控件状态样式与程序化自绘规格 (`StyleBoxFlat`)

所有主要按钮（`Button`）必须具备以下四种状态的平滑反馈：

| 按钮状态 | 背景色 (`bg_color`) | 边框色 (`border_color`) | 边框宽度 | 圆角半径 (`corner_radius`) | 阴影深度 (`shadow_size`) |
| :--- | :--- | :--- | :---: | :---: | :---: |
| **Normal** | `#1E293B` (深钢蓝) | `#334155` (暗灰蓝) | 2 px | 8 px | 0 px |
| **Hover** | `#334155` (明钢蓝) | `#38BDF8` (天青流光) | 2 px | 8 px | 8 px (`#38BDF840`) |
| **Pressed** | `#0F172A` (沉底蓝) | `#F59E0B` (熔炼金) | 3 px | 8 px | 2 px |
| **Disabled** | `#0F172A80` (半透暗沉) | `#1E293B` | 1 px | 8 px | 0 px |

---

### 3.3 交互微动效与补间动画曲线 (`Tween / CardAnimator`)

1. **按钮悬停浮动 (Button Hover Squeeze)**：
   - 鼠标进入时，按钮在 `0.12s` 内缩放至 `1.03` 倍，位置沿 Y 轴上浮 `2px`（`TRANS_CUBIC, EASE_OUT`）；
   - 鼠标移出时，`0.1s` 平滑恢复原始尺寸与位置。
2. **卡片展台轮播惯性滑动 (Carousel Inertial Scroll)**：
   - 切换关卡时，容器水平位移采用 `TRANS_QUINT, EASE_OUT`，耗时 `0.35s`，营造重型机械卡牌展台的推移顿挫感。
3. **弹窗压栈与弹出弹簧动效 (Modal Spring Entrance)**：
   - 弹窗打开：从 `scale = Vector2(0.85, 0.85)` 与 `modulate.a = 0.0` 弹入至 `scale = Vector2(1.0, 1.0)`，耗时 `0.22s`（`TRANS_BACK, EASE_OUT`）；
   - 弹窗关闭：`scale = Vector2(0.9, 0.9)`，`modulate.a = 0.0`，耗时 `0.15s`（`TRANS_QUAD, EASE_IN`）。

---

### 3.4 核心音效触发点位表 (Audio Event Matrix)

所有音效通过全局音频总线调度：

| 事件标识符 | 建议音效特征 (Sound Profile) | 响度增益 | 触发场景 |
| :--- | :--- | :---: | :--- |
| `SFX_BTN_HOVER` | 极轻微石质摩擦/短促风切声 (50ms) | -12 dB | 任意可交互按钮鼠标悬停 |
| `SFX_BTN_CONFIRM` | 沉重玄铁扣合与齿轮咬合声 | -3 dB | 点击确认/开始探索/出征 |
| `SFX_MODAL_POP` | 古老羊皮卷轴迅速展开声 | -6 dB | 弹窗浮现 |
| `SFX_MODAL_CLOSE` | 卷轴收束声 | -8 dB | 弹窗关闭 / Esc 回退 |
| `SFX_STAGE_LOCKED` | 沉重铁链撞击与锁闭拒绝音 | 0 dB | 尝试点击未解锁关卡 |
| `SFX_STAR_REVEAL` | 清脆悦耳的水晶风铃与星光共鸣 | +2 dB | 结算界面黄金星星逐颗点亮 |

---

## 4. 控制器解耦架构与输入状态机接驳 (`IPlayerController`)

为了完美实现单人 1 控 3 魔像与多人同机轮替的彻底解耦，系统确立 `IPlayerController` 抽象契约。

### 4.1 控制器接口与统一生命周期契约 (`IPlayerController.gd`)

```gdscript
# scripts/interaction/IPlayerController.gd
class_name IPlayerController
extends RefCounted

## 统一抽象玩家控制器契约

signal action_requested(command: GameCommand)
signal turn_ready_acknowledged(seat_id: int)

var seat_id: int = 0
var controller_name: String = "BaseController"
var is_active: bool = false

## 当轮到该控制器掌控的回合时被引擎调用
func notify_turn_started(p_seat_id: int, p_game_state: GameState) -> void:
	seat_id = p_seat_id
	is_active = true

## 当回合结束或被强行中断时被调用
func notify_turn_ended(p_seat_id: int) -> void:
	is_active = false

## 检查是否拥有合法的操作权
func can_interact() -> bool:
	return is_active
```

---

### 4.2 单人魔像三位一体控制器 (`SoloGolemController.gd`) 交互实现

- **核心职责**：
  - 单一玩家掌控全部 3 个席位（0: 阿尔法 α, 1: 贝塔 β, 2: 伽马 γ）；
  - **全知全手牌展示**：`BoardView` 同时渲染三台魔像的手牌槽，当前行动魔像的手牌以金色高亮标识，非活跃魔像手牌半透明常驻可供推演；
  - **沟通圆片转化为“自由摸牌动作”**：
    - 每台魔像头像右上方常驻其专属的 2 枚圆片按钮（`InsightTokenButton`）；
    - **玩家可在任意时机（不受当前是谁的回合限制）点击任一魔像的圆片**；
    - 点击后直接生成并派发 `UseInsightCommand.new(golem_seat_id)`，从其个人牌库摸 1 张牌补入其手牌，圆片数量扣减 1；
    - 不占用每回合三大法定行动额度！

---

### 4.3 本地多人同机轮替控制器 (`PassAndPlayController.gd`) 交互实现

- **核心职责**：
  - 维护多人轮流操作的隐私性；
  - 当 `notify_turn_started(seat_id)` 被引擎触发时：
    1. 若 `seat_id != last_seat_id`，立即暂停所有现场交互；
    2. 激活并显示 `TurnHandoverOverlay`；
    3. 将棋盘手牌操作槽的内容全部隐藏或翻转为卡背；
    4. 监听交接屏的 `turn_ready_acknowledged` 信号；
    5. 接收到就位确认后，将新玩家的私密手牌翻转展示，正式放开输入状态机。

---

### 4.4 对局棋盘 (`BoardView.gd`) 席位排布自适应拓扑

根据 `launch_ctx.main_mode` 与 `launch_ctx.player_count`，`BoardView` 在初始化时动态装配玩家操作区：

```
+-----------------------------------------------------------------------------+
| [复苏神殿区]  永恒者 1 ~ 9  |  公共心心: 💜💜💜  |  已夺星星: ★★★☆         |
+-----------------------------------------------------------------------------+
| [第4回封印]  上层【山脉】  [ 格1 ] [ 格2 ] [ 格3 ] [ 格4: 营地卡 ]           |
| [第4回封印]  中层【洞穴】  [ 格1 ] [ 格2 ] [ 格3 ] [ 格4: 满心心 ]           |
| [第4回封印]  下层【营地】  [ 格1 ] [ 格2 ] [ 格3 ] [ 格4: 奖1星 ]            |
+-----------------------------------------------------------------------------+
| [左侧宝石工坊]              [底部生命之河 5槽]             [河流奖励: 3张R牌] |
+-----------------------------------------------------------------------------+
| 席位展示区 (根据模式自适应装配):                                            |
| 【单人魔像模式】:                                                           |
|  [次要魔像 β (手牌2张) (圆片:2)]  [主要魔像 α (手牌3张) (圆片:2)]  [次要魔像 γ] |
|                                                                             |
| 【本地多人模式】:                                                           |
|  [当前探险者 1 主手牌槽 (3张)]  <-- 当前活跃操作                             |
|  (右上角常驻其他玩家席位缩略标识与意图插标槽位)                             |
+-----------------------------------------------------------------------------+
```

---

## 5. 数据模型无缝桥接与持久化落地 (`SaveSystem`)

### 5.1 `StageRunConfig` 兼容迁移至 `GameLaunchContext`

为了保证现有代码库（`GameState.gd`、`GameEngine.gd`、`BoardView.gd`）平稳过渡，采取**门面封装桥接策略**：

1. 保留 `StageRunConfig.gd` 作为轻量契约，但在其内部完整持有或派生 `GameLaunchContext`；
2. 在 `BoardView.setup_board(config)` 中，优先提取 `config.launch_context`；若未配置，则通过 `GameLaunchContextFactory.create_context()` 自动补全默认参数；
3. 全面升级现有 8 大测试套件，注入标准 `GameLaunchContext` 进行回归断言。

---

### 5.2 战役持久化读写与原子化防损坏机制 (`SaveSystem.gd`)

开发 Agent 需新建或重构 `scripts/core/SaveSystem.gd`，遵循**原子写入法（Atomic File Write）**，杜绝突然断电或崩溃导致存档文件截断损坏：

```gdscript
# scripts/core/SaveSystem.gd
class_name SaveSystem
extends RefCounted

const SAVE_PATH: String = "user://campaign_save.json"
const SAVE_TEMP_PATH: String = "user://campaign_save.json.tmp"

## 加载存档（带强容错回退）
static func load_save_data() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return _create_default_save()
	var file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return _create_default_save()
	var json = JSON.new()
	if json.parse(file.get_as_text()) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return _create_default_save()
	return json.data

## 原子化安全保存
static func save_game_data(data: Dictionary) -> bool:
	var json_str = JSON.stringify(data, "\t")
	var temp_file = FileAccess.open(SAVE_TEMP_PATH, FileAccess.WRITE)
	if not temp_file:
		return false
	temp_file.store_string(json_str)
	temp_file.close()
	
	# 原子重命名覆盖
	var dir = DirAccess.open("user://")
	if dir:
		dir.rename(SAVE_TEMP_PATH.get_file(), SAVE_PATH.get_file())
		return true
	return false

static func _create_default_save() -> Dictionary:
	return {
		"version": "1.0.0",
		"unlocked_stages": ["STAGE_A"],
		"stage_records": {
			"STAGE_A": {"cleared": false, "stars": 0, "best_turns": 999}
		},
		"story_campaign": {
			"current_stage": "STAGE_A",
			"score": 0,
			"stored_cards": {}
		},
		"audio_settings": {"master": 0.8, "bgm": 0.7, "sfx": 1.0}
	}
```

---

### 5.3 关卡结算与跨场景数据回调闭环

当对局结束（触发胜利或失败）时：
1. `GameEngine` 发射 `game_over(is_victory, summary_dict)`；
2. `BoardView` 弹出结算大弹窗（`GameOverDialog`）；
3. 玩家点击“返回选关”或“继续下一关”：
   - `SceneRouter` 接收到结算事件，调用 `SaveSystem.save_game_data()` 更新通关记录、星级与解锁下一关（如 Stage A 通关解锁 Stage B）；
   - 触发平滑转场回到 `StageSelectScreen`，新解锁的关卡卡片播放“铁链破碎”金色解锁动画！

---

## 6. 开发 Agent 分阶段实施蓝图与自动化测试矩阵

为确保开发工作有序、稳健推进，严格拆分为 4 个演进里程碑（Milestones）：

### 6.1 里程碑任务分解 (Milestones M1 ~ M4)

```mermaid
gantt
    title 开发 Agent 实施里程碑计划
    dateFormat  X
    axisFormat %d天

    section M1 核心数据与契约
    实现 GameLaunchContext 与工厂     :active, m1_1, 0, 1
    实现 SaveSystem 原子读写与单元测试 :m1_2, 0, 1

    section M2 场景路由器与主菜单
    升级 SceneRouter 视图堆栈与遮罩    :m2_1, 1, 2
    完善 TitleScreen 与子模式弹窗      :m2_2, 1, 2

    section M3 选关大地图与难度弹窗
    实现 StageSelectScreen 6关卡展台   :m3_1, 2, 3
    实现 StageDetails 与 Difficulty 弹窗 :m3_2, 2, 3

    section M4 控制器接驳与全链路验证
    接驳 SoloGolemController 自由摸牌   :m4_1, 3, 4
    接驳 PassAndPlayController 交接屏  :m4_2, 3, 4
    运行全量自动化回归测试 (379+断言) :m4_3, 3, 4
```

| 里程碑 | 核心交付物 | 涉及文件清单 | 交付验收标准 |
| :--- | :--- | :--- | :--- |
| **M1: 数据与持久化基石** | 数据契约与存储引擎 | `scripts/core/models/GameLaunchContext.gd`<br>`scripts/core/models/GameLaunchContextFactory.gd`<br>`scripts/core/SaveSystem.gd` | 单元测试验证：单人强制3人席位校验、2人7张初始牌校验、原子存档无损坏。 |
| **M2: 路由与入口界面** | 顶层调度与主菜单 | `scripts/core/SceneRouter.gd`<br>`scenes/title/TitleScreen.gd`<br>`scenes/ui/SoloSubModeDialog.tscn`<br>`scenes/ui/PlayerCountModal.tscn` | 能够从 Title 自由呼出单人与多人弹窗，点击无报错，Esc 顺畅回退。 |
| **M3: 战役大地图与难度** | 选关与参数注入 | `scenes/stages/StageSelectScreen.gd`<br>`scenes/stages/StageCard.tscn`<br>`scenes/ui/StageDetailsPanel.tscn`<br>`scenes/ui/DifficultyDialog.tscn` | A~F 6个关卡完整展示，未解锁关卡无法出征，难度选择正确绑定到上下文。 |
| **M4: 控制器与全链路** | 控制器与对局接驳 | `scenes/board/BoardView.gd`<br>`scenes/ui/TurnHandoverOverlay.tscn`<br>`scripts/interaction/SoloGolemController.gd`<br>`scripts/interaction/PassAndPlayController.gd` | 单人模式3魔像手牌全开且圆片可随时摸牌；多人模式换人黑幕阻隔无缝。全量测试 PASS。 |

---

### 6.2 自动化测试用例清单与验收基准

开发 Agent 完成编码后，必须在 `tests/` 目录下新增并运行以下自动化测试套件：

1. **`tests/test_game_launch_context.gd`**：
   - 验证工厂在 `SOLO` 下不管传入什么参数，输出均为 `player_count == 3`、主要魔像手牌 3、次要魔像手牌 2；
   - 验证 `MULTIPLAYER(2)` 下输出 `starting_deck_size == 7`、8 颗宝石；
   - 验证 `PRACTICE` 模式下 `target_stars == 0`、`hearts_initial == 0`、工坊宝石为 0。
2. **`tests/test_scene_router_flow.gd`**：
   - 模拟调用 `navigate_to_stage_select()` 与 `launch_game()`，验证上下文未被破坏；
   - 模拟通关结算调用 `handle_stage_victory("STAGE_A", 4, 15)`，断言 `STAGE_B` 成功加入 `unlocked_stages` 并落盘。
3. **`tests/test_save_system_atomic.gd`**：
   - 模拟并发写入与损坏 JSON 读取，验证回退到默认出厂配置，绝不发生 crash。
4. **全量回归保障**：
   - 执行 `godot --headless --script tests/run_all_tests.gd`，原有 379 项断言外加新增测试用例必须保持 **100% PASS (0 Failure)**。

---

> **设计结语**：  
> 本工程设计规约完成了从高层战役大纲到前端 UI 节点、脚本信号、控制器协议与自动化测试用例的全面落地。请开发 Agent 严格依循本规约执行代码重构与功能实现，严禁任何超越母本规则的臆造行为！