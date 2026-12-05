extends Node3D
## QOL-D heating overlay (H): each heat zone's coverage as a ring (warm when heated, red when short),
## and a line from every relay to the zone that feeds it. Hidden unless ViewOptions.heat_overlay.
## Read-only.

const SEGMENTS: int = 64
const HEIGHT: float = 0.1
const HEATED_COLOR: Color = Color(1.0, 0.62, 0.25)
const SHORT_COLOR: Color = Color(0.95, 0.25, 0.25)

var _mesh: ImmediateMesh = ImmediateMesh.new()


func _ready() -> void:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.no_depth_test = true
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = _mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _process(_delta: float) -> void:
	visible = ViewOptions.heat_overlay
	if not visible:
		return
	_mesh.clear_surfaces()
	var zones: Dictionary = Sim.simulation.heat.get_zones()
	if zones.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for zone_id: String in zones:
		var zone: Dictionary = zones[zone_id]
		var center: Vector2 = zone["center"]
		var color: Color = HEATED_COLOR if zone["heated"] else SHORT_COLOR
		var radius: float = zone["radius"]
		for i: int in SEGMENTS:
			var a: float = TAU * i / SEGMENTS
			var b: float = TAU * (i + 1) / SEGMENTS
			_line(center + Vector2(cos(a), sin(a)) * radius, center + Vector2(cos(b), sin(b)) * radius, color)
		var parent: String = zone["parent"]
		if not parent.is_empty() and zones.has(parent):
			_line(center, zones[parent]["center"], color)
	_mesh.surface_end()


func _line(from: Vector2, to: Vector2, color: Color) -> void:
	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(Vector3(from.x, HEIGHT, from.y))
	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(Vector3(to.x, HEIGHT, to.y))
