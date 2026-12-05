class_name Workforce
extends RefCounted
## Settlers at work (Phase 8B). Idle settlers are assigned to free worker slots of finished buildings
## automatically (no job UI yet), in join order, to buildings in id order. A worker carries in its own
## ledger inventory, so held resources stay in the conservation check. What a worker produces comes
## from Harvesting like the player's (production when the piece breaks off); this system only decides
## who works where, the worker's state and its productivity (spec 12):
##   productivity = base x (food efficiency x chilled recovery, bounded to [min, max]) while working.
## A worker who cannot work is a state with exactly 0, never a small multiplier.

signal assigned(settler_id: String, site_id: String)

const INVENTORY_PREFIX: String = "wkr_"
## Not employed: no free slot anywhere.
const IDLE: String = "idle"
const WORKING: String = "working"
## The settlement is starving: work stops until food is back.
const STARVING: String = "starving"
## The workplace stands on frozen ground (paused building): no work there.
const NO_HEAT: String = "no_heat"

var _balance: Balance
var _ledger: ResourceLedger
var _construction: ConstructionLedger
var _population: Population
var _heat: HeatNetwork
var _cold_surge: ColdSurge
## settler id -> site id
var _assignments: Dictionary[String, String] = {}


func _init(balance: Balance, ledger: ResourceLedger, construction: ConstructionLedger, population: Population, heat: HeatNetwork, cold_surge: ColdSurge) -> void:
	_balance = balance
	_ledger = ledger
	_construction = construction
	_population = population
	_heat = heat
	_cold_surge = cold_surge


static func inventory_for(settler_id: String) -> String:
	return INVENTORY_PREFIX + settler_id


## Site the settler works at, or "".
func get_job(settler_id: String) -> String:
	return _assignments.get(settler_id, "")


## Employed settlers, sorted.
func get_workers() -> Array[String]:
	var ids: Array[String] = Array(_assignments.keys(), TYPE_STRING, &"", null)
	ids.sort()
	return ids


## Workers at a site, sorted.
func get_workers_at(site_id: String) -> Array[String]:
	var ids: Array[String] = []
	for settler_id: String in get_workers():
		if _assignments[settler_id] == site_id:
			ids.append(settler_id)
	return ids


func free_slots(site_id: String) -> int:
	if _construction.get_state(site_id) != ConstructionLedger.COMPLETE:
		return 0
	return _construction.get_def(site_id).worker_slots - get_workers_at(site_id).size()


func state(settler_id: String) -> String:
	var site_id: String = get_job(settler_id)
	if site_id.is_empty():
		return IDLE
	if _population.is_starving():
		return STARVING
	if not _heat.is_building_operating(site_id):
		return NO_HEAT
	return WORKING


## Productivity multiplier of a worker: 0 unless working, otherwise bounded (spec 12).
func productivity(settler_id: String) -> float:
	if state(settler_id) != WORKING:
		return 0.0
	# Spec 12: the bounds cap the combined modifiers, not the base rate.
	var combined: float = _population.food_efficiency() * _cold_surge.recovery_productivity_multiplier()
	return _balance.worker_base_productivity * clampf(combined, _balance.worker_productivity_min, _balance.worker_productivity_max)


## One fixed tick: idle settlers take free slots.
func tick() -> void:
	for settler_id: String in _population.get_members():
		if _assignments.has(settler_id):
			continue
		for site_id: String in _construction.get_completed_sites():
			if free_slots(site_id) > 0:
				_assign(settler_id, site_id)
				break


func to_save_data() -> Dictionary:
	return {"assignments": _assignments.duplicate()}


## Worker inventories come back with the ledger. shortcut: no validation yet, Phase 10 adds it.
func load_save_data(data: Dictionary) -> void:
	_assignments.clear()
	var saved: Dictionary = data.get("assignments", {})
	for settler_id: String in saved:
		_assignments[settler_id] = str(saved[settler_id])


func _assign(settler_id: String, site_id: String) -> void:
	_assignments[settler_id] = site_id
	var inventory: String = inventory_for(settler_id)
	if not _ledger.has_inventory(inventory):
		_ledger.add_inventory(inventory, {}, _balance.worker_carry_capacity_milli)
	assigned.emit(settler_id, site_id)
