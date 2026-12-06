class_name ResourceNodes
extends RefCounted
## Gatherable world nodes: how much each holds, how it regrows, and (for tool-harvested nodes) how
## much damage it has taken. Milli-units. Node contents are not stock: gathering and breaking off
## pieces are production.
##
## Automatic nodes (forage) are gathered with gather(). Tool nodes (trees, rocks) only lose amount
## through take_damage(), called by Harvesting. A full node is drop_count pieces; each piece takes
## durability / drop_count damage. Rocks crack off one piece per stage; trees fall once the damage
## for every piece they hold is reached and drop them all. Once empty the node is a stump/rubble
## until one piece has regrown; a partly regrown node holds (and takes damage for) fewer pieces, so
## yield per swing stays the same.

## Emitted when a node's whole-unit amount changes (not on every fractional regrowth tick).
signal node_changed(node_id: String, remaining: int)
## A broken tool node has regrown to full and can be harvested again.
signal node_restored(node_id: String)

## Guards float comparisons of accumulated damage against stage thresholds.
const DAMAGE_EPSILON: float = 0.0001

var _ticks_per_minute: int
var _defs: Dictionary[String, GatherNodeDef] = {}
var _positions: Dictionary[String, Vector2] = {}
var _remaining: Dictionary[String, int] = {}
var _regen_remainder: Dictionary[String, int] = {}
var _damage: Dictionary[String, float] = {}
var _broken: Dictionary[String, bool] = {}
var _sorted_ids: Array[String] = []


func _init(tick_rate_hz: int) -> void:
	_ticks_per_minute = tick_rate_hz * 60


## Registers a full node at a ground position. Returns false if the id is already taken.
func add_node(node_id: String, def: GatherNodeDef, position: Vector2 = Vector2.ZERO) -> bool:
	if _defs.has(node_id):
		push_error("Resource node id already registered: " + node_id)
		return false
	_defs[node_id] = def
	_positions[node_id] = position
	_remaining[node_id] = def.capacity_milli
	_regen_remainder[node_id] = 0
	_damage[node_id] = 0.0
	_broken[node_id] = false
	_sorted_ids.append(node_id)
	_sorted_ids.sort()
	return true


func has_id(node_id: String) -> bool:
	return _defs.has(node_id)


func get_def(node_id: String) -> GatherNodeDef:
	return _defs.get(node_id)


func get_position(node_id: String) -> Vector2:
	return _positions.get(node_id, Vector2.ZERO)


func get_remaining(node_id: String) -> int:
	return _remaining.get(node_id, 0)


## Progress toward the next break (a rock's next fragment, a tree's fall), 0..1; 0 for automatic nodes.
func get_damage_ratio(node_id: String) -> float:
	var def: GatherNodeDef = _defs.get(node_id)
	if def == null or def.durability <= 0.0 or not is_standing(node_id):
		return 0.0
	return clampf(_damage[node_id] / _break_threshold(node_id), 0.0, 1.0)


## A tool node that can be struck: not broken (a stump or rubble regrowing).
func is_standing(node_id: String) -> bool:
	return _defs.has(node_id) and not _broken[node_id] and _remaining[node_id] > 0


## Takes one cycle's yield (at most limit, if limit >= 0) from an automatic node into an inventory.
## Only the accepted part leaves the node. Tool nodes refuse: they only break through Harvesting.
func gather(node_id: String, ledger: ResourceLedger, inventory_id: String, limit: int = -1) -> TransactionResult:
	if not _defs.has(node_id):
		return TransactionResult.rejection(0, "unknown_node")
	var def: GatherNodeDef = _defs[node_id]
	if not def.harvest_tool.is_empty():
		return TransactionResult.rejection(def.yield_per_cycle_milli, "needs_tool")
	var amount: int = mini(def.yield_per_cycle_milli, _remaining[node_id])
	if limit >= 0:
		amount = mini(amount, limit)
	if amount <= 0:
		return TransactionResult.rejection(def.yield_per_cycle_milli, "depleted" if _remaining[node_id] == 0 else "limited")
	var result: TransactionResult = ledger.produce(inventory_id, def.resource_id, amount)
	if result.ok:
		_set_remaining(node_id, _remaining[node_id] - result.accepted)
	return result


