class_name Workforce
extends RefCounted
## Settlers at work (Phase 8B). Idle settlers are assigned to free worker slots of finished buildings
## automatically (no job UI yet), in join order, to buildings in id order. A worker carries in its own
## ledger inventory, so held resources stay in the conservation check. What a worker produces comes
## from Harvesting like the player's (production when the piece breaks off); this system only decides
## who works where, the worker's state and its productivity (spec 12):
##   productivity = base x (food efficiency x chilled recovery x weather, bounded to [min, max]) while working.
## A worker who cannot work is a state with exactly 0, never a small multiplier.
## Phase 8C: the game reports where each worker stands; a worker on frozen ground during a Cold Surge
## shelters (spec 10) until the surge ends.

signal assigned(settler_id: String, site_id: String)
## QOL-E: the player took a settler off work.
signal unassigned(settler_id: String, site_id: String)

const INVENTORY_PREFIX: String = "wkr_"
## Not employed: no free slot anywhere.
const IDLE: String = "idle"
const WORKING: String = "working"
## The settlement is starving: work stops until food is back.
const STARVING: String = "starving"
## The workplace stands on frozen ground (paused building): no work there.
const NO_HEAT: String = "no_heat"
## Caught outside the frost line by a Cold Surge: waits in a shelter until it ends.
const SHELTERING: String = "sheltering"
## Reasons assign() / unassign() refuse (QOL-E).
const NOT_A_SETTLER: String = "not_a_settler"
const NOT_A_WORKPLACE: String = "not_a_workplace"
const NO_FREE_SLOT: String = "no_free_slot"
const NOT_WORKING: String = "not_working"
const NO_ROOM_FOR_LOAD: String = "no_room_for_load"

## Outdoor productivity of the current weather. Set only by Simulation._apply_weather.
var weather_multiplier: float = 1.0

var _balance: Balance
var _ledger: ResourceLedger
var _construction: ConstructionLedger
var _population: Population
var _heat: HeatNetwork
var _cold_surge: ColdSurge
## settler id -> site id
var _assignments: Dictionary[String, String] = {}
## settler id -> last reported ground position (game layer state, not saved)
var _positions: Dictionary[String, Vector2] = {}
## Settlers sheltering until the current surge ends.
var _sheltering: Dictionary[String, bool] = {}
## QOL-E: settlers the player took off work; automatic assignment leaves them alone until the player
## assigns them again.
var _kept_idle: Dictionary[String, bool] = {}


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
	if _sheltering.has(settler_id):
		return SHELTERING
	return WORKING


## Where the worker stands (the game reports it every frame it steps the worker).
func report_position(settler_id: String, position: Vector2) -> void:
	_positions[settler_id] = position


## Productivity multiplier of a worker: 0 unless working, otherwise bounded (spec 12).
func productivity(settler_id: String) -> float:
	if state(settler_id) != WORKING:
		return 0.0
	# Spec 12: the bounds cap the combined modifiers, not the base rate.
	var combined: float = _population.food_efficiency() * _cold_surge.recovery_productivity_multiplier() * weather_multiplier
	return _balance.worker_base_productivity * clampf(combined, _balance.worker_productivity_min, _balance.worker_productivity_max)


## One fixed tick: idle settlers take free slots; workers on frozen ground during a surge shelter.
func tick() -> void:
	if not _cold_surge.active:
		_sheltering.clear()
	else:
		for settler_id: String in _positions:
			if _assignments.has(settler_id) and not _heat.is_point_thawed(_positions[settler_id]):
				_sheltering[settler_id] = true
	for settler_id: String in _population.get_members():
		if _assignments.has(settler_id) or _kept_idle.has(settler_id):
			continue
		for site_id: String in _construction.get_completed_sites():
			if free_slots(site_id) > 0:
				_assign(settler_id, site_id)
				break


## QOL-E: puts a settler to work at a finished workplace with a free slot (moving them from another
## job if they had one). Returns "" or why not.
func assign(settler_id: String, site_id: String) -> String:
	if not _population.get_members().has(settler_id):
		return NOT_A_SETTLER
	if _construction.get_state(site_id) != ConstructionLedger.COMPLETE or _construction.get_def(site_id).worker_slots <= 0:
		return NOT_A_WORKPLACE
	if get_job(settler_id) == site_id:
		return ""
	if free_slots(site_id) <= 0:
		return NO_FREE_SLOT
	if _assignments.has(settler_id):
		var blocker: String = unassign(settler_id)
		if not blocker.is_empty():
			return blocker
	_kept_idle.erase(settler_id)
	_assign(settler_id, site_id)
	return ""


## QOL-E: takes a settler off work; they stay idle until assigned again. What they carry goes to
## storage first (refused, with nothing changed, if storage has no room). Returns "" or why not.
func unassign(settler_id: String) -> String:
	var site_id: String = get_job(settler_id)
	if site_id.is_empty():
		return NOT_WORKING
	var inventory: String = inventory_for(settler_id)
	for resource_id: String in _ledger.get_resources(inventory):
		if _ledger.get_amount(inventory, resource_id) > _ledger.get_free_capacity(Simulation.STORAGE, resource_id):
			return NO_ROOM_FOR_LOAD
	for resource_id: String in _ledger.get_resources(inventory):
		var amount: int = _ledger.get_amount(inventory, resource_id)
		if amount > 0:
			_ledger.transfer(inventory, Simulation.STORAGE, resource_id, amount)
	_assignments.erase(settler_id)
	_sheltering.erase(settler_id)
	_kept_idle[settler_id] = true
	unassigned.emit(settler_id, site_id)
	return ""


## Settlers the player took off work.
func is_kept_idle(settler_id: String) -> bool:
	return _kept_idle.has(settler_id)


func to_save_data() -> Dictionary:
	return {"assignments": _assignments.duplicate(), "sheltering": _sheltering.keys(), "kept_idle": _kept_idle.keys()}


## Worker inventories come back with the ledger. SaveFormat.validate checks the data first (Phase 10).
func load_save_data(data: Dictionary) -> void:
	_assignments.clear()
	var saved: Dictionary = data.get("assignments", {})
	for settler_id: String in saved:
		_assignments[settler_id] = str(saved[settler_id])
	_sheltering.clear()
	for settler_id: Variant in data.get("sheltering", []):
		_sheltering[str(settler_id)] = true
	_kept_idle.clear()
	for settler_id: Variant in data.get("kept_idle", []):
		_kept_idle[str(settler_id)] = true


func _assign(settler_id: String, site_id: String) -> void:
	_assignments[settler_id] = site_id
	var inventory: String = inventory_for(settler_id)
	if not _ledger.has_inventory(inventory):
		_ledger.add_inventory(inventory, {}, _balance.worker_carry_capacity_milli)
	assigned.emit(settler_id, site_id)
