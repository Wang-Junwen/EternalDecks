# PRD #99：全项目模态弹窗与遮罩 CanvasLayer 渲染层级统一治理

> **任务编号**：Vikunja Task #99  
> **文档状态**：技术规范定稿（待转交 UI Dev 实现）  
> **设计负责人**：`designer_agent`  
> **来源背景**：衍生自 Bug #97 RCA 报告（`BUG_WITH_TECH_IMPROVEMENT` 双轨分流）  
> **规则母本影响**：纯底层 UI 渲染架构治理，**零规则改动、零玩家可见玩法变更**

---

## 1. 背景与架构痛点

Bug #97 暴露出当前项目 UI 层级管理的系统性隐患：全项目所有模态弹窗与全屏遮罩均作为普通 `Control` 与主视图同级（或直接作为主视图子节点）挂载，共享默认 `CanvasLayer`（`layer = 0`）与默认 `z_index = 0`。

经全项目 `scenes/` 与 `scripts/presentation/` 全面审计，当前存在 **5 处具体层级隐患**：

1. **主场景无 `CanvasLayer` 隔离（`scenes/main/Main.gd`）**：`BoardView` 与 `TurnHandoverOverlay`、`PauseDialog`、`GameOverDialog`、`RuleHandbookDialog` 全部直接 `add_child` 到 `Main` 下，任何棋盘子节点抬高 `z_index`（如 `EternalCardView.tscn:232` 的 `z_index = 20`、曾导致 Bug #97 的 `CardSlot` 叠牌、或 `CardAnimator.gd:269` 的 `jewel_fx.z_index = 100`）均有穿透模态遮罩的风险。
2. **选关界面同样存在悬停穿透风险（`scenes/stages/StageSelectScreen.gd` & `StageCard.gd:282`）**：`StageCard` 悬停时设置 `z_index = 10`，而 `StageBriefingDialog`、`StageDetailsPanel`、`DifficultyDialog` 均作为普通 `Control` 挂载在 `StageSelectScreen` 下（`z_index = 0`）。
3. **跨层 `z_index` 混战**：`CardAnimator` 飞行特效 `jewel_fx.z_index = 100` 与 `UniversalHoverTooltip.z_index = 100` 数值冲突；Bug #97 临时补丁将 `TurnHandoverOverlay.z_index` 设为 `500`，若未来弹窗继续靠增大 `z_index` 军备竞赛将彻底失控。
4. **`PauseDialog` 存在双重实例化冗余**：`Main.gd:109` 在 `start_gameplay()` 已实例化并挂载了 `pause_dialog`，但 `BoardView.gd:933` 在 `_on_pause_pressed()` 中又自行懒加载了第二个 `pause_dialog` 挂在 `BoardView` 内部。
5. **弹窗打开时未统一清场 Tooltip**：打开模态遮罩或切人隐私遮罩时，若底层残留 `UniversalHoverTooltip`，可能悬浮在遮罩之上或出现错位。

---

## 2. 全项目统一 `CanvasLayer` 分层规范

建立全项目唯一真理之源 `scripts/presentation/UILayers.gd`（`class_name UILayers`），利用 Godot 4 `CanvasLayer.layer` 的物理隔离特性——**高层 `CanvasLayer` 永远渲染并优先截获输入于低层之上，完全免疫低层任意子节点的 `z_index`（哪怕 `z_index = 4096` 也绝对无法穿透）**。

### 2.1 五级标准渲染层级表

