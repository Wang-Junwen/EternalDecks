# 《永恒牌》（Eternal Decks）缺陷追踪与修复清单 (Bug List)

> **创建时间**：2026-11-21  
> **更新时间**：2026-11-22  
> **当前状态**：全部闭环 (CLOSED: BUG-001~BUG-011, CF-01~04, DEF-01, UI-01)  
> **维护责任人**：缺陷分析专家 (Bug Analyst) / 实施修复工程师 (Bugfix Agent) / 独立审计专家 (QA Auditor)

---

## 缺陷跟踪总览表 (Bug Tracking Summary)

| 编号 | 严重级别 | 缺陷标题摘要 | 解决状态 | 影响模块 | 关联官方母本 |
| :--- | :---: | :--- | :--- :--- | :--- | :--- |
| **BUG-001** | P0 | 全净化未触发第4颗星与大捷结算 | **CLOSED** | `ActionResolver.gd`<br/>`JewelResolver.gd` | 《基础规则 08/24.jpg》胜负判定 |
| **BUG-002** | P0 | 主菜单进入战役大地图属性语法崩溃 | **CLOSED** | `StageSelectScreen.gd` | Godot 4.x Control 属性规范 |
| **BUG-003** | P1 | 主菜单【诸神图鉴与规则手册】点击无响应 | **CLOSED** | `TitleScreen.gd`<br/>`RuleHandbookDialog.gd` | 《官方说明书》全量图鉴展示 |
| **BUG-004** | P0 | 多人模式缺失人数选择与差异化开局配置 | **CLOSED** | `StageRunConfig.gd`<br/>`GameEngine.gd`<br/>`TitleScreen.gd` | 《基础规则 22.jpg》2~4人设置<br/>《单人模式 01~04.jpg》魔像手牌 |
| **BUG-005** | P0 | 回合刷新访问已释放永恒者节点致命崩溃 | **CLOSED** | `scenes/board/BoardView.gd` | 《基础规则 11.jpg》永恒者复苏与移动<br/>《说明书母本》第四章/第六章 |
| **BUG-006** | P1 | 卡牌拖拽落位判定被自我冲刷取消，导致拖拽出牌失效 | **CLOSED** | `NumberCardView.gd`<br/>`AbilityCardView.gd`<br/>`CardSlot.gd` | 《说明书母本》附录 C 拖拽交互规约<br/>第六章第 6.1 节 行动 1 |
| **BUG-007** | P2 | 核心场域三排未垂直对齐，第二排心心托盘破坏网格居中 | **CLOSED** | `scenes/board/BoardView.tscn` | 《说明书母本》第四章 C 分区<br/>核心场域 3 行卡槽物理网格 |
| **BUG-008** | P1 | 复苏挂起时提前扩容卡槽致永恒者右移错位，插槽文本失配 | **CLOSED** | `PlayResolver.gd`<br/>`FieldState.gd`<br/>`BoardView.gd`<br/>`CardSlot.gd` | 《说明书母本》第六章第 6.2 节<br/>永恒者复苏、清行与向右移机制 |
| **BUG-009** | P1 | 核心场域插槽纵向拉伸畸变(竖长失真)，且行扩容后永恒者错位 | **CLOSED** | `CardSlot.tscn`<br/>`BoardView.tscn`<br/>`ThemeStyles.gd` | 《说明书母本》第四章 C 分区<br/>附录 C 欧式标准卡牌尺寸比例 |
| **BUG-010** | P0 | 宝石工坊曲解母本臆造储备池，且剥夺玩家自由指定解咒权 | **CLOSED** | `JewelResolver.gd`<br/>`InputStateMachine.gd`<br/>`BoardView.gd`<br/>`GameResources.gd` | 《说明书母本》第六章第 6.3 节<br/>行动 2：生成宝石与解咒机制 |
| **BUG-011** | P1 | 卡牌拖拽抓取点偏离鼠标中心死锁左上角，高频判定位移卡槽致碰撞错位 | **CLOSED** | `NumberCardView.gd`<br/>`AbilityCardView.gd`<br/>`CardSlot.gd`<br/>`CardAnimator.gd` | 《说明书母本》附录 C 桌面物理仿真<br/>第二章第 2.3 节 核心卡槽矩阵 |

---

## 缺陷条目列表

### BUG-004: 模式分流严重失真，多人模式缺失人数选择(2~4人)与差异化开局配置，单人魔像与多人机制未本质解耦

| 属性 | 内容 |
| :--- | :--- |
| **Bug ID** | `BUG-004` |
| **严重级别** | **P0 - 系统性架构重大缺陷 (Systemic Blocker)** |
| **解决状态** | **CLOSED (已完成模式差异化架构重构并通过自动化全量测试)** |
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

#### 3. 实际修复与闭环记录 (Resolution Log)
- **修复工程师**：Bugfix Agent
- **修复方案落地**：
  1. 引入并完善 `StageRunConfig.gd`，支持单人魔像（主3张/次各2张、各2圆片、6宝石）与本地多人（2/3/4人差异化牌库与宝石）；
  2. 实现 `PlayerCountModal.tscn` / `.gd` 并在 `TitleScreen` 中闭环连接；
  3. 核心引擎 `GameEngine.gd` 接入 `StageRunConfig`，精准实现 2 人局 7 张牌库垫底算法与 3 人局 6 宝石防枯竭机制；
  4. 在 `tests/unit/test_scene_flow_and_modes.gd` 中新增用例 `test_bug_004_player_count_and_differentiated_setup()`，实现从弹窗选择到引擎发牌与席位全景验证。

---

### BUG-005: 桌面视图在回合轮转刷新永恒者时访问已释放实例导致运行时致命崩溃 (Freed Instance Crash)

- **发现时间**: 2026-11-22
- **严重级别**: P0 致命 (Blocker)
- **解决状态**: **CLOSED (已修复并补全回归测试)**
- **影响范围**: `scenes/board/BoardView.gd` (第 390~395 行、第 461~474 行、第 303~317 行)
- **官方母本违规依据**:
  - 《Official_Rulebook_Master_Transcription.md》第四章《桌面实物桌布 5 大分区物理坐标与插槽明细》A 分区（顶部神殿神座 Slot 1~9）与 C 分区（核心场域 3 行，右侧未复苏永恒者堆叠与靠右平移规则）
  - 第六章《回合流程与三大法定行动全量详解》第 6.1 节（打出卡牌）与第 6.2 节（永恒者复苏入驻神殿，清行与未复苏永恒者向右移机制）
- **当前异常现状**: 玩家在游戏对局中点击手牌或卡槽打出卡牌，当该行动结束推动回合轮转（`turn_started`）或触发永恒者复苏离开当前行后，桌面视图执行全量刷新（`refresh_all` -> `_refresh_eternals`）时，控制台抛出引擎级致命脚本错误并直接中断对局：
  ```
  E 0:01:31:906   BoardView._refresh_eternals: Trying to assign invalid previously freed instance.
    <GDScript 源文件>BoardView.gd:393 @ BoardView._refresh_eternals()
    <栈追踪>         BoardView.gd:393 @ _refresh_eternals()
                  BoardView.gd:379 @ refresh_all()
                  BoardView.gd:116 @ <anonymous lambda>()
                  TurnLifecycleManager.gd:30 @ start_turn()
                  TurnLifecycleManager.gd:76 @ execute_action()
                  GameEngine.gd:78 @ execute_command()
                  InputStateMachine.gd:117 @ on_slot_clicked()
                  BoardView.gd:879 @ _on_slot_clicked()
                  CardSlot.gd:152 @ _on_gui_input()
  ```
