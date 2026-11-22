# 《永恒牌》核心玩法与流程深度审计报告 (Deep Gameplay Flaws Audit Report)

> **审计官**: @auditor  
> **审计时间**: 2026-11-22  
> **最高红线纪律**: 唯一真相源必须为 `docs/official_rules/Official_Rulebook_Master_Transcription.md` 与 `docs/coordinator/Project_Milestones_Roadmap.md`。严禁任何暗箱操作、自动做主或将实物退化为文本的敷衍行为！

---

## 一、审计概述与结论

经过对规则书第 4~6 节及代码库的逐行比对排查，目前在核心引擎流程和棋盘 UI 渲染中，发现了 **3 处严重触碰红线的重大设计缺陷** 与 **1 处违背规则的洗牌逻辑**。

**排查结论**：**【FAIL - 首发排查不合格，全案打回修改】**。  
必须由 `@core_dev` 与 `@ui_dev` 紧密协同，限期彻底整改。

---

## 二、重大违规与缺陷详细清单

### 缺陷 1：【严重红线】剥夺玩家复苏永恒者的战术选择权 (暗箱写死)

- **涉及文件**：
  - `scripts/core/engine/ActionResolver.gd`：第 113~127 行 (`_handle_row_completed`)
  - `scripts/core/commands/PlayCardCommand.gd`：第 11~27 行
- **代码实锤**：
  ```gdscript
  # scripts/core/engine/ActionResolver.gd:115-118
  var stack: Array = state.row_eternal_stacks[row_index]
  if not stack.is_empty():
      var et_id: StringName = stack.pop_front() # <--- 致命违规：写死弹出首位神明！
      var et: EternalState = state.get_eternal(et_id)
  ```
- **官方规则基准**：
  - 官方规则书第 348 行（《基础规则 11.jpg》）：
    > **打出该行最后一张卡牌的玩家，可以从该行当前存在的永恒者中，自由选择其想要的任意一个永恒者进行复苏（不强制选最左边那一个！）。**
- **缺陷分析**：
  - 引擎中直接执行 `stack.pop_front()`，自动替玩家决定了复苏哪位永恒者，彻底剥夺了执行者的战术决策权！
  - `PlayCardCommand.gd` 的命令数据结构中完全缺失 `chosen_eternal_id` 字段，导致即使前端让玩家选择，也无法将决策下发给引擎。

---

### 缺陷 2：【严重红线】将实体永恒者牌堆退化为文本 Label 的敷衍行为

- **涉及文件**：
  - `scenes/board/BoardView.gd`：第 414~420 行
  - `scenes/board/BoardView.tscn`：第 270、316、347 行 (`SealBonus0`, `SealBonus1`, `SealBonus2`)
- **代码实锤**：
  ```gdscript
  # scenes/board/BoardView.gd:414-419
  if seal_bonus_0:
      seal_bonus_0.text = "【山脉】%d格槽位 | 圈数: %d/4\n永恒者向右靠齐: %d位 | 奖: 营地卡" % [cap_0, laps_0, rem_0]
  if seal_bonus_1:
      seal_bonus_1.text = "【洞窟】%d格槽位 | 圈数: %d/4\n永恒者向右靠齐: %d位 | 奖: 恢复心心" % [cap_1, laps_1, rem_1]
  if seal_bonus_2:
      seal_bonus_2.text = "【营地】%d格槽位 | 圈数: %d/4\n永恒者向右靠齐: %d位 | 奖: ★黄金星5" % [cap_2, laps_2, rem_2]
  ```
- **官方规则基准**：
  - 官方规则书第 177~180 行与第 202 行（《基础规则 07.jpg》）：
    > 场地卡牌区域（中央三行）：每行左端为场地地形卡插槽，紧接着 4 个卡牌空格插槽，**卡牌空格右侧为 3 位永恒者插槽**，初始放置对应组别的 3 套永恒者牌库（正面朝下沉睡卡牌在顶）。
    > 规则书第 353~356 行（《基础规则 11.jpg》）：
    > 清空卡牌后，如有必要，**未被选择的剩余永恒者将被整体移动到该行最右侧的空格中！**
