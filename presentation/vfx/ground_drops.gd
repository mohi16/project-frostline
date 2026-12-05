class_name GroundDrops
extends Node3D
## Logs and fragments lying on the ground (gathering redesign). One piece per simulation drop at its
## position; logs lie along the fall line, fragments tumble out of the rock, fish flop out of the ice
## hole (Phase 8C). Read-only.

const GROUP: StringName = &"ground_drop_pieces"
const LOG_COLOR: Color = Color(0.5, 0.33, 0.19)
const LOG_END_COLOR: Color = Color(0.78, 0.62, 0.42)
const STONE_COLOR: Color = Color(0.55, 0.58, 0.62)
const FISH_COLOR: Color = Color(0.78, 0.6, 0.42)
const FISH_SIZE: Vector3 = Vector3(0.45, 0.1, 0.16)
const LOG_LENGTH: float = 0.9
const LOG_RADIUS: float = 0.14
const FRAGMENT_RADIUS: float = 0.22
const POP_SECONDS: float = 0.35
const DROP_HEIGHT: float = 0.6

var _pieces: Dictionary[String, Node3D] = {}
var _log_mesh: CylinderMesh
var _fragment_mesh: SphereMesh
var _fish_mesh: BoxMesh


func _ready() -> void:
	_log_mesh = CylinderMesh.new()
	_log_mesh.top_radius = LOG_RADIUS
	_log_mesh.bottom_radius = LOG_RADIUS
	_log_mesh.height = LOG_LENGTH
	_log_mesh.radial_segments = 6
	_log_mesh.rings = 1
	_log_mesh.material = _material(LOG_COLOR)
	_fragment_mesh = SphereMesh.new()
	_fragment_mesh.radius = FRAGMENT_RADIUS
	_fragment_mesh.height = FRAGMENT_RADIUS * 1.4
	_fragment_mesh.radial_segments = 5
	_fragment_mesh.rings = 2
	_fragment_mesh.material = _material(STONE_COLOR)
	_fish_mesh = BoxMesh.new()
	_fish_mesh.size = FISH_SIZE
	_fish_mesh.material = _material(FISH_COLOR)
	var harvesting: Harvesting = Sim.simulation.harvesting
	harvesting.drop_created.connect(_on_created.bind(true))
	harvesting.drop_emptied.connect(_on_emptied)
	for drop_id: String in harvesting.get_drops():
		_on_created(drop_id, false)


func _on_created(drop_id: String, animate: bool) -> void:
	var harvesting: Harvesting = Sim.simulation.harvesting
	var at: Vector2 = harvesting.get_drop_position(drop_id)
	var piece: MeshInstance3D = MeshInstance3D.new()
	var is_log: bool = harvesting.get_drop_resource(drop_id) == "wood"
	var is_fish: bool = harvesting.get_drop_resource(drop_id) == "food"
	piece.mesh = _log_mesh if is_log else (_fish_mesh if is_fish else _fragment_mesh)
	# Lying on the ground: no visible shadow, and each caster costs a draw call.
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.add_to_group(GROUP)
	add_child(piece)
	var rest: Vector3 = Vector3(at.x, LOG_RADIUS if is_log else FRAGMENT_RADIUS * 0.5, at.y)
	piece.global_position = rest
	piece.set_meta(&"drop_id", drop_id)
	if is_log:
		# Lying down, pointing along the line from the stump it fell from.
		var along: Vector2 = at - _nearest_stump(at)
		piece.rotation = Vector3(PI * 0.5, -along.angle() + PI * 0.5, 0.0) if along.length() > 0.0 else Vector3(PI * 0.5, 0.0, 0.0)
	else:
		piece.rotation.y = randf() * TAU
	_pieces[drop_id] = piece
	if animate:
		piece.global_position = rest + Vector3.UP * DROP_HEIGHT
		piece.scale = Vector3.ONE * 0.3
		var tween: Tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		tween.tween_property(piece, "global_position", rest, POP_SECONDS).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(piece, "scale", Vector3.ONE, POP_SECONDS).set_trans(Tween.TRANS_BACK)


func _on_emptied(drop_id: String) -> void:
	var piece: Node3D = _pieces.get(drop_id)
	_pieces.erase(drop_id)
	if piece != null:
		piece.queue_free()


func _nearest_stump(at: Vector2) -> Vector2:
	var best: Vector2 = at
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var tree: GatherNode = node
		var spot: Vector2 = Vector2(tree.global_position.x, tree.global_position.z)
		if tree.needs_tool() and not tree.def.drops_progressively and (best == at or spot.distance_to(at) < best.distance_to(at)):
			best = spot
	return best


static func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
