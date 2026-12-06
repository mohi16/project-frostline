extends Node
## Phase 7 performance probe (spec 5.1 budget). Builds the whole Region 1 camp by command.
## Headless (no window): times the simulation tick, worst case during a Cold Surge.
##   godot --headless --path . res://tools/perf_probe.tscn
## With a window (ask the user first, AGENTS.md): also measures frame rate, frame time p95/p99, draw
## calls and primitives in the settlement view for a few seconds at the given size.
##   godot --path . --audio-driver Dummy res://tools/perf_probe.tscn -- --size=1920x1080
## --scenario=workers50 measures the 50-worker stress setup (tests/game/test_worker_stress.gd) instead.

const MAIN_SCENE_PATH: String = "res://game/world/main.tscn"
const TICK_SAMPLES: int = 6000
const RENDER_WARMUP_FRAMES: int = 120
const RENDER_SECONDS: float = 8.0
const SETTLEMENT_VIEW: Vector3 = Vector3(3, 0, 3)
const BUDGET_TICK_MS: float = 2.0
const BUDGET_DRAW_CALLS: int = 300
const BUDGET_PRIMITIVES: int = 150000
const STRESS_WORKERS: int = 50
const STRESS_CAMP_AT: Vector3 = Vector3(4, 0, -1)
const STRESS_BARRACKS_AT: Vector3 = Vector3(-2, 0, 5)
const STRESS_SURVIVORS_AT: Vector2 = Vector2(1, 2)
const CAMP_SCENE: PackedScene = preload("res://game/buildings/lumber_camp_site.tscn")
const SHELTER_SCENE: PackedScene = preload("res://game/buildings/basic_shelter_site.tscn")
## Everything in the Region 1 level, so the probe measures the largest early settlement.
const SITES: Array[String] = ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_relay_1", "bld_relay_3",
	"bld_relay_2", "bld_reserve_fire_north", "bld_reserve_fire_south", "bld_reserve_fire_west", "bld_lumber_camp", "bld_fishing_station", "bld_outpost_north", "bld_outpost_south", "bld_geothermal"]

## Sim tick durations while rendering, microseconds.
var _render_ticks: Array[int] = []


func _ready() -> void:
	var headless: bool = DisplayServer.get_name() == "headless"
	var main: Node3D = (load(MAIN_SCENE_PATH) as PackedScene).instantiate()
	add_child(main)
	# Sounds still playing at quit are reported as leaked playbacks; the probe measures, not listens.
	for node_name: String in HeadlessRun.SOUND_NODES:
		main.get_node(node_name).free()
	var player: CharacterBody3D = main.get_node("Player")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.global_position = SETTLEMENT_VIEW
	player.reset_physics_interpolation()
	var sim: Simulation = Sim.simulation
	var scenario: String = _arg("scenario", "region1")
	if scenario == "workers50":
		await _build_worker_stress(main, sim)
		player.global_position = STRESS_CAMP_AT + Vector3(-1, 0, 2)
		player.reset_physics_interpolation()
		var report_workers: Dictionary = {"scenario": scenario, "workers": main.get_node("TaskScheduler").get_child_count()}
		if not headless:
			Sim.set_process(true)
			report_workers["render"] = await _measure_render()
			report_workers["tick_during_render"] = _stats(_render_ticks)
		print("PERF ", JSON.stringify(report_workers))
		get_tree().quit()
		return
	sim.ledger.add_capacity(Simulation.STORAGE, "wood", 1000000)
	sim.ledger.add_capacity(Simulation.STORAGE, "stone", 1000000)
	sim.ledger.produce(Simulation.STORAGE, "wood", 200000)
	for site_id: String in SITES:
		if sim.construction.get_state(site_id).is_empty():
			sim.construction.start_site(site_id)
		var def: BuildingDef = sim.construction.get_def(site_id)
		for resource_id: String in def.cost_milli:
			var remaining: int = sim.construction.get_remaining(site_id, resource_id)
			while remaining > 0:
				# Straight from storage: through the (disabled) player, every unit would leave a
				# backpack block frozen mid-flight and inflate the measurement.
				var amount: int = mini(remaining, Sim.balance.backpack_capacity_milli)
				sim.ledger.produce(Simulation.STORAGE, resource_id, amount)
				sim.construction.deliver(site_id, Simulation.STORAGE, resource_id, amount)
				remaining -= amount
	sim.cold_surge.schedule_next_in(0.0)
	var report: Dictionary = {"scenario": scenario, "tick": _time_ticks(sim)}
	if not headless:
		Sim.set_process(true)
		report["render"] = await _measure_render()
		report["tick_during_render"] = _stats(_render_ticks)
	report["budget"] = {"tick_ms": BUDGET_TICK_MS, "draw_calls": BUDGET_DRAW_CALLS, "primitives": BUDGET_PRIMITIVES}
	print("PERF ", JSON.stringify(report))
	get_tree().quit()


# Same tick the game runs, measured over a Cold Surge in the fully built camp (no workers yet).
func _time_ticks(sim: Simulation) -> Dictionary:
	Sim.set_process(false)
	var all_usec: Array[int] = []
	var surge_usec: Array[int] = []
	for i: int in TICK_SAMPLES:
		var start: int = Time.get_ticks_usec()
		sim.tick()
		var elapsed: int = Time.get_ticks_usec() - start
		all_usec.append(elapsed)
		if sim.cold_surge.active:
			surge_usec.append(elapsed)
	return {"ticks": TICK_SAMPLES, "all": _stats(all_usec), "during_surge": _stats(surge_usec)}