- **底层根因剖析 (RCA)**:
  - 核心文件：`scenes/board/BoardView.gd` (第 390~395 行、第 461~474 行)
  - 错误代码逻辑与设计偏差剖析：
    1. **强类型赋值缺少实例有效性防御 (Dead Object Type Cast Error)**：
       在 `BoardView.gd:393` 中，代码直接书写为：
       ```gdscript
       for et_id in st.eternals:
           var et: EternalState = st.eternals[et_id]
           if eternal_view_nodes.has(et_id):
               var ev: EternalCardView = eternal_view_nodes[et_id]
               ev.setup_from_state(et)
       ```
       在 Godot 4 的 GDScript 体系中，字典保存的节点引用（`Node`），当底层节点被 `queue_free()` 销毁后，字典的 `.has(et_id)` 仍然返回 `true`。但此时对象指针已蜕化为 `<Freed Object>`。将其赋值给静态强类型变量 `var ev: EternalCardView` 时，Godot 虚拟机强类型检查失败，触发引擎级致命错误：`Trying to assign invalid previously freed instance`。
    2. **视图引用字典与场景树节点生命周期失步产生悬挂野指针 (Dangling Pointer)**：
       `eternal_view_nodes`（字典结构）充当永恒者视图映射缓存。在 `_refresh_field()` 的动态永恒者刷新分支中（第 461~474 行），当永恒者离开该行（如复苏入驻神殿，导致 `existing_ids != stack_ids`）时，代码执行了 `child.queue_free()` 清理旧节点，但**从未调用 `eternal_view_nodes.erase(et_id)`**。当该永恒者不再留在当前行时，循环不会重新赋予新实例，导致 `eternal_view_nodes` 中残留指向已释放内存块的悬挂野指针。
    3. **刷新管线顺序与职责边界失真**：
       在 `refresh_all()` 中，`_refresh_eternals()`（第 379 行）优先于 `_refresh_field()`（第 380 行）调用。在回合启动（`turn_started`）触发全量刷新时，先行进入的 `_refresh_eternals()` 率先去遍历了全局所有永恒者并在字典中读取旧引用；而顶部复苏区 `RevivalAreaView` 已经独立管理已复苏永恒者的展示，全局字典混杂管理了场域右侧实体牌与复苏神座牌，缺乏防卫性设计。
- **给 Bugfixer 的外科手术式整改建议**:
  1. **必须遵守向后兼容，严禁擅自删除或重命名已有 public 属性/方法**；
  2. **在 `scenes/board/BoardView.gd` 的 `_refresh_eternals()` 中引入实例有效性防御与野指针自动擦除机制**：
     避免直接将字典取值强转为强类型，先提取为弱类型 Variant，调用 `is_instance_valid(node)` 与 `not node.is_queued_for_deletion()` 校验；若失效则立即 `eternal_view_nodes.erase(et_id)`：
     ```gdscript
     func _refresh_eternals() -> void:
         var st := engine.get_state()
         if revival_area and is_instance_valid(revival_area):
             revival_area.refresh_view()
         for et_id in st.eternals:
             var et: EternalState = st.eternals[et_id]
             if eternal_view_nodes.has(et_id):
                 var node = eternal_view_nodes[et_id]
                 if is_instance_valid(node) and not node.is_queued_for_deletion():
                     var ev: EternalCardView = node
                     ev.setup_from_state(et)
                 else:
                     eternal_view_nodes.erase(et_id)
     ```
  3. **在 `_refresh_field()` 节点清空与重构前同步注销字典映射**：
     在第 462 行执行 `for child in target_et_box.get_children(): child.queue_free()` 时，先行遍历 `current_views`，若包含永恒者节点，从 `eternal_view_nodes` 中显式清除对应的 `eternal_id`，防止残留悬挂键。
  4. **在 `_build_board_static_structure()` 重建时显式执行 `eternal_view_nodes.clear()`**。
- **验收标准与测试用例**:
  - [x] 验收条件 1：在对局中正常打出卡牌触发回合轮换（`TurnLifecycleManager.execute_action -> start_turn`），`refresh_all()` 平滑完成所有子模块刷新，无任何控制台脚本报错与崩溃现象。
  - [x] 验收条件 2：在某行达成复苏条件，永恒者入驻顶部神殿（`revival_shrine`）后，后续连续出牌 3 回合以上，`eternal_view_nodes` 字典中无残留悬挂野指针，视图刷新 100% 稳定。
  - [x] 验收条件 3（测试断言要求）：在 `tests/unit/test_ui_flow.gd` 中新增用例 `test_bug_005_eternal_freed_instance_refresh_safety()`，模拟创建 `BoardView` 实例，手动使某个 `EternalCardView` 节点 `queue_free()` 并推入死对象字典，调用 `refresh_all()`，断言未产生脚本中断，且 `eternal_view_nodes.has(et_id)` 自动清理为 `false`。

#### 修复实施记录 (Resolution Log)
- **修复文件**：`scenes/board/BoardView.gd` (第 386~398 行、第 461~474 行)
- **实施措施**：
  1. 在 `_refresh_eternals()` 中引入弱类型与有效性校验：`is_instance_valid(node) and not node.is_queued_for_deletion()`，若对象已失效则立即 `eternal_view_nodes.erase(et_id)`，杜绝 `Trying to assign invalid previously freed instance` 强类型赋值崩溃；
  2. 在 `_refresh_field()` 中，当行内永恒者节点因复苏或重构被 `queue_free()` 销毁时，同步显式遍历注销字典中的键映射，清除残留野指针；
  3. 编写 `tests/unit/test_ui_flow.gd` 的 `test_bug_005_eternal_freed_instance_refresh_safety()` 用例，覆盖节点被释放后刷新全流程，断言全部通过。

---

### BUG-006: 卡牌拖拽时落位判定被自我冲刷取消，导致拖拽出牌失效 (点击可以放置但拖拽被拒斥)

