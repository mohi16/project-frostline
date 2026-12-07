class_name ResourceLedger
extends RefCounted
## The one place resource amounts change (spec 12). Every amount is an integer in milli-units.
## Never clamps: each command reports what was accepted and what was rejected.
## Signals fire after all state of a command has changed: the specific signal first, then `changed`.

signal changed(inventory_id: String, resource_id: String, amount: int)
signal produced(inventory_id: String, resource_id: String, amount: int)
signal transferred(from_id: String, to_id: String, resource_id: String, amount: int)
signal consumed(inventory_id: String, resource_id: String, amount: int)
signal lost(inventory_id: String, resource_id: String, amount: int)
signal capacity_changed(inventory_id: String)

const MILLI_PER_UNIT: int = 1000
const NO_LIMIT: int = -1

var starting_stock: Dictionary[String, int] = {}
var total_produced: Dictionary[String, int] = {}
var total_consumed: Dictionary[String, int] = {}
## Only losses the spec states as rules (e.g. the 25% death-cache loss). Part of the conservation check.
var total_lost: Dictionary[String, int] = {}

var _stock: Dictionary[String, Dictionary] = {}
var _caps: Dictionary[String, Dictionary] = {}
var _total_caps: Dictionary[String, int] = {}
## Inventories whose contents are committed (construction): only release() and consume() take from them.
var _reserved: Dictionary[String, bool] = {}


## Registers an inventory. caps: per-resource limits (empty = any resource accepted);
## total_cap: limit across all resources or NO_LIMIT; initial: stock counted as starting stock;
## reserved: contents can leave only through release() or consume().
func add_inventory(id: String, caps: Dictionary[String, int], total_cap: int = NO_LIMIT, initial: Dictionary[String, int] = {}, reserved: bool = false) -> void:
	if _stock.has(id):
		push_error("Inventory already exists: " + id)
		return
	_stock[id] = {}
	_caps[id] = caps.duplicate()
	_total_caps[id] = total_cap
	_reserved[id] = reserved
	for resource_id: String in initial:
		_stock[id][resource_id] = initial[resource_id]
		starting_stock[resource_id] = starting_stock.get(resource_id, 0) + initial[resource_id]


## P5: sets an inventory's total capacity (the backpack with upgrades). Never below what it holds.
func set_total_capacity(inventory_id: String, total_cap: int) -> void:
	if not _total_caps.has(inventory_id):
		return
	_total_caps[inventory_id] = maxi(total_cap, get_inventory_total(inventory_id))
	capacity_changed.emit(inventory_id)


## Removes an empty inventory. Returns false (and keeps it) if it still holds anything.
func remove_inventory(id: String) -> bool:
	if not _stock.has(id) or get_inventory_total(id) > 0:
		return false
	_stock.erase(id)
	_caps.erase(id)
	_total_caps.erase(id)
	_reserved.erase(id)
	return true


func has_inventory(id: String) -> bool:
	return _stock.has(id)


func is_reserved(id: String) -> bool:
	return _reserved.get(id, false)


func get_amount(inventory_id: String, resource_id: String) -> int:
	if not _stock.has(inventory_id):
		return 0
	return _stock[inventory_id].get(resource_id, 0)


## Sum of all resources held by one inventory.
func get_inventory_total(inventory_id: String) -> int:
	var total: int = 0
	if _stock.has(inventory_id):
		for amount: int in _stock[inventory_id].values():
			total += amount
	return total


## Resource ids with a positive amount in the inventory, sorted.
func get_resources(inventory_id: String) -> Array[String]:
	var ids: Array[String] = []
	if _stock.has(inventory_id):
		for resource_id: String in _stock[inventory_id]:
			if _stock[inventory_id][resource_id] > 0:
				ids.append(resource_id)
	ids.sort()
	return ids


## Per-resource cap, or NO_LIMIT if the inventory only has a total cap.
func get_capacity(inventory_id: String, resource_id: String) -> int:
	if not _caps.has(inventory_id):
		return 0
	return _caps[inventory_id].get(resource_id, NO_LIMIT if _caps[inventory_id].is_empty() else 0)


func get_total_capacity(inventory_id: String) -> int:
	return _total_caps.get(inventory_id, 0)


## How much more of a resource the inventory can take right now.
func get_free_capacity(inventory_id: String, resource_id: String) -> int:
	return _free_capacity(inventory_id, resource_id, 0)


