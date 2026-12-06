extends Node
## QOL-E (FB-13): gives every building a silhouette that says what it is, with simple placeholder
## shapes on its finished stage (they appear on completion, with the rest of that stage). Lumber camp,
## fishing station and storage expansion shared one model; now: a log pile with an axe in a chopping
## block, a fish drying rack with a barrel and an ice drill, barrels and sacks; the shelter has a door
## and a window, geothermal pipes, the storage depot barrels and sacks. Not final art. Read-only.

const WOOD: Color = Color(0.5, 0.33, 0.19)
const LOG_END: Color = Color(0.78, 0.62, 0.42)
const METAL: Color = Color(0.6, 0.63, 0.68)
const FISH: Color = Color(0.85, 0.55, 0.32)
const BARREL: Color = Color(0.36, 0.42, 0.5)
const SACK: Color = Color(0.72, 0.66, 0.52)
const DOOR: Color = Color(0.25, 0.16, 0.1)
const WINDOW: Color = Color(1.0, 0.82, 0.45)
const PIPE: Color = Color(0.45, 0.5, 0.55)

var _materials: Dictionary[Color, StandardMaterial3D] = {}


func _ready() -> void:
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		var site: ConstructionSite = node
		var stages: Node3D = site.get_node("%Stages")
		if stages.get_child_count() == 0:
			continue
		_decorate(site.def.id, stages.get_child(stages.get_child_count() - 1))
	for node: Node in get_tree().get_nodes_in_group(&"deposit_points"):
		_supplies(node as Node3D, Vector3(1.4, 0, 0.6))


func _decorate(building_id: String, stage: Node3D) -> void:
	match building_id:
		"lumber_camp", "logging_outpost":
			@warning_ignore("integer_division") # stack logs two on the bottom, one on top
			for i: int in 3:
				_cylinder(stage, 0.16, 1.4, WOOD, Vector3(1.35, 0.17 + 0.3 * (i / 2), -0.35 + 0.34 * (i % 2) + 0.17 * (i / 2)), Vector3(0, 0, PI * 0.5))
			_cylinder(stage, 0.28, 0.4, LOG_END, Vector3(-1.3, 0.2, 0.9), Vector3.ZERO)
			_box(stage, Vector3(0.05, 0.6, 0.05), WOOD, Vector3(-1.3, 0.62, 0.9), Vector3(0, 0, 0.35))
			_box(stage, Vector3(0.22, 0.14, 0.05), METAL, Vector3(-1.2, 0.86, 0.9), Vector3(0, 0, 0.35))
		"fishing_station":
			_box(stage, Vector3(0.06, 1.2, 0.06), WOOD, Vector3(1.2, 0.6, -0.6), Vector3.ZERO)
			_box(stage, Vector3(0.06, 1.2, 0.06), WOOD, Vector3(1.2, 0.6, 0.6), Vector3.ZERO)
			_box(stage, Vector3(0.05, 0.05, 1.3), WOOD, Vector3(1.2, 1.15, 0), Vector3.ZERO)
			for i: int in 3:
				_box(stage, Vector3(0.08, 0.36, 0.14), FISH, Vector3(1.2, 0.92, -0.4 + 0.4 * i), Vector3.ZERO)
			_cylinder(stage, 0.28, 0.6, BARREL, Vector3(-1.3, 0.3, 0.8), Vector3.ZERO)
			_cylinder(stage, 0.05, 1.0, METAL, Vector3(-1.4, 0.5, -0.8), Vector3(0, 0, 0.3))
		"storage_expansion":
			_supplies(stage, Vector3(1.3, 0, 0.7))
		"basic_shelter", "bunkhouse":
			_box(stage, Vector3(0.6, 1.0, 0.06), DOOR, Vector3(0, 0.5, 1.12), Vector3.ZERO)
			_box(stage, Vector3(0.4, 0.3, 0.06), WINDOW, Vector3(0.75, 0.9, 1.12), Vector3.ZERO)
		"geothermal_station":
			_cylinder(stage, 0.09, 2.0, PIPE, Vector3(1.2, 0.35, 0), Vector3(PI * 0.5, 0, 0))
			_cylinder(stage, 0.09, 1.0, PIPE, Vector3(1.2, 0.8, 1.0), Vector3.ZERO)


# Barrels and sacks: a place where things are stored.
func _supplies(parent: Node3D, at: Vector3) -> void:
	_cylinder(parent, 0.26, 0.6, BARREL, at + Vector3(0, 0.3, 0), Vector3.ZERO)
	_cylinder(parent, 0.26, 0.6, BARREL, at + Vector3(0, 0.3, -0.6), Vector3.ZERO)
	_box(parent, Vector3(0.5, 0.35, 0.4), SACK, at + Vector3(-0.1, 0.18, 0.55), Vector3(0, 0.3, 0))


func _box(parent: Node3D, size: Vector3, color: Color, at: Vector3, rotation: Vector3) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	_add(parent, mesh, color, at, rotation)


func _cylinder(parent: Node3D, radius: float, height: float, color: Color, at: Vector3, rotation: Vector3) -> void:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	_add(parent, mesh, color, at, rotation)


func _add(parent: Node3D, mesh: PrimitiveMesh, color: Color, at: Vector3, rotation: Vector3) -> void:
	if not _materials.has(color):
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.9
		_materials[color] = material
	mesh.material = _materials[color]
	var part: MeshInstance3D = MeshInstance3D.new()
	part.name = "Identity"
	part.mesh = mesh
	part.position = at
	part.rotation = rotation
	parent.add_child(part, true)
