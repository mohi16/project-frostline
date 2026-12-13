class_name Terrain
extends Node3D
## 13B (docs/ART_DIRECTION.md): Region 1's terrain. Presentation only: no collision, no gameplay id;
## gameplay positions are read once at start (this node comes after World and Landmarks).
## - A snow relief on the ground mesh. Collision stays the flat ground box; the relief is zero within
##   reach of everything usable (nodes, plots, depot, survivors, caches, roads, the lake, the spawn
##   clearing) and melts flat in the shader where the ground thaws.
## - Hills beyond the walls, higher behind the scene; on the camera's side (+x, +z) they stay under
##   the line of sight from the play area.
## - Decoration and drifts as MultiMeshes, clustered by noise, with each area's own props.
## - Thawed grass just inside the frost line, rebuilt when the thawed circles change.

const WORLD: GDScript = preload("res://game/world/world.gd")
const LANDMARKS: GDScript = preload("res://presentation/vfx/landmarks.gd")
const PLAY_HALF: float = 45.0
## The ground mesh spans +-OUTER_HALF in CHUNK-sized pieces (culled one by one) of CELL-metre quads.
const OUTER_HALF: float = 80.0
const CHUNK: float = 32.0
const CELL: float = 1.0
const RELIEF_HEIGHT: float = 0.2
const RELIEF_FREQUENCY: float = 0.07
## Metres over which the relief rises again beyond a flat zone.
const FLAT_FALLOFF: float = 2.0
const HILL_HEIGHT: float = 9.0
const HILL_START: float = 46.0
const HILL_RAMP: float = 14.0
## Behind the scene (-x, -z, where the pass is) the hills grow this much taller.
const FAR_SIDE_BOOST: float = 1.5
## On the camera's side nothing beyond a wall rises above this share of its distance to the wall
## (the view ray from the play area climbs about 1 m per metre there).
const LINE_OF_SIGHT: float = 0.6
## ART_DIRECTION.md 6: decoration never within this of a gameplay object.
const DECOR_CLEARANCE: float = 0.9
## Decoration only where the relief mask is at least this (about 1.2 m clear of anything usable).
const DECOR_MASK: float = 0.6
const SEED: int = 1313
const BEYOND: String = "beyond"
## Clearance radii (metres) kept flat around gameplay objects, by group.
const CLEARANCE: Dictionary[StringName, float] = {
	&"gather_nodes": 1.8, &"construction_sites": 3.5, &"deposit_points": 2.5, &"heat_sources": 2.5,
	&"survivor_spots": 1.8, &"buried_caches": 2.2, &"respawn_points": 2.0,
}
const LANDMARK_CLEARANCE: float = 5.5
## Thawed grass: instances per metre of frost line, the band just inside it, the cap.
const GRASS_PER_METRE: float = 1.3
const GRASS_BAND: Vector2 = Vector2(0.4, 2.6)
const GRASS_MAX: int = 700
const GRASS_MODELS: Array[String] = ["Grass_2_A_Color1", "Grass_2_B_Color1", "Grass_2_C_Color1"]
const GRASS_CHECK_SECONDS: float = 1.0

## Ground node whose material (thaw_ground.gd feeds it) the chunks share; hidden, it keeps feeding.
@export var ground_path: NodePath = ^"../Ground/Mesh"

var _size: int = 0
var _heights: PackedFloat32Array = PackedFloat32Array()
var _mask: PackedFloat32Array = PackedFloat32Array()
## Positions (x/z) of everything usable, for the 0.9 m decoration clearance.
var _usable: PackedVector2Array = PackedVector2Array()
var _noise: FastNoiseLite
## "pack/model/variant/relief" -> [Transform3D, relief height] pairs, drawn as one MultiMesh each.
var _batches: Dictionary[String, Array] = {}
var _grass: Array[MultiMeshInstance3D] = []
var _grass_signature: String = ""
var _grass_timer: float = 0.0
## "pack/model" -> height of the model's top above its origin at scale 1.
var _tops: Dictionary[String, float] = {}


