"""
workflow.py - 七泳道工作流转与敏捷协同业务层
"""

BUCKET_NAME_TO_ID = {
    "01 待分析": 41,
    "02 分析设计": 42,
    "03 待开发": 43,
    "04 开发中": 44,
    "05 待验证": 45,
    "06 验证中": 46,
    "07 已完成": 47,
}

BUCKET_WIP_LIMITS = {
    41: 0,
    42: 5,
    43: 0,
    44: 5,
    45: 3,
    46: 3,
    47: 0,
}

class WorkflowAPI:
    def __init__(self, client):
        self.client = client

    def get_bucket_id(self, bucket_name: str) -> int:
        for name, bid in BUCKET_NAME_TO_ID.items():
            if bucket_name in name:
                return bid
        raise ValueError(f"未知泳道名称: {bucket_name}")

    def safe_move_task(self, task_id: int, target_bucket_id: int, project_id: int = 2, view_id: int = 12) -> dict:
        """
        具备 WIP Limit 预检的安全流转：
        如果目标泳道已满且存在 WIP 限制，抛出异常阻断，避免看板拥堵。
        """
        exceeded, count, limit = self.client.buckets.check_wip_limit(target_bucket_id, project_id, view_id)
        if exceeded:
            raise RuntimeError(
                f"目标泳道 (ID: {target_bucket_id}) 已达在办上限 (WIP: {count}/{limit})，流转被阻断！请等待前序任务出池。"
            )
        return self.client.tasks.move_to_bucket(task_id, target_bucket_id, project_id, view_id)

    def transition_to_design(self, task_id: int) -> dict:
        """移入 02 分析设计（指派 designer_agent，检查 WIP: 5）"""
        target_bid = BUCKET_NAME_TO_ID["02 分析设计"]
        self.safe_move_task(task_id, target_bid)
        self.client.tasks.claim_task(task_id)
        return self.client.tasks.get_task(task_id)

    def transition_to_dev_ready(self, task_id: int) -> dict:
        """移入 03 待开发（释放设计负责人，移除 STATUS-NEEDS-DESIGN，添加 STATUS-READY-DEV）"""
        target_bid = BUCKET_NAME_TO_ID["03 待开发"]
        self.safe_move_task(task_id, target_bid)
        # 释放设计阶段负责人，进入公共待开发就绪池
        task = self.client.tasks.get_task(task_id)
        for a in task.get("assignees", []) or []:
            try:
                self.client.tasks.unassign(task_id, a["id"])
            except Exception:
                pass
        try:
            self.client.labels.remove_label_from_task(task_id, "STATUS-NEEDS-DESIGN")
        except Exception:
            pass
        try:
            self.client.labels.add_label_to_task(task_id, "STATUS-READY-DEV")
        except Exception:
            pass
        return self.client.tasks.get_task(task_id)

    def transition_to_dev_in_progress(self, task_id: int) -> dict:
        """移入 04 开发中（检查 WIP: 5，认领任务）"""
        target_bid = BUCKET_NAME_TO_ID["04 开发中"]
        self.safe_move_task(task_id, target_bid)
        self.client.tasks.claim_task(task_id)
        return self.client.tasks.get_task(task_id)

    def transition_to_qa_ready(self, task_id: int) -> dict:
        """移入 05 待验证（释放开发负责人，添加 STATUS-READY-QA）"""
        target_bid = BUCKET_NAME_TO_ID["05 待验证"]
        self.safe_move_task(task_id, target_bid)
        task = self.client.tasks.get_task(task_id)
        for a in task.get("assignees", []) or []:
            try:
                self.client.tasks.unassign(task_id, a["id"])
            except Exception:
                pass
        try:
            self.client.labels.add_label_to_task(task_id, "STATUS-READY-QA")
        except Exception:
            pass
        return self.client.tasks.get_task(task_id)

    def transition_to_qa_in_progress(self, task_id: int) -> dict:
        """移入 06 验证中（检查 WIP: 3，指派 qa_agent）"""
        target_bid = BUCKET_NAME_TO_ID["06 验证中"]
        self.safe_move_task(task_id, target_bid)
        self.client.tasks.claim_task(task_id)
        return self.client.tasks.get_task(task_id)

    def transition_to_done(self, task_id: int) -> dict:
        """移入 07 已完成（标记 done = true）"""
        target_bid = BUCKET_NAME_TO_ID["07 已完成"]
        self.safe_move_task(task_id, target_bid)
        self.client.tasks.update_task(task_id, {"done": True})
        return self.client.tasks.get_task(task_id)
