extends Node3D
## What a worker carries, as a small stack on its back (one block per whole unit), and its status
## label. Read-only.

const SLOT_HEIGHT: float = 0.15
const BACK: Vector3 = Vector3(0.0, 0.9, -0.32)

@export var worker: Worker
@export var load_mesh: Mesh

var _blocks: Array[MeshInstance3D] = []


func _process(_delta: float) -> void:
	(worker.get_node("%Status") as Label3D).text = worker.status_text()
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
