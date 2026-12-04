# PRD #104：BoardView 瘦身与 Presenter 契约统一技术设计规范

> **任务编号**：Vikunja Task #104  
> **文档状态**：技术设计定稿（暂留 `02 分析设计`，待 Coordinator 审核拆单准入 `03 开发`）  
> **设计负责人**：`designer_agent`（产品与规则设计专家）  
> **来源背景**：[Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md) 第三章 `P0-1`  
> **关联并行重构单**：`#105`（数据驱动：永恒者/关卡/地形迁移为 Resource `.tres`）、`#106`（跨模块 `Dictionary` 契约改 typed 类）  
> **规则母本影响**：纯 UI 表现层结构治理与契约重构，**零核心玩法规则改动、零既有视觉与交互退化**

---

## 1. 现状盘点与代码审计基线

经只读审阅 `scenes/board/BoardView.gd`、`scenes/board/BoardView.tscn`、现有 5 个 Presenter 及全仓 `tests/`、`scenes/` 引用（共 63 个 `.gd` 文件引用 `BoardView` / `board_view`），当前实测现状如下：

### 1.1 `BoardView.gd` 体量与耦合实测
| 统计维度 | 架构审视基线 (11-26) | 当前代码实测 (11-30) | 目标红线 |
| :--- | :---: | :---: | :---: |
| **总行数** | 1335 行 | **1710 行** | **≤ 400 行** |
| **成员数量** | 169 个 | **188 个**（3 signal / 18 const / 56 `@onready` / 30 var / 81 func） | **≤ 45 个**（核心胶水 + 兼容代理） |
| **字符串节点查找** | ~50 处 `$` | **108 处**（50 处 `$` + 57 处 `get_node`/`get_node_or_null` + 1 处 `find_child`） | **0 处深层 `$RootMargin/...` 路径** |

### 1.2 现有 5 个 Presenter 契约割裂问题
当前 `scenes/board/presenters/` 下已有 5 个 Presenter（均 `extends RefCounted`）：
1. `BoardHandPresenter.gd`（380 行）：`setup(p_view, p_hand_nodes, p_solo_tray, p_center_area, p_left_seats, p_right_seats, p_cur_lbl, p_hand_cnt)` + `refresh_hand(state)`
2. `BoardRiverPresenter.gd`（144 行）：`setup(p_view, p_slots, p_count_lbl, p_preview_lbl)` + `refresh_river(state)`
3. `BoardTerrainPresenter.gd`（228 行）：`setup(p_view, p_tags, p_rule_lbl)` + `refresh_terrains(state)`
4. `BoardWorkshopPresenter.gd`（162 行）：`setup(p_view, p_recipe_btns, p_heart_tray, p_jewel_grid, p_heart_lbl, p_jewel_lbl, p_heart_tokens, p_jewel_tokens)` + `refresh_resources(state)`
5. `BoardRevivalCoordinator.gd`（174 行）：`setup(p_view, p_row_nodes, p_view_nodes, p_revival_area, p_boxes)` + `refresh_eternals(state)`

**存在的核心问题**：
- **无统一基类与生命周期契约**：5 个 Presenter 的 `setup(...)` 参数表长度从 3 个到 8 个不等，刷新入口分别叫 `refresh_hand`/`refresh_river`/`refresh_terrains`/`refresh_resources`/`refresh_eternals`，调用方无法以统一容器管理。
- **职责外溢与反向强耦合**：Presenter 内部直接访问 `view.engine`、`view.state_machine`、`view.on_feedback_updated(...)`、`view.refresh_all()`、`view.show_tooltip(...)`；且 `BoardView.gd` 仍残留 `TERRAIN_DISPLAY_CONFIG`、`refresh_all()` 大段 TopBar/星轨/能力收集/弃牌槽拼接、`_refresh_field()`、`_refresh_seats()`、`_sync_camp_reward_guidance()`、`_on_state_changed()`、`_unhandled_input()` 及大量按钮回调。
- **顺带发现的历史缺陷**：在 `BoardView.gd:1491-1522` 中，`func _on_recipe_button_mouse_entered(btn: Button)` 错误地中断了 `_setup_hover_tips()` 的代码块，导致 `river_slots_container`、`river_rare_preview`、`heart_count_label`、`star_track_box` 的 Hover 绑定在初始化时未被执行（仅在鼠标移入配方按钮时才被重复执行）。本次拆分将 Hover 绑定归位到各所属 Presenter 的 `setup()` 中，可彻底根除该隐患。

---

## 2. 与并行 P0 重构单（#105 / #106）的边界切割

为避免多个 P0 重构单在开发与合并阶段产生代码冲突与职责漂移，明确以下**严格边界与衔接契约**：

