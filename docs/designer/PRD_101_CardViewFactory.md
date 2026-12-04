# PRD #101：全项目公共卡牌视图工厂 CardViewFactory 技术设计规范

> **任务编号**：Vikunja Task #101  
> **文档状态**：技术设计定稿（待 Coordinator 审核准入 `03 开发`）  
> **设计负责人**：`designer_agent`（产品与规则设计专家）  
> **来源背景**：衍生自 Bug #100 RCA 报告（`BUG_WITH_TECH_IMPROVEMENT` 双轨分流）  
> **关联基准**：`docs/designer/PRD_99_CanvasLayer_Hierarchy.md`、`docs/designer/PRD_93_River_Rare_Highlight_Cleanup.md`、`scripts/core/models/EternalDatabase.gd`、`scripts/core/models/CardDefinition.gd`  
> **规则母本影响**：纯表现层工厂架构重构与能力卡静态查表补齐，**零核心规则改动、零既有视觉退化**

---

## 1. 背景与现状痛点

经只读审阅 `BoardView.gd`、`VortexInspectDialog.gd`、`BoardHandPresenter.gd`、`BoardRiverPresenter.gd`、`CardSlot.gd`、`NumberCardView.gd`、`AbilityCardView.gd` 及 `scripts/core/` 数据模型，当前卡牌视图实例化存在以下 **4 项架构痛点**：

1. **多处重复预加载与分发逻辑割裂**：
   - `scenes/board/BoardView.gd:9-10, 526-537` 定义了 `_create_card_view(card)`，负责 `AbilityCardView.tscn` 与 `NumberCardView.tscn` 的分流；
   - `scenes/ui/VortexInspectDialog.gd:9-10, 259-269` 在 Bug #100 中被迫重复 `preload` 两份 `.tscn` 并拷贝了一份 `_instantiate_standard_card_view()`；未来任何弹窗（如规则图鉴示例卡、抽牌确认弹窗等）若脱离 `BoardView` 展示卡牌，仍需重复复制该分发代码。
2. **展示态配置与 `_ready()` 生命周期时序竞争**：
   - `NumberCardView._ready()` 与 `AbilityCardView._ready()` 在节点入树后会强制重置 `custom_minimum_size = ThemeStyles.CARD_SIZE_NORMAL`、`size = ThemeStyles.CARD_SIZE_NORMAL`、`mouse_filter = Control.MOUSE_FILTER_STOP`、`mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND`；
   - 导致调用方（`VortexInspectDialog.gd:244-248`、`CardSlot.gd:148-153`、`BoardRiverPresenter.gd:110-115`）不得不在外部各自手写 `is_interactive = false`、递归设 `MOUSE_FILTER_IGNORE`、`set_suppress_aura_glow()`、监听 `ready` 一次性回调与 Tooltip 透传，极易遗漏并产生输入拦截或光晕溢出 Bug。
3. **`AbilityCardView.setup_from_instance()` 能力卡映射严重缺失**：
   - 目前 `scenes/cards/AbilityCardView.gd:40-51` 仅硬编码识别 `&"ABILITY_REFRESH_HEART"`，**全部 11 张永恒者专属能力卡**（A 组 4 张、B 组 3 张、C 组 4 张）在实例渲染时全部落入 `"秘技卡"` + `"★"` 的默认分支，且缺少 `tooltip_text` 自动生成与 `set_suppress_aura_glow()` 统一契约。
4. **`CardType.GAME_OVER_CARD` 与 `CardType.ETERNAL_SKILL` 缺乏显式分发声明**：
   - 若未来某弹窗或调试/检视界面意外传入 `GAME_OVER_CARD` 或 `ETERNAL_SKILL`，缺少明确的分发与视觉兜底防线（防止再次出现“白字 0”占位缺陷）。

---

## 2. 目标类路径与命名规范

### 2.1 目标路径与类名
- **脚本路径**：`scripts/presentation/CardViewFactory.gd`
- **全局类名**：`class_name CardViewFactory`
- **基类**：`extends RefCounted`