- **发现时间**: 2026-11-22
- **严重级别**: P1 严重 (Major)
- **解决状态**: **CLOSED (已修复并补全回归测试)**
- **影响范围**: `scenes/cards/NumberCardView.gd` (第 67 行、第 225 行)、`scenes/cards/AbilityCardView.gd` (第 72 行、第 127 行)、`scenes/components/CardSlot.gd` (第 45~54 行)、`scripts/interaction/InputStateMachine.gd` (第 66~68 行)
- **官方母本违规依据**: 《Official_Rulebook_Master_Transcription.md》附录 C《卡牌尺寸比例与 UI 表现层节点架构建议》交互与拖拽手势规范，以及第六章第 6.1 节（行动 1：打出一张卡牌）
- **当前异常现状**: 玩家在手牌区按住卡牌进行拖拽（Drag）到合法场域或生命之河卡槽上方时，插槽显示红框并触发拒斥震颤反馈（`animate_illegal_slot_reject`），卡牌无法吸附松手落位；但如果玩家使用传统的“先点击手牌，再点击目标卡槽”方式，卡牌却能 100% 成功合法放置。导致核心手势拖拽出牌功能彻底瘫痪。
- **底层根因剖析 (RCA)**:
  - 核心文件：`scenes/cards/NumberCardView.gd` (第 67 行) 与 `scenes/cards/AbilityCardView.gd` (第 72 行)
  - 错误代码逻辑与设计偏差剖析：
    1. **拖拽手势与点击事件双重发射引发状态机反选取消 (Self-Cancelling Race Condition)**：
       在 `NumberCardView.gd`（以及 `AbilityCardView.gd`）中：
       - 当鼠标在卡牌上按下（Mouse Press）时，`_on_gui_input()` 率先监听到 `event.button_index == MOUSE_BUTTON_LEFT and event.pressed`，发射了第 1 次 `card_clicked.emit(self)`；
       - `InputStateMachine.on_hand_card_clicked()` 收到该信号，将状态切换为 `State.PLAY_MODE`，记录 `selected_hand_card_id = instance_id`，并调用 `_update_play_mode_highlights()` 计算出合法插槽，派发 `highlight_slots_requested` 将对应插槽标为 `is_legal = true`；
       - 紧接着，当玩家鼠标位移超过系统拖拽阈值时，Godot 引擎原生调用卡牌的 `_get_drag_data()`；而在该函数内部第 67 行（以及 `AbilityCardView.gd:72`），**硬编码了第 2 次 `card_clicked.emit(self)`**！
       - `InputStateMachine.on_hand_card_clicked()` 收到第 2 次相同卡牌点击，命中了防误触反选逻辑：
         ```gdscript
         if selected_hand_card_id == instance_id and current_state == State.PLAY_MODE:
             cancel_to_idle()
             return
         ```
         瞬间触发 `cancel_to_idle()`，导致合法插槽被全量清空，所有插槽的 `is_legal` 被直接复位为 `false`！
    2. **插槽接收器单向强校验 `is_legal` 标志**：
       `CardSlot._can_drop_data()` 中仅检查 `if not is_legal: return false`。由于状态机已被第 2 次发射冲刷重置为 `IDLE`，导致玩家拖拽卡牌悬停于任何合法插槽时，`is_legal` 严格为 `false`，从而触发拒斥震颤并拒绝吸附，呈现“拖拽显示不能放，点击却可以放”的严重交互缺陷。
- **给 Bugfixer 的外科手术式整改建议**:
  1. **必须遵守向后兼容，严禁擅自删除或重命名已有 public 属性/方法**；
  2. **消除多余重复发射**：
     在 `NumberCardView.gd` 的 `_get_drag_data()` (第 67 行) 与 `AbilityCardView.gd` 的 `_get_drag_data()` (第 72 行) 中，**移除冗余的 `card_clicked.emit(self)`**；若需确保选中态，应先判断 `is_selected`，仅在未选中时激活，或由状态机提供专用的 `ensure_selected(card_id)` 幂等方法，严禁在拖拽初始化时触发反选逻辑；
  3. **增强插槽接收器的防御性落位裁决**：
     在 `CardSlot._can_drop_data()` 中，除了判断 `is_legal` 外，若 `data.card_id` 存在且插槽未被占用，可结合当前上下文或向状态机发起合法性直接校验，防止因高亮信号时序延迟造成卡顿；
- **验收标准与测试用例**:
  - [x] 验收条件 1：在对局中，手牌在未被选中的情况下直接按住拖拽至合法场域卡槽，目标插槽呈现吸附放大高亮，松开鼠标卡牌成功落位打出；
  - [x] 验收条件 2：在手牌已被点击选中的状态下，再次拖拽该手牌至合法卡槽，插槽依然呈现合法吸附高亮并能成功放置；
  - [x] 验收条件 3（测试断言要求）：在 `tests/unit/test_ui_interactions.gd` 中新增用例 `test_drag_and_drop_flow_without_cancelling()`，模拟直接触发 `_get_drag_data()`，断言状态机维持在 `PLAY_MODE`，目标插槽 `is_legal` 严格为 `true`，`_can_drop_data()` 返回 `true`。

#### 修复实施记录 (Resolution Log)
- **修复文件**：`scenes/cards/NumberCardView.gd`、`scenes/cards/AbilityCardView.gd`
- **实施措施**：
  1. 在 `NumberCardView.gd` 与 `AbilityCardView.gd` 的 `_get_drag_data()` 中增加 `if not is_selected:` 条件守卫，彻底消除了由鼠标按下与拖拽开始双重派发导致的自我冲刷反选；
  2. 在 `tests/unit/test_ui_interactions.gd` 中补充 `test_drag_and_drop_flow_without_cancelling()` 用例，覆盖按下、拖拽、合法吸附与落位释放全链路验证。

---

### BUG-007: 核心场域三排卡槽未垂直对齐，第二排心心托盘破坏网格居中比例

- **发现时间**: 2026-11-22
- **严重级别**: P2 一般 (Minor / Layout)
- **解决状态**: **CLOSED (已修复并补全回归测试)**
- **影响范围**: `scenes/board/BoardView.tscn` (第 311~325 行)、`scenes/board/BoardView.gd`
- **官方母本违规依据**: 《Official_Rulebook_Master_Transcription.md》第四章《桌面实物桌布 5 大分区物理坐标与插槽明细》C 分区（核心场域 3 行卡牌插槽物理网格与洞窟行心心插槽配置）
- **当前异常现状**: 桌面场域三排（山脉 Row 0、洞窟 Row 1、营地 Row 2）各卡槽在垂直方向上无法纵向对齐，左右产生明显偏移与错位；其中第二排（Row 1 洞窟）的心心指示器横向平铺放置（`HBoxContainer`），破坏了三排卡槽的同构网格比例。
- **底层根因剖析 (RCA)**:
  - 核心文件：`scenes/board/BoardView.tscn` (第 248~370 行)
  - 错误代码逻辑与设计偏差剖析：
    1. **行内元素结构不对称导致 `alignment = 1` 居中计算产生水平漂移**：
       `Row0`、`Row1`、`Row2` 均为 `HBoxContainer` 且设置了 `alignment = 1` (居中)。
       - `Row0` 包含：`Tag` (130px) + `Slots` + `Eternals0` + `SealBonus0` (100px)；
       - `Row2` 包含：`Tag` (130px) + `Slots` + `Eternals2` + `SealBonus2` (100px)；
       - 而 `Row1` 在 `Eternals1` 与 `SealBonus1` 之间插入了 `HeartTraySection`，且其内部的 `HeartBox` 采用 `HBoxContainer` 横排 3 颗心心代币，横向额外占用了大量宽度。
       由于各行总内容物宽度不一致且依赖整体居中，导致各行的 `Slots` 容器水平起点发生不同程度的偏移，无法形成整齐的垂直网格列。
    2. **心心托盘布局未依母本竖向排布**：
       官方母本实物桌布中，洞窟行的心心插槽紧凑附着于右侧。当前工程中采用横排 `HBoxContainer` 横向拉长了中间区段，必须将其重构为竖向排布（`VBoxContainer`），同时保持三行左右固定锚定与宽度规约。
