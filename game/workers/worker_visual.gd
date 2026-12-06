extends Node3D
## What a worker carries, as a small stack on its back (one block per whole unit), its status label,
## and (QOL-E) its job made visible: the profession's tool in hand, swung while working, and a small
## bob while walking. Read-only.

const SLOT_HEIGHT: float = 0.15
const WORKER_LABEL_DISTANCE: float = 10.0
const BACK: Vector3 = Vector3(0.0, 0.9, -0.32)
const HAND: Vector3 = Vector3(0.38, 0.95, 0.1)
const SWING_SPEED: float = 9.0
const SWING_ANGLE: float = 0.9
const BOB_SPEED: float = 11.0
const BOB_HEIGHT: float = 0.05
const HANDLE_COLOR: Color = Color(0.45, 0.3, 0.18)
const HEAD_COLOR: Color = Color(0.6, 0.63, 0.68)
const FIGURE_HEIGHT: float = 1.6

@export var worker: Worker
@export var load_mesh: Mesh

var _blocks: Array[MeshInstance3D] = []
var _tool: Node3D
var _time: float = 0.0
var _last_position: Vector3 = Vector3.INF


func _ready() -> void:
	# Character A: the shared survivor figure, jacket coloured by profession.
	var body: CharacterVisual = CharacterVisual.new()
	body.name = "Body"
	body.variant = CharacterVisual.Variant.WORKER
	body.profession = worker.site.def.profession.id if worker.site != null else "settler"
	body.height = FIGURE_HEIGHT
	add_child(body)
	_tool = Node3D.new()
	_tool.position = HAND
	add_child(_tool)
	var rod: bool = worker.site != null and worker.site.def.profession.tool_kind == "rod"
	_part(Vector3(0.04, 0.04, 1.1 if rod else 0.6), Vector3(0, 0, -0.3), HANDLE_COLOR)
	if not rod:
		_part(Vector3(0.05, 0.18, 0.12), Vector3(0, 0.05, -0.58), HEAD_COLOR)


func _part(size: Vector3, at: Vector3, color: Color) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tool.add_child(part)


func _process(delta: float) -> void:
	_time += delta
	var working: bool = worker.task == Worker.Task.CHOP
	_tool.rotation.x = -SWING_ANGLE * (0.5 + 0.5 * sin(_time * SWING_SPEED)) if working else 0.0
	var moved: bool = _last_position != Vector3.INF and _last_position.distance_to(worker.global_position) > 0.0005
	position.y = absf(sin(_time * BOB_SPEED)) * BOB_HEIGHT if moved else 0.0
	_last_position = worker.global_position
	var status: Label3D = worker.get_node("%Status")
	# QOL-D: worker text only near the player (FB-01); the worker overview comes in QOL-E.
	status.visible = NearLabel.player_within(worker, WORKER_LABEL_DISTANCE)
	if status.visible:
		status.text = worker.status_text()
	var ledger: ResourceLedger = Sim.simulation.ledger
	var units: int = floori(ledger.get_inventory_total(worker.inventory()) / float(ResourceLedger.MILLI_PER_UNIT)) if ledger.has_inventory(worker.inventory()) else 0
	while _blocks.size() < units:
		var block: MeshInstance3D = MeshInstance3D.new()
		block.mesh = load_mesh
		block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(block)
		block.position = BACK + Vector3.UP * SLOT_HEIGHT * _blocks.size()
		_blocks.append(block)
	while _blocks.size() > units:
		_blocks.pop_back().queue_free()
