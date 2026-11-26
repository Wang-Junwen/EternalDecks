# PRD #93：河流区 R 牌堆与槽位高亮双层发光视觉清理

> **任务编号**：Vikunja Task #93  
> **文档状态**：设计定稿（待转交 UI Dev 实现）  
> **设计负责人**：`designer_agent`  
> **关联任务**：衍生自 Task #77 实机验收反馈；与 Bug #97（R 牌 `z_index` 穿透遮罩）正交解耦  
> **规则母本溯源**：`docs/official_rules/` 生命之河 5 格普通河流槽 + 独立 R 牌奖励池结构（本次为纯视觉与布局优化，**零规则改动**）

---

## 1. 背景与根因剖析

在 Task #77 完成生命之河“5 普通槽位（Slot 0~4）+ 1 独立 R 牌展台（Slot 5）”架构及首轮发光抑制后，Admin 实机体验反馈：**河流区右侧 R 牌堆与第 5 槽位（索引 4）高亮视觉仍存在边框叠加与拥挤截断问题**。

经源码与几何尺寸逐像素审计，定位以下 **4 项确凿根因**：

1. **双层霓虹边框未在展示态关闭（`scenes/cards/NumberCardView.gd:301-308`）**：
   - 此前返工仅清除了 `BgPanel` 的 `shadow_size`，但 `NumberCardView._draw()` 仍无条件为所有 `is_rare_wild == true` 的卡牌绘制第二层**幻彩紫内边框 (`inner_rect`)** 与上下极光流光线，未响应 `suppress_aura_glow` / `is_stacked_bottom`。
   - 当 3 张 R 牌在 Slot 5 紧密错位叠放时，**3 张牌 × 2 层高饱和边框 = 6 条密集交错的青/紫亮线**，视觉上产生刺眼的“双层发光叠加”噪点。
2. **河流区水平总宽极度局促（`scenes/board/BoardView.tscn:572-608`）**：
   - `RiverSlots` 包含 6 个 `CardSlot`（单槽宽 `114px`），`separation = 8px`，静态净宽 `6 × 114 + 5 × 8 = 724px`；
   - 而父容器 `RiverSection.custom_minimum_size.x = 728px`，左右合计仅余 **`4px`（每侧 `2px`）**！
3. **Slot 5 叠放与悬浮扇形展开双向越界（`scenes/components/CardSlot.gd:142-182, 320-352`）**：
   - 3 张 R 牌（宽 `110px`）以 `offset_step = Vector2(8, -4)` 对称错位，静止态即向 Slot 5 左右边界各溢出 **`6px`**；
   - 鼠标悬停触发扇形展开（`fan_x = ±10px`，`fan_rot = ±4°`）时，单侧外溢暴增至 **`16px+`** —— **左侧直接越过 `8px` 间距压入 Slot 4（第 5 格）高亮区，右侧直接撞击/越过 `VSeparator` 分隔线并发生拥挤截断**。
4. **Slot 4 高亮区与 R 牌堆缺乏物理分区隔离**：
   - 选中手牌出牌时，Slot 4 亮起薄荷绿高亮（`#06d6a0` + `shadow_size = 6` + 悬停缩放 `1.05x`，单侧外扩约 `9px`），与仅距 `8px` 处 R 牌的极光冰青边框（`#38d9d6`）色相高度接近且发光区直接交叠，形成边界黏连与“像是多高亮了一张牌”的视觉错觉。

---

## 2. 设计目标与范围

### In Scope（本次改造范围）
1. **彻底消除 R 牌叠放展台的双层边框与霓虹叠加噪点**，同时 100% 保留手牌态 R 牌的极光幻彩尊贵质感；
2. **建立第 5 普通槽位（Slot 4）与 R 牌展台（Slot 5）之间的清晰物理分区间距**，杜绝高亮发光区与叠放 R 牌碰撞；
3. **为 R 牌展台右侧预留充足呼吸边界**，确保静止态与悬停扇形展开态均不被 `VSeparator` 拥挤或截断；
4. **同步修正 `BoardView.tscn` 中过期的静态占位文本**（`RiverCountLabel` 默认文案对齐 `"容量: 0 / 5"`）。

### Out of Scope（非本次范围）
- 不修改生命之河任何核心游戏规则（仍严格为 5 普通槽 + 1 R 牌展示台，满 5 触发溢流抽 R 牌）；
- 不修改 R 牌展台的不可拖拽（`_get_drag_data() -> null`）、不可落牌（`set_legal` 拒斥）机制；
- 不修改 Bug #97 已确立的叠放 R 牌 `z_index = 0` 契约。

---

## 3. 详细数字化视觉与几何规范

### 3.1 R 牌展示态双层边框清理规范 (`NumberCardView.gd` & `CardSlot.gd`)

对 `NumberCardView` 在 `is_rare_wild == true` 时的三种视觉形态实施严格分层：

