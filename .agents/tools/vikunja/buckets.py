"""
buckets.py - 六大生命周期泳道查询与 WIP Limit 校验
"""

class BucketsAPI:
    def __init__(self, client):
        self.client = client

    def get_buckets(self, project_id: int = 2, view_id: int = 12) -> list:
        """获取看板所有泳道详情（包含 id, title, limit, count）"""
        return self.client.request("GET", f"/projects/{project_id}/views/{view_id}/buckets")

    def get_bucket_by_name(self, name_pattern: str, project_id: int = 2, view_id: int = 12) -> dict:
        """根据名称关键词查询泳道"""
        buckets = self.get_buckets(project_id, view_id)
        for b in buckets:
            if name_pattern in b.get("title", ""):
                return b
        raise ValueError(f"未找到名称匹配 '{name_pattern}' 的泳道")

    def check_wip_limit(self, bucket_id: int, project_id: int = 2, view_id: int = 12) -> tuple:
        """
        检查泳道是否达到 WIP 限制。
        返回: (is_exceeded, current_count, limit)
        """
        buckets = self.get_buckets(project_id, view_id)
        for b in buckets:
            if b.get("id") == bucket_id:
                limit = b.get("limit", 0)
                count = b.get("count", 0)
                if limit > 0 and count >= limit:
                    return (True, count, limit)
                return (False, count, limit)
        raise ValueError(f"未找到 ID 为 {bucket_id} 的泳道")
