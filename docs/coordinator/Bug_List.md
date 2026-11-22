# 《永恒牌》（Eternal Decks）缺陷追踪与修复清单 (Bug List)

> **创建时间**：2026-11-21  
> **更新时间**：2026-11-22  
> **当前状态**：待修复 (OPEN: BUG-004 - 多人模式人数选择与单人魔像解耦重大架构缺陷；BUG-002/003 与 CF-01~04 已闭环)  
> **维护责任人**：主控 Agent (记录与盲区剖析) / Bugfix Agent (实施修复与 E2E 闭环) / QA Auditor (独立审计验收)

---

## 缺陷条目列表

### BUG-004: 模式分流严重失真，多人模式缺失人数选择(2~4人)与差异化开局配置，单人魔像与多人机制未本质解耦

| 属性 | 内容 |
| :--- | :--- |
| **Bug ID** | `BUG-004` |
| **严重级别** | **P0 - 系统性架构重大缺陷 (Systemic Blocker)** |
| **解决状态** | **OPEN (待方案重构与工程落地)** |
| **影响模块** | `scenes/title/TitleScreen.gd`<br/>`scenes/stages/StageSelectScreen.gd`<br/>`scripts/core/engine/GameEngine.gd`<br/>`scripts/core/models/GameState.gd`<br/>`scenes/board/BoardView.gd` |
| **关联说明书母本** | 《基础规则 22.jpg》（2人/3人/4人设置）、《单人模式 01~04.jpg》（魔像基础规则与沟通圆片突变） |
| **缺陷描述** | 1. **主流程缺失人数选择步骤**：玩家在主菜单点击【本地多人】后，直接跳过人数选择进入选关，固定按 3 席位初始化，完全缺失 2 人、3 人、4 人的玩家人数选择。<br/>2. **多人模式开局配置严重偏离官方母本**：<br/>  - **2 人游戏**：官方规定起始牌库从 5 张大幅扩充至 7 张（主色 5 张 + 第二副颜色随机 2 张置于牌底，其余 3 张移出），当前代码未实现；<br/>  - **3 人游戏**：官方规定宝石工坊采用 3 人宝石板块，宝石储备总数削减，当前未区分；<br/>  - **4 人游戏**：官方标准 4 颜色席位全开，手牌私密轮换，当前被限制为 3 席位。<br/>3. **单人与多人模式体验同质化**：未能体现单人魔像的核心特征（主要魔像 3 手牌，次要魔像仅 2 手牌；3 台魔像手牌常驻全部公开朝上推演；沟通圆片转化为随时免费抓牌技能；幽灵能力卡效果重定义）。 |

#### 1. 官方规则定本与差异化矩阵 (Ground Truth Specification)

| 对局模式 | 席位配置 | 手牌上限 | 起始牌库配置 | 手牌公开性 | 沟通圆片机制 | 宝石与资源配置 |
| :--- | :---: | :---: | :--- | :---: | :--- | :--- |
| **单人模式**<br>(Rise of the Golems) | 3 台魔像<br>($\alpha$ 主, $\beta/\gamma$ 次) | **主要魔像 3 张**<br>**次要魔像各 2 张** | 各 5 张单色起始牌<br>(魔像 $\alpha$ 起手 3 牌, $\beta/\gamma$ 起手各 2 牌) | **全公开**<br>(常驻全部正面朝上推演) | **完全不用于沟通**。<br>转化为每台魔像限用 2 次的随时**免费抓牌技能** | 采用 3 人宝石板块<br>心心上限 3 颗 |
| **本地多人 2 人局**<br>(2 Players) | 2 位玩家席位 | 各 3 张手牌 | **起始牌库扩充为 7 张**！<br>主色 5 张 + 第二颜色随机抽 2 张垫底(其余 3 张移出) | **全私密**<br>(Pass-and-Play 遮罩) | 用于限制交流<br>(标记场地上想出的位置) | 4 人宝石板块<br>心心上限 3 颗 |
| **本地多人 3 人局**<br>(3 Players) | 3 位玩家席位 | 各 3 张手牌 | 各 5 张单色起始牌<br>(起手各 3 张，牌库各余 2 张) | **全私密**<br>(Pass-and-Play 遮罩) | 用于限制交流<br>(标记场地上想出的位置) | **3 人宝石板块**<br>(宝石总数减少，防牌库耗尽) |
| **本地多人 4 人局**<br>(4 Players) | 4 位玩家席位 | 各 3 张手牌 | 4 种颜色全开各 5 张牌<br>(起手各 3 张，牌库各余 2 张) | **全私密**<br>(Pass-and-Play 遮罩) | 用于限制交流<br>(标记场地上想出的位置) | **4 人完整宝石板块**<br>(8 颗宝石，全配方) |

