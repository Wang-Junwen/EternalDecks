# 《永恒牌》系统审查报告标准模板 (Review Template)

> **责任角色**：审查 Agent (Lead System & Architecture Auditor)  
> **存放路径**：`docs/reviewer/<审查对象名称>_Review_Report.md`  
> **审查基准**：严格对照 `docs/official_rules/` 官方定本与工程规范  

---

## 1. 总体评审裁决 (Verdict)
- **审查对象**：[例如：`docs/designer/Master_Design_Spec_SceneFlow_And_StageA.md`]
- **审查日期**：YYYY-MM-DD
- **评审结论**：`[ 🟢 通过 (Approved) / 🟡 有条件通过 (Conditionally Approved - 需修改) / 🔴 驳回重构 (Rejected) ]`
- **综合评分**：`[ 0 ~ 100 ]`
- **核心裁决简述**：一句话概括方案的核心价值与主要缺陷。

---

## 2. 卓越设计亮点 (Highlights & Strengths)
- [亮点 1]：描述契合官方原著精神、架构优雅或交互出色的地方。
- [亮点 2]：...

---

## 3. 致命缺陷与规则偏差 (Critical Flaws & Rule Deviations)
> 任何违背官方 27 张说明书母本、存在逻辑硬伤或导致程序崩溃/死局的问题列于此。

| 缺陷编号 | 所在文档章节 | 缺陷描述（官方说明书冲突 / 逻辑错误） | 强制整改方案 |
| :---: | :--- | :--- | :--- |
| **C-01** | § X.X | 描述违背了说明书某项规则或存在逻辑死锁 | 明确正确的修改方式 |
| **C-02** | § X.X | ... | ... |

---

## 4. 极端边界与死局漏洞 (Corner Cases & Deadlocks)
> 针对卡牌游戏特有的卡手、无合法行动、异常流转等边缘情况进行推演。

- [边界 1]：当全队心心为 0 且无合法手牌可出时的判负处理；
- [边界 2]：多目标选择时的消歧机制；
- [边界 3]：网络断线/换人遮罩中的脏状态保护。

---

## 5. UI/UX 空间与手感建议 (UX & Game Feel Improvements)
- 16:9 宽屏布局的视觉平衡与信息密度建议；
- 卡牌拖拽、吸附、旋转与音画反馈（Juiciness）微调建议。

---

## 6. 面向开发/修复的整改任务清单 (Actionable Checklist)
- [ ] `[CRITICAL]` 任务描述 1（指派角色：Designer / Developer）
- [ ] `[CRITICAL]` 任务描述 2
- [ ] `[MINOR]` 优化建议 1
