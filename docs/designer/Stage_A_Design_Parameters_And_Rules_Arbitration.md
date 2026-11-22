# 《永恒牌》（Eternal Decks）Stage A 核心参数定义与规则裁决规范指导书
### Stage A Core Parameters, Capacity Evolution & Rules Arbitration Specification

> **制定角色**：@designer (系统设计与规则裁决顾问)  
> **面向对象**：@core_dev (核心引擎与状态机开发专家), @ui_dev (视觉表现与交互开发专家), @auditor (玩法与流程深度审计官)  
> **唯一真相源**：`docs/official_rules/Official_Rulebook_Master_Transcription.md` 与 `docs/coordinator/Project_Milestones_Roadmap.md`  
> **红线准则**：100% 严格忠于官方正版母本，严禁任何偷工减料、暗箱操作、自动做主或文本敷衍替代实体！

---

## 一、 Stage A 9 位永恒者分布与实体棋盘拓扑

### 1. 永恒者分组与场地行映射
在 Stage A（自然之星）新手垂直切片中，4面骰剔除已按官方规则固定（A-4 妖精、B-4 吸血鬼、C-4 木乃伊被移除）。场地三行实体分配如下：

| 行索引 | 行地形 | 场地放置规则 | 初始驻守永恒者 (左 ➔ 右) | 官方诅咒禁令 (未解咒前生效) | 专属能力卡牌效果 |
| :---: | :---: | :---: | :---: | :---: | :---: |
| **Row 0 (上层行)** | **【山脉 Mountain】** | **严格升序** ($N_k < N_{k+1}$)<br>9 右侧可接任意数量 R 牌 | **A-1 凤凰** (`A_PHOENIX`)<br>**A-2 美人鱼** (`A_MERMAID`)<br>**A-3 国王** (`A_KING`) | • 凤凰: `[1] X` 禁出数字 1<br>• 美人鱼: `[4] X` 禁出数字 4<br>• 国王: `[6] X` 禁出数字 6 | Stage A 期间打入关卡板块区域，累计打出 3 张 A 组能力卡立即获得 1 颗黄金星星 |
| **Row 1 (中层行)** | **【洞穴 Cave】** | **严格降序** ($N_k > N_{k+1}$)<br>1 右侧可接任意数量 R 牌 | **B-1 幽灵** (`B_GHOST`)<br>**B-2 骷髅** (`B_SKELETON`)<br>**B-3 女巫** (`B_WITCH`) | • 幽灵: `[5, 7] X` 禁出 5 和 7<br>• 骷髅: `[2, 8] X` 禁出 2 和 8<br>• 女巫: `[R] X` 禁出稀有 R 牌 | • 幽灵: 揭示全员手牌公开推演<br>• 骷髅: 恢复 1 个已花费的心心<br>• 女巫: 免费合成任意 1 个宝石 |
| **Row 2 (下层行)** | **【营地 Camp】** | **通用相邻互斥**<br>相邻不得同色、同数字 | **C-1 美杜莎** (`C_MEDUSA`)<br>**C-2 米诺陶** (`C_MINOTAUR`)<br>**C-3 克拉肯** (`C_KRAKEN`) | • 美杜莎: `[红/红绿] X` 禁红与红绿<br>• 米诺陶: `[蓝/蓝黄] X` 禁蓝与蓝黄<br>• 克拉肯: `[绿/红绿] X` 禁绿与红绿 | • 美杜莎: 漩涡 1 张 R 牌回河流奖励堆<br>• 米诺陶: 与场上一张卡牌对调<br>• 克拉肯: 拿取河流任意 2 张卡牌 |

### 2. UI 实体呈现硬性铁律（拒绝对话框或文本敷衍）
- **实体卡牌插槽**：棋盘每行中央区域总长固定为 **7 个标准卡槽空间**（左侧 4~6 格为可用卡牌插槽，右侧为永恒者专属牌堆实体插槽）。
- **暗面呈现**：初始状态下，三行右侧各自摆放 3 张**正面朝下（暗面）**的永恒者实体牌（牌背带有专属图腾标识），每张永恒者牌下方压着其专属的 8 张未洗牌库。
- **高亮与交互**：当某一行打满卡牌触发复苏时，该行剩余的永恒者实体卡牌必须产生**悬停发光/呼吸光效**，支持打出最后一张牌的玩家直接用鼠标/触控点击选择！严禁引擎自行 `pop_front()` 剥夺玩家自主决策权。