### 2.2 路径选型论证
1. **对齐现有 `scripts/presentation/` 分层规范**：项目已在该目录下沉淀了 `ThemeStyles.gd`、`CardAnimator.gd`、`SettlementContext.gd` 与 `UILayers.gd`（PRD #99）等纯表现层无节点静态工具/服务类；`CardViewFactory` 作为全项目级无状态工厂服务，归属 `scripts/presentation/` 完全一致。
2. **避免场景层循环依赖**：`scenes/cards/` 存放具体视觉控件脚本与预制体（`NumberCardView.gd/.tscn`、`AbilityCardView.gd/.tscn`、`EternalCardView.gd/.tscn`）；而 `scenes/board/`、`scenes/components/`、`scenes/ui/` 均需调用工厂。将工厂置于 `scripts/presentation/` 公共层，依赖流向严格单向为 `scenes/* ➔ scripts/presentation/CardViewFactory ➔ scenes/cards/*` 与 `scripts/core/models/*`，架构清晰无循环引用。

---

## 3. 完整 API 契约与展示态配置模型

### 3.1 枚举定义

```gdscript
class_name CardViewFactory
extends RefCounted

const PREFAB_NUMBER_CARD: PackedScene = preload("res://scenes/cards/NumberCardView.tscn")
const PREFAB_ABILITY_CARD: PackedScene = preload("res://scenes/cards/AbilityCardView.tscn")

## 卡牌视图展示上下文枚举（决定默认交互性、发光抑制、穿透与尺寸预设）
enum DisplayContext {
	INTERACTIVE_HAND, ## 玩家手牌区 / 魔像托盘：可点击、可悬停上浮、可拖拽、允许 R 牌正常流光
	FIELD_SLOT,       ## 场地 3x4 卡槽：不可单独交互、鼠标穿透至 CardSlot（支持米诺陶置换选槽）、常规投影
	RIVER_SLOT,       ## 生命之河前 5 格槽：不可单独交互、鼠标穿透至 CardSlot（支持克拉肯选牌）、常规投影
	REWARD_STACK,     ## 生命之河 Slot 5 R 牌叠放展台：不可交互、鼠标穿透、强抑制外溢光晕
	DIALOG_PREVIEW,   ## 弹窗网格检视（如 VortexInspectDialog）：不可交互、鼠标穿透至外层 Button、抑制光晕、支持 Tooltip 透传
	TOOLTIP_MINI      ## 悬浮 Tips / 图鉴微缩预览：纯静态展示、紧凑尺寸、全递归穿透、抑制光晕
}

## 卡牌标准尺寸规格枚举
enum SizePreset {
	NORMAL,  ## ThemeStyles.CARD_SIZE_NORMAL (110 x 154)
	COMPACT, ## ThemeStyles.CARD_SIZE_COMPACT (85 x 119)
	CUSTOM   ## 使用 options[OPT_CUSTOM_SIZE] 指定的 Vector2 尺寸
}
```

### 3.2 Options 字典标准键名常量（强约定契约）

为兼顾 GDScript 静态检查友好性（键名常量提示）与轻量零冗余传参，所有覆盖项统一通过 `options: Dictionary = {}` 传入：

| 常量键名 | Key 值 | 参数类型 | 默认行为（未传时） | 说明 |
| :--- | :--- | :---: | :--- | :--- |
| `OPT_IS_INTERACTIVE` | `&"is_interactive"` | `bool` | 按 `DisplayContext` 默认值 | 是否允许卡牌自身接收点击、悬停位移/缩放与拖拽 |
| `OPT_SUPPRESS_AURA_GLOW` | `&"suppress_aura_glow"` | `bool` | 按 `DisplayContext` 默认值 | 是否抑制 R 牌大范围蓝青外发光扩散 |
| `OPT_IS_STACKED_BOTTOM` | `&"is_stacked_bottom"` | `bool` | `false` | 叠放底层卡牌标识（`true` 时阴影归 0，消除叠牌粗边） |
| `OPT_MOUSE_PASSTHROUGH` | `&"mouse_passthrough"` | `bool` | 按 `DisplayContext` 默认值 | 是否递归设置根节点及全子树 `mouse_filter = MOUSE_FILTER_IGNORE` |
| `OPT_SIZE_PRESET` | `&"size_preset"` | `SizePreset` | 按 `DisplayContext` 默认值 | 尺寸规格（`NORMAL` / `COMPACT` / `CUSTOM`） |
| `OPT_CUSTOM_SIZE` | `&"custom_size"` | `Vector2` | `ThemeStyles.CARD_SIZE_NORMAL` | 当 `size_preset == SizePreset.CUSTOM` 时生效的目标尺寸 |
| `OPT_SCALE` | `&"scale"` | `Vector2` | `Vector2.ONE` | 实例化后施加的缩放比例（同步调整 `pivot_offset = size * 0.5`） |
| `OPT_TOOLTIP_HOST` | `&"tooltip_host"` | `Control` | `null` | 宿主交互壳控件（如 `Button` / `CardSlot`），自动透传卡牌完整 `tooltip_text` |

