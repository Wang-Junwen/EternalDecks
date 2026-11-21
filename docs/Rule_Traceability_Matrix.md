# 《永恒牌》（Eternal Decks）规则来源追踪矩阵 (Rule Traceability Matrix)

> **版本**：v2.0 (全量自动化测试 100% 验证通过)  
> **用途**：追踪所有游戏规则的官方来源依据、实现模块及自动化测试覆盖情况，杜绝未经证实的规则臆测。

---

## 一、 规则状态定义
- `VERIFIED`：经 2026 官方规则书（第4版）、官方规则教学（GameNight / Ryan Campbell / Hiroken）明确确认。
- `IMPLEMENTED`：代码模块已完成。
- `TESTED`：对应的单元/集成/全对局模拟自动化测试已 100% 通过。

---

## 二、 规则追踪与测试覆盖表 (25 项全规约闭环)

| 规则编号 | 规则领域 | 规则具体描述 | 官方来源 / 参考依据 | 状态 | 对应代码模块 | 测试用例与套件 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **R-001** | 起始设置 | 单人模式采用“Rise of the Golems”，玩家统筹管理 3 个魔像（Seat 0, 1, 2） | 官方规则书 Solo 章节 / BGG 规则摘要 | `TESTED` | `PlayerState.gd`, `GameState.gd` | `test_turn_and_victory.gd` |
| **R-002** | 初始牌库 | 每个魔像起始牌库由 5 张基础数字牌组成（数值 1~5，颜色涵盖不同基础花色） | 官方规则书 Component List / Solo Setup | `TESTED` | `GameEngine.gd`, `PlayerState.gd` | `test_turn_and_victory.gd` |
| **R-003** | 初始手牌 | 游戏开始时，每个魔像从自身牌库抽取 3 张手牌，手牌上限保持 3 张 | 官方规则书 Turn Structure / Setup | `TESTED` | `PlayerState.gd`, `GameEngine.gd` | `test_turn_and_victory.gd` |
| **R-004** | 场域行结构 | Field 包含 3 行：Top（山脉 Mountain）、Middle（洞窟 Cave）、Bottom（营地 Camp） | 官方 Stage A 剧本卡 / Ryan Campbell Teach | `TESTED` | `FieldState.gd`, `TerrainRule.gd` | `test_field_rules.gd` |
| **R-005** | 最左空位放置 | 卡牌放入场域某一行时，必须且只能放置在当前行最左侧的第一个未占用槽位 | 官方基础规则：Field Placement Constraint | `TESTED` | `PlacementValidator.gd` | `test_field_rules.gd` |
| **R-006** | 相邻互斥铁律 | 场域中新放置卡牌与紧邻其左侧的卡牌，**颜色不可相同，数值亦不可相同** | 官方核心放置机制：No same color, no same number adjacent | `TESTED` | `PlacementValidator.gd` | `test_field_rules.gd` |
| **R-007** | 山脉地形规则 | Top 行（Mountain）要求放置卡牌的数值必须**严格递增**（$Card_{n} > Card_{n-1}$） | 官方 Stage A 地形卡 Mountain 说明 | `TESTED` | `TerrainRule.gd` (Ascending) | `test_field_rules.gd` |
| **R-008** | 洞窟地形规则 | Middle 行（Cave）要求放置卡牌的数值必须**严格递减**（$Card_{n} < Card_{n-1}$） | 官方 Stage A 地形卡 Cave 说明 | `TESTED` | `TerrainRule.gd` (Descending) | `test_field_rules.gd` |
| **R-009** | 营地地形规则 | Bottom 行（Camp）遵循基础通用相邻互斥规则，无额外数值单调性强制要求 | 官方 Stage A 地形卡 Camp 说明 | `TESTED` | `TerrainRule.gd` (Camp) | `test_field_rules.gd` |
| **R-010** | 行填满与唤醒 | 当某一行预设的所有插槽（4 槽）被全部填满时，唤醒该行对应的 Eternal | 官方规则书 Revival Phase | `TESTED` | `ActionResolver.gd`, `EternalState.gd` | `test_eternal_and_curses.gd` |
| **R-011** | 永恒者专属牌组 | 唤醒 Eternal 时，触发填满操作的席位获得该 Eternal 的 8 张专属强力牌并洗入该席位牌库 | 官方规则书 Eternal Deck Acquisition | `TESTED` | `ActionResolver.gd`, `CardZones.gd` | `test_eternal_and_curses.gd` |
| **R-012** | 诅咒激活 | 唤醒 Eternal 时，该 Eternal 携带的 Curse 立即激活，并在未净化前对对应区域/操作生效 | 官方规则书 Curse Trigger | `TESTED` | `CurseFilter.gd`, `RuleEngine.gd` | `test_eternal_and_curses.gd` |
| **R-013** | 凤凰诅咒限制 | A-1 Phoenix（凤凰）诅咒：整个场地区域禁止打出数字 1（`▲ 1 ❌`） | 官方 A-1 Phoenix 诅咒权威条款 | `TESTED` | `CurseFilter.gd` | `test_eternal_and_curses.gd` |
| **R-014** | 宝石配方生成 | 必须在场上有未供奉复苏永恒者时执行 Craft Jewel，消耗手牌入河，限用 1 次 | 官方规则书 Jewel Crafting & 8 Recipes | `TESTED` | `JewelResolver.gd`, `RuleEngine.gd` | `test_river_and_recipes.gd` |
| **R-015** | 宝石供奉解咒 | 生成宝石后直接覆盖复苏区永恒者的诅咒图标，该永恒者诅咒永久解除 | 官方规则书 Appeasing Curses with Jewels | `TESTED` | `JewelResolver.gd`, `EternalState.gd` | `test_eternal_and_curses.gd` |
| **R-016** | 河流泄压机制 | 玩家执行 Play Card 可主动打入河流（River），制宝消耗手牌全部打入河流 | 官方规则书 River of Life Management | `TESTED` | `PlayResolver.gd`, `CardZones.gd` | `test_river_and_recipes.gd` |
| **R-017** | 河流奖励阈值 | 当第 5 张卡牌进入河流时立即触发奖励；若 3 张 R 牌领空后再次触发摸到游戏结束卡则全队告负 | 官方规则书 River Bonus Trigger (5 cards) & End Card | `TESTED` | `ActionResolver.gd` | `test_river_and_recipes.gd` |
| **R-018** | 河流清空与奖赏 | 触发河流奖励时：当前玩家拿走 1 张河流稀有卡（R 牌），随后河流 5 张卡牌移入 Vortex 弃牌区 | 官方规则书 River Sweep & Rare Card Draw | `TESTED` | `ActionResolver.gd`, `CardZones.gd` | `test_river_and_recipes.gd` |
| **R-019** | 心资源与传牌 | 执行 Give a Card 消耗 1 个心（将心从左向右移）；正面朝下传递 1 张手牌 | 官方规则书 Heart Resource & Card Passing | `TESTED` | `GiveResolver.gd`, `GameResources.gd` | `test_give_and_hearts.gd` |
| **R-020** | 心资源恢复 | 初始拥有 3 个双面心心代币；通过中层行第 4 回或骷髅专属能力卡恢复已花费心心 | 官方规则书 Heart Refresh (Cave 4th Lap / Skeleton) | `TESTED` | `GameResources.gd`, `JewelResolver.gd` | `test_give_and_hearts.gd` |
| **R-021** | 回合补牌顺序 | 席位完成法定行动及所有被动触发结算后，从牌库摸牌补足至 3 张（次要魔像补至 2 张） | 官方规则书 End of Turn Hand Replenish | `TESTED` | `TurnLifecycleManager.gd` | `test_turn_and_victory.gd` |
| **R-022** | 席位轮流调度 | 补牌结束后，将行动权顺移至下一个魔像席位（0 -> 1 -> 2 -> 0） | 官方 Solo Golem Sequential Action | `TESTED` | `TurnLifecycleManager.gd` | `test_turn_and_victory.gd` |
| **R-023** | 失败即刻判定 | 轮到某玩家/席位行动时，若该席位在当前手牌与资源下完全无法执行任何法定行动，团队立即判负 | 官方 Defeat Condition: Inability to take a legal action | `TESTED` | `TurnLifecycleManager.gd`, `ObjectiveTracker.gd` | `test_turn_and_victory.gd` |
| **R-024** | 关卡胜利目标 | Stage A 目标为在全场 6 颗星星中收集任意 **4 颗 Star** 立即获胜 | 官方 Stage A: Nature Star Scenario Card | `TESTED` | `ObjectiveTracker.gd` | `test_turn_and_victory.gd` |
| **R-025** | 终局状态锁定 | 一旦触发胜利（4 Star）或判定失败，对局立即锁定，不可再执行任何 Command | 软件工程安全状态机规约 | `TESTED` | `TurnLifecycleManager.gd` | `test_turn_and_victory.gd` |
