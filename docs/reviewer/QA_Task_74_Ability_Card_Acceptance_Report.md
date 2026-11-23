# 【QA-REPORT】Task #74: 能力卡使用方式与关卡板块收集独立质量验收报告

- **测试负责人**：`qa_agent` (独立质量验证专家)
- **提测任务卡片**：#74 `【bug】能力卡-使用方式错误`
- **提测 Commit**：`0a7b137` (`fix(core,ui): 修复能力卡违规打入场地卡槽并打通关卡板块收集通道 (#74)`)
- **验收环境**：Godot Engine v4.4.1.stable.official.49a5bc7b6 (Windows Headless)
- **验收结论**：**PASS** (全项验收通过，全量自动化防回归保持 100%)

---

## 📋 验收目标对照与结果矩阵

| 序号 | PRD / 提测验收标准 | 验证手段与用例 | 验证结果 |
| :---: | :--- | :--- | :---: |
| 1 | **A 组永恒者能力卡严禁打入场地普通卡槽**：国王、美人鱼、凤凰、妖精专属秘技卡打向三行普通卡槽时，必定被底层规则引擎与 UI 拖放拦截，严防落入普通卡槽。 | `test_ability_card_cannot_be_placed_on_field`<br>`test_qa_74_1_all_field_slots_and_terrain_rejection` | **PASS** (100% 拦截，返回 `ERR_INVALID_CARD_TYPE`) |
| 2 | **选中国王能力卡时关卡目标区域高亮响应**：点击手牌中 A 组能力卡时，右侧关卡面板的 `StageAbilitySlot` 呈现金色光晕脉冲高亮，场地普通卡槽全部保持熄灭。 | `test_ability_card_legal_actions_and_highlight`<br>`test_qa_74_2_stage_ability_slot_high_frequency_switching` | **PASS** (高亮准确，快速交替切换无残留) |
| 3 | **关卡板块拖拽与点击双通道收集打通**：支持原生拖拽吸附释放与点击插槽打入，收集看板实时计数从 0/3 -> 1/3 -> 2/3 -> 3/3。 | `test_board_view_stage_ability_slot_interaction`<br>`test_qa_74_3_stage_ability_slot_drag_and_drop_defense`<br>`test_qa_74_4_click_mode_direct_play_to_stage_zone` | **PASS** (双通道均平稳出牌并恢复 IDLE) |
| 4 | **第 3 张能力卡触发星 6 远古传承共鸣星**：在关卡 A 中打入第 3 张 A 组能力卡后，立即触发发放黄金星星 6，UI 文本展示金色 `★ A组能力牌收集: 3/3 (已获星 6)`。 | `test_ability_card_play_to_stage_zone_and_star_6`<br>`test_qa_74_5_stage_a_star_6_lifecycle_and_overflow_defense` | **PASS** (星 6 瞬间激活，超额打入稳固守恒) |
| 5 | **官方母本消极打出河流兼容性守恒**：遵循桌游母本 6.1 节 1-3 条，能力卡依然可以消极打入河流作为占位符，不计入关卡收集数。 | `test_qa_74_6_ability_card_river_play_compatibility` | **PASS** (消极出牌通道完全畅通) |
| 6 | **普通数字牌打入关卡板块区严格防御**：普通数字牌严禁打入关卡板块 STAGE_ZONE。 | `test_qa_74_7_non_ability_cards_stage_zone_defense` | **PASS** (合法行动严密过滤) |

---

## 🧪 自动化测试套件与极端打压明细

### 1. QA 专项独立验收套件 (`test_qa_bug_74_ability_card_acceptance.gd`)
- **[QA-74-1] 场地 3 行全部卡槽全排列能力卡拦截打压**：
  - 针对山脉 (严格升序)、洞穴 (严格降序)、营地 (无限制) 的全部可用卡槽位（共 12 个槽位）；
  - 针对 4 位 A 组永恒者能力卡（国王、美人鱼、凤凰、妖精）逐一进行放置尝试，断言 `is_valid == false` 且错误码统一为 `ERR_INVALID_CARD_TYPE`；
  - 校验 `engine.get_legal_actions()` 枚举，断言合法行动中 100% 不含有打入 FIELD 的能力卡指令。
- **[QA-74-2] StageAbilitySlot 槽位高亮高频交替切换与无残留验证**：
  - 快速来回切换手牌中普通数字牌与能力卡（3 轮连续交替）；
  - 选中数字牌时关卡插槽高亮保持 `false`；选中能力牌时瞬间激活高亮为 `true`；取消选牌时瞬间熄灭，无任何异步残留。
- **[QA-74-3] StageAbilitySlot 原生拖拽防御与非法数据拒斥打压**：
  - 针对 `null`、纯整数数值、错误字典结构实施破坏性拖入，100% 拒斥；
  - 在未激活高亮态下拖入能力卡，拒斥；
  - 选中普通数字牌时拖入关卡插槽，拒斥；
  - 选中能力牌时拖向场地普通卡槽，场地卡槽 100% 拒斥；
  - 选中能力牌拖入关卡插槽，平稳完成落牌，状态机平稳恢复 `IDLE`。
- **[QA-74-4] 点击模式直接点击 StageAbilitySlot 槽位打入关卡区打压**：
  - 模拟玩家采用“点选手牌 -> 点击关卡插槽”操作路径，成功打入并推进对局状态。
- **[QA-74-5] 关卡 A 收集进度、星 6 达成与超额收集边界打压**：
  - 验证 0/3 -> 1/3 -> 2/3 -> 3/3 过程中每一步的数值与 UI 文本联动；
  - 在收集第 3 张瞬间，断言 `st.resources.stars_achieved[STAR_INDEX_6] == true`；
  - 超额打入第 4 张能力卡，系统健壮吸收，星 6 保持激活态，UI 无崩溃。
- **[QA-74-6] 能力卡消极打入河流 (River) 兼容性验证**：
  - 验证符合桌游母本 6.1 节第 1-3 条，合法行动生成器保留了打入河流选项，打入后进入河流区，不误增关卡收集数。
- **[QA-74-7] 普通数字牌严禁打入关卡板块区防御验证**：
  - 验证合法行动生成器严禁为普通数字牌生成目的地为 STAGE_ZONE 的指令。

**专项验收套件结果**：**通过 155 / 失败 0 (100.00%)**

---

### 2. 全量自动化防回归测试执行情况
在合并新写的 QA 验收测试套件后，执行项目全量测试调度：
- **执行命令**：`& "D:\Program Files (x86)\Godot\Godot_v4.4.1-stable_win64_console.exe" --headless --path . -s res://tests/run_all_tests.gd`
- **执行套件总数**：37 套件（涵盖 Core Dev 核心单测、UI Dev 交互与自绘单测、Bugfix 缺陷防回归、QA 全景仿真与打压套件）
- **断言总数**：**2601 个**
- **通过数量**：**2601 个**
- **失败数量**：**0 个**
- **回归通过率**：**100.00%**

---

## 🎯 验收交接建议

1. **测试判定**：**PASS**。
2. **业务与体验影响**：
   - 修复不仅在底层规则引擎（`PlacementValidator`）构筑了强类型卡牌安全网，而且在 UI 表现层打通了直观的金色光晕关卡插槽（`StageAbilitySlot`），完美解决了玩家在关卡 A 无法达成星 6 的重大阻断性问题。
   - 鉴于该功能涉及关卡核心玩法、卡槽交互手感与关卡面板视觉呈现，QA 建议在卡片挂载系统标准标签 **`ADMIN-待验收`**（Label ID 51），由研发主控 Coordinator 审核后指派给 Admin 进行真实客户端试玩终审。
