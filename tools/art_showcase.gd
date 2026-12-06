extends Node3D
## Phase 13A art showcase (docs/ART_DIRECTION.md). Not referenced by the game; changes nothing in it.
## The campsite slice rebuilt with the proposed art: KayKit environment models under one winter
## material, snowdrifts, a lit campfire, a wooden shelter, a storage area, decoration around the
## frozen gameplay layout (same positions as game/world/world.gd), and a thawed circle on the
## existing thaw shader. Same camera, environment resource and moonlight as main.tscn.
##   godot --path . --audio-driver Dummy res://tools/art_showcase.tscn                 (look around)
##   godot --path . --audio-driver Dummy res://tools/art_showcase.tscn -- --capture    (frames + stats)
## Frames go to .godot/art_qa/ (ignored). Opens a window: AGENTS.md rendering rule.

const KAYKIT: String = "res://assets/environment/kaykit/"
const WINTER_SHADER: Shader = preload("res://presentation/art/kaykit_winter.gdshader")
const THAW_SHADER: Shader = preload("res://presentation/vfx/thaw_ground.gdshader")
const ENVIRONMENT: Environment = preload("res://presentation/environment/frostline_environment.tres")
const WEATHERS: Array[String] = ["clear", "heavy_snow"]
const SIZES: Array[Vector2i] = [Vector2i(1280, 800), Vector2i(1920, 1080)]
const OUTPUT_DIR: String = "res://.godot/art_qa"
const SETTLE_FRAMES: int = 90
## Budget categories (ART_DIRECTION.md); the capture measures each by hiding it.
const CATEGORIES: Array[String] = ["terrain", "gather_nodes", "decoration", "buildings", "characters", "vfx"]
## Where the camera looks (the player stands here); art_compare.gd frames the real game the same way.
const VIEW_TARGET: Vector3 = Vector3(0.0, 0.0, 2.5)
## Gameplay camera (main.tscn): orthographic, 16 m tall view, same angle.
const CAMERA_BASIS: Basis = Basis(Vector3(0.707107, 0, -0.707107), Vector3(-0.40558, 0.819152, -0.40558), Vector3(0.579228, 0.573576, 0.579228))
const CAMERA_SIZE: float = 16.0
const MOON_TRANSFORM: Transform3D = Transform3D(Basis(Vector3(0.866025, 0, -0.5), Vector3(-0.353553, 0.707107, -0.612372), Vector3(0.353553, 0.707107, 0.612372)), Vector3(0, 20, 0))

## Frozen gameplay layout, copied from game/world/world.gd and main.tscn (positions only).
const DEPOT_AT: Vector3 = Vector3(-3, 0, 3)
const CAMPFIRE_AT: Vector3 = Vector3(2.5, 0, 3.5)
const SHELTER_AT: Vector3 = Vector3(-1, 0, 7.5)
const START_TREES: Array[Vector3] = [Vector3(5, 0, -8), Vector3(9, 0, -3), Vector3(-7, 0, -7)]
const START_ROCKS: Array[Vector3] = [Vector3(-8, 0, 1), Vector3(3, 0, 8)]
const START_BUSHES: Array[Vector3] = [Vector3(-2, 0, -7), Vector3(7, 0, 5)]
const LAYOUT_SEED: int = 1701
const HALF_EXTENT: float = 45.0
const SPAWN_CLEAR_RADIUS: float = 6.0
const LAKE_CENTER: Vector3 = Vector3(-11, 0, 14.5)
const LAKE_RADIUS: float = 3.5
## The fixed thawed circle (centre x/z, radius): what a burning campfire and shelter thaw.
const THAW_ZONE: Vector4 = Vector4(0.5, 5.0, 6.5, 0.0)

