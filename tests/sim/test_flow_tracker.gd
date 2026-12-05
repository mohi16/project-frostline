extends GutTest
## Per-minute flows (spec 15): categories, the sliding one-minute window, net flow, save/load.

const BALANCE: Balance = preload("res://data/balance/default_balance.tres")
const CAMPFIRE: BuildingDef = preload("res://data/buildings/campfire.tres")
const HOME: BuildingDef = preload("res://data/buildings/basic_shelter.tres")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const MINUTE: int = 600

var _sim: Simulation


func before_each() -> void:
	_sim = Simulation.new(BALANCE)
	_sim.ledger.add_capacity(STORAGE, "wood", 1000000)


func test_production_counts_for_exactly_one_minute() -> void:
	_sim.ledger.produce(PLAYER, "wood", 4000)
	_sim.flows.tick()
	assert_eq(_sim.flows.per_minute(FlowTracker.PRODUCTION, "wood"), 4000)
	for i: int in MINUTE - 1:
		_sim.flows.tick()
	assert_eq(_sim.flows.per_minute(FlowTracker.PRODUCTION, "wood"), 4000, "still inside the minute")
	_sim.flows.tick()
	assert_eq(_sim.flows.per_minute(FlowTracker.PRODUCTION, "wood"), 0, "out of the window after 600 ticks")


func test_consumption_splits_into_construction_and_heating() -> void:
	_sim.ledger.produce(STORAGE, "wood", 30000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("home", HOME, Vector2(2, 0))
	# Recorded on the first tick, gone after 600 more (the window holds the last 600 ticks).
	for i: int in MINUTE + 1:
		_sim.tick()
	assert_eq(_sim.flows.per_minute(FlowTracker.CONSTRUCTION, "wood"), 0, "built more than a minute ago")
	assert_eq(_sim.flows.per_minute(FlowTracker.HEATING, "wood"), 1500, "1 heat for a minute burns 1.5 wood")
	_build("home_2", HOME, Vector2(-2, 0))
	_sim.tick()
	assert_eq(_sim.flows.per_minute(FlowTracker.CONSTRUCTION, "wood"), HOME.cost_milli["wood"])
	assert_eq(_sim.flows.per_minute(FlowTracker.CONSTRUCTION, "stone"), HOME.cost_milli["stone"])


func test_losses_and_net_flow() -> void:
	_sim.ledger.produce(PLAYER, "wood", 8000)
	_sim.ledger.lose(PLAYER, "wood", 2000)
	_sim.flows.tick()
	assert_eq(_sim.flows.per_minute(FlowTracker.LOSSES, "wood"), 2000)
	assert_eq(_sim.flows.net_per_minute("wood"), 6000)


func test_transfers_are_not_flows() -> void:
	_sim.ledger.produce(PLAYER, "wood", 3000)
	_sim.ledger.transfer(PLAYER, STORAGE, "wood", 3000)
	_sim.flows.tick()
	assert_eq(_sim.flows.per_minute(FlowTracker.PRODUCTION, "wood"), 3000, "depositing does not count again")
	assert_eq(_sim.flows.net_per_minute("wood"), 3000)


func test_save_round_trip_keeps_the_window() -> void:
	_sim.ledger.produce(PLAYER, "stone", 2000)
	for i: int in 100:
		_sim.flows.tick()
	var restored: Simulation = Simulation.new(BALANCE)
	restored.load_save_data(JSON.parse_string(JSON.stringify(_sim.to_save_data())))
	assert_eq(restored.flows.per_minute(FlowTracker.PRODUCTION, "stone"), 2000)
	for i: int in MINUTE - 100 + 1:
		_sim.flows.tick()
		restored.flows.tick()
	assert_eq(restored.flows.per_minute(FlowTracker.PRODUCTION, "stone"), _sim.flows.per_minute(FlowTracker.PRODUCTION, "stone"))
	assert_eq(restored.flows.per_minute(FlowTracker.PRODUCTION, "stone"), 0, "leaves the window at the same tick")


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