## Applies damage to a standing tool node. Returns the amounts (milli-units) of the pieces that broke
## off; the caller (Harvesting) turns them into ground drops, nothing is produced here.
func take_damage(node_id: String, amount: float) -> Array[int]:
	var pieces: Array[int] = []
	if not is_standing(node_id) or amount <= 0.0:
		return pieces
	var def: GatherNodeDef = _defs[node_id]
	_damage[node_id] += amount
	while _remaining[node_id] - _sum(pieces) > 0 and _damage[node_id] >= _break_threshold(node_id, _sum(pieces)) - DAMAGE_EPSILON:
		var left: int = _remaining[node_id] - _sum(pieces)
		_damage[node_id] = maxf(_damage[node_id] - _break_threshold(node_id, _sum(pieces)), 0.0)
		if def.drops_progressively:
			pieces.append(_next_piece(def, left))
		else:
			# The tree falls: every piece it holds at once.
			while left > 0:
				var piece: int = _next_piece(def, left)
				pieces.append(piece)
				left -= piece
	if not pieces.is_empty():
		_set_remaining(node_id, _remaining[node_id] - _sum(pieces))
	if _remaining[node_id] <= 0:
		_broken[node_id] = true
		_damage[node_id] = 0.0
	return pieces


## One fixed tick of regrowth: regen_per_minute_milli is spread exactly over a minute's ticks.
## A broken tool node becomes harvestable again once one piece has regrown.
func tick() -> void:
	for node_id: String in _sorted_ids:
		var def: GatherNodeDef = _defs[node_id]
		if _remaining[node_id] >= def.capacity_milli:
			_regen_remainder[node_id] = 0
			continue
		var accumulated: int = _regen_remainder[node_id] + def.regen_per_minute_milli
		@warning_ignore("integer_division") # intended: whole milli-units now, the rest carries over
		var gain: int = accumulated / _ticks_per_minute
		_regen_remainder[node_id] = accumulated - gain * _ticks_per_minute
		if gain > 0:
			_set_remaining(node_id, mini(_remaining[node_id] + gain, def.capacity_milli))
			if _broken[node_id] and _remaining[node_id] >= _piece_size(def):
				_broken[node_id] = false
				_damage[node_id] = 0.0
				node_restored.emit(node_id)


func to_save_data() -> Dictionary:
	var nodes: Dictionary = {}
	for node_id: String in _sorted_ids:
		nodes[node_id] = {"remaining": _remaining[node_id], "regen_remainder": _regen_remainder[node_id],
			"damage": _damage[node_id], "broken": _broken[node_id]}
	return {"nodes": nodes}


## Restores amounts for nodes already registered by the world. Saves from before the gathering
## redesign have no damage/broken entries and load as undamaged. SaveFormat.validate checks the data first (Phase 10).
func load_save_data(data: Dictionary) -> void:
	var nodes: Dictionary = data.get("nodes", {})
	for node_id: String in nodes:
		if _defs.has(node_id):
			var entry: Dictionary = nodes[node_id]
			_regen_remainder[node_id] = int(entry["regen_remainder"])
			_damage[node_id] = float(entry.get("damage", 0.0))
			_broken[node_id] = bool(entry.get("broken", false))
			_set_remaining(node_id, int(entry["remaining"]))


func _set_remaining(node_id: String, value: int) -> void:
	var old: int = _remaining[node_id]
	_remaining[node_id] = value
	@warning_ignore("integer_division") # intended: compare whole units
	if old / ResourceLedger.MILLI_PER_UNIT != value / ResourceLedger.MILLI_PER_UNIT:
		node_changed.emit(node_id, value)


static func _piece_size(def: GatherNodeDef) -> int:
	return maxi(floori(def.capacity_milli / float(maxi(def.drop_count, 1))), 1)


# A piece of the usual size, or everything left when less than two pieces remain (no crumbs).
static func _next_piece(def: GatherNodeDef, left: int) -> int:
	var size: int = _piece_size(def)
	return left if left < size * 2 else size


# Damage that breaks the next piece (rocks) or fells the tree (all pieces it holds), given the
# amount already broken off in this strike.
func _break_threshold(node_id: String, already_taken: int = 0) -> float:
	var def: GatherNodeDef = _defs[node_id]
	var stage: float = def.durability / maxi(def.drop_count, 1)
	if def.drops_progressively:
		return stage
	@warning_ignore("integer_division") # whole pieces; a remainder rides on the last one
	return stage * maxi((_remaining[node_id] - already_taken) / _piece_size(def), 1)


static func _sum(values: Array[int]) -> int:
	var total: int = 0
	for value: int in values:
		total += value
	return total