func _ready() -> void:
	_noise = FastNoiseLite.new()
	_noise.seed = SEED
	_noise.fractal_octaves = 3
	_build_mask()
	_build_heights()
	_build_ground()
	_build_decoration()
	_flush_batches()
	_build_grass_layers()


func _process(delta: float) -> void:
	_grass_timer -= delta
	if _grass_timer > 0.0:
		return
	_grass_timer = GRASS_CHECK_SECONDS
	_update_grass()


## The snow relief's height at a point before any thaw (0 on everything usable).
func height_at(x: float, z: float) -> float:
	var fx: float = clampf((x + OUTER_HALF) / CELL, 0.0, _size - 1.001)
	var fz: float = clampf((z + OUTER_HALF) / CELL, 0.0, _size - 1.001)
	var i: int = floori(fx)
	var j: int = floori(fz)
	var tx: float = fx - i
	var tz: float = fz - j
	return lerpf(lerpf(_h(i, j), _h(i + 1, j), tx), lerpf(_h(i, j + 1), _h(i + 1, j + 1), tx), tz)


## 0 where the relief is held flat (in reach of something usable), 1 in open snow.
func mask_at(x: float, z: float) -> float:
	var i: int = clampi(roundi((x + OUTER_HALF) / CELL), 0, _size - 1)
	var j: int = clampi(roundi((z + OUTER_HALF) / CELL), 0, _size - 1)
	return _mask[j * _size + i]


## Every decoration instance: "pack/model/variant/part" -> [[Transform3D, relief height], ...] (read-only;
## MultiMesh instance data cannot be read back without a renderer).
func decoration() -> Dictionary[String, Array]:
	return _batches


func _clear(at: Vector2, radius: float) -> bool:
	for usable: Vector2 in _usable:
		if at.distance_squared_to(usable) < radius * radius:
			return false
	return true


func _h(i: int, j: int) -> float:
	return _heights[j * _size + i]


# --- relief --------------------------------------------------------------------------------------

func _build_mask() -> void:
	_size = roundi(OUTER_HALF * 2.0 / CELL) + 1
	_mask.resize(_size * _size)
	_mask.fill(1.0)
	for group: StringName in CLEARANCE:
		for node: Node in get_tree().get_nodes_in_group(group):
			var at: Vector3 = (node as Node3D).global_position
			_usable.append(Vector2(at.x, at.z))
			_flatten(Vector2(at.x, at.z), CLEARANCE[group])
	for landmark_id: String in LANDMARKS.LANDMARKS:
		var at: Vector3 = LANDMARKS.LANDMARKS[landmark_id][0]
		_flatten(Vector2(at.x, at.z), LANDMARK_CLEARANCE)
	for node: Node in get_tree().root.find_children("*", "Node3D", true, false):
		if node is OldRoad:
			_flatten_road(node as OldRoad)
	_flatten(Vector2(WORLD.LAKE_CENTER.x, WORLD.LAKE_CENTER.z), WORLD.LAKE_RADIUS + 0.6)
	_flatten(Vector2.ZERO, WORLD.SPAWN_CLEAR_RADIUS)


func _flatten_road(road: OldRoad) -> void:
	var half_width: float = Sim.balance.road_width * 0.5 + 0.5
	for i: int in road.points.size() - 1:
		var from: Vector3 = road.to_global(road.points[i])
		var to: Vector3 = road.to_global(road.points[i + 1])
		var steps: int = ceili(from.distance_to(to) / 0.5)
		for s: int in steps + 1:
			var at: Vector3 = from.lerp(to, float(s) / steps)
			_flatten(Vector2(at.x, at.z), half_width)


