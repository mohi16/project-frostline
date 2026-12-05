extends GutTest
## Debug-build surge shortcuts in the real scene: F9 starts the warning, F10 the surge.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
## Enough physics frames for at least one 10 Hz simulation tick.
const SIM_TICK_FRAMES: int = 8


func before_each() -> void:
	Sim.reset()
	add_child_autofree(MAIN_SCENE.instantiate())
	await wait_physics_frames(2)


func after_each() -> void:
	Input.action_release(&"debug_surge_warning")
	Input.action_release(&"debug_surge_now")


func test_f9_starts_the_warning_countdown() -> void:
	await _tap(&"debug_surge_warning")
	assert_true(Sim.simulation.cold_surge.warning)
	assert_false(Sim.simulation.cold_surge.active)


func test_f10_starts_the_surge() -> void:
	await _tap(&"debug_surge_now")
	assert_true(Sim.simulation.cold_surge.active)


func _tap(action: StringName) -> void:
	Input.action_press(action)
	await wait_process_frames(2)
	Input.action_release(action)
	await wait_physics_frames(SIM_TICK_FRAMES)
