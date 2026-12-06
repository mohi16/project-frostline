extends Node
## Phase 10: applies a pending save (SaveGame.load_slot) to the fresh simulation. Placed in the level
## after every node that registers level data (props, plots, caches, survivors, roads) and before
## every node that reads state when it starts (workers, settler figures, the player's pack, HUD), so
## those start from the loaded state. Plots and gather nodes, which drew themselves earlier, redraw
## on Sim.loaded. The player's position and the tips already shown are applied once the whole level
## is ready.

func _ready() -> void:
	if Sim.pending_load.is_empty():
		return
	var data: Dictionary = Sim.pending_load
	Sim.pending_load = {}
	Sim.simulation.load_save_data(data["sim"])
	Sim.loaded.emit()
	_apply_game.call_deferred(data["game"])


func _apply_game(game: Dictionary) -> void:
	var player: Node3D = get_tree().get_first_node_in_group(&"player")
	if player != null:
		var at: Dictionary = game["player"]
		player.global_position = Vector3(float(at["x"]), float(at["y"]), float(at["z"]))
		player.rotation.y = float(at["yaw"])
		player.reset_physics_interpolation()
		var camera: FollowCamera = get_viewport().get_camera_3d() as FollowCamera
		if camera != null and camera.target != null:
			camera.global_position = camera._desired_position()
	var tips: Tips = get_tree().get_first_node_in_group(Tips.GROUP)
	if tips != null:
		for topic: Variant in game["tips_seen"]:
			tips.seen[str(topic)] = true