---

## 二、 场地卡槽长度阶梯演化数学模型 (Capacity Evolution Model)

### 1. 核心数学模型公式
定义场地第 $r$ 行在第 $lap$ 回合（$lap \in \{1, 2, 3, 4\}$）时的可用卡槽容量为 $C(lap)$，其演进公式为：
$$
C(lap) = \begin{cases} 
4, & lap = 1 \\
5, & lap = 2 \\
6, & lap = 3 \\
6, & lap = 4 \quad (\text{冲刺第 4 回封印})
\end{cases}
$$

物理插槽总索引定义为 $s \in [0, 6]$：
- **可用卡槽区间**：$s \in [0, C(lap) - 1]$。卡牌必须严格从左往右打入当前行第一个空槽。
- **永恒者驻守区间**：$s \in [C(lap), 6]$。
  - $lap = 1$ 时：驻守 Slot 4, 5, 6（共 3 位）；
  - $lap = 2$ 时：驻守 Slot 5, 6（共 2 位，向最右靠拢）；
  - $lap = 3$ 时：驻守 Slot 6（最后 1 位，靠最右）；
  - $lap = 4$ 时：无永恒者驻守（全部已复苏移入顶部神殿）。

### 2. 状态转移与时序步骤（以第 1 回复苏为例）
1. **触发检测**：玩家向 Slot 3（当前行可用卡槽的最右一格，紧邻永恒者左侧）打出合法卡牌；
2. **挂起轮转**：引擎暂停回合顺时针转移，状态机进入挂起态 `STATE_AWAITING_REVIVAL_CHOICE`；
3. **派发事件**：
   ```gdscript
   event_queue.push_event(EventQueue.EventType.ETERNAL_REVIVAL_CHOICE_REQUESTED, {
       "row_index": row_index,
       "triggering_seat": seat_id,
       "candidate_ids": candidate_ids # 该行当前剩余未复苏的永恒者 ID 列表
   })
   ```
4. **玩家提交决策**：玩家点击界面上的永恒者实体，发送命令：
   ```gdscript
   ChooseRevivalEternalCommand.new(row_index, chosen_et_id)
   ```
5. **执行复苏与卡槽扩展原子化事务**：
   - 校验：`chosen_et_id` 必须在 `candidate_ids` 内；
   - 移动永恒者：将选中的永恒者卡牌**翻转至正面朝上**，飞入顶部复苏神殿（`revival_shrine`）当前最左侧空位；
   - 转移专属牌库：将该永恒者底下的 **8 张专属卡牌正面朝下直接垫入触发玩家自身牌库（draw_pile）底部**。**【红线铁律】：绝对禁止洗牌！**；
   - **永恒者向右靠齐**：未被选中的剩余永恒者在行内整体向最右侧插槽靠齐对齐；
   - **卡槽容量扩充**：该行可用卡槽容量记录 $C(lap) \leftarrow C(lap) + 1$；
   - 清空打出卡牌：将该行打出的卡牌正面朝上移入右下角弃置区域（漩涡）；
   - 激活诅咒：该永恒者的官方诅咒即刻生效；
   - 恢复状态机：交还正常行动权，执行摸牌补牌与顺时针轮转。

---

## 三、 宝石工坊 8 大配方单次生效与解咒机制

### 1. 配方单次使用与持久化锁定
- 宝石工坊中 8 个配方在整局游戏中**各自只能成功生成 1 次**。
- `GameState` 必须提供持久化状态追踪：
  ```gdscript
  var used_gem_recipes: Dictionary = {} # recipe_id -> bool
  func is_recipe_used(recipe_id: StringName) -> bool:
      return used_gem_recipes.get(recipe_id, false)
  func mark_recipe_used(recipe_id: StringName) -> void:
      used_gem_recipes[recipe_id] = true
  ```
- 成功合成宝石后，对应的切面宝石代币从插槽上取走，该配方在 UI 上**永久置灰且不可再次点击**。

### 2. 8 大配方消耗与校验规则矩阵

