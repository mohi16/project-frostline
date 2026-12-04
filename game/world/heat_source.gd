class_name HeatSource
extends Node3D
## Warmth around a point (spec 9). Active always, or, under a construction site, once it is complete.
## Draws its zones on the ground so the player can see where warmth is.
## shortcut: geometry only, no fuel or capacity; the heat network replaces this in Phase 5A.

const GROUP: StringName = &"heat_sources"
const DISC_HEIGHT: float = 0.03
const DISC_SEGMENTS: int = 32
const NEAR_COLOR: Color = Color(1.0, 0.62, 0.25, 0.22)
const HEATED_COLOR: Color = Color(1.0, 0.7, 0.4, 0.1)

## Leave empty under a construction site to use its building's heat source.
@export var def: HeatSourceDef

var _site: ConstructionSite
var _discs: Array[MeshInstance3D] = []


func _ready() -> void:
	add_to_group(GROUP)
	_site = get_parent() as ConstructionSite
	if def == null and _site != null:
		def = _site.def.heat_source
	_discs.append(_disc(def.near_radius, NEAR_COLOR, DISC_HEIGHT * 2.0))
	if def.heated_radius > 0.0:
		_discs.append(_disc(def.heated_radius, HEATED_COLOR, DISC_HEIGHT))


func _process(_delta: float) -> void:
	var active: bool = is_active()
	for disc: MeshInstance3D in _discs:
		disc.visible = active


func is_active() -> bool:
	return _site == null or _site.get_state() == ConstructionLedger.COMPLETE


## Horizontal distance from this source to a point.
func distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func _disc(radius: float, color: Color, height: float) -> MeshInstance3D:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.01
	mesh.radial_segments = DISC_SEGMENTS
	mesh.rings = 1
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	mesh.material = material
	var disc: MeshInstance3D = MeshInstance3D.new()
	disc.mesh = mesh
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.top_level = true
	add_child(disc)
	disc.global_position = Vector3(global_position.x, height, global_position.z)
	return disc