func _flatten(center: Vector2, radius: float) -> void:
	var reach: float = radius + FLAT_FALLOFF
	var lo_i: int = maxi(0, floori((center.x - reach + OUTER_HALF) / CELL))
	var hi_i: int = mini(_size - 1, ceili((center.x + reach + OUTER_HALF) / CELL))
	var lo_j: int = maxi(0, floori((center.y - reach + OUTER_HALF) / CELL))
	var hi_j: int = mini(_size - 1, ceili((center.y + reach + OUTER_HALF) / CELL))
	for j: int in range(lo_j, hi_j + 1):
		for i: int in range(lo_i, hi_i + 1):
			var cell: Vector2 = Vector2(i * CELL - OUTER_HALF, j * CELL - OUTER_HALF)
			var keep: float = smoothstep(radius, reach, cell.distance_to(center))
			_mask[j * _size + i] = minf(_mask[j * _size + i], keep)


func _build_heights() -> void:
	_heights.resize(_size * _size)
	for j: int in _size:
		for i: int in _size:
			var x: float = i * CELL - OUTER_HALF
			var z: float = j * CELL - OUTER_HALF
			_heights[j * _size + i] = _relief(x, z) * _mask[j * _size + i] + _hill(x, z)


func _relief(x: float, z: float) -> float:
	_noise.frequency = RELIEF_FREQUENCY
	return RELIEF_HEIGHT * smoothstep(-0.15, 0.55, _noise.get_noise_2d(x, z))


func _hill(x: float, z: float) -> float:
	var out: float = maxf(absf(x), absf(z))
	var rise: float = smoothstep(HILL_START, HILL_START + HILL_RAMP, out)
	if rise <= 0.0:
		return 0.0
	_noise.frequency = 0.035
	var height: float = HILL_HEIGHT * rise * (0.55 + 0.45 * _noise.get_noise_2d(x + 500.0, z))
	if x < -PLAY_HALF or z < -PLAY_HALF:
		height *= FAR_SIDE_BOOST
	return minf(height, _sight_cap(x, z))


## The highest anything beyond a camera-side wall may reach without hiding the play area.
func _sight_cap(x: float, z: float) -> float:
	var beyond: float = maxf(x, z) - PLAY_HALF
	return INF if beyond <= 0.0 else beyond * LINE_OF_SIGHT


func _build_ground() -> void:
	var ground: MeshInstance3D = get_node(ground_path)
	var chunks: int = roundi(OUTER_HALF * 2.0 / CHUNK)
	var quads: int = roundi(CHUNK / CELL)
	for cz: int in chunks:
		for cx: int in chunks:
			var chunk: MeshInstance3D = MeshInstance3D.new()
			chunk.name = "Chunk_%d_%d" % [cx, cz]
			chunk.mesh = _chunk_mesh(cx * quads, cz * quads, quads)
			chunk.material_override = ground.material_override
			chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(chunk)
	ground.visible = false


func _chunk_mesh(i0: int, j0: int, quads: int) -> ArrayMesh:
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for j: int in range(j0, j0 + quads + 1):
		for i: int in range(i0, i0 + quads + 1):
			vertices.append(Vector3(i * CELL - OUTER_HALF, _h(i, j), j * CELL - OUTER_HALF))
			var dx: float = _h(mini(i + 1, _size - 1), j) - _h(maxi(i - 1, 0), j)
			var dz: float = _h(i, mini(j + 1, _size - 1)) - _h(i, maxi(j - 1, 0))
			normals.append(Vector3(-dx, 2.0 * CELL, -dz).normalized())
	var row: int = quads + 1
	for j: int in quads:
		for i: int in quads:
			var a: int = j * row + i
			indices.append_array([a, a + 1, a + row, a + 1, a + row + 1, a + row])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# --- decoration ----------------------------------------------------------------------------------