| 视觉形态 | 判定条件 | `BgPanel` 外边框 | `BgPanel` 投影/发光 | `_draw()` 内层幻彩紫边框与流光线 |
| :--- | :--- | :--- | :--- | :--- |
| **手牌态 / 场域常规态** | `suppress_aura_glow == false` | `2px` `COLOR_RARE_AURA_CYAN` (`#38d9d6`)；选中态 `3px` 纯白 | 未选中 `shadow_size = 7` 冰青光晕；选中 `shadow_size = 10` | **完整保留**（原极光双层边框与星钻流光不变） |
| **展台顶层态（单张或最上层）** | `suppress_aura_glow == true` 且 `is_stacked_bottom == false` | `2px` `COLOR_RARE_AURA_CYAN`（清晰单层轮廓，无外发光） | `shadow_size = 2`，`shadow_color = Color(0, 0, 0, 0.45)`，`shadow_offset = Vector2(0, 2)`，`expand_margin = 0` | **强制关闭**（不绘制 `inner_rect` 与上下流光线，杜绝双层边框） |
| **展台底层态（被压在下方）** | `suppress_aura_glow == true` 且 `is_stacked_bottom == true` | `1px` 低调暗晶青 `Color(0.22, 0.85, 0.84, 0.45)`（柔和叠牌卡边剪影） | `shadow_size = 0`，`shadow_color = Color(0, 0, 0, 0)`，`expand_margin = 0` | **强制关闭**（不绘制 `inner_rect` 与上下流光线） |

**强制约束**：
- `NumberCardView.set_suppress_aura_glow(suppress, p_is_bottom)` 末尾必须调用 `queue_redraw()`，确保 `_draw()` 立即重绘生效。
- `CardSlot._adjust_card_style_in_reward_slot()` 应仅作为委托入口调用 `cv.set_suppress_aura_glow(true, is_bottom)`，避免与 `NumberCardView._update_style()` 重复覆写产生样式分歧。
- Slot 5 底座 `BgPanel` 维持既有规则：有牌时 `visible = false` 且 `border_width = 0`、`shadow_size = 0`；无牌时恢复可见（低调 `1px` 空槽边框，无发光）。
- Slot 5 叠放的所有 R 牌维持 Bug #97 契约：**`cv.z_index = 0`**，依赖 `stack_root.add_child(cv)` 节点顺序自然层叠。

### 3.2 河流区 5+1 物理分区与防截断几何规范 (`BoardView.tscn` & `BoardView.gd`)

在 `BoardView.gd` 构建 `RiverSlots` 时，将 Slot 0~4（可落牌河流区）与 Slot 5（只读 R 牌展台）进行明确的几何分区：

```text
[Slot 0] -8px- [Slot 1] -8px- [Slot 2] -8px- [Slot 3] -8px- [Slot 4]
    ── 8px + RareDeckDivider(20px) + 8px = 36px 净间距 ──
[Slot 5 (R 牌展台)] ── 8px + RareDeckRightPad(16px) = 24px 右保护边距 ── | VSeparator
```

具体节点与尺寸契约：

| 节点 / 属性 | 现状值 | 规范目标值 | 设计核算依据 |
| :--- | :--- | :--- | :--- |
| `RiverSlots` `separation` | `8` | `8`（保持不变） | 5 个普通河流槽之间保持紧凑连贯 |
| `RareDeckDivider`（插入在 Slot 4 与 Slot 5 之间） | 无 | `Control`（`name = "RareDeckDivider"`，`custom_minimum_size = Vector2(20, 120)`，`mouse_filter = MOUSE_FILTER_IGNORE`），内部居中绘一条 `1px` 淡暗金竖线 `Color(0.83, 0.69, 0.22, 0.25)` | Slot 4 右边缘至 Slot 5 左边缘净间距 = `8 + 20 + 8 = 36px`。Slot 4 高亮+缩放右溢 `~9px` + Slot 5 悬停展开左溢 `14px` = `23px < 36px`，留有 `13px` 安全黑空，**绝对零碰撞** |
| `RareDeckRightPad`（插入在 Slot 5 右侧） | 无 | `Control`（`name = "RareDeckRightPad"`，`custom_minimum_size = Vector2(16, 0)`，`mouse_filter = MOUSE_FILTER_IGNORE`） | Slot 5 右侧净留白 = `8 + 16 = 24px` > 悬停展开右溢 `14px`，**绝对不触碰 `VSeparator` 或被截断** |
| `RiverSection.custom_minimum_size.x` | `728` | **`780`** | `6 × 114 + 5 × 8 + 20 + 8 + 16 + 8(余量) = 776px`，取整 `780px`；1920px 视口下右侧手牌区仍余 `> 1050px` |
| `RiverCountLabel.text`（场景默认文本） | `"河流: 0/4 (第5格为奖励)"` | `"容量: 0 / 5"` | 与 `BoardRiverPresenter` 运行时格式对齐，消除首帧闪现 |