| 关注点 | 归属任务 | `#104` 的处理规范 | 上下游衔接方式 |
| :--- | :---: | :--- | :--- |
| **`TERRAIN_DISPLAY_CONFIG` 数据外置** | **#105** | `#104` **不创建** `.tres` 数据文件，不修改 `EternalDatabase` 或 `TooltipData`。`#104` 仅删除 `BoardView.gd` 中重复的 `TERRAIN_DISPLAY_CONFIG` 常量，统一由 `BoardTerrainPresenter` 持有唯一的展示配置查找入口（`BoardView.get_row_terrain_name()` 委托给 `terrain_presenter`）。 | `#105` 合入时只需替换 `BoardTerrainPresenter.TERRAIN_DISPLAY_CONFIG` 为 `TerrainDefinition` `.tres` 资源读取，零冲突。 |
| **跨模块 `Dictionary` 改 typed 类**（`SlotRef`、`StateChangeContext` 等） | **#106** | `#104` **不修改** `InputStateMachine`、`GameEvents`、`PresentationSyncController` 的任何信号签名。在 `#104` 新增的 `BoardInputRouter` 与 `BoardTerrainPresenter` 中，将 `context: Dictionary` 与 `legal_slots: Array` 的解包收口至局部静态辅助适配函数（如 `_parse_slot_ref(slot_info)`、`_parse_state_context(context)`）。 | `#106` 合入时只需修改局部适配函数或信号参数类型，无需二次改动 Presenter 结构与 `BoardView.gd`。 |
| **外部静态调用与门面兼容** | **#104** | 本单负责 `BoardView.gd`、`BoardView.tscn`（仅追加 `%UniqueName` 标记，不改层级）及 `scenes/board/presenters/*.gd` 的完整重构与外部测试兼容。 | 无前置阻塞；建议合并顺序：`#104` ➔ `#105` ➔ `#106`。 |

---

## 3. Presenter 统一基类与通信契约

### 3.1 统一基类：`BoardPresenterBase.gd`
- **文件路径**：`res://scenes/board/presenters/BoardPresenterBase.gd`
- **全局类名**：`class_name BoardPresenterBase`
- **继承基类**：`extends RefCounted`

```gdscript
class_name BoardPresenterBase
extends RefCounted

## 统一信号契约（Presenter 向上通信唯一通道：禁止 Presenter 间互相引用）
signal feedback_requested(text: String, is_warning: bool)
signal tooltip_requested(data: TooltipData, pos: Vector2)
signal tooltip_canceled(immediate: bool)
signal refresh_requested()
signal presentation_ticket_requested(tag: String, timeout_sec: float, on_acquired: Callable)

## 受保护的弱耦合上下文（仅保留最小只读状态读取/同步句柄，严禁跨区操作他方 Presenter 节点）
var _engine: GameEngine = null
var _is_disposed: bool = false

## 统一生命周期入口 1：装配节点与配置引用
func setup(refs: Dictionary) -> void:
	_is_disposed = false
	_engine = refs.get(&"engine", null) as GameEngine
	_on_setup(refs)

## 统一生命周期入口 2：幂等状态刷新（供 BoardView.refresh_all() 统一广播）
func render(state: GameState) -> void:
	if _is_disposed or state == null:
		return
	_on_render(state)

## 统一生命周期入口 3：安全清理（清理 Tween、断开信号、清空节点缓存）
func dispose() -> void:
	if _is_disposed:
		return
	_is_disposed = true
	_on_dispose()
	_engine = null

## 子类覆写钩子
func _on_setup(_refs: Dictionary) -> void:
	pass

func _on_render(_state: GameState) -> void:
	pass

func _on_dispose() -> void:
	pass

## 辅助方法：安全获取当前 GameState
func _get_state() -> GameState:
	return _engine.get_state() if _engine != null else null
```

### 3.2 `refs: Dictionary` 标准键名规范（强约定常量）
在 `BoardPresenterBase` 中声明标准 `const REF_* : StringName` 常量，杜绝调用方手拼字符串键名：
- `REF_ENGINE := &"engine"` (`GameEngine`)
- `REF_STATE_MACHINE := &"state_machine"` (`InputStateMachine`，仅 `BoardInputRouter` 及必要交互回调消费)
- `REF_BOARD_VIEW := &"board_view"` (`BoardView` 节点本身，**仅用于** `create_tween()`、`get_tree()`、`is_inside_tree()`、`UILayers.mount_to_layer` 及 `acquire_presentation_ticket` 等场景树能力；**严禁**任何 Presenter 通过 `board_view.<other_presenter>` 访问兄弟 Presenter！)
- 各分区节点键名见第 4 章每个 Presenter 的详细契约表。

### 3.3 通信铁律（硬性架构红线）
1. **禁止横向引用**：`scenes/board/presenters/` 目录下任意脚本严禁 `preload`、`var` 持有或直接调用其他 Presenter 实例的方法。
2. **数据向下流**：`BoardView.refresh_all()` 获取 `state: GameState` 后，按注册列表依次调用 `presenter.render(state)`。
3. **事件向上冒**：Presenter 需要展示规则提示、弹 Tooltip、触发全盘刷新时，统一发出 `feedback_requested` / `tooltip_requested` / `tooltip_canceled` / `refresh_requested` 信号，由 `BoardView` 作为唯一中枢转发至 `BoardFeedbackPresenter`、`hover_tooltip` 或 `refresh_all()`。
4. **动画票据统一归口**：`BoardView` 仍持有 `sync_controller`，并在 `acquire_presentation_ticket` / `release_presentation_ticket` 供 Presenter 触发动画时统一申请与释放（或连接 `presentation_ticket_requested`），保证 `Task #94` 异步同步屏障行为 100% 不变。

