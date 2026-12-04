# PRD #110：表现层 Theme / 语义色与文案 `tr()` 抽离技术设计规范

> **任务编号**：Vikunja Task `#110`（`[重构] 表现层 Theme/语义色与文案 tr() 抽离`，`PRIORITY-P1-高` / `TYPE-优化`）  
> **文档状态**：技术设计定稿（当前保持在 `02 分析设计`，待 Coordinator 拆单准入 `03 开发`）  
> **设计负责人**：`designer_agent`（产品与规则设计专家）  
> **面向对象**：`coordinator_agent`、`ui_dev_agent`、`core_dev_agent`、`qa_agent`  
> **架构依据**：[Architecture_Review_Godot_Best_Practices.md](file:///e:/GameStudyProject/EternalDecks/docs/coordinator/Architecture_Review_Godot_Best_Practices.md)（第三章 `P1-4` 节、第五章验收目标）  
> **关联并行重构单**：`#104`（`BoardView` 瘦身与 Presenter 统一）、`#105`（已合入 Core 数据资源化）、`#108`（`InputStateMachine` 状态对象化）  
> **规则母本影响**：纯表现层样式与文本基础设施重构，**零核心玩法规则改动、零数值调整**

---

## 1. 现状盘点与量化扫描基线

经全仓静态扫描 `scenes/`、`scripts/presentation/`、`scripts/interaction/`、`scripts/core/`、`assets/`、`project.godot` 及 `tests/`（2026-11-30 实测），当前现状如下：

### 1.1 硬编码视觉样式与中文文案量化统计

| 扫描目录 | `Color(` 字面量 | `font_size` 覆写 | 圆角 (`corner_radius`) | 中文字符串字面量 | 核心问题 |
| :--- | :---: | :---: | :---: | :---: | :--- |
| `scenes/` (`.gd` + `.tscn`) | **587 处** | **496 处** | **84 处** | **630 处** | 全仓 `.tscn` 中 `theme =` 引用为 **0 处**；字号散落 **20 种离散像素值**（`8, 9, 10, 11, 12, 13, 14, 15, 16, 18, 20, 22, 24, 26, 28, 32, 34, 42, 46, 54`）；圆角散落 `2/4/6/8/10/12/14/30/32` |
| `scripts/presentation/` | **65 处** | **2 处** | **9 处** | **36 处** | `ThemeStyles.gd` 已存在（248 行，被全仓引用 162 次），但自身内部仍有硬编码 `Color(`，且缺少通用语义色、字号阶梯、圆角阶梯及阵营/Tooltip 映射；`SettlementContext.gd`（24 处）与 `CardViewFactory.gd`（6 处）含中文拼接 |
| `scripts/interaction/` | 0 处 | 0 处 | 0 处 | **99 处** | 全部集中于 `InputStateMachine.gd` 的交互提示与错误反馈 |
| `scripts/core/` | **49 处** | 0 处 | 0 处 | **311 处** | `TooltipData.gd`（41 处 `Color(` / 90 处中文）、`EternalDatabase.gd`（3 处 `COLOR_GROUP_*` / 24 处中文）、`TerrainDefinition.gd`（5 处默认 `Color(`）；其余中文多为 `RuleEngine`/`PlacementValidator`/`TerrainRule`/`CurseFilter` 校验报错 |

### 1.2 高频硬编码热点文件 Top 15（`scenes/`）

| 文件路径 | `Color(` | `font_size` | 中文文案 | 归属阶段（防冲突切割） |
| :--- | :---: | :---: | :---: | :--- |
| `scenes/board/BoardView.gd` | 37 | 2 | 79 | **Phase 2（让路 `#104`）** |
| `scenes/board/BoardView.tscn` | 30 | 68 | 29 | **Phase 2（让路 `#104`）** |
| `scenes/board/presenters/BoardTerrainPresenter.gd` (+其余 4 个 Presenter) | 49 | 8 | 49 | **Phase 2（让路 `#104`）** |
| `scenes/cards/EternalCardView.gd` + `.tscn` | 72 | 44 | 31 | **Phase 1** |
| `scenes/components/TerrainCardSlot.gd` | 34 | 12 | 52 | **Phase 1**（兼对接 `#105` `TerrainDatabase`） |
| `scenes/ui/StageBriefingDialog.gd` + `.tscn` | 43 | 60 | 70 | **Phase 1** |
| `scenes/ui/GameOverDialog.gd` + `.tscn` | 33 | 32 | 65 | **Phase 1** |
| `scenes/ui/UniversalHoverTooltip.gd` | 26 | 40 | 31 | **Phase 1** |
| `scenes/stages/StageCard.gd` + `.tscn` | 31 | 16 | 20 | **Phase 1** |
| `scenes/board/RevivalAreaView.gd` + `.tscn` | 30 | 26 | 23 | **Phase 1** |
| `scenes/ui/DifficultyDialog.gd` | 19 | 20 | 27 | **Phase 1** |
| `scenes/ui/StageDetailsPanel.gd` | 10 | 20 | 23 | **Phase 1** |
| `scenes/components/PlayerSeatPanel.gd` + `.tscn` | 22 | 10 | 17 | **Phase 1** |
| `scenes/components/ResourceToken.gd` | 24 | 2 | 6 | **Phase 1** |
| `scenes/cards/AbilityCardView.gd` + `.tscn` / `NumberCardView.gd` + `.tscn` | 20 | 18 | 38 | **Phase 1** |

### 1.3 `project.godot` 缺失项
- `[display]` 下当前仅有 `viewport_width=1920`、`viewport_height=1080`、`stretch/mode="canvas_items"`，**缺少 `window/stretch/aspect="keep"`**。
- 缺少 `[gui] theme/custom` 全局主题挂载，且 `assets/theme/`、`assets/localization/` 目录尚未建立。
- 缺少 `[internationalization]` 语言与翻译表配置。

---

## 2. 并行重构边界与文件隔离铁律（防冲突设计）

为避免 `#110` 与在途任务 `#104`、`#108` 发生 Git 合并冲突，严格划分两阶段物理边界：

| 并行任务 | 冲突高危文件（`#110` Phase 1 禁碰区） | `#110` 协同处理方式 |
| :--- | :--- | :--- |
| **#104**<br>`BoardView 瘦身与 Presenter 契约统一` | `scenes/board/BoardView.gd`<br>`scenes/board/BoardView.tscn`<br>`scenes/board/presenters/*.gd` | 1. **Phase 1 严禁修改上述文件**；<br>2. `#104` 新增的 4 个 Presenter 与重构后的 `BoardView` 已遵循引用 `ThemeStyles`；<br>3. 待 `#104` 合入 `master` 后，由 `#110` **Phase 2** 对拆分后的精简 `BoardView` 与 9 个 Presenter 统一完成语义色、字号 Token 与 `tr()` 收口。 |
| **#108**<br>`InputStateMachine 状态对象化` | `scripts/interaction/InputStateMachine.gd`<br>`scripts/interaction/states/*.gd` | 1. **Phase 1 严禁修改 `InputStateMachine.gd`**；<br>2. `#110` Phase 1 先在 `ui_strings.csv` 与 `LocalizationKeys.gd` 中预定义 `UI_SM_*` 键值；<br>3. 待 `#108` 合入 `master` 后，在 `#110` **Phase 2** 对 `scripts/interaction/states/*.gd` 统一替换为 `tr(LocalizationKeys.SM_*)`。 |
| **#105**<br>`数据驱动 (.tres)` | `data/**/*.tres`、`EternalDatabase.gd` 公共 API、`TerrainDefinition.gd` | 1. `TerrainCardSlot.gd` 在 `#110` Phase 1 迁出静态视觉字典时，直接改为调用已合入的 `TerrainDatabase.get_visual_config()`（或 `TerrainDefinition`）；<br>2. 不删改 `#105` 已落盘的 `.tres` 与既有测试用例依赖的兼容方法。 |

---

## 3. 全局 `Theme`（`.tres`）与语义色 Token 体系设计

### 3.1 资产结构与工程挂载

1. **新建全局主题资源**：`res://assets/theme/main.tres`（`Theme` 类型）。
2. **修改 `project.godot`**：
   ```ini
   [display]
   window/size/viewport_width=1920
   window/size/viewport_height=1080
   window/stretch/mode="canvas_items"
   window/stretch/aspect="keep"

   [gui]
   theme/custom="res://assets/theme/main.tres"
   ```
3. **全局基础样式注入（`main.tres` 覆盖标准控件默认外观）**：
   - `default_font_size`：`14`
   - `Label`：`colors/font_color = Color("#ECE8E1")`，`font_sizes/font_size = 14`
   - `RichTextLabel`：`colors/default_color = Color("#ECE8E1")`，`colors/font_shadow_color = Color(0, 0, 0, 0.5)`，`font_sizes/normal_font_size = 14`
   - `Button`：注入 `normal / hover / pressed / disabled / focus` 五态 `StyleBoxFlat`（圆角 `6px`，内容边距 `10, 6, 10, 6`），字体色 `normal=#ECE8E1`、`hover=#FFE699`、`disabled=#808080`
   - `Panel` / `PanelContainer`：默认 `StyleBoxFlat`（背景 `#252930`，圆角 `8px`，1px 边框 `Color(0.32, 0.36, 0.44, 0.45)`）
   - `HSeparator` / `VSeparator`：`StyleBoxLine`（古金低饱和分割线 `Color(0.83, 0.69, 0.22, 0.25)`，厚度 `1px`）
   - `HScrollBar` / `VScrollBar`：6px 扁平暗金轨与胶囊滑块（对齐 `ThemeStyles.apply_gold_h_scrollbar_theme` 规范）
4. **Theme Type Variations（类型变体，替代 `.tscn` 内重复 `theme_override_*`）**：
   | 变体名 (`theme_type_variation`) | 基类 | 视觉规范 | 适用场景 |
   | :--- | :--- | :--- | :--- |
   | `PanelModal` | `PanelContainer` | 深蓝黑基底 `#0F172AF5`，圆角 `12px`，2px 古金边框 `#D4AF37` | 弹窗主框（`PauseDialog`/`GameOverDialog`/`StageBriefingDialog`） |
   | `PanelSubtle` | `PanelContainer` | 极浅石板底 `#1C1F24CC`，圆角 `8px`，1px 弱边框 `#334155` | 规则子区、信息卡片底板 |
   | `ButtonPrimary` | `Button` | 琥珀金强调边框 `#F59E0B`，高反差 hover 光晕 | 主行动按钮（开始出征/确认制作/继续） |
   | `ButtonDanger` | `Button` | 暗绯红底 `#3B1822` + 珊瑚红边框 `#EF476F` | 取消/退出/重开等破坏性操作 |
   | `LabelTitle` | `Label` | `font_size = 22`，颜色 `#F59E0B` | 弹窗大标题、场景标题 |
   | `LabelHeading` | `Label` | `font_size = 18`，颜色 `#ECE8E1` | 区块小标题 |
   | `LabelMuted` | `Label` | `font_size = 12`，颜色 `#94A3B8` | 次要注释、提示脚注 |
   | `LabelBadge` | `Label` | `font_size = 12`，颜色 `#F8FAFC` | 徽章计数、角标文字 |

### 3.2 `ThemeStyles.gd` 语义色、字号与圆角 Token 契约

全仓已有 162 处引用 `ThemeStyles`，**保留 `class_name ThemeStyles` 主类名不变（严禁重命名破坏现有代码）**，在 `scripts/presentation/ThemeStyles.gd` 内补全统一视觉 Token 表，并补充 `COLOR_TOKENS` 字典与语义查色方法（如需兼容术语 `UIThemeTokens` / `ThemeColors`，可直接在 `ThemeStyles` 内声明对应分组常量，不额外制造平行孤岛类）。

#### A. 语义色常量表（保留原有 5 花色/5 维高亮/R 牌/诅咒荧光色，新增并收敛以下 Token）

| 分组 | 常量名 | 色值 (`Color` / Hex) | 语义用途 |
| :--- | :--- | :--- | :--- |
| **背景与表面** | `COLOR_TABLE_BG` | `#1C1F24` | 桌面主背景（已存在） |
| | `COLOR_TABLE_PANEL` | `#252930` | 常规面板底色（已存在） |
| | `COLOR_SURFACE_DEEP` | `Color(0.059, 0.090, 0.165, 0.94)` | 弹窗/Tooltip 深石板蓝基底（统一 `UniversalHoverTooltip` 等） |
| | `COLOR_SURFACE_OBSIDIAN` | `Color(0.08, 0.09, 0.12, 0.96)` | 永恒者图鉴/重型面板暗黑磨砂底 |
| | `COLOR_SURFACE_OVERLAY` | `Color(0.03, 0.04, 0.06, 0.82)` | 全屏模态遮罩暗幕 |
| | `COLOR_BORDER_SUBTLE` | `Color(0.32, 0.36, 0.44, 0.45)` | 常规面板细边框 |
| | `COLOR_SEPARATOR_GOLD` | `Color(0.961, 0.620, 0.043, 0.25)` | 分割线淡金 |
| **文本层级** | `COLOR_LIGHT_TEXT` / `COLOR_TEXT_PRIMARY` | `#ECE8E1` | 主阅读白文字（保留原名并加语义别名） |
| | `COLOR_TEXT_SECONDARY` | `#94A3B8` | 副标题、统计辅助文字 |
| | `COLOR_TEXT_MUTED` | `#64748B` | 脚注、弱提示、禁用态说明 |
| | `COLOR_TEXT_DISABLED` | `#808080` | 禁用按钮文字 |
| | `COLOR_DARK_TEXT` | `#23201D` | 羊皮纸卡面深墨黑（已存在） |
| **品牌与状态** | `COLOR_GOLD_ACCENT` | `#D4AF37` | 古金常规边框与标题（已存在） |
| | `COLOR_ACCENT_AMBER` | `#F59E0B` | 高亮琥珀金（Tooltip 标题、胜利金、S 级图标） |
| | `COLOR_STATUS_SUCCESS` | `#10B981` | 胜利/解锁/就绪/正向状态 |
| | `COLOR_STATUS_INFO` | `#38BDF8` | 信息提示/选中态 |
| | `COLOR_STATUS_WARNING` | `#F59E0B` | 警告提示/待确认 |
| | `COLOR_STATUS_DANGER` | `#EF476F` | 错误/失败/非法警示（对齐 `COLOR_HIGHLIGHT_WARN`） |
| **按钮交互** | `COLOR_BTN_BG` / `COLOR_BTN_BG_HOVER` / `COLOR_BTN_BG_PRESSED` / `COLOR_BTN_BG_DISABLED` | `Color(0.18,0.21,0.26)` / `Color(0.24,0.28,0.35)` / `Color(0.14,0.16,0.20)` / `Color(0.15,0.16,0.18,0.5)` | 消除 `ThemeStyles` 自身按钮工厂内硬编码 |
| | `COLOR_BTN_BORDER` / `COLOR_BTN_BORDER_HOVER` / `COLOR_BTN_TEXT_HOVER` | `Color(0.83,0.69,0.22,0.7)` / `Color(1.0,0.82,0.4)` / `Color(1.0,0.9,0.6)` | 按钮描边与 Hover 文字金 |
| **阵营色（表现层主权）** | `COLOR_GROUP_A` / `COLOR_GROUP_B` / `COLOR_GROUP_C` | `#38BDF8` / `#C084FC` / `#FB923C` | 从 `EternalDatabase` 迁入主权；配套 `get_group_color(group_id)` |
| **卡面渐变/星轨** | `COLOR_STAR_ACTIVE` / `COLOR_STAR_EMPTY` | `#FFD700` / `Color(0.25, 0.28, 0.35, 0.6)` | 黄金星轨、评分星级 |

#### B. 字号阶梯（Font Size Scale：20 档离散值收敛为 8 档常量）

| 常量名 | 像素值 | 收敛覆盖原值 | 适用控件 |
| :--- | :---: | :--- | :--- |
| `FONT_SIZE_MICRO` | `10` | `8, 9, 10` | 迷你卡面角标、小牌组缩略图数字 |
| `FONT_SIZE_CAPTION` | `12` | `11, 12, 13` | 次要说明、牌堆计数徽章、Tooltip 脚注、辅助标签 |
| `FONT_SIZE_BODY` | `14` | `14, 15` | 全局默认正文、按钮文本、规则提示条、Tooltip 正文 |
| `FONT_SIZE_SUBTITLE` | `16` | `16` | 卡片名字、区块副标题、选项名称 |
| `FONT_SIZE_TITLE` | `18` | `18, 20` | 面板标题、区域抬头、关卡名称 |
| `FONT_SIZE_HEADING` | `22` | `22, 24, 26` | 弹窗主标题、模式选择标题 |
| `FONT_SIZE_DISPLAY` | `32` | `28, 32, 34` | 卡牌中心大数字、评级大字、状态大标 |
| `FONT_SIZE_HERO` | `44` | `42, 46, 54` | 主标题 Logo、结算特大图标 |

#### C. 圆角阶梯（Corner Radius Scale：9 档数值收敛为 5 档常量）

| 常量名 | 像素值 | 收敛覆盖原值 | 适用对象 |
| :--- | :---: | :--- | :--- |
| `RADIUS_SM` | `4` | `2, 4` | 小标签、徽章、进度槽、滚动条略调 (`3~4`) |
| `RADIUS_MD` | `6` | `6` | 标准卡牌、插槽、常规按钮 |
| `RADIUS_LG` | `8` | `8, 10` | 区域底板、Tooltip 弹窗、子面板 |
| `RADIUS_XL` | `12` | `12, 14` | 模态主弹窗、战役大地图卡片 |
| `RADIUS_PILL` | `32` | `30, 32` | 圆形徽章、环形图腾框 |

#### D. 语义令牌解析器与核心层颜色剥离方案
- 在 `ThemeStyles.gd` 中提供：
  ```gdscript
  const COLOR_TOKENS: Dictionary = {
      &"table_bg": COLOR_TABLE_BG,
      &"surface_deep": COLOR_SURFACE_DEEP,
      &"text_primary": COLOR_LIGHT_TEXT,
      &"text_secondary": COLOR_TEXT_SECONDARY,
      &"text_muted": COLOR_TEXT_MUTED,
      &"accent_gold": COLOR_GOLD_ACCENT,
      &"accent_amber": COLOR_ACCENT_AMBER,
      &"success": COLOR_STATUS_SUCCESS,
      &"info": COLOR_STATUS_INFO,
      &"warning": COLOR_STATUS_WARNING,
      &"danger": COLOR_STATUS_DANGER,
      &"group_a": COLOR_GROUP_A,
      &"group_b": COLOR_GROUP_B,
      &"group_c": COLOR_GROUP_C,
  }

  static func resolve_color(token: StringName, fallback: Color = COLOR_LIGHT_TEXT) -> Color
  static func get_group_color(group_id: StringName) -> Color
  static func make_flat_style(bg_color: Color, border_color: Color = COLOR_BORDER_SUBTLE, radius: int = RADIUS_LG, border_width: int = 1) -> StyleBoxFlat
  ```
- **核心层 `Color(` 处理原则（零破坏测试）**：
  1. **表现层严禁读取核心层颜色常量**：`EternalCardView.gd`、`RevivalAreaView.gd`、`UniversalHoverTooltip.gd` 全部改为调用 `ThemeStyles.get_group_color(...)` 与 `ThemeStyles.resolve_color(...)`，解除对 `EternalDatabase.COLOR_GROUP_*` 的直接依赖。
  2. **`TooltipData.gd` 语义化过渡**：为 `TooltipData` 增加 `header_color_token: StringName`、`tag_color_token: StringName` 与 section 的 `"color_token"` 键；`UniversalHoverTooltip` 优先按 `*_token` 调用 `ThemeStyles.resolve_color()`，缺省时回退兼容旧 `header_color` / `tag_color`。
  3. **`EternalDatabase.gd` 向后兼容保留**：因 `tests/core/test_eternal_database_spec.gd` 与 `tests/qa/test_qa_task_73_eternal_card_acceptance.gd` 直接断言 `EternalDatabase.COLOR_GROUP_*` 与 `get_group_color()`，保留其只读兼容门面（标注 `@deprecated`，禁止新增任何调用方），确保旧单测零修改 PASS。

---

## 4. `tr()` 文案抽离与本地化规范

### 4.1 翻译资产与 Locale 保障

1. **翻译源文件**：`res://assets/localization/ui_strings.csv`（UTF-8 编码，Godot 4 自动导入生成 `.translation`）。
   - 表头格式：`keys,zh_CN,en`
   - `zh_CN` 列为权威中文母本（100% 保持既有中文玩家文案）；`en` 列可先填对应英文术语/草案占位（待后续英文校对完善）。
2. **`project.godot` 配置**：
   ```ini
   [internationalization]
   locale/translations=PackedStringArray("res://assets/localization/ui_strings.zh_CN.translation", "res://assets/localization/ui_strings.en.translation")
   locale/fallback="zh_CN"
   locale/test="zh_CN"
   ```
3. **测试与运行期 Locale 确定性铁律**：
   - 在 CI 或英文操作系统下运行 `--headless` 测试时，Godot 默认系统 Locale 可能非 `zh_CN`。必须在 `Main._ready()` 与测试基座（`tests/run_all_tests.gd` / `tests/framework/test_case.gd` 初始化阶段）显式执行：
     ```gdscript
     TranslationServer.set_locale("zh_CN")
     ```
   - 确保无论任何执行环境下 `tr("UI_...")` 均确定性解析至 `zh_CN` 译文，绝不出现裸 Key 或英文回退破坏现有中文断言。

### 4.2 翻译键常量表与命名契约

新建 `res://scripts/presentation/LocalizationKeys.gd`（`class_name LocalizationKeys extends RefCounted`），集中声明 `StringName` 常量，禁止业务代码散落裸字符串 Key：

- **命名规则**：`<DOMAIN>_<MODULE>_<ELEMENT>`（全大写 ASCII 蛇形命名），CSV `keys` 列与 `LocalizationKeys` 常量名（或加 `UI_` 前缀）一一对应。
- **域划分清单**：
  - `UI_COMMON_*`：通用按钮与状态（`CONFIRM`, `CANCEL`, `BACK`, `CLOSE`, `LOCKED`, `UNLOCKED`, `TURN_FMT`, `CARDS_COUNT_FMT`）
  - `UI_TITLE_*`：标题界面与人数模态框（`TitleScreen`, `PlayerCountModal`）
  - `UI_STAGE_*`：战役选关、关卡卡面、详情面板、战备简报、难度选择（`StageSelectScreen`, `StageCard`, `StageDetailsPanel`, `StageBriefingDialog`, `DifficultyDialog`）
  - `UI_BOARD_*`：牌桌常驻文本、模式按钮、工坊配方简标、弃牌漩涡/能力槽提示（Phase 2 在 `#104` 后接入）
  - `UI_DIALOG_*`：暂停弹窗、结算界面（含 `SettlementContext`）、幽灵洞察弹窗、漩涡检视、交棒遮罩、图鉴手册
  - `UI_TOOLTIP_*`：通用 Tooltip 模板与固定前缀（动态主体仍来自 `#105` `.tres` 数据）
  - `UI_SM_*`：交互状态机 99 处操作引导与阻断反馈（Phase 1 在 CSV 与 `LocalizationKeys` 预留，Phase 2 在 `#108` 合入后接入）

### 4.3 动态拼接与 `.tscn` 处理规范

1. **`.tscn` 静态控件文本**：直接在 `.tscn` 节点 `text` 属性填写标准键名（如 `text = "UI_TITLE_SOLO_GOLEM"`），依赖 Godot 内置 `auto_translate_mode`（默认 `AUTO_TRANSLATE_MODE_INHERIT`）与 `locale/test="zh_CN"` 自动译为中文；若控件为动态文本占位符（如示例文字），则清空或设为真实 Key，禁止残留写死中文。
2. **动态拼接文案**：统一使用 `tr(LocalizationKeys.UI_DIALOG_TURNS_FMT) % ctx.turn_count` 或具名 `.format({...})`；严禁将中文硬编码后半句再用 `%` 拼接。
3. **测试关键字兼容铁律**：对于既有 `tests/ui/`、`tests/bugfix/`、`tests/qa/`、`tests/core/` 直接做 `.contains(...)` 断言的文案，**`ui_strings.csv` 中 `zh_CN` 列的译文必须完整保留对应关键子串**：
   - 例：`UI_CARD_PURIFIED_COUNT` ➔ `"已净化: %d/%d"`（`test_ui_board_redesign.gd` 断言 `.contains("已净化: 1/9")`）
   - 例：`UI_STAGE_MODE_PLAYERS_FMT` ➔ `"%d人局"`（`test_campaign_stage_selection_flow.gd` 断言 `.contains("3人局")`）
   - 例：`UI_RECIPE_4_SHORT` ➔ `"异色 3 张"`（`test_ui_flow.gd` 断言 `.contains("异色 3 张")`）
   - 例：`UI_DIALOG_VICTORY_TITLE` / `UI_DIALOG_DEFEAT_TITLE` 必须分别包含 `"胜利"` / `"失败"`。

### 4.4 明确边界：UI 表现文案 vs 核心规则与测试断言

| 类别 | 处理策略 | 原因说明 |
| :--- | :--- | :--- |
| **`scenes/**/*.tscn` & `.gd` 静态/动态 UI 文案** | **必抽 `tr()`** | 属于直接玩家可见表现文案，且不与 `#104` 冲突的文件在 Phase 1 全量抽离 |
| **`scripts/presentation/` (`SettlementContext.gd`, `CardViewFactory.gd`, `ThemeStyles.gd`)** | **必抽 `tr()`** | 表现层构造的玩家可见文本（如结算评级描述、卡牌提示词、花色中文名） |
| **`scripts/interaction/InputStateMachine.gd`** | **Phase 2 抽 `tr()`** | 预留 `UI_SM_*` Key，待 `#108` 拆分合入后统一接入，避免合并冲突 |
| **`scripts/core/` 规则校验文本 (`RuleEngine`, `PlacementValidator`, `TerrainRule`, `CurseFilter`, `GameState.game_over_reason`)** | **本次不改（保持原样）** | 1. 架构规定 `scripts/core/` 保持纯逻辑独立；2. 数十个 `--suite=core` 与 `qa/` 测试直接断言 `res.error_message.contains("严禁打出 5/6/7")` 等字符串；如需本地化应在未来独立任务中为 `ValidationResult` 引入 `error_code` 后再映射 |
| **`data/**/*.tres` 静态游戏数据文本** | **本次不改（沿用 `#105`）** | 永恒者/地形/关卡/配方的长文案已在 `#105` 外置为 `.tres` 资产 |
| **`tests/**` 测试断言与 `print()`/`push_warning()` 日志** | **严禁抽 `tr()`** | 开发调试与自动化断言元数据，不属于游戏本地化文本 |

---

## 5. 分步迁移执行计划与验收标准 (AC)

### 5.1 推荐拆分与增量执行顺序

建议 Coordinator 按以下 3 个独立工作包调度（Phase 1 与 `#104`/`#108` 完全并行无冲突）：

| 步骤 / 建议子单 | 修改范围 | 前置依赖 | 阶段验证命令 |
| :--- | :--- | :---: | :--- |
| **Step 1（#110-A）**<br>基础设施与工程配置 | `assets/theme/main.tres`、`assets/localization/ui_strings.csv`、`ThemeStyles.gd`（语义色/字号/圆角/阵营色）、`LocalizationKeys.gd`、`project.godot`（`aspect="keep"`, `theme`, `locale`）、`test_case.gd` / `Main.gd`（强制 `zh_CN`）、`TooltipData.gd`（增可选语义键）、`tests/ui/test_theme_and_localization_audit.gd` | 无 | `godot --headless --path . -s res://tests/run_all_tests.gd`（全量全绿） |
| **Step 2（#110-B）**<br>独立场景与组件迁移 | **2a**：`scenes/title/*`, `scenes/stages/*`, `DifficultyDialog`, `StageDetailsPanel`, `StageBriefingDialog`<br>**2b**：`GameOverDialog`, `PauseDialog`, `TurnHandoverOverlay`, `RuleHandbookDialog`, `VortexInspectDialog`, `GhostRevealDialog`, `UniversalHoverTooltip`, `SettlementContext`<br>**2c**：`scenes/cards/*`, `scenes/components/*`, `RevivalAreaView`, `CardViewFactory`, `CardAnimator` | Step 1 | 每批跑 `--suite=ui` + `test_qa_geometry_audit.gd`；全部完成跑全量测试 |
| **Step 3（#110-C）**<br>`BoardView` 与 `InputStateMachine` 收口 | `BoardView.gd`/`.tscn`、9 个 `scenes/board/presenters/*.gd`、`scripts/interaction/states/*.gd` | `#104`、`#108` 合入 `master` | 全量 `run_all_tests.gd` + `UIGeometryAuditor` + 实机检查 |

### 5.2 可测验收标准 (Acceptance Criteria)

1. **AC-1（工程配置与全局主题资源落盘）**：
   - `res://assets/theme/main.tres`、`res://assets/localization/ui_strings.csv`、`res://scripts/presentation/LocalizationKeys.gd` 全部存在且无导入报错；
   - `project.godot` 已正确配置 `display/window/stretch/aspect="keep"`、`gui/theme/custom="res://assets/theme/main.tres"` 与 `internationalization/locale/fallback="zh_CN"`。
2. **AC-2（硬编码颜色、字号与圆角量化收敛）**：
   - Step 2 完成后：非 `BoardView`/`presenters` 范围内的 `scenes/` 硬编码 `Color(` 下降 **≥ 80%**（仅保留动态插值/渐变/Shader 特例）；
   - Step 3 完成后：`scenes/` 全目录硬编码 `Color(` 相对基线 **587 处下降 ≥ 80%**（≤ 117 处）；
   - 新修改的 `.gd` 与 `.tscn` 严格使用 `ThemeStyles` 语义色、8 档字号常量与 5 档圆角常量（或依赖 `main.tres` 默认/变体继承）；表现层 **0 处**直接引用 `EternalDatabase.COLOR_GROUP_*`。
3. **AC-3（`tr()` 文案抽离与翻译完整性门禁）**：
   - 新增自动化测试 `res://tests/ui/test_theme_and_localization_audit.gd`（归属 `--suite=ui`）：
     1. 校验 `LocalizationKeys` 中全部常量键均存在于 `ui_strings.csv` 且 `zh_CN` 译文非空；
     2. 校验 `zh_CN` 译文保留必要的占位符（`%s`/`%d`）数量与原格式一致；
     3. 实例化核心 UI 场景（`TitleScreen`, `StageSelectScreen`, `PauseDialog`, `GameOverDialog`, `DifficultyDialog`, `StageBriefingDialog`），断言在 `zh_CN` 下关键文本不包含未翻译的 `UI_` 裸键名。
4. **AC-4（几何安全与全量测试零回归）**：
   - `tests/qa/test_qa_geometry_audit.gd`（`UIGeometryAuditor`）100% PASS（确保字号梯度的轻微归并未引发文字截断、重叠或按钮越界）；
   - 全量测试 `godot --headless --path . -s res://tests/run_all_tests.gd`（`core + ui + bugfix + qa`）100% PASS，总通过断言数不低于重构前基线。
5. **AC-5（并行隔离边界合规）**：
   - Step 1 与 Step 2 的 Git Diff 中不得出现对 `BoardView.gd`、`BoardView.tscn`、`scenes/board/presenters/*.gd` 及 `InputStateMachine.gd` 的修改。

### 5.3 `ADMIN-无需验收` 适用性评估

| 阶段 | 是否适用 `ADMIN-无需验收` | 评估依据与建议 |
| :--- | :---: | :--- |
| **Step 1（#110-A 基础设施）** | **适用** | 仅新增未挂载/等效兜底的 `.tres`、`ThemeStyles` 常量、`CSV` 与配置，无实机可见变化，QA 全绿即可申请 `ADMIN-无需验收`。 |
| **Step 2 / Step 3（全量场景迁移与 `aspect="keep"`）** | **不建议直接免验（建议实机快检）** | 1. 启用 `window/stretch/aspect="keep"` 会改变非 16:9 窗口缩放时的画幅留边行为；<br>2. 将 20 种散落字号（如 `11/13/15/20/26`）向 8 档标准阶梯归并、统一按钮/面板 `StyleBoxFlat`，可能产生肉眼可察的细微字号与留白差异。<br>**建议流程**：QA 自动化测试与 `UIGeometryAuditor` 全绿 PASS 后，由 Coordinator 移入 `05 产品验收` 请 Admin 实机快检主界面、选关、牌桌与结算弹窗的视觉一致性与缩放黑边表现（若实际改版严格做到像素等价且经 Admin 同意免验，再标 `ADMIN-无需验收`）。 |