### 3.3 `DisplayContext` 默认配置矩阵

| `DisplayContext` | `is_interactive` | `suppress_aura_glow` | `is_stacked_bottom` | `mouse_passthrough` | `size_preset` | `scale` |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| `INTERACTIVE_HAND` | `true` | `false` | `false` | `false`（根 `STOP`，子节点 `IGNORE`） | `NORMAL` | `Vector2.ONE` |
| `FIELD_SLOT` | `false` | `false` | `false` | `true`（递归 `IGNORE`） | `NORMAL` | `Vector2.ONE` |
| `RIVER_SLOT` | `false` | `false` | `false` | `true`（递归 `IGNORE`） | `NORMAL` | `Vector2.ONE` |
| `REWARD_STACK` | `false` | `true` | `false`（可由 `OPT_IS_STACKED_BOTTOM` 覆盖） | `true`（递归 `IGNORE`） | `NORMAL` | `Vector2.ONE` |
| `DIALOG_PREVIEW` | `false` | `true` | `false` | `true`（递归 `IGNORE`） | `NORMAL` | `Vector2.ONE` |
| `TOOLTIP_MINI` | `false` | `true` | `false` | `true`（递归 `IGNORE`） | `COMPACT` | `Vector2.ONE` |

> **关键设计说明（交互穿透与光晕一致性）**：
> - `FIELD_SLOT` 与 `RIVER_SLOT` 采用 `mouse_passthrough = true`：确保玩家在**米诺陶置换场地卡**或**克拉肯从河流捞牌**时，鼠标点击落在卡面上能无阻穿透到外层 `CardSlot`，同时保留 `CardSlot` 对卡牌的 `is_interactive = false` 禁用；至于 R 牌在普通场地/河流单槽中是否抑制光晕，默认 `false` 保持与现有 `CardSlot` 仅对 `is_special_reward_slot` 抑光的一致性（零视觉突变）。
> - `REWARD_STACK` 底层牌只需传入 `{CardViewFactory.OPT_IS_STACKED_BOTTOM: true}`，即可与 Bug #93 规范完全一致地将阴影归零。

### 3.4 公共静态方法签名契约

```gdscript
## 1. 核心工厂方法：依据 CardInstance 与 DisplayContext 实例化并配置标准卡牌视图
## 若 card == null 或 card.definition == null，返回 null 并输出 push_warning，不崩溃。
static func create_card_view(
	card: CardInstance,
	context: DisplayContext = DisplayContext.INTERACTIVE_HAND,
	options: Dictionary = {}
) -> Control

## 2. 快捷方法：创建可交互手牌视图（等价于 context = INTERACTIVE_HAND）
static func create_interactive_card(
	card: CardInstance,
	options: Dictionary = {}
) -> Control

## 3. 快捷方法：创建纯展示态卡牌视图（等价于 context = DIALOG_PREVIEW）
static func create_display_card(
	card: CardInstance,
	options: Dictionary = {}
) -> Control

## 4. 对已有卡牌视图实例（如入槽复用节点）统一应用 DisplayContext 与覆盖选项
static func configure_card_view(
	card_view: Control,
	context: DisplayContext,
	options: Dictionary = {}
) -> void

## 5. 提取任意标准卡牌视图的完整可读 Tooltip 文本（兼容 NumberCardView 与 AbilityCardView）
static func extract_tooltip_text(card_view: Control) -> String

## 6. 递归设置节点树鼠标穿透（mouse_filter = MOUSE_FILTER_IGNORE）或恢复根交互
static func set_mouse_passthrough_recursive(node: Node, passthrough: bool) -> void

## 7. 查询某上下文合成后的最终配置字典（供单元测试与调试断言）
static func resolve_options(context: DisplayContext, options: Dictionary = {}) -> Dictionary
```

### 3.5 消除 `_ready()` 时序覆写竞态的闭环机制

为彻底根治“实例化后、入树前配置属性，入树触发 `_ready()` 后被覆盖”的隐患，采用**双重保障机制**：

1. **工厂层生命周期兜底（`CardViewFactory.configure_card_view`）**：
   - 立即应用一次全量配置（设置 `is_interactive`、`suppress_aura_glow`、尺寸、缩放、鼠标穿透、`tooltip_host` 透传）；
   - 检测 `if not card_view.is_node_ready():` 时，自动通过 `card_view.ready.connect(..., Object.CONNECT_ONE_SHOT)` 注册一次性回调，在 `_ready()` 执行完毕后立即重新应用目标配置与尺寸/缩放/Tooltip 透传（使用强绑定或弱引用判空 `is_instance_valid` 防止野指针）。
