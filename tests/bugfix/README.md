# Bugfix 专属缺陷防回归测试目录

> **负责人**：`bugfix_agent` (Bugfixer)  
> **核心定位**：针对明确缺陷实施精准修复后的专属自动化防回归测试目录。

### 命名规范：
- 文件命名格式：`test_bug_<id>_<brief_slug>.gd`
- 示例：`test_bug_030_workshop_recipe.gd`

### 测试准则：
1. 继承 `res://tests/framework/test_case.gd`；
2. 修复前必须首先证明该用例发生断言失败（Red）；
3. 修复后重新运行验证用例成功通过（Green）；
4. 仅测试当前 Bug 的触发病灶与直接相关逻辑，保持轻量级（秒级运行）；
5. 严禁在此目录下编写大型全局端到端仿真测试（全局仿真归属于 `tests/qa/`）。
