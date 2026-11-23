# 【RCA-REPORT】Task #67: [Bug] 宝石合成 - 多个永恒者时，无法选择永恒者使用宝石

- **分析人员**：`bug_analyst_agent`
- **缺陷卡片 ID**：#67
- **所属模块**：UI / Interaction State Machine
- **严重级别**：P0 (阻断)
- **RCA 分类标识**：`BUG_WITH_TECH_IMPROVEMENT`

---

### 1. 缺陷重现路径
1. **启动场景**：`scenes/main/Main.tscn`，进入关卡对局。
2. **前置状态**：
   - 场地连续清行，复苏神殿区（`st.revival_shrine`）已入驻 $\ge 2$ 位处于 `REVIVED`（诅咒生效中）的永恒者；
   - 当前魔像手牌满足任一宝石配方（如配方 1、配方 2）。
3. **关键操作时序**：
   - 点击右侧操作面板的【制作宝石】按钮（或点击左侧配方槽）；
   - 在手牌中选中所需的素材卡牌；
   - 界面底部提示：“合成失败: 请先在顶部神殿中点击选择要解除诅咒的永恒者！”；
   - 玩家使用鼠标左键点击顶部复苏神殿中任意一位永恒者的神座槽位。
4. **实际现象与错误堆栈**：
   - 鼠标点击顶部神座槽位完全没有任何交互响应与视觉反馈；
   - 状态机内部的 `selected_craft_shrine_slot` 永远保持 `-1`；
   - 玩家无法指定目标永恒者，因而无法点击【确认制作】完成合成，游戏陷入彻底死锁。

---

