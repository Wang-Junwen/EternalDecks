# 【规范模板】ED - Development Task Template (标准研发与验收任务模板)

> **适用场景**：Admin / Designer / Core Dev / UI Dev 在创建新功能、重构或通用开发任务时使用。

```markdown
## 1. 任务目标
说明需要解决的问题或实现的功能。

## 2. 来源与背景
- **来源**：Admin / Designer / QA / Bug Analyst / Coordinator
- **母本章节**：docs/official_rules/对应条款
- **关联任务**：#ID

## 3. 需求与预期
- **当前现状**：
- **预期结果**：
- **任务范围 (In Scope)**：
- **非本次范围 (Out of Scope)**：

## 4. 实施方案
- **涉及模块**：Core / UI / Rules / Audio
- **技术方案**：
- **前置依赖**：无阻塞项 / 依赖 #ID
- **接口与规则契约**：定义 GDScript Resource/Dictionary 字段与枚举

## 5. 验收标准
- [ ] 功能符合预期
- [ ] 边界情况正确（空牌库/超上限/异常中断等）
- [ ] 自动化测试全部通过
- [ ] 不破坏现有功能
- [ ] UI 表现与交互手感走查通过（适用时）

## 6. Agent 执行记录
- **主要执行 Agent**：`core_dev_agent` / `ui_dev_agent` / `designer_agent`
- **实施内容**：
- **修改文件**：
- **Git Branch**：`feature/xxx`
- **Commit**：`<hash>`

## 7. QA 验证
- [ ] 单元测试 (Unit Tests)
- [ ] 集成测试 (Integration Tests)
- [ ] 自动化回归 (Regression Tests)
- [ ] UI 表现层检查
- **测试结果**：PASS / FAIL
- **测试报告**：`docs/reviewer/XXX_Report.md`

## 8. Admin 产品验收
- **是否需要 Admin 验收**：是 / 否
- **实机试玩结果**：
- **产品验收结论**：已验收 / 需优化
- **补充意见**：

## 9. 最终交付
- **最终结果**：
- **Release Version**：vX.Y.Z
- **Git Tag**：`vX.Y.Z`
```
