# 【RCA-REPORT】缺陷根因分析报告：能力卡打出失效与弃牌区（漩涡）机制体系

- **分析人员**：`bug_analyst_agent`
- **缺陷卡片 ID**：Task #76【[bug] 能力卡-好几个能力卡不能用 (P0)】
- **所属模块**：Core (规则引擎/命令系统/解析器) & UI (输入状态机/牌桌分区/检视弹窗)
- **严重级别**：P0 (阻断 - 玩家复苏永恒者获得专属牌库后，抽到核心能力卡却无法使用，直接破坏核心玩法循环)
- **RCA 分类标识**：`BUG_WITH_TECH_IMPROVEMENT` (核心能力卡无法打出为高阻断 Bug；弃牌区漩涡 UI 组件化及全牌堆检视能力为关键技术与体验改进)

---

## 1. 缺陷重现路径

### 1.1 女巫专属能力卡（免费合成宝石）重现
1. **启动场景**：进入单人模式或常规对战模式（关卡 A）。
2. **前置状态**：
   - 推进场地卡槽复苏 B-3 女巫，将女巫的 8 张专属卡加入玩家牌库底部；
   - 摸牌至手牌中获得女巫专属能力卡【秘术炼成】（`CardType.ABILITY`，`ability_id = &"ABILITY_WITCH"`）；
   - 顶部神殿存在未供奉宝石的复苏永恒者，宝石工坊存在未使用的配方（如配方 1~7）。
3. **关键操作**：
   - 玩家在底部手牌区域点击女巫专属能力卡。
4. **实际现象**：
   - 全场无任何合法目标槽位被青色光晕高亮（场地插槽根据放置规则严禁放置能力卡；关卡右上角槽位仅限 A 组能力卡）；
   - 界面底部反馈栏提示“该卡牌当前无法打入任何场域槽位 (可打入河流弃置)”；
   - 玩家无法直接触发女巫能力的免素材合成，也没有弃牌区可供拖拽打出；若将卡牌丢入生命之河，卡牌仅作为普通河流占位牌被消极弃置，能力效果完全无法触发！

### 1.2 克拉肯专属能力卡（从河流捞取 2 张牌）重现
1. **启动场景**：同上。
2. **前置状态**：复苏 C-3 克拉肯并摸到专属能力卡【深渊触手】（`ability_id = &"ABILITY_KRAKEN"`）；当前生命之河中有 2~4 张卡牌。
3. **关键操作**：在手牌中点击克拉肯能力卡。
4. **实际现象**：
   - 全场无槽位高亮（仅河流作为消极弃置槽位高亮）；
   - 点击河流后，克拉肯能力卡直接作为第 5 张（或占位卡）沉入河流，无法触发“从河流选择两张牌加入手牌”的官方规则效果。

### 1.3 美杜莎等其他能力卡普遍现象
- **骷髅**（恢复 1 个心心）：手牌点击后无处施放；
- **幽灵**（揭示讨论手牌/单人抽牌）：手牌点击后无处施放；
- **美杜莎**（从弃牌区回收 R 牌回河流）：无处施放，且游戏内根本没有弃牌区 UI，无法查阅弃牌堆；
- **米诺陶**（与场上卡牌交换）：手牌点击后被 `PlacementValidator` 硬性拦截，全场红叉报错“能力牌严禁放入场地卡槽”。

---

## 2. 源码级根因深度剖析

通过对核心规则与交互层代码的深入走查，排查出以下 5 大断裂点：