---

## 4. 新增与重组 Presenter 清单与详细契约

为将 `BoardView.gd` 降至 **≤ 400 行** 且职责不重叠，总共由 **1 个基类 + 9 个专职组件**（5 个既有重构对齐 + 4 个新拆出）组成：

### 4.1 全景职责映射表

| 组件文件名 | 类名 | 状态 | 职责边界（从 `BoardView.gd` 剥离的内容） | 预计行数 |
| :--- | :--- | :---: | :--- | :---: |
| `BoardPresenterBase.gd` | `BoardPresenterBase` | **新增** | 统一 `setup(refs)`、`render(state)`、`dispose()` 契约与向上通信信号 | ~55 行 |
| `BoardTopBarPresenter.gd` | `BoardTopBarPresenter` | **新增** | 顶部关卡标题/难度、回合/当前席位文字、右栏 4 颗黄金星轨构造/弹出动画、A 组能力卡进度槽、弃牌漩涡计数展示、星轨 Hover Tip | ~130 行 |
| `BoardSeatPresenter.gd` | `BoardSeatPresenter` | **新增** | 两翼 `LeftSeatsBox` / `RightSeatsBox` 顺时针排布构建、手牌/牌库数刷新、木乃伊/传递目标可选高亮、`give_target_label` 更新、`_last_available_hearts` 缓存比对与回心脉冲联动 | ~135 行 |
| `BoardFeedbackPresenter.gd` | `BoardFeedbackPresenter` | **新增** | `rule_explanation_label` 文本/颜色刷新、`_pending_ability_feedback` 切回合防冲刷保护、营地奖励悬浮横幅（`CampGuidanceBanner` 创建/脉动 Tween/显隐）、木乃伊/幽灵/骷髅/A组能力播报文案生成 | ~210 行 |
| `BoardInputRouter.gd` | `BoardInputRouter` | **新增** | `BtnPlayMode`/`BtnCraftMode`/`BtnGiveMode`/`BtnCancel`/`BtnConfirmCraft`/`BtnConfirmGive` 与 8 个配方按钮绑定及可用性守卫、`_unhandled_input`（ESC/右键取消与模态锁）、槽位/神座/席位/板块点击路由至 `InputStateMachine`、`state_changed` 按钮/高亮状态同步 | ~240 行 |
| `BoardTerrainPresenter.gd` | `BoardTerrainPresenter` | **扩充对齐** | 继承 `BoardPresenterBase`；接管三行地形标签展示/更迭动画 + **C 分区 3x4 场地卡槽动态构建/差异刷新** + **右侧石门封印文案 `seal_bonus_0/1/2`** + **`_on_highlight_slots_requested` 场域/河流/板块槽合法高亮** + 槽位等宽对齐 + 营地空槽高亮 | ~280 行 |
| `BoardHandPresenter.gd` | `BoardHandPresenter` | **对齐** | 继承 `BoardPresenterBase`；`setup(refs)` + `render(state)`；通过基类信号 `feedback_requested` / `refresh_requested` 替代直接调用 `view.on_feedback_updated` / `view.refresh_all`，补充 `set_selected_cards(...)` 供 `BoardView` 在 `state_changed` 时下发高亮 | ~370 行 |
| `BoardRiverPresenter.gd` | `BoardRiverPresenter` | **对齐** | 继承 `BoardPresenterBase`；`setup(refs)` + `render(state)`；在 `setup()` 中绑定 `river_slots_container` 与 `river_rare_preview` 的 Hover 提示（修复历史嵌套 bug） | ~165 行 |
| `BoardWorkshopPresenter.gd` | `BoardWorkshopPresenter` | **对齐** | 继承 `BoardPresenterBase`；`setup(refs)` + `render(state)`；在 `setup()` 中绑定 `heart_count_label` 与配方按钮 Hover 提示，提供 `get_recipe_jewel_start_pos(recipe_id)` 供跨区宝石飞行使用 | ~195 行 |
| `BoardRevivalCoordinator.gd` | `BoardRevivalCoordinator` | **对齐** | 继承 `BoardPresenterBase`；`setup(refs)` + `render(state)`；收敛 `defer_purify_visual` 与宝石飞跃净化视觉调度接口（`play_jewel_purify_vfx`），通过基类信号通知反馈与刷新 | ~215 行 |

> **关键设计说明**：将原留在 `BoardView.gd` 中的 `_refresh_field()`（65行）、`_build_board_static_structure()` 中的场地构建（20行）、`_on_highlight_slots_requested()`（35行）并入 `BoardTerrainPresenter`（整个中央 C 分区归口一处管理），避免出现零碎的第 10 个 Presenter，同时使 `BoardView.gd` 彻底剥离场地节点操作，确保稳健降至 **< 400 行**。

---

### 4.2 新增 4 个 Presenter 类签名与 `refs` 契约明细

