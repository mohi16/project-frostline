class_name Harvesting
extends RefCounted
## Tool harvesting (gathering redesign): the only way trees and rocks yield resources. An actor (the
## player now, workers later) sends strike commands; this checks the tool, the node and the actor's
## swing cooldown, applies the damage to the node, and turns every piece that breaks off into a ground
## drop. A ground drop is a ledger inventory created by production at that moment, so conservation
## holds and nothing depends on animations: visuals only show what already happened.
##
## Drop rule: a drop stays where it landed until collected (no decay), and is saved.

signal struck(actor_id: String, node_id: String, damage: float, well_timed: bool)
## A tree fell or a rock was smashed: nothing left until it has regrown.
signal node_broken(node_id: String)
signal drop_created(drop_id: String)
signal drop_emptied(drop_id: String)

## One sim tick of slack on the swing cooldown: input timing and the 10 Hz tick never align exactly.
const COOLDOWN_TOLERANCE_TICKS: int = 1
const DROP_PREFIX: String = "drop_"
## Spreads successive pieces around a node (golden angle, radians), deterministic.
const SPREAD_ANGLE: float = 2.399963
## Logs of a felled tree lie along its fall line: the first at this share of drop_spread from the
## stump, each next one a further LOG_STEP share out.
const LOG_START: float = 0.7
const LOG_STEP: float = 0.55

var _ledger: ResourceLedger
var _nodes: ResourceNodes
var _hz: int
var _spread: float
var _tick: int = 0
var _next_drop: int = 0
## actor id -> earliest tick of its next accepted strike
var _ready_tick: Dictionary[String, int] = {}
## drop id -> {"resource": String, "position": Vector2, "actor": String (who made it; "" if nobody)}
var _drops: Dictionary[String, Dictionary] = {}
## node id -> direction its last fall went (trees), for logs and visuals
var _fall_dirs: Dictionary[String, Vector2] = {}


func _init(ledger: ResourceLedger, nodes: ResourceNodes, balance: Balance) -> void:
	_ledger = ledger
	_nodes = nodes
	_hz = balance.sim_tick_rate_hz
	_spread = balance.drop_spread


## A swing that lands on a node. well_timed (decided by the actor's input) multiplies the damage by the
## tool's timing multiplier. speed scales the actor's swing rate (workers' productivity; the player
## swings at 1.0). Returns {"ok": bool, "reason": String, "damage": float, "drops": Array}.
func strike(actor_id: String, node_id: String, tool: ToolDef, well_timed: bool, speed: float = 1.0) -> Dictionary:
	if not _nodes.has_id(node_id):
		return _rejected("unknown_node")
	var def: GatherNodeDef = _nodes.get_def(node_id)
	if def.harvest_tool.is_empty() or def.harvest_tool != tool.kind:
		return _rejected("wrong_tool")
	if not _nodes.is_standing(node_id):
		return _rejected("broken")
	if _tick < _ready_tick.get(actor_id, 0) - COOLDOWN_TOLERANCE_TICKS:
		return _rejected("cooldown")
	if speed <= 0.0:
		return _rejected("stopped")
	_ready_tick[actor_id] = _tick + roundi(tool.swing_seconds / speed * _hz)
	var damage: float = tool.damage * (tool.timing_damage_multiplier if well_timed else 1.0)
	var drops: Array[String] = []
	var pieces: Array[int] = _nodes.take_damage(node_id, damage)
	var center: Vector2 = _nodes.get_position(node_id)
	if not def.drops_progressively and not pieces.is_empty():
		_fall_dirs[node_id] = Vector2.from_angle(_next_drop * SPREAD_ANGLE)
	for i: int in pieces.size():
		var amount: int = roundi(pieces[i] * tool.yield_multiplier)
		if amount <= 0:
			continue
		var position: Vector2 = center + Vector2.from_angle(_next_drop * SPREAD_ANGLE) * _spread
		if not def.drops_progressively:
			position = center + _fall_dirs[node_id] * _spread * (LOG_START + LOG_STEP * i)
		drops.append(_spawn_drop(def.resource_id, amount, position, actor_id))
	struck.emit(actor_id, node_id, damage, well_timed)
	if not _nodes.is_standing(node_id):
		node_broken.emit(node_id)
	return {"ok": true, "reason": "", "damage": damage, "drops": drops}


## Places a drop that no strike made (storm-felled logs at a new game's start). Production, like any
## piece that breaks off.
func place_drop(resource_id: String, amount: int, position: Vector2) -> String:
	return _spawn_drop(resource_id, amount, position)


