"""
tasks.py - 任务管理与自主认领机制
"""

class TasksAPI:
    def __init__(self, client):
        self.client = client

    def get_tasks(self, project_id: int = 2) -> list:
        """获取项目全部任务"""
        return self.client.request("GET", f"/projects/{project_id}/tasks")

    def get_task(self, task_id: int) -> dict:
        """获取单个任务完整详情（包含 labels, assignees, related_tasks 等）"""
        return self.client.request("GET", f"/tasks/{task_id}")

    def get_tasks_in_bucket(self, bucket_id: int, project_id: int = 2, view_id: int = 12) -> list:
        """获取指定泳道内的任务列表"""
        view_tasks = self.client.request("GET", f"/projects/{project_id}/views/{view_id}/tasks")
        for b in view_tasks:
            if b.get("id") == bucket_id:
                return b.get("tasks", [])
        return []

    def create_task(self, title: str, description: str = "", bucket_id: int = 41, priority: int = 0, project_id: int = 2, view_id: int = 12) -> dict:
        """创建新任务，并放入指定初始泳道"""
        payload = {
            "title": title,
            "description": description,
            "priority": priority
        }
        task = self.client.request("PUT", f"/projects/{project_id}/tasks", payload)
        task_id = task["id"]
        # 移入初始泳道（默认 41: 01 待分析）
        if bucket_id:
            self.move_to_bucket(task_id, bucket_id, project_id, view_id)
        return self.get_task(task_id)

    def update_task(self, task_id: int, updates: dict) -> dict:
        """
        安全更新任务基础属性（标题、描述、优先级、是否完成等）：
        自动拉取现有任务数据进行字段合并，绝对防止未传入的 description 或 title 被 Vikunja 后端置空！
        【硬性门禁拦截】：若试图将 done 置为 True，必须经过 WorkflowGuard.validate_closing 校验！
        """
        if updates.get("done") is True:
            from .guard import WorkflowGuard
            WorkflowGuard.validate_closing(task_id)

        current = self.get_task(task_id)
        
        # 保护核心基础字段，绝不丢弃用户原始描述
        payload = {
            "title": current.get("title", ""),
            "description": current.get("description", ""),
            "priority": current.get("priority", 0),
            "done": current.get("done", False),
            "due_date": current.get("due_date"),
            "start_date": current.get("start_date"),
            "end_date": current.get("end_date"),
        }
        # 用 updates 覆盖特定字段
        payload.update(updates)
        return self.client.request("POST", f"/tasks/{task_id}", payload)

    def append_description(self, task_id: int, addition: str, section_title: str = "补充说明") -> dict:
        """
        在用户原始描述下方追加内容，绝对保留用户原表述：
        若原始无描述则直接填入，若已有描述则在末尾追加分隔区。
        """
        current = self.get_task(task_id)
        orig_desc = (current.get("description") or "").strip()
        
        if not addition or not addition.strip():
            return current
            
        if orig_desc:
            new_desc = f"{orig_desc}\n\n---\n### 🔍 {section_title}\n{addition.strip()}"
        else:
            new_desc = addition.strip()
            
        return self.update_task(task_id, {"description": new_desc})

    def move_to_bucket(self, task_id: int, bucket_id: int, project_id: int = 2, view_id: int = 12) -> dict:
        """
        将任务移动至指定泳道（必须传递 project_view_id 以准确更新泳道映射索引）
        【硬性门禁拦截】：迁移泳道前强制执行 WorkflowGuard.validate_move_bucket 校验！
        """
        from .guard import WorkflowGuard
        WorkflowGuard.validate_move_bucket(task_id, bucket_id)

        return self.client.request(
            "POST",
            f"/projects/{project_id}/views/{view_id}/buckets/{bucket_id}/tasks",
            {"task_id": task_id, "project_view_id": view_id}
        )

    def assign(self, task_id: int, user_id_or_username) -> dict:
        """
        指派任务负责人（支持传入 user_id 或 username 或 role）
        【硬性门禁拦截】：若指派给 admin，强制执行 WorkflowGuard.validate_assign_user 校验！
        """
        from .identity import get_user_id_for_agent
        if isinstance(user_id_or_username, int):
            uid = user_id_or_username
        else:
            uid = get_user_id_for_agent(str(user_id_or_username))
            
        from .guard import WorkflowGuard
        WorkflowGuard.validate_assign_user(task_id, uid)

        return self.client.request("PUT", f"/tasks/{task_id}/assignees", {"user_id": uid})

    def unassign(self, task_id: int, user_id_or_username) -> dict:
        """移除任务负责人"""
        from .identity import get_user_id_for_agent
        if isinstance(user_id_or_username, int):
            uid = user_id_or_username
        else:
            uid = get_user_id_for_agent(str(user_id_or_username))
        return self.client.request("DELETE", f"/tasks/{task_id}/assignees/{uid}")

    def unassign_all(self, task_id: int) -> list:
        """
        强制解除任务的所有受理人（确保任务关单或移交时责任人清空）：
        自动遍历 assignees 并调用 unassign，防止 Admin 或 Agent 长期滞留为责任人。
        """
        task = self.get_task(task_id)
        assignees = task.get("assignees", []) or []
        removed = []
        for a in assignees:
            uid = a.get("id")
            if uid:
                self.unassign(task_id, uid)
                removed.append(a.get("username", str(uid)))
        return removed

    def archive_and_close_task(self, task_id: int, target_bucket_id: int = 47, project_id: int = 2, view_id: int = 12) -> dict:
        """
        【Coordinator 封版归档刚性原子操作】：
        1. 门禁前置校验：强制执行 WorkflowGuard.validate_closing 校验（未见 ADMIN-已验收 坚决拦截）；
        2. 强制清空任务全部受理人（彻底解除 admin 与研发 agent 挂载）；
        3. 移入主看板归档泳道（默认 47: 06 已完成）；
        4. 标记 done = True；
        5. 物理级跨视图同步：同步将任务在所有关联看板（各类过滤器看板、视图）中的泳道推进至 Done。
        """
        from .guard import WorkflowGuard
        WorkflowGuard.validate_closing(task_id)

        # 1. 强制清空所有受理人
        self.unassign_all(task_id)
        # 2. 移入主看板已完成泳道
        if target_bucket_id:
            self.move_to_bucket(task_id, target_bucket_id, project_id, view_id)
        # 3. 标记完成状态
        res = self.update_task(task_id, {"done": True})
        # 4. 全看板泳道状态同步（防止过滤器看板中残留为 To-Do）
        self.sync_task_kanban_done_buckets(task_id)
        return res

    def sync_task_kanban_done_buckets(self, task_id: int):
        """
        跨视图物理级同步：将已完成任务在所有看板视图中的泳道设置为对应视图的 Done 泳道。
        """
        import os
        import sqlite3
        db_path = os.path.expandvars(r"%LOCALAPPDATA%\Vikunja\vikunja.db")
        if not os.path.exists(db_path):
            return
        conn = sqlite3.connect(db_path)
        cur = conn.cursor()
        try:
            cur.execute("""
            SELECT id, done_bucket_id
            FROM project_views
            WHERE view_kind = 3 AND done_bucket_id IS NOT NULL AND done_bucket_id > 0
            """)
            views = cur.fetchall()
            for pvid, done_bid in views:
                cur.execute("""
                SELECT bucket_id FROM task_buckets
                WHERE task_id = ? AND project_view_id = ?
                """, (task_id, pvid))
                row = cur.fetchone()
                if row:
                    if row[0] != done_bid:
                        cur.execute("""
                        UPDATE task_buckets
                        SET bucket_id = ?
                        WHERE task_id = ? AND project_view_id = ?
                        """, (done_bid, task_id, pvid))
                else:
                    cur.execute("""
                    SELECT 1 FROM task_positions WHERE task_id = ? AND project_view_id = ?
                    """, (task_id, pvid))
                    if cur.fetchone():
                        cur.execute("""
                        INSERT INTO task_buckets (bucket_id, task_id, project_view_id)
                        VALUES (?, ?, ?)
                        """, (done_bid, task_id, pvid))
            conn.commit()
        finally:
            conn.close()

    def sync_all_kanban_views(self):
        """
        全量巡检同步：扫描所有 done = True 的任务，确保其在所有看板视图中都位于 Done 泳道。
        """
        import os
        import sqlite3
        db_path = os.path.expandvars(r"%LOCALAPPDATA%\Vikunja\vikunja.db")
        if not os.path.exists(db_path):
            return
        conn = sqlite3.connect(db_path)
        cur = conn.cursor()
        try:
            cur.execute("""
            UPDATE task_buckets
            SET bucket_id = (
                SELECT pv.done_bucket_id FROM project_views pv WHERE pv.id = task_buckets.project_view_id
            )
            WHERE task_id IN (SELECT id FROM tasks WHERE done = 1)
              AND project_view_id IN (
                  SELECT id FROM project_views WHERE view_kind = 3 AND done_bucket_id IS NOT NULL AND done_bucket_id > 0
              )
              AND bucket_id != (
                  SELECT pv.done_bucket_id FROM project_views pv WHERE pv.id = task_buckets.project_view_id
              )
            """)
            conn.commit()
        finally:
            conn.close()

    def claim_task(self, task_id: int) -> dict:
        """
        专业 Agent 自主认领任务：
        将当前任务的 Assignee 设置为自身账号，并校验防抢占。
        """
        task = self.get_task(task_id)
        assignees = task.get("assignees", []) or []
        my_username = self.client.username
        
        # 检查是否已被其他人认领
        other_assignees = [a.get("username") for a in assignees if a.get("username") != my_username]
        if other_assignees:
            raise RuntimeError(
                f"任务 #{task_id} 已被 {', '.join(other_assignees)} 认领，无法重复抢占！"
            )
            
        already_assigned = any(a.get("username") == my_username for a in assignees)
        if not already_assigned:
            self.assign(task_id, my_username)
        return self.get_task(task_id)
