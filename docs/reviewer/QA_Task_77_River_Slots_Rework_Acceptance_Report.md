# 【QA 验收报告】Task #77 河流区槽位展示与 Slot 5 悬浮动效返工验收

> **验收版本**：v2.0.0 (P0 返工二次验收定本)  
> **任务 ID**：Vikunja Task #77 (P0)  
> **研发提交点**：Commit `4eee68d` / `83f3ac5` (CardSlot 层级与 Fan-out 动效重构)  
> **质检责任人**：独立质量验证专家 (`qa_agent`)  
> **验收结论**：**PASS** (Slot 5 返工重点全部 100% 达标通过)

---

## 一、 返工背景与 Admin 体验诉求审查

在上一轮实机试玩中，Admin 指出 Slot 5 存在两项破坏视觉感知与手感的缺陷：
1. **层级视觉纠偏**：Slot 5 槽位底层面板在放置卡牌时仍然存在发光边框，导致视觉上“看起来有 4 张卡牌”（底层槽位边框被误当成第 4 张卡牌轮廓）。必须彻底清除底层面板的边框高亮与发光阴影，仅保留 3 张叠放卡牌自身的冰青发光边框；
2. **悬浮微动效 (Fan-out on Hover)**：坚决保持 Slot 5 严禁拖拽的前提下，当鼠标悬浮或扫过 Slot 5 时，3 张叠放卡牌应呈现扇形微展开动效，移出后平滑复位收拢，让玩家能一目了然看清具体张数。

---

## 二、 自动化验收测试与重点指标断言

针对上述核心诉求，执行 UI 专项测试 `tests/ui/test_river_slots_and_stacking.gd` 与 QA 专属打压套件 `tests/qa/test_qa_bug_77_river_slots_stacking.gd`，重点断言如下：

### 1. 底层槽位外边框发光消除 (测试通过)
- 叠放有卡牌状态下（`is_occupied == true`）：
  - `bg_panel` 的 `StyleBoxFlat.shadow_size` 严格为 `0`；
  - `StyleBoxFlat.border_width_left / top / right / bottom` 严格为 `0`；
  - 边框颜色为完全透明 `Color(0, 0, 0, 0)`；
  - 视觉效果仅呈现上层 3 张卡牌自身轮廓，彻底根除“误显 4 张牌”的视觉歧义。

### 2. 悬浮扇形轻晃展开与平滑收拢微动效 (测试通过)
- **初始未悬浮**：3 张叠放卡牌旋转角度均为 `0.0`，基础错位步长为 `Vector2(8, -4)`；
- **鼠标进入 (`_on_mouse_entered`)**：
  - 激活 `is_fan_expanded = true`；
  - 触发 `Tween.TRANS_BACK` 扇形展开：卡牌 0 向左倾斜（`rotation < -0.02`），卡牌 2 向右倾斜（`rotation > 0.02`），卡牌 1 居中平稳；
  - X 轴位移拉开更大间距，层次极其分明；
- **鼠标移出 (`_on_mouse_exited`)**：
  - 激活 `is_fan_expanded = false`；
  - 触发平滑复位收拢：相对偏移完全恢复为 `Vector2(8, -4)`，旋转角度完全恢复为 `0.0`。

### 3. 拖拽防御铁律 (测试通过)
- 无论处于平铺态还是悬浮展开态，Slot 5 的 `_get_drag_data(Vector2.ZERO)` 均严格返回 `null`；
- `_can_drop_data` 坚决拒斥任何玩家拖拽落牌输入，槽位展台属性绝对稳固。

---

## 三、 测试用例执行统计

| 测试套件 | 对应文件 | 断言总数 | 通过 | 失败 |
| :--- | :--- | :---: | :---: | :---: |
| **UI 专属套件** | `tests/ui/test_river_slots_and_stacking.gd` | 74 | 74 | 0 |
| **QA 专项打压套件** | `tests/qa/test_qa_bug_77_river_slots_stacking.gd` | 158 | 158 | 0 |
| **全量 QA 套件** | `tests/qa/` (11 套件) | 2573 | 2573 | 0 |

---

## 四、 验收结论与交接流转建议

### 1. 质量裁定
Slot 5 底层发光已彻底消除，悬浮扇形展开微动效平滑优雅，拖拽防御稳固可靠，完全符合 Admin 体验诉求。裁定 **PASS**。

### 2. 看板流转建议
- 移除 `STATUS-READY-QA` 标签；
- 解绑 `qa_agent` 受理人；
- 建议由 Coordinator 移交给 `admin` 进行实机交互复核并封版归档。
