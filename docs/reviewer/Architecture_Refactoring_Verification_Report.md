# 《永恒牌 Eternal Decks》架构重构合规与破坏性回归质检报告
**审查编号**: `REV-ARCH-20261123-01`  
**专职质检角色**: Architecture Regression & Contract Sentinel (代码质检法官)  
**审查基准**: Commit `c40d29e` ➔ 当前工作区重构代码变更  
**审查判定准则**: 【零功能倒退、零契约破坏、零内存恶化 (Zero Regression)】

---

## 一、审查总结论

### ⚖ 裁决决议：【REJECTED（打回整改）】

> [!CAUTION]
> **一票否决原因**：
> 尽管终端自动化测试套件表面显示“通过: 2015 / 失败: 0 (通过率 100%)”，但经质检探针深度穿透，本次重构**严重违反了“零契约破坏”与“零内存恶化”底线**：
> 1. **公共契约擅自移除**：在拆解“上帝类” `BoardView.gd` 时，将原本既有的 3 个公开查询 API (`get_row_terrain_name`, `get_row_terrain_deck_count`, `get_row_terrain_card`) 与 1 个交互回调 (`_on_use_insight_pressed`) 擅自移除，未提供任何向后兼容的门面（Facade）委托，导致调用方与单元测试在运行时直接触发 **`SCRIPT ERROR: Invalid call. Nonexistent function`**；
> 2. **假绿灯掩盖测试中断**：GDScript 运行时在发生上述 SCRIPT ERROR 后直接中断了当前测试用例函数的后续执行，导致关键业务断言与节点销毁代码（`_unmount_and_free`）被静默跳过，制造了“测试全部变绿”的假象；
> 3. **架构拆解引入循环强引用与内存恶化**：新拆出的 5 大 Presenter (`BoardHandPresenter`, `BoardRevivalCoordinator`, `BoardRiverPresenter`, `BoardTerrainPresenter`, `BoardWorkshopPresenter`) 与父节点 `BoardView` 互相持有强引用，且 `BoardView` 缺乏 `_exit_tree()` 析构与信号解绑逻辑，造成严重的 `ObjectDB` 实例残留与 29 个核心资源泄漏，5 大 Presenter 脚本在引擎退出时全部无法被 GC 回收；
> 4. **事件监听闭包暗病**：在 UI 悬浮检视连接逻辑中，存在使用临时匿名 Callable 进行 `is_connected()` 判定的严重逻辑漏洞，导致事件监听器被重复挂载。

综上所述，当前分支**严禁合并至 master，必须立即打回整改**！

---

## 二、公共 API 契约兼容性清单 (API Contract Audit)

本次重构重点对 `BoardView.gd` 及关联视图组件进行了领域拆解。以下是对各核心类对外公共方法、属性及信号的存留核验明细：

### 1. `BoardView.gd`（牌桌总视图 - 上帝类拆解）
| 接口标识符 | 类型 | 重构前状态 | 重构后状态 | 合规判定 | 破坏性影响与异常现象 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `get_row_terrain_name(row: int) -> String` | Public Method | 存在 | **擅自删除** | ❌ **契约破坏** | `TestUIDifficultyTerrainFlow` 执行报 `SCRIPT ERROR: Invalid call. Nonexistent function 'get_row_terrain_name'`，导致子测试 2 中断！ |
| `get_row_terrain_deck_count(row: int) -> int` | Public Method | 存在 | **擅自删除** | ❌ **契约破坏** | 依赖该 API 的动态牌堆数量查询逻辑失效。 |
| `get_row_terrain_card(row: int) -> Control` | Public Method | 存在 | **擅自删除** | ❌ **契约破坏** | `test_hover_tips_and_terrain_system.gd:372` 报 `SCRIPT ERROR: Invalid call. Nonexistent function 'get_row_terrain_card'`，实体卡槽断言全被跳过！ |
| `_on_use_insight_pressed(seat_id: int) -> void` | Method / Callback | 存在 | **擅自移除** (移入 Presenter) | ❌ **契约破坏** | `test_ui_board_redesign.gd:163` 直接调用该方法测试单人抓牌，报 `Nonexistent function`，后续断言与清理全被跳过！ |
| `pending_revival_row` | Property | 变量 | Getter/Setter 委托 | 🟢 **合规** | 成功委托至 `revival_coordinator.pending_revival_row`。 |
| `pending_revival_candidates` | Property | 变量 | Getter/Setter 委托 | 🟢 **合规** | 成功委托至 `revival_coordinator.pending_revival_candidates`。 |
| `setup(p_engine: GameEngine)` | Public Method | 存在 | 保留 | 🟢 **合规** | 签名与逻辑保持兼容。 |
| `refresh_all()` | Public Method | 存在 | 保留 | 🟢 **合规** | 签名保持兼容。 |
| `show_tooltip(data, pos)` | Public Method | 无 | 新增 | 🟢 **合规** | 悬浮检视统一触发入口。 |
| `hide_tooltip()` | Public Method | 无 | 新增 | 🟢 **合规** | 悬浮检视隐藏入口。 |