### 2. 根因深度剖析
- **涉及核心文件**：
  - `scenes/board/RevivalAreaView.gd`（[RevivalAreaView.gd#L72-L133](file:///e:/GameStudyProject/EternalDecks/scenes/board/RevivalAreaView.gd#L72-L133)）
  - `scenes/board/BoardView.gd`（[BoardView.gd#L700-L745](file:///e:/GameStudyProject/EternalDecks/scenes/board/BoardView.gd#L700-L745)）
  - `scripts/interaction/InputStateMachine.gd`（[InputStateMachine.gd#L151-L179](file:///e:/GameStudyProject/EternalDecks/scripts/interaction/InputStateMachine.gd#L151-L179)、[InputStateMachine.gd#L205-L233](file:///e:/GameStudyProject/EternalDecks/scripts/interaction/InputStateMachine.gd#L205-L233)）
  - `docs/designer/Jewel_Crafting_And_Curse_Purge_PRD.md`（第 1.2 节、第 4.2 节）
- **根本原因**：
  1. **神座槽位完全缺失输入事件响应**：
     在 `RevivalAreaView.gd` 的 `_build_shrine_slots()` 中，各神座槽位创建为 `PanelContainer`（`slot_p`），仅连接了 `mouse_entered` 和 `mouse_exited` 用于 Tooltip 悬浮提示。**`slot_p` 完全没有监听 `gui_input` 鼠标点击事件，`RevivalAreaView` 也未定义任何如 `shrine_slot_selected` 的事件信号**。
  2. **UI 到状态机通信链路完全断裂**：
     `InputStateMachine.gd` 中虽然早已实现了 `select_craft_target_eternal(slot_index: int, eternal_id: StringName)` 方法，但在整个主视图 `BoardView.gd` 和协作者 `BoardRevivalCoordinator.gd` 中，**根本没有任何一处代码调用或连接该方法**（全工程此前仅在 QA 自动化测试脚本中手动直调过）。
  3. **单神明硬编码默认兜底掩盖了缺陷**：
     在 `InputStateMachine.gd` 中存在以下逻辑：
     ```gdscript
     if st and st.revival_shrine.size() == 1:
         selected_craft_shrine_slot = 0
         selected_craft_eternal_id = st.revival_shrine[0]
         selected_appease_curse = selected_craft_eternal_id
     ```
     当场上仅有 1 位永恒者时，状态机暗中自动代选了神座 0，无需用户点击神殿即可成功合成；但场上一旦有 $\ge 2$ 位永恒者，该自动兜底失效，强制要求用户点击神殿选择，而神殿的点击链路根本不存在，直接暴露出死锁阻断！

---

### 3. 改进机会分析 (必填八问)
1. **是否属于真正 Bug**：是（P0 级严重阻断缺陷）。
2. **根本原因**：顶部复苏区神座槽位未实现点击事件处理，UI 与状态机之间的目标神座点选通道缺失，多神明时无法选定解咒目标。
3. **是否存在设计层面的缺陷**：是。如 `docs/designer/Jewel_Crafting_And_Curse_Purge_PRD.md` 所述，单神明自动净化与多神明强制选择在交互范式上割裂；且当前缺乏二阶段向导引导。
4. **是否存在技术架构或代码质量问题**：是。状态机有接收接口却无 UI 发送端，组件间契约断裂；通过隐式条件跳过选人掩盖了 UI 输入能力的缺失。
5. **是否暴露出现有功能缺口**：是。神座缺乏点选态、高亮态（Beacon Aura）及与状态机协同的视觉反馈。
6. **是否产生值得考虑的新需求**：是。PRD v1.1.0 规划了“二阶段向导浮层 `CraftingWorkspaceOverlay`”、“不可逆临界点前预提交撤销沙盒”以及宝石飞行动画等大型改进。
7. **修复必须完成的工作 (原 Bug 靶向修复)**：
   - 在 `RevivalAreaView.gd` 中为 `slot_p` 增加 `gui_input` 处理，当在可供奉状态被点击时发射 `shrine_slot_selected(slot_index: int, eternal_id: StringName)` 信号；
   - 在 `BoardView.gd` 中将 `revival_area.shrine_slot_selected` 连接到响应函数，调用 `state_machine.select_craft_target_eternal(slot_index, eternal_id)`；
   - 在 `RevivalAreaView.gd` 中根据 `CRAFT_MODE` 状态高亮未解咒神座，并在选中目标时渲染明确的高亮边框反馈；
   - 在 `tests/bugfix/` 下编写针对多永恒者在场时通过点选神座顺利完成宝石合成的防回归自动化测试。
8. **可选的技术改进或产品优化 (建议 Coordinator 独立建单)**：
   - 依据 PRD v1.1.0 全面落地二阶段向导浮层 `CraftingWorkspaceOverlay`，支持卡牌智能吸附和双色卡声明气泡；
   - 建立预提交不可逆事务回滚机制（Esc / 鼠标右键一键脱离）；
   - 补充多汁感视听动效（宝石飞行动画、神殿光环呼吸与诅咒碎裂冲击波）。

---

### 4. 修复与分流建议
- **精准修复建议 (面向 Bugfixer / UI Dev)**：
  1. **`RevivalAreaView.gd`**：
     - 增加信号 `signal shrine_slot_selected(slot_index: int, eternal_id: StringName)`；
     - 在 `_build_shrine_slots()` 中为 `slot_p` 绑定 `gui_input` 回调，检测 `MouseButton` 左键且 `pressed`；
     - 在 `refresh_view()` 或专门方法中支持传入 `target_slot_index` 显示金色高亮选中边框。
  2. **`BoardView.gd`**：
     - 连接 `revival_area.shrine_slot_selected.connect(_on_shrine_slot_selected)`；
     - 回调中执行 `state_machine.select_craft_target_eternal(slot_index, eternal_id)`；
     - 在 `_update_state_machine_ui()` 中同步更新神殿选中的高亮槽位。
- **防回归测试断言设计**：
  在 `tests/bugfix/test_bug_67_multi_eternal_craft_selection.gd` 中模拟构建拥有 2 位以上 REVIVED 永恒者的状态，通过 UI 信号触发神座选择，断言 `state_machine.selected_craft_shrine_slot` 正确更新，且调用 `confirm_action()` 能成功生成宝石并解除目标永恒者诅咒。
- **建议下一步流转**：
  - [x] 原 Bug 移入 `03 待开发` 由 Bugfixer / UI Dev 直接修复
  - [x] 由 Coordinator 拆解独立 `TYPE-Tech` / `TYPE-Feature` 任务落地 PRD v1.1.0 的二阶段向导与撤销沙盒
