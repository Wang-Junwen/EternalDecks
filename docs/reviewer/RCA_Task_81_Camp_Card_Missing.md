# Vikunja 任务 #81【[bug] 营地卡-没有获得营地卡】根因分析 (RCA) 报告

### 🔍 【RCA-REPORT】缺陷根因分析报告

- **分析人员**：`bug_analyst_agent`
- **缺陷卡片 ID**：#81
- **所属模块**：Core (规则与结算) / UI (表现层交互与奖励反馈)
- **严重级别**：P1 (主要)
- **RCA 分类标识**：`BUG_WITH_TECH_IMPROVEMENT`

---

#### 1. 缺陷重现路径与现象描述

1. **用户反馈原话**：
   > “第一行的第四轮奖励，并没有获得营地卡，相应的营地功能卡的功能我估计你也没有做”
2. **前置状态**：
   - 处于 Stage A（Nature Star）标准/新手对局中；
   - 第 1 行（山脉）已复苏 3 位永恒者（3 位永恒者已进入复苏神座）；
   - 山脉行已进入第 4 回（`row_laps[0] == 3`，卡槽扩充至 4 格）。
3. **关键操作时序**：
   - 玩家将第 4 张卡牌打入山脉第 4 格，达成山脉第 4 回清行封印（`PlayResolver.resolve` ➔ `complete_and_seal_row(0)` ➔ `_handle_row_completed(0)`）。
4. **实际表现**：
   - 没有任何界面弹窗、系统通知或卡牌入手机制通知玩家获得了“营地奖励卡”；
   - 玩家手牌、关卡区或待出牌区均未出现营地卡；
   - 代码在后台静默将中层洞穴（Row 1）的地形强行变更为营地（`FieldState.TERRAIN_CAMP`）；
   - 玩家无法自主选择将营地卡打出到哪一行，完全感知不到奖励的产生与执行，误以为奖励丢失。

---

#### 2. 根因深度剖析

##### 2.1 规则母本对比与概念核实 (`docs/official_rules/Official_Rulebook_Master_Transcription.md`)
对照母本规则第 177-205 行与第 556-571 行：
1. **场地物理插槽结构**：
   - 上层行（山脉）、中层行（洞穴）、下层行（营地）；
   - 场地右侧设有专用的**【第 4 回奖励区域】**：
     - **上层行右侧**：放置 1 张正面朝上的【营地】奖励场地卡牌；
     - **中层行右侧**：放置 3 个心形恢复标记；
     - **下层行右侧**：放置 1 颗黄金星星标记。
2. **上层行第 4 回奖励法定机制**：
   - 规则母本明文规定：
     > “**上层行第 4 回奖励：营地奖励卡牌**：
     > 立即将放置在该行右端的【营地】奖励卡牌打出到**场地的另外两行之一**！
     > 这将使该被选行**剩余部分的放置规则直接变更为无视条件的“营地”**！
     > 一旦你清空了该被选行，将营地奖励卡牌与该行所有其他打出的卡牌一起移动至弃置区域。”
3. **关于玩家提及的“营地功能卡”概念澄清**：
   - 母本规则中**并不存在名为“营地功能卡”的永恒者专属能力卡（Ability Card）**；能力卡仅归属于凤凰、妖精、骷髅等具体永恒者牌库。
   - 玩家所指的“营地功能卡”，实为**上层行第 4 回奖励的【营地奖励卡（Camp Reward Card）】及其“覆盖指定行规则、在清行后随牌弃置”的特殊功能机制**。

##### 2.2 源码级逻辑与时序漏洞 (`scripts/core/engine/ActionResolver.gd`)
定位到 `scripts/core/engine/ActionResolver.gd` 第 233-240 行：
```gdscript
		# 发放第 4 回封印专属奖励
		match row_index:
			FieldState.ROW_MOUNTAIN:
				# 上层行封印奖励 (BUG-012): 获得【营地场地卡】，将中层洞窟（Row 1）替换为营地，彻底解除严格降序死局
				var old_terrain: StringName = state.field.get_row_terrain(FieldState.ROW_CAVE)
				state.field.set_row_terrain(FieldState.ROW_CAVE, FieldState.TERRAIN_CAMP)
				if events_hub:
					events_hub.terrain_changed.emit(FieldState.ROW_CAVE, FieldState.TERRAIN_CAMP, old_terrain, 0)
```
漏洞剖析：
1. **硬编码强行篡改，剥夺玩家决策权**：
   - 代码未遵循母本中“打出到场地的另外两行之一”的交互决策规则，偷步写死了 `ROW_CAVE`，缺少像永恒者复苏（`AWAITING_REVIVAL_CHOICE`）那样的状态机挂起与玩家选行决策流程（例如缺少 `AWAITING_CAMP_TARGET_ROW_CHOICE`）。
2. **生命周期错误（永久覆写 vs 临时覆盖清行弃置）**：
   - 代码直接调用了 `set_row_terrain(FieldState.ROW_CAVE, FieldState.TERRAIN_CAMP)`，导致该行永久变为营地。而母本明确规定该营地卡仅在当前回生效，“一旦清空了该被选行，营地奖励卡随该行所有卡牌一起移动至弃置区域（漩涡）”，清行后该行应恢复原有地形或进阶牌堆顶牌。
