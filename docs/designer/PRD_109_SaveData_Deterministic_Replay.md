# PRD #109：强类型 SaveData 存档、Schema 迁移与确定性回放技术规范

> **任务编号**：Vikunja Task `#109`（P1 核心技术基础设施）  
> **文档状态**：技术设计定稿（待 Coordinator 审核并安排 `core_dev_agent` 实施）  
> **设计负责人**：`designer_agent`（产品与规则设计专家）  
> **面向对象**：主控主程（`coordinator_agent`）、核心逻辑开发（`core_dev_agent`）、质量保证（`qa_agent`）  
> **架构依据**：
> - [Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md)（第三章 P1-3 节）  
> - [Architecture_Spec_v2.1.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Spec_v2.1.md)（第三章 随机性与可复现性）  
> - [PRD_107_Autoload_Service_Layer.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_107_Autoload_Service_Layer.md)（第 1.3 节边界切割）  
> **规则母本影响**：纯底层核心序列化与确定性重放技术基建，**零桌游规则改动、零数值调整、零 UI 表现变更**

---

## 1. 背景、源码事实核查与架构边界

### 1.1 现状痛点与源码核查结论

经只读核查 `GameState.gd`、`GameEngine.gd`、`StageRunConfig.gd`、`CampaignProgress.gd`、`CardInstance.gd`、`CardModifier.gd`、`FieldState.gd`、`ActionResolver.gd`、`ActionTransaction.gd` 及 `SceneRouter.gd`，当前状态树与持久化现状存在以下 **6 项客观技术缺口**：

1. **强类型 `SaveData` Resource 尚未落地**：
   - 仅在 `Architecture_Spec_v2.1.md` 中存在概念草案，代码库中无 `SaveData`、`MatchSnapshot` 或 `ReplayLog` 类；仅 `SceneRouter.gd` 中存在弱类型 `var save_data: Dictionary`（用于战役解锁与星数持久化）。