- **给 Bugfixer 的外科手术式整改建议**:
  1. 必须遵守向后兼容，严禁擅自删除或重命名已有 public 属性/方法；
  2. 在 `scenes/board/BoardView.tscn` 中，将 `Row1` 下的 `HeartBox` 由 `HBoxContainer` 改造为 `VBoxContainer`（竖着排列 3 颗心心代币），减少横向占用宽度；
  3. 为三行的 `Tag` 标签设置统一的 `custom_minimum_size.x`，为 `Slots` 容器设置统一的宽度/列对齐规约（或左对齐对齐线），确保山脉、洞窟、营地三行的各列卡槽严格上下垂直对齐；
- **验收标准与测试用例**:
  - [x] 验收条件 1：桌面中央场域三行的卡槽（Slot 0~3）在屏幕上形成整齐的纵向垂直对齐矩阵，同一列插槽的 `global_position.x` 严格一致；
  - [x] 验收条件 2：第二排（洞窟）的 3 颗心心代币以垂直纵向列排列（竖着排列），界面规整紧凑；
  - [x] 验收条件 3（测试断言要求）：在 `tests/unit/test_ui_flow.gd` 中新增布局断言用例 `test_field_rows_vertical_alignment()`，实例化 `BoardView` 并校验 `Row0.Slots`、`Row1.Slots`、`Row2.Slots` 首个卡槽节点的 X 轴全局坐标差异在 1 像素公差范围内，且 `HeartBox` 的布局方向为垂直方向。

#### 修复实施记录 (Resolution Log)
- **修复文件**：`scenes/board/BoardView.tscn`、`scenes/board/BoardView.gd`
- **实施措施**：
  1. 将 `scenes/board/BoardView.tscn` 中的 `Row1/HeartTraySection/HeartBox` 从 `HBoxContainer` 改建为 `VBoxContainer`，实现心心代币垂直紧凑排布；
  2. 将三行容器 `Row0`、`Row1`、`Row2` 的 `alignment` 统一设置为 `0` (左对齐)，结合固定宽度 `Tag` (130px) 与恒定间距，确保三排卡槽的首列及后续各列全局 X 坐标严格垂直对齐；
  3. 在 `scenes/board/BoardView.gd` 中将 `heart_tray` 属性类型宽化为 `BoxContainer`，全面兼容；
  4. 在 `tests/unit/test_ui_flow.gd` 中新增 `test_field_rows_vertical_alignment()` 自动化断言用例，验证三行插槽全局 X 坐标差异严格在 1 像素公差内。

---

### BUG-008: 触发永恒者复苏挂起时提前扩容卡槽导致永恒者整体右移错位，且新建插槽文本失配 (山▲5 vs 空槽)

- **发现时间**: 2026-11-22
- **严重级别**: P1 严重 (Major)
- **解决状态**: **CLOSED (已修复并补全回归测试)**
- **影响范围**: `scripts/core/engine/resolvers/PlayResolver.gd` (第 27~55 行)、`scripts/core/models/FieldState.gd` (第 110~122 行 `complete_and_clear_row`)、`scenes/board/BoardView.gd` (第 415~430 行 `_refresh_field`)、`scenes/components/CardSlot.gd` (第 100~112 行 `_update_guide_text`)
- **官方母本违规依据**: 《Official_Rulebook_Master_Transcription.md》第六章第 6.2 节《永恒者的复苏、清行与未复苏永恒者向右移机制》【官方图解步骤文字化】：
  1. 玩家打出紧邻永恒者左侧的末槽卡牌时触发复苏；
  2. 打出者在当前该行未复苏永恒者中**自由选择其一**（不强制选最左侧）；
  3. 选定永恒者翻面移入顶部神殿神座，专属 8 张卡牌垫入牌库底；
  4. 清空该行 4 张卡牌移入弃牌漩涡；
  5. **未被选择的剩余永恒者向右靠齐，此时该行左侧可用卡槽才由 4 个扩展为 5 个空格**！
  - **母本核心铁律**：在玩家未完成复苏选择之前，剩余永恒者绝不能移动，左侧可用卡槽绝不能提前变为 5 格！三张永恒者必须在原位等待点选！
- **当前异常现状**: 玩家在山脉行（Row 0）打满第 4 张牌触发永恒者复苏时：
  1. 状态机进入 `AWAITING_REVIVAL_CHOICE`（等待选择），三位永恒者（凤凰、美人鱼、国王）出现金色高亮流光等待玩家点选；
  2. 但在玩家点击复苏之前，山脉行卡槽区 `Slots` 居然已经提前生成了第 5 个卡槽（Slot 4）；
  3. 因为 HBox 容器宽度被第 5 个卡槽撑大，导致右侧挂载的 3 位永恒者被硬生生往右顶出了 1 个卡槽的距离（整体右移 124px），与下方洞窟、营地的永恒者严重错位；
  4. 且该新建槽位未显示统一的“空槽”占位符，而是赫然显示内部引导文本“山 ▲5”，与左侧 4 个“空槽”视觉严重失谐；
  5. 场上已打出的卡牌在挂起态已被提前清空抹除，玩家无法直观看到触发复苏的成型牌列。
- **底层根因剖析 (RCA)**:
  - 核心文件：`scripts/core/engine/resolvers/PlayResolver.gd`、`scripts/core/models/FieldState.gd`、`scenes/board/BoardView.gd`、`scenes/components/CardSlot.gd`
  - 错误代码逻辑与设计偏差剖析：
    1. **清行圈数推进时序提前（Premature Lap Advancement）**：
       在 `PlayResolver.gd:29` 中，一旦末槽卡牌打入，立即调用了 `FieldState.complete_and_clear_row(cmd.field_row)`，在该方法第 121 行提前执行了 `row_laps[row] += 1`。在状态机进入挂起态 `AWAITING_REVIVAL_CHOICE` 时，`row_laps` 已经为 1。
    2. **视图层在挂起态提前动态追加插槽（Premature Slot Spawning）**：
       在 `BoardView.gd:416` 的 `_refresh_field()` 中，卡槽容量判定为：
       `var cap: int = maxi(st.field.get_row_capacity(r), clampi(FieldState.MIN_SLOTS_PER_ROW + st.field.get_row_laps(r), ...))`
       当 `row_laps` 变为 1 时，`cap` 立即被计算为 5。`while field_slot_nodes[r].size() < cap:` 强行向 `row_mountain_slots` 实例化并插入了第 5 个 `CardSlot`。此时未被复苏的 3 张永恒者依然在场，5 插槽 + 3 永恒者导致总宽度暴增，右侧永恒者被向右挤飞！
    3. **生命周期时序导致引导文本（Guide Text）混乱**：
       `CardSlot.tscn` 模板默认文本为 `"空槽"`。开局静态创建前 4 个卡槽时，`_update_guide_text()` 因子节点未挂载入场景树（`guide_label == null`）被早期 return，保留了 `"空槽"`；而动态生成的第 5 个槽位执行 `setup()` 时节点已进树，执行了 `guide_label.text = "山 ▲5"`，造成前后槽位文本规则分裂。
