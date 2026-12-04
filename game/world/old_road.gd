class_name OldRoad
extends Node3D
## An old road buried under the snow (spec 2.1). Each segment between consecutive points is revealed
## the first time its middle thaws, and counts as path (faster walking) while its ground is thawed.

const HEIGHT: float = 0.04
const THICKNESS: float = 0.02
const COLOR: Color = Color(0.42, 0.38, 0.33)

## Road centre line, in this node's local space (y ignored).
@export var points: PackedVector3Array = PackedVector3Array()
## Prefix for the segment ids in the simulation.
@export var road_id: String = "road"

var _segments: Array[MeshInstance3D] = []
var _ids: Array[String] = []


func _ready() -> void:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = COLOR
	material.roughness = 1.0
	for i: int in points.size() - 1:
		var from: Vector3 = to_global(points[i])
		var to: Vector3 = to_global(points[i + 1])
		var id: String = "%s_%d" % [road_id, i]
		Sim.simulation.discoveries.register_road_segment(id, Vector2(from.x, from.z), Vector2(to.x, to.z))
		var mesh: BoxMesh = BoxMesh.new()
		mesh.size = Vector3(Sim.balance.road_width, THICKNESS, Vector2(to.x - from.x, to.z - from.z).length())
		mesh.material = material
		var strip: MeshInstance3D = MeshInstance3D.new()
		strip.mesh = mesh
		strip.top_level = true
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(strip)
		var middle: Vector3 = (from + to) * 0.5
		strip.global_position = Vector3(middle.x, HEIGHT, middle.z)
		strip.global_rotation = Vector3(0.0, atan2(to.x - from.x, to.z - from.z), 0.0)
		_segments.append(strip)
		_ids.append(id)


# Shown while revealed and thawed; snow covers it again when its ground refreezes.
func _process(_delta: float) -> void:
	for i: int in _segments.size():
		var strip: MeshInstance3D = _segments[i]
		strip.visible = Sim.simulation.discoveries.is_revealed(_ids[i]) \
			and Sim.simulation.heat.is_point_thawed(Vector2(strip.global_position.x, strip.global_position.z))
