# 【RCA-REPORT】Task #68: [Bug] 主流程 - 对局中点击重新开始卡死

- **分析人员**：`bug_analyst_agent`
- **缺陷卡片 ID**：#68
- **所属模块**：UI / Main Controller
- **严重级别**：P0 (阻断)
- **RCA 分类标识**：`PURE_BUG`

---

### 1. 缺陷重现路径
1. **启动场景**：`scenes/main/Main.tscn`，进入任意关卡对局（如 Stage A）。
2. **前置状态**：牌局进行中（任意回合、任意手牌状态）。
3. **关键操作时序**：
   - 点击对局界面右上角 TopBar 的【暂停】按钮（或按键盘 `Esc`）；
   - 界面弹出石板古金质感 `PauseDialog` 菜单；
   - 鼠标点击【重新开始】（`RestartButton`）按钮。
4. **实际现象与错误堆栈**：
   - 游戏窗口卡死无响应或直接闪退崩溃；
   - Godot 控制台抛出致命运行时错误：
     ```text
     Invalid call. Nonexistent function 'reset' in base 'RefCounted (GameEngine.gd)'
     ```

---

### 2. 根因深度剖析
- **涉及核心文件**：
  - `scenes/board/BoardView.gd`（[BoardView.gd#L750-L771](file:///e:/GameStudyProject/EternalDecks/scenes/board/BoardView.gd#L750-L771)）
  - `scenes/main/Main.gd`（[Main.gd#L97-L113](file:///e:/GameStudyProject/EternalDecks/scenes/main/Main.gd#L97-L113)）
  - `scripts/core/engine/GameEngine.gd`
- **关键代码行/逻辑段**：
  在 `scenes/board/BoardView.gd` 中：
  ```gdscript
  func _on_pause_restarted() -> void:
      restart_game_requested.emit() # 1. 同步通知外层 Main 销毁并重建整个场景
      _on_reset_pressed()           # 2. 信号返回后，旧实例继续调用 reset()！

  func _on_reset_pressed() -> void:
      engine.reset()                # 3. 致命调用！GameEngine 根本没有 reset() 方法！
      refresh_all()
      state_machine.cancel_to_idle()
      _on_feedback_updated("牌局已重置回到初始状态。", false)
  ```
- **根本原因**：
  1. **方法不存在导致致命崩溃**：`GameEngine` 继承 `RefCounted`，其公共接口中根本未声明或实现 `reset()` 方法。在 `_on_reset_pressed()` 中调用 `engine.reset()` 直接引发未捕获的运行时方法未找到异常，中断执行。
  2. **信号调用栈与生命周期冲突**：在 `_on_pause_restarted()` 中，第一行先发射了 `restart_game_requested.emit()`。外层 `Main.gd` 监听到该信号后同步执行 `start_gameplay()` -> `_clear_screens()`，将当前包括旧 `BoardView` 在内的所有子节点全部加入 `queue_free()` 销毁队列，并立即实例化了全新的 Engine 和 BoardView。当外层信号响应完毕、控制流回到旧 `BoardView` 的第二行代码 `_on_reset_pressed()` 时，旧 `BoardView` 已经在析构队列中，却继续执行了不存在的 `engine.reset()` 和 `refresh_all()`（在销毁的 UI 树上尝试重绘刷新），造成严重冲突。
  3. **TopBar 重置按钮连锁缺陷**：TopBar 上的 `reset_button`（L710）同样绑定了 `_on_reset_pressed()`，导致点击该按钮同样会直接触发该致命崩溃。
  4. **PauseDialog 宿主归属混乱**：`Main.gd`（L109）和 `BoardView.gd`（L758）两处均独立实例化了 `PauseDialog`，导致两个暂停菜单实例并存，生命周期管理职责模糊。

---

### 3. 改进机会分析 (必填八问)
1. **是否属于真正 Bug**：是（P0 级阻断缺陷）。
2. **根本原因**：`BoardView._on_pause_restarted()` 在通知主控重新开始后多余调用了 `_on_reset_pressed()`，且 `_on_reset_pressed()` 中调用了不存在的 `engine.reset()`。
3. **是否存在设计层面的缺陷**：否。产品设计明确允许玩家中途重开对局。
4. **是否存在技术架构或代码质量问题**：是。`PauseDialog` 生命周期与所有权分散在两个节点；未能遵循“单一事实源”原则；调用不存在的方法暴露了对局重启与重置缺乏集成验证。
5. **是否暴露出现有功能缺口**：是。TopBar 的重置按钮也是直接崩溃的。
6. **是否产生值得考虑的新需求**：否。重启牌局是标准基础能力。
7. **修复必须完成的工作**：
   - 修正 `BoardView.gd` 的 `_on_pause_restarted()`：只发射 `restart_game_requested.emit()`，坚决移除 `_on_reset_pressed()` 调用；
   - 修正 `BoardView.gd` 的 `_on_reset_pressed()`：直接发射 `restart_game_requested.emit()`，彻底移除对不存在的 `engine.reset()` 的调用；
   - 理顺 `PauseDialog` 的宿主权属，避免 Main 与 BoardView 双重弹窗；
   - 编写防回归测试。
8. **可选的技术改进或产品优化**：
   - 若未来需要“保留关卡种子仅重置当前牌局”，可在 `GameEngine` 中正规实现 `reset()` 方法（当前通过全新实例化 Engine 已足够轻量且彻底规避状态脏数据残留）。

---

### 4. 修复与分流建议
- **精准修复建议 (面向 Bugfixer)**：
  1. 在 `scenes/board/BoardView.gd` 中：
     ```gdscript
     func _on_pause_restarted() -> void:
         restart_game_requested.emit()

     func _on_reset_pressed() -> void:
         restart_game_requested.emit()
     ```
  2. 检查并清理 `Main.gd` 与 `BoardView.gd` 中的 `PauseDialog` 冗余创建，统一由 `BoardView` 或 `Main` 其中一方单独全权负责。
- **防回归测试断言设计**：
  在 `tests/bugfix/test_bug_68_restart_game_crash.gd` 中实例化 `BoardView`，模拟触发 `_on_pause_restarted()` 与 `_on_reset_pressed()`，断言 `restart_game_requested` 信号正常发射，且无未捕获异常抛出。
- **建议下一步流转**：
  - [x] 移入 `03 待开发` 由 Bugfixer 直接靶向修复