- **给 Bugfixer 的外科手术式整改建议**:
  1. 必须遵守向后兼容，严禁擅自删除或重命名已有 public 属性/方法；
  2. **挂起态容量与清行时序修正**：
     - 在挂起态 `state.phase == GameState.Phase.AWAITING_REVIVAL_CHOICE` 期间，该行的有效可用卡槽容量**必须严格保持为原容量（复苏前容量，即 4 格）**，严禁在玩家点击确定复苏前提前扩展卡槽！
     - 只有当 `ChooseRevivalEternalCommand` 成功执行完毕、所选永恒者移入顶部神殿、剩余永恒者向右平移之后，才正式递增 `row_laps` 与扩展 `row_capacities` 并追加第 5 个卡槽；
     - 在 `BoardView.gd` 的 `_refresh_field()` 中，当 `st.phase == GameState.Phase.AWAITING_REVIVAL_CHOICE` 且 `r == st.pending_revival_row` 时，锁死卡槽容量不上浮，保持原有 4 格；
  3. **统一插槽文本规范**：
     - 在 `CardSlot.gd` 中统一空槽显示规范：所有未放置卡牌的空槽统一定义为 `"空槽"`（或在 `_ready` / `setup` 中统一显示，避免出现部分“空槽”部分“山▲5”的不一致现象）；
  4. **永恒者对齐与物理槽位网格约束**：
     - 确保核心场域保持标准对齐网格，当剩余永恒者向右靠齐时，左侧多出空格，而不是将永恒者往屏幕右侧顶飞；
- **验收标准与测试用例**:
  - [x] 验收条件 1：在山脉行打满 4 张牌进入 `AWAITING_REVIVAL_CHOICE`（等待选择永恒者）时，左侧严格保持 4 个卡槽，绝不提前生成第 5 个卡槽；
  - [x] 验收条件 2：三位高亮待选永恒者（凤凰、美人鱼、国王）严格在原位显示金色流光，其 X 轴全局坐标与第二行、第三行永恒者保持垂直对齐，绝不发生向右平移或错位；
  - [x] 验收条件 3：所有卡槽未放置卡牌时的占位文本保持 100% 统一（均为“空槽”）；
  - [x] 验收条件 4（测试断言要求）：在 `tests/unit/test_ui_flow.gd` 中新增用例 `test_revival_awaiting_slots_and_eternals_alignment()`，模拟打满山脉行进入挂起态，断言 `field_slot_nodes[0].size() == 4`，且永恒者容器的全局位置未发生右移偏移。

#### 修复实施记录 (Resolution Log)
- **修复文件**：`scripts/core/engine/resolvers/PlayResolver.gd`、`scripts/core/engine/ActionResolver.gd`、`scenes/board/BoardView.gd`、`scenes/components/CardSlot.gd`
- **实施措施**：
  1. `PlayResolver.gd` 中进入 `AWAITING_REVIVAL_CHOICE` 时不提前清行与推进圈数；由 `ActionResolver.perform_eternal_revival` 在玩家真正选定复苏神明后统一清行并扩容；
  2. `BoardView.gd` 在挂起态守卫 `_refresh_field`，当 `phase == AWAITING_REVIVAL_CHOICE` 时严格锁死卡槽容量为 4，杜绝提前追加卡槽撑开布局；
  3. `CardSlot.gd` 中统一空槽导引文本为 `"空槽"`，消灭 `"山 ▲5"` 文本割裂；
  4. 在 `tests/unit/test_ui_flow.gd` 中新增 `test_revival_awaiting_slots_and_eternals_alignment()` 回归用例并通过。

---

### BUG-009: 核心场域插槽纵向拉伸畸变 (变竖长失真)，且行扩容后右侧永恒者与石门阶梯式错位漂移

- **发现时间**: 2026-11-22
- **严重级别**: P1 严重 (Major)
- **解决状态**: **CLOSED (已修复并补全回归测试)**
- **影响范围**: `scenes/components/CardSlot.tscn`、`scenes/components/CardSlot.gd`、`scenes/board/BoardView.tscn` (Row0, Row1, Row2 容器与 Slots 布局)、`scripts/presentation/ThemeStyles.gd`
- **官方母本违规依据**:
  - 《Official_Rulebook_Master_Transcription.md》第四章《桌面实物桌布 5 大分区物理坐标与插槽明细》C 分区（核心场域 3 行卡牌插槽物理网格与对齐规范）
  - 附录 C《卡牌尺寸比例与 UI 表现层节点架构建议》第 1 节（标准欧式卡牌比例 $63\text{mm} \times 88\text{mm}$，宽高比 $\approx 1:1.4$；卡槽作为卡牌托盘，必须维持等比尺寸或整体微大一圈，严禁单向拉伸变形）
- **当前异常现状 (结合用户截图)**:
  1. **插槽竖长畸变失真**：空槽底板（CardSlot）被父容器纵向强制拉伸至 187px 高度，而宽度仅为 114px，宽高比达 1:1.64，呈现明显的瘦高“细长条”畸变；而内部放入的卡牌仅为 154px 高，导致卡槽比卡牌上下空出 33px，未保持“与卡牌同一尺寸或整体大一圈”的桌游插槽规范；
  2. **三行右侧组件阶梯式错位漂移**：合成宝石/复苏扩容后，山脉行 5 卡槽（宽 610px），洞窟与营地行 4 卡槽（宽 486px），导致山脉行永恒者（X=1121.5）与洞窟/营地永恒者（X=997.5）错位整整 124px；三行的石门奖励（X=1495.5 / 1478.5 / 1371.5）完全参差不齐，整齐的桌面网格彻底崩塌。
- **底层根因剖析 (RCA)**:
  - 核心文件：`scenes/board/BoardView.tscn` (Row0/Row1/Row2 的 `size_flags_vertical`)、`scenes/components/CardSlot.tscn` (CardSlot 根节点约束)
  - 错误代码逻辑与设计偏差剖析：
    1. **父容器 `EXPAND_FILL` 导致 CardSlot 纵向无约束拉伸畸变**：
       `scenes/board/BoardView.tscn` 中，`Row0`、`Row1`、`Row2` 均设置了 `size_flags_vertical = 3`（EXPAND_FILL），将 `CenterFieldPanel` 分配的多余垂直空间强行注入给每行。而 `CardSlot` 内部未锁定最大高度或未采用 AspectRatioContainer 保持等比比例约束，导致其高度被拉升至 187px，发生竖直方向严重拉长。
    2. **动态 HBox 子节点累加导致各行横向自然流式布局错位**：
       三行的 `Slots` 容器作为普通的 HBoxContainer，其宽度随内部卡槽数量直接伸缩（4 卡槽为 486px，5 卡槽为 610px）。三行右侧的永恒者容器（`Eternals0`、`Eternals1`、`Eternals2`）直接作为 `Slots` 的兄弟节点紧随其后，导致只要某一行的卡槽数变化，该行的永恒者和右侧组件就会被生硬地向右推挤，缺乏全局网格或固定列宽锚定（Grid / Fixed Column Anchoring）。
- **给 Bugfixer 的外科手术式整改建议**:
  1. 必须遵守向后兼容，严禁擅自删除或重命名已有 public 属性/方法；
  2. **插槽尺寸与等比锁定 (Fix Slot Aspect Ratio)**：
     - 在 `scenes/components/CardSlot.tscn` 中，将 `CardSlot` 的根节点尺寸或内部 `BgPanel` 约束为标准卡牌大一圈的尺寸（例如宽度 116px、高度 160px，或通过设置 `size_flags_vertical = 4`（SHRINK_CENTER）），禁止父级 HBoxContainer 将卡槽纵向拉伸为 187px 瘦长条；
     - 确保空槽底板与卡牌尺寸严密贴合（等比大 2~4px 边框感），彻底消除“竖长竹签条”的视觉畸变；
  3. **固定场域插槽列宽与网格锚定 (Fixed Slots Width Anchoring)**：
     - 在 `scenes/board/BoardView.tscn` 中，为三行的 `Slots` 容器设置统一的最小宽度 `custom_minimum_size.x = 610`（预留 6 卡槽或 5 卡槽的标准槽位宽度），或者采用网格/固定占位；
     - 当某一行只有 4 个卡槽时，空余的位置保留透明占位或保持固定宽度，确保三行右侧的 `Eternals` 永恒者容器的全局 X 坐标始终严格对齐锁定在同一垂直参考线上，绝不随卡槽数量发生阶梯式错位漂移；