2. **视图组件 `_ready()` 防守保护（`NumberCardView.gd` & `AbilityCardView.gd`）**：
   - 在 `NumberCardView._ready()` 与 `AbilityCardView._ready()` 中：
     - 仅当 `custom_minimum_size == Vector2.ZERO` 时才回填 `ThemeStyles.CARD_SIZE_NORMAL`，避免覆写工厂预设置的 `COMPACT` / `CUSTOM` 尺寸；
     - 仅当 `is_interactive == true` 时才执行 `mouse_filter = Control.MOUSE_FILTER_STOP` 与 `mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND`；若外部在入树前已设为 `is_interactive = false`，则尊重外部设置且将光标设为 `CURSOR_ARROW`；
   - `AbilityCardView.gd` 补齐：
     - `var suppress_aura_glow: bool = false`
     - `var is_stacked_bottom: bool = false`
     - `func set_suppress_aura_glow(suppress: bool, p_is_bottom: bool = false) -> void`（更新样式并重绘，当 `is_stacked_bottom` 时阴影归 0，当 `suppress_aura_glow` 时收紧阴影）。

---

## 4. 卡牌类型分发映射表

`CardViewFactory.create_card_view()` 严格依据 `card.definition.card_type` 及运行时属性执行确定性分发，**覆盖全部 7 种 `CardDefinition.CardType` 枚举及边界态**：

| 序号 | 卡牌业务类型 | `CardDefinition` / `CardInstance` 判定条件 | 分发预制体 | 初始化路径与关键字段 | 视觉呈现要点 |
| :---: | :--- | :--- | :--- | :--- | :--- |
| **1** | **普通数字牌**（含专家紫星 1/5/9） | `card_type == CardType.NUMBER`（且非 R 牌） | `NumberCardView.tscn` | `nv.setup_from_instance(card)` | 羊皮纸底 + 主花色几何符号 + 中心数字；单色不可旋转 |
| **2** | **双色牌** | `card_type == CardType.DUAL_COLOR` | `NumberCardView.tscn` | `nv.setup_from_instance(card)` | 羊皮纸底 + 右上角副色对角三角切块与金线 + 主副双色角标（支持手牌旋转） |
| **3** | **万能神鹿 R 牌** | `card_type == CardType.RARE` 或 `card.is_rare_wild()`（且 `card_type != CardType.ABILITY`） | `NumberCardView.tscn` | `nv.setup_from_instance(card)`（`is_rare_wild = true`） | 深邃星夜黑晶底 + 极光冰青/幻彩紫双边框 + 中心 `"R"` / 角标 `"✦"` |
| **4** | **营地奖励卡** | `card_type == CardType.CAMP_REWARD` | `NumberCardView.tscn` | `nv.setup_from_instance(card)`（`is_camp_reward = true`） | 中心/四角 `"⛺"` + 翠绿 `"营地"` 角标 + 营地法则 Tooltip |
| **5** | **永恒者能力卡 / 通用能力卡** | `card_type == CardType.ABILITY`（含在场留存的 `ABILITY_MINOTAUR`） | `AbilityCardView.tscn` | `av.setup_from_instance(card)` | 浅金紫调纸底 + 金色边框 + 查表获取的专属中文标题、大图标徽标与效果说明 |
| **6** | **永恒者技能数字牌（Fallback）** | `card_type == CardType.ETERNAL_SKILL` | `NumberCardView.tscn` | `nv.setup_from_instance(card)` | 按其 `number_value` 与 `primary_color` 渲染为标准数字卡（若 `number_value <= 0` 兜底显示 `1` 或按配置） |
| **7** | **河流底层游戏结束卡** | `card_type == CardType.GAME_OVER_CARD` | `AbilityCardView.tscn` | `av.setup(card.instance_id, "游戏结束", "💀", def.description != "" ? def.description : "摸到此牌全队立即判负！")` | 防止在测试/图鉴/异常检视时被当成普通数字牌显示白字 `"0"`，明确渲染为 `"💀 游戏结束"` 警示卡面 |
| **8** | **空值/脏数据保护** | `card == null` 或 `card.definition == null` | 返回 `null` | `push_warning("[CardViewFactory] ...")` | 安全返回 `null`，调用方判空跳过，绝不抛出空指针异常 |