### 2. `CardSlot.gd`（插槽组件）
| 接口标识符 | 类型 | 变更内容 | 合规判定 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| `set_card_view(card_view: Control, p_card_id: int = -1)` | Public Method | 增加了可选入参 `p_card_id`（默认值为 `-1`） | 🟢 **合规** | 保持向后兼容，未破坏上层单参调用。 |
| `current_card_id` | Property | 新增属性 `var current_card_id: int = -1` | 🟢 **合规** | 缓存插槽内卡牌 ID，避免重复绑定。 |

### 3. `EternalCardView.gd` & `RevivalAreaView.gd`（永恒者与神殿）
| 类名 | 接口标识符 | 变更内容 | 合规判定 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| `EternalCardView` | `inspect_requested`, `inspect_canceled` | 新增两个 Hover 信号 | 🟢 **合规** | 支持通用 Tooltip 检视。 |
| `EternalCardView` | `build_tooltip_data(state = null)` | 新增工厂方法 | 🟢 **合规** | 生成领域悬浮数据模型。 |
| `RevivalAreaView` | `inspect_requested`, `inspect_canceled` | 新增两个 Hover 信号 | 🟢 **合规** | 神殿槽位检视交互。 |

### 4. `GameState.gd` & `PlayerState.gd`（核心领域模型）
| 类名 | 接口标识符 | 异常现象 | 严重级别 | 根因与规约冲突 |
| :--- | :--- | :--- | :--- | :--- |
| `GameState` | `eternal_card_pools` | `SCRIPT ERROR: Invalid access to property or key 'eternal_card_pools'` (`test_bug_fixes_012_to_024.gd:292`) | 🔴 **严重** | 外部测试访问了未定义的属性，重构未提供别名映射或兼容属性。 |
| `PlayerState` | `hand` | `SCRIPT ERROR: Invalid assignment of property or key 'hand' with value of type 'Array'` (`test_tips_gameplay_logic_verification.gd:205`) | 🔴 **严重** | `PlayerState.hand` 为类型化数组 `Array[int]`，测试赋值普通 `Array` 时被引擎拦截报错。应统一走 `hand_cards` 门面或类型转换。 |

---

## 三、潜在风险与暗病清单 (Latent Bugs & Code Smells)

质检探针对重构代码进行了语义和控制流审查，发现以下虽未在表面中断进程，但极具破坏性的**代码暗病与隐患**：