## Harvestable look: full pines, boulders, berry bushes (one variant per prop, by id order).
const TREE_MODELS: Array[String] = ["tree_pine_orange_small", "tree_pine_orange_medium", "tree_pine_orange_large"]
const TREE_HEIGHT: float = 4.4
const ROCK_MODELS: Array[String] = ["Rock_3_E_Color1", "Rock_3_F_Color1", "Rock_3_G_Color1"]
const ROCK_SCALES: Array[float] = [1.0, 1.0, 0.7]
const BUSH_MODELS: Array[String] = ["Bush_1_C_Color1", "Bush_1_D_Color1"]
const DRIFT_MODELS: Array[String] = ["Rock_3_A_Color1", "Rock_3_B_Color1", "Rock_3_C_Color1", "Rock_3_D_Color1"]

var _materials: Dictionary[String, ShaderMaterial] = {}
## (pack/model) -> transforms, drawn as one MultiMesh each (decoration only).
var _batches: Dictionary[String, Array] = {}
## Gameplay positions decoration keeps away from: Vector3 -> clearance radius.
var _blocked: Dictionary[Vector3, float] = {}
var _environment: Environment
var _moon: DirectionalLight3D
var _snow: Snowfall
var _fire_light: OmniLight3D
var _lights: Array[OmniLight3D] = []
var _time: float = 0.0
## Group new nodes join (budget category).
var _category: String = "terrain"


func _ready() -> void:
	_build_world()
	_category = "gather_nodes"
	_build_layout()
	_category = "buildings"
	_build_campfire()
	_build_storage()
	_build_shelter()
	_category = "decoration"
	_build_decoration()
	_flush_batches()
	_category = "characters"
	_build_figures()
	_set_weather("clear")
	if OS.get_cmdline_user_args().has("--capture"):
		await _capture()
		get_tree().quit()


func _process(delta: float) -> void:
	_time += delta
	# Firelight flicker: two detuned waves, never fully dark.
	var flicker: float = 0.85 + 0.1 * sin(_time * 11.0) + 0.06 * sin(_time * 23.7 + 1.3)
	_fire_light.light_energy = 2.6 * flicker


# --- world: ground, light, camera, weather -------------------------------------------------------

func _build_world() -> void:
	var world_environment: WorldEnvironment = WorldEnvironment.new()
	_environment = ENVIRONMENT.duplicate(true)
	world_environment.environment = _environment
	add_child(world_environment)
	_moon = DirectionalLight3D.new()
	_moon.transform = MOON_TRANSFORM
	_moon.light_color = Color(0.7, 0.78, 1.0)
	_moon.light_energy = 0.7
	_moon.shadow_enabled = true
	_moon.directional_shadow_max_distance = 60.0
	add_child(_moon)
	var ground: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(100, 100)
	ground.mesh = plane
	var thaw: ShaderMaterial = ShaderMaterial.new()
	thaw.shader = THAW_SHADER
	# Palette (ART_DIRECTION.md): the shader is the game's; only its colours are proposed.
	thaw.set_shader_parameter(&"snow_color", Color("dfe8f3"))
	thaw.set_shader_parameter(&"slush_color", Color("8e9ca3"))
	thaw.set_shader_parameter(&"earth_color", Color("6a5440"))
	thaw.set_shader_parameter(&"grass_color", Color("5d7046"))
	thaw.set_shader_parameter(&"frost_color", Color("cfe6ff"))
	var zones: PackedVector4Array = PackedVector4Array([THAW_ZONE])
	zones.resize(24)
	thaw.set_shader_parameter(&"zones", zones)
	thaw.set_shader_parameter(&"zone_count", 1)
	ground.material_override = thaw
	ground.add_to_group(&"terrain")
	add_child(ground)
	var lake: MeshInstance3D = MeshInstance3D.new()
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = LAKE_RADIUS
	disc.bottom_radius = LAKE_RADIUS
	disc.height = 0.03
	disc.radial_segments = 32
	disc.rings = 1
	var ice: StandardMaterial3D = StandardMaterial3D.new()
	ice.albedo_color = Color("9fb9cc")
	ice.roughness = 0.25
	disc.material = ice
	lake.mesh = disc
	lake.position = LAKE_CENTER + Vector3.UP * 0.015
	lake.add_to_group(&"terrain")
	add_child(lake)
	var target: Node3D = Node3D.new()
	target.position = VIEW_TARGET
	add_child(target)
	var camera: FollowCamera = FollowCamera.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = CAMERA_SIZE
	camera.near = 0.5
	camera.far = 100.0
	camera.basis = CAMERA_BASIS
	camera.target = target
	add_child(camera)
	_snow = Snowfall.new()
	_snow.add_to_group(&"vfx")
	_snow.target = target
	add_child(_snow)


