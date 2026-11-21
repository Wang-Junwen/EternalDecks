# 《永恒牌》（Eternal Decks）全永恒者终极数据规格书 (官方说明书 12位大闭环版)

> **数据依据**：依据 `docs/official_rules/永恒牌说明书/` 基础规则第 06、12、18 页及卡牌说明实拍逐字逐句编制。  
> **数据闭环**：全 A、B、C 组共 12 位永恒者（含 A-4 妖精、B-4 吸血鬼、C-4 木乃伊）的**官方诅咒条款**与**专属能力卡牌效果**已全部 100% 录入。

---

## 一、 12 位永恒者完整官方参数大清单

### 1. A 组永恒者（上层行 / 天界与自然）

| 编号 | 名称 | 专属印章 | 官方激活诅咒 (Curse: `▲` 场地区域生效) | 专属能力卡牌效果 (Ability Card Effect) |
| :---: | :---: | :---: | :--- | :--- |
| **A-1** | **凤凰 (Phoenix)** | 展翅火鸟 | `▲ 1 ❌`：整个场地区域禁止出数字 1 | 在关卡 A 打出到关卡板块区（凑齐 3 张 A 组能力卡得 1 星） |
| **A-2** | **美人鱼 (Mermaid)** | 双叉鱼尾 | `▲ 4 ❌`：整个场地区域禁止出数字 4 | 在关卡 A 打出到关卡板块区（凑齐 3 张 A 组能力卡得 1 星） |
| **A-3** | **国王 (King)** | 尊贵王冠 | `▲ 6 ❌`：整个场地区域禁止出数字 6 | 在关卡 A 打出到关卡板块区（凑齐 3 张 A 组能力卡得 1 星） |
| **A-4** | **妖精 (Fairy)** | 展翅双蝶 | `▲ 9 ❌`：整个场地区域禁止出数字 9 | 在关卡 A 打出到关卡板块区（凑齐 3 张 A 组能力卡得 1 星） |

---

### 2. B 组永恒者（中层行 / 鬼镇与幽冥）

| 编号 | 名称 | 专属印章 | 官方激活诅咒 (Curse: `▲` 场地区域生效) | 专属能力卡牌效果 (Ability Card Effect) |
| :---: | :---: | :---: | :--- | :--- |
| **B-1** | **幽灵 (Ghost)** | 鬼火法灵 | `▲ 5 7 ❌`：整个场地区域禁止出数字 5 和 7 | **揭示所有玩家手牌**，直到当前回合结束全队可自由讨论手牌！ |
| **B-2** | **骷髅 (Skeleton)** | 草帽骷髅 | `▲ 2 8 ❌`：整个场地区域禁止出数字 2 和 8 | **恢复 1 个已花费的心（从右向左移）**。 |
| **B-3** | **女巫 (Witch)** | 女巫猫咪 | `▲ 稀有卡 ❌`：整个场地区域禁止打出稀有卡牌 (R牌) | **在不使用数字卡牌、稀有卡牌的情况下，免费生成任意一个宝石**（不可用于 1/5/9 配方）。 |
| **B-4** | **吸血鬼 (Vampire)** | 蝠翼伯爵 | `▲ 紫色卡 ❌`：整个场地区域禁止打出紫色卡牌 | **无能力卡牌**（卡牌效果为空）。 |

---

### 3. C 组永恒者（下层行 / 迷宫与巨兽）

| 编号 | 名称 | 专属印章 | 官方激活诅咒 (Curse: `▲` 场地区域生效) | 专属能力卡牌效果 (Ability Card Effect) |
| :---: | :---: | :---: | :--- | :--- |
| **C-1** | **美杜莎 (Medusa)** | 盘旋魔蛇 | `▲ 红色和红绿双色 ❌`：整个场地禁止打出红色与红/绿双色卡 | **从弃置区域将任意一张稀有卡放回至河流奖励区域**。 |
| **C-2** | **米诺陶 (Minotaur)** | 双斧战牛 | `▲ 蓝色和蓝黄双色 ❌`：整个场地禁止打出蓝色与蓝/黄双色卡 | **将此卡牌与场地上的任意卡牌交换，米诺陶视为一张稀有卡**（不可交换第4回营地奖励卡）。 |
| **C-3** | **克拉肯 (Kraken)** | 多爪巨妖 | `▲ 绿色和红绿双色 ❌`：整个场地禁止打出绿色与红/绿双色卡 | **将当前位于河流的任意两张卡牌加入你的手牌**。 |
| **C-4** | **木乃伊 (Mummy)** | 缠带法老 | `▲ 黄色和蓝黄双色 ❌`：整个场地禁止打出黄色与蓝/黄双色卡 | **从任意玩家的牌库中抽取三张卡牌加入你的手牌**。 |