| 常量标识 | `layer` 数值 | `Main` 常驻容器名 | 归属节点与组件清单 | 职责边界与隔离铁律 |
| :--- | :---: | :--- | :--- | :--- |
| `UILayers.LAYER_SCREEN` | **`0`** | `ScreenLayer` | `TitleScreen`、`StageSelectScreen`、`BoardView` | 主业务界面层；内部可自由使用局部 `z_index`（如 `StageCard` 悬停 `10`、`EternalCardView` 角标 `20`），绝不影响上层 |
| `UILayers.LAYER_FX` | **`10`** | `FXLayer` | `CardAnimator` 跨区飞行/粒子特效（如 `jewel_fx`、未来清河/抽牌飞行特效） | 特效演出层；严格覆盖棋盘所有面板与卡牌，严格位于全部模态弹窗与隐私遮罩之下 |
| `UILayers.LAYER_MODAL` | **`50`** | `ModalLayer` | `PauseDialog`、`GameOverDialog`、`RuleHandbookDialog`、`VortexInspectDialog`、`PlayerCountModal`、`StageBriefingDialog`、`StageDetailsPanel`、`DifficultyDialog` | 常规全屏模态弹窗层；所有弹窗根节点保持 `Control` 全屏铺满且 `mouse_filter = MOUSE_FILTER_STOP`，彻底拦截底层棋盘点击 |
| `UILayers.LAYER_HANDOVER` | **`70`** | `HandoverLayer` | `TurnHandoverOverlay` | Pass-and-Play 本地多人隐私防窥交接层；严格高于普通弹窗（如 `VortexInspectDialog` 淡出瞬间）与全部特效，杜绝手牌泄密 |
| `UILayers.LAYER_TOOLTIP` | **`100`** | `TooltipLayer` | `UniversalHoverTooltip` | 全局悬浮检视提示层；保持 `mouse_filter = MOUSE_FILTER_IGNORE`，严格置顶防截断；全屏弹窗/隐私遮罩激活时须主动隐藏 Tooltip |

> **坐标系一致性保证**：所有 `CanvasLayer` 均保持默认 `follow_viewport_enabled = false`、`offset = Vector2.ZERO`、`scale = Vector2.ONE`、`rotation = 0.0`，确保 `Control.global_position` 与视口坐标 1:1 对齐，`UniversalHoverTooltip` 九宫格避让算法及 `CardAnimator` 全局坐标飞行轨迹无需改动即可精准工作。

---

## 3. 无破坏迁移架构方案（兼容全量独立单测）

现有 40+ 自动化测试套件中，存在大量**脱离 `Main` 单独实例化 `BoardView` / `TitleScreen` / `StageSelectScreen`** 的单元测试。因此架构迁移必须遵循**“中心归口 + 独立兜底 + 引用零破坏”**三大原则：

### 3.1 新建 `scripts/presentation/UILayers.gd` 契约工具

```gdscript
class_name UILayers
extends RefCounted

const LAYER_SCREEN: int = 0
const LAYER_FX: int = 10
const LAYER_MODAL: int = 50
const LAYER_HANDOVER: int = 70
const LAYER_TOOLTIP: int = 100

const LAYER_NODE_NAMES: Dictionary = {
	LAYER_SCREEN: &"ScreenLayer",
	LAYER_FX: &"FXLayer",
	LAYER_MODAL: &"ModalLayer",
	LAYER_HANDOVER: &"HandoverLayer",
	LAYER_TOOLTIP: &"TooltipLayer",
}
```

提供两个核心静态工具方法：
1. **`static func resolve_layer(context_node: Node, layer_id: int) -> CanvasLayer`**：
   - 向上追溯节点树查找实现了 `get_ui_layer(layer_id: int) -> CanvasLayer` 的根宿主（即 `Main`）；
   - 若找到（正常运行环境 / 集成测试），直接返回 `Main` 对应的常驻 `CanvasLayer`；
   - 若未找到（如单元测试独立实例化 `BoardView` / `StageSelectScreen`），则在 `context_node` 自身下查找或懒创建一个名为 `LocalLayer_<layer_id>`、`layer = layer_id` 的本地 `CanvasLayer` 并返回。
2. **`static func mount_to_layer(context_node: Node, target: Node, layer_id: int) -> CanvasLayer`**：
   - 调用 `resolve_layer()` 获取目标 `CanvasLayer`，若 `target` 已有父级则安全 `reparent` 或 `remove_child` 后挂载至该层并返回该 `CanvasLayer`。
