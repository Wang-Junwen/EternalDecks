"""
comments.py - 任务评论与标准化结构化交付报告
"""

class CommentsAPI:
    def __init__(self, client):
        self.client = client

    def get_comments(self, task_id: int) -> list:
        """获取任务的所有评论列表"""
        return self.client.request("GET", f"/tasks/{task_id}/comments")

    def add_comment(self, task_id: int, comment_text: str) -> dict:
        """以当前 Agent 的真实身份发布评论"""
        return self.client.request(
            "PUT",
            f"/tasks/{task_id}/comments",
            {"comment": comment_text}
        )

    def add_handoff_comment(
        self,
        task_id: int,
        recipient: str,
        doc_path: str = "",
        summary: str = "",
        dependencies: str = "无阻塞项",
        next_steps: str = ""
    ) -> dict:
        """发布标准化交接评论（HANDOFF）"""
        content = (
            f"### 📋 【HANDOFF】工作交接记录\n"
            f"- **交接人**：`{self.client.username}`\n"
            f"- **接收人**：`{recipient}`\n"
            f"- **交付物路径**：`{doc_path}`\n"
            f"- **核心摘要**：{summary}\n"
            f"- **前置依赖**：{dependencies}\n"
            f"- **建议下一步**：{next_steps}\n"
        )
        return self.add_comment(task_id, content)

    def add_qa_report_comment(
        self,
        task_id: int,
        result: str,
        passed_cases: int,
        total_cases: int,
        report_path: str = "",
        notes: str = ""
    ) -> dict:
        """发布标准化 QA 验收报告（QA-REPORT）"""
        content = (
            f"### 🧪 【QA-REPORT】验收测试结论\n"
            f"- **测试人员**：`{self.client.username}`\n"
            f"- **测试结论**：**{result.upper()}**\n"
            f"- **用例覆盖**：`{passed_cases}/{total_cases}` 通过\n"
            f"- **测试报告**：`{report_path}`\n"
            f"- **补充说明**：{notes}\n"
        )
        return self.add_comment(task_id, content)

    def add_rca_report_comment(
        self,
        task_id: int,
        root_cause: str,
        repro_steps: str,
        fix_suggestion: str
    ) -> dict:
        """发布标准化根因分析报告（RCA-REPORT）"""
        content = (
            f"### 🔍 【RCA-REPORT】缺陷根因分析\n"
            f"- **分析人员**：`{self.client.username}`\n"
            f"- **重现步骤**：{repro_steps}\n"
            f"- **根因定位**：{root_cause}\n"
            f"- **修复建议**：{fix_suggestion}\n"
        )
        return self.add_comment(task_id, content)