#### 2. 系统整改方案规划 (基于官方母本 Official_Rulebook_Master_Transcription.md 定本)

根据《官方正版说明书终极数字转录基石文档》（`docs/official_rules/Official_Rulebook_Master_Transcription.md`），整改方案分为以下三个具体实施阶段：

1. **引入全新关卡上下文配置模型 (`scripts/core/models/StageRunConfig.gd`)**：
   - 新建 `StageRunConfig` 类，统筹管理当前对局人数与特化参数：
     ```gdscript
     class_name StageRunConfig
     extends RefCounted
     
     enum GameMode { SOLO_GOLEMS, MULTIPLAYER_PASS_PLAY }
     
     var game_mode: GameMode = GameMode.SOLO_GOLEMS
     var player_count: int = 3         # 1人模式下为 3 (3魔像)；多人模式为 2, 3, 4
     var starting_deck_size: int = 5    # 2人模式为 7，其余为 5
     var main_seat_hand_limit: int = 3  # 主魔像/多人模式玩家为 3
     var sub_seat_hand_limit: int = 2   # 单人模式次要魔像为 2，多人模式为 3
     var total_jewels_in_bank: int = 8  # 3人模式与单人模式为 6，其余为 8
     var target_stars: int = 4
     var total_available_stars: int = 6
     ```
2. **前端场景流转与人数选择弹窗 (`TitleScreen` & `PlayerCountModal`)**：
   - 修改 `TitleScreen.tscn` / `TitleScreen.gd`：点击【👥 本地多人】后，切出【选择探险人数 (2人 / 3人 / 4人)】对话框；
   - 选定人数后，将 `player_count` 注入全局调度器 `SceneRouter`，随后进入 `StageSelectScreen`；
   - 点击【立即出征】时，将生成的 `StageRunConfig` 传递给游戏引擎。
3. **核心引擎动态发牌与牌库构建算法 (`GameEngine.gd`)**：
   - **2 人模式 7 张牌库算法**：
     - Seat 0 选红色（红 1~5），Seat 1 选蓝色（蓝 1~5）；
     - 未被选中的绿色与黄色牌库：分别随机移除 3 张，将其余 2 张正面朝下垫入 Seat 0 和 Seat 1 的牌库底，使两人牌库均达到 $5 + 2 = 7$ 张；混洗后起手各抽 3 张。
   - **3 人与单人模式 6 宝石算法**：
     - 宝石储备池初始设为 6 颗（替换默认的 8 颗通用宝石）。
   - **单人魔像手牌配比算法**：
     - 魔像 $\alpha$ 手牌上限 3 张（初始发 3 张），魔像 $\beta/\gamma$ 手牌上限各 2 张（初始各发 2 张）；
     - 每台魔像配备 2 枚沟通圆片，面板提供随时免费抓牌行动（`request_free_disc_draw()`）。
