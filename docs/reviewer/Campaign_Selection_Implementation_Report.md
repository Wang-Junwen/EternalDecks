# 《永恒牌》（Eternal Decks）战役选关与出征难度全流程验收报告
### Campaign Stage Selection & Difficulty Flow Implementation Review Report

> **审查人员**：母本审查与全流程质检官 (Lead Reviewer)  
> **审查基准**：
> 1. `docs/designer/Campaign_Stage_Selection_PRD.md` (选关流程主 PRD)  
> 2. `docs/designer/Game_Flow_And_UI_Component_Implementation_Spec.md` (全景交互与组件规范)  
> 3. `docs/coordinator/Project_Milestones_Roadmap.md` (Milestone 1 里程碑规划)  
> **审查结论**：**【PASS 全面验收通过，予以交付！】**

---

## 一、 验收总览与核心指标核验

| 质检维度 | 目标与规范要求 | 实际核验结果 | 判定 |
| :--- | :--- | :--- | :---: |
| **5 步用户旅程闭环** | 模式与人数 ➔ 选关大地图 ➔ 战备检视 ➔ 难度选择 ➔ 立即出征桌面渲染 | 全流程无缝贯通，信号路由与参数传递 100% 闭环 | **PASS** |
| **官方 6 大关卡演进** | Stage A~F 展台卡片，Stage A 默认解锁全彩，B~F 锁定封印 | 展台完整呈现 6 大关卡，线性前置校验完备，自绘暗金双锁链与八角挂锁 | **PASS** |
| **4 大官方难度梯度** | Novice (★) / Standard (★★) / Veteran (★★★) / Expert (★★★★) | 完整对照官方参数与动态实效说明，突出 M1 新手模式，实时反馈战备 | **PASS** |
| **核心数据解耦与容错** | `StageRunConfig` 与 `CampaignProgress` 继承 `RefCounted`，零 UI 依赖 | 纯数据模型解耦彻底，存档支持反序列化强容错，STAGE_A 永不丢失 | **PASS** |
| **Godot 4 API 纪律** | 严禁点语法访问 Theme，必须规范使用 `add_theme_*_override` | 全量 UI 表现层严格遵循 Godot 4 规范 API，零点语法违规 | **PASS** |
| **全量自动化测试** | Godot 控制台无头测试器实际执行，断言零虚假，100% 跑绿 | **19 套件 \| 1099 断言 \| 100% 通过 \| 0 失败** | **PASS** |

---

## 二、 5 步核心用户旅程逐条对照核验

### 步骤 1：模式选择与人数特化配置 (`TitleScreen.gd` / `PlayerCountModal.gd`)
- **核验内容**：
  - 点击“单人探索 (魔像崛起)”自动构造 3 魔像席位、3 心心、6 宝石的 `StageRunConfig`；
  - 点击“👥 本地多人 (同机传屏)”呼出 `PlayerCountModal`，支持选择 2 / 3 / 4 人局；
  - 人数特化数据：2人局配置 7 张起始牌库与 8 颗工坊宝石；3人局配置 5 张起始牌库与 6 颗工坊宝石；4人局配置 5 张起始牌库与 8 颗工坊宝石；
  - 取消按钮安全发射 `cancelled` 信号收起弹窗。
- **审查结论**：**合格 (PASS)**。参数构造与官方规则完全吻合。

### 步骤 2 & 步骤 3：选关大地图与卡片展台 (`StageSelectScreen.gd` / `StageCard.gd`)
- **核验内容**：
  - `_build_stage_cards` 严格依照官方关卡标准顺序 `CampaignProgress.STAGE_ORDER` 构建 Stage A ~ Stage F 六大卡片；
  - **Stage A 铁律解锁**：全彩原画、古金辉光、目标 4 颗黄金星星，操作按钮可用；
  - **Stage B~F 封印锁定**：代码纯自绘双斜交叉暗金粗链条与中央八角金属挂锁，标注入场前置条件（如“需通关 Stage A 解锁”），操作按钮禁用；
  - **拒斥防御与微交互**：点击未解锁卡片触发 `play_shake` 左右剧烈颤抖动画拒斥并拦截；点击已解锁 Stage A 优雅唤起右侧战备检视抽屉浮层。
