extends GutTest
## QOL-A regression tests for FB-10 (docs/FEEDBACK_REGISTER.md): settlers "moving weirdly". Idle
## settler figures wandered through the shelter's walls, and a settler who got a job vanished and
## appeared at the workplace.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const STORAGE: String = Simulation.STORAGE
const PHYSICS_HZ: int = 60
## The shelter's walls and roof reach about 2 m from its centre.
const SHELTER_CLEARANCE: float = 2.2

var _main: Node3D
var _sim: Simulation


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	_sim = Sim.simulation
	(_main.get_node("Player") as Node3D).global_position = Vector3(-30, 0, 30)
	await wait_physics_frames(2)
	_sim.ledger.add_capacity(STORAGE, "wood", 1000000)
	_sim.ledger.add_capacity(STORAGE, "food", 1000000)
	_sim.ledger.produce(STORAGE, "wood", 60000)
	_sim.ledger.produce(STORAGE, "food", 100000)
	for site_id: String in ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_reserve_fire_north", "bld_reserve_fire_west", "bld_relay_1", "bld_relay_2"]:
		_complete(site_id)
	var limit: int = _sim.tick_count + 60 * Sim.balance.sim_tick_rate_hz
	while not _sim.discoveries.is_revealed("srv_far_north") and _sim.tick_count < limit:
		_sim.tick()
	assert_eq(_sim.population.rescue("srv_far_north"), "")


func test_idle_settler_keeps_out_of_the_shelter() -> void:
	var shelter: Vector3 = (_main.get_node("ShelterSite") as Node3D).global_position
	var figures: Node3D = _main.get_node("SettlerFigures")
	await wait_process_frames(2)
	assert_eq(figures.get_child_count(), 1)
	var figure: Node3D = figures.get_child(0)
	var closest: float = INF
	for i: int in PHYSICS_HZ * 60:
		await wait_process_frames(1)
		closest = minf(closest, Vector2(figure.global_position.x - shelter.x, figure.global_position.z - shelter.z).length())
	assert_gt(closest, SHELTER_CLEARANCE, "walks around the shelter, never through it")


func test_new_worker_starts_at_the_home_shelter_and_walks_to_work() -> void:
	var shelter: Vector3 = (_main.get_node("ShelterSite") as Node3D).global_position
	var camp: Vector3 = (_main.get_node("LumberCampSite") as Node3D).global_position
	await wait_physics_frames(PHYSICS_HZ * 5)
	_complete("bld_lumber_camp")
	_sim.tick()
	await wait_physics_frames(1)
	var worker: Worker = (_main.get_node("TaskScheduler") as TaskScheduler).get_worker("srv_far_north")
	assert_not_null(worker)
	var start: float = _flat(worker.global_position, shelter)
	assert_between(start, SHELTER_CLEARANCE, TaskScheduler.HOME_OFFSET + 0.5, "appears beside the shelter, outside its walls")
	assert_gt(_flat(worker.global_position, camp), 10.0, "not at the workplace")
	await wait_physics_frames(PHYSICS_HZ * 10)
	assert_gt(_flat(worker.global_position, shelter), start + 3.0, "walks off to work")


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _complete(site_id: String) -> void:
	var def: BuildingDef = _sim.construction.get_def(site_id)
	if _sim.construction.get_state(site_id).is_empty():
		_sim.construction.start_site(site_id)
	for resource_id: String in def.cost_milli:
		var remaining: int = _sim.construction.get_remaining(site_id, resource_id)
		_sim.ledger.produce(STORAGE, resource_id, remaining)
		_sim.construction.deliver(site_id, STORAGE, resource_id, remaining)
