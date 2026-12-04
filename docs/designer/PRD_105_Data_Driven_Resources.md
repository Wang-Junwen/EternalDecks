# PRD-105：数据驱动重构——永恒者 / 关卡 / 地形迁移为 Resource (.tres)

> **任务单号**：Vikunja `#105`（`[重构] 数据驱动：永恒者/关卡/地形迁移为 Resource(.tres)`）  
> **文档类型**：技术架构与数据契约 PRD  
> **编写角色**：`designer_agent`  
> **溯源基准**：
> - `docs/coordinator/Architecture_Review_Godot_Best_Practices.md`（第三节 P0-2、P2-4）
> - `docs/official_rules/Official_Rulebook_Master_Transcription.md`（实体说明书母本）  
> **目标受众**：`core_dev_agent`、`ui_dev_agent`、`qa_agent`、`coordinator_agent`

---

## 1. 任务目标与重构原则

### 1.1 背景与现状痛点
当前项目核心规则层具备良好的纯 `RefCounted` 分层，但静态游戏配置大量硬编码在 GDScript 常量字典中，存在单点维护失效与多处重复的问题：
1. `scripts/core/models/EternalDatabase.gd`（681 行）硬编码了 3 个阵营组别与 12 位永恒者的元数据及 8 张牌库表；同时 `scripts/core/engine/GameEngine.gd`（第 164~315 行）又重复硬编码了一份 `ETERNAL_DECK_SPECS` 与 `group_a/b/c_pool`。
2. `scripts/core/models/CampaignProgress.gd` 硬编码了 `STAGE_METADATA`（6 关），同时 `SceneRouter.gd` 存在 `STAGE_CONFIGS`、`StageSelectScreen.gd` 存在 `_get_stage_difficulty_stars()`、`StageBriefingDialog.gd` 存在 `_get_stage_master_info()`。
3. 地形展示配置存在**四处重复字典**：`BoardView.TERRAIN_DISPLAY_CONFIG`（7 个地形）、`BoardTerrainPresenter.TERRAIN_DISPLAY_CONFIG`（7 个地形）、`TerrainCardSlot.TERRAIN_VISUALS`（10 个地形）、`TooltipData.TERRAIN_MASTER_SPECS`（10 个地形）。
4. `scripts/core/models/TooltipData.gd`（896 行）硬编码了 `ETERNAL_MASTER_SPECS`、`TERRAIN_MASTER_SPECS`、`RECIPE_MASTER_SPECS` 三大静态文案字典。

### 1.2 核心目标
- 建立强类型的 Godot `Resource` 数据模型（`TerrainDefinition`、`StageDefinition`、`EternalDefinition`、`RecipeDefinition`），将全部静态配置外置为 `res://data/**/*.tres` 资产。
- 让 `EternalDatabase`、`TerrainDatabase`、`StageDatabase`、`RecipeDatabase` 成为**只读加载与索引薄层**，消除多处重复硬编码字典，统一单一真实数据源（Single Source of Truth）。
- **100% 保持既有玩法规则、数值、UI 视觉与文案等价**，不破坏现有 `tests/core/`、`tests/ui/`、`tests/bugfix/`、`tests/qa/` 自动化测试。

---

## 2. 与并行 P0 重构单的严格边界切割

为保证 P0 批处理并行推进时零冲突、零返工，本单严格遵守以下边界：