#### A. `BoardTopBarPresenter` (`scenes/board/presenters/BoardTopBarPresenter.gd`)
- **`setup(refs: Dictionary)` 接收键**：
  - `board_view: BoardView`（用于 `is_inside_tree()`, `get_tree()`, 动画票据）
  - `stage_title_label: Label`
  - `turn_label: Label`
  - `star_track_box: HBoxContainer`
  - `star_token_nodes: Array[ResourceToken]`（传入外部缓存数组引用，确保 `BoardView.star_token_nodes` 同步更新）
  - `stage_ability_slot: PanelContainer`
  - `ability_slot_label: Label`
  - `vortex_slot: PanelContainer`
  - `vortex_slot_label: Label`
  - `prefab_token: PackedScene`
- **核心公共方法**：
  - `_on_setup(refs)`: 构建 `star_track_box` 内的 4 颗星代币（原 `_build_board_static_structure` 第 3 段）并绑定 `star_track_box` 的 `mouse_entered` / `mouse_exited` Hover 提示。
  - `_on_render(state)`: 刷新 `turn_label`、`stage_title_label`、4 颗星代币激活态与新星弹出动效、`stage_ability_slot` / `ability_slot_label`、`vortex_slot_label`。
  - `pop_newly_earned_stars(state: GameState) -> void`: 响应 `presentation_sync_requested` 非宝石净化路径的黄金星弹出票据动效。
  - `_on_star_hovered() -> void`: 构建 `TooltipData.build_star_tooltip_data(...)` 并发出 `tooltip_requested`。

#### B. `BoardSeatPresenter` (`scenes/board/presenters/BoardSeatPresenter.gd`)
- **`setup(refs: Dictionary)` 接收键**：
  - `engine: GameEngine`
  - `left_seats_container: VBoxContainer`
  - `right_seats_container: VBoxContainer`
  - `seat_panel_nodes: Dictionary`（`seat_id -> PlayerSeatPanel`，外部传入引用）
  - `give_target_label: Label`
  - `heart_token_nodes: Array[ResourceToken]`（只读引用，用于触发恢复脉冲动效 `pulse_restore()`）
  - `prefab_seat_panel: PackedScene`
- **新增信号**：
  - `seat_panel_clicked(seat_id: int)`（转发 `PlayerSeatPanel.seat_clicked` 给 `BoardView` ➔ `BoardInputRouter`）
- **核心公共方法**：
  - `var last_available_hearts: int = -1`（供 `BoardView._last_available_hearts` 读写代理）
  - `_on_setup(refs)`: 若 `state` 已就绪，初始化两翼顺时针席位面板（原 `_build_board_static_structure` 第 4 段）及 `last_available_hearts`。
  - `rebuild_seats(state: GameState) -> void`: 构建 `left_seats_container` / `right_seats_container`（支持 1~4+ 人兜底分栏）。
  - `_on_render(state)`: 刷新各 `PlayerSeatPanel` 的手牌数、牌库数、当前回合高亮，并同步 `last_available_hearts`。
  - `sync_target_highlights(state: GameState, current_input_state: InputStateMachine.State, target_seat: int = -1) -> void`: 在 `AWAITING_MUMMY_DRAW` 与 `GIVE_MODE` 下刷新席位可点高亮与 `give_target_label`。
  - `handle_resources_changed(avail_hearts: int, state: GameState) -> void`: 对比 `last_available_hearts`，若心心数量上升则触发对应 `ResourceToken.pulse_restore()` 并发出 `feedback_requested` 提示语。

#### C. `BoardFeedbackPresenter` (`scenes/board/presenters/BoardFeedbackPresenter.gd`)
- **`setup(refs: Dictionary)` 接收键**：
  - `board_view: BoardView`（仅用于挂载 `CampGuidanceBanner` 子节点与 `create_tween()`）
  - `rule_explanation_label: Label`
- **公开属性（供门面代理）**：
  - `var camp_guidance_banner: PanelContainer = null`
  - `var camp_guidance_label: Label = null`
  - `var pending_ability_feedback: String = ""`
- **核心公共方法**：
  - `_on_setup(refs)`: 调用 `ensure_camp_guidance_banner()`。
  - `show_feedback(text: String, is_warning: bool, preserve_turn_guard: bool = false) -> void`:
    - 当 `preserve_turn_guard == true`（来自 `InputStateMachine.feedback_updated`）时，执行原 `_on_feedback_updated` 的 `_pending_ability_feedback` 切回合防冲刷保护；
    - 当 `preserve_turn_guard == false`（外部直接调用 `on_feedback_updated`）时，直接更新 `rule_explanation_label` 文本与颜色（警告红/正常灰白）。
  - `set_pending_ability_feedback(msg: String) -> void`
  - `sync_camp_reward_guidance(state: GameState) -> void`: 驱动 `CampGuidanceBanner` 显隐与脉动 Tween。
  - `report_mummy_draw_started(total_draws: int) -> void`
  - `report_mummy_card_drawn(state: GameState, target_seat_id: int, card_instance_id: int, remaining_draws: int) -> void`
  - `report_ghost_hands_revealed() -> void`
  - `report_ghost_solo_draw_resolved(state: GameState, drawn_by_seat: Dictionary) -> void`
  - `report_action_executed_feedback(cmd: GameCommand, state_after: GameState) -> void`: 负责骷髅回心与 `STAGE_ZONE` 能力收集播报。
  - `_on_dispose()`: `kill()` `_camp_banner_tween` 并置空。

