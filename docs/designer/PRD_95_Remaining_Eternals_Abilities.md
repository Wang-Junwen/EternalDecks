# 【PRD #95】其余永恒者能力卡（幽灵/骷髅/木乃伊/A组4卡/吸血鬼）交互流转与说明书逐一核验

> **文档编号**：PRD-95  
> **关联任务**：Vikunja Task #95（承接 Task #76 拆单）  
> **作者**：`designer_agent`（产品与规则设计专家）  
> **母本溯源**：`docs/official_rules/Official_Rulebook_Master_Transcription.md`（基础规则 14.jpg / 16.jpg / 17.jpg / 18.jpg / 单人模式 01.jpg / 附录 A）  
> **目标受众**：Core Dev (`core_dev_agent`)、UI Dev (`ui_dev_agent`)、QA (`qa_agent`)、Coordinator (`coordinator_agent`)

---

## 一、背景与设计目标

Task #76 已建立能力卡多步交互架构（`InputStateMachine.State.ABILITY_TARGET_MODE`）、弃牌区漩涡组件（`VortexSlot`）与漩涡检视弹窗（`VortexInspectDialog`），并打通了 **女巫 / 克拉肯 / 米诺陶 / 美杜莎** 4 张高频能力卡的专属交互。

本 PRD 对标官方桌游说明书母本，对其余全部 **8 位永恒者**（**木乃伊、幽灵、骷髅、凤凰、美人鱼、国王、妖精、吸血鬼**）的能力卡规则与现有代码实现进行逐一核验，补齐底层规则偏差、多步挂起状态机、专属交互流转、UI 视觉反馈及可测验收标准。

### 核心架构原则（延续 Task #76）
1. **即时无目标型**：打入对应区域（漩涡或关卡区）即刻原子结算，提供明确视觉与文案反馈。
2. **多步信息揭示/回合挂起型**：凡涉及**中途翻看未知信息（木乃伊逐张抽牌）**或**回合末延迟结算（多人模式幽灵公开讨论）**的能力卡，必须在 Core 层采用与 `AWAITING_REVIVAL_CHOICE` / `AWAITING_CAMP_REWARD_TARGET` 一致的 **`GameState.Phase` 挂起态 + 专职 `GameCommand`**，确保不可回滚防 SL、回合不提前轮转、且可被自动化测试严格断言。
3. **消极打出通则** `[基础规则14.jpg]`：任何能力卡（含 A 组 4 卡、幽灵、骷髅、木乃伊）均允许作为普通占位牌打入**生命之河 (`RIVER`)**，此时不激活其能力效果；亦允许作为素材用于宝石工坊配方 1（任意 2 张）与配方 2（任意 3 张）。

---

## 二、8 张永恒者能力卡核验总览与差距矩阵

| 编号与名称 | `ability_id` | 官方生效区域 | 官方母本核心规则要点 | 现有代码实现现状与核心差距 | 改造级别 |
| :--- | :--- | :--- | :--- | :--- | :---: |
| **C-4 木乃伊** | `&"ABILITY_MUMMY"` | 弃牌区 (`VORTEX`) | 从任意玩家牌库抽 3 张入手；**抽 1 看 1 再选下一张抽谁的牌库**；总余牌不足 3 张则抽光所有剩余。 | **严重偏差**：`AbilityResolver` 自动优先抽自己再顺移抽满 3 张，完全无选牌库交互，违背“抽 1 看 1 再决策”母本规则。 | **P0 (Core + UI)** |
| **B-1 幽灵** | `&"ABILITY_GHOST"` | 弃牌区 (`VORTEX`) | **多人模式**：揭示全员手牌，公开讨论至回合结束归还；**单人模式**：每个魔像从自身牌库各抽 1 张入手。 | **严重偏差**：`AbilityResolver` 不分模式一律全员抽牌！多人模式缺失手牌揭示讨论挂起态与弹窗；`EternalDatabase` 文案误写为“所有次要魔像”。 | **P0 (Core + UI)** |
| **B-2 骷髅** | `&"ABILITY_SKELETON"` | 弃牌区 (`VORTEX`) | 恢复 1 个已花费的心；若全部心均未消耗，打出无效果。 | **基础可用，缺反馈与事件**：底层调用 `restore_heart(1)` 正确，但未发射 `resources_changed` 事件；满心空放前无预警文案，回心时无专属反馈动效。 | **P1 (Core 轻改 + UI)** |
| **A-1 凤凰**<br>**A-2 美人鱼**<br>**A-3 国王**<br>**A-4 妖精** | `&"ABILITY_PHOENIX"`<br>`&"ABILITY_MERMAID"`<br>`&"ABILITY_KING"`<br>`&"ABILITY_FAIRY"` | 关卡 A：关卡板块区 (`STAGE_ZONE`)<br>关卡 B~F：弃牌区 (`VORTEX`) | 关卡 A 打入关卡区，集齐 3 张获星 6；非关卡 A 打入弃牌区每张触发一次星星奖励。 | **存在规则漏洞与指引缺失**：1) `RuleEngine.validate_play_vortex` 未拦截关卡 A 期间 A 组进漩涡（直接进会白嫖 1 星）；2) `validate_play_stage_zone` 报错文案遗漏“妖精”且未校验关卡 ID；3) 选中 A 组卡时提示文案未引导点击金色【★ 能力牌收集】槽；4) 收集槽未展示已集齐的永恒者名牌。 | **P1 (Core 防呆 + UI)** |
| **B-4 吸血鬼** | `&""` (无) | 无能力卡 | **无专属能力卡**；专属 8 张牌库含 **2 张万能稀有 R 牌**；诅咒禁打紫色牌。 | **核心数据 100% 准确，文案有歧义**：牌库与诅咒完全合规；但 `EternalDatabase.gd` 中 `revival_reward` 误标为 `"★ 1 星"`，易误导玩家。 | **P2 (元数据文案修正)** |

> **官方规则歧义排查结论**：上述 8 位永恒者在 `docs/official_rules/` 中均有明确无歧义的官方原文规定，**无阻塞项需要打标 `ADMIN-待决策`**。