## QOL-C: moves amount of a resource from an inventory onto the ground at position as a drop anyone
## can pick up again (a transfer, never production or loss). Returns the drop id, or "" if nothing
## moved.
func drop_from(inventory_id: String, resource_id: String, amount: int, position: Vector2) -> String:
	var moving: int = mini(amount, _ledger.get_amount(inventory_id, resource_id))
	if moving <= 0:
		return ""
	var drop_id: String = DROP_PREFIX + str(_next_drop)
	_next_drop += 1
	_ledger.add_inventory(drop_id, {resource_id: moving} as Dictionary[String, int])
	if not _ledger.transfer(inventory_id, drop_id, resource_id, moving).ok:
		_ledger.remove_inventory(drop_id)
		return ""
	_drops[drop_id] = {"resource": resource_id, "position": position, "actor": ""}
	drop_created.emit(drop_id)
	return drop_id


## Ground direction (unit) the node last fell in, or zero if it never fell.
func get_fall_direction(node_id: String) -> Vector2:
	return _fall_dirs.get(node_id, Vector2.ZERO)


## Seconds until the actor's next strike is accepted (0 = now).
func seconds_until_ready(actor_id: String) -> float:
	return maxf(_ready_tick.get(actor_id, 0) - _tick, 0) / float(_hz)


## Moves up to amount from a drop into an inventory (a transfer, never production).
func collect(drop_id: String, inventory_id: String, amount: int) -> TransactionResult:
	if not _drops.has(drop_id):
		return TransactionResult.rejection(amount, "unknown_drop")
	var result: TransactionResult = _ledger.transfer(drop_id, inventory_id, _drops[drop_id]["resource"], amount)
	if _ledger.get_inventory_total(drop_id) == 0:
		_ledger.remove_inventory(drop_id)
		_drops.erase(drop_id)
		drop_emptied.emit(drop_id)
	return result


## Drops on the ground, sorted.
func get_drops() -> Array[String]:
	var ids: Array[String] = Array(_drops.keys(), TYPE_STRING, &"", null)
	ids.sort()
	return ids


func get_drop_resource(drop_id: String) -> String:
	return _drops[drop_id]["resource"] if _drops.has(drop_id) else ""


## Who struck the blow that made the drop ("" for placed drops). Workers collect only their own.
func get_drop_actor(drop_id: String) -> String:
	return _drops[drop_id]["actor"] if _drops.has(drop_id) else ""


func get_drop_position(drop_id: String) -> Vector2:
	return _drops[drop_id]["position"] if _drops.has(drop_id) else Vector2.ZERO


func get_drop_amount(drop_id: String) -> int:
	return _ledger.get_amount(drop_id, get_drop_resource(drop_id))


func tick() -> void:
	_tick += 1


func to_save_data() -> Dictionary:
	var drops: Dictionary = {}
	for drop_id: String in _drops:
		var position: Vector2 = _drops[drop_id]["position"]
		drops[drop_id] = {"resource": _drops[drop_id]["resource"], "x": position.x, "y": position.y, "actor": _drops[drop_id]["actor"]}
	var falls: Dictionary = {}
	for node_id: String in _fall_dirs:
		falls[node_id] = [_fall_dirs[node_id].x, _fall_dirs[node_id].y]
	return {"tick": _tick, "next_drop": _next_drop, "ready_tick": _ready_tick.duplicate(), "drops": drops, "falls": falls}


## Drop amounts are restored by the ledger. SaveFormat.validate checks the data first (Phase 10).
func load_save_data(data: Dictionary) -> void:
	_tick = int(data.get("tick", 0))
	_next_drop = int(data.get("next_drop", 0))
	_ready_tick.clear()
	var saved_ready: Dictionary = data.get("ready_tick", {})
	for actor_id: String in saved_ready:
		_ready_tick[actor_id] = int(saved_ready[actor_id])
	_fall_dirs.clear()
	var falls: Dictionary = data.get("falls", {})
	for node_id: String in falls:
		_fall_dirs[node_id] = Vector2(float(falls[node_id][0]), float(falls[node_id][1]))
	_drops.clear()
	var drops: Dictionary = data.get("drops", {})
	for drop_id: String in drops:
		var entry: Dictionary = drops[drop_id]
		_drops[drop_id] = {"resource": str(entry["resource"]), "position": Vector2(float(entry["x"]), float(entry["y"])), "actor": str(entry.get("actor", ""))}


func _spawn_drop(resource_id: String, amount: int, position: Vector2, actor_id: String = "") -> String:
	var drop_id: String = DROP_PREFIX + str(_next_drop)
	_next_drop += 1
	var caps: Dictionary[String, int] = {resource_id: amount}
	_ledger.add_inventory(drop_id, caps)
	_ledger.produce(drop_id, resource_id, amount)
	_drops[drop_id] = {"resource": resource_id, "position": position, "actor": actor_id}
	drop_created.emit(drop_id)
	return drop_id


static func _rejected(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "damage": 0.0, "drops": [] as Array[String]}
