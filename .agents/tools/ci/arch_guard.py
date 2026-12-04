#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
arch_guard.py - 《Eternal Decks》静态架构门禁与 CI 核心守护脚本

实现 PRD #113 第 4.2 节规定的 5 项硬性门禁：
  - G-01: scripts/core/**/*.gd 零 Node/Control/scenes/Autoload 依赖
  - G-02: scripts/scenes/tests 零与全局 class_name 同名的 preload 遮蔽
  - G-03: project.godot [autoload] 注册脚本禁止声明 class_name
  - G-04: scripts/scenes/tests/data/assets/docs 零孤立 .uid 残片
  - G-05: Headless Core 单测套件 (--suite=core) 100% 通过

仅依赖 Python 3 标准库，Windows / Linux 通用，退出码 0 放行 / 非 0 阻断。
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Dict, List, Optional, Set, Tuple


REPO_ROOT = Path(__file__).resolve().parents[3]

WINDOWS_GODOT_CANDIDATES = [
    r"D:\Program Files (x86)\Godot\Godot_v4.4.1-stable_win64_console.exe",
    r"D:\Program Files (x86)\Godot\Godot_v4.4.1-stable_win64.exe",
    r"C:\Program Files\Godot\Godot_v4.4.1-stable_win64_console.exe",
]

G01_FORBIDDEN_PATTERNS: List[Tuple[str, re.Pattern]] = [
    ("禁止引用场景树节点基类 (Node/Node2D/Control/CanvasItem/SceneTree)", re.compile(r"\b(Node|Node2D|Control|CanvasItem|SceneTree)\b")),
    ("禁止引用表现层场景路径 (res://scenes/)", re.compile(r"res://scenes/")),
    ("禁止引用全局 Autoload 单例或 /root/", re.compile(r"\b(GameSession|SaveService|SettingsService)\b|/root/")),
    ("禁止使用节点树 API 或 @onready", re.compile(r"\bget_tree\s*\(|\bget_node\b|@onready")),
]


def _configure_stdio() -> None:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            try:
                stream.reconfigure(encoding="utf-8", errors="replace")
            except Exception:
                pass


def strip_gd_comment(line: str) -> str:
    """剥离行内未被引号包裹的 # 注释，保留字符串字面量内容。"""
    in_single = False
    in_double = False
    escaped = False
    for idx, ch in enumerate(line):
        if escaped:
            escaped = False
            continue
        if ch == "\\":
            escaped = True
            continue
        if ch == "'" and not in_double:
            in_single = not in_single
        elif ch == '"' and not in_single:
            in_double = not in_double
        elif ch == "#" and not in_single and not in_double:
            return line[:idx]
    return line


def iter_gd_files(root: Path, rel_dirs: List[str]) -> List[Path]:
    files: List[Path] = []
    for rel in rel_dirs:
        base = root / rel
        if not base.is_dir():
            continue
        for dp, dns, fns in os.walk(base):
            dns[:] = sorted(d for d in dns if d not in {".godot", "__pycache__", ".git"})
            for fn in sorted(fns):
                if fn.endswith(".gd"):
                    files.append(Path(dp) / fn)
    return files


def check_g01_core_isolation(root: Path) -> List[str]:
    violations: List[str] = []
    for path in iter_gd_files(root, ["scripts/core"]):
        rel = path.relative_to(root).as_posix()
        with path.open("r", encoding="utf-8", errors="replace") as f:
            for lineno, raw in enumerate(f, 1):
                code = strip_gd_comment(raw).strip()
                if not code:
                    continue
                for desc, pat in G01_FORBIDDEN_PATTERNS:
                    if pat.search(code):
                        violations.append(f"{rel}:{lineno} [{desc}] -> {code}")
    return violations


def collect_global_class_names(root: Path) -> Dict[str, str]:
    class_map: Dict[str, str] = {}
    pat = re.compile(r"^\s*class_name\s+(\w+)")
    for path in iter_gd_files(root, ["scripts", "scenes"]):
        rel = path.relative_to(root).as_posix()
        with path.open("r", encoding="utf-8", errors="replace") as f:
            for lineno, raw in enumerate(f, 1):
                code = strip_gd_comment(raw)
                m = pat.match(code)
                if m:
                    class_map[m.group(1)] = f"{rel}:{lineno}"
    return class_map


