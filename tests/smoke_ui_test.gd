# UI 表现层冒烟与挂载测试 (Headless 验证)
extends SceneTree

func _init() -> void:
	print("==================================================")
	print("【永恒牌 Eternal Decks】UI 场景与表现层冒烟测试")
	print("==================================================")

	var main_scene_path: String = "res://scenes/main/Main.tscn"
	var main_packed = load(main_scene_path)
	if main_packed == null:
		print("  [FAIL] 无法加载主场景: %s" % main_scene_path)
		quit(1)
		return

	var main_node = main_packed.instantiate()
	if main_node == null:
		print("  [FAIL] 无法实例化主场景")
		quit(1)
		return

	root.add_child(main_node)
	if main_node.has_method("_ready"):
		main_node._ready()
	
	var board_view = main_node.board_view
	if board_view != null:
		if board_view.has_method("_ready") and board_view.field_slot_nodes.is_empty():
			board_view._ready()
		print("  [PASS] BoardView 节点存在且成功挂载")
	else:
		print("  [FAIL] 未找到 BoardView 节点")
		quit(1)
		return

	# 检查 GameEngine 是否被正确初始化
	var engine = main_node.get("engine")
	if engine != null and engine is GameEngine:
		print("  [PASS] Main 成功初始化 GameEngine")
	else:
		print("  [FAIL] Main 缺少有效的 GameEngine 实例")
		quit(1)
		return

	# 检查场域插槽数量 (3行 x 4槽 = 12)
	var slots_found: int = 0
	if board_view.field_slot_nodes.size() == 3:
		for r in range(3):
			slots_found += board_view.field_slot_nodes[r].size()
	if slots_found == 12:
		print("  [PASS] 场域 3x4 共 12 个 CardSlot 插槽构建完整")
	else:
		print("  [FAIL] 场域插槽数量不符: 实际=%d" % slots_found)
		quit(1)
		return

	# 检查河流插槽 (5槽: 4普通 + 1奖励)
	if board_view.river_slot_nodes.size() == 5:
		print("  [PASS] 生命之河 5 个插槽构建完整 (Slot 0~3 为普通槽，Slot 4 为 R 牌奖励专用槽)")
	else:
		print("  [FAIL] 河流插槽数量不符: 实际=%d" % board_view.river_slot_nodes.size())
		quit(1)
		return

	# 检查永恒者视图 (3位)
	if board_view.eternal_view_nodes.size() == 3:
		print("  [PASS] 3 位永恒者展示牌 (Phoenix, Skeleton, Medusa) 挂载正常")
	else:
		print("  [FAIL] 永恒者展示牌挂载不全")
		quit(1)
		return

	# 检查当前魔像手牌视图挂载 (初始 3 张)
	if board_view.hand_card_nodes.size() == 3:
		print("  [PASS] 当前魔像初始手牌视图完整渲染: 手牌数量=%d" % board_view.hand_card_nodes.size())
	else:
		print("  [FAIL] 手牌视图未正确渲染: 实际=%d" % board_view.hand_card_nodes.size())
		quit(1)
		return

	print("==================================================")
	print("UI 场景无头冒烟测试全部通过！无报错、无空引用！")
	print("==================================================")
	quit(0)