> **米诺陶留场说明**：`ABILITY_MINOTAUR` 在手牌、弃牌区（漩涡）与场地置换留场时，`definition.card_type` 均为 `CardType.ABILITY`，工厂统一分发至 `AbilityCardView.tscn`，并在其描述与 Tooltip 中明确写明 `“米诺陶留场视为万能神鹿 R 牌”`，与既有 `test_rare_wild_card_rendering.gd` 和规则清晰度保持一致。

---

## 5. 全量永恒者能力卡名称与图标映射规范

经逐一核对 `docs/official_rules/Official_Rulebook_Master_Transcription.md`、`scripts/core/models/EternalDatabase.gd`、`scripts/core/engine/GameEngine.gd`（`ETERNAL_DECK_SPECS` 与 fallback 生成规则）、`scenes/cards/EternalCardView.gd`（`get_totem_icon()`）以及 Bug #100 既有自动化测试，确定全量能力卡映射字典 `AbilityCardView.ABILITY_DISPLAY_CONFIG`。

### 5.1 全 12 位永恒者及兼容条目对照表

| 编号 | 永恒者 | `ability_id` | 能力卡中文标题 (`title`) | 视觉图标 (`symbol`) | 默认能力说明 (`desc`，若 `def.description` 非空优先取 `def.description`) | 母本/数据溯源 |
| :---: | :--- | :--- | :--- | :---: | :--- | :--- |
| **A-1** | 凤凰 (`ET_PHOENIX`) | `&"ABILITY_PHOENIX"` | **不死火鸟之羽** | `🔥` | 在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星（非关卡 A 打入弃牌区获 1 星）。 | `EternalDatabase.gd:101-103` & `EternalCardView:107` |
| **A-2** | 美人鱼 (`ET_MERMAID`) | `&"ABILITY_MERMAID"` | **海妖潮汐之泪** | `🧜` | 在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星（非关卡 A 打入弃牌区获 1 星）。 | `EternalDatabase.gd:134-136` & `EternalCardView:108` |
| **A-3** | 国王 (`ET_KING`) | `&"ABILITY_KING"` | **先王统御王权** | `👑` | 在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星（非关卡 A 打入弃牌区获 1 星）。 | `EternalDatabase.gd:167-169` & `EternalCardView:109` |
| **A-4** | 妖精 (`ET_FAIRY`) | `&"ABILITY_FAIRY"` | **妖精幻境之尘** | `🧚` | 在关卡 A 打出至关卡区，集齐 3 张 A 组能力卡立即获 1 星（非关卡 A 打入弃牌区获 1 星）。 | `EternalDatabase.gd:200-202` & `EternalCardView:110` |
| **B-1** | 幽灵 (`ET_GHOST`) | `&"ABILITY_GHOST"` | **摄魂洞察** | `👻` | 揭示所有玩家手牌并允许讨论；单人模式下每个魔像从各自牌库免费抽 1 张牌。 | `EternalDatabase.gd:236-238` & `EternalCardView:111` |
| **B-2** | 骷髅 (`ET_SKELETON`) | `&"ABILITY_SKELETON"` | **亡者复苏之骨** | `💀` | 恢复 1 个已消耗的心心（将 1 个消耗的心心恢复为可用状态）。 | `EternalDatabase.gd:269-271` & `EternalCardView:112` |
| **B-3** | 女巫 (`ET_WITCH`) | `&"ABILITY_WITCH"` | **炼金秘药之釜** | `🧙` | 不使用任何手牌，免费合成任意 1 个宝石并供奉解咒（配方 8 除外）。 | `EternalDatabase.gd:302-304` & `EternalCardView:113` |
| **B-4** | 吸血鬼 (`ET_VAMPIRE`) | *无 (`&""`)* | *（无专属能力卡）* | *—* | 吸血鬼无专属能力卡，其 8 张牌库包含 2 张万能神鹿 R 牌（分发至 `NumberCardView`）。 | `Official_Rulebook` & `EternalDatabase.gd:335-337` |
| **C-1** | 美杜莎 (`ET_MEDUSA`) | `&"ABILITY_MEDUSA"` | **石化之眸** | `🐍` | 从弃牌旋涡中将任意 1 张稀有卡 (R 牌) 放回生命之河奖励区。 | `EternalDatabase.gd:371-373` & `EternalCardView:115` |
| **C-2** | 米诺陶 (`ET_MINOTAUR`) | `&"ABILITY_MINOTAUR"` | **蛮牛撼地置换** | `🐂` | 将此卡与场上任意已有数字卡置换，原卡回手，米诺陶留场视为万能神鹿 R 牌（禁换营地卡）。 | `EternalDatabase.gd:404-406` & `EternalCardView:116` |
| **C-3** | 克拉肯 (`ET_KRAKEN`) | `&"ABILITY_KRAKEN"` | **深渊巨触捞取** | `🐙` | 从生命之河中将任意 2 张卡牌拿入手牌。 | `EternalDatabase.gd:437-439` & `EternalCardView:117` |
| **C-4** | 木乃伊 (`ET_MUMMY`) | `&"ABILITY_MUMMY"` | **法老亡魂引渡** | `🧟` | 从任意玩家牌库连续抽取 3 张卡牌加入当前手牌。 | `EternalDatabase.gd:470-472` & `EternalCardView:118` |
| **兼容** | 测试/通用回心能力卡 | `&"ABILITY_REFRESH_HEART"` | **涌潮之泉** | `♥` | 打出时恢复 1 颗已消耗的心心 | 既有 `AbilityCardView.gd:40` & Bug #100 测试强依赖，**必须保留** |
| **兜底** | 未知或自定义能力卡 | 其他非空/空 `ability_id` | **秘技卡** | `★` | 优先取 `def.description`，若为空则显示 `"稀有奥术加护"` | 兼容 `test_qa_bug_100` (`ABILITY_MEDUSA_RECOVER`) 等通用能力卡 |

