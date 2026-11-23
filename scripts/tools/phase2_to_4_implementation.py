#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
Phase 2~4: 看板核心配置与规范落地
执行角色: coordinator_agent
"""
import urllib.request
import json
import os
import time

os.environ['NO_PROXY'] = 'localhost,127.0.0.1'
os.environ['no_proxy'] = 'localhost,127.0.0.1'

opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
BASE_URL = "http://127.0.0.1:3456/api/v1"

def api(method, endpoint, token, data=None):
    headers = {
        'Authorization': f'Bearer {token}',
        'Content-Type': 'application/json; charset=utf-8'
    }
    encoded_data = json.dumps(data, ensure_ascii=False).encode('utf-8') if data else None
    req = urllib.request.Request(f"{BASE_URL}{endpoint}", data=encoded_data, headers=headers, method=method)
    try:
        with opener.open(req) as resp:
            raw = resp.read().decode('utf-8')
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        err = e.read().decode('utf-8', errors='ignore')
        print(f"  [API Error {e.code}] {method} {endpoint}: {err}")
        return {'_error': True, 'code': e.code, 'body': err}
    except Exception as e:
        print(f"  [Network Error] {method} {endpoint}: {e}")
        return {'_error': True, 'msg': str(e)}

def run():
    print("=================================================================")
    print("Phase 2~4: 《Eternal Decks》看板核心配置落地")
    print("=================================================================")

    # 1. 登录 coordinator_agent
    login_resp = api('POST', '/login', None, {'username': 'coordinator_agent', 'password': '1234qwer'})
    token = login_resp.get('token')
    if not token:
        print("致命错误: coordinator_agent 登录失败！")
        return
    print(">>> 1. coordinator_agent 登录认证成功！")

    project_id = 2
    kanban_view_id = 12

    # 2. 项目重命名与更新
    print("\n>>> 2. 规范化升级主 Project...")
    p_update = api('POST', f"/projects/{project_id}", token, {
        'title': 'Eternal Decks',
        'description': '《永恒牌 Eternal Decks》多 Agent 协同研发唯一事实来源主看板 (Single Source of Truth)'
    })
    print(f"  Project ID {project_id} 已更新为: {p_update.get('title')}")

    # 3. 清理旧任务卡片
    print("\n>>> 3. 清除旧项目卡片数据...")
    tasks = api('GET', f"/projects/{project_id}/tasks?per_page=200", token)
    if isinstance(tasks, list):
        print(f"  发现旧卡片共 {len(tasks)} 张，正在执行全量清除...")
        for t in tasks:
            api('DELETE', f"/tasks/{t['id']}", token)
            time.sleep(0.02)
        print("  所有旧卡片清除完毕！")

    # 4. 清理旧泳道
    print("\n>>> 4. 清除旧看板泳道...")
    old_buckets = api('GET', f"/projects/{project_id}/views/{kanban_view_id}/buckets", token)
    if isinstance(old_buckets, list):
        for b in old_buckets:
            api('DELETE', f"/projects/{project_id}/views/{kanban_view_id}/buckets/{b['id']}", token)
            time.sleep(0.03)
        print(f"  已清除 {len(old_buckets)} 个旧泳道！")

    # 5. 重建 7 大标准 Manual Buckets
    print("\n>>> 5. 创建 7 条标准 Manual Buckets (带 WIP 限制)...")
    target_buckets = [
        {"title": "01 待分析", "limit": 0},
        {"title": "02 分析设计", "limit": 5},
        {"title": "03 待开发", "limit": 0},
        {"title": "04 开发中", "limit": 5},
        {"title": "05 待验证", "limit": 3},
        {"title": "06 验证中", "limit": 3},
        {"title": "07 已完成", "limit": 0}
    ]

    new_buckets = {}
    for idx, b_cfg in enumerate(target_buckets):
        res = api('PUT', f"/projects/{project_id}/views/{kanban_view_id}/buckets", token, {
            'title': b_cfg['title'],
            'limit': b_cfg['limit'],
            'position': (idx + 1) * 1000
        })
        if isinstance(res, dict) and 'id' in res:
            new_buckets[b_cfg['title']] = res['id']
            print(f"  [泳道创建成功] ID {res['id']}: {b_cfg['title']} (WIP 限制: {b_cfg['limit'] or '不限'})")
        time.sleep(0.05)

    default_bucket_id = new_buckets.get("01 待分析", 0)
    done_bucket_id = new_buckets.get("07 已完成", 0)

    # 6. 配置 View 12（Kanban）默认与完成泳道
    print("\n>>> 6. 配置研发主看板属性 (绑定 Default & Done Bucket)...")
    v_update = api('POST', f"/projects/{project_id}/views/{kanban_view_id}", token, {
        'title': '01 研发主看板',
        'default_bucket_id': default_bucket_id,
        'done_bucket_id': done_bucket_id,
        'bucket_configuration_mode': 'manual'
    })
    print(f"  看板配置更新成功: 默认泳道={default_bucket_id}, 完成泳道={done_bucket_id}")

    # 7. 更新其他管理视图标题
    print("\n>>> 7. 规范化 4 大管理视图...")
    api('POST', f"/projects/{project_id}/views/11", token, {'title': '02 任务总表'})
    api('POST', f"/projects/{project_id}/views/10", token, {'title': '03 迭代计划'})
    api('POST', f"/projects/{project_id}/views/9", token, {'title': '04 需求与反馈入口'})
    print("  4 大视图 (Kanban, Table, Gantt, List) 规范化命名完成！")

    # 8. 建立 Labels 统一标签体系
    print("\n>>> 8. 建立 26 个统一 Labels (TYPE / AGENT / ADMIN / STATUS)...")
    labels_to_create = [
        # TYPE
        {"title": "TYPE-需求", "hex_color": "3B82F6", "description": "新功能需求"},
        {"title": "TYPE-Bug", "hex_color": "EF4444", "description": "软件缺陷"},
        {"title": "TYPE-规则", "hex_color": "F59E0B", "description": "桌游规则相关"},
        {"title": "TYPE-Core", "hex_color": "8B5CF6", "description": "核心逻辑"},
        {"title": "TYPE-UI", "hex_color": "10B981", "description": "界面与交互"},
        {"title": "TYPE-Test", "hex_color": "06B6D4", "description": "测试相关"},
        {"title": "TYPE-TechDebt", "hex_color": "6B7280", "description": "技术债"},
        {"title": "TYPE-优化", "hex_color": "EC4899", "description": "体验和性能优化"},
        {"title": "TYPE-Release", "hex_color": "F97316", "description": "版本管理"},
        # AGENT
        {"title": "AGENT-Admin", "hex_color": "DC2626", "description": "Admin / Product Owner"},
        {"title": "AGENT-Coordinator", "hex_color": "2563EB", "description": "Coordinator Agent"},
        {"title": "AGENT-Designer", "hex_color": "D97706", "description": "Designer Agent"},
        {"title": "AGENT-CoreDev", "hex_color": "7C3AED", "description": "Core Dev Agent"},
        {"title": "AGENT-UIDev", "hex_color": "059669", "description": "UI Dev Agent"},
        {"title": "AGENT-BugAnalyst", "hex_color": "B91C1C", "description": "Bug Analyst Agent"},
        {"title": "AGENT-Bugfixer", "hex_color": "EA580C", "description": "Bugfixer Agent"},
        {"title": "AGENT-QA", "hex_color": "0891B2", "description": "QA Agent"},
        # ADMIN
        {"title": "ADMIN-待决策", "hex_color": "E11D48", "description": "等待 Admin 产品决策"},
        {"title": "ADMIN-待验收", "hex_color": "F59E0B", "description": "等待 Admin 实机试玩或体验验收"},
        {"title": "ADMIN-已验收", "hex_color": "16A34A", "description": "Admin 已完成产品验收"},
        {"title": "ADMIN-验收不通过", "hex_color": "991B1B", "description": "产品验收不通过"},
        {"title": "ADMIN-无需验收", "hex_color": "9CA3AF", "description": "无需 Admin 参与"},
        # STATUS
        {"title": "STATUS-BLOCKED", "hex_color": "DC2626", "description": "被依赖或环境阻塞"},
        {"title": "STATUS-NEEDS-DESIGN", "hex_color": "F59E0B", "description": "需要补充设计"},
        {"title": "STATUS-NEEDS-RCA", "hex_color": "D97706", "description": "等待根因分析"},
        {"title": "STATUS-REGRESSION", "hex_color": "7C3AED", "description": "需要回归测试"}
    ]

    # 获取现有标签防重
    existing_labels_list = api('GET', '/labels', token) or []
    existing_labels = {l['title']: l['id'] for l in existing_labels_list if isinstance(l, dict) and 'title' in l}

    created_label_ids = {}
    for l_cfg in labels_to_create:
        t = l_cfg['title']
        if t in existing_labels:
            created_label_ids[t] = existing_labels[t]
            print(f"  [复用标签] ID {existing_labels[t]}: {t}")
        else:
            res = api('PUT', '/labels', token, l_cfg)
            if isinstance(res, dict) and 'id' in res:
                created_label_ids[t] = res['id']
                print(f"  [创建标签] ID {res['id']}: {t} (#{l_cfg['hex_color']})")
        time.sleep(0.04)

    # 9. 注入标准任务模板参考卡片
    print("\n>>> 9. 注入标准任务模板与试玩规范卡片...")
    template_task = api('PUT', f"/projects/{project_id}/tasks", token, {
        'title': '【规范模板】ED - Development Task Template (标准研发与验收模板)',
        'description': """## 1. 任务目标
