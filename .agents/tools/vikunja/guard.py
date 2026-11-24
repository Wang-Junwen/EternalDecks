"""
guard.py - 工作流硬性代码门禁与状态机守卫引擎 (Workflow Guard Engine)
核心目的:
  用纯 Python 代码物理级锁死生命周期状态机，彻底杜绝 LLM 幻觉、提示词忘却与越权跳级。
  任何 API 调用或脚本如果试图绕过门禁，直接抛出 WorkflowGuardError 并阻断执行。
"""

import sqlite3
import os
from typing import Dict, List, Any, Optional

DB_PATH = os.path.expandvars(r"%LOCALAPPDATA%\Vikunja\vikunja.db")

# 泳道 ID 定义 (View ID: 12)
LANE_TODO = 41            # 01 待分析
LANE_DESIGN = 42          # 02 分析设计
LANE_DEV = 44             # 03 开发
LANE_QA = 46              # 04 QA 验证
LANE_PRODUCT = 90         # 05 产品验收
LANE_DONE = 47            # 06 已完成

# 关键状态标签 ID
TAG_ADMIN_APPROVED = 44   # ADMIN-已验收
TAG_ADMIN_REJECTED = 45   # ADMIN-验收不通过
TAG_ADMIN_EXEMPT = 46     # ADMIN-无需验收
TAG_ADMIN_PENDING = 51    # ADMIN-待验收
TAG_ADMIN_REVIEWING = 74  # ADMIN-验收中

TAG_DEV_READY = 65        # DEV-READY
TAG_DEV_IN_PROGRESS = 66  # DEV-IN-PROGRESS
TAG_DEV_REVIEW = 68       # DEV-REVIEW

TAG_QA_READY = 69         # QA-READY
TAG_QA_IN_PROGRESS = 70   # QA-IN-PROGRESS
TAG_QA_FAIL = 72          # QA-FAIL
TAG_QA_PASS = 73          # QA-PASS

# 用户 ID
USER_ADMIN = 1


class WorkflowGuardError(Exception):
    """工作流硬性门禁违规异常"""
    pass


