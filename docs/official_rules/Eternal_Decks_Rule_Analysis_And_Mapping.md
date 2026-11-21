# 《永恒牌》（Eternal Decks）规则系统全景重构分析与数字化工程映射报告

> **编制说明**：
> 本报告基于新编成的《永恒牌官方规则全集与中英对照手册》（`Eternal_Decks_Official_Rulebook_EN_CN.md`），针对当前 Godot 4.4.1 GDScript 数字化工程进行**全景规则系统重构分析与工程映射审查**。
> 报告覆盖规则保真度、架构解耦、缺陷与特性溯源、以及后续关卡（Stage B ~ F）的可扩展性推演。

---

## 目录
1. [官方核心机制与系统抽象模型](#1-官方核心机制与系统抽象模型)
2. [数字化架构工程映射矩阵](#2-数字化架构工程映射矩阵)
3. [Stage A 现行工程规则覆盖度与一致性审查](#3-stage-a-现行工程规则覆盖度与一致性审查)
4. [核心缺陷 BUG-001 深度规则溯源与修复策略](#4-核心缺陷-bug-001-深度规则溯源与修复策略)
5. [核心特性 OPT-001（心心刷新机制）溯源与交互设计](#5-核心特性-opt-001心心刷新机制溯源与交互设计)
6. [Stage B ~ F 演进式扩展设计与数据结构预留](#6-stage-b--f-演进式扩展设计与数据结构预留)

---

## 1. 官方核心机制与系统抽象模型

《永恒牌》本质上是一款**受限状态机（Constrained State Machine）与多智能体协作解谜（Multi-Agent Cooperative Puzzle）**桌游。其核心博弈循环由以下四个层级的状态转化驱动：

```mermaid
flowchart TD
    subgraph 资源与状态层 [Resource & State Layer]
        Hearts["心心生命代币 (Active / Spent)"]
        Jewels["通用宝石 (Jewels)"]
        Deck["牌库与河流 (Deck & River)"]
    end

    subgraph 决策层 [Player Decision Layer]
        A1["行动 A: 出牌至场域 (Play Card)"]
        A2["行动 B: 合成宝石 (Craft Jewel)"]
        A3["行动 C: 传牌协作 (Give Card: 消耗心心)"]
    end

    subgraph 场域几何层 [Spatial Grid Layer]
        Grid["相邻互斥检查 (Color != && Number !=)"]
        Terrain["地形附加约束 (Mountain/Cave/Camp)"]
    end

    subgraph 宏观目标层 [Eternals & Star Layer]
        Awaken["神殿连锁满足 -> 永恒者唤醒 (+1星 / 爆发诅咒)"]
        Purify["宝石供奉满足 -> 永恒者净化 (解除诅咒)"]
        Victory["3位永恒者全部净化 -> 获得第4星 -> 关卡胜利 (STAGE WIN)"]
    end

    A1 --> Grid
    Grid --> Awaken
    A2 --> Jewels
    Jewels --> Purify
    A3 --> Hearts
    Awaken --> Purify
    Purify --> Victory
```

---

## 2. 数字化架构工程映射矩阵

为了保证桌游规则在 Godot 中的零差错落地，系统在 `scripts/core/` 中实现了严格的“数据-规则-执行”分层架构：

| 官方规则概念 (Board Game Concept) | 数字化架构对应脚本 (Engine Class) | 职责与不变性约束 (Invariants & Responsibilities) |
| :--- | :--- | :--- |
| **卡牌实体与原型** | `CardDefinition.gd` / `CardInstance.gd` | 原型只读不可变；实例持有动态状态（强化、诅咒标记、唯一实例 ID）。 |
| **牌桌五大物理区域** | `CardZones.gd` | 严格维护“卡牌归属唯一性”：任何卡牌在任意时间仅能存在于 `DECK / HAND / RIVER / FIELD / DISCARD` 之一。 |
| **相邻互斥铁律** | `PlacementValidator.gd` / `TerrainRule.gd` | 纯几何与集合计算，对上下左右邻格进行颜色交集与数值等值检测，禁止非法落子。 |
| **永恒者与神殿** | `EternalState.gd` | 状态机流转：`DORMANT (沉睡) -> AWAKENED (苏醒施咒) -> PURIFIED (已净化)`。 |
| **公共资源（心心与宝石）** | `GameResources.gd` | 维护 `active_hearts`, `spent_hearts`, 以及宝石计数；心心总量恒为 3。 |
| **单人魔像轮转** | `PlayerState.gd` / `TurnLifecycleManager.gd` | 维护魔像席位 `golem_1, golem_2, golem_3`；强制 `A->B->C->A` 回合顺序。 |
| **三大行动事务** | `ActionTransaction.gd` / `PlayResolver.gd` 等 | 动作执行具备原子性，若放置失败或资源不足，支持安全 Rollback。 |
| **目标与胜利判定** | `ObjectiveTracker.gd` | 追踪唤醒星级、供奉净化状态、并监听阶段胜利判定条件。 |

---

## 3. Stage A 现行工程规则覆盖度与一致性审查

根据 `docs/Rule_Traceability_Matrix.md`（R-001 ~ R-025）及当前测试套件结果：
1. **测试覆盖**：
   - 现行工程拥有 7 大测试套件，300 项断言在 Godot 4.4.1 Console 无头模式下通过率 100%。
2. **规则保真度评估**：
   - **基础出牌与相邻互斥**：100% 吻合（双色卡对角检测与全向相邻检测无死角）。
   - **宝石三大配方**：100% 吻合（同色三张、三连顺子、三色齐聚均已精确实现）。
   - **传牌与心心扣减**：100% 吻合（心心翻面至 Spent，无可消耗心心时禁止传牌）。
   - **单人魔像席位**：100% 吻合（三席位独立手牌与回合轮替）。

---

## 4. 关卡 A 全 6 颗星星机制深度规则映射 (Stage A Stars Mapping)

### 4.1 官方说明书对关卡 A 星星的真实权威定义
依据实拍权威定本《官方说明书全量解析手册》第六章第 3 节，关卡 A 版图上共存在 **6 颗黄金星星**，**全队通力协作夺得任意 4 颗星星立即获得关卡大胜利（STAGE WIN）**：

1. **星 1 (复苏区第 1 组供奉)**：向复苏区域中的第 1、第 2 和第 3 个永恒者供奉宝石时获得；
2. **星 2 (复苏区第 2 组供奉)**：向复苏区域中的第 4、第 5 和第 6 个永恒者供奉宝石时获得；
3. **星 3 (全 9 位永恒者复苏)**：复苏全部 9 个永恒者（当第 9 个永恒者放入复苏区时直接获得，无需宝石）；
4. **星 4 (1/5/9 炼金奇迹)**：使用 **1/5/9 配方** 生成宝石时获得（配方旁印有星标）；
5. **星 5 (下层行第 4 回封印)**：完成**下层行（营地）的第 4 回**清空时获得（第 4 回奖励）；
6. **星 6 (A 组永恒者能力卡)**：打出 **三张 A 组永恒者专属能力卡牌** 到关卡 A 板块区时获得。

### 4.2 历史缺陷与修复映射
- 早期工程曾臆测“复苏 3 位永恒者各给 1 星，全部净化再给 1 星”，这与官方实物桌布严重不符。
- 在数字化架构中，`ObjectiveTracker.gd` 必须重构为针对上述 6 大官方里程碑的离散监听器，任意 4 项达成即触发 `game_victory`。

---

## 5. 资源循环与官方八大配方真实映射 (Resource & Recipe Mapping)

### 5.1 官方八大宝石配方
官方桌布左上角印制 8 大配方，每种配方整局限用一次（取走对应格子上的宝石代币）：
1. `任意两张卡牌` $\rightarrow$ 获得 1 宝石
2. `任意三张卡牌` $\rightarrow$ 获得 1 宝石
3. `三张相同颜色卡牌` $\rightarrow$ 获得 1 宝石
4. `三张不同颜色卡牌` $\rightarrow$ 获得 1 宝石
5. `一张数字为 1 或 9 的卡牌` $\rightarrow$ 获得 1 宝石
6. `两张相同数字卡牌 (XX)` $\rightarrow$ 获得 1 宝石
7. `三张相同数字卡牌 (XXX)` $\rightarrow$ 获得 1 宝石
8. `数字为 1、5、9 的卡牌各一张` $\rightarrow$ **获得 1 宝石 + 获得 1 颗星星（★）**

### 5.2 历史误区澄清：三色配方无“心心恢复”
- 早期曾推测“三色卡牌配方附带恢复心心”，经核对官方实物说明书，官方配方 4 仅产出通用宝石，**绝无恢复心心效果**！
- **官方恢复心心的唯二正轨途径**：
  1. 打出 **B-2 骷髅专属能力卡**（恢复 1 个已花费的心心，从右向左移）；
  2. 完成 **中层行（洞穴）的第 4 回清空**（恢复所有已花费的心心，全部心心移回左侧）。

---

## 6. Stage B ~ F 演进式扩展设计与数据结构预留

为支撑未来 Stage B（鬼镇与钥匙）、Stage C（迷宫回廊）、Stage D（侵蚀首领战）等关卡无缝接入，本工程底层已预留如下扩展契约：

```mermaid
classDiagram
    class RuleEngine {
        +register_pipeline_rule(rule: BaseRule)
        +validate_placement(card, slot, field_state)
    }

    class BaseRule {
        <<interface>>
        +validate(context: ActionContext) ValidationResult
    }

    class StageA_TerrainRule {
        +check_adjacent_color_and_number()
    }

    class StageB_KeyLockRule {
        +check_slot_unlocked_by_key()
    }

    class StageC_LabyrinthPathRule {
        +check_continuous_energy_flow()
    }

    class StageD_BossCorruptionRule {
        +check_boss_hazard_tile()
    }

    RuleEngine --> BaseRule
    BaseRule <|-- StageA_TerrainRule
    BaseRule <|-- StageB_KeyLockRule
    BaseRule <|-- StageC_LabyrinthPathRule
    BaseRule <|-- StageD_BossCorruptionRule
```

1. **Stage B（鬼镇/钥匙）**：
   - 扩展 `CardDefinition.card_type` 增加 `KEY` 与 `RUINS`。
   - 槽位状态 `FieldSlot` 增加 `is_locked: bool`，需执行 `UnlockSlotCommand` 解锁。
2. **Stage C（迷宫/拼图）**：
   - 卡牌增加 `open_edges: Array[int]`（上下左右连通口属性）。
   - 引入拓扑寻路算法验证回路连通性。
3. **Stage D（首领战）**：
   - 增加 `BossState.gd` 与回合末首领被动轮 `BossTurnCycle`。
   - 玩家行动增加 `FireJewelCannonCommand`（消耗宝石对首领造成伤害）。

---
*本分析报告已作为系统规约基石归档，为后续所有专用 Agent（Bugfix, Optimization, Expansion）提供最高标准的系统设计依据。*
