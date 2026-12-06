extends Node3D
## Placeholder Region 1 layout: guaranteed props near the campsite, a seeded scatter, boundary walls.
## Prop ids come from spawn order, which the fixed seed keeps stable.

const TREE_SCENE: PackedScene = preload("res://game/world/tree.tscn")
const ROCK_SCENE: PackedScene = preload("res://game/world/rock.tscn")
const BUSH_SCENE: PackedScene = preload("res://game/world/forage_bush.tscn")
const HOLE_SCENE: PackedScene = preload("res://game/world/fishing_hole.tscn")
## The frozen fishing lake south-west of camp (Phase 8C), reached by the south relay.
const LAKE_CENTER: Vector3 = Vector3(-11, 0, 14.5)
const LAKE_RADIUS: float = 3.5
const FISHING_HOLES: Array[Vector3] = [Vector3(-9.5, 0, 13.3), Vector3(-12, 0, 16)]
const LAKE_COLOR: Color = Color(0.62, 0.76, 0.86)
const LAYOUT_SEED: int = 1701
const TREE_COUNT: int = 60
const ROCK_COUNT: int = 25
const BUSH_COUNT: int = 15
## Half the side length of the playable square, metres.
const HALF_EXTENT: float = 45.0
## Keep the spawn area clear so the player never starts inside a prop.
const SPAWN_CLEAR_RADIUS: float = 6.0
const WALL_HEIGHT: float = 4.0
const WALL_THICKNESS: float = 1.0
const MIN_PROP_SCALE: float = 0.8
const MAX_PROP_SCALE: float = 1.3
## Close to the campsite so the first resources take seconds, not a search.
const START_TREES: Array[Vector3] = [Vector3(5, 0, -8), Vector3(9, 0, -3), Vector3(-7, 0, -7)]
const START_ROCKS: Array[Vector3] = [Vector3(-8, 0, 1), Vector3(3, 0, 8)]
const START_BUSHES: Array[Vector3] = [Vector3(-2, 0, -7), Vector3(7, 0, 5)]
## Storm-felled logs on the way to the first tree: wood within seconds of a new game, and the first
## lesson that logs are picked up by walking over them. One tree piece each.
const START_LOGS: Array[Vector2] = [Vector2(2.5, -3.5), Vector2(3.2, -4.1)]
const TREE_DEF: GatherNodeDef = preload("res://data/gather_nodes/tree.tres")
const OLD_PINE_DEF: GatherNodeDef = preload("res://data/gather_nodes/old_pine.tres")
const IRON_DEF: GatherNodeDef = preload("res://data/gather_nodes/iron_vein.tres")
## Iron deposits look like rust-streaked dark rock.
const IRON_COLOR: Color = Color(0.42, 0.33, 0.3)
## P3 Region 1 expansion: fixed positions, spawned after the seeded layout and the lake so every older
## id stays the same (Phase 10 saves validate ids). Old pines: northern forest, a few by the logging
## outpost. Trees: the logging outpost's workers. Iron deposits: the mountain pass (P3B).
const EXPANSION_OLD_PINES: Array[Vector3] = [Vector3(-14, 0, -26), Vector3(-6, 0, -37), Vector3(1, 0, -34), Vector3(5, 0, -29),
	Vector3(-17, 0, -37), Vector3(7, 0, -40), Vector3(-3, 0, -42), Vector3(38, 0, -25), Vector3(26, 0, -24), Vector3(41, 0, -8)]
const EXPANSION_TREES: Array[Vector3] = [Vector3(27, 0, -19), Vector3(33, 0, -8), Vector3(39, 0, -13), Vector3(31, 0, -25),
	Vector3(24, 0, -16), Vector3(36, 0, -27)]
const EXPANSION_IRON: Array[Vector3] = [Vector3(-30, 0, -5), Vector3(-34, 0, -23), Vector3(-40, 0, -7), Vector3(-28, 0, -17),
	Vector3(-41, 0, -25), Vector3(-36, 0, -3)]
const OLD_PINE_SCALE: float = 1.45
const IRON_SCALE: float = 1.3

var _next_id: int = 0


func _ready() -> void:
	for pos: Vector3 in START_TREES:
		_spawn(TREE_SCENE, pos, 0.0, 1.0)
	for pos: Vector3 in START_ROCKS:
		_spawn(ROCK_SCENE, pos, 0.0, 1.0)
	for pos: Vector3 in START_BUSHES:
		_spawn(BUSH_SCENE, pos, 0.0, 1.0)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED
	_scatter(TREE_SCENE, TREE_COUNT, rng)
	_scatter(ROCK_SCENE, ROCK_COUNT, rng)
	_scatter(BUSH_SCENE, BUSH_COUNT, rng)
	# After the scatter, so the scattered props keep their ids.
	_build_lake()
	_build_expansion()
	_place_start_logs()
	_build_walls()