func _set_weather(state_id: String) -> void:
	var def: WeatherDef = load("res://data/weather/%s.tres" % state_id)
	# The values WeatherPresentation applies in the game, at full weight.
	_environment.fog_density = def.fog_density
	_environment.fog_light_color = def.fog_color
	_environment.ambient_light_energy = def.ambient_energy
	_moon.light_energy = def.moon_energy
	_snow.set_weather(def, true)


# --- materials and placement ---------------------------------------------------------------------

func _material(pack: String, variant: String = "") -> ShaderMaterial:
	var key: String = pack + ":" + variant
	if _materials.has(key):
		return _materials[key]
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = WINTER_SHADER
	var atlas: String = {"forest": "forest_texture", "halloween": "halloweenbits_texture", "hexagon": "hexagons_medieval",
		"resource": "resource_bits_texture"}[pack]
	material.set_shader_parameter(&"atlas", load(KAYKIT + pack + "/" + atlas + ".png"))
	var zones: PackedVector4Array = PackedVector4Array([THAW_ZONE])
	zones.resize(24)
	material.set_shader_parameter(&"zones", zones)
	material.set_shader_parameter(&"zone_count", 1)
	match variant:
		"drift":
			material.set_shader_parameter(&"snow_full", 1.0)
		"thawed_grass":
			material.set_shader_parameter(&"saturation", 0.7)
			material.set_shader_parameter(&"foliage_to_teal", 0.35)
			material.set_shader_parameter(&"snow_amount", 0.0)
		"bark":
			material.set_shader_parameter(&"snow_from", 0.55)
		"pine":
			material.set_shader_parameter(&"pine_recolor", 1.0)
			material.set_shader_parameter(&"bark_luma", 0.12)
			material.set_shader_parameter(&"snow_from", 0.5)
			material.set_shader_parameter(&"snow_softness", 0.18)
		"shrub":
			material.set_shader_parameter(&"snow_from", 0.8)
			material.set_shader_parameter(&"foliage_to_teal", 0.4)
			material.set_shader_parameter(&"saturation", 0.8)
		"frozen_grass":
			material.set_shader_parameter(&"saturation", 0.3)
			material.set_shader_parameter(&"snow_from", 0.2)
		"building":
			material.set_shader_parameter(&"snow_from", 0.12)
			material.set_shader_parameter(&"saturation", 0.5)
		"lit":
			material.set_shader_parameter(&"glow_threshold", 0.8)
			material.set_shader_parameter(&"glow_energy", 2.0)
	_materials[key] = material
	return material


func _mesh_of(pack: String, model: String) -> Array:
	var scene: Node3D = (load(KAYKIT + pack + "/" + model + ".gltf") as PackedScene).instantiate()
	var mesh_instance: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var result: Array = [mesh_instance.mesh, scene.transform * mesh_instance.transform]
	scene.free()
	return result


## One model as its own node (gameplay objects and buildings stay individual in the game too).
func _prop(pack: String, model: String, at: Vector3, yaw: float = 0.0, prop_scale: Vector3 = Vector3.ONE, variant: String = "") -> Node3D:
	var node: Node3D = (load(KAYKIT + pack + "/" + model + ".gltf") as PackedScene).instantiate()
	node.position = at
	node.rotation.y = yaw
	node.scale = prop_scale
	for mesh_instance: Node in node.find_children("*", "MeshInstance3D", true, false):
		(mesh_instance as MeshInstance3D).material_override = _material(pack, variant)
	node.add_to_group(StringName(_category))
	add_child(node)
	return node


