extends GutTest
## Phase 8B in the Region 1 level: a settler employed at the lumber camp physically chops, collects
## and carries wood to storage at the spec's worker rate, produced exactly once.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const CAMP: String = "bld_lumber_camp"
const SETTLER: String = "srv_far_north"
const PHYSICS_HZ: int = 60
## Spec 12: an initial worker produces about 6-10 units per minute including transport.
const RATE_MIN: float = 6.0
const RATE_MAX: float = 10.0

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
	# Out of the way: the player must not pick up the worker's logs.
	_player.global_position = Vector3(-30, 0, 30)
	_player.reset_physics_interpolation()
	_sim.ledger.add_capacity(STORAGE, "wood", 1000000)
	_sim.ledger.add_capacity(STORAGE, "food", 1000000)
	_sim.ledger.produce(STORAGE, "wood", 40000)
	_sim.ledger.produce(STORAGE, "food", 100000)
	_delivered = 0
	_sim.ledger.transferred.connect(func(from_id: String, to_id: String, resource_id: String, amount: int) -> void:
		if from_id == Workforce.inventory_for(SETTLER) and to_id == STORAGE and resource_id == "wood":
			_delivered += amount)
	await wait_physics_frames(2)


func test_no_worker_without_a_settler() -> void:
	_build_camp()
	await wait_physics_frames(30)
	assert_eq(_main.get_node("TaskScheduler").get_child_count(), 0)


func test_lumberjack_chops_collects_and_carries_wood_to_storage_at_the_spec_rate() -> void:
	_build_camp()
	await _employ_settler()
	var worker: Worker = (_main.get_node("TaskScheduler") as TaskScheduler).get_worker(SETTLER)
	assert_not_null(worker, "the employed settler appears as a worker")
	var produced_before: int = _sim.ledger.total_produced.get("wood", 0)
	var ground_before: int = _wood_on_ground()
	var storm_logs: Dictionary[String, int] = _drop_amounts()
	assert_false(storm_logs.is_empty(), "the storm-felled start logs lie by camp")
	var start: int = Engine.get_physics_frames()
	await wait_physics_frames(PHYSICS_HZ * 300)
	var minutes: float = (Engine.get_physics_frames() - start) / float(PHYSICS_HZ) / 60.0
	# Delivered plus the load on its back: delivered alone moves in whole 8-unit trips.
	var carried: int = _sim.ledger.get_inventory_total(Workforce.inventory_for(SETTLER))
	var rate: float = (_delivered + carried) / float(ResourceLedger.MILLI_PER_UNIT) / minutes
	print("WORKER RATE: %.1f wood/min (%.1f delivered, %.1f carried) over %.1f min" % [rate, _delivered / 1000.0, carried / 1000.0, minutes])
	assert_between(rate, RATE_MIN, RATE_MAX, "spec 12: 6-10 units per minute including transport")
	var produced: int = _sim.ledger.total_produced.get("wood", 0) - produced_before
	for drop_id: String in storm_logs:
		assert_eq(_sim.harvesting.get_drop_amount(drop_id), storm_logs[drop_id], "the worker leaves logs it did not fell")
	assert_eq(_delivered + _sim.ledger.get_inventory_total(Workforce.inventory_for(SETTLER)) + _wood_on_ground(), produced + ground_before,
		"every unit delivered, carried or lying was produced once by a falling tree (or already lay there)")
	_assert_conserved()


func test_starving_settlement_stops_the_worker() -> void:
	_build_camp()
	await _employ_settler()
	_sim.ledger.consume(STORAGE, "food", _sim.ledger.get_amount(STORAGE, "food"))
	var limit: int = _sim.tick_count + 600 * Sim.balance.sim_tick_rate_hz
	while not _sim.population.is_starving() and _sim.tick_count < limit:
		_sim.tick()
	assert_true(_sim.population.is_starving(), "an empty food store starves the settlement")
	var worker: Worker = (_main.get_node("TaskScheduler") as TaskScheduler).get_worker(SETTLER)
	assert_true(await _wait_for(func() -> bool: return _sim.ledger.get_inventory_total(Workforce.inventory_for(SETTLER)) == 0, 60.0),
		"carries any load home first")
	await wait_physics_frames(2)
	var where: Vector3 = worker.global_position
	await wait_physics_frames(PHYSICS_HZ * 3)
	assert_eq(worker.task, Worker.Task.IDLE)
	assert_eq(worker.global_position, where, "a stopped worker does not move")


func test_worker_finds_another_tree_when_the_player_fells_its_claim_and_leaves_the_logs() -> void:
	_build_camp()
	await _employ_settler()
	var worker: Worker = (_main.get_node("TaskScheduler") as TaskScheduler).get_worker(SETTLER)
	assert_true(await _wait_for(func() -> bool: return worker.claimed_tree() != null, 10.0), "claims a tree")
	var claimed: GatherNode = worker.claimed_tree()
	var axe: ToolDef = HarvestComponent.tool_for("axe")
	var before: Dictionary[String, int] = _drop_amounts()
	while claimed.is_standing():
		_sim.harvesting.strike(PLAYER, claimed.node_id, axe, false)
		_sim.tick()
	var players_logs: Array[String] = []
	for drop_id: String in _drop_amounts():
		if not before.has(drop_id):
			players_logs.append(drop_id)
	assert_false(players_logs.is_empty(), "the player's blow dropped logs")
	assert_true(await _wait_for(func() -> bool: return worker.claimed_tree() != null and worker.claimed_tree() != claimed, 10.0),
		"the worker moves on to another tree")
	await wait_physics_frames(PHYSICS_HZ * 20)
	for drop_id: String in players_logs:
		assert_gt(_sim.harvesting.get_drop_amount(drop_id), 0, "the player's logs stay for the player")
	_assert_conserved()


