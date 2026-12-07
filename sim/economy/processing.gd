class_name Processing
extends RefCounted
## P3B: buildings that turn one stored resource into another while their workers work (the restored
## sawmill at the logging outpost: wood into planks). Ledger only: the input moves from storage into
## the processing inventory and is consumed there (its own flow category), the output is produced into
## storage. Rate per working worker scaled by productivity; integer milli-units with the remainder
## carried, so a minute converts exactly the per-minute rate. The wood kept for the fires is never used.

signal processed(site_id: String, output_id: String, amount: int)

const INVENTORY: String = "processing"
## The ledger wants every inventory bounded; input passes through within one tick.
const INVENTORY_LIMIT: int = 1000000000

var _ledger: ResourceLedger
var _construction: ConstructionLedger
var _workforce: Workforce
var _reserve: Callable
var _ticks_per_minute: int
var _base_productivity: float
## site id -> output milli-units accumulated (x ticks per minute) but not produced yet.
var _remainder: Dictionary[String, int] = {}


## reserve: Callable(resource_id) -> milli-units of storage that processing must leave (fuel reserve).
func _init(balance: Balance, ledger: ResourceLedger, construction: ConstructionLedger, workforce: Workforce, reserve: Callable) -> void:
	_ledger = ledger
	_construction = construction
	_workforce = workforce
	_reserve = reserve
	_ticks_per_minute = balance.sim_tick_rate_hz * 60
	_base_productivity = balance.worker_base_productivity
	_ledger.add_inventory(INVENTORY, {}, INVENTORY_LIMIT)


## Output per minute a site makes right now, milli-units (0 when nobody is working there).
func rate_per_minute(site_id: String) -> int:
	var def: BuildingDef = _construction.get_def(site_id)
	if def == null or def.process_output.is_empty() or _construction.get_state(site_id) != ConstructionLedger.COMPLETE:
		return 0
	var crew: float = 0.0
	for settler_id: String in _workforce.get_workers_at(site_id):
		if _workforce.state(settler_id) == Workforce.WORKING:
			# Relative to a normal worker: the data rate is per worker, not per unit of base productivity.
			crew += _workforce.productivity(settler_id) / _base_productivity
	return roundi(def.process_per_worker_minute_milli * crew)


func tick() -> void:
	for site_id: String in _construction.get_completed_sites():
		var def: BuildingDef = _construction.get_def(site_id)
		if def.process_output.is_empty():
			continue
		var accumulated: int = _remainder.get(site_id, 0) + rate_per_minute(site_id)
		@warning_ignore("integer_division") # whole milli-units now, the rest carries over
		var output: int = accumulated / _ticks_per_minute
		var spare_input: int = maxi(_ledger.get_amount(Simulation.STORAGE, def.process_input) - int(_reserve.call(def.process_input)), 0)
		@warning_ignore("integer_division") # whole output milli-units the input covers
		output = mini(mini(output, spare_input / maxi(def.process_input_per_output, 1)), _ledger.get_free_capacity(Simulation.STORAGE, def.process_output))
		# Without input or room the remainder does not pile up: the mill simply waits.
		_remainder[site_id] = mini(accumulated - output * _ticks_per_minute, _ticks_per_minute)
		if output <= 0:
			continue
		var input: int = output * maxi(def.process_input_per_output, 1)
		_ledger.transfer(Simulation.STORAGE, INVENTORY, def.process_input, input)
		_ledger.consume(INVENTORY, def.process_input, input)
		_ledger.produce(Simulation.STORAGE, def.process_output, output)
		processed.emit(site_id, def.process_output, output)


func to_save_data() -> Dictionary:
	return {"remainder": _remainder.duplicate()}


func load_save_data(data: Dictionary) -> void:
	_remainder.clear()
	var remainder: Dictionary = data.get("remainder", {})
	for site_id: String in remainder:
		if _construction.has_site(site_id):
			_remainder[site_id] = int(remainder[site_id])
