"""
client.py - Vikunja API 统一核心客户端
实现各 Agent 独立身份认证上下文隔离。
"""
import urllib.request
import urllib.error
import json
from .identity import get_base_url, get_token_for_agent, get_username_for_agent

class VikunjaAPIError(Exception):
    def __init__(self, status_code, message, body=None):
        super().__init__(f"Vikunja API Error [{status_code}]: {message}")
        self.status_code = status_code
        self.message = message
        self.body = body

class VikunjaClient:
    def __init__(self, role: str, token: str, base_url: str):
        self.role = role
        self.username = get_username_for_agent(role)
        self._token = token
        self.base_url = base_url.rstrip("/")
        self._opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))

        # 延迟动态导入，挂载子功能模块
        from .projects import ProjectsAPI
        from .buckets import BucketsAPI
        from .tasks import TasksAPI
        from .labels import LabelsAPI
        from .relations import RelationsAPI
        from .comments import CommentsAPI
        from .workflow import WorkflowAPI

        self.projects = ProjectsAPI(self)
        self.buckets = BucketsAPI(self)
        self.tasks = TasksAPI(self)
        self.labels = LabelsAPI(self)
        self.relations = RelationsAPI(self)
        self.comments = CommentsAPI(self)
        self.workflow = WorkflowAPI(self)

    @classmethod
    def for_agent(cls, role: str) -> "VikunjaClient":
        """
        工厂方法：为指定 Agent 角色创建专属 API 客户端实例。
        只加载该角色自身的 Token，实现身份物理隔离。
        """
        token = get_token_for_agent(role)
        base_url = get_base_url()
        return cls(role=role, token=token, base_url=base_url)

    def request(self, method: str, path: str, data=None):
        """发送经过身份签名的 REST 请求"""
        url = f"{self.base_url}{path}"
        req = urllib.request.Request(url, method=method.upper())
        req.add_header("Authorization", f"Bearer {self._token}")
        
        body = None
        if data is not None:
            req.add_header("Content-Type", "application/json")
            body = json.dumps(data).encode("utf-8")

        import time
        max_retries = 3
        for attempt in range(max_retries):
            try:
                with self._opener.open(req, data=body) as resp:
                    raw = resp.read().decode("utf-8")
                    return json.loads(raw) if raw else {}
            except urllib.error.HTTPError as e:
                raw_err = e.read().decode("utf-8")
                try:
                    parsed_err = json.loads(raw_err)
                    msg = parsed_err.get("message", raw_err)
                except Exception:
                    parsed_err = None
                    msg = raw_err
                # 针对 SQLite "database is locked" 瞬态并发锁进行指数回退重试
                if e.code == 500 and ("locked" in msg.lower() or "database is locked" in raw_err.lower() or attempt < max_retries - 1):
                    time.sleep(0.2 * (attempt + 1))
                    continue
                raise VikunjaAPIError(status_code=e.code, message=msg, body=parsed_err)

    def whoami(self) -> dict:
        """验证并查询当前客户端实际生效的用户身份"""
        return self.request("GET", "/user")
