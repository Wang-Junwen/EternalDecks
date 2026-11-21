# 《永恒牌》（Eternal Decks）系统技术架构规约 (Architecture Spec v2.1)

> **版本**：v2.1 (Phase 0 冻结)  
> **语言与引擎**：Godot 4.x / 静态强类型 GDScript  
> **核心原则**：规则引擎完全独立于表现层，数据驱动，状态机权威驱动，状态不变量自检。

---

## 一、 领域数据模型层 (Domain Models)

### 1.1 卡牌蓝图与运行时实例剥离
- **`CardDefinition.gd` (extends Resource)**：
  - 存放于 `res://data/cards/`，作为只读蓝图，禁止运行时修改。
  - 属性：`card_id: StringName`, `card_type: int`, `number_value: int`, `primary_color: int`, `secondary_color: int`, `rarity: int`, `ability_id: StringName`, `description: String`。
- **`CardInstance.gd` (extends RefCounted)**：
  - 运行时动态生成，分配全局唯一整型 `instance_id`。
  - 属性：
    - `instance_id: int`
    - `definition: CardDefinition`
    - `owner_seat_id: int`（所有权席位 0, 1, 2）
    - `current_zone: int`（当前所属区域）
    - `slot_coord: Vector2i`（若在场域中，存储 row, col）
    - `is_face_down: bool`
    - `modifiers: Array[CardModifier]`（受控修饰器对象，禁止松散 Dictionary）

### 1.2 权威全局卡牌注册表与 CardZones 不变量
`GameState` 维护全局唯一的注册表：
```gdscript
var card_instances: Dictionary[int, CardInstance] = {}
```
**核心状态不变量 (State Invariant)**：
> 在任意合法状态下，任意激活的 `instance_id` **必须且只能**存在于一个容器区域中（`PLAYER_DECK`, `PLAYER_HAND`, `FIELD`, `RIVER`, `VORTEX`, `ETERNAL_POOL`）。  
> 任何容器不保存卡牌对象本身，只保存 `Array[int]`（存储 `instance_id`），由 `CardZones.gd` 统一调度卡牌流转。

---

## 二、 规则与状态执行引擎 (Game Engine Core)

```mermaid
flowchart LR
    TurnManager["TurnLifecycleManager<br/>(回合流转控制)"] --> RuleEngine["RuleEngine<br/>(组合校验 & get_legal_actions)"]
    RuleEngine --> ActionTx["ActionTransaction<br/>(状态原子快照)"]
    ActionTx --> Resolvers["专用 Resolvers<br/>(Play / Jewel / Give)"]
    Resolvers --> GameState["权威 GameState<br/>(卡牌/区域/资源/诅咒)"]
    Resolvers --> EventQueue["EventQueue<br/>(被动连锁触发)"]
    EventQueue --> ObjectiveTracker["ObjectiveTracker<br/>(星星与胜负仲裁)"]
```

### 2.1 组合式规则校验器 (RuleEngine.gd)
- 提供基础单项校验：`validate_play_field()`, `validate_play_river()`, `validate_craft_jewel()`, `validate_give_card()`。
- 提供终极决策支持：
  ```gdscript
  func get_legal_actions(state: GameState, seat_id: int) -> Array[GameCommand]
  ```
  该方法不仅服务于 UI 的操作高亮与合法性提示，更是 `TurnLifecycleManager` 判定该席位是否“无牌可出/无法行动导致全队失败”的唯一依据。

### 2.2 严格的回合生命周期时序 (Turn Lifecycle)
每个席位的标准生命周期严格按序执行：
1. **Turn Start**：检查席位合法性，调用 `RuleEngine.get_legal_actions(state, seat_id)`。
   - 若返回为空数组：立即发布 `TeamDefeatedEvent(seat_id, "无任何合法行动")`，锁定游戏。
2. **Player Action Phase**：等待玩家输入并提交 Command。
3. **Transaction Execution**：
   - 校验通过后，由对应专用 Resolver 执行。
   - 触发连锁事件队列（行满唤醒、诅咒生效、River Bonus 触发、清空河流）。
4. **Victory Check**：`ObjectiveTracker` 检查星星数，若 $\ge 4$ 立即发布 `TeamVictoryEvent`。
5. **Replenish Hand**：操作席位从牌库补牌至 3 张（牌库不足时有多少补多少，不直接判负）。
6. **Turn Advance**：推进激活席位至 `(seat_id + 1) % 3`。

---

## 三、 随机性与可复现性 (Persistence & RNG)

- **统一伪随机管理**：
  - 核心引擎中使用独立的 `RandomNumberGenerator` 实例（`rng: RandomNumberGenerator`）。
  - 对局初始化时录入种子：`rng.seed = initial_seed`。
- **可序列化 SaveData 规约**：
  ```gdscript
  class_name SaveData extends Resource
  @export var schema_version: int = 1
  @export var stage_id: StringName
  @export var rng_seed: int
  @export var rng_state: int # 记录 RNG 内部状态计数，保证读档后洗牌序列完全一致
  @export var current_seat_id: int
  @export var turn_count: int
  @export var card_instances_data: Array[Dictionary]
  @export var zones_data: Dictionary
  @export var resources_data: Dictionary
  @export var active_curses: Array[StringName]
  @export var stars_collected: int
  ```

---

## 四、 表现层与交互状态机规范 (Presentation & UX)

### 4.1 桌面区域自适应布局 (16:9 Responsive)
- 根视口以 **1920 × 1080** 为基准，采用 `CanvasItem` 容器约束，等比自适应适配 1600×900、1366×768、1280×720。
- 界面五大核心分区：
  - **Top Bar (顶部状态栏)**：Stage 名称、Star 收集进度（4 颗星槽位）、已走回合数。
  - **Left Area (永恒者殿堂)**：3 位永恒者卡牌、专属牌库剩余数、诅咒激活警示灯、宝石供奉槽。
  - **Center Area (核心场域)**：Mountain、Cave、Camp 3 行（每行 4 插槽），带地形单调性引导图标。
  - **Center-Bottom (生命之河)**：河流槽位（容量指示器 0/6），River Bonus 稀有卡预览区。
  - **Bottom Area (玩家操作区)**：当前激活魔像席位的大尺寸手牌，两侧附带另外两个魔像的缩略席位卡与 Heart / Jewel 资源托盘。
  - **Right Panel (行动与规则解释栏)**：出牌/制宝/传牌模式切换，常驻 `RuleExplanation` 中文规则反馈条。

### 4.2 交互状态机规范 (InputStateMachine)
```
IDLE (等待选择)
├── 点击手牌 ─────────────> PLAY_MODE (高亮场域最左合法槽位与河流)
├── 点击制作宝石按钮 ───────> CRAFT_MODE (高亮配方与符合条件的手牌)
├── 点击传递卡牌按钮 ───────> GIVE_MODE (高亮目标魔像席位，显示心心消耗)
├── 任意状态点击空白/取消 ───> CANCEL ───> IDLE
└── 确认提交行动 ───────────> RESOLVING (锁定交互) ───> ANIMATING ───> IDLE
```