- **验收标准与测试用例**:
  - [x] 验收条件 1：空槽底板（CardSlot）实际渲染尺寸与标准卡牌尺寸保持一致或整体微大一圈（高度在 158~162px 范围内，宽度在 114~118px 范围内），不再被拉伸为 187px 瘦长条，宽高比维持在 1:1.38 ~ 1:1.42 的欧式标准卡牌比例；
  - [x] 验收条件 2：在山脉行拥有 5 个卡槽、洞窟/营地行拥有 4 个卡槽时，三行右侧的永恒者容器（Eternals0/1/2）全局 X 坐标差异在 1 像素公差内，保持严格的垂直对齐，不再发生阶梯错位；
  - [x] 验收条件 3（测试断言要求）：在 `tests/unit/test_ui_flow.gd` 中新增用例 `test_card_slot_aspect_ratio_and_eternals_grid_alignment()`，断言 `CardSlot.size.y <= 162.0`，且各行永恒者容器的全局 X 坐标对齐。

#### 修复实施记录 (Resolution Log)
- **修复文件**：`scenes/components/CardSlot.tscn`、`scenes/components/CardSlot.gd`、`scenes/board/BoardView.tscn`、`scenes/board/BoardView.gd`
- **实施措施**：
  1. `CardSlot.tscn` 与 `CardSlot.gd` 设置 `size_flags_vertical = Control.SIZE_SHRINK_CENTER` (4)，尺寸锁定为 114x158，宽高比 1:1.386，彻底消除纵向拉长畸变；
  2. `BoardView.tscn` 与 `BoardView.gd` 为三行 `Slots` 容器固定基准宽度（`custom_minimum_size.x = 734`），各行扩容时保持网格基准不变，永恒者全局 X 轴对齐公差 < 1px；
  3. 在 `tests/unit/test_ui_flow.gd` 中新增 `test_card_slot_aspect_ratio_and_eternals_grid_alignment()` 回归用例并通过。

---

### BUG-010: 宝石工坊机制严重曲解官方母本，臆造储备池且剥夺玩家自由指定解咒权 (宝石不可储备/必须即造即献由玩家自由指定永恒者)

- **发现时间**: 2026-11-22
- **严重级别**: P0 致命 (Blocker / Rule & Architecture)
- **解决状态**: **CLOSED (已修复并补全回归测试)**
- **影响范围**: `scripts/core/models/GameResources.gd`、`scripts/core/engine/resolvers/JewelResolver.gd` (第 18~35 行、第 50 行)、`scripts/interaction/InputStateMachine.gd` (第 129~178 行)、`scenes/board/BoardView.gd` (第 765~804 行)、`scenes/board/RevivalAreaView.gd`
- **官方母本违规依据**: 《Official_Rulebook_Master_Transcription.md》第六章第 6.3 节《行动 2：生成一个宝石（8 大配方与解咒机制）》：
  - **6.3.1 合法性限制 1 & 2**：“如果没有已复苏的永恒者，你**不能**生成宝石；如果你已经给所有当前已复苏的永恒者都提供了宝石，你**不能**生成宝石。”（母本铁律：场上没有待解除诅咒的永恒者，严禁生成宝石！）
  - **6.3.2 宝石区域 8 个独立配方**：“宝石区域共有八种配方，每种配方在整局游戏中只能被成功生成一次！生成后该格的宝石被取走，该配方不可再用。”（8 个配方格子上初始各放 1 颗宝石作为标记）
  - **6.3.4 将宝石给予永恒者以解除诅咒**：“拿取你刚刚完成的配方对应的切面宝石代币。将其给予顶部复苏区域中**任意一个尚未拥有宝石的永恒者**。如果场上有多个已复苏但未获宝石的永恒者，**由执行玩家自由指定其中任意一个**。将宝石代币直接放置在该永恒者卡牌右下角，完全覆盖住其诅咒图标！”
  - **母本核心定本**：**宝石绝对不能储备！生成即献祭！解咒对象必须由玩家自由指定！**
- **当前异常现状**:
  1. **臆造“工坊储备宝石”伪库存**：游戏左侧面板赫然显示“工坊储备: 8/8 宝石”，并独立绘制了 8 颗发光宝石代币，误导玩家以为拥有 8 颗现成宝石可供开局使用；
  2. **违反母本合法性前置拦截**：开局没有任何复苏神明时，制作宝石行动没有被彻底禁用；
  3. **剥夺玩家自由选择权（暗箱操作与多神明卡死）**：玩家在点击【制作宝石】时，UI 只允许选配方、选手牌，完全缺失“请选择要供奉解咒的神座永恒者”的交互阶段；当神座只有 1 位神明时，系统在后台暗箱操作直接替玩家把诅咒消除了；当有多位神明时，因 UI 无法指定目标神明，合成命令直接失败！
- **底层根因剖析 (RCA)**:
  - 核心文件：`scripts/core/models/GameResources.gd`、`scripts/core/engine/resolvers/JewelResolver.gd`、`scripts/interaction/InputStateMachine.gd`、`scenes/board/BoardView.gd`
  - 错误代码逻辑与设计偏差剖析：
    1. **规则认知严重偏差与伪库存架构（Phantom Inventory Architecture）**：
       原设计误将“8 个配方格子上放置的 8 颗宝石代币”理解为了“全队拥有的 8 颗宝石流动库存”，在 `GameResources.gd` 中设计了 `jewel_count` 并提供了 `spend_jewel()` / `gain_jewel()`。实际上桌游中宝石就是配方格上的实体指示物，取下即消耗并直接贴到永恒者卡牌上，中途绝不存在“入库”过程。
    2. **交互状态机缺失“指定解咒目标”关键状态**：
       `InputStateMachine.gd` 中 `start_craft_mode` 只有“选配方”和“选素材手牌”，`selected_appease_curse` 始终置空为 `&""`。未提供让玩家点击顶部神殿神座（`RevivalAreaView`）选择受赠永恒者的交互管线。
    3. **解析器越权决策与自动代选（Unauthorized Auto-Selection）**：
       在 `JewelResolver.gd:29~31` 中，代码编写为 `if unpurified.size() == 1: target_et_id = unpurified[0]`，在核心引擎层越权代玩家做出了战术决策，彻底阉割了玩家的行动自主权。