---

## 三、逐卡规则核验与交互流转规范

---

### 3.1 C-4 木乃伊 (`ABILITY_MUMMY` — 法老亡魂引渡)

#### 1. 官方规则母本 `[来源：基础规则18.jpg]`
- **效果**：从任意玩家的牌库中抽取三张卡牌，并将其加入你的手牌。
- **渐进式决策铁律**：抽取并查看第 1 张卡牌后，你可以选择从相同或不同的玩家牌库抽取第 2 张卡牌。第 3 张卡牌也是如此。
- **强制抽满与枯竭边界**：只要玩家的牌库中有足够卡牌，你就**必须抽取完全部三张卡牌**。如果所有玩家的牌库加起来少于三张卡牌，则只抽取剩余数量的卡牌。

#### 2. 现有代码差距
- `AbilityResolver._resolve_mummy_ability()` 直接顺序抽满 3 张，剥夺了玩家选择目标牌库与“抽 1 看 1 再决策”的权利。
- `InputStateMachine` 未对 `ABILITY_MUMMY` 做任何引导，落入直接打入漩涡即刻结束回合的默认分支。
- 单人模式 `BoardHandPresenter` 的魔像面板不支持作为目标点击；多人模式 `PlayerSeatPanel` 在 `is_active_turn == true` 时不支持高亮为可选目标（而木乃伊**允许抽自己牌库**）。

#### 3. 完整状态机与交互步骤

```
[IDLE]
  │ 玩家点击手牌中的【木乃伊能力卡】
  ▼
[PLAY_MODE]
  │ 高亮：右侧紫色【弃牌区 / 漩涡】 + 底部【生命之河】空槽（消极弃置）
  │ (若此时按下 ESC / 右键 / 取消，安全撤销回到 IDLE，手牌不消耗)
  │
  │ 玩家点击或拖拽木乃伊卡至【弃牌区 / 漩涡】
  ▼
执行 PlayCardCommand(seat_id, card_id, DestinationType.VORTEX)
  │
  ├─ 分支 A：全场所有玩家牌库余牌总数 == 0
  │    └─ 卡牌移入 VORTEX ➔ 立即结算（抽 0 张）➔ 反馈提示 ➔ 正常补牌并结束回合
  │
  └─ 分支 B：全场牌库余牌总数 total_decks > 0
       │ 卡牌移入 VORTEX（不可逆！）
       │ Core 进入挂起态：state.phase = GameState.Phase.AWAITING_MUMMY_DRAW
       │ state.pending_mummy_seat = cmd.seat_id
       │ state.pending_mummy_draws_left = mini(3, total_decks)
       │ state.pending_mummy_drawn_cards = []
       │ TurnLifecycleManager 暂停回合末补牌与席位轮转
       ▼
[Phase: AWAITING_MUMMY_DRAW] (循环最多 3 次)
  │ UI 锁定其他常规操作（出牌/制宝/传牌/取消按钮禁用）
  │ 高亮所有 draw_pile.size() > 0 的玩家/魔像席位（含当前行动玩家自身！）
  │ 提示：“🏺【木乃伊·法老亡魂引渡】请点击任意有余牌的玩家/魔像抽取第 X/N 张牌（已抽牌将直接加入你的手牌）”
  │
  │ 玩家点击某合法席位 target_seat_id
  ▼
执行 MummyDrawStepCommand(seat_id, target_seat_id)
  │ 1. 从 target_seat_id.draw_pile[0] 移入 pending_mummy_seat 手牌
  │ 2. pending_mummy_drawn_cards.append(drawn_card_id)
  │ 3. pending_mummy_draws_left -= 1
  │ 4. 发射事件 mummy_card_drawn(seat_id, target_seat_id, drawn_card_id, remaining_draws)
  │ 5. UI 立刻刷新当前玩家手牌区，玩家清晰看到刚抽到的卡牌（带短暂金光描边高亮）
  │
  ├─ 若 pending_mummy_draws_left > 0 且全场仍有余牌：继续停留 AWAITING_MUMMY_DRAW，刷新高亮目标
  └─ 若 pending_mummy_draws_left == 0 或全场牌库已空：
       │ Core 清理挂起态字段，恢复 state.phase = GameState.Phase.NORMAL
       │ TurnLifecycleManager 继续执行：
       │   步骤 5: _replenish_hand(current_seat_id)（注：此时手牌通常已 >= 3，不额外摸牌也不弃牌）
       │   步骤 6~7: 轮转至下一席位并 start_turn()
       ▼
[下一回合 IDLE]
```

#### 4. 合法目标高亮规则
- **单人模式 (`SOLO_GOLEMS`)**：在 `solo_golems_tray` 中，对所有 `draw_pile.size() > 0` 的魔像面板（包括当前行动魔像本身！）施加**琥珀金脉冲边框** + 顶部浮动指针 `▼ 点击抽牌 (牌库余 X)`；对 `draw_pile.size() == 0` 的魔像面板置灰显示 `(牌库已空)` 且不可点击。
- **多人模式 (`PASS_AND_PLAY`)**：在左右两翼的 `PlayerSeatPanel` 中，对所有 `draw_pile.size() > 0` 的席位面板（**必须包含当前回合玩家自身的席位面板**！）施加目标高亮与指针 `▼ 抽取 1 张 (余 X)`；牌库为空的席位不高亮，点击给出警告提示。

#### 5. 取消 / 回退逻辑
- **打入漩涡前（`PLAY_MODE`）**：允许通过 ESC / 右键 / 取消按钮自由取消。
- **打入漩涡后（`AWAITING_MUMMY_DRAW`）**：**严禁取消或撤销！**（木乃伊卡已生效进入弃牌堆，且玩家一旦抽看牌库顶即获得未知信息，必须遵守官方“只要牌库有牌就必须抽满 3 张”铁律）。点击取消/ESC 提示：`【木乃伊抽牌锁定】亡魂引渡已开启，请完成剩余 X 次抽牌，不可撤销！`

