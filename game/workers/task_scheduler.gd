class_name TaskScheduler
extends Node3D
## Spawns a Worker for every employed settler and hands out work (Phase 8B): each tree is claimed by
## at most one worker, the nearest free standing one within the workplace's radius. Steps the workers
## every physics frame, unless the headless runner steps them itself (manual_step).

const GROUP: StringName = &"task_scheduler"
## How far from the home shelter's centre a new worker starts (outside its walls).
const HOME_OFFSET: float = 3.0

## The headless runner drives step() itself.
var manual_step: bool = false

const WORKER_SCENE: PackedScene = preload("res://game/workers/worker.tscn")

## settler id -> Worker
var _workers: Dictionary[String, Worker] = {}
## tree node id -> Worker
var _claims: Dictionary[String, Worker] = {}


func _ready() -> void:
	add_to_group(GROUP)
	var workforce: Workforce = Sim.simulation.workforce
	workforce.assigned.connect(func(settler_id: String, _site_id: String) -> void: _spawn(settler_id))
	workforce.unassigned.connect(func(settler_id: String, _site_id: String) -> void: _remove(settler_id))
	for settler_id: String in workforce.get_workers():
		_spawn(settler_id)


func _physics_process(delta: float) -> void:
	if not manual_step:
		step(delta)


## One frame for every worker, in settler id order (deterministic).
func step(delta: float) -> void:
	var ids: Array[String] = Array(_workers.keys(), TYPE_STRING, &"", null)
	ids.sort()
	for settler_id: String in ids:
		_workers[settler_id].step(delta)


func get_worker(settler_id: String) -> Worker:
	return _workers.get(settler_id)


## QOL-E: a settler taken off work leaves; their figure returns to the shelter (SettlerFigures).
func _remove(settler_id: String) -> void:
	var worker: Worker = _workers.get(settler_id)
	if worker == null:
		return
	release_tree(worker)
	_workers.erase(settler_id)
	worker.queue_free()


## Nearest free standing node of the resource within the worker's workplace radius; claims it.
func claim_tree(worker: Worker, resource_id: String) -> GatherNode:
	release_tree(worker)
	var camp: Vector3 = worker.site.global_position
	var best: GatherNode = null
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var candidate: GatherNode = node
		if candidate.def.resource_id != resource_id or not candidate.needs_tool() or not candidate.is_standing():
			continue
		if _claims.has(candidate.node_id) or _flat(candidate.global_position, camp) > worker.site.def.work_radius 				or not workable(candidate):
			continue
		if best == null or _flat(candidate.global_position, worker.global_position) < _flat(best.global_position, worker.global_position):
			best = candidate
	if best != null:
		_claims[best.node_id] = worker
	return best


## During a Cold Surge only nodes on thawed ground are worked (spec 10: workers stay inside the frost line).
func workable(node: GatherNode) -> bool:
	var sim: Simulation = Sim.simulation
	return not sim.cold_surge.active or sim.heat.is_point_thawed(Vector2(node.global_position.x, node.global_position.z))


func release_tree(worker: Worker) -> void:
	for node_id: String in _claims.keys():
		if _claims[node_id] == worker:
			_claims.erase(node_id)


## Standing trees and rocks as detour circles Vector3(x, z, radius), except the one being walked to.
func obstacles(except: GatherNode) -> Array[Vector3]:
	var circles: Array[Vector3] = []
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var prop: GatherNode = node
		if prop != except and prop.needs_tool() and prop.is_standing():
			circles.append(Vector3(prop.global_position.x, prop.global_position.z, Worker.TRUNK_RADIUS * prop.scale.x))
	return circles


func _spawn(settler_id: String) -> void:
	if _workers.has(settler_id):
		return
	var site_id: String = Sim.simulation.workforce.get_job(settler_id)
	var site: ConstructionSite = null
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		if (node as ConstructionSite).site_id == site_id:
			site = node
	if site == null:
		return
	var worker: Worker = WORKER_SCENE.instantiate()
	worker.setup(settler_id, site, self)
	add_child(worker)
	worker.global_position = _start_for(settler_id, site)
	_workers[settler_id] = worker


## Beside the settler's home shelter, on the side facing the workplace, so a new worker walks to work
## from where their figure stood instead of appearing at the workplace (FB-10). The workplace itself
## if nobody has a shelter.
func _start_for(settler_id: String, site: ConstructionSite) -> Vector3:
	var found: Vector2 = Sim.simulation.population.get_survivor_position(settler_id)
	var home: ConstructionSite = null
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		var candidate: ConstructionSite = node
		if candidate.def.housing > 0 and candidate.get_state() == ConstructionLedger.COMPLETE and (home == null \
				or Vector2(candidate.global_position.x, candidate.global_position.z).distance_to(found) < Vector2(home.global_position.x, home.global_position.z).distance_to(found)):
			home = candidate
	if home == null:
		return site.global_position + Vector3(1.5, 0.0, 1.5)
	var toward: Vector3 = site.global_position - home.global_position
	toward.y = 0.0
	return home.global_position + (toward.normalized() if toward.length() > 0.01 else Vector3.RIGHT) * HOME_OFFSET


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
