class_name CharacterVisual
extends Node3D
## Character A (docs/CHARACTER_BRIEF.md): the shared low-poly winter survivor that replaces the
## capsules. One rig (KayKit Rig_Medium, CC0, see ASSETS.md), one animation library and one atlas per
## look, in three variants: the player (burnt-orange hooded jacket), workers (muted jacket colour per
## profession) and survivors not yet rescued (worn grey layers). Visual only: a child of the body,
## colliders unchanged, reads nothing and changes nothing.
##
## The model's parts are merged into one skinned mesh with one material (one draw call, plus its
## shadow) and simplified levels of detail; meshes and recoloured atlases are built once per look and
## shared. Attachment points (BoneAttachment3D, for tools, loads and later equipment):
##   RightHand (bone handslot.r), LeftHand (handslot.l), Back (chest), Head (head).

enum Variant { PLAYER, WORKER, SURVIVOR }

const MODELS: Dictionary[Variant, String] = {
	Variant.PLAYER: "res://assets/characters/kaykit/characters/Rogue_Hooded.glb",
	Variant.WORKER: "res://assets/characters/kaykit/characters/Ranger.glb",
	Variant.SURVIVOR: "res://assets/characters/kaykit/characters/Rogue.glb",
}
const ANIMATION_SOURCES: Array[String] = [
	"res://assets/characters/kaykit/animations/Rig_Medium_General.glb",
	"res://assets/characters/kaykit/animations/Rig_Medium_MovementBasic.glb",
	"res://assets/characters/kaykit/animations/Rig_Medium_Tools.glb",
	"res://assets/characters/kaykit/animations/Rig_Medium_Simulation.glb",
]
## Clips that repeat; the rest play once.
const LOOPING: Array[StringName] = [&"Idle_A", &"Idle_B", &"Walking_A", &"Walking_B", &"Walking_C",
	&"Running_A", &"Running_B", &"Chopping", &"Pickaxing", &"Fishing_Idle", &"Sit_Floor_Idle", &"Working_A"]
const IDLE: Dictionary[Variant, StringName] = {Variant.PLAYER: &"Idle_A", Variant.WORKER: &"Idle_A", Variant.SURVIVOR: &"Idle_B"}
## Model parts left out: the rogue's face mask (a visible face reads as a person).
const SKIPPED_PARTS: Array[String] = ["_Mask"]
## Bone -> attachment node name.
const ATTACHMENTS: Dictionary[String, String] = {"handslot.r": "RightHand", "handslot.l": "LeftHand", "chest": "Back", "head": "Head"}
## The atlas is a grid of vertical colour gradients (columns of CELL_WIDTH pixels): one sample per
## row and cell is enough to recolour it.
const CELL_WIDTH: int = 128
## Recolouring: pixels whose hue lies in [from_hue_min, from_hue_max] and that are saturated enough
## get the target hue and scaled saturation/value (at least min_value). Per look (variant, or a
## worker's profession).
const SATURATED: float = 0.25
const LOOKS: Dictionary[String, Dictionary] = {
	# Player: green rogue cloth -> muted burnt-orange / ochre (warmest, highest contrast on snow).
	"player": {"from": Vector2(0.2, 0.58), "hue": 0.075, "saturation": 0.72, "value": 1.5, "min_value": 0.62},
	# Unrescued survivor: worn grey layers with a cold tint.
	"survivor": {"from": Vector2(0.2, 0.58), "hue": 0.58, "saturation": 0.12, "value": 0.85},
	# Workers: the ranger's blue scarf and cape in a muted colour per profession.
	"lumberjack": {"from": Vector2(0.5, 0.75), "hue": 0.46, "saturation": 0.4, "value": 0.8},
	"fisher": {"from": Vector2(0.5, 0.75), "hue": 0.6, "saturation": 0.4, "value": 0.8},
	"settler": {"from": Vector2(0.5, 0.75), "hue": 0.08, "saturation": 0.25, "value": 0.7},
}
## Level-of-detail simplification (Godot's own, at load): merge normals within this angle.
const LOD_NORMAL_MERGE_DEGREES: float = 25.0
const LOD_NORMAL_SPLIT_DEGREES: float = 60.0

@export var variant: Variant = Variant.PLAYER
## Worker profession id ("lumberjack", "fisher") or "settler"; ignored for the player and survivors.
@export var profession: String = "settler"
## Standing height in metres.
@export var height: float = 1.7
## The player turns with look_at (forward -Z); workers and figures face +Z like the model.
@export var faces_minus_z: bool = false

## Shared per look: merged mesh. And one animation library for every figure.
static var _meshes: Dictionary[String, Mesh] = {}
static var _library: AnimationLibrary = null

var skeleton: Skeleton3D
var animation_player: AnimationPlayer
var figure: MeshInstance3D
var _attachments: Dictionary[String, BoneAttachment3D] = {}


