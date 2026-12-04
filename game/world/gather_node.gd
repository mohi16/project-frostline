class_name GatherNode
extends Node3D
## A gatherable world object. Its amount lives in the simulation; this node only shows it.

const GROUP: StringName = &"gather_nodes"
## Scale of the depletable part when almost empty.
const MIN_VISUAL_SCALE: float = 0.45
const SHAKE_ANGLE: float = 0.14
const SHAKE_SECONDS: float = 0.2
const RESIZE_SECONDS: float = 0.25

@export var def: GatherNodeDef
## Holds every mesh; shaken when hit.
@export var visual: Node3D
## Shrinks as the node is used up, hidden when empty.
@export var depletable: Node3D

## Stable simulation id, set by the world before the node enters the tree.
var node_id: String = ""

var _shake_tween: Tween


func _ready() -> void:
	add_to_group(GROUP)
	if node_id.is_empty():
		push_error("GatherNode without node_id: " + str(get_path()))
		return
	var nodes: ResourceNodes = Sim.simulation.resource_nodes
	nodes.add_node(node_id, def)
	nodes.node_changed.connect(_on_node_changed)
	_show(nodes.get_remaining(node_id), false)


func get_remaining() -> int:
	return Sim.simulation.resource_nodes.get_remaining(node_id)


## Purely visual wobble for a landed hit.
func shake() -> void:
	if _shake_tween != null:
		_shake_tween.kill()
	visual.rotation.z = 0.0
	_shake_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_shake_tween.tween_property(visual, "rotation:z", SHAKE_ANGLE, SHAKE_SECONDS * 0.25)
	_shake_tween.tween_property(visual, "rotation:z", -SHAKE_ANGLE * 0.6, SHAKE_SECONDS * 0.35)
	_shake_tween.tween_property(visual, "rotation:z", 0.0, SHAKE_SECONDS * 0.4)


func _on_node_changed(changed_id: String, remaining: int) -> void:
	if changed_id == node_id:
		_show(remaining, true)


func _show(remaining: int, animate: bool) -> void:
	var ratio: float = float(remaining) / def.capacity_milli
	var target: Vector3 = Vector3.ONE * lerpf(MIN_VISUAL_SCALE, 1.0, ratio)
	depletable.visible = remaining > 0
	if animate:
		create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_property(depletable, "scale", target, RESIZE_SECONDS).set_trans(Tween.TRANS_BACK)
	else:
		depletable.scale = target