#### D. `BoardInputRouter` (`scenes/board/presenters/BoardInputRouter.gd`)
- **`setup(refs: Dictionary)` 接收键**：
  - `engine: GameEngine`
  - `state_machine: InputStateMachine`
  - `btn_mode_play: Button`, `btn_mode_craft: Button`, `btn_mode_give: Button`, `btn_cancel_action: Button`
  - `btn_confirm_craft: Button`, `btn_confirm_give: Button`, `give_sub_panel: VBoxContainer`
  - `recipe_buttons: Dictionary`（`recipe_id -> Button`）
  - `stage_ability_slot: PanelContainer`, `vortex_slot: PanelContainer`, `revival_area: RevivalAreaView`
- **新增信号**：
  - `vortex_inspect_requested()`
  - `craft_button_blocked(err_msg: String)`（无未解咒神明点击制作宝石时发出，同时通知 `InputStateMachine` 与 `BoardFeedbackPresenter`）
  - `state_visual_sync_requested(new_state: InputStateMachine.State, parsed_ctx: Dictionary)`（由 `BoardView` 分发给手牌选中态、配方高亮、席位高亮、神座选框）
- **核心公共方法**：
  - `_on_setup(refs)`: 连接 6 个操作按钮、8 个配方按钮、`stage_ability_slot`、`vortex_slot`、`revival_area.shrine_slot_selected`；应用 `ThemeStyles` 按钮样式与配方 `SuppressedTooltipButton` 抑制脚本。
  - `_on_render(state)`: 更新 `btn_mode_craft` 禁用状态与 `tooltip_text`（无未解咒神明前置守卫）。
  - `handle_unhandled_input(event: InputEvent, viewport: Viewport, is_ghost_dialog_visible: bool) -> void`: 统一处理 ESC 与鼠标右键取消操作（含锁定阶段判断）。
  - `on_slot_clicked(row: int, slot: int, is_river: bool) -> void`
  - `on_seat_panel_clicked(seat_id: int) -> void`
  - `on_recipe_button_pressed(recipe_id: StringName) -> void`
  - `on_btn_craft_pressed() -> void`, `on_btn_play_pressed() -> void`, `on_btn_give_pressed() -> void`, `on_btn_cancel_pressed() -> void`, `on_btn_confirm_craft_pressed() -> void`, `on_btn_confirm_give_pressed() -> void`
  - `on_state_changed(new_state: InputStateMachine.State, context: Dictionary) -> void`: 更新按钮高亮/显隐，并通过局部适配器 `_parse_state_context(context)`（**预留 `#106` `StateChangeContext` 接入点**）发出 `state_visual_sync_requested`。

---

## 5. 向后兼容门面保留方案（零测试破坏铁律）

经全仓静态扫描，共有 **63 个文件**（涵盖 `Main.gd`、`tests/core/`、`tests/ui/`、`tests/bugfix/`、`tests/qa/`）直接访问 `BoardView` 的属性、信号或方法。为保证重构期间及完成后现有数千条测试 **100% 无需修改且全部通过**，`BoardView.gd` 必须严格保留以下外观契约：

### 5.1 必须保留的公共方法与白盒测试回调
1. **外部流程接口**（`Main.gd` 及全部测试依赖）：
   - 信号：`restart_game_requested()`、`return_to_stage_select_requested()`、`pause_requested()`
   - 方法：`setup(p_engine: GameEngine)`、`refresh_all()`、`set_presentation_sync_controller(controller)`、`acquire_presentation_ticket(...)`、`release_presentation_ticket(...)`、`show_tooltip(...)`、`hide_tooltip(...)`、`open_vortex_inspect(...)`、`open_ghost_reveal_dialog()`、`create_card_view_for_instance(card)`、`on_feedback_updated(text, is_warning)`、`get_row_terrain_name(row)`、`get_row_terrain_deck_count(row)`、`get_row_terrain_card(row)`
2. **白盒测试直接调用的内部回调**（单行委托至对应 Presenter / Router，保留原函数名）：
   - `_on_recipe_button_pressed(r_id)` ➔ `input_router.on_recipe_button_pressed(r_id)`
   - `_on_btn_craft_pressed()` ➔ `input_router.on_btn_craft_pressed()`
   - `_on_btn_confirm_craft_pressed()` ➔ `input_router.on_btn_confirm_craft_pressed()`
   - `_on_use_insight_pressed(seat_id)` ➔ `hand_presenter._on_use_insight_pressed(seat_id)`
   - `_on_heart_hovered()` ➔ `workshop_presenter._on_heart_hovered()`
   - `_on_action_executed(cmd, result)` ➔ 保留在 `BoardView` 协调层（调用 `feedback_presenter` 与 `revival_coordinator`）
   - `_on_reset_pressed()`、`_on_pause_pressed()`、`_on_pause_restarted()` ➔ 保留在 `BoardView`（生命周期/弹窗门面）

