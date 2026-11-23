"""
identity.py - 独立账号身份与 Token 隔离中枢
确保每个 Agent 只能获取并使用自己角色的 API Token，严禁全局暴露或越权使用。
"""
import os
import re

ENV_FILE_PATH = os.path.abspath(
    os.path.join(os.path.dirname(__file__), "..", "..", "..", ".env.vikunja")
)

ROLE_TO_ENV_VAR = {
    "coordinator": "VIKUNJA_TOKEN_COORDINATOR",
    "designer": "VIKUNJA_TOKEN_DESIGNER",
    "core_dev": "VIKUNJA_TOKEN_CORE_DEV",
    "ui_dev": "VIKUNJA_TOKEN_UI_DEV",
    "bug_analyst": "VIKUNJA_TOKEN_BUG_ANALYST",
    "bugfixer": "VIKUNJA_TOKEN_BUGFIXER",
    "qa": "VIKUNJA_TOKEN_QA",
}

ROLE_TO_USERNAME = {
    "coordinator": "coordinator_agent",
    "designer": "designer_agent",
    "core_dev": "core_dev_agent",
    "ui_dev": "ui_dev_agent",
    "bug_analyst": "bug_analyst_agent",
    "bugfixer": "bugfix_agent",
    "qa": "qa_agent",
}

USERNAME_TO_ID = {
    "admin": 1,
    "coordinator_agent": 2,
    "designer_agent": 3,
    "qa_agent": 5,
    "core_dev_agent": 6,
    "ui_dev_agent": 7,
    "bug_analyst_agent": 8,
    "bugfix_agent": 9,
}

ROLE_TO_ID = {
    role: USERNAME_TO_ID[uname] for role, uname in ROLE_TO_USERNAME.items()
}

def get_user_id_for_agent(role: str) -> int:
    """获取角色对应的 numeric user ID"""
    role_norm = role.lower().strip()
    if role_norm in ROLE_TO_ID:
        return ROLE_TO_ID[role_norm]
    if role_norm in USERNAME_TO_ID:
        return USERNAME_TO_ID[role_norm]
    raise ValueError(f"未知角色或用户名: {role}")


def _load_env_file():
    """解析本地 .env.vikunja 文件内容为字典"""
    env_vars = {}
    if not os.path.exists(ENV_FILE_PATH):
        return env_vars
    with open(ENV_FILE_PATH, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            m = re.match(r'^([A-Za-z0-9_]+)\s*=\s*["\']?(.*?)["\']?$', line)
            if m:
                k, v = m.group(1), m.group(2)
                env_vars[k] = v
    return env_vars

def get_base_url():
    """获取 API Base URL"""
    envs = _load_env_file()
    return os.environ.get("VIKUNJA_BASE_URL", envs.get("VIKUNJA_BASE_URL", "http://127.0.0.1:3456/api/v1"))

def get_token_for_agent(role: str) -> str:
    """
    根据角色获取对应的独立 API Token。
    仅返回当前指定角色的 Token，不暴露其他角色的 Token。
    """
    role_norm = role.lower().strip()
    if role_norm not in ROLE_TO_ENV_VAR:
        raise ValueError(
            f"未知的 Agent 角色: '{role}'。可选角色: {list(ROLE_TO_ENV_VAR.keys())}"
        )
    
    var_name = ROLE_TO_ENV_VAR[role_norm]
    # 优先从系统环境变量读取，其次从 .env.vikunja 读取
    token = os.environ.get(var_name)
    if not token:
        envs = _load_env_file()
        token = envs.get(var_name)
        
    if not token:
        raise RuntimeError(
            f"未找到角色 '{role}' 的 API Token (环境变量: {var_name})，请检查 .env.vikunja 凭证文件！"
        )
    return token

def get_username_for_agent(role: str) -> str:
    """获取角色对应的实际 Vikunja 用户名"""
    role_norm = role.lower().strip()
    return ROLE_TO_USERNAME.get(role_norm, "")