3. **UI 表现层反馈完全静默**：
   - 场地右侧完全没有渲染“第 4 回奖励卡槽”；
   - 触发奖励时没有卡牌飞行动效、横幅提示或对话框提示，导致玩家在视觉上完全无法感知奖励已经触发。

---

#### 3. 改进机会分析 (改进八问)

1. **是否属于真正 Bug**：
   - **是**。上层行第 4 回奖励机制存在逻辑偷步、硬编码、缺少选择决策交互与视觉反馈，且覆写规则生命周期偏离官方桌游母本。
2. **根本原因**：
   - 早期修复 BUG-012 时仅实现了静默自动将中层洞穴替换为营地以打通降序卡死用例，未实现官方母本规定的“玩家自由选行打出营地奖励卡”及“清空该行后营地卡随之弃置复原”的完整状态机与 UI 交互。
3. **是否存在设计层面的缺陷**：
   - **是**。早期设计未对“第 4 回场地奖励的物理槽位与拾取/打出交互”进行完整的状态机建模（缺少待决状态与命令分支）。
4. **是否存在技术架构或代码质量问题**：
   - **是**。直接在 `ActionResolver._handle_row_completed` 中硬编码中层行（Row 1），未通过状态机解耦和命令驱动，违反了整洁架构的事件驱动原则。
5. **是否暴露出现有功能缺口**：
   - **是**。缺少：
     - 场地覆盖效果（Row Terrain Overlay / Modifier）及其随行清空而自动弃置的生命周期管理；
     - 玩家选择营地奖励卡打出目标的决策状态与交互命令（`ChooseCampRewardTargetCommand`）。
6. **是否产生值得考虑的新需求**：
   - **是**。
     - 需求 1：场地右侧增加【第 4 回奖励区】的物理槽位展示（上层营地卡、中层 3 颗心、下层黄金星）；
     - 需求 2：第 4 回清行时营地奖励卡飞出并吸附到目标行的表现层动效与提示横幅。
7. **修复必须完成的工作**：
   - **状态机与核心规则**：
     1. 当山脉行完成第 4 回封印时，若另外两行有尚未封印的行，将状态机置入等待玩家选择目标行的挂起状态（如 `state.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET`），派发 `camp_reward_choice_requested` 信号；
     2. 增加命令 `ChooseCampRewardTargetCommand(seat_id, target_row)`，校验 target_row 为未封印的其他行（通常为 Row 1 洞穴或 Row 2）；
     3. 记录目标行的地形覆盖状态（`terrain_overlay = TERRAIN_CAMP`）；
     4. 在目标行被清空（`complete_and_clear_row`）时，解除营地覆盖，将营地奖励卡移入漩涡弃牌堆（恢复原地形）；
     5. 若另外两行皆已封印，则安全消耗或直接弃置营地奖励卡。
   - **UI 交互与反馈**：
     1. 在收到选行请求时，UI 高亮可放置营地卡的目标行供玩家点击确认；
     2. 弹出简明提示：“已获得【山脉第 4 回奖励：营地卡】！请点击选择一行，将其规则临时变更为自由营地！”。
8. **可选的技术改进或产品优化**：
   - 在 `BoardView` 右侧按照母本 1:1 绘制第 4 回奖励槽与实物卡牌图标（建议由 Coordinator 拆解为 UI 增强任务）。

---

#### 4. 修复与分流建议

- **精准修复建议 (面向 Core Dev / Bugfixer)**：
  - 核心逻辑：在 `GameState.Phase` 增设 `AWAITING_CAMP_REWARD_TARGET` 状态；在 `ActionResolver` 中挂起流程，等待玩家确认后将营地卡覆盖到目标行；在 `FieldState` 增加 `temporary_terrain_overlay` 字典/数组，清行时重置。
  - 表现层：在 `BoardView` 与 `BoardTerrainPresenter` 中响应交互，弹出选行指引。
- **防回归测试断言设计 (Tests)**：
  - 在 `tests/bugfix/test_bug_81_camp_reward_selection.gd` 中：
    1. 断言山脉第 4 回触发后，进入 `AWAITING_CAMP_REWARD_TARGET` 状态；
    2. 执行 `ChooseCampRewardTargetCommand(row=1)`，断言 Row 1 地形规则临时变为 CAMP；
    3. 模拟 Row 1 放置 4 张符合营地（非降序）的卡牌并清空，断言 Row 1 清空后营地卡被移入弃牌堆，Row 1 恢复为原地形（如 CAVE）。
- **建议下一步流转**：
  - [x] 移入 `03 待开发` 由 Coordinator 进行双轨拆解与派发（Core 逻辑修复归 `core_dev_agent` 或 `bugfix_agent`，UI 选行与奖励展示归 `ui_dev_agent`）。
  - [x] 由 Coordinator 视需要向 Admin 呈报交互方案。
