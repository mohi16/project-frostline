class_name GatheringComponent
extends Node
## Automatic proximity actions (spec 7): deposit when at storage, otherwise gather from the
## nearest node in reach. Sends commands to the simulation; never changes amounts itself.

## A swing landed on target. The last swing of a cycle is the one that gathers.
signal hit(target: GatherNode)

## Swings per gather cycle; feel only, the cycle length comes from data.
const SWINGS_PER_CYCLE: int = 2
const DEPOSIT_GROUP: StringName = &"deposit_points"
const PLAYER: String = Simulation.PLAYER_INVENTORY

## Node currently being gathered, or null.
var target: GatherNode = null
## Seconds into the current gather cycle.
var progress: float = 0.0

var _deposit_timer: float = 0.0

@onready var _body: Node3D = get_parent()


func _physics_process(delta: float) -> void:
	var balance: Balance = Sim.balance
	var ledger: ResourceLedger = Sim.simulation.ledger
	if ledger.get_inventory_total(PLAYER) > 0 and _near_deposit(balance.deposit_range):
		_set_target(null)
		_deposit_timer += delta
		while _deposit_timer >= balance.deposit_seconds_per_unit:
			_deposit_timer -= balance.deposit_seconds_per_unit
			if not _deposit_one(ledger):
				_deposit_timer = 0.0
				break
		return
	# Primed so the first unit goes in the moment the player arrives.
	_deposit_timer = balance.deposit_seconds_per_unit
	_set_target(_find_target(balance.gather_range, ledger))
	if target == null:
		return
	var swing: float = target.def.cycle_seconds / SWINGS_PER_CYCLE
	var swings_before: int = floori(progress / swing)
	progress += delta
	if floori(progress / swing) > swings_before:
		hit.emit(target)
	if progress >= target.def.cycle_seconds:
		progress = 0.0
		Sim.simulation.resource_nodes.gather(target.node_id, ledger, PLAYER)


func _deposit_one(ledger: ResourceLedger) -> bool:
	for resource_id: String in ledger.get_resources(PLAYER):
		var amount: int = mini(ResourceLedger.MILLI_PER_UNIT, ledger.get_amount(PLAYER, resource_id))
		if ledger.transfer(PLAYER, Simulation.STORAGE, resource_id, amount).ok:
			return true
	return false


func _find_target(reach: float, ledger: ResourceLedger) -> GatherNode:
	# Keep the current node while valid so passing near another one never resets progress.
	if target != null and _can_gather(target, reach, ledger):
		return target
	var best: GatherNode = null
	var best_distance: float = INF
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var candidate: GatherNode = node
		var distance: float = _flat_distance(candidate.global_position)
		if distance < best_distance and _can_gather(candidate, reach, ledger):
			best = candidate
			best_distance = distance
	return best


func _can_gather(node: GatherNode, reach: float, ledger: ResourceLedger) -> bool:
	return _flat_distance(node.global_position) <= reach \
		and node.get_remaining() > 0 \
		and ledger.get_free_capacity(PLAYER, node.def.resource_id) > 0


func _near_deposit(reach: float) -> bool:
	for node: Node in get_tree().get_nodes_in_group(DEPOSIT_GROUP):
		if _flat_distance((node as Node3D).global_position) <= reach:
			return true
	return false


func _set_target(node: GatherNode) -> void:
	if node != target:
		target = node
		progress = 0.0


func _flat_distance(point: Vector3) -> float:
	return Vector2(point.x - _body.global_position.x, point.z - _body.global_position.z).length()
