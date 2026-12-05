extends Node
## Opt-in rendered QA only: starts a window, saves comparison frames, then exits.
## Run only with user permission (AGENTS.md). Output stays under ignored .godot/.

const OUTPUT_DIR: String = "res://.godot/weather_qa"
const SETTLE_FRAMES: int = 240
const WINDOW_SETTLE_FRAMES: int = 5
const CAPTURE_SIZE: Vector2i = Vector2i(1280, 800)
const SITES: Array[String] = ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_geothermal", "bld_relay_1", "bld_relay_3", "bld_relay_2", "bld_outpost_north", "bld_outpost_south", "bld_reserve_fire_north", "bld_reserve_fire_south", "bld_reserve_fire_west", "bld_lumber_camp", "bld_fishing_station"]

@export var player: CharacterBody3D


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Weather preview needs a real renderer, not headless/dummy output.")
		get_tree().quit(1)
		return
	Sim.set_process(false)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	# The OS may maximize a new window; an unresizable one cannot be, and the size is re-applied
	# once the window exists. _capture refuses frames of any other size.
	var window: Window = get_window()
	window.unresizable = true
	window.mode = Window.MODE_WINDOWED
	window.size = CAPTURE_SIZE
	for i: int in WINDOW_SETTLE_FRAMES:
		await get_tree().process_frame
	window.mode = Window.MODE_WINDOWED
	window.size = CAPTURE_SIZE
	await get_tree().process_frame
	# Fixture construction must not trigger controller rumble or camera punches.
	get_parent().get_node("Feedback").free()
	player.get_node("BackpackStack").free()
	player.global_position = Vector3(3, 0, 5)
	player.reset_physics_interpolation()
	_build_camp()
	var directory_error: Error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	if directory_error != OK:
		push_error("Could not create weather QA output directory.")
		get_tree().quit(1)
		return
	var quick: bool = OS.get_cmdline_user_args().has("--quick")
	if not quick:
		await _capture("01_clear", "clear", false, false)
		await _capture("02_snowfall", "normal_snow", false, false)
		await _capture("03_heavy_snow", "heavy_snow", false, false)
		await _capture("04_blizzard", "blizzard", false, false)
	await _capture("05_warning", "normal_snow", true, false)
	if not quick:
		await _capture("06_cold_surge", "cold_surge", false, true)
	Sim.simulation.survival.report(PlayerSurvival.Zone.EXPOSED, player.global_position)
	Sim.simulation.survival.warmth = Sim.balance.warmth_critical
	await _capture("07_critical_hud", "cold_surge", false, true)
	print("Weather comparison frames saved under .godot/weather_qa/.")
	get_tree().quit()


func _capture(name_prefix: String, state_id: String, warning: bool, active: bool) -> void:
	var sim: Simulation = Sim.simulation
	var saved: Dictionary = sim.to_save_data()
	saved["weather"]["state"] = state_id
	saved["cold_surge"]["warning"] = warning
	saved["cold_surge"]["active"] = active
	saved["cold_surge"]["elapsed_ticks"] = 4200 if warning else 6000
	saved["cold_surge"]["next_start_tick"] = 6000
	saved["cold_surge"]["end_tick"] = 7800
	sim.load_save_data(saved)
	sim.heat.refresh()
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if image.get_size() != CAPTURE_SIZE:
		push_error("Weather QA frame is %s, not %s; nothing saved." % [image.get_size(), CAPTURE_SIZE])
		get_tree().quit(1)
		return
	var error: Error = image.save_png(OUTPUT_DIR.path_join(name_prefix + ".png"))
	if error != OK:
		push_error("Could not save weather QA frame: " + name_prefix)
		get_tree().quit(1)


func _build_camp() -> void:
	var sim: Simulation = Sim.simulation
	for site_id: String in SITES:
		var def: BuildingDef = sim.construction.get_def(site_id)
		# Fixtures build in any order; plot unlocking (game layer) is tested separately.
		if sim.construction.get_state(site_id).is_empty():
			sim.construction.start_site(site_id)
		for resource_id: String in def.cost_milli:
			var remaining: int = def.cost_milli[resource_id]
			while remaining > 0:
				var amount: int = mini(remaining, Sim.balance.backpack_capacity_milli)
				sim.ledger.produce(Simulation.PLAYER_INVENTORY, resource_id, amount)
				sim.construction.deliver(site_id, Simulation.PLAYER_INVENTORY, resource_id, amount)
				remaining -= amount
	sim.ledger.produce(Simulation.STORAGE, "wood", Sim.balance.surge_fuel_reserve_milli)
	for i: int in ceili((Sim.balance.thaw_seconds + 0.1) * Sim.balance.sim_tick_rate_hz):
		sim.heat.tick()
		sim.discoveries.tick(sim.heat)
	sim.survival.report(PlayerSurvival.Zone.NEAR_SOURCE, player.global_position)
