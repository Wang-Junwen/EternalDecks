# 《全场景 Tips 系统轻量化与交互分级重构工程实施方案 (专业修正版)》
> **文档编号**：SPEC-UX-20261123-02  
> **文档类型**：系统重构工程实施规范 (Engineering Implementation Specification)  
> **面向对象**：前端开发工程师 (Client / UI Developer)、游戏交互设计师 (UX Designer)  
> **工程宿主**：《永恒牌 Eternal Decks》(Godot 4.5.1 / GDScript)  
> **核心基调**：**严禁任何滚动条！彻底铲除双弹窗重叠！践行纯粹的 1 秒秒读体验。**

---

## 一、 灾难现状批判与核心病灶深度剖析 (Post-Mortem & Visual Dissection)

在实机运行截图中（悬停在上方永恒者【国王】时），暴露出两个极其反常理、反人类的工业级设计灾难：

### 1. 灾难病灶 A：Hover 悬停弹窗内居然出现了垂直滚动条 (Scrollbar in Hover Tooltip)
- **为什么这是严重反人类的？**
  - **物理矛盾**：悬停 (Hover) 是鼠标停留在目标卡牌上触发的**瞬态易逝 UI**。玩家的鼠标光标在卡牌上，一旦移动鼠标去按滚动条，鼠标离开卡牌热区，Tooltip 立刻消失！玩家根本无法拖拽这个滚动条；
  - **交互错位**：把 Hover 误当成了“可滚动的说明书”。在一个只有 150px 高的悬浮气泡里让玩家用滚轮滚动看字，不仅破坏视线聚焦，还意味着信息严重过载 (Wall of Text)；
  - **根因代码**：开发在 `scenes/ui/UniversalHoverTooltip.gd` 中硬套了一个 `ScrollContainer`，并用代码强行限制高度为 `175.0 - non_scroll_h`。因为塞入的正文字数过多，导致 Godot 自动触发并渲染出一条**巨大、丑陋的灰色默认滚动条**。

### 2. 灾难病灶 B：两套 Tooltip 疯狂打架，上下重叠双弹窗 (Double Popup Collision)
- **为什么界面上会同时出现【国王 之诅】与【A-3 国王】两个弹窗？**
  - **历史遗留硬编码**：`scenes/cards/EternalCardView.tscn` 内部自带了一个未被清理的子节点 `$HoverPopup`（黄框黑底小弹窗）；
  - **双重信号触发**：在 `scenes/cards/EternalCardView.gd` 的 `_on_mouse_entered()` 中：
    ```gdscript
    func _on_mouse_entered() -> void:
        if hover_popup:
            hover_popup.visible = true # <-- 唤起内置的【国王 之诅】黄框
        inspect_requested.emit(build_tooltip_data()) # <-- 同时发射信号唤起全局 UniversalHoverTooltip
    ```
  - 这导致局部硬编码 UI 与全局单例 UI 在屏幕上同时弹起，相互堆叠，下方甚至直接把核心生命心心和石门进度死死盖住！

---

## 二、 游戏 UI/UX 中 Tips 的第一性原则 (Tooltip Design Philosophy)

在专业游戏 UI/UX 体系中，Hover Tooltip 必须严格恪守以下五大军规：

### 1. 绝对军规：零滚动条铁律 (Zero Scrollbars Ever)
- **Hover 浮窗内严禁、绝不、永远不得出现任何滚动条！**
- 浮窗高度必须由精炼的内容**自然包裹 (Natural Content-Fit)**；
- 控高的唯一合法手段是**控制信息密度、压缩文案字数、调整字号与间距**，绝不允许外层强行限制高而让内层滚屏！

### 2. 信息分级的双轨架构：Glance (扫读) vs Inspect (检视)
- **Hover 的唯一使命是【Glance 瞬时秒读】（0 点击，耗时 < 1 秒）**：
  - 玩家目光扫过，仅需捕获 3 个信息：**对象是谁**、**有什么禁令/限制**、**当前能不能用**；
  - 严禁在 Hover 中塞入 8 张牌清单、能力卡大作文、规则演变史；
- **长篇信息的唯一归宿是【Inspect 深度检视】（主动点击/右键）**：
  - 8 张牌库的具体卡表（红1~红7+能力卡）、神话背景、复杂规则条例，收敛至玩家右键卡牌或点击“图鉴/详情”时弹出的专属详情 Modal。

