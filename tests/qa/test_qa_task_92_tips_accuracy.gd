# tests/qa/test_qa_task_92_tips_accuracy.gd
# Task #92 独立 QA 黑盒验收：验证永恒者 Tips 弹窗彻底移除虚假“复苏达成奖励”描述
class_name TestQATask92TipsAccuracy
extends TestCase

const TooltipData = preload("res://scripts/core/models/TooltipData.gd")

func get_suite_name() -> String:
	return "【QA 独立验收 #92】卡牌 Tips 规则描述准确性与无虚假复苏奖励审计"

func _mount_scene(node: Node) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame
	return node

func _unmount_and_free(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func _collect_all_label_texts(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	elif node is RichTextLabel:
		out.append((node as RichTextLabel).text)
	for child in node.get_children():
		_collect_all_label_texts(child, out)

func run() -> void:
	print("  >>> [QA-92-01] 逐一唤醒全部永恒者 Tips 弹窗并审计文本真实性")
	var tip_scene: PackedScene = load("res://scenes/ui/UniversalHoverTooltip.tscn")
	var tip: Control = tip_scene.instantiate()
	await _mount_scene(tip)

	var engine := GameEngine.new()
	engine.initialize_stage_a(42)
	var st := engine.get_state()

	for et_id in ["ET_PHOENIX", "ET_GHOST", "ET_MINOTAUR", "ET_MEDUSA", "ET_KING"]:
		var data := TooltipData.build_eternal_tooltip_data(et_id, st)
		tip.display(data, Vector2(200, 200))
		await tip.get_tree().process_frame

		var texts: Array[String] = []
		_collect_all_label_texts(tip, texts)
		var merged := "\n".join(texts)

		assert_false(merged.contains("复苏达成奖励"), "%s Tips 严禁包含虚假的'复苏达成奖励'标题！" % et_id)
		assert_false(merged.contains("唤醒该永恒者时：立即获得"), "%s Tips 严禁包含虚假的唤醒奖励文案！" % et_id)
		assert_true(merged.contains("全场神威诅咒"), "%s Tips 必须保留正确的全场神威诅咒说明" % et_id)

	await _unmount_and_free(tip)