4. **桌面表现层适配 (`BoardView.gd` & `PlayerSeatPanel.gd`)**：
   - 单人模式：底部平铺展示 3 台魔像的公开手牌区；
   - 多人模式：根据 2~4 人动态生成座位，当前操作席位正面显示，其余席位暗置牌背并配合 `TurnHandoverOverlay` 遮罩换人。

---

### BUG-002: 主菜单选择单人/多人模式进入战役大地图时运行时崩溃 (Crash)

| 属性 | 内容 |
| :--- | :--- |
| **Bug ID** | `BUG-002` |
| **严重级别** | **P0 - 阻断性缺陷 (Blocker)** |
| **解决状态** | **CLOSED (单点验收通过，详见审查报告)** |
| **影响模块** | `scenes/stages/StageSelectScreen.gd`<br/>`scenes/main/Main.gd` |
| **关联模块** | 场景流转系统 (Scene Flow)、战役大地图选关 |
| **缺陷描述** | 在游戏主菜单界面（TitleScreen）点击【单人探索 (魔像崛起)】或【本地多人 (同机传屏)】按钮，游戏主进程即刻发生运行时脚本异常崩溃。 |
| **控制台错误日志** | `SCRIPT ERROR: Invalid access to property or key 'theme_override_constants' on a base object of type 'VBoxContainer'.`<br/>`   at: StageSelectScreen._build_stage_cards (res://scenes/stages/StageSelectScreen.gd:45)`<br/>以及 `id_lbl.theme_override_font_sizes.font_size` 同类非法访问。 |

#### 1. 根本原因分析 (Root Cause Analysis)
1. **Godot 4 API 属性语法误用**：
   - 在 `StageSelectScreen.gd` 的 `_build_stage_cards()` 方法中，动态生成关卡卡片时，代码编写为：
     ```gdscript
     vbox.theme_override_constants.separation = 12
     id_lbl.theme_override_font_sizes.font_size = 22
     ```
   - 在 Godot 4.x 的 GDScript 体系中，`Control` 节点的 Theme 覆盖属性并不支持通过点语法直接读写内部字典，必须调用标准引擎方法：
     - 正确设置间隔：`vbox.add_theme_constant_override("separation", 12)`
     - 正确设置字号：`id_lbl.add_theme_font_size_override("font_size", 22)`
2. **测试盲区剖析（为什么先前的单测未能捕获此缺陷？）**：
   - 现有的 `test_scene_flow_and_modes.gd` 针对 UI 仅执行了简单的 `load().instantiate()` 并断言了子节点是否存在，**并未将该场景挂载入全局场景树（`add_child`），也未驱动帧循环（`process_frame`）**。
   - 在 Godot 机制中，仅 `instantiate()` 的节点**不会触发 `_ready()` 虚函数**，导致 `_build_stage_cards()` 这一段包含语法错误的动态渲染代码在单测中被完全绕过，造成了“测试全绿但真机运行一碰即崩”的虚假安全感！

#### 2. 复现路径 (Reproduction Steps)
1. 启动游戏主场景 `res://scenes/main/Main.tscn` 进入标题主菜单。
2. 鼠标左键点击【🔮 单人探索 (魔像崛起)】或【👥 本地多人 (同机传屏)】。
3. **实际结果**：控制台瞬间抛出 `SCRIPT ERROR` 异常，战役大地图无法正常渲染或卡死崩溃。
4. **期望结果**：平滑切换至战役选关大地图（StageSelectScreen），4 张关卡卡片正常渲染，Stage A 呈绿金高亮开放，Stage B~D 显示暗金锁链封印。

#### 3. 修复方案与实施记录 (Resolution Log)
1. **修复 `scenes/stages/StageSelectScreen.gd`**：
   - 全面替换为符合 Godot 4.x 规约的标准引擎方法：
     - `vbox.add_theme_constant_override("separation", 12)`
     - `id_lbl.add_theme_font_size_override("font_size", 22)`
