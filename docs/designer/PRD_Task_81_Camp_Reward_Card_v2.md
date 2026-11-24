# 《永恒牌》（Eternal Decks）营地奖励卡机制数字化设计与全生命周期 PRD (v2.0)
### Camp Reward Card Physical Placement, Mutation & Full Lifecycle PRD v2.0
*(Task #81: 基于实体桌游说明书第 13 页母本定本——场地右上端实体卡展示、即时二选一强制打出、物理占槽局部规则突变、随牌弃置与山脉场地卡封印)*

> **文档状态**：APPROVED (Ready for Development)  
> **文档版本**：v2.0.0 (母本 1:1 对齐终审定本)  
> **关联任务**：Vikunja Task #81 (P1)  
> **设计责任人**：产品与规则设计专家 (`designer_agent`)  
> **面向对象**：研发协调与架构主控 (`coordinator_agent`)、核心逻辑开发 (`core_dev_agent`)、界面交互开发 (`ui_dev_agent`)、质量保证 (`qa_agent`)  
> **真理源依据**：
> - 实体桌游说明书母本 [Official_Rulebook_Master_Transcription.md](file:///e:/GameStudyProject/EternalDecks/docs/official_rules/Official_Rulebook_Master_Transcription.md#L556-L571)（第 13 页第 4 回清行奖励与场地关闭机制、第 18 页米诺陶禁例、第 187-205 行开局场地布局）  
> - Admin 权威最高终审指示（2026-11-25：纠正假数据与后台静默变更，完全复刻实体母本实体卡物理交互流程）

---

## 一、 机制背景与母本真理溯源 (Background & Ground Truth)

### 1. 实体说明书母本文字与原图解构 (`docs/official_rules` 第 13 页原图及规则文字)

根据母本第 556-571 行及开局设置章节，实体桌游的真实规则体系如下：
1. **场地右上端物理插槽初始设置**：
   - 场地共分三行：上层行（山脉）、中层行（洞穴）、下层行（营地/新手平原）；
   - 场地最右侧一列为**【第 4 回奖励区域】**，其中上层行最右侧的插槽内，在**游戏开局初始摆放时即放置了一张正面朝上的实体【营地】奖励卡牌**！
2. **上层行第 4 回清行收关与奖励触发**：
   - 每一行在第 1、第 2、第 3 回清空时，复苏一位永恒者并清空该行卡牌；
   - **当上层行（山脉）第 4 次被清空（打出第 4 张收关牌）时，立即触发上层行专属的第 4 回奖励**：
     > “立即将放置在该行右端的【营地】奖励卡牌打出到**场地的另外两行之一**！
     > 这将使该被选行**剩余部分的放置规则直接变更为无视条件的“营地”**！
     > 一旦你清空了该被选行，将营地奖励卡牌与该行所有其他打出的卡牌一起移动至弃置区域。”
3. **山脉场地永久关闭与封印机制**：
   - 实体规则第 567-570 行明文规定：
     > “**一旦场地行被清空四次，就不能再向该行打出卡牌了！**
     > 为了表明该行已关闭，已打出的卡牌将**不被清空**，留在场地上。
     > 将该行的场地卡牌**正面朝下**放置在奖励区域以示封印。”

### 2. 前期缺陷复盘与 V2.0 重构核心定本

前期开发存在的严重缺陷：
- 错误地在后台静默将中层洞穴整行永久修改为营地规则；
- 剥夺了玩家在另外两行（中层或下层）之间的自主抉择权；
- 缺少场地右上端实体营地卡的初始存在与拿取打出交互，导致玩家误以为“没有获得营地卡”；
- 混淆了“清空卡牌”与“山脉第 4 回卡牌留在场上封印”的母本物理事实。

**V2.0 确立的 7 大母本真理铁律**：
1. **场地右上端实体呈现**：开局即在场地右上端奖励槽位放置实体【营地奖励卡牌】；
2. **打出收关牌即时挂起**：山脉第 4 次打出收关牌时，主回合立即挂起，进入 `AWAITING_CAMP_REWARD_TARGET_ROW` 决策态；
3. **强制二选一打出**：打出收关牌的玩家必须在中层洞穴或下层营地（未封印且未满）中选择一行；
4. **物理占槽与实体渲染**：营地卡物理落入被选行紧随已有卡牌的下一个空槽，占用 1 个有效卡槽并渲染实体卡牌；
5. **局部规则突变**：自该打出的营地卡开始，该被选行后续“剩余部分”的卡槽放置规则立即变更为【营地法则】（相邻异色且异数，豁免原地形约束）；
6. **随行弃置与地形复原**：当该被选行未来被填满清空时，营地卡与该行所有打出的卡牌一同移入弃牌漩涡（不进手牌），该行原地形规则彻底恢复；
7. **山脉终极关闭表现**：山脉达成 4 回通关后，已打出卡牌**保留在场上不被清空**，山脉场地地形卡**正面朝下（翻面暗置）**移入右侧奖励区，永久封闭该行。

---

## 二、 完整生命周期状态机时序 (State Machine Topology)

```mermaid
stateDiagram-v2
    [*] --> GameSetup: 游戏初始设置
    GameSetup --> Mountain_Row_Active: 场地右上端(Row 0右侧)放置实体【⛺ 营地奖励卡】
    
    state "阶段一: 触发与挂起 (Trigger & Suspend)" as Phase1 {
        Mountain_Row_Active --> Mountain_Lap4_Play: 玩家打入第 4 轮收关牌填满山脉
        Mountain_Lap4_Play --> Suspend_Turn: 暂停主回合流转 (不轮转玩家，不结算摸牌)
        Suspend_Turn --> Seal_Mountain_Row: 山脉4张卡牌保留在场上！山脉场地卡翻面朝下移入右侧奖励区
        Seal_Mountain_Row --> Enter_Awaiting_Target: 状态机进入 AWAITING_CAMP_REWARD_TARGET_ROW
        Enter_Awaiting_Target --> Highlight_Valid_Rows: 高亮候选目标行 (中层洞穴 或 下层营地/平原)
    }

    state "阶段二: 玩家二选一放置 (Forced Placement)" as Phase2 {
        Highlight_Valid_Rows --> Player_Select_Row: 触发收关的玩家点击目标行
        Player_Select_Row --> Camp_Fly_To_Slot: 营地卡从右上奖励槽位飞出并落入目标行首个空槽
        Camp_Fly_To_Slot --> Physical_Slot_Occupied: 目标行物理卡槽被营地卡占用 (渲染实体牌面)
        Physical_Slot_Occupied --> Mutate_Trailing_Slots: 该槽位起后续剩余卡槽规则变更为【营地】
    }

    state "阶段三: 连锁判定与主流程恢复 (Chain or Resume)" as Phase3 {
        Mutate_Trailing_Slots --> Check_If_Row_Full: 检查营地卡是否恰好落入目标行最后卡槽
        
        state "分支 A: 恰好填满目标行末槽" as BranchA {
            Check_If_Row_Full --> Immediate_Row_Clear: 立即触发目标行永恒者复苏与清行！
            Immediate_Row_Clear --> Clear_With_Camp_To_Vortex: 全行卡牌 (包含营地卡) 移入弃牌漩涡
            Clear_With_Camp_To_Vortex --> Reset_Camp_Mutation: 营地卡离场，突变失效，恢复原地形
        }
        
        state "分支 B: 目标行尚未填满" as BranchB {
            Check_If_Row_Full --> Resume_Normal_Turn: 恢复主回合，后续玩家可向营地后槽位自由打牌
            Resume_Normal_Turn --> Future_Row_Completed: 后续回合某玩家打入卡牌最终填满该行
            Future_Row_Completed --> Future_Clear_To_Vortex: 全行卡牌 (包含营地卡) 一并移入弃牌漩涡
            Future_Clear_To_Vortex --> Future_Reset_Terrain: 营地卡离场，突变失效，彻底恢复原地形！
        }
    }

    BranchA --> [*]: 流程结算完毕，进入后续正常回合
    BranchB --> [*]: 流程结算完毕，进入后续正常回合
```

---

## 三、 规则真理细则与数学契约 (Rules Arbitration Details)

### 1. 场地右上端实体营地卡初始化契约 (Setup Contract)
- **初始位置**：场域状态中维护 `field.reward_camp_card_id`；
- **卡牌属性**：
  - `CardType.CAMP_REWARD`；
  - `def_id` = `&"card_camp_reward"`；
  - `color` = `COLOR_NONE`（无颜色）；
  - `number` = `0`（无数值，非数字牌）；
- **卡牌初始所在区域**：
  - `CardInstance.Zone.REWARD_SLOT`（场地右上端第 4 回奖励区）；
  - UI 表现层在上层行最右端渲染展示该卡牌正面，卡面印有专属营地帐篷图腾。

### 2. 状态机挂起与决策态契约 (State Transition Contract)
- **触发条件**：当前打出的手牌使得 `field.ROW_MOUNTAIN` 完成第 4 轮满行（`row_laps[0] == 3` 且打入后 `is_row_full(0) == true`）。
- **状态机迁移**：
  ```gdscript
  state.phase = GameState.Phase.AWAITING_CAMP_REWARD_TARGET_ROW
  state.pending_camp_reward_card_id = field.reward_camp_card_id
  state.pending_camp_reward_seat = triggering_seat_id
  ```
- **回合流转阻断**：
  - 禁止调用 `TurnLifecycleManager.advance_turn()`；
  - 禁止轮转当前行动席位；
  - 常规手牌区、宝石制作面板、摸牌/传牌按钮全部进入非激活/不可交互状态。

### 3. 山脉永久关闭与场地卡翻面封印 (Mountain Row Closure)
- **卡牌不被清空**：
  - 区别于前 3 回清行调用 `complete_and_clear_row(ROW_MOUNTAIN)`；
  - 第 4 回达成时，调用 `complete_and_seal_row(ROW_MOUNTAIN)`；
  - **山脉行当前打出的 4 张卡牌继续保留在场地上展示，决不清除进弃牌堆！**
- **场地地形卡正面朝下封印**：
  - 山脉行最左侧的【山脉】场地卡，执行翻转动效，翻至牌背朝上（正面朝下），并移入右侧奖励区；
  - 山脉行状态标记为 `field.is_row_sealed(0) = true`，此后任何卡牌均无法再打入山脉行。

### 4. 目标行合法性判定矩阵 (Target Row Legality)
收关玩家打出营地卡时，目标行必须且仅能从满足以下全部条件的行中二选一：
1. `target_row != FieldState.ROW_MOUNTAIN`（严禁打入山脉自身）；
2. `not field.is_row_sealed(target_row)`（目标行尚未被第 4 回封印）；
3. `not field.is_row_full(target_row)`（目标行当前存在空槽，即 `get_first_empty_slot(target_row) != -1`）。

**极端边界保护 (EDGE-03)**：
- 若中层行与下层行均已被封印或均已填满（极其罕见极限），营地卡无法打出；
- 系统自动将营地卡移入弃牌漩涡（`Zone.VORTEX`），解除挂起，恢复主回合，避免对局死锁。

### 5. 物理占槽与实体渲染 (Physical Slot & Rendering)
- 玩家确认目标行后，系统定位 `slot = field.get_first_empty_slot(target_row)`；
- 营地卡从右上奖励区物理移动至 `field.grid[target_row][slot]`，占用该槽位；
- `CardZones.move_card(state, camp_card_id, CardInstance.Zone.FIELD, {"row": target_row, "slot": slot})`；
- UI 在该卡槽中实例化并渲染营地卡实体。

### 6. 局部规则突变契约 (Local Camp Mutation)
- 场域记录突变基准点：`field.set_row_camp_slot(target_row, slot)`；
- **突变覆盖范围**：仅覆盖该行中 `current_slot >= camp_slot` 的所有后续卡槽；
- **放置规则判定**：
  - **原地形约束豁免**：自 `camp_slot` 开始，目标行原本的地形规则（如洞穴严格降序、草原限制等）**彻底失效**；
  - **营地法则生效**：后续槽位放置手牌时，仅需遵循实体桌游通用相邻互斥规则——**相邻卡牌不得同颜色、不得同数字**；
  - **营地卡右侧首张数字牌（`camp_slot + 1`）**：
    - 由于营地卡自身无色相（`COLOR_NONE`）、无数字（`0`），因此打入该槽位的首张数字牌**与左侧营地卡完全不冲突**！玩家可打出 1~9 任意颜色合规手牌（仅受神殿永恒者诅咒限制）；
  - **营地卡右侧第 2 张及后续数字牌**：
    - 正常与左邻已打出的数字牌比对异色异数。

### 7. 目标行清空、随牌弃置与原地形复原 (Row Cleared & Discard to Vortex)
- 当被选目标行达到满行条件并执行清行时（无论是在落位时因恰好填满末槽而即时清行，还是在后续回合由玩家打入卡牌填满）：
  1. **全行卡牌（含营地卡）一并移入弃牌漩涡**：
     - `field.complete_and_clear_row(target_row)` 遍历收集所有卡牌 ID；
     - 营地卡 `camp_card_id` 随全行数字牌一并移入 `Zone.VORTEX`（弃牌堆）；
  2. **突变注销与地形复原**：
     - `field.set_row_camp_slot(target_row, -1)`；
     - 该行的营地规则突变**立即终止**；
     - 该行在新一轮圈数中，**100% 恢复其原有的场地地形配置**（例如洞穴行下一轮重新遵循 9↘1 严格递减规则，决不能永久变为营地！）。

### 8. 米诺陶（C-2）技能互斥防护 (Minotaur Swap Prohibition)
- 实体说明书第 18 页明文禁令：米诺陶置换能力“严禁与第 4 回奖励中获得的【营地】奖励卡牌进行交换！”；
- 当玩家发动米诺陶置换技能并选中场上槽位时：
  ```gdscript
  var target_card = state.get_card_instance(field.grid[row][slot])
  if target_card and target_card.is_camp_reward():
      return ValidationResult.failure(&"ERR_MINOTAUR_CANNOT_SWAP_CAMP", "米诺陶神力严禁与营地奖励卡进行置换！")
  ```

---

## 四、 核心数据模型契约 (Data Contracts & Engine API)

### 1. 枚举与基础常量扩展

#### `CardDefinition.gd`
```gdscript
# scripts/core/models/CardDefinition.gd
enum CardType {
	NUMBER,         # 普通基础数字牌
	DUAL_COLOR,     # 双色牌
	ABILITY,        # 能力牌
	ETERNAL_SKILL,  # 永恒者专属牌
	RARE,           # 河流稀有卡牌 (R 牌)
	GAME_OVER_CARD, # 游戏结束牌
	CAMP_REWARD     # 【母本定本】上层行第 4 回专属实体营地奖励卡
}

const CAMP_REWARD_DEF_ID: StringName = &"card_camp_reward"
```

#### `CardInstance.gd`
```gdscript
# scripts/core/models/CardInstance.gd
enum Zone {
	DECK,
	HAND,
	FIELD,
	RIVER,
	REST_SITE,
	VORTEX,
	REWARD_SLOT     # 【新增】场地右侧第 4 回奖励区插槽
}

func is_camp_reward() -> bool:
	return definition != null and definition.card_type == CardDefinition.CardType.CAMP_REWARD
```

#### `GameState.gd`
```gdscript
# scripts/core/models/GameState.gd
enum Phase {
	NORMAL,                             # 正常回合行动阶段
	AWAITING_REVIVAL_CHOICE,            # 挂起态：等待打出收关牌的玩家选择复苏永恒者
	AWAITING_CAMP_REWARD_TARGET_ROW     # 【母本定本】：等待山脉第4回清行后放置营地奖励卡
}

## 场地右上端实体营地卡 ID
var reward_camp_card_id: int = -1

## 挂起的待放置营地奖励卡 instance_id (-1 表示无)
var pending_camp_reward_card_id: int = -1

## 营地奖励卡必须由该席位玩家打出
var pending_camp_reward_seat: int = -1
```

### 2. 场域状态管理契约 (`FieldState.gd`)

```gdscript
# scripts/core/models/FieldState.gd

## 每行营地卡所在的物理槽位索引（-1 表示该行当前无营地卡）
var row_camp_slots: Array[int] = [-1, -1, -1]

## 场地右上端预置的营地奖励卡牌 ID
var reward_camp_card_id: int = -1

## 获取指定行营地卡所在插槽索引
func get_row_camp_slot(row: int) -> int:
	if row < 0 or row >= ROWS_COUNT:
		return -1
	return row_camp_slots[row]

## 设置指定行营地卡插槽
func set_row_camp_slot(row: int, slot: int) -> void:
	if row >= 0 and row < ROWS_COUNT:
		row_camp_slots[row] = slot

## 判断指定槽位是否处于营地法则生效区 (营地卡自身及右侧后续所有槽位)
func is_slot_under_camp_rule(row: int, slot: int) -> bool:
	if row < 0 or row >= ROWS_COUNT:
		return false
	var camp_slot: int = row_camp_slots[row]
	if camp_slot == -1:
		return false
	return slot >= camp_slot

## 清行时注销营地卡并恢复
func complete_and_clear_row(row: int) -> Array[int]:
	var cleared_cards: Array[int] = []
	var cap: int = get_row_capacity(row)
	for s in range(cap):
		var cid: int = grid[row][s]
		if cid != -1:
			cleared_cards.append(cid)
		grid[row][s] = -1

	row_camp_slots[row] = -1 # 彻底注销营地卡槽位，突变终止，恢复原地形
	row_laps[row] += 1
	return cleared_cards

## 山脉第 4 回封门流程 (母本第 569 行：不清除卡牌，保留场上卡牌展示)
func complete_and_seal_row(row: int) -> void:
	if row < 0 or row >= ROWS_COUNT:
		return
	row_sealed[row] = true
	# 注意：grid[row] 保持原有打出卡牌不变，不重置为 -1！
```

### 3. 指令与校验契约 (`PlayCampRewardCommand.gd` & `PlacementValidator.gd`)

```gdscript
# scripts/core/commands/PlayCampRewardCommand.gd
class_name PlayCampRewardCommand
extends GameCommand

var target_row: int = -1

func _init(p_seat_id: int = -1, p_target_row: int = -1) -> void:
	super._init(ActionType.PLAY_CAMP_REWARD, p_seat_id)
	target_row = p_target_row
```

```gdscript
# scripts/core/rules/PlacementValidator.gd

## 验证即时营地卡放置
static func validate_camp_reward_placement(
	state: GameState,
	seat_id: int,
	target_row: int
) -> ValidationResult:
	if state.phase != GameState.Phase.AWAITING_CAMP_REWARD_TARGET_ROW:
		return ValidationResult.failure(&"ERR_INVALID_PHASE", "当前不是等待营地奖励卡放置阶段")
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

### 4. 地形规则短路放行 (`TerrainRule.gd`)

```gdscript
# scripts/core/rules/TerrainRule.gd

static func validate_terrain_rule(
	state: GameState,
	row: int,
	slot: int,
	incoming_card: CardInstance,
	prev_card: CardInstance = null
) -> ValidationResult:
	# 【核心突变豁免】：若该槽位处于营地卡覆盖区，原地形严苛规则短路放行！
	if state.field.is_slot_under_camp_rule(row, slot):
		return ValidationResult.success()

	# ... 正常执行山脉升序、洞穴降序、湖泊异色等原地形判定 ...
```

### 5. 事件中心信号契约 (`GameEvents.gd`)

```gdscript
# scripts/core/events/GameEvents.gd

## 营地奖励卡就绪触发 (通知 UI 展现聚焦与选行引导)
signal camp_reward_triggered(seat_id: int, camp_card_id: int)

## 营地奖励卡成功落位 (通知 UI 表现飞入动效与行突变光环)
signal camp_reward_placed(seat_id: int, target_row: int, slot: int, camp_card_id: int)

## 山脉场地卡封印翻面 (通知 UI 表现场地卡翻转并移入右侧奖励区)
signal mountain_row_sealed(row: int, card_ids_retained: Array[int])
```

---

## 五、 UI 交互与沉浸式手感规范 (Presentation & Interaction Spec)

### 1. 场地右上端实体卡展示 (Static Board Setup)
1. **开局渲染**：
   - 场地右上端（上层行山脉最右侧插槽）常态显示实体【⛺ 营地奖励卡】；
   - 卡牌样式：精美帐篷与篝火绘卷，金黄边框微光常亮；
   - 悬停 Tips：
     > `【第 4 回封印奖励：营地卡】`  
     > `当上层山脉第 4 次被清空时，当前玩家可将此卡打入另外两行之一，将其后续卡槽永久改造为营地休息区，直至该行被清空！`

### 2. 山脉收关触发与高亮仪式感 (Trigger & Selection Ritual)
1. **山脉收关动效 (Mountain Closure)**：
   - 玩家打入第 4 轮收关牌瞬间，山脉行 4 张卡牌凝固金辉，**留在原位不消失**；
   - 行首山脉地形卡翻面旋转（正面朝下暗置），平移滑入右侧奖励区；
   - 屏幕微震（0.15s），响起深沉的石门封印与远古号角音效；
2. **营地卡浮起与聚光灯 (Spotlight & Float)**：
   - 右上端【营地奖励卡】浮起微缩放大 1.15 倍，伴随神圣金色光柱；
   - 屏幕背景微暗（半透明暗角遮罩 30%）；
   - 界面弹出向导横幅气泡：
     > `【⛺ 获得山脉封印奖励】请点击选择中层洞穴或下层营地，将后续卡槽改造为营地！`
3. **二选一行高亮指示 (Row Highlights)**：
   - 中层行与下层行（若合法）的首个可用空槽展现**温润营火绿光脉冲光环**（`#48BB78`）；
   - 行中央浮现动态虚线光标与点击手势提示；
   - 鼠标悬停在候选行卡槽时，显示预览幽灵卡牌（Ghost Card）与文字：“点击在此建立临时避难所”。

### 3. 落位飞行与行突变光波 (Placement & Shockwave)
1. **抛物线飞入动效**：
   - 玩家点击目标行槽位后，营地卡从右上奖励槽位沿优美贝塞尔曲线飞向目标槽位（飞行时长 0.4s，带轻微缩放与落位弹性阻尼）；
2. **突变扩散冲击波 (Mutation Shockwave)**：
   - 营地卡落位瞬间，以该卡槽为圆心向右侧所有槽位横向激发一圈橙金色温暖光环；
   - 该槽位右侧的所有空格边框变为营火橙金光框；
   - 槽位上方悬浮轻量徽章提示：`⛺ 营地法则（相邻异色异数）`。

### 4. 目标行清空退场与原貌复原动效 (Clear & Restoration)
1. **粒子退场**：
   - 目标行达成清行时，营地卡与该行所有数字牌化作金色星尘旋转汇入中央弃牌漩涡；
2. **原地形标识复原**：
   - 营地卡离场后，行突变光框熄灭，地形标识重现其原始地貌（例如洞穴显示深蓝冰霜降序符文 `9↘1`）；
   - 底部通知栏微弹：`营地避难所已拔营，洞穴恢复严格递减法则！`。

---

## 六、 极端边界与容错防御矩阵 (Edge Cases & Safety Matrix)

| 场景编号 | 极端边界场景 | 预期正确行为与断言 | 防御与容错机制 |
| :---: | :--- | :--- | :--- |
| **EDGE-01** | **目标行仅剩最后 1 个空格** | 营地卡落入末位槽瞬间达成满行，**同一时序内连环触发永恒者复苏与清行**。 | `PlayResolver` 检测 `is_row_trigger_slot`，无缝衔接 `_handle_row_completed`。 |
| **EDGE-02** | **洞穴行已全满，下层行未满** | 洞穴行不可选（暗色不可点击），系统自动仅高亮下层行供玩家单选落位。 | `validate_camp_reward_placement` 严格过滤满行。 |
| **EDGE-03** | **其余两行恰好全部被封印或全满** | 系统检测无可落位行，营地卡自动移入弃牌漩涡，解除挂起，主回合恢复。 | 兜底自动退场保护，严防对局死锁。 |
| **EDGE-04** | **米诺陶（C-2）试图置换场上的营地卡** | 置换操作被坚决拦截，系统报错 `ERR_MINOTAUR_CANNOT_SWAP_CAMP`。 | `PlacementValidator.validate_minotaur_swap` 拦截。 |
| **EDGE-05** | **挂起状态下玩家点击常规手牌/宝石区** | 手牌、宝石槽、传牌按钮全部处于禁用/无响应状态。 | 状态机处于 `AWAITING_CAMP_REWARD_TARGET_ROW`，屏蔽非目标行输入。 |
| **EDGE-06** | **撤销/重放机制（若适用）** | 营地卡放置过程支持完整 ActionTransaction 回滚。 | 事务回滚精确恢复 `row_camp_slots` 与 `reward_camp_card_id`。 |

---

## 七、 质量验收标准 (QA Definition of Done - AC 条目)

QA 必须针对本 PRD 编写专属自动化与端到端测试用例套件（`tests/qa/test_camp_reward_lifecycle_v2.gd`）：

- [ ] **AC-01 (开局实体卡存在性验证)**：游戏开局初始化后，验证 `field.reward_camp_card_id > 0`，且该卡处于 `Zone.REWARD_SLOT`，卡牌类型为 `CardType.CAMP_REWARD`；
- [ ] **AC-02 (山脉第 4 回收关触发与挂起验证)**：山脉完成第 4 轮满行瞬间，验证游戏**不轮转下一位玩家**，状态机正确进入 `AWAITING_CAMP_REWARD_TARGET_ROW` 状态；
- [ ] **AC-03 (山脉卡牌保留与场地卡封印验证)**：山脉完成第 4 轮封印后，验证山脉行 4 张卡牌**继续保留在 `field.grid[0]` 中未被清空**，`field.is_row_sealed(0) == true`；
- [ ] **AC-04 (不入手牌与二选一落位验证)**：触发山脉收关的玩家手牌数量不增加；执行 `PlayCampRewardCommand` 打入中层洞穴行，验证营地卡准确占用 `get_first_empty_slot(1)`，`field.grid[1][slot] == camp_card_id`；
- [ ] **AC-05 (局部规则突变生效验证)**：在洞穴行打入营地卡后，在紧接着营地卡的后续卡槽打入打破降序规则的卡牌（例如前牌数字小于后牌数字），**验证系统判定合法，成功落位**；
- [ ] **AC-06 (末格连锁清行验证)**：在目标行已有 3 张牌（差 1 张满行）时打入营地卡，**验证营地卡落位后同一时序立即触发永恒者复苏选择与清行流程**；
- [ ] **AC-07 (随行弃置与原地形复原验证)**：含有营地卡的目标行被清空后，**验证营地卡进入弃牌漩涡（`Zone.VORTEX`），`row_camp_slots[row] == -1`，且下一轮该行放置卡牌必须严格遵守原地形规则（例如洞穴若升序放置则报错 ERR_CAVE_NOT_DESC）**；
- [ ] **AC-08 (米诺陶置换免疫拦截验证)**：对场上的营地卡使用米诺陶置换技能，**验证系统返回 ERR_MINOTAUR_CANNOT_SWAP_CAMP，置换严格失败**。

---

## 八、 研发拆解与跨 Agent 协作指引 (Implementation Plan)

### 1. 核心逻辑开发 (`core_dev_agent`)
- **任务目标**：完成底层离散数据契约、状态机挂起与命令解析。
- **涉及文件**：
  - `scripts/core/models/CardDefinition.gd` & `CardInstance.gd`（`CAMP_REWARD` 类型与 `REWARD_SLOT` 区域）；
  - `scripts/core/models/FieldState.gd`（`reward_camp_card_id` 初始分配、`complete_and_seal_row` 山脉留牌）；
  - `scripts/core/models/GameState.gd`（`AWAITING_CAMP_REWARD_TARGET_ROW` 挂起状态）；
  - `scripts/core/commands/PlayCampRewardCommand.gd`；
  - `scripts/core/engine/resolvers/PlayResolver.gd` & `ActionResolver.gd`；
  - `scripts/core/rules/TerrainRule.gd` & `PlacementValidator.gd`；
- **自测套件**：`tests/core/test_camp_reward_rules_v2.gd`（自测命令：`--suite=core`）。

### 2. 界面交互开发 (`ui_dev_agent`)
- **任务目标**：完成表现层实体卡展示、高亮聚焦与沉浸式动效。
- **涉及文件**：
  - 场地右上端实体营地卡节点渲染与 Tips 展示；
  - 山脉第 4 回封门时场地卡翻转与收关卡牌保留表现；
  - 触发选行时的暗角聚焦、候选空槽绿光脉冲高亮与向导横幅；
  - 营地卡抛物线飞入、落位冲击波与行突变橙金光框；
  - 清行时营地卡随牌化作星尘入漩涡动效。
- **自测套件**：`tests/ui/test_camp_reward_interaction.gd`（自测命令：`--suite=ui`）。

### 3. 独立质量保证 (`qa_agent`)
- **任务目标**：依据 AC-01 至 AC-08 编写全量自动化测试套件并出具验收报告。
- **测试文件**：`tests/qa/test_camp_reward_lifecycle_v2.gd`。