- **缺陷分析**：
  - UI 场景的三行右侧根本没有构建真实的 3 位永恒者实体插槽与卡牌实体，而是用一个文本 Label（`"永恒者向右靠齐: 3位"`）敷衍展示！
  - 玩家在打满该行时无法看到实体牌，无法点击交互选择；未复苏永恒者也没有真实的向右靠齐物理位移。

---

### 缺陷 3：【严重违背官方规则】专属卡牌垫底后被擅自洗牌

- **涉及文件**：
  - `scripts/core/engine/ActionResolver.gd`：第 139~143 行
- **代码实锤**：
  ```gdscript
  # scripts/core/engine/ActionResolver.gd:139-143
  # 洗牌触发席位的牌库
  var player: PlayerState = state.get_player(triggering_seat)
  if player and not player.draw_pile.is_empty():
      _shuffle_array(player.draw_pile, state.rng) # <--- 致命违规：擅自洗牌！
  ```
- **官方规则基准**：
  - 官方规则书第 350 行（《基础规则 11.jpg》）：
    > **继承 8 张专属卡牌：复苏该永恒者的玩家，拿取所选永恒者牌库底下的 8 张专属卡牌，正面朝下直接放置在该玩家自身牌库的底部（注意：不需要混洗！因为在游戏设置期间已经洗过了）。**
- **缺陷分析**：
  - 代码在将 8 张牌垫入玩家牌库底后，居然擅自调用 `_shuffle_array` 将玩家牌库整体混洗，彻底打乱了玩家原有的手牌管理、牌库记忆与出牌计划，严重破坏核心策略平衡。

---

### 缺陷 4：【暗箱操作隐患】宝石供奉解咒的自动替选逻辑

- **涉及文件**：
  - `scripts/core/engine/resolvers/JewelResolver.gd`：第 29~35 行
  - `scripts/core/commands/CraftJewelCommand.gd`：第 7 行
- **代码实锤**：
  ```gdscript
  # scripts/core/engine/resolvers/JewelResolver.gd:29-35
  # 寻找供奉目标永恒者 (消歧机制: 指定神座优先，否则从左至右自动锁定首个未解咒神明)
  var target_et_id: StringName = &""
  if cmd.target_shrine_slot >= 0 and cmd.target_shrine_slot < state.revival_shrine.size():
      target_et_id = state.revival_shrine[cmd.target_shrine_slot]
  else:
      target_et_id = state.get_first_unpurified_eternal_id() # <--- 暗箱操作：未指定时自动锁定首个
  ```
- **官方规则基准**：
  - 官方规则书第 398~399 行（《基础规则 15.jpg》）：
    > **将其给予顶部复苏区域中任意一个尚未拥有宝石的永恒者。如果场上有多个已复苏但未获宝石的永恒者，由执行玩家自由指定其中任意一个。**
- **排查情况汇总**：
  - **素材卡牌进河**：`CardZones.move_cards(state, cmd.ingredient_card_ids, CardInstance.Zone.RIVER)` 确实真实进河并联动河流检查，此项**合规**。
  - **8 大配方单次使用与置灰**：后端使用 `state.used_recipes` 记录，UI `BoardView.gd` 在 `_refresh_workshop_recipes` 中正确 `disabled` 并降低透明度，此项**合规**。
  - **违规隐患**：当神座中有多个未解咒神明时，若 `target_shrine_slot == -1`，代码默认替玩家自动解除首位神明。命令与交互必须强制要求玩家指定目标神座索引，杜绝默认替代。

---

## 三、整改指令与协同分工

### 1. 给 `@core_dev` 的整改任务指令
1. **重构 `PlayCardCommand.gd`**：
   - 增加 `chosen_eternal_id: StringName = &""` 字段，并在构造函数中支持传入。
2. **重构 `ActionResolver.gd` (`_handle_row_completed`)**：
   - 彻底废除 `stack.pop_front()`！改为依据 `cmd.chosen_eternal_id` 从 `stack` 中精确移除并复苏对应神明。如果 `stack` 仅剩 1 位永恒者可自动选出，但有多位永恒者时必须匹配玩家指定的 `chosen_eternal_id`。
   - 彻底删除 `_shuffle_array(player.draw_pile, state.rng)`！8 张专属卡牌垫底后绝对不允许重新洗牌。
   - 在 `stack` 移除所选永恒者后，正确更新剩余永恒者对齐状态并派发事件。