func _ready() -> void:
	var model: Node3D = (load(MODELS[variant]) as PackedScene).instantiate()
	model.name = "Model"
	skeleton = model.find_child("Skeleton3D", true, false)
	var parts: Array[MeshInstance3D] = []
	for node: Node in skeleton.get_children():
		if node is MeshInstance3D:
			parts.append(node)
	var look: String = look_id()
	if not _meshes.has(look):
		_meshes[look] = _merge(parts, LOOKS[look])
	figure = MeshInstance3D.new()
	figure.name = "Figure"
	figure.mesh = _meshes[look]
	figure.skin = parts[0].skin
	for part: MeshInstance3D in parts:
		part.free()
	skeleton.add_child(figure)
	figure.skeleton = NodePath("..")
	# Scaled so the top of the head (hood, hat) stands at `height`.
	model.scale = Vector3.ONE * height / figure.mesh.get_aabb().end.y
	if faces_minus_z:
		model.rotation.y = PI
	add_child(model)
	animation_player = AnimationPlayer.new()
	animation_player.name = "AnimationPlayer"
	# Keeps breathing while the body is frozen (an open menu disables the player node).
	animation_player.process_mode = Node.PROCESS_MODE_ALWAYS
	model.add_child(animation_player)
	animation_player.add_animation_library(&"", library())
	animation_player.play(IDLE[variant])
	for bone: String in ATTACHMENTS:
		var attachment: BoneAttachment3D = BoneAttachment3D.new()
		attachment.name = ATTACHMENTS[bone]
		attachment.bone_name = bone
		skeleton.add_child(attachment)
		_attachments[ATTACHMENTS[bone]] = attachment


## The recolour key: the variant, or a worker's profession.
func look_id() -> String:
	match variant:
		Variant.PLAYER:
			return "player"
		Variant.SURVIVOR:
			return "survivor"
	return profession if LOOKS.has(profession) else "settler"


## RightHand, LeftHand, Back or Head.
func attachment(point: String) -> BoneAttachment3D:
	return _attachments.get(point)


## Every clip of the KayKit animation packs, shared by all figures.
static func library() -> AnimationLibrary:
	if _library != null:
		return _library
	_library = AnimationLibrary.new()
	for path: String in ANIMATION_SOURCES:
		var source: Node = (load(path) as PackedScene).instantiate()
		var player: AnimationPlayer = source.find_children("*", "AnimationPlayer", true, false)[0]
		var clips: AnimationLibrary = player.get_animation_library(&"")
		for clip: StringName in clips.get_animation_list():
			if not _library.has_animation(clip):
				var animation: Animation = clips.get_animation(clip)
				animation.loop_mode = Animation.LOOP_LINEAR if LOOPING.has(clip) else Animation.LOOP_NONE
				_library.add_animation(clip, animation)
		source.free()
	return _library


# One surface from all parts (they share the skin and the material), recoloured, with LODs.
static func _merge(parts: Array[MeshInstance3D], look: Dictionary) -> Mesh:
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var tangents: PackedFloat32Array = []
	var uvs: PackedVector2Array = []
	var bones: PackedInt32Array = []
	var weights: PackedFloat32Array = []
	var indices: PackedInt32Array = []
	var flags: int = 0
	var material: BaseMaterial3D = null
	for part: MeshInstance3D in parts:
		if SKIPPED_PARTS.any(func(suffix: String) -> bool: return part.name.ends_with(suffix)):
			continue
		var mesh: Mesh = part.mesh
		var arrays: Array = mesh.surface_get_arrays(0)
		var base: int = vertices.size()
		vertices.append_array(arrays[Mesh.ARRAY_VERTEX])
		normals.append_array(arrays[Mesh.ARRAY_NORMAL])
		if arrays[Mesh.ARRAY_TANGENT] != null:
			tangents.append_array(arrays[Mesh.ARRAY_TANGENT])
		uvs.append_array(arrays[Mesh.ARRAY_TEX_UV])
		bones.append_array(arrays[Mesh.ARRAY_BONES])
		weights.append_array(arrays[Mesh.ARRAY_WEIGHTS])
		for index: int in (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array):
			indices.append(base + index)
		flags = mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		material = mesh.surface_get_material(0)
	var merged: Array = []
	merged.resize(Mesh.ARRAY_MAX)
	merged[Mesh.ARRAY_VERTEX] = vertices
	merged[Mesh.ARRAY_NORMAL] = normals
	if tangents.size() == vertices.size() * 4:
		merged[Mesh.ARRAY_TANGENT] = tangents
	merged[Mesh.ARRAY_TEX_UV] = uvs
	merged[Mesh.ARRAY_BONES] = bones
	merged[Mesh.ARRAY_WEIGHTS] = weights
	merged[Mesh.ARRAY_INDEX] = indices
	var importer: ImporterMesh = ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, merged, [], {}, _recoloured(material, look), "", flags)
	importer.generate_lods(LOD_NORMAL_MERGE_DEGREES, LOD_NORMAL_SPLIT_DEGREES, [])
	return importer.get_mesh()


static func _recoloured(source: BaseMaterial3D, look: Dictionary) -> StandardMaterial3D:
	var material: StandardMaterial3D = source.duplicate()
	var image: Image = source.albedo_texture.get_image()
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	for x: int in range(0, image.get_width(), CELL_WIDTH):
		for y: int in image.get_height():
			var color: Color = recolour(image.get_pixel(x + CELL_WIDTH / 2, y), look)
			image.fill_rect(Rect2i(x, y, CELL_WIDTH, 1), color)
	image.generate_mipmaps()
	material.albedo_texture = ImageTexture.create_from_image(image)
	return material


## One atlas colour after a look's recolouring (pure; tested).
static func recolour(color: Color, look: Dictionary) -> Color:
	var from: Vector2 = look["from"]
	if color.s < SATURATED or color.h < from.x or color.h > from.y:
		return color
	return Color.from_hsv(look["hue"], clampf(color.s * float(look["saturation"]), 0.0, 1.0),
		clampf(maxf(color.v * float(look["value"]), float(look.get("min_value", 0.0))), 0.0, 1.0), color.a)