### 1. 【匿名 Lambda 重复绑定与无法解绑漏洞】
- **代码位置**：[BoardView.gd](file:///e:/GameStudyProject/EternalDecks/scenes/board/BoardView.gd#L700-L704)
```gdscript
# scenes/board/BoardView.gd:700-704
var bound_id: Variant = r_id
var bound_btn: Button = btn
if not btn.mouse_entered.is_connected(func(): _on_recipe_btn_hovered(bound_id, bound_btn)):
	btn.mouse_entered.connect(func(): _on_recipe_btn_hovered(bound_id, bound_btn))
if not btn.mouse_exited.is_connected(hide_tooltip):
	btn.mouse_exited.connect(hide_tooltip)
```
- **暗病机理**：
  在 GDScript 中，表达式 `func(): ...` 在每次求值时都会**即时实例化一个全新的 `Callable` 闭包对象**。因此，`btn.mouse_entered.is_connected(func(): ...)` 永远返回 `false`！
  只要 `_setup_hover_tips()` 或 `_do_setup()` 被再次调用（例如对局重置、重新加载牌桌），该按钮的 `mouse_entered` 信号就会被**无限次叠加重复连接**！当玩家鼠标滑过配方按钮时，将并发触发多次事件，同时产生大量无法释放的悬挂闭包！
- **修复方案**：禁止在 `is_connected` 中使用匿名闭包。应使用预定义具名方法或自定义 Callable 引用绑定，或在重新初始化时显式清理连接。

---

### 2. 【核心引擎全局事件监听 Callable 不匹配与重复挂载风险】
- **代码位置**：[BoardView.gd](file:///e:/GameStudyProject/EternalDecks/scenes/board/BoardView.gd#L212-L213)
```gdscript
# scenes/board/BoardView.gd:212-213
var ev := engine.get_events()
if not ev.turn_started.is_connected(refresh_all):
	ev.turn_started.connect(func(_seat, _turn): refresh_all())
```
- **暗病机理**：
  防御检查写的是 `is_connected(refresh_all)`，但实际连接的却是匿名闭包 `func(_seat, _turn): refresh_all()`。下一次检查时，`is_connected(refresh_all)` 仍然为 `false`，导致重复连接。

---

### 3. 【`UniversalHoverTooltip.hide_tooltip()` 缺少入树防御】
- **代码位置**：[UniversalHoverTooltip.gd](file:///e:/GameStudyProject/EternalDecks/scenes/ui/UniversalHoverTooltip.gd#L311-L322)
```gdscript
# scenes/ui/UniversalHoverTooltip.gd:317
fade_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
```
- **暗病机理**：
  未对 `if not is_inside_tree(): return` 进行防御。如果组件在未入树或正在出树时触发 `hide_tooltip()`，Godot 4 引擎将抛出 `ERROR: Cannot create Tween when not inside tree` 严重引擎故障。

---

### 4. 【测试用例中断导致的“假绿灯”欺骗 (Bailout on SCRIPT ERROR)】
- **现象还原**：
  在运行 `tests/unit/test_ui_board_redesign.gd:163` 时：
  ```gdscript
  # test_ui_board_redesign.gd:163
  board._on_use_insight_pressed(0) # 触发 SCRIPT ERROR: Nonexistent function
  assert_equal(golem_a.insight_tokens, 1, ...) # 解释器已终止函数，此处断言未执行！
  assert_equal(golem_a.hand.size(), initial_hand_count + 1, ...) # 未执行！
  assert_equal(st.current_seat_id, 0, ...) # 未执行！
  await _unmount_and_free(board) # 未执行！节点残留于 SceneTree 导致内存泄漏！
  ```
- **严重后果**：测试套件在控制台标记了 `SCRIPT ERROR`，但没有统计为断言失败，导致最终 Runner 误判为 `100% 通过`，实则核心断言未覆盖！

---

## 四、内存健康度指标对比与泄漏探针 (Memory & Leak Analysis)

### 1. 退出时引擎警告指标
在无头模式全量测试运行结束时，底层引擎捕获的泄漏警告数据如下：

```text
WARNING: 722 RIDs of type "CanvasItem" were leaked.
   at: _free_rids (servers/rendering/renderer_canvas_cull.cpp:2679)
ERROR: 15 RID allocations of type 'PN13RendererDummy14TextureStorage12DummyTextureE' were leaked at exit.
ERROR: 104 RID allocations of type 'PN18TextServerAdvanced22ShapedTextDataAdvancedE' were leaked at exit.
ERROR: 2 RID allocations of type 'PN18TextServerAdvanced12FontAdvancedE' were leaked at exit.
WARNING: ObjectDB instances leaked at exit (run with --verbose for details).
   at: cleanup (core/object/object.cpp:2378)
ERROR: 29 resources still in use at exit (run with --verbose for details).
   at: clear (core/io/resource.cpp:614)
```

### 2. 深入排查：未释放资源堆栈分析
通过 `--verbose` 探针深入提取，退出时依然驻留在内存中的 29 个资源中，**本次重构拆解的新增脚本全部在列**：

```text
> Resource still in use: res://scenes/board/presenters/BoardTerrainPresenter.gd (GDScript)
> Resource still in use: res://scenes/board/presenters/BoardRiverPresenter.gd (GDScript)
> Resource still in use: res://scenes/board/presenters/BoardWorkshopPresenter.gd (GDScript)
> Resource still in use: res://scenes/board/presenters/BoardHandPresenter.gd (GDScript)
> Resource still in use: res://scenes/board/presenters/BoardRevivalCoordinator.gd (GDScript)
> Resource still in use: res://scenes/board/BoardView.gd (GDScript)
> Resource still in use: res://scenes/ui/UniversalHoverTooltip.gd (GDScript)
> Resource still in use: res://scenes/components/TerrainCardSlot.gd (GDScript)
```

### 3. 内存恶化根因剖析：架构循环强引用闭环

```mermaid
graph LR
    subgraph Cyclic_Leak [循环强引用内存泄漏网]
        BV["BoardView (Control 节点)"] -->|"强引用持有"| TP["BoardTerrainPresenter (RefCounted)"]
        BV -->|"强引用持有"| HP["BoardHandPresenter (RefCounted)"]
        BV -->|"强引用持有"| WP["BoardWorkshopPresenter (RefCounted)"]
        BV -->|"强引用持有"| RP["BoardRiverPresenter (RefCounted)"]
        BV -->|"强引用持有"| RC["BoardRevivalCoordinator (RefCounted)"]
        
        TP -->|"var view: BoardView (强引用)"| BV
        HP -->|"var view: BoardView (强引用)"| BV
        WP -->|"var view: BoardView (强引用)"| BV
        RP -->|"var view: BoardView (强引用)"| BV
        RC -->|"var view: BoardView (强引用)"| BV
    end
    
    GE["GameEvents (全局事件总线)"] -->|"匿名 Lambda 闭包捕获 self"| BV
```

1. **Presenter 与 View 双向强引用**：
   `BoardView`（Control 节点）持有 5 个 Presenter 的成员变量；而每个 Presenter 内部均直接声明了 `var view: BoardView`，并在 `setup()` 中将 `view = p_view` 强行绑定。在 Godot 4 中，这构成了典型的 `Node ⟷ RefCounted` 循环强引用。
2. **缺乏 `_exit_tree()` 析构解绑**：
   `BoardView.gd` 全篇**未实现 `_exit_tree()` 或 `_notification(NOTIFICATION_PREDELETE)`**。当父节点或场景被释放时，没有将 `view = null` 或 `terrain_presenter = null`，导致该网状引用的引用计数永远无法降为 0！
3. **事件总线匿名闭包强捕获**：
   `BoardView` 向 `engine.get_events()` 注册了多个匿名 Lambda 回调，闭包隐式强捕获了 `self`（BoardView）。在未显式 `disconnect()` 的情况下，即使场景树根节点清空，只要引擎事件总线存活，整个 `BoardView` 及其子节点树将永远驻留在 ObjectDB 中，导致大量的 `CanvasItem`（722 个）与纹理（15 个）在进程退出时被报告严重泄漏！

---

## 五、整改行动指南 (Remediation Actions)

开发团队必须严格完成以下整改，方可重新提请质检：

### 1. 补齐 `BoardView` 门面委托方法 (Restore Public Contract Facades)
在 `scenes/board/BoardView.gd` 中恢复以下公共接口，透传给对应的 Presenter：
```gdscript
## 【向后兼容委托门面】获取指定行当前地形名称
func get_row_terrain_name(row: int) -> String:
	if terrain_presenter and terrain_presenter.has_method("get_row_terrain_name"):
		return terrain_presenter.get_row_terrain_name(row)
	if engine == null or engine.get_state() == null or engine.get_state().field == null:
		return ""
	var t_id: StringName = engine.get_state().field.get_row_terrain(row)
	var cfg: Dictionary = TERRAIN_DISPLAY_CONFIG.get(t_id, {})
	return cfg.get("title", String(t_id))

## 【向后兼容委托门面】获取指定行地形牌堆剩余数量
func get_row_terrain_deck_count(row: int) -> int:
	if engine == null or engine.get_state() == null or engine.get_state().field == null:
		return 0
	return engine.get_state().field.get_remaining_terrain_count(row)

## 【向后兼容委托门面】获取指定行地形卡展示节点 (返回实体 TerrainCardSlot)
func get_row_terrain_card(row: int) -> Control:
	_ensure_nodes()
	if row >= 0 and row < row_terrain_tags.size():
		return row_terrain_tags[row]
	return null

## 【向后兼容委托门面】单人模式洞察圆片免费抓牌交互
func _on_use_insight_pressed(seat_id: int) -> void:
	if hand_presenter and hand_presenter.has_method("_on_use_insight_pressed"):
		hand_presenter._on_use_insight_pressed(seat_id)
```

### 2. 破除 Presenter 循环强引用与实现 `_exit_tree()`
1. 将 5 大 Presenter 中的 `var view: BoardView` 修改为**弱引用**或提供明确的 `dispose()` 清理方法：
   ```gdscript
   # 在各 Presenter 中
   func dispose() -> void:
       view = null
   ```
2. 在 `BoardView.gd` 中严格实现 `_exit_tree()`：
   ```gdscript
   func _exit_tree() -> void:
       # 1. 彻底解绑引擎事件
       if engine != null and engine.get_events() != null:
           var ev := engine.get_events()
           # 显式 disconnect 所有连接
       # 2. 销毁 Presenter 强引用
       if terrain_presenter and terrain_presenter.has_method("dispose"):
           terrain_presenter.dispose()
       terrain_presenter = null
       river_presenter = null
       workshop_presenter = null
       hand_presenter = null
       revival_coordinator = null
   ```

### 3. 修复匿名 Lambda 信号绑定与类型化赋值
1. 重构 `BoardView._setup_hover_tips()`，消除 `is_connected(func(): ...)` 的语法逻辑错误，使用带参具名函数或绑定对象；
2. 修复 `test_tips_gameplay_logic_verification.gd:205`，避免对类型化 `Array[int]` 属性赋予非类型化数组；
3. 为 `GameState` 提供 `eternal_card_pools` 的向后兼容属性或调整废弃测试。

---

**报告签发人**: 《永恒牌 Eternal Decks》架构质检官 (Architecture Regression & Contract Sentinel)  
**签发日期**: 2026-11-23  
**状态**: 🔴 **REJECTED (整改打回)**
