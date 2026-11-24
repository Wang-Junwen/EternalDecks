#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
verify_compliance.py - 全盘工作流与看板规范物理合规巡检器
功能:
  全量扫描 Vikunja 数据库中所有任务，对齐 5 大硬性门禁铁律进行断言核查。
  若存在任何违规状态（如擅自封板、跳级移入产品验收、已完成残留负责人等），立即报错并返回 Exit Code 1。
"""

import sys
import os
import sqlite3

tools_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if tools_dir not in sys.path:
    sys.path.insert(0, tools_dir)

from vikunja.guard import (
    WorkflowGuard, DB_PATH,
    LANE_TODO, LANE_DESIGN, LANE_DEV, LANE_QA, LANE_PRODUCT, LANE_DONE,
    TAG_ADMIN_APPROVED, TAG_ADMIN_EXEMPT, TAG_ADMIN_PENDING, TAG_QA_PASS,
    USER_ADMIN
)


def run_full_compliance_check() -> int:
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    c = conn.cursor()

    print("=" * 65)
    print("🔍 【Eternal Decks】全盘工作流物理合规硬性巡检启动")
    print("=" * 65)

    c.execute("""
        SELECT t.id, t.title, t.done, tb.bucket_id, b.title as bucket_title
        FROM tasks t
        JOIN task_buckets tb ON t.id = tb.task_id
        JOIN buckets b ON tb.bucket_id = b.id
        WHERE tb.bucket_id IN (41, 42, 44, 46, 90, 47)
        ORDER BY tb.bucket_id, t.id
    """)
    tasks = c.fetchall()
    conn.close()

    violations = []

    for r in tasks:
        task_id = r["id"]
        title = r["title"]
        b_id = r["bucket_id"]
        b_title = r["bucket_title"]
        snap = WorkflowGuard.get_task_snapshot(task_id)

        # 检查 1: 关单门禁 (处于 06 已完成 或 done = true)
        if b_id == LANE_DONE or snap["done"]:
            approved = WorkflowGuard.is_admin_approved(snap)
            exempt = WorkflowGuard.is_admin_exempt(snap)
            qa_pass = WorkflowGuard.has_qa_pass(snap)

            if not approved and not (exempt and qa_pass):
                violations.append(
                    f"🚨 [关单违规] 任务 #{task_id} '{title}' 位于【{b_title}】或 done=true，但既无 ADMIN-已验收，亦不符合免验条件！"
                )

            # 处于已完成泳道的任务必须清空全部受理人
            if b_id == LANE_DONE and len(snap["assignees"]) > 0:
                violations.append(
                    f"🚨 [责任人残留] 已完成任务 #{task_id} '{title}' 未清空受理人！当前受理人 IDs: {snap['assignees']}"
                )

        # 检查 2: 产品验收门禁 (处于 05 产品验收)
        if b_id == LANE_PRODUCT:
            if not WorkflowGuard.has_qa_pass(snap):
                violations.append(
                    f"🚨 [越权验收] 任务 #{task_id} '{title}' 位于【产品验收】，但尚未获得 QA-PASS 验收！"
                )
            if not WorkflowGuard.has_dev_handoff(snap):
                violations.append(
                    f"🚨 [缺失提测] 任务 #{task_id} '{title}' 位于【产品验收】，但评论区缺失开发提测评论！"
                )
            if USER_ADMIN not in snap["assignees"]:
                violations.append(
                    f"⚠️ [受理人异常] 产品验收任务 #{task_id} '{title}' 受理人非 admin！"
                )

        # 检查 3: Admin 受理人隔离门禁 (非产品验收阶段严禁挂载 admin)
        if b_id != LANE_PRODUCT and b_id != LANE_DONE:
            if USER_ADMIN in snap["assignees"]:
                violations.append(
                    f"🚨 [越权派单] 研发阶段任务 #{task_id} '{title}' 位于【{b_title}】，但受理人被非法指派为 admin！"
                )

    if violations:
        print(f"\n❌ 巡检失败！共发现 {len(violations)} 项工作流违规行为：\n")
        for v in violations:
            print(f"  {v}")
        print("\n" + "=" * 65)
        return 1

    # 动态统计各泳道任务
    lane_summary = {
        LANE_TODO: ("01 待分析", []),
        LANE_DESIGN: ("02 分析设计", []),
        LANE_DEV: ("03 开发", []),
        LANE_QA: ("04 QA 验证", []),
        LANE_PRODUCT: ("05 产品验收", []),
        LANE_DONE: ("06 已完成", []),
    }
    for r in tasks:
        b_id = r["bucket_id"]
        if b_id in lane_summary:
            lane_summary[b_id][1].append(r["id"])

    print(f"\n✔ 巡检通过！全盘共 {len(tasks)} 个在轨任务 100% 符合工作流硬性门禁规范！")
    for b_id, (name, ids) in lane_summary.items():
        id_str = f" (#{', #'.join(map(str, ids))})" if ids else ""
        print(f"  - {name}: {len(ids)} 项{id_str}")
    print("=" * 65)
    return 0


if __name__ == "__main__":
    sys.exit(run_full_compliance_check())