2. **消除测试盲区与自动化测试回归**：
   - 在 `tests/unit/test_scene_flow_and_modes.gd` 编写 `test_main_e2e_real_scene_tree_flow()`。
   - 真正把 `Main.tscn` 挂载入测试树并 `await process_frame`，模拟点击 `SoloButton.pressed`，断言 `StageSelectScreen` 成功实例化并渲染出 4 张关卡卡片，无任何崩溃。

#### 4. 独立 QA 审计与缺陷验收记录 (QA Verification Log)
- **验收时间**：2026-11-22
- **验收责任人**：QA Auditor (Lead QA & Design Auditor)
- **验证结论**：**【PASS · 单点验收通过】**
- **验证实测**：
  - 代码审查确认非法点语法已被全部移除，卡片抽离为 `StageCard.tscn` 独立组件，使用标准 Theme 覆写方法；
  - 运行 `test_scene_flow_and_modes.gd` 进树测试，4 张卡片正常渲染，进出流转 100% 顺畅；
  - 审查报告见 `docs/reviewer/Bugfix_Verification_Report_20261122.md`。

---

### BUG-003: 主菜单【规则说明与诸神图鉴】点击无任何响应 (Feature Incomplete)

| 属性 | 内容 |
| :--- | :--- |
| **Bug ID** | `BUG-003` |
| **严重级别** | **P1 - 主要功能缺失 (Major)** |
| **解决状态** | **CLOSED (单点验收通过，详见审查报告)** |
| **影响模块** | `scenes/title/TitleScreen.gd`<br/>`scenes/main/Main.gd` |
| **关联模块** | 规则手册与图鉴系统 (Rule Handbook & Codex) |
| **缺陷描述** | 在游戏主菜单界面点击【📖 诸神图鉴与规则手册】按钮，界面无任何视听反馈、弹窗或响应。 |

#### 1. 根本原因分析 (Root Cause Analysis)
1. **主控路由未监听信号**：
   - `TitleScreen.gd` 中定义并派发了 `handbook_opened` 信号，但 `Main.gd` 的 `show_title_screen()` 中遗漏了对该信号的连接监听。
2. **规则图鉴弹窗组件尚未实现**：
   - 缺少具体的视图组件。

#### 2. 复现路径 (Reproduction Steps)
1. 启动游戏主场景 `res://scenes/main/Main.tscn` 进入标题主菜单。
2. 点击【📖 诸神图鉴与规则手册】按钮。
3. **实际结果**：毫无任何反应或弹窗。
4. **期望结果**：弹出全屏/半模态的《永恒牌》规则速查与 12 诸神图鉴弹窗。

#### 3. 修复方案与实施记录 (Resolution Log)
1. **实现图鉴弹窗组件**：
   - 新增 `scenes/ui/RuleHandbookDialog.gd` 与 `scenes/ui/RuleHandbookDialog.tscn`。
   - 采用精致的双标签页设计：
     - 【Stage A 核心规则】：涵盖初始资源、场域最左紧邻与数值颜色互斥、三大地形升降单调性、宝石双配方与河流滿溢、心心传牌与 4 星胜负裁定。
     - 【诸神图鉴与诅咒速查】：涵盖 Phoenix (灰烬禁制)、Skeleton (骨冢重压)、Medusa (石化凝视) 永恒者属性、唤醒奖励与供奉解咒说明，以及全净化第 4 颗星自然大捷里程碑。
   - 提供右上角关闭按钮、底部阅毕返回按钮，并支持快捷键 ESC 退出。
2. **主程序流转接入**：
   - 在 `scenes/main/Main.gd` 的 `show_title_screen()` 中连接 `title_screen.handbook_opened.connect(_on_handbook_opened)`。
   - 点击时动态实例化/唤起 `rule_handbook_dialog.open_dialog()`。
