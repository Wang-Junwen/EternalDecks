# tests/framework/ui_geometry_auditor.gd
# QA 独立黑盒 UI 几何与交互不变量审计器 (UI Geometry & Hit-Test Auditor)
# 用于自动扫描场景树中的高度塌陷、文本挤压重叠、视口越界与按钮点击遮挡等实机视觉/交互缺陷
class_name UIGeometryAuditor
extends RefCounted

const VIEWPORT_W: float = 1920.0
const VIEWPORT_H: float = 1080.0

class AuditResult extends RefCounted:
	var passed: bool = true
	var issues: Array[String] = []

	func add_issue(msg: String) -> void:
		passed = false
		issues.append(msg)

## 对挂载到场景树的根节点执行全量几何与遮挡审计
static func audit_tree(root_node: Node, check_viewport_bounds: bool = true) -> AuditResult:
	var result := AuditResult.new()
	if root_node == null or not root_node.is_inside_tree():
		result.add_issue("根节点为空或未挂载进场景树")
		return result

	var controls: Array[Control] = []
	_collect_visible_controls(root_node, controls)

	for ctrl in controls:
		# 1. 按钮与文本标签的高度/宽度塌陷检测
		if ctrl is Button or ctrl is Label:
			var r := ctrl.get_global_rect()
			if ctrl.visible and ctrl.modulate.a > 0.05:
				if r.size.y < 10.0 and ctrl.get_rect().size.y < 10.0:
					# 忽略空文本占位 Label
					var txt: String = ctrl.get("text") if ctrl.get("text") != null else ""
					if txt.strip_edges() != "":
						result.add_issue("[高度塌陷] %s (%s) 文本='%s' 实际渲染尺寸过小: %s" % [ctrl.name, ctrl.get_path(), txt.substr(0, 20), str(r.size)])

		# 2. Label 文本内部垂直溢出检测 (实际行高超出控件高度)
		if ctrl is Label:
			var lbl := ctrl as Label
			if lbl.text.strip_edges() != "" and lbl.visible and lbl.modulate.a > 0.05:
				var min_sz := lbl.get_minimum_size()
				var actual_sz := lbl.size
				if actual_sz.y > 0.0 and min_sz.y > actual_sz.y + 4.0 and not lbl.clip_text:
					result.add_issue("[文本纵向挤压] Label %s (%s) 最小所需高度 %.1f > 实际高度 %.1f (可能产生重影)" % [lbl.name, lbl.get_path(), min_sz.y, actual_sz.y])

		# 3. 视口越界截断检测 (仅检查非 ScrollContainer 内部子控件的顶层/面板节点)
		if check_viewport_bounds and ctrl is PanelContainer:
			if not _is_inside_scroll_container(ctrl):
				var gr := ctrl.get_global_rect()
				if gr.size.x > 0 and gr.size.y > 0:
					if gr.position.x < -4.0 or gr.position.y < -4.0 or gr.end.x > VIEWPORT_W + 4.0 or gr.end.y > VIEWPORT_H + 4.0:
						result.add_issue("[视口越界] %s (%s) 矩形 %s 超出 1920x1080 安全边界" % [ctrl.name, ctrl.get_path(), str(gr)])

	# 4. 同级可交互按钮矩形重叠检测 (防止重影/双弹窗重叠)
	_check_sibling_button_overlaps(root_node, result)

	return result

static func _collect_visible_controls(node: Node, out: Array[Control]) -> void:
	if node is Control:
		var ctrl := node as Control
		if not ctrl.visible:
			return
		out.append(ctrl)
	for child in node.get_children():
		_collect_visible_controls(child, out)

static func _is_inside_scroll_container(node: Node) -> bool:
	var p := node.get_parent()
	while p != null:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false

static func _check_sibling_button_overlaps(node: Node, result: AuditResult) -> void:
	var buttons: Array[Button] = []
	for child in node.get_children():
		if child is CanvasItem and (not (child as CanvasItem).visible or (child as CanvasItem).modulate.a <= 0.05):
			continue
		if child is CanvasLayer and not (child as CanvasLayer).visible:
			continue
		if child is Button:
			buttons.append(child as Button)
		_check_sibling_button_overlaps(child, result)

	for i in range(buttons.size()):
		for j in range(i + 1, buttons.size()):
			var b1 := buttons[i]
			var b2 := buttons[j]
			var r1 := b1.get_global_rect()
			var r2 := b2.get_global_rect()
			# 允许 1px 浮点误差
			var inter := r1.intersection(r2)
			if inter.size.x > 2.0 and inter.size.y > 2.0:
				result.add_issue("[按钮重叠] %s %s 与 %s %s 发生非法交叠 (交集 %s)" % [b1.name, str(r1), b2.name, str(r2), str(inter.size)])
