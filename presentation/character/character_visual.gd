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
##
## Character B: an AnimationTree blends idle, walk and run by the figure's actual ground speed (measured
## from its own movement, never from input), with the gait clips played back at actual speed / authored
## ground speed so the feet do not slide. Drivers (PlayerAnimator, the worker visual, survivor spots)
## set `task` (a looping clip, optionally locked to a strike cycle with `task_phase`), `carrying`,
## `shiver`, `frozen` and `face_point`, and fire one-shots with play_once(). Animation never changes
## game state.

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
	&"Running_A", &"Running_B", &"Chopping", &"Pickaxing", &"Fishing_Idle", &"Sit_Floor_Idle", &"Working_A",
	&"Holding_A"]
const WALK: StringName = &"Walking_A"
const RUN: StringName = &"Running_A"
const CARRY: StringName = &"Holding_A"
## Ground speed the in-place gait clips are authored for, model units per second at playback 1: the
## planted foot's travel (tests/game/test_character_animation.gd measures them again from the clips).
const WALK_GROUND_SPEED: float = 0.8
const RUN_GROUND_SPEED: float = 3.06
## Gait by actual speed (m/s): idle below IDLE_BELOW, walking from WALK_FULL, running from RUN_FULL.
const IDLE_BELOW: float = 0.15
const WALK_FULL: float = 0.6
const RUN_FROM: float = 1.1
const RUN_FULL: float = 1.8
const PLAYBACK_MIN: float = 0.4
const PLAYBACK_MAX: float = 3.0
const SPEED_SMOOTHING: float = 12.0
## Seconds of movement one speed measurement spans.
const SPEED_WINDOW: float = 0.1
const BLEND_RATE: float = 10.0
const TURN_RATE: float = 14.0
## Tool loops whose strikes line up with the game's strikes: clip -> (time of the hit in the clip,
## length of one strike cycle), seconds, measured from the hand's lowest point.
const STRIKES: Dictionary[StringName, Vector2] = {&"Chopping": Vector2(0.46, 1.3333), &"Pickaxing": Vector2(0.28, 0.9333)}
## Bones a one-shot moves while the legs keep walking (carry, pick up on the move).
const UPPER_BODY: Array[String] = ["spine", "chest", "head", "upperarm.l", "lowerarm.l", "wrist.l", "hand.l",
	"handslot.l", "upperarm.r", "lowerarm.r", "wrist.r", "hand.r", "handslot.r"]
const SKELETON_PATH: String = "Rig_Medium/Skeleton3D:"
const ONE_SHOT_FADE_IN: float = 0.12
const ONE_SHOT_FADE_OUT: float = 0.25
const SHIVER_HZ: float = 11.0
const SHIVER_DEGREES: float = 2.2
## Character C, in the rig's rest space (model units, the model faces +Z): breath leaves the mouth,
## a tool not in use hangs diagonally across the back.
const MOUTH: Vector3 = Vector3(0.0, 1.45, 0.5)
const STOW_POSITION: Vector3 = Vector3(0.12, 0.5, -0.62)
const STOW_TILT: float = 0.6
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

## The figure's measured ground speed (m/s), smoothed.
var speed: float = 0.0
## A looping clip that replaces locomotion (chopping, fishing, sitting out a surge); &"" for none.
var task: StringName = &""
## 0..1 through the current strike cycle (STRIKES clips): the clip is held to it. -1 plays freely.
var task_phase: float = -1.0
## Playback rate of a freely playing task.
var task_rate: float = 1.0
## Arms hold a load while the legs walk.
var carrying: bool = false
## Cold: a fast small tremble.
var shiver: bool = false
## Frozen in the ice: the pose stops.
var frozen: bool = false
## Turn to face this point (a tree being chopped); Vector3.INF follows the body's own facing.
var face_point: Vector3 = Vector3.INF

## Shared per look: merged mesh. And one animation library for every figure.
static var _meshes: Dictionary[String, Mesh] = {}
static var _library: AnimationLibrary = null

var skeleton: Skeleton3D
var animation_tree: AnimationTree
var figure: MeshInstance3D
var model: Node3D
## Breath clouds at the mouth (player and workers); drivers set breath.intensity.
var breath: BreathPuffs = null
var _attachments: Dictionary[String, BoneAttachment3D] = {}
var _blend: AnimationNodeBlendTree
var _last_position: Vector3 = Vector3.INF
var _window_distance: float = 0.0
var _window_time: float = 0.0
var _measured: float = 0.0
var _current_task: StringName = &""
var _working: float = 0.0
var _carry: float = 0.0
var _yaw: float = NAN
var _time: float = 0.0
## A survivor in the ice: frozen still until the thaw frees them, then shivering.
var _spot: SurvivorSpot = null