3. **E2E 自动化测试覆盖**：
   - 在 `test_scene_flow_and_modes.gd` 中模拟点击 `HandbookButton`，断言图鉴弹窗即刻打开并可见；模拟点击关闭按钮，断言弹窗正常隐藏。全流程无异常。

#### 4. 独立 QA 审计与缺陷验收记录 (QA Verification Log)
- **验收时间**：2026-11-22
- **验收责任人**：QA Auditor (Lead QA & Design Auditor)
- **验证结论**：**【PASS · 单点验收通过】**
- **验证实测**：
  - 审查确认 `RuleHandbookDialog.tscn` / `.gd` 组件结构完整、包含关闭与 ESC 处理；
  - `TitleScreen.gd` 与 `Main.gd` 信号连接与弹窗实例化流转顺畅；
  - 自动化场景树测试 `test_main_e2e_real_scene_tree_flow()` 验证通过；
  - 审查报告见 `docs/reviewer/Bugfix_Verification_Report_20261122.md`。

---

## 历史已修复条目归档

| 属性 | 内容 |
| :--- | :--- |
| **Bug ID** | `BUG-001` |
| **严重级别** | **P0 - 阻断性缺陷 (Blocker)** |
| **解决状态** | **CLOSED (已独立验收关闭)** |
| **影响模块** | `scripts/core/engine/resolvers/JewelResolver.gd`<br/>`scripts/core/engine/ActionResolver.gd`<br/>`scripts/core/engine/GameEngine.gd`<br/>`scripts/interaction/InputStateMachine.gd` |
| **规则条目关联** | `R-024`（Stage A 收集 4 颗星胜利）、`Stage_A_Rules_Spec.md` 第五章 |
| **缺陷描述** | 玩家在场域填满唤醒 3 位永恒者后获得 3 颗星，随后消耗宝石将 3 位永恒者的诅咒全部净化（状态均变为 `PURIFIED`），但系统未派发第 4 颗星星，导致星星数停留在 3/4，游戏无法正常触发胜利结算。 |

---

### 一、 根本原因分析 (Root Cause Analysis)

1. **唤醒星星封顶仅为 3 颗**：
   - 在 `ActionResolver.gd` 的 `_handle_row_completed()` 中，每位永恒者唤醒时固定提供 1 颗星（`et.reward_stars = 1`）。3 行全部填满并唤醒后，星星总数停留在 3 颗。
2. **净化结算缺少全净化里程碑判定**：
   - 在 `JewelResolver.gd` 与 `InputStateMachine.gd` 的 `request_appease_curse()` 中，净化逻辑仅执行了 `et.purify()` 和 `resources.spend_jewel(1)`，**完全缺失了“检测所有永恒者是否均已净化，若是则触发全净化自然大捷，奖励第 4 颗星”的里程碑结算逻辑**。
3. **连锁胜负裁定未激活**：
   - 净化诅咒完成后，未调用 `ObjectiveTracker.check_victory(state)`，即使后续补充星星也不会即刻弹出胜利结算。

---

### 二、 复现路径 (Reproduction Steps)

1. 启动游戏进入 Stage A。
2. 依次填满 Row 0（山脉）、Row 1（洞窟）、Row 2（营地），唤醒 Phoenix、Skeleton、Medusa，此时星星数为 3。
3. 执行宝石制作，获得 3 颗宝石。
4. 依次点击 3 位永恒者卡牌上的供奉按钮，将 3 个永恒者的诅咒全部净化（状态指示灯均变为绿色 `PURIFIED`）。
5. **实际结果**：星星数量依然显示为 `3/4`，未能获得第 4 颗星星，未触发胜利弹窗。
6. **期望结果**：第 3 位永恒者诅咒被净化的瞬间，系统检测到全场永恒者已全部安抚净化，自动派发第 4 颗星，并立即判定团队大捷胜利，弹出 `GameOverDialog` 胜利结算。

---

### 三、 推荐修复方案 (For Bugfix Agent)