static func _stats(samples: Array[int]) -> Dictionary:
	var sorted: Array[int] = samples.duplicate()
	sorted.sort()
	var total: int = 0
	for value: int in sorted:
		total += value
	return {"count": sorted.size(), "mean_ms": snappedf(total / 1000.0 / maxi(sorted.size(), 1), 0.001),
		"p99_ms": snappedf(sorted[floori(sorted.size() * 0.99)] / 1000.0, 0.001), "max_ms": snappedf(sorted[-1] / 1000.0, 0.001)}


func _measure_render() -> Dictionary:
	var parts: PackedStringArray = _arg("size", "1920x1080").split("x")
	var size: Vector2i = Vector2i(int(parts[0]), int(parts[1]))
	var window: Window = get_window()
	window.unresizable = true
	window.mode = Window.MODE_WINDOWED
	window.size = size
	# Uncapped, so the frame rate shows headroom instead of the monitor's refresh rate.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for i: int in RENDER_WARMUP_FRAMES:
		await get_tree().process_frame
	var frame_usec: Array[int] = []
	var max_draw_calls: int = 0
	var max_primitives: int = 0
	var start: int = Time.get_ticks_usec()
	var last: int = start
	# The probe drives the fixed tick itself (as Sim does) so the tick can be timed while rendering.
	Sim.set_process(false)
	var step: float = 1.0 / Sim.balance.sim_tick_rate_hz
	var accumulator: float = 0.0
	while Time.get_ticks_usec() - start < RENDER_SECONDS * 1000000.0:
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		frame_usec.append(now - last)
		accumulator += (now - last) / 1000000.0
		last = now
		while accumulator >= step:
			var tick_start: int = Time.get_ticks_usec()
			Sim.simulation.tick()
			_render_ticks.append(Time.get_ticks_usec() - tick_start)
			accumulator -= step
		max_draw_calls = maxi(max_draw_calls, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		max_primitives = maxi(max_primitives, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	Sim.set_process(true)
	var seconds: float = (Time.get_ticks_usec() - start) / 1000000.0
	var frames: Dictionary = _stats(frame_usec)
	frame_usec.sort()
	return {"size": "%dx%d" % [window.size.x, window.size.y], "renderer": RenderingServer.get_current_rendering_method(),
		"gpu": RenderingServer.get_video_adapter_name(), "vsync": false, "mean_fps": snappedf(frame_usec.size() / seconds, 0.1),
		"frame_ms": frames, "p95_frame_ms": snappedf(frame_usec[floori(frame_usec.size() * 0.95)] / 1000.0, 0.01),
		"max_draw_calls": max_draw_calls, "max_primitives": max_primitives}


func _arg(key: String, fallback: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % key):
			return arg.substr(key.length() + 3)
	return fallback


# Same setup as tests/game/test_worker_stress.gd: a 50-slot lumber camp, a 50-bed barracks, 50 settlers.
func _build_worker_stress(main: Node3D, sim: Simulation) -> void:
	for resource_id: String in ["wood", "food"]:
		sim.ledger.add_capacity(Simulation.STORAGE, resource_id, 10000000)
		sim.ledger.produce(Simulation.STORAGE, resource_id, 2000000)
	_add_site(main, sim, CAMP_SCENE, "bld_stress_camp", STRESS_CAMP_AT, func(def: BuildingDef) -> void: def.worker_slots = STRESS_WORKERS)
	_add_site(main, sim, SHELTER_SCENE, "bld_stress_barracks", STRESS_BARRACKS_AT, func(def: BuildingDef) -> void:
		def.housing = STRESS_WORKERS
		def.heat_demand = 0.0)
	_complete(sim, "bld_campfire")
	for i: int in STRESS_WORKERS:
		@warning_ignore("integer_division") # five per row
		sim.population.register_survivor("srv_stress_%02d" % i, STRESS_SURVIVORS_AT + Vector2(i % 5, i / 5) * 0.3)
	for i: int in roundi(Sim.balance.thaw_seconds + 1.0) * Sim.balance.sim_tick_rate_hz:
		sim.tick()
	for i: int in STRESS_WORKERS:
		sim.population.rescue("srv_stress_%02d" % i)
	sim.tick()
	await get_tree().process_frame


func _add_site(main: Node3D, sim: Simulation, scene: PackedScene, site_id: String, at: Vector3, change: Callable) -> void:
	var site: ConstructionSite = scene.instantiate()
	site.def = site.def.duplicate()
	change.call(site.def)
	site.site_id = site_id
	site.position = at
	main.add_child(site)
	_complete(sim, site_id)


func _complete(sim: Simulation, site_id: String) -> void:
	if sim.construction.get_state(site_id).is_empty():
		sim.construction.start_site(site_id)
	var def: BuildingDef = sim.construction.get_def(site_id)
	for resource_id: String in def.cost_milli:
		var remaining: int = sim.construction.get_remaining(site_id, resource_id)
		sim.ledger.produce(Simulation.STORAGE, resource_id, remaining)
		sim.construction.deliver(site_id, Simulation.STORAGE, resource_id, remaining)
