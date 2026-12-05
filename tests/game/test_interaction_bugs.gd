extends GutTest
## QOL-A regression tests for bugs from playtest 1 (docs/FEEDBACK_REGISTER.md).
## FB-07: standing at storage with wood while the fires burn played the deposit sound without end:
## the fuel top-up moved slivers every tick, and the unit it moved was handed straight back.
## FB-09: a supply cache "not working": a full backpack takes nothing and nothing said why.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const PHYSICS_HZ: int = 60

var _main: Node3D
var _sim: Simulation
var _player: CharacterBody3D
## [from, to, resource, amount] of every transfer while a test watches.
var _transfers: Array[Array] = []


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	add_child_autofree(AutoInteract.new())
	_sim = Sim.simulation
	_player = _main.get_node("Player")
	_transfers.clear()
	_sim.ledger.transferred.connect(func(from_id: String, to_id: String, resource_id: String, amount: int) -> void:
		_transfers.append([from_id, to_id, resource_id, amount]))
	await wait_physics_frames(2)


func test_fb07_fuel_top_up_at_storage_moves_whole_units_not_slivers() -> void:
	_complete("bld_campfire")
	_complete("bld_shelter")
	_sim.construction.start_site("bld_relay_1")
	# The campfire burns wood from storage for the shelter; storage sits exactly at the fuel reserve.
	_set_storage("wood", _sim.fuel_reserve_milli("wood"))
	# Wood the open relay still needs: the storage step keeps it in the pack except to top up fuel.
	_sim.ledger.produce(PLAYER, "wood", 12000)
	_teleport(_main.get_node("StorageDepot").global_position + Vector3(1.0, 0, 0))
	_transfers.clear()
	await wait_physics_frames(PHYSICS_HZ * 30)
	var deposits: Array[int] = []
	var pickups: int = 0
	for transfer: Array in _transfers:
		if transfer[0] == PLAYER and transfer[1] == STORAGE:
			deposits.append(transfer[3])
		elif transfer[0] == STORAGE and transfer[1] == PLAYER:
			pickups += 1
	assert_eq(pickups, 0, "storage never hands the fuel top-up back (deposit/pickup ping-pong)")
	assert_gt(deposits.size(), 0, "the fire burned and the reserve was topped up")
	for amount: int in deposits:
		assert_eq(amount % ResourceLedger.MILLI_PER_UNIT, 0, "a top-up is a whole unit, never a sliver")
	# 30 s at 1.5 wood/min burns under one unit: one top-up, maybe two, not one per tick.
	assert_lte(deposits.size(), 2, "one deposit (and one sound) per unit, not per tick")
	_assert_conserved()


func test_fb07_no_storage_transfer_with_an_empty_backpack() -> void:
	_complete("bld_campfire")
	_complete("bld_shelter")
	_set_storage("wood", _sim.fuel_reserve_milli("wood"))
	_teleport(_main.get_node("StorageDepot").global_position + Vector3(1.0, 0, 0))
	_transfers.clear()
	await wait_physics_frames(PHYSICS_HZ * 5)
	assert_eq(_transfers.filter(func(t: Array) -> bool: return t[0] == PLAYER or t[1] == PLAYER), [], "nothing moves, nothing sounds")


func test_fb07_full_storage_takes_nothing_and_reports_nothing() -> void:
	_sim.ledger.produce(STORAGE, "stone", _sim.ledger.get_free_capacity(STORAGE, "stone"))
	_sim.ledger.produce(PLAYER, "stone", 4000)
	_teleport(_main.get_node("StorageDepot").global_position + Vector3(1.0, 0, 0))
	_transfers.clear()
	await wait_physics_frames(PHYSICS_HZ * 3)
	assert_eq(_transfers.filter(func(t: Array) -> bool: return t[0] == PLAYER and t[1] == STORAGE), [])
	assert_eq(_sim.ledger.get_amount(PLAYER, "stone"), 4000, "kept in the pack")
	var rejected: TransactionResult = _sim.ledger.transfer(PLAYER, STORAGE, "stone", 1000)
	assert_false(rejected.ok, "the ledger refuses")
	assert_eq(_transfers.size(), 0, "a refused transfer emits nothing, so no feedback plays")