### 5.2 `AbilityCardView.gd` 补齐规范
1. **Fallback ID 规范化**：`GameEngine.gd:470` 在极少数 fallback 分支会构造 `ABILITY_ET_<NAME>`（如 `&"ABILITY_ET_PHOENIX"`）。`setup_from_instance()` 查表前先将 `ABILITY_ET_` 规范化为 `ABILITY_`（`String(def.ability_id).replace("ABILITY_ET_", "ABILITY_")`），确保不会命中默认兜底。
2. **`ability_desc` 取值优先级**：`def.description` 非空时优先使用 `def.description`（既能完整展示 `GameEngine` 注入文案，又兼容测试自定义描述）；仅当 `def.description == ""` 时使用表内默认说明。
3. **自动更新 `tooltip_text`**：在 `AbilityCardView._update_view()` 末尾同步设置：
   ```gdscript
   tooltip_text = "【%s】\n%s" % [ability_title, ability_desc]
   ```
   使能力卡在手牌、场地、河流及任何弹窗中均自带语义完整的 Tooltip。
4. **标题/图标防挤压**：检查 `AbilityCardView.tscn` 现有尺寸（`110 x 154`，`TitleLabel` 字号 `14`），最长中文标题为 6 个汉字（如 `"不死火鸟之羽"`、`14px * 6 = 84px < 98px` 可用净宽），如遇到超过 6 字标题可设置 `clip_text = false` 与 `text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS` 或保持 6 字内定本标题，确保无截断、无溢框。

---

## 6. 全工程调用方迁移清单

### 6.1 必须迁移接入点