3. **收紧 `JewelResolver.gd` 校验**：
   - 当神座中存在多个未解咒神明时，若 `cmd.target_shrine_slot` 未提供或不合法，严禁默认自作主张，直接返回 `false` 拒绝非法操作。

### 2. 给 `@ui_dev` 的整改任务指令
1. **重构三行右侧永恒者插槽 (彻底铲除文本敷衍)**：
   - 改造 `BoardView.tscn`：在每行 `Slots` 右侧增加真实的 3 个永恒者实体插槽容器（例如 `EternalSlotsContainer`，各容纳 1 个实体永恒者卡牌/牌堆）。
   - 移除 `seal_bonus_0.text = "永恒者向右靠齐: 3位"` 这类敷衍标签。
   - 使用真实的卡牌视觉（正面朝下沉睡图腾、专属清单及诅咒图标），未复苏的永恒者物理靠右陈列。
2. **打牌复苏交互与靠右对齐动画**：
   - 当玩家选中手牌准备放入该行最后一个开放槽位（触发复苏点）时，高亮该行右侧当前沉睡的永恒者实体牌，引导玩家点击指定想要复苏的永恒者。
   - 触发复苏后，被选中的永恒者平滑翻面升入顶部神座；剩余未复苏永恒者平滑向右靠齐，行卡槽向右拓宽，形成视觉真实的难度递增。
3. **神座供奉宝石交互**：
   - 在合成宝石时，若顶部神座有多个待解咒永恒者，高亮可供奉的神座让玩家点选，将选中的插槽索引填入 `CraftJewelCommand`。

---

## 四、后续复审流程

本报告提交后：
1. 本审计官在群内正式 @core_dev 与 @ui_dev，发出修改通知；
2. 待 @core_dev 与 @ui_dev 修复完毕，并经 @tester 跑通自动化测试亮绿灯后；
3. @auditor 将启动终审全代码与 UI 场景深度核查；确认 100% 毫无死角后，方在群内发布【PASS 终审通过】。

---

## 五、终审复查与合规验收结论（100% 毫无死角）

> **复查时间**: 2026-11-22  
> **复查人**: @auditor (玩法与流程深度审计官)  
> **终审结论**: **【PASS - 终审全量通过，准予合并与交付】**

### 1. 缺陷修复逐项验证实锤

| 序号 | 缺陷项 | 修复实锤代码与架构 | 终审裁定 |
| :--- | :--- | :--- | :--- |
| **1** | **复苏永恒者选择权** | `PlayResolver.gd:46` 填满挂起 `AWAITING_REVIVAL_CHOICE`；`TurnLifecycleManager.gd:66` 暂停回合推进；`ChooseRevivalEternalCommand.gd` 支持自由决策，`ActionResolver.gd:128` 精确移除已选神明，卡槽动态 +1。 | **PASS (合规)** |
| **2** | **永恒者实体牌渲染** | `BoardView.tscn` 挂载 `Eternals0/1/2`；`BoardView.gd:447~479` 动态实例化 `EternalCardView` 实体牌；`BoardView.gd:481~520` 金色候选呼吸流光、点选交互与飞向神殿动画；彻底剔除 Label 文本伪造。 | **PASS (合规)** |
| **3** | **专属卡牌垫底洗牌违规** | `ActionResolver.gd:142~151` 彻底删除 `_shuffle_array`；专属 8 张卡牌原序正面朝下垫入触发玩家牌库底，100% 对齐官方规则《基础规则 11.jpg》。 | **PASS (合规)** |
| **4** | **宝石供奉解咒消歧** | `JewelResolver.gd:18~35` 彻底删除暗箱自动替选；多位未解咒神明在场时必须由玩家显式指定神座索引，否则即刻拦截拒止。 | **PASS (合规)** |

### 2. 自动化回归测试核验
- **运行命令**: `& "D:\Program Files (x86)\Godot\Godot_v4.4.1-stable_win64_console.exe" --headless --script tests/run_all_tests.gd`
- **运行结果**:
  - **测试套件**: 17 套件
  - **断言总数**: 882 个（全部通过，0 失败）
  - **退出码**: 0 (PASS)
- **结论**: 核心状态机模型、物理实体表现层与官方规则母本 100% 严丝合缝，无任何死角与敷衍。

