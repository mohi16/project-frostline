class_name FlowTracker
extends RefCounted
## Per-minute resource flows for the debug overlay and the headless simulation (spec 15): what was
## gathered or found (production), used up by finished buildings (construction), burned as fuel
## (heating) and lost by documented rules (losses), summed over the last minute of ticks.
## Reads ledger signals only; it never changes stock. Settlers eat food from storage (eating), fuel
## burns from storage (heating) and completion consumes site inventories (construction).

const PRODUCTION: String = "production"
const CONSTRUCTION: String = "construction"
const HEATING: String = "heating"
const LOSSES: String = "losses"
const EATING: String = "eating"
## P3B: input used by processing buildings (wood sawn into planks).
const PROCESSING: String = "processing"

var _window: int
var _index: int = 0
## "category:resource" -> ring of milli-units per tick over the window.
var _rings: Dictionary[String, PackedInt64Array] = {}
var _sums: Dictionary[String, int] = {}
var _pending: Dictionary[String, int] = {}


func _init(ledger: ResourceLedger, tick_rate_hz: int) -> void:
	_window = tick_rate_hz * 60
	ledger.produced.connect(func(_inventory: String, resource_id: String, amount: int) -> void: _add(PRODUCTION, resource_id, amount))
	ledger.consumed.connect(func(inventory: String, resource_id: String, amount: int) -> void:
		_add(_consumption_category(inventory, resource_id), resource_id, amount))
	ledger.lost.connect(func(_inventory: String, resource_id: String, amount: int) -> void: _add(LOSSES, resource_id, amount))


## Milli-units of a resource in one category over the last minute (less while the game is younger).
func per_minute(category: String, resource_id: String) -> int:
	return _sums.get(category + ":" + resource_id, 0)


## Production minus everything spent or lost over the last minute, milli-units.
func net_per_minute(resource_id: String) -> int:
	return per_minute(PRODUCTION, resource_id) - per_minute(CONSTRUCTION, resource_id) \
		- per_minute(HEATING, resource_id) - per_minute(EATING, resource_id) - per_minute(LOSSES, resource_id)


## One fixed tick: everything recorded since the last tick enters the window, the oldest tick leaves.
func tick() -> void:
	for key: String in _rings:
		var ring: PackedInt64Array = _rings[key]
		var amount: int = _pending.get(key, 0)
		_sums[key] += amount - ring[_index]
		ring[_index] = amount
		_rings[key] = ring
	_pending.clear()
	_index = (_index + 1) % _window


## Ticks one ring covers (save validation).
func window() -> int:
	return _window


func to_save_data() -> Dictionary:
	var rings: Dictionary = {}
	for key: String in _rings:
		rings[key] = Array(_rings[key])
	return {"index": _index, "rings": rings}


## SaveFormat.validate checks the data first (Phase 10). Sums are rebuilt from the rings.
func load_save_data(data: Dictionary) -> void:
	_index = int(data.get("index", 0)) % _window
	_rings.clear()
	_sums.clear()
	_pending.clear()
	var rings: Dictionary = data.get("rings", {})
	for key: String in rings:
		var ring: PackedInt64Array = PackedInt64Array()
		ring.resize(_window)
		var saved: Array = rings[key]
		var sum: int = 0
		for i: int in mini(saved.size(), _window):
			ring[i] = int(saved[i])
			sum += ring[i]
		_rings[key] = ring
		_sums[key] = sum


func _add(category: String, resource_id: String, amount: int) -> void:
	var key: String = category + ":" + resource_id
	if not _rings.has(key):
		var ring: PackedInt64Array = PackedInt64Array()
		ring.resize(_window)
		_rings[key] = ring
		_sums[key] = 0
	_pending[key] = _pending.get(key, 0) + amount


static func _consumption_category(inventory: String, resource_id: String) -> String:
	if inventory == Processing.INVENTORY:
		return PROCESSING
	if inventory == Simulation.PLAYER_INVENTORY:
		return HEATING # the portable heater (P5) is the only thing that burns backpack contents
	if inventory != Simulation.STORAGE:
		return CONSTRUCTION
	return EATING if resource_id == Population.FOOD else HEATING