def check_g02_preload_shadows(root: Path, include_tests: bool = True) -> List[str]:
    class_map = collect_global_class_names(root)
    scan_dirs = ["scripts", "scenes"] + (["tests"] if include_tests else [])
    pat = re.compile(r"^\s*(?:const|var)\s+(\w+)\b.*preload\s*\(")
    violations: List[str] = []
    for path in iter_gd_files(root, scan_dirs):
        rel = path.relative_to(root).as_posix()
        with path.open("r", encoding="utf-8", errors="replace") as f:
            for lineno, raw in enumerate(f, 1):
                code = strip_gd_comment(raw)
                m = pat.match(code)
                if m:
                    ident = m.group(1)
                    if ident in class_map:
                        violations.append(
                            f"{rel}:{lineno} preload 变量 '{ident}' 遮蔽全局 class_name（定义于 {class_map[ident]}）"
                        )
    return violations


def check_g03_autoload_no_class_name(root: Path) -> List[str]:
    godot_proj = root / "project.godot"
    if not godot_proj.is_file():
        return ["缺失 project.godot，无法校验 [autoload]"]

    autoloads: List[Tuple[str, str]] = []
    in_autoload = False
    with godot_proj.open("r", encoding="utf-8", errors="replace") as f:
        for raw in f:
            line = raw.strip()
            if line.startswith("["):
                in_autoload = (line == "[autoload]")
                continue
            if in_autoload and "=" in line and not line.startswith(";"):
                name, rhs = line.split("=", 1)
                res_path = rhs.strip().strip('"').lstrip("*")
                autoloads.append((name.strip(), res_path))

    violations: List[str] = []
    pat = re.compile(r"^\s*class_name\s+(\w+)")
    for name, res_path in autoloads:
        if not res_path.startswith("res://"):
            continue
        rel_path = res_path[len("res://"):]
        target = root / rel_path
        if not target.is_file():
            violations.append(f"Autoload '{name}' 目标脚本不存在: {rel_path}")
            continue
        with target.open("r", encoding="utf-8", errors="replace") as f:
            for lineno, raw in enumerate(f, 1):
                code = strip_gd_comment(raw)
                m = pat.match(code)
                if m:
                    violations.append(
                        f"{rel_path}:{lineno} Autoload '{name}' 严禁声明 class_name '{m.group(1)}'"
                    )
    return violations


def check_g04_orphan_uids(root: Path) -> List[str]:
    scan_dirs = ["scripts", "scenes", "tests", "data", "assets", "docs"]
    orphans: List[str] = []
    for rel_dir in scan_dirs:
        base = root / rel_dir
        if not base.is_dir():
            continue
        for dp, dns, fns in os.walk(base):
            dns[:] = sorted(d for d in dns if d not in {".godot", "__pycache__", ".git"})
            for fn in sorted(fns):
                if fn.endswith(".uid"):
                    uid_path = Path(dp) / fn
                    src_path = Path(str(uid_path)[:-4])
                    if not src_path.exists():
                        orphans.append(uid_path.relative_to(root).as_posix())
    return orphans


def find_godot_binary() -> Optional[str]:
    env_bin = os.environ.get("GODOT_BIN", "").strip()
    if env_bin and os.path.isfile(env_bin):
        return env_bin
    for cmd in ("godot", "godot4", "Godot_v4.4.1-stable_win64_console.exe"):
        found = shutil.which(cmd)
        if found:
            return found
    for cand in WINDOWS_GODOT_CANDIDATES:
        if os.path.isfile(cand):
            return cand
    return None