#### 6. UI 视觉反馈与文本提示
- **选中手牌时**：
  - 若全场牌库总余牌 > 0：`已选中能力卡【法老亡魂引渡】，打入右侧紫色弃牌区后，可逐张选择从任意玩家牌库抽取共 3 张牌（抽 1 看 1 再选下 1 张）。`
  - 若全场牌库总余牌 == 0：`【注意】当前所有玩家牌库均已耗尽，打入弃牌区将无法抽到任何卡牌（可作为空过打出或打入河流）。`
- **每抽 1 张时**：右侧规则栏播报：`🏺 已从【%s】牌库抽得【%s】加入手牌！还需继续选择抽取 %d 张。`
- **全部抽完时**：播报：`🏺 木乃伊【法老亡魂引渡】完成：共抽取 %d 张卡牌加入手牌！`

#### 7. 边界情况处理
1. **抽空某席位牌库**：第 1 次抽完席位 B 的最后 1 张牌后，第 2 次高亮必须实时移除席位 B，防止点击空牌库。
2. **全场总余牌 < 3（例如仅剩 1 张或 2 张）**：`pending_mummy_draws_left` 初始化为 `mini(3, total_decks)`，抽完所有剩余牌后自动正常结束挂起态与回合。
3. **全场总余牌 == 0**：不进入 `AWAITING_MUMMY_DRAW`，卡牌直接进漩涡并正常结束回合。
4. **手牌超上限（如原本 2 张，抽 3 张变 5 张）**：严格遵守 `[基础规则16.jpg]`，回合结束时不摸牌也不弃牌，手牌渲染器（`BoardHandPresenter`）自动压缩卡牌间距完整展示。
5. **向后兼容旧自动化测试**：若外部测试直接提交携带 `ability_target_seat_ids`（非空）的 `PlayCardCommand`，`AbilityResolver` 可按 `ability_target_seat_ids` 一次性抽取完毕（兼容旧单测），仅当 `ability_target_seat_ids` 为空时进入 `AWAITING_MUMMY_DRAW` 交互挂起态！

---

### 3.2 B-1 幽灵 (`ABILITY_GHOST` — 摄魂洞察)

#### 1. 官方规则母本
- **多人合作模式** `[来源：基础规则18.jpg]`：
  - 揭示每位玩家手中的所有卡牌。
  - 直到当前回合结束，玩家们可以公开讨论这些卡牌。
  - 当前回合结束时，将揭示的卡牌归还至各自玩家手中。
- **单人探索模式（魔像崛起）** `[来源：单人模式01.jpg]`：
  - 图标规则转换：幽灵能力卡在单人模式中转换为 **“从每个魔像的牌库中各抽取一张卡牌加入其手牌”**（不再是揭示全员手牌，因单人模式本就全明牌）。

#### 2. 现有代码差距
- `AbilityResolver._resolve_ghost_ability()` 未区分 `state.game_mode`，在多人模式下也错误地给所有玩家各抽了 1 张牌！
- 多人模式完全缺失全员手牌揭示弹窗（`GhostRevealDialog`）与回合暂停确认机制（若不挂起，`TurnLifecycleManager` 会立刻切到下一位玩家并弹出传屏遮罩）。
- `EternalDatabase.gd` 第 238 行文案写成了“单人模式下所有**次要**魔像各免费抽 1 张牌”，与母本“**每个魔像**”不符，需更正为“单人模式下所有魔像各免费抽 1 张牌”。

#### 3. 完整状态机与交互步骤

##### 分支 A：单人模式 (`GameState.GameMode.SOLO_GOLEMS`)
1. 选中幽灵卡 ➔ 高亮右侧紫色【弃牌区 / 漩涡】与底部【生命之河】空槽。
2. 提示：`已选中能力卡【摄魂洞察】（单人模式）：打入弃牌区，所有魔像将从各自牌库免费抽取 1 张牌！`
3. 点击/拖拽打入漩涡 ➔ `AbilityResolver` 即时为所有 `draw_pile` 非空的魔像各抽 1 张入手牌 ➔ 发射 `ghost_solo_draw_resolved(drawn_map)` ➔ 反馈文案：`👻 幽灵【摄魂洞察】生效：魔像 α(+1)、β(+1)、γ(+1) 各免费抽取 1 张手牌！`（若某魔像牌库为空则标注 `牌库已空`）➔ 正常执行回合末补牌与轮转。

##### 分支 B：多人合作模式 (`GameState.GameMode.PASS_AND_PLAY`)
```
[PLAY_MODE] 选中幽灵卡
  │ 提示：“已选中能力卡【摄魂洞察】：打入弃牌区后将公开展示全员手牌，供大家自由讨论至本回合结束！”
  │ 玩家点击/拖拽打入【弃牌区 / 漩涡】
  ▼
执行 PlayCardCommand(seat_id, card_id, DestinationType.VORTEX)
  │ 1. 幽灵卡移入 VORTEX（绝不给任何玩家抽牌！）
  │ 2. Core 进入挂起态：state.phase = GameState.Phase.AWAITING_GHOST_DISCUSSION
  │    state.pending_ghost_seat = cmd.seat_id
  │ 3. 发射事件 ghost_hands_revealed(seat_id)
  │ 4. TurnLifecycleManager 暂停回合末补牌与席位轮转
  ▼
[Phase: AWAITING_GHOST_DISCUSSION]
  │ UI 自动弹出全屏居中模态视窗【GhostRevealDialog：幽灵·摄魂洞察 — 全员手牌公开讨论】
  │   - 顶部说明：“全员手牌已揭示！请队友们围观讨论后续战术，讨论完毕后点击下方按钮归还手牌并结束本回合。”
  │   - 主体区：按席位顺序分组明牌展示每位玩家当前持有的全部手牌（复现标准 NumberCardView / AbilityCardView，支持悬浮看详情，不可打出）
  │   - 底部唯一主按钮：【结束讨论 · 归还手牌并结束回合】
  │   - 严禁通过点击遮罩外部或 ESC 意外误关（防止还没看完就结束回合）
  │
  │ 玩家点击【结束讨论 · 归还手牌并结束回合】
  ▼
执行 EndGhostDiscussionCommand(seat_id)
  │ 1. Core 清理 pending_ghost_seat，恢复 state.phase = GameState.Phase.NORMAL
  │ 2. TurnLifecycleManager 正常执行当前行动玩家的补牌（补至 3 张）与回合轮转
  │ 3. 弹出下一位玩家的传屏交接遮罩（TurnHandoverOverlay），全员手牌恢复各自保密状态
  ▼
[下一回合 IDLE]
```

