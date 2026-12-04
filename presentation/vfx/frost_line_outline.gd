extends Node3D
## Debug outline of the frost line (Phase 5A): one ring per zone, warm when heated, red when the
## network cuts it. Phase 5B replaces this with real thaw and refreeze visuals. Read-only.

const SEGMENTS: int = 64
const HEIGHT: float = 0.08
const HEATED_COLOR: Color = Color(1.0, 0.55, 0.2)
const CUT_COLOR: Color = Color(0.9, 0.2, 0.25)

var _mesh: ImmediateMesh = ImmediateMesh.new()
var _material: StandardMaterial3D = StandardMaterial3D.new()


func _ready() -> void:
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = _mesh
	instance.material_override = _material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	Sim.simulation.heat.changed.connect(_rebuild)
	_rebuild()


func _rebuild() -> void:
	_mesh.clear_surfaces()
	var zones: Dictionary = Sim.simulation.heat.get_zones()
	if zones.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for zone: Dictionary in zones.values():
		var center: Vector2 = zone["center"]
		var radius: float = zone["radius"]
		_mesh.surface_set_color(HEATED_COLOR if zone["heated"] else CUT_COLOR)
		for i: int in SEGMENTS:
			for step: int in 2:
				var angle: float = TAU * (i + step) / SEGMENTS
				_mesh.surface_add_vertex(Vector3(center.x + cos(angle) * radius, HEIGHT, center.y + sin(angle) * radius))
	_mesh.surface_end()