### 3. 单一真理源原则 (Single Truth, Zero Collision)
- 废黜所有控件私自内置的 `HoverPopup` 与原生 `tooltip_text`；
- 全局只允许唯一的 `UniversalHoverTooltip` 单例展示浮窗。

### 4. 视觉克制与极简美学
- 剔除工业默认控件质感；
- 采用深邃石板蓝底板（94% 不透明度）、1.5px 暗金磨砂描边、无滚动条、纯自绘排版。

---

## 三、 规范化排版与尺寸 Token

```
+-----------------------------------------------------------------------+
| 宽度硬顶 (Width Hard Cap): 240px ~ 260px (严禁更宽)                     |
| 高度自然包裹 (Natural Height): 100px ~ 135px (精简后自然高度，无滚动条) |
+-----------------------------------------------------------------------+
| 布局容器: 纯 VBoxContainer 垂直堆叠 (彻底移除 ScrollContainer)          |
| 边距与间距: Margin 水平 10px / 垂直 8px, 行距 3px, 区块距 4px           |
| 字体层级:                                                             |
|   - 标题 (Title): 12px 粗体 (金色 #F59E0B)                            |
|   - 徽标 (Badge): 10px 胶囊徽章                                       |
|   - 核心禁令: 11px (禁令醒目标红 #EF4444，解咒暖黄 #FBBF24)           |
|   - 辅助说明: 10px 浅灰青 (#94A3B8)                                   |
+-----------------------------------------------------------------------+
```

---

## 四、 全场景五大模块【三行法则】文案定本示范

### 模块 A：永恒者神明 (Eternals)
> **设计目标**：彻底丢弃 8 张牌库清单，只呈现：神明 + 一句话诅咒 + 解咒需求。

```
【A-3 国王】                             [A 组 · 沉睡中]
─────────────────────────────────────────────────────
⚡ 禁令: 严禁将数字「6」打出到场地上！
💎 解咒: 供奉 1 枚【黄宝石】可彻底破除
✨ 能力: 【统御】打出第 3 张 A 组能力卡奖 1 星
```
*（全文仅 3 行，字数约 60 字，排版高度仅约 115px，无滚动条，1 秒读完）*

---

### 模块 B：宝石工坊配方 (Workshop Recipes)
> **设计目标**：剔除长篇合成理论，只呈现：材料公式 + 当前手牌是否可合成。

```
【配方 8: 1・5・9 奇迹合成】                 [素材不足]
─────────────────────────────────────────────────────
💎 材料: 1、5、9 卡牌各 1 张 ➔ 产出: 宝石 + ★黄金星 4
🔍 透视: 已持有 红1、蓝5 | 缺少 数字 9
⚠️ 消耗: 素材打入生命之河蓄水 (支持神鹿通配)
```
*（排版高度约 110px，无滚动条）*

---

### 模块 C：三大行场地卡 (Terrains)
> **设计目标**：剔除背景来源，只呈现：摆放法则 + 正例 + 动态牌堆。

```
【山脉 MOUNTAIN】                        [难度: ✦✦✦]
─────────────────────────────────────────────────────
📜 法则: 严格升序打出 (9 右侧严禁放置普通牌)
💡 正例: 1(红) ➔ 3(蓝) ➔ 7(褐) ➔ 8(绿)
🔄 牌堆: 备选卡堆剩余 2 张 (清行后轮换)
```
*（封印状态第一行标红：`⚠️ 石门已封死！严禁向该行打出卡牌！`，高度约 110px）*

---

### 模块 D：生命之河与奖池 (River & Rewards)
```
【生命之河与神鹿奖励区】                  [蓄水: 3 / 5]
─────────────────────────────────────────────────────
🌊 蓄水: 当前 3 / 5 张 (满 5 张清空进弃牌漩涡，奖 1 张 R 牌)
🦌 奖池: 剩余神鹿 R 牌 2 / 3 张 (万能通配，极值破限)
💀 警报: 3 张神鹿领空后暴露【游戏结束牌】，再抽直接溃败！
```
*（排版高度约 120px，无滚动条）*

---

### 模块 E：公共资源 (Hearts / Stars)
```
【公共生命心心】                         [可用: 2 / 3]
─────────────────────────────────────────────────────
💖 消耗: 行动 3「向队友传牌」每次消耗 1 颗心心
🔄 恢复: 洞穴第 4 回封印全满 / 骷髅【亡者苏生】复原 1 颗
```

---

## 五、 给开发人员的具体重构代码补丁 (Dev Action Items)