### 5.2 必须保留的成员引用与缓存代理
1. **Presenter 实例暴露**：
   - 保留 `terrain_presenter`、`river_presenter`、`workshop_presenter`、`hand_presenter`、`revival_coordinator`（被 `test_qa_bug_77` 等直接访问）；
   - 新增暴露 `top_bar_presenter`、`seat_presenter`、`feedback_presenter`、`input_router`。
2. **核心与弹窗引用**：
   - `engine`、`state_machine`、`sync_controller`、`pause_dialog`、`vortex_inspect_dialog`、`ghost_reveal_dialog`、`hover_tooltip`、`_is_restarting`。
3. **节点引用与缓存容器（共享引用 + Property Getter 代理）**：
   - 共享数组/字典：`field_slot_nodes`、`river_slot_nodes`、`row_eternal_nodes`、`eternal_view_nodes`、`seat_panel_nodes`、`hand_card_nodes`、`heart_token_nodes`、`jewel_token_nodes`、`star_token_nodes`、`recipe_buttons`（由 `BoardView` 持有容器对象引用并在 `setup(refs)` 时传入对应 Presenter 读写，外部测试直接读取 `board_view.seat_panel_nodes` 等与重构前完全一致，零额外拷贝）。
   - Property Getter/Setter 委托：
     - `pending_revival_row` / `pending_revival_candidates` ➔ 委托至 `revival_coordinator`（维持现状）；
     - `camp_guidance_banner` / `camp_guidance_label` ➔ `get:` 委托至 `feedback_presenter`；
     - `_last_available_hearts` ➔ `get:/set:` 委托至 `seat_presenter`。
   - `@onready` 节点属性保留名（全部改用 `%UniqueName` 绑定，见第 6 章）：外部测试直接访问的 `btn_mode_*`、`btn_confirm_*`、`btn_cancel_action`、`btn_recipe_*`、`stage_ability_slot`、`ability_slot_label`、`vortex_slot`、`vortex_slot_label`、`rule_explanation_label`、`left_seats_container`、`right_seats_container`、`center_hand_area`、`hand_container`、`solo_golems_tray`、`river_*`、`row_*`、`seal_bonus_0`、`jewel_grid`、`jewel_count_label`、`heart_tray`、`heart_count_label`、`pause_button`、`revival_area` 均保留同名属性声明。

---

## 6. 节点引用规范与 `.tscn` 风险防范

### 6.1 `%UniqueName` 替代长路径清单
在 `scenes/board/BoardView.tscn` 中，为以下关键交互/展示节点启用场景唯一名（`unique_name_in_owner = true`），`BoardView.gd` 中的 `@onready` 全面从 `$RootMargin/...` 改为 `%UniqueName`：

| 分区 | 需标记 `unique_name_in_owner = true` 的节点（`.tscn` 原节点名 ➔ `%引用名`） |
| :--- | :--- |
| **顶部 A 区** | `StageTitleLabel`, `TurnLabel`, `ResetButton`, `PauseButton`, `RevivalAreaView` |
| **左侧 B 区** | `LeftJewelWorkshop`, `JewelCountLabel`, `JewelGrid`, `RecipeColumns`, `BtnConfirmCraft`, `EternalsFallbackContainer`, `BtnRecipe1` ~ `BtnRecipe8` |
| **中央 C 区** | `CenterFieldPanel`, `Row0/Tag` (需保持父子路径不变，用显式分组名或保留直接子路径 `%Row0Tag`? ⚠️ 见下方约束！), `Row0/Slots`, `Row0/Eternals0`, `SealBonus0`, `Row1/Slots`, `Row1/Eternals1`, `HeartLabel`, `HeartBox`, `SealBonus1`, `Row2/Slots`, `Row2/Eternals2`, `SealBonus2` |
| **右侧 D 区** | `RightObjectivePanel`, `StarTrack`, `StageAbilitySlot`, `AbilitySlotLabel`, `VortexSlot`, `VortexSlotLabel`, `BtnPlayMode`, `BtnCraftMode`, `BtnGiveMode`, `BtnCancel`, `GiveSubPanel`, `TargetLabel`, `BtnConfirmGive`, `RuleLabel` |
| **底部 E 区** | `RiverSection`, `RiverSlots`, `RiverCountLabel`, `RarePreviewLabel`, `LeftSeatsBox`, `RightSeatsBox`, `CenterHandArea`, `HandTitle`, `HandCards`, `SoloGolemsTray`, `UniversalHoverTooltip` |