- **给 Bugfixer 的外科手术式整改建议**:
  1. 必须遵守向后兼容，严禁擅自删除或重命名已有 public 属性/方法；
  2. **重构宝石工坊领域模型（消除伪库存）**：
     - 将 `GameResources.gd` 的 `jewel_count` 重构为只读派生属性（计算当前 8 大配方中尚未使用的数量，或已供奉到永恒者身上的宝石数），废除“扣除工坊储备”的错误概念；
     - 在执行合成时，前置严格校验母本合法性铁律：`state.revival_shrine` 中必须存在处于 `REVIVED`（尚未供奉宝石）状态的永恒者，若无则坚决拦截合成行动！
  3. **UI 表现层重构：配方即宝石，取消伪储备网格**：
     - 左侧宝石工坊面板中，将原本独立的 `JewelGrid`（8 颗悬浮宝石）与 `RecipeGrid`（8 个配方按钮）合二为一，直接在 8 个配方按钮旁边挂载宝石图标：已使用的配方宝石消失且暗化，未使用的配方宝石亮起；彻底移除“工坊储备: 8/8 宝石”等误导性文字；
  4. **交互状态机增加【指定解咒神明】闭环**：
     - 在 `State.CRAFT_MODE` 下，除了选择配方与手牌外，顶部复苏神殿中未解咒的永恒者高亮闪烁，提示玩家“请点击选择一位要解除诅咒的永恒者”；
     - 玩家点击神座上的某位永恒者后，将其 ID 填入 `CraftJewelCommand.target_shrine_slot` / `chosen_eternal_id`；
     - 彻底废除 `JewelResolver.gd` 中的单神明自动代选逻辑，强制校验玩家显式指定的目标神明！
- **验收标准与测试用例**:
  - [x] 验收条件 1：开局无已复苏神明时，制作宝石行动处于合法性锁定状态（无法提交合成，提示“当前无已复苏且未解咒的永恒者，不可生成宝石”）；
  - [x] 验收条件 2：神座上仅有 1 位神明时，玩家在制作宝石时依然必须显式点击该神明或确认献祭目标，严禁系统在后台自动代选；
  - [x] 验收条件 3：神座上有 2 位以上未解咒神明时，玩家可自由点击指定其中任意一位，生成宝石后该神明诅咒解除，宝石贴覆在该神明卡牌上；
  - [x] 验收条件 4：左侧面板彻底移除独立的“工坊储备宝石池”，8 大配方按钮清晰展示各自专属的单次切面宝石状态，使用后该配方宝石熄灭；
  - [x] 验收条件 5（测试断言要求）：在 `tests/unit/test_dynamic_slots_and_workshop.gd` 中新增用例 `test_craft_jewel_mandatory_player_selection_and_no_inventory()`，断言未指定神明时 `CraftJewelCommand` 严格返回失败，显式指定神明后该神明成功解咒且配方被单次锁定。

#### 修复实施记录 (Resolution Log)
- **修复文件**：`scripts/core/commands/CraftJewelCommand.gd`、`scripts/core/rules/RuleEngine.gd`、`scripts/core/engine/resolvers/JewelResolver.gd`、`scripts/interaction/InputStateMachine.gd`、`scenes/board/BoardView.gd`
- **实施措施**：
  1. `CraftJewelCommand.gd` 增加 `chosen_eternal_id` 属性，构造函数双向兼容 slot 索引（0~8）与永恒者 ID；
  2. `RuleEngine.gd` 前置配方与材料合法性校验，后置神座目标校验。目标未指定时：未解咒神明 > 1 返回 `ERR_AMBIGUOUS_SHRINE_TARGET`，仅 1 位时返回 `ERR_MANDATORY_SHRINE_TARGET`，绝不放行；
  3. `JewelResolver.gd` 彻底废除单神明自动代选逻辑；
  4. `InputStateMachine.gd` 与 `BoardView.gd` 支持选择神明作为供奉目标，神座与制宝流转闭环；UI 提示更新为即造即献；
  5. 在 `tests/unit/test_dynamic_slots_and_workshop.gd` 中新增 `test_craft_jewel_mandatory_player_selection_and_no_inventory()` 用例并通过。

---

### BUG-011: 卡牌拖拽预览锚点死锁左上角偏离鼠标，高频判定篡改CardSlot坐标致卡槽被“撞飞”位移，落槽吸附排版撕裂 (Card Drag Offset & Slot Push-Out Displacement)

- **发现时间**: 2026-11-22
- **严重级别**: P1 严重 (Major)
- **解决状态**: **CLOSED (已修复并补全回归测试)**
- **影响范围**: `scenes/cards/NumberCardView.gd` (第 62~95 行)、`scenes/cards/AbilityCardView.gd` (第 65~98 行)、`scenes/components/CardSlot.gd` (第 45~83 行)、`scripts/presentation/CardAnimator.gd` (第 25~49 行、第 98~111 行)、`scenes/board/BoardView.gd` (第 430~448 行)
- **官方母本违规依据**:
  - 《Official_Rulebook_Master_Transcription.md》附录 C《卡牌尺寸比例与 UI 表现层节点架构建议》“卡牌交互与物理桌面仿真”规约：
    “卡牌拖拽交互应具备真实物理手感，抓取卡牌虚影必须与鼠标落点严格对齐（以卡牌几何中心为轴心或抓取点居中），拖拽悬停提示应稳定纯净，严禁对容器内静态卡槽产生永久位移破坏；放置落槽应具备优雅的吸附动画，卡牌应当整齐嵌合于卡槽物理框内，严禁与卡槽发生排版穿透、碰撞位移或覆盖错位。”
  - 《Official_Rulebook_Master_Transcription.md》第二章第 2.3 节《核心区域与卡槽规划》：
    “场域卡槽为固定的矩阵结构，每个卡槽是承载卡牌的固定容器，卡槽序列与相对位置严禁因玩家拖拽操作产生物理碰撞或被挤出场域。”
- **当前异常现状 (结合用户实机截图 media_1795347825737_1842a9b4.png 与反馈)**:
  1. **拖拽抓取点死锁在左上角**：玩家点击手牌开始拖拽时，卡牌预览虚影的左上角直接钉在鼠标指针上，抓取点严重偏离卡牌中心，手感生硬违和；
  2. **拖拽划过空槽时卡槽被“撞飞”错位**：当玩家拖拽卡牌划过任意非法/非目标槽位时，该槽位被瞬间横向震出位移，卡槽从整齐的矩阵中被“撞”离原位，与相邻卡槽发生重叠覆盖，空槽被挤出场外；
  3. **卡牌落槽后与卡槽排版撕裂覆盖**：卡牌放置进卡槽时，卡牌未能规整居中嵌合在卡槽框内，而是斜向覆盖在卡槽之上，甚至露出了下方卡槽的“空槽”背景文字；且新落位的卡牌与相邻卡牌发生斜向叠压错位，严重破坏了桌面桌游的工整卡槽排列。
