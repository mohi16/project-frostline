extends Node3D
## Placeholder Region 1 layout: seeded scatter of trees and rocks plus invisible boundary walls.

const TREE_SCENE: PackedScene = preload("res://game/world/tree.tscn")
const ROCK_SCENE: PackedScene = preload("res://game/world/rock.tscn")
const LAYOUT_SEED: int = 1701
const TREE_COUNT: int = 60
const ROCK_COUNT: int = 25
## Half the side length of the playable square, metres.
const HALF_EXTENT: float = 45.0
## Keep the spawn area clear so the player never starts inside a prop.
const SPAWN_CLEAR_RADIUS: float = 6.0
const WALL_HEIGHT: float = 4.0
const WALL_THICKNESS: float = 1.0
const MIN_PROP_SCALE: float = 0.8
const MAX_PROP_SCALE: float = 1.3


func _ready() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED
	_scatter(TREE_SCENE, TREE_COUNT, rng)
	_scatter(ROCK_SCENE, ROCK_COUNT, rng)
	_build_walls()


func _scatter(scene: PackedScene, count: int, rng: RandomNumberGenerator) -> void:
	var placed: int = 0
	while placed < count:
		var pos: Vector3 = Vector3(rng.randf_range(-HALF_EXTENT, HALF_EXTENT), 0.0, rng.randf_range(-HALF_EXTENT, HALF_EXTENT))
		if pos.length() < SPAWN_CLEAR_RADIUS:
			continue
		var prop: Node3D = scene.instantiate()
		prop.position = pos
		prop.rotation.y = rng.randf_range(0.0, TAU)
		prop.scale = Vector3.ONE * rng.randf_range(MIN_PROP_SCALE, MAX_PROP_SCALE)
		add_child(prop)
		placed += 1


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