### 2.1 断裂点 1：命令模型缺少能力卡命令定义
- **核心文件**：[PlayCardCommand.gd](file:///e:/GameStudyProject/EternalDecks/scripts/core/commands/PlayCardCommand.gd#L5-L10)
- **代码现状**：
  ```gdscript
  enum DestinationType {
      FIELD,       # 打入场域插槽
      RIVER,       # 打入生命之河
      STAGE_ZONE   # 打入右上角关卡板块区 (A 组能力牌激活星 6)
  }
  ```
- **机理分析**：
  `PlayCardCommand` 的目的地仅有场地、河流、关卡板块区三种，完全没有官方母本核心的【弃牌区 / 漩涡 (VORTEX / DISCARD)】通道。此外，能力卡打出通常伴随特定交互参数（女巫免素材选配方与神殿目标、克拉肯选河流牌、美杜莎选弃牌堆牌、米诺陶选场地位点），缺少统一的 `PlayAbilityCommand` 或能力打出专属数据结构。

### 2.2 断裂点 2：规则引擎合法行动枚举对 B/C 组能力卡完全盲区
- **核心文件**：[RuleEngine.gd](file:///e:/GameStudyProject/EternalDecks/scripts/core/rules/RuleEngine.gd#L407-L418)
- **代码现状**：
  ```gdscript
  # --- 2. 枚举打出到河流行动 ---
  for card_id in hand_cards:
      var res_river: ValidationResult = validate_play_river(state, seat_id, card_id)
      if res_river.is_valid:
          legal_actions.append(PlayCardCommand.new(seat_id, card_id, PlayCardCommand.DestinationType.RIVER))

  # --- 3. 枚举打出 A 组能力牌到关卡板块区 ---
  for card_id in hand_cards:
      var res_stage: ValidationResult = validate_play_stage_zone(state, seat_id, card_id)
      if res_stage.is_valid:
          legal_actions.append(PlayCardCommand.new(seat_id, card_id, PlayCardCommand.DestinationType.STAGE_ZONE))
  ```
- **机理分析**：
  在 `RuleEngine.get_legal_actions()` 中，仅枚举了向关卡区打出 A 组能力卡。对于 B 组（幽灵、骷髅、女巫）与 C 组（美杜莎、米诺陶、克拉肯、木乃伊）的能力卡，系统**未生成任何合法的“发动能力”行动**！它们在系统中唯一合法的动作就是作为普通垃圾牌消极打入河流。

### 2.3 断裂点 3：场地校验器一刀切拦截，阻断米诺陶置换机制
- **核心文件**：[PlacementValidator.gd](file:///e:/GameStudyProject/EternalDecks/scripts/core/rules/PlacementValidator.gd#L30-L38)
- **代码现状**：
  ```gdscript
  if incoming_card.definition == null \
      or (incoming_card.definition.card_type != CardDefinition.CardType.NUMBER \
      and incoming_card.definition.card_type != CardDefinition.CardType.DUAL_COLOR \
      and not incoming_card.is_rare_wild()):
      return ValidationResult.failure(
          &"ERR_INVALID_CARD_TYPE",
          "只有数字牌、双色牌或稀有牌可打入场地，能力牌严禁放入场地卡槽！",
          "能力牌请打入关卡板块区或弃置区"
      )
  ```
- **机理分析**：
  官方母本 1-3 节明确标注：“*特例：米诺陶的能力卡牌：将被打出到场地进行卡牌置换，而不是弃置区域*”。但校验器此处执行硬编码一刀切拦截，未给米诺陶置换规则开口，导致米诺陶能力卡无法在场地上选择置换目标。

### 2.4 断裂点 4：交互状态机无能力卡决策与高亮支持
- **核心文件**：[InputStateMachine.gd](file:///e:/GameStudyProject/EternalDecks/scripts/interaction/InputStateMachine.gd#L351-L375)
- **代码现状**：
  `_update_play_mode_highlights()` 仅仅遍历 `PlayCardCommand.DestinationType` 为 `FIELD`、`RIVER`、`STAGE_ZONE` 的槽位。
- **机理分析**：
  当用户选中女巫或克拉肯能力卡时，状态机没有对应的 `State.ABILITY_TARGETING`（能力目标选择状态），无法引导用户：
  - 女巫：点选免素材配方 1~7 并点选目标神殿神明；
  - 克拉肯：点选河流中的 2 张卡牌；
  - 美杜莎：打开弃牌漩涡点选 1 张 R 牌；
  - 骷髅：点击弃牌漩涡直接打出回心。

### 2.5 断裂点 5：表现层完全缺失【弃牌区（漩涡）VortexZone】展示与检视能力
- **核心文件**：[BoardView.tscn](file:///e:/GameStudyProject/EternalDecks/scenes/board/BoardView.tscn) 与 [GameState.gd](file:///e:/GameStudyProject/EternalDecks/scripts/core/models/GameState.gd#L97)
- **代码现状**：
  底层 `GameState` 中已具备 `vortex_cards: Array[int]` 数据容器，且河流清空与清行卡牌均正确流向 `CardInstance.Zone.VORTEX`。但 `BoardView.tscn` 场景节点树中**压根不存在漩涡弃牌区的任何 UI 节点**（如 `VortexZone`、牌堆计数、顶牌预览、点击检视按钮）。玩家无法查看弃牌堆历史，美杜莎能力卡也因缺乏弃牌堆列表 UI 而失去交互实体。

---

## 3. 改进机会分析 (必填八问)

1. **是否属于真正 Bug**：
   **是**。12 位永恒者的核心机制包括专属牌库与能力卡，能力卡无法打出与生效属于破坏游戏核心玩法闭环的 P0 严重缺陷。
2. **根本原因**：
   - 规则与命令层缺失打出能力卡至弃牌漩涡并触发效果的体系（`PlayAbilityCommand` / `AbilityResolver`）；
   - 规则引擎 `RuleEngine.get_legal_actions` 未枚举能力卡行动；
   - 表现层完全缺失弃牌区（漩涡）UI 槽位与检视抽检界面。
3. **是否存在设计层面的缺陷**：
   **是**。此前系统开发将打牌操作简化为“仅打入场地、河流、关卡槽”，忽视了实体桌游母本 1-3 节中“*除关卡 A 专属能力打入关卡板块外，大部分能力卡直接打出到弃置区域（漩涡）并立即结算效果*”的通用范式。
4. **是否存在技术架构或代码质量问题**：
   **是**。
   - `PlayResolver` 承载过多不同性质的打牌逻辑，且没有独立的 `AbilityResolver` 模块；
   - 状态机中对于多步骤能力（如女巫制宝、克拉肯捞河流、美杜莎捞漩涡）缺乏统一的二级子状态流转标准。
5. **是否暴露出现有功能缺口**：
   **是**。
   - 暴露了【弃牌区（漩涡）UI 组件】的绝对缺失；
   - 暴露了【弃牌区牌堆检视弹窗（DiscardInspectionDialog）】的功能缺口（官方母本 1-3 节明确规定允许在打牌前检视弃牌区，美杜莎必须使用此功能）；
   - 暴露了女巫能力卡免费制宝特殊通道与现有制宝面板的脱节。
6. **是否产生值得考虑的新需求**：
   **是**。
   - 弃牌漩涡 UI 展示（建议放置于河流区域右侧，契合实体桌游布局）；
   - 弃牌堆通用检视对话框（支持筛选 R 牌/数字牌/颜色，支持美杜莎点选回收）；
   - 全知低语（幽灵能力卡）在故事/单人模式与多人模式下的差异化表现（单人模式自动各摸 1 张牌，多人模式临时全明牌讨论）。
7. **修复必须完成的工作 (原 Bug 闭环硬性要求)**：
   - 在 Core 层建立能力卡生效通道：支持能力卡打出到弃牌区 `VORTEX`，并在 `AbilityResolver` 中落地女巫、克拉肯、骷髅等核心结算；
   - 在 `RuleEngine.get_legal_actions()` 中补齐手牌能力卡的合法行动枚举；
   - 在 `InputStateMachine.gd` 中打通能力卡的点选与目标确定交互；
   - 在 UI 场景 `BoardView.tscn` 中增设【弃牌漩涡】点击放置区与高亮响应。
8. **可选的技术改进或产品优化 (建议 Coordinator 拆单分流)**：
   - **技术改进单 1**：【UI/表现】构建独立的 `VortexZoneView` 物理卡槽表现组件与 `DiscardInspectionDialog`（弃牌堆全量卡牌检视与选择对话框）；
   - **产品优化单 2**：【规则/单人】全面对齐母本第十一章故事模式下的幽灵与木乃伊转换规则（单人故事模式魔像摸牌与牌库交互特化）。

---

## 4. 官方母本第八章 12 位永恒者专属能力卡全景落地方案矩阵

根据《说明书母本》第八章 2 节及第 1-3 节，全部 12 位永恒者专属能力卡分类与技术落地方案整理如下：

| 组别 | 永恒者 | 能力卡名称 | 官方母本规则定义 | 打出目标区域 | 系统现状 | 推荐实现架构与交互方案 |
| :---: | :---: | :---: | :--- | :---: | :---: | :--- |
| **A组** | **A-1 凤凰** | 涅槃 | **关卡 A**：打入关卡板块区，凑齐 3 张 A 组能力奖 1 星（星 6）；<br>**关卡 B~F**：打入弃牌漩涡，立即奖 1 星。 | 关卡A: 关卡槽<br>关卡B~F: 漩涡 | 关卡 A 可用，B~F 缺失 | 关卡 A 维持 `PlayCardCommand(STAGE_ZONE)`；关卡 B~F 移入漩涡并调用 `ObjectiveTracker.award_star()`。 |
| **A组** | **A-2 美人鱼** | 潮汐 | 同上 | 同上 | 同上 | 同上。 |
| **A组** | **A-3 国王** | 统御 | 同上 | 同上 | 同上 | 同上。 |
| **A组** | **A-4 妖精** | 奇迹 | 同上 | 同上 | 同上 | 同上。 |
| **B组** | **B-1 幽灵** | 全知低语 | 揭示全员手牌，本回合内公开交流（**单人模式**：每个魔像牌库各抽 1 张牌入其手牌）。 | 弃牌漩涡 (Vortex) | 完全不可用 | 打入弃牌区：单人故事模式下直接给席位 0,1,2 各自抽 1 张牌；多人模式下触发 `events_hub.hands_revealed` 弹窗。 |
| **B组** | **B-2 骷髅** | 亡者苏生 | 立即恢复 1 个已消耗的心心代币（若全部未消耗则无效果）。 | 弃牌漩涡 (Vortex) | 完全不可用 | 打入弃牌区：直接调用 `state.resources.restore_heart(1)`，派发心心更新事件。 |
| **B组** | **B-3 女巫** | 秘术炼成 | **无需任何数字卡或 R 牌素材，直接免费合成任意一个宝石（除配方 8）并供奉！** | 弃牌漩涡 (Vortex) | 完全不可用 (P0) | 交互流：点击女巫卡 -> 弹出/高亮工坊配方 1~7 -> 点击目标配方 -> 点击顶部未解咒永恒者 -> 提交 `CraftJewelCommand(seat_id, recipe, [], eternal_id, true)`（标记 `is_free = true`）。能力卡打入漩涡，直接制宝并解咒，无素材卡流入河流。 |
| **B组** | **B-4 吸血鬼** | 无 | **母本明确：吸血鬼无能力卡牌**（其专属牌由 6 张高阶数字牌与 2 张万能神鹿 R 牌构成）。 | 无 | 符合规则 | 无需任何能力代码，保持纯牌库机制。 |
| **C组** | **C-1 美杜莎** | 石化逆转 | 从弃牌漩涡中挑选 1 张 R 牌（稀有牌）放回河流奖励区域。打出前可随时检视弃牌区。 | 弃牌漩涡 (Vortex) | 完全不可用 | 交互流：点击美杜莎卡 -> 检视弃牌漩涡中是否有 R 牌（若无则禁止打出或提示无收益） -> 打开检视弹窗选中 1 张 R 牌 -> 确认 -> 美杜莎卡入漩涡，所选 R 牌移入 `river_bonus_deck`。 |
| **C组** | **C-2 米诺陶** | 迷宫置换 | **特例：打出到场地！** 与场上任意已有卡牌交换，米诺陶化为一张万能 R 牌留在场上（原牌回收至手牌；严禁置换第 4 回营地奖励卡）。 | 场地插槽 (Field Slot) | 完全不可用 (被拦截) | 在 `PlacementValidator` 中为米诺陶开设特权：允许点击场上已有卡牌槽位进行置换；结算时原牌回手，米诺陶卡入场并赋予 R 牌属性。 |
| **C组** | **C-3 克拉肯** | 深渊触手 | 从当前生命之河中拿取任意 2 张卡牌加入手牌（若河流仅有 1 张拿 1 张；若河流为空则无法使用）。 | 弃牌漩涡 (Vortex) | 完全不可用 (P0) | 交互流：点击克拉肯卡 -> 检查河流牌数 ≥ 1 -> 高亮河流卡牌供用户点选 2 张（或 1 张） -> 确认 -> 克拉肯卡入漩涡，所选河流牌移入用户手牌。 |
| **C组** | **C-4 木乃伊** | 古墓秘藏 | 从任意玩家（单人模式为任意魔像）牌库中累计抽取 3 张卡牌加入自己手牌。 | 弃牌漩涡 (Vortex) | 完全不可用 | 交互流：打入弃牌区 -> 弹出魔像牌库抽牌选择器（单人模式直接从 3 台魔像牌库顺序/自由抽满 3 张）。 |

---

## 5. 弃牌区（漩涡 Vortex）UI 布局与抽检功能架构设计

### 5.1 牌桌物理布局（契合实体桌游）
根据官方母本实物桌布图示：
- **位置**：放置在 `BottomArea` 中，紧靠 `RiverSection` 右侧（或在 `RiverSection` 与 `HandSection` 之间，设立独立的 `VortexSection`）。
- **常驻视觉呈现**：
  - **漩涡盘面插槽**：带有神秘紫黑色漩涡符文边框的卡槽；
  - **牌堆顶牌预览**：若漩涡非空，展示最顶部一张弃牌的半透明缩略微缩视图；
  - **计数徽章 Badge**：右上角角标展示弃牌总数（例如 `🌀 14`），悬停显示 Tooltip（“弃牌漩涡：当前积存 14 张卡牌，点击检视牌堆”）；
  - **打出高亮**：当手牌选中支持打入弃牌区生效的能力卡（骷髅、女巫、克拉肯、美杜莎、幽灵）时，漩涡槽位泛起青色呼吸光晕，可作为出牌目标直接点击。

### 5.2 弃牌堆检视抽检界面 (DiscardInspectionDialog)
- **触发入口**：
  1. 平时任何时候点击【漩涡卡槽】，即可唤出该检视面板（母本 1-3 节明确规定允许随时检视）；
  2. 发动美杜莎能力卡时，由状态机自动以“选择模式（Selection Mode）”弹出。
- **界面功能契约**：
  - **列表展示**：网格平铺展示当前 `state.vortex_cards` 中的所有卡牌（显示颜色、数字、R 牌标识、所属永恒者专属卡面）；
  - **快速过滤器 Filter**：
    - `全部 (All)`
    - `稀有牌 (Rare Wild R)`（美杜莎快速定位）
    - `按永恒者归属分类`
  - **交互模式**：
    - **只读浏览模式**：仅用于团队查看弃牌情况；
    - **美杜莎选择模式**：仅 R 牌可选，点击某张 R 牌后高亮，右下角【回收至河流奖励区】确认按钮激活。

---

## 6. 修复与分流建议

### 6.1 推荐修复双轨分流方案 (交给 Coordinator 调配)

由于此任务横跨 **核心规则机制 (Core)**、**UI表现/弹窗 (UI)** 以及 **缺陷最小闭环 (Bugfix)**，建议 Coordinator 按照 AGENTS.md 进行双轨分流派发：

1. **主缺陷单 (Task #76 - Bugfixer / Core Dev)**：
   - **目标**：以最小代码改动打通“能力卡可打出到弃牌区”的基础闭环；
   - **具体工作**：
     - 在 `PlayCardCommand` 中增设 `DestinationType.VORTEX`，或者创建轻量 `PlayAbilityCommand`；
     - 在 `RuleEngine.get_legal_actions()` 中加入能力卡打出到弃牌区枚举；
     - 在 `AbilityResolver`（或 `PlayResolver`）中实现女巫免素材制宝、克拉肯捞河流牌、骷髅回心的结算；
     - 允许在现有 UI 上直接点击弃牌区或点击手牌后通过快捷操作确认打出。
2. **伴随技术改进单 (拆解为 TYPE-Tech / TYPE-Feature - UI Dev / Designer)**：
   - **任务 A（UI Dev）**：【牌桌表现】新增 `scenes/board/components/VortexZoneView.tscn`，集成至 `BoardView.tscn`，支持卡牌飞入动效与漩涡计数；
   - **任务 B（UI Dev）**：【交互组件】实现 `DiscardInspectionDialog.tscn`（弃牌堆检视与美杜莎点选抽检弹窗）；
   - **任务 C（Designer / Admin 审批）**：核定幽灵与木乃伊在单人故事模式下的具体抽牌交互表现形式，报 Admin 终审。

### 6.2 防回归自动化测试设计 (QA / Bugfixer)
在 `tests/bugfix/test_bug_76_ability_cards.gd` 中编写靶向断言：
1. `test_witch_ability_craft_without_ingredients()`:
   - 验证手持女巫能力卡，场上有未供奉永恒者，直接选择配方 1 或 3 进行合成；
   - 断言：女巫能力卡进入 `vortex_cards`，目标永恒者解除诅咒，**河流中卡牌数量不变（无素材消耗）**，配方被标记已用。
2. `test_kraken_ability_take_river_cards()`:
   - 河流中有 3 张牌，打出克拉肯能力卡，选定其中 2 张；
   - 断言：克拉肯卡进入 `vortex_cards`，选定的 2 张牌进入玩家手牌，河流剩余 1 张牌。
3. `test_skeleton_ability_restore_heart()`:
   - 消耗 1 心后，打出骷髅能力卡；
   - 断言：骷髅卡进入 `vortex_cards`，心心代币完全恢复。
4. `test_placement_validator_reject_ability_except_minotaur()`:
   - 验证场地无法放置普通能力卡，但米诺陶能力卡可以合法与场上卡牌交换。