## Decoration: queued and drawn as one MultiMesh per model.
func _decor(pack: String, model: String, at: Vector3, yaw: float, prop_scale: Vector3, variant: String = "") -> void:
	var key: String = "%s/%s/%s" % [pack, model, variant]
	if not _batches.has(key):
		_batches[key] = []
	_batches[key].append(Transform3D(Basis(Vector3.UP, yaw).scaled(prop_scale), at))


func _flush_batches() -> void:
	for key: String in _batches:
		var parts: PackedStringArray = key.split("/")
		var mesh_and_offset: Array = _mesh_of(parts[0], parts[1])
		var offset: Transform3D = mesh_and_offset[1]
		var multimesh: MultiMesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh_and_offset[0]
		var transforms: Array = _batches[key]
		multimesh.instance_count = transforms.size()
		for i: int in transforms.size():
			multimesh.set_instance_transform(i, (transforms[i] as Transform3D) * offset)
		var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.material_override = _material(parts[0], parts[2])
		instance.add_to_group(&"decoration")
		add_child(instance)


# --- the frozen gameplay layout with new visuals -------------------------------------------------

func _build_layout() -> void:
	var next_id: int = 0
	for at: Vector3 in START_TREES:
		_tree(at, 0.0, 1.0, next_id)
		next_id += 1
	for at: Vector3 in START_ROCKS:
		_rock(at, 0.0, 1.0, next_id)
		next_id += 1
	for at: Vector3 in START_BUSHES:
		_bush(at, 0.0, 1.0, next_id)
		next_id += 1
	# Same draws as World._scatter, so every prop lands where the game puts it.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED
	for kind: String in ["tree", "rock", "bush"]:
		var placed: int = 0
		while placed < {"tree": 60, "rock": 25, "bush": 15}[kind]:
			var at: Vector3 = Vector3(rng.randf_range(-HALF_EXTENT, HALF_EXTENT), 0.0, rng.randf_range(-HALF_EXTENT, HALF_EXTENT))
			if at.length() < SPAWN_CLEAR_RADIUS:
				continue
			var yaw: float = rng.randf_range(0.0, TAU)
			var prop_scale: float = rng.randf_range(0.8, 1.3)
			if Vector2(at.x - LAKE_CENTER.x, at.z - LAKE_CENTER.z).length() > LAKE_RADIUS + 1.0:
				match kind:
					"tree":
						_tree(at, yaw, prop_scale, next_id)
					"rock":
						_rock(at, yaw, prop_scale, next_id)
					_:
						_bush(at, yaw, prop_scale, next_id)
			next_id += 1
			placed += 1
	for at: Vector3 in [DEPOT_AT, CAMPFIRE_AT, SHELTER_AT, VIEW_TARGET]:
		_blocked[at] = 2.6


func _tree(at: Vector3, yaw: float, prop_scale: float, id: int) -> void:
	var model: String = TREE_MODELS[id % TREE_MODELS.size()]
	var height: float = {"tree_pine_orange_small": 4.04, "tree_pine_orange_medium": 5.87, "tree_pine_orange_large": 7.48}[model]
	var fit: float = TREE_HEIGHT / height * prop_scale
	_prop("halloween", model, at, yaw, Vector3.ONE * fit, "pine")
	_blocked[at] = 1.4
	# A low drift on the lee side (wind from the north-west).
	_drift(at + Vector3(0.75, 0, 0.6), yaw, 1.1 * prop_scale, id)


