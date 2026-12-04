extends Node3D
## Red ring around every zone that is refreezing (no heat), at its current thawed radius, so the
## player sees which ground is being lost and how fast. Read-only.

const SEGMENTS: int = 64
const HEIGHT: float = 0.08
const COLOR: Color = Color(0.9, 0.2, 0.25)

var _mesh: ImmediateMesh = ImmediateMesh.new()


func _ready() -> void:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = COLOR
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = _mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _process(_delta: float) -> void:
	_mesh.clear_surfaces()
	var rings: Array[Dictionary] = []
	for circle: Dictionary in Sim.simulation.heat.get_thawed_circles():
		if circle["refreezing"]:
			rings.append(circle)
	if rings.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for ring: Dictionary in rings:
		var center: Vector2 = ring["center"]
		var radius: float = ring["radius"]
		for i: int in SEGMENTS:
			for step: int in 2:
				var angle: float = TAU * (i + step) / SEGMENTS
				_mesh.surface_add_vertex(Vector3(center.x + cos(angle) * radius, HEIGHT, center.y + sin(angle) * radius))
	_mesh.surface_end()
