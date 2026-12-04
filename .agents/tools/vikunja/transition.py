#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
transition.py - 命令行工作流硬性安全流转工具
功能:
  为 Coordinator 和各 Subagent 提供受门禁保护的一键状态流转 CLI。
  任何操作在执行前都会经过 WorkflowGuard 物理级拦截校验，违规直接报错阻断，保证系统状态绝对合规！

使用示例:
  python .agents/tools/vikunja/transition.py check --task 76
  python .agents/tools/vikunja/transition.py to-dev --task 76 --status DEV-IN-PROGRESS
  python .agents/tools/vikunja/transition.py to-qa --task 76 --status QA-READY
  python .agents/tools/vikunja/transition.py to-product-review --task 73
  python .agents/tools/vikunja/transition.py complete --task 81
"""

import sys
import os
import argparse

# 确保正确导入包路径
tools_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if tools_dir not in sys.path:
    sys.path.insert(0, tools_dir)

from vikunja.client import VikunjaClient
from vikunja.guard import WorkflowGuard, WorkflowGuardError
from vikunja.coordinator_patrol import detect_pull_candidates, print_pull_plan


def _notify_upstream_pull():
    """任意泳道流转腾出空位后，自动触发上游补位探测，防止上游任务滞留"""
    try:
        plan = detect_pull_candidates()
        has_candidates = any(act["recommended_pull"] for act in plan.get("pull_actions", []))
        if has_candidates or plan.get("admin_rejected") or plan.get("admin_approved"):
            print_pull_plan(plan)
    except Exception as e:
        print(f"⚠️ [PULL-CHECK-WARN] 自动补位探测异常（不影响本次流转）: {e}", file=sys.stderr)


def get_coordinator_client():
    return VikunjaClient.for_agent("coordinator")


def cmd_check(args):
    task_id = args.task
    snap = WorkflowGuard.get_task_snapshot(task_id)
    print("=" * 60)
    print(f"📋 【任务 #{task_id} 状态快照与合规检查】")
    print(f"  标题: {snap['title']}")
    print(f"  当前泳道 IDs: {snap['bucket_ids']}")
    print(f"  当前标签: {list(snap['labels'].values())}")
    print(f"  当前受理人 IDs: {snap['assignees']}")
    print(f"  是否标记完成 (done): {snap['done']}")
    print(f"  是否存在 Dev 提测: {'✔ 是' if WorkflowGuard.has_dev_handoff(snap) else '❌ 否'}")
    print(f"  是否存在 QA-PASS: {'✔ 是' if WorkflowGuard.has_qa_pass(snap) else '❌ 否'}")
    print(f"  是否持有 ADMIN-已验收: {'✔ 是' if WorkflowGuard.is_admin_approved(snap) else '❌ 否'}")
    print(f"  是否持有 ADMIN-无需验收: {'✔ 是' if WorkflowGuard.is_admin_exempt(snap) else '❌ 否'}")
    violations = WorkflowGuard.validate_task_compliance(task_id)
    if violations:
        print("  合规性状态: ❌ 存在违规")
        for v in violations:
            print(f"    - {v}")
    else:
        print("  合规性状态: ✔ 100% 合规")
    print("=" * 60)


def cmd_to_design(args):
    task_id = args.task
    client = get_coordinator_client()
    try:
        client.workflow.transition_to_design(task_id)
        print(f"✔ [SUCCESS] 任务 #{task_id} 已安全流转至 【02 分析设计】")
        _notify_upstream_pull()
    except Exception as e:
        print(f"❌ [BLOCKED] {e}", file=sys.stderr)
        sys.exit(1)


def cmd_to_dev(args):
    task_id = args.task
    status = args.status or "DEV-READY"
    client = get_coordinator_client()
    try:
        client.workflow.transition_to_dev(task_id, status_label=status)
        print(f"✔ [SUCCESS] 任务 #{task_id} 已安全流转至 【03 开发】 (状态: {status})")
        _notify_upstream_pull()
    except Exception as e:
        print(f"❌ [BLOCKED] {e}", file=sys.stderr)
        sys.exit(1)


def cmd_to_qa(args):
    task_id = args.task
    status = args.status or "QA-READY"
    client = get_coordinator_client()
    try:
        client.workflow.transition_to_qa(task_id, status_label=status)
        print(f"✔ [SUCCESS] 任务 #{task_id} 已安全流转至 【04 QA 验证】 (状态: {status})")
        _notify_upstream_pull()
    except Exception as e:
        print(f"❌ [BLOCKED] {e}", file=sys.stderr)
        sys.exit(1)


def cmd_to_product_review(args):
    task_id = args.task
    client = get_coordinator_client()
    try:
        client.workflow.transition_to_product_review(task_id)
        print(f"✔ [SUCCESS] 任务 #{task_id} 已安全流转至 【05 产品验收】 (挂载 ADMIN-待验收，受理人已移交 admin)")
        _notify_upstream_pull()
    except Exception as e:
        print(f"❌ [BLOCKED] {e}", file=sys.stderr)
        sys.exit(1)


def cmd_complete(args):
    task_id = args.task
    client = get_coordinator_client()
    try:
        client.workflow.transition_to_done(task_id)
        print(f"✔ [SUCCESS] 任务 #{task_id} 已安全封版并移入 【06 已完成】 (done=true，已清空全部责任人)")
        _notify_upstream_pull()
    except Exception as e:
        print(f"❌ [BLOCKED] {e}", file=sys.stderr)
        sys.exit(1)


def cmd_mark_exempt(args):
    task_id = args.task
    reason = args.reason or "纯底层技术重构/无玩家感知改动，免去 Admin 实机试玩验收环节（仍须通过 QA 自动化测试）。"
    client = get_coordinator_client()
    try:
        snap = WorkflowGuard.get_task_snapshot(task_id)
        # 移除冲突的 Admin 状态标签
        client.workflow._remove_existing_labels(task_id, ["ADMIN-待验收", "ADMIN-验收中", "ADMIN-验收不通过"])
        if 46 not in snap["labels"]:
            client.labels.add_label_by_id(task_id, 46)
        # 若当前指派了 admin，解除 admin 挂载
        if 1 in snap["assignees"]:
            client.tasks.unassign(task_id, 1)
        client.comments.add_comment(
            task_id,
            f"### 🏷️ 【EXEMPT】标记为 ADMIN-无需验收\n- **判定人**：`coordinator_agent`\n- **判定依据**：{reason}"
        )
        print(f"✔ [SUCCESS] 任务 #{task_id} 已标记为 【ADMIN-无需验收】")
        if 90 in snap["bucket_ids"] or WorkflowGuard.has_qa_pass(snap):
            print(f"💡 提示: 该任务已通过 QA 或位于产品验收，若分支已合入 master，请执行 `transition.py complete --task {task_id}` 直接封版归档。")
    except Exception as e:
        print(f"❌ [ERROR] {e}", file=sys.stderr)
        sys.exit(1)


def main():
    parser = argparse.ArgumentParser(description="Eternal Decks Vikunja 工作流安全流转 CLI")
    subparsers = parser.add_subparsers(dest="action", required=True)

    # check
    p_check = subparsers.add_parser("check", help="检查任务当前状态与合规性")
    p_check.add_argument("--task", type=int, required=True, help="任务 ID")
    p_check.set_defaults(func=cmd_check)

    # to-design
    p_design = subparsers.add_parser("to-design", help="移入 02 分析设计")
    p_design.add_argument("--task", type=int, required=True, help="任务 ID")
    p_design.set_defaults(func=cmd_to_design)

    # to-dev
    p_dev = subparsers.add_parser("to-dev", help="移入 03 开发")
    p_dev.add_argument("--task", type=int, required=True, help="任务 ID")
    p_dev.add_argument("--status", type=str, default="DEV-READY", choices=["DEV-READY", "DEV-IN-PROGRESS"], help="开发状态标签")
    p_dev.set_defaults(func=cmd_to_dev)

    # to-qa
    p_qa = subparsers.add_parser("to-qa", help="移入 04 QA 验证 (需 Dev 提测)")
    p_qa.add_argument("--task", type=int, required=True, help="任务 ID")
    p_qa.add_argument("--status", type=str, default="QA-READY", choices=["QA-READY", "QA-IN-PROGRESS"], help="QA 状态标签")
    p_qa.set_defaults(func=cmd_to_qa)

    # to-product-review
    p_prod = subparsers.add_parser("to-product-review", help="移入 05 产品验收 (需 QA-PASS 与 Dev 提测)")
    p_prod.add_argument("--task", type=int, required=True, help="任务 ID")
    p_prod.set_defaults(func=cmd_to_product_review)

    # complete
    p_done = subparsers.add_parser("complete", help="封版归档至 06 已完成 (需 ADMIN-已验收 或 ADMIN-无需验收)")
    p_done.add_argument("--task", type=int, required=True, help="任务 ID")
    p_done.set_defaults(func=cmd_complete)

    # mark-exempt
    p_exempt = subparsers.add_parser("mark-exempt", help="标记任务为 ADMIN-无需验收（纯底层技术重构/无玩家感知改动）")
    p_exempt.add_argument("--task", type=int, required=True, help="任务 ID")
    p_exempt.add_argument("--reason", type=str, default="", help="免验判定依据")
    p_exempt.set_defaults(func=cmd_mark_exempt)

    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
