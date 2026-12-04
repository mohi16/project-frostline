extends GutTest
## Gathering and deposit through the real scene: proximity, cycles, limits, storage.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const PHYSICS_HZ: int = 60
## Far from every prop and the depot.
const IDLE_SPOT: Vector3 = Vector3(0, 0, -30)

var _main: Node3D
var _player: CharacterBody3D
var _ledger: ResourceLedger


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	_player = _main.get_node("Player")
	_ledger = Sim.simulation.ledger
	await wait_physics_frames(2)


func test_player_gathers_from_tree_in_reach() -> void:
	var tree: GatherNode = _node_of("wood")
	_place_beside(tree)
	await wait_physics_frames(_frames(tree.def.cycle_seconds) + 5)
	assert_eq(_ledger.get_amount(PLAYER, "wood"), tree.def.yield_per_cycle_milli)
	# Regrowth keeps ticking in real time, so allow a few milli-units back.
	assert_between(tree.get_remaining(), tree.def.capacity_milli - tree.def.yield_per_cycle_milli, tree.def.capacity_milli - tree.def.yield_per_cycle_milli + 100)


func test_each_resource_kind_can_be_gathered() -> void:
	for resource_id: String in ["wood", "stone", "food"]:
		var node: GatherNode = _node_of(resource_id)
		_place_beside(node)
		await wait_physics_frames(_frames(node.def.cycle_seconds) + 5)
		assert_gt(_ledger.get_amount(PLAYER, resource_id), 0, resource_id)


func test_leaving_reach_interrupts_cycle() -> void:
	var tree: GatherNode = _node_of("wood")
	_place_beside(tree)
	await wait_physics_frames(_frames(tree.def.cycle_seconds * 0.75))
	_teleport(IDLE_SPOT)
	await wait_physics_frames(5)
	_place_beside(tree)
	await wait_physics_frames(_frames(tree.def.cycle_seconds * 0.75))
	assert_eq(_ledger.get_amount(PLAYER, "wood"), 0, "progress must restart after walking away")


func test_full_backpack_stops_gathering() -> void:
	_ledger.produce(PLAYER, "stone", Sim.balance.backpack_capacity_milli)
	var tree: GatherNode = _node_of("wood")
	_place_beside(tree)
	await wait_physics_frames(_frames(tree.def.cycle_seconds * 2.0))
	assert_eq(_ledger.get_amount(PLAYER, "wood"), 0)
	assert_eq(tree.get_remaining(), tree.def.capacity_milli)


func test_deposit_moves_backpack_into_storage() -> void:
	_teleport(IDLE_SPOT)
	_ledger.produce(PLAYER, "wood", 4000)
	_ledger.produce(PLAYER, "stone", 2000)
	_place_beside(_depot())
	await wait_physics_frames(_frames(Sim.balance.deposit_seconds_per_unit * 6 + 0.2))
	assert_eq(_ledger.get_inventory_total(PLAYER), 0)
	assert_eq(_ledger.get_amount(STORAGE, "wood"), 4000)
	assert_eq(_ledger.get_amount(STORAGE, "stone"), 2000)


func test_full_storage_keeps_items_in_backpack() -> void:
	_teleport(IDLE_SPOT)
	var wood_cap: int = _ledger.get_capacity(STORAGE, "wood")
	_ledger.produce(STORAGE, "wood", wood_cap)
	_ledger.produce(PLAYER, "wood", 2000)
	_place_beside(_depot())
	await wait_physics_frames(_frames(1.0))
	assert_eq(_ledger.get_amount(PLAYER, "wood"), 2000)
	assert_eq(_ledger.get_amount(STORAGE, "wood"), wood_cap)


func test_backpack_stack_shows_one_block_per_unit() -> void:
	_teleport(IDLE_SPOT)
	_ledger.produce(PLAYER, "wood", 3000)
	_ledger.produce(PLAYER, "food", 1000)
	assert_eq(_player.get_node("BackpackStack").get_child_count(), 4)


func _node_of(resource_id: String) -> GatherNode:
	# Nearest to spawn, so it is one of the guaranteed campsite props.
	var best: GatherNode = null
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var candidate: GatherNode = node
		if candidate.def.resource_id == resource_id and (best == null or candidate.global_position.length() < best.global_position.length()):
			best = candidate
	return best


func _depot() -> Node3D:
	return _main.get_node("StorageDepot")


## Puts the player just outside the target, on the side facing the map centre.
func _place_beside(target: Node3D) -> void:
	var away: Vector3 = -target.global_position
	away.y = 0.0
	_teleport(target.global_position + away.normalized() * 1.5)


func _teleport(pos: Vector3) -> void:
	_player.global_position = Vector3(pos.x, 0.0, pos.z)
	_player.reset_physics_interpolation()


func _frames(seconds: float) -> int:
	return ceili(seconds * PHYSICS_HZ)