func _build_decoration() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	var cluster_noise: FastNoiseLite = FastNoiseLite.new()
	cluster_noise.seed = 13
	cluster_noise.frequency = 0.06
	for i: int in 1500:
		var at: Vector3 = Vector3(rng.randf_range(-PLAY_HALF + 1.0, PLAY_HALF - 1.0), 0.0, rng.randf_range(-PLAY_HALF + 1.0, PLAY_HALF - 1.0))
		var yaw: float = rng.randf_range(0.0, TAU)
		var roll: float = rng.randf()
		if mask_at(at.x, at.z) < DECOR_MASK:
			continue
		var cluster: float = cluster_noise.get_noise_2d(at.x, at.z)
		var area: String = _area(at)
		if area == "forest":
			cluster += 0.3
		if area == "outpost" and roll < 0.35:
			_decor("resource", ["Wood_Log_A", "Wood_Log_B"][rng.randi() % 2], at, yaw, rng.randf_range(0.5, 0.75), "bark")
		elif area == "station" and roll < 0.35:
			var debris: Array = [["hexagon", "barrel", 1.2], ["hexagon", "crate_B_big", 1.4], ["resource", "Stone_Chunks_Small", 0.8]][rng.randi() % 3]
			_decor(debris[0], debris[1], at, yaw, rng.randf_range(0.8, 1.1) * float(debris[2]), "building")
		elif area == "pass" and roll < 0.5:
			# Rock field: pebbles under 0.45 m, so they never read as a minable boulder (ART_DIRECTION.md 7).
			_decor("forest", ["Rock_3_A_Color1", "Rock_3_B_Color1", "Rock_3_C_Color1", "Rock_3_D_Color1"][rng.randi() % 4], at, yaw, rng.randf_range(0.25, 0.45), "building")
		elif cluster > 0.2:
			match rng.randi() % 7:
				6:
					# Saplings under 2 m never read as a choppable tree.
					_decor("halloween", "tree_pine_orange_small", at, yaw, rng.randf_range(0.3, 0.45), "pine")
				0, 1:
					_decor("halloween", ["tree_dead_small", "tree_dead_medium"][rng.randi() % 2], at, yaw, rng.randf_range(0.45, 0.7), "bark")
				2, 3:
					_decor("forest", ["Bush_1_B_Color1", "Bush_1_C_Color1"][rng.randi() % 2], at, yaw, rng.randf_range(0.5, 0.8), "shrub")
				_:
					_drift(at, yaw, rng.randf_range(0.7, 1.3), rng)
		elif cluster > -0.15 and rng.randf() < 0.45:
			if rng.randf() < 0.35:
				_decor("forest", "Grass_1_B_Color1", at, yaw, rng.randf_range(0.9, 1.4), "frozen_grass")
			elif rng.randf() < 0.6:
				_decor("forest", ["Rock_3_A_Color1", "Rock_3_B_Color1", "Rock_3_C_Color1", "Rock_3_D_Color1"][rng.randi() % 4], at, yaw, rng.randf_range(0.25, 0.45), "building")
			else:
				_drift(at, yaw, rng.randf_range(0.6, 1.1), rng)
	_build_lake_ridges(rng)
	_build_beyond_walls(rng)


## Which P3 area a point lies in ("" for the open camp land).
func _area(at: Vector3) -> String:
	if at.z < -20.0 and at.x > -22.0 and at.x < 12.0:
		return "forest"
	if at.distance_to(Vector3(34, 0, -15)) < 12.0:
		return "outpost"
	if at.distance_to(Vector3(35, 0, 30)) < 10.0:
		return "station"
	if at.x < -24.0 and at.z > -34.0 and at.z < 4.0:
		return "pass"
	return ""


## Drifts: rounded rocks flattened and fully snowed.
func _drift(at: Vector3, yaw: float, size: float, rng: RandomNumberGenerator) -> void:
	var model: String = ["Rock_3_A_Color1", "Rock_3_B_Color1", "Rock_3_C_Color1", "Rock_3_D_Color1"][rng.randi() % 4]
	_decor("forest", model, at, yaw, size, "drift", Vector3(1.0, 0.3, 1.0))


