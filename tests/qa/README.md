# QA 专属独立验收与全局打压套件目录

> **负责人**：`qa_agent` (QA)  
> **核心定位**：独立质量验证、系统端到端对战仿真与极端边界打压测试。

### 涵盖范围：
- 完整多回合对战状态机生命周期与事件流仿真（如 `test_full_game_simulation.gd`）；
- 极端边界与死锁打压测试（如 `test_deadlock_and_defeat_simulation.gd`）；
- 核心 UI 与交互时序流程模拟（如 `test_ui_gameplay_flow_simulation.gd`）；
- 面向策划 PRD 验收准则的系统走查测试。

### 测试准则：
1. 继承 `res://tests/framework/test_case.gd`；
2. 保持客观独立，以说明书母本与 PRD 准则为铁律；
3. 输出权威质检报告，为 Coordinator 封版归档提供客观依据。
