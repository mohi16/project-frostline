extends Node3D
## What a worker carries (Character C: resource-shaped pieces on its back, LoadPieces), its status
## label, and (QOL-E) its job made visible. Character B: the shared figure animates by the worker's task:
## walking and running by its actual speed, the tool loop while working (rate matched to its
## strikes), sitting out a Cold Surge, picking up and unloading gestures, arms holding a load on the
## way to storage. The tool is in the hand while working and hangs on the back otherwise; breath
## clouds show on frozen ground. Read-only.

const WORKER_LABEL_DISTANCE: float = 10.0
## Bottom centre of the carried load behind the worker (the figure faces +Z).
const BACK: Vector3 = Vector3(0.0, 0.75, -0.3)
const FIGURE_HEIGHT: float = 1.6
const TOOL_CLIPS: Dictionary[String, StringName] = {"axe": &"Chopping", "pickaxe": &"Pickaxing", "rod": &"Fishing_Idle"}
const SHELTER_CLIP: StringName = &"Sit_Floor_Idle"
const COLLECT_CLIP: StringName = &"PickUp"
const UNLOAD_CLIP: StringName = &"Interact"
const HAULING: Array[Worker.Task] = [Worker.Task.TO_STORAGE, Worker.Task.UNLOAD]

@export var worker: Worker

var body: CharacterVisual
var _blocks: Array[MeshInstance3D] = []
var _tool: Node3D
var _stowed: Node3D
var _resource_id: String = ""
var _tool_kind: String = ""
var _last_task: Worker.Task = Worker.Task.IDLE


func _ready() -> void:
	# Character A: the shared survivor figure, jacket coloured by profession.
	body = CharacterVisual.new()
	body.name = "Body"
	body.variant = CharacterVisual.Variant.WORKER
	body.profession = worker.site.def.profession.id if worker.site != null else "settler"
	body.height = FIGURE_HEIGHT
	add_child(body)
	_tool_kind = worker.site.def.profession.tool_kind if worker.site != null else ""
	_tool = ToolModels.make(_tool_kind)
	body.attachment("RightHand").add_child(_tool)
	_stowed = ToolModels.make(_tool_kind)
	body.stow(_stowed)
	_resource_id = worker.site.def.profession.resource_id if worker.site != null else ""


func _process(_delta: float) -> void:
	var task: Worker.Task = worker.task
	var clip: StringName = TOOL_CLIPS.get(_tool_kind, &"")
	body.task = clip if task == Worker.Task.CHOP else (SHELTER_CLIP if task == Worker.Task.SHELTER else &"")
	body.task_rate = 1.0
	if task == Worker.Task.CHOP and CharacterVisual.STRIKES.has(clip):
		# One strike cycle of the clip per game strike (the tool's swing time over productivity).
		var productivity: float = Sim.simulation.workforce.productivity(worker.settler_id)
		var interval: float = HarvestComponent.tool_for(_tool_kind).swing_seconds / maxf(productivity, 0.01)
		body.task_rate = CharacterVisual.STRIKES[clip].y / interval
	if task != _last_task:
		if task == Worker.Task.COLLECT:
			body.play_once(COLLECT_CLIP)
		elif task == Worker.Task.UNLOAD:
			body.play_once(UNLOAD_CLIP)
	_last_task = task
	var ledger: ResourceLedger = Sim.simulation.ledger
	var carried: int = ledger.get_inventory_total(worker.inventory()) if ledger.has_inventory(worker.inventory()) else 0
	body.carrying = carried > 0 and task in HAULING
	_tool.visible = task == Worker.Task.CHOP
	_stowed.visible = not _tool.visible
	body.breath.intensity = BreathPuffs.intensity_for(not Sim.simulation.heat.is_point_thawed(Vector2(worker.global_position.x, worker.global_position.z)))
	var status: Label3D = worker.get_node("%Status")
	# QOL-D: worker text only near the player (FB-01); the worker overview comes in QOL-E.
	status.visible = NearLabel.player_within(worker, WORKER_LABEL_DISTANCE)
	if status.visible:
		status.text = worker.status_text()
	@warning_ignore("integer_division")
	var pieces: int = LoadPieces.pieces(carried / ResourceLedger.MILLI_PER_UNIT)
	while _blocks.size() < pieces:
		var piece: MeshInstance3D = LoadPieces.make(_resource_id)
		add_child(piece)
		piece.position = BACK + LoadPieces.slot(_blocks.size())
		_blocks.append(piece)
	while _blocks.size() > pieces:
		_blocks.pop_back().queue_free()
