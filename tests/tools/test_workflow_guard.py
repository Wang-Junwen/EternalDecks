#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
test_workflow_guard.py - 工作流物理硬门禁单元测试
目的:
  断言所有违规跃迁与越权操作（擅自done=true、未QA-PASS跳进产品验收、非验收阶段指派admin）
  在代码层被 100% 物理拦截，坚决杜绝任何漏网之鱼！
"""

import sys
import os
import unittest

tools_dir = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
vikunja_tools = os.path.join(tools_dir, ".agents", "tools")
if vikunja_tools not in sys.path:
    sys.path.insert(0, vikunja_tools)

from vikunja.client import VikunjaClient
from vikunja.guard import WorkflowGuard, WorkflowGuardError


class TestWorkflowGuard(unittest.TestCase):
    def setUp(self):
        self.client = VikunjaClient.for_agent("coordinator")

    def test_01_block_unapproved_closing(self):
        """【门禁 1】测试未获 Admin 验收的任务严禁标记 done=true 或归档"""
        task_id = 79  # 处于分析设计中的任务
        
        # 尝试通过 update_task 置为 done = True
        with self.assertRaises(WorkflowGuardError) as cm:
            self.client.tasks.update_task(task_id, {"done": True})
        self.assertIn("关单被物理阻断", str(cm.exception))
        print("  [PASS] test_01: update_task(done=True) 成功被物理门禁拦截")

        # 尝试通过 archive_and_close_task 关单
        with self.assertRaises(WorkflowGuardError) as cm:
            self.client.tasks.archive_and_close_task(task_id)
        self.assertIn("关单被物理阻断", str(cm.exception))
        print("  [PASS] test_01: archive_and_close_task 成功被物理门禁拦截")

    def test_02_block_unverified_product_review(self):
        """【门禁 2】测试未获 QA-PASS 的任务严禁移入产品验收泳道"""
        task_id = 79  # 处于分析设计中，缺少 QA-PASS
        
        with self.assertRaises(WorkflowGuardError) as cm:
            self.client.workflow.transition_to_product_review(task_id)
        self.assertIn("移入产品验收被物理阻断", str(cm.exception))
        print("  [PASS] test_02: transition_to_product_review 成功被物理门禁拦截")

    def test_03_block_unauthorized_admin_assignment(self):
        """【门禁 3】测试未达到产品验收门禁前严禁将受理人指派给 admin"""
        task_id = 79  # 处于分析设计中的任务，非产品验收阶段
        
        with self.assertRaises(WorkflowGuardError) as cm:
            self.client.tasks.assign(task_id, 1)  # 1 为 admin 用户 ID
        self.assertIn("移入产品验收被物理阻断", str(cm.exception))
        print("  [PASS] test_03: assign(admin) 成功被物理门禁拦截")

    def test_04_compliance_verifier_works(self):
        """【门禁 4】测试全盘合规巡检器正常无误运行"""
        from vikunja.verify_compliance import run_full_compliance_check
        code = run_full_compliance_check()
        self.assertEqual(code, 0, "当前数据库状态必须 100% 满足合规性！")
        print("  [PASS] test_04: 全盘合规巡检器 100% PASS")


if __name__ == "__main__":
    unittest.main()
