# 缺陷根因分析报告 (RCA): 任务 #66 永恒者复苏后桌面布局偏移与视口溢出

> **缺陷卡片**：[#66 [Bug] 桌面布局 - 永恒者复苏后布局发生偏移](http://localhost:3456/tasks/66)  
> **分析人员**：`bug_analyst_agent`  
> **所属模块**：UI / Presentation / Board  
> **严重级别**：P1 (主要 - 桌面核心对齐破坏且界面向右突破 1920px 视口，造成右侧关卡区域被截断)  
> **RCA 分类标识**：`PURE_BUG`  

---

## 1. 缺陷重现路径与现象核验

### 1.1 复现步骤
1. 加载牌桌主场景 `res://scenes/board/BoardView.tscn`，进入 Stage A 对局（如单人魔像模式或 3P 对局）；
2. 初始状态下：
   - 三行场域各自拥有 4 个卡槽（`Slots` 宽度均为 486.0px），右侧各自拥有 3 位未复苏的永恒者实体牌（`Eternals` 宽度均为 362.0px）；
   - 三行的永恒者右边缘像素完全垂直对齐（X = 1332.0px）；
   - 右侧关卡信息面板 `RightObjectivePanel` 右边界锁定在 X = 1906.0px（加上 14px 边距正好严格控制在 1920.0px 内，未溢出）。
3. 玩家在第 0 行（山脉行）打出第 4 张卡牌填满该行，触发永恒者复苏流程；
4. 玩家在弹出的选择中点击复苏中间第 2 位的永恒者（如 A-2 美人鱼 `&"ET_MERMAID"`）；
5. 引擎执行 `ActionResolver.perform_eternal_revival`：
   - 清空该行已打出卡牌，卡槽容量 `expand_row_capacity(0)` 扩充为 5 个；
   - 美人鱼移入顶部神殿，山脉行永恒者堆栈剩余 2 位永恒者（凤凰与国王）；
6. 界面触发 `BoardView.refresh_all()` 进行全场刷新。

### 1.2 实际异常现象（实机诊断数据实录）
| 检查维度 | Row 0 (山脉 - 已复苏) | Row 1 (洞窟 - 未复苏) | Row 2 (营地 - 未复苏) | 异常现象判定 |
| :--- | :--- | :--- | :--- | :--- |
| **卡槽容器 (Slots) 尺寸** | 子节点=5, 宽=610.0px | 子节点=4, 宽=**610.0px** | 子节点=4, 宽=**610.0px** | ❌ 未复苏行被强行拉伸 124px，出现 124px 空洞裂痕 |
| **永恒者容器起始 X 坐标** | X = 1078.0px | X = 1078.0px | X = 1078.0px | ❌ 未复苏行永恒者被错误向右推挤 124px |
| **永恒者容器宽度** | 2位永恒者 = 238.0px | 3位永恒者 = 362.0px | 3位永恒者 = 362.0px | - |
| **永恒者右边缘 (Right X)** | **X = 1316.0px** | **X = 1440.0px** | **X = 1440.0px** | ❌ **右边缘严重阶梯错位 124.0px** |
| **第4回石门封印 (SealBonus)** | X = 1328.0px | X = 1559.0px | X = 1452.0px | ❌ **石门上下完全错乱错位** |
| **全场总宽度 (Right Bounds)** | - | - | **Panel 达 1922px** | ❌ **总宽达 1936px，突破 1920px 视口上限** |

---

## 2. 根因深度剖析 (RCA)

### 2.1 涉及核心文件与关键代码行
1. **[BoardTerrainPresenter.gd](file:///e:/GameStudyProject/EternalDecks/scenes/board/presenters/BoardTerrainPresenter.gd#L187-L200)**：
   ```gdscript
   187: func sync_field_slots_width(row_boxes: Array, field_slot_nodes: Array) -> void:
   188: 	if field_slot_nodes.is_empty():
   189: 		return
   190: 	var max_cap: int = FieldState.MIN_SLOTS_PER_ROW
   191: 	for r in range(FieldState.ROWS_COUNT):
   192: 		if r < field_slot_nodes.size():
   193: 			max_cap = maxi(max_cap, field_slot_nodes[r].size())
   194: 	# BUG-009 & BUG-025: 动态根据三行当前最大卡槽数同步统一固定列宽，确保右侧永恒者严格垂直对齐
   195: 	var unified_width: float = float(114 * max_cap + 10 * (max_cap - 1))
   196: 	for r in range(FieldState.ROWS_COUNT):
   197: 		var target_box: HBoxContainer = row_boxes[r] if r < row_boxes.size() else null
   198: 		if target_box:
   199: 			target_box.custom_minimum_size.x = unified_width
   ```
2. **[BoardView.gd](file:///e:/GameStudyProject/EternalDecks/scenes/board/BoardView.gd#L432)**：在 `_refresh_field()` 末尾无条件调用 `_sync_field_slots_width()`。
3. **[test_ui_flow.gd](file:///e:/GameStudyProject/EternalDecks/tests/unit/test_ui_flow.gd#L265-L272)**：历史测试用例 `test_card_slot_aspect_ratio_and_eternals_grid_alignment()` 中错误断言永恒者左边缘（`global_position.x`）对齐，而非官方母本要求的右边缘对齐。

### 2.2 根本机理偏差剖析
1. **实体桌游物理守恒律 (The Physical Invariant of Tabletop Grid)**：
   - 对照母本《Official_Rulebook_Master_Transcription.md》第 6.2 节《永恒者的复苏、清行与未复苏永恒者向右移机制》与第四章实物桌布物理规范：
   - 实体桌布上，中央每行共有 **7 个标准卡牌插槽**。初始状态为 **4 个可用卡槽 + 3 个永恒者槽位**（$4 + 3 = 7$）。
   - 当复苏发生时，被选中的永恒者升天移入顶部神殿，未复苏的剩余永恒者**整体向右推移并靠齐在最右侧槽位**；空出的原第 1 个永恒者槽位转化为新增的第 5 个可用卡槽。
   - 此时该行变为 **5 个可用卡槽 + 2 个永恒者槽位**（$5 + 2 = 7$）。
   - **核心物理不变量**：无论是 4 卡槽+3 永恒者，还是 5 卡槽+2 永恒者，**每行的物理总槽位数恒定为 7 个**！每个槽位物理宽度 114px，间距 10px。
   - 永恒者减少 1 位（-124px），卡槽增加 1 个（+124px），两者尺寸一增一减**天然完全守恒抵消**！在天然自适应排布下，三行永恒者的右边缘本来就恒定位于第 7 格右侧（X = 1332.0px），第 4 轮封印石门天然严格垂直对齐，总宽恒定不膨胀！
2. **BUG-009 历史修复引入的恶性全局拉伸**：
   - BUG-009 修复者错误地假设“为了对齐永恒者，三行的卡槽容器 Slots 必须具有相同的统一宽度（`unified_width = 610px`）”。
   - 这一改动直接摧毁了物理守恒律：未复苏的行只有 4 个卡槽，容器却被硬撑到 5 卡槽宽度（610px），再加上 3 个未减少的永恒者（362px），使得未复苏行变成了 **8 个槽位的超长怪物（984px）**！
   - 结果：未复苏行内部出现 124px 的悬空断裂空洞，右侧永恒者和石门被生硬顶出 124px，打破垂直对齐，并将整行推爆超出 1920px 视口上限。

---

## 3. 改进机会分析 (必填八问)

1. **是否属于真正 Bug**：
   **是**。属于视觉表现严重错位、破坏官方桌游母本物理布局、且导致界面突破 1920px 视口边界的确定性缺陷。
2. **根本原因**：
   `BoardTerrainPresenter.sync_field_slots_width()` 跨行强制同步卡槽列宽，摧毁了“卡槽扩展 + 永恒者减少 = 总宽 7 格恒定守恒”的自然对齐机理；加之 BUG-009 历史防回归单测将断言错误写成了永恒者左边缘对齐。
3. **是否存在设计层面的缺陷**：
   **否**。官方说明书母本 6.2 节对“未复苏永恒者向右移靠拢、空出位置变卡槽、最右端对齐”的规则规定极其明确详实，纯属研发理解偏差与防御性代码过度设计。
4. **是否存在技术架构或代码质量问题**：
   **是**。
   - `BoardTerrainPresenter` 越权强行干预其他未扩容行的 HBoxContainer 最小尺寸；
   - 动态 HBox 容器计算容易受 `custom_minimum_size` 残留影响；
   - 单测存在伪造数据导致的假阳性断言，未能覆盖真实的复苏清行与永恒者扣减全生命周期。
5. **是否暴露出现有功能缺口**：
   **否**。核心规则引擎、状态机、出牌与复苏指令流转均正常工作，仅表现层对齐与尺寸计算失真。
6. **是否产生值得考虑的新需求**：
   **否**。
7. **修复必须完成的工作**：
   - **重构或移除 `sync_field_slots_width` 的跨行拉伸逻辑**：每行 `Slots` 容器的宽度应严格按其实际持有的卡槽数量自适应计算（4卡槽为 486px，5卡槽为 610px，6卡槽为 734px），严禁跨行强行统一撑大未扩容行；
   - **清理 `BoardView.tscn` 硬编码**：将三行 `Slots` 节点的 `custom_minimum_size` 从 `Vector2(490, 0)` 重置为 `Vector2(0, 0)`（或由卡槽动态精确撑开），确保 4 卡槽时精准为 486px，与 5 卡槽 + 2 永恒者（610 + 238 = 848px）及 4 卡槽 + 3 永恒者（486 + 362 = 848px）实现 0 误差像素守恒；
   - **修正 `tests/unit/test_ui_flow.gd` 单元测试**：将 `test_card_slot_aspect_ratio_and_eternals_grid_alignment()` 中永恒者对齐的断言从“左边缘 `global_position.x`”修正为“右边缘 `global_position.x + size.x`”，并使用真实的复苏指令覆盖回归测试；
   - **回归验证**：确保 29 个测试套件全量通过，且实机复苏后右边缘保持在 1332px，总界面宽度严格 <= 1920px。
8. **可选的技术改进或产品优化**：
   - 考虑在未来版本中将中央三行卡槽与永恒者重构为统一的 7 列插槽物理网格底板（GridContainer / SlotTray），彻底消灭多层 HBox 嵌套与分离度维护成本；
   - 梳理 Row 1 的 `HeartTraySection`，将其与第 4 回石门奖励进行列宽对齐整合。

---

## 4. 修复与分流建议

- **修复指派建议**：移入 `03 待开发`，由 `coordinator_agent` 派单给 `bugfix_agent` 执行最小化靶向修复。
- **防回归测试设计**：
  在 `tests/unit/test_ui_flow.gd` 中编写真实复苏断言：
  ```gdscript
  # 真实复苏美人鱼后验证
  var r0_right = board.row_mountain_eternals.global_position.x + board.row_mountain_eternals.size.x
  var r1_right = board.row_cave_eternals.global_position.x + board.row_cave_eternals.size.x
  var r2_right = board.row_camp_eternals.global_position.x + board.row_camp_eternals.size.x
  assert_true(absf(r0_right - r1_right) <= 1.0, "山脉与洞窟永恒者右边缘必须严格垂直对齐")
  assert_true(absf(r1_right - r2_right) <= 1.0, "洞窟与营地永恒者右边缘必须严格垂直对齐")
  assert_true(board.stage_column_area.global_position.x + board.stage_column_area.size.x <= 1906.0, "总界面右边界绝不能突破 1920px 视口")
  ```
- **建议下一步流转**：
  - [x] 移入 `03 待开发` 由 Bugfixer 直接修复（`PURE_BUG`）
