class_name PineMesh
extends RefCounted
## Faceted low-poly pine crown: stacked, slightly twisted tiers with snow on the upper part of each
## tier, as vertex colours. Built once and shared by every tree, so a crown is one draw call.

const SIDES: int = 7
## Each tier: bottom radius, height, base height, twist (radians).
const TIERS: Array[Vector4] = [
	Vector4(1.55, 1.5, 0.0, 0.0),
	Vector4(1.2, 1.35, 0.85, 0.45),
	Vector4(0.85, 1.25, 1.65, 0.9),
	Vector4(0.5, 1.0, 2.35, 1.3),
]
## Share of a tier's height, from the top, covered in snow.
const SNOW_SHARE: float = 0.45
## Snow-line ring shrinks toward the apex by this much of the bottom radius.
const SNOW_RING_SCALE: float = 0.5
const JITTER: float = 0.08
const JITTER_SEED: int = 4242
const NEEDLE_COLOR: Color = Color(0.16, 0.3, 0.27)
const UNDERSIDE_COLOR: Color = Color(0.1, 0.17, 0.19)
const SNOW_COLOR: Color = Color(0.88, 0.92, 0.97)

static var _mesh: ArrayMesh


static func get_mesh() -> ArrayMesh:
	if _mesh == null:
		_mesh = _build()
	return _mesh


static func _build() -> ArrayMesh:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = JITTER_SEED
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier: Vector4 in TIERS:
		var radius: float = tier.x
		var height: float = tier.y
		var base: float = tier.z
		var twist: float = tier.w
		var snow_y: float = base + height * (1.0 - SNOW_SHARE)
		var apex: Vector3 = Vector3(0.0, base + height, 0.0)
		var bottom: Array[Vector3] = []
		var snow: Array[Vector3] = []
		for i: int in SIDES:
			var angle: float = TAU * i / SIDES + twist
			var r: float = radius * (1.0 + rng.randf_range(-JITTER, JITTER))
			bottom.append(Vector3(cos(angle) * r, base + rng.randf_range(-JITTER, JITTER), sin(angle) * r))
			snow.append(Vector3(cos(angle) * r * SNOW_RING_SCALE, snow_y, sin(angle) * r * SNOW_RING_SCALE))
		var center: Vector3 = Vector3(0.0, base + height * 0.15, 0.0)
		for i: int in SIDES:
			var j: int = (i + 1) % SIDES
			_triangle(tool, bottom[i], snow[j], snow[i], NEEDLE_COLOR)
			_triangle(tool, bottom[i], bottom[j], snow[j], NEEDLE_COLOR)
			_triangle(tool, snow[i], snow[j], apex, SNOW_COLOR)
			_triangle(tool, bottom[j], bottom[i], center, UNDERSIDE_COLOR)
	# Unindexed vertices, so generated normals are per face: the faceted look.
	tool.generate_normals()
	return tool.commit()


static func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	for point: Vector3 in [a, b, c]:
		tool.set_color(color)
		tool.add_vertex(point)