说明需要解决的问题或实现的功能。

## 2. 来源与背景
- 来源：Admin / Designer / QA / Bug Analyst / Coordinator
- 母本章节：
- 关联任务：

## 3. 需求与预期
- 当前情况：
- 预期结果：
- 任务范围：
- 非本次范围：

## 4. 实施方案
- 涉及模块：
- 技术方案：
- 前置依赖：
- 接口与规则契约：

## 5. 验收标准
- [ ] 功能符合预期
- [ ] 边界情况正确
- [ ] 自动化测试通过
- [ ] 不破坏现有功能
- [ ] UI 检查通过（适用时）

## 6. Agent 执行记录
- 主要执行 Agent：
- 实施内容：
- 修改文件：
- Git Branch：
- Commit：

## 7. QA 验证
- [ ] 单元测试
- [ ] 集成测试
- [ ] 自动化回归
- [ ] UI 检查
- [ ] 变异测试（适用时）
- [ ] 内存审计（适用时）
测试结果：
测试报告：

## 8. Admin 产品验收
- 是否需要 Admin 验收：
- 试玩结果：
- 产品验收结论：
- 补充意见：

## 9. 最终交付
- 最终结果：
- Release Version：
- Git Tag：""",
        'bucket_id': default_bucket_id,
        'priority': 1
    })
    
    # 归入 01 待分析
    if isinstance(template_task, dict) and 'id' in template_task:
        api('POST', f"/projects/{project_id}/views/{kanban_view_id}/buckets/{default_bucket_id}/tasks", token, {'task_id': template_task['id']})
        # 关联标签
        if 'TYPE-TechDebt' in created_label_ids:
            api('PUT', f"/tasks/{template_task['id']}/labels", token, {'label_id': created_label_ids['TYPE-TechDebt']})
        print(f"  [模板卡片入库] ID {template_task['id']}: 标准任务模板已置于【01 待分析】")

    playtest_task = api('PUT', f"/projects/{project_id}/tasks", token, {
        'title': '【规范模板】Playtest Feedback 试玩反馈模板',
        'description': """## Playtest Feedback (Admin 实机试玩反馈专用)

