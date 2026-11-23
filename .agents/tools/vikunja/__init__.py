"""
Vikunja 多 Agent 看板独立工具包
"""
from .client import VikunjaClient, VikunjaAPIError
from .identity import get_token_for_agent, get_username_for_agent, get_base_url
from .templates import load_template, get_template_path

__all__ = [
    "VikunjaClient",
    "VikunjaAPIError",
    "get_token_for_agent",
    "get_username_for_agent",
    "get_base_url",
    "load_template",
    "get_template_path"
]