| 序号 | 调用方文件 | 现有位置与现状逻辑 | 迁移改造方案 | 向后兼容与零退化保障 |
| :---: | :--- | :--- | :--- | :--- |
| **1** | `scenes/board/BoardView.gd` | 第 9-10 行预加载 `PREFAB_NUMBER_CARD` / `PREFAB_ABILITY_CARD`；<br>第 523-537 行定义 `create_card_view_for_instance()` 与 `_create_card_view()`；<br>第 491 行 `_refresh_field()` 调用 `create_card_view_for_instance()` | 1. 移除 `PREFAB_NUMBER_CARD`、`PREFAB_ABILITY_CARD` 重复 `preload`；<br>2. `_refresh_field()` 第 491 行直接调用 `CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.FIELD_SLOT)`；<br>3. 保留公共门面 `create_card_view_for_instance(card)` 与 `_create_card_view(card)`，内部统一委托 `CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.INTERACTIVE_HAND)` | 100% 兼容外部既有测试（如 `test_rare_wild_card_rendering.gd` 直接调用 `board_view.create_card_view_for_instance()`） |
| **2** | `scenes/board/presenters/BoardHandPresenter.gd` | 第 92 行（多人模式手牌）与第 135 行（单人魔像托盘）调用 `view.create_card_view_for_instance(card)` | 改为直接调用 `CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.INTERACTIVE_HAND)` | 保持 `card_clicked` 信号绑定、悬浮上浮与拖拽完全不变 |
| **3** | `scenes/board/presenters/BoardRiverPresenter.gd` | 第 36 行（河流 Slot 0~4）与第 110-115 行（Slot 5 叠放 R 牌）调用 `view.create_card_view_for_instance(card)` 并手写 `is_interactive = false`、`mouse_filter = MOUSE_FILTER_IGNORE` | 1. 第 36 行改为 `CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.RIVER_SLOT)`；<br>2. 第 110 行循环内改为传入 `{CardViewFactory.OPT_IS_STACKED_BOTTOM: i < display_cards.size() - 1}` 调用 `CardViewFactory.create_card_view(card, CardViewFactory.DisplayContext.REWARD_STACK, ...)`，移除手写 `is_interactive` / `mouse_filter` 冗余赋值 | 保持 Slot 5 悬停扇形展开与 Bug #93 零刺眼光晕完全一致 |
| **4** | `scenes/components/CardSlot.gd` | 第 148-153 行 `set_card_view()` 与第 191-197 行 `set_stacked_card_views()` 手写设置 `is_interactive`、递归 `MOUSE_FILTER_IGNORE` 与 `_adjust_card_style_in_reward_slot` | 1. 入槽后统一调用 `CardViewFactory.configure_card_view(card_view, CardViewFactory.DisplayContext.REWARD_STACK if is_special_reward_slot else (CardViewFactory.DisplayContext.RIVER_SLOT if is_river else CardViewFactory.DisplayContext.FIELD_SLOT), {CardViewFactory.OPT_IS_STACKED_BOTTOM: is_bottom, CardViewFactory.OPT_TOOLTIP_HOST: self})`；<br>2. `clear_card_view()` 同步重置 `self.tooltip_text = ""`（避免清行后卡槽残留旧牌 Tooltip） | 保留 `CardSlot` 原有 `StyleBoxFlat` 阴影收紧逻辑与落槽动画，Bug #77 / #93 断言 100% 通过 |
| **5** | `scenes/ui/VortexInspectDialog.gd` | 第 9-10 行重复 `preload`；<br>第 240-290 行 `_instantiate_standard_card_view()`、`_configure_display_card_view()`、`_set_mouse_filter_ignore_recursive()` | 删除上述重复预加载与 3 个私有辅助方法；第 240 行直接替换为：<br>`var card_view := CardViewFactory.create_card_view(c, CardViewFactory.DisplayContext.DIALOG_PREVIEW, {CardViewFactory.OPT_TOOLTIP_HOST: btn})` | 完美保留入树前/后鼠标穿透、抑光与 `outer_btn.tooltip_text` 透传，Bug #100 UI/QA 测试全量通过 |

### 6.2 全项目其余子界面排查结论（Scope 边界）
经全量检索 `scenes/` 目录：
- **`EternalCardView.tscn/.gd` 与 `RevivalAreaView.gd`**：承载 12 位永恒者神像本体（图腾、2x4 专属牌库点阵、动态诅咒徽章），已由 Task #102（`PRD_102`）独立治理，**不属于**手牌/场地/河流/弃牌区卡牌视图工厂范围（Out of Scope）。
- **`RuleHandbookDialog.gd`、`StageDetailsPanel.gd`、`GameOverDialog.gd`、`PauseDialog.gd`**：当前均无卡牌实例视图渲染需求，无需本次改动；后续新弹窗若需展示示例卡牌，须直接调用 `CardViewFactory.create_display_card()`。

---

## 7. 验收标准 (Acceptance Criteria)

本任务需全部满足以下 **5 项可测验收标准**（由 `ui_dev_agent` 编写单测、`qa_agent` 独立黑盒回归验证）：

1. **【AC-1：工厂全类型分发正确性与空值防御】**：
   - 调用 `CardViewFactory.create_card_view()` 分别传入 `NUMBER`、`DUAL_COLOR`、`RARE`、`CAMP_REWARD`、`ETERNAL_SKILL`、`ABILITY`、`GAME_OVER_CARD` 共 7 类 `CardInstance`：
     - 前 4 类与 `ETERNAL_SKILL` 均返回 `NumberCardView` 且属性（数值/主副色/`is_rare_wild`/`is_camp_reward`）100% 准确；
     - `ABILITY` 与 `GAME_OVER_CARD` 均返回 `AbilityCardView` 且绝不出现占位白字 `"0"`；
     - 传入 `null` 或 `definition == null` 的脏数据时安全返回 `null`，无脚本异常。