#### 4. 取消 / 回退逻辑
- **打入漩涡前**：允许自由取消。
- **打入漩涡后**：单人模式即时生效不可撤销；多人模式进入 `AWAITING_GHOST_DISCUSSION` 后**不可撤销**（全员手牌已暴露，必须点击【结束讨论】完成本回合）。

#### 5. 边界情况处理
1. **单人模式部分或全部魔像牌库为空**：仅对有余牌的魔像抽牌，空牌库魔像跳过不报错；若 3 台魔像牌库全空，仍允许打入漩涡（抽 0 张）并提示 `👻 幽灵【摄魂洞察】已生效，但所有魔像牌库均已枯竭，未抽到新牌。`
2. **多人模式某玩家手牌为空（0 张）**：`GhostRevealDialog` 中该玩家栏位清晰展示“（当前无手牌）”，不崩溃。
3. **多人模式幽灵打出后，打出者自身剩余手牌**：幽灵卡已进入弃牌堆，因此 `GhostRevealDialog` 中展示的是打出者**剩余的真实手牌**与其他玩家的当前手牌；讨论结束后，才由 `TurnLifecycleManager` 为打出者补牌至 3 张（符合母本“当前回合结束时归还手牌 -> 补充手牌并结束回合”时序）。

---

### 3.3 B-2 骷髅 (`ABILITY_SKELETON` — 亡者复苏之骨)

#### 1. 官方规则母本 `[来源：基础规则18.jpg]`
- **效果**：恢复 1 个已花费的心（将其从右向左移动）。
- **满心边界**：如果全部心均未消耗（全在左侧），打出这张能力卡牌不会产生任何效果。

#### 2. 现有代码差距
- 底层 `state.resources.restore_heart(1)` 数值计算准确。
- **差距**：
  1. `AbilityResolver` 恢复心心后未触发 `resources_changed` 事件（需经由 `EventQueue` 或直接由 `ActionResolver` 在事务内发射，确保事件驱动架构一致）。
  2. 满心（`spent_hearts == 0`）时，选中骷髅卡无任何空放预警提示；恢复心心后无专属成功播报与心心槽位动效反馈。

#### 3. 完整状态机与交互步骤
1. `[IDLE] -> [PLAY_MODE]`：玩家点击手牌中的骷髅能力卡。
   - 高亮：右侧紫色【弃牌区 / 漩涡】 + 底部【生命之河】空槽。
   - 动态提示文案：
     - 若 `state.resources.spent_hearts > 0`：`已选中能力卡【亡者复苏之骨】，点击右侧紫色弃牌区可立即恢复 1 颗已消耗的心心（当前可用 %d/%d）。`
     - 若 `state.resources.spent_hearts == 0`：`【满心提示】当前心心已满（%d/%d），将【亡者复苏之骨】打入弃牌区不会产生恢复效果（仍可空放消耗回合，或打入河流占位）。`（以警示色显示）
2. 玩家点击/拖拽打入【弃牌区 / 漩涡】 ➔ 执行 `PlayCardCommand(seat_id, card_id, DestinationType.VORTEX)`：
   - 骷髅卡移入 `VORTEX`。
   - 调用 `var restored: int = state.resources.restore_heart(1)`。
   - 若 `restored > 0`：推送事件触发 `resources_changed`，UI 播报 `💀 骷髅【亡者复苏之骨】生效：成功恢复 1 颗心心！（当前可用 %d/%d）`，并对恢复的心心代币播放一次缩放脉冲动效。
   - 若 `restored == 0`：UI 播报 `💀 骷髅【亡者复苏之骨】已打入弃牌区（心心已满，未产生恢复效果）。`
3. 正常补牌并轮转回合。

#### 4. 取消 / 回退与边界情况
- 打入漩涡前可自由取消；打入后即时生效不可撤销。
- 兼容不同难度下的心心上限（如进阶难度初始 2 心 / 最大 2 心或 3 心，`GameResources.refresh_heart` 已按 `max_hearts` 与 `spent_hearts` 双重钳位，绝不溢出）。

---

### 3.4 A 组 4 张永恒者能力卡（A-1 凤凰 / A-2 美人鱼 / A-3 国王 / A-4 妖精）

#### 1. 官方规则母本 `[来源：基础规则14.jpg / 17.jpg / 18.jpg]`
- **在关卡 A (`STAGE_A_NATURE_STAR`) 中**：
  - A 组永恒者能力卡牌**会被打出到关卡板块区域 (`STAGE_ZONE`)**，而不是弃置区域！
  - 在**打出第 3 张 A 组永恒者能力卡牌后，立即获得 1 颗黄金星星（星 6：远古传承共鸣星）**。
- **在其他关卡中（关卡 B~F）**：
  - 不打入关卡区，也不靠集齐 3 张得星；改为**打入弃置区域 (`VORTEX`)**，每打出一张便**立即获得一次星星奖励**。
- **消极打出**：任何关卡均允许打入生命之河 (`RIVER`)，不激活效果。

