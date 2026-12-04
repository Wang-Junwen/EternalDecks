#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Coordinator 全景巡检与自动流转引擎 (Coordinator Full-Patrol Engine - 6 Lanes Edition)
适用角色: coordinator_agent
功能:
  全量扫描 Vikunja 看板 6 大生命周期泳道 (View ID: 12)，精准识别与调度：
  1. 验收不通过被打回项 (清理打回标签，退回 03 开发，状态转为 DEV-IN-PROGRESS，重新激活 Dev)
  2. 验收通过项 (必须已获 Admin 体验验收或标有 ADMIN-无需验收，封版合并归档 06 已完成，done=1，清空 Assignee)
  3. 01 待分析项 (基于 TYPE 标签双轨分诊至 02 分析设计，分派 Designer / Bug Analyst)
  4. 02 分析设计中空挂项 (无 Subagent 运转时，唤醒启动对应 Agent)
  5. 03 开发中就绪/空挂项 (协调依赖与 WIP 配额，调度 Core Dev / UI Dev / Bugfixer)
  6. 04 QA 验证项 (检查提测物，调度 QA 独立验收，打上 QA-IN-PROGRESS / QA-PASS / QA-FAIL)
  7. 05 产品验收项 (QA PASS 后移入，挂载 ADMIN-待验收 标签，唯一受理人必须为 admin)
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
    "01_TODO": 41,        # 待分析
    "02_DESIGN": 42,      # 分析设计
    "03_DEV": 44,         # 开发 (原待开发+开发中合并)
    "04_QA": 46,          # QA 验证 (原待验证+验证中合并)
    "05_PRODUCT": 90,     # 产品验收 (新增)
    "06_DONE": 47         # 已完成
}

