class_name KayKit
extends RefCounted
## KayKit environment models under the approved winter material (docs/ART_DIRECTION.md): one shared
## material per pack atlas and variant. Presentation only: models placed with this have no collision.

const ROOT: String = "res://assets/environment/kaykit/"
const WINTER_SHADER: Shader = preload("res://presentation/art/kaykit_winter.gdshader")
const ATLASES: Dictionary[String, String] = {"forest": "forest_texture", "halloween": "halloweenbits_texture",
	"hexagon": "hexagons_medieval", "resource": "resource_bits_texture", "spacebase": "spacebits_texture"}
## Variant -> shader parameters (ART_DIRECTION.md section 6, snow coverage).
const VARIANTS: Dictionary[String, Dictionary] = {
	"": {},
	"pine": {"pine_recolor": 1.0, "bark_luma": 0.12, "snow_from": 0.5, "snow_softness": 0.18},
	"bark": {"snow_from": 0.55},
	"building": {"snow_from": 0.12, "saturation": 0.5},
	"drift": {"snow_full": 1.0},
	"lit": {"glow_threshold": 0.8, "glow_energy": 2.0},
	"machine": {"snow_from": 0.3, "saturation": 0.35},
	"shrub": {"snow_from": 0.8, "foliage_to_teal": 0.4, "saturation": 0.8},
	"frozen_grass": {"saturation": 0.3, "snow_from": 0.2},
	"thawed_grass": {"saturation": 0.7, "foliage_to_teal": 0.35, "snow_amount": 0.0},
}

static var _materials: Dictionary[String, ShaderMaterial] = {}


## `on_relief` (13B): for decoration MultiMeshes on the snow relief (custom data r = relief height).
static func material(pack: String, variant: String = "", on_relief: bool = false) -> ShaderMaterial:
	var key: String = "%s:%s:%s" % [pack, variant, on_relief]
	if not _materials.has(key):
		var made: ShaderMaterial = ShaderMaterial.new()
		made.shader = WINTER_SHADER
		made.set_shader_parameter(&"atlas", load(ROOT + pack + "/" + ATLASES[pack] + ".png"))
		for parameter: String in VARIANTS[variant]:
			made.set_shader_parameter(StringName(parameter), VARIANTS[variant][parameter])
		made.set_shader_parameter(&"on_relief", on_relief)
		_materials[key] = made
	return _materials[key]


## 13B: the thawed circles for every KayKit material (snow melts off what lies on thawed ground).
static func set_zones(zones: PackedVector4Array, count: int) -> void:
	for made: ShaderMaterial in _materials.values():
		made.set_shader_parameter(&"zones", zones)
		made.set_shader_parameter(&"zone_count", count)


## The model's first mesh and its transform inside the scene (for MultiMesh decoration).
static func mesh_of(pack: String, model: String) -> Array:
	var scene: Node3D = (load(ROOT + pack + "/" + model + ".gltf") as PackedScene).instantiate()
	var mesh_instance: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var result: Array = [mesh_instance.mesh, scene.transform * mesh_instance.transform]
	scene.free()
	return result


## A model with the winter material, not yet in the tree.
static func instance(pack: String, model: String, variant: String = "") -> Node3D:
	var node: Node3D = (load(ROOT + pack + "/" + model + ".gltf") as PackedScene).instantiate()
	for mesh: Node in node.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = material(pack, variant)
	return node