func _ready() -> void:
	# Animates on while the body is frozen (an open menu disables the player node).
	process_mode = Node.PROCESS_MODE_ALWAYS
	model = (load(MODELS[variant]) as PackedScene).instantiate()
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
	animation_tree = AnimationTree.new()
	animation_tree.name = "AnimationTree"
	animation_tree.add_animation_library(&"", library())
	animation_tree.tree_root = _build_tree()
	model.add_child(animation_tree)
	animation_tree.active = true
	var ancestor: Node = get_parent()
	while ancestor != null and _spot == null:
		_spot = ancestor as SurvivorSpot
		ancestor = ancestor.get_parent()
	for bone: String in ATTACHMENTS:
		var attachment: BoneAttachment3D = BoneAttachment3D.new()
		attachment.name = ATTACHMENTS[bone]
		attachment.bone_name = bone
		skeleton.add_child(attachment)
		_attachments[ATTACHMENTS[bone]] = attachment
	if variant != Variant.SURVIVOR:
		breath = BreathPuffs.new()
		attach_in_rest_space("Head", breath, Transform3D(Basis.IDENTITY, MOUTH))


func _process(delta: float) -> void:
	_time += delta
	# Distance over a short window: right whether the body moves in physics ticks or in frames.
	var at: Vector3 = global_position
	if _last_position != Vector3.INF:
		_window_distance += Vector2(at.x - _last_position.x, at.z - _last_position.z).length()
		_window_time += delta
	_last_position = at
	if _window_time >= SPEED_WINDOW:
		_measured = _window_distance / _window_time
		_window_distance = 0.0
		_window_time = 0.0
	speed = lerpf(speed, _measured, 1.0 - exp(-SPEED_SMOOTHING * delta))
	if _spot != null:
		frozen = not Sim.simulation.discoveries.is_revealed(_spot.survivor_id)
		shiver = not frozen
	animation_tree.active = not frozen
	if frozen:
		return
	var weight: float = 1.0 - exp(-BLEND_RATE * delta)
	var model_scale: float = model.scale.x
	animation_tree.set(&"parameters/move/blend_amount", clampf((speed - IDLE_BELOW) / (WALK_FULL - IDLE_BELOW), 0.0, 1.0))
	animation_tree.set(&"parameters/gait/blend_amount", clampf((speed - RUN_FROM) / (RUN_FULL - RUN_FROM), 0.0, 1.0))
	animation_tree.set(&"parameters/walk_speed/scale", clampf(playback_scale(maxf(speed, WALK_FULL), WALK_GROUND_SPEED, model_scale), PLAYBACK_MIN, PLAYBACK_MAX))
	animation_tree.set(&"parameters/run_speed/scale", clampf(playback_scale(maxf(speed, RUN_FROM), RUN_GROUND_SPEED, model_scale), PLAYBACK_MIN, PLAYBACK_MAX))
	if task != _current_task and task != &"":
		(_blend.get_node(&"task") as AnimationNodeAnimation).animation = task
		animation_tree.set(&"parameters/task_seek/seek_request", 0.0)
	if task != &"":
		_current_task = task
	_working = lerpf(_working, 1.0 if task != &"" else 0.0, weight)
	animation_tree.set(&"parameters/working/blend_amount", _working)
	if task != &"" and task_phase >= 0.0 and STRIKES.has(task):
		animation_tree.set(&"parameters/task_seek/seek_request", strike_time(task, task_phase))
		animation_tree.set(&"parameters/task_speed/scale", 0.0)
	else:
		animation_tree.set(&"parameters/task_speed/scale", task_rate)
	_carry = lerpf(_carry, 1.0 if carrying else 0.0, weight)
	animation_tree.set(&"parameters/carry/blend_amount", _carry)
	rotation.z = deg_to_rad(SHIVER_DEGREES) * sin(_time * SHIVER_HZ * TAU) if shiver else 0.0
	_turn(delta)