def check_g05_headless_core(root: Path, require_godot: bool = False) -> Tuple[str, List[str]]:
    godot_bin = find_godot_binary()
    if not godot_bin:
        if require_godot:
            return "FAIL", ["未找到 Godot 可执行文件（已指定 --require-godot），无法运行 G-05"]
        return "SKIP", ["未检测到 Godot 可执行文件（可通过 GODOT_BIN 环境变量指定），跳过 G-05"]

    cmd = [
        godot_bin,
        "--headless",
        "--path",
        str(root),
        "-s",
        "res://tests/run_all_tests.gd",
        "--",
        "--suite=core",
    ]
    proc = subprocess.run(cmd, cwd=str(root), capture_output=True, text=True, encoding="utf-8", errors="replace")
    output = (proc.stdout or "") + "\n" + (proc.stderr or "")
    issues: List[str] = []
    if proc.returncode != 0:
        issues.append(f"Godot --suite=core 退出码非零: {proc.returncode}")
    m = re.search(r"测试总体汇总:\s*(\d+)\s*套件\s*\|\s*断言总数:\s*(\d+)\s*\|\s*通过:\s*(\d+)\s*\|\s*失败:\s*(\d+)", output)
    if not m:
        issues.append("未在输出中找到测试汇总统计行，可能存在脚本解析中断")
    else:
        suites, total, passed, failed = map(int, m.groups())
        if suites == 0 or total == 0 or failed > 0 or passed != total:
            issues.append(f"Core 测试未全绿: suites={suites}, total={total}, passed={passed}, failed={failed}")
    if issues:
        tail = "\n".join(output.splitlines()[-25:])
        issues.append(f"输出尾部摘要:\n{tail}")
        return "FAIL", issues
    return "PASS", [f"{m.group(1)} 套件 | 断言 {m.group(3)}/{m.group(2)} 全绿通过 ({godot_bin})"]


def main() -> int:
    _configure_stdio()
    parser = argparse.ArgumentParser(description="Eternal Decks 静态架构门禁检查工具 (G-01 ~ G-05)")
    parser.add_argument("--root", default=str(REPO_ROOT), help="仓库根目录路径")
    parser.add_argument("--skip-godot", action="store_true", help="跳过 G-05 Headless Godot Core 测试")
    parser.add_argument("--require-godot", action="store_true", help="若未找到 Godot 则视为失败")
    parser.add_argument("--only-g05", action="store_true", help="仅运行 G-05 Headless Core 单测门禁")
    parser.add_argument("--no-tests-shadow-scan", action="store_true", help="G-02 仅扫描 scripts/ 与 scenes/，忽略 tests/")
    args = parser.parse_args()

    root = Path(args.root).resolve()
    print(f"=== Eternal Decks 架构门禁巡检 (root={root}) ===")

    has_failure = False
    if not args.only_g05:
        gates = [
            ("G-01", "Core 层零 Node/UI/Autoload 依赖", lambda: check_g01_core_isolation(root)),
            ("G-02", "全局 class_name 零 preload 遮蔽", lambda: check_g02_preload_shadows(root, include_tests=not args.no_tests_shadow_scan)),
            ("G-03", "Autoload 脚本禁止声明 class_name", lambda: check_g03_autoload_no_class_name(root)),
            ("G-04", "全仓零孤立 .uid 残片", lambda: check_g04_orphan_uids(root)),
        ]
        for code, title, fn in gates:
            violations = fn()
            if violations:
                has_failure = True
                print(f"[FAIL] {code} {title}: 发现 {len(violations)} 处违规")
                for v in violations[:50]:
                    print(f"  - {v}")
                if len(violations) > 50:
                    print(f"  ... 其余 {len(violations) - 50} 处省略")
            else:
                print(f"[PASS] {code} {title}: 0 违规")

    if not args.skip_godot:
        status, details = check_g05_headless_core(root, require_godot=args.require_godot)
        if status == "FAIL":
            has_failure = True
        print(f"[{status}] G-05 Headless Core 单测门禁: {details[0]}")
        for extra in details[1:]:
            print(extra)
    else:
        print("[SKIP] G-05 Headless Core 单测门禁 (--skip-godot)")

    if has_failure:
        print("=== 门禁结果: BLOCKED (存在未通过项) ===")
        return 1
    print("=== 门禁结果: PASS (全部启用门禁放行) ===")
    return 0


if __name__ == "__main__":
    sys.exit(main())
