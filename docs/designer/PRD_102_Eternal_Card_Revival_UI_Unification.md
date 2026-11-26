# 《永恒牌》（Eternal Decks）永恒者卡牌与复苏区 UI 统一优化规范 PRD
### Eternal Card & Revival Shrine UI Unification Specification PRD
*(Task #102: 场地灰度未复苏 vs 复苏区彩色复苏、双区 UI 结构与牌库/诅咒完全统一、数字+UI 诅咒徽章发光与净化置灰、禁色诅咒精准配色、边框圆角防重叠)*

> **文档状态**：APPROVED (Ready for Development)  
> **文档版本**：v1.0.0  
> **关联任务**：Vikunja Task #102（Admin 实机体验优化）  
> **协同兼容**：[PRD_98_Gem_Purify_VFX_And_Icon.md](file:///e:/GameStudyProject/EternalDecks/docs/designer/PRD_98_Gem_Purify_VFX_And_Icon.md)（Task #98 宝石净化飞向诅咒消散动效与全局 💎 统一）  
> **设计责任人**：产品与规则设计专家 (`designer_agent`)  
> **面向对象**：主控主程 (`coordinator_agent`)、界面交互开发 (`ui_dev_agent`)、质量保证 (`qa_agent`)  
> **母本真理源**：`docs/official_rules/Official_Rulebook_Master_Transcription.md` & `scripts/core/models/EternalDatabase.gd`

---

## 一、 问题背景与 Admin 5 项核心优化要求

### 1.1 Admin 反馈原话（Vikunja Task #102）
> 1. 场地中未复苏的永恒者 icon 置为灰度，复苏区的永恒者 icon 置为彩色，意为复苏；
> 2. 两者的 UI 结构保持一致，复苏区也要显示牌库和诅咒；
> 3. 复苏区永恒者卡牌 UI 中的诅咒不要使用文字，像场地中一样，使用数字+UI 展示，诅咒生效时发光或者其他特效；宝石净化时置为灰色或被消失；
> 4. 诅咒中出现禁止某种颜色时，最好把该文字的颜色匹配，例如“蓝X”中的“蓝”就是蓝色显示；
> 5. 部分永恒者名称和代号的文字与卡牌边框圆角重叠了，请调整。

### 1.2 现状源码根因定位

| 需求项 | 现状源码位置 | 现状问题根因 |
| :---: | :--- | :--- |
| **1. 灰度 vs 彩色 Icon** | `scenes/cards/EternalCardView.gd:194-195` | 沉睡态仅用 `modulate = Color(0.68, 0.70, 0.75, 0.92)` 调暗整卡。Godot 彩色 Emoji 字形受 `modulate` 仅做乘法变暗，**并未去饱和度变为灰度**，导致场地未复苏 icon 仍显彩色，且误伤下半部牌库色块亮度。 |
| **2. 双区 UI 结构割裂** | `scenes/board/RevivalAreaView.gd:123-205`<br>`scenes/cards/EternalCardView.tscn` | 复苏区神座卡是代码硬编码的独立布局（`112x148`：标题 + 图腾 + 纯文字诅咒名 + 纯文字规则句），缺失 2x4 专属牌库点阵与紧凑诅咒槽，与场地 `EternalCardView` (`114x158`) 完全不统一。 |
| **3. 复苏区诅咒文字化与缺乏态效** | `scenes/board/RevivalAreaView.gd:336-358`<br>`scenes/cards/EternalCardView.gd:335-350` | 复苏区使用长段文字显示诅咒，既拥挤又难以秒读；缺乏“诅咒生效中发光脉动”和“净化后置灰/消散”表现；且旧版净化态仍残留 `💎✔`。 |
| **4. 禁色诅咒文字未配色** | `scenes/cards/EternalCardView.tscn:159-164`<br>`scenes/cards/EternalCardView.gd:339-342` | `CurseNumLabel` 为单色 `Label` 且硬编码红色 `Color(1, 0.4, 0.4, 1)`，导致“蓝 ❌”“绿 ❌”“黄 ❌”“紫 ❌”中的颜色字全部显示为红色，引发严重色觉认知冲突。 |
| **5. 名称/代号与圆角边框重叠** | `scenes/cards/EternalCardView.tscn:67-70`<br>`scenes/cards/EternalCardView.gd:358-366` | 外框 `corner_radius = 6`、`border_width = 2~3`，而 `Margin` 仅 `4px`；`HeaderHBox` 紧贴卡边，`NameLabel` 左上角与 `CodeBadge` 右上角直接与圆角边框弧线重叠。 |

---

## 二、 详细视觉与交互设计规范

### 2.1 需求 1：灰度未复苏 vs 彩色复苏 Icon 渲染机制

1. **专用去饱和度灰度着色器（精准作用于图腾 Icon）**：
   - 新增轻量级 2D 着色器：`res://assets/shaders/grayscale_desaturate.gdshader`：
     ```glsl
     shader_type canvas_item;

     uniform float desaturate : hint_range(0.0, 1.0) = 1.0;
     uniform float brightness : hint_range(0.0, 2.0) = 0.82;

     void fragment() {
         vec4 tex = texture(TEXTURE, UV) * COLOR;
         float gray = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
         vec3 final_rgb = mix(tex.rgb, vec3(gray) * brightness, desaturate);
         COLOR = vec4(final_rgb, tex.a);
     }
     ```
2. **精准作用范围（严禁污染牌库色块与禁色诅咒）**：
   - 灰度 `ShaderMaterial` **仅挂载在图腾节点 `PortraitIcon` 上**，绝不挂载到整张 `EternalCardView` 根节点！
   - 原因：玩家在场地中挑选复苏目标时，必须清晰辨识该永恒者下半部的 **2x4 彩色专属牌库** 与 **禁色诅咒徽章**，不能将牌库和诅咒也一并置灰。
3. **三态视觉切换规则**：

| 场景 / 状态 | `PortraitIcon.material` | `AuraBackdrop` 光环 | 卡面整体 `modulate` | 视觉寓意 |
| :--- | :--- | :--- | :--- | :--- |
| **场地未复苏 (`SLEEPING`)** | 启用灰度材质 (`desaturate = 1.0`, `brightness = 0.82`) | `visible = false` | `Color(0.92, 0.94, 0.98, 1.0)` | 石雕沉睡、尚未复苏（牌库与诅咒仍清晰可读） |
| **复苏区觉醒 (`AWAKENED`)** | `null`（100% 原生全彩渲染） | `visible = true`（阵营主题色光环 + 柔和外发光） | `Color.WHITE` | 解除石化、彩色真身复苏、诅咒生效 |
| **复苏区已净化 (`PURIFIED`)** | `null`（100% 原生全彩渲染） | `visible = true`（清透翡翠绿光环 `Color(0.22, 0.88, 0.58, 0.95)`） | `Color.WHITE` | 真身留存、诅咒已净（无 `💎` 遮挡立绘，对齐 #98） |

4. **觉醒翻面动画衔接**：
   - 在 `EternalCardView.play_revival_awakening_animation()` 水平翻转 90° 中点时，将 `portrait_icon.material` 从灰度材质切换为 `null`（全彩），完成“灰雕翻面即彩色复苏”的视觉仪式。

---

### 2.2 需求 2 & 需求 5：双区统一 UI 结构与防圆角重叠精确布局

#### 2.2.1 组件统一架构
- 场地永恒者与复苏区已入驻神座**统一复用 `EternalCardView` 组件**，彻底消除两套并行 UI 拼装代码。
- 为 `EternalCardView` 增加显示上下文枚举 `DisplayContext`：
  - `DisplayContext.FIELD_SLEEPING`：用于场地 3 行未复苏永恒者槽位（`SLEEPING` 态灰度图腾、静态诅咒徽章）。
  - `DisplayContext.REVIVAL_SHRINE`：用于顶部复苏区 9 个神座槽位（全彩图腾、2x4 牌库点阵、动态发光/净化置灰诅咒徽章、支持供奉目标高亮边框）。
- **复苏区空槽（尚未有永恒者入驻）**：继续保留灰色石雕卡背（`🗿` + `神座 I ~ IX` + “沉睡卡背 / 清行翻面复苏”），当该槽位有永恒者入驻时，切换显示内嵌的 `EternalCardView`（`EmbeddedEternalCard`）。
- **复苏区容器尺寸微调**：
  - 统一标准卡面尺寸为 `ThemeStyles.CARD_SIZE_SLOT = Vector2(114, 158)`（原复苏区为 `112x148`，统一后仅增宽 `2px`、增高 `10px`）；
  - `RevivalAreaView.tscn` 的 `custom_minimum_size.y` 由 `196` 调整为 `206`（保证 `HeaderHBox` + `158px` 卡面 + 上下 `Margin` 充裕无裁剪）；
  - `SlotsHBox` 在 1920px 宽视口下：`9 * 114 + 3 * 36 (物理星标) + 11 * 8 (间距) = 1222px << 1896px`，横向空间极其充裕。

#### 2.2.2 精确几何布局规范（彻底解决名称/代号与圆角重叠）

```text
┌──────────── 114px (corner_radius = 6, border = 2~3px) ────────────┐
│  margin_top = 6px                                                  │
│ ┌─ margin_left=7px ──────── 100px ──────── margin_right=7px ────┐ │
│ │ [HeaderHBox: h=18px]                                          │ │
│ │  美人鱼 (11px, 左对齐, 阵营色)              A-2 (10px, 右对齐) │ │
│ ├───────────────────────────────────────────────────────────────┤ │
│ │ [PortraitBox: h=76px, SIZE_EXPAND_FILL]                       │ │
│ │                    ┌──────────────┐                           │ │
│ │                    │  Aura(60x60) │                           │ │
│ │                    │   🧜 (42px)  │  <- 场地灰度 / 复苏区全彩  │ │
│ │                    └──────────────┘                           │ │
│ ├───────────────────────────────────────────────────────────────┤ │
│ │ [RuleFooterPanel: w=100px, h=46px, inner padding=3,2,3,2]     │ │
│ │  ┌── 50px (2x4 牌库) ──┐ │ ┌─── 38px (CurseConceSlot) ────┐   │ │
│ │  │ [1][2][5][5]        │ │ │   ┌──────────────────────┐   │   │ │
│ │  │ [6][7][7][✦]        │ │ │   │  蓝 ✖  (徽章底+发光)  │   │   │ │
│ │  └─────────────────────┘ │ │   └──────────────────────┘   │   │ │
│ └──────────────────────────┴─┴──────────────────────────────┘   │ │
│  margin_bottom = 5px                                               │
└────────────────────────────────────────────────────────────────────┘
```

1. **外边距安全阈值（防圆角重叠硬约束）**：
   - `BgPanel` 外框圆角 `corner_radius = 6`，常态 `border_width = 2`，高亮态 `border_width = 3`；
   - `Margin` 必须从旧版 `(4, 4, 4, 4)` 调整为：
     - `margin_left = 7`
     - `margin_right = 7`
     - `margin_top = 6`
     - `margin_bottom = 5`
   - 几何验证：在圆角半径 `R = 6`、线宽 `B = 3` 下，圆角内弧角点最大侵入约为 `3 + 6 * (1 - 0.707) ≈ 4.76px`，因此 `(left=7, top=6, right=7)` 保证文字外包围盒与圆角边框之间至少留有 **`>= 1.2px ~ 2.2px` 纯净呼吸间距**，彻底根治任何 3 字中文名称（美人鱼、吸血鬼、美杜莎、米诺陶、克拉肯、木乃伊）与代号（`A-1` ~ `C-4`）压框重叠问题！
2. **卡头 (`HeaderHBox`) 规范**：
   - `custom_minimum_size = Vector2(0, 18)`，`separation = 4`；
   - `NameLabel`：`font_size = 11`，`size_flags_horizontal = SIZE_EXPAND_FILL`，`vertical_alignment = VERTICAL_ALIGNMENT_CENTER`，`text_overrun_behavior = TRIM_ELLIPSIS`；
   - `CodeBadge`：`font_size = 10`，`horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT`，`vertical_alignment = VERTICAL_ALIGNMENT_CENTER`。
   - 复苏区若需标识神座序号（I~IX），可采用极简左上角小角标或保持 `CodeBadge` 为永恒者代号（`A-1`~`C-4`）不变，严禁把 `"VIII · 美人鱼"` 塞入 `NameLabel` 造成超长截断！
3. **底部双栏 (`RuleFooterPanel`) 精确宽度分配（内部净宽 `94px`）**：
   - 左侧 `MiniChipsGrid`（4 列 x 2 行）：单枚 Chip 尺寸调整为 `Vector2(11, 16)`，`h_separation = 2`，`v_separation = 2`，总宽 `4*11 + 3*2 = 50px`，总高 `2*16 + 2 = 34px`；
   - `FooterHBox`：`separation = 2`，中间 `VSeparator` 宽 `2px`；
   - 右侧 `CurseConceSlot`：净宽 **`38px`**、高 `38px`（原 `34px`），足够从容容纳最宽诅咒徽章（如 `5·7 ✖`、`蓝 ✖`、`R ✖`），零裁切、零溢出！
4. **复苏区供奉选目标交互态（不破坏底部牌库与诅咒）**：
   - 当玩家处于宝石工坊选解咒目标模式（`_craft_mode_active == true`）时：
     - **严禁**再通过覆写底部诅咒文本来提示“点击供奉解咒”；
     - 改为：卡牌外框呈现高亮呼吸边框（候选态：圣光白绿 `#A7F3D0` / 选定态：帝皇金 `#FFD700`）+ 顶部叠加一层极简半透明浮标 `CraftHintBanner`（置于 `PortraitBox` 顶部或卡面顶缘，显示 `✦ 点击解咒 ✦` / `✦ 已选定 ✦`，`mouse_filter = MOUSE_FILTER_IGNORE`），确保玩家选目标时依然能清晰看到每张神明的诅咒徽章与牌库！

---

### 2.3 需求 3：诅咒区“数字+UI 徽章”三态表现与生效/净化特效

复苏区与场地**全部废除长段诅咒文字**，统一在 `RuleFooterPanel` 右侧的 `CurseConceSlot` 内以 **「诅咒徽章 `CurseBadgePanel`（数字/颜色目标 + `✖` 禁制符号）」** 展示（详细规则长文本仍通过鼠标悬停 `UniversalHoverTooltip` 查看）。

#### 三态视觉与动效矩阵

| 诅咒状态 | 徽章底板与边框样式 | 内容呈现 | 动态特效 |
| :--- | :--- | :--- | :--- |
| **1. 沉睡未生效 (`SLEEPING`，场地)** | 暗沉底色 `Color(0.10, 0.08, 0.11, 0.88)`<br>细暗红框 `Color(0.55, 0.24, 0.24, 0.55)` (`1px`)<br>圆角 `4px`，无阴影 | 目标文字（按 2.4 节配色）+ 红色 `✖` | 静态，无发光脉冲 |
| **2. 诅咒生效中 (`AWAKENED`，复苏区)** | 炽红暗底 `Color(0.30, 0.06, 0.08, 0.96)`<br>亮红发光框 `Color("#FF3B30")` (`2px`)<br>外发光阴影 `Color(1.0, 0.18, 0.18, 0.85)`, `shadow_size = 8` | 目标文字（按 2.4 节高对比配色）+ 亮红 `✖` | **红光呼吸脉动特效 (`curse_glow_tween`)**：<br>周期 `1.4s`（`0.7s` 渐亮 + `0.7s` 渐暗，`TRANS_SINE / EASE_IN_OUT`），徽章 `self_modulate` 在 `Color(1.0, 1.0, 1.0, 1.0)` ↔ `Color(1.38, 1.12, 1.12, 1.0)` 之间循环呼吸，同时微幅缩放 `1.0` ↔ `1.06`（以徽章中心为锚点） |
| **3. 宝石净化已解除 (`PURIFIED`，复苏区)** | 暗灰透明底 `Color(0.10, 0.12, 0.14, 0.40)`<br>极淡冷灰框 `Color(0.35, 0.38, 0.42, 0.35)` (`1px`)<br>无红光阴影 | **置灰失活态（推荐默认）**：<br>保留原诅咒内容但整体置灰（`CurseBadgePanel` 应用灰度材质 `desaturate = 1.0` 或 `modulate = Color(0.45, 0.47, 0.50, 0.38)`），叠加极简柔和斜线/淡翠 `✔` 标记表示已破除；**严禁显示 `💎`** | 停止并销毁 `curse_glow_tween`；在 #98 宝石命中瞬间（`on_impact`），触发 `0.25s` 净化闪白消退过渡（`Color(1.5, 2.0, 1.6, 1.0)` ➔ 置灰失活态） |

> **与 #98 的精准契约对齐**：
> - `RevivalAreaView.get_curse_area_node(slot_index: int) -> Control` 必须返回该已入驻神座内 `EternalCardView` 的 `curse_conce_slot`（即 `CurseConceSlot` 节点）；
> - `RevivalAreaView.get_curse_anchor_global_pos(slot_index: int) -> Vector2` 必须返回 `curse_conce_slot.global_position + curse_conce_slot.size * 0.5`；
> - 当 #98 的 `💎` 飞抵此锚点并爆散消失时，触发 `play_curse_purify_transition()`，诅咒徽章红光熄灭并置灰退隐，立绘保持 100% 彩色无遮挡！

---

### 2.4 需求 4：禁色诅咒精准配色规范（全 12 位永恒者映射表）

为了在 `CurseConceSlot` 的深暗底板（`#180B0E` / `#2A1014`）上既**精准匹配目标颜色语义**，又确保**高对比度清晰可读（WCAG AA >= 4.5:1）**，严禁使用暗沉底色直接当字体色，必须采用以下**暗底高辨识度荧光字色板**（统一封装于 `ThemeStyles.get_curse_target_color()`）：

| 永恒者 ID & 代号 | 诅咒规则 | 徽章显示文本 (`CurseTargetLabel` + `CurseBanLabel`) | 目标文字 HEX 色值 | 目标文字色名 | 禁制符号 `✖` HEX 色值 | 备注 |
| :--- | :--- | :---: | :---: | :--- | :---: | :--- |
| `ET_PHOENIX` (`A-1`) | 禁数字 1 | `1` + `✖` | `#F8FAFC` | 亮雪白 | `#FF4D4F` | 数字类统一高反差亮白 |
| `ET_MERMAID` (`A-2`) | 禁数字 4 | `4` + `✖` | `#F8FAFC` | 亮雪白 | `#FF4D4F` | 数字类统一高反差亮白 |
| `ET_KING` (`A-3`) | 禁数字 6 | `6` + `✖` | `#F8FAFC` | 亮雪白 | `#FF4D4F` | 数字类统一高反差亮白 |
| `ET_FAIRY` (`A-4`) | 禁数字 9 | `9` + `✖` | `#F8FAFC` | 亮雪白 | `#FF4D4F` | 数字类统一高反差亮白 |
| `ET_GHOST` (`B-1`) | 禁数字 5、7 | `5·7` + `✖` | `#F8FAFC` | 亮雪白 | `#FF4D4F` | 双数字用中点 `·` 紧凑分隔 |
| `ET_SKELETON` (`B-2`) | 禁数字 2、8 | `2·8` + `✖` | `#F8FAFC` | 亮雪白 | `#FF4D4F` | 双数字用中点 `·` 紧凑分隔 |
| `ET_WITCH` (`B-3`) | 禁稀有 R 牌 | `R` + `✖` | `#38D9D6` | 极光星钻青 | `#FF4D4F` | 与 R 牌全息极光青主色呼应 |
| `ET_VAMPIRE` (`B-4`) | 禁紫色 | `紫` + `✖` | `#C084FC` | **霓虹亮紫** | `#FF4D4F` | 匹配紫色，暗底对比度 6.4:1 |
| `ET_MEDUSA` (`C-1`) | 禁红色/红绿双色 | `红` + `✖` | `#FF5A5F` | **亮绯红** | `#FF4D4F` | 匹配红色，暗底对比度 5.8:1 |
| `ET_MINOTAUR` (`C-2`) | 禁蓝色/蓝黄双色 | `蓝` + `✖` | `#38BDF8` | **天蔚亮蓝** | `#FF4D4F` | 匹配蓝色，暗底对比度 8.5:1 |
| `ET_KRAKEN` (`C-3`) | 禁绿色/红绿双色 | `绿` + `✖` | `#4ADE80` | **翡翠亮绿** | `#FF4D4F` | 匹配绿色，暗底对比度 9.6:1 |
| `ET_MUMMY` (`C-4`) | 禁黄色/蓝黄双色 | `黄` + `✖` | `#FACC15` | **明耀金黄** | `#FF4D4F` | 匹配黄色，暗底对比度 11.2:1 |

**实现结构要求**：
- 在 `CurseBadgePanel` 内使用 `HBoxContainer`（`alignment = ALIGNMENT_CENTER`, `separation = 1`），包含：
  1. `CurseTargetLabel`（`Label`，字号 `11px`；双数字 `5·7` / `2·8` 自适应 `10px`，字体色严格取自上述色板表）；
  2. `CurseBanLabel`（`Label`，文本 `"✖"`，字号 `10px`，字体色 `#FF4D4F`）；
- 当处于 `PURIFIED` 净化态时，`CurseBadgePanel` 整体置灰（`modulate = Color(0.45, 0.47, 0.50, 0.38)` 且挂载灰度材质），使彩色禁色文字也一并褪色为冷灰，直觉表达“诅咒已失效”。

---

## 三、 GDScript 接口与数据契约 (Contract)

### 3.1 `ThemeStyles.gd` 新增色板与辅助方法
```gdscript
# ThemeStyles.gd
const COLOR_CURSE_TEXT_RED    := Color("#FF5A5F")
const COLOR_CURSE_TEXT_BLUE   := Color("#38BDF8")
const COLOR_CURSE_TEXT_GREEN  := Color("#4ADE80")
const COLOR_CURSE_TEXT_YELLOW := Color("#FACC15")
const COLOR_CURSE_TEXT_PURPLE := Color("#C084FC")
const COLOR_CURSE_TEXT_RARE   := Color("#38D9D6")
const COLOR_CURSE_TEXT_NUMBER := Color("#F8FAFC")
const COLOR_CURSE_BAN_ICON    := Color("#FF4D4F")

static func get_curse_target_color(color_enum: CardDefinition.CardColor, is_rare: bool = false) -> Color
```

### 3.2 `EternalCardView.gd` 契约扩展
```gdscript
# EternalCardView.gd
enum DisplayContext {
    FIELD_SLEEPING,   # 场地未复苏模式：图腾灰度、静态诅咒徽章
    REVIVAL_SHRINE    # 复苏区神座模式：图腾全彩、生效红光脉动、净化置灰
}

@export var display_context: DisplayContext = DisplayContext.FIELD_SLEEPING

## 设置显示上下文并刷新视图
func set_display_context(ctx: DisplayContext) -> void

## 查询当前图腾 Icon 是否处于灰度去饱和状态（供 UI/QA 自动化测试断言）
func is_portrait_grayscale() -> bool

## 查询当前诅咒徽章是否处于生效发光状态（供 UI/QA 自动化测试断言）
func is_curse_glow_active() -> bool

## 获取诅咒徽章槽节点（供 #98 宝石飞行锚点与单测定位）
func get_curse_slot_node() -> Control

## 获取当前诅咒目标文字与实际渲染颜色（供 UI/QA 自动化测试精准断言禁色配色）
func get_curse_target_text() -> String
func get_curse_target_color() -> Color

## 播放诅咒被宝石净化置灰的瞬间过渡反馈（由 #98 on_impact 触发）
func play_curse_purify_transition() -> void
```

### 3.3 `RevivalAreaView.gd` 契约扩展与 #98 兼容接口
```gdscript
# RevivalAreaView.gd
## 获取指定神座内嵌的 EternalCardView 实例（空槽返回 null）
func get_shrine_eternal_card(slot_index: int) -> EternalCardView

## [与 #98 严格对齐] 获取指定神座的诅咒区域节点（已入驻时返回内嵌卡的 CurseConceSlot）
func get_curse_area_node(slot_index: int) -> Control

## [与 #98 严格对齐] 获取指定神座的诅咒区域全局中心坐标（#98 宝石飞行终点）
func get_curse_anchor_global_pos(slot_index: int) -> Vector2
```

---

## 四、 既有测试兼容性与更新说明

经排查全量测试套件，需特别注意以下两份既有测试：
1. **`tests/qa/test_qa_task_82_revival_cards.gd`**：
   - 空槽仍保留 `AuraBackdrop`、`TotemIcon`（`"🗿"`）、`JewelBadge`（隐藏）节点；
   - 入驻神座后，内嵌的 `EternalCardView` 需保证 `find_child("TotemIcon", true, false)`（可作为 `PortraitIcon` 的节点名或兼容引用）与 `find_child("AuraBackdrop", true, false)`、`find_child("JewelBadge", true, false)` 均可查找到；
   - 原第 74 行旧断言 `JewelBadge.visible == true` 已在 #98 中按 Admin 要求废止，更新为 `false`。
2. **`tests/ui/test_task_82_84_revival_area_ui.gd`**：
   - 原第 81-87 行断言旧版纯文字节点 `EternalName.text.contains("迷宫禁令")` 与 `contains("已供奉净化")`；
   - 因 Admin 在 Task #102 第 3 点明确指令**“复苏区永恒者卡牌 UI 中的诅咒不要使用文字，像场地中一样，使用数字+UI 展示”**，实施 #102 时须同步将该旧测试的第 81-87 行断言更新为验证内嵌 `EternalCardView` 的 `MiniChipsGrid`（8 枚牌库点阵）、`CurseConceSlot` 诅咒徽章文本（`"蓝"` + `"✖"`）及颜色（`#38BDF8`）、生效发光态与净化置灰态。

---

## 五、 QA 验收标准与自动化测试要点 (Acceptance Criteria)

1. **【AC-01 灰度未复苏 vs 彩色复苏 Icon 精准区分】**：
   - 场地中任意 `SLEEPING` 态 `EternalCardView`：`is_portrait_grayscale() == true`（`PortraitIcon.material` 为启用的灰度着色器且 `desaturate >= 0.9`），且 `MiniChipsGrid` 的 8 枚牌库色块未挂载灰度材质（保持彩色可读）；
   - 复苏区任意已入驻（`AWAKENED` / `PURIFIED`）的永恒者：`is_portrait_grayscale() == false`（`PortraitIcon.material == null`），且 `AuraBackdrop.visible == true`。
2. **【AC-02 场地与复苏区 UI 结构 100% 统一】**：
   - 复苏区已入驻神座内嵌 `EternalCardView`（`get_shrine_eternal_card(idx) != null`），且包含与场地完全一致的 `HeaderHBox`（名称+代号）、`PortraitBox`（图腾）、`MiniChipsGrid`（8 枚专属牌库微缩点阵）和 `CurseConceSlot`（数字+UI 诅咒徽章槽）；
   - 复苏区已入驻神座不再显示旧版长段诅咒文字描述。
3. **【AC-03 诅咒徽章三态特效（静态 / 生效发光 / 净化置灰）】**：
   - 场地 `SLEEPING` 态：`is_curse_glow_active() == false`；
   - 复苏区 `AWAKENED` 态：`is_curse_glow_active() == true`，且 `curse_glow_tween` 处于有效循环播放状态；
   - 复苏区 `PURIFIED` 态：`is_curse_glow_active() == false`，`CurseBadgePanel` 处于置灰失活态（低透明度/灰度材质），且立绘与诅咒槽均不出现常驻 `💎` 遮挡（100% 兼容 #98）；
   - `RevivalAreaView.get_curse_anchor_global_pos(slot_idx)` 精确指向 `CurseConceSlot` 中心（`y` 坐标严格位于 `PortraitBox` 下方）。
4. **【AC-04 禁色诅咒文字颜色 100% 精准匹配】**：
   - 遍历验证全部 5 位禁色永恒者 + 1 位禁 R 牌 + 数字类永恒者：
     - 美杜莎 (`ET_MEDUSA`)：`get_curse_target_text() == "红"` 且 `get_curse_target_color() == Color("#FF5A5F")`；
     - 米诺陶 (`ET_MINOTAUR`)：`get_curse_target_text() == "蓝"` 且 `get_curse_target_color() == Color("#38BDF8")`；
     - 克拉肯 (`ET_KRAKEN`)：`get_curse_target_text() == "绿"` 且 `get_curse_target_color() == Color("#4ADE80")`；
     - 木乃伊 (`ET_MUMMY`)：`get_curse_target_text() == "黄"` 且 `get_curse_target_color() == Color("#FACC15")`；
     - 吸血鬼 (`ET_VAMPIRE`)：`get_curse_target_text() == "紫"` 且 `get_curse_target_color() == Color("#C084FC")`；
     - 女巫 (`ET_WITCH`)：`get_curse_target_text() == "R"` 且 `get_curse_target_color() == Color("#38D9D6")`；
     - 凤凰 (`ET_PHOENIX`)：`get_curse_target_text() == "1"` 且 `get_curse_target_color() == Color("#F8FAFC")`。
5. **【AC-05 名称/代号与卡牌圆角边框零重叠几何断言】**：
   - 对全部 12 位永恒者（含全部 3 字名称：美人鱼、吸血鬼、美杜莎、米诺陶、克拉肯、木乃伊）实例化 `EternalCardView` 并在 1920x1080 视口排版：
     - `NameLabel` 与 `CodeBadge` 的局部矩形严格满足：`left >= 6.0`、`top >= 5.0`、`right <= card.size.x - 6.0`，且两者互不重叠（`name_rect.end.x <= code_rect.position.x`）；
     - 整个 `RevivalAreaView`（9 卡槽含已入驻与空槽 + 3 物理星标）100% 通过 `UIGeometryAuditor.audit_tree(view, true)` 零越界、零挤压、零重叠审计。