3. **`static func get_effective_canvas_layer(node: Node) -> int`**：
   - 沿父链向上查找最近的 `CanvasLayer` 祖先并返回其 `layer` 值（无则返回 `0`），供自动化测试与 UI 审计引擎直接断言任意节点的物理渲染层级！

### 3.2 `Main.tscn` / `Main.gd` 常驻五层容器改造

1. 在 `Main._ready()`（或 `Main.tscn`）中初始化并常驻 5 个 `CanvasLayer` 子节点：`ScreenLayer (0)`、`FXLayer (10)`、`ModalLayer (50)`、`HandoverLayer (70)`、`TooltipLayer (100)`，并提供 `func get_ui_layer(layer_id: int) -> CanvasLayer`。
2. **严防 `_clear_screens()` 误删常驻层**：
   - 将 `_clear_screens()` 改造为遍历 5 个常驻 `CanvasLayer` 并 `queue_free()` 其内部的动态子节点（**绝不销毁 5 个 `CanvasLayer` 容器本身**），同时置空对应成员变量引用（`board_view = null` 等）。
3. **统一挂载归口**：
   - `title_screen`、`stage_select_screen`、`board_view` ➔ `ScreenLayer (0)`；
   - `pause_dialog`、`game_over_dialog`、`rule_handbook_dialog` ➔ `ModalLayer (50)`；
   - `handover_overlay` ➔ `HandoverLayer (70)`。
4. **消除 `PauseDialog` 双重实例化**：
   - `BoardView` 新增信号 `signal pause_requested()`；
   - `BoardView._on_pause_pressed()`：若 `pause_requested` 已连接（`Main` 托管模式），直接 emit 信号由 `Main` 统一打开 `ModalLayer` 中的 `pause_dialog`（同时将 `board_view.pause_dialog` 同步指向 `Main.pause_dialog` 以兼容既有属性访问）；若未连接（独立单测模式），则懒加载本地 `pause_dialog` 并通过 `UILayers.mount_to_layer(self, pause_dialog, UILayers.LAYER_MODAL)` 挂载。

### 3.3 子场景弹窗、Tooltip 与 VFX 迁移清单

| 宿主场景 | 组件 | 目标层级 | 生命周期与清理要求 |
| :--- | :--- | :---: | :--- |
| `BoardView` | `VortexInspectDialog` | `LAYER_MODAL (50)` | 首次打开时 `UILayers.mount_to_layer(self, vortex_inspect_dialog, UILayers.LAYER_MODAL)`；`BoardView._exit_tree()` 中安全释放 `vortex_inspect_dialog` |
| `BoardView` | `UniversalHoverTooltip` | `LAYER_TOOLTIP (100)` | `_do_setup()` / `_ensure_nodes()` 时挂载至 `LAYER_TOOLTIP (100)`；`BoardView._exit_tree()` 中安全释放；打开 `PauseDialog` / `VortexInspectDialog` / `TurnHandoverOverlay` 时主动调用 `hide_tooltip()` |
| `TitleScreen` | `PlayerCountModal` | `LAYER_MODAL (50)` | `_ensure_player_count_modal()` 中挂载至 `LAYER_MODAL (50)`；`_exit_tree()` 安全清理 |
| `StageSelectScreen` | `StageBriefingDialog`, `StageDetailsPanel`, `DifficultyDialog` | `LAYER_MODAL (50)` | 均挂载至 `LAYER_MODAL (50)`，彻底免疫 `StageCard` 悬停 `z_index = 10`；`_exit_tree()` 安全清理 |
| `CardAnimator` | `animate_jewel_fly_and_purify()` 生成的 `jewel_fx` | `LAYER_FX (10)` | 通过 `UILayers.mount_to_layer(parent_container, jewel_fx, UILayers.LAYER_FX)` 挂载，移除硬编码 `jewel_fx.z_index = 100`（设为 `0`） |

