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
        """更新任务基础属性（标题、描述、优先级、是否完成等）"""
        return self.client.request("POST", f"/tasks/{task_id}", updates)

    def move_to_bucket(self, task_id: int, bucket_id: int, project_id: int = 2, view_id: int = 12) -> dict:
        """将任务移动至指定泳道（必须传递 project_view_id 以准确更新泳道映射索引）"""
        return self.client.request(
            "POST",
            f"/projects/{project_id}/views/{view_id}/buckets/{bucket_id}/tasks",
            {"task_id": task_id, "project_view_id": view_id}
        )

    def assign(self, task_id: int, user_id_or_username) -> dict:
        """指派任务负责人（支持传入 user_id 或 username 或 role）"""
        from .identity import get_user_id_for_agent
        if isinstance(user_id_or_username, int):
            uid = user_id_or_username
        else:
            uid = get_user_id_for_agent(str(user_id_or_username))
        return self.client.request("PUT", f"/tasks/{task_id}/assignees", {"user_id": uid})

    def unassign(self, task_id: int, user_id_or_username) -> dict:
        """移除任务负责人"""
        from .identity import get_user_id_for_agent
        if isinstance(user_id_or_username, int):
            uid = user_id_or_username
        else:
            uid = get_user_id_for_agent(str(user_id_or_username))
        return self.client.request("DELETE", f"/tasks/{task_id}/assignees/{uid}")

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