> ⚠️ **极高危陷阱防范：`Row0/Tag`、`Row0/Slots`、`Row1/Tag`、`Row1/Slots`、`Row2/Tag`、`Row2/Slots` 同名冲突！**  
> 在 Godot 4 中，`%UniqueName` 要求同一场景内**节点名称全局唯一**；而 `Row0`、`Row1`、`Row2` 下均有同名子节点 `Tag` 和 `Slots`！若直接改名节点（如把 `Tag` 改成 `Row0Tag`），可能会影响现有按路径查找的外部代码或样式假设。  
> **安全落地解法**：
> 1. `Row0`、`Row1`、`Row2` 这 3 个父行节点自身名称唯一，直接对 `Row0`、`Row1`、`Row2` 启用 `unique_name_in_owner = true`（`%Row0`, `%Row1`, `%Row2`），再在代码里用 `%Row0.get_node("Tag")`、`%Row0.get_node("Slots")` 读取（或仅在确认没有任何测试用 `Row0/Tag` 硬编码路径后才改名；经当前全仓扫描，外部测试只访问 `board.row_camp_tag` 等变量名，但 `Row0`/`Row1`/`Row2` 上打 `%UniqueName` 既零风险改名又消除了 `RootMargin/MainVBox/BodyHBox/CenterFieldPanel/Margin/VBox/` 7 层脆弱路径！）。
> 2. 同样，若 `RecipeBox/Label` 等无脚本引用节点无需暴露，不打 `%UniqueName`。

### 6.2 `.tscn` 安全约束与 Headless 不进树兜底
1. **严禁破坏节点树层级与原节点名**：`tests/qa/test_qa_task_93_river_rare_highlight_cleanup.gd:334` 等测试仍直接执行 `board.get_node("RootMargin/MainVBox/BottomArea/Margin/HBox/VSeparator")` 和 `get_node("RootMargin/MainVBox/BottomArea/Margin/HBox/RiverSection")`。启用 `unique_name_in_owner = true` 仅向 `.tscn` 节点属性追加一行，**不改变任何父子层级与节点名称**。
2. **保留轻量 `_resolve_unique_nodes()` 替代 137 行 `_ensure_nodes()`**：部分测试实例化 `BoardView.tscn` 后**未入树**即调用 `board_view.setup(engine)`（此时 `@onready` 尚未运行）。因此 `BoardView.gd` 保留一个约 25~35 行的表驱动 `_resolve_unique_nodes()`（仅检查 `turn_label == null` 等时通过 `get_node_or_null("%UniqueName")` 一次性补齐绑定，彻底消灭 137 行长路径重复字符串）。
3. **AGENTS.md 第七章并发冲突防范**：`#104` 全程由 `ui_dev_agent` 在独立 Git worktree 分支（如 `refactor/104-boardview-presenters`）中实施，Core Dev 禁止碰 `BoardView.tscn`；`BoardView.tscn` 的 `unique_name_in_owner = true` 改动集中在 Phase 1 一次完成，后续 Phase 2~4 仅修改 `.gd` 脚本，最大化降低冲突面。

---

## 7. `BoardView.gd` 瘦身目标架构与行数预算

重构后的 `BoardView.gd` 退化为纯**场景外壳与调度外观（Thin Facade + Lifecycle Coordinator）**，严禁包含业务拼接文案、布局计算、规则分支判断或直接构建子槽位循环：

| 模块区块 | 职责内容 | 预算行数 |
| :--- | :--- | :---: |
| **类头、信号与预制体** | `class_name BoardView`, `extends Control`, 3 个对外信号, 必需 `PREFAB_*` 与 Presenter `preload` | ~25 行 |
| **Presenter 与兼容性字段** | 9 个 Presenter/Router 引用、共享缓存字典/数组（供门面兼容）、`@onready` `%UniqueName` 紧凑声明、2 组 `get/set` 代理 | ~115 行 |
| **生命周期与同步屏障** | `_ready()`, `_sync_ui_layers()`, `_exit_tree()`（循环 `dispose()` 所有 Presenter + 销毁弹窗）, `setup()`, `set_presentation_sync_controller()`, `acquire/release_presentation_ticket()` | ~75 行 |
| **组装与统一分发** | `_resolve_unique_nodes()`（表驱动）, `_init_presenters()`（构造并组装 `refs` 字典）, `refresh_all()`（遍历 Presenter 数组依次 `p.render(st)`） | ~65 行 |
| **事件桥接与弹窗门面** | `GameEvents` 与 `InputStateMachine` 信号转发给各 Presenter、弹窗开启（`PauseDialog` / `VortexInspectDialog` / `GhostRevealDialog`）、`show_tooltip` / `hide_tooltip`、少量测试兼容单行委托方法 | ~85 行 |
| **总计** | **目标严控在 350 ~ 370 行（硬性验收上限 ≤ 400 行）** | **~365 行** |

---

## 8. 分阶段实施路线图（供 Coordinator 拆单与 UI Dev 落地）

建议在独立 worktree 中分 4 个渐进提交点实施，每完成一个阶段即执行 `godot --headless --script res://tests/run_all_tests.gd -- --suite=ui` 与 `--suite=bugfix` 验证：

1. **Stage 1（基类与节点唯一名底座）**：
   - 新建 `scenes/board/presenters/BoardPresenterBase.gd`；
   - 更新 `scenes/board/BoardView.tscn` 补充 `unique_name_in_owner = true`（不改节点名与层级）；
   - 将 `BoardView.gd` 的 `@onready` 切换为 `%UniqueName` 并用表驱动 `_resolve_unique_nodes()` 替换 137 行 `_ensure_nodes()`，删除 `BoardView.gd` 冗余的 `TERRAIN_DISPLAY_CONFIG`。
