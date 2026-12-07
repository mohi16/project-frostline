class_name Equipment
extends RefCounted
## P5: the player's equipment. Upgrades (data/equipment/) are made at the workshop from stored
## materials once their blueprint is found; owning one changes play: tools, backpack capacity,
## clothing, a portable heater that burns backpack wood away from fires, a sled. Effects reach the
## other systems here only (tools via tool_for, capacity via the ledger, clothing and heat via
## survival, movement via Simulation.movement_multiplier). Saved; effects are re-applied on load.

signal made(equipment_id: String)

const WORKSHOP: String = "workshop"
## Materials move here from storage and are consumed (construction-like spending).
const INVENTORY: String = "workshop_materials"
const REASON_OWNED: String = "owned"
const REASON_BLUEPRINT: String = "blueprint"
const REASON_WORKSHOP: String = "workshop"
const REASON_MATERIALS: String = "materials"
const HEATER_FUEL: String = "wood"
const DEFS: Array[EquipmentDef] = [
	preload("res://data/equipment/larger_backpack.tres"),
	preload("res://data/equipment/reinforced_axe.tres"),
	preload("res://data/equipment/reinforced_pickaxe.tres"),
	preload("res://data/equipment/insulated_clothing.tres"),
	preload("res://data/equipment/portable_heater.tres"),
	preload("res://data/equipment/transport_sled.tres"),
]

var _balance: Balance
var _ledger: ResourceLedger
var _construction: ConstructionLedger
var _discoveries: ThawDiscoveries
var _survival: PlayerSurvival
var _reserve: Callable
var _owned: Dictionary[String, bool] = {}
var _ticks_per_minute: int
var _heater_remainder: int = 0
## Whether the portable heater warmed the player on the last tick (HUD).
var heater_on: bool = false


func _init(balance: Balance, ledger: ResourceLedger, construction: ConstructionLedger, discoveries: ThawDiscoveries,
		survival: PlayerSurvival, reserve: Callable) -> void:
	_balance = balance
	_ledger = ledger
	_construction = construction
	_discoveries = discoveries
	_survival = survival
	_reserve = reserve
	_ticks_per_minute = balance.sim_tick_rate_hz * 60
	_ledger.add_inventory(INVENTORY, {}, Processing.INVENTORY_LIMIT)


static func get_def(equipment_id: String) -> EquipmentDef:
	for def: EquipmentDef in DEFS:
		if def.id == equipment_id:
			return def
	return null


static func has_def(equipment_id: String) -> bool:
	return get_def(equipment_id) != null


func owns(equipment_id: String) -> bool:
	return _owned.has(equipment_id)


func get_owned() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(_owned.keys())
	ids.sort()
	return ids


## Why it cannot be made now ("" if it can): owned, blueprint not found, no workshop, materials missing.
func blocker(equipment_id: String) -> String:
	var def: EquipmentDef = get_def(equipment_id)
	if owns(equipment_id):
		return REASON_OWNED
	if not def.blueprint.is_empty() and not _discoveries.has_found(def.blueprint):
		return REASON_BLUEPRINT
	if not _construction.is_building_complete(WORKSHOP):
		return REASON_WORKSHOP
	for resource_id: String in def.cost_milli:
		if spare(resource_id) < def.cost_milli[resource_id]:
			return REASON_MATERIALS
	return ""


## Stored amount the workshop may use (the wood kept for the fires stays).
func spare(resource_id: String) -> int:
	return maxi(_ledger.get_amount(Simulation.STORAGE, resource_id) - int(_reserve.call(resource_id)), 0)


## Command: make it from stored materials. Returns "" or the blocker.
func make(equipment_id: String) -> String:
	var reason: String = blocker(equipment_id)
	if not reason.is_empty():
		return reason
	var def: EquipmentDef = get_def(equipment_id)
	for resource_id: String in def.cost_milli:
		_ledger.transfer(Simulation.STORAGE, INVENTORY, resource_id, def.cost_milli[resource_id])
		_ledger.consume(INVENTORY, resource_id, def.cost_milli[resource_id])
	_owned[equipment_id] = true
	_apply()
	made.emit(equipment_id)
	return ""


## The tool of a kind the player uses: an owned upgrade, else null (the starting tool).
func tool_for(kind: String) -> ToolDef:
	var best: ToolDef = null
	for def: EquipmentDef in DEFS:
		if def.tool != null and def.tool.kind == kind and owns(def.id) and (best == null or def.tool.damage > best.damage):
			best = def.tool
	return best


## Extra backpack capacity from owned equipment.
func backpack_bonus() -> int:
	var bonus: int = 0
	for def: EquipmentDef in DEFS:
		if owns(def.id):
			bonus += def.backpack_bonus_milli
	return bonus


## Movement multiplier from owned equipment for the current load (the sled slows a heavy load).
func movement_multiplier() -> float:
	var multiplier: float = 1.0
	if _ledger.get_inventory_total(Simulation.PLAYER_INVENTORY) > _balance.backpack_capacity_milli:
		for def: EquipmentDef in DEFS:
			if owns(def.id):
				multiplier *= def.loaded_movement_multiplier
	return multiplier


## Every tick, before survival: the portable heater burns backpack wood while the player is exposed.
func tick() -> void:
	heater_on = false
	var exposure: float = 1.0
	for def: EquipmentDef in DEFS:
		if not owns(def.id) or def.fuel_per_minute_milli <= 0:
			continue
		if _survival.zone != PlayerSurvival.Zone.EXPOSED or _ledger.get_amount(Simulation.PLAYER_INVENTORY, HEATER_FUEL) <= 0:
			continue
		heater_on = true
		exposure *= def.exposure_multiplier
		_heater_remainder += def.fuel_per_minute_milli
		@warning_ignore("integer_division") # whole milli-units now, the rest carries over
		var burn: int = mini(_heater_remainder / _ticks_per_minute, _ledger.get_amount(Simulation.PLAYER_INVENTORY, HEATER_FUEL))
		_heater_remainder -= burn * _ticks_per_minute
		if burn > 0:
			_ledger.consume(Simulation.PLAYER_INVENTORY, HEATER_FUEL, burn)
	_survival.equipment_exposure = exposure


func _apply() -> void:
	_ledger.set_total_capacity(Simulation.PLAYER_INVENTORY, _balance.backpack_capacity_milli + backpack_bonus())
	for def: EquipmentDef in DEFS:
		if owns(def.id) and def.clothing != null and _survival.insulation > def.clothing.insulation_multiplier:
			_survival.equip(def.clothing)


func to_save_data() -> Dictionary:
	return {"owned": get_owned(), "heater_remainder": _heater_remainder}


func load_save_data(data: Dictionary) -> void:
	_owned.clear()
	for equipment_id: Variant in data.get("owned", []):
		if has_def(str(equipment_id)):
			_owned[str(equipment_id)] = true
	_heater_remainder = int(data.get("heater_remainder", 0))
	_apply()
