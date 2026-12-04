class_name ResourceNodes
extends RefCounted
## Gatherable world nodes: how much each holds and how it regrows. Milli-units.
## Gathering is production: it creates resources in the ledger; node contents are not stock.

## Emitted when a node's whole-unit amount changes (not on every fractional regrowth tick).
signal node_changed(node_id: String, remaining: int)

var _ticks_per_minute: int
var _defs: Dictionary[String, GatherNodeDef] = {}
var _remaining: Dictionary[String, int] = {}
var _regen_remainder: Dictionary[String, int] = {}
var _sorted_ids: Array[String] = []


func _init(tick_rate_hz: int) -> void:
	_ticks_per_minute = tick_rate_hz * 60


## Registers a full node. Returns false if the id is already taken.
func add_node(node_id: String, def: GatherNodeDef) -> bool:
	if _defs.has(node_id):
		push_error("Resource node id already registered: " + node_id)
		return false
	_defs[node_id] = def
	_remaining[node_id] = def.capacity_milli
	_regen_remainder[node_id] = 0
	_sorted_ids.append(node_id)
	_sorted_ids.sort()
	return true


func has_id(node_id: String) -> bool:
	return _defs.has(node_id)


func get_remaining(node_id: String) -> int:
	return _remaining.get(node_id, 0)


## Takes one cycle's yield (at most limit, if limit >= 0) from a node into an inventory.
## Only the accepted part leaves the node.
func gather(node_id: String, ledger: ResourceLedger, inventory_id: String, limit: int = -1) -> TransactionResult:
	if not _defs.has(node_id):
		return TransactionResult.rejection(0, "unknown_node")
	var def: GatherNodeDef = _defs[node_id]
	var amount: int = mini(def.yield_per_cycle_milli, _remaining[node_id])
	if limit >= 0:
		amount = mini(amount, limit)
	if amount <= 0:
		return TransactionResult.rejection(def.yield_per_cycle_milli, "depleted" if _remaining[node_id] == 0 else "limited")
	var result: TransactionResult = ledger.produce(inventory_id, def.resource_id, amount)
	if result.ok:
		_set_remaining(node_id, _remaining[node_id] - result.accepted)
	return result


## One fixed tick of regrowth: regen_per_minute_milli is spread exactly over a minute's ticks.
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


func to_save_data() -> Dictionary:
	var nodes: Dictionary = {}
	for node_id: String in _sorted_ids:
		nodes[node_id] = {"remaining": _remaining[node_id], "regen_remainder": _regen_remainder[node_id]}
	return {"nodes": nodes}


## Restores amounts for nodes already registered by the world. shortcut: no validation yet, Phase 10.
func load_save_data(data: Dictionary) -> void:
	var nodes: Dictionary = data.get("nodes", {})
	for node_id: String in nodes:
		if _defs.has(node_id):
			_regen_remainder[node_id] = int(nodes[node_id]["regen_remainder"])
			_set_remaining(node_id, int(nodes[node_id]["remaining"]))


func _set_remaining(node_id: String, value: int) -> void:
	var old: int = _remaining[node_id]
	_remaining[node_id] = value
	@warning_ignore("integer_division") # intended: compare whole units
	if old / ResourceLedger.MILLI_PER_UNIT != value / ResourceLedger.MILLI_PER_UNIT:
		node_changed.emit(node_id, value)
