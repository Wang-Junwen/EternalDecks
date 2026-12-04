"""
workflow.py - 六泳道生命周期流转与敏捷协同业务层 (6 Lanes Edition with Hard Guard)
"""

import os
import subprocess
from .guard import WorkflowGuard, WorkflowGuardError, FORBIDDEN_STALE_TAGS_AT_PRODUCT, PROJECT_ROOT

GODOT_EXE = os.environ.get(
    "GODOT_BIN",
    r"D:\Program Files (x86)\Godot\Godot_v4.4.1-stable_win64_console.exe"
)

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

    def _remove_existing_labels(self, task_id: int, label_titles_or_ids: list) -> None:
        """精确移除任务上当前确实存在的指定标签，避免盲目 try/except pass"""
        snap = WorkflowGuard.get_task_snapshot(task_id)
        existing_ids = set(snap["labels"].keys())
        for item in label_titles_or_ids:
            if isinstance(item, int):
                if item in existing_ids:
                    self.client.labels.remove_label_by_id(task_id, item)
            else:
                lbl = self.client.labels.get_label_by_title(item)
                if lbl["id"] in existing_ids:
                    self.client.labels.remove_label_by_id(task_id, lbl["id"])

    def _assert_post_compliance(self, task_id: int) -> None:
        """流转后置硬性断言：只要有任何一项合规违规，立即抛异常阻断"""
        violations = WorkflowGuard.validate_task_compliance(task_id)
        if violations:
            raise WorkflowGuardError(
                f"[POST-CHECK-FAIL] 任务 #{task_id} 流转后未通过合规性终检：\n" + "\n".join(violations)
            )

    def safe_move_task(self, task_id: int, target_bucket_id: int, project_id: int = 2, view_id: int = 12) -> dict:
        """
        具备 WIP Limit 预检与硬性门禁的绝对安全流转：
        1. 检查 WIP Limit；
        2. 经过 WorkflowGuard 物理门禁拦截；
        3. 调用底层 tasks.move_to_bucket。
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
        self._assert_post_compliance(task_id)
        return self.client.tasks.get_task(task_id)

    def transition_to_dev(self, task_id: int, status_label: str = "DEV-READY") -> dict:
        """
        移入 03 开发（检查 WIP: 5）
        若 status_label == 'DEV-READY'，释放前序分析设计负责人，挂载 DEV-READY；
        若开发者领单，打上 DEV-IN-PROGRESS 并认领为 Assignee。
        """
        target_bid = BUCKET_NAME_TO_ID["开发"]
        self.safe_move_task(task_id, target_bid)
        
        # 精确清理旧开发/前置状态标签
        self._remove_existing_labels(
            task_id,
            ["DEV-READY", "DEV-IN-PROGRESS", "DEV-BLOCKED", "DEV-REVIEW", "STATUS-NEEDS-DESIGN", "STATUS-NEEDS-RCA", "STATUS-READY-DEV"]
        )
        # 强制挂载目标状态标签（严禁静默吞异常）
        self.client.labels.add_label_to_task(task_id, status_label)

        if status_label == "DEV-IN-PROGRESS":
            self.client.tasks.claim_task(task_id)
        elif status_label == "DEV-READY":
            self.client.tasks.unassign_all(task_id)

        self._assert_post_compliance(task_id)
        return self.client.tasks.get_task(task_id)

    def transition_to_qa(self, task_id: int, status_label: str = "QA-READY") -> dict:
        """
        移入 04 QA 验证（检查 WIP: 3）
        【硬性门禁】：必须存在 Dev 的【HANDOFF】提测评论！
        """
        WorkflowGuard.validate_qa_entry(task_id)

        target_bid = BUCKET_NAME_TO_ID["QA 验证"]
        self.safe_move_task(task_id, target_bid)
        
        # 精确清理开发过程标签与旧 QA 标签
        self._remove_existing_labels(
            task_id,
            ["DEV-READY", "DEV-IN-PROGRESS", "DEV-BLOCKED", "DEV-REVIEW", "QA-READY", "QA-IN-PROGRESS", "QA-BLOCKED", "QA-FAIL", "QA-PASS", "STATUS-READY-QA"]
        )
        # 强制挂载 QA 状态标签（严禁静默吞异常）
        self.client.labels.add_label_to_task(task_id, status_label)

        if status_label == "QA-IN-PROGRESS":
            self.client.tasks.claim_task(task_id)
        elif status_label == "QA-READY":
            self.client.tasks.unassign_all(task_id)

        self._assert_post_compliance(task_id)
        return self.client.tasks.get_task(task_id)

    def _run_independent_qa_verification(self, task_id: int) -> None:
        """程序级强制实跑任务对应的 tests/qa/*.gd 独立测试脚本，不轻信 LLM 口头汇报"""
        snap = WorkflowGuard.get_task_snapshot(task_id)
        qa_files = WorkflowGuard.find_qa_test_files(task_id, snap)
        if not qa_files:
            if WorkflowGuard.is_admin_exempt(snap):
                print(f"[QA-GATE] 任务 #{task_id} 持有 ADMIN-无需验收 且无 tests/qa/*.gd 脚本，跳过自动化实跑。")
                return
            raise WorkflowGuardError(f"[QA-EXEC-ERROR] 任务 #{task_id} 未找到 tests/qa/*.gd 独立测试脚本！")
        if not os.path.isfile(GODOT_EXE):
            raise WorkflowGuardError(f"[QA-EXEC-ERROR] 找不到 Godot 可执行文件: {GODOT_EXE}，无法实跑 QA 套件！")
        for rel_path in qa_files:
            res_path = f"res://{rel_path}"
            print(f"[QA-GATE] 正在由门禁引擎实跑独立 QA 测试: {res_path} ...")
            proc = subprocess.run(
                [GODOT_EXE, "--headless", "--path", PROJECT_ROOT, "-s", "res://tests/run_all_tests.gd", "--", f"--file={res_path}"],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace"
            )
            if proc.returncode != 0 or "失败: 0" not in proc.stdout:
                tail = "\n".join((proc.stdout + "\n" + proc.stderr).splitlines()[-20:])
                raise WorkflowGuardError(
                    f"[QA-EXEC-FAIL] 独立 QA 测试 {res_path} 实跑未通过 (returncode={proc.returncode})！\n"
                    f"禁止流转至产品验收，请先修复或核查：\n{tail}"
                )
            print(f"[QA-GATE] ✔ {res_path} 实跑全部通过！")

    def transition_to_product_review(self, task_id: int, run_qa_exec: bool = True) -> dict:
        """
        移入 05 产品验收（受理人必须且仅能为 admin，打上 ADMIN-待验收）
        【硬性门禁】：
          1. 必须存在 Dev 的【HANDOFF】提测评论且必须具备 QA-PASS；
          2. 必须存在 tests/qa/ 下的独立异源 QA 测试脚本；
          3. 必须实际通过 Godot Headless 实跑校验。
        """
        WorkflowGuard.validate_product_review_entry(task_id)
        if run_qa_exec:
            self._run_independent_qa_verification(task_id)

        target_bid = BUCKET_NAME_TO_ID["产品验收"]
        self.safe_move_task(task_id, target_bid)
        
        # 精确清理全部过时过程标签及残留 Admin 状态标签
        stale_ids = list(FORBIDDEN_STALE_TAGS_AT_PRODUCT)
        self._remove_existing_labels(task_id, stale_ids + ["ADMIN-验收中", "ADMIN-验收不通过"])

        # 确保挂有 QA-PASS (ID: 73) 与 ADMIN-待验收 (ID: 51)，严禁静默吞异常
        snap = WorkflowGuard.get_task_snapshot(task_id)
        if 73 not in snap["labels"]:
            self.client.labels.add_label_by_id(task_id, 73)
        if 51 not in snap["labels"]:
            self.client.labels.add_label_by_id(task_id, 51)
            
        # 设置唯一受理人为 admin (User ID: 1)，严禁静默吞异常
        self.client.tasks.unassign_all(task_id)
        self.client.tasks.assign(task_id, 1)

        # 后置硬性合规检查：确保「等待我试玩验收」视图一定能看到该卡片
        self._assert_post_compliance(task_id)
        return self.client.tasks.get_task(task_id)

    def transition_to_done(self, task_id: int, run_qa_exec: bool = True) -> dict:
        """
        移入 06 已完成
        【硬性门禁】：必须获得 Admin 打标 ADMIN-已验收 或持有 ADMIN-无需验收 + QA-PASS！
        操作：若为免验直通归档且存在 tests/qa 脚本，强制实跑验证；清理过时标签；强制清空全部受理人，标记 done = true
        """
        WorkflowGuard.validate_closing(task_id)
        snap = WorkflowGuard.get_task_snapshot(task_id)

        if run_qa_exec and WorkflowGuard.is_admin_exempt(snap) and not WorkflowGuard.is_admin_approved(snap):
            self._run_independent_qa_verification(task_id)

        # 清理过时过程标签与冲突的 Admin 过程标签，确保 QA-PASS 标签在位
        stale_ids = list(FORBIDDEN_STALE_TAGS_AT_PRODUCT)
        self._remove_existing_labels(task_id, stale_ids + ["ADMIN-待验收", "ADMIN-验收中", "ADMIN-验收不通过"])
        if 73 not in snap["labels"] and WorkflowGuard.has_qa_pass(snap):
            self.client.labels.add_label_by_id(task_id, 73)

        res = self.client.tasks.archive_and_close_task(task_id, target_bucket_id=BUCKET_NAME_TO_ID["已完成"])
        self._assert_post_compliance(task_id)
        return res