#### 方案推荐（核心逻辑层与状态机层双重保障）：

1. **在核心事件层增加里程碑检查（推荐在 `ActionResolver.gd` 中处理 `CURSE_APPEASED`）**：
   ```gdscript
   EventQueue.EventType.CURSE_APPEASED:
       var curse_id: StringName = event.params.get("curse_id", &"")
       if events_hub:
           events_hub.eternal_curse_appeased.emit(curse_id)
       # 新增：检查是否所有永恒者均已唤醒且均已净化
       _check_all_eternals_purified_milestone(state, events_hub)
   ```
   **逻辑实现**：
   ```gdscript
   static func _check_all_eternals_purified_milestone(state: GameState, events_hub: GameEvents) -> void:
       if state.eternals.size() < 3:
           return
       var all_purified: bool = true
       for et_id in state.eternals:
           var et: EternalState = state.eternals[et_id]
           if et.status != EternalState.Status.PURIFIED:
               all_purified = false
               break
       # 若全部净化且尚未拿到第4颗星
       if all_purified and state.resources.star_count == 3:
           state.resources.gain_star(1)
           ObjectiveTracker.check_victory(state)
           if events_hub:
               events_hub.resources_changed.emit(
                   state.resources.available_hearts,
                   state.resources.spent_hearts,
                   state.resources.jewel_count,
                   state.resources.star_count
               )
   ```

2. **在 `InputStateMachine.gd` 的 `request_appease_curse()` 中增加统一联动**：
   - 供奉成功后，确保触发上述全净化检查；若达成 4 星，通知 `BoardView` 弹出胜利结算框。

3. **测试验证要求**：
   - 在 `tests/unit/test_eternal_and_curses.gd` 中追加单测用例：`test_all_curses_purified_grants_fourth_star()`，断言 3 个永恒者全部净化后 `star_count == 4` 且 `state.is_victory == true`。

---

### 四、 实际修复记录与验证报告 (Resolution Log)

- **修复日期**：2026-11-21
- **修复工程师**：Bugfix Agent
- **修复方案落地**：
  1. **核心事件层与里程碑判定 (`ActionResolver.gd`)**：
     - 新增公共方法 `check_all_eternals_purified_milestone(state, events_hub)`，检测 3 位永恒者是否均处于 `PURIFIED` 状态。
     - 达成条件且 `star_count == 3` 时，自动奖励第 4 颗星（`gain_star(1)`），触发 `ObjectiveTracker.check_victory(state)`，并通过 `events_hub` 派发 `resources_changed`。
     - 在 `_process_cascade_events` 的 `EventQueue.EventType.CURSE_APPEASED` 消费分支接入该里程碑判定，保障通过 `CraftJewelCommand` 顺带供奉时可自动触发胜利。
  2. **引擎领域统一供奉门面 (`GameEngine.gd`)**：
     - 新增领域方法 `appease_curse(curse_or_et_id: StringName) -> bool`。
     - 负责校验宝石与永恒者激活状态、消耗宝石、净化永恒者、触发 `eternal_curse_appeased` 与 `resources_changed`，并调用 `check_all_eternals_purified_milestone` 与 `events.game_victory` 派发。
  3. **交互层严格解耦遵循 (`InputStateMachine.gd`)**：
     - 重构 `request_appease_curse()`，移除直接越权操作 `GameState`（不再直接操作 `et.purify()` 和 `spend_jewel()`），统一委托给 `engine.appease_curse()`。
  4. **回归测试套件补齐**：
     - 在 `tests/unit/test_eternal_and_curses.gd` 中新增用例：
       - `test_bug_001_all_curses_purified_grants_fourth_star_and_victory()`：验证通过 `engine.appease_curse` 逐步安抚 3 位永恒者，最后 1 位净化时精确派发第 4 颗星并判定胜利。
       - `test_bug_001_craft_command_appease_triggers_victory()`：验证通过 `CraftJewelCommand` 供奉最后一个激活诅咒时自动触发第 4 颗星与胜利。
     - 在 `tests/unit/test_ui_flow.gd` 中新增用例：
       - `test_ui_appease_curse_flow()`：验证通过 UI 状态机供奉全永恒者闭环，界面与胜负状态同步流转。
