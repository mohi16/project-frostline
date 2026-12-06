class_name GatherNode
extends Node3D
## A gatherable world object. Its amount, damage and regrowth live in the simulation; this node only
## shows them. Forage shrinks as it is picked. Trees lean further with every hit, fall when felled
## (leaving a stump that regrows a sapling); rocks shrink crack by crack and leave rubble.

const GROUP: StringName = &"gather_nodes"
## Scale of the depletable part when almost empty.
const MIN_VISUAL_SCALE: float = 0.45
## A regrowing sapling starts this small.
const SAPLING_SCALE: float = 0.2
const SHAKE_ANGLE: float = 0.14
const SHAKE_SECONDS: float = 0.2
const RESIZE_SECONDS: float = 0.25
## A tree about to fall leans this far (radians) away from the last hit.
const MAX_LEAN: float = 0.16
const FALL_SECONDS: float = 0.7
const RUBBLE_NAME: String = "Rubble"

@export var def: GatherNodeDef
## Holds every mesh; shaken when hit.
@export var visual: Node3D
## Shrinks as the node is used up (forage, rocks) or regrows from a sapling (trees).
@export var depletable: Node3D

## Stable simulation id, set by the world before the node enters the tree.
var node_id: String = ""

var _shake_tween: Tween
var _falling: bool = false


func _ready() -> void:
	add_to_group(GROUP)
	if node_id.is_empty():
		push_error("GatherNode without node_id: " + str(get_path()))
		return
	var nodes: ResourceNodes = Sim.simulation.resource_nodes
	nodes.add_node(node_id, def, Vector2(global_position.x, global_position.z))
	nodes.node_changed.connect(_on_node_changed)
	nodes.node_restored.connect(_on_node_restored)
	Sim.simulation.harvesting.struck.connect(_on_struck)
	Sim.simulation.harvesting.node_broken.connect(_on_broken)
	# Phase 10: a loaded save changes amounts after this node drew itself.
	Sim.loaded.connect(_show.bind(false))
	_show(false)


func get_remaining() -> int:
	return Sim.simulation.resource_nodes.get_remaining(node_id)


## True for trees and rocks: harvested with a tool, never by standing near them.
func needs_tool() -> bool:
	return not def.harvest_tool.is_empty()


## Can be struck now (a standing tree or an unbroken rock).
func is_standing() -> bool:
	return Sim.simulation.resource_nodes.is_standing(node_id)


## Purely visual wobble for a landed hit.
func shake() -> void:
	if _shake_tween != null:
		_shake_tween.kill()
	visual.rotation.z = 0.0
	_shake_tween = _tween()
	_shake_tween.tween_property(visual, "rotation:z", SHAKE_ANGLE, SHAKE_SECONDS * 0.25)
	_shake_tween.tween_property(visual, "rotation:z", -SHAKE_ANGLE * 0.6, SHAKE_SECONDS * 0.35)
	_shake_tween.tween_property(visual, "rotation:z", 0.0, SHAKE_SECONDS * 0.4)


func _on_struck(_actor_id: String, struck_id: String, _damage: float, _well_timed: bool) -> void:
	if struck_id != node_id:
		return
	shake()
	if def.drops_progressively:
		_show(true)
	elif not _falling:
		# A tree leans a little more with every hit: visible progress toward the fall.
		depletable.rotation.x = MAX_LEAN * Sim.simulation.resource_nodes.get_damage_ratio(node_id)


func _on_broken(broken_id: String) -> void:
	if broken_id != node_id:
		return
	if def.drops_progressively:
		_show(true)
		return
	_falling = true
	# Tip over toward the logs: the simulation decided the fall line.
	var fall: Vector2 = Sim.simulation.harvesting.get_fall_direction(node_id)
	var local_dir: Vector3 = (global_basis.inverse() * Vector3(fall.x, 0.0, fall.y)).normalized()
	var axis: Vector3 = Vector3.UP.cross(local_dir).normalized()
	var tween: Tween = _tween()
	var tip: Callable = func(angle: float) -> void: depletable.basis = Basis(axis, angle).scaled(depletable.scale)
	tween.tween_method(tip, 0.0, PI * 0.5, FALL_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		_falling = false
		depletable.basis = Basis.IDENTITY
		_show(false))


func _on_node_changed(changed_id: String, _remaining: int) -> void:
	if changed_id == node_id and not _falling:
		_show(true)


func _on_node_restored(restored_id: String) -> void:
	if restored_id == node_id:
		_show(true)


func _show(animate: bool) -> void:
	var nodes: ResourceNodes = Sim.simulation.resource_nodes
	var ratio: float = float(nodes.get_remaining(node_id)) / def.capacity_milli
	var target: Vector3 = Vector3.ONE * lerpf(MIN_VISUAL_SCALE, 1.0, ratio)
	if needs_tool() and not def.drops_progressively:
		# Trees: size follows the wood they hold, from a sapling on the stump to full grown.
		target = Vector3.ONE * lerpf(SAPLING_SCALE, 1.0, ratio)
		depletable.rotation.x = MAX_LEAN * nodes.get_damage_ratio(node_id)
	depletable.visible = nodes.get_remaining(node_id) > 0
	var rubble: Node3D = visual.get_node_or_null(RUBBLE_NAME)
	if rubble != null:
		rubble.visible = not nodes.is_standing(node_id)
	if animate:
		_tween().tween_property(depletable, "scale", target, RESIZE_SECONDS).set_trans(Tween.TRANS_BACK)
	else:
		depletable.scale = target


func _tween() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