func _rock(at: Vector3, yaw: float, prop_scale: float, id: int) -> void:
	_prop("forest", ROCK_MODELS[id % ROCK_MODELS.size()], at, yaw, Vector3.ONE * ROCK_SCALES[id % ROCK_SCALES.size()] * prop_scale)
	_blocked[at] = 1.3
	_drift(at + Vector3(0.6, 0, 0.5), yaw, 0.8 * prop_scale, id)


## Soft rounded snow mound, flattened (decoration).
func _drift(at: Vector3, yaw: float, size: float, id: int) -> void:
	_decor("forest", DRIFT_MODELS[id % DRIFT_MODELS.size()], at, yaw, Vector3(1.5, 0.32, 1.1) * size, "drift")


func _bush(at: Vector3, yaw: float, prop_scale: float, id: int) -> void:
	_prop("forest", BUSH_MODELS[id % BUSH_MODELS.size()], at, yaw, Vector3.ONE * 0.9 * prop_scale, "shrub")
	_blocked[at] = 1.0
	# Berries: warm dots on the green, the one colour no decoration uses (harvestable at a glance).
	var berries: MeshInstance3D = MeshInstance3D.new()
	var dots: SphereMesh = SphereMesh.new()
	dots.radius = 0.07
	dots.height = 0.14
	dots.radial_segments = 6
	dots.rings = 3
	var berry: StandardMaterial3D = StandardMaterial3D.new()
	berry.albedo_color = Color("c2413a")
	berry.emission_enabled = true
	berry.emission = Color("7a1a16")
	dots.material = berry
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = dots
	multimesh.instance_count = 7
	for i: int in 7:
		var angle: float = TAU * i / 7.0 + id
		multimesh.set_instance_transform(i, Transform3D(Basis(), at + Vector3(cos(angle) * 0.45, 0.35 + 0.15 * (i % 2), sin(angle) * 0.45) * Vector3(prop_scale, 1.0, prop_scale)))
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.add_to_group(&"gather_nodes")
	add_child(instance)


# --- buildings -----------------------------------------------------------------------------------

func _build_campfire() -> void:
	for i: int in 9:
		var angle: float = TAU * i / 9.0
		_prop("forest", ["Rock_1_A_Color1", "Rock_1_B_Color1", "Rock_1_C_Color1"][i % 3], CAMPFIRE_AT + Vector3(cos(angle), 0, sin(angle)) * 0.62,
			angle * 2.3, Vector3(0.42, 0.34, 0.42))
	for i: int in 3:
		var log_node: Node3D = _prop("resource", "Wood_Log_B", CAMPFIRE_AT + Vector3(0, 0.12, 0), TAU * i / 3.0, Vector3.ONE * 0.42, "bark")
		log_node.rotate_object_local(Vector3.RIGHT, 0.5)
	_flame(CAMPFIRE_AT + Vector3.UP * 0.35, 0.32, 60, Color(1.0, 0.62, 0.22), Color(0.85, 0.18, 0.05))
	_smoke(CAMPFIRE_AT + Vector3.UP * 1.2, 0.25)
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.6, 0.3)
	_fire_light.omni_range = 7.5
	_fire_light.omni_attenuation = 1.3
	_fire_light.shadow_enabled = false
	_fire_light.position = CAMPFIRE_AT + Vector3.UP * 0.9
	_fire_light.add_to_group(&"vfx")
	add_child(_fire_light)
	# Seats round the fire: logs on the thawed earth.
	_prop("resource", "Wood_Log_A", CAMPFIRE_AT + Vector3(-1.7, 0, 0.6), 1.2, Vector3(0.55, 0.45, 0.85), "bark")
	_prop("resource", "Wood_Log_B", CAMPFIRE_AT + Vector3(0.9, 0, 1.6), -0.3, Vector3(0.55, 0.45, 0.9), "bark")


