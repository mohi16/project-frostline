extends Node
## Phase 13A: "before" frames of the real game at the showcase's framing, sizes and weathers
## (tools/art_showcase.gd), for side-by-side review. Builds the campfire and shelter by command,
## lets the ground thaw, hides the HUD (the showcase has none). Opens a window: AGENTS.md rule.
##   godot --path . --audio-driver Dummy res://tools/art_compare.tscn
## Frames go to .godot/art_qa/ (ignored).

const OUTPUT_DIR: String = "res://.godot/art_qa"
const CAMP: Array[String] = ["bld_campfire", "bld_shelter"]
const SETTLE_FRAMES: int = 90
const ArtShowcase: Script = preload("res://tools/art_showcase.gd")

@export var player: CharacterBody3D


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Art compare needs a real renderer.")
		get_tree().quit(1)
		return
	await get_tree().process_frame
	for node_name: String in HeadlessRun.SOUND_NODES:
		get_parent().get_node(node_name).free()
	(get_parent().get_node("HUD") as CanvasLayer).visible = false
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.global_position = ArtShowcase.VIEW_TARGET
	player.rotation.y = PI / 4.0 + 0.45 + PI
	player.reset_physics_interpolation()
	_build_camp()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var window: Window = get_window()
	var stats: Dictionary = {}
	for size: Vector2i in ArtShowcase.SIZES:
		window.borderless = true
		window.mode = Window.MODE_WINDOWED
		window.size = size
		window.position = Vector2i.ZERO
		for state_id: String in ArtShowcase.WEATHERS:
			_set_weather(state_id)
			var camera: FollowCamera = get_parent().get_node("Camera")
			camera.global_position = camera._desired_position()
			for i: int in SETTLE_FRAMES:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image: Image = get_viewport().get_texture().get_image()
			var file_name: String = "current_%dx%d_%s.png" % [image.get_width(), image.get_height(), state_id]
			image.save_png(OUTPUT_DIR.path_join(file_name))
			stats[file_name] = {"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)}
	print("CURRENT ", JSON.stringify(stats))
	get_tree().quit()


func _build_camp() -> void:
	var sim: Simulation = Sim.simulation
	for site_id: String in CAMP:
		if sim.construction.get_state(site_id).is_empty():
			sim.construction.start_site(site_id)
		var def: BuildingDef = sim.construction.get_def(site_id)
		for resource_id: String in def.cost_milli:
			var remaining: int = sim.construction.get_remaining(site_id, resource_id)
			sim.ledger.produce(Simulation.STORAGE, resource_id, remaining)
			sim.construction.deliver(site_id, Simulation.STORAGE, resource_id, remaining)
	sim.ledger.produce(Simulation.STORAGE, "wood", Sim.balance.surge_fuel_reserve_milli)
	for i: int in ceili((Sim.balance.thaw_seconds + 0.1) * Sim.balance.sim_tick_rate_hz):
		sim.heat.tick()


# Weather through the save data, as tools/character_preview.gd does, so WeatherPresentation shows it.
func _set_weather(state_id: String) -> void:
	var sim: Simulation = Sim.simulation
	var saved: Dictionary = sim.to_save_data()
	saved["weather"]["state"] = state_id
	sim.load_save_data(saved)
	sim.heat.refresh()