- **自动化测试回归结果**：
  - 执行引擎：Godot 4.4.1 Stable Console (无头模式)
  - 覆盖套件：7 个套件全部通过
  - 断言统计：**断言总数 332，通过 332，失败 0，通过率 100%**。
  - 状态：**零回归、无悬挂引用、状态不变量保持完整**。

---

### 五、 独立 QA 审计与缺陷验收记录 (QA Verification Log)

- **验收时间**：2026-11-21
- **验收责任人**：QA Auditor（独立质量审计与缺陷验收专家）
- **测试环境**：Godot v4.4.1.stable.official.49a5bc7b6 (Windows 64-bit Console Headless)

#### 1. 针对性功能验证实测
- **验证场景 A：通过 `engine.appease_curse` 逐步供奉 3 位永恒者**
  - 用例：`test_bug_001_all_curses_purified_grants_fourth_star_and_victory()`
  - 结果：依次供奉 Phoenix、Skeleton 时星星保持 3/4；最后供奉 Medusa 达成 3 位全净化瞬间，`ActionResolver.check_all_eternals_purified_milestone` 成功派发第 4 颗星，`is_victory` 切换为 `true`，`is_game_over` 切换为 `true`。**验证通过 [PASS]**。
- **验证场景 B：通过 `CraftJewelCommand` 顺带供奉最后一个诅咒**
  - 用例：`test_bug_001_craft_command_appease_triggers_victory()`
  - 结果：通过合成宝石级联触发 `CURSE_APPEASED` 事件，成功触发里程碑结算，顺利获得第 4 颗星并立即判胜。**验证通过 [PASS]**。
- **验证场景 C：UI 交互与状态机闭环**
  - 用例：`test_ui_appease_curse_flow()`
  - 结果：UI 状态机发起供奉后，状态正常重置为 `IDLE`，界面星星与胜负弹窗数据流完全同步。**验证通过 [PASS]**。

#### 2. 独立极限与边界破坏性测试 (Destructive Testing)
QA Auditor 独立编写并纳入持续集成的边界压力测试套件：`tests/unit/test_bug_001_destructive_qa.gd`，覆盖以下 6 大极端破坏性场景：
1. **部分净化绝不误发星**：仅净化 1 位或 2 位永恒者时，系统断言星星严格为 3，绝不误触第 4 颗星与胜利。**[PASS]**
2. **沉睡永恒者免疫供奉**：对 `SLEEPING` 状态永恒者调用 `appease_curse` 坚决拒绝（返回 `false`），且严防宝石资源非法扣除。**[PASS]**
3. **防重入与重复供奉防护**：对已处于 `PURIFIED` 状态的永恒者再次尝试供奉，坚决拦截并不消耗宝石。**[PASS]**
4. **零宝石供奉防御**：宝石数为 0 时尝试供奉，直接拦截并维持激活状态。**[PASS]**
5. **里程碑幂等性防御（防刷星）**：达成 4 星后多次手动强行重入调用 `check_all_eternals_purified_milestone`，均返回 `false`，星星总数严格保持 4 颗不发生溢出。**[PASS]**
6. **对局结束强锁状态机**：达成全净化胜利后，系统锁定 `is_game_over == true`，后续所有 `PlayCardCommand`、`CraftJewelCommand`、`GiveCardCommand` 与 `appease_curse` 均被 `ERR_GAME_OVER` 拦截。**[PASS]**