> **关键兼容约束**：`BoardView.river_slot_nodes` 数组必须仍严格保持 **6 个 `CardSlot` 元素（索引 `0..4` 为普通槽，索引 `5` 为 R 牌展台）**，`RareDeckDivider` 与 `RareDeckRightPad` 仅作为 `river_slots_container` 的布局子节点，**严禁**加入 `river_slot_nodes` 数组。

### 3.3 Slot 5 鼠标悬停扇形展开收敛规范 (`CardSlot.gd`)

保持静止错位步长 `offset_step = Vector2(8, -4)` 不变（确保兼容既有叠放偏移断言），适度收敛悬停扇形展开幅度，兼顾“一眼数清 3 张牌”的灵动手感与几何安全边界：

| 参数 | 现状值 | 规范目标值 | 3 张牌最外侧最大单侧偏移（相对 Slot 5 边框） |
| :--- | :--- | :--- | :--- |
| `fan_x`（单侧增量） | `t * 10.0` | **`t * 8.0`** | 静止 `6px` + 展开 `8px` = **`14px`**（严格 `< 24px` 右边距，`< 36px` 左间距） |
| `fan_y`（纵向微拱） | `-2.0` / `-4.0` | **`-1.0` / `-3.0`** | 避免顶层牌向上触碰 `HeaderHBox` |
| `fan_rot`（扇形倾角） | `deg_to_rad(t * 4.0)` | **`deg_to_rad(t * 3.5)`** | 保留清晰晃动展开感，减小斜角外扩 |

---

## 4. 数据与接口契约

无需新增核心层数据模型。UI 组件接口契约如下：

1. **`NumberCardView` (`scenes/cards/NumberCardView.gd`)**：
   - `var suppress_aura_glow: bool = false`
   - `var is_stacked_bottom: bool = false`
   - `func set_suppress_aura_glow(suppress: bool, p_is_bottom: bool = false) -> void`：更新两个状态位，依次调用 `_update_style()` 与 `queue_redraw()`。
   - 新增可测查询辅助方法（便于自动化测试精准断言 `_draw()` 行为）：
     ```gdscript
     func should_draw_rare_inner_frame() -> bool:
         return is_rare_wild and not suppress_aura_glow
     ```
2. **`BoardView` (`scenes/board/BoardView.gd`)**：
   - `river_slot_nodes.size() == 6`（索引 `0..4` 普通河流槽，索引 `5` R 牌展台）。
   - `river_slots_container.get_node_or_null("RareDeckDivider")` 与 `river_slots_container.get_node_or_null("RareDeckRightPad")` 存在且 `mouse_filter == Control.MOUSE_FILTER_IGNORE`。

---

## 5. 验收标准 (Acceptance Criteria)

- [ ] **AC-1（双层边框消除）**：Slot 5 叠放 3 张 R 牌时，所有叠放卡牌的 `suppress_aura_glow == true` 且 `should_draw_rare_inner_frame() == false`；底层牌（索引 0, 1）`BgPanel` 边框宽 `1px`、`shadow_size == 0`；顶层牌（索引 2）边框宽 `2px`、`shadow_size == 2`（暗色微投影）；底座 `Slot 5` `bg_panel.visible == false`。
- [ ] **AC-2（手牌态不降级）**：手牌区中的普通万能 R 牌 `suppress_aura_glow == false` 且 `should_draw_rare_inner_frame() == true`，完整保留极光双层边框与冰青发光。
- [ ] **AC-3（物理分区防碰撞）**：在 1920×1080 视口下，`Slot 5` 的左边界与 `Slot 4` 的右边界水平净间距 `>= 32px`（设计值 `36px`）；当 Slot 4 处于 `is_legal == true` 高亮态且 Slot 5 处于悬停展开态时，两者的外扩视觉包围盒**无任何重叠**。
- [ ] **AC-4（右边界防截断）**：在 1920×1080 视口下，Slot 5 叠放 3 张 R 牌且处于悬停扇形展开态时，最右侧顶层牌的右边缘（含 `fan_x = +8px`）严格位于 `RiverSection` 右边界以内（留有余量，不触碰 `VSeparator`）。
- [ ] **AC-5（Z-Order 与交互零回归）**：Slot 5 叠放 R 牌维持 `z_index == 0` 且子节点 `get_index()` 递增；禁止拖拽与点击落牌；R 牌抽取递减（3 ➔ 2 ➔ 1 ➔ 终局底牌）正常；全量自动化测试 100% PASS。
- [ ] **AC-6（实机体验验收）**：本任务源自 Admin 实机视觉反馈，QA PASS 后**必须移交 `05 产品验收` 由 Admin 亲自实机确认**。
