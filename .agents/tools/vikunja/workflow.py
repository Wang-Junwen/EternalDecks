"""
workflow.py - 六泳道生命周期流转与敏捷协同业务层 (6 Lanes Edition)
"""

BUCKET_NAME_TO_ID = {
    "待分析": 41,
    "分析设计": 42,
    "开发": 44,
    "QA 验证": 46,
    "产品验收": 90,
    "已完成": 47,
}

BUCKET_WIP_LIMITS = {
    41: 0,
    42: 5,
    44: 5,
    46: 3,
    90: 0,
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
        """移入 02 分析设计（指派 designer_agent / bug_analyst_agent，检查 WIP: 5）"""
        target_bid = BUCKET_NAME_TO_ID["分析设计"]
        self.safe_move_task(task_id, target_bid)
        self.client.tasks.claim_task(task_id)
        return self.client.tasks.get_task(task_id)

    def transition_to_dev(self, task_id: int, status_label: str = "DEV-READY") -> dict:
        """
        移入 03 开发（检查 WIP: 5）
        若 status_label == 'DEV-READY'，释放前序分析设计负责人，挂载 DEV-READY；
        若开发者领单，打上 DEV-IN-PROGRESS 并认领为 Assignee。
        """
        target_bid = BUCKET_NAME_TO_ID["开发"]
        self.safe_move_task(task_id, target_bid)
        
        # 清理旧开发/QA标签
        for l in ["DEV-READY", "DEV-IN-PROGRESS", "DEV-BLOCKED", "DEV-REVIEW", "STATUS-NEEDS-DESIGN", "STATUS-READY-DEV"]:
            try:
                self.client.labels.remove_label_from_task(task_id, l)
            except Exception:
                pass
                
        try:
            self.client.labels.add_label_to_task(task_id, status_label)
        except Exception:
            pass

        if status_label == "DEV-IN-PROGRESS":
            self.client.tasks.claim_task(task_id)
        elif status_label == "DEV-READY":
            # 释放设计阶段负责人，进入就绪待开发状态
            task = self.client.tasks.get_task(task_id)
            for a in task.get("assignees", []) or []:
                try:
                    self.client.tasks.unassign(task_id, a["id"])
                except Exception:
                    pass
                    
        return self.client.tasks.get_task(task_id)

    def transition_to_qa(self, task_id: int, status_label: str = "QA-READY") -> dict:
        """
        移入 04 QA 验证（检查 WIP: 3）
        若 status_label == 'QA-READY'，挂载 QA-READY 并转派 qa_agent；
        若 QA 开始执行，打上 QA-IN-PROGRESS 并认领。
        """
        target_bid = BUCKET_NAME_TO_ID["QA 验证"]
        self.safe_move_task(task_id, target_bid)
        
        # 清理开发完成标签并设置 QA 标签
        for l in ["QA-READY", "QA-IN-PROGRESS", "QA-BLOCKED", "QA-FAIL", "QA-PASS", "STATUS-READY-QA"]:
            try:
                self.client.labels.remove_label_from_task(task_id, l)
            except Exception:
                pass
                
        try:
            self.client.labels.add_label_to_task(task_id, status_label)
        except Exception:
            pass

        if status_label == "QA-IN-PROGRESS":
            self.client.tasks.claim_task(task_id)
            
        return self.client.tasks.get_task(task_id)

    def transition_to_product_review(self, task_id: int) -> dict:
        """
        移入 05 产品验收（受理人必须且仅能为 admin，打上 ADMIN-待验收）
        注意：必须经过 Coordinator 门禁核查 (需有 Dev 提测与 QA PASS 证据)
        """
        target_bid = BUCKET_NAME_TO_ID["产品验收"]
        self.safe_move_task(task_id, target_bid)
        
        # 移除可能残留的验收中/不通过标签
        for l in ["ADMIN-验收中", "ADMIN-验收不通过"]:
            try:
                self.client.labels.remove_label_from_task(task_id, l)
            except Exception:
                pass
                
        try:
            self.client.labels.add_label_to_task(task_id, "ADMIN-待验收")
        except Exception:
            pass
            
        # 设置受理人为 admin (User ID: 1)
        task = self.client.tasks.get_task(task_id)
        for a in task.get("assignees", []) or []:
            try:
                self.client.tasks.unassign(task_id, a["id"])
            except Exception:
                pass
        try:
            self.client.tasks.assign_user(task_id, 1)
        except Exception:
            pass
            
        return self.client.tasks.get_task(task_id)

    def transition_to_done(self, task_id: int) -> dict:
        """
        移入 06 已完成（必须已获得 Admin 验收或持有 ADMIN-无需验收）
        操作：解除全部受理人，标记 done = true
        """
        target_bid = BUCKET_NAME_TO_ID["已完成"]
        self.safe_move_task(task_id, target_bid)
        
        # 解除全部受理人
        task = self.client.tasks.get_task(task_id)
        for a in task.get("assignees", []) or []:
            try:
                self.client.tasks.unassign(task_id, a["id"])
            except Exception:
                pass
                
        self.client.tasks.update_task(task_id, {"done": True})
        return self.client.tasks.get_task(task_id)