func _scatter(scene: PackedScene, count: int, rng: RandomNumberGenerator) -> void:
	var placed: int = 0
	while placed < count:
		var pos: Vector3 = Vector3(rng.randf_range(-HALF_EXTENT, HALF_EXTENT), 0.0, rng.randf_range(-HALF_EXTENT, HALF_EXTENT))
		if pos.length() < SPAWN_CLEAR_RADIUS:
			continue
		var yaw: float = rng.randf_range(0.0, TAU)
		var prop_scale: float = rng.randf_range(MIN_PROP_SCALE, MAX_PROP_SCALE)
		# Nothing grows on the lake. Skipping still uses up the random draws and the id, so the rest
		# of the seeded layout and every prop id stay as they were.
		if Vector2(pos.x - LAKE_CENTER.x, pos.z - LAKE_CENTER.z).length() > LAKE_RADIUS + 1.0:
			_spawn(scene, pos, yaw, prop_scale)
		else:
			_next_id += 1
		placed += 1


func _build_lake() -> void:
	var ice: MeshInstance3D = MeshInstance3D.new()
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = LAKE_RADIUS
	disc.bottom_radius = LAKE_RADIUS
	disc.height = 0.03
	disc.radial_segments = 32
	disc.rings = 1
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = LAKE_COLOR
	material.roughness = 0.25
	disc.material = material
	ice.mesh = disc
	ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ice.position = LAKE_CENTER + Vector3.UP * 0.015
	add_child(ice)
	for pos: Vector3 in FISHING_HOLES:
		_spawn(HOLE_SCENE, pos, 0.0, 1.0)


## P3: the new areas' nodes, after every older id.
func _build_expansion() -> void:
	for i: int in EXPANSION_OLD_PINES.size():
		_spawn(TREE_SCENE, EXPANSION_OLD_PINES[i], i * 1.3, OLD_PINE_SCALE, OLD_PINE_DEF)
	for i: int in EXPANSION_TREES.size():
		_spawn(TREE_SCENE, EXPANSION_TREES[i], i * 0.9, 1.0)
	for i: int in EXPANSION_IRON.size():
		var vein: GatherNode = _spawn(ROCK_SCENE, EXPANSION_IRON[i], i * 1.7, IRON_SCALE, IRON_DEF)
		var ore: StandardMaterial3D = StandardMaterial3D.new()
		ore.albedo_color = IRON_COLOR
		ore.roughness = 0.85
		for mesh: Node in vein.find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).material_override = ore


func _spawn(scene: PackedScene, pos: Vector3, yaw: float, prop_scale: float, def: GatherNodeDef = null) -> GatherNode:
	var prop: GatherNode = scene.instantiate()
	if def != null:
		prop.def = def
	prop.node_id = "%s_%03d" % [prop.def.id, _next_id]
	_next_id += 1
	prop.position = pos
	prop.rotation.y = yaw
	prop.scale = Vector3.ONE * prop_scale
	add_child(prop)
	return prop


# Only into a fresh game; a loaded save restores its own drops. shortcut: keyed on tick 0 until
# saving reaches the game layer (Phase 10).
func _place_start_logs() -> void:
	var harvesting: Harvesting = Sim.simulation.harvesting
	if Sim.simulation.tick_count != 0 or not harvesting.get_drops().is_empty():
		return
	@warning_ignore("integer_division") # milli-units divide exactly
	var piece: int = TREE_DEF.capacity_milli / TREE_DEF.drop_count
	for at: Vector2 in START_LOGS:
		harvesting.place_drop(TREE_DEF.resource_id, piece, at)


func _build_walls() -> void:
	var walls: StaticBody3D = StaticBody3D.new()
	walls.name = "BoundaryWalls"
	var length: float = HALF_EXTENT * 2.0 + WALL_THICKNESS * 2.0
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(WALL_THICKNESS, WALL_HEIGHT, length) if side.x != 0.0 else Vector3(length, WALL_HEIGHT, WALL_THICKNESS)
		var shape: CollisionShape3D = CollisionShape3D.new()
		shape.shape = box
		shape.position = side * (HALF_EXTENT + WALL_THICKNESS * 0.5) + Vector3.UP * WALL_HEIGHT * 0.5
		walls.add_child(shape)
	add_child(walls)
