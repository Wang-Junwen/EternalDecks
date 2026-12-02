# 《永恒牌》（Eternal Decks）缺陷追踪中枢指针 (Bug Tracking Pointer)

> **版本**：v2.0（唯一事实来源切换指针）  
> **更新日期**：2026-12-02  
> **维护责任人**：主控主程 (`coordinator_agent`)

---

## 一、 唯一事实来源声明 (Single Source of Truth)

自多 Agent 协同看板规约（`AGENTS.md` v4.0）启用后，**Vikunja Project #2（Eternal Decks 研发看板）** 为全部缺陷（`TYPE-Bug`）与修复任务的唯一权威追踪中枢。

本文件不再作为人工编辑的长篇缺陷流水账使用；所有缺陷的认领、RCA 报告（`【RCA-REPORT】`）、修复提测（`【HANDOFF】`）、QA 验收报告（`【QA-REPORT】`）与封版归档均直接沉淀于 Vikunja Project #2 对应任务卡片。

---

## 二、 历史记录归档位置

- **2026-11-23 之前历史缺陷全量归档（BUG-001 ~ BUG-035，原文 166 KB / 1680 行完整保留）**：  
  [Bug_List_Archive_20261123.md](file:///e:/GameStudyProject/EternalDecks/docs/archive/legacy_coordinator_specs/Bug_List_Archive_20261123.md)

---

## 三、 历史遗留项核查指引 (`BUG-030`)

原归档文档末尾唯一标为 `OPEN` 的遗留条目 **BUG-030（宝石工坊 8 大配方标题/描述与配方 5/7 覆写问题）** 经 `#113` 核查：
1. 当前 `master` 代码已通过 `#105` 将 8 大配方全面迁出至 `data/recipes/recipe_1..8.tres` 与只读索引 `RecipeDatabase.gd`（如 `recipe_5.tres` 已准确定义为「配方 5: 极值献祭：1 张数值为 1 或 9 的卡牌」），原 `BoardView.gd` 硬编码 `recipe_configs` 覆写路径已随 `#104` 拆分彻底移除。
2. Vikunja Project #2 中配方选卡相关缺陷 `#96`（`[bug]宝石模块-配方判断错误`）已于此前修复并通过验收封版（`done = true`）。若实机验收仍发现任何配方文案或 UI 展示偏差，请在 Vikunja Project #2 新建 `TYPE-Bug` 卡片流转处理。
