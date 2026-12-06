extends Node
## Opt-in rendered QA only (Character A): opens a window and saves the brief's character frames at
## 1280x800: snow, thawed ground by buildings, forest, Cold Surge, close-ups of every variant, a
## silhouette and a greyscale frame of the player among settlers. Run only with user permission
## (AGENTS.md). Output stays under ignored .godot/character_qa/. The game is lit by moonlight only, so
## every frame is also the night check.

const OUTPUT_DIR: String = "res://.godot/character_qa"
const CAPTURE_SIZE: Vector2i = Vector2i(1280, 800)
const SETTLE_FRAMES: int = 60
const WINDOW_SETTLE_FRAMES: int = 5
const CAMP: Array[String] = ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_lumber_camp"]
## Settlers placed around the player: profession (or "survivor"), offset from the player.
const COMPANIONS: Array[Array] = [["lumberjack", Vector3(2.2, 0, 0.6)], ["fisher", Vector3(-1.4, 0, 2.0)],
	["settler", Vector3(0.8, 0, -2.2)], ["survivor", Vector3(-2.4, 0, -1.0)]]
const GAMEPLAY_SIZE: float = 16.0
const CLOSE_UP_SIZE: float = 4.2
## Figures turn three-quarters toward the camera.
const FACING: float = PI / 4.0 + 0.45

@export var player: CharacterBody3D

var _companions: Array[CharacterVisual] = []


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Character preview needs a real renderer, not headless/dummy output.")
		get_tree().quit(1)
		return
	Sim.set_process(false)
	await get_tree().process_frame
	get_parent().get_node("Feedback").free()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var window: Window = get_window()
	window.unresizable = true
	window.mode = Window.MODE_WINDOWED
	window.size = CAPTURE_SIZE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	for companion: Array in COMPANIONS:
		var body: CharacterVisual = CharacterVisual.new()
		body.variant = CharacterVisual.Variant.SURVIVOR if companion[0] == "survivor" else CharacterVisual.Variant.WORKER
		body.profession = companion[0]
		body.height = 1.6
		add_child(body)
		_companions.append(body)
	_build_camp()
	await _shot("01_snow", Vector3(12, 0, 14))
	await _shot("02_thawed_by_buildings", get_parent().get_node("StorageDepot").global_position + Vector3(2.5, 0, -1.5))
	await _shot("03_forest", _forest_spot())
	await _surge()
	await _shot("04_cold_surge", get_parent().get_node("StorageDepot").global_position + Vector3(2.5, 0, -1.5))
	_set_weather("clear", false, false)
	await _close_ups()
	await _silhouette_and_greyscale()
	print("Character frames saved under .godot/character_qa/.")
	get_tree().quit()


func _place(at: Vector3, spacing: float = 1.0) -> void:
	player.global_position = at
	player.rotation.y = FACING + PI
	player.reset_physics_interpolation()
	for i: int in _companions.size():
		_companions[i].global_position = at + (COMPANIONS[i][1] as Vector3) * spacing
		_companions[i].rotation.y = FACING


func _shot(file_name: String, at: Vector3, spacing: float = 1.0) -> void:
	_place(at, spacing)
	var camera: FollowCamera = get_parent().get_node("Camera")
	camera.global_position = camera._desired_position()
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	await _save(file_name)


func _save(file_name: String, greyscale: bool = false) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if greyscale:
		image.convert(Image.FORMAT_L8)
	image.save_png(OUTPUT_DIR.path_join(file_name + ".png"))


func _close_ups() -> void:
	var camera: FollowCamera = get_parent().get_node("Camera")
	camera._base_size = CLOSE_UP_SIZE
	_place(Vector3(12, 0, 14), 0.0)
	# In a row across the screen: player in the middle.
	var right: Vector3 = Vector3(camera.global_basis.x.x, 0, camera.global_basis.x.z).normalized()
	var offsets: Array[float] = [-1.6, 1.6, 3.2, -3.2]
	for i: int in _companions.size():
		_companions[i].global_position = player.global_position + right * offsets[i]
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	await _save("05_close_ups")
	camera._base_size = GAMEPLAY_SIZE


func _silhouette_and_greyscale() -> void:
	await _shot("06_greyscale_among_settlers", Vector3(12, 0, 14), 0.8)
	_place(Vector3(12, 0, 14), 0.8)
	await _save("06_greyscale_among_settlers", true)
	var black: StandardMaterial3D = StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	var figures: Array[Node] = player.find_children("*", "MeshInstance3D", true, false)
	for body: CharacterVisual in _companions:
		figures.append(body.figure)
	for node: Node in figures:
		(node as MeshInstance3D).material_override = black
	for i: int in 5:
		await get_tree().process_frame
	await _save("07_silhouette_among_settlers")


func _forest_spot() -> Vector3:
	var best: Vector3 = Vector3.ZERO
	var best_count: int = -1
	var trees: Array[Node3D] = []
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		if (node as GatherNode).def.id == "tree":
			trees.append(node)
	for tree: Node3D in trees:
		var count: int = 0
		for other: Node3D in trees:
			count += 1 if tree.global_position.distance_to(other.global_position) < 6.0 else 0
		if count > best_count:
			best_count = count
			best = tree.global_position + Vector3(1.6, 0, 1.6)
	return best


func _surge() -> void:
	_set_weather("cold_surge", false, true)


func _set_weather(state_id: String, warning: bool, active: bool) -> void:
	var sim: Simulation = Sim.simulation
	var saved: Dictionary = sim.to_save_data()
	saved["weather"]["state"] = state_id
	saved["cold_surge"]["warning"] = warning
	saved["cold_surge"]["active"] = active
	saved["cold_surge"]["elapsed_ticks"] = 6000
	saved["cold_surge"]["next_start_tick"] = 6000
	saved["cold_surge"]["end_tick"] = 7800
	sim.load_save_data(saved)
	sim.heat.refresh()


func _build_camp() -> void:
	var sim: Simulation = Sim.simulation
	for site_id: String in CAMP:
		var def: BuildingDef = sim.construction.get_def(site_id)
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