| 配方 ID | 名称 | 消耗张数 | 精确校验逻辑 | 产出物 | 稀有卡(R)/双色卡规则 |
| :---: | :---: | :---: | :--- | :---: | :--- |
| `RECIPE_ANY_2` | 任意两张 | 2 | 任意手牌 2 张 | 1 宝石 | 任何卡牌均可消耗 |
| `RECIPE_ANY_3` | 任意三张 | 3 | 任意手牌 3 张 | 1 宝石 | 任何卡牌均可消耗 |
| `RECIPE_SAME_COLOR_3` | 同色三张 | 3 | 3 张牌颜色相同 ($C_1 == C_2 == C_3$) | 1 宝石 | 双色卡选定 1 色；R 牌可充当任意色 |
| `RECIPE_DIFF_COLOR_3` | 异色三张 | 3 | 3 张牌颜色两两不同 ($C_1 \neq C_2 \land C_2 \neq C_3 \land C_1 \neq C_3$) | 1 宝石 | 双色卡选定 1 色；R 牌可充当任意色 |
| `RECIPE_NUM_1_OR_9` | 1 或 9 一张 | 1 | 牌面数字为 1 或 9 | 1 宝石 | R 牌可指定为 1 或 9 |
| `RECIPE_SAME_NUM_2` | 同数两张 | 2 | 2 张牌数字相同 ($N_1 == N_2$) | 1 宝石 | R 牌可指定为与另一张同数 |
| `RECIPE_SAME_NUM_3` | 同数三张 | 3 | 3 张牌数字相同 ($N_1 == N_2 == N_3$) | 1 宝石 | R 牌可充当同数 |
| `RECIPE_NUM_1_5_9` | 1/5/9 组合 | 3 | 包含 1、5、9 各一张 | **1 宝石 + 1 黄金星星** | **同时产出黄金星 4！** 允许使用 R 牌补齐 |

### 3. 生成宝石的前提守卫条件 (Pre-conditions)
1. 顶部复苏神殿中必须至少存在 1 位处于复苏状态但**尚未拥有宝石（未解咒）**的永恒者；
2. 若复苏神殿中所有已复苏的永恒者都已覆盖宝石，**禁止执行生成宝石行动**；
3. 受诅咒影响的卡牌（例如凤凰诅咒下的 1 号牌）**完全可以用于生成宝石**。

### 4. 素材卡牌流入河流与满溢满 5 结算
- 用于合成宝石的所有卡牌，**必须全部打出到生命之河**；
- 若加入后生命之河总牌数 $\ge 5$ 张：
  1. 执行玩家立即获得一次河流奖励：将 1 张正面朝上的河流稀有卡牌（R牌）加入手牌；
  2. 若河流奖励区的 3 张 R 牌已被取完露出【游戏结束牌】，判定全队失败（但受胜利优先权保护）；
  3. **清空河流**：不论河流当前积存多少张牌（5、6、7张），**全部正面朝上清空移入弃置区（漩涡）**，河流完全重置为空。

### 5. 覆盖解咒
- 玩家将合成得到的宝石代币自由赋予复苏神殿中任意一位尚未解咒的永恒者；
- **物理覆盖**：宝石代币直接盖在该永恒者卡牌右下角的诅咒图标上；
- 覆盖瞬间，该永恒者的诅咒禁令即刻对全队解除。

---

## 四、 第 4 回封印与黄金 6 星夺取铁律

### 1. 场地封印与第 4 回专属奖励
当某一行被成功清空第 4 次时（$lap = 4$ 打满 6 张牌清空），触发专属奖励后该行**永久封印关闭**：
- **Row 0 (山脉行封印)**：获得右侧正面朝上的【营地】奖励卡，必须立即打出到中层或下层行，将其后续空格规则替换为通用营地规则；
- **Row 1 (洞穴行封印)**：**立即恢复全队所有已花费的心心**（将 3 个心标记全部移回箭头左侧可用区）；
- **Row 2 (营地行封印)**：**立即夺得下层行右侧插槽上的 1 颗黄金星星 (Star-5)**；
- **封印状态物理展示**：第 4 回打出的 6 张卡牌留在场上不收回，该行地形卡正面朝下翻转表示封印（中层地形卡移入漩涡以防遮挡心心插槽），该行永久禁止再次打入卡牌。

