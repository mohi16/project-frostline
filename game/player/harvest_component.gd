class_name HarvestComponent
extends Node
## The player's tool use (gathering redesign). Holding the tool input swings once per swing time at
## the nearest standing tree or rock in reach; a fresh press in the last timing window before the next
## swing is due lands a well-timed swing (more damage). Pressing earlier than the window in the same
## swing forfeits the bonus, so mashing gains nothing and relaxed holding loses nothing.
## Only asks the simulation to strike; resources come from the simulation, never from animation.

## A swing happened. target is null for a swing at nothing; landed = the simulation accepted the hit.
signal swung(target: GatherNode, tool: ToolDef, well_timed: bool, landed: bool)

const ACTOR: String = Simulation.PLAYER_INVENTORY
## A press this late after the swing became ready still counts as well-timed (seconds).
const LATE_GRACE_SECONDS: float = 0.08
const USE_LINGER_SECONDS: float = 1.0

## Nearest standing tool node in reach, or null.
var target: GatherNode = null
## Tool for the current (or last) target.
var tool: ToolDef = null
## 0..1 through the current swing; 1 = ready.
var progress: float = 1.0
## The input is inside the well-timed window right now.
var in_window: bool = false
## Swings the player has made (for the HUD prompt).
var swings: int = 0
## The tool is in use (held, pressed, or a swing within the last USE_LINGER_SECONDS): automatic
## foraging waits, so chopping beside a bush never fills the pack with food.
var using_tool: bool = false

var _since_swing: float = INF
var _queued_well_timed: bool = false
var _pressed_early: bool = false

@onready var _body: Node3D = get_parent()


func _physics_process(delta: float) -> void:
	step(delta, ActionInput.is_tool_held(), ActionInput.is_tool_just_pressed())


## One frame of tool use with the given input state. The game feeds it the real input; scripted
## players (headless runner, future workers) call it directly with the same rules.
func step(delta: float, held: bool, just_pressed: bool) -> void:
	_since_swing += delta
	using_tool = held or just_pressed or _since_swing < USE_LINGER_SECONDS
	target = _find_target()
	if target != null:
		tool = tool_for(target.def.harvest_tool)
	if tool == null:
		return
	var swing: float = tool.swing_seconds
	var window_start: float = swing - tool.timing_window_seconds
	var ready: bool = _since_swing >= swing
	progress = clampf(_since_swing / swing, 0.0, 1.0)
	in_window = not ready and _since_swing >= window_start
	if just_pressed and not ready:
		if in_window:
			_queued_well_timed = true
		else:
			_pressed_early = true
	if ready and _since_swing > swing + LATE_GRACE_SECONDS and not held:
		# Idle after the swing came round: an early press no longer counts against the next one.
		_pressed_early = false
		_queued_well_timed = false
	if not ready or target == null:
		return
	if _queued_well_timed or just_pressed or held:
		var late_press: bool = just_pressed and _since_swing <= swing + LATE_GRACE_SECONDS
		_swing(not _pressed_early and (_queued_well_timed or late_press))


## The player's tool of a kind ("axe", "pickaxe"): an upgrade made at the workshop (P5), else the
## starting tool; null if none.
static func tool_for(kind: String) -> ToolDef:
	var upgraded: ToolDef = Sim.simulation.equipment.tool_for(kind)
	if upgraded != null:
		return upgraded
	for entry: Variant in Sim.balance.starting_tools:
		var candidate: ToolDef = entry
		if candidate.kind == kind:
			return candidate
	return null


func _swing(well_timed: bool) -> void:
	_since_swing = 0.0
	_queued_well_timed = false
	_pressed_early = false
	swings += 1
	var result: Dictionary = Sim.simulation.harvesting.strike(ACTOR, target.node_id, tool, well_timed)
	swung.emit(target, tool, well_timed, result["ok"])


func _find_target() -> GatherNode:
	var reach: float = Sim.balance.gather_range
	# While chopping, keep the current node so a neighbour never steals the swing; once idle the
	# nearest node is the target again.
	if using_tool and target != null and target.is_standing() and _flat_distance(target) <= reach:
		return target
	var best: GatherNode = null
	var best_distance: float = INF
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var candidate: GatherNode = node
		if not candidate.needs_tool() or not candidate.is_standing() or tool_for(candidate.def.harvest_tool) == null:
			continue
		var distance: float = _flat_distance(candidate)
		if distance <= reach and distance < best_distance:
			best = candidate
			best_distance = distance
	return best


func _flat_distance(node: Node3D) -> float:
	return Vector2(node.global_position.x - _body.global_position.x, node.global_position.z - _body.global_position.z).length()