#### 3. 全量自动化回归测试结果
- **调度入口**：`res://tests/run_all_tests.gd`
- **套件覆盖**：共 8 个测试套件（含 1 个全局对局模拟套件、6 个核心规则/UI 套件及 1 个 QA 边界压力套件）
- **测试统计**：
  - **断言总数**：**366**
  - **通过断言**：**366**
  - **失败断言**：**0**
  - **全量通过率**：**100.00%**
- **次生缺陷**：**0 个次生 Bug**，状态不变量（State Invariants）、卡牌守恒律（41 张卡牌无丢失无重复）全部 100% 保持完整。

#### 4. 优化建议留痕 (Non-blocking)
- 控制台在退出时检测到部分 `CanvasItem` 与 `Font` RID 警告，系 UI 单元测试脚本中对临时 `BoardView` 实例未做显式 `free()` 释放所致，不影响核心逻辑运行，建议后续在 UI 测试夹具中加入清理析构。

#### 5. 验收审计结论
- **综合评定**：**【PASS · 批准关闭 (CLOSED)】**
- **审计决议**：`BUG-001` 修复方案架构清晰、门面解耦合理、针对性验证充分、边界压力测试全部通过、全量回归 0 次生 Bug。正式批准关闭该缺陷条目。

---

## 全量集成次生阻断缺陷整改记录 (CF-01 ~ CF-04)

> 依据 QA 验收审计报告 `docs/reviewer/Bugfix_Verification_Report_20261122.md` 第 6 章整改清单实施。

### 缺陷清单与闭环详情

| 编号 | 缺陷定位 | 根因与修复措施 | 解决状态 |
| :--- | :--- | :--- | :--- |
| **CF-01** | `scenes/board/BoardView.gd:305` | 字段名称失配（`rare_river_deck` 改为 `river_rare_deck`）。修复后河流牌池抽空/刷新逻辑恢复正常。 | **CLOSED** |
| **CF-02** | `scripts/core/models/EternalState.gd` | 缺少 `curse_name` 字段，导致 `EternalCardView` 访问崩溃。修复补齐 `var curse_name: String = ""` 与序列化兼容。 | **CLOSED** |
| **CF-03** | `scripts/core/models/GameResources.gd` | 缺少兼容方法 `gain_star(amount: int = 1)`，导致旧单测调用崩溃。已恢复并补齐该兼容方法。 | **CLOSED** |
| **CF-04** | `scripts/core/models/PlayerState.gd` 与测试用例 | 手牌字段命名分歧（`hand` vs `hand_cards`）。在 `PlayerState.gd` 中增加 `hand_cards` 属性代理，双向兼容。 | **CLOSED** |
| **DEF-01** | `scripts/core/models/GameState.gd` | 强类型 `Array[StringName]` 属性（`revival_shrine` / `used_recipes`）在非类型化测试数组赋值时崩溃。增加兼容 setter 自动防御转换。 | **CLOSED** |
| **UI-01** | `scenes/ui/TurnHandoverOverlay.gd` / `PauseDialog.gd` | `TurnHandoverOverlay` 点击交接席位 ID 传递与 `PauseDialog` 业务调用方法（`resume/restart/return_to_stage_select`）闭环。 | **CLOSED** |

### 全量自动化回归最终验证

- **执行指令**：`& "D:\Program Files (x86)\Godot\Godot_v4.4.1-stable_win64_console.exe" --headless --path . -s res://tests/run_all_tests.gd`
- **执行时间**：2026-11-22
- **覆盖套件**：12 个全景测试套件（含底层引擎、状态机、Stage A 规则、六星裁定、E2E 真实场景树流转、UI 交互与自绘系统）
- **最终测试统计**：
  - **套件总数**：**12 套件**
  - **断言总数**：**540**
  - **通过总数**：**540**
  - **失败总数**：**0**
  - **全量通过率**：**100.00% PASS**
- **结论**：所有已知及次生缺陷已全部闭环，全系统 100% 变绿，无破坏性回归。重新提请 QA 验收归档！
