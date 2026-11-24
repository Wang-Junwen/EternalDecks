# 【QA-REPORT】Task #77: 河流区 5 槽位纠偏与 Slot 4 错位叠放 R 牌展示独立质量验收报告

- **测试负责人**：`qa_agent` (独立质量验证专家)
- **提测任务卡片**：Vikunja Task #77 `【河流区 - 河流区槽位展示错误】`
- **提测分支与提交**：`feature/ui-77-river-slots-and-stacked-rare-cards` (Commit `bf915c6`)
- **验收执行环境**：Godot Engine v4.5.1.stable.official.f62fdbde1 (Windows x86_64 Headless)
- **验收结论**：**PASS** (PRD/Admin 验收准则 100% 达成，全量回归测试 100% 通过)

---

## 📋 验收目标对照与结果矩阵

| 序号 | PRD / Admin 验收准则 | QA 独立验证手段与专项用例 | 验证结果 |
| :---: | :--- | :--- | :---: |
| 1 | **河流区槽位严格为 5 个**：彻底纠偏原 6 个卡槽的历史错误，生命之河卡槽数组与容器子节点数严格等于 5。 | `test_qa_77_1_river_slot_count_and_dedicated_reward_slot`<br>`test_river_slot_count_and_special_slot`<br>`test_ui_initialization` | **PASS**<br>(严格为 5 个槽位，历史第 6 槽绝迹) |
| 2 | **最后一格（Slot 4）专属奖励槽防御**：Slot 4 作为 R 牌奖励专用展示槽，普通出牌绝不可拖入落入，状态机高亮绝不波及 Slot 4。 | `test_qa_77_1_river_slot_count_and_dedicated_reward_slot`<br>`test_qa_77_2_input_state_machine_highlight_and_drop_defense` | **PASS**<br>(8 种边界拖拽 100% 拒斥，高亮绝对隔离) |
| 3 | **Slot 4 错位叠放 3 张 R 牌**：当有 3 张 R 时，Slot 4 错位重叠展示 3 张古金 R✦ 卡牌，让玩家一眼看清有 3 张，阶梯偏移清晰可辨。 | `test_qa_77_3_stacked_rare_cards_visual_geometry_and_styling`<br>`test_rare_cards_stacking_in_slot_4` | **PASS**<br>(3张对称阶梯错位 Δ(8, -4)，立体层级分明) |
| 4 | **CardSlot 具备原生叠放与错位能力**：CardSlot 支持通用卡牌堆叠容器挂载，具备自定义偏移步长与居中基准排列能力。 | `test_qa_77_7_card_slot_component_stacking_robustness`<br>`test_card_slot_component_stacking_offsets` | **PASS**<br>(组件原生接口健壮，支持任意步长与张数) |
| 5 | **抽取 R 牌后数量实时递减与底牌暴露**：满溢抽走 R 牌后，Slot 4 叠放数量实时重绘（3张 ➔ 2张 ➔ 1张 ➔ 0张）；抽空后暴露终局底牌。 | `test_qa_77_4_river_overflow_draw_and_dynamic_refresh`<br>`test_rare_cards_decrement_and_game_over_card` | **PASS**<br>(全链路动态重绘顺畅，底牌警示准确) |
| 6 | **河流满溢清空动效绝对隔离**：普通河流 4 张卡牌满溢清空吸入弃牌漩涡时，绝不错误吸走或销毁 Slot 4 的 R 牌奖励。 | `test_qa_77_5_river_clear_animation_isolation_defense` | **PASS**<br>(动效仅收集 Slot 0~3，奖励牌完好无损) |
| 7 | **全量历史自动化防回归**：运行全量套件（Core + UI + Bugfix + QA），历史规则引擎、状态机、UI 对战模拟无任何退化。 | `tests/run_all_tests.gd` (全量调度器) | **PASS**<br>(43 套件 3767 断言 100% 全绿通过) |

---

## 🧪 QA 专属自动化验收套件设计 (`tests/qa/test_qa_bug_77_river_slots_stacking.gd`)

