extends GutTest
## Debug-build shortcuts in the real scene: F1 resources, F2 finish plots, F4 fast-forward,
## F9 starts the warning, F10 the surge.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
## Enough physics frames for at least one 10 Hz simulation tick.
const SIM_TICK_FRAMES: int = 8


## Adds up the physics time the game's nodes see.
class PhysicsClock extends Node:
	var seconds: float = 0.0

	func _physics_process(delta: float) -> void:
		seconds += delta


func before_each() -> void:
	Sim.reset()
	add_child_autofree(MAIN_SCENE.instantiate())
	await wait_physics_frames(2)


func after_each() -> void:
	Input.action_release(&"debug_surge_warning")
	Input.action_release(&"debug_surge_now")
	Input.action_release(&"debug_add_resources")
	Input.action_release(&"debug_finish_plots")
	Input.action_release(&"debug_fast_forward")
	Engine.time_scale = 1.0


func test_f9_starts_the_warning_countdown() -> void:
	await _tap(&"debug_surge_warning")
	assert_true(Sim.simulation.cold_surge.warning)
	assert_false(Sim.simulation.cold_surge.active)


func test_f10_starts_the_surge() -> void:
	await _tap(&"debug_surge_now")
	assert_true(Sim.simulation.cold_surge.active)


func test_f1_adds_resources_to_storage_up_to_its_capacity() -> void:
	var ledger: ResourceLedger = Sim.simulation.ledger
	var before: int = ledger.get_amount(Simulation.STORAGE, "wood")
	await _tap(&"debug_add_resources")
	var expected: int = mini(before + DebugKeys.GRANT_MILLI, ledger.get_capacity(Simulation.STORAGE, "wood"))
	assert_almost_eq(ledger.get_amount(Simulation.STORAGE, "wood"), expected, 1000, "wood added (fuel may burn a little)")
	assert_gt(ledger.get_amount(Simulation.STORAGE, "stone"), 0)
	assert_gt(ledger.get_amount(Simulation.STORAGE, "food"), 0)


func test_f2_finishes_every_open_plot_through_delivery() -> void:
	var construction: ConstructionLedger = Sim.simulation.construction
	var open: Array[String] = construction.get_active_sites()
	assert_false(open.is_empty(), "a new game has an open plot")
	await _tap(&"debug_finish_plots")
	for site_id: String in open:
		assert_eq(construction.get_state(site_id), ConstructionLedger.COMPLETE, site_id)


func test_f4_fast_forwards_five_game_minutes_then_runs_at_normal_speed() -> void:
	var sim: Simulation = Sim.simulation
	var start: int = sim.tick_count
	var clock: PhysicsClock = PhysicsClock.new()
	add_child_autofree(clock)
	await _tap(&"debug_fast_forward")
	assert_eq(Engine.time_scale, DebugKeys.FAST_SPEED)
	var limit: int = 5000
	while Engine.time_scale > 1.0 and limit > 0:
		await wait_process_frames(1)
		limit -= 1
	assert_eq(Engine.time_scale, 1.0, "back to normal speed")
	var game_seconds: float = (sim.tick_count - start) / float(Sim.balance.sim_tick_rate_hz)
	assert_between(game_seconds, DebugKeys.FAST_FORWARD_SECONDS, DebugKeys.FAST_FORWARD_SECONDS + 2.0, "five game minutes passed")
	assert_almost_eq(clock.seconds, game_seconds, 3.0, "physics (player, workers) kept pace with the simulation")


func _tap(action: StringName) -> void:
	Input.action_press(action)
	await wait_process_frames(2)
	Input.action_release(action)
	await wait_physics_frames(SIM_TICK_FRAMES)