func test_fb09_full_backpack_at_a_cache_takes_nothing_and_says_so() -> void:
	var cache: BuriedCache = await _revealed_cache()
	_sim.ledger.produce(PLAYER, "wood", Sim.balance.backpack_capacity_milli)
	_teleport(cache.global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(PHYSICS_HZ)
	assert_eq(_cache_total(cache), 13000, "nothing taken, nothing lost")
	await wait_process_frames(2)
	assert_string_contains((cache.get_node("%Label") as Label3D).text, "Backpack full")
	assert_string_contains((cache.get_node("%Label") as Label3D).text, "loot, walk up to take it")


func test_fb09_partial_pickup_keeps_the_rest_in_the_cache() -> void:
	var cache: BuriedCache = await _revealed_cache()
	# Room for 9 of the cache's 13 units, whatever the backpack's capacity.
	_sim.ledger.produce(PLAYER, "wood", Sim.balance.backpack_capacity_milli - 9000)
	_teleport(cache.global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(PHYSICS_HZ * 2)
	assert_eq(_sim.ledger.get_inventory_total(PLAYER), Sim.balance.backpack_capacity_milli, "the pack filled up")
	assert_eq(_cache_total(cache), 4000, "the rest stays in the cache")
	await wait_process_frames(2)
	assert_string_contains((cache.get_node("%Label") as Label3D).text, "Backpack full", "and the cache says why it stopped")
	_assert_conserved()


func _revealed_cache() -> BuriedCache:
	_sim.ledger.produce(STORAGE, "wood", 30000)
	for site_id: String in ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_geothermal"]:
		_complete(site_id)
	var cache: BuriedCache = _main.get_node("CacheGeothermal")
	await wait_physics_frames(ceili((Sim.balance.thaw_seconds + 1.0) * PHYSICS_HZ))
	assert_true(_sim.discoveries.is_revealed(cache.cache_id))
	return cache


func _cache_total(cache: BuriedCache) -> int:
	var total: int = 0
	for resource_id: String in _sim.discoveries.get_cache_resources(cache.cache_id):
		total += _sim.discoveries.get_cache_amount(cache.cache_id, resource_id)
	return total


func _set_storage(resource_id: String, amount: int) -> void:
	var stored: int = _sim.ledger.get_amount(STORAGE, resource_id)
	if stored > amount:
		_sim.ledger.consume(STORAGE, resource_id, stored - amount)
	elif stored < amount:
		_sim.ledger.produce(STORAGE, resource_id, amount - stored)


func _teleport(pos: Vector3) -> void:
	_player.global_position = Vector3(pos.x, 0.0, pos.z)
	_player.reset_physics_interpolation()


func _complete(site_id: String) -> void:
	var def: BuildingDef = _sim.construction.get_def(site_id)
	if _sim.construction.get_state(site_id).is_empty():
		_sim.construction.start_site(site_id)
	for resource_id: String in def.cost_milli:
		var remaining: int = _sim.construction.get_remaining(site_id, resource_id)
		while remaining > 0:
			var amount: int = mini(remaining, Sim.balance.backpack_capacity_milli)
			_sim.ledger.produce(PLAYER, resource_id, amount)
			_sim.construction.deliver(site_id, PLAYER, resource_id, amount)
			remaining -= amount


func _assert_conserved() -> void:
	var ledger: ResourceLedger = _sim.ledger
	for resource_id: String in ["wood", "stone", "food"]:
		var expected: int = ledger.starting_stock.get(resource_id, 0) + ledger.total_produced.get(resource_id, 0) \
			- ledger.total_consumed.get(resource_id, 0) - ledger.total_lost.get(resource_id, 0)
		assert_eq(ledger.get_resource_total(resource_id), expected, resource_id + " conserved")
