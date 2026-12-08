extends GutTest
## 13B terrain (presentation only): no collision and no gameplay id; the snow relief is flat on
## everything usable and stays low in the play area; nothing beyond the camera-side walls rises into
## the view; decoration keeps clear of usable things; thawed grass grows only inside the frost line.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const WORLD: GDScript = preload("res://game/world/world.gd")
const GAMEPLAY_GROUPS: Array[StringName] = [&"gather_nodes", &"construction_sites", &"deposit_points", &"heat_sources",
	&"survivor_spots", &"buried_caches", &"respawn_points"]
const DECOR_CLEARANCE: float = Terrain.DECOR_CLEARANCE

var _main: Node3D
var _terrain: Terrain


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	_terrain = _main.get_node("Terrain")
	await wait_physics_frames(2)


func test_terrain_has_no_collision_and_no_gameplay_role() -> void:
	assert_eq(_terrain.find_children("*", "CollisionObject3D", true, false).size(), 0, "no bodies or areas")
	assert_eq(_terrain.find_children("*", "CollisionShape3D", true, false).size(), 0, "no shapes")
	for group: StringName in GAMEPLAY_GROUPS:
		for node: Node in get_tree().get_nodes_in_group(group):
			assert_false(_terrain.is_ancestor_of(node), "%s is not in %s" % [node.name, group])
	assert_not_null(_main.get_node("Ground/CollisionShape3D"), "the flat ground collision is unchanged")


func test_relief_is_flat_on_everything_usable() -> void:
	for group: StringName in GAMEPLAY_GROUPS:
		for node: Node in get_tree().get_nodes_in_group(group):
			var at: Vector3 = (node as Node3D).global_position
			assert_almost_eq(_terrain.height_at(at.x, at.z), 0.0, 0.001, "flat at %s" % node.name)
	assert_almost_eq(_terrain.height_at(0.0, 0.0), 0.0, 0.001, "flat in the spawn clearing")
	assert_almost_eq(_terrain.height_at(WORLD.LAKE_CENTER.x, WORLD.LAKE_CENTER.z), 0.0, 0.001, "flat on the lake")
	var road: OldRoad = _main.get_node("OldRoad")
	for point: Vector3 in road.points:
		var at: Vector3 = road.to_global(point)
		assert_almost_eq(_terrain.height_at(at.x, at.z), 0.0, 0.001, "flat on the old road")


func test_relief_is_low_in_the_play_area_and_present() -> void:
	var highest: float = 0.0
	for z: int in range(-44, 45, 2):
		for x: int in range(-44, 45, 2):
			highest = maxf(highest, _terrain.height_at(x, z))
	assert_lte(highest, Terrain.RELIEF_HEIGHT + 0.001, "the relief stays a gentle snow cover")
	assert_gt(highest, Terrain.RELIEF_HEIGHT * 0.5, "there is a relief")


func test_nothing_beyond_the_camera_side_walls_blocks_the_view() -> void:
	for x: int in range(46, 80, 2):
		for z: int in range(-80, 80, 4):
			# A view ray from the play area reaches (x, z) beyond the farther wall: max(x, z) - PLAY_HALF.
			var cap: float = (maxf(x, z) - Terrain.PLAY_HALF) * Terrain.LINE_OF_SIGHT + Terrain.RELIEF_HEIGHT + 0.01
			assert_lte(_terrain.height_at(x, z), cap, "hill at %d, %d" % [x, z])
			assert_lte(_terrain.height_at(z, x), cap, "hill at %d, %d" % [z, x])
	assert_gt(_terrain.height_at(-70.0, 0.0), 3.0, "hills rise behind the scene")
	var decoration: Dictionary[String, Array] = _terrain.decoration()
	var beyond_walls: int = 0
	for key: String in decoration:
		var parts: PackedStringArray = key.split("/")
		var mesh_and_offset: Array = KayKit.mesh_of(parts[0], parts[1])
		var model_box: AABB = (mesh_and_offset[1] as Transform3D) * (mesh_and_offset[0] as Mesh).get_aabb()
		for entry: Array in decoration[key]:
			var placed: Transform3D = entry[0]
			if absf(placed.origin.x) > Terrain.PLAY_HALF or absf(placed.origin.z) > Terrain.PLAY_HALF:
				beyond_walls += 1
			var beyond: float = maxf(placed.origin.x, placed.origin.z) - Terrain.PLAY_HALF
			if beyond > 0.0:
				assert_lte((placed * model_box).end.y, beyond * Terrain.LINE_OF_SIGHT + 0.05, "%s at %s stays under the line of sight" % [key, placed.origin])
	assert_gt(beyond_walls, 100, "pines and cliffs beyond the walls")


func test_decoration_keeps_clear_of_gameplay_objects() -> void:
	var blocked: Array[Vector3] = []
	for group: StringName in GAMEPLAY_GROUPS:
		for node: Node in get_tree().get_nodes_in_group(group):
			blocked.append((node as Node3D).global_position)
	var checked: int = 0
	var decoration: Dictionary[String, Array] = _terrain.decoration()
	for key: String in decoration:
		for entry: Array in decoration[key]:
			var at: Vector3 = (entry[0] as Transform3D).origin
			if absf(at.x) > Terrain.PLAY_HALF or absf(at.z) > Terrain.PLAY_HALF:
				continue
			checked += 1
			for object: Vector3 in blocked:
				assert_gt(Vector2(at.x - object.x, at.z - object.z).length(), DECOR_CLEARANCE, "%s at %s near %s" % [key, at, object])
	assert_gt(checked, 200, "the play area is decorated")


func test_thawed_grass_grows_only_inside_the_frost_line() -> void:
	var circles: Array[Dictionary] = [{"center": Vector2(10, -10), "radius": 6.0}, {"center": Vector2(-20, 20), "radius": 4.0}]
	var grass: Array[Transform3D] = _terrain.grass_transforms(circles)
	assert_gt(grass.size(), 20, "grass along the edge")
	var near_edge: int = 0
	for placed: Transform3D in grass:
		var inside: float = -INF
		for circle: Dictionary in circles:
			inside = maxf(inside, float(circle["radius"]) - Vector2(placed.origin.x, placed.origin.z).distance_to(circle["center"]))
		assert_gt(inside, 0.0, "grass at %s is on thawed ground" % placed.origin)
		if inside < Terrain.GRASS_BAND.y * 1.5:
			near_edge += 1
	assert_gt(near_edge, grass.size() / 2, "thickest just inside the frost line")
	assert_eq(_terrain.grass_transforms([] as Array[Dictionary]).size(), 0, "no thawed ground, no grass")