class WorkflowGuard:
    @staticmethod
    def get_db():
        conn = sqlite3.connect(DB_PATH)
        conn.row_factory = sqlite3.Row
        return conn

    @classmethod
    def get_task_snapshot(cls, task_id: int) -> dict:
        """从 SQLite 快速获取任务完整快照（包含当前泳道、标签列表、评论内容、受理人列表）"""
        conn = cls.get_db()
        c = conn.cursor()
        
        # 1. 基础信息
        c.execute("SELECT id, title, done FROM tasks WHERE id = ?", (task_id,))
        task_row = c.fetchone()
        if not task_row:
            conn.close()
            raise WorkflowGuardError(f"[GUARD] 任务 #{task_id} 不存在！")
            
        # 2. 当前泳道
        c.execute("""
            SELECT tb.bucket_id, b.title 
            FROM task_buckets tb 
            JOIN buckets b ON tb.bucket_id = b.id 
            WHERE tb.task_id = ?
        """, (task_id,))
        bucket_rows = c.fetchall()
        bucket_ids = [r["bucket_id"] for r in bucket_rows]
        
        # 3. 标签
        c.execute("""
            SELECT l.id, l.title 
            FROM label_tasks lt 
            JOIN labels l ON lt.label_id = l.id 
            WHERE lt.task_id = ?
        """, (task_id,))
        labels = {r["id"]: r["title"] for r in c.fetchall()}
        
        # 4. 评论
        c.execute("""
            SELECT author_id, comment, created 
            FROM task_comments 
            WHERE task_id = ? 
            ORDER BY id ASC
        """, (task_id,))
        comments = [{"author_id": r["author_id"], "comment": r["comment"]} for r in c.fetchall()]
        
        # 5. 受理人
        c.execute("""
            SELECT u.id, u.username 
            FROM task_assignees ta 
            JOIN users u ON ta.user_id = u.id 
            WHERE ta.task_id = ?
        """, (task_id,))
        assignees = [r["id"] for r in c.fetchall()]
        
        conn.close()
        
        return {
            "id": task_id,
            "title": task_row["title"],
            "done": bool(task_row["done"]),
            "bucket_ids": bucket_ids,
            "labels": labels,
            "comments": comments,
            "assignees": assignees
        }

    @classmethod
    def has_dev_handoff(cls, snapshot: dict) -> bool:
        """检查是否存在有效的开发人员提测评论"""
        for c in snapshot["comments"]:
            text = c["comment"]
            if "【HANDOFF】" in text or "提测" in text:
                return True
        return False

    @classmethod
    def has_qa_pass(cls, snapshot: dict) -> bool:
        """检查是否存在 QA-PASS 标签或 QA 的 PASS 报告"""
        if TAG_QA_PASS in snapshot["labels"]:
            return True
        for c in snapshot["comments"]:
            text = c["comment"]
            if "【QA-REPORT】" in text and "PASS" in text:
                return True
        return False

    @classmethod
    def is_admin_approved(cls, snapshot: dict) -> bool:
        """检查是否持有 ADMIN-已验收 标签"""
        return TAG_ADMIN_APPROVED in snapshot["labels"]

    @classmethod
    def is_admin_exempt(cls, snapshot: dict) -> bool:
        """检查是否持有 ADMIN-无需验收 标签"""
        return TAG_ADMIN_EXEMPT in snapshot["labels"]

    # ================= 刚性门禁校验入口 =================

    @classmethod
    def validate_move_bucket(cls, task_id: int, target_bucket_id: int):
        """校验泳道迁移合法性"""
        snap = cls.get_task_snapshot(task_id)
        current_bids = snap["bucket_ids"]
        
        # 1. 移入 06 已完成
        if target_bucket_id == LANE_DONE:
            cls.validate_closing(task_id, snap)
            return

        # 2. 移入 05 产品验收
        if target_bucket_id == LANE_PRODUCT:
            cls.validate_product_review_entry(task_id, snap)
            return

        # 3. 移入 04 QA 验证
        if target_bucket_id == LANE_QA:
            cls.validate_qa_entry(task_id, snap)
            return

    @classmethod
    def validate_closing(cls, task_id: int, snapshot: Optional[dict] = None):
        """
        门禁 1: 关单防线 (任务标记 done = true 或移入已完成)
        铁律: 必须持有 ADMIN-已验收，或者持有 ADMIN-无需验收 + QA-PASS！
        """
        snap = snapshot or cls.get_task_snapshot(task_id)
        
        approved = cls.is_admin_approved(snap)
        exempt = cls.is_admin_exempt(snap)
        qa_pass = cls.has_qa_pass(snap)
        
        if not approved and not (exempt and qa_pass):
            raise WorkflowGuardError(
                f"[GUARD-BLOCK] 任务 #{task_id} 关单被物理阻断！\n"
                f"原因: 任务既未获得 Admin 亲自打标【ADMIN-已验收】，亦不符合【ADMIN-无需验收 + QA-PASS】免验条件！\n"
                f"当前标签: {list(snap['labels'].values())}\n"
                f"铁律: 体验与规则任务必须由 Admin 在实机环境下试玩验收通过，严禁任何人擅自封板关单！"
            )

    @classmethod
    def validate_product_review_entry(cls, task_id: int, snapshot: Optional[dict] = None):
        """
        门禁 2: 产品验收准入防线
        铁律: 必须存在 Dev 的【HANDOFF】提测评论，且必须具备 QA-PASS！
        """
        snap = snapshot or cls.get_task_snapshot(task_id)
        
        if not cls.has_dev_handoff(snap):
            raise WorkflowGuardError(
                f"[GUARD-BLOCK] 任务 #{task_id} 移入产品验收被物理阻断！\n"
                f"原因: 评论区缺失开发人员的【HANDOFF】开发提测评论！"
            )
            
        if not cls.has_qa_pass(snap):
            raise WorkflowGuardError(
                f"[GUARD-BLOCK] 任务 #{task_id} 移入产品验收被物理阻断！\n"
                f"原因: 任务尚未完成 QA 独立自动化验收或未见 QA-PASS 结论！\n"
                f"当前标签: {list(snap['labels'].values())}"
            )

    @classmethod
    def validate_qa_entry(cls, task_id: int, snapshot: Optional[dict] = None):
        """
        门禁 3: QA 验证准入防线
        铁律: 必须存在 Dev 的【HANDOFF】提测评论！严禁无提测直接进 QA！
        """
        snap = snapshot or cls.get_task_snapshot(task_id)
        
        if not cls.has_dev_handoff(snap):
            raise WorkflowGuardError(
                f"[GUARD-BLOCK] 任务 #{task_id} 移入 QA 验证被物理阻断！\n"
                f"原因: 评论区缺失开发人员的【HANDOFF】提测评论！严禁跳过开发自测直接进 QA！"
            )

    @classmethod
    def validate_assign_user(cls, task_id: int, user_id: int, snapshot: Optional[dict] = None):
        """
        门禁 4: 受理人指派防线
        铁律: 严禁在非产品验收阶段将任务指派给 admin！
        """
        if user_id == USER_ADMIN:
            snap = snapshot or cls.get_task_snapshot(task_id)
            current_bids = snap["bucket_ids"]
            # 必须是在产品验收泳道，或者同时进入产品验收准入校验
            if LANE_PRODUCT not in current_bids:
                # 检查是否满足进入产品验收门禁
                cls.validate_product_review_entry(task_id, snap)