## Pressure ridges where the frozen lake meets the shore, clear of the fishing holes.
func _build_lake_ridges(rng: RandomNumberGenerator) -> void:
	for i: int in 12:
		var angle: float = rng.randf_range(0.0, TAU)
		var at: Vector3 = WORLD.LAKE_CENTER + Vector3(cos(angle), 0.0, sin(angle)) * (WORLD.LAKE_RADIUS + rng.randf_range(0.1, 0.6))
		if _clear(Vector2(at.x, at.z), 1.6):
			# Long low mounds along the shore (rounded rocks, fully snowed), not a ring of shards.
			_decor("forest", ["Rock_3_A_Color1", "Rock_3_B_Color1"][rng.randi() % 2], Vector3(at.x, 0.0, at.z), angle + PI * 0.5,
					rng.randf_range(0.5, 0.9), "drift", Vector3(rng.randf_range(1.4, 2.2), 0.22, 0.7))


## Pines and cliffs on the hills beyond the walls, never above the line of sight on the camera's side.
func _build_beyond_walls(rng: RandomNumberGenerator) -> void:
	for i: int in 420:
		var side: int = i % 4
		var along: float = rng.randf_range(-70.0, 70.0)
		var depth: float = rng.randf_range(PLAY_HALF + 1.5, 72.0)
		var at: Vector3 = Vector3(along, 0.0, depth * (1.0 if side == 0 else -1.0)) if side < 2 \
				else Vector3(depth * (1.0 if side == 2 else -1.0), 0.0, along)
		var ground: float = height_at(at.x, at.z)
		var pine: bool = rng.randf() < 0.8
		var pack: String = "halloween" if pine else "forest"
		var model: String = ["tree_pine_orange_small", "tree_pine_orange_medium", "tree_pine_orange_large"][rng.randi() % 3] if pine \
				else ["Rock_3_M_Color1", "Rock_3_Q_Color1"][rng.randi() % 2]
		var size: float = rng.randf_range(0.8, 1.25) if pine else rng.randf_range(1.0, 1.6)
		if ground + _top(pack, model) * size < _sight_cap(at.x, at.z):
			_decor(pack, model, at, rng.randf_range(0.0, TAU), size, "pine" if pine else "building", Vector3.ONE, BEYOND)


func _top(pack: String, model: String) -> float:
	var key: String = pack + "/" + model
	if not _tops.has(key):
		var mesh_and_offset: Array = KayKit.mesh_of(pack, model)
		_tops[key] = ((mesh_and_offset[1] as Transform3D) * (mesh_and_offset[0] as Mesh).get_aabb()).end.y
	return _tops[key]


## Queues one decoration instance on the relief (y = relief height, which it sinks with as it thaws).
## `part` keeps a model's instances in their own MultiMesh (BEYOND: outside the walls, no shadow).
func _decor(pack: String, model: String, at: Vector3, yaw: float, size: float, variant: String, stretch: Vector3 = Vector3.ONE, part: String = "") -> void:
	var relief: float = height_at(at.x, at.z)
	var key: String = "%s/%s/%s/%s" % [pack, model, variant, part]
	if not _batches.has(key):
		_batches[key] = []
	_batches[key].append([Transform3D(Basis(Vector3.UP, yaw).scaled(stretch * size), Vector3(at.x, relief, at.z)), relief])


func _flush_batches() -> void:
	var keys: Array[String] = Array(_batches.keys(), TYPE_STRING, &"", null)
	keys.sort()
	for key: String in keys:
		var parts: PackedStringArray = key.split("/")
		var mesh_and_offset: Array = KayKit.mesh_of(parts[0], parts[1])
		var offset: Transform3D = mesh_and_offset[1]
		var entries: Array = _batches[key]
		var multimesh: MultiMesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = true
		multimesh.mesh = mesh_and_offset[0]
		multimesh.instance_count = entries.size()
		for i: int in entries.size():
			multimesh.set_instance_transform(i, (entries[i][0] as Transform3D) * offset)
			multimesh.set_instance_custom_data(i, Color(float(entries[i][1]), 0.0, 0.0, 0.0))
		var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
		instance.name = "Decor_%s_%s" % [parts[1], parts[3]] if not parts[3].is_empty() else "Decor_" + parts[1]
		instance.multimesh = multimesh
		instance.material_override = KayKit.material(parts[0], parts[2], true)
		# Low props and everything beyond the walls cast no shadow: the moon's shadow pass covers about
		# 60 m whatever the view, so it would draw every pine out there (13B measurement).
		if parts[2] in ["drift", "frozen_grass", "shrub"] or parts[0] == "resource" or parts[3] == BEYOND:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)


