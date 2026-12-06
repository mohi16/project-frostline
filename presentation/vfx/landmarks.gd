extends Node3D
## P3: the landmarks that make Region 1's areas recognisable from a distance (KayKit models under the
## winter material). Presentation only: no collision, no gameplay id; the salvage sites, plots and
## survivors next to them are the gameplay. Positions match game/world/main.tscn.

## Landmark -> [pack, model, offset from the landmark, yaw, scale, variant].
const LANDMARKS: Dictionary[String, Array] = {
	"hunters_hut": [Vector3(-11, 0, -32), [
		["hexagon", "tent", Vector3(0, 0, 0), 0.6, 3.6, "building"],
		["resource", "Wood_Log_Stack", Vector3(2.2, 0, 0.6), 1.2, 0.6, "bark"],
		["halloween", "fence_broken", Vector3(-1.5, 0, 2.4), 0.3, 0.7, "bark"],
		["halloween", "lantern_standing", Vector3(1.6, 0, 1.8), 0.0, 0.8, "lit"],
	]],
	"logging_outpost": [Vector3(34, 0, -15), [
		["hexagon", "building_lumbermill_blue", Vector3(0, 0, 0), -0.9, 3.4, "building"],
		["hexagon", "building_scaffolding", Vector3(-3.6, 0, -2.8), 0.4, 2.2, "building"],
		["resource", "Wood_Log_Stack", Vector3(2.8, 0, 3.0), 0.3, 0.7, "bark"],
		["resource", "Wood_Log_Stack", Vector3(4.4, 0, 1.2), 1.4, 0.6, "bark"],
	]],
	"sled_wreck": [Vector3(-19, 0, 21), [
		["resource", "Pallet_Wood_Covered_A", Vector3(0, 0, 0), 0.5, 0.9, "building"],
		["hexagon", "crate_A_big", Vector3(1.0, 0, -0.6), 0.2, 3.0, "building"],
	]],
	"research_station": [Vector3(35, 0, 30), [
		["spacebase", "basemodule_A", Vector3(0, 0, 0), 0.8, 1.6, "machine"],
		["spacebase", "windturbine_tall", Vector3(-3.5, 0, -3.0), 0.0, 1.8, "machine"],
		["spacebase", "solarpanel", Vector3(3.2, 0, -2.0), 0.6, 1.4, "machine"],
		["spacebase", "cargo_A_stacked", Vector3(-2.6, 0, 2.8), 0.2, 1.2, "machine"],
	]],
	"pass_gate": [Vector3(-42, 0, -14), [
		["halloween", "arch_gate", Vector3(0, 0, 0), PI * 0.5, 1.6, "building"],
		["forest", "Rock_3_K_Color1", Vector3(0.5, 0, -5.0), 0.4, 1.3, "building"],
		["forest", "Rock_3_L_Color1", Vector3(0.0, 0, 5.0), 2.1, 1.4, "building"],
		["hexagon", "building_destroyed", Vector3(4.0, 0, -6.0), 1.1, 3.0, "building"],
	]],
}


func _ready() -> void:
	for landmark_id: String in LANDMARKS:
		var entry: Array = LANDMARKS[landmark_id]
		var anchor: Node3D = Node3D.new()
		anchor.name = landmark_id.to_pascal_case()
		anchor.position = entry[0]
		add_child(anchor)
		for prop: Array in entry[1]:
			var node: Node3D = KayKit.instance(prop[0], prop[1], prop[5])
			node.position = prop[2]
			node.rotation.y = prop[3]
			node.scale = Vector3.ONE * float(prop[4])
			anchor.add_child(node)
