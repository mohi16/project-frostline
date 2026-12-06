class_name LoadPieces
extends RefCounted
## Character C: what a figure carries, as countable resource-shaped pieces on its back: a log for wood,
## a rough stone for stone, a small crate for food. One piece per UNITS_PER_PIECE units (rounded up),
## two columns rising up the pack, so a full 24-unit pack is 8 pieces and stays within about half the
## body's width outside the silhouette. Shared meshes; read-only.

const UNITS_PER_PIECE: int = 3
const COLUMN_OFFSET: float = 0.11
const ROW_HEIGHT: float = 0.12
const LOG_RADIUS: float = 0.055
const LOG_LENGTH: float = 0.2
const STONE_RADIUS: float = 0.085
const CRATE_SIZE: Vector3 = Vector3(0.18, 0.11, 0.15)
const LOG_COLOR: Color = Color(0.52, 0.34, 0.2)
const STONE_COLOR: Color = Color(0.56, 0.6, 0.64)
const CRATE_COLOR: Color = Color(0.72, 0.55, 0.33)

static var _meshes: Dictionary[String, Mesh] = {}


## Pieces shown for a carried amount in whole units.
static func pieces(units: int) -> int:
	return ceili(units / float(UNITS_PER_PIECE)) if units > 0 else 0


## Where piece number index rests, relative to the bottom centre of the load.
static func slot(index: int) -> Vector3:
	@warning_ignore("integer_division") # two pieces per row
	var row: int = index / 2
	return Vector3(COLUMN_OFFSET * (-1.0 if index % 2 == 0 else 1.0), ROW_HEIGHT * row, 0.0)


static func mesh(resource_id: String) -> Mesh:
	if _meshes.has(resource_id):
		return _meshes[resource_id]
	var made: PrimitiveMesh
	match resource_id:
		"wood":
			var log: CylinderMesh = CylinderMesh.new()
			log.top_radius = LOG_RADIUS
			log.bottom_radius = LOG_RADIUS
			log.height = LOG_LENGTH
			log.radial_segments = 6
			log.rings = 1
			made = log
		"stone":
			var stone: SphereMesh = SphereMesh.new()
			stone.radius = STONE_RADIUS
			stone.height = STONE_RADIUS * 1.5
			stone.radial_segments = 6
			stone.rings = 3
			made = stone
		_:
			var crate: BoxMesh = BoxMesh.new()
			crate.size = CRATE_SIZE
			made = crate
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = {"wood": LOG_COLOR, "stone": STONE_COLOR}.get(resource_id, CRATE_COLOR)
	material.roughness = 1.0
	made.material = material
	_meshes[resource_id] = made
	return made


## A piece node for a resource (logs lie across the back).
static func make(resource_id: String) -> MeshInstance3D:
	var piece: MeshInstance3D = MeshInstance3D.new()
	piece.mesh = mesh(resource_id)
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if resource_id == "wood":
		piece.rotation.z = PI * 0.5
	return piece
