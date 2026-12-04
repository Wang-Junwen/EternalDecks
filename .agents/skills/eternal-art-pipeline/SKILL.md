---
name: eternal-art-pipeline
description: 《Eternal Decks》新美术素材自动化导入与实装流水线。当用户提供新的美术素材目录（如 artv2.2、v2.1 等）要求检查、预处理、导入、记录并装配到项目中时使用。
---

# 《Eternal Decks》新美术素材导入与实装规范 (Skill)

当用户提供一个新素材目录（例如 `artv2.2/`、`v2.1/`）并要求导入新素材时，必须严格按以下 **6 阶段流水线** 自动执行，确保零遗漏、零白边锯齿、100% 完成代码实装与回归验证。

---

## 阶段一：资产盘点与增量比对（Record & Diff）

1. **扫描已导入资产**：遍历 `assets/`（排除 `*.import`、`*.tres`、`*.gdshader*`、字体与本地化文件），按文件名主干（stem）建立已存在资产索引。
2. **分类源目录文件**：遍历用户指定的源目录，将文件分为三类：
   - **已存在资产**：`assets/` 中已有同名资产，记录为「此前已导入」（除非用户明确要求覆盖更新，否则跳过）。
   - **新增运行时资产**：按官方命名规范（`A-*` ~ `I-*`，注意将 `D16` 自动规范化为 `D-16`）识别为待导入新素材。
   - **参考/文档/样张**：如 `S-*`（风格锚点）、`*-2` 备选稿、无编号截屏、`*.md` 大纲，**仅记录说明，不作为运行时贴图导入**。
3. **输出比对台账**：在最终回复中清晰列出「此前已导入资产清单」与「本次新增导入资产清单」。

---

## 阶段二：目标目录映射表

| 素材编号前缀 | 类别说明 | 目标目录 (`assets/...`) |
| :--- | :--- | :--- |
| `A-*` | 品牌 Logo / 图标 | `assets/brand/` |
| `B-*` | 对局桌面 / 大背景 | `assets/backgrounds/` |
| `C-*` | 棋盘行底轨 / 卡槽框 / 席位面板 | `assets/board/` |
| `D-01` ~ `D-08` | 通用卡背 | `assets/cards/backs/` |
| `D-09` ~ `D-16`, `D-33`, `E-00` | 卡牌底板与各色卡框 | `assets/cards/frames/` |
| `D-17` ~ `D-21` | 五色数字卡中央图腾 | `assets/cards/totems/` |
| `D-34` ~ `D-59` | 能力卡插画 / 地形卡插画 | `assets/cards/illustrations/` |
| `E-01` ~ `E-12` | 永恒者复苏立绘 | `assets/eternals/portraits/` |
| `E-*-S` | 永恒者净化印章 | `assets/eternals/seals/` |
| `F-*` | 角色 / 魔像立绘 | `assets/characters/` |
| `G-*` | 宝石 / 花色 / 诅咒图标 | `assets/icons/` |
| `H-*` | UI 面板 / 按钮底图 | `assets/ui/` |
| `I-*` | 选中光效 / VFX | `assets/vfx/` |

---

## 阶段三：图像预处理规范

根据素材类别选择对应的预处理策略，严禁误抠内部浅色涂色：

1. **直接复制（保留原图 JPG/PNG）**：
   - 适用于全铺底图、插画、立绘：`A-*`、`B-*`、`C-08`~`C-10`、`D-01`、`D-09`、`D-34`~`D-59`、`E-01`~`E-12`、`F-*`、`H-02`。
2. **卡框透明化（输出 RGBA `.png`）**：
   - **单色/通用镂空框**（`D-10`~`D-14`、`D-33`、`E-00`）：使用四边 BFS Flood-Fill 抠除四角外白背景，并抠除中央纯白镂空窗。
   - **双色斜切卡框**（`D-15`、`D-16`）：抠除四角外白**及**中间两个斜切三角形纸底（从左下与右上内部种子点执行纸底 BFS 抠透），仅保留外框、四角圆环、花叶与中间分隔斜线，以便底层双色半切图腾透出！
3. **图腾 / 图标 / 槽框透明化（输出 RGBA `.png`）**：
   - 适用于 `D-17`~`D-21`、`G-*`、`E-*-S`、`I-*`、`C-11`、`C-19`：
   - 使用四边 BFS Flood-Fill 抠除外部纯白背景（`min(R,G,B) >= 236` 且低饱和度），并对闭合环内极高亮度纯白镂空（`min(R,G,B) >= 248` 且色差 `<= 8`）做透明化，保留内部暖米白平涂与高光。

---

## 阶段四：Godot 资源导入与 Mipmap 重烘焙（必做）

1. **首次扫描生成 `.import`**：
   ```powershell
   & "D:\Program Files (x86)\Godot\Godot_v4.4.1-stable_win64_console.exe" --headless --import --quit
   ```
2. **强制开启 Mipmaps**：将所有新增资产对应的 `.import` 文件中 `mipmaps/generate=false` 替换为 `mipmaps/generate=true`（消除高分辨率贴图缩小渲染时的墨线锯齿与噪点）。
3. **二次重导入烘焙**：再次执行 `--headless --import --quit` 使 Mipmaps 生效。
4. UI `TextureRect` 展示缩略/旋转卡牌贴图时，统一设置 `texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC`。

---

## 阶段五：项目代码与测试实装

1. **注册目录路径**：在 [ArtCatalog.gd](file:///e:/GameStudyProject/EternalDecks/scripts/presentation/ArtCatalog.gd) 中添加 `PATH_*` 常量并更新对应语义查询函数（如 `get_card_frame_texture`、`get_card_totem_texture`、`get_ability_illustration_texture`、`get_eternal_portrait_texture`、`get_terrain_illustration_texture`）。
2. **组件装配确认**：
   - 若为新行底轨（`C-*`）：检查 [ThemeStyles.gd](file:///e:/GameStudyProject/EternalDecks/scripts/presentation/ThemeStyles.gd) 的三行底轨映射；
   - 若为卡牌框/图腾/能力插画/立绘/印章：确认 `NumberCardView`、`AbilityCardView`、`EternalCardView` 或 `TerrainCardSlot` 能通过 `ArtCatalog` 正确取图且布局不越界。
3. **补充自动化测试**：在 [test_art_catalog.gd](file:///e:/GameStudyProject/EternalDecks/tests/ui/test_art_catalog.gd) 中将新增资产由“暂未生成应返回 null”更新为 `assert_not_null(...)` 加载断言。

---

## 阶段六：门禁验收与 Git 提交

1. **静态架构门禁**：
   ```powershell
   python .agents/tools/ci/arch_guard.py --skip-godot
   ```
   必须 `PASS (0 违规)`。
2. **UI 自动化测试全量回归**：
   ```powershell
   & "D:\Program Files (x86)\Godot\Godot_v4.4.1-stable_win64_console.exe" --headless -s tests/run_all_tests.gd --suite=ui
   ```
   必须 100% 通过。
3. **干净提交**：仅 `git add` 新增/更新的 `assets/`、`scripts/`、`tests/` 文件并提交；**严禁提交用户源素材目录**（如 `artv2.2/`、`v2.1/`、`artv2.0/`）及 `*.import`。