2. **Stage 2（新拆出 TopBar / Seat / Feedback 三大展示 Presenter）**：
   - 新建 `BoardTopBarPresenter.gd`、`BoardSeatPresenter.gd`、`BoardFeedbackPresenter.gd`（均继承 `BoardPresenterBase`）；
   - 迁出 `BoardView.gd` 顶部信息/星轨/能力收集/弃牌区展示、两翼席位构建与心心脉冲同步、规则反馈与营地横幅逻辑；保持门面属性兼容。
3. **Stage 3（拆出 InputRouter 与收口既有 5 个 Presenter）**：
   - 新建 `BoardInputRouter.gd` 接管所有按钮、快捷键与点击路由；
   - 将 C 分区场地 3x4 卡槽构建、石门封印文案与合法高亮迁入 `BoardTerrainPresenter.gd`；
   - 将 `Hand`、`River`、`Terrain`、`Workshop`、`RevivalCoordinator` 全部改为 `extends BoardPresenterBase` 并实现统一 `setup(refs)` / `render(state)` / `dispose()`，切断所有 Presenter 对兄弟区与 `view.on_feedback_updated` 的直接强引用，修复 `_setup_hover_tips()` 历史嵌套 Bug。
4. **Stage 4（终极瘦身清理与全量回归）**：
   - 清理 `BoardView.gd` 死代码与冗余辅助函数，验证 `BoardView.gd <= 400` 行；
   - 跑通全量 `--suite=core`、`--suite=ui`、`--suite=bugfix`、`--suite=qa` 及几何审计 `test_qa_geometry_audit.gd`。

---

## 9. 验收标准 (Acceptance Criteria)

### AC-1：体量与节点引用规范达标
- `scenes/board/BoardView.gd` 物理总行数 **≤ 400 行**；
- `BoardView.gd` 与 `scenes/board/presenters/*.gd` 中 `$RootMargin/` 及多层级路径 `get_node("RootMargin/...")` 出现次数为 **0**；
- `BoardView.tscn` 原始节点树结构与节点名称保持不变，所有关键节点已启用 `unique_name_in_owner = true`。

### AC-2：Presenter 统一契约与隔离性达标
- 全部 9 个 Presenter（`TopBar`、`Seat`、`Feedback`、`InputRouter`、`Terrain`、`River`、`Workshop`、`Hand`、`RevivalCoordinator`）均继承 `BoardPresenterBase`，并完整实现 `_on_setup(refs)`、`_on_render(state)`、`_on_dispose()`；
- 静态扫描 `scenes/board/presenters/*.gd`：**任意 Presenter 文件内不得出现其他 Presenter 类名或 `board_view.<other>_presenter` 跨区调用**；
- 实例化 `BoardView` ➔ `setup(engine)` ➔ `queue_free()`（及重复重开 3 次）无残留 Tween 报错、无信号重复连接或野指针泄漏。

### AC-3：全量自动化测试零回归与历史 Bug 修复验证
- 运行 `run_all_tests.gd` 全量 4 大套件（`core`、`ui`、`bugfix`、`qa`），**通过率 100%**，总通过断言数不低于重构前基线；
- 几何审计测试 `tests/qa/test_qa_geometry_audit.gd` **100% PASS**；
- 修复 `_setup_hover_tips()` 嵌套缺陷后，悬停 `river_slots_container`、`heart_count_label`、`star_track_box` 均可正确触发 `show_tooltip()`（无需预先悬停配方按钮）。

### AC-4：外部测试与不进树实例化向后兼容
- 外部测试直接访问 `board_view.hand_presenter`、`board_view.river_presenter`、`board_view.workshop_presenter`、`board_view.seat_panel_nodes`、`board_view.field_slot_nodes`、`board_view.river_slot_nodes`、`board_view.recipe_buttons`、`board_view.btn_mode_*`、`board_view.on_feedback_updated(...)` 全部保持原有类型与行为；
- 未入树（未触发 `_ready()`）直接调用 `PREFAB_BOARD_VIEW.instantiate()` + `board_view.setup(engine)` 的 headless 测试用例 100% 正常初始化不报空引用错误。

---

## 10. `ADMIN-无需验收` 评估结论

- **评估建议**：**建议申请 `ADMIN-无需验收`**（仅限重构严格保持零视觉、零布局、零规则、零交互变化的前提下）。
- **依据**：对照 [Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md) 第四章，本单属于**纯内部表现层代码结构重构**（职责拆解、统一 Presenter 基类、节点引用替换），不新增玩家可见玩法、不修改卡牌/地形/星级数值、不改变任何像素布局或动效参数。
- **例外触发条件**：若 QA 验证期间发现因修复 `_setup_hover_tips()` 嵌套 Bug 而使河道/心心/星轨 Hover 提示框在新局首次触发时出现遮挡或交互感知变化，或 `UIGeometryAuditor` 报出布局偏移，则须由 Coordinator 取消免验并转入 `05 产品验收` 提请 Admin 实机确认。
