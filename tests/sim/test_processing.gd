extends GutTest
## P3B: the restored sawmill (logging outpost) turns stored wood into planks while its workers work:
## 2 wood per plank, 3 planks a minute per worker at full productivity; it never uses the wood kept for
## the fires, conserves every unit, stops without a working crew, and its remainder is saved.

const BALANCE: Balance = preload("res://data/balance/default_balance.tres")
const CAMPFIRE: BuildingDef = preload("res://data/buildings/campfire.tres")
const MILL: BuildingDef = preload("res://data/buildings/logging_outpost.tres")
const STORAGE: String = Simulation.STORAGE
const PLAYER: String = Simulation.PLAYER_INVENTORY

var _sim: Simulation


func before_each() -> void:
	_sim = Simulation.new(BALANCE)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("mill", MILL, Vector2(3, 0))
	_sim.ledger.produce(STORAGE, "wood", 40000)
	_sim.ledger.produce(STORAGE, "food", 20000)
	_sim.population.register_survivor("srv_a", Vector2(1, 1))
	for i: int in roundi((BALANCE.thaw_seconds + 1.0) * BALANCE.sim_tick_rate_hz):
		_sim.tick()
	assert_eq(_sim.population.rescue("srv_a"), "", "a sawyer joins")
	_sim.tick()


func test_a_working_crew_saws_wood_into_planks() -> void:
	assert_eq(_sim.workforce.get_workers_at("mill").size(), 1, "the settler works at the mill")
	var wood_before: int = _sim.ledger.get_resource_total("wood")
	_run_minutes(1.0)
	var planks: int = _sim.ledger.get_amount(STORAGE, "planks")
	assert_gt(planks, 0, "planks made")
	assert_between(planks, 2000, 3100, "about 3 a minute for one worker, not scaled down by the base productivity (P6)")
	assert_eq(_sim.processing.rate_per_minute("mill") > 0, true)
	assert_almost_eq(_sim.flows.per_minute(FlowTracker.PROCESSING, "wood"), planks * 2, 20, "2 wood per plank, in its own flow (the last tick may fall outside the minute)")
	assert_lt(_sim.ledger.get_resource_total("wood"), wood_before, "wood went into the planks")


func test_the_fire_wood_stays() -> void:
	var reserve: int = _sim.fuel_reserve_milli("wood")
	assert_gt(reserve, 0)
	# Leave the reserve plus 2 wood: only those 2 may be sawn (one plank), whatever the fire burns.
	_sim.ledger.consume(STORAGE, "wood", _sim.ledger.get_amount(STORAGE, "wood") - reserve - 2000)
	_run_minutes(2.0)
	assert_lte(_sim.ledger.get_amount(STORAGE, "planks"), 1000, "only the spare wood became a plank")


func test_no_crew_no_planks_and_the_remainder_is_saved() -> void:
	_run_minutes(0.25)
	var saved: Dictionary = _sim.processing.to_save_data()
	assert_true((saved["remainder"] as Dictionary).has("mill"))
	var settler: String = _sim.workforce.get_workers_at("mill")[0]
	_sim.workforce.unassign(settler)
	var planks: int = _sim.ledger.get_amount(STORAGE, "planks")
	_run_minutes(0.5)
	assert_eq(_sim.ledger.get_amount(STORAGE, "planks"), planks, "nobody at the saw: nothing sawn")


func _run_minutes(minutes: float) -> void:
	for i: int in roundi(minutes * 60.0 * BALANCE.sim_tick_rate_hz):
		_sim.tick()


func _build(site_id: String, def: BuildingDef, position: Vector2) -> void:
	_sim.construction.register_site(site_id, def)
	_sim.heat.register_site(site_id, def, position)
	_sim.construction.start_site(site_id)
	for resource_id: String in def.cost_milli:
		var amount: int = def.cost_milli[resource_id]
		while amount > 0:
			var chunk: int = mini(amount, BALANCE.backpack_capacity_milli)
			_sim.ledger.produce(PLAYER, resource_id, chunk)
			_sim.construction.deliver(site_id, PLAYER, resource_id, chunk)
			amount -= chunk