## Amount of a resource across every inventory.
func get_resource_total(resource_id: String) -> int:
	var total: int = 0
	for inventory_id: String in _stock:
		total += get_amount(inventory_id, resource_id)
	return total


## Raises (or with a negative amount lowers) a per-resource cap. Never below current stock.
func add_capacity(inventory_id: String, resource_id: String, amount: int) -> TransactionResult:
	if not _caps.has(inventory_id) or not _caps[inventory_id].has(resource_id):
		return TransactionResult.rejection(amount, "unknown_capacity")
	var new_cap: int = _caps[inventory_id][resource_id] + amount
	if new_cap < get_amount(inventory_id, resource_id):
		return TransactionResult.rejection(amount, "below_stock")
	_caps[inventory_id][resource_id] = new_cap
	capacity_changed.emit(inventory_id)
	return TransactionResult.new(amount, 0, "")


## Creates new resources in an inventory (gathering). Only what fits is accepted.
func produce(inventory_id: String, resource_id: String, amount: int) -> TransactionResult:
	if amount <= 0:
		return TransactionResult.rejection(amount, "invalid_amount")
	if not _stock.has(inventory_id):
		return TransactionResult.rejection(amount, "unknown_inventory")
	var accepted: int = mini(amount, get_free_capacity(inventory_id, resource_id))
	if accepted == 0:
		return TransactionResult.rejection(amount, "full")
	_store(inventory_id, resource_id, get_amount(inventory_id, resource_id) + accepted)
	total_produced[resource_id] = total_produced.get(resource_id, 0) + accepted
	produced.emit(inventory_id, resource_id, accepted)
	changed.emit(inventory_id, resource_id, get_amount(inventory_id, resource_id))
	return TransactionResult.new(accepted, amount - accepted, "" if accepted == amount else "full")


## Moves resources between inventories. Conserves amounts; never counts as production.
## Reserved inventories cannot be taken from here (spec 12: reserved for that project only).
func transfer(from_id: String, to_id: String, resource_id: String, amount: int) -> TransactionResult:
	if is_reserved(from_id):
		return TransactionResult.rejection(amount, "reserved")
	return _move(from_id, to_id, resource_id, amount)


## Returns reserved resources (construction refund). The only way out of a reserved inventory besides consume().
func release(from_id: String, to_id: String, resource_id: String, amount: int) -> TransactionResult:
	if not is_reserved(from_id):
		return TransactionResult.rejection(amount, "not_reserved")
	return _move(from_id, to_id, resource_id, amount)


## Destroys resources as a sink (construction completion). fulfilled = accepted, unmet = rejected.
func consume(inventory_id: String, resource_id: String, amount: int) -> TransactionResult:
	if amount <= 0:
		return TransactionResult.rejection(amount, "invalid_amount")
	var fulfilled: int = mini(amount, get_amount(inventory_id, resource_id))
	if fulfilled == 0:
		return TransactionResult.rejection(amount, "unmet")
	_store(inventory_id, resource_id, get_amount(inventory_id, resource_id) - fulfilled)
	total_consumed[resource_id] = total_consumed.get(resource_id, 0) + fulfilled
	consumed.emit(inventory_id, resource_id, fulfilled)
	changed.emit(inventory_id, resource_id, get_amount(inventory_id, resource_id))
	return TransactionResult.new(fulfilled, amount - fulfilled, "" if fulfilled == amount else "unmet")


## Destroys resources under a documented rule (spec 12 documented_losses). Reports what was lost.
func lose(inventory_id: String, resource_id: String, amount: int) -> TransactionResult:
	if amount <= 0:
		return TransactionResult.rejection(amount, "invalid_amount")
	var taken: int = mini(amount, get_amount(inventory_id, resource_id))
	if taken == 0:
		return TransactionResult.rejection(amount, "source_empty")
	_store(inventory_id, resource_id, get_amount(inventory_id, resource_id) - taken)
	total_lost[resource_id] = total_lost.get(resource_id, 0) + taken
	lost.emit(inventory_id, resource_id, taken)
	changed.emit(inventory_id, resource_id, get_amount(inventory_id, resource_id))
	return TransactionResult.new(taken, amount - taken, "" if taken == amount else "source_empty")


