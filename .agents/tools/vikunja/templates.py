"""
templates.py - 本地规范模板加载器
让各 Agent 在提交任务或发表评论时直接读取本地对应的 Markdown 规范模板。
"""
import os

TEMPLATES_DIR = os.path.abspath(
    os.path.join(os.path.dirname(__file__), "..", "templates")
)

TEMPLATE_FILES = {
    "task": "development_task_template.md",
    "development": "development_task_template.md",
    "playtest": "playtest_feedback_template.md",
    "feedback": "playtest_feedback_template.md",
    "rca": "bug_rca_template.md",
    "bug_rca": "bug_rca_template.md",
    "qa": "qa_report_template.md",
    "qa_report": "qa_report_template.md",
    "release": "release_template.md",
}

def load_template(template_name: str) -> str:
    """读取指定本地模板文本"""
    key = template_name.lower().strip()
    filename = TEMPLATE_FILES.get(key)
    if not filename:
        raise ValueError(
            f"未知模板名称: '{template_name}'。可选模板: {list(set(TEMPLATE_FILES.keys()))}"
        )
    filepath = os.path.join(TEMPLATES_DIR, filename)
    if not os.path.exists(filepath):
        raise FileNotFoundError(f"未找到模板文件: {filepath}")
    with open(filepath, "r", encoding="utf-8") as f:
        return f.read()

def get_template_path(template_name: str) -> str:
    """获取模板绝对文件路径"""
    key = template_name.lower().strip()
    filename = TEMPLATE_FILES.get(key)
    if not filename:
        raise ValueError(f"未知模板名称: '{template_name}'")
    return os.path.join(TEMPLATES_DIR, filename)
