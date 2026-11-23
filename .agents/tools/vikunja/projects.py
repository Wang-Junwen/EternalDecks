"""
projects.py - 项目与视图查询
"""

class ProjectsAPI:
    def __init__(self, client):
        self.client = client

    def get_project(self, project_id: int = 2) -> dict:
        """获取项目详情"""
        return self.client.request("GET", f"/projects/{project_id}")

    def get_views(self, project_id: int = 2) -> list:
        """获取项目下的视图列表"""
        return self.client.request("GET", f"/projects/{project_id}/views")

    def get_users(self, project_id: int = 2) -> list:
        """获取项目协作者列表及权限"""
        return self.client.request("GET", f"/projects/{project_id}/users")
