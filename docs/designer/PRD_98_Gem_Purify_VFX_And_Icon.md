# 《永恒牌》（Eternal Decks）宝石净化动效重构与全局 💎 图标统一规范 PRD
### Jewel Purification VFX & Unified 💎 Icon Specification PRD
*(Task #98: 宝石飞向诅咒位置并消散净化、移除永恒者立绘遮挡、全局统一宝石图标为 💎 并接入 #94 动画阻塞同步)*

> **文档状态**：APPROVED (Ready for Development)  
> **文档版本**：v1.0.0  
> **关联任务**：Vikunja Task #98（Admin 实机体验优化）  
> **前置/联合依赖**：[PRD_94_Animation_State_Sync.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_94_Animation_State_Sync.md)（Task #94 表现层动画与状态机流转阻塞同步架构）  
> **设计责任人**：产品与规则设计专家 (`designer_agent`)  
> **面向对象**：主控主程 (`coordinator_agent`)、界面交互开发 (`ui_dev_agent`)、质量保证 (`qa_agent`)  
> **母本真理源**：`docs/official_rules/Official_Rulebook_Master_Transcription.md`（第 6.3 节 合成宝石与供奉解咒）

---

## 一、 问题背景与 Admin 原话反馈

### 1.1 Admin 反馈摘要（Vikunja Task #98）
> 1. “宝石配方成功后，应该飞到 **‘诅咒’的位置** 消失，诅咒被净化。现在是宝石 icon 一直在永恒者之上覆盖；”
> 2. “同时宝石的 icon，必须和配方里的宝石 icon 保持一致，把配方里的宝石改为 `💎` 吧。”

### 1.2 现状源码根因定位
| 问题点 | 当前源码位置 | 现状问题 |
| :--- | :--- | :--- |
| **宝石常驻覆盖永恒者立绘** | `scenes/board/RevivalAreaView.gd:179-184, 334-335` | `PortraitCenter` 中挂载了 `JewelBadge`（`Label("💎")`），净化后置为 `visible = true`，直接压在神明图腾 `TotemIcon` 正中央且永久不消失。 |
| **飞行终点错误（飞向卡片中心而非诅咒位置）** | `scenes/board/BoardView.gd:694-699`<br>`scripts/presentation/CardAnimator.gd:275` | 飞行目标取的是 `revival_area.slot_panels[slot_idx]` 的几何中心（即立绘中心），而非神座卡片下方的诅咒文本区域（`EternalName` / `CurseLabel`）。 |
| **飞行起点偏离配方槽位** | `scenes/board/BoardView.gd:696` | 飞行起点固定取 `btn_confirm_craft.global_position`，视觉上并非从玩家刚合成的那颗配方宝石飞出。 |
| **飞行时长过短且未阻塞回合流转** | `scenes/board/BoardView.gd:702`<br>`scripts/presentation/CardAnimator.gd:257-297` | 飞行仅 `0.35s`，且与回合切换并发，导致多人模式下交接弹窗瞬间遮盖特效（由 #94 架构根本解决）。 |
| **配方宝石图标与飞行宝石图标割裂** | `scenes/board/presenters/BoardWorkshopPresenter.gd:47-63`<br>`scenes/components/ResourceToken.gd:180-200` | 配方按钮内的 `JewelToken` 由 `ResourceToken._draw_jewel()` 手绘为绿色六边形，而飞行特效、提示文案全部使用蓝色钻石 Emoji `💎`，视觉完全不统一。 |
| **女巫能力卡净化缺失飞行动效** | `scenes/board/BoardView.gd:687` | 仅对 `cmd is CraftJewelCommand` 触发宝石飞行，女巫能力卡（`ABILITY_WITCH`）走 `PlayCardCommand` 净化永恒者时没有宝石飞行净化表现。 |

---

## 二、 宝石净化飞行动效与诅咒消散视觉规格

### 2.1 锚点精准定位规范

1. **飞行起点锚点 (`start_pos`)**：
   - 优先获取本次合成/女巫能力消耗的配方按钮 `recipe_buttons[recipe_id]` 内部 `JewelToken` 的全局中心坐标：`jewel_tok.global_position + jewel_tok.size * 0.5`；
   - 若配方按钮不可用或未在场景树中，兜底取 `btn_confirm_craft` 中心；再兜底取宝石工坊面板中心。
2. **飞行目标锚点 (`target_pos` —— 诅咒位置)**：
   - 在 `RevivalAreaView.gd` 中新增标准锚点接口：
     ```gdscript
     ## 获取指定神座的“诅咒区域”全局中心坐标（用于宝石飞行净化终点）
     func get_curse_anchor_global_pos(slot_index: int) -> Vector2

     ## 获取指定神座的诅咒显示控件节点（用于命中净化爆光与文字刷新反馈）
     func get_curse_area_node(slot_index: int) -> Control
     ```
   - **定位算法**：取目标神座 `slot_panels[slot_index]` 内 `EternalName`（诅咒名称条，如 `▲ 灰烬禁制`）与 `CurseLabel`（诅咒规则条，如 `禁止出数字 1`）联合区域的垂直与水平中心点：
     - 若 `curse_lbl` 与 `name_lbl` 均有效且在树中：`target_pos = (name_lbl.global_position + name_lbl.size * 0.5 + curse_lbl.global_position + curse_lbl.size * 0.5) * 0.5`；
     - 兜底取 `curse_lbl.global_position + curse_lbl.size * 0.5`；再兜底取 `slot_p.global_position + Vector2(slot_p.size.x * 0.5, slot_p.size.y * 0.78)`（卡片下四分之一诅咒区）。

### 2.2 四阶段净化动效时序（总时长 `~0.95s`，严丝合缝衔接 #94）

```mermaid
gantt
    title 宝石净化飞向诅咒位置并消散时序 (总长 0.95s)
    dateFormat x
    axisFormat %Lms

    section 飞行体 (💎)
    阶段1 配方起飞微蓄力放大 (0.8->1.25)   :a1, 0, 120
    阶段2 抛物弧线飞向诅咒锚点 (0.48s)     :a2, 120, 480
    阶段3 命中诅咒爆散消散并销毁 (queue_free) :a3, 600, 200

    section 目标神座诅咒区
    诅咒态保持 (避免提前跳变)               :b1, 0, 600
    命中瞬间切换为净化态 + 翡翠光晕脉冲     :b2, 600, 350

    section 状态机同步 (#94)
    PresentationSyncController 票据锁定     :c1, 0, 950
    释放票据 -> 推进回合/弹交接屏或结算     :milestone, c2, 950, 0
```

详细视觉参数规格：
1. **动画开始前（T = 0.00s）**：
   - `BoardView` 向 `PresentationSyncController` 申请票据：`var ticket_id := sync_controller.acquire_ticket("jewel_purify", 2.5)`；
   - **关键防跳变细节**：在宝石飞抵诅咒位置**之前**（`0.00s ~ 0.60s`），目标神座在视觉上应**延迟刷新为净化态**（或仅先刷新左侧配方按钮的 `💎` 为已消耗暗态，延后到 T = 0.60s 命中瞬间再刷新目标神座为已净化），让玩家亲眼看到「红色诅咒被飞来的 `💎` 击中并净化」的因果连贯性！
2. **阶段 1：起飞蓄力（`0.00s -> 0.12s`）**：
   - 在 `BoardView` 顶层（`z_index = 120`，`mouse_filter = MOUSE_FILTER_IGNORE`）创建飞行节点 `Label`，文本为 `"💎"`，字号 `24px`；
   - 初始位置位于起点锚点中心，缩放从 `Vector2(0.8, 0.8)` 弹性放大至 `Vector2(1.25, 1.25)`（`TRANS_BACK / EASE_OUT`）。
3. **阶段 2：弧线飞行（`0.12s -> 0.60s`，时长 `0.48s`）**：
   - 沿平滑二次贝塞尔弧线（控制点位于起点与终点中点上方/侧方偏移 `Vector2(0, -60)`）飞向 `target_pos`（目标神座的诅咒位置）；
   - 飞行中伴随轻微缩放律动（峰值 `1.35`，抵达前收束至 `1.15`），视觉轨迹清晰从容，不再一闪而过。
4. **阶段 3：命中诅咒与宝石消散（`0.60s -> 0.80s`，时长 `0.20s`）**：
   - 抵达 `target_pos` 瞬间：
     - 飞行 `💎` 快速放大至 `Vector2(1.85, 1.85)` 同时 `modulate:a` 淡出至 `0.0`，结束后立即 `queue_free()` **彻底消失**；
     - 在诅咒位置同步生成一圈程序化青翠净化微光闪耀（或对目标诅咒区触发高光爆闪 `Color(1.6, 2.0, 1.6, 1.0)` -> `Color.WHITE`）；
     - **就在此时（T = 0.60s）**刷新神座状态（`revival_area.refresh_view()`）：诅咒红字切换为清透翡翠绿净化态（见 2.3 节）。
5. **阶段 4：净化余韵与票据释放（`0.80s -> 0.95s`，时长 `0.15s`）**：
   - 目标神座卡片执行柔和弹性确认脉冲（`scale: 1.0 -> 1.06 -> 1.0`），让玩家确认净化完成；
   - 动画全部完毕后，调用 `refresh_all()`（确保星标等全局 UI 完全一致）并调用 `sync_controller.release_ticket(ticket_id)`；
   - **#94 同步器随即解除输入锁并放行状态机**，随后才弹出下一位玩家的 `TurnHandoverOverlay` 或胜负 `GameOverDialog`！

### 2.3 净化后神座卡片与永恒者立绘清洁规范（严禁宝石常驻覆盖）

1. **`scenes/board/RevivalAreaView.gd`**：
   - 当 `et.status == EternalState.Status.PURIFIED` 时：
     - **`jewel_badge.visible` 必须为 `false`**（严禁在 `PortraitCenter` / `TotemIcon` 之上显示常驻 `💎` 覆盖立绘！保留 `JewelBadge` 节点定义但恒定隐藏，确保不破坏任何节点查找逻辑，同时视觉上立绘 100% 清晰无遮挡）；
     - 底部状态区：
       - `name_lbl.text = "✦ 已净化 ✦"`（翠绿色 `Color(0.2, 0.95, 0.65)`）；
       - `curse_lbl.text = "✔ 诅咒已解除"`（柔翠绿 `Color(0.55, 0.88, 0.72)`，**不再在净化后文字里残留 `💎` 图标**）；
     - 神座边框与光环保持清透翡翠绿边框（`Color(0.22, 0.88, 0.58, 0.95)`），玩家一眼即可分辨“诅咒红框 vs 已净化绿框”。
2. **`scenes/cards/EternalCardView.gd` & `EternalCardView.tscn`**：
   - 当 `current_status == EternalState.Status.PURIFIED` 时：
     - `purged_icon_label.text = "✦✔"`（清爽净化勾选标记，不残留遮挡性 `💎`）。

---

## 三、 全局宝石图标统一为 `💎` 的 UI 清单

为彻底消除“绿色六边形手绘代币”与“`💎` 蓝钻”两种图标并存的割裂感，全项目所有宝石图标统一为 **`💎`**：

| 序号 | UI 位置 / 组件 | 涉及文件 | 改造规范 | 测试兼容性保障 |
| :---: | :--- | :--- | :--- | :--- |
| **1** | **宝石工坊 8 大配方按钮内嵌宝石** (`BtnRecipe1` ~ `BtnRecipe8`) | `scenes/components/ResourceToken.gd`<br>`scenes/board/presenters/BoardWorkshopPresenter.gd` | 将 `ResourceToken` 在 `token_type == TokenType.JEWEL` 时的视觉渲染，由 `_draw_jewel()` 绿色六边形改为居中显示 **`💎` Emoji Label**（节点名 `EmojiLabel`，`mouse_filter = MOUSE_FILTER_IGNORE`，字号自适应 `int(token_size * 0.78)`）：<br>- **可用态 (`is_active == true`)**：清晰明亮 `💎`（`modulate = Color.WHITE`）；<br>- **已消耗态 (`is_active == false`)**：暗灰半透明空槽态 `💎`（`modulate = Color(0.45, 0.48, 0.52, 0.28)`），并可在底层绘一圈微弱虚线/暗灰圆环表达“已取走”。 | **100% 保留 `ResourceToken` 类名、`TokenType.JEWEL` 枚举、`JewelToken` 节点名及 `is_active` 属性**，确保 `test_jewel_workshop_redesign.gd` 与 `test_qa_task_72_workshop_redesign.gd` 全量零修改通过！ |
| **2** | **宝石飞行净化特效** | `scripts/presentation/CardAnimator.gd` | 保持使用 `💎`，字号 `24px`，飞行起点从配方按钮的 `💎` 处起飞，视觉上实现「配方里的 `💎` 飞出 ➔ 飞向诅咒位置 ➔ 消散净化诅咒」的无缝一体感。 | 保留 `animate_jewel_fly_and_purify` 静态方法签名向后兼容（新增可选参数使用默认值）。 |
| **3** | **宝石相关 Tooltip 与按钮提示文案** | `scenes/components/ResourceToken.gd`<br>`scenes/board/BoardView.gd`<br>`scenes/board/presenters/BoardWorkshopPresenter.gd` | 1. `ResourceToken._update_tooltip()` 中 `TokenType.JEWEL` 文案由“【纯净翡翠宝石】”更新为“【💎 净化宝石】”；<br>2. `BoardView.gd` 中 `btn_mode_craft.tooltip_text` 及 `BtnConfirmCraft` 文案涉及宝石处统一带 `💎`；<br>3. `jewel_count_label`（若启用）统一使用 `💎` 标识。 | 纯文案统一，无结构破坏。 |
| **4** | **女巫能力卡 (`ABILITY_WITCH`) 免费净化** | `scenes/board/BoardView.gd` | 当 `presentation_sync_requested` 的 `context.purified_eternal_id != &""`（涵盖普通配方合成与女巫能力卡）时，均统一触发相同的 `💎` 飞向目标诅咒位置消散动效，从对应消耗的配方按钮 `💎` 处起飞。 | 统一走 `presentation_sync_requested` 或 `action_executed` 触发，不重复播放。 |

---

## 四、 接口与数据契约（GDScript Contract）

### 4.1 `ResourceToken.gd` 契约扩展
```gdscript
# ResourceToken.gd
## 当 token_type == TokenType.JEWEL 时，内部挂载居中 EmojiLabel 显示 "💎"
## 外部可通过 get_jewel_icon_text() 断言当前宝石图标文本（供 UI/QA 单测校验）
func get_jewel_icon_text() -> String:
    return "💎" if token_type == TokenType.JEWEL else ""
```
- `set_token(TokenType.JEWEL, true/false)` 与 `flip_to(active, animated)` 必须同步更新内部 `EmojiLabel` 的 `visible` 与 `modulate`；
- `_draw()` 中 `TokenType.JEWEL` 不再绘制绿色六边形，仅在 `not is_active` 时可选绘制极淡暗灰底座圆环。

### 4.2 `RevivalAreaView.gd` 契约扩展
```gdscript
# RevivalAreaView.gd
## 获取指定神座的诅咒区域节点（用于动效爆光定位与单测断言）
func get_curse_area_node(slot_index: int) -> Control

## 获取指定神座的诅咒区域全局中心坐标（宝石飞行终点）
func get_curse_anchor_global_pos(slot_index: int) -> Vector2
```

### 4.3 `CardAnimator.gd` 契约升级（向后兼容）
```gdscript
# CardAnimator.gd
static func animate_jewel_fly_and_purify(
    start_pos: Vector2,
    target_node: Control,
    parent_container: Node,
    tree: SceneTree,
    duration: float = 0.48,
    on_finished: Callable = Callable(),
    target_global_pos_override: Vector2 = Vector2.INF,
    on_impact: Callable = Callable()
) -> void
```
- 当 `target_global_pos_override != Vector2.INF` 时，飞行终点精确使用 `target_global_pos_override`（即 `revival_area.get_curse_anchor_global_pos(slot_idx)`）；
- 抵达诅咒锚点瞬间（宝石开始爆散消失时）先触发 `on_impact`（用于刷新目标神座诅咒区为净化态），全部余韵播完后再触发 `on_finished`（用于释放 #94 动画同步票据）。

---

## 五、 既有测试影响与回归说明（重要提醒）

经排查，以下既有测试断言了旧版需求（Task #82），与 Admin 在 Task #98 的最新决策直接冲突：
- **`tests/qa/test_qa_task_82_revival_cards.gd`（第 54-74 行）**：旧断言检查了净化后的神座卡片 `JewelBadge.visible == true`。
- **处理规范**：本次 Task #98 按 Admin 明确要求，净化后宝石飞抵诅咒位置即消失，**严禁在永恒者上常驻显示 `JewelBadge`**。因此 QA 在验收 #98 时（或 UI Dev 在联调时）需将 `test_qa_task_82_revival_cards.gd` 中对应的旧断言更新为 `assert_false((c1.find_child("JewelBadge", true, false) as Label).visible, ...)`，并增加对净化文案与立绘无遮挡的断言。

---

## 六、 QA 验收标准 (Acceptance Criteria)

1. **【AC-01 净化后永恒者无宝石图标残留覆盖】**：
   - 任意永恒者进入 `EternalState.Status.PURIFIED` 后，其对应神座卡片中的 `JewelBadge.visible == false`；
   - 飞行特效节点（临时 `Label("💎")`）在动画结束后被彻底 `queue_free()`，场景树中无残留孤儿宝石节点。
2. **【AC-02 宝石飞行终点精准指向诅咒位置】**：
   - `RevivalAreaView.get_curse_anchor_global_pos(slot_idx)` 返回的坐标严格落在该神座下方诅咒区域（`y` 坐标显著大于上方 `PortraitCenter` 立绘中心 `y` 坐标）；
   - 合成宝石与女巫能力卡净化均以该诅咒锚点作为飞行终点，并在命中瞬间（`on_impact`）切换诅咒文案为已净化态。
3. **【AC-03 配方与全局宝石 Icon 统一为 `💎`】**：
   - 宝石工坊全部 8 个配方按钮内的 `JewelToken`（`ResourceToken`）均渲染 `💎`（`get_jewel_icon_text() == "💎"`），且不再绘制旧版绿色六边形；
   - 配方消耗前后，`JewelToken.is_active` 与透明度视觉区分清晰（可用明亮 vs 已用暗淡）；
   - 既有单测 `test_jewel_workshop_redesign.gd` 与 `test_qa_task_72_workshop_redesign.gd` 全部通过。
4. **【AC-04 与 #94 动画阻塞同步无缝衔接】**：
   - 在多人（Pass-and-Play）模式下合成宝石（或触发女巫净化）时，在 `~0.95s` 的飞行+消散+净化动效完整播完之前，`TurnHandoverOverlay` 不得弹出；动效播完释放票据后，交接屏立即弹出。
   - 若此次净化直接达成 4 星胜利，`GameOverDialog` 必须等待净化动效播完后再弹出。
5. **【AC-05 异常与边界安全】**：
   - 在节点未入树（Headless 无渲染）或目标节点被提前释放时，`animate_jewel_fly_and_purify` 安全降级，立即触发 `on_impact` 与 `on_finished` 回调并释放 #94 票据，不抛空指针异常、不死锁。
