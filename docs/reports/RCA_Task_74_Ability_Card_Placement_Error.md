# 【RCA-REPORT】Task #74: [Bug] 能力卡 - 使用方式错误 (违规打入中央场地卡槽)

- **分析人员**：`bug_analyst_agent`
- **缺陷卡片 ID**：#74
- **所属模块**：Core / Rules / UI / Interaction
- **严重级别**：P0 (核心规则阻断)
- **RCA 分类标识**：`BUG_WITH_TECH_IMPROVEMENT`

---

### 1. 缺陷重现路径
1. **启动场景**：关卡 A（Stage A: 自然之星）单人模式或 Pass-and-Play 模式。
2. **前置状态**：
   - 玩家复苏了 A-3 国王（或手牌中抽到/持有国王专属能力卡 `ABILITY_KING`）；
   - 中央场地（山脉/洞穴/营地）存在未放满的空卡槽（例如洞穴降序行已放置 8、6、4，最左空格为第 4 格）。
3. **关键操作时序**：
   - 玩家选中或拖拽手牌中的【国王专属能力卡】；
   - 移向中央场地中层洞穴行的第 4 个卡槽并释放（Drop）。
4. **实际现象与错误堆栈**：
   - 中央场地卡槽闪烁绿色合法高亮，且直接允许能力卡落入；
   - 国王专属能力卡被成功放置在洞穴第 4 格，与数字牌 8、6、4 紧密排在一起；
   - 游戏规则被彻底破坏（能力卡无颜色无数字，却被当作有效场地牌推进了清行进度；关卡 A 的星 6 远古传承共鸣星因能力卡未入关卡区而无法达成）。

---

### 2. 根因深度剖析

#### 官方母本权威铁律：
- **《说明书母本》第六章 6.1 节第 1-1 条**：场地卡牌放置规则仅适用于数字牌、双色牌和稀有卡牌（R牌）。普通能力卡牌没有颜色和有效点数，严禁作为场地牌打入场地三行之中！
- **《说明书母本》第六章 6.1 节第 1-3 条**：使用能力卡牌是将卡牌打出到弃置区域（漩涡）并立即结算效果；消极打出可打入河流（作为占位符不激活效果）。
- **《说明书母本》第八章第 2 节 & 第九章第 1 节第 6 条（远古传承共鸣星）**：
  A 组永恒者能力卡牌（凤凰、美人鱼、国王、妖精）在关卡 A 期间**必须打出到关卡板块区域（Stage Objective Area）**；累计打出 3 张 A 组能力牌后，由关卡板块颁发黄金星星 6！

#### 源码级四大漏洞链路剖析：

