# 《永恒牌》（Eternal Decks）设计 Agent 职能交接与记忆归档纲要

> **面向对象**：设计 Agent（Design & UI/UX Specialist Agent）  
> **归档目的**：主控 Agent 将当前已确认的全部官方规则、实物桌布、永恒者卡牌、双色卡牌机制等设计资产全面落盘归档，作为设计 Agent 开展工作的工作基石。

---

## 一、 已归档的核心设计资产索引

所有文件均位于 `e:\GameStudyProject\EternalDecks\docs/`，已完成 100% 官方实物校对，绝无虚构内容：

1. **桌面布局与多人规则规约**：
   - 📄 [desktop_analysis_and_usage.md](file:///e:/GameStudyProject/EternalDecks/docs/desktop_analysis_and_usage.md)
   - 包含实物桌布 5 大分区（复苏区、宝石区、关卡板、场地三行、河流弃牌区）的真实功能与 1~4 人运作流。
2. **全 9 位永恒者数据与卡牌规格书**：
   - 📄 [Eternals_Master_Data_Spec.md](file:///e:/GameStudyProject/EternalDecks/docs/Eternals_Master_Data_Spec.md)
   - 包含全 9 位永恒者（凤凰、美人鱼、国王、幽灵、骷髅、女巫、美杜莎、米诺陶、克拉肯）专属 8 张卡牌构成、`▲` 场地诅咒与复苏奖励。
3. **永恒者卡牌视觉与节点树规范**：
   - 📄 [Eternal_Card_Design_Specification.md](file:///e:/GameStudyProject/EternalDecks/docs/Eternal_Card_Design_Specification.md)
   - 包含卡牌正反面同构布局（背面黑白版画/正面全彩）、下半部 2x4 色块矩阵与 Godot 4 Control 控件树。
4. **双色卡牌旋转机制规范**：
   - 📄 [Dual_Color_Card_Specification.md](file:///e:/GameStudyProject/EternalDecks/docs/Dual_Color_Card_Specification.md)
   - 包含对角分色、旋转 180 度选择左右相邻颜色以解决互斥的规则模型与交互规范。
5. **官方规则全集中英对照规范**：
   - 📄 [Eternal_Decks_Official_Rulebook_EN_CN.md](file:///e:/GameStudyProject/EternalDecks/docs/official_rules/Eternal_Decks_Official_Rulebook_EN_CN.md)

---

## 二、 设计 Agent 核心职责范围 (Scope of Responsibility)

设计 Agent 将全权接管以下工作，主控 Agent 仅负责把控架构一致性与最终验收：

1. **桌面 16:9 电子化重构与视觉美学设计**：
   - 针对 1920x1080 宽屏，将实体桌布适配为沉浸式远古仪式牌桌；
   - 顶部“复苏区域（Revival Area）”的诸神殿常驻展示与悬停透视交互；
   - 左侧宝石工坊与右侧关卡板块的 UI 布局细化；
   - 场地三行（山脉/洞穴/营地）与河流的流光着色器与视觉反馈。
2. **卡牌表现层设计 (Card Presentation)**：
   - 纯代码/着色器程序化绘制（无外部图片贴图要求下的矢量美学）；
   - 永恒者卡牌视图（`EternalCardView`）的正反面全彩/黑白切换与 2x4 牌组色块渲染；
   - 双色卡牌的 180 度平滑翻转旋转动效（R 键/滚轮操作体验）；
   - 数字与几何图腾的排版微调。
3. **交互手感与仪式动效 (Juiciness & Game Feel)**：
   - 出牌拖拽时的桌面合法槽位智能金色吸附与非法锁闭红光；
   - 填满一行时，永恒者飞升入驻顶部复苏神座与 8 张牌切入玩家牌库的爽快演出；
   - 4th Lap 满圈关行时的石门轰鸣落下或铁链封锁特效；
   - 公共心心代币的双面物理翻转动效。
