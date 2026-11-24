#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Coordinator 全景巡检与自动流转引擎 (Coordinator Full-Patrol Engine)
适用角色: coordinator_agent
功能:
  全量扫描 Vikunja 看板 7 大标准泳道，精准识别：
  1. 验收不通过被打回项 (清理打回标签，退回 04 开发中，重新激活 Dev)
  2. 验收通过项 (封版合并归档 07，done=true，清空 Assignee)
  3. 01 待分析项 (基于 TYPE 标签双轨分诊至 02 分析设计，分派 Designer / Bug Analyst)
  4. 02 分析设计中空挂项 (无 Subagent 运转时，唤醒启动对应 Agent)
  5. 03 待开发就绪项 (依赖完备且符合 WIP 准入时，移入 04 开发中并分派 Dev)
  6. 04 开发中空挂项 (无 Subagent 运转时，唤醒启动对应 Dev)
  7. 05 待验证项 (移入 06 验证中，调度 QA 独立验收)
  8. 06 验证完成待体验项 (挂载 ADMIN-待验收 标签，移交受理人给 admin)
"""

import sys
import json
import sqlite3
import os
from typing import Dict, List, Any, Optional

DB_PATH = r"C:\Users\Soyamilk\AppData\Local\Vikunja\vikunja.db"
PROJECT_ID = 2
VIEW_ID = 12

# 泳道 Bucket ID 映射 (View ID: 12)
BUCKET_MAP = {
    "01_TODO": 41,        # 01 待分析
    "02_DESIGN": 42,      # 02 分析设计
    "03_READY_DEV": 43,   # 03 待开发
    "04_DEV": 44,         # 04 开发中
    "05_READY_QA": 45,    # 05 待验证
    "06_QA": 46,          # 06 验证中
    "07_DONE": 47         # 07 已完成
}

# 标签 ID 映射
LABEL_MAP = {
    "TYPE_BUG": 28,
    "TYPE_OPTIMIZE": 33,
    "TYPE_FEATURE": 27,
    "STATUS_NEEDS_DESIGN": 30,
    "STATUS_READY_DEV": 31,
    "STATUS_READY_QA": 32,
    "ADMIN_REJECTED": 45,   # ADMIN-验收不通过
    "ADMIN_PENDING": 51,    # ADMIN-待验收
    "ADMIN_APPROVED": 44    # ADMIN-已验收
}

# 用户 ID 映射 (根据 users 表真实 ID 对齐)
USER_MAP = {
    "admin": 1,
    "coordinator_agent": 2,
    "designer_agent": 3,
    "dev_agent": 4,
    "qa_agent": 5,
    "core_dev_agent": 6,
    "ui_dev_agent": 7,
    "bug_analyst_agent": 8,
    "bugfix_agent": 9
}

def get_db_connection():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    return conn

def scan_all_lanes():
    conn = get_db_connection()
    c = conn.cursor()
    
    query = """
    SELECT 
        t.id, t.title, t.description, t.done,
        tb.bucket_id, b.title as bucket_title
    FROM tasks t
    JOIN task_buckets tb ON t.id = tb.task_id
    JOIN buckets b ON tb.bucket_id = b.id
    WHERE tb.bucket_id IN (41, 42, 43, 44, 45, 46, 47)
    ORDER BY tb.bucket_id, t.id
    """
    c.execute(query)
    tasks = c.fetchall()
    
    report = {
        "admin_rejected": [],
        "admin_approved": [],
        "todo_needs_triage": [],
        "design_in_progress": [],
        "ready_dev": [],
        "dev_in_progress": [],
        "ready_qa": [],
        "qa_in_progress": [],
        "done": []
    }
    
    for row in tasks:
        task_id = row["id"]
        # 获取标签
        c.execute("""
            SELECT l.id, l.title 
            FROM label_tasks lt 
            JOIN labels l ON lt.label_id = l.id 
            WHERE lt.task_id = ?
        """, (task_id,))
        labels = {r["id"]: r["title"] for r in c.fetchall()}
        
        # 获取受理人
        c.execute("""
            SELECT u.id, u.username 
            FROM task_assignees ta 
            JOIN users u ON ta.user_id = u.id 
            WHERE ta.task_id = ?
        """, (task_id,))
        assignees = [r["username"] for r in c.fetchall()]
        
        item = {
            "id": task_id,
            "title": row["title"],
            "bucket_id": row["bucket_id"],
            "bucket_title": row["bucket_title"],
            "labels": labels,
            "assignees": assignees,
            "done": bool(row["done"])
        }
        
        # 1. 检测是否包含打回标签
        if LABEL_MAP["ADMIN_REJECTED"] in labels:
            report["admin_rejected"].append(item)
            continue
            
        # 2. 检测是否包含已验收标签
        if LABEL_MAP["ADMIN_APPROVED"] in labels:
            report["admin_approved"].append(item)
            continue
            
        # 3. 按泳道归类
        b_id = row["bucket_id"]
        if b_id == BUCKET_MAP["01_TODO"]:
            report["todo_needs_triage"].append(item)
        elif b_id == BUCKET_MAP["02_DESIGN"]:
            report["design_in_progress"].append(item)
        elif b_id == BUCKET_MAP["03_READY_DEV"]:
            report["ready_dev"].append(item)
        elif b_id == BUCKET_MAP["04_DEV"]:
            report["dev_in_progress"].append(item)
        elif b_id == BUCKET_MAP["05_READY_QA"]:
            report["ready_qa"].append(item)
        elif b_id == BUCKET_MAP["06_QA"]:
            report["qa_in_progress"].append(item)
        elif b_id == BUCKET_MAP["07_DONE"]:
            report["done"].append(item)
            
    conn.close()
    return report

def check_workflow_guard(task_id: int, new_bucket_id: Optional[int] = None, target_assignees: Optional[List[str]] = None, target_labels: Optional[List[int]] = None):
    """
    工作流防呆硬性门禁 (Workflow Anti-Bypass Guard):
    1. 严禁从未经验证的泳道直接将任务指派给 admin！
    2. 指派给 admin 提请实机验收前，必须同时满足：
       a. 存在 Dev 的【HANDOFF】开发提测评论；
       b. 存在 QA (qa_agent, author_id=8) 的【QA-REPORT】验收评论且为 PASS；
    3. 凡违反上述门禁者，强制抛出异常阻断，严禁任何人或脚本跳级！
    """
    conn = get_db_connection()
    c = conn.cursor()
    
    is_promoting_to_admin = False
    if target_assignees and "admin" in target_assignees:
        is_promoting_to_admin = True
    if target_labels and LABEL_MAP["ADMIN_PENDING"] in target_labels:
        is_promoting_to_admin = True
        
    if is_promoting_to_admin:
        # 门禁 1: 必须存在 Dev 的提测评论
        c.execute("SELECT id FROM task_comments WHERE task_id = ? AND (comment LIKE '%【HANDOFF】%' OR comment LIKE '%提测%')", (task_id,))
        if not c.fetchone():
            conn.close()
            raise PermissionError(f"[WORKFLOW-GUARD] 任务 #{task_id} 评论区缺失开发人员的【HANDOFF】提测评论，严禁越权移交提测！")
            
        # 门禁 2: 必须存在 QA (author_id=8) 的验收评论且结论为 PASS
        c.execute("SELECT id FROM task_comments WHERE task_id = ? AND author_id = 8 AND comment LIKE '%【QA-REPORT】%' AND comment LIKE '%PASS%'", (task_id,))
        if not c.fetchone():
            conn.close()
            raise PermissionError(f"[WORKFLOW-GUARD] 任务 #{task_id} 尚未经过 QA 独立验收或未见 QA PASS 报告，严禁跨级派单给 admin！")
            
    conn.close()

def update_task_bucket(task_id: int, new_bucket_id: int):
    conn = get_db_connection()
    c = conn.cursor()
    c.execute("UPDATE task_buckets SET bucket_id = ? WHERE task_id = ? AND bucket_id IN (41, 42, 43, 44, 45, 46, 47)", (new_bucket_id, task_id))
    conn.commit()
    conn.close()

def remove_label(task_id: int, label_id: int):
    conn = get_db_connection()
    c = conn.cursor()
    c.execute("DELETE FROM label_tasks WHERE task_id = ? AND label_id = ?", (task_id, label_id))
    conn.commit()
    conn.close()

def add_label(task_id: int, label_id: int):
    check_workflow_guard(task_id, target_labels=[label_id])
    conn = get_db_connection()
    c = conn.cursor()
    c.execute("INSERT OR IGNORE INTO label_tasks (task_id, label_id, created) VALUES (?, ?, datetime('now'))", (task_id, label_id))
    conn.commit()
    conn.close()

def set_assignees(task_id: int, user_names: List[str]):
    check_workflow_guard(task_id, target_assignees=user_names)
    conn = get_db_connection()
    c = conn.cursor()
    c.execute("DELETE FROM task_assignees WHERE task_id = ?", (task_id,))
    for name in user_names:
        u_id = USER_MAP.get(name)
        if u_id:
            c.execute("INSERT OR IGNORE INTO task_assignees (task_id, user_id, created) VALUES (?, ?, datetime('now'))", (task_id, u_id))
    conn.commit()
    conn.close()

def set_task_done(task_id: int, done: bool = True):
    conn = get_db_connection()
    c = conn.cursor()
    c.execute("UPDATE tasks SET done = ? WHERE id = ?", (1 if done else 0, task_id))
    conn.commit()
    conn.close()

if __name__ == "__main__":
    rep = scan_all_lanes()
    print(json.dumps(rep, ensure_ascii=False, indent=2))