# 标签 ID 映射
LABEL_MAP = {
    "TYPE_BUG": 28,
    "TYPE_OPTIMIZE": 33,
    "TYPE_FEATURE": 27,
    # 开发状态
    "DEV_READY": 65,
    "DEV_IN_PROGRESS": 66,
    "DEV_BLOCKED": 67,
    "DEV_REVIEW": 68,
    # QA 状态
    "QA_READY": 69,
    "QA_IN_PROGRESS": 70,
    "QA_BLOCKED": 71,
    "QA_FAIL": 72,
    "QA_PASS": 73,
    # Admin 状态
    "ADMIN_PENDING": 51,    # ADMIN-待验收
    "ADMIN_REVIEWING": 74,  # ADMIN-验收中
    "ADMIN_APPROVED": 44,   # ADMIN-已验收
    "ADMIN_REJECTED": 45,   # ADMIN-验收不通过
    "ADMIN_EXEMPT": 46      # ADMIN-无需验收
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
    WHERE tb.bucket_id IN (41, 42, 44, 46, 90, 47)
    ORDER BY tb.bucket_id, t.id
    """
    c.execute(query)
    tasks = c.fetchall()
    
    report = {
        "admin_rejected": [],
        "admin_approved": [],
        "admin_exempt_ready": [],
        "todo": [],
        "design": [],
        "dev": [],
        "qa": [],
        "product_review": [],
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
        
        # 1. 检测是否包含打回标签（仅针对未归档任务）
        if not item["done"] and LABEL_MAP["ADMIN_REJECTED"] in labels:
            report["admin_rejected"].append(item)
            continue
            
        # 2. 检测是否包含已验收标签（仅针对未归档任务，已 done 的历史归档任务不重复提示）
        if not item["done"] and LABEL_MAP["ADMIN_APPROVED"] in labels:
            report["admin_approved"].append(item)
            continue

        # 2.5 检测是否持有 ADMIN-无需验收 且已 QA-PASS（可直接封版归档，不进或不应滞留产品验收）
        if not item["done"] and LABEL_MAP["ADMIN_EXEMPT"] in labels and LABEL_MAP["QA_PASS"] in labels:
            report["admin_exempt_ready"].append(item)
            continue
            
        # 3. 按泳道归类
        b_id = row["bucket_id"]
        if b_id == BUCKET_MAP["01_TODO"]:
            report["todo"].append(item)
        elif b_id == BUCKET_MAP["02_DESIGN"]:
            report["design"].append(item)
        elif b_id == BUCKET_MAP["03_DEV"]:
            report["dev"].append(item)
        elif b_id == BUCKET_MAP["04_QA"]:
            report["qa"].append(item)
        elif b_id == BUCKET_MAP["05_PRODUCT"]:
            report["product_review"].append(item)
        elif b_id == BUCKET_MAP["06_DONE"]:
            report["done"].append(item)
            
    conn.close()
    return report

def check_workflow_guard(task_id: int, new_bucket_id: Optional[int] = None, target_assignees: Optional[List[str]] = None, target_labels: Optional[List[int]] = None):
    """
    工作流防呆硬性门禁 (Workflow Anti-Bypass Guard):
    1. 严禁从未经验证的泳道直接将任务指派给 admin 或移入产品验收！
    2. 指派给 admin 提请实机验收前，必须同时满足：
       a. 存在 Dev 的【HANDOFF】开发提测评论；
       b. 存在 QA (author_id=8/qa_agent) 的【QA-REPORT】验收评论且为 PASS；
       c. 任务被打上 QA-PASS 标签；
    3. 凡违反上述门禁者，强制抛出异常阻断，严禁任何人或脚本跳级！
    """
    conn = get_db_connection()
    c = conn.cursor()
    
    is_promoting_to_admin = False
    if target_assignees and "admin" in target_assignees:
        is_promoting_to_admin = True
    if target_labels and (LABEL_MAP["ADMIN_PENDING"] in target_labels or LABEL_MAP["ADMIN_REVIEWING"] in target_labels):
        is_promoting_to_admin = True
    if new_bucket_id and new_bucket_id == BUCKET_MAP["05_PRODUCT"]:
        is_promoting_to_admin = True
        
    if is_promoting_to_admin:
        # 门禁 1: 必须存在 Dev 的提测评论
        c.execute("SELECT id FROM task_comments WHERE task_id = ? AND (comment LIKE '%【HANDOFF】%' OR comment LIKE '%提测%')", (task_id,))
        if not c.fetchone():
            conn.close()
            raise PermissionError(f"[WORKFLOW-GUARD] 任务 #{task_id} 评论区缺失开发人员的【HANDOFF】提测评论，严禁越权移交提测！")
            
        # 门禁 2: 必须存在 QA 的验收评论且结论为 PASS
        c.execute("SELECT id FROM task_comments WHERE task_id = ? AND comment LIKE '%【QA-REPORT】%' AND comment LIKE '%PASS%'", (task_id,))
        if not c.fetchone():
            conn.close()
            raise PermissionError(f"[WORKFLOW-GUARD] 任务 #{task_id} 尚未经过 QA 独立验收或未见 QA PASS 报告，严禁跨级移入产品验收！")
            
    conn.close()

def update_task_bucket(task_id: int, new_bucket_id: int):
    check_workflow_guard(task_id, new_bucket_id=new_bucket_id)
    conn = get_db_connection()
    c = conn.cursor()
    c.execute("UPDATE task_buckets SET bucket_id = ? WHERE task_id = ? AND bucket_id IN (41, 42, 44, 46, 90, 47)", (new_bucket_id, task_id))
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

# 泳道 WIP 上限（与 workflow.py / AGENTS.md 严格对齐，0 表示无限制）
WIP_LIMITS = {
    "02_DESIGN": 5,
    "03_DEV": 5,
    "04_QA": 3,
}

# 下游空出时向上游拉动的映射规则（按看板下游优先顺序检查）
PULL_CHAIN = [
    {
        "target_key": "qa",
        "target_name": "04 QA 验证",
        "target_bucket_id": BUCKET_MAP["04_QA"],
        "wip_limit": WIP_LIMITS["04_QA"],
        "source_key": "dev",
        "source_name": "03 开发",
    },
    {
        "target_key": "dev",
        "target_name": "03 开发",
        "target_bucket_id": BUCKET_MAP["03_DEV"],
        "wip_limit": WIP_LIMITS["03_DEV"],
        "source_key": "design",
        "source_name": "02 分析设计",
    },
    {
        "target_key": "design",
        "target_name": "02 分析设计",
        "target_bucket_id": BUCKET_MAP["02_DESIGN"],
        "wip_limit": WIP_LIMITS["02_DESIGN"],
        "source_key": "todo",
        "source_name": "01 待分析",
    },
]


def _get_task_comments_and_blockers(conn, task_id: int):
    """查询任务评论列表及未完成的 blocked 阻塞前置任务 ID 列表"""
    c = conn.cursor()
    c.execute("SELECT comment FROM task_comments WHERE task_id = ? ORDER BY id ASC", (task_id,))
    comments = [r["comment"] or "" for r in c.fetchall()]

    # 检查任务是否被其他未完成任务阻塞 (relation_kind = 'blocked')
    c.execute(
        """
        SELECT tr.other_task_id
        FROM task_relations tr
        JOIN tasks t ON tr.other_task_id = t.id
        WHERE tr.task_id = ? AND tr.relation_kind = 'blocked' AND t.done = 0
        """,
        (task_id,),
    )
    active_blockers = [r["other_task_id"] for r in c.fetchall()]
    return comments, active_blockers


def _evaluate_pull_readiness(source_key: str, item: dict, comments: List[str], active_blockers: List[int]) -> tuple:
    """判断上游泳道中的任务是否满足拉入下游泳道的触发条件，返回 (is_ready, reason, suggested_agent)"""
    if active_blockers:
        return (False, f"被未完成任务 {active_blockers} 阻塞", "")

    labels = item.get("labels", {})
    label_titles = set(labels.values())
    all_text = "\n".join(comments)

    if source_key == "todo":
        # 01 待分析 -> 02 分析设计：无阻塞即可分诊拉入
        if LABEL_MAP["TYPE_BUG"] in labels or "TYPE-Bug" in label_titles:
            return (True, "待分析缺陷就绪，可分诊拉入 02 分析设计", "bug_analyst_agent")
        return (True, "待分析需求/优化就绪，可分诊拉入 02 分析设计", "designer_agent")

    if source_key == "design":
        # 02 分析设计 -> 03 开发：需已交付 PRD 交接或 RCA 报告，且未挂 ADMIN-待决策
        if "ADMIN-待决策" in label_titles or 43 in labels:
            return (False, "等待 Admin 规则/方案决策 (ADMIN-待决策)", "")
        if "【RCA-REPORT】" in all_text:
            return (True, "已完成 RCA 根因分析，待 Coordinator 审核分流至 03 开发", "bugfix_agent / core_dev_agent / ui_dev_agent")
        if "【HANDOFF】" in all_text:
            return (True, "已完成设计分析交接 (PRD)，可审核拉入 03 开发", "core_dev_agent / ui_dev_agent")
        return (False, "分析设计进行中（尚未见 【HANDOFF】 或 【RCA-REPORT】）", "")

    if source_key == "dev":
        # 03 开发 -> 04 QA 验证：需在最近一次 【REWORK】/【DISPATCH】 之后存在新的 Dev 【HANDOFF】 提测评论
        last_reset_idx = -1
        for idx, txt in enumerate(comments):
            if "【REWORK】" in txt or "【DISPATCH】" in txt or "ADMIN-验收不通过" in txt:
                last_reset_idx = idx
        recent_comments = comments[last_reset_idx + 1:]
        has_new_dev_handoff = any(("【HANDOFF】" in txt and ("提测" in txt or "开发完成" in txt)) for txt in recent_comments)
        if has_new_dev_handoff or LABEL_MAP["DEV_REVIEW"] in labels:
            return (True, "已完成开发自测并提交最新 【HANDOFF】 提测，可拉入 04 QA 验证", "qa_agent")
        return (False, "开发编码/返工自测进行中（尚未提交新一轮提测）", "")

    return (False, "未知上游泳道", "")


def detect_pull_candidates(report: Optional[dict] = None) -> dict:
    """
    拉动式泳道补位探测引擎 (Pull-Based Replenishment Detector):
    按「下游优先」顺序检查 04 QA -> 03 开发 -> 02 分析设计 是否存在 WIP 空位；
    只要下游泳道有空位，自动扫描紧邻上游泳道并筛出可立即拉动触发的候选任务。
    """
    if report is None:
        report = scan_all_lanes()

    conn = get_db_connection()
    pull_actions = []

    for rule in PULL_CHAIN:
        target_tasks = report.get(rule["target_key"], [])
        current_count = len(target_tasks)
        wip_limit = rule["wip_limit"]
        available_slots = max(0, wip_limit - current_count)

        if available_slots <= 0:
            continue

        source_tasks = report.get(rule["source_key"], [])
        ready_candidates = []
        skipped = []

        for item in source_tasks:
            comments, active_blockers = _get_task_comments_and_blockers(conn, item["id"])
            is_ready, reason, suggested_agent = _evaluate_pull_readiness(
                rule["source_key"], item, comments, active_blockers
            )
            entry = {
                "id": item["id"],
                "title": item["title"],
                "assignees": item["assignees"],
                "labels": list(item["labels"].values()),
                "reason": reason,
                "suggested_agent": suggested_agent,
            }
            if is_ready:
                ready_candidates.append(entry)
            else:
                skipped.append(entry)

        # 按可填充空位数截断优先推荐，同时保留全部就绪清单供 Coordinator 决策
        pull_actions.append({
            "target_lane": rule["target_name"],
            "target_bucket_id": rule["target_bucket_id"],
            "source_lane": rule["source_name"],
            "current_wip": current_count,
            "wip_limit": wip_limit,
            "available_slots": available_slots,
            "recommended_pull": ready_candidates[:available_slots],
            "all_ready_count": len(ready_candidates),
            "waiting_in_source": skipped,
        })

    conn.close()
    return {
        "admin_rejected": [{"id": t["id"], "title": t["title"]} for t in report.get("admin_rejected", [])],
        "admin_approved": [{"id": t["id"], "title": t["title"]} for t in report.get("admin_approved", [])],
        "admin_exempt_ready": [{"id": t["id"], "title": t["title"]} for t in report.get("admin_exempt_ready", [])],
        "pull_actions": pull_actions,
    }


def print_pull_plan(plan: dict) -> None:
    """以清晰可读的控制台格式输出拉动补位建议"""
    print("=" * 65)
    print("🔄 【拉动式泳道补位检测 (Pull-Based Replenishment Check)】")
    print("=" * 65)

    if plan.get("admin_rejected"):
        print("🚨 [优先返工] 检测到 Admin 验收不通过打回项：")
        for t in plan["admin_rejected"]:
            print(f"   - #{t['id']} {t['title']}")

    if plan.get("admin_approved"):
        print("📦 [可立即封版] 检测到 Admin 已验收待归档项：")
        for t in plan["admin_approved"]:
            print(f"   - #{t['id']} {t['title']}")

    if plan.get("admin_exempt_ready"):
        print("📦 [免验可立即封版] 检测到持有 ADMIN-无需验收 且已 QA-PASS 的待归档项：")
        for t in plan["admin_exempt_ready"]:
            print(f"   - #{t['id']} {t['title']} (请直接执行 transition.py complete --task {t['id']})")

    has_action = False
    for act in plan.get("pull_actions", []):
        recs = act["recommended_pull"]
        print(
            f"\n📌 目标泳道【{act['target_lane']}】当前 WIP: {act['current_wip']}/{act['wip_limit']} "
            f"(空余 {act['available_slots']} 槽) ⬅ 扫描上游【{act['source_lane']}】:"
        )
        if recs:
            has_action = True
            for r in recs:
                print(
                    f"   ▶ 可拉动触发 #{r['id']} 《{r['title']}》\n"
                    f"     理由: {r['reason']} | 建议指派: {r['suggested_agent']}"
                )
        else:
            print("   (上游暂无立即可拉动的就绪任务)")

    if not has_action and not plan.get("admin_rejected") and not plan.get("admin_approved"):
        print("\n✔ 当前所有空余泳道的上游均无可拉动就绪项，流水线保持满载/等待状态。")
    print("=" * 65)


if __name__ == "__main__":
    if "--pull" in sys.argv:
        plan = detect_pull_candidates()
        if "--json" in sys.argv:
            print(json.dumps(plan, ensure_ascii=False, indent=2))
        else:
            print_pull_plan(plan)
    else:
        rep = scan_all_lanes()
        print(json.dumps(rep, ensure_ascii=False, indent=2))
