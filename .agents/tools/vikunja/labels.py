"""
labels.py - 标签管理
"""

class LabelsAPI:
    def __init__(self, client):
        self.client = client
        self._cached_labels = None

    def get_labels(self, force_refresh: bool = False) -> list:
        """获取所有可用标签"""
        if self._cached_labels is None or force_refresh:
            self._cached_labels = self.client.request("GET", "/labels")
        return self._cached_labels

    def get_label_by_title(self, title: str) -> dict:
        """根据名称精确查询标签"""
        labels = self.get_labels()
        for l in labels:
            if l.get("title") == title:
                return l
        raise ValueError(f"未找到标签: '{title}'")

    def add_label_to_task(self, task_id: int, label_title: str) -> dict:
        """为任务添加指定标签"""
        label = self.get_label_by_title(label_title)
        return self.client.request(
            "PUT",
            f"/tasks/{task_id}/labels",
            {"label_id": label["id"]}
        )

    def remove_label_from_task(self, task_id: int, label_title: str) -> dict:
        """从任务移除指定标签"""
        label = self.get_label_by_title(label_title)
        return self.client.request(
            "DELETE",
            f"/tasks/{task_id}/labels/{label['id']}"
        )