#### 2. 现有代码差距与缺陷
1. **核心规则漏洞（必须修复）**：`RuleEngine.validate_play_vortex()` 未拒绝关卡 A 期间将 A 组能力卡打入 `VORTEX`！若通过命令直接传入，会走到 `AbilityResolver` 第 67 行直接白嫖 `gain_star(1)`。
2. **校验文案与关卡守卫缺陷**：`RuleEngine.validate_play_stage_zone()` 未校验 `state.stage_id == &"STAGE_A_NATURE_STAR"`，且报错提示文案只写了“凤凰、美人鱼、国王”，**遗漏了 A-4 妖精**！
3. **UI 指引文案缺失**：`InputStateMachine._update_play_mode_highlights()` 未对 `has_stage_zone` 做专属分支提示，选中 A 组能力卡时仍显示普通数字卡的“青色光晕槽位”文案。
4. **已收集卡牌可视化不足**：`StageAbilitySlot` 仅显示 `1/3` 进度条，未展示已打入的 A 组永恒者名称标签（如 `已集结: 凤凰、美人鱼`），且打入第 1/2/3 张时缺少明确的进度播报文案。

#### 3. 完整状态机与交互步骤（关卡 A）
1. `[IDLE] -> [PLAY_MODE]`：玩家点击手牌中的任意一张 A 组能力卡（凤凰/美人鱼/国王/妖精）。
   - **合法高亮**：
     - 右侧金色【★ 能力牌收集】槽位（`StageAbilitySlot`）亮起金色呼吸脉冲（支持点击或拖拽投入）。
     - 底部【生命之河】空槽亮起（允许消极打出）。
     - 右侧紫色【弃牌区 / 漩涡】（`VortexSlot`）**不高亮**（关卡 A 严禁 A 组打入漩涡）。
   - **指引文案**：`已选中 A 组能力卡【%s】，点击或拖拽至右侧金色【★ 能力牌收集】槽位（当前进度 %d/3，集齐 3 张获星 6）！`
2. 玩家点击/拖拽至【★ 能力牌收集】槽位 ➔ 执行 `PlayCardCommand(seat_id, card_id, DestinationType.STAGE_ZONE)`：
   - 卡牌移入 `CardInstance.Zone.STAGE_ZONE`（记入 `state.stage_a_abilities_played`）。
   - `ObjectiveTracker.evaluate_stars()` 检查 `stage_a_abilities_played.size() >= 3`：
     - 第 1 / 2 张：播报 `✦ 【%s】已供奉至关卡板块区！（A 组能力卡收集进度：%d/3）`
     - 第 3 张：触发星 6 达成！星轨第 N 颗星播放 `CardAnimator.pop_star` 爆发动效，播报 `★ 远古传承共鸣达成！集齐 3 张 A 组能力卡，获得【黄金星 6】！`（若因此凑齐 4 颗星，立即触发胜利判定，胜利优先！）。
3. `StageAbilitySlot` 刷新进度条与已集结卡名徽章（如 `已集结: 凤凰 · 美人鱼`）。

#### 4. 边界情况处理
1. **关卡 A 强行提交 `DestinationType.VORTEX`**：`RuleEngine.validate_play_vortex()` 必须返回失败 `ERR_STAGE_A_MUST_USE_STAGE_ZONE`。
2. **非关卡 A 提交 `DestinationType.STAGE_ZONE`**：`RuleEngine.validate_play_stage_zone()` 必须返回失败 `ERR_STAGE_ZONE_ONLY_STAGE_A`。
3. **第 4 张 A 组卡极端测试场景**：若自定义局中打出第 4 张 A 组卡至 `STAGE_ZONE`，允许合法打入，`ObjectiveTracker` 幂等不重复颁发星 6。
4. **其中 1 张 A 组卡已进河流/弃牌堆**：剩余 A 组卡仍可正常打入 `STAGE_ZONE`（消耗行动），UI 进度条按实际数量显示（如 `2/3`）。

---

### 3.5 B-4 吸血鬼 (`ET_VAMPIRE` — 猩红暗夜伯爵)

#### 1. 官方规则母本 `[来源：基础规则18.jpg / 附录 A]`
- **专属能力卡**：**无能力卡牌**。
- **专属 8 张牌库**：`蓝1, 蓝3, 红3, 红3, 绿5, 黄8, 万能稀有卡(R), 万能稀有卡(R)`（全游戏唯一自带 **2 张万能神鹿 R 牌** 的永恒者）。
- **诅咒**：`[紫] X` —— 紫色卡牌不能被打出到场地上。

#### 2. 现有代码核验与修正点
- `GameEngine.ETERNAL_DECK_SPECS[&"ET_VAMPIRE"]` 与 `EternalDatabase.gd` 中 8 张牌库构成、诅咒 `forbidden_colors: [PURPLE]`、`ability_id: &""` **100% 符合官方母本**。
- **需修正 1 处元数据文案**：
  - `EternalDatabase.gd` 第 334 行 `"revival_reward": "★ 1 星"` ➔ 修正为 `"💎 双R牌库"`（避免玩家悬停吸血鬼卡牌时误以为复苏吸血鬼直接给 1 颗星）。
- **交互确认**：
  - 吸血鬼无专属能力卡，因此不涉及 `VORTEX` / `STAGE_ZONE` 能力卡交互。
  - 其牌库产出的 2 张万能 R 牌完全遵循标准 R 牌规则（无视地形与相邻限制、受女巫诅咒禁令限制、宝石配方万能通配、进入弃牌堆后可被美杜莎回收至河流奖励区）。

---

## 四、Core Dev 数据模型与引擎契约

### 4.1 `GameState.gd` 扩展契约

```gdscript
# 新增两个核心挂起态枚举值（保留原有枚举顺序）
enum Phase {
	NORMAL,
	AWAITING_REVIVAL_CHOICE,
	AWAITING_CAMP_REWARD_TARGET,
	AWAITING_MUMMY_DRAW,        # 新增：木乃伊逐张选库抽牌挂起态
	AWAITING_GHOST_DISCUSSION   # 新增：多人模式幽灵全员手牌公开讨论挂起态
}

# 新增挂起态上下文变量（必须在 _init() 与 ActionTransaction 快照序列化/反序列化中完整支持！）
var pending_mummy_seat: int = -1
var pending_mummy_draws_left: int = 0
var pending_mummy_drawn_cards: Array[int] = []
var pending_ghost_seat: int = -1
```