func _build_storage() -> void:
	var hex: Vector3 = Vector3.ONE * 3.5
	_prop("resource", "Pallet_Wood_Covered_A", DEPOT_AT, 0.0, Vector3(1.25, 1.0, 1.25))
	_prop("resource", "Wood_Log_Stack", DEPOT_AT + Vector3(-0.55, 0.28, -0.45), PI * 0.5, Vector3.ONE * 0.62, "bark")
	_prop("hexagon", "crate_A_big", DEPOT_AT + Vector3(0.6, 0.28, -0.55), 0.3, hex)
	_prop("hexagon", "crate_B_big", DEPOT_AT + Vector3(0.65, 1.02, -0.5), 0.8, hex * 0.85)
	_prop("hexagon", "barrel", DEPOT_AT + Vector3(0.75, 0.28, 0.45), 0.0, hex)
	_prop("hexagon", "barrel", DEPOT_AT + Vector3(0.1, 0.28, 0.7), 1.0, hex)
	_prop("hexagon", "sack", DEPOT_AT + Vector3(-0.6, 0.28, 0.55), 0.4, hex)
	_prop("hexagon", "sack", DEPOT_AT + Vector3(-0.3, 0.28, 0.75), 1.9, hex)
	_prop("resource", "Stone_Chunks_Small", DEPOT_AT + Vector3(1.6, 0, 1.1), 0.6, Vector3.ONE * 0.75)
	_prop("hexagon", "tent", DEPOT_AT + Vector3(-1.9, 0, -1.4), 0.6, hex, "building")
	_prop("halloween", "lantern_standing", DEPOT_AT + Vector3(1.3, 0, -1.2), 0.0, Vector3.ONE * 0.8, "lit")
	_warm_light(DEPOT_AT + Vector3(1.3, 0.8, -1.2), 1.1, 3.5)


func _build_shelter() -> void:
	_prop("hexagon", "building_home_A_blue", SHELTER_AT, PI * 0.25, Vector3.ONE * 3.4, "building")
	_warm_light(SHELTER_AT + Vector3(1.6, 1.0, 1.4), 1.6, 4.0)
	_smoke(SHELTER_AT + Vector3(0.0, 3.4, -0.4), 0.18)
	_prop("halloween", "lantern_standing", SHELTER_AT + Vector3(1.9, 0, 0.6), 0.0, Vector3.ONE * 0.7, "lit")
	_prop("resource", "Wood_Planks_Stack_Small", SHELTER_AT + Vector3(2.1, 0, -1.6), 0.4, Vector3.ONE * 0.8)
	# Snow piled against the walls on the windward side.
	_drift(SHELTER_AT + Vector3(-1.7, 0, -1.5), 0.7, 1.4, 1)


func _warm_light(at: Vector3, energy: float, light_range: float) -> void:
	var light: OmniLight3D = OmniLight3D.new()
	light.light_color = Color(1.0, 0.66, 0.36)
	light.light_energy = energy
	light.omni_range = light_range
	light.position = at
	light.add_to_group(&"vfx")
	add_child(light)
	_lights.append(light)


func _flame(at: Vector3, radius: float, amount: int, inner: Color, outer: Color) -> void:
	var flame: CPUParticles3D = CPUParticles3D.new()
	flame.amount = amount
	flame.lifetime = 0.7
	flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flame.emission_sphere_radius = radius * 0.6
	flame.direction = Vector3.UP
	flame.spread = 12.0
	flame.gravity = Vector3(0, 1.2, 0)
	flame.initial_velocity_min = 0.4
	flame.initial_velocity_max = 0.9
	flame.scale_amount_min = 0.6
	flame.scale_amount_max = 1.0
	var curve: Curve = Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.0))
	flame.scale_amount_curve = curve
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * radius
	var material: StandardMaterial3D = _particle_material(Color(inner.lerp(outer, 0.35), 0.85))
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = material
	flame.mesh = quad
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.position = at
	flame.add_to_group(&"vfx")
	add_child(flame)


func _ramp(from: Color, to: Color) -> Gradient:
	var ramp: Gradient = Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 1.0])
	ramp.colors = PackedColorArray([from, to])
	return ramp