### 2. Stage A 6 颗黄金星星夺取途径与胜利优先权

| 星星代号 | 官方获取途径 | 触发条件 |
| :---: | :--- | :--- |
| **Star-1** | 神座前排解咒星 | 为复苏神殿中的第 1、第 2 和第 3 位永恒者全部供奉宝石 |
| **Star-2** | 神座中排解咒星 | 为复苏神殿中的第 4、第 5 和第 6 位永恒者全部供奉宝石 |
| **Star-3** | 唤醒全员功绩星 | 成功复苏全部 9 位永恒者（第 9 位落座神殿时立即触发，无需宝石） |
| **Star-4** | 炼金奇迹工坊星 | 在宝石工坊中成功执行 `1/5/9` 配方 |
| **Star-5** | 下层行通关星 | 成功完成下层行（营地行）的第 4 回清行封印 |
| **Star-6** | 远古传承共鸣星 | 打出第 3 张 A 组永恒者专属能力卡牌至关卡板块区域 |

- **全员获胜判定**：团队累计获得第 4 颗黄金星星的瞬间，**全员立即获胜**！
- **胜利绝对优先权**：在同一回合中，若获胜条件与失败条件（如绝境或摸出游戏结束牌）同时发生，**胜利条件绝对优先，判定全员获胜！**

---

## 五、 开发接口契约与数据结构映射指引

### 1. 给 `@core_dev` 的核心命令与数据结构建议

```gdscript
# ChooseRevivalEternalCommand.gd
class_name ChooseRevivalEternalCommand
extends GameCommand

var row_index: int
var chosen_eternal_id: StringName

func _init(p_row_index: int = 0, p_eternal_id: StringName = &"") -> void:
    row_index = p_row_index
    chosen_eternal_id = p_eternal_id
```

在 `FieldState.gd` 中：
```gdscript
# 每行可用卡槽容量追踪 (0: 山脉, 1: 洞穴, 2: 营地)
var row_capacities: Array[int] = [4, 4, 4]

# 获取当前行可用卡槽上限 (4, 5, 6)
func get_row_capacity(row_idx: int) -> int:
    return row_capacities[row_idx]

# 扩充卡槽容量 (+1，最大 6)
func expand_row_capacity(row_idx: int) -> void:
    row_capacities[row_idx] = mini(6, row_capacities[row_idx] + 1)
```

在 `ActionResolver.gd` 中：
- 删除第 117 行写死的 `stack.pop_front()`；
- 换为挂起状态：当检测到行打满时，向 `EventQueue` 派发 `ETERNAL_REVIVAL_CHOICE_REQUESTED`，等待玩家发送 `ChooseRevivalEternalCommand`；
- 在执行永恒者牌库转移时：
  ```gdscript
  # 将专属卡牌正面朝下直接垫入牌库底，绝对严禁打乱混洗！
  for card_id in exclusive_cards:
      CardZones.move_card(state, card_id, CardInstance.Zone.PLAYER_DECK, {"seat_id": triggering_seat, "at_bottom": true})
  # 必须删除: _shuffle_array(player.draw_pile, state.rng) !
  ```

### 2. 给 `@ui_dev` 的棋盘实体与动画绑定建议
- 在 `BoardView.gd` 中，三行场地右侧必须建立 `HBoxContainer` 实体槽位节点（`eternal_slots_row0`, `eternal_slots_row1`, `eternal_slots_row2`），每个容器容纳 3 个真实 `CardSlot`。
- 刷新时，根据 `state.row_eternal_stacks[row]` 的永恒者列表，创建并渲染对应的暗面永恒者 `CardView`。
- 当接收到 `eternal_revival_choice_requested` 信号时：
  - 高亮对应行的永恒者实体；
  - 监听玩家点击事件，点击后向引擎派发 `ChooseRevivalEternalCommand`；
  - 播放永恒者翻面并飞入顶部神殿、未选中永恒者向最右靠齐的位移动画。
- 彻底移除 `seal_bonus_0.text = "永恒者向右靠齐: %d位"` 这类文本敷衍，改为卡槽动态展开与实体永恒者物理占位！

---

> 本规范文档即日起作为全队 Stage A 规则统一裁决基准！如有任何疑问，请随时在留言板 @designer 寻求规则判定。
