class_name ToolModels
extends RefCounted
## Character B: the tools held in a figure's RightHand attachment. Built in the KayKit hand-slot
## convention (handle along +Y from the grip, head at the top), so they follow the hand's animation.
## The axe is KayKit's one-handed axe (CC0, ASSETS.md); the free pack has no pickaxe or rod, so those
## are simple placeholder shapes in the same convention. shortcut: placeholder pickaxe and rod, replace
## when the tool art (Phase 12 equipment) arrives.

const AXE: String = "res://assets/characters/kaykit/tools/axe_1handed.gltf"
const HANDLE_COLOR: Color = Color(0.45, 0.3, 0.18)
const HEAD_COLOR: Color = Color(0.62, 0.66, 0.7)
const LINE_COLOR: Color = Color(0.85, 0.85, 0.8)
const PICK_LENGTH: float = 1.0
const ROD_LENGTH: float = 1.7
## P5: reinforced tools carry a dark iron band and (pickaxe) a heavier head.
const IRON_COLOR: Color = Color(0.22, 0.23, 0.26)


## A tool model for a tool kind ("axe", "pickaxe", "rod"); an empty node for anything else.
## reinforced: the workshop upgrade's look (P5).
static func make(kind: String, reinforced: bool = false) -> Node3D:
	match kind:
		"axe":
			var axe: Node3D = (load(AXE) as PackedScene).instantiate()
			if reinforced:
				_box(axe, Vector3(0.09, 0.14, 0.09), Vector3(0, 0.3, 0), IRON_COLOR)
			return axe
		"pickaxe":
			var pick: Node3D = Node3D.new()
			_box(pick, Vector3(0.07, PICK_LENGTH, 0.07), Vector3(0, PICK_LENGTH * 0.5 - 0.2, 0), HANDLE_COLOR)
			var head: Vector3 = Vector3(0.9, 0.14, 0.14) if reinforced else Vector3(0.75, 0.1, 0.1)
			_box(pick, head, Vector3(0, PICK_LENGTH - 0.25, 0), IRON_COLOR if reinforced else HEAD_COLOR)
			return pick
		"rod":
			var rod: Node3D = Node3D.new()
			_box(rod, Vector3(0.045, ROD_LENGTH, 0.045), Vector3(0, ROD_LENGTH * 0.5 - 0.2, 0), HANDLE_COLOR)
			_box(rod, Vector3(0.012, 0.9, 0.012), Vector3(0, ROD_LENGTH - 0.65, 0.12), LINE_COLOR)
			return rod
	return Node3D.new()


static func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	mesh.material = material
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
