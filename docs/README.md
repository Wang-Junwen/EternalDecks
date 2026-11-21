# 《永恒牌》（Eternal Decks）工程文档导航与架构地图

> **工程定位**：数字化桌游《永恒牌》（Hiroken 作）Godot 4.x / GDScript 工程规约体系。  
> **维护机制**：所有多 Agent 产出的规约、设计案、测试报告与交接文档均在此统一归档。

---

## 目录分层架构 (Documentation Hierarchy)

### 1. 官方第一手母本 (Official Manual & Photos)
- 📂 `docs/official_rules/永恒牌说明书/`：玩家实拍的 27 张官方说明书全套高清照片（最权威原件）。
- 📄 [Eternal_Decks_Official_Rulebook_EN_CN.md](file:///e:/GameStudyProject/EternalDecks/docs/official_rules/Eternal_Decks_Official_Rulebook_EN_CN.md)：依据 27 张照片逐字逐句转录的官方说明书权威定本手册。
- 📄 [Eternal_Decks_Rule_Analysis_And_Mapping.md](file:///e:/GameStudyProject/EternalDecks/docs/official_rules/Eternal_Decks_Rule_Analysis_And_Mapping.md)：官方规则与数字化工程映射分析报告。

---

### 2. 系统核心规约与数据字典 (System Specs & Dictionaries)
- 📄 [desktop_analysis_and_usage.md](file:///e:/GameStudyProject/EternalDecks/docs/desktop_analysis_and_usage.md)：官方实物桌布 5 大分区真实用途与空间流转规约。
- 📄 [Stage_A_Rules_Spec.md](file:///e:/GameStudyProject/EternalDecks/docs/Stage_A_Rules_Spec.md)：关卡 A（自然之星）官方规则、6 大星星夺取条件与工程规格书。
- 📄 [Eternals_Master_Data_Spec.md](file:///e:/GameStudyProject/EternalDecks/docs/Eternals_Master_Data_Spec.md)：全 12 位永恒者（含专属 8 张卡牌构成、`▲` 场地诅咒与能力卡）终极数据字典。
- 📄 [Dual_Color_Card_Specification.md](file:///e:/GameStudyProject/EternalDecks/docs/Dual_Color_Card_Specification.md)：双色卡牌对角分割与旋转 180 度选择左右相邻颜色机制规范。
- 📄 [Eternal_Card_Design_Specification.md](file:///e:/GameStudyProject/EternalDecks/docs/Eternal_Card_Design_Specification.md)：永恒者卡牌正反面视觉构图与 Godot 4 控件树规范。
- 📄 [Action_Specification.md](file:///e:/GameStudyProject/EternalDecks/docs/Action_Specification.md)：核心三大行动（出牌/制宝/传牌）事务原子性与专属 Resolver 规约。
- 📄 [Architecture_Spec_v2.1.md](file:///e:/GameStudyProject/EternalDecks/docs/Architecture_Spec_v2.1.md)：底层核心架构规约（模型解耦、CardZones 唯一归属不变量）。
- 📄 [Rule_Traceability_Matrix.md](file:///e:/GameStudyProject/EternalDecks/docs/Rule_Traceability_Matrix.md)：官方规则追踪矩阵（R-001 ~ R-025 项测试覆盖对齐表）。

---

### 3. 多 Agent 协同流转与交接纲要 (Agent Collaboration & Handovers)
- 📄 [Agent_Collaboration_Guide.md](file:///e:/GameStudyProject/EternalDecks/docs/Agent_Collaboration_Guide.md)：多 Agent 分工机制与协作流水线手册。
- 📄 [Design_Agent_Handover_Spec.md](file:///e:/GameStudyProject/EternalDecks/docs/Design_Agent_Handover_Spec.md)：主控 Agent 交付给设计 Agent 的资产索引与设计任务纲要。
- 📄 [Agent2_Handover_Prompt.md](file:///e:/GameStudyProject/EternalDecks/docs/Agent2_Handover_Prompt.md)：Agent 2（核心逻辑）历史交付基准。
- 📄 [Agent3_Handover_Prompt.md](file:///e:/GameStudyProject/EternalDecks/docs/Agent3_Handover_Prompt.md)：Agent 3（测试工程）历史交付基准。
- 📄 [Agent4_Handover_Prompt.md](file:///e:/GameStudyProject/EternalDecks/docs/Agent4_Handover_Prompt.md)：Agent 4（表现层）历史交付基准。

---

### 4. 问题与体验优化追踪 (Defect & Optimization Trackers)
- 📄 [Bug_List.md](file:///e:/GameStudyProject/EternalDecks/docs/Bug_List.md)：缺陷跟踪清册（记录 BUG-001 永恒者全净化星星判定逻辑等）。
- 📄 [Optimization_List.md](file:///e:/GameStudyProject/EternalDecks/docs/Optimization_List.md)：体验优化需求池（收录 OPT-001 ~ OPT-005 代币翻面、心心说明、规则手册等）。
