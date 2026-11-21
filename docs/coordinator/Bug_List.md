# 《永恒牌》（Eternal Decks）缺陷追踪与修复清单 (Bug List)

> **创建时间**：2026-11-21  
> **更新时间**：2026-11-22  
> **当前状态**：待修复 (OPEN: BUG-002, BUG-003)  
> **维护责任人**：主控 Agent (记录与盲区剖析) / Bugfix Agent (实施修复) / QA Auditor (独立审计验收)

---

## 缺陷条目列表

### BUG-002: 主菜单选择单人/多人模式进入战役大地图时运行时崩溃 (Crash)

| 属性 | 内容 |
| :--- | :--- |
| **Bug ID** | `BUG-002` |
| **严重级别** | **P0 - 阻断性缺陷 (Blocker)** |
| **解决状态** | **OPEN (待修复 Agent 认领)** |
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

#### 3. 修复方案指导 (For Bugfix Agent)
1. **修改 `scenes/stages/StageSelectScreen.gd`**：
   - 将 `vbox.theme_override_constants.separation = 12` 替换为：
     ```gdscript
     vbox.add_theme_constant_override("separation", 12)
     ```
   - 将 `id_lbl.theme_override_font_sizes.font_size = 22` 替换为：
     ```gdscript
     id_lbl.add_theme_font_size_override("font_size", 22)
     ```
2. **补全新增端到端真实进树测试用例**：
   - 在测试用例中将 `Main.tscn` 挂载入测试树并 `await process_frame`，模拟点击 `SoloButton.pressed`，断言 `StageSelectScreen` 成功实例化挂载且子卡片数量为 4，杜绝未来类似假阳性测试。

---

### BUG-003: 主菜单【规则说明与诸神图鉴】点击无任何响应 (Feature Incomplete)

| 属性 | 内容 |
| :--- | :--- |
| **Bug ID** | `BUG-003` |
| **严重级别** | **P1 - 主要功能缺失 (Major)** |
| **解决状态** | **OPEN (待修复/开发 Agent 认领)** |
| **影响模块** | `scenes/title/TitleScreen.gd`<br/>`scenes/main/Main.gd` |
| **关联模块** | 规则手册与图鉴系统 (Rule Handbook & Codex) |
| **缺陷描述** | 在游戏主菜单界面点击【📖 诸神图鉴与规则手册】按钮，界面无任何视听反馈、弹窗或响应。 |

#### 1. 根本原因分析 (Root Cause Analysis)
1. **主控路由未监听信号**：
   - `TitleScreen.gd` 中定义并派发了 `handbook_opened` 信号：
     ```gdscript
     func _on_handbook_pressed() -> void:
         handbook_opened.emit()
     ```
   - 但在总控 `Main.gd` 的 `show_title_screen()` 中，只连接了 `mode_selected` 和 `exit_game_requested`，**遗漏了对 `title_screen.handbook_opened` 信号的连接监听**！
2. **规则图鉴弹窗组件尚未实现**：
   - 工程目前仅存在 `RuleHandbookDialog.tscn` 的设计规划，尚未编写具体的规则图鉴视图组件，导致点击后无对象可供弹出。

#### 2. 复现路径 (Reproduction Steps)
1. 启动游戏主场景 `res://scenes/main/Main.tscn` 进入标题主菜单。
2. 点击【📖 诸神图鉴与规则手册】按钮。
3. **实际结果**：毫无任何反应或弹窗。
4. **期望结果**：弹出全屏/半模态的《永恒牌》规则速查与 12 诸神图鉴弹窗（支持查看 Stage A 规则、三行升降序限制、8 大宝石配方与 12 永恒者诅咒）。

#### 3. 修复方案指导 (For Bugfix/Developer Agent)
1. 实现基础的 `scenes/ui/RuleHandbookDialog.tscn` 与 `RuleHandbookDialog.gd`（展示说明书 27 条核心规则、诸神诅咒字典与关闭按钮）。
2. 在 `Main.gd` 中实例化 `RuleHandbookDialog` 并连接 `title_screen.handbook_opened` 信号触发弹出显示。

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