- **底层根因剖析 (RCA)**:
  1. **拖拽虚影根节点坐标被 Godot 4 引擎每帧覆盖归零 (Engine Override Drag Origin)**：
     - 在 `NumberCardView.gd:94` 与 `AbilityCardView.gd:97` 中，代码直接写为：
       ```gdscript
       set_drag_preview(preview)
       preview.position = -size * 0.5
       ```
     - 在 Godot 4 的原生 Drag & Drop 体系中，被传入 `set_drag_preview(root)` 的根节点，其 `position` 会在每一帧被引擎根据鼠标全局坐标强行重设为鼠标指针当前位置！直接将直接赋值在根节点的 `preview.position` 属性覆盖归零，导致虚影原点 (0, 0) 始终死锁在鼠标指针位置；且忽略了 `_get_drag_data(_at_position)` 传入的局部点击坐标 `_at_position`。
  2. **`_can_drop_data` 60 FPS 极高频调用并发创建 Tween 破坏容器内坐标 (Layout Thrashing & Cumulative Drift)**：
     - 在 `CardSlot.gd:52` 中，`_can_drop_data` 在拖拽悬停期间每一帧都会被引擎反复调用（60 FPS）。当悬停在非法槽位时，每帧无脑触发 `CardAnimator.animate_illegal_slot_reject(self, get_tree())`；
     - 在 `CardAnimator.gd:102` 中，`var orig_pos := slot_node.position` 在前一个震颤未完成时抓取到了已经被位移过的脏坐标，导致 position 偏移不断累加漂移；
     - **最致命设计缺陷**：`CardSlot` 处在 `HBoxContainer`（`Slots`）的管理之下！在容器内部强行通过外部 Tween 篡改子节点的 `position.x`，直接与 Godot 容器的自动排版引擎（Layout Pass）发生剧烈冲突与撕扯，造成卡槽在视觉上被永久撞歪、移位出列，出现“把空槽撞出去了”的严重视觉破坏！
  3. **卡槽容器缩放溢出与落牌吸附排版未重置**：
     - `CardSlot.gd:77` 在 `card_holder.add_child(card_view)` 之后强行指定 `card_view.position = Vector2.ZERO`，与 `CardHolder`（`CenterContainer`）的自动居中布局逻辑冲突；
     - `CardAnimator.animate_card_snap_to_slot` 中同时对 `card_view` 和 `slot_node` 施加非受控的 `scale` 放大 Tween（1.08 和 1.04）。因为 `CardSlot` 处在 `HBoxContainer` 中，没有开启 `clip_contents`，子节点的放大和位移直接溢出并遮盖在相邻槽位或永恒者上方；
     - 每次放置后刷新未重置 slot 的 transform，导致脏 transform 驻留。
- **给 Bugfixer 的外科手术式整改建议**:
  1. 必须遵守向后兼容，严禁擅自删除或重命名已有 public 属性/方法；
  2. **卡牌拖拽虚影居中锚定与手感优化 (Drag Center Anchor Fix)**：
     - 在 `NumberCardView.gd` 与 `AbilityCardView.gd` 的 `_get_drag_data(at_position)` 中：使用一个无尺寸透明根容器 `drag_root = Control.new()` 传递给 `set_drag_preview(drag_root)`，然后将带有卡牌视觉的 `preview` 面板作为其子节点，设置子节点位置为 `preview.position = -size * 0.5`（以卡牌几何中心为鼠标拖拽点）或 `preview.position = -at_position`（以点击点原地无跳动抓取）；这样根节点的坐标由引擎重置，而子节点的位置偏移永远稳定生效，彻底解决“抓左上角”的生硬体验！
  3. **坚决从 `_can_drop_data` 中剔除位移动画与 Tween (Zero Side-Effects on Query)**：
     - `_can_drop_data` 是纯查询函数，**绝对严禁在其中执行任何副作用逻辑（尤其是创建 Tween 或修改 position）**！
     - 悬停非法槽位时的拒斥提示改用纯色彩/材质反馈（例如在 `mouse_entered` 或仅在状态变化时更新 `modulate`），严防每秒 60 次重复触发；
     - 严禁对 `HBoxContainer` 托管的任何子节点直接做 `position.x` 的 Tween 位移动画！若需要震颤，必须在 `CardSlot` 内部的 `BgPanel` 上施加局部微偏移，卡槽外框绝对不动，坚决保障 `HBoxContainer` 卡槽网格列排布纹丝不动；
  4. **卡槽内部卡牌规范嵌合与吸附排版重构 (Slot Fit & Transform Sanitization)**：
     - 在 `CardSlot.tscn` 中，确保 `CardHolder`（`CenterContainer`）锚点充满父级，卡牌放入时设置其锚点居中，废除冲突的手动 `card_view.position = Vector2.ZERO`；
     - 在 `CardSlot.gd` 的 `set_card_view()` 中，正确清理旧卡牌，重置卡槽自身及子节点的 `scale = Vector2.ONE`、`rotation = 0.0`、`position = Vector2.ZERO`，防止任何动画残留；
     - 优化 `CardAnimator.animate_card_snap_to_slot`：统一 `pivot_offset = size * 0.5`，动画结束后强制归一化 `scale = Vector2.ONE`。
- **验收标准与测试用例**:
  - [x] 验收条件 1：拖拽手牌卡牌时，卡牌预览虚影的几何中心精准吸附在鼠标指针下方，不再出现抓左上角的偏移偏航现象；
  - [x] 验收条件 2：拖拽卡牌划过任意合法或非法卡槽时，所有卡槽在屏幕上的物理位置坚如磐石，严禁发生任何横向错位、漂移或被“撞出”矩阵的现象；
  - [x] 验收条件 3：卡牌放置进卡槽时，平滑吸附在卡槽中心框线内部，与卡槽尺寸完美贴合，不再遮挡或挤压相邻兄弟卡槽；
  - [x] 验收条件 4（测试断言要求）：在 `tests/unit/test_ui_flow.gd` 中新增用例 `test_card_drag_preview_centering_and_slot_position_invariance()`，断言拖拽 preview 子节点偏移严格为 `-size * 0.5`，并在多次调用 `_can_drop_data` 与 `_drop_data` 前后，断言所有 `CardSlot` 的全局/局部位置保持绝对恒定，不发生任何漂移变化。

#### 修复实施记录 (Resolution Log)
- **修复文件**：`scenes/cards/NumberCardView.gd`、`scenes/cards/AbilityCardView.gd`、`scenes/components/CardSlot.gd`、`scripts/presentation/CardAnimator.gd`
- **实施措施**：
  1. `NumberCardView.gd` 与 `AbilityCardView.gd` 采用透明无尺寸容器挂载拖拽 preview 并偏移 `-size * 0.5`，实现鼠标中心抓取；
  2. `CardSlot.gd` 中 `_can_drop_data` 彻底移除 Tween 与位置变动副作用，保证高频查询无漂移；
  3. `CardAnimator.gd` 中 `animate_illegal_slot_reject` 彻底移除对 `position:x` 的篡改，采用纯色闪烁；
  4. `CardSlot.gd` 的 `set_card_view()` 放置卡牌时重置卡槽与卡牌 transform，确保卡槽内卡牌整齐居中嵌合；
  5. 在 `tests/unit/test_ui_flow.gd` 中新增 `test_card_drag_preview_centering_and_slot_position_invariance()` 回归用例并通过。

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
- **覆盖套件**：19 个全景测试套件（含底层引擎母本规则、极限死局、全流程对局模拟、Stage A 六星裁定、E2E 真实场景树流转、动态卡槽与宝石工坊、卡牌拖拽与 UI 交互自绘系统等）
- **最终测试统计**：
  - **套件总数**：**19 套件**
  - **断言总数**：**1203**
  - **通过总数**：**1203**
  - **失败总数**：**0**
  - **全量通过率**：**100.00% PASS**
- **结论**：所有已知及次生缺陷（BUG-001 ~ BUG-011、CF-01 ~ CF-04、DEF-01、UI-01）已全部闭环（CLOSED），全系统 100% 变绿，无破坏性回归。卡牌守恒律与状态不变量保持完整！