## Splits amounts over targets in order, each taking what it can (greedy, sorted resource ids).
## Returns {target_id: {resource_id: amount}} plus "leftover": total milli-units no target can take.
func plan_split(amounts: Dictionary[String, int], targets: Array[String]) -> Dictionary:
	var remaining: Dictionary[String, int] = amounts.duplicate()
	var resource_ids: Array[String] = Array(amounts.keys(), TYPE_STRING, &"", null)
	resource_ids.sort()
	var plan: Dictionary = {}
	for target: String in targets:
		var parts: Dictionary[String, int] = {}
		var added: int = 0
		for resource_id: String in resource_ids:
			var take: int = mini(remaining[resource_id], _free_capacity(target, resource_id, added))
			if take > 0:
				parts[resource_id] = take
				remaining[resource_id] -= take
				added += take
		plan[target] = parts
	var leftover: int = 0
	for amount: int in remaining.values():
		leftover += amount
	plan["leftover"] = leftover
	return plan


func to_save_data() -> Dictionary:
	return {
		"stock": _stock.duplicate(true),
		"caps": _caps.duplicate(true),
		"total_caps": _total_caps.duplicate(),
		"reserved": _reserved.duplicate(),
		"starting_stock": starting_stock.duplicate(),
		"total_produced": total_produced.duplicate(),
		"total_consumed": total_consumed.duplicate(),
		"total_lost": total_lost.duplicate(),
	}


## Restores state from parsed JSON. SaveFormat.validate checks the data first (Phase 10).
func load_save_data(data: Dictionary) -> void:
	_stock.clear()
	_caps.clear()
	_reserved.clear()
	for inventory_id: String in data.get("stock", {}):
		_stock[inventory_id] = _to_int_dict(data["stock"][inventory_id])
	for inventory_id: String in data.get("caps", {}):
		_caps[inventory_id] = _to_int_dict(data["caps"][inventory_id])
	for inventory_id: String in data.get("reserved", {}):
		_reserved[inventory_id] = bool(data["reserved"][inventory_id])
	_total_caps = _to_int_dict(data.get("total_caps", {}))
	starting_stock = _to_int_dict(data.get("starting_stock", {}))
	total_produced = _to_int_dict(data.get("total_produced", {}))
	total_consumed = _to_int_dict(data.get("total_consumed", {}))
	total_lost = _to_int_dict(data.get("total_lost", {}))


func _move(from_id: String, to_id: String, resource_id: String, amount: int) -> TransactionResult:
	if amount <= 0:
		return TransactionResult.rejection(amount, "invalid_amount")
	if not _stock.has(from_id) or not _stock.has(to_id) or from_id == to_id:
		return TransactionResult.rejection(amount, "unknown_inventory")
	var available: int = get_amount(from_id, resource_id)
	var free: int = get_free_capacity(to_id, resource_id)
	var accepted: int = mini(amount, mini(available, free))
	var why: String = "source_empty" if available < mini(amount, free) else "destination_full"
	if accepted == 0:
		return TransactionResult.rejection(amount, why)
	_store(from_id, resource_id, available - accepted)
	_store(to_id, resource_id, get_amount(to_id, resource_id) + accepted)
	transferred.emit(from_id, to_id, resource_id, accepted)
	changed.emit(from_id, resource_id, get_amount(from_id, resource_id))
	changed.emit(to_id, resource_id, get_amount(to_id, resource_id))
	return TransactionResult.new(accepted, amount - accepted, "" if accepted == amount else why)


# pending: milli-units already planned into this inventory (plan_split), counted against its total cap.
func _free_capacity(inventory_id: String, resource_id: String, pending: int) -> int:
	if not _stock.has(inventory_id):
		return 0
	var cap: int = get_capacity(inventory_id, resource_id)
	var total_cap: int = _total_caps[inventory_id]
	if cap == NO_LIMIT and total_cap == NO_LIMIT:
		push_error("Inventory has no limit at all: " + inventory_id)
		return 0
	var free_by_resource: int = cap - get_amount(inventory_id, resource_id)
	var free_by_total: int = total_cap - get_inventory_total(inventory_id) - pending
	if cap == NO_LIMIT:
		return maxi(free_by_total, 0)
	if total_cap == NO_LIMIT:
		return maxi(free_by_resource, 0)
	return maxi(mini(free_by_resource, free_by_total), 0)


func _store(inventory_id: String, resource_id: String, amount: int) -> void:
	if amount < 0:
		push_error("Negative stock prevented: %s %s" % [inventory_id, resource_id])
		return
	_stock[inventory_id][resource_id] = amount


# JSON numbers arrive as floats (spec 5.3).
static func _to_int_dict(source: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for key: String in source:
		result[key] = int(source[key])
	return result