| 并行任务 | 对方核心职责 | 本单 (#105) 严格边界 |
| :--- | :--- | :--- |
| **#104**<br>`[重构] BoardView 瘦身与 Presenter 契约统一` | 拆分 `BoardView` 的 TopBar/Seat/Feedback/InputRouter 等 Presenter；统一 `setup/render/dispose`；节点引用改 `%UniqueName`/`@export`；清理 `BoardView.TERRAIN_DISPLAY_CONFIG`。 | 1. **#105 禁止修改 `BoardView` 的 Presenter 拆分、节点路径引用、信号连接及 `BoardView.tscn`**。<br>2. #105 负责交付 `TerrainDefinition`、`TerrainDatabase` 与 `data/terrains/*.tres`，并在 `BoardTerrainPresenter` / `TerrainCardSlot` 完成只读数据切换。<br>3. 为避免与 #104 在 `BoardView.gd` 产生物理合并冲突，`BoardView.gd` 中 `TERRAIN_DISPLAY_CONFIG` 的最终移除由 UI Dev 在 #104（或 #104 合入后的 #105 UI 子单）中执行，过渡期保留兼容调用。 |
| **#106**<br>`[重构] 跨模块 Dictionary 契约改 typed 类` | 将运行态跨模块传递的裸 `Dictionary`（`seat_configs`、`save_data`、`context`、`SlotRef` 等）改为 typed 类；信号参数强类型化。 | 1. **#105 严禁改动任何运行态交互 `Dictionary` 契约**（包括但不限于 `StageRunConfig.seat_configs`、`CardZones.move_card` 的 `context`、`GameEvents` 信号参数、`SceneRouter.save_data`、`CampaignProgress.stage_records`）。<br>2. **#105 必须 100% 保留 `EternalDatabase` 既有返回 `Dictionary` 的公开静态 API 签名**（供已有视图和未迁完的调用方无感过渡），同时新增返回强类型 `Resource` 的新 API 供后续调用方逐步采用。 |

### 2.1 Core / UI 拆单建议与 `ADMIN-无需验收` 评估
- **拆单建议**：
  - **#105-A（Core Dev 主单，阻塞后续 UI 接入）**：完成全部 `Resource` 类（`TerrainDefinition`、`StageDefinition`、`EternalDefinition`、`RecipeDefinition`）、加载索引层（`TerrainDatabase`、`StageDatabase`、`RecipeDatabase`、改造 `EternalDatabase` & `CampaignProgress` & `TooltipData`）、全部 `res://data/**/*.tres` 生成、`GameEngine.gd` 消除重复硬编码表、以及 `tests/core/test_data_resources_validation.gd`。
  - **#105-B（UI Dev 轻量接入，建议在 #104 合入后或协同执行）**：将 `BoardTerrainPresenter`、`TerrainCardSlot`、`StageSelectScreen`、`StageDetailsPanel`、`StageBriefingDialog` 中的静态配置字典/硬编码函数切换为调用 `TerrainDatabase` / `StageDatabase`；删除 `BoardView.gd` / `BoardTerrainPresenter.gd` 中冗余的 `TERRAIN_DISPLAY_CONFIG`。
- **`ADMIN-无需验收` 评估**：
  - 本单属于**纯技术数据驱动重构**，不新增/修改任何玩法规则、数值平衡、视觉样式、交互手感与玩家可见文案（与迁移前保持 100% 等价）。
  - **结论**：建议在 QA 全量回归 PASS 后申请挂载 **`ADMIN-无需验收`**，免去 Admin 实机重复试玩；若实施过程中发现并顺带修正了玩家可见文案差异，须单独呈报说明。

---

## 3. `data/` 目录结构与资源命名规范

所有静态 `.tres` 资产统一存放于 `res://data/` 下按领域分目录管理（保持与已有原型 `.json` 隔离）：

```text
res://data/
├── terrains/                  # 10 大官方场地地形定义 (TerrainDefinition)
│   ├── camp.tres              # 营地
│   ├── mountain.tres          # 山脉
│   ├── cave.tres              # 洞穴/洞窟
│   ├── forest.tres            # 森林
│   ├── lake.tres              # 湖泊
│   ├── grassland.tres         # 草原
│   ├── riverside.tres         # 河畔
│   ├── valley.tres            # 山谷
│   ├── desert.tres            # 沙漠
│   └── swamp.tres             # 沼泽
├── stages/                    # 6 大官方战役关卡定义 (StageDefinition)
│   ├── stage_a.tres           # STAGE_A - 自然之星
│   ├── stage_b.tres           # STAGE_B - 幽灵镇
│   ├── stage_c.tres           # STAGE_C - 迷宫
│   ├── stage_d.tres           # STAGE_D - 守门人
│   ├── stage_e.tres           # STAGE_E - 寂静
│   └── stage_f.tres           # STAGE_F - 龙之复苏
├── eternals/                  # 12 位永恒者定义 (EternalDefinition，内含 8 张 CardDefinition 子资源)
│   ├── et_phoenix.tres        # A-1 凤凰
│   ├── et_mermaid.tres        # A-2 美人鱼
│   ├── et_king.tres           # A-3 国王
│   ├── et_fairy.tres          # A-4 妖精
│   ├── et_ghost.tres          # B-1 幽灵
│   ├── et_skeleton.tres       # B-2 骷髅
│   ├── et_witch.tres          # B-3 女巫
│   ├── et_vampire.tres        # B-4 吸血鬼
│   ├── et_medusa.tres         # C-1 美杜莎
│   ├── et_minotaur.tres       # C-2 米诺陶
│   ├── et_kraken.tres         # C-3 克拉肯
│   └── et_mummy.tres          # C-4 木乃伊
├── recipes/                   # 8 大宝石工坊配方定义 (RecipeDefinition)
│   ├── recipe_1.tres ~ recipe_8.tres
└── (已有 *.json 归档原型保持不动或标注 deprecated，不参与运行时读取)
```

> **工程规范**：
> 1. 严禁在 `scripts/core/` 中出现任何 `Node`/`Control`/`scenes/` 引用。`Resource` 继承自 `RefCounted`，完全支持 `--headless` 测试运行。
> 2. 遵循架构报告 P2-4 约定：每个新 `.gd` 脚本只声明唯一 `class_name`，**禁止**在文件顶部再写 `const X = preload("res://.../X.gd")` 遮蔽全局类名。
> 3. 资源目录扫描加载必须同时兼容编辑器模式（`.tres`）与 Godot 4 导出打包模式（`.tres.remap` 后缀剥离），或配合固定清单确保全平台稳定加载。

---

## 4. Resource 数据模型契约（精确字段与类型）

### 4.1 复用与小幅增强：`CardDefinition`
- **路径**：`res://scripts/core/models/CardDefinition.gd`（已存在，`class_name CardDefinition extends Resource`）
- **现有字段保留不动**：`card_id: StringName`、`card_type: CardType`、`number_value: int`、`primary_color: CardColor`、`secondary_color: CardColor`、`rarity: Rarity`、`ability_id: StringName`、`eternal_group: StringName`、`description: String`。
- **可选增量字段（向后兼容，默认值空）**：
  - `@export var display_name: String = ""`：用于承载永恒者专属能力卡或稀有卡的展示简称（如 `"不死火鸟之羽"`、`"万能神鹿 R 牌"`），避免直接丢弃 `EternalDatabase` 中的 `"name"` 字段。

---

### 4.2 `TerrainDefinition`（地形静态定义）
- **路径**：`res://scripts/core/models/TerrainDefinition.gd`
- **类声明**：`class_name TerrainDefinition extends Resource`
- **职责**：合并 `BoardView.TERRAIN_DISPLAY_CONFIG`、`BoardTerrainPresenter.TERRAIN_DISPLAY_CONFIG`、`TerrainCardSlot.TERRAIN_VISUALS` 与 `TooltipData.TERRAIN_MASTER_SPECS` 的全 10 大官方地形静态数据。

| 字段名 | 类型 | 默认值 | 说明与来源映射 |
| :--- | :--- | :--- | :--- |
| `terrain_id` | `StringName` | `&""` | 唯一标识，严格对齐 `FieldState.TERRAIN_*`（如 `&"camp"`、`&"mountain"`） |
| `aliases` | `PackedStringArray` | `PackedStringArray()` | 中文/别名查询键（如 `["营地"]`、`["洞穴", "洞窟"]`），替代 `_resolve_terrain_key` 硬编码 |
| `display_name` | `String` | `""` | 纯中文名（如 `"营地"`、`"洞窟"`） |
| `en_name` | `String` | `""` | 英文大写名（如 `"CAMP"`、`"CAVE"`） |
| `title_badge` | `String` | `""` | 牌桌带符号标题（如 `"≠【营地】"`、`"▲【山脉】"`） |
| `symbol_text` | `String` | `""` | 槽位与卡面图腾标记（如 `"✦ ≠ ✦"`、`"▲ 1 ↗ 9"`） |
| `tooltip_symbol` | `String` | `""` | Tooltip 副标题图腾文本（如 `"1 ↗ 9"`、`"|A - B| ≥ 2"`） |
| `difficulty_level` | `int` | `1` | 地形难度星级（`1` ~ `5`） |
| `difficulty_stars` | `String` | `"✦"` | 星级字符串（`"✦"` ~ `"✦✦✦✦✦"`） |
| `rule_short` | `String` | `""` | 短规则标签（如 `"颜色互斥"`、`"严格递增"`） |
| `rule_detail` | `String` | `""` | 简明示例/限制（如 `"相邻花色不同"`、`"1 < 2 < 3 < 4"`） |
| `tooltip_rule_bbcode` | `String` (`@export_multiline`) | `""` | Tooltip 完整放置规则 BBCode（对齐 `TERRAIN_MASTER_SPECS["rule"]`） |
| `tooltip_example` | `String` (`@export_multiline`) | `""` | Tooltip 官方图解正例说明（对齐 `TERRAIN_MASTER_SPECS["example"]`） |
| `accent_color` | `Color` | `Color.WHITE` | `BoardTerrainPresenter` 字体强调色（原 `TERRAIN_DISPLAY_CONFIG["color"]`） |
| `bg_color` | `Color` | `Color(0.12, 0.14, 0.18, 0.95)` | `BoardTerrainPresenter` 背景色（原 `TERRAIN_DISPLAY_CONFIG["bg_color"]`） |
| `border_color` | `Color` | `Color(0.4, 0.45, 0.55, 0.8)` | `BoardTerrainPresenter` 边框色（原 `TERRAIN_DISPLAY_CONFIG["border_color"]`） |
| `card_bg_color` | `Color` | `Color(0.12, 0.08, 0.04, 0.96)` | `TerrainCardSlot` 实体卡面底色（原 `TERRAIN_VISUALS["bg_color"]`） |
| `card_accent_color` | `Color` | `Color(0.96, 0.65, 0.3)` | `TerrainCardSlot` 实体卡面高亮色（原 `TERRAIN_VISUALS["accent_color"]`） |
| `tooltip_header_color` | `Color` | `Color(0.47, 0.21, 0.06)` | `TooltipData` 顶栏色（原 `TERRAIN_MASTER_SPECS["color"]`） |
| `icon_texture` | `Texture2D` | `null` | 预留地形图标纹理资源槽位 |

**兼容方法**：
- `to_display_dict() -> Dictionary`：返回 `{ "title", "desc", "detail", "color", "bg_color", "border_color" }`。
- `to_visual_dict() -> Dictionary`：返回 `{ "name", "title", "stars", "symbol", "rule_short", "detail", "bg_color", "accent_color" }`。
- `to_tooltip_spec_dict() -> Dictionary`：返回 `{ "id", "name", "en_name", "color", "symbol", "stars", "rule", "example" }`。

---

### 4.3 `StageDefinition`（关卡静态定义）
- **路径**：`res://scripts/core/models/StageDefinition.gd`
- **类声明**：`class_name StageDefinition extends Resource`
- **职责**：合并 `CampaignProgress.STAGE_METADATA`、`SceneRouter.STAGE_CONFIGS`、`StageSelectScreen._get_stage_difficulty_stars` 与 `StageBriefingDialog._get_stage_master_info` 的 Stage A ~ F 静态配置。

| 字段名 | 类型 | 默认值 | 说明与来源映射 |
| :--- | :--- | :--- | :--- |
| `stage_id` | `StringName` | `&""` | 标准短 ID（`&"STAGE_A"` ~ `&"STAGE_F"`） |
| `run_stage_id` | `StringName` | `&""` | 对局运行态 ID（如 `&"STAGE_A_NATURE_STAR"`） |
| `code` | `String` | `""` | 关卡字母代号（`"A"` ~ `"F"`） |
| `sort_order` | `int` | `0` | 战役排序索引（`0` ~ `5`，确保加载顺序严格对齐 `STAGE_ORDER`） |
| `title` | `String` | `""` | 关卡标题（如 `"自然之星 (Nature Star)"`） |
| `subtitle` | `String` | `""` | 关卡副标题（如 `"沉睡的森林与古老生灵"`） |
| `target_stars` | `int` | `4` | 获胜目标数量（Stage A 为 4 星，B~F 为 4 钥匙） |
| `total_available_stars` | `int` | `6` | 关卡最大可获取星数（Stage A 为 6） |
| `difficulty_stars` | `int` | `1` | 选关界面展示星级（`1`~`5`，替代 `_get_stage_difficulty_stars`） |
| `default_difficulty` | `int` | `0` | 默认出征难度枚举值（`0=NOVICE, 1=STANDARD, 2=VETERAN, 3=EXPERT`） |
| `unlocked_by_default` | `bool` | `false` | 初始是否默认解锁（仅 Stage A 为 `true`） |
| `prerequisite_stage` | `StringName` | `&""` | 前置通关关卡 ID（如 `&"STAGE_A"`，Stage A 为 `&""`） |
| `description` | `String` (`@export_multiline`) | `""` | 选关卡片与简报概要（对齐 `STAGE_METADATA["description"]`） |
| `lore` | `String` (`@export_multiline`) | `""` | 战备指挥台世界观背景 |
| `objective_desc` | `String` (`@export_multiline`) | `""` | 战备指挥台核心获胜条件文本 |
| `eternals_briefing` | `String` (`@export_multiline`) | `""` | 战备指挥台登场永恒者描述 |
| `mechanics_briefing` | `String` (`@export_multiline`) | `""` | 战备指挥台机制描述 |
| `row_default_terrains` | `Array[StringName]` | `[&"mountain", &"cave", &"camp"]` | 上中下三行默认地形 ID（引用 `TerrainDefinition.terrain_id`） |
| `eternal_groups` | `Array[StringName]` | `[&"A", &"B", &"C"]` | 上中下三行出战永恒者组别配置 |
| `eternals_per_row` | `int` | `3` | 每行默认抽取永恒者数量 |

**兼容方法**：
- `to_metadata_dict() -> Dictionary`：返回完全兼容原 `CampaignProgress.STAGE_METADATA[id]` 的字典 `{ "id", "code", "title", "subtitle", "target_stars", "unlocked_by_default", "prerequisite_stage", "description" }`。
- `to_briefing_dict() -> Dictionary`：返回兼容 `StageBriefingDialog` 的 `{ "title", "lore", "objective", "eternals", "mechanics" }`。

---

### 4.4 `EternalDefinition`（永恒者静态定义）
- **路径**：`res://scripts/core/models/EternalDefinition.gd`
- **类声明**：`class_name EternalDefinition extends Resource`
- **职责**：合并 `EternalDatabase.gd`（12 位永恒者）、`GameEngine.ETERNAL_DECK_SPECS` / `group_*_pool` 与 `TooltipData.ETERNAL_MASTER_SPECS` 的全部静态规则及展示文案。

| 分组 | 字段名 | 类型 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| **基础身份** | `eternal_id` | `StringName` | `&""` | 主键 ID（如 `&"ET_PHOENIX"`） |
| | `code` | `String` | `""` | 官方编号（`"A-1"` ~ `"C-4"`） |
| | `display_name` | `String` | `""` | 中文名（如 `"凤凰"`） |
| | `en_name` | `String` | `""` | 英文名（如 `"Phoenix"`） |
| | `title` | `String` | `""` | 尊号（如 `"烈焰涅槃之神"`） |
| | `group` | `StringName` | `&"A"` | 所属组别（`&"A"`, `&"B"`, `&"C"`） |
| | `row_index` | `int` | `0` | 默认所属行索引（A=0, B=1, C=2） |
| | `totem_icon` | `String` | `""` | 图腾字符标识（供卡牌/Tooltip 标题复用） |
| | `theme_color` | `Color` | `Color.WHITE` | 阵营统一主题色（若导出时保持 `GROUP_INFOS` 标准色） |
| **诅咒规则** | `curse_rule` | `String` | `""` | 诅咒规则简述（如 `"禁止在场地区域出数字 1"`） |
| | `curse_description` | `String` (`@export_multiline`) | `""` | 诅咒完整描述 |
| | `curse_icon` | `String` | `""` | 诅咒简标（如 `"[ 1 ❌ ]"`） |
| | `forbidden_numbers` | `Array[int]` | `[]` | 禁止数字列表 |
| | `forbidden_colors` | `Array[CardDefinition.CardColor]` | `[]` | 禁止颜色列表 |
| | `forbid_rare_cards` | `bool` | `false` | 是否禁出稀有 R 牌（女巫） |
| | `forbid_red_green_dual` | `bool` | `false` | 是否禁出红绿双色卡（美杜莎/克拉肯） |
| | `forbid_blue_yellow_dual` | `bool` | `false` | 是否禁出蓝黄双色卡（米诺陶/木乃伊） |
| | `affected_zone` | `StringName` | `&"FIELD"` | 诅咒生效区域 |
| **复苏与供奉** | `revival_reward` | `String` | `""` | 复苏奖励简标（如 `"★ 1 星"`） |
| | `jewel_need` | `String` | `""` | 供奉宝石描述（如 `"红宝石"`，对齐 `TooltipData`） |
| **专属能力** | `ability_id` | `StringName` | `&""` | 能力 ID（如 `&"ABILITY_PHOENIX"`，吸血鬼为 `&""`） |
| | `ability_name` | `String` | `""` | 能力名称（如 `"不死火鸟之羽"`） |
| | `ability_desc` | `String` (`@export_multiline`) | `""` | 能力效果说明 |
| **专属牌库** | `deck_cards` | `Array[CardDefinition]` | `[]` | 严格 8 张 `CardDefinition`（按母本附录 A 顺序配置为 `.tres` 内联 `SubResource`） |
| **Tooltip 兼容文案** | `tooltip_accent_color` | `Color` | `Color.WHITE` | `ETERNAL_MASTER_SPECS["color"]`（仅供兼容旧 `TooltipData` 字段） |
| | `tooltip_group_label` | `String` | `""` | 如 `"A 组 · 远古生灵"` |
| | `tooltip_curse_icon` | `String` | `""` | 如 `"[ 1 ✖ ]"` |
| | `tooltip_curse_rule` | `String` (`@export_multiline`) | `""` | `ETERNAL_MASTER_SPECS["curse_rule"]` |
| | `tooltip_curse_lift` | `String` (`@export_multiline`) | `""` | `ETERNAL_MASTER_SPECS["curse_lift"]` |
| | `tooltip_ability_name` | `String` | `""` | `ETERNAL_MASTER_SPECS["ability_name"]` |
| | `tooltip_ability_desc` | `String` (`@export_multiline`) | `""` | `ETERNAL_MASTER_SPECS["ability_desc"]` |
| | `tooltip_deck_desc` | `String` (`@export_multiline`) | `""` | `ETERNAL_MASTER_SPECS["deck_desc"]` |

> **设计说明（母本与 Tooltip 历史字段差异处理）**：  
> 调研发现 `TooltipData.ETERNAL_MASTER_SPECS` 中部分文本（如 `ability_name`、未使用的 `deck_desc`）与 `EternalDatabase` 存在历史表述差异，且 `tests/ui/` 与 `tests/qa/` 存在对 `TooltipData.build_eternal_tooltip_data()` 输出格式的既有断言。为保证重构 **100% 行为等价、不误伤已有测试**，暂保留 `tooltip_*` 兼容字段精确映射原有输出；后续如需统一修辞，可作为独立的文案优化单处理。

---

### 4.5 `RecipeDefinition`（宝石工坊配方定义）
- **路径**：`res://scripts/core/models/RecipeDefinition.gd`
- **类声明**：`class_name RecipeDefinition extends Resource`
- **职责**：替换 `TooltipData.RECIPE_MASTER_SPECS`（1~8 号配方文案），完成 Tooltip 三大静态字典的彻底清零。

| 字段名 | 类型 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- |
| `recipe_id` | `int` | `1` | 配方编号（`1` ~ `8`） |
| `recipe_name` | `String` | `""` | 如 `"配方 1: 基础转化"` |
| `requirement_text` | `String` | `""` | 如 `"任意 2 张手牌"` |
| `short_req_text` | `String` | `""` | 简短需求（如配方 8 为 `"1、5、9各1张"`，空则回退 `requirement_text`） |
| `cards_count` | `int` | `2` | 需消耗卡牌数（`1`, `2`, `3`） |
| `reward_text` | `String` | `""` | 如 `"产出 1 颗宝石"` |
| `short_reward_text` | `String` | `""` | 简短产出（如配方 8 为 `"宝石 + ★黄金星 4"`） |
| `is_star_recipe` | `bool` | `false` | 是否产出第 4 颗黄金星（仅配方 8 为 `true`） |
| `rule_desc` | `String` (`@export_multiline`) | `""` | 完整规则描述 |

---

## 5. 加载索引薄层与 100% 向后兼容方案

### 5.1 统一目录加载工具规范
为避免 4 个 Database 脚本重复实现目录扫描，可在 `scripts/core/models/ResourceCatalogLoader.gd`（`class_name ResourceCatalogLoader extends RefCounted`）提供静态辅助方法：
```gdscript
static func load_resources_from_dir(dir_path: String, expected_script: Script = null) -> Array[Resource]
```
- **导出兼容**：遍历时同时识别 `*.tres` 与 `*.tres.remap`（若文件名以 `.remap` 结尾，截断 `.remap` 后传给 `ResourceLoader.load()`）。
- **排序稳定**：按文件名或资源内排序键（如 `sort_order` / `code` / `recipe_id`）确定性排序，避免不同文件系统遍历顺序差异导致非确定性问题。

### 5.2 各门面类改造契约（100% 保留原有静态 API）

1. **`EternalDatabase.gd`**（改造为加载索引层）：
   - `_ensure_initialized()` 调用 `_load_from_resources()` 扫描 `res://data/eternals/*.tres`。
   - 对每个加载的 `EternalDefinition` 调用内部适配器 `_register_eternal_resource(def: EternalDefinition)`，**1:1 填充完全同构的 `_database[et_id]` 字典（含 `deck_spec` 格式化数组）与 `_code_to_id` 索引**。
   - **既有静态方法 100% 保留**：`get_eternal()`、`has_eternal()`、`get_all_eternals()`、`get_all_ids()`、`get_all_codes()`、`get_eternals_by_group()`、`get_group_color()`、`get_group_name()`、`get_deck_spec()`、`get_deck_chips_data()` 返回值结构与迁移前完全一致。
   - **新增强类型查询 API**：`get_eternal_def(id_or_code: Variant) -> EternalDefinition`、`get_all_eternal_defs() -> Array[EternalDefinition]`。
   - **清理重复**：`GameEngine.gd` 中的 `ETERNAL_DECK_SPECS` 常量与 `_init_stage_a_eternals()` 内硬编码 `group_a/b/c_pool` 改为直接从 `EternalDatabase.get_eternals_by_group()` 与 `EternalDatabase.get_eternal_def()` 构建（注意保持原剔除第 4 位作为默认行为，确保旧非随机测试 100% 一致）。

2. **`TerrainDatabase.gd`**（新建加载索引层，`class_name TerrainDatabase extends RefCounted`）：
   - 惰性加载 `res://data/terrains/*.tres`，建立 `terrain_id` 及 `aliases` 双向索引。
   - 提供 API：
     - `get_terrain(id_or_alias: Variant) -> TerrainDefinition`
     - `get_all_terrains() -> Array[TerrainDefinition]`
     - `get_display_config(terrain_id: Variant) -> Dictionary`（替代 `TERRAIN_DISPLAY_CONFIG[id]`）
     - `get_visual_config(terrain_id: Variant) -> Dictionary`（替代 `TERRAIN_VISUALS[id]`）
     - `get_tooltip_spec(terrain_id: Variant) -> Dictionary`（替代 `TERRAIN_MASTER_SPECS[id]`）

3. **`StageDatabase.gd`**（新建加载索引层，`class_name StageDatabase extends RefCounted`）：
   - 惰性加载 `res://data/stages/*.tres` 并按 `sort_order` 升序排列。
   - 提供 API：
     - `get_stage(stage_id: Variant) -> StageDefinition`（内置 `CampaignProgress.normalize_stage_id` 兼容）
     - `get_all_stages() -> Array[StageDefinition]`
     - `get_stage_order() -> Array[String]`
     - `get_all_metadata() -> Dictionary`（返回与原 `STAGE_METADATA` 结构 100% 一致的字典）
   - **`CampaignProgress` & `SceneRouter` 编译期 `const` 陷阱规避**：
     - 检查确认：`SceneRouter.gd:49` 存在 `const ALL_STAGE_CONFIGS: Dictionary = CampaignProgress.STAGE_METADATA`，`StageSelectScreen.gd` 与 `StageDetailsPanel.gd` 直接读取 `CampaignProgress.STAGE_METADATA`。
     - 改造方案：`CampaignProgress` 提供静态方法 `get_stage_order() -> Array[String]`、`get_stage_metadata(stage_id) -> Dictionary`、`get_all_stage_metadata() -> Dictionary`（委托 `StageDatabase`）；同时把 `SceneRouter.ALL_STAGE_CONFIGS` 与 `CampaignProgress.STAGE_METADATA` 的引用点平滑切换至方法调用（Core 侧先保持 `CampaignProgress` 兼容，待全部引用切换后清理旧常量字典）。

4. **`RecipeDatabase.gd`** & **`TooltipData.gd`**：
   - `RecipeDatabase` 惰性加载 `res://data/recipes/*.tres`，提供 `get_recipe(recipe_id) -> RecipeDefinition`、`get_all_recipes() -> Array[RecipeDefinition]`。
   - `TooltipData.gd` 移除 `ETERNAL_MASTER_SPECS`、`TERRAIN_MASTER_SPECS`、`RECIPE_MASTER_SPECS` 与 `_resolve_eternal_key` / `_resolve_terrain_key` 硬编码表，分别委托给 `EternalDatabase`、`TerrainDatabase`、`RecipeDatabase`；全部 `build_*_tooltip_data(...)` 公开签名与产出 `TooltipData` 内容保持 100% 不变。

---

## 6. 分步迁移执行顺序与验证门禁

严格按照架构报告建议的四阶段增量推进，**每完成一步必须先运行测试绿灯再进入下一步**：

| 步骤 | 迁移对象 | 涉及核心产线文件 | 阶段验证命令 |
| :--- | :--- | :--- | :--- |
| **Step 1** | **地形配置** | `TerrainDefinition.gd`, `ResourceCatalogLoader.gd`, `TerrainDatabase.gd`, `data/terrains/*.tres`（10个）；UI 侧 `BoardTerrainPresenter.gd`, `TerrainCardSlot.gd` | `godot --headless --path . -s res://tests/run_all_tests.gd -- --suite=core`<br>`godot --headless --path . -s res://tests/run_all_tests.gd -- --suite=ui` |
| **Step 2** | **关卡元数据** | `StageDefinition.gd`, `StageDatabase.gd`, `data/stages/*.tres`（6个）；更新 `CampaignProgress.gd`, `SceneRouter.gd` 及选关弹窗 | `godot --headless --path . -s res://tests/run_all_tests.gd -- --suite=core`<br>`godot --headless --path . -s res://tests/run_all_tests.gd -- --suite=ui` |
| **Step 3** | **12 位永恒者** | `EternalDefinition.gd`, `CardDefinition.gd`（增可选 `display_name`）, `data/eternals/*.tres`（12个）；重构 `EternalDatabase.gd`, `GameEngine.gd` | `godot --headless --path . -s res://tests/run_all_tests.gd -- --suite=core` |
| **Step 4** | **Tooltip 文案 & 配方** | `RecipeDefinition.gd`, `RecipeDatabase.gd`, `data/recipes/*.tres`（8个）；重构 `TooltipData.gd`；新增 `test_data_resources_validation.gd` | `godot --headless --path . -s res://tests/run_all_tests.gd`（全量 `core + ui + bugfix + qa`） |

---

## 7. 数据校验测试设计与验收标准 (AC)

### 7.1 新增自动化数据校验套件
- **测试文件**：`res://tests/core/test_data_resources_validation.gd`（`class_name TestDataResourcesValidation extends TestCase`，归属 `--suite=core`）
- **校验项清单**：
  1. **加载完整性校验**：确认 `TerrainDatabase` 加载 10 个地形、`StageDatabase` 加载 6 个关卡、`EternalDatabase` 加载 12 位永恒者、`RecipeDatabase` 加载 8 个配方，无空对象或类型错误。
  2. **ID 与代号唯一性校验**：校验所有 `terrain_id`、`stage_id` / `code`、`eternal_id` / `code`、`recipe_id` 严格全局唯一，无覆盖冲突。
  3. **字段完备与结构合规校验**：
     - 每个 `TerrainDefinition` 的 `display_name`、`title_badge`、`rule_short`、`tooltip_rule_bbcode` 非空，`difficulty_level` 在 `1..5`。
     - 每个 `StageDefinition` 的 `sort_order` 严密覆盖 `0..5`，`target_stars > 0`，`row_default_terrains.size() == 3`。
     - 每个 `EternalDefinition` 的 `deck_cards.size() == 8`；数字牌 `number_value` 严格在 `1..9` 且 `primary_color != NONE`；`ability_id` 非空者牌库必含 1 张 `CardType.ABILITY`（除 `ET_VAMPIRE` 含 2 张 `CardType.RARE` 且 `ability_id == &""`）；`group` 为 `&"A"` / `&"B"` / `&"C"` 之一且每组恰好 4 位。
  4. **跨表引用存在性校验**：
     - `StageDefinition.prerequisite_stage` 若非空，必须存在于 `StageDatabase` 中且不可自引用。
     - `StageDefinition.row_default_terrains` 中每个地形 ID 必须存在于 `TerrainDatabase` 中。
     - `StageDefinition.eternal_groups` 中每个组别（A/B/C 阶段）在 `EternalDatabase` 中均有足够候选（`>= eternals_per_row`）。
  5. **向后兼容门面一致性校验**：抽查并全量对比 `EternalDatabase.get_eternal()`、`get_deck_spec()`、`get_deck_chips_data()` 与 `TooltipData.build_*_tooltip_data()` 输出结构非空且字段齐全。

### 7.2 验收标准 (Acceptance Criteria)

- **AC-1（静态资产外置与目录合规）**：
  - `res://data/terrains/`（10 个 `.tres`）、`res://data/stages/`（6 个 `.tres`）、`res://data/eternals/`（12 个 `.tres`）、`res://data/recipes/`（8 个 `.tres`）全部落盘且可被 `ResourceLoader` 强类型加载；
  - `scripts/core/**` 对 `Node`/`Control`/`scenes/` 保持 0 引用；新脚本均无同名 `preload` 遮蔽警告。
- **AC-2（数据校验门禁全绿）**：
  - `tests/core/test_data_resources_validation.gd` 实现数量、唯一性、字段完整性、8 张牌库构成及跨表引用校验，运行 `--suite=core` 100% PASS。
- **AC-3（100% 向后兼容与零回归）**：
  - `EternalDatabase`、`CampaignProgress`、`TooltipData` 既有公开静态方法签名与返回格式保持 100% 兼容，不改动运行态交互 `Dictionary` 契约（#106 边界）及 `BoardView` Presenter 结构（#104 边界）；
  - 全量测试 `godot --headless --path . -s res://tests/run_all_tests.gd` 100% PASS，通过断言数不低于重构前基线。
- **AC-4（消除重复硬编码数据源）**：
  - `GameEngine.gd` 中冗余的 `ETERNAL_DECK_SPECS` 与 `group_a/b/c_pool` 已移除并改为查表构建；
  - `TooltipData.gd` 中 `ETERNAL_MASTER_SPECS`、`TERRAIN_MASTER_SPECS`、`RECIPE_MASTER_SPECS` 已移除并改为从 Database 读取；
  - `BoardTerrainPresenter` 与 `TerrainCardSlot` 切换为从 `TerrainDatabase` 读取（UI 侧 `BoardView.TERRAIN_DISPLAY_CONFIG` 配合 #104 清理）。
- **AC-5（无玩家感知与免验评估）**：
  - 玩法规则、数值、文案与色彩表现与重构前等价，满足 **`ADMIN-无需验收`** 条件。
