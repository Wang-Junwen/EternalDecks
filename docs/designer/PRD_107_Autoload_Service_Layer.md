# PRD #107：引入 Autoload 服务层（GameSession / SaveService / SettingsService）技术设计规范

> **任务编号**：Vikunja Task `#107`（P1 架构重构）  
> **文档状态**：技术设计定稿（待 Coordinator 审核并安排开发分派）  
> **设计负责人**：`designer_agent`（产品与规则设计专家）  
> **面向对象**：主控主程（`coordinator_agent`）、核心逻辑开发（`core_dev_agent`）、界面交互开发（`ui_dev_agent`）、质量保证（`qa_agent`）  
> **架构依据**：[Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md)（第三章 P1-1 节）  
> **规则母本影响**：纯工程全局服务层与依赖治理重构，**零玩法规则改动、零数值调整、零 UI 表现与交互手感变化**

---

## 1. 背景、源码事实核查与核心架构铁律

### 1.1 现状痛点与源码事实核查

经只读核查 `project.godot`、`Main.gd`、`TitleScreen.gd`、`StageSelectScreen.gd`、`SceneRouter.gd`、`CampaignProgress.gd` 与 `EternalDatabase.gd`，当前全局状态与服务层现状如下：

1. **`project.godot` 无 `[autoload]` 段**：全项目尚无任何全局 Autoload 单例，跨屏幕的运行配置、游戏模式与战役进度依赖 `Main.gd` 在 `_ready()` 时 `SceneRouter.new()`，再通过 `title_screen.router = router`、`stage_select_screen.router = router` 手工属性注入。
2. **`SceneRouter.gd`（`scripts/core/SceneRouter.gd`, 167 行）职责高度混杂**：同时承担了：
   - 模式枚举（`GameMode.SOLO_GOLEM` / `PASS_AND_PLAY`）与控制器映射；
   - 当前会话上下文（`current_mode`、`current_stage_id`）；
   - 战役进度领域逻辑代理（`campaign_progress: CampaignProgress`、`is_stage_unlocked`、`record_stage_victory`、`select_stage`、`stage_unlocked` 信号）；
   - 磁盘持久化 I/O（`user://campaign_save.json` 读写/重置）与音频设置字段（`save_data["audio_volume"] = 0.8`）。
3. **双份状态维护导致潜在同步脱节（事实发现）**：
   - 在 `Main.gd` 中，`current_run_config` 由 `Main` 自身持有，而 `current_stage_id` 与 `current_mode` 却由 `router` 持有；
   - 在 `Main.gd:179-183`（`game_over_dialog.next_stage_requested`）切到下一关时，仅修改了 `current_run_config.stage_id`，并未同步更新 `router.current_stage_id`，会导致后续 `_on_game_victory` 调用 `router.record_stage_victory(router.current_stage_id, ...)` 时把战绩记回前一关。引入 `GameSession` 单一事实源可根除此隐患。
