class_name PathPlanner
extends RefCounted
## Worker navigation (Phase 8B): straight lines on the ground that detour around round obstacles
## (trees, rocks). Deterministic and physics-free, so the headless runner walks the same paths.
## shortcut: circles only, no navmesh; switch to NavigationServer3D when terrain gets walls,
## cliffs or water (Region 2).

## Extra clearance around an obstacle's radius (metres).
const MARGIN: float = 0.45
## How many nested detours a path may take.
const MAX_DEPTH: int = 4


## Waypoints from `from` to `to` (excluding `from`, ending at `to`). obstacles: Vector3(x, z, radius).
static func plan(from: Vector2, to: Vector2, obstacles: Array[Vector3], depth: int = 0) -> Array[Vector2]:
	var blocker: Vector3 = _first_blocker(from, to, obstacles)
	if depth >= MAX_DEPTH or blocker == Vector3.ZERO:
		return [to] as Array[Vector2]
	var center: Vector2 = Vector2(blocker.x, blocker.y)
	var direction: Vector2 = (to - from).normalized()
	var side: Vector2 = direction.orthogonal()
	# Go round on the side the path already leans to.
	if side.dot(center - from) > 0.0:
		side = -side
	var detour: Vector2 = center + side * (blocker.z + MARGIN * 1.5)
	var path: Array[Vector2] = plan(from, detour, obstacles, depth + 1)
	path.append_array(plan(detour, to, obstacles, depth + 1))
	return path


# Nearest obstacle the segment passes through (ends inside an obstacle do not count: the target may
# be the obstacle itself). Vector3.ZERO when the way is clear.
static func _first_blocker(from: Vector2, to: Vector2, obstacles: Array[Vector3]) -> Vector3:
	var best: Vector3 = Vector3.ZERO
	var best_along: float = INF
	for obstacle: Vector3 in obstacles:
		var center: Vector2 = Vector2(obstacle.x, obstacle.y)
		var reach: float = obstacle.z + MARGIN
		if center.distance_to(from) < reach or center.distance_to(to) < reach:
			continue
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(center, from, to)
		if closest.distance_to(center) < reach and from.distance_to(closest) < best_along:
			best = obstacle
			best_along = from.distance_to(closest)
	return best
