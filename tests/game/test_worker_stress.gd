extends GutTest
## Phase 9B stress test (spec 5.1 budget: simulation tick < 2 ms with 50 workers): 50 settlers employed
## at a synthetic 50-slot lumber camp in the real level, stepped like the headless runner. Checks that
## every settler gets a worker, conservation holds, and the tick stays inside the budget; prints the
## timings (simulation tick and the game-layer worker step) for the development log.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const CAMP_SCENE: PackedScene = preload("res://game/buildings/lumber_camp_site.tscn")
const SHELTER_SCENE: PackedScene = preload("res://game/buildings/basic_shelter_site.tscn")
const STORAGE: String = Simulation.STORAGE
const WORKERS: int = 50
const PHYSICS_HZ: int = 60
const SECONDS: float = 60.0
const BUDGET_TICK_MS: float = 2.0
## Game-layer guard: all 50 workers within a quarter of a 60 fps frame (before 9B's fixes: 8 ms).
const BUDGET_WORKER_STEP_MS: float = 4.0
## Inside the campfire's heat, so the camp works and the survivors thaw free.
const CAMP_AT: Vector3 = Vector3(4, 0, -1)
const BARRACKS_AT: Vector3 = Vector3(-2, 0, 5)
const SURVIVORS_AT: Vector2 = Vector2(1, 2)

var _main: Node3D
var _sim: Simulation


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	_sim = Sim.simulation
	(_main.get_node("Player") as Node3D).global_position = Vector3(-30, 0, 30)
	await wait_physics_frames(2)


func after_each() -> void:
	Sim.set_process(true)


func test_fifty_workers_stay_inside_the_tick_budget() -> void:
	var ledger: ResourceLedger = _sim.ledger
	for resource_id: String in ["wood", "food"]:
		ledger.add_capacity(STORAGE, resource_id, 10000000)
		ledger.produce(STORAGE, resource_id, 2000000)
	_add_site(CAMP_SCENE, "bld_stress_camp", CAMP_AT, func(def: BuildingDef) -> void: def.worker_slots = WORKERS)
	_add_site(SHELTER_SCENE, "bld_stress_barracks", BARRACKS_AT, func(def: BuildingDef) -> void:
		def.housing = WORKERS
		def.heat_demand = 0.0)
	_complete("bld_campfire")
	for i: int in WORKERS:
		_sim.population.register_survivor("srv_stress_%02d" % i, SURVIVORS_AT + Vector2(i % 5, i / 5) * 0.3)
	for i: int in roundi(Sim.balance.thaw_seconds + 1.0) * Sim.balance.sim_tick_rate_hz:
		_sim.tick()
	for i: int in WORKERS:
		assert_eq(_sim.population.rescue("srv_stress_%02d" % i), "", "survivor %d joins" % i)
	_sim.tick()
	var scheduler: TaskScheduler = _main.get_node("TaskScheduler")
	assert_eq(scheduler.get_child_count(), WORKERS, "every settler appears as a worker")
	# Stepped like the headless runner: the worker step every physics frame, the tick at its own rate.
	Sim.set_process(false)
	scheduler.manual_step = true
	var dt: float = 1.0 / PHYSICS_HZ
	@warning_ignore("integer_division") # 60 physics steps per 10 Hz tick
	var steps_per_tick: int = PHYSICS_HZ / Sim.balance.sim_tick_rate_hz
	var tick_usec: Array[int] = []
	var step_usec: Array[int] = []
	for step: int in roundi(SECONDS * PHYSICS_HZ):
		var start: int = Time.get_ticks_usec()
		scheduler.step(dt)
		step_usec.append(Time.get_ticks_usec() - start)
		if step % steps_per_tick == 0:
			start = Time.get_ticks_usec()
			_sim.tick()
			tick_usec.append(Time.get_ticks_usec() - start)
	var tick: Dictionary = _stats(tick_usec)
	var worker_step: Dictionary = _stats(step_usec)
	var working: int = 0
	for settler_id: String in _sim.workforce.get_workers():
		if scheduler.get_worker(settler_id).task != Worker.Task.IDLE:
			working += 1
	var line: String = "STRESS %d workers (%d busy at the end): tick %s, worker step %s" % [WORKERS, working, JSON.stringify(tick), JSON.stringify(worker_step)]
	print(line)
	gut.p(line)
	assert_lt(float(tick["mean_ms"]), BUDGET_TICK_MS, "spec 5.1: simulation tick under 2 ms with 50 workers")
	assert_lt(float(worker_step["mean_ms"]), BUDGET_WORKER_STEP_MS, "50 workers step within a quarter frame")
	var felled: int = 0
	for drop_id: String in _sim.harvesting.get_drops():
		felled += 1 if _sim.harvesting.get_drop_actor(drop_id).begins_with("srv_stress") else 0
	assert_gt(felled + _delivered_by_workers(), 0, "the workers chopped")
	for resource_id: String in ["wood", "stone", "food"]:
		var expected: int = ledger.starting_stock.get(resource_id, 0) + ledger.total_produced.get(resource_id, 0) \
			- ledger.total_consumed.get(resource_id, 0) - ledger.total_lost.get(resource_id, 0)
		assert_eq(ledger.get_resource_total(resource_id), expected, resource_id + " conserved")


func _delivered_by_workers() -> int:
	var carried: int = 0
	for settler_id: String in _sim.workforce.get_workers():
		carried += _sim.ledger.get_inventory_total(Workforce.inventory_for(settler_id))
	return carried + _sim.flows.per_minute(FlowTracker.PRODUCTION, "wood")


## Adds a plot with a modified copy of its building (shared definitions stay untouched).
func _add_site(scene: PackedScene, site_id: String, at: Vector3, change: Callable) -> void:
	var site: ConstructionSite = scene.instantiate()
	site.def = site.def.duplicate()
	change.call(site.def)
	site.site_id = site_id
	site.position = at
	_main.add_child(site)
	_complete(site_id)


func _complete(site_id: String) -> void:
	if _sim.construction.get_state(site_id).is_empty():
		_sim.construction.start_site(site_id)
	var def: BuildingDef = _sim.construction.get_def(site_id)
	for resource_id: String in def.cost_milli:
		var remaining: int = _sim.construction.get_remaining(site_id, resource_id)
		_sim.ledger.produce(STORAGE, resource_id, remaining)
		_sim.construction.deliver(site_id, STORAGE, resource_id, remaining)


static func _stats(samples: Array[int]) -> Dictionary:
	var sorted: Array[int] = samples.duplicate()
	sorted.sort()
	var total: int = 0
	for value: int in sorted:
		total += value
	return {"mean_ms": snappedf(total / 1000.0 / maxi(sorted.size(), 1), 0.001),
		"p99_ms": snappedf(sorted[floori(sorted.size() * 0.99)] / 1000.0, 0.001), "max_ms": snappedf(sorted[-1] / 1000.0, 0.001)}