1. **核心规则验证器缺少卡牌类型强类型校验 (Core Rules Validation Defect)**：
   - **涉及文件**：`scripts/core/rules/PlacementValidator.gd`（[PlacementValidator.gd#L6-L95](file:///e:/GameStudyProject/EternalDecks/scripts/core/rules/PlacementValidator.gd#L6-L95)）
   - **机理分析**：`PlacementValidator.validate_placement()` 函数对待打出卡牌仅检查了“是否在手牌中”、“行槽边界”、“封门状态”、“最左空槽”、“诅咒禁令”与“相邻互斥”，**完全缺失了卡牌类型的合法性检查**！
   - **为什么能力卡能逃过所有校验**：
     - 在 `GameEngine.gd#L421-L422` 中，能力卡被定义为 `primary_color = CardColor.NONE`，`number_value = 0`；
     - `CurseFilter.validate_field_card` 仅检查诅咒数字（1/2/4/5/6/7/8/9）和颜色（红/蓝/绿/黄/紫），能力卡的 0 和 NONE 完全不触发任何诅咒；
     - `TerrainRule.validate_terrain_rule`：在洞穴（降序）中，左邻牌为 4，能力卡数字为 0，因为 `0 < 4`，算法竟判定为“合法降序”！在营地行无数值限制；在山脉行若是第 1 格也不做升序判断；
     - 相邻互斥：左邻数字 4 与能力卡数字 0 不相等（`0 != 4`）；花色比对时能力卡为 `CardColor.NONE`，`has_color_conflict()` 直接返回 `false`；
     - 最终 `PlacementValidator` 返回 `ValidationResult.success()`，直接将非法打牌裁定为合法！

2. **合法行动生成器误将场地打牌列为合法行动 (RuleEngine Enumeration Defect)**：
   - **涉及文件**：`scripts/core/rules/RuleEngine.gd`（[RuleEngine.gd#L397-L406](file:///e:/GameStudyProject/EternalDecks/scripts/core/rules/RuleEngine.gd#L397-L406)）
   - **机理分析**：`RuleEngine.get_legal_actions()` 枚举手牌时，针对每个空槽调用了 `validate_play_field()`。由于 `PlacementValidator` 的漏洞，生成了合法的 `PlayCardCommand(FIELD, r, slot)`，导致 AI 和玩家控制器均接收到了错误的合法出牌指令。

3. **插槽 UI 控件防御缺失 (CardSlot UI Defense Defect)**：
   - **涉及文件**：`scenes/components/CardSlot.gd`（[CardSlot.gd#L47-L53](file:///e:/GameStudyProject/EternalDecks/scenes/components/CardSlot.gd#L47-L53)）
   - **机理分析**：`CardSlot._can_drop_data()` 仅判断了 `data.get("type") == "card"` 和 `is_legal`。因为上述底层漏洞，该插槽被标记为了 `is_legal = true`，导致卡槽发光并接纳了拖拽落牌。

4. **关卡板块区域 UI 交互与插槽通道全面断裂 (BoardView / ObjectivePanel Defect)**：
   - **涉及文件**：
     - `scripts/interaction/InputStateMachine.gd`（[InputStateMachine.gd#L312-L339](file:///e:/GameStudyProject/EternalDecks/scripts/interaction/InputStateMachine.gd#L312-L339)）
     - `scenes/board/BoardView.tscn`（`RightObjectivePanel`）
     - `scenes/board/BoardView.gd`（[BoardView.gd#L147](file:///e:/GameStudyProject/EternalDecks/scenes/board/BoardView.gd#L147)）
   - **机理分析**：
     - 虽然底层的 `PlayResolver.gd`、`CardZones.gd` 和 `PlayCardCommand.DestinationType.STAGE_ZONE` 已经实现了将卡牌移入 `CardInstance.Zone.STAGE_ZONE` 并记录到 `state.stage_a_abilities_played`；
     - 但在交互层 `InputStateMachine._update_play_mode_highlights()` 中，**只收集了 FIELD 和 RIVER 的槽位，压根没有处理 STAGE_ZONE**；
     - 在表现层 `RightObjectivePanel` 中，只有一个静态文本标签 `AbilitySlotLabel`，**既没有提供物理卡槽（CardSlot/DropZone），也没有实现 `_can_drop_data` / `_drop_data` 拖放接收，更没有在点击模式下提供打入关卡板块的交互入口**；
     - `BoardView.gd` 虽然声明了 `ability_slot_label`，但全代码没有任何一行在状态更新时去刷新该标签的数值（导致永远显示 0/3）。

---

### 3. 改进机会分析 (必填八问)

1. **是否属于真正 Bug**：
   **是**。属于 P0 级核心规则阻断缺陷，直接破坏桌游母本核心玩法。
2. **根本原因**：
   底层 `PlacementValidator` 缺失卡牌类型拦截，交互层 `InputStateMachine` 缺失 `STAGE_ZONE` 高亮与命令路由，表现层 `RightObjectivePanel` 缺失能力卡物理插槽与拖拽接收响应。
3. **是否存在设计层面的缺陷**：
   **是**。此前系统设计中，只在右侧关卡面板中放置了一个无交互能力的纯文本 Label，未按照标准卡槽规格设计关卡板块区（Stage Zone）的落牌交互规范。
4. **是否存在技术架构或代码质量问题**：
   **是**。底层验证逻辑假定“手牌中的牌都有有效数字和颜色”，缺乏针对 `CardType` 的强防御性断言；表现层存在无响应的死节点（Dead Labels）。
5. **是否暴露出现有功能缺口**：
   **是**。关卡 A 收集 3 张 A 组能力牌得星 6 的流程处于“底层有模型、顶层无通道”的断连状态。
6. **是否产生值得考虑的新需求**：
   **是**。关卡板块能力卡收集区域应支持 3 个能力卡物理卡槽槽位展示，并支持卡牌打出时的落牌动效、3 张集齐时的金色共鸣粒子动画。
7. **修复必须完成的工作 (原 Bug 靶向修复)**：
   - 【Core Dev】：在 `scripts/core/rules/PlacementValidator.gd` 中增加卡牌类型前置校验，**严禁任何非数字卡牌（`CardType.ABILITY`、`CardType.ETERNAL_SKILL`、`CardType.GAME_OVER_CARD`）打入场地卡槽**；
   - 【UI Dev】：在 `scenes/board/BoardView.tscn` 的 `RightObjectivePanel` 中，将单纯的 Label 升级为包含可接收拖放的 `AbilitySlot` 区域（实现 `_can_drop_data` 与 `_drop_data`，支持拖拽释放）；
   - 【Interaction Dev】：在 `scripts/interaction/InputStateMachine.gd` 中增加对 `DestinationType.STAGE_ZONE` 的高亮和槽位映射支持，当手牌选定 A 组能力卡时，将关卡板块的 `AbilitySlot` 标记为合法高亮；点击或拖放至该槽位时提交打入关卡区的命令；
   - 【UI Dev】：在 `scenes/board/BoardView.gd` 中接入 `state.stage_a_abilities_played.size()` 的实时刷新与卡牌陈列更新；
   - 【Bugfixer / QA】：在 `tests/bugfix/` 下编写靶向防回归测试 `test_bug_74_ability_card_placement.gd`，断言能力卡打入场地卡槽必定失败，打入关卡板块区正常集星。
8. **可选的技术改进或产品优化 (建议 Coordinator 独立建单)**：
   - 为后续关卡（Stage B~F）的 B 组、C 组能力卡设计通用的弃牌/发动法术悬浮工作台；
   - 增加打出第 3 张能力卡达成星 6 时的全屏胜利星光动效。

---

### 4. 修复与分流建议

- **精准修复建议 (面向 Dev / Bugfixer)**：
  1. **底层规则靶向防御 (`PlacementValidator.gd`)**：
     ```gdscript
     # 在 validate_placement 前置校验中加入：
     if incoming_card.definition.card_type != CardDefinition.CardType.NUMBER \
         and incoming_card.definition.card_type != CardDefinition.CardType.DUAL_COLOR \
         and not incoming_card.is_rare_wild():
         return ValidationResult.failure(
             &"ERR_INVALID_CARD_TYPE",
             "只有数字牌、双色牌或稀有牌可打入场地，能力牌严禁放入场地卡槽！",
             "能力牌请打入关卡板块区或弃置区"
         )
     ```
  2. **状态机出牌高亮与交互 (`InputStateMachine.gd`)**：
     在 `_update_play_mode_highlights()` 中加入：
     ```gdscript
     elif cmd.destination == PlayCardCommand.DestinationType.STAGE_ZONE:
         matching_slots.append({
             "row": -2, # 关卡板块特殊标记
             "slot": 0,
             "is_river": false,
             "is_stage_zone": true
         })
     ```
  3. **右侧关卡板块落牌插槽 (`RightObjectivePanel` & `BoardView.gd`)**：
     - 将关卡面板中的 `AbilitySlotLabel` 区域改造或挂载专用接收器 `StageAbilitySlot`，实现 `_can_drop_data`（仅当选中/拖拽 A 组能力卡且处于关卡 A 时返回 `true`）；
     - 释放时发射或调用 `state_machine.play_card_to_stage_zone(card_id)`；
     - 在 `BoardView.refresh_ui()` 中刷新显示收集数量与放入的卡牌缩略图。

- **防回归测试断言设计**：
  编写 `tests/bugfix/test_bug_74_ability_card_placement.gd`：
  - 测试用例 1：断言国王专属能力卡调用 `PlacementValidator.validate_placement` 打入场地任何一行必定失败并返回 `ERR_INVALID_CARD_TYPE`；
  - 测试用例 2：断言打出 A 组能力卡到 `DestinationType.STAGE_ZONE` 校验成功；
  - 测试用例 3：连续打入 3 张 A 组能力卡到关卡区，断言 `state.stage_a_abilities_played.size() == 3` 且黄金星 6 成功激活。

- **建议下一步流转**：
  - [x] 原 Bug 移入 `03 待开发`，由 Coordinator 分流派发给 Core Dev（规则防御）与 UI Dev（关卡槽位交互）；
  - [x] 由 Coordinator 拆解独立 `TYPE-Feature` 需求（关卡板块专属视觉陈列与动效）并呈报 Admin 决策。
