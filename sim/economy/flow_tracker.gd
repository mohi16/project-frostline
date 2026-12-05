class_name FlowTracker
extends RefCounted
## Per-minute resource flows for the debug overlay and the headless simulation (spec 15): what was
## gathered or found (production), used up by finished buildings (construction), burned as fuel
## (heating) and lost by documented rules (losses), summed over the last minute of ticks.
## Reads ledger signals only; it never changes stock. Fuel is the only thing consumed from storage
## and completion the only thing consumed from site inventories, so consumption splits by inventory.

const PRODUCTION: String = "production"
const CONSTRUCTION: String = "construction"
const HEATING: String = "heating"
const LOSSES: String = "losses"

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
		_add(HEATING if inventory == Simulation.STORAGE else CONSTRUCTION, resource_id, amount))
	ledger.lost.connect(func(_inventory: String, resource_id: String, amount: int) -> void: _add(LOSSES, resource_id, amount))


## Milli-units of a resource in one category over the last minute (less while the game is younger).
func per_minute(category: String, resource_id: String) -> int:
	return _sums.get(category + ":" + resource_id, 0)


## Production minus everything spent or lost over the last minute, milli-units.
func net_per_minute(resource_id: String) -> int:
	return per_minute(PRODUCTION, resource_id) - per_minute(CONSTRUCTION, resource_id) \
		- per_minute(HEATING, resource_id) - per_minute(LOSSES, resource_id)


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


func to_save_data() -> Dictionary:
	var rings: Dictionary = {}
	for key: String in _rings:
		rings[key] = Array(_rings[key])
	return {"index": _index, "rings": rings}


## shortcut: no validation yet, Phase 10 adds it. Sums are rebuilt from the rings.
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