### 补丁 1：彻底拔除 `UniversalHoverTooltip.gd` 中的 `ScrollContainer`
**文件**：`scenes/ui/UniversalHoverTooltip.gd`
- **操作**：彻底删除 `scroll_container` 节点变量及其初始化代码，让 `sections_container` 直接挂在 `root_vbox` 下，利用 `fit_content` 自然包裹，绝不允许滚动条生成！

```gdscript
# 改造前 (错误做法：强套 ScrollContainer):
# var scroll_container: ScrollContainer = ScrollContainer.new()
# root_vbox.add_child(scroll_container)
# scroll_container.add_child(sections_container)

# 改造后 (专业做法：纯 VBoxContainer 自然包裹，严禁任何滚动条):
sections_container = VBoxContainer.new()
sections_container.name = "SectionsContainer"
sections_container.add_theme_constant_override("separation", 3)
sections_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
root_vbox.add_child(sections_container)
```

并在 `RichTextLabel` 构建处确保：
```gdscript
var rtl := RichTextLabel.new()
rtl.bbcode_enabled = true
rtl.text = sec_bbcode
rtl.fit_content = true        # 自然撑开高度
rtl.scroll_active = false      # 严禁任何内嵌滚动
rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
rtl.custom_minimum_size = Vector2(MIN_WIDTH - 20, 0)
sec_box.add_child(rtl)
```

---

### 补丁 2：拔除 `EternalCardView` 内部残留的私有 `HoverPopup`
**文件**：`scenes/cards/EternalCardView.gd`
- **操作**：彻底废弃其内部自带的 `$HoverPopup`，消除截图上方【国王 之诅】与全局浮窗叠罗汉的现象。

```gdscript
func _on_mouse_entered() -> void:
	# 彻底删除/注释以下两行，绝不再显示私有小黄框：
	# if hover_popup:
	#     hover_popup.visible = true
	
	if is_revival_candidate:
		modulate = Color(1.15, 1.15, 1.15, 1.0)
	# 统一且仅通过全局单例唤起规范浮窗：
	inspect_requested.emit(build_tooltip_data())

func _on_mouse_exited() -> void:
	# if hover_popup:
	#     hover_popup.visible = false
	if is_revival_candidate:
		modulate = Color.WHITE
	inspect_canceled.emit()
```

---

### 补丁 3：`TooltipData.gd` 文案瘦身 (践行三行法则，彻底消灭 Wall of Text)
**文件**：`scripts/core/models/TooltipData.gd`
- **操作**：
  1. 删除所有工厂方法末尾的 `set_footer("* 官方母本溯源... *")`；
  2. 永恒者 Section 0 不再拼接 8 张卡牌列表，仅保留一句话简述；
  3. 永恒者 Section 1 诅咒内容缩短为 `图标: %s | 禁令: %s | 解咒: 供奉【%s】`；
  4. 保持字段与既有单元测试断言契约兼容（确保 `contains` 关键断言字词仍然满足）。

---

### 补丁 4：智能九宫格动态避让算法 (Smart Clamping)
**文件**：`scenes/ui/UniversalHoverTooltip.gd`
在 `display()` 中计算目标坐标时，根据鼠标所在屏幕象限智能弹位：
- **左侧工坊配方区**：向**右偏上**弹出，限制底部不超过 $720\text{px}$，严禁盖住左下角手牌；
- **顶部神座区**：优先向**正上方**或**侧翼**弹出，严禁向下覆盖中央卡槽；
- **底部手牌区**：必须**向上方**弹出，严禁下压出屏幕或遮挡卡牌。

---

## 六、 验收标准与交付清单

1. **视觉验收**：
   - 鼠标悬停在卡牌、配方、地形上，浮窗宽度锁定在 $240\sim 260\text{px}$；
   - 浮窗高度自然适应在 $100\sim 135\text{px}$ 之间，**视界内没有任何滚动条，彻底平整优雅**；
   - 悬停永恒者卡牌时，**屏幕上仅有唯一的【A-x 永恒者】浮窗，上方的旧【国王 之诅】黄框彻底消失**；
2. **测试验收**：
   - 运行工程内全套自动化回归测试：
     `& "D:\Program Files (x86)\Godot\Godot_v4.5.1-stable_win64_console.exe" --headless --script tests/run_all_tests.gd`
   - 全套测试套件 100% 变绿通过，断言无一失败。

---
*编制：高级游戏 UI/UX 交互架构师与前端体验专家 (Game UX & Tooltip System Architect)*