4. **`EternalDatabase.gd` 事实纠偏**：
   - 架构审视报告 P1-1 中曾提及“`EternalDatabase` 是带 `campaign_progress`/`save_data` 实例变量的 RefCounted”。经对 [EternalDatabase.gd](file:///e:/GameStudyProject/EternalDecks/scripts/core/models/EternalDatabase.gd)（全 681 行）全量核查，**该文件实际不包含任何 `campaign_progress` 或 `save_data` 状态**，其目前已是纯静态只读元数据字典提供层。
   - 因此，本单无需改动 `EternalDatabase.gd`，只需继续保持其只读定位；会话与持久化状态统一由 `SceneRouter.gd` 抽离至 `GameSession` 与 `SaveService`。

### 1.2 核心架构铁律（不可逾越的红线）

1. **铁律一（服务纯洁性）**：Autoload 层**仅放置会话管理（`GameSession`）、存档读写（`SaveService`）、用户设置（`SettingsService`）等全局基础设施服务**，**严禁塞入任何卡牌规则判定、出牌解算、诅咒检查或回合状态机逻辑**。
2. **铁律二（核心层零反向依赖）**：`scripts/core/` 下的纯逻辑层（`GameEngine`、`ActionResolver`、`TurnLifecycleManager`、`GameState`、`CampaignProgress`、`StageRunConfig`、`EternalDatabase` 等）**必须继续保持 `extends RefCounted`，严禁引用任何 Autoload 单例、`Node`、`SceneTree` 或 `/root/*` 路径**。所有核心单测必须能够在脱离场景树或无 Autoload 的 headless 环境中独立实例化运行。
3. **铁律三（物理目录隔离）**：三个 Autoload 脚本均继承 `Node`（以支持信号树生命周期与 `/root/` 常驻），因此**严禁放入 `scripts/core/`**，必须统一放置于独立目录 **`scripts/services/`**，确保 `scripts/core/**` 对 `Node/Control/scenes/*` 保持零引用门禁。
4. **铁律四（Godot 4 Autoload 命名避坑）**：在 Godot 4 中，若在 `[autoload]` 注册了全局单例名 `GameSession`，而对应脚本内部又声明了 `class_name GameSession`，编译器会触发 `Class "GameSession" hides an autoload singleton` 错误。因此：**所有 Autoload 服务脚本严禁声明与注册名同名的 `class_name`**，统一仅声明 `extends Node`，通过 `project.godot` 的 `[autoload]` 暴露全局单例名。

### 1.3 与并行重构任务的边界切割

| 相关任务 | 对方边界 | 本单（#107）严格边界 |
| :--- | :--- | :--- |
| **#104** `BoardView` 瘦身 | `scenes/board/BoardView.gd` 与 Presenter | **不触碰** `BoardView.gd` 与 `BoardView.tscn` |
| **#105** 数据驱动资源化 | `EternalDatabase` / `CampaignProgress.STAGE_METADATA` 外置 `.tres` | **不触碰** `EternalDatabase.gd` 与静态元数据迁移 |
| **#106** Typed 数据契约 | `SlotRef`、`ZoneMoveArgs`、`StateChangeContext`、`SeatConfig` | **不触碰** 牌局内交互契约字典 |
| **P1-3** 对局快照与确定性回放 | `SaveData` Resource 与 `GameState.to_save()/from_save()` | 本单 `SaveService` 负责确立战役持久化框架并预留扩展槽位，**不提前越界实现**整局中盘状态序列化与回放 |
| **P2-2** 场景过渡与返回栈 | `SceneRouter.go(screen_id, payload)` 与淡入淡出转场 | 本单保留 `Main.gd` 的 `_clear_screens()` + 挂载机制，仅完成依赖解耦；不改切屏动画 |

---

## 2. `project.godot` 配置与 Autoload 服务层详细契约

### 2.1 目录结构与 `project.godot` 注册

新增以下 3 个服务脚本（位于 `res://scripts/services/`）：

```text
res://scripts/services/
├── SaveService.gd          # 战役进度与持久化 I/O 服务
├── SettingsService.gd      # 音频、显示与无障碍辅助设置持久化服务
└── GameSession.gd          # 全局会话上下文、对局引擎持有与切屏状态枢纽
```

在 [project.godot](file:///e:/GameStudyProject/EternalDecks/project.godot) 中新增 `[autoload]` 配置节（按依赖顺序排列：基础持久化与设置先于会话层初始化）：

```ini
[autoload]

SaveService="*res://scripts/services/SaveService.gd"
SettingsService="*res://scripts/services/SettingsService.gd"
GameSession="*res://scripts/services/GameSession.gd"
```

### 2.2 架构依赖关系图

```mermaid
flowchart TD
    subgraph UI["表现与场景层 (scenes/*)"]
        Main["Main.gd"]
        Title["TitleScreen.gd"]
        StageSel["StageSelectScreen.gd"]
        Board["BoardView.gd (仅接收 engine)"]
    end

    subgraph Services["Autoload 服务层 (scripts/services/*, extends Node)"]
        GS["GameSession"]
        SS["SaveService"]
        SET["SettingsService"]
    end

    subgraph Core["纯逻辑核心层 (scripts/core/*, extends RefCounted, 零 Autoload 依赖)"]
        GE["GameEngine"]
        CFG["StageRunConfig"]
        CP["CampaignProgress"]
    end

    Main --> GS
    Main --> SS
    Title --> GS
    StageSel --> GS
    StageSel --> SS
    Main --> Board

    GS --> SS
    GS --> GE
    GS --> CFG
    SS --> CP
```

> **反向依赖铁律检查**：图中所有箭头均为**单向向下**（`UI ➔ Services ➔ Core` 与 `UI ➔ Core`），**Core 层不存在任何指向上层 `Services` 或 `UI` 的箭头**。

---

### 2.3 `SaveService` 详细契约（`res://scripts/services/SaveService.gd`）

- **继承**：`extends Node`（**无 `class_name`**）
- **职责**：接管原 `SceneRouter` 中 `user://campaign_save.json` 的读写、重置、损坏容错回退，维护唯一真值 `CampaignProgress`，并维持与旧 `save_data` 字段的只读/导出兼容。

#### 常量与成员变量
| 名称 | 类型 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- |
| `CAMPAIGN_SAVE_PATH` | `const String` | `"user://campaign_save.json"` | 默认战役存档路径 |
| `SCHEMA_VERSION` | `const int` | `1` | 存档结构版本号（便于后续 P1-3 演进迁移） |
| `_save_path` | `String` | `CAMPAIGN_SAVE_PATH` | 当前生效读写路径（支持测试注入临时路径） |
| `campaign_progress` | `CampaignProgress` | `null` | 当前内存中的战役进度模型实例 |
| `raw_save_data` | `Dictionary` | `{}` | 与旧 `save_data` 结构对齐的持久化镜像字典（含 `schema_version`、`unlocked_stages`、`stage_stars`、`best_turns`、`stage_records`） |

#### 信号定义
```gdscript
signal save_loaded(progress: CampaignProgress)
signal save_written(path: String, ok: bool)
signal stage_unlocked(stage_id: String)
signal save_reset()
```

#### 方法签名与行为规范
```gdscript
func _ready() -> void
## 初始化时自动调用 load_campaign()，确保游戏启动或测试入树后存档即就绪。

func load_campaign(path: String = "") -> CampaignProgress
## 若 path 非空则临时使用 path，否则使用 _save_path。
## 1. 若文件存在且 JSON 解析为 Dictionary：
##    - 调用 CampaignProgress.from_dict(dict) 反序列化；
##    - 若旧存档中存在遗留的 "audio_volume" 字段且当前无 settings.cfg，可触发一次性平滑读取提示（不写入新存档的战役字段）；
##    - 同步补齐 raw_save_data（含 stage_stars / best_turns / unlocked_stages / stage_records / schema_version）。
## 2. 若文件不存在或 JSON 损坏：优雅回退为 CampaignProgress.create_default() 与默认 raw_save_data。
## 3. 发射 save_loaded(campaign_progress) 并返回实例。

func save_campaign(path: String = "") -> bool
## 将 campaign_progress 同步至 raw_save_data（含 schema_version = SCHEMA_VERSION），
## 写入目标 JSON 文件；发射 save_written(target_path, ok) 并返回写入是否成功。

func reset_campaign(path: String = "") -> void
## 重置 campaign_progress = CampaignProgress.create_default()，重置 raw_save_data 并立即落盘，发射 save_reset()。

func get_campaign_progress() -> CampaignProgress
## 懒初始化保障：若 campaign_progress == null，自动 load_campaign() 后返回非空实例。

func is_stage_unlocked(stage_id: String) -> bool
## 委托 get_campaign_progress().is_stage_unlocked(stage_id)。

func record_stage_victory(
	stage_id: String,
	stars: int,
	turns: int,
	difficulty: Variant = StageRunConfig.Difficulty.NOVICE
) -> Dictionary
## 1. 规范化 stage_id = CampaignProgress.normalize_stage_id(stage_id)；
## 2. 调用 get_campaign_progress().record_stage_victory(norm_id, difficulty, stars, turns)；
## 3. 同步更新 raw_save_data["stage_stars"] / ["best_turns"] / ["unlocked_stages"] / ["stage_records"]；
## 4. 调用 save_campaign()；
## 5. 若 result.get("newly_unlocked", "") != ""，发射 stage_unlocked(result["newly_unlocked"])；
## 6. 返回 result 字典。

func get_legacy_save_dict() -> Dictionary
## 返回与原 SceneRouter.save_data 完全同构的字典副本（供 SceneRouter 兼容层或旧调试读取）。

func set_save_path_for_test(path: String) -> void
## 测试隔离钩子：修改 _save_path（如 "user://test_campaign_save_107.json"）并重新 load_campaign()，防止污染正式玩家存档。
```

---

### 2.4 `SettingsService` 详细契约（`res://scripts/services/SettingsService.gd`）

- **继承**：`extends Node`（**无 `class_name`**）
- **职责**：将原混杂在 `SceneRouter.save_data["audio_volume"]` 中的设置项彻底剥离，采用 Godot 原生 `ConfigFile`（`user://settings.cfg`）管理音频、显示与动画辅助设置。

#### 常量与成员变量
| 名称 | 类型 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- |
| `SETTINGS_PATH` | `const String` | `"user://settings.cfg"` | 用户设置配置文件路径 |
| `_settings_path` | `String` | `SETTINGS_PATH` | 当前生效配置路径（支持测试隔离） |
| `master_volume` | `float` | `0.8` | 主音量（`0.0 ~ 1.0`） |
| `bgm_volume` | `float` | `0.8` | 背景音乐音量（`0.0 ~ 1.0`） |
| `sfx_volume` | `float` | `0.8` | 音效音量（`0.0 ~ 1.0`） |
| `fullscreen` | `bool` | `false` | 全屏显示开关 |
| `animation_speed_scale` | `float` | `1.0` | 动画倍速（`0.5 ~ 3.0`，预留给 P1-5 / 无障碍加速） |
| `reduce_motion` | `bool` | `false` | 减弱动效辅助开关（预留给无障碍需求） |

#### `user://settings.cfg` 格式示例
```ini
[audio]
master_volume=0.8
bgm_volume=0.8
sfx_volume=0.8

[display]
fullscreen=false

[accessibility]
animation_speed_scale=1.0
reduce_motion=false
```

#### 信号定义
```gdscript
signal settings_changed(key: StringName, value: Variant)
signal settings_loaded()
```

#### 方法签名与 Headless 安全规范
```gdscript
func _ready() -> void
## 自动调用 load_settings() 并安全应用设置。
## 若 user://settings.cfg 不存在但存在旧版 user://campaign_save.json 中的 "audio_volume"，
## 则一次性迁移该音量值作为初始 master_volume 并保存 settings.cfg。

func load_settings(path: String = "") -> void
## 读取 ConfigFile；文件不存在或解析失败时保持默认值，发射 settings_loaded()。

func save_settings(path: String = "") -> bool
## 将各 section 键值写入 ConfigFile 并返回是否 OK。

func reset_to_defaults() -> void
## 恢复所有字段默认值，应用设置并保存。

func set_master_volume(volume: float, persist: bool = true) -> void
func get_master_volume() -> float
func set_bgm_volume(volume: float, persist: bool = true) -> void
func set_sfx_volume(volume: float, persist: bool = true) -> void
## 音量范围统一 clampf(volume, 0.0, 1.0)。
## 应用到 AudioServer 时必须先查询 AudioServer.get_bus_index(&"Master") >= 0；
## 若在 --headless / Dummy 音频驱动下总线不可用，安全跳过而不报错。
## 发射 settings_changed(&"master_volume" / &"bgm_volume" / &"sfx_volume", clamped_value)。

func set_fullscreen(enabled: bool, persist: bool = true) -> void
## 修改 fullscreen 状态；仅在 DisplayServer.get_name() != "headless" 时调用 DisplayServer.window_set_mode(...)。

func set_animation_speed_scale(scale: float, persist: bool = true) -> void
## 限制范围 clampf(scale, 0.5, 3.0)，发射 settings_changed(&"animation_speed_scale", ...)。

func set_reduce_motion(enabled: bool, persist: bool = true) -> void
## 发射 settings_changed(&"reduce_motion", enabled)。

func set_settings_path_for_test(path: String) -> void
## 测试隔离钩子：切换 _settings_path，防止测试用例改写玩家真实配置。
```

---

### 2.5 `GameSession` 详细契约（`res://scripts/services/GameSession.gd`）

- **继承**：`extends Node`（**无 `class_name`**）
- **职责**：作为全局唯一运行态会话枢纽，管理当前游戏模式、选定关卡、`StageRunConfig`、当前对局 `GameEngine` 生命周期、切屏状态标识，并协调 `SaveService` 读写战役进度。

#### 枚举定义
```gdscript
enum GameMode {
	SOLO_GOLEM,     ## 单人魔像模式 (Rise of the Golems)
	PASS_AND_PLAY   ## 本地多人同机轮换 (Pass-and-Play)
}

enum ScreenId {
	NONE,
	TITLE,
	STAGE_SELECT,
	GAMEPLAY
}
```
> **枚举值对齐约束**：`GameSession.GameMode` 顺序与整数值必须与 `SceneRouter.GameMode`（`0 = SOLO_GOLEM`, `1 = PASS_AND_PLAY`）完全一致，以保障过渡期兼容层无缝转换。

#### 成员变量
| 名称 | 类型 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- |
| `current_mode` | `GameMode` | `GameMode.SOLO_GOLEM` | 当前全局游玩模式 |
| `current_stage_id` | `String` | `"STAGE_A"` | 当前选定/进行中的规范化关卡 ID |
| `active_controller_type` | `String` | `"SoloGolemController"` | 控制器类型描述字符串 |
| `current_run_config` | `StageRunConfig` | `null` | 当前对局配置实例 |
| `current_engine` | `GameEngine` | `null` | 当前运行中的纯逻辑引擎实例（RefCounted） |
| `current_screen` | `ScreenId` | `ScreenId.NONE` | 当前界面层级标识 |

#### 信号定义
```gdscript
signal mode_changed(new_mode: GameMode)
signal run_config_changed(config: StageRunConfig)
signal stage_selected(stage_id: String)
signal engine_started(engine: GameEngine, config: StageRunConfig)
signal engine_cleared()
signal screen_changed(screen_id: ScreenId)
signal stage_unlocked(stage_id: String)
```

#### 方法签名与行为规范
```gdscript
func _ready() -> void
## 连接 /root/SaveService 的 stage_unlocked 信号并向 GameSession.stage_unlocked 转发（若节点存在）。

func set_mode(mode: GameMode) -> void
## 更新 current_mode 与 active_controller_type，发射 mode_changed(mode)。

func set_run_config(config: StageRunConfig) -> void
## 1. 赋值 current_run_config = config；
## 2. 若 config != null：
##    - 自动同步 current_mode（StageRunConfig.GameMode.MULTIPLAYER_PASS_PLAY -> PASS_AND_PLAY，否则 SOLO_GOLEM）；
##    - 若 String(config.stage_id) != ""，自动同步 current_stage_id = CampaignProgress.normalize_stage_id(config.stage_id)；
## 3. 发射 run_config_changed(config)。

func select_stage(stage_id: String) -> bool
## 1. 校验 is_stage_unlocked(stage_id)，未解锁返回 false；
## 2. 更新 current_stage_id = CampaignProgress.normalize_stage_id(stage_id)；
## 3. 若 current_run_config != null，同步更新 current_run_config.stage_id = StringName(current_stage_id)；
## 4. 发射 stage_selected(current_stage_id) 并返回 true。

func get_campaign_progress() -> CampaignProgress
## 委托 SaveService.get_campaign_progress()；若测试脱离 SaveService 独立运行则兜底返回默认 CampaignProgress。

func is_stage_unlocked(stage_id: String) -> bool
## 委托 SaveService.is_stage_unlocked(stage_id)。

func start_new_engine(
	config: StageRunConfig = null,
	seed_val: int = 0,
	sync_enabled: bool = true
) -> GameEngine
## 1. 若 config != null，先调用 set_run_config(config)；
## 2. 若 current_run_config 仍为 null，按 current_stage_id 兜底创建 StageRunConfig.create_solo_golems(StringName(current_stage_id))；
## 3. 实例化 current_engine = GameEngine.new()，设置 set_presentation_sync_enabled(sync_enabled)；
## 4. 调用 current_engine.initialize_stage_a(current_run_config, seed_val)；
## 5. 发射 engine_started(current_engine, current_run_config) 并返回 current_engine。

func clear_engine() -> void
## 若 current_engine != null，置为 null 并发射 engine_cleared()。

func record_stage_victory(
	stars: int,
	turns: int,
	stage_id: String = "",
	difficulty: Variant = null
) -> Dictionary
## 1. target_stage = stage_id if stage_id != "" else (String(current_run_config.stage_id) if current_run_config != null else current_stage_id)；
## 2. target_diff = difficulty if difficulty != null else (current_run_config.difficulty if current_run_config != null else StageRunConfig.Difficulty.NOVICE)；
## 3. 调用 SaveService.record_stage_victory(target_stage, stars, turns, target_diff) 并返回结果字典。

func set_screen(screen_id: ScreenId) -> void
## 更新 current_screen 并发射 screen_changed(screen_id)。

func reset_session_for_test() -> void
## 清理 current_engine / current_run_config / current_stage_id = "STAGE_A" / current_mode = SOLO_GOLEM / current_screen = NONE。
```

---

## 3. 调用方迁移与向后兼容方案

### 3.1 安全访问与无宿主兜底原则

为保证 **`test_stage_a_flow_verification.gd`、`test_campaign_stage_selection_flow.gd`、`test_scene_flow_and_modes.gd` 等直接把 `TitleScreen.tscn` / `StageSelectScreen.tscn` 挂载到 `tree.root`（无 `Main` 宿主）的测试，以及未来可能脱离 `project.godot` 的极简脚本测试 100% 通过**：

- 所有屏幕脚本（`Main.gd`、`TitleScreen.gd`、`StageSelectScreen.gd`）**禁止硬编码假定父节点是 `Main`**，也不再强制依赖 `Main` 手工赋值 `screen.router = router`。
- 各屏幕内部通过统一的节点查找辅助方法获取 Autoload（示例写法）：
  ```gdscript
  func _get_game_session() -> Node:
      return get_node_or_null("/root/GameSession")

  func _get_save_service() -> Node:
      return get_node_or_null("/root/SaveService")
  ```
- **双模式运行路径**：
  - **常规运行 & 标准 `run_all_tests.gd`（有 `[autoload]`）**：`/root/GameSession` 与 `/root/SaveService` 必然存在，屏幕直接读取与写入全局 Autoload，彻底消除 `screen.router = router` 传递链。
  - **极简隔离运行（无 `[autoload]` 且无 `Main`）**：若 `/root/GameSession` 为 `null`，屏幕自动按本地降级兜底（复用保留的 `var router: SceneRouter` 兼容对象或 `STAGE_A` 默认解锁），绝不出现空指针崩溃。

### 3.2 `Main.gd`（`scenes/main/Main.gd`）迁移明细

| 位置/成员 | 现状 | 迁移后方案 | 兼容性说明 |
| :--- | :--- | :--- | :--- |
| `var router: SceneRouter` | `Main._ready()` 直接 `SceneRouter.new()` 并向子屏幕注入 | 保留 `var router: SceneRouter` 作为**兼容代理实例**（启用树内代理模式，自动与 `GameSession`/`SaveService` 同步） | 保障既有 QA/UI 测试中 `main.router.current_mode = ...` / `main.router.set_mode(...)` 无需修改即可继续生效 |
| `var current_run_config: StageRunConfig` | `Main` 独立持有 | 改为与 `GameSession.current_run_config` 双向同步（或通过 setter/getter 转发至 `GameSession`） | 保障 `main.current_run_config = ...` 的测试继续生效 |
| `var engine: GameEngine` | `Main.start_gameplay` 直接 `GameEngine.new()` | 通过 `GameSession.start_new_engine(cfg, seed_val, true)` 获取，并将返回值赋给 `self.engine` | 保障 `main_node.get("engine")` 与 `main.engine` 断言继续通过 |
| `show_title_screen()` | 手工 `title_screen.router = router` | **移除** `title_screen.router = router` 注入；调用 `GameSession.set_screen(GameSession.ScreenId.TITLE)`；进入标题前调用 `GameSession.clear_engine()` | `TitleScreen` 自主通过 `GameSession` 读写模式与配置 |
| `show_stage_select_screen()` | 手工 `stage_select_screen.router = router` | **移除** `stage_select_screen.router = router` 注入；调用 `GameSession.set_screen(GameSession.ScreenId.STAGE_SELECT)`；若 `Main.current_run_config != null` 确保已同步入 `GameSession` | `StageSelectScreen` 自主从 `SaveService`/`GameSession` 读取解锁和星数 |
| `start_gameplay()` 换人遮罩判断 | `if router.current_mode == SceneRouter.GameMode.PASS_AND_PLAY:` | 优先检查 `GameSession.current_mode == GameSession.GameMode.PASS_AND_PLAY`（且若 `current_run_config.game_mode == MULTIPLAYER_PASS_PLAY` 或 `router.current_mode == PASS_AND_PLAY` 已通过代理同步至 `GameSession`，两者恒一致） | 解决 `Main.current_run_config` 与 `router.current_mode` 潜在不一致 |
| `next_stage_requested` 切关 | 仅修改 `current_run_config.stage_id` | 通过 `GameSession.select_stage(nxt_id)` + 更新 `current_run_config.stage_id` 后调用 `start_gameplay(nxt_id, randi())` | **顺带修复旧缺陷**：胜利结算不再记错回前一关 |
| `_on_game_victory()` | `router.record_stage_victory(router.current_stage_id, stars, turns)` | 改为 `GameSession.record_stage_victory(stars, turns)` | 由 `GameSession` + `SaveService` 统一规范化关卡 ID、难度并落盘 |

### 3.3 `TitleScreen.gd`（`scenes/title/TitleScreen.gd`）迁移明细

1. **移除对 `router` 强制初始化的依赖**：
   - 保留 `var router: SceneRouter = null` 仅作极端无 Autoload 兜底；`_ready()` 中不再强制 `router = SceneRouter.new()`（仅在无 `/root/GameSession` 且 `router == null` 时按需懒创建）。
2. **模式与配置写入 `GameSession`**：
   - `_on_solo_pressed()`：构造 `StageRunConfig.create_solo_golems()` ➔ 若 `/root/GameSession` 存在，调用 `gs.set_mode(gs.GameMode.SOLO_GOLEM)` 与 `gs.set_run_config(current_run_config)`；继续保留发射 `run_config_selected.emit(current_run_config)` 与 `mode_selected.emit(SceneRouter.GameMode.SOLO_GOLEM)`，确保 `Main` 与旧单测的信号监听签名 100% 不破坏。
   - `_on_player_count_selected(count)`：同理同步写入 `GameSession`（`PASS_AND_PLAY` + `create_multiplayer(count)`），继续发射对外信号。

### 3.4 `StageSelectScreen.gd`（`scenes/stages/StageSelectScreen.gd`）迁移明细

1. **解锁与星数数据源切换**：
   - `_build_stage_cards()`、`_on_stage_card_clicked()`、`_update_briefing()`、`_on_start_pressed()` 中的 `is_stage_unlocked(s_id)`、`get_mastery_stars(s_id)`、`get_best_turns(s_id)` 改为优先查询 `/root/SaveService`（若不可用则回退 `router`，再回退 `s_id == "STAGE_A"`）。
   - `current_run_config` 初始化若自身为 `null`，在 `_ready()` 优先从 `/root/GameSession.current_run_config` 同步获取。
2. **选关与出征写入 `GameSession`**：
   - `_on_briefing_embark_requested(config)`、`_on_start_pressed()`、`_on_difficulty_embark_confirmed(config)` 中，通过 `/root/GameSession` 调用 `select_stage(...)` 与 `set_run_config(config)`（无 Autoload 时退化回 `router.select_stage(...)`），并继续发射 `embark_requested` 与 `stage_started` 信号。
3. **生命周期安全**：
   - 若 `StageSelectScreen` 连接了 `/root/SaveService.save_loaded` 或 `stage_unlocked` 以支持动态刷新卡片，必须在 `_exit_tree()` 中显式 `disconnect`，避免节点销毁后残留空悬引用。

### 3.5 `SceneRouter.gd` 向后兼容层设计（`scripts/core/SceneRouter.gd`）

为防止直接调用 `SceneRouter.new()` 的存量测试（如 `test_scene_flow_and_modes.gd`、`test_campaign_stage_selection_flow.gd`）以及直接读写 `main.router` 的 QA 测试（如 `test_qa_bug_97`、`test_qa_task_99`、`test_qa_task_102`）破损，`SceneRouter.gd` 在本单中采用**渐进式兼容适配器模式（标注 `@deprecated` 注释，待后续清理）**：

1. **保持 `SceneRouter.gd` 所有既有公开常量、枚举、信号、属性与方法签名不变**：
   - `enum GameMode { SOLO_GOLEM, PASS_AND_PLAY }`
   - `save_data`、`campaign_progress`、`current_mode`、`current_stage_id`、`active_controller_type`
   - `load_save_data()`、`save_progress()`、`reset_save_data()`、`is_stage_unlocked()`、`record_stage_victory()`、`set_mode()`、`select_stage()`
   - 注意：经源码核查，`tests/qa/test_qa_task_94_98_sync_and_gem_vfx.gd:407` 存在一处历史误调用 `main.router.set_game_mode(...)`（旧 `SceneRouter` 本身并无此方法），本单可按需决定是否保持现状或由 QA 在后续测试清理中修正，不强行向 `SceneRouter` 扩散非标准签名。
2. **双模运行桥接（不违背 `scripts/core/` 零依赖红线）**：
   - **重要约束**：为绝对遵守铁律二（`scripts/core/` 严禁引用 `Engine.get_main_loop()` / `/root/` / `Node`），`SceneRouter.gd` 本身**不得直接调用 `Engine.get_main_loop()` 或访问 `/root/`**。
   - **正确解法**：
     - 方案 A（推荐）：将 `SceneRouter.gd` 自身保留为纯 `RefCounted` 兼容外观，由 `Main.gd`（属于 `scenes/` 表现层）通过信号/代理回调把 `Main.router` 的状态同步到 `GameSession`（例如 `Main` 监听 `router.mode_changed` 同步给 `GameSession.set_mode`，且在 `start_gameplay` 前若检测到 `router.current_mode != GameSession.current_mode` 以显式修改方为准同步）；同时 `SceneRouter` 作为独立 `new()` 使用时（如 `test_scene_flow_and_modes.gd`）依旧使用其自身的 `CampaignProgress` 与 JSON 读写，行为 100% 等价且零 `Node` 依赖！
     - 方案 B（可选）：若决定将 `SceneRouter` 本身迁出 `scripts/core/` 至 `scripts/services/legacy/`（并更新旧测试 `preload` 路径），需同步修改 6+ 个既有测试文件的 `preload` 路径，改动面更大、冲突风险更高。**因此本 PRD 明确采用方案 A**，确保 `scripts/core/` 零 `Node`/Autoload 引用且存量测试一行不改即可通过。

---

## 4. 拆单建议与实施路线

本单整体架构清晰、范围收敛，建议由 **`core_dev_agent` 主导（或拆分为 Core + UI 两步顺序提交）**：

1. **Step 1（核心服务层与配置落地 - Core Dev）**：
   - 新建 `scripts/services/SaveService.gd`、`SettingsService.gd`、`GameSession.gd`；
   - 在 `project.godot` 注册 `[autoload]`；
   - 新增专属核心/服务单元测试 `tests/core/test_autoload_services.gd`（覆盖存档读写/损坏回退/隔离路径、设置读写/Headless 安全、会话模式/选关/引擎生命周期）；
   - 运行 `--suite=core` 确认绿灯。
2. **Step 2（场景调用方迁移与全链路兼容验证 - Core Dev / UI Dev）**：
   - 迁移 `scenes/main/Main.gd`、`scenes/title/TitleScreen.gd`、`scenes/stages/StageSelectScreen.gd`；
   - 补充测试：无 `Main` 宿主独立挂载 `TitleScreen` / `StageSelectScreen`、及 `Main` 切关 `next_stage_requested` 后胜利写入正确关卡；
   - 运行全量自动化套件 `run_all_tests.gd`（`core` + `ui` + `bugfix` + `qa`）确认零回归。

---

## 5. 可测验收标准（Acceptance Criteria）与 Admin 验收评估

### AC-1：核心层零污染与物理/逻辑依赖门禁
- **判定条件**：
  1. `scripts/services/` 下存在 `SaveService.gd`、`SettingsService.gd`、`GameSession.gd`，且均未声明遮蔽 Autoload 单例名的 `class_name`；
  2. 对 `scripts/core/**` 全量静态检索，不存在任何对 `GameSession`、`SaveService`、`SettingsService`、`/root/`、`Engine.get_main_loop` 或 `Node` 的引用；
  3. 核心单测（含 `GameEngine`、`CampaignProgress`、`StageRunConfig`、`test_stage_a_flow_verification.gd` 前三项纯逻辑测试）在纯 `RefCounted` 实例化（不依赖 `Autoload`）下 100% 通过。

### AC-2：三大 Autoload 服务功能与持久化契约完备
- **判定条件**（需由 `tests/core/test_autoload_services.gd` 自动化断言覆盖）：
  1. **注册就绪**：通过 `godot --headless` 启动 `SceneTree` 后，`/root/SaveService`、`/root/SettingsService`、`/root/GameSession` 均可访问且非空；
  2. **`SaveService` 往返与容错**：使用隔离测试路径 `set_save_path_for_test()` 后，`record_stage_victory("STAGE_A", 4, 16)` 能正确持久化并触发 `stage_unlocked("STAGE_B")`，新建/重新 `load_campaign()` 后可恢复解锁链与星数/回合记录；遇到损坏 JSON 文件时能优雅回退至默认进度（`STAGE_A` 解锁，`STAGE_B` 锁定）而不崩溃；
  3. **`SettingsService` 持久化与 Headless 安全**：调用 `set_master_volume(0.45)`、`set_animation_speed_scale(1.5)`、`set_reduce_motion(true)` 并保存至隔离测试 `.cfg` 路径后，重新加载数值完全一致；在 `--headless` 无音频/无显示窗口环境下调用设置方法零报错、零崩溃；
  4. **`GameSession` 生命周期**：`start_new_engine()` 正确绑定 `current_run_config` 与 `current_engine` 并发射 `engine_started`；`select_stage()` 拒绝未解锁关卡返回 `false`；`next_stage_requested` / `select_stage("STAGE_B")` 切换关卡后调用 `record_stage_victory()` 能准确写入 `STAGE_B` 记录而非残留 `STAGE_A`。

### AC-3：调用方迁移与无 `Main` 宿主兼容全量回归
- **判定条件**：
  1. `Main.gd` 中不再向 `TitleScreen` / `StageSelectScreen` 注入 `screen.router = router`；`TitleScreen.gd` 与 `StageSelectScreen.gd` 通过 `GameSession` / `SaveService` 完成模式设置、关卡解锁判定与选关出征；
  2. 独立挂载测试（不经 `Main` 宿主直接将 `TitleScreen.tscn`、`StageSelectScreen.tscn`、`BoardView.tscn` 挂载至 `tree.root`）—— 包括 `tests/core/test_stage_a_flow_verification.gd`、`tests/core/test_campaign_stage_selection_flow.gd`、`tests/ui/test_scene_flow_and_modes.gd` —— 全部 **100% PASS**；
  3. 全量执行 `tests/run_all_tests.gd`（覆盖 `core`、`ui`、`bugfix`、`qa` 全部套件），通过率 100% 且无节点/RID 内存泄漏。

### AC-4：旧存档平滑兼容
- **判定条件**：
  1. 当存在旧版 `user://campaign_save.json`（含 `unlocked_stages`、`stage_stars`、`best_turns`、`audio_volume`、缺少 `schema_version`）时，`SaveService.load_campaign()` 可无损恢复关卡解锁与战绩，且 `SettingsService` 在无 `settings.cfg` 时可平滑继承其 `audio_volume` 默认值。

---

### 是否建议 `ADMIN-无需验收` 评估

- **评估结论**：**建议申请挂载 `ADMIN-无需验收`**。
- **依据**：
  1. 本任务属于纯工程架构基础设施重构（将全局服务从 `Main.gd` 手工注入与 `SceneRouter.gd` 职责混杂抽离为标准 Autoload 服务），**不修改任何游戏规则、数值平衡、UI 布局、美术资源、文字文案或交互手感**；
  2. 对照 [Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md) 第四章规范：“上述任务均属无玩家感知的技术重构，可由 Coordinator 申请 `ADMIN-无需验收`”；
  3. **放行前提**：必须由 QA 完成全量自动化回归（`--suite=core/ui/bugfix/qa` 100% PASS），特别确认从 `TitleScreen` ➔ `StageSelectScreen` ➔ `BoardView` ➔ 胜负结算 ➔ 存档解锁全流程 E2E 断言零异常；若开发过程中顺带调整了任何玩家可见 UI 或新增了设置面板入口，则须取消免验并转入 `05 产品验收` 由 Admin 实机确认。
