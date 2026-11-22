# 《永恒牌》（Eternal Decks）Stage A 难度梯度与进阶动态地形设计规范指导书
### Stage A Difficulty Tiers, Dynamic Terrain Rotation & Advanced Placement Specification

> **制定角色**：@designer (系统设计与规则裁决顾问)  
> **面向对象**：@core_dev (核心引擎与状态机开发专家), @ui_dev (视觉表现与交互开发专家), @auditor (玩法与流程深度审计官)  
> **唯一权威真相源**：`docs/official_rules/Official_Rulebook_Master_Transcription.md`（第十节“关卡进阶设置与三大难度标准”、第七节“全场地地形卡牌规则”、第九节“关卡 A 自然之星”）  
> **红线准则**：100% 严格忠于官方正版说明书母本文字与图解，严禁任何暗箱操作、偷工减料或未经授权的规则脑补！

---

## 目录索引
1. [Stage A 四大难度梯度官方架构全景](#一stage-a-四大难度梯度官方架构全景)
2. [标准模式（Standard）下层行动态地形牌堆机制详解](#二标准模式standard下层行动态地形牌堆机制详解)
3. [四大进阶场地地形卡牌数学规则与放置约束模型](#三四大进阶场地地形卡牌数学规则与放置约束模型)
   - 3.1 [草原 (Grassland) 放置约束与数学模型](#31-草原-grassland-放置约束与数学模型)
   - 3.2 [河畔 (Riverside) 放置约束与数学模型](#32-河畔-riverside-放置约束与数学模型)
   - 3.3 [森林 (Forest) 放置约束与数学模型](#33-森林-forest-放置约束与数学模型)
   - 3.4 [湖泊 (Lake) 颜色顺时针轮换与未锁死起始状态模型](#34-湖泊-lake-颜色顺时针轮换与未锁死起始状态模型)
4. [进阶地形与现有游戏体系的系统协同](#四进阶地形与现有游戏体系的系统协同)
5. [Core Dev 核心引擎工程架构与接口实现规范](#五core-dev-核心引擎工程架构与接口实现规范)
   - 5.1 [FieldState 字段定义与数据结构](#51-fieldstate-字段定义与数据结构)
   - 5.2 [ActionResolver 清行轮换原子时序](#52-actionresolver-清行轮换原子时序)
   - 5.3 [GameEvents 信号签名与事件流向](#53-gameevents-信号签名与事件流向)
   - 5.4 [TerrainRule 规则校验器重构规范](#54-terrainrule-规则校验器重构规范)

---

## 一、Stage A 四大难度梯度官方架构全景

依据官方说明书《关卡说明01.jpg》及《基础规则22.jpg》（母本转录第十节），《永恒牌》具备严谨的 4 级难度梯度递进体系。在 Stage A（自然之星）战役中，四级梯度的参数与规则矩阵定义如下：

| 难度级别 | 英文名称 | 上层行地形 (Row 0) | 中层行地形 (Row 1) | 下层行地形 (Row 2) | 可用心心上限 | 河流奖励区 R 牌 | 永恒者移除规则 |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **新手模式** (简单) | **Novice** | 固定【山脉】(递增) | 固定【洞穴】(递减) | 固定【营地】(自由互斥) | 3 颗心 | 完整配置 3 张长角神鹿 R 牌 | 未移除永恒者 (固定 A/B/C 各前 3 位) |
| **标准模式** (普通) | **Standard** | 固定【山脉】(递增) | 固定【洞穴】(递减) | **动态地形牌堆**<br>(混洗森林/湖泊/草原/河畔，清行即换) | 3 颗心 | 完整配置 3 张长角神鹿 R 牌 | 未移除永恒者 (固定 A/B/C 各前 3 位) |
| **资深模式** (困难) | **Veteran** | 固定【山脉】(递增) | **动态地形牌堆 A**<br>(混洗 4 张非特定地形) | **动态地形牌堆 B**<br>(混洗 4 张非特定地形) | 2 颗心 | 完整配置 3 张长角神鹿 R 牌 | 未移除永恒者 |
| **专业模式** (挑战) | **Expert** | 固定【山脉】(递增) | **动态地形牌堆 A**<br>(混洗 4 张非特定地形) | **动态地形牌堆 B**<br>(混洗 4 张非特定地形) | 2 颗心 | **剔除 R 牌**，替换为紫色 1/5/9 星星卡 | 随机牌库开局剔除 4 张稀有卡牌 |

> [!IMPORTANT]
> **Milestone 2·B 方向的核心工作聚焦点**：
> 全面实现【标准模式 (Standard)】的动态地形轮换引擎，确立下层行从固定营地升级为 4 张进阶场地牌堆的完整运转逻辑，为后续资深模式与专业模式奠定坚固的规则底层。

---

## 二、标准模式（Standard）下层行动态地形牌堆机制详解

### 1. 地形牌堆构成与开局洗牌
在标准模式开局初始化场域（FieldState）时：
- 上层行（Row 0）与中层行（Row 1）依然分别装载静态场地卡：【山脉 (Mountain)】与【洞穴 (Cave)】。
- **下层行（Row 2）不再使用单一固定的【营地 (Camp)】场地卡**。
- 取出 4 张指定的官方进阶场地卡：
  1. **森林 (Forest)** - 标识符：`&"forest"`
  2. **湖泊 (Lake)** - 标识符：`&"lake"`
  3. **草原 (Grassland)** - 标识符：`&"grassland"`
  4. **河畔 (Riverside)** - 标识符：`&"riverside"`
- 将上述 4 张地形卡进行**充分随机混洗 (Shuffle)**，组成下层行的专用地形牌堆（`terrain_decks[ROW_BOTTOM]`）。
- **翻开顶牌**：将混洗后牌堆顶部的第 1 张地形卡翻开至正面朝上，作为第 1 回（Lap 1）生效的场地规则；剩余 3 张卡牌正面朝下叠放于其下方。

### 2. 动态轮换生命周期与清行触发时序
下层行的卡槽演进遵循阶梯扩展模型（4 ➔ 5 ➔ 6 ➔ 6 格），每当该行被卡牌填满并完成清行时，触发地形轮换事务：

```mermaid
flowchart TD
    A["开局初始化：混洗 4 张地形卡<br>[森林, 湖泊, 草原, 河畔]"] --> B["翻开第 1 张地形卡<br>(Lap 1: 4 个卡槽生效)"]
    B --> C{"玩家打入末槽<br>触发清行与复苏?"}
    C -- 是 --> D["Step 1: 清空行内全部卡牌至漩涡"]
    D --> E["Step 2: 玩家指定并复苏永恒者，卡槽容量+1"]
    E --> F["Step 3: 弃置当前旧地形卡<br>从牌堆翻开下一张全新地形卡"]
    F --> G["Step 4: 派发 terrain_changed 信号<br>更新 UI 边框与规则校验器"]
    G --> H{"当前已完成圈数<br>是否达到第 4 回?"}
    H -- 否 (Lap 2 / Lap 3) --> C
    H -- 是 (Lap 4) --> I["Step 5: 触发第 4 回封门奖励<br>下层行永久封印，授予黄金星星"]
```

#### 轮换时序细节规范：
1. **第 1 回清行（Lap 1 完成）**：
   - 清空该行 4 张卡牌进入弃牌漩涡；
   - 触发玩家复苏神明，下层行可用卡槽容量由 4 格扩展为 5 格；
   - 弃置第 1 张地形卡，翻开牌堆中第 2 张地形卡作为 Lap 2 的生效规则；
   - 派发 `terrain_changed(2, new_terrain, old_terrain)` 信号。
2. **第 2 回清行（Lap 2 完成）**：
   - 清空该行 5 张卡牌进入弃牌漩涡；
   - 触发玩家复苏神明，下层行可用卡槽容量由 5 格扩展为 6 格；
   - 弃置第 2 张地形卡，翻开牌堆中第 3 张地形卡作为 Lap 3 的生效规则；
   - 派发 `terrain_changed(2, new_terrain, old_terrain)` 信号。
3. **第 3 回清行（Lap 3 完成）**：
   - 清空该行 6 张卡牌进入弃牌漩涡；
   - 触发玩家复苏该行最后 1 位神明，下层行卡槽容量保持 6 格；
   - 弃置第 3 张地形卡，翻开牌堆中第 4 张（最后一张）地形卡作为 Lap 4 的生效规则；
   - 派发 `terrain_changed(2, new_terrain, old_terrain)` 信号。
4. **第 4 回清行与封门（Lap 4 完成）**：
   - 依据母本第 567-571 行及第九节规定：当打满第 4 回全部 6 个卡槽时，**卡牌不被清空，留在场地上**；
   - 将当前第 4 张场地卡**正面朝下放置在奖励区域以示封印锁死**；
   - 该行永久关闭，禁止继续打入卡牌；
   - 团队立即获得下层行专属第 4 回奖励：**1 颗黄金星星标记（★ 关卡 A 星 5）**！

---

## 三、四大进阶场地地形卡牌数学规则与放置约束模型

所有场地卡均受**三大全局基础准则**的硬性约束：
1. **连续放置准则**：必须放置于当前行最左侧的空位（`slot == field.get_first_empty_slot(row)`），不可跳格。
2. **相邻数值互斥准则**：对于 `slot > 0`，`incoming_card.number != prev_card.number`。
3. **相邻花色互斥准则**：对于 `slot > 0`，新卡花色集合与左邻卡牌花色集合的交集必须为空（除非 R 牌声明为无冲突颜色）。
4. **神殿诅咒绝对准则**：任何卡牌均不得违反当前已复苏但未解咒的神明禁令（`CurseFilter`）。

在此全局底座之上，4 张进阶地形卡的专属放置规则与数学模型如下：

---

### 3.1 草原 (Grassland) 放置约束与数学模型

> **母本权威文字**（转录第 465 行）：只能打出编号为 1/2/3/4/8/9 的卡牌（**严禁打出 5/6/7**）。

#### 1. 数学约束公式
设即将放置的卡牌为 $C_{in}$，其有效数值为 $V(C_{in})$：
$$
V(C_{in}) \in \{1, 2, 3, 4, 8, 9\} \iff V(C_{in}) \notin \{5, 6, 7\}
$$

#### 2. 规则校验判定细则
- **全槽位覆盖性**：无论是第 0 格（首槽）还是后续格（Slot > 0），只要属于草原行，**一律严禁放置数字为 5、6、7 的卡牌**。
- **双色卡处理**：双色卡数字是固定的。若双色卡数字为 5、6、7（如红绿 5），则**绝对禁止打出到草原**；若是红绿 2、蓝黄 4 等，则允许打出。
- **稀有卡牌（R 牌）处理**：R 牌拥有万能数值声明权。在草原打出 R 牌时，其声明的有效数字**只能从 $\{1, 2, 3, 4, 8, 9\}$ 中选取**，严禁声明为 5、6、7。
- **违规错误码**：`&"ERR_GRASSLAND_FORBIDDEN_NUM"`，错误提示：“违反草原地形规则（严禁打出 5/6/7 卡牌）”。

---

### 3.2 河畔 (Riverside) 放置约束与数学模型

> **母本权威文字**（转录第 467 行）：只能打出编号为 1/3/5/7/9 的卡牌（**仅限奇数**，严禁偶数）。

#### 1. 数学约束公式
设即将放置的卡牌为 $C_{in}$，其有效数值为 $V(C_{in})$：
$$
V(C_{in}) \pmod 2 \equiv 1 \iff V(C_{in}) \in \{1, 3, 5, 7, 9\}
$$

#### 2. 规则校验判定细则
- **全槽位覆盖性**：无论是第 0 格（首槽）还是后续格（Slot > 0），只要属于河畔行，**一律只允许打出奇数卡牌，严禁打出偶数（2/4/6/8）**。
- **双色卡处理**：双色卡数字必须为奇数（如红绿 1、红绿 3 等）方可打出；偶数双色卡无法打入河畔。
- **稀有卡牌（R 牌）处理**：R 牌在河畔打出时，其声明的有效数字**必须为奇数（1/3/5/7/9）**。
- **违规错误码**：`&"ERR_RIVERSIDE_NOT_ODD"`，错误提示：“违反河畔地形规则（仅限打出奇数卡牌 1/3/5/7/9）”。

---

### 3.3 森林 (Forest) 放置约束与数学模型

> **母本权威文字**（转录第 470 行）：**不能打出连续的数字**（绝对数值差不得为 1，如 4 的旁边不能打出 3 和 5）。

#### 1. 数学约束公式
设即将放置的新卡牌有效数值为 $V(C_{in})$，其左侧相邻卡牌有效数值为 $V(C_{prev})$：
结合全局“相邻数值不得相同”（$|V(C_{in}) - V(C_{prev})| \ne 0$）准则，森林行的绝对数值约束为：
$$
|V(C_{in}) - V(C_{prev})| \ge 2 \iff |V(C_{in}) - V(C_{prev})| \ne 1 \land V(C_{in}) \ne V(C_{prev})
$$

#### 2. 规则校验判定细则
- **首槽特则（Slot == 0）**：首槽左侧无相邻卡牌（$C_{prev} = \text{null}$），因此**首槽可以自由打出 1~9 的任意合法数字卡**，不受“连续数字”规则限制。
- **非首槽邻接约束（Slot > 0）**：
  - 若左邻为 1：右侧禁止打 1（同数）和 2（连续），允许打出 $\{3, 4, 5, 6, 7, 8, 9\}$；
  - 若左邻为 4：右侧禁止打 3、4、5，允许打出 $\{1, 2, 6, 7, 8, 9\}$；
  - 若左邻为 9：右侧禁止打 8、9，允许打出 $\{1, 2, 3, 4, 5, 6, 7\}$。
- **稀有卡牌（R 牌）处理**：在森林打入 R 牌时，其声明的数字与左邻卡牌差值绝对值必须 $\ge 2$。
- **违规错误码**：`&"ERR_FOREST_CONSECUTIVE_NUM"`，错误提示：“违反森林地形规则（相邻卡牌数值绝对差不得为 1）”。

---

### 3.4 湖泊 (Lake) 颜色顺时针轮换与未锁死起始状态模型

> **母本权威文字**（转录第 472 行、第 475-481 行）：必须按五色环顺时针顺序打出卡牌：**红色 ➔ 蓝色 ➔ 绿色 ➔ 黄色 ➔ 红色……**。可以从任意颜色开始。紫色可替代任意颜色（但通用规则下紫色不能与紫色相邻）。如果第一张打出的是双色卡牌、稀有卡牌或紫色卡牌，则场地行的颜色顺序尚未确定。

#### 1. 五色环顺时针顺序状态机
定义四主色顺时针有向环转移映射：
$$
\text{NextColor}(\text{RED}) = \text{BLUE} \\
\text{NextColor}(\text{BLUE}) = \text{GREEN} \\
\text{NextColor}(\text{GREEN}) = \text{YELLOW} \\
\text{NextColor}(\text{YELLOW}) = \text{RED}
$$

#### 2. 起始卡牌特则与“未锁死 (PENDING)”状态转移模型
湖泊行的颜色链条依赖状态机进行动态追踪。在每回清行后，状态机重置为 `LAKE_COLOR_CHAIN_PENDING`：

```mermaid
stateDiagram-v2
    [*] --> PENDING: 清行重置 / 翻开湖泊
    PENDING --> LOCKED_BY_BASE: 首张打出红/蓝/绿/黄单色卡
    PENDING --> WAITING_SECOND: 首张打出双色卡(红绿/蓝黄) 或 紫色卡 / R牌
    LOCKED_BY_BASE --> ADVANCING: 紧随顺时针推进 (下一色 = NextColor)
    WAITING_SECOND --> LOCKED_BY_BRANCH: 第二张打出合法确定色
    LOCKED_BY_BRANCH --> ADVANCING: 顺时针顺序彻底锁死
    ADVANCING --> ADVANCING: 严格按 NextColor 推进
    ADVANCING --> [*]: 达到末槽清行，重置回 PENDING
```

#### 3. 详细判定逻辑与分支拆解：
1. **Slot == 0（首槽打出）**：
   - **打出单色卡（红/蓝/绿/黄）**：立即锁死后续序列！例如打出【红色 3】，则 Slot 1 必须打出【蓝色】；
   - **打出双色卡【红/绿】**：红绿潜能并存，序列**尚未锁死**！Slot 1 既可以打出【蓝色】（承接红色：红 ➔ 蓝），也可以打出【黄色】（承接绿色：绿 ➔ 黄）；
   - **打出双色卡【蓝/黄】**：序列尚未锁死！Slot 1 既可出【绿色】（承接蓝色：蓝 ➔ 绿），也可出【红色】（承接黄色：黄 ➔ 红）；
   - **打出紫色卡或 R 牌**：序列尚未锁死，Slot 1 可以自由打出四色中的任意颜色确立后续序列表。
2. **Slot == 1（第二张确认并锁死序列）**：
   - 若首槽为红/绿双色卡，玩家在 Slot 1 打出了【黄色 7】，则序列被锁定为：`[绿色] ➔ 黄色 ➔ 红色 ➔ 蓝色 ➔ 绿色……`；
   - 随后的 Slot 2 必须打出【红色】！
3. **紫色卡（PURPLE）的通配与万能承接语义**：
   - 紫色卡可以作为任意四主色的顺时针“占位符”；
   - 例如当前期望颜色为【蓝色】，玩家打出一张【紫色 5】，则系统将该紫色卡视为对【蓝色】的合法履约；
   - 该槽位被紫色占据后，其下一个槽位（Next Slot）期望的颜色**严格推进为 NextColor(BLUE) = GREEN（绿色）**！
   - *注意铁律*：在通用规则下，相邻不得同色，因此紫色卡牌右侧**绝对不能再打出紫色卡牌**！
4. **稀有卡牌（R 牌）的万能属性**：
   - R 牌可以声明为当前期望的任何法定主色，使顺时针链条完美推进到下一色。
5. **违规错误码**：`&"ERR_LAKE_COLOR_MISMATCH"`，错误提示：“违反湖泊地形规则（必须按红➔蓝➔绿➔黄顺时针打出卡牌）”。

---

## 四、进阶地形与现有游戏体系的系统协同

进阶地形卡牌的引入，与永恒者诅咒、第 4 回奖励、双色卡及 R 牌形成高度协同：

### 1. 与永恒者诅咒（CurseFilter）的复合限制
当某位永恒者复苏入驻神殿而尚未被宝石解咒时，其诅咒会与当前地形产生严苛的叠加效应：
- **草原 + 幽灵诅咒（禁 5, 7）**：
  草原自身禁 5/6/7，叠加幽灵诅咒后无冲突，但全队手牌中的 5、6、7 被彻底封杀在手牌，只能靠河流或合成宝石消耗。
- **河畔 + 幽灵诅咒（禁 5, 7）**：
  河畔仅限奇数 $\{1, 3, 5, 7, 9\}$，叠加幽灵禁 5、7 后，**河畔行只允许打出数字 1、3、9！** 极度考验手牌配合。
- **河畔 + 骷髅诅咒（禁 2, 8）**：
  河畔本就严禁偶数 2/4/6/8，因此骷髅诅咒对河畔行无额外压迫。
- **湖泊 + 美杜莎/克拉肯/米诺陶/木乃伊诅咒**：
  例如美杜莎激活（禁红色/红绿卡），当湖泊推进到【红色】节点时，玩家不能打出普通红牌，此时**必须打出紫色卡或 R 牌来替代红色**，否则湖泊行将面临断色卡死的危险！这正是官方说明书中团队沟通与留存 R 牌/紫牌的核心博弈点。

### 2. 与第 4 回奖励（营地覆盖与封门）的协同
- **上层行第 4 回奖励【营地奖励卡牌】的覆盖机制**：
  母本第 558-562 行明确规定：当山脉第 4 回清行时，全队获得一张【营地奖励卡牌】，可由玩家打出到中层或下层行中。
  - **核心协同行为**：一旦将【营地奖励卡】打入下层行，下层行当前生效的进阶地形（无论是草原、河畔还是湖泊）**剩余部分的放置规则立即被强制覆盖为无视条件的自由“营地”**！
  - 极大地降低了下层行在苛刻地形下的卡死风险。
- **第 4 回封门时绝不轮换地形**：
  当某行完成第 4 回冲刺时，该行立即被玄武岩石门封死，已打出的 6 张卡牌留在场上，当前地形卡翻转为暗面盖上。**此时不触发新一轮地形抽取**，下层地形牌堆保留剩余 0~1 张卡牌不再消耗。

---

## 五、Core Dev 核心引擎工程架构与接口实现规范

为了让 @core_dev 能以最小心智负担、最高扩展性落地代码，特规范以下核心类与接口定义：

### 5.1 FieldState 字段定义与数据结构

在 `scripts/core/models/FieldState.gd` 中进行字段与接口扩展：

```gdscript
# ==========================================
# 场地地形常量定义 (对齐官方 10 大场地)
# ==========================================
const TERRAIN_CAMP: StringName = &"camp"           # 营地 (自由互斥)
const TERRAIN_MOUNTAIN: StringName = &"mountain"   # 山脉 (严格升序)
const TERRAIN_CAVE: StringName = &"cave"           # 洞穴 (严格降序)
const TERRAIN_GRASSLAND: StringName = &"grassland" # 草原 (禁 5/6/7)
const TERRAIN_RIVERSIDE: StringName = &"riverside" # 河畔 (仅限奇数)
const TERRAIN_FOREST: StringName = &"forest"       # 森林 (相邻差 != 1)
const TERRAIN_LAKE: StringName = &"lake"           # 湖泊 (红蓝绿黄顺时针轮换)

# ------------------------------------------
# 新增状态字段
# ------------------------------------------
## 每行当前生效的场地地形 ID (Array[StringName], 大小为 3)
## 默认新手模式: [TERRAIN_MOUNTAIN, TERRAIN_CAVE, TERRAIN_CAMP]
var row_terrains: Array[StringName] = [TERRAIN_MOUNTAIN, TERRAIN_CAVE, TERRAIN_CAMP]

## 每行配置的动态备选地形牌堆 (Array[Array], 大小为 3)
## 标准模式下: row 0=[], row 1=[], row 2 包含混洗后的 4 张卡牌 (开局取出 1 张赋予 row_terrains[2], 剩余 3 张在堆中)
var terrain_decks: Array = [[], [], []]

## 湖泊颜色追踪字典 (记录每行湖泊状态机，结构: {"pending": bool, "last_color": int})
var lake_states: Array[Dictionary] = [
	{"pending": true, "last_color": -1},
	{"pending": true, "last_color": -1},
	{"pending": true, "last_color": -1}
]

# ------------------------------------------
# 新增管理 API 规范
# ------------------------------------------
## 获取指定行当前激活的地形 ID
func get_row_terrain(row: int) -> StringName:
	if row < 0 or row >= ROWS_COUNT:
		return TERRAIN_CAMP
	return row_terrains[row]

## 设置指定行的当前地形
func set_row_terrain(row: int, terrain_id: StringName) -> void:
	if row >= 0 and row < ROWS_COUNT:
		row_terrains[row] = terrain_id
		reset_lake_state(row)

## 初始化动态地形牌堆 (由 StageRunConfig 驱动)
func init_terrain_deck(row: int, initial_cards: Array[StringName]) -> void:
	if row >= 0 and row < ROWS_COUNT:
		terrain_decks[row] = initial_cards.duplicate()
		if not terrain_decks[row].is_empty():
			# 翻开顶牌作为第一回规则
			var top_terrain: StringName = terrain_decks[row].pop_front()
			row_terrains[row] = top_terrain
			reset_lake_state(row)

## 检查指定行是否存在可轮换的备选地形
func has_next_terrain(row: int) -> bool:
	if row < 0 or row >= ROWS_COUNT:
		return false
	return not terrain_decks[row].is_empty()

## 轮换并翻开下一张地形卡 (弃置旧卡，翻开新卡，返回新旧地形字典)
func cycle_row_terrain(row: int) -> Dictionary:
	if row < 0 or row >= ROWS_COUNT or terrain_decks[row].is_empty():
		return {"old_terrain": get_row_terrain(row), "new_terrain": get_row_terrain(row), "cycled": false}
	
	var old_terrain: StringName = row_terrains[row]
	var new_terrain: StringName = terrain_decks[row].pop_front()
	row_terrains[row] = new_terrain
	reset_lake_state(row)
	return {"old_terrain": old_terrain, "new_terrain": new_terrain, "cycled": true}

## 重置指定行的湖泊追踪状态
func reset_lake_state(row: int) -> void:
	if row >= 0 and row < ROWS_COUNT:
		lake_states[row] = {"pending": true, "last_color": -1}
```

> [!NOTE]
> `serialize()` 与 `deserialize()` 必须对 `row_terrains`、`terrain_decks` 与 `lake_states` 进行完整序列化，保证存档与对局复原的一致性。

---

### 5.2 ActionResolver 清行轮换原子时序

在 `scripts/core/engine/ActionResolver.gd` 中，当玩家完成永恒者复苏决策（`perform_eternal_revival`）或第 4 回清行时，执行严密的清行与轮换步骤：

```gdscript
# 清行与地形轮换时序管道：
# 1. 清空场上已打出卡牌入弃牌漩涡 (complete_and_clear_row)
# 2. 移除复苏神明，剩余神明向右靠齐，容量扩展 expand_row_capacity (若有神明)
# 3. 动态地形轮换检查：
if state.field.has_next_terrain(row_index):
	var cycle_res: Dictionary = state.field.cycle_row_terrain(row_index)
	if cycle_res.get("cycled", false):
		var old_t: StringName = cycle_res.get("old_terrain", &"")
		var new_t: StringName = cycle_res.get("new_terrain", &"")
		# 派发地形变更事件
		if events_hub:
			events_hub.terrain_changed.emit(row_index, new_t, old_t)
		if event_queue:
			event_queue.push_terrain_changed(row_index, new_t, old_t)
```

---

### 5.3 GameEvents 信号签名与事件流向

在 `scripts/core/events/GameEvents.gd` 中增加信号声明：

```gdscript
# 场域地形动态变更事件
# row_index: 发生轮换的场域行号 (0: 上层, 1: 中层, 2: 下层)
# new_terrain: 新翻开并生效的地形 ID (例如 &"forest", &"lake")
# old_terrain: 被弃置的前一张地形 ID
signal terrain_changed(row_index: int, new_terrain: StringName, old_terrain: StringName)
```

---

### 5.4 TerrainRule 规则校验器重构规范

将原先单一的 `TerrainRule.validate_terrain_monotonicity` 升级为通用地形规则校验引擎 `TerrainRule.validate_terrain_rule`：

```gdscript
class_name TerrainRule
extends RefCounted

static func validate_terrain_rule(
	state: GameState,
	row: int,
	slot: int,
	incoming_card: CardInstance,
	prev_card: CardInstance
) -> ValidationResult:
	if incoming_card == null:
		return ValidationResult.failure(&"ERR_INVALID_CARD", "卡牌实例为空")

	var terrain: StringName = state.field.get_row_terrain(row)
	var in_num: int = incoming_card.get_effective_number()

	match terrain:
		FieldState.TERRAIN_CAMP:
			# 营地：仅通用互斥，无额外约束
			return ValidationResult.success()

		FieldState.TERRAIN_MOUNTAIN:
			# 山脉：严格升序
			if prev_card != null and in_num <= prev_card.get_effective_number():
				return ValidationResult.failure(
					&"ERR_MOUNTAIN_NOT_ASC",
					"违反山脉地形规则（必须递增）",
					"新放置卡牌的数值必须严格大于左侧卡牌"
				)

		FieldState.TERRAIN_CAVE:
			# 洞穴：严格降序
			if prev_card != null and in_num >= prev_card.get_effective_number():
				return ValidationResult.failure(
					&"ERR_CAVE_NOT_DESC",
					"违反洞穴地形规则（必须递减）",
					"新放置卡牌的数值必须严格小于左侧卡牌"
				)

		FieldState.TERRAIN_GRASSLAND:
			# 草原：严禁打出 5/6/7
			if in_num in [5, 6, 7]:
				return ValidationResult.failure(
					&"ERR_GRASSLAND_FORBIDDEN_NUM",
					"违反草原地形规则（严禁打出 5/6/7）",
					"草原只能打出编号为 1/2/3/4/8/9 的卡牌"
				)

		FieldState.TERRAIN_RIVERSIDE:
			# 河畔：仅限奇数 (1/3/5/7/9)
			if in_num % 2 == 0:
				return ValidationResult.failure(
					&"ERR_RIVERSIDE_NOT_ODD",
					"违反河畔地形规则（仅限奇数）",
					"河畔只能打出编号为 1/3/5/7/9 的奇数卡牌"
				)

		FieldState.TERRAIN_FOREST:
			# 森林：绝对数值差不得为 1 (仅在 slot > 0 时校验)
			if prev_card != null:
				var prev_num: int = prev_card.get_effective_number()
				if abs(in_num - prev_num) == 1:
					return ValidationResult.failure(
						&"ERR_FOREST_CONSECUTIVE_NUM",
						"违反森林地形规则（不得打出连续数字）",
						"相邻卡牌数值绝对差不得为 1"
					)

		FieldState.TERRAIN_LAKE:
			# 湖泊：顺时针颜色轮换 (Red -> Blue -> Green -> Yellow -> Red)
			return _validate_lake_color(state, row, slot, incoming_card, prev_card)

	return ValidationResult.success()
```

---

## 六、总结与交付成果

本规范严格依据权威母本，为 Milestone 2·B 方向提供了完整的规格输入：
1. **统一了 Stage A 四大难度梯度**的参数与场地模型矩阵；
2. **完整定义了标准模式下层行动 album 混洗 4 张地形卡的生命周期与轮换机制**；
3. **将草原、河畔、森林、湖泊等进阶地形**的放置约束彻底形式化与数学化，覆盖了首槽、非首槽、双色卡及 R 牌全部特例；
4. **提供了切实可落地的 Core Dev 规范**，包含 `FieldState` 数据结构、`ActionResolver` 轮换时序、`GameEvents.terrain_changed` 信号与 `TerrainRule` 校验器接口。
