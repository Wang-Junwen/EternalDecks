# PRD #114：传递卡牌模式 (`GIVE_MODE`) 席位选中态与候选态视觉区分设计规范

> **任务编号**：Vikunja Task `#114`（`【优化】传递卡牌-被选中玩家显示不明确`，`TYPE-优化` / `TYPE-UI`）  
> **文档状态**：设计定稿（待 Coordinator 审核准入 `03 开发` 并拆单分派）  
> **设计负责人**：`designer_agent`（产品与规则设计专家）  
> **面向对象**：`coordinator_agent`、`core_dev_agent`、`ui_dev_agent`、`qa_agent`  
> **母本真理源**：[Official_Rulebook_Master_Transcription.md](file:///e:/GameStudyProject/EternalDecks/docs/official_rules/Official_Rulebook_Master_Transcription.md)（第 6.4 节「行动 3：将一张卡牌给予队友」、第 10 章练习模式第 5 条）  
> **关联前序 / 并行任务**：`#80`（五维高亮体系）、`#103`（顺时针席位排布）、`#104`（`BoardView` Presenter 化）、`#108`（`InputStateMachine` 状态对象化）、`#110`（`ThemeStyles` 语义色规范）  
> **规则母本影响**：纯交互状态同步与表现层视觉层级优化，**零核心玩法规则改动、零数值调整**。

---

## 一、 问题诊断与规则溯源

### 1.1 官方桌游母本规则溯源
依据 [Official_Rulebook_Master_Transcription.md](file:///e:/GameStudyProject/EternalDecks/docs/official_rules/Official_Rulebook_Master_Transcription.md) 第 6.4 节与单人练习模式规则：
1. **多人模式传牌规则**：当前行动玩家花费 1 颗可用心心，将手牌中的任意 1 张卡牌正面朝下传递给**任意其他玩家**（不可传给当前行动玩家自身）。
2. **单人练习模式 (`SOLO_GOLEMS`) 传牌规则**：3 台魔像（α / β / γ）同机托管，不消耗心心，当前行动魔像同样可将 1 张手牌传递给**另外 2 台魔像中的任意 1 台**（不可传给自身）。

### 1.2 现状代码审计与核心缺陷定位
经只读核查 `scripts/interaction/InputStateMachine.gd`、`scripts/interaction/states/GiveState.gd`、`scenes/components/PlayerSeatPanel.gd`、`scenes/board/BoardView.gd`、`scenes/board/BoardView.tscn` 及 `scenes/board/presenters/BoardHandPresenter.gd`，当前存在以下四处明确缺陷：

1. **多人模式候选人与已选中目标视觉完全同质化（核心痛点）**：
   - `PlayerSeatPanel.gd` 仅持有 `is_active_turn: bool` 与 `is_targetable: bool` 两个布尔值，**完全缺失“已被选为当前传牌目标”的专属状态与样式**。
   - `BoardView.gd` 在 `_on_state_changed()` 与 `_refresh_seats()` 中，对所有 `sid != current_seat_id` 的席位统一调用 `sp.set_targetable(true)`，未消费 `StateChangeContext.target_seat`。
   - 导致 3~4 人局进入 `GIVE_MODE` 并点击选中某名队友后，**被选中玩家**与**未选中的其他候选队友**依然同时闪烁 `#00FF88` 绿色呼吸框、同时跳动 `▼ 点击传牌给TA` 箭头、同时显示 `【点击传牌】`，玩家无法在席位区分辨自己当前选中的目标是谁。
2. **单人练习模式 (`SOLO_GOLEMS`) 传牌目标交互与高亮双缺失**：
   - 在 `SOLO_GOLEMS` 模式下，`LeftSeatsBox` / `RightSeatsBox` 处于隐藏状态，玩家操作区域为 `BoardHandPresenter` 管理的 `SoloGolemsTray`（3 个魔像面板 `golem_panel_nodes`）。
   - 当前 `BoardHandPresenter.gd` 中 `_on_golem_panel_gui_input()` 与 `_on_inactive_hand_card_clicked()` 仅响应 `AWAITING_MUMMY_DRAW`，**未接入 `GIVE_MODE` 点击选目标与三态/四态高亮区分**。
3. **重刷冲刷隐患 (`_refresh_seats()`)**：
   - 若在 `GIVE_MODE` 已选定目标期间触发 `BoardView.refresh_all()` / `_refresh_seats()`，由于 `_refresh_seats()` 未读取 `state_machine.selected_give_target_seat`，存在目标高亮状态丢失的风险。
4. **右侧操作子面板反馈弱化 (`GiveSubPanel`)**：
   - `BoardView.tscn` 中 `GiveSubPanel/TargetLabel` 与 `BtnConfirmGive` 默认采用偏警示红字色 `Color(0.9, 0.4, 0.5, 1)`，与传牌翡翠绿/天蓝/帝皇金高亮体系不一致；且在未选定目标或未选定手牌时，`BtnConfirmGive` 未禁用，容易误触报错。

---

## 二、 传牌席位视觉区分规范

### 2.1 四态互斥席位角色模型 (`GiveHighlightRole`)
进入 `GIVE_MODE` 后，桌面上的每一个玩家/魔像席位均处于唯一且互斥的视觉角色；**当玩家尚未选定任何接收者 (`selected_seat == -1`)** 与 **已选定唯一接收者 (`selected_seat >= 0`)** 时，未选中候选人的表现必须做明显降噪分级，使视觉焦点唯一收敛到“发起方 ➔ 已选中接收方”。

```gdscript
enum GiveHighlightRole {
	NONE = 0,            # 非传牌模式：恢复常规 Active Turn 金色 / 待命中 / 木乃伊抽牌态
	SENDER_SELF = 1,     # 传牌发起方（当前行动玩家自身，不可自传）
	CANDIDATE = 2,       # 可选接收队友（分为“全局未选目标-脉冲引导”与“已选他人-退隐降噪”两级）
	SELECTED_TARGET = 3, # 当前已被选中的唯一接收目标玩家
}
```

### 2.2 多人模式 `PlayerSeatPanel` 视觉区分矩阵

> **设计原则**：**待选闪烁引导、已选常亮锁定、落选立即退隐。**

| 席位角色与前置条件 | 边框 (`Border`) | 背景底板与透明度 | 光晕 (`Shadow`) 与动态 Tween | 顶部挂件 (`CrownBadge` / `TargetPointerArrow`) | 内部文字 (`NameLabel` / `TurnIndicator`) | 光标与 Hover 交互 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`SENDER_SELF`**<br>(`seat_id == current_seat_id`) | `3px`<br>`COLOR_ACTIVE_SEAT_GOLD` (`#FFD700`) | `Color(0.18, 0.16, 0.12, 0.98)`<br>`bg_panel.modulate = WHITE` | 金色外发光 `shadow_size = 14`<br>`Color(1.0, 0.75, 0.0, 0.6)`<br>静止不脉冲 | `CrownBadge`: **可见** (`"👑 【当前回合】"`)<br>`TargetPointerArrow`: **隐藏** | `NameLabel`: `#E6E6E6`<br>`TurnIndicator`: **`"▶ 掌权 · 传出卡牌 ◀"`** (`#FFD700`) | `CURSOR_ARROW`<br>`scale = 1.0`<br>点击提示不可传给自己 |
| **`CANDIDATE`（尚无人被选）**<br>(`target_seat == -1`) | `3px`<br>`COLOR_GIVE_TARGET_EMERALD` (`#00FF88`) | `Color(0.08, 0.20, 0.16, 0.95)`<br>`bg_panel.modulate = WHITE` | 翡翠脉冲 `shadow_size = 20`<br>`Color(0.0, 1.0, 0.53, 0.6)`<br>`pulse_tween` (`modulate:a` 0.65 ↔ 1.0, 0.35s) | `CrownBadge`: **隐藏**<br>`TargetPointerArrow`: **可见**，无实心胶囊底，文字 **`"▼ 点击传牌给TA"`** (`#00FF88`)，上下跳动 (0.5s 周期) | `NameLabel`: `#E6E6E6`<br>`TurnIndicator`: **`"【点击传牌】"`** (`#00FF88`) | `CURSOR_POINTING_HAND`<br>Hover 时 `scale = 1.03x` |
| **`CANDIDATE`（已选定其他队友）**<br>(`target_seat != -1 && seat_id != target_seat`) | `1px`<br>暗灰绿细线 `Color(0.24, 0.42, 0.34, 0.55)` | `Color(0.10, 0.13, 0.14, 0.74)`<br>`bg_panel.modulate = Color(0.76, 0.80, 0.82, 0.85)` | **无外发光** (`shadow_size = 0`)<br>**完全停止呼吸脉冲** | `CrownBadge`: **隐藏**<br>`TargetPointerArrow`: **强制隐藏**（严禁跳动箭头抢夺焦点） | `NameLabel`: `Color(0.72, 0.76, 0.80)`<br>`TurnIndicator`: **`"点击切换目标"`** (`Color(0.52, 0.65, 0.58)`) | `CURSOR_POINTING_HAND`<br>Hover 时临时提亮边框至 `Color(0.0, 0.88, 0.48, 0.85)` (`2px`) 并 `scale = 1.02x` |
| **`SELECTED_TARGET`**<br>(`seat_id == target_seat`) | **`4px` 高光亮白翡翠**<br>`COLOR_GIVE_SELECTED_BORDER` (`#7CFFC4`) | **`Color(0.07, 0.34, 0.23, 0.98)`**<br>`bg_panel.modulate = WHITE` | **常亮强光晕** `shadow_size = 22`<br>`Color(0.0, 1.0, 0.53, 0.85)`<br>**停止闪烁**（稳态锁定）<br>居中缩放 `scale = 1.03x` | `CrownBadge`: **隐藏**<br>`TargetPointerArrow`: **可见且静止锁定**（`position.y = -26.0`），激活实心胶囊背景 (`#059669` + `1px` `#A7F3D0` 描边)，文字 **`"✔ 已选中 · 接收此牌"`** (`#FFFFFF`) | `NameLabel`: **纯白 `#FFFFFF`**<br>`TurnIndicator`: **`"✔ 【已选为接收方】"`** (`#A7F3D0`) | `CURSOR_POINTING_HAND`<br>保持 `scale = 1.03x`（`pivot_offset = size * 0.5`） |

> **关键几何与兼容性约束**：
> - `PlayerSeatPanel` 必须设置 `pivot_offset = size * 0.5`（含在 `_ready()` 与尺寸变化后），确保 `1.03x` 选中放大以中心点对称缩放，不与邻近席位发生越界遮挡。
> - `TargetPointerArrow` 内部的实心胶囊背景（`SelectedBadgeBg: Panel`）必须在 `_create_badge_and_arrow_nodes()` 中随 `TargetPointerArrow` **一次性预创建**，仅在 `SELECTED_TARGET` 时置为 `visible = true`、在 `CANDIDATE` 时置为 `visible = false`，**严禁运行时动态 `add_child()`**。

---

### 2.3 单人练习模式 (`SOLO_GOLEMS` - `SoloGolemsTray`) 同步规范

在 `SOLO_GOLEMS` 模式下，3 个魔像面板（`BoardHandPresenter.golem_panel_nodes`）同步复用上述四态语义，并在各自面板顶部预创建独立的 `GiveBanner: Label`（位于 `MummyBanner` 同级，**严禁重命名或修改 `MummyBanner` 现有逻辑，确保非木乃伊阶段 `MummyBanner.visible == false`**）：

| 魔像面板角色 | 边框 & 底板样式 | 脉冲与外发光 | `GiveBanner` 显隐与文案 | `TitleLabel` 提示 | 点击交互响应 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **发起传牌魔像 (`SENDER_SELF`)** | `2px` 帝皇金 `#F2D173`（沿用 `_apply_panel_stylebox(true)`） | 无闪烁，`modulate = WHITE` | `visible = true`<br>文案：`"[传出方] 请在下方点选要传出的手牌"` (`#FFD700`) | `"▶ %s (传出方)"` | 点击自身手牌 ➔ 选定待传卡牌；点击面板背景 ➔ 提示不能向自身传牌 |
| **待选魔像（尚无人被选）** | `3px` 翡翠绿 `#00FF88`<br>底板 `Color(0.08, 0.20, 0.16, 0.95)` | 呼吸脉冲 (`modulate:a` 0.72 ↔ 1.0, 0.38s)<br>`shadow_size = 14` | `visible = true`<br>文案：`"▼ 点击此魔像设为接收目标"` (`#00FF88`) | `"%s (可接收)"` | 点击面板任意位置或该魔像手牌区 ➔ 立即调用 `state_machine.set_give_target_seat(seat_id)` |
| **未选中候选魔像（已选他人）** | `1px` 暗灰绿 `Color(0.24, 0.42, 0.34, 0.55)`<br>底板 `Color(0.10, 0.12, 0.14, 0.75)` | 停止脉冲，`shadow_size = 0`<br>`modulate = Color(0.78, 0.80, 0.82, 0.88)` | `visible = true`<br>文案：`"点击切换为接收目标"` (`Color(0.55, 0.68, 0.62)`) | `"%s (未选中)"` | 点击面板任意位置或该魔像手牌区 ➔ 切换接收目标为本魔像 |
| **已选中接收魔像 (`SELECTED_TARGET`)** | **`4px` 亮白翡翠 `#7CFFC4`**<br>底板 **`Color(0.07, 0.34, 0.23, 0.98)`** | 停止脉冲，`modulate = WHITE`<br>常亮 `shadow_size = 18` (`Color(0.0, 1.0, 0.53, 0.8)`) | `visible = true`<br>文案：**`"✔ 已选中 · 接收此牌"`** (`#FFFFFF` 加粗配深翠底衬或高对比字色 `#A7F3D0`) | **`"✔ %s [接收目标]"`** (`#A7F3D0`) | 点击保持选中；等待点击【确认传递卡牌】 |

---

### 2.4 右侧行动子面板 (`GiveSubPanel`) 视觉与可用态联动

1. **`TargetLabel` 文案与颜色**：
   - 未选目标 (`target_seat == -1`)：`"接收席位: 未选择 (点击队友席位)"`，字色使用 `ThemeStyles.COLOR_STATUS_WARNING` (`#F59E0B`) 或 `ThemeStyles.COLOR_TEXT_SECONDARY`（移除原有误导性的暗红色 `Color(0.9, 0.4, 0.5)`）。
   - 已选目标 (`target_seat >= 0`)：`"✔ 接收席位: 【%s】"`，字色使用 `ThemeStyles.COLOR_GIVE_TARGET_EMERALD` (`#00FF88`)。
2. **`BtnConfirmGive` 就绪门控**：
   - 仅当 `give_card_id != -1` **且** `target_seat != -1` **且**（若激活骷髅重压诅咒 `CURSE_SKELETON_GIVE_TAX`，`extra_discard != -1`）时，设为可点击就绪态（`disabled = false`，按钮文字亮色强调）。
   - 任一前置项缺失时，设为 `disabled = true`，并设置精确的 `tooltip_text`（如 `"请先在手牌中选定要传递的卡牌，并点击一位队友席位"`）。
   - *注*：保持 `BtnConfirmGive` 节点名称与常规文本 `"✔ 确认传递卡牌"`（或附带目标提示但不影响 `is_visible` / `pressed` 信号触发）。

### 2.5 `ThemeStyles.gd` 语义色 Token 收敛（对齐 PRD `#110`）
在 `scripts/presentation/ThemeStyles.gd` 新增传牌选中态语义常量（供 `PlayerSeatPanel.gd` 与 `BoardHandPresenter.gd` 共同引用，禁止各自硬编码两套颜色）：
```gdscript
const COLOR_GIVE_SELECTED_BORDER := Color("#7CFFC4") # 传牌已选中目标高光亮翠边框
const COLOR_GIVE_SELECTED_BG     := Color(0.07, 0.34, 0.23, 0.98) # 传牌已选中目标深翠底衬
const COLOR_GIVE_SELECTED_BADGE  := Color("#059669") # 传牌已选中胶囊徽章实心绿底
const COLOR_GIVE_SELECTED_TEXT   := Color("#A7F3D0") # 传牌已选中辅助高亮字色
const COLOR_GIVE_DIM_BORDER      := Color(0.24, 0.42, 0.34, 0.55) # 传牌未选中候选退隐边框
const COLOR_GIVE_DIM_BG          := Color(0.10, 0.13, 0.14, 0.74) # 传牌未选中候选退隐底色
```

---

## 三、 数据契约、信号接口与交互时序

### 3.1 `InputStateMachine` 与 `GiveState` 接口契约

1. **保留向后兼容的既有信号与属性**：
   - `signal state_changed(new_state: State, context: StateChangeContext)`（`context.give_card_id`、`context.target_seat`、`context.extra_discard`）
   - `signal give_target_highlight_requested(eligible_seat_ids: Array[int])`
   - `var selected_give_target_seat: int`（由 `GiveState.ctx.selected_give_target_seat` 代理）
2. **新增显式选人变更信号**（解耦“候选人集合”与“当前唯一选中目标”）：
   ```gdscript
   ## 传牌候选席位与当前选中目标变化信号
   ## eligible_seat_ids: 可选接收席位列表；selected_seat_id: 当前选中目标（-1 表示未选或已退出）
   signal give_target_selection_changed(eligible_seat_ids: Array[int], selected_seat_id: int)
   ```
3. **`GiveState` 行为细节补充**：
   - `set_target_seat(sm, seat_id)`：
     - 若 `seat_id == st.current_seat_id`：提示 `"不能向自身传递卡牌，请选择其他魔像席位。"`，不修改 `ctx.selected_give_target_seat`，直接返回。
     - 若 `st.get_player(seat_id) == null`：防御性返回（提示 `"无效的目标席位。"`），不污染状态。
     - 设置 `ctx.selected_give_target_seat = seat_id`（幂等设值：重复点击已选中目标仍保持选中该目标），依次调用 `_emit_give_state_changed(sm)`、`_update_feedback(sm)`、`_emit_give_target_highlights(sm)`。
   - `_emit_give_target_highlights(sm)`：除继续发射 `sm.give_target_highlight_requested.emit(eligibles)` 外，同步发射 `sm.give_target_selection_changed.emit(eligibles, ctx.selected_give_target_seat)`。
   - 离开 `GIVE_MODE` 进入其他状态（如 `IdleState.enter()` 或 `cancel_to_idle()`）：目标状态发射 `state_changed`，同时 `BoardView` / `BoardHandPresenter` 将所有席位与魔像面板复位至 `GiveHighlightRole.NONE`。

### 3.2 `PlayerSeatPanel.gd` 接口契约

```gdscript
enum GiveHighlightRole {
	NONE = 0,
	SENDER_SELF = 1,
	CANDIDATE = 2,
	SELECTED_TARGET = 3,
}

@export var is_give_selected: bool = false
var give_highlight_role: GiveHighlightRole = GiveHighlightRole.NONE
var has_any_give_selection: bool = false

# 预创建内部子节点（禁止运行时增殖）
var selected_badge_bg: StyleBoxFlat = null # 或 TargetPointerArrow 下的 Panel 节点用于已选中实心胶囊背景

## 传牌模式四态驱动入口（由 BoardView / SeatPresenter 统一调用）
func set_give_state(role: GiveHighlightRole, has_any_selected: bool) -> void:
	give_highlight_role = role
	has_any_give_selection = has_any_selected
	match role:
		GiveHighlightRole.NONE:
			is_targetable = false
			is_give_selected = false
		GiveHighlightRole.SENDER_SELF:
			is_targetable = false
			is_give_selected = false
		GiveHighlightRole.CANDIDATE:
			is_targetable = true
			is_give_selected = false
			target_prompt_text = "▼ 点击传牌给TA"
		GiveHighlightRole.SELECTED_TARGET:
			is_targetable = true
			is_give_selected = true
			target_prompt_text = "✔ 已选中 · 接收此牌"
	_update_view()
```

> **兼容性保障**：保留既有 `set_targetable(targetable: bool, custom_prompt: String = "▼ 点击传牌给TA")` 方法；当由木乃伊抽牌（`custom_prompt.contains("抽")`）或外部测试直接调用 `set_targetable(true)` 时，将 `give_highlight_role` 自动设为 `NONE`（或等价回退到既有翡翠脉冲逻辑），确保所有旧接口调用 100% 正常运转。

### 3.3 `BoardView` 与 `BoardHandPresenter` 统一同步契约

1. **收敛为单一席位状态同步入口**：
   - 在 `BoardView.gd` 中抽取统一辅助方法 `_sync_all_seat_highlights()`（同时在 `_refresh_seats()` 与 `_on_state_changed()` 中调用），按优先级判定：
     1. 若 `st.phase == GameState.Phase.AWAITING_MUMMY_DRAW`：执行木乃伊抽牌高亮；
     2. 否则若 `state_machine.current_state == InputStateMachine.State.GIVE_MODE`：读取 `var sel_seat := state_machine.selected_give_target_seat` 与 `var has_sel := (sel_seat != -1)`：
        - 对每个 `PlayerSeatPanel`：
          - `sid == st.current_seat_id` ➔ `sp.set_give_state(PlayerSeatPanel.GiveHighlightRole.SENDER_SELF, has_sel)`
          - `sid == sel_seat` ➔ `sp.set_give_state(PlayerSeatPanel.GiveHighlightRole.SELECTED_TARGET, has_sel)`
          - 其余 `sid` ➔ `sp.set_give_state(PlayerSeatPanel.GiveHighlightRole.CANDIDATE, has_sel)`
        - 若 `hand_presenter` 存在且当前为 `SOLO_GOLEMS` 模式：调用 `hand_presenter.refresh_give_target_highlights(st, true, sel_seat)`；
     3. 否则（`IDLE` / `PLAY_MODE` / `CRAFT_MODE` 等）：所有 `PlayerSeatPanel` 调用 `sp.set_give_state(PlayerSeatPanel.GiveHighlightRole.NONE, false)`，若为 `SOLO_GOLEMS` 则调用 `hand_presenter.refresh_give_target_highlights(st, false, -1)`。
2. **单人魔像点击接入 (`BoardHandPresenter.gd`)**：
   - `_on_golem_panel_gui_input(event, panel)` 与 `_on_inactive_hand_card_clicked(_view_node, seat_id)` 在检测 `state_machine.current_state == InputStateMachine.State.GIVE_MODE` 时，调用 `view.state_machine.set_give_target_seat(sid)`。

### 3.4 状态流转与交互时序图

```mermaid
sequenceDiagram
    autonumber
    actor Player as 当前行动玩家
    participant Seat as 席位面板 (SeatPanel / GolemTray)
    participant View as BoardView / HandPresenter
    participant SM as InputStateMachine (GiveState)

    Player->>View: 点击“3. 传递卡牌”进入 GIVE_MODE
    View->>SM: start_give_mode()
    SM-->>View: state_changed(GIVE_MODE, target_seat=-1)
    SM-->>View: give_target_selection_changed(eligibles, -1)
    View->>Seat: 发起方=SENDER_SELF(帝皇金)<br/>所有队友=CANDIDATE(翡翠脉冲+"▼ 点击传牌给TA")

    Player->>Seat: 点击队友席位 B (seat_id=1)
    Seat->>View: seat_clicked(1) / panel_gui_input(1)
    View->>SM: set_give_target_seat(1)
    SM-->>View: state_changed(GIVE_MODE, target_seat=1)
    SM-->>View: give_target_selection_changed(eligibles, 1)
    View->>Seat: 队友 B=SELECTED_TARGET(强白翠锁边+实心胶囊"✔ 已选中 · 接收此牌"+1.03x)<br/>队友 C/D=CANDIDATE退隐(熄灭发光+隐藏箭头+"点击切换目标")
    View->>View: 右侧 GiveSubPanel 更新为"✔ 接收席位: 【队友B】"，激活确认按钮

    alt 玩家改选队友 C (seat_id=2)
        Player->>Seat: 点击退隐中的队友席位 C
        View->>SM: set_give_target_seat(2)
        View->>Seat: 队友 C 切换为 SELECTED_TARGET；队友 B 退隐为 CANDIDATE
    else 玩家误点自身席位
        Player->>Seat: 点击自身席位 (SENDER_SELF)
        SM-->>View: feedback_updated("不能向自身传递卡牌...", true)，保持原选中不变
    else 玩家取消或确认传牌
        Player->>View: 点击取消(ESC/右键) 或 点击确认传递
        SM-->>View: state_changed(IDLE, target_seat=-1)
        View->>Seat: 全席位复位 GiveHighlightRole.NONE
    end
```

---

## 四、 兼容性红线与并行协同边界

### 4.1 既有自动化测试向后兼容铁律
开发实现必须确保以下既有测试断言 100% 继续通过：
1. `tests/ui/test_ui_task_80_action_workflow_and_highlights.gd`、`tests/qa/test_qa_task_80_interaction_stress.gd`：
   - 进入 `GIVE_MODE` 尚未选人（`target_seat == -1`）时：行动席位 `crown_badge.visible == true`、`crown_badge.text == "👑 【当前回合】"`、`target_pointer_arrow.visible == false`；队友席位 `is_targetable == true`、`target_pointer_arrow.visible == true`、`arrow_label.text == "▼ 点击传牌给TA"`、`border_color == ThemeStyles.COLOR_GIVE_TARGET_EMERALD`、`border_width_bottom == 3`、`shadow_size == 20`。
   - 30 次反复进入/退出 `GIVE_MODE` 后，`PlayerSeatPanel.get_child_count()` 严禁增殖泄漏。
2. `tests/qa/test_qa_task_106_typed_contracts.gd`：
   - `board.seat_panel_nodes[0].is_targetable == false`，`board.seat_panel_nodes[1].is_targetable == true`，选中席位 1 后 `board.give_target_label.text.contains("Golem B")`。
3. `tests/qa/test_qa_task_95_remaining_abilities.gd` 与 `tests/ui/test_remaining_abilities_ui.gd`：
   - 单人模式下 `MummyBanner` 节点名保持不变，非木乃伊抽牌阶段必须 `MummyBanner.visible == false`。
4. `UIGeometryAuditor.audit_tree(board, true)`：
   - `1920x1080` 视口下 2/3/4 人局及单人模式下，选中态/候选态切换不得引发控件越界或交互节点遮挡异常。

### 4.2 任务拆单建议（供 Coordinator 分派参考）
- **交互状态契约微调**（`InputStateMachine.gd` / `GiveState.gd`）：新增 `give_target_selection_changed` 信号、无效 `seat_id` 校验（体量极小，可归入 Core/UI 协同前置或合并实现）。
- **表现层实现**（`ThemeStyles.gd`、`PlayerSeatPanel.gd`、`BoardHandPresenter.gd`、`BoardView.gd` / `.tscn`）：建议严格注意与 `#104` / `#110` 合并顺序；若 `#104` 已合入或尚未合入，以当前 `master` 为基准在独立分支修改上述表现层脚本。

---

## 五、 QA 验收标准 (Acceptance Criteria)

1. **AC-1（多人模式未选定目标态）**：3/4 人局进入 `GIVE_MODE` 且 `selected_give_target_seat == -1` 时，发起方保持帝皇金与皇冠；全部队友呈现翡翠脉冲（`#00FF88`）与 `▼ 点击传牌给TA` 跳动箭头，且 `is_give_selected == false`。
2. **AC-2（多人模式已选定目标态与强对比区分）**：选定某队友（如席位 1）后：
   - 席位 1 切换为 `SELECTED_TARGET`：`is_give_selected == true`、`is_targetable == true`，边框变为 `#7CFFC4`（`4px`），`pulse_tween` 停止、`arrow_tween` 停止、`target_pointer_arrow.visible == true` 且胶囊底可见、文字为 `"✔ 已选中 · 接收此牌"`，`turn_indicator.text == "✔ 【已选为接收方】"`；
   - 其他未选中队友（如席位 2/3）保持 `is_targetable == true` 且 `is_give_selected == false`，`target_pointer_arrow.visible == false`、`pulse_tween == null`、`shadow_size == 0`、`turn_indicator.text == "点击切换目标"`；
   - 发起方席位 0 保持 `SENDER_SELF`，不受影响。
3. **AC-3（自由切换目标与非法自传阻断）**：已选定席位 1 时点击席位 2，席位 1 立即退隐为未选候选态，席位 2 切换为 `SELECTED_TARGET`，`give_target_label` 同步更新；点击自身席位 0 时弹出警示文案且不改变当前已选目标。
4. **AC-4（单人魔像模式闭环）**：在 `SOLO_GOLEMS` 下进入 `GIVE_MODE`，点击非当前行动魔像面板或手牌区可直接选定接收魔像；已选中魔像、未选中候选魔像、发起方魔像在 `border_color`、`shadow_size` 与 `GiveBanner` 文案上与多人模式保持同等可分辨性，且 `MummyBanner.visible == false`。
5. **AC-5（刷新防冲刷与退出复位）**：在 `GIVE_MODE` 已选中席位 1 时触发 `board.refresh_all()`（如点击免费抓牌或状态刷新），席位 1 的 `SELECTED_TARGET` 视觉状态必须保持不丢失；取消（`cancel_action()`）或确认传牌完成后，全场上所有席位与魔像面板的 `is_give_selected`、`is_targetable`、`GiveBanner`、`TargetPointerArrow` 彻底复位归零。
6. **AC-6（资源与几何安全）**：连续切换选中目标与进入/退出 `GIVE_MODE` 30 次后，`PlayerSeatPanel` 与 `golem_panel_nodes` 无新增泄漏子节点、无残留运行中的旧 `Tween`，`1920x1080` 下 `UIGeometryAuditor` 审计全部通过。
7. **AC-7（回归零退化）**：全量自动化测试套件（`core`、`ui`、`bugfix`、`qa`）100% 通过。
