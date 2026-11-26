# 全项目五级 UI CanvasLayer 渲染层级治理契约与挂载工具 (PRD #99)
class_name UILayers
extends RefCounted

const LAYER_SCREEN: int = 0
const LAYER_FX: int = 10
const LAYER_MODAL: int = 50
const LAYER_HANDOVER: int = 70
const LAYER_TOOLTIP: int = 100

const LAYER_NODE_NAMES: Dictionary = {
	LAYER_SCREEN: &"ScreenLayer",
	LAYER_FX: &"FXLayer",
	LAYER_MODAL: &"ModalLayer",
	LAYER_HANDOVER: &"HandoverLayer",
	LAYER_TOOLTIP: &"TooltipLayer",
}

const ORDERED_LAYERS: Array[int] = [
	LAYER_SCREEN,
	LAYER_FX,
	LAYER_MODAL,
	LAYER_HANDOVER,
	LAYER_TOOLTIP,
]


## 创建并初始化标准配置的 CanvasLayer 容器，保证与视口坐标系 1:1 对齐
static func create_canvas_layer(layer_name: StringName, layer_id: int) -> CanvasLayer:
	var canvas_layer := CanvasLayer.new()
	canvas_layer.name = layer_name
	canvas_layer.layer = layer_id
	canvas_layer.follow_viewport_enabled = false
	canvas_layer.offset = Vector2.ZERO
	canvas_layer.scale = Vector2.ONE
	canvas_layer.rotation = 0.0
	return canvas_layer


## 向上追溯节点树查找实现了 get_ui_layer(layer_id) 的宿主（如 Main）；
## 若未找到（独立实例化场景单测模式），则在 context_node 下查找或懒创建 LocalLayer_<layer_id>
static func resolve_layer(context_node: Node, layer_id: int) -> CanvasLayer:
	if context_node == null or not is_instance_valid(context_node):
		return null

	var cursor: Node = context_node
	while cursor != null:
		if cursor.has_method(&"get_ui_layer"):
			var host_layer: Variant = cursor.call(&"get_ui_layer", layer_id)
			if host_layer is CanvasLayer and is_instance_valid(host_layer):
				return host_layer as CanvasLayer
		cursor = cursor.get_parent()

	var local_name := StringName("LocalLayer_%d" % layer_id)
	var existing := context_node.get_node_or_null(NodePath(local_name))
	if existing is CanvasLayer and is_instance_valid(existing):
		var existing_layer := existing as CanvasLayer
		existing_layer.layer = layer_id
		return existing_layer

	var local_layer := create_canvas_layer(local_name, layer_id)
	context_node.add_child(local_layer)
	return local_layer


## 将目标节点安全挂载（或迁移）至指定渲染层 CanvasLayer
static func mount_to_layer(context_node: Node, target: Node, layer_id: int) -> CanvasLayer:
	var layer := resolve_layer(context_node, layer_id)
	if target == null or not is_instance_valid(target) or layer == null:
		return layer

	var old_parent := target.get_parent()
	if old_parent == layer:
		return layer

	if old_parent != null:
		if target.is_inside_tree() and layer.is_inside_tree():
			target.reparent(layer, false)
		else:
			old_parent.remove_child(target)
			layer.add_child(target)

		if old_parent is CanvasLayer and old_parent.name.begins_with("LocalLayer_") and old_parent.get_child_count() == 0:
			old_parent.queue_free()
	else:
		layer.add_child(target)

	return layer


## 沿父链向上查找最近的 CanvasLayer 祖先并返回其 layer 值（无则返回 0）
static func get_effective_canvas_layer(node: Node) -> int:
	if node == null or not is_instance_valid(node):
		return 0

	var cursor: Node = node
	while cursor != null:
		if cursor is CanvasLayer:
			return (cursor as CanvasLayer).layer
		cursor = cursor.get_parent()

	return 0
