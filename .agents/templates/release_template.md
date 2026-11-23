# 【规范模板】Release 版本封版与归档模板

> **适用场景**：`coordinator_agent` 在所有 QA 验收与 Admin 试玩均通过后，执行版本合并与任务关闭时使用。

```markdown
### 🏁 【RELEASE】版本封版与发布归档

- **发布版本**：vX.Y.Z
- **封版负责人**：`coordinator_agent`
- **发布日期**：YYYY-MM-DD
- **关联 Git Tag**：`vX.Y.Z`

#### 1. 本次发布包含内容
- [x] 需求卡片：#ID - 需求标题
- [x] 修复缺陷：#ID - Bug标题
- [x] 优化项目：#ID - 优化标题

#### 2. 三层质量门禁复核
- [x] 自动化回归测试全绿 (`PASS`)
- [x] Admin 实机试玩产品验收通过 (`ADMIN-已验收`)
- [x] Git 分支代码审查完毕且无场景/代码冲突

#### 3. 最终状态
任务验收完毕，分支合并至 `master`，标记 `done = true`，封版归档。
```