QA 团队依据母本规则、PRD 及 Admin 实机试玩要求，编写并执行了全新的端到端独立验收打压套件：

### 1. [QA-77-1] 河流插槽总数严格为 5 个与 Slot 4 专用奖励槽属性核验
- **槽位数与容器验证**：严格断言 `board.river_slot_nodes.size() == 5` 且 `river_slots_container.get_child_count() == 5`；
- **普通槽位属性**：Slot 0 ~ 3 确认标记为普通河流卡槽 (`is_special_reward_slot == false`, `is_river == true`, `row_index == -1`, `slot_index == 0..3`)，且尺寸严格符合卡槽规范 (`114x158`)；
- **专属奖励槽属性**：Slot 4 确认标记为奖励槽 (`is_special_reward_slot == true`)，初始合法性强制为 `false`；
- **防御性锁定校验**：外部调用 `set_legal(true)` 强行激活时，Slot 4 内部守卫机制坚挺拦截，保持 `is_legal == false`；
- **顶部 Header 标签核验**：`river_count_label.text` 显示 `河流: 0/4 (第5格为奖励)`，容量明确展示为上限 4。

### 2. [QA-77-2] 状态机出牌高亮与拖放交互对 Slot 4 的绝对防御打压
- **恶意拖拽拦截审计**：向 Slot 4 依次投喂单色数字牌、异色牌、A 组能力牌、宝石数据、脏数据字典、非规范字符串、整数及 `null` 载荷，8 种边界输入下 `_can_drop_data()` 统统返回 `false`；
- **全河流容量高亮穿透审计**：
  - 河流 0 张时：进入出牌模式，仅高亮 Slot 0，Slot 4 绝不高亮；
  - 河流 1 张时：高亮 Slot 1，Slot 4 绝不高亮；
  - 河流 2 张时：高亮 Slot 2，Slot 4 绝不高亮；
  - 河流 3 张时：高亮 Slot 3，Slot 4 绝不高亮；
  - 河流 4 张时：普通卡槽已满，打入第 5 张牌触发满溢，高亮限制在 Slot 3，Slot 4 依旧坚挺保持不高亮；
- **异常点击信号打压**：向 Slot 4 直接发射 `slot_clicked(-1, 4, true)` 信号，系统平稳运行，绝不触发非法出牌命令，无任何崩溃。

### 3. [QA-77-3] Slot 4 错位叠放 3 张古金 R✦ 卡牌视觉几何与图层深度核验
- **叠放张数与占位**：验证 `rare_slot.stacked_card_views.size() == 3` 且 `rare_slot.is_occupied() == true`；
- **容器与事件穿透**：验证 `StackRoot` 句柄有效，其 `mouse_filter` 设置为 `IGNORE`；
- **居中基准对称错位数学核算**：
  - 依据设计规范，采用步长 `offset_step = Vector2(8, -4)`，基准居中偏移量为 `-offset_step * (3 - 1) * 0.5 = Vector2(-8, 4)`；
  - 断言 Card 0 坐标为 `Vector2(-8, 4)`；Card 1 坐标为原点 `Vector2(0, 0)`；Card 2 坐标为 `Vector2(8, -4)`；
  - 断言相邻卡牌相对阶梯偏移严格恒定为 `Vector2(8, -4)`；
- **Z-Index 层次感递增**：Card 0 `z_index = 0`，Card 1 `z_index = 1`，Card 2 `z_index = 2`，后牌半遮挡前牌，立体感分明；
- **母本正统 R✦ 尊贵渲染核验**：
  - 3 张叠放卡牌全部为实体 `NumberCardView`，且标记为 `is_rare_wild == true`；
  - 四角与中心大字严格呈现大写 `"R"`，花色图腾呈现星芒 `"✦"`，彻底绝迹数字 `"0"` 与圆点 `"•"`。

