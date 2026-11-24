# 《永恒牌》（Eternal Decks）玩家行动状态机流转与高亮规范 PRD
### Action Workflow State Machine & Visual Highlight Redesign PRD
*(Task #80: 解决手牌冲刷防重置、对齐实体桌游向导式宝石供奉流、传牌流转顺滑化与视觉高亮重塑)*

> **文档状态**：APPROVED (Ready for Development)  
> **文档版本**：v2.0.0  
> **关联任务**：Vikunja Task #80 (P0)  
> **设计责任人**：产品与规则设计专家 (`designer_agent`)  
> **面向对象**：主控主程 (`coordinator_agent`)、界面开发 (`ui_dev_agent`)、核心逻辑开发 (`core_dev_agent`)、质量保证 (`qa_agent`)  
> **母本真理源**：`docs/official_rules/Official_Rulebook_Master_Transcription.md`（官方说明书定本第 6.2 节、6.3 节、6.4 节）  
> **前序关联**：[Jewel_Crafting_And_Curse_Purge_PRD.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/Jewel_Crafting_And_Curse_Purge_PRD.md)、[RCA_Task67_MultiEternalJewelCraftLock.md](file:///e:/GameStudyProject/EternalDecks/docs/reports/RCA_Task67_MultiEternalJewelCraftLock.md)

---

## 一、 现状痛点诊断与重塑目标

在多轮实机试玩与 Admin 体验实测中，当前的玩家行动交互与视觉反馈暴露了四大严重破坏心流的体验缺陷（详见 Task #80 原卡描述）：

| 缺陷编号 | 核心现象 | 根因机制分析 | 严重等级 |
| :--- | :--- | :--- | :---: |
| **DEF-01** | **手牌防冲刷缺失（先选牌后点操作被暴力清空）** | 当前 UI 控制器在玩家切换行动（如点击“制作宝石”或“传递卡牌”）时，机械式地调用了 `_clear_selected_cards()`，将已选中的手牌粗暴归位，导致玩家必须痛苦地重新找牌点击。 | **P0 (阻断感极强)** |
| **DEF-02** | **合成宝石流程扭曲（选配方/选牌/选神明混杂一团）** | 当前实现把“选配方”、“选手牌”、“选永恒者”强行绑定在同一个生硬的面板中。这严重违背实体桌游体验：实体桌游是**先消耗手牌合成宝石代币 ➔ 宝石诞生后，强制要求玩家选择一位未净化的永恒者进行供奉**。当前做法既无向导感，又易产生多神明卡死。 | **P0 (规则与体验割裂)** |
| **DEF-03** | **传牌交互阻滞** | 同样受手牌清空影响，“先选手牌再点传牌”流程割裂；且选牌后缺乏直观的目标指向反馈，玩家无法快速锁定送牌给谁。 | **P1 (操作繁琐)** |
| **DEF-04** | **视觉焦点与高亮层级严重混乱** | “当前行动玩家”与“被选中的传递目标玩家”均使用相近的边框线框（仅微弱色相差异），极易误判；手牌、配方、永恒者缺乏强烈的层级光效与空间脱离感。 | **P0 (视觉误导)** |

### 🎯 重塑终极目标
1. **输入自由度与手牌驻留 (State-Aware Hand Retention)**：完美支持“先选手牌 ➔ 后选行动”与“先选行动 ➔ 后选手牌”双向心流，已选手牌在模式切换时**绝对不冲刷**；
2. **两阶段宝石供奉仪式 (Two-Phase Consecration Flow)**：严谨对齐实体桌游，**Stage 1 炼金装配 ➔ Stage 2 强制神殿供奉锁定**；
3. **极高辨识度的全场景视觉语言 (Distinct Visual Hierarchy)**：彻底重塑“尊贵金光行动席位”与“定向翡翠脉冲目标席位”，彻底根除同质化线框。

---

## 二、 玩家行动状态机重塑架构 (Action State Machine)

为彻底消灭时序耦合，UI 控制层引入 **分层输入状态机 (Hierarchical Input State Machine)**，将手牌选择态作为全局基础层，行动上下文作为上层修饰态。

### 1. 状态拓扑结构图 (State Transition Topology)

```mermaid
stateDiagram-v2
    [*] --> Idle_TurnStart: 轮到该玩家行动

    state "基础闲置态 (Idle)" as Idle_TurnStart {
        [*] --> HandNeutral
        HandNeutral: 手牌未选中 (可单选/多选手牌)
        HandSelected: 手牌已选中 1~3 张 (向上浮动高亮)
        HandNeutral --> HandSelected: 点击手牌
        HandSelected --> HandNeutral: 再次点击或点击空白
    }

    state "行动1: 打出卡牌 (Play Card Flow)" as PlayFlow {
        ValidFieldSlot: 场域合法空槽呼吸高亮
        PlaceConfirm: 放置并触发山脉/洞穴/营地结算
    }

    state "行动2: 合成宝石 (Craft Jewel Flow)" as CraftFlow {
        state "阶段一: 炼金装配" as Craft_Phase1 {
            SelectRecipe: 选择配方槽位 (1~8)
            MountMaterials: 装配手牌素材 (自动捕获已选手牌)
            CheckCraftable: 配方素材合法性校验
        }
        state "阶段二: 强制神殿供奉锁定" as Craft_Phase2 {
            JewelBornAnim: 宝石诞生与素材入河
            TempleTargetLock: 神殿强制选人锁定 (呼吸绿光)
            ConsecrateDone: 覆盖诅咒印记并解除限制
        }
    }

    state "行动3: 传递手牌 (Give Card Flow)" as GiveFlow {
        AutoMountHand: 捕获选中的 1 张手牌
        SelectTargetSeat: 其他魔像席位激活定向光标与绿光
        GiveConfirm: 卡牌划入目标手牌
    }

    %% 状态切换流转弧线 (手牌防冲刷)
    Idle_TurnStart --> PlayFlow: 拖拽/点击场域
    Idle_TurnStart --> CraftFlow: 点击“制作宝石”或直接点击右侧配方槽
    Idle_TurnStart --> GiveFlow: 点击“传递手牌”或先选牌直接点击队友席位

    %% 自由无损撤销与切回
    Craft_Phase1 --> Idle_TurnStart: 点击取消 / 右键 / ESC (手牌保留选中)
    GiveFlow --> Idle_TurnStart: 点击取消 / 右键 / ESC (手牌保留选中)
    PlayFlow --> Idle_TurnStart: 取消拖拽 (手牌保留原位)

    %% 阶段推进
    Craft_Phase1 --> Craft_Phase2: 点击“合成宝石” (校验通过，进入不可逆供奉)
    Craft_Phase2 --> [*]: 供奉完成，补牌交接回合
    GiveFlow --> [*]: 传牌完成，补牌交接回合
    PlayFlow --> [*]: 出牌完成，补牌交接回合
```

---

## 三、 手牌防冲刷与双向选择协议 (Hand Retention Protocol)

### 1. 核心运行原则 (Core Rules)
1. **手牌选中状态独立于行动模式**：手牌的选中集 `selected_card_ids: Array[StringName]` 归属于底层输入控制器。切换行动模式时，**严禁重置清空该数组**；
2. **智能上下文吸附 (Smart Context Snapping)**：
   - 当玩家在手牌中选中了卡牌，然后进入某行动时，该行动自动吸纳这些卡牌作为候选素材；
   - **进入传牌模式时**：若已选 1 张，直接吸附为待传卡牌；若已选多张，系统默认保留**最后点击选中的那 1 张**，其余手牌平滑落回，并弹出微型气泡提示 `已为您选定待传递手牌`；
   - **进入合成宝石模式时**：若已选手牌恰好能满足某个配方（例如选了红4和红5，刚好满足红9配方），界面**自动高亮对应配方**并自动填入装配槽；若不满足，已选手牌依然维持浮起选中状态，等待玩家点击配方槽进行匹配；
3. **逆向心流一致性 (Reverse Flow Consistency)**：
   - 玩家若先点击“传递手牌”，系统进入等待选手牌态；玩家随后点击手牌，立即高亮可传递的队友席位；
   - 两种操作顺序在终态完全等价，心流无缝对齐。

---

## 四、 合成宝石流程重塑：两阶段神殿供奉向导 (Two-Phase Crafting & Consecration)

### 1. 前置守卫条件 (Pre-condition Guard)
依据实体桌游说明书母本第 6.3 节：
- **供奉目标必须存在**：神殿中（场上）必须**存在至少 1 位尚未被供奉宝石（未被净化）的永恒者**；
- **配方合法可用**：所选配方在本局游戏中尚未被使用（每个配方限用 1 次）；
- **阻断表现**：若场上所有永恒者均已获得宝石（全部已净化），或场上无永恒者，主界面“制作宝石”主入口按钮置灰禁用，悬停 Tooltip 明确提示：`【无法合成】神殿中没有需要供奉解除诅咒的永恒者。`

### 2. 详细执行时序与交互分步

```mermaid
sequenceDiagram
    autonumber
    actor Player as 玩家 (Player)
    participant UI as 行动操作面板 (ActionPanel)
    participant Hand as 手牌区 (HandPresenter)
    participant Temple as 神殿永恒者区 (TempleView)
    participant Core as 规则引擎 (JewelResolver)

    Note over Player, Core: === 阶段一：炼金装配阶段 (随时可撤销) ===
    Player->>Hand: 点击手牌 (保留上浮高亮)
    Player->>UI: 点击“制作宝石”或点击配方槽
    UI->>Hand: 保持手牌高亮，智能装配素材槽
    alt 玩家中途改变主意
        Player->>UI: 按 ESC / 点击右键 / 点击“取消”
        UI->>Hand: 退出装配，手牌保持在手中，不消耗任何资源
    end
    Player->>UI: 点击【确认合成】

    Note over Player, Core: === 阶段二：宝石诞生与强制供奉锁定 (不可逆) ===
    UI->>Core: 提交素材校验并扣除手牌
    Core->>Hand: 素材卡牌划出，飞入生命之河 (The River)
    Core-->>UI: 派发宝石实体，进入 ConsecrationLock 状态
    UI->>Temple: 激活神殿供奉锁定，未净化永恒者进入【呼吸绿光/圣光呼唤态】
    UI->>UI: 界面全屏弹出向导提示：“【供奉宝石】请选择一位未净化的永恒者进行供奉”
    Player->>Temple: 点击选中目标永恒者 (如 A-1 凤凰)
    Temple->>Temple: 宝石飞向永恒者卡牌右下角，完全物理覆盖诅咒图标！
    Core->>Core: 解除该永恒者诅咒，解除全场限制
    Core-->>UI: 播放解咒震颤音效与星光结算
    UI->>Hand: 补满手牌至 3 张，回合平滑结束
```

### 3. 阶段二神殿选人界面的防死锁保障
- 若场上有且仅有 1 位未净化的永恒者：界面**依然高亮该神明**，并引导玩家点击确认供奉（赋予亲手解咒的仪式感，保留点击确认步骤，不搞突兀的后台静默吞并）；
- 若场上有 2~3 位未净化的永恒者：多位神明同时高亮呼吸，光标变为精致的宝石镶嵌手势，玩家自由指定目标，彻底终结 Task #67 的死锁缺陷；
- 阶段二期间，除点击合法永恒者外，其他非目标区域（手牌、场地）暂时阻断点击输入，确保供奉流程百分之百闭环。

---

## 五、 视觉语言与高亮体系彻底重塑 (Visual Highlight Spec)

为了解决 Admin 严正指出的“高亮微弱、目标玩家与行动玩家傻傻分不清楚”的严重视觉缺陷，本次制定严密且极具质感的**五维高亮层级系统**：

```
+----------------------------------------------------------------------------------------------------+
|                                    五维高亮视觉层级规范                                             |
+-------------------+-----------------------------+-------------------------------+------------------+
| 交互实体           | 专属视觉主题与主色调        | 动态表现与光效规范            | 空间与光标反馈   |
+-------------------+-----------------------------+-------------------------------+------------------+
| 1. 当前行动玩家   | 尊贵帝皇金 (Imperial Gold)   | 连续流动的双层金色呼吸辉光    | 顶部冠以金色皇冠 |
|    (Active Seat)  | `#FFD700` / `#F59E0B`       | 外发光扩散 16px，粒子向上升腾 | 光标保持标准状态 |
+-------------------+-----------------------------+-------------------------------+------------------+
| 2. 传牌目标玩家   | 定向翡翠绿 (Emerald Pulse)  | 强烈跳动的霓虹绿扫描流光      | 顶部悬浮动感     |
|    (Target Seat)  | `#00FF88` / `#10B981`       | 外发光扩散 20px，背景绿波脉冲 | “▼ 传递给TA”光标 |
+-------------------+-----------------------------+-------------------------------+------------------+
| 3. 选中手牌       | 破空亮天蓝 (Sky Cyan)       | 3px 纯白内发光 + 天蓝外轮廓   | 纵向向上浮起     |
|    (Active Card)  | `#38BDF8` / `#FFFFFF`       | 卡牌四周脱离阴影深度增强      | Y 轴位移 -20px   |
+-------------------+-----------------------------+-------------------------------+------------------+
| 4. 激活配方槽位   | 炼金熔金红 (Forge Amber)    | 槽位内部凹陷背光 + 金色铭文   | 边缘亮起齿轮咬合 |
|    (Active Recipe)| `#F97316` / `#EAB308`       | 宝石雏形悬浮自转 360°         | 提示素材吻合度   |
+-------------------+-----------------------------+-------------------------------+------------------+
| 5. 可供奉永恒者   | 神圣圣光白绿 (Holy Consec)  | 卡牌周围环绕圣光光环与光柱    | 卡牌微放大 1.05x |
|    (Sacred Target)| `#A7F3D0` / `#6EE7B7`       | 诅咒图标红叉剧烈颤抖欲碎      | 准星宝石光标     |
+-------------------+-----------------------------+-------------------------------+------------------+
```

### 1. 玩家席位 (PlayerSeatPanel) 对比设计详图

#### (1) 当前行动玩家 (Active Player Seat)
- **绝对特征**：彰显“掌权者”的高贵感与主场感。
- **边框与阴影**：
  ```gdscript
  var active_sb := StyleBoxFlat.new()
  active_sb.bg_color = Color(0.18, 0.16, 0.12, 0.98) # 金色底衬微光
  active_sb.border_color = Color(1.0, 0.84, 0.0, 1.0) # #FFD700 纯正亮金
  active_sb.set_border_width_all(3)
  active_sb.shadow_color = Color(1.0, 0.75, 0.0, 0.6) # 金色暖光外泛
  active_sb.shadow_size = 14
  ```
- **头部挂件**：席位面板正上方悬浮金色微缩皇冠徽章 `👑 【当前回合】`；
- **排他性**：全场有且仅有 1 个席位呈现该金色状态。

#### (2) 传牌目标玩家 (Target Player Seat)
- **绝对特征**：彰显“受赠者”的受击/聚焦感，与行动玩家拉开最大反差。
- **绝对禁止仅调边框颜色**！必须采用**“动态光标箭头 + 翡翠扫描波”**复合表现：
  1. **面板上方动态悬浮箭头**：
     - 在面板正上方 24px 处，渲染一个向下跳动的动态光标组件 `TargetPointerArrow`；
     - 包含发光的绿色三角形箭头与文字 `【点击传牌给TA】`，上下跳动频率 0.5s 周期；
  2. **边框与背景**：
     - 边框为翡翠绿（`#00FF88`），厚度 3px；
     - 背景启用 Alpha 脉冲（从 0.6 到 1.0 往复微颤）；
  3. **鼠标悬停态 (Hover)**：
     - 鼠标移入时，席位整体放大 1.03 倍，箭头下压，出现高亮准星环。

```
+---------------------------------------------------------------+
|                      席位面板视觉对比线框图                    |
+---------------------------------------------------------------+
|                                                               |
|        [当前行动席位 - 尊贵金光]        [传牌目标席位 - 翡翠动感指针]     |
|                                                               |
|             👑 【当前回合】                    ▼▼ 点击传牌给TA ▼▼     |
|         +-----------------------+     +-----------------------+   |
|         | ✦ Golem A (你)        |     | ❖ Golem B             |   |
|         | 手牌: 3  |  牌库: 5   |     | 手牌: 2  |  牌库: 4   |   |
|         +-----------------------+     +-----------------------+   |
|         (金光环绕 / 纯正金边 / 14px外发光)   (翡翠霓虹绿边 / 动态跳动指示箭头) |
|                                                               |
+---------------------------------------------------------------+
```

---

## 六、 接口规范与 GDScript 数据契约

为指导 UI Dev 与 Core Dev 落地，定义以下标准类与信号协议：

### 1. 玩家行动控制器交互契约 (`PlayerActionController.gd`)

```gdscript
class_name PlayerActionController
extends Node

## 手牌变动信号 (绝不因进入行动模式而清空)
signal hand_selection_updated(selected_cards: Array[CardInstance])

## 行动模式切换信号
signal action_mode_changed(previous_mode: int, new_mode: int)

## 宝石合成两阶段核心信号
signal craft_phase1_materials_ready(recipe_id: int, materials: Array[CardInstance])
signal craft_phase2_consecration_requested(recipe_id: int, available_eternals: Array[StringName])
signal jewel_consecrated(eternal_id: StringName, recipe_id: int)

## 传牌交互信号
signal give_card_target_prompted(card: CardInstance, eligible_seat_ids: Array[int])
signal give_card_completed(card: CardInstance, from_seat: int, to_seat: int)

## 行动模式枚举
enum ActionMode {
    IDLE = 0,               ## 自由选牌/看盘
    PLAY_TO_FIELD = 1,      ## 行动1：向场地打出卡牌
    CRAFT_JEWEL_STAGE1 = 2, ## 行动2：宝石配方装配阶段
    CRAFT_JEWEL_STAGE2 = 3, ## 行动2：神殿宝石供奉锁定阶段
    GIVE_CARD = 4           ## 行动3：向同伴传递卡牌
}
```

### 2. 状态机手牌防冲刷核心逻辑契约

```gdscript
## 切换行动模式 (防冲刷守卫实现范式)
func switch_action_mode(target_mode: ActionMode) -> void:
    if current_mode == target_mode:
        return
        
    var previous_mode := current_mode
    current_mode = target_mode
    
    match target_mode:
        ActionMode.CRAFT_JEWEL_STAGE1:
            # 智能捕获已选手牌，绝不调用 clear_selection()
            _snap_hand_to_craft_workshop()
        ActionMode.GIVE_CARD:
            # 若选了多张，优雅降级保留最后选中的1张
            _snap_hand_to_give_slot()
        ActionMode.IDLE:
            # 返回空闲态，手牌依然保留浮起状态，方便玩家下一步再点
            pass
            
    action_mode_changed.emit(previous_mode, target_mode)
```

---

## 七、 QA 验收标准与测试断言 (DoD Acceptance Matrix)

| 用例编号 | 测试场景 | 触发操作 | 期望断言 (Expected Assertions) | 判定结果 |
| :---: | :--- | :--- | :--- | :---: |
| **TC-80-01** | **手牌防冲刷验证 (先选后点)** | 1. 玩家点击手牌 2 张；<br>2. 点击“制作宝石”。 | • 手牌**维持选中浮起状态**，未被放回手牌槽；<br>• 宝石工坊成功装配这 2 张牌或高亮匹配配方；<br>• 控制台无 `clear_selection` 异常调用。 | PASS / FAIL |
| **TC-80-02** | **手牌防冲刷验证 (传牌模式)** | 1. 玩家点击手牌 1 张；<br>2. 点击“传递卡牌”。 | • 该手牌维持选中；<br>• 其他队友席位上方**立刻出现向下跳动的绿色指针与绿光**。 | PASS / FAIL |
| **TC-80-03** | **合成宝石前置校验阻断** | 1. 场上永恒者均已解咒；<br>2. 玩家观察“制作宝石”按钮。 | • 按钮处于 `disabled = true`；<br>• Tooltip 提示“神殿中没有需要供奉的永恒者”；<br>• 无法强行打开合成面板。 | PASS / FAIL |
| **TC-80-04** | **合成两阶段流转 (多永恒者)** | 1. 场上有 A-1 与 A-2 两位未净化神明；<br>2. 玩家完成配方点击“确认合成”。 | • 素材牌飞入河流；<br>• 界面进入 `CRAFT_JEWEL_STAGE2` 强制神殿选人态；<br>• A-1 与 A-2 卡牌产生圣光呼吸特效；<br>• 玩家点击 A-1，宝石精准镶嵌至 A-1 右下角，A-1 诅咒解除，A-2 保持未解咒；<br>• 全流程无卡死死锁。 | PASS / FAIL |
| **TC-80-05** | **两阶段撤销安全边界** | 1. 处于阶段一（装配中）；<br>2. 按 ESC 键。 | • 退出装配界面，素材牌安全归还手中，无卡牌丢失，不扣除回合行动。 | PASS / FAIL |
| **TC-80-06** | **视觉焦点绝对反差测试** | 1. 轮到 Player 1 回合；<br>2. 进入传牌选择 Player 2。 | • Player 1 席位呈现**纯正金光 (Gold #FFD700) 与皇冠标**；<br>• Player 2 席位呈现**翡翠绿光 (#00FF88) 与动态箭头光标**；<br>• 两者视觉差异极其明显，绝非仅边框颜色深浅变化。 | PASS / FAIL |