### 3.4 既有测试兼容性说明

- **所有成员变量引用 100% 保持原名不变**：`main.board_view`、`main.handover_overlay`、`main.pause_dialog`、`main.game_over_dialog`、`main.rule_handbook_dialog`、`board.hover_tooltip`、`board.vortex_inspect_dialog`、`board.pause_dialog`、`title_screen.player_count_modal`、`stage_select_screen.stage_briefing_dialog` 等全部保留。
- **Bug #97 防回归测试兼容提示**：`tests/bugfix/test_bug_97_river_rare_z_order.gd` 中若存在对 `TurnHandoverOverlay.z_index` 的断言，可保留 `TurnHandoverOverlay` 的防御性 `z_index` 或由 UI Dev/QA 同步升级为同时校验 `UILayers.get_effective_canvas_layer(handover_overlay) > UILayers.get_effective_canvas_layer(card_view)`，不得破坏既有绿灯基线。

---

## 4. 验收标准 (Acceptance Criteria)

- [ ] **AC-1（五级分层契约落盘）**：`scripts/presentation/UILayers.gd` 存在且完整定义 `LAYER_SCREEN (0)`、`LAYER_FX (10)`、`LAYER_MODAL (50)`、`LAYER_HANDOVER (70)`、`LAYER_TOOLTIP (100)` 及 `resolve_layer` / `mount_to_layer` / `get_effective_canvas_layer` 工具方法。
- [ ] **AC-2（Main 节点树物理隔离与切屏无泄漏）**：实例化 `Main` 并依次执行 `show_title_screen()` ➔ `show_stage_select_screen()` ➔ `start_gameplay()` ➔ `show_title_screen()`，5 个常驻 `CanvasLayer` 始终存在且 `layer` 值严格为 `0 / 10 / 50 / 70 / 100`，切屏后无孤立残留弹窗节点。
- [ ] **AC-3（全量弹窗归层与防穿透极限打压）**：
  - 将 `BoardView` 内部任意节点（含河流 R 牌与 `EternalCardView`）强行抬升至 `z_index = 4000`；
  - 断言 `TurnHandoverOverlay`（`layer = 70`）、`PauseDialog` / `GameOverDialog` / `VortexInspectDialog` / `RuleHandbookDialog`（`layer = 50`）的 `get_effective_canvas_layer()` 均严格高于 `BoardView`（`layer = 0`）与 `FXLayer`（`layer = 10`）；
  - 断言 `StageBriefingDialog` / `DifficultyDialog`（`layer = 50`）严格高于悬停态 `StageCard`（`layer = 0`, `z_index = 10`）。
- [ ] **AC-4（单一 PauseDialog 与 Tooltip 顶层规范）**：在 `Main` 托管模式下点击 `BoardView` 暂停按钮，场景树中仅存在 1 个 `PauseDialog` 实例且位于 `ModalLayer (50)`；`UniversalHoverTooltip` 位于 `TooltipLayer (100)` 且在弹窗/交接遮罩打开时自动隐藏。
- [ ] **AC-5（独立实例化向后兼容）**：脱离 `Main` 单独实例化 `BoardView`、`TitleScreen`、`StageSelectScreen` 时，弹窗、Tooltip 与 VFX 均能自动降级挂载至本地同层级 `CanvasLayer`，无空指针错误，全量既有自动化测试（`--suite=core/ui/bugfix/qa`）100% PASS。

---

## 5. Admin 验收与派单建议

- **建议派单**：全量由 **`ui_dev_agent`** 独立实施（不涉及 `scripts/core/` 核心规则逻辑），完成后由 `qa_agent` 执行全量回归与层级防穿透专项验证。
- **Admin 验收评估**：本任务为纯底层 UI 渲染层级架构重构，无玩法、规则、数值或视觉样式变更，**建议 Coordinator 为 Task #99 挂载 `ADMIN-无需验收` 标签**，待 QA 全量自动化验证 `QA-PASS` 后直接合并封版。