---

## 二、 程序开发专用 JSON 数据字典 (12位永恒者全收录)

```json
{
  "eternals": {
    "A-1": {
      "id": "A-1", "name": "凤凰", "group": "A", "row": "mountain",
      "curse_scope": "field", "forbidden_numbers": [1], "forbidden_colors": [], "forbidden_types": [],
      "ability": {"type": "stage_a_star_quest", "desc": "在关卡A打入关卡区，集齐3张得1星"}
    },
    "A-2": {
      "id": "A-2", "name": "美人鱼", "group": "A", "row": "mountain",
      "curse_scope": "field", "forbidden_numbers": [4], "forbidden_colors": [], "forbidden_types": [],
      "ability": {"type": "stage_a_star_quest", "desc": "在关卡A打入关卡区，集齐3张得1星"}
    },
    "A-3": {
      "id": "A-3", "name": "国王", "group": "A", "row": "mountain",
      "curse_scope": "field", "forbidden_numbers": [6], "forbidden_colors": [], "forbidden_types": [],
      "ability": {"type": "stage_a_star_quest", "desc": "在关卡A打入关卡区，集齐3张得1星"}
    },
    "A-4": {
      "id": "A-4", "name": "妖精", "group": "A", "row": "mountain",
      "curse_scope": "field", "forbidden_numbers": [9], "forbidden_colors": [], "forbidden_types": [],
      "ability": {"type": "stage_a_star_quest", "desc": "在关卡A打入关卡区，集齐3张得1星"}
    },
    "B-1": {
      "id": "B-1", "name": "幽灵", "group": "B", "row": "cave",
      "curse_scope": "field", "forbidden_numbers": [5, 7], "forbidden_colors": [], "forbidden_types": [],
      "ability": {"type": "reveal_hands", "desc": "揭示所有玩家手牌并允许讨论"}
    },
    "B-2": {
      "id": "B-2", "name": "骷髅", "group": "B", "row": "cave",
      "curse_scope": "field", "forbidden_numbers": [2, 8], "forbidden_colors": [], "forbidden_types": [],
      "ability": {"type": "restore_heart", "desc": "恢复1个已花费的心"}
    },
    "B-3": {
      "id": "B-3", "name": "女巫", "group": "B", "row": "cave",
      "curse_scope": "field", "forbidden_numbers": [], "forbidden_colors": [], "forbidden_types": ["rare"],
      "ability": {"type": "free_jewel", "desc": "不消耗手牌免费生成一个宝石(非1/5/9)"}
    },
    "B-4": {
      "id": "B-4", "name": "吸血鬼", "group": "B", "row": "cave",
      "curse_scope": "field", "forbidden_numbers": [], "forbidden_colors": ["purple"], "forbidden_types": [],
      "ability": {"type": "none", "desc": "无能力卡牌"}
    },
    "C-1": {
      "id": "C-1", "name": "美杜莎", "group": "C", "row": "camp",
      "curse_scope": "field", "forbidden_numbers": [], "forbidden_colors": ["red"], "forbidden_types": ["red_green_dual"],
      "ability": {"type": "recycle_rare_to_river", "desc": "从弃置区放回一张稀有卡到河流奖励区"}
    },
    "C-2": {
      "id": "C-2", "name": "米诺陶", "group": "C", "row": "camp",
      "curse_scope": "field", "forbidden_numbers": [], "forbidden_colors": ["blue"], "forbidden_types": ["blue_yellow_dual"],
      "ability": {"type": "swap_field_card", "desc": "与场上任意卡牌交换位置，自身视为稀有卡"}
    },
    "C-3": {
      "id": "C-3", "name": "克拉肯", "group": "C", "row": "camp",
      "curse_scope": "field", "forbidden_numbers": [], "forbidden_colors": ["green"], "forbidden_types": ["red_green_dual"],
      "ability": {"type": "take_two_river_cards", "desc": "将河流中任意两张卡牌加入手牌"}
    },
    "C-4": {
      "id": "C-4", "name": "木乃伊", "group": "C", "row": "camp",
      "curse_scope": "field", "forbidden_numbers": [], "forbidden_colors": ["yellow"], "forbidden_types": ["blue_yellow_dual"],
      "ability": {"type": "draw_from_any_deck", "desc": "从任意玩家牌库抽取三张卡牌加入手牌"}
    }
  }
}
```
