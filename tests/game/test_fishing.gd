extends GutTest
## Phase 8C in the Region 1 level: the frozen lake's fishing holes, the fishing station's fisher (the
## same physical work loop as the lumberjack), the player fishing by hand, and a fisher caught on the
## frozen lake by a Cold Surge sheltering until it ends.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const STATION: String = "bld_fishing_station"
const SETTLER: String = "srv_south"
const PHYSICS_HZ: int = 60
## Spec 12: a basic fisher produces ~8 food/min; 8C aims a little higher so 4 eaters have a surplus.
const RATE_MIN: float = 8.0
const RATE_MAX: float = 10.5

var _main: Node3D
var _sim: Simulation
var _player: CharacterBody3D
var _delivered: int = 0


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	_sim = Sim.simulation
	_player = _main.get_node("Player")
	_teleport(Vector3(30, 0, -30))
	_sim.ledger.add_capacity(STORAGE, "wood", 1000000)
	_sim.ledger.add_capacity(STORAGE, "food", 1000000)
	_sim.ledger.produce(STORAGE, "wood", 60000)
	_sim.ledger.produce(STORAGE, "food", 100000)
	_delivered = 0
	_sim.ledger.transferred.connect(func(from_id: String, to_id: String, resource_id: String, amount: int) -> void:
		if from_id == Workforce.inventory_for(SETTLER) and to_id == STORAGE and resource_id == "food":
			_delivered += amount)
	await wait_physics_frames(2)


func test_the_lake_has_fishing_holes_that_need_the_rod() -> void:
	var holes: Array[GatherNode] = _holes()
	assert_gt(holes.size(), 1, "more than one hole on the lake")
	for hole: GatherNode in holes:
		assert_eq(hole.def.resource_id, "food")
		assert_eq(hole.def.harvest_tool, "rod")
	assert_not_null(HarvestComponent.tool_for("rod"), "everyone starts with a rod")


func test_fisher_fishes_and_carries_food_to_storage_at_the_target_rate() -> void:
	_build_station()
	await _employ_settler()
	var worker: Worker = (_main.get_node("TaskScheduler") as TaskScheduler).get_worker(SETTLER)
	assert_not_null(worker)
	var start: int = Engine.get_physics_frames()
	await wait_physics_frames(PHYSICS_HZ * 300)
	var minutes: float = (Engine.get_physics_frames() - start) / float(PHYSICS_HZ) / 60.0
	var carried: int = _sim.ledger.get_inventory_total(Workforce.inventory_for(SETTLER))
	var rate: float = (_delivered + carried) / float(ResourceLedger.MILLI_PER_UNIT) / minutes
	print("FISHER RATE: %.1f food/min (%.1f delivered, %.1f carried) over %.1f min" % [rate, _delivered / 1000.0, carried / 1000.0, minutes])
	assert_between(rate, RATE_MIN, RATE_MAX, "feeds about four people with a little to spare")
	var fed: float = rate * 60000.0 / Sim.balance.food_per_person_per_minute_milli / 60.0
	assert_between(fed, 3.0, 5.0, "spec 14 (Phase 9): one fisher feeds 3-5 survivors")
	_assert_conserved()


func test_player_can_fish_by_hand() -> void:
	var hole: GatherNode = _holes()[0]
	_teleport(hole.global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(2)
	var produced_before: int = _sim.ledger.total_produced.get("food", 0)
	var harvest: HarvestComponent = _player.get_node("HarvestComponent")
	for i: int in PHYSICS_HZ * 6:
		harvest.step(1.0 / PHYSICS_HZ, true, false)
		await wait_physics_frames(1)
	assert_gt(_sim.ledger.total_produced.get("food", 0), produced_before, "a catch: the manual way out of a food shortage")
	_assert_conserved()


func test_fisher_on_the_frozen_lake_shelters_during_a_surge_and_returns_after() -> void:
	_build_station()
	await _employ_settler()
	var worker: Worker = (_main.get_node("TaskScheduler") as TaskScheduler).get_worker(SETTLER)
	assert_true(await _wait_for(func() -> bool: return worker.task == Worker.Task.CHOP, 60.0), "fishing")
	# The near hole's south-east edge lies inside the south relay's thaw, so which side the fisher
	# stands on decides it; stand it at the far hole, clearly on frozen ice, when the surge hits.
	var far_hole: Vector3 = _holes()[1].global_position
	worker.global_position = far_hole + Vector3(-1.0, 0, 0)
	assert_false(_sim.heat.is_point_thawed(Vector2(far_hole.x - 1.0, far_hole.z)), "frozen ice")
	_sim.cold_surge.schedule_next_in(0.0)
	assert_true(await _wait_for(func() -> bool: return _sim.workforce.state(SETTLER) == Workforce.SHELTERING, 5.0),
		"the lake lies beyond the frost line")
	assert_true(await _wait_for(func() -> bool: return worker.task == Worker.Task.SHELTER, 60.0), "goes to shelter once its load is home")
	await wait_physics_frames(PHYSICS_HZ * 20)
	var shelter: Node3D = _main.get_node("ShelterSite")
	assert_lt(worker.global_position.distance_to(shelter.global_position), Worker.SHELTER_REACH + 0.5, "waits at the shelter")
	assert_eq(worker.status_text(), "Sheltering from the Cold Surge")
	assert_true(await _wait_for(func() -> bool: return not _sim.cold_surge.active, 240.0), "the surge passes")
	assert_true(await _wait_for(func() -> bool: return worker.task == Worker.Task.CHOP, 120.0), "back to fishing")
	_assert_conserved()


## Heat for the shelter, the south relay and the station: the south relay frees the survivor. Not the
## south reserve fire: it would thaw part of the lake.
func _build_station() -> void:
	for site_id: String in ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_reserve_fire_north",
			"bld_reserve_fire_west", "bld_relay_3", STATION]:
		_complete(site_id)
	var limit: int = _sim.tick_count + 60 * Sim.balance.sim_tick_rate_hz
	while not _sim.discoveries.is_revealed(SETTLER) and _sim.tick_count < limit:
		_sim.tick()


func _employ_settler() -> void:
	assert_true(_sim.discoveries.is_revealed(SETTLER), "the south relay freed the survivor")
	assert_eq(_sim.population.rescue(SETTLER), "")
	_sim.tick()
	assert_eq(_sim.workforce.get_job(SETTLER), STATION)
	await wait_physics_frames(2)


func _holes() -> Array[GatherNode]:
	var holes: Array[GatherNode] = []
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		if (node as GatherNode).def.id == "fishing_hole":
			holes.append(node)
	return holes


## Waits up to seconds of game time for the condition; true if it came true.
func _wait_for(condition: Callable, seconds: float) -> bool:
	for i: int in roundi(seconds * PHYSICS_HZ):
		if condition.call():
			return true
		await wait_physics_frames(1)
	return condition.call()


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
