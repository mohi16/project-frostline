class_name ConstructionLedger
extends RefCounted
## Construction sites (spec 12, "Construction transactions"). Each active site owns a reserved
## ledger inventory (id = site id) capped at its cost, so delivered materials cannot be spent
## elsewhere or over-delivered. Completion consumes them; cancelling releases them.

signal site_started(site_id: String)
signal delivered(site_id: String, resource_id: String, amount: int)
signal site_completed(site_id: String)
signal site_cancelled(site_id: String)

const ACTIVE: String = "active"
const COMPLETE: String = "complete"

var _ledger: ResourceLedger
var _defs: Dictionary[String, BuildingDef] = {}
## site_id -> ACTIVE or COMPLETE; registered sites that have not started are absent.
var _states: Dictionary[String, String] = {}


func _init(ledger: ResourceLedger) -> void:
	_ledger = ledger


## Makes a site known (its plot exists in the world). Returns false if the id is taken.
func register_site(site_id: String, def: BuildingDef) -> bool:
	if _defs.has(site_id):
		push_error("Construction site id already registered: " + site_id)
		return false
	_defs[site_id] = def
	return true


## Opens a registered site for deliveries.
func start_site(site_id: String) -> TransactionResult:
	if not _defs.has(site_id):
		return TransactionResult.rejection(0, "unknown_site")
	if _states.has(site_id):
		return TransactionResult.rejection(0, "already_started")
	_states[site_id] = ACTIVE
	_ledger.add_inventory(site_id, _defs[site_id].cost_milli, ResourceLedger.NO_LIMIT, {}, true)
	site_started.emit(site_id)
	return TransactionResult.new(0, 0, "")


## "" (not started), ACTIVE or COMPLETE.
func get_state(site_id: String) -> String:
	return _states.get(site_id, "")


## The world registered this site (save validation).
func has_site(site_id: String) -> bool:
	return _defs.has(site_id)


func get_def(site_id: String) -> BuildingDef:
	return _defs.get(site_id)


## Milli-units of a resource delivered so far.
func get_delivered(site_id: String, resource_id: String) -> int:
	if get_state(site_id) == COMPLETE:
		return _defs[site_id].cost_milli.get(resource_id, 0)
	return _ledger.get_amount(site_id, resource_id)


## Milli-units of a resource still missing (0 unless the site is active).
func get_remaining(site_id: String, resource_id: String) -> int:
	if get_state(site_id) != ACTIVE:
		return 0
	return _defs[site_id].cost_milli.get(resource_id, 0) - _ledger.get_amount(site_id, resource_id)


## Delivered share of the total cost, 0..1. Every unit counts the same, whatever the resource.
func get_progress(site_id: String) -> float:
	if get_state(site_id) == COMPLETE:
		return 1.0
	var total: int = 0
	for amount: int in _defs[site_id].cost_milli.values():
		total += amount
	return float(_ledger.get_inventory_total(site_id)) / total if total > 0 else 0.0


## Milli-units of a resource still needed by all active sites together.
func get_outstanding(resource_id: String) -> int:
	var total: int = 0
	for site_id: String in get_active_sites():
		total += get_remaining(site_id, resource_id)
	return total


func get_active_sites() -> Array[String]:
	var ids: Array[String] = []
	for site_id: String in _states:
		if _states[site_id] == ACTIVE:
			ids.append(site_id)
	ids.sort()
	return ids


## Finished sites, sorted.
func get_completed_sites() -> Array[String]:
	var ids: Array[String] = []
	for site_id: String in _states:
		if _states[site_id] == COMPLETE:
			ids.append(site_id)
	ids.sort()
	return ids


func is_building_complete(building_id: String) -> bool:
	for site_id: String in _states:
		if _states[site_id] == COMPLETE and _defs[site_id].id == building_id:
			return true
	return false


## Moves materials from an inventory into an active site. Completes the site when fully delivered.
func deliver(site_id: String, from_id: String, resource_id: String, amount: int) -> TransactionResult:
	if get_state(site_id) != ACTIVE:
		return TransactionResult.rejection(amount, "not_active")
	var result: TransactionResult = _ledger.transfer(from_id, site_id, resource_id, amount)
	if result.ok:
		delivered.emit(site_id, resource_id, result.accepted)
		if get_progress(site_id) >= 1.0:
			_complete(site_id)
	return result


## Refunds everything delivered, filling refund_targets in order. All or nothing: if the targets
## cannot hold the whole refund, nothing moves and the reason is "no_room_for_refund".
## The site stays active with nothing delivered, ready to be built again.
func cancel(site_id: String, refund_targets: Array[String]) -> TransactionResult:
	if get_state(site_id) != ACTIVE:
		return TransactionResult.rejection(0, "not_active")
	var amounts: Dictionary[String, int] = {}
	var total: int = 0
	for resource_id: String in _ledger.get_resources(site_id):
		amounts[resource_id] = _ledger.get_amount(site_id, resource_id)
		total += amounts[resource_id]
	if total == 0:
		return TransactionResult.rejection(0, "nothing_delivered")
	var plan: Dictionary = _ledger.plan_split(amounts, refund_targets)
	if int(plan["leftover"]) > 0:
		return TransactionResult.rejection(total, "no_room_for_refund")
	for target: String in refund_targets:
		var parts: Dictionary = plan[target]
		for resource_id: String in parts:
			_ledger.release(site_id, target, resource_id, parts[resource_id])
	site_cancelled.emit(site_id)
	return TransactionResult.new(total, 0, "")


func to_save_data() -> Dictionary:
	return {"states": _states.duplicate()}


## Restores states for sites already registered by the world; the ledger restores their stock.
## SaveFormat.validate checks the data first (Phase 10).
func load_save_data(data: Dictionary) -> void:
	_states.clear()
	var states: Dictionary = data.get("states", {})
	for site_id: String in states:
		if _defs.has(site_id):
			_states[site_id] = str(states[site_id])


func _complete(site_id: String) -> void:
	for resource_id: String in _ledger.get_resources(site_id):
		_ledger.consume(site_id, resource_id, _ledger.get_amount(site_id, resource_id))
	_ledger.remove_inventory(site_id)
	_states[site_id] = COMPLETE
	site_completed.emit(site_id)