- 反馈来源：Admin 实机试玩
- 游戏版本：
- 任务类型：BUG / UX / RULE / FEATURE
- 发生场景：
- 操作步骤：
- 实际表现：
- 预期表现：
- 影响程度：
- 截图或录屏：
- Admin 补充意见：

---
### 标准处理流水线:
Admin 创建反馈任务 ➔ 01 待分析 ➔ Bug Analyst / Designer 认领 ➔ 根因定位或规则分析 ➔ 03 待开发 ➔ 开发修复 ➔ QA 验证 ➔ Admin 必要时再次试玩 ➔ 07 已完成""",
        'bucket_id': default_bucket_id,
        'priority': 1
    })
    if isinstance(playtest_task, dict) and 'id' in playtest_task:
        api('POST', f"/projects/{project_id}/views/{kanban_view_id}/buckets/{default_bucket_id}/tasks", token, {'task_id': playtest_task['id']})
        if 'ADMIN-待验收' in created_label_ids:
            api('PUT', f"/tasks/{playtest_task['id']}/labels", token, {'label_id': created_label_ids['ADMIN-待验收']})
        print(f"  [模板卡片入库] ID {playtest_task['id']}: 试玩反馈模板已置于【01 待分析】")

    print("\n=================================================================")
    print("Phase 2~4 看板核心配置与规范已 100% 成功落地！")
    print("=================================================================")

if __name__ == '__main__':
    run()