### 4.2 新增专职 `GameCommand` 子类

1. **`scripts/core/commands/MummyDrawStepCommand.gd`** (`class_name MummyDrawStepCommand extends GameCommand`)
   - 在 `GameCommand.ActionType` 中新增 `MUMMY_DRAW_STEP`。
   - 字段：
     - `seat_id: int`（继承自 `GameCommand`，必须等于 `state.pending_mummy_seat`）
     - `target_seat_id: int`（要从中抽牌的目标玩家/魔像席位 ID，允许等于 `seat_id` 自身）
   - 构造函数：`_init(p_seat_id: int = -1, p_target_seat_id: int = -1)`

2. **`scripts/core/commands/EndGhostDiscussionCommand.gd`** (`class_name EndGhostDiscussionCommand extends GameCommand`)
   - 在 `GameCommand.ActionType` 中新增 `END_GHOST_DISCUSSION`。
   - 字段：
     - `seat_id: int`（继承自 `GameCommand`，必须等于 `state.pending_ghost_seat`）
   - 构造函数：`_init(p_seat_id: int = -1)`

### 4.3 `GameEvents.gd` 新增信号契约

```gdscript
# 木乃伊能力卡事件
signal mummy_draw_started(seat_id: int, total_draws: int)
signal mummy_card_drawn(seat_id: int, target_seat_id: int, card_instance_id: int, remaining_draws: int)

# 幽灵能力卡事件
signal ghost_hands_revealed(seat_id: int)                          # 多人模式：触发全员手牌公开弹窗
signal ghost_solo_draw_resolved(seat_id: int, drawn_by_seat: Dictionary) # 单人模式：{seat_id: card_id 或 -1}

# 骷髅能力卡事件（复用现有 resources_changed）
# AbilityResolver 恢复心心后须推送事件，由 ActionResolver 发射 resources_changed
```

### 4.4 `RuleEngine.gd` 校验契约

1. **`validate_play_stage_zone()`**：
   - 新增关卡守卫：若 `state.stage_id != &"STAGE_A_NATURE_STAR"`，返回失败 `&"ERR_STAGE_ZONE_ONLY_STAGE_A"`。
   - 修正提示文案：`"仅凤凰、美人鱼、国王、妖精专属能力牌可在关卡 A 打入关卡区集星"`。
2. **`validate_play_vortex()`**：
   - 新增 A 组防呆守卫：若 `inst.definition.eternal_group == &"A" and state.stage_id == &"STAGE_A_NATURE_STAR"`，返回失败 `&"ERR_STAGE_A_MUST_USE_STAGE_ZONE"`（`"关卡 A 期间，A 组能力卡必须打入关卡板块区集星，不可打入弃牌区"`）。
3. **`validate_mummy_draw_step(state, cmd)`**：
   - 必须处于 `Phase.AWAITING_MUMMY_DRAW`（否则 `&"ERR_NOT_IN_MUMMY_DRAW_PHASE"`）；
   - `cmd.seat_id` 必须匹配 `state.pending_mummy_seat`（否则 `&"ERR_WRONG_SEAT"`）；
   - `target_player` 必须存在且 `not target_player.draw_pile.is_empty()`（否则 `&"ERR_TARGET_DECK_EMPTY"`）。
4. **`validate_end_ghost_discussion(state, cmd)`**：
   - 必须处于 `Phase.AWAITING_GHOST_DISCUSSION`（否则 `&"ERR_NOT_IN_GHOST_DISCUSSION_PHASE"`）；
   - `cmd.seat_id` 必须匹配 `state.pending_ghost_seat`（否则 `&"ERR_WRONG_SEAT"`）。
5. **`get_legal_actions(state, seat_id)`**：
   - 处于 `AWAITING_MUMMY_DRAW` 时，仅返回所有 `draw_pile` 非空席位对应的 `MummyDrawStepCommand` 列表。
   - 处于 `AWAITING_GHOST_DISCUSSION` 时，仅返回 `[EndGhostDiscussionCommand.new(state.pending_ghost_seat)]`。

### 4.5 `AbilityResolver.gd` 与 `TurnLifecycleManager.gd` 结算契约

1. **木乃伊 (`_resolve_mummy_ability`)**：
   - 若 `not cmd.ability_target_seat_ids.is_empty()`：保持兼容模式，按传入序列一次性抽完（最多 3 张），不进入挂起态。
   - 若 `cmd.ability_target_seat_ids.is_empty()`：计算全场所有玩家牌库余牌总数 `total_decks`。
     - `total_decks == 0`：直接返回 `true`（抽 0 张）。
     - `total_decks > 0`：设置 `state.phase = GameState.Phase.AWAITING_MUMMY_DRAW`，`pending_mummy_seat = cmd.seat_id`，`pending_mummy_draws_left = mini(3, total_decks)`，`pending_mummy_drawn_cards = []`，推送级联事件 `mummy_draw_started`。
2. **幽灵 (`_resolve_ghost_ability`)**：
   - 若 `state.game_mode == GameState.GameMode.SOLO_GOLEMS`：遍历 `state.players`，牌库非空者各从 `draw_pile[0]` 抽 1 张加入自身手牌，记录 `drawn_by_seat` 并推送 `ghost_solo_draw_resolved`。
   - 若 `state.game_mode == GameState.GameMode.PASS_AND_PLAY`：**绝不抽牌！**设置 `state.phase = GameState.Phase.AWAITING_GHOST_DISCUSSION`，`pending_ghost_seat = cmd.seat_id`，推送 `ghost_hands_revealed`。
3. **骷髅 (`ABILITY_SKELETON`)**：
   - 调用 `var restored := state.resources.restore_heart(1)`，若 `restored > 0`，通过 `EventQueue` 推送资源变更通知以发射 `resources_changed`。