2. **`GameState.deserialize()` 无法从零重建对局（断点续局致命阻断）**：
   - 在 [GameState.gd](file:///e:/GameStudyProject/EternalDecks/scripts/core/models/GameState.gd#L535-L543) 中，`deserialize()` 仅通过 `if card_instances.has(inst_id):` 更新已存在实例的属性。当由空状态 `GameState.new()` 跨进程读档时，`card_instances` 为空字典，**全部卡牌实例将无法重建**。
3. **卡牌实例状态与动态定义序列化不完整**：
   - `GameState.serialize()` 未保存 `CardInstance.is_rotated`（双色卡 180° 旋转边缘对调状态）与 `CardInstance.modifiers`（`Array[CardModifier]`），也未保存动态构建卡牌的 `CardDefinition` 数据（如 `STARTER_*`、`STARTER_SEC_*`、`RARE_WILD_DEER_*`、`EXPERT_STAR_PURPLE_*`、`CARD_GAME_OVER`、`card_camp_reward`）。
4. **`StageRunConfig` 未随 `GameState` 持久化**：
   - `GameState.serialize()` 未包含 `run_config`（`StageRunConfig`）。读档后 `state.run_config` 变为 `null`，导致 `difficulty`、`player_count`、`randomize_eternals`、`has_r_cards_pool`、`seat_configs` 等参数丢失。
5. **`RandomNumberGenerator.state` 存在 64 位精度截断与同步隐患**：
   - Godot 4 中 `rng.state` 与 `rng.seed` 为无符号 64 位整数（`uint64`）。若直接作为 JSON 数字序列化，会被 JSON 解析器转为 IEEE 754 `float`（仅 53 位尾数精度），**造成低 11 位状态丢失，无法确定性复现**；
   - `GameState.deserialize()` 仅写入了 `rng.state`，未同步更新成员变量 `GameState.rng_state`；
   - `FieldState.setup_standard_mode_terrains()`（[FieldState.gd](file:///e:/GameStudyProject/EternalDecks/scripts/core/models/FieldState.gd#L256)）在 `rng == null` 时会退回全局非确定性 `standard_deck.shuffle()`。
6. **`AWAITING_PRESENTATION` 读档回退可能撕裂后置推进**：
   - 在 [GameState.gd](file:///e:/GameStudyProject/EternalDecks/scripts/core/models/GameState.gd#L463-L476) 中，若存档在 `Phase.AWAITING_PRESENTATION` 期间采集，反序列化会将其回退为 `NORMAL`，但 `TurnLifecycleManager._pending_post_action`（含手牌补足、回合轮转）未持久化，直接回退会造成漏补牌、漏换人。

### 1.2 核心架构边界（与 `#107` 严格正交）

1. **零 UI / 零 Autoload / 零 Node 依赖铁律**：
   - 本单新增的 `SaveData`、`MatchSnapshot`、`ReplayLog`、`ReplayActionRecord`、`SaveSchemaMigrator`、`ReplayRunner` 全部置于 **`scripts/core/`** 下（`extends Resource` 或 `extends RefCounted`）。
   - **严禁**引用 `Node`、`SceneTree`、`/root/SaveService`、`/root/GameSession` 或 `scenes/` 下的任何表现层脚本；必须可在 `godot --headless` 脱离场景树环境下独立实例化运行全部单元测试。
2. **与 `#107 SaveService` 的职责切割**：
   - **本单（`#109`）负责**：强类型存档/快照/回放数据契约、Schema 版本迁移器、`GameState.to_save()/from_save()`、确定性 RNG 编解码、命令录制与零 UI 确定性回放引擎，以及纯核心文件读写能力（供 `SaveService` 与自动化测试直接调用）。
   - **`#107 SaveService` 负责（不在本单修改范围内）**：运行时决定何时触发自动存档（如每次回合结束后写入 `user://mid_match_save.tres`）、与 `GameSession` 衔接 UI 读档流程。
   - **Out of Scope（明确不纳入本单）**：不新增任何玩家可见 UI（如主界面“继续游戏”按钮、存档槽位管理弹窗、回放播放器 UI 面板），不改动桌游规则与数值。

---

## 2. 强类型数据结构契约

本单在 `scripts/core/models/`（及核心回放控制 `scripts/core/engine/`）新增以下强类型类，所有类均声明全局 `class_name`。

### 2.1 目录规划

```text
scripts/core/models/
├── MatchSnapshot.gd        # 强类型单局中盘状态快照 (Resource)
├── ReplayActionRecord.gd   # 强类型单步动作回放记录 (Resource)
├── ReplayLog.gd            # 强类型整局动作流与终局校验日志 (Resource)
├── SaveData.gd             # 顶层统一存档容器 (Resource)
└── SaveSchemaMigrator.gd   # 版本校验与 v0/v1 -> v2 平滑迁移器 (RefCounted)

scripts/core/engine/
└── ReplayRunner.gd         # 零 UI 依赖确定性回放器（全量/逐动作/逐回合）(RefCounted)
```

---

### 2.2 `MatchSnapshot`（`res://scripts/core/models/MatchSnapshot.gd`）

- **继承**：`class_name MatchSnapshot extends Resource`
- **定位**：自包含（Self-Contained）的单局对局状态全量快照，支持从零重建完整 `GameState`（无需依赖预热内存对象）。

#### 字段契约（`@export`）

| 字段名 | 类型 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- |
| `schema_version` | `int` | `2` | 快照结构版本号 |
| `stage_id` | `StringName` | `&"STAGE_A_NATURE_STAR"` | 关卡标识 |
| `game_mode` | `int` | `0` | 对应 `GameState.GameMode` |
| `phase` | `int` | `0` | 对应 `GameState.Phase`（禁止以 `AWAITING_PRESENTATION` 落盘） |
| `turn_count` | `int` | `1` | 当前回合计数 |
| `current_seat_id` | `int` | `0` | 当前行动席位 |
| `is_game_over` | `bool` | `false` | 对局是否已结束 |
| `is_victory` | `bool` | `false` | 是否胜利 |
| `game_over_reason` | `String` | `""` | 胜负原因描述 |
| `rng_seed` | `int` | `0` | 开局初始种子（64 位整数） |
| `rng_seed_hex` | `String` | `"0000000000000000"` | `rng_seed` 的 8 字节小端/大端固定 16 进制编码（防 JSON 53-bit 截断） |
| `rng_state` | `int` | `0` | 当前 `rng.state`（方便原生 `.tres`/`.res` 检查） |
| `rng_state_hex` | `String` | `"0000000000000000"` | `rng.state` 的全 64 位无损 16 进制字符串（恢复主真值） |
| `run_config_data` | `Dictionary` | `{}` | 由 `StageRunConfig.to_dict()` 生成，完整保留难度、人数、席位配置与 `randomize_eternals` |
| `pending_revival_row` | `int` | `-1` | 复苏挂起行索引 |
| `pending_revival_candidates` | `Array[StringName]` | `[]` | 待选复苏永恒者 ID 列表 |
| `pending_revival_seat` | `int` | `-1` | 触发复苏席位 |
| `pending_camp_reward_card_id` | `int` | `-1` | 待放置营地奖励卡 `instance_id` |
| `pending_camp_reward_seat` | `int` | `-1` | 营地奖励卡归属席位 |
| `pending_mummy_seat` | `int` | `-1` | 木乃伊逐张选库抽牌触发席位 |
| `pending_mummy_draws_left` | `int` | `0` | 木乃伊剩余抽牌次数 |
| `pending_mummy_drawn_cards` | `Array[int]` | `[]` | 本次木乃伊已抽到的卡牌 ID |
| `pending_ghost_seat` | `int` | `-1` | 幽灵多人公开讨论挂起席位 |
| `next_instance_id` | `int` | `1` | 下一个待分配的卡牌实例 ID |
| `card_instances_data` | `Array[Dictionary]` | `[]` | 全部卡牌实例数据（含完整 `definition_data`、`is_rotated`、`modifiers`） |
| `players_data` | `Array[Dictionary]` | `[]` | 各席位 `PlayerState.serialize()` 列表 |
| `field_data` | `Dictionary` | `{}` | `FieldState.serialize()` |
| `resources_data` | `Dictionary` | `{}` | `GameResources.serialize()` |
| `eternals_data` | `Dictionary` | `{}` | 永恒者字典 `String(eternal_id) -> EternalState.serialize()` |
| `revival_shrine` | `Array[StringName]` | `[]` | 复苏神殿顺序入驻列表 |
| `row_eternal_stacks` | `Array` | `[[], [], []]` | 3 行待复苏永恒者队列 |
| `used_recipes` | `Array[StringName]` | `[]` | 已消耗的宝石配方 ID 列表 |
| `river_cards` | `Array[int]` | `[]` | 生命之河卡牌 ID |
| `vortex_cards` | `Array[int]` | `[]` | 弃牌旋涡卡牌 ID |
| `river_rare_deck` | `Array[int]` | `[]` | 河流稀有奖励堆卡牌 ID |
| `stage_a_abilities_played` | `Array[int]` | `[]` | 关卡板块区 A 组能力牌 ID |
| `state_checksum` | `String` | `""` | 基于规范化状态计算的 SHA-256 确定性指纹 |

#### `card_instances_data` 单元素字典契约

```gdscript
{
	"instance_id": int,          # 全局唯一实例 ID
	"card_id": String,           # 卡牌定义 ID
	"owner_seat_id": int,        # 归属席位 (-1 为公共)
	"current_zone": int,         # CardInstance.Zone 枚举值
	"slot_coord_x": int,         # 场域行索引 (-1 表示不在场域)
	"slot_coord_y": int,         # 场域槽位索引 (-1 表示不在场域)
	"is_face_down": bool,        # 是否面朝下
	"is_rotated": bool,          # 【新增】双色卡是否旋转 180°
	"modifiers": [               # 【新增】临时修饰器数组
		{
			"modifier_id": String,
			"modifier_type": int,
			"int_param": int,
			"string_param": String,
			"turns_remaining": int
		}
	],
	"definition_data": {         # 【新增】自包含 CardDefinition 重建数据
		"card_id": String,
		"card_type": int,
		"number_value": int,
		"primary_color": int,
		"secondary_color": int,
		"rarity": int,
		"ability_id": String,
		"eternal_group": String,
		"display_name": String,
		"description": String
	}
}
```

> **重建优化约定**：若 `card_id == CardDefinition.CAMP_REWARD_DEF_ID` 可复用 `CardFactory.get_camp_reward_definition()`；其余情况优先校验或依据 `definition_data` 精确还原 `CardDefinition`，确保 `number_value`、`primary_color`、`secondary_color`、`ability_id` 等字段 100% 不丢失。

---

### 2.3 `ReplayActionRecord`（`res://scripts/core/models/ReplayActionRecord.gd`）

- **继承**：`class_name ReplayActionRecord extends Resource`
- **定位**：记录一次合法提交且事务成功的 `GameCommand` 及其前后确定性校验锚点。

#### 字段契约（`@export`）

| 字段名 | 类型 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- |
| `step_index` | `int` | `0` | 动作序号（从 `0` 严格连续递增） |
| `turn_count` | `int` | `1` | 执行该动作时的 `state.turn_count` |
| `acting_seat_id` | `int` | `0` | 实际执行席位 ID（已解析挂起态默认席位后的最终值） |
| `action_type` | `int` | `0` | 对应 `GameCommand.ActionType` 枚举 |
| `command_payload` | `Dictionary` | `{}` | 命令参数负载（覆盖全部 8 类命令子类字段） |
| `rng_state_before_hex` | `String` | `""` | 执行前 `state.rng.state` 64 位无损 hex |
| `rng_state_after_hex` | `String` | `""` | 执行后 `state.rng.state` 64 位无损 hex |
| `post_state_hash` | `String` | `""` | 该步（含后置补牌与回合推进）完成后状态 SHA-256 指纹 |

#### 8 类 `GameCommand` 序列化映射表（`command_payload`）

| `GameCommand.ActionType` | 对应子类 | `command_payload` 必须包含的字段 |
| :--- | :--- | :--- |
| `PLAY_CARD (0)` | `PlayCardCommand` | `destination: int`, `card_instance_id: int`, `field_row: int`, `field_slot: int`, `chosen_eternal_id: String`, `is_rotated: bool`, `ability_recipe_id: String`, `ability_target_shrine_slot: int`, `ability_target_eternal_id: String`, `ability_target_cards: Array[int]`, `ability_target_seat_ids: Array[int]`, `ability_params: Dictionary` |
| `CRAFT_JEWEL (1)` | `CraftJewelCommand` | `recipe_id: String`, `ingredient_card_ids: Array[int]`, `target_shrine_slot: int`, `chosen_eternal_id: String` |
| `GIVE_CARD (2)` | `GiveCardCommand` | `from_seat_id: int`, `to_seat_id: int`, `card_instance_id: int`, `extra_discard_card_id: int` |
| `USE_INSIGHT (3)` | `UseInsightCommand` | `{}`（仅外层 `acting_seat_id` 即可还原） |
| `CHOOSE_REVIVAL_ETERNAL (4)` | `ChooseRevivalEternalCommand` | `row_index: int`, `chosen_et_id: String` |
| `PLAY_CAMP_REWARD (5)` | `PlayCampRewardCommand` | `target_row: int` |
| `MUMMY_DRAW_STEP (6)` | `MummyDrawStepCommand` | `target_seat_id: int` |
| `END_GHOST_DISCUSSION (7)` | `EndGhostDiscussionCommand` | `{}`（仅外层 `acting_seat_id` 即可还原） |

- **方法契约**：
  - `static func from_command(cmd: GameCommand, p_step: int, p_turn: int) -> ReplayActionRecord`
  - `func to_command() -> GameCommand`（按 `action_type` 构造对应强类型子类实例，注入 `seat_id` 与全部子类字段）
  - `func to_dict() -> Dictionary` / `static func from_dict(data: Dictionary) -> ReplayActionRecord`

---

### 2.4 `ReplayLog`（`res://scripts/core/models/ReplayLog.gd`）

- **继承**：`class_name ReplayLog extends Resource`
- **定位**：完整对局的确定性指令流日志，支持从开局 100% 复现整局，并支持校验终局一致性。

#### 字段契约（`@export`）

| 字段名 | 类型 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- |
| `schema_version` | `int` | `2` | 回放日志版本 |
| `stage_id` | `StringName` | `&"STAGE_A_NATURE_STAR"` | 开局关卡 ID |
| `initial_seed` | `int` | `0` | 开局传入 `initialize_stage_a` 的原始 `seed_val` |
| `initial_seed_hex` | `String` | `"0000000000000000"` | `initial_seed` 无损 64 位 hex |
| `run_config_data` | `Dictionary` | `{}` | 开局 `StageRunConfig.to_dict()` |
| `actions` | `Array[ReplayActionRecord]` | `[]` | 按执行顺序排列的动作记录数组 |
| `final_turn_count` | `int` | `1` | 结束/截断时的回合数 |
| `final_is_game_over` | `bool` | `false` | 结束/截断时是否已结束 |
| `final_is_victory` | `bool` | `false` | 结束/截断时是否胜利 |
| `final_stars_collected` | `int` | `0` | 结束/截断时已收集星星数 |
| `final_state_hash` | `String` | `""` | 结束/截断时最终 `GameState.compute_state_hash()` |
| `recorded_at_unix` | `int` | `0` | 录制时间戳（仅元数据，不参与哈希计算） |

---

### 2.5 `SaveData`（`res://scripts/core/models/SaveData.gd`）

- **继承**：`class_name SaveData extends Resource`
- **定位**：项目统一的顶层强类型存档 `Resource`（对齐并升级 `Architecture_Spec_v2.1.md` 规约）。

#### 枚举定义

```gdscript
enum SaveKind {
	CAMPAIGN_ONLY = 0,   # 仅包含战役进度（兼容旧版 campaign_save）
	MID_MATCH = 1,       # 中盘断点续局存档（含 MatchSnapshot 与累计 ReplayLog）
	REPLAY_ARCHIVE = 2   # 完整对局回放归档（含 ReplayLog 与终局摘要）
}
```

#### 字段契约（`@export`）

| 字段名 | 类型 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- |
| `schema_version` | `int` | `2` | 当前稳定版本 `CURRENT_SCHEMA_VERSION = 2` |
| `save_kind` | `SaveKind` | `SaveKind.MID_MATCH` | 存档类型标识 |
| `saved_at_unix` | `int` | `0` | 存档写入时间戳 |
| `stage_id` | `StringName` | `&"STAGE_A_NATURE_STAR"` | 顶层索引：当前/目标关卡 ID |
| `rng_seed` | `int` | `0` | 顶层索引：初始随机种子 |
| `rng_seed_hex` | `String` | `"0000000000000000"` | 顶层索引：无损 64 位种子 hex |
| `rng_state` | `int` | `0` | 顶层索引：当前 RNG 状态 |
| `rng_state_hex` | `String` | `"0000000000000000"` | 顶层索引：无损 64 位 RNG 状态 hex |
| `current_seat_id` | `int` | `0` | 顶层索引：当前行动席位 |
| `turn_count` | `int` | `1` | 顶层索引：当前回合数 |
| `stars_collected` | `int` | `0` | 顶层索引：已收集黄金星数 |
| `active_curses` | `Array[StringName]` | `[]` | 顶层索引：当前生效诅咒 ID 列表 |
| `match_snapshot` | `MatchSnapshot` | `null` | 强类型中盘全量状态快照 |
| `replay_log` | `ReplayLog` | `null` | 强类型动作回放日志 |
| `campaign_data` | `Dictionary` | `{}` | 可选：与 `CampaignProgress.to_dict()` 对齐的战役进度字典 |

#### 核心方法契约

```gdscript
const CURRENT_SCHEMA_VERSION: int = 2
const DEFAULT_MID_MATCH_PATH: String = "user://mid_match_save.tres"
const DEFAULT_REPLAY_DIR: String = "user://replays/"

func to_dict() -> Dictionary
static func from_dict(data: Dictionary) -> SaveData

## 持久化落盘（支持 .tres/.res 原生 Resource 格式与 .json 文本格式）
## 说明：核心层仅处理明确传入的 path（不读取任何 Autoload 或硬编码 UI 路径）
func save_to_file(path: String) -> Error
static func load_from_file(path: String) -> Dictionary
## 返回规范化加载结果字典：
## { "ok": bool, "error_code": StringName, "message": String, "save_data": SaveData, "migrated_from_version": int }
```

> **文件格式规范**：
> - 当 `path` 以 `.tres` 或 `.res` 结尾时，使用 `ResourceSaver.save(self, path)` / `ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)`（**`CACHE_MODE_IGNORE` 铁律**：防止 Godot 资源缓存返回陈旧内存实例导致覆盖修改或测试串台！）。
> - 当 `path` 以 `.json` 结尾时，使用 `FileAccess` + `JSON.stringify(to_dict(), "\t")` / `JSON.parse_string()` + `SaveSchemaMigrator`。
> - 两种格式在 `SaveData` 往返下语义 **100% 等价**。

---

## 3. 版本号与 Schema 迁移机制（`SaveSchemaMigrator`）

- **类定义**：`class_name SaveSchemaMigrator extends RefCounted`（`res://scripts/core/models/SaveSchemaMigrator.gd`）
- **版本矩阵与迁移路径**：

```mermaid
flowchart LR
    V0A["v0: 旧 SceneRouter 字典<br/>(无 schema_version, 含 unlocked_stages)"] --> M0["v0 -> v1"]
    V0B["v0: 裸 GameState.serialize() 字典<br/>(无 schema_version, 含 players/field)"] --> M0
    V1["v1: Architecture_Spec_v2.1 扁平 SaveData<br/>(schema_version=1, 扁平字段)"] --> M1["v1 -> v2"]
    M0 --> V1
    M1 --> V2["v2: 当前定本 SaveData<br/>(含 MatchSnapshot + ReplayLog + 64-bit hex)"]
    FUTURE["version > 2 (未来高版本)"] --> BLOCK["拒绝加载: ERR_FUTURE_SCHEMA_VERSION<br/>(保留磁盘文件不覆盖)"]
```

### 3.1 具体迁移规则

| 来源版本 | 特征识别 | 迁移步骤 |
| :--- | :--- | :--- |
| **`v0`（无版本号）** | `not data.has("schema_version")` | 1. 若含 `unlocked_stages` / `stage_records` 且无 `players`：置 `save_kind = CAMPAIGN_ONLY`，迁入 `campaign_data`，置 `schema_version = 1` 后继续升 v2；<br>2. 若含 `players` / `field` / `card_instances`：视作裸 `GameState` 快照，补齐 `rng_seed_hex` / `rng_state_hex`，推导 `run_config_data`（根据 `stage_id` 与 `players.size()` 构造默认 `StageRunConfig.to_dict()`），封装为 v1 格式后继续升 v2；<br>3. 若两者皆无：返回失败 `ERR_CORRUPTED_SAVE_DATA`。 |
| **`v1`（扁平格式）** | `int(data["schema_version"]) == 1` | 1. 从扁平字段（`card_instances_data`、`zones_data`、`resources_data`、`active_curses` 等）或嵌套快照结构构建 `MatchSnapshot`；<br>2. 为缺失 `is_rotated` 的卡牌补 `false`，缺失 `modifiers` 补 `[]`，缺失 `definition_data` 的卡牌按 `card_id` 模式（`STARTER_*`、`RARE_WILD_DEER_*`、`EXPERT_STAR_PURPLE_*`、`CARD_GAME_OVER`、`card_camp_reward`、或查询 `EternalDatabase`）自动补齐定义；<br>3. 若缺失 `rng_state_hex`，从 `rng_state` 转换补齐；<br>4. 升级 `schema_version = 2`。 |
| **`v2`（当前标准）** | `int(data["schema_version"]) == 2` | 执行结构完整性校验（必填子字段类型校验），无需降级或变换。 |
| **`> 2`（未来版本）** | `int(data["schema_version"]) > 2` | **硬拦截**：返回 `{ "ok": false, "error_code": &"ERR_FUTURE_SCHEMA_VERSION", ... }`，严禁静默覆盖或强行裁剪字段。 |

### 3.2 迁移与加载方法契约

```gdscript
static func migrate_dict_to_latest(raw_dict: Dictionary) -> Dictionary
## 返回: { "ok": bool, "error_code": StringName, "message": String, "data": Dictionary, "migrated_from_version": int }

static func migrate_resource_to_latest(res: Resource) -> Dictionary
## 校验 SaveData Resource 的 schema_version：
## - 若为 v1 格式补齐 MatchSnapshot 与 64-bit hex 字段；
## - 若 > CURRENT_SCHEMA_VERSION 阻断返回 ERR_FUTURE_SCHEMA_VERSION；
## - 返回标准化 { "ok": bool, "error_code": StringName, "save_data": SaveData, "migrated_from_version": int }
```

---

## 4. 确定性随机数（RNG）与零 UI 依赖重放设计

### 4.1 全局 RNG 确定性铁律与 64 位无损编解码

1. **熵源单一化约束**：
   - `scripts/core/` 中一切随机判定（包括开局洗牌、2 人局副色随机抽 2 张、4 选 3 永恒者剔除、标准/资深地形牌堆洗牌等）**必须且只能**通过 `state.rng`（`RandomNumberGenerator` 实例）执行。
   - **整改要求**：核查并修复 [FieldState.gd](file:///e:/GameStudyProject/EternalDecks/scripts/core/models/FieldState.gd#L256) 中的 `standard_deck.shuffle()` fallback；若 `rng == null`，禁止静默调用全局随机 `shuffle()`，在引擎正常路径下必须显式传入 `state.rng`（仅无 RNG 的极简离线构造可按固定序或显式日志告警）。
2. **64 位 `uint64` 比特级无损编解码规范**：
   - 由于 GDScript `int` 为有符号 64 位整数而 `RandomNumberGenerator.state` 为无符号 64 位整数，且 JSON 会丢失 53 位以上精度，**所有持久化层必须采用 `PackedByteArray` 8 字节编码转 hex 字符串**：
     ```gdscript
     static func uint64_to_hex(val: int) -> String:
         var buf := PackedByteArray()
         buf.resize(8)
         buf.encode_u64(0, val)
         return buf.hex_encode() # 固定 16 字符小写 hex

     static func hex_to_uint64(hex_str: String) -> int:
         var clean := hex_str.strip_edges().trim_prefix("0x").trim_prefix("0X")
         if clean.length() != 16 or not clean.is_valid_hex_number(false):
             return 0
         var buf := clean.hex_decode()
         if buf.size() != 8:
             return 0
         return buf.decode_u64(0)
     ```
3. **RNG 状态恢复顺序铁律**：
   - Godot 4 对 `rng.seed` 赋值会自动重置 `rng.state`。因此反序列化恢复时**必须严格按以下两步顺序执行**：
     ```gdscript
     rng.seed = restored_seed
     rng.state = restored_state
     rng_seed = restored_seed
     rng_state = rng.state
     ```

### 4.2 `GameState` 契约扩展（`scripts/core/models/GameState.gd`）

在保留现有 `serialize()` / `deserialize()` 供 `ActionTransaction` 内存事务回滚的同时，顺带补全其漏失字段并新增正式存档接口：

1. **修复现有 `serialize()` / `deserialize()` 与 `ActionTransaction` 一致性**：
   - 在 `card_instances` 序列化条目中补齐 `is_rotated`、`modifiers`、`definition_data`；
   - 在 `GameState.serialize()` 中补齐 `run_config`；
   - 在 `GameState.deserialize()` 中：
     - 支持当 `card_instances` 缺失对应 `inst_id` 时**自动根据 `definition_data` 重建 `CardInstance` 并写入 `card_instances[inst_id]`**（兼顾空状态恢复与事务回滚时动态创建的卡牌如营地奖励卡）；
     - 同步恢复 `run_config = StageRunConfig.from_dict(...)`、`is_rotated`、`modifiers` 与 `rng_state = rng.state`。
2. **新增正式强类型接口**：
   ```gdscript
   ## 导出强类型中盘状态快照（禁止在未结算 AWAITING_PRESENTATION 时导出半成品）
   func to_save() -> MatchSnapshot

   ## 从强类型 MatchSnapshot 从零完整还原 GameState，并校验状态不变量
   ## 若状态不变量校验失败，返回 false 并将错误信息写入 out_error（或返回 ValidationResult）
   func from_save(snapshot: MatchSnapshot) -> ValidationResult

   ## 计算当前全量状态的确定性 SHA-256 指纹（键序严格确定，排除时间戳等非状态字段）
   func compute_state_hash() -> String
   ```
   - **`compute_state_hash()` 规范**：使用 Godot 原生 `HashingContext`（`HashingContext.HASH_SHA256`），对规范化字典（所有 Dictionary 按键名排序、`card_instances_data` 按 `instance_id` 升序、`eternals_data` 按 `eternal_id` 字典序、`players_data` 按 `seat_id` 升序）序列化后计算 SHA-256 hex。

### 4.3 `StageRunConfig` 契约补全（`scripts/core/models/StageRunConfig.gd`）

经源码核查，[StageRunConfig.gd](file:///e:/GameStudyProject/EternalDecks/scripts/core/models/StageRunConfig.gd#L244-L286) 的 `to_dict()` / `from_dict()` 遗漏了 `randomize_eternals: bool` 字段！
- **本单必须补齐**：`to_dict()` 增加 `"randomize_eternals": randomize_eternals`，`from_dict()` 增加 `cfg.randomize_eternals = bool(data.get("randomize_eternals", false))`（在调用 `recalculate_parameters()` 之后保留布尔值不被覆盖），同时同步保留 `has_r_cards_pool`、`dynamic_terrain_middle`、`dynamic_terrain_bottom` 等已算参数。

### 4.4 `GameEngine` 扩展与命令录制机制（`scripts/core/engine/GameEngine.gd`）

为保证核心引擎零 UI 依赖且天然记录确定性日志，`GameEngine` 新增以下契约：

#### 新增成员变量与开关
```gdscript
var replay_recording_enabled: bool = true
var _replay_log: ReplayLog = null
var _pending_replay_record: ReplayActionRecord = null # 仅在 require_presentation_sync == true 时暂存待后置提交记录
```

#### 录制时序（兼容同步快路径与异步表现同步路径）

```mermaid
sequenceDiagram
    participant Caller as 调用方 (测试 / UI / AI)
    participant GE as GameEngine
    participant TLM as TurnLifecycleManager
    participant AR as ActionResolver

    Caller->>GE: initialize_stage_a(config, seed)
    GE->>GE: 初始化 _replay_log (记录 initial_seed & run_config)
    Caller->>GE: execute_command(cmd)
    GE->>GE: 记录 rng_before_hex & acting_seat & turn_count
    GE->>TLM: execute_action(cmd)
    TLM->>AR: execute_command_transactional(...)
    alt 校验失败或事务回滚
        TLM-->>GE: ValidationResult.failure
        GE-->>Caller: 返回失败 (绝不写入 _replay_log!)
    else 事务提交成功
        alt require_presentation_sync == false (纯逻辑/回放模式)
            TLM->>TLM: _commit_post_action (补牌+回合轮转)
            GE->>GE: 填入 rng_after_hex & post_state_hash，追加至 _replay_log
        else require_presentation_sync == true (实机UI模式)
            TLM-->>GE: 进入 AWAITING_PRESENTATION
            GE->>GE: 暂存 _pending_replay_record
            Caller->>GE: complete_presentation_sync(sync_id)
            GE->>TLM: _commit_post_action (补牌+回合轮转)
            GE->>GE: 补全 post_state_hash 并正式追加至 _replay_log
        end
    end
```

#### `GameEngine` 存档与回放门面 API

```gdscript
## 获取当前对局累计的 ReplayLog 副本（含实时更新的 final_state_hash 与终局标志）
func get_replay_log() -> ReplayLog

## 导出完整 SaveData（含 MatchSnapshot + ReplayLog + 顶层摘要字段）
## 铁律防呆：若当前处于 AWAITING_PRESENTATION（存在未提交的 _pending_post_action）：
##   - auto_flush_presentation == false 时返回 null（严禁导出半成品快照）；
##   - auto_flush_presentation == true 时安全强制完成当前待决同步或拒绝，推荐显式等待同步完成后存盘。
func export_save_data(campaign_data: Dictionary = {}) -> SaveData

## 从 SaveData 恢复完整对局（内部自动调用 SaveSchemaMigrator 迁移与校验）
## 恢复后可直接调用 execute_command() 继续实玩，并无缝接续写入 _replay_log
func restore_from_save_data(save_data: SaveData) -> ValidationResult
```

> **重要防呆约束**：在 `AWAITING_PRESENTATION` 状态下调用 `export_save_data()` 时，严禁把 `AWAITING_PRESENTATION` 当作有效游戏阶段写入快照。若存在活跃同步批次，测试与服务层应在 `complete_presentation_sync()` 完成后（处于 `NORMAL` 或四大逻辑挂起态 `AWAITING_REVIVAL_CHOICE` / `AWAITING_CAMP_REWARD_TARGET` / `AWAITING_MUMMY_DRAW` / `AWAITING_GHOST_DISCUSSION`）再触发存档；若意外在 `AWAITING_PRESENTATION` 调用 `export_save_data()`，应记录告警并直接返回 `null`（或在 `SaveDataResult` 中返回 `ERR_AWAITING_PRESENTATION`），绝不写入会丢失补牌/换人的损坏存档。

### 4.5 确定性回放引擎（`ReplayRunner`，`res://scripts/core/engine/ReplayRunner.gd`）

- **继承**：`class_name ReplayRunner extends RefCounted`
- **定位**：纯逻辑确定性重放控制器，强制以 `set_presentation_sync_enabled(false)` 驱动独立 `GameEngine` 实例，实现**零 UI 依赖、零 SceneTree 依赖**的全量、逐动作与逐回合重放。

#### 核心状态与方法签名

```gdscript
var engine: GameEngine = null
var replay_log: ReplayLog = null
var current_step_index: int = 0

## 加载 ReplayLog 并初始化到开局第 0 步之前（已完成 initialize_stage_a）
func load_replay(log: ReplayLog) -> ValidationResult

## 单步重放下一条动作（逐动作恢复）
## 返回字典: {
##   "ok": bool, "finished": bool, "step_index": int, "error_code": StringName,
##   "message": String, "record": ReplayActionRecord, "state_hash": String
## }
func step_next() -> Dictionary

## 逐回合重放：连续执行动作直到 state.turn_count 离开起始回合或触发终局/动作耗尽
func step_turn() -> Dictionary

## 跳转到指定回合（从头重放到 target_turn 开始前；支持 seek_to_step）
func seek_to_turn(target_turn: int) -> Dictionary
func seek_to_step(target_step: int) -> Dictionary

## 一键全量重放并校验终局及每步 RNG 一致性（Golden Replay Test 核心入口）
## 返回: {
##   "ok": bool, "steps_executed": int, "diverged_step_index": int,
##   "error_code": StringName, "message": String,
##   "final_state_hash": String, "expected_final_hash": String,
##   "is_victory": bool, "turn_count": int, "stars_collected": int
## }
static func replay_all(log: ReplayLog, verify_step_hashes: bool = true) -> Dictionary

## 在任意回放节点接管当前 GameEngine 实例继续实玩（断点切入）
func take_over_engine() -> GameEngine
```

#### 分歧检测铁律
在 `step_next()` 执行每一条 `ReplayActionRecord` 时：
1. 若 `record.rng_state_before_hex != ""`，校验重放引擎当前 `rng.state` 是否严格等于 `record.rng_state_before_hex`；不等即刻终止并报 `ERR_RNG_DIVERGENCE`；
2. 通过 `record.to_command()` 重建命令并执行 `engine.execute_command(cmd)`；若 `not res.is_valid`，终止并报 `ERR_REPLAY_COMMAND_REJECTED`；
3. 若 `record.rng_state_after_hex != ""`，校验执行后 `rng.state` 是否严格等于 `record.rng_state_after_hex`；
4. 若 `verify_step_hashes` 为 `true` 且 `record.post_state_hash != ""`，校验 `engine.state.compute_state_hash() == record.post_state_hash`；不等即刻报 `ERR_STATE_HASH_DIVERGENCE`。

---

## 5. 与 `#107 SaveService` 的未来集成约定（供后续衔接，非本单范围）

待 `#107`（Autoload 服务层）与 `#109` 均合入 `master` 后，`SaveService` 可直接按以下极简边界调用本单能力：
- `SaveService.save_mid_match(engine: GameEngine) -> bool`：调用 `engine.export_save_data(get_campaign_progress().to_dict())` 并落盘至 `user://mid_match_save.tres`；
- `SaveService.load_mid_match() -> SaveData`：调用 `SaveData.load_from_file("user://mid_match_save.tres")` 并交由 `GameSession` 创建新 `GameEngine` 调用 `restore_from_save_data(save_data)` 恢复对局；
- 核心层（`#109`）与服务层（`#107`）各自独立编译、独立运行，互不引入反向依赖。

---

## 6. 实施步骤建议（供 Coordinator 分派 `core_dev_agent`）

1. **Step 1（核心模型与迁移器）**：新增 `MatchSnapshot.gd`、`ReplayActionRecord.gd`、`ReplayLog.gd`、`SaveData.gd`、`SaveSchemaMigrator.gd`；补全 `StageRunConfig.gd` 的 `randomize_eternals` 序列化与 `FieldState.gd` RNG 确定性防呆。
2. **Step 2（状态树与引擎扩展）**：升级 `GameState.gd`（修复 `serialize`/`deserialize` 卡牌重建与 `is_rotated`/`modifiers`/`run_config` 遗漏，新增 `to_save()`/`from_save()`/`compute_state_hash()`）；升级 `GameEngine.gd`（命令录制、`export_save_data()`、`restore_from_save_data()`）；新增 `ReplayRunner.gd`。
3. **Step 3（核心自动化测试套件）**：新增 `tests/core/test_savedata_and_replay.gd`，100% 覆盖下方全部 AC；运行 `run_all_tests.gd --suite=core` 及全量回归确认零破坏。

---

## 7. 可测验收标准（Acceptance Criteria）与 Admin 验收评估

### AC-1：核心层零 UI / 零 Autoload 依赖门禁
- **判定条件**：
  1. `SaveData.gd`、`MatchSnapshot.gd`、`ReplayLog.gd`、`ReplayActionRecord.gd`、`SaveSchemaMigrator.gd`、`ReplayRunner.gd` 全部位于 `scripts/core/`，均继承 `Resource` 或 `RefCounted`；
  2. 对 `scripts/core/**` 全量检索，不存在对 `Node`、`SceneTree`、`/root/`、`SaveService`、`GameSession` 或 `scenes/` 的引用；
  3. 全部存档与回放单元测试在 `godot --headless` 下脱离场景树与 Autoload 100% PASS。

### AC-2：中盘断点存档往返一致性（Round-Trip Fidelity）
- **判定条件**（需在自动化测试中逐项断言）：
  1. 覆盖至少 3 类典型场景：
     - 单人魔像模式中盘（含双色卡 `is_rotated = true`、已复苏/已净化永恒者、已消耗宝石配方）；
     - 2 人多人合作模式中盘（验证 7 张混抽牌库与 `StageRunConfig.randomize_eternals`、`Difficulty.VETERAN` 还原一致）；
     - 逻辑挂起态中盘（`Phase.AWAITING_REVIVAL_CHOICE` 与 `Phase.AWAITING_CAMP_REWARD_TARGET` / `Phase.AWAITING_MUMMY_DRAW`）；
  2. 分别以 `.tres`（`ResourceSaver`/`ResourceLoader`）与 `.json`（`to_dict`/`from_dict`）写入 `user://test_109_*` 隔离路径再读回；
  3. 断言：`restored_state.verify_state_invariants()["is_valid"] == true`、`restored_state.compute_state_hash() == original_state.compute_state_hash()`、`restored_state.rng.state == original_state.rng.state`（即使连续 10 次生成随机数结果亦比特级完全一致），且 `run_config` 全部参数无丢失。

### AC-3：`AWAITING_PRESENTATION` 存盘保护防呆
- **判定条件**：
  1. 在 `engine.set_presentation_sync_enabled(true)` 且执行命令进入 `Phase.AWAITING_PRESENTATION` 时调用 `engine.export_save_data()`，断言引擎安全拦截并返回 `null`（不生成损坏快照）；
  2. 调用 `engine.complete_presentation_sync(sync_id)` 结算后再次 `export_save_data()` 并读档，断言手牌补足、回合轮转与状态哈希 100% 一致。

### AC-4：同种子 + 同命令序列 ➔ 同终局确定性回放（Golden Replay Test）
- **判定条件**：
  1. 使用固定种子运行完整对局（含洗牌、出牌、清行复苏、宝石合成、能力卡触发直至胜利或失败），记录 `ReplayLog` 与原始终局 `final_hash`；
  2. 调用 `ReplayRunner.replay_all(replay_log, true)` 从零重放，断言：执行步数等于日志总步数、无任何命令失败、无任何 RNG 或状态哈希分歧、`final_state_hash == final_hash`、`is_victory` / `turn_count` / `star_count` 100% 一致；
  3. 验证 `ReplayRunner.step_next()` 逐动作步进与 `ReplayRunner.step_turn()` / `seek_to_turn()` 逐回合跳转后状态哈希与原局对应节点完全相等。

### AC-5：断点续局无缝接续等价性（Mid-Match Resume Equivalence）
- **判定条件**：
  1. 对局 A 运行前 N 步后 `export_save_data()` 并恢复为独立引擎实例 B；
  2. 对 A 与 B 施加完全相同的后续 K 步合法命令直至终局；
  3. 断言：`A.state.compute_state_hash() == B.state.compute_state_hash()`，且从 B 导出的合并后完整 `ReplayLog` 可通过 `ReplayRunner.replay_all()` 从开局第 0 步无分歧重放至同一终局。

### AC-6：Schema 版本迁移与异常损坏容错
- **判定条件**：
  1. 构造 `v0`（无 `schema_version` 的旧 `SceneRouter` 字典与裸 `GameState.serialize()` 字典）及 `v1`（`Architecture_Spec_v2.1` 扁平字段格式）测试数据，经 `SaveSchemaMigrator` 迁移至 `v2` 后成功校验并恢复状态；
  2. 构造 `schema_version = 999` 未来版本存档，断言返回 `ERR_FUTURE_SCHEMA_VERSION` 且不崩溃、不覆盖原文件；
  3. 构造截断 JSON 与违反容器唯一不变量的损坏存档，断言安全拦截并返回明确失败信息。

---

### 是否建议 `ADMIN-无需验收` 评估

- **评估结论**：**建议申请挂载 `ADMIN-无需验收`**（同时请 Coordinator 与 Admin 确认玩家可见 UI 范围）。
- **评估依据**：
  1. 本单（`#109`）属于核心逻辑层基础设施建设（强类型 `SaveData` / `MatchSnapshot` / `ReplayLog` 资源模型、版本迁移与零 UI 确定性回放内核），**无任何玩法规则变更、无数值平衡改动、无 UI 画面与交互手感变化**；
  2. 对照 [Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md) 第四章规范：“上述任务均属无玩家感知的技术重构，可由 Coordinator 申请 `ADMIN-无需验收`”；
  3. **放行前提**：须由 `qa_agent` 在 `tests/qa/` 下独立编写异源对抗与回放验收套件（`tests/qa/test_qa_task_109_*.gd`）并全量自动化回归 100% PASS；
  4. **产品范围备注**：如任务描述第 5 条所述“需 Admin 确认是否纳入产品范围”——本单已先将底层能力完备落地，若 Admin 后续决定向玩家开放“断点续局界面按钮”或“回放播放器 UI”，应另建独立前端/产品需求单并走 `05 产品验收` 实机体验，与本技术底座单解耦。
