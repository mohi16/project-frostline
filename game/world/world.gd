extends Node3D
## Placeholder Region 1 layout: guaranteed props near the campsite, a seeded scatter, boundary walls.
## Prop ids come from spawn order, which the fixed seed keeps stable.

const TREE_SCENE: PackedScene = preload("res://game/world/tree.tscn")
const ROCK_SCENE: PackedScene = preload("res://game/world/rock.tscn")
const BUSH_SCENE: PackedScene = preload("res://game/world/forage_bush.tscn")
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
	_build_walls()


func _scatter(scene: PackedScene, count: int, rng: RandomNumberGenerator) -> void:
	var placed: int = 0
	while placed < count:
		var pos: Vector3 = Vector3(rng.randf_range(-HALF_EXTENT, HALF_EXTENT), 0.0, rng.randf_range(-HALF_EXTENT, HALF_EXTENT))
		if pos.length() < SPAWN_CLEAR_RADIUS:
			continue
		_spawn(scene, pos, rng.randf_range(0.0, TAU), rng.randf_range(MIN_PROP_SCALE, MAX_PROP_SCALE))
		placed += 1


func _spawn(scene: PackedScene, pos: Vector3, yaw: float, prop_scale: float) -> void:
	var prop: GatherNode = scene.instantiate()
	prop.node_id = "%s_%03d" % [prop.def.id, _next_id]
	_next_id += 1
	prop.position = pos
	prop.rotation.y = yaw
	prop.scale = Vector3.ONE * prop_scale
	add_child(prop)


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