func test_full_storage_keeps_the_load_and_says_so() -> void:
	_build_camp()
	await _employ_settler()
	var worker: Worker = (_main.get_node("TaskScheduler") as TaskScheduler).get_worker(SETTLER)
	# The fires keep burning stored wood: top storage up every frame so it stays full.
	var fill: Callable = func() -> void: _sim.ledger.produce(STORAGE, "wood", _sim.ledger.get_free_capacity(STORAGE, "wood"))
	assert_true(await _wait_for(func() -> bool:
		fill.call()
		return worker.task == Worker.Task.UNLOAD, 240.0), "comes to unload")
	_delivered = 0
	for i: int in PHYSICS_HZ * 2:
		fill.call()
		await wait_physics_frames(1)
	assert_eq(worker.status_text(), "Waiting for storage space")
	assert_eq(_delivered, 0, "nothing fits")
	assert_gt(_sim.ledger.get_inventory_total(Workforce.inventory_for(SETTLER)), 0, "keeps what it carries")
	_sim.ledger.consume(STORAGE, "wood", 20000)
	assert_true(await _wait_for(func() -> bool: return _delivered > 0, 10.0), "unloads once there is room")
	_assert_conserved()


func test_unheated_camp_stops_the_worker_after_it_carries_its_load_home() -> void:
	_build_camp()
	await _employ_settler()
	var worker: Worker = (_main.get_node("TaskScheduler") as TaskScheduler).get_worker(SETTLER)
	var inventory: String = Workforce.inventory_for(SETTLER)
	assert_true(await _wait_for(func() -> bool: return _sim.ledger.get_inventory_total(inventory) > 0, 240.0), "picks up logs")
	var fuel: int = _sim.ledger.get_amount(STORAGE, "wood")
	_sim.ledger.consume(STORAGE, "wood", fuel)
	var limit: int = _sim.tick_count + roundi((Sim.balance.refreeze_seconds + 5.0) * Sim.balance.sim_tick_rate_hz)
	while _sim.workforce.state(SETTLER) != Workforce.NO_HEAT and _sim.tick_count < limit:
		_sim.tick()
	assert_eq(_sim.workforce.state(SETTLER), Workforce.NO_HEAT, "the fires went out and the camp froze")
	# What it brings would relight the fires (the point of carrying it home): keep storage empty here.
	var drain: Callable = func() -> void: _sim.ledger.consume(STORAGE, "wood", _sim.ledger.get_amount(STORAGE, "wood"))
	assert_true(await _wait_for(func() -> bool:
		drain.call()
		return _sim.ledger.get_inventory_total(inventory) == 0, 60.0), "the load still goes to storage: it may be the fuel the fires need")
	assert_gt(_delivered, 0)
	for i: int in 2:
		drain.call()
		await wait_physics_frames(1)
	var where: Vector3 = worker.global_position
	for i: int in PHYSICS_HZ * 3:
		drain.call()
		await wait_physics_frames(1)
	assert_eq(worker.status_text(), "Too cold: workplace unheated")
	assert_eq(worker.global_position, where, "then it stands still")
	_sim.ledger.produce(STORAGE, "wood", fuel)
	assert_true(await _wait_for(func() -> bool: return worker.claimed_tree() != null, 120.0), "works again once heated")
	_assert_conserved()


## The reserve fires give enough heat for the shelter, both relays and the camp, so relay 2 thaws
## the far-north survivor and the camp is heated.
func _build_camp() -> void:
	for site_id: String in ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_reserve_fire_north",
			"bld_reserve_fire_south", "bld_reserve_fire_west", "bld_relay_1", "bld_relay_2", CAMP]:
		_complete(site_id)
	var limit: int = _sim.tick_count + 60 * Sim.balance.sim_tick_rate_hz
	while not _sim.discoveries.is_revealed(SETTLER) and _sim.tick_count < limit:
		_sim.tick()


func _employ_settler() -> void:
	assert_true(_sim.discoveries.is_revealed(SETTLER), "the far-north relay freed the survivor")
	assert_eq(_sim.population.rescue(SETTLER), "")
	_sim.tick()
	assert_eq(_sim.workforce.get_job(SETTLER), CAMP)
	await wait_physics_frames(2)


## Waits up to seconds of game time for the condition; true if it came true.
func _wait_for(condition: Callable, seconds: float) -> bool:
	for i: int in roundi(seconds * PHYSICS_HZ):
		if condition.call():
			return true
		await wait_physics_frames(1)
	return condition.call()


func _drop_amounts() -> Dictionary[String, int]:
	var amounts: Dictionary[String, int] = {}
	for drop_id: String in _sim.harvesting.get_drops():
		amounts[drop_id] = _sim.harvesting.get_drop_amount(drop_id)
	return amounts


func _wood_on_ground() -> int:
	var total: int = 0
	for drop_id: String in _sim.harvesting.get_drops():
		if _sim.harvesting.get_drop_resource(drop_id) == "wood":
			total += _sim.harvesting.get_drop_amount(drop_id)
	return total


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