## Soft round sprite in one tint (material colour, not particle colour).
func _particle_material(tint: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = tint
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var dot: GradientTexture2D = GradientTexture2D.new()
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	dot.gradient = _ramp(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	material.albedo_texture = dot
	return material


func _smoke(at: Vector3, size: float) -> void:
	var smoke: CPUParticles3D = CPUParticles3D.new()
	smoke.amount = 14
	smoke.lifetime = 3.2
	smoke.direction = Vector3(0.2, 1, 0.1)
	smoke.spread = 10.0
	smoke.gravity = Vector3(0.15, 0.25, 0.05)
	smoke.initial_velocity_min = 0.3
	smoke.initial_velocity_max = 0.5
	# Grows, then shrinks away: particle colours arrive dark here, so the fade is by size (DEVELOPMENT_LOG.md).
	var curve: Curve = Curve.new()
	curve.add_point(Vector2(0, 0.2))
	curve.add_point(Vector2(0.35, 1.0))
	curve.add_point(Vector2(1, 0.0))
	smoke.scale_amount_curve = curve
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * size * 2.0
	quad.material = _particle_material(Color(0.88, 0.9, 0.94, 0.22))
	smoke.mesh = quad
	smoke.position = at
	smoke.add_to_group(&"vfx")
	add_child(smoke)


# --- decoration (no collision, no gameplay id) ---------------------------------------------------

func _build_decoration() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1302
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 13
	noise.frequency = 0.06
	var thaw_center: Vector3 = Vector3(THAW_ZONE.x, 0, THAW_ZONE.y)
	for i: int in 1400:
		var at: Vector3 = Vector3(rng.randf_range(-44, 44), 0, rng.randf_range(-44, 44))
		var yaw: float = rng.randf_range(0.0, TAU)
		var cluster: float = noise.get_noise_2d(at.x, at.z)
		if not _free(at, 0.9):
			continue
		var thawed: bool = at.distance_to(thaw_center) < THAW_ZONE.z - 0.6
		if thawed:
			continue
		# Clusters and clearings: dense where the noise is high, empty where it is low.
		if cluster > 0.2:
			match rng.randi() % 7:
				6:
					# Saplings: under 2 m, so they never read as a choppable tree (ART_DIRECTION.md).
					_decor("halloween", "tree_pine_orange_small", at, yaw, Vector3.ONE * rng.randf_range(0.3, 0.45), "pine")
				0, 1:
					_decor("halloween", ["tree_dead_small", "tree_dead_medium"][rng.randi() % 2], at, yaw, Vector3.ONE * rng.randf_range(0.45, 0.7), "bark")
				2, 3:
					_decor("forest", ["Bush_1_B_Color1", "Bush_1_C_Color1"][rng.randi() % 2], at, yaw, Vector3.ONE * rng.randf_range(0.5, 0.8))
				_:
					_drift(at, yaw, rng.randf_range(0.7, 1.3), i)
		elif cluster > -0.15 and rng.randf() < 0.45:
			if rng.randf() < 0.35:
				# Frozen tufts poking through the snow break up the white.
				_decor("forest", "Grass_1_B_Color1", at, yaw, Vector3.ONE * rng.randf_range(0.9, 1.4), "frozen_grass")
			elif rng.randf() < 0.6:
				_decor("forest", DRIFT_MODELS[rng.randi() % 4], at, yaw, Vector3.ONE * rng.randf_range(0.25, 0.45))
			else:
				_drift(at, yaw, rng.randf_range(0.6, 1.1), i)
	# Thawed vegetation only where the ground is thawed (13B rule), thickest just inside the frost line.
	for i: int in 70:
		var angle: float = rng.randf_range(0.0, TAU)
		var radius: float = THAW_ZONE.z - 0.7 - absf(rng.randfn(0.0, 1.2))
		var at: Vector3 = thaw_center + Vector3(cos(angle), 0, sin(angle)) * radius
		var clear: bool = true
		for building: Vector3 in [DEPOT_AT, CAMPFIRE_AT, SHELTER_AT, VIEW_TARGET]:
			clear = clear and at.distance_to(building) > 1.9
		if clear:
			_decor("forest", ["Grass_2_A_Color1", "Grass_2_B_Color1", "Grass_2_C_Color1"][rng.randi() % 3], at, angle, Vector3.ONE * rng.randf_range(0.7, 1.1), "thawed_grass")
	# Forest beyond the boundary walls: dense pines and cliffs frame the play area.
	for i: int in 260:
		var side: int = i % 4
		var along: float = rng.randf_range(-58, 58)
		var depth: float = rng.randf_range(46.5, 58)
		var at: Vector3 = Vector3(along, 0, depth * (1 if side == 0 else -1)) if side < 2 else Vector3(depth * (1 if side == 2 else -1), 0, along)
		if rng.randf() < 0.8:
			_decor("halloween", TREE_MODELS[rng.randi() % 3], at, rng.randf_range(0, TAU), Vector3.ONE * rng.randf_range(0.8, 1.2), "pine")
		else:
			_decor("forest", ["Rock_3_M_Color1", "Rock_3_Q_Color1"][rng.randi() % 2], at, rng.randf_range(0, TAU), Vector3.ONE * rng.randf_range(1.0, 1.6), "building")


func _free(at: Vector3, radius: float) -> bool:
	for blocked: Vector3 in _blocked:
		if at.distance_to(blocked) < _blocked[blocked] + radius:
			return false
	return true


# --- characters ----------------------------------------------------------------------------------

func _build_figures() -> void:
	var player: CharacterVisual = CharacterVisual.new()
	player.variant = CharacterVisual.Variant.PLAYER
	player.position = VIEW_TARGET
	player.rotation.y = PI / 4.0 + 0.45
	player.add_to_group(&"characters")
	add_child(player)
	var worker: CharacterVisual = CharacterVisual.new()
	worker.variant = CharacterVisual.Variant.WORKER
	worker.profession = "lumberjack"
	worker.position = START_TREES[2] + Vector3(1.0, 0, 0.7)
	worker.add_to_group(&"characters")
	add_child(worker)
	worker.face_point = START_TREES[2]
	worker.task = &"Chopping"


# --- capture -------------------------------------------------------------------------------------

func _capture() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var window: Window = get_window()
	var stats: Dictionary = {}
	for size: Vector2i in SIZES:
		# Borderless so 1920x1080 is not shrunk by the title bar on a 1080p screen.
		window.borderless = true
		window.mode = Window.MODE_WINDOWED
		window.size = size
		window.position = Vector2i.ZERO
		for state_id: String in WEATHERS:
			_set_weather(state_id)
			for i: int in SETTLE_FRAMES:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image: Image = get_viewport().get_texture().get_image()
			var file_name: String = "showcase_%dx%d_%s.png" % [image.get_width(), image.get_height(), state_id]
			image.save_png(OUTPUT_DIR.path_join(file_name))
			stats[file_name] = {"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)}
	stats["categories_1920x1080_clear"] = await _measure_categories()
	print("SHOWCASE ", JSON.stringify(stats))


## Draw calls and primitives (shadow passes included) each category adds, by hiding it.
func _measure_categories() -> Dictionary:
	_set_weather("clear")
	var full: Vector2i = await _frame_cost()
	var result: Dictionary = {"total": {"draw_calls": full.x, "primitives": full.y}}
	for category: String in CATEGORIES:
		for node: Node in get_tree().get_nodes_in_group(StringName(category)):
			(node as Node3D).visible = false
		var without: Vector2i = await _frame_cost()
		result[category] = {"draw_calls": full.x - without.x, "primitives": full.y - without.y}
		for node: Node in get_tree().get_nodes_in_group(StringName(category)):
			(node as Node3D).visible = true
	return result


func _frame_cost() -> Vector2i:
	for i: int in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