4. **`TurnLifecycleManager.execute_action()`**：
   - 放行 `MummyDrawStepCommand`（匹配 `pending_mummy_seat`）与 `EndGhostDiscussionCommand`（匹配 `pending_ghost_seat`）。
   - 执行后若 `state.phase == AWAITING_MUMMY_DRAW` 或 `state.phase == AWAITING_GHOST_DISCUSSION`，**暂停步骤 5~7（不补牌、不推进席位）**，待挂起态恢复为 `Phase.NORMAL` 后自动补牌并轮转回合。

### 4.6 `EternalDatabase.gd` 元数据修正
- `ET_GHOST.ability_desc`：`"揭示所有玩家手牌并允许讨论；单人模式下改为每个魔像从各自牌库免费抽 1 张牌。"`
- `ET_VAMPIRE.revival_reward`：`"💎 双R牌库"`（原 `"★ 1 星"` 误导文案修正）。

---

## 五、UI Dev 表现层与交互状态机契约

### 5.1 `InputStateMachine.gd` 扩展
1. **`cancel_to_idle()`**：
   - 检测 `st.phase == GameState.Phase.AWAITING_MUMMY_DRAW` 时，显示木乃伊抽牌进度提示，禁止覆盖为普通回合提示。
   - 检测 `st.phase == GameState.Phase.AWAITING_GHOST_DISCUSSION` 时，显示幽灵公开讨论提示。
2. **`cancel_action()`**：
   - 若核心处于 `AWAITING_MUMMY_DRAW` 或 `AWAITING_GHOST_DISCUSSION`，阻断撤销并给出警告提示。
3. **`_update_play_mode_highlights()`**：
   - 针对 `has_stage_zone`（A 组 4 卡）：播报金色【★ 能力牌收集】槽位专属指引文案。
   - 针对 `ABILITY_SKELETON`：根据 `spent_hearts` 是否为 0 分别播报回心提示或满心空放预警。
   - 针对 `ABILITY_GHOST`：根据 `game_mode` 分别播报“单人全魔像各抽 1 张”或“多人全员手牌公开讨论”。
   - 针对 `ABILITY_MUMMY`：根据全场总牌库余量是否 > 0 分别播报“逐张选牌库抽 3 张”或“全场牌库已空预警”。
4. **新增交互入口方法**：
   - `submit_mummy_draw_seat(target_seat_id: int) -> void`：校验并执行 `MummyDrawStepCommand`。
   - `confirm_end_ghost_discussion() -> void`：校验并执行 `EndGhostDiscussionCommand`。

### 5.2 席位组件目标高亮升级（服务木乃伊抽牌）
1. **`PlayerSeatPanel.gd`**（多人模式）：
   - 扩展 `set_targetable(targetable: bool, custom_prompt: String = "▼ 点击传牌给TA") -> void`。
   - **关键修复**：当 `is_targetable == true` 时，**即使 `is_active_turn == true`（玩家选择抽自己牌库），也必须显示目标指针与可点击手势（CURSOR_POINTING_HAND），并保留边框脉冲高亮**！
2. **`BoardHandPresenter.gd`**（单人模式 `solo_golems_tray`）：
   - 为每个魔像面板增加 `mummy_seat_clicked(seat_id: int)` 信号或直接绑定面板点击回调，并增加 `set_golem_mummy_targetable(seat_id: int, targetable: bool, deck_count: int)` 样式切换（琥珀金脉冲边框 + 顶部提示条 `▼ 点击从该魔像牌库抽牌 (余 X 张)`）。
   - 在 `AWAITING_MUMMY_DRAW` 期间，点击魔像面板任意区域均触发 `state_machine.submit_mummy_draw_seat(seat_id)`（并屏蔽期间的手牌出牌点击）。

### 5.3 新建多人幽灵手牌公开弹窗：`scenes/ui/GhostRevealDialog.gd`
- **架构风格**：参考 `VortexInspectDialog.gd` 纯代码自适应深邃秘境紫金风，挂在 `BoardView` 最顶层。
- **核心接口**：
  - `signal discussion_finished()`
  - `open_dialog(p_engine: GameEngine) -> void`
  - `close_dialog() -> void`
- **布局结构**：
  - 全屏半透明深色遮罩（**点击遮罩不关闭**，防误触）。
  - 居中面板：
    - 标题：`👻 幽灵·摄魂洞察 — 全员手牌公开讨论`
    - 副标题：`当前回合结束前全员可自由沟通手牌信息；点击下方按钮后归还手牌并结束本回合。`
    - 主体滚动容器：按席位顺序垂直/网格列出所有玩家（显示席位名、当前手牌数、牌库余数，以及横向排布的明牌视图，空手牌显示“无手牌”）。
    - 底部主按钮：`[ 结束讨论 · 归还手牌并结束回合 ]` ➔ 点击触发 `discussion_finished` ➔ `BoardView` 调用 `state_machine.confirm_end_ghost_discussion()` 并关闭弹窗。

### 5.4 `StageAbilitySlot.gd` 展示升级（A 组 4 卡）
- 扩展 `update_progress(count: int, max_count: int = 3, collected_names: Array[String] = []) -> void`。
- 当 `collected_names` 非空时，在进度条下方或标题副标签展示已收集的永恒者简称（如 `已集结: 凤凰 · 美人鱼`），强化玩家收集反馈。

### 5.5 `BoardView.gd` 信号对接
- 监听 `ev.mummy_draw_started` / `ev.mummy_card_drawn`：刷新手牌、高亮可选牌库、播报逐张抽牌文案（刚抽到的卡在手牌中播放轻微浮起/高亮提示）。
- 监听 `ev.ghost_hands_revealed`：自动打开 `GhostRevealDialog`。
- 监听 `ev.ghost_solo_draw_resolved`：播报单人模式各魔像抽牌结果并刷新手牌。
- 在 `_on_seat_panel_clicked(sid)` 中：新增 `st.phase == GameState.Phase.AWAITING_MUMMY_DRAW` 分支，转发给 `state_machine.submit_mummy_draw_seat(sid)`。

---

## 六、开发任务拆解建议与派单顺序（供 Coordinator 参考）

建议将 Task #95 拆解为 **2 个正交子任务**（严格遵守 Core / UI 目录物理隔离，零合并冲突）：