## Fires a clip once over the current pose: the whole body, or only the upper body (legs keep walking).
func play_once(clip: StringName, upper_body_only: bool = false) -> void:
	(_blend.get_node(&"shot_clip") as AnimationNodeAnimation).animation = clip
	(_blend.get_node(&"shot") as AnimationNodeOneShot).filter_enabled = upper_body_only
	animation_tree.set(&"parameters/shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func is_playing_once() -> bool:
	return animation_tree.get(&"parameters/shot/active")


## Gait playback rate that keeps the feet planted: actual speed over the clip's authored ground speed
## at the figure's scale (pure; tested).
static func playback_scale(actual_speed: float, authored_units_per_second: float, model_scale: float) -> float:
	return actual_speed / (authored_units_per_second * model_scale)


## Clip time of a strike-locked tool loop at a phase of the strike cycle: phase 0 is the hit, the
## wind-up runs up to the next hit at phase 1 (pure; tested).
static func strike_time(clip: StringName, phase: float) -> float:
	var strike: Vector2 = STRIKES[clip]
	var length: float = library().get_animation(clip).length
	return fposmod(strike.x + clampf(phase, 0.0, 1.0) * strike.y, length)


# Smoothed facing: toward face_point, else the body's own facing.
func _turn(delta: float) -> void:
	var own: float = global_rotation.y + (PI if faces_minus_z else 0.0)
	var desired: float = own
	if face_point != Vector3.INF:
		var to_point: Vector3 = face_point - global_position
		if Vector2(to_point.x, to_point.z).length() > 0.05:
			desired = atan2(to_point.x, to_point.z)
	_yaw = desired if is_nan(_yaw) else lerp_angle(_yaw, desired, 1.0 - exp(-TURN_RATE * delta))
	model.rotation.y = wrapf(_yaw - global_rotation.y, -PI, PI)


# idle / walk / run by speed -> a looping task over it -> arms holding a load -> one-shots on top.
func _build_tree() -> AnimationNodeBlendTree:
	_blend = AnimationNodeBlendTree.new()
	var clips: Dictionary[StringName, StringName] = {&"idle": IDLE[variant], &"walk": WALK, &"run": RUN,
		&"task": IDLE[variant], &"hold": CARRY, &"shot_clip": &"Interact"}
	for node: StringName in clips:
		var animation: AnimationNodeAnimation = AnimationNodeAnimation.new()
		animation.animation = clips[node]
		_blend.add_node(node, animation)
	for node: StringName in [&"walk_speed", &"run_speed", &"task_speed"]:
		_blend.add_node(node, AnimationNodeTimeScale.new())
	_blend.add_node(&"task_seek", AnimationNodeTimeSeek.new())
	for node: StringName in [&"gait", &"move", &"working", &"carry"]:
		_blend.add_node(node, AnimationNodeBlend2.new())
	var shot: AnimationNodeOneShot = AnimationNodeOneShot.new()
	shot.fadein_time = ONE_SHOT_FADE_IN
	shot.fadeout_time = ONE_SHOT_FADE_OUT
	_blend.add_node(&"shot", shot)
	var carry: AnimationNodeBlend2 = _blend.get_node(&"carry")
	carry.filter_enabled = true
	for bone: String in UPPER_BODY:
		shot.set_filter_path(NodePath(SKELETON_PATH + bone), true)
		carry.set_filter_path(NodePath(SKELETON_PATH + bone), true)
	_blend.connect_node(&"walk_speed", 0, &"walk")
	_blend.connect_node(&"run_speed", 0, &"run")
	_blend.connect_node(&"gait", 0, &"walk_speed")
	_blend.connect_node(&"gait", 1, &"run_speed")
	_blend.connect_node(&"move", 0, &"idle")
	_blend.connect_node(&"move", 1, &"gait")
	_blend.connect_node(&"task_seek", 0, &"task")
	_blend.connect_node(&"task_speed", 0, &"task_seek")
	_blend.connect_node(&"working", 0, &"move")
	_blend.connect_node(&"working", 1, &"task_speed")
	_blend.connect_node(&"carry", 0, &"working")
	_blend.connect_node(&"carry", 1, &"hold")
	_blend.connect_node(&"shot", 0, &"carry")
	_blend.connect_node(&"shot", 1, &"shot_clip")
	_blend.connect_node(&"output", 0, &"shot")
	return _blend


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


## Adds node to an attachment so that it sits at `placement` (rig rest space: model units, model
## facing +Z) and then follows that bone.
func attach_in_rest_space(point: String, node: Node3D, placement: Transform3D) -> void:
	var bone: int = skeleton.find_bone(ATTACHMENTS.find_key(point))
	node.transform = skeleton.get_bone_global_rest(bone).affine_inverse() * placement
	attachment(point).add_child(node)


## A tool not in use, hung across the back.
func stow(tool: Node3D) -> void:
	attach_in_rest_space("Back", tool, Transform3D(Basis(Vector3.BACK, STOW_TILT), STOW_POSITION))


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
