# 《永恒牌》（Eternal Decks）营地奖励卡机制数字化设计与生命周期 PRD
### Camp Reward Card Mechanic, Placement & Full Lifecycle Specification PRD
*(Task #81: 修复关卡 A 山脉第 4 轮营地卡缺失、建立即时二选一强制打入、物理占位临时突变与清行销毁恢复全生命周期)*

> **文档状态**：APPROVED (Ready for Development)  
> **文档版本**：v2.0.0 (Admin 终审修正定本)  
> **关联任务**：Vikunja Task #81 (P0)  
> **设计责任人**：产品与规则设计专家 (`designer_agent`)  
> **面向对象**：研发主控 (`coordinator_agent`)、核心逻辑开发 (`core_dev_agent`)、界面交互开发 (`ui_dev_agent`)、质量保证 (`qa_agent`)  
> **真理源依据**：
> - Admin 权威最高指示（2026-11-24）
> - 实体桌游说明书母本 [Official_Rulebook_Master_Transcription.md](file:///e:/GameStudyProject/EternalDecks/docs/official_rules/Official_Rulebook_Master_Transcription.md#L556-L562)（第 13 页第 4 回清行奖励、第 18 页米诺陶禁例）  

---

## 一、 机制背景与设计哲学 (Design Philosophy)

### 1. 关卡 A 专属第 4 回奖励与 RPG 避难所设定
在《永恒牌》实体桌游的关卡 A 冒险中，三行场地代表探险队伍攀登征服的三处严酷地貌：
- **上层行（山脉）**：严格单调递增（1↗9）；
- **中层行（洞穴）**：严格单调递减（9↘1）；
- **下层行（平原）**：通用互斥规则。

当队伍历经搏杀、第四次清空上层山脉天堑时，山脉行永久封印。此时触发桌游极具 RPG 史诗感的避难所机制：
> **“冒险者历经险阻踏破雪山之巅，并在险恶的洞穴深渊或平原中建立了一处神圣温暖的临时营地（Rest Refuge）。在营地搭建期间，该行后续探险完全进入宽松自由的营地休息法则。而当此段旅程最终完结（清行）时，营地拔营而去，山谷与洞穴重新恢复其严酷的远古法则。”**

### 2. 核心机制定本三大准则 (Admin 终审真理)
1. **不进入手牌持久持有 (No Hand Retention)**：
   - 营地卡绝不作为常规手牌滞留手牌区！
   - 作为 Stage A 山脉第 4 轮封印奖励，**一经获得，立即挂起主状态机，触发即时强制打出交互（高亮另外两行供玩家当场二选一）**！
2. **物理占位与规则临时突变 (Physical Slot & Temporary Mutation)**：
   - 玩家选定目标行（未封锁的洞穴行或营地行）后，营地卡立刻物理落入该行紧接在当前最后一张卡牌后的最左空槽，占用 1 个有效卡槽；
   - 该行后续所有空槽规则**临时突变**为宽松的【营地规则：相邻异色且异数】；
   - 若该槽位刚好是该行最后一个槽位，**立即触发该行永恒者复苏与清行**！
3. **完成清行后的生命周期终结 (Destruction & Terrain Restoration)**：
   - 包含营地卡的目标行在后续被填满并完成清行时，**营地卡随该行所有卡牌一同进入弃牌漩涡（Void/Discard）销毁退场**；
   - 营地卡离场后，该行的营地突变规则**立即失效，彻底恢复该行原有的场地地形规则**（例如洞穴下一圈恢复严格降序）！

---

## 二、 完整生命周期状态机流转 (State Machine Topology)

```mermaid
stateDiagram-v2
    [*] --> Mountain_Laps_4: 山脉行（Row 0）被填满触发第 4 轮清行
    
    state "阶段一: 触发与挂起 (Trigger & Suspend)" as Phase1 {
        Mountain_Laps_4 --> Seal_Mountain: 山脉触发封门（玄武岩石门永久封印）
        Seal_Mountain --> Grant_Camp_Reward: 生成【⛺ 营地奖励卡】实体
        Grant_Camp_Reward --> State_Suspended: 挂起主回合流转 (不轮转玩家)
        State_Suspended --> Highlight_Target_Rows: 高亮目标候选行 (洞穴/营地且未封未满)
    }

    state "阶段二: 强制二选一放置 (Forced Placement)" as Phase2 {
        Highlight_Target_Rows --> Select_Row: 玩家点击目标行（洞穴 Row 1 或 平原 Row 2）
        Select_Row --> Drop_Camp_Card: 营地卡落入 get_first_empty_slot(target_row)
        Drop_Camp_Card --> Slot_Occupied: 营地卡物理占用该槽位
        Slot_Occupied --> Mutate_Row_Rule: 目标行后续槽位临时突变为【营地法则】
    }

    state "阶段三: 连锁与推进 (Chain or Resume)" as Phase3 {
        Mutate_Row_Rule --> Check_End_Slot: 检查是否恰好占满行末槽 (is_row_trigger_slot)
        
        state "情况 A: 恰好占满末槽" as CaseA {
            Check_End_Slot --> Immediate_Revival: 立即触发目标行永恒者复苏与清行！
            Immediate_Revival --> Row_Cleared_Instantly: 全行卡牌（含营地卡）直接入弃牌漩涡
            Row_Cleared_Instantly --> Restore_Terrain_Instantly: 临时营地规则失效，恢复原地形
        }
        
        state "情况 B: 未占满末槽" as CaseB {
            Check_End_Slot --> Regular_Resume: 恢复主回合，后续数字牌自由打入
            Regular_Resume --> Later_Row_Completed: 后续某回合该行最终被填满清行
            Later_Row_Completed --> Destroy_Camp_Card: 营地卡随全行卡牌一同清入弃牌漩涡
            Destroy_Camp_Card --> Restore_Terrain: 营地突变失效，彻底恢复原地形规则！
        }
    }

    CaseA --> [*]: 结算完毕，推进后续正常回合
    CaseB --> [*]: 结算完毕，推进后续正常回合
```

---

## 三、 规则真理契约细则 (Rules Arbitration Details)

### 1. 触发与发放契约 (Trigger & Grant Contract)
- **触发条件**：`FieldState.ROW_MOUNTAIN`（Row 0）完成第 4 轮清行。
- **状态机挂起机制**：
  - 系统生成一个临时的 `CAMP_REWARD` 卡牌实例；
  - **不放入当前玩家手牌列表**，而是放入 `state.pending_camp_reward_card_id`；
  - 游戏状态切换为 `WAITING_CAMP_REWARD_TARGET`（等待营地卡放置目标），与永恒者复苏等待机制一致；
  - 此时操作权锁定给触发山脉第 4 轮清行的玩家（`triggering_seat`）。

### 2. 目标行合法性判定 (Target Legality)
合法的目标行必须同时满足以下条件：
1. **不能是山脉行自身**（Row 0 已封印）；
2. **目标行未被永久封印**（`not field.is_row_sealed(r)`）；
3. **目标行当前尚未填满**（`not field.is_row_full(r)`，即 `get_first_empty_slot(r) != -1`）。
> **注**：在正常对局中，候选行为洞穴行（Row 1）和营地行（Row 2）。如果其中某行已封印或已满，则系统自动高亮仅剩的 1 行；若两行均合法，呈现清晰的“二选一”高亮提示。

### 3. 物理落位与插槽占用 (Slot Mechanics)
- 玩家点击目标行后，营地卡自动落入该行当前的 `field.get_first_empty_slot(target_row)`；
- 营地卡占用该物理卡槽，其 `card_id` 写入 `field.grid[target_row][slot]`；
- **邻接合法性豁免**：营地卡无色相、无数值，打入时**无条件合法通过**与左邻已有数字牌的互斥检验。

### 4. 临时规则突变机制 (Temporary Mutation)
- 记录营地卡在该行的槽位：`field.set_row_camp_slot(target_row, slot)`；
- 自该槽位起，该行后续的所有空槽（`slot > camp_slot`）在放置常规手牌时：
  - **豁免原地形约束**：不再受原地形（如洞穴降序、草原禁 5/6/7 等）限制；
  - **启用营地规则**：仅要求与左邻卡牌满足【相邻异色且异数】；
- **紧邻营地卡右侧首张数字牌**：
  - 由于左邻是营地卡（无色无数），故该数字牌放置时无任何同色、同数冲突，可打出任意合法手牌（1~9 任意颜色，仅受神殿诅咒限制）；
- **营地卡右侧第 2 张及后续数字牌**：
  - 按常规营地规则与左邻数字牌校验异色异数。

### 5. 行满即时复苏结算 (Immediate Full-Row Revival)
- 若营地卡打入的位置恰好是该行的当前末位槽（即 `slot == field.get_row_capacity(target_row) - 1`）：
  - 营地卡落位后，该行立刻满足满行条件（`field.is_row_full(target_row) == true`）；
  - **引擎立即连环触发该行对应的清行流程**：
    - 若为第 1~3 回：唤起永恒者复苏选择弹窗，全行卡牌（含营地卡）清空入漩涡；
    - 若恰好为第 4 回：触发该行第 4 回封门奖励（如洞穴恢复全队已消耗的心心、营地获得黄金星 5），并执行玄武岩石门封印！

### 6. 清行销毁与地形恢复 (Lifecycle Termination & Restoration)
- 无论是即时末格清行，还是后续回合由玩家打入数字牌填满该行：
  - **清行卡牌流向**：调用 `field.complete_and_clear_row(target_row)` 时，营地卡与该行所有打出的卡牌一并移入弃牌漩涡（Void/Discard），不进入任何玩家手牌；
  - **营地标记彻底注销**：`field.set_row_camp_slot(target_row, -1)`；
  - **地形规则彻底恢复**：
    - 该行的临时营地突变**立刻失效**；
    - 该行在新一轮圈数中，**100% 恢复其原有的场地地形配置**（例如洞穴行下一轮重新遵循 9↘1 严格递减规则，决不能永久变为营地！）。

### 7. 米诺陶（C-2）技能互斥防护
- 官方母本严格规定：米诺陶卡牌置换能力“严禁与第 4 回奖励中获得的【营地】奖励卡牌进行交换！”；
- 当玩家试图使用米诺陶与场上槽位置换时，若目标槽位是营地奖励卡（`card.is_camp_reward()`），系统抛出 `ERR_MINOTAUR_CANNOT_SWAP_CAMP` 阻断。

---

## 四、 系统架构与数据契约 (Data Contracts & Engine API)

### 1. 卡牌定义 (`CardDefinition.gd`)
```gdscript
# scripts/core/models/CardDefinition.gd
enum CardType {
	NUMBER,         # 普通基础数字牌
	DUAL_COLOR,     # 双色牌 (同时具备主副双色)
	ABILITY,        # 能力牌
	ETERNAL_SKILL,  # 永恒者专属牌
	RARE,           # 河流稀有卡牌 (R 牌)
	GAME_OVER_CARD, # 河流底层游戏结束牌 (摸到直接判负)
	CAMP_REWARD     # 【新增】第 4 回山脉封印专属营地奖励卡
}

const CAMP_REWARD_DEF_ID: StringName = &"card_camp_reward"
```

### 2. 卡牌实例方法 (`CardInstance.gd`)
```gdscript
# scripts/core/models/CardInstance.gd
func is_camp_reward() -> bool:
	return definition != null and definition.card_type == CardDefinition.CardType.CAMP_REWARD
```

### 3. 场域状态管理 (`FieldState.gd`)
```gdscript
# scripts/core/models/FieldState.gd

## 每行营地卡所在的物理槽位索引（-1 表示该行当前无营地卡）
var row_camp_slots: Array[int] = [-1, -1, -1]

## 获取指定行营地卡所在插槽索引
func get_row_camp_slot(row: int) -> int:
	if row < 0 or row >= ROWS_COUNT:
		return -1
	return row_camp_slots[row]

## 设置指定行营地卡插槽
func set_row_camp_slot(row: int, slot: int) -> void:
	if row >= 0 and row < ROWS_COUNT:
		row_camp_slots[row] = slot

## 判断指定槽位是否处于营地规则覆盖区 (营地卡自身及右侧后续所有槽位)
func is_slot_under_camp_rule(row: int, slot: int) -> bool:
	if row < 0 or row >= ROWS_COUNT:
		return false
	var camp_slot: int = row_camp_slots[row]
	if camp_slot == -1:
		return false
	return slot >= camp_slot

## 清行时注销营地卡并恢复
func complete_and_clear_row(row: int) -> Array[int]:
	# ... 收集清除卡牌 ...
	row_camp_slots[row] = -1 # 彻底注销营地卡槽位，恢复原地形
	# ...
```

### 4. 游戏状态挂起与指令契约 (`GameState.gd` & `PlayCampRewardCommand.gd`)

```gdscript
# scripts/core/models/GameState.gd
## 挂起的待放置营地奖励卡 instance_id (-1 表示无待放置营地卡)
var pending_camp_reward_card_id: int = -1
## 营地奖励卡必须由该席位玩家打出
var pending_camp_reward_seat: int = -1
```

```gdscript
# scripts/core/commands/PlayCampRewardCommand.gd
class_name PlayCampRewardCommand
extends GameCommand

var target_row: int = -1

func _init(p_seat_id: int = -1, p_target_row: int = -1) -> void:
	command_type = &"PLAY_CAMP_REWARD"
	seat_id = p_seat_id
	target_row = p_target_row
```

### 5. 规则与放置校验器 (`PlacementValidator.gd` & `TerrainRule.gd`)

```gdscript
# scripts/core/rules/PlacementValidator.gd

## 验证即时营地卡放置
static func validate_camp_reward_placement(
	state: GameState,
	seat_id: int,
	target_row: int
) -> ValidationResult:
	if state.pending_camp_reward_card_id == -1:
		return ValidationResult.failure(&"ERR_NO_PENDING_CAMP", "当前没有待放置的营地奖励卡")
	if seat_id != state.pending_camp_reward_seat:
		return ValidationResult.failure(&"ERR_NOT_ACTIVE_SEAT", "非当前营地卡获得者操作")
	if target_row < 0 or target_row >= FieldState.ROWS_COUNT:
		return ValidationResult.failure(&"ERR_INVALID_ROW", "无效的场域行号")
	if target_row == FieldState.ROW_MOUNTAIN:
		return ValidationResult.failure(&"ERR_CANNOT_PLACE_MOUNTAIN", "营地卡只能打入另外两行之一")
	if state.field.is_row_sealed(target_row):
		return ValidationResult.failure(&"ERR_ROW_SEALED", "目标行已封印，无法设立营地")
	if state.field.is_row_full(target_row):
		return ValidationResult.failure(&"ERR_ROW_FULL", "目标行已满，无法打入营地卡")
	return ValidationResult.success()
```

```gdscript
# scripts/core/rules/TerrainRule.gd

static func validate_terrain_rule(
	state: GameState,
	row: int,
	slot: int,
	incoming_card: CardInstance,
	prev_card: CardInstance = null
) -> ValidationResult:
	# 【核心规则突变】：若该行该槽位已处于营地卡影响区，直接豁免原地形约束！
	if state.field.is_slot_under_camp_rule(row, slot):
		return ValidationResult.success()

	# ... 正常地形规则校验 ...
```

### 6. 清行与奖励结算重构 (`ActionResolver.gd`)

```gdscript
# scripts/core/engine/ActionResolver.gd

FieldState.ROW_MOUNTAIN:
	# 废除原有的直接机械替换 ROW_CAVE 地形代码！
	# 建立官方母本定本：生成营地卡实体并挂起状态机进入强制选行交互
	var camp_def: CardDefinition = CardFactory.get_camp_reward_definition()
	var camp_inst: CardInstance = state.create_card_instance(camp_def)
	
	state.pending_camp_reward_card_id = camp_inst.instance_id
	state.pending_camp_reward_seat = triggering_seat
	
	if events_hub:
		events_hub.camp_reward_triggered.emit(triggering_seat, camp_inst.instance_id)
```

---

## 五、 UI 交互与表现层规范 (Presentation & Interaction Spec)

### 1. 营地奖励卡触发仪式感 (Reward Trigger Ritual)
1. **山脉封印与镜头聚焦**：
   - 山脉第 4 轮完成，玄武岩石门合拢封印；
   - 伴随远古号角音效与金色光柱，山脉右端奖励槽位浮现出一张巨大的【⛺ 营地奖励卡】（`Camp Card`）；
2. **状态机强引导与高亮提示**：
   - 屏幕中央弹出轻量向导气泡：
     > `【山脉封印馈赠】请选择打入洞穴行或平原行，将后续卡槽改造为营地休息区！`
   - **全屏暗色半透明遮罩 (Dim Background)**，唯独高亮另外两行当前可用的最左空槽；
   - 候选目标槽位展现**温暖营火绿光呼吸环**（`#48BB78`，带脉冲向上箭头）。

### 2. 玩家点击落位与行突变动效
1. **卡牌飞入落位**：
   - 玩家点击洞穴行或平原行的卡槽后，营地卡沿优美抛物线平滑飞入该槽位（时长 0.45s，带轻微阻尼弹性）；
2. **行规则突变扩散波 (Mutation Shockwave)**：
   - 营地卡落位瞬间，以该槽位为中心向右侧发射一圈金橙色温暖光波；
   - 该槽位右侧的所有后续空格边框变为营火橙金光框；
   - 行首地形标牌旁显示徽章：`⛺ 营地法则生效中（相邻异色异数）`；
3. **末格连锁清行动效**：
   - 若打入后刚好填满该行，营地卡落位定格 0.3s 后，该行立即爆发清行金光，无缝切入永恒者复苏流程。

### 3. 清行离场与地形复原动效
1. **退场随全行化为星光入漩涡**：
   - 当目标行清空时，营地卡与该行所有数字牌以粒子流形式旋转收拢进入河流弃牌漩涡；
2. **地形原貌恢复告示**：
   - 营地卡退场后，行首徽章熄灭，地形标识淡入原貌（例如洞穴显示深蓝冰霜降序符文 `9↘1`）；
   - 提示栏微弹：`营地避难所已拔营，洞穴恢复严格递减法则！`。

---

## 六、 极端边界与容错矩阵 (Edge Cases & Safety Matrix)

| 场景序号 | 极限边界场景 | 预期正确行为与断言 | 防御与容错机制 |
| :---: | :--- | :--- | :--- |
| **EDGE-01** | **目标行仅剩最后 1 个空格** | 营地卡落入末位槽，**瞬间达成满行，同一帧内连环触发永恒者复苏与清行**。 | `PlayResolver` 检测 `is_row_trigger_slot`，无缝衔接 `_handle_row_completed`。 |
| **EDGE-02** | **洞穴行已全满，平原行未满** | 洞穴行不可选（暗色不可点击），自动仅高亮平原行供玩家单选落位。 | `validate_camp_reward_placement` 过滤满行。 |
| **EDGE-03** | **其余两行恰好全部被封印或全满（极罕见极限）** | 系统检测无可落位行，营地卡化为璀璨星尘直接移入弃牌漩涡，解除挂起。 | 兜底自动退场保护，严防对局死锁。 |
| **EDGE-04** | **米诺陶（C-2）试图置换场上的营地卡** | 置换操作被坚决拦截，弹出系统提示：`米诺陶神力无法置换神圣避难所营地卡！`。 | `PlacementValidator.validate_minotaur_swap` 拦截。 |
| **EDGE-05** | **玩家在挂起状态下试图点击手牌/宝石面板** | 除目标行槽位外，手牌、宝石槽、传牌按钮全部处于禁用/无响应状态。 | `InputStateMachine` 在 `WAITING_CAMP_REWARD_TARGET` 态屏蔽常规输入。 |

---

## 七、 质量验收标准 (QA Definition of Done)

QA 必须针对本 PRD 编写专属自动化与端到端测试用例套件（`tests/qa/test_camp_reward_lifecycle.gd`）：

- [ ] **AC-01 (封印触发与挂起验证)**：山脉（Row 0）完成第 4 轮清行封门瞬间，游戏**不轮转下一位玩家**，正确进入 `WAITING_CAMP_REWARD_TARGET` 状态；
- [ ] **AC-02 (不入常规手牌验证)**：触发山脉第 4 轮清行的玩家手牌数量**不增加**，营地卡不在常规手牌列表中；
- [ ] **AC-03 (二选一落位验证)**：执行 `PlayCampRewardCommand` 打入洞穴行，营地卡准确占用 `get_first_empty_slot(1)`，对应槽位存入营地卡 ID；
- [ ] **AC-04 (规则突变生效验证)**：在洞穴行已有 `[9]` 时打入营地卡（占 Slot 1），后续在 Slot 2 打入比前面数字更大的卡牌（如 `[8]` 或 `[9]` 异色，或 `[5]` 打入后续打破降序），**验证系统判定合法，成功落位**；
- [ ] **AC-05 (末格连锁清行验证)**：在目标行已有 3 张牌（差 1 张满行）时打入营地卡，**验证营地卡落位后同一时序立即触发永恒者复苏选择与清行流程**；
- [ ] **AC-06 (清行销毁与地形恢复验证)**：含有营地卡的目标行被清空后，**验证营地卡进入弃牌堆，`row_camp_slots[row] == -1`，且下一轮该行放置数字牌时必须严格遵守原地形规则（如洞穴必须降序，升序则报错 ERR_CAVE_NOT_DESC）**；
- [ ] **AC-07 (米诺陶置换免疫验证)**：对场上的营地卡使用米诺陶交换技能，**验证系统返回 ERR_MINOTAUR_CANNOT_SWAP_CAMP，置换失败**。

---

## 八、 研发拆解与跨 Agent 协作指引

- **Phase 1: 核心逻辑引擎实现 (Core Dev)**：
  - 更新 `CardDefinition`、`CardInstance`、`FieldState`（`row_camp_slots` 管理）；
  - 重构 `ActionResolver.gd:234`，移除全局覆写洞穴地形，改为生成 `pending_camp_reward` 并挂起；
  - 实现 `PlayCampRewardCommand` 与对应 Resolver，支持落位与末格连环清行；
  - 改造 `TerrainRule.gd`：在营地卡槽位及其右侧槽位短路放行原地形规则；
  - 改造 `complete_and_clear_row`：清空时回收营地卡入弃牌堆并恢复原地形；
  - 单测：`tests/core/test_camp_reward_rules.gd`。
- **Phase 2: UI 表现与交互引导 (UI Dev)**：
  - 营地卡卡牌视觉资产与帐篷篝火光效；
  - 触发山脉第 4 轮后的全屏聚焦二选一向导与目标行槽位脉冲高亮；
  - 营地卡落位抛物线动效与行突变光环；
  - 清行时营地卡退场与地形复原提示。
- **Phase 3: 独立质量验收 (QA)**：
  - 按 AC-01 至 AC-07 执行全量自动化断言测试，出具验收报告。
