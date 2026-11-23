"""
relations.py - 任务依赖与关联管理
"""

class RelationsAPI:
    def __init__(self, client):
        self.client = client

    def get_relations(self, task_id: int) -> dict:
        """获取任务关联（从 task 详情中的 related_tasks 读取）"""
        task = self.client.tasks.get_task(task_id)
        return task.get("related_tasks", {}) or {}

    def create_relation(self, base_task_id: int, other_task_id: int, relation_kind: str = "blocked") -> dict:
        """
        创建任务关联。
        relation_kind 常见值:
        - "blocked": base_task 被 other_task 阻塞
        - "blocks": base_task 阻塞 other_task
        - "subtask": other_task 是 base_task 的子任务
        - "parenttask": other_task 是 base_task 的父任务
        - "relates": 互相相关
        """
        payload = {
            "other_task_id": other_task_id,
            "relation_kind": relation_kind
        }
        return self.client.request(
            "PUT",
            f"/tasks/{base_task_id}/relations",
            payload
        )

    def delete_relation(self, base_task_id: int, other_task_id: int, relation_kind: str = "blocked") -> dict:
        """移除任务关联"""
        return self.client.request(
            "DELETE",
            f"/tasks/{base_task_id}/relations/{relation_kind}/{other_task_id}"
        )

    def is_task_blocked(self, task_id: int) -> tuple:
        """
        检查任务是否存在未完成的阻塞项依赖。
        返回: (is_blocked, blocking_tasks_list)
        """
        relations = self.get_relations(task_id)
        # 查找被哪些任务阻塞 (blocked by)
        blocked_by = relations.get("blocked", [])
        active_blockers = []
        for blocker in blocked_by:
            if not blocker.get("done", False):
                active_blockers.append(blocker)
        return (len(active_blockers) > 0, active_blockers)