- **审查结论**：**合格 (PASS)**。纯代码自绘锁链极具质感，且对非法入场具有坚固防御。

### 战备检视浮层 (`StageDetailsPanel.gd` / `StageDetailsPanel.tscn`)
- **核验内容**：
  - 左侧展示 A 组登场永恒者阵容（上层凤凰/中层美人鱼/下层国王）及其常驻场地诅咒与解咒宝石需求；
  - 右侧高亮展示核心获胜条件（全场夺取 4 颗黄金星星，6 条夺星途径）、阶梯卡槽动态变长（4 ➔ 5 ➔ 6 格）、宝石工坊 8 配方及败北警戒；
  - 底部操作跳转：“◀ 返回大地图”与“⚔ 选择出征难度 ➔ (NEXT)”。
- **审查结论**：**合格 (PASS)**。排版严整，信息无歧义。

### 步骤 4：出征难度选择弹窗 (`DifficultyDialog.gd` / `DifficultyDialog.tscn`)
- **核验内容**：
  - 并列呈现新手（Novice ★）、标准（Standard ★★）、资深（Veteran ★★★）、专业（Expert ★★★★）四大卡片；
  - 重点突出 Milestone 1 的【新手模式】，展示出征战备（3 颗心心、标准宝石配比、全额保留神鹿万能 R 牌、未移除永恒者）；
  - 动态切换四档难度时，下方说明面板实时更新场地机制、初始生命、河流生态；专业模式呈现猩红警示“剔除神鹿 R 牌并替换为紫色星星卡”；
  - 提供 0.5s 防抖动保护（点击后 `embark_btn.disabled = true`）。
- **审查结论**：**合格 (PASS)**。动效与参数动态绑定严密。

### 步骤 5：出征转场与桌面渲染 (`Main.gd` / `BoardView.gd`)
- **核验内容**：
  - 点击“立即出征 (Embark)”防抖组装最终不可变的 `StageRunConfig`；
  - `Main.gd` 接收到配置后，初始化纯逻辑引擎 `engine.initialize_stage_a(current_run_config)`，正确绑定 `state.run_config` 与对应生命/宝石上限；
  - `BoardView.gd` 接收引擎状态后渲染 16:9 全景桌面，顶部标题动态同步当前出征难度（如“【STAGE A - 自然之星】 (新手模式)”）。
- **审查结论**：**合格 (PASS)**。转场流畅，端到端生命周期无内存泄漏或脏数据残留。

---

## 三、 自动化测试与工程质量审计

### 3.1 控制台无头实际测试执行结果
执行命令：
```powershell
& "D:\Program Files (x86)\Godot\Godot_v4.4.1-stable_win64_console.exe" --headless --script tests/run_all_tests.gd
```
测试汇总报告：
```text
=================================================================
测试总体汇总: 19 套件 | 断言总数: 1099 | 通过: 1099 | 失败: 0
通过率: 100.00%
=================================================================
```

### 3.2 专项测试套件覆盖审计 (`test_campaign_stage_selection_flow.gd`)
1. **子测试 1**：TitleScreen 多人模式交互与 PlayerCountModal 2/3/4 人选定及牌库/宝石差异化断言；
2. **子测试 2**：StageSelectScreen 6 大展台卡片构建、Stage A 解锁、Stage B~F 锁定封印与前置依赖校验；
3. **子测试 3**：StageDetailsPanel 战备检视与 A 组登场永恒者（凤凰/美人鱼/国王）常驻诅咒与目标展示；
4. **子测试 4**：DifficultyDialog 4 大难度组装、新手模式 3 心心与 Expert 2 心心/剔除 R 牌压制断言；
5. **子测试 5**：端到端 5 步全景流转串联、场景树动态挂载与释放生命周期及 Theme 规范 API 零崩溃。

---

## 四、 最终签章与交付指令

本母本审查官已完成对代码逻辑、PRD 契合度、边界异常处理及无头终端测试执行的地毯式审查。各项交付成果完全符合设计规范与工程标准。

**在此正式签署：【PASS 验收通过，准予交付！】**