### 4. [QA-77-4] 真实河流满溢抽牌、Slot 4 数量实时递减与终局底牌暴露打压
- **连续 4 张打入**：向河流连续打入 4 张测试牌，Slot 0~3 逐个容纳，Header 显示 `4/4`；
- **满溢抽走第 1 张**：抽走 1 张 R 牌，河流普通牌清空，Slot 4 动态重绘为 2 张错位叠放，阶梯偏移自动收敛为对称 `Vector2(-4, 2)` 与 `Vector2(4, -2)`，步长维持 `(8, -4)`；
- **抽走第 2 张**：Slot 4 动态重绘为 1 张，自动居中于原点 `Vector2(0, 0)`；
- **抽走第 3 张（R 牌取空）**：`stacked_card_views` 清空为 0，导向标签提示 `💀 底牌: 终局`，Header 预览警告 `(底牌: 💀游戏结束)`；
- **底牌亦被取空**：导向标签更新为 `✦ 已取尽 ✦`，Header 预览显示 `R牌池已空`。

### 5. [QA-77-5] 动效隔离打压：满溢清空动效严禁误吸/销毁 Slot 4 奖励牌
- 触发 `on_river_bonus_triggered` 生命之河清空动效；
- 验证动效收集器仅收集 Slot 0 ~ 3 的普通河流卡牌送入漩涡 Tween；
- 断言 Slot 4 的 `stacked_card_views` 中的卡牌实例在动效触发前、中、后，绝对不被误加入销毁队列，实例始终有效且保持 3 张。

### 6. [QA-77-6] 50 次连续高速 refresh_all 与超载牌堆边界打压
- **50 次极速往复刷新**：连续调用 50 次 `board.refresh_all()`，验证 `card_holder` 下只能有 1 个 `StackRoot`，`StackRoot` 下只能有 3 个卡牌子节点，零内存泄漏，零孤儿节点残留；
- **超载防御打压**：向 `river_rare_deck` 异常塞入 8 张 R 牌，验证前端 Slot 4 最多依然只叠放展示前 3 张，杜绝无限堆叠导致爆框或卡顿；
- **变异跳跃打压**：在 0 张、2 张、1 张、0 张、3 张之间快速交替变异，Slot 4 重叠渲染平稳准确，零抖动残影。

### 7. [QA-77-7] CardSlot 原生组件叠放接口参数与生命周期深度打压
- 验证 CardSlot 在接收空卡牌数组时的安全处理（不崩溃且重置 `is_occupied`）；
- 验证自定义偏移步长（如 `Vector2(12, -8)`）能被 CardSlot 完美接收与计算；
- 验证 `clear_stacked_card_views()` 彻底释放并置空 `stack_root`。

---

## 📊 自动化测试执行与回归统计

```
=================================================================
【永恒牌 Eternal Decks】自动化测试套件调度器 (Test Suite Runner)
=================================================================
>> 运行全量套件: [Core + UI + Bugfix + QA]

测试总体汇总: 43 套件 | 断言总数: 3767 | 通过: 3767 | 失败: 0
通过率: 100.00%
=================================================================
```

- **全量套件数**：**43** 套件
- **断言总数**：**3767** 个（含 QA 专项 140 个断言）
- **执行结果**：**通过 3767 / 失败 0**
- **通过率**：**100.00%**
- **测试执行耗时**：约 25 秒

---

## 🎯 验收交接建议与流转说明

1. **质量结论**：**PASS**。
   - 彻底解决了原缺陷中“河流区摆了 6 个卡槽”的严重违背桌游母本规范问题；
   - 完美达成了 Admin 要求的“5 个卡槽、最后一格展示 R 牌、3 张错位叠放一眼辨识、数量实时递减”全部验收准则；
   - 补充了组件级防拖拽攻击、状态机出牌高亮隔离、清空动效物理隔离及超载防爆框等多重防御，质量标尺客观达标。
2. **建议流转**：
   - 鉴于本次修改涉及玩家主界面核心区域（生命之河）的槽位布局与卡牌叠放视觉表现，依据规约建议：
   - 请 **Coordinator** 审查代码并移交给 **Admin** 进行实机试玩终审与手感验收。
