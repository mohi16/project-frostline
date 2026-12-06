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
}

static var _materials: Dictionary[String, ShaderMaterial] = {}


static func material(pack: String, variant: String = "") -> ShaderMaterial:
	var key: String = pack + ":" + variant
	if not _materials.has(key):
		var made: ShaderMaterial = ShaderMaterial.new()
		made.shader = WINTER_SHADER
		made.set_shader_parameter(&"atlas", load(ROOT + pack + "/" + ATLASES[pack] + ".png"))
		for parameter: String in VARIANTS[variant]:
			made.set_shader_parameter(StringName(parameter), VARIANTS[variant][parameter])
		_materials[key] = made
	return _materials[key]


## A model with the winter material, not yet in the tree.
static func instance(pack: String, model: String, variant: String = "") -> Node3D:
	var node: Node3D = (load(ROOT + pack + "/" + model + ".gltf") as PackedScene).instantiate()
	for mesh: Node in node.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = material(pack, variant)
	return node
