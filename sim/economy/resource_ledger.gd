class_name ResourceLedger
extends RefCounted
## The one place resource amounts change (spec 12). Every amount is an integer in milli-units.
## Never clamps: each command reports what was accepted and what was rejected.

signal changed(inventory_id: String, resource_id: String, amount: int)
signal produced(inventory_id: String, resource_id: String, amount: int)
signal transferred(from_id: String, to_id: String, resource_id: String, amount: int)

const MILLI_PER_UNIT: int = 1000
const NO_LIMIT: int = -1

var starting_stock: Dictionary[String, int] = {}
var total_produced: Dictionary[String, int] = {}

var _stock: Dictionary[String, Dictionary] = {}
var _caps: Dictionary[String, Dictionary] = {}
var _total_caps: Dictionary[String, int] = {}


## Registers an inventory. caps: per-resource limits (empty = any resource accepted);
## total_cap: limit across all resources or NO_LIMIT; initial: stock counted as starting stock.
func add_inventory(id: String, caps: Dictionary[String, int], total_cap: int = NO_LIMIT, initial: Dictionary[String, int] = {}) -> void:
	if _stock.has(id):
		push_error("Inventory already exists: " + id)
		return
	_stock[id] = {}
	_caps[id] = caps.duplicate()
	_total_caps[id] = total_cap
	for resource_id: String in initial:
		_stock[id][resource_id] = initial[resource_id]
		starting_stock[resource_id] = starting_stock.get(resource_id, 0) + initial[resource_id]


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
	if not _stock.has(inventory_id):
		return 0
	var cap: int = get_capacity(inventory_id, resource_id)
	var total_cap: int = _total_caps[inventory_id]
	if cap == NO_LIMIT and total_cap == NO_LIMIT:
		push_error("Inventory has no limit at all: " + inventory_id)
		return 0
	var free_by_resource: int = cap - get_amount(inventory_id, resource_id)
	var free_by_total: int = total_cap - get_inventory_total(inventory_id)
	if cap == NO_LIMIT:
		return maxi(free_by_total, 0)
	if total_cap == NO_LIMIT:
		return maxi(free_by_resource, 0)
	return maxi(mini(free_by_resource, free_by_total), 0)


## Amount of a resource across every inventory.
func get_resource_total(resource_id: String) -> int:
	var total: int = 0
	for inventory_id: String in _stock:
		total += get_amount(inventory_id, resource_id)
	return total


## Creates new resources in an inventory (gathering). Only what fits is accepted.
func produce(inventory_id: String, resource_id: String, amount: int) -> TransactionResult:
	if amount <= 0:
		return TransactionResult.rejection(amount, "invalid_amount")
	if not _stock.has(inventory_id):
		return TransactionResult.rejection(amount, "unknown_inventory")
	var accepted: int = mini(amount, get_free_capacity(inventory_id, resource_id))
	if accepted == 0:
		return TransactionResult.rejection(amount, "full")
	_add(inventory_id, resource_id, accepted)
	total_produced[resource_id] = total_produced.get(resource_id, 0) + accepted
	produced.emit(inventory_id, resource_id, accepted)
	return TransactionResult.new(accepted, amount - accepted, "" if accepted == amount else "full")


## Moves resources between inventories. Conserves amounts; never counts as production.
func transfer(from_id: String, to_id: String, resource_id: String, amount: int) -> TransactionResult:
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
	_add(from_id, resource_id, -accepted)
	_add(to_id, resource_id, accepted)
	transferred.emit(from_id, to_id, resource_id, accepted)
	return TransactionResult.new(accepted, amount - accepted, "" if accepted == amount else why)


func to_save_data() -> Dictionary:
	return {
		"stock": _stock.duplicate(true),
		"caps": _caps.duplicate(true),
		"total_caps": _total_caps.duplicate(),
		"starting_stock": starting_stock.duplicate(),
		"total_produced": total_produced.duplicate(),
	}


## Restores state from parsed JSON. shortcut: no schema validation yet, Phase 10 adds it.
func load_save_data(data: Dictionary) -> void:
	_stock.clear()
	_caps.clear()
	for inventory_id: String in data.get("stock", {}):
		_stock[inventory_id] = _to_int_dict(data["stock"][inventory_id])
	for inventory_id: String in data.get("caps", {}):
		_caps[inventory_id] = _to_int_dict(data["caps"][inventory_id])
	_total_caps = _to_int_dict(data.get("total_caps", {}))
	starting_stock = _to_int_dict(data.get("starting_stock", {}))
	total_produced = _to_int_dict(data.get("total_produced", {}))


func _add(inventory_id: String, resource_id: String, delta: int) -> void:
	var amount: int = get_amount(inventory_id, resource_id) + delta
	if amount < 0:
		push_error("Negative stock prevented: %s %s" % [inventory_id, resource_id])
		return
	_stock[inventory_id][resource_id] = amount
	changed.emit(inventory_id, resource_id, amount)


# JSON numbers arrive as floats (spec 5.3).
static func _to_int_dict(source: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for key: String in source:
		result[key] = int(source[key])
	return result
