class_name HeatSource
extends Node3D
## Warmth around a point (spec 9). Standalone (the campsite stove) it is always on; under a building
## plot it is on while the heat network says that source is lit (built and fuelled).
## Shows its fast-warming zone on the ground and toggles its flame visuals.

const GROUP: StringName = &"heat_sources"
const DISC_HEIGHT: float = 0.06
const DISC_SEGMENTS: int = 32
const NEAR_COLOR: Color = Color(1.0, 0.62, 0.25, 0.22)

## Leave empty under a construction site to use its building's heat source.
@export var def: HeatSourceDef
## Shown only while lit (flame, light). Optional.
@export var lit_visual: Node3D

var _site: ConstructionSite
var _disc: MeshInstance3D


func _ready() -> void:
	add_to_group(GROUP)
	_site = get_parent() as ConstructionSite
	if def == null and _site != null:
		def = _site.def.heat_source
	_disc = _make_disc(def.near_radius, NEAR_COLOR)


func _process(_delta: float) -> void:
	var active: bool = is_active()
	# QOL-D: the warm circle is part of the heating overlay (H), not the normal view.
	_disc.visible = active and ViewOptions.heat_overlay
	if lit_visual != null:
		lit_visual.visible = active


func is_active() -> bool:
	return _site == null or Sim.simulation.heat.is_source_lit(_site.site_id)


## Horizontal distance from this source to a point.
func distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func _make_disc(radius: float, color: Color) -> MeshInstance3D:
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
	disc.global_position = Vector3(global_position.x, DISC_HEIGHT, global_position.z)
	return disc