2. **【AC-2：全量 11 张永恒者能力卡 + 兼容卡映射零缺漏】**：
   - 依次对 `ABILITY_PHOENIX`、`ABILITY_MERMAID`、`ABILITY_KING`、`ABILITY_FAIRY`、`ABILITY_GHOST`、`ABILITY_SKELETON`、`ABILITY_WITCH`、`ABILITY_MEDUSA`、`ABILITY_MINOTAUR`、`ABILITY_KRAKEN`、`ABILITY_MUMMY` 及兼容 `ABILITY_REFRESH_HEART`、fallback `ABILITY_ET_PHOENIX` 调用 `CardViewFactory.create_card_view()`：
     - 返回的 `AbilityCardView` 均命中各自专属中文 `title_label.text` 与对应图腾 `icon_label.text`（如 `🔥`、`🧜`、`👑`、`🧚`、`👻`、`💀`、`🧙`、`🐍`、`🐂`、`🐙`、`🧟`、`♥`），绝不退化为通用 `"秘技卡"` / `"★"`；
     - `tooltip_text` 均包含能力标题与非空效果描述。
3. **【AC-3：展示态防穿透、抑光与 `_ready()` 免疫】**：
   - 以 `DisplayContext.DIALOG_PREVIEW`、`REWARD_STACK`、`FIELD_SLOT`、`RIVER_SLOT` 创建卡牌并挂载进 `SceneTree`（完整触发 `_ready()`）：
     - 断言 `card_view.is_interactive == false`；
     - 断言卡牌根节点及递归全部子孙 `Control` 节点的 `mouse_filter` 均严格等于 `Control.MOUSE_FILTER_IGNORE`；
     - 在 `DIALOG_PREVIEW` 与 `REWARD_STACK` 下，`R 牌` 的 `suppress_aura_glow == true`，且传入 `OPT_TOOLTIP_HOST: btn` 时宿主 `btn.tooltip_text` 在 `_ready()` 后仍完整透传；
     - 在 `INTERACTIVE_HAND` 下，根节点 `mouse_filter == Control.MOUSE_FILTER_STOP` 且 `is_interactive == true`。
4. **【AC-4：尺寸规格枚举与缩放生效】**：
   - 传入 `DisplayContext.TOOLTIP_MINI`（默认 `SizePreset.COMPACT`）或显式传入 `{OPT_SIZE_PRESET: SizePreset.CUSTOM, OPT_CUSTOM_SIZE: Vector2(96, 134), OPT_SCALE: Vector2(0.9, 0.9)}` 并入树触发 `_ready()`：
     - `_ready()` 完成后 `custom_minimum_size` 与 `size` 仍严格保持目标规格（不被 `_ready()` 重置回 `CARD_SIZE_NORMAL`），`scale` 等于设定值，`pivot_offset == size * 0.5`。
5. **【AC-5：调用方迁移零视觉退化与全量自动化回归 PASS】**：
   - `BoardView.gd` 与 `VortexInspectDialog.gd` 不再各自重复 `preload` 卡牌预制体（仅通过 `CardViewFactory` 实例化）；
   - `BoardView.create_card_view_for_instance()` 向后兼容门面保留可用；
   - 全量自动化测试套件（`--suite=core`、`--suite=ui`、`--suite=bugfix`、`--suite=qa`，尤其含 `test_bug_100_vortex_card_views.gd`、`test_qa_bug_100_vortex_card_views.gd`、`test_rare_wild_card_rendering.gd`、`test_river_slots_and_stacking.gd`）**100% PASS**。

---

## 8. 派单与 Admin 免验评估建议

- **建议开发派单**：全量由 **`ui_dev_agent`** 独立实施（修改范围严格限于 `scripts/presentation/CardViewFactory.gd`、`scenes/cards/`、`scenes/board/`、`scenes/components/CardSlot.gd`、`scenes/ui/VortexInspectDialog.gd` 及 `tests/ui/`，不触碰 `scripts/core/` 核心规则）。
- **Admin 验收评估**：
  - 本任务（#101）属于**纯表现层公共工厂重构与静态能力卡名称/图标字典补齐**，不改变任何桌游规则、核心数值、交互流程与既有 UI 视觉风格（各场景外观与 Bug #93 / #100 定本保持 100% 一致）；
  - 依据 `AGENTS.md` 第四节规范，**建议 Coordinator 审核本 PRD 后为 Task #101 挂载 `ADMIN-无需验收` 标签**，待 `ui_dev_agent` 完成并经 `qa_agent` 全量自动化测试与专项单测 `QA-PASS` 后，由 Coordinator 直接合入 `master` 并归档完成。
