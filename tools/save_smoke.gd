extends Node
## Phase 10 smoke run (headless, no window): starts the real level as the current scene, saves,
## changes the game, loads through the real path (SaveGame.load_slot reloads the level), and checks
## the result. Exits 0 when the loaded game matches the save, 1 otherwise.
## godot --headless --path . res://tools/save_smoke.tscn

const MAIN: String = "res://game/world/main.tscn"
const SLOT: String = "slot_3"
const SPOT: Vector3 = Vector3(7.5, 0.0, -3.0)

## The scene's own node starts a driver beside the scenes, which survives the scene changes.
var driving: bool = false


func _ready() -> void:
	if not driving:
		var driver: Node = (get_script() as GDScript).new()
		driver.set(&"driving", true)
		get_tree().root.add_child.call_deferred(driver)
		return
	await get_tree().process_frame
	get_tree().change_scene_to_file(MAIN)
	await _frames(10)
	var player: Node3D = get_tree().get_first_node_in_group(&"player")
	player.global_position = SPOT
	Sim.simulation.ledger.produce(Simulation.PLAYER_INVENTORY, "stone", 4000)
	var problem: String = SaveGame.save(get_tree(), SLOT)
	if not problem.is_empty():
		_finish("save failed: " + problem)
		return
	var saved: Variant = JSON.parse_string(JSON.stringify(SaveGame.read_valid(SLOT)["data"]["sim"]))
	var old_simulation: Simulation = Sim.simulation
	# Change the game, then load: everything must come back.
	player.global_position = Vector3.ZERO
	Sim.simulation.ledger.consume(Simulation.PLAYER_INVENTORY, "stone", 4000)
	var result: Dictionary = SaveGame.load_slot(get_tree(), SLOT)
	if not (result["error"] as String).is_empty():
		_finish("load failed: " + str(result["error"]))
		return
	await _frames(3)
	var loaded_player: Node3D = get_tree().get_first_node_in_group(&"player")
	var checks: PackedStringArray = []
	if Sim.simulation == old_simulation:
		checks.append("the simulation was not replaced")
	if loaded_player == null or loaded_player.global_position.distance_to(SPOT) > 0.5:
		checks.append("player not restored (at %s)" % (loaded_player.global_position if loaded_player != null else Vector3.INF))
	if Sim.simulation.ledger.get_amount(Simulation.PLAYER_INVENTORY, "stone") != 4000:
		checks.append("backpack not restored")
	if get_tree().get_nodes_in_group(&"player").size() != 1:
		checks.append("%d players" % get_tree().get_nodes_in_group(&"player").size())
	var constructed: Variant = JSON.parse_string(JSON.stringify(Sim.simulation.construction.to_save_data()))
	if constructed != saved["construction"]:
		checks.append("construction differs")
	_finish("; ".join(checks))


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _finish(problem: String) -> void:
	for suffix: String in ["", SaveGame.TEMP, SaveGame.BACKUP]:
		if FileAccess.file_exists(SaveGame.path(SLOT) + suffix):
			DirAccess.remove_absolute(SaveGame.path(SLOT) + suffix)
	print("Save smoke: " + ("OK" if problem.is_empty() else "FAILED - " + problem))
	get_tree().quit(0 if problem.is_empty() else 1)