1. **子任务 1（Core Dev 优先）**：`【Core】木乃伊逐张抽牌与幽灵双模式挂起态 + A组/骷髅/吸血鬼规则契约补齐`
   - 涉及文件：`GameState.gd`, `GameCommand.gd`, `MummyDrawStepCommand.gd`, `EndGhostDiscussionCommand.gd`, `GameEvents.gd`, `EventQueue.gd`, `ActionTransaction.gd`, `RuleEngine.gd`, `AbilityResolver.gd`, `ActionResolver.gd`, `TurnLifecycleManager.gd`, `EternalDatabase.gd`。
   - 自测套件：`tests/core/test_remaining_abilities_core.gd`（`--suite=core`）。
2. **子任务 2（UI Dev 承接，依赖子任务 1 契约合入）**：`【UI】木乃伊选库高亮交互 + 多人幽灵公开讨论弹窗 + 骷髅/A组表现反馈`
   - 涉及文件：`InputStateMachine.gd`, `BoardView.gd`, `BoardHandPresenter.gd`, `PlayerSeatPanel.gd`, `StageAbilitySlot.gd`, `scenes/ui/GhostRevealDialog.gd`。
   - 自测套件：`tests/ui/test_remaining_abilities_ui.gd`（`--suite=ui`）。

---

## 七、QA 逐卡验收标准（Definition of Acceptance）

### 7.1 C-4 木乃伊 (`ABILITY_MUMMY`)
- [ ] **AC-MUM-01（渐进式 3 步抽取）**：打入漩涡后不直接抽完 3 张，而是进入 `Phase.AWAITING_MUMMY_DRAW`；第 1 次选席位 A 抽牌后立即在手牌可见该卡，第 2 次可选席位 B，第 3 次可选席位 A 或 C；抽满 3 张后自动恢复 `Phase.NORMAL` 并轮转回合。
- [ ] **AC-MUM-02（可抽自身牌库）**：单人模式与多人模式下，打出者自身牌库非空时均高亮可选，且可合法抽取自身牌库。
- [ ] **AC-MUM-03（牌库不足 3 张边界）**：全场所有玩家牌库合计仅剩 1 张或 2 张时，抽完剩余全部卡牌即自动结束挂起态与回合，无死锁。
- [ ] **AC-MUM-04（全场牌库为 0 边界）**：全场牌库总余牌为 0 时，打入漩涡不进入挂起态，抽 0 张并正常结束回合。
- [ ] **AC-MUM-05（不可撤销防呆）**：进入 `AWAITING_MUMMY_DRAW` 后，按 ESC / 右键 / 取消按钮被阻断，不可回退。
- [ ] **AC-MUM-06（拒绝空牌库点击）**：对牌库已空的席位提交 `MummyDrawStepCommand` 返回 `ERR_TARGET_DECK_EMPTY`，状态不变量完好。

### 7.2 B-1 幽灵 (`ABILITY_GHOST`)
- [ ] **AC-GHO-01（单人模式全魔像抽牌）**：`SOLO_GOLEMS` 下打入漩涡，3 台魔像（含主要与次要魔像）凡牌库非空者各从自身牌库抽 1 张加入手牌，回合正常流转。
- [ ] **AC-GHO-02（单人模式空牌库边界）**：`SOLO_GOLEMS` 下部分或全部魔像牌库为空时，仅非空魔像抽牌，不报错不卡死。
- [ ] **AC-GHO-03（多人模式明牌讨论不抽牌）**：`PASS_AND_PLAY` 下打入漩涡，**任何玩家均不抽牌**，进入 `Phase.AWAITING_GHOST_DISCUSSION`，UI 弹出 `GhostRevealDialog` 完整展示所有玩家当前手牌。
- [ ] **AC-GHO-04（多人模式结束讨论闭环）**：点击【结束讨论】提交 `EndGhostDiscussionCommand` 后，退出挂起态，打出者补牌至 3 张并正常轮转至下一位玩家。

### 7.3 B-2 骷髅 (`ABILITY_SKELETON`)
- [ ] **AC-SKE-01（正常回心与事件）**：已消耗心心 > 0 时打入漩涡，可用心心 +1、已消耗心心 -1，发射 `resources_changed` 事件，UI 播报回心成功。
- [ ] **AC-SKE-02（满心空放边界）**：心心已满（`spent_hearts == 0`）时选中显示满心预警；打入漩涡合法执行但心心不超上限，播报无额外恢复效果。

### 7.4 A 组 4 张卡（凤凰 / 美人鱼 / 国王 / 妖精）
- [ ] **AC-GRA-01（关卡 A 关卡区集星）**：A-1 凤凰、A-2 美人鱼、A-3 国王、A-4 妖精 4 张能力卡在关卡 A 选中时均高亮金色【★ 能力牌收集】槽（不亮漩涡），打入第 1/2/3 张进度正确更新并展示已集结卡名，第 3 张立即颁发星 6。
- [ ] **AC-GRA-02（关卡 A 严禁进漩涡）**：关卡 A 期间尝试将任意 A 组能力卡提交至 `DestinationType.VORTEX`，`RuleEngine` 必须返回 `ERR_STAGE_A_MUST_USE_STAGE_ZONE`，严禁白嫖星星。
- [ ] **AC-GRA-03（消极打入河流）**：4 张 A 组能力卡均允许打入生命之河，不计入 `stage_a_abilities_played`，不颁发星 6。

### 7.5 B-4 吸血鬼 (`ET_VAMPIRE`)
- [ ] **AC-VAM-01（无能力卡与双 R 牌核验）**：吸血鬼专属牌库严格为 6 张数字卡 + 2 张万能 R 牌，无 `ABILITY` 卡；`EternalDatabase` 中 `revival_reward` 文案无“★ 1 星”误导。
- [ ] **AC-VAM-02（全对局状态不变量）**：上述全部 8 张卡在任意交互路径执行后，`GameState.verify_state_invariants().is_valid == true` 100% 恒成立。
