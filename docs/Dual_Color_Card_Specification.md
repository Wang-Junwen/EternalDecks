# 《永恒牌》（Eternal Decks）双色卡牌旋转放置机制与工程规范

> **规范依据**：玩家提供的真实双色卡牌高清实物图及官方操作指引。  
> **面向对象**：核心规则引擎开发 Agent、UI 交互与卡牌动画开发 Agent。  
> **核心机制**：双色卡牌（Dual-Color Card）拥有对角双色分割，玩家在出牌放置时**可通过旋转 180 度自由决定左右边缘朝向的颜色**，以满足行内“相邻颜色互斥”的放置铁律。

---

## 一、 实物卡牌外观与视觉构成

```
+-------------------------------------------------------------+
| [9]  (绿色角标)       (顶端衔尾蛇徽标)       [9] (绿色角标)  |
|  \                                                         / |
|   \                     【右上半区: 绿色】                  |
|    \                         (三角龙图腾)                   |
|     \                                                      |
| 🔴   \ ------------------ 对角分割线 -------------------    |
|       \                                                    🟢|
| (左边缘) \                                                (右边缘)
|          \                  【左下半区: 红色】              |
|           \                      (霸王龙图腾)              |
|            \                                               |
| [6/9] (红色角标)     (底端衔尾蛇徽标)     [6/9] (红色角标)  |
+-------------------------------------------------------------+
```

### 1. 对角双色分割 (Diagonal Color Split)
- **分割走向**：从左上方贯穿至右下方（约 45 度对角线）。
- **空间颜色分布**：
  - **默认朝向 (Orientation: 0°)**：
    - **左侧主导颜色（Left Edge Color）**：红色（Red `#B32025`）；
    - **右侧主导颜色（Right Edge Color）**：绿色（Green `#1E6B37`）。
  - **旋转 180 度朝向 (Orientation: 180°)**：
    - **左侧主导颜色（Left Edge Color）**：对调变为**绿色**；
    - **右侧主导颜色（Right Edge Color）**：对调变为**红色**。

### 2. 双向数字与对称图腾
- **双向数字标记**：卡牌四角均印有清晰的数字标称值，旋转后不影响数值识别。
- **对称图腾元素**：
  - 绿色半区：三角龙头骨与几何星纹；
  - 红色半区：霸王龙颌骨与月纹；
  - 装饰线框：经典的装饰艺术风格（Art Deco）双层白色边框，上下端带有对称衔尾蛇圆形图腾。

---

## 二、 规则引擎与放置校验机制 (Placement Validation)

### 1. 核心数学模型：定向边缘颜色 (Directed Edge Colors)
在行内，卡牌摆放是**水平一字排开（Slot 0, Slot 1, Slot 2, Slot 3）**。因此，卡牌与邻格接触的只有**左边缘（Left Edge）**与**右边缘（Right Edge）**：

对于单色卡：
$$\text{LeftColor} = \text{RightColor} = \text{CardColor}$$

对于双色卡（以红/绿卡为例）：
- **朝向 A (0°)**：$\text{LeftColor} = \text{RED}, \quad \text{RightColor} = \text{GREEN}$
- **朝向 B (180°)**：$\text{LeftColor} = \text{GREEN}, \quad \text{RightColor} = \text{RED}$

### 2. 相邻互斥判定公式 (Adjacency Validation)
当玩家将卡牌放置于槽位 $Slot_k$ 时：
1. **与左邻卡牌 ($Slot_{k-1}$) 的校验**：
   $$\text{CurrentCard}.\text{LeftColor} \neq \text{LeftNeighborCard}.\text{RightColor}$$
   *含义：当前卡牌左边露出的颜色，不能与左边卡牌右侧挨着的颜色相同！*
2. **与右邻卡牌 ($Slot_{k+1}$) 的校验**（若未来支持插队放置或移动）：
   $$\text{CurrentCard}.\text{RightColor} \neq \text{RightNeighborCard}.\text{LeftColor}$$
3. **数值校验**：无论如何旋转，卡牌的数值保持不变，严格遵守单调性（山脉升序、洞穴降序）与邻格数值不相等。

### 3. 策略解谜价值
当玩家手牌只有一张红绿双色卡，而当前槽位的左邻是一张红色卡牌时：
- 默认朝向（左侧为红）：**触发冲突，非法无法放置！**
- **玩家旋转 180 度（左侧变为绿）**：**避开冲突，合法成功放置！**

---

## 三、 程序开发 Agent 实现规约 (Godot 4.x)

### 1. 数据模型扩展 (`CardInstance.gd`)
```gdscript
class_name CardInstance
extends RefCounted

var instance_id: int
var definition_id: String
var number: int

# 颜色定义
var is_dual_color: bool = false
var color_a: int # 主色 (例如: ColorType.RED)
var color_b: int # 副色 (例如: ColorType.GREEN)

# 动态旋转状态 (0 = 正常, 1 = 翻转180度)
var orientation: int = 0

func get_left_color() -> int:
	if not is_dual_color:
		return color_a
	return color_a if orientation == 0 else color_b

func get_right_color() -> int:
	if not is_dual_color:
		return color_a
	return color_b if orientation == 0 else color_a

func rotate_180() -> void:
	orientation = 1 if orientation == 0 else 0
```

### 2. 交互操作与手感设计 (`CardView.gd` / `InputStateMachine.gd`)
在电子游戏中，必须让玩家极为直观、丝滑地执行“旋转卡牌”：

1. **交互触发途径**：
   - **快捷键**：鼠标悬停或拖拽卡牌时，按键盘 **【R 键】** 或 **【空格键】**；
   - **鼠标滚轮**：拖拽卡牌时，向上/向下滚动滚轮；
   - **UI 旋转小按钮**：在卡牌视图右上角或选中时浮动一个双向旋转圆形按钮。
2. **视觉动画 (`CardAnimator.gd`)**：
   - 触发旋转时，卡牌沿 Z 轴（平面顺时针）或 Y 轴播放 **0.25 秒的物理缓动旋转动画**（`Tween.interpolate_property(..., "rotation", ...)`）；
   - 卡牌上的恐龙图腾与红绿颜色伴随对调，同时播放轻微清脆的卡牌转动音效。
3. **动态高亮联动**：
   - 旋转卡牌的瞬间，桌面槽位的规则高亮（绿圈/红锁）**毫秒级即时重新求值并更新**，直观告知玩家旋转后能下的槽位！

---
*本规范已正式归档，后续程序开发 Agent 重构双色卡逻辑与表现层时，以此规范为唯一准则。*