# --- thawed grass --------------------------------------------------------------------------------

func _build_grass_layers() -> void:
	for model: String in GRASS_MODELS:
		var mesh_and_offset: Array = KayKit.mesh_of("forest", model)
		var multimesh: MultiMesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh_and_offset[0]
		multimesh.instance_count = GRASS_MAX
		multimesh.visible_instance_count = 0
		var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
		instance.name = "ThawedGrass_" + model
		instance.multimesh = multimesh
		instance.material_override = KayKit.material("forest", "thawed_grass")
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.set_meta(&"offset", mesh_and_offset[1])
		add_child(instance)
		_grass.append(instance)


## Grass in the band just inside the frost line (thickest there), only on thawed ground clear of
## anything usable. Rebuilt when the thawed circles change by half a metre or more.
func _update_grass() -> void:
	var circles: Array[Dictionary] = Sim.simulation.heat.get_thawed_circles()
	var signature: String = ""
	for circle: Dictionary in circles:
		signature += "%s:%d;" % [circle["center"], roundi(float(circle["radius"]) * 2.0)]
	if signature == _grass_signature:
		return
	_grass_signature = signature
	var placed: Array[Transform3D] = grass_transforms(circles)
	var counts: Array[int] = [0, 0, 0]
	for k: int in placed.size():
		var layer: int = k % _grass.size()
		var instance: MultiMeshInstance3D = _grass[layer]
		instance.multimesh.set_instance_transform(counts[layer], placed[k] * (instance.get_meta(&"offset") as Transform3D))
		counts[layer] += 1
	for layer: int in _grass.size():
		_grass[layer].multimesh.visible_instance_count = counts[layer]


## Where thawed grass grows for these circles (deterministic per circle).
func grass_transforms(circles: Array[Dictionary]) -> Array[Transform3D]:
	var placed: Array[Transform3D] = []
	for circle: Dictionary in circles:
		var center: Vector2 = circle["center"]
		var radius: float = circle["radius"]
		if radius <= GRASS_BAND.x:
			continue
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = hash(Vector2i(roundi(center.x * 10.0), roundi(center.y * 10.0)))
		var count: int = roundi(TAU * radius * GRASS_PER_METRE)
		for n: int in count:
			var angle: float = rng.randf_range(0.0, TAU)
			var depth: float = GRASS_BAND.x + absf(rng.randfn(0.0, GRASS_BAND.y * 0.5))
			var at: Vector2 = center + Vector2(cos(angle), sin(angle)) * maxf(radius - depth, 0.0)
			var size: float = rng.randf_range(0.7, 1.1)
			if placed.size() < GRASS_MAX * _grass.size() and _grows_grass(at, circles):
				placed.append(Transform3D(Basis(Vector3.UP, angle).scaled(Vector3.ONE * size), Vector3(at.x, 0.0, at.y)))
	return placed


func _grows_grass(at: Vector2, circles: Array[Dictionary]) -> bool:
	if absf(at.x) > PLAY_HALF - 0.5 or absf(at.y) > PLAY_HALF - 0.5 or not _clear(at, DECOR_CLEARANCE):
		return false
	# Thickest just inside the frost line: deep inside another circle, only now and then.
	var inside: float = -INF
	for circle: Dictionary in circles:
		inside = maxf(inside, float(circle["radius"]) - at.distance_to(circle["center"]))
	return inside > GRASS_BAND.x and (inside < GRASS_BAND.y * 1.5 or posmod(hash(Vector2i(roundi(at.x * 4.0), roundi(at.y * 4.0))), 5) == 0)
