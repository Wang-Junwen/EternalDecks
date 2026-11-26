# 模型与额度分配指南（Pro 年费套餐）

> 更新日期：2026-11-27  
> 适用对象：Coordinator 主会话与全部子 Agent  
> 核心原则：**规划用高档位，执行用低档位；额度是每周共享池，优先省额度。**

## 一、背景与约束

- 套餐：Google AI Pro 年费。额度为**每周共享池**，另有 5 小时滚动桶。
- 实测：重置当天**全程使用 Neon 执行**，约 2 小时消耗 25%。这是不合理的用法（Neon 不应做执行），不代表采用本方案后的常态消耗。
- 参考线：日均消耗 ≤ 14%（约 7 天用满）。待采用 Orchestrator + Hydrogen 方案实测 2 小时后，再校准本数值。
- 子 Agent 文件中的 `model:` 只接受档位，实测对应关系如下：

| 档位 | 实际型号 |
|---|---|
| `flash` | `gemini-4-hydrogen-tiered-high` |
| `pro` | `gemini-4-hydrogen-tiered-xhigh` |
| `inherit` | 沿用主会话当前所选模型 |

> `pro` 不是 Neon 或 Carbon，只是 Hydrogen 的最高思考档位。

## 二、主会话模式

| 场景 | 模型 |
|---|---|
| 规划、分诊、审查、合并、写 PRD 派单 | **Orchestrator**（Neon 规划 + Hydrogen 执行） |
| 杂务、查状态、简单问答 | **Hydrogen medium** |
| 禁止 | 长期以 Carbon / Neon 的 high 作主会话 |

## 三、子 Agent 档位（`.agents/agents/`）

| Agent | 档位 | 类别 |
|---|---|---|
| coordinator | `inherit` | 规划（跟随主会话） |
| bug-analyst | `pro` | 规划（RCA） |
| designer | `flash` | 规划（PRD）；质量不稳时改 `pro` |
| core-dev | `flash` | 执行 |
| ui-dev | `flash` | 执行 |
| bugfixer | `flash` | 执行 |
| qa | `flash` | 执行 |

## 四、升档规则（仅按需，用完即关）

触发条件任一满足：
1. RCA 反复无法定位根因；
2. 同一任务连续 2 次 `QA-FAIL`；
3. 跨多模块的大型新机制，Hydrogen 反复失败。

做法：开**独立会话**，用 `CreateConversation` 指定具体型号 ID，任务完成后归档或删除。

| 用途 | 型号 ID |
|---|---|
| 疑难 RCA | `gemini-4-carbon-medium` |
| 复杂跨模块开发 | `gemini-4-neon-high` |

> 型号 ID 格式为 `<型号>-<档位>`；Neon 在 API 中只有 `low` / `high`。  
> 每周升档不超过 1～2 次。

## 五、额度纪律

1. **不限制并行数**：并行只改变消耗速度，不改变总消耗；限制并行只会拉长完成时间。遵循 AGENTS.md 的 WIP 上限即可。若收到 429（5 小时桶被撞），暂缓新任务，等待滚动桶回填。Neon 不用于执行。
2. 每天开工前查看额度；当天已用 > 14% 时，只做必要任务。
3. 规划产出（PRD / RCA）必须写到具体文件、字段与验收标准，保证低档位可稳定执行。
4. QA 与开发使用不同的思考档位，保持验证独立。
5. 避免使用 Argon（预计 12 月 30 日下线）。

## 六、待观察项

- 各档位实际额度消耗倍率（以额度页面为准）。
- Orchestrator 是否真能省额度，建议连续观察 2～3 天后微调本表。
